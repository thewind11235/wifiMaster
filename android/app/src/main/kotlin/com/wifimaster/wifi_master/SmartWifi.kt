package com.wifimaster.wifi_master

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.res.Configuration
import android.net.wifi.ScanResult
import android.net.wifi.WifiManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import java.util.Locale

object Prefs {
    fun of(ctx: Context): SharedPreferences = ctx.getSharedPreferences("settings", Context.MODE_PRIVATE)
    fun notify(ctx: Context) = of(ctx).getBoolean("notify", true)
    fun autoSwitch(ctx: Context) = of(ctx).getBoolean("autoSwitch", true)
    fun priority(ctx: Context) =
        runCatching { Priority.valueOf(of(ctx).getString("priority", null)!!) }.getOrDefault(Priority.BALANCED)
    fun language(ctx: Context) = of(ctx).getString("language", "system")!!

    /** Ngôn ngữ đang dùng: lựa chọn trong app, hoặc ngôn ngữ máy. */
    fun locale(ctx: Context): Locale = language(ctx).let {
        if (it != "system") Locale.forLanguageTag(it) else ctx.resources.configuration.locales[0]
    }

    fun localized(ctx: Context): Context =
        ctx.createConfigurationContext(Configuration(ctx.resources.configuration).apply { setLocale(locale(ctx)) })
}

/** Quét khi app chạy nền, rồi theo [Advisor] mà báo hoặc gợi ý mạng. Sống cùng MonitorService. */
object SmartWifi {
    private const val TAG = "wifiMaster"
    private const val SCAN_EVERY = 180_000L
    private const val CHANNEL = "smart"
    private val main = Handler(Looper.getMainLooper())
    private val advisor = Advisor()
    private var receiver: BroadcastReceiver? = null
    private var suggested: Pair<String, Long>? = null

    @Suppress("DEPRECATION")
    fun start(context: Context) {
        val ctx = context.applicationContext
        if (receiver != null) return
        receiver = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) = evaluate(ctx) }
        ctx.registerReceiver(receiver, IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION))
        main.post(object : Runnable {
            override fun run() {
                if (receiver == null) return
                val on = Prefs.notify(ctx) || Prefs.autoSwitch(ctx)
                if (on && !ctx.getSystemService(WifiManager::class.java).startScan()) evaluate(ctx)
                main.removeCallbacks(this)
                main.postDelayed(this, SCAN_EVERY)
            }
        })
    }

    fun stop(ctx: Context) {
        receiver?.let { ctx.applicationContext.unregisterReceiver(it) }
        receiver = null
        main.removeCallbacksAndMessages(null)
    }

    private fun now() = SystemClock.elapsedRealtime()

    private fun evaluate(ctx: Context) = WifiMonitor.io.execute {
        try {
            val wm = ctx.getSystemService(WifiManager::class.java)
            val store = WifiStore.get(ctx)
            val (saved, trusted) = store.usable()
            val stats = store.stats()
            val priority = Prefs.priority(ctx)
            val aps = visible(wm)
            val near = aps.filter { it.ssid in saved && it.dbm >= Advisor.MIN_DBM && it.ssid != WifiMonitor.current }
            val stale = store.staleLocations(near.map { it.ssid })
            if (stale.isNotEmpty()) main.post { WifiMonitor.locateSeen(ctx, stale) }
            main.post {
                if (receiver == null) return@post
                val action = advisor.decide(
                    now(), wm.isWifiEnabled, WifiMonitor.current, WifiMonitor.hasInternet, aps, saved, trusted,
                    Prefs.notify(ctx), Prefs.autoSwitch(ctx),
                ) { Score.of(it, stats[it.ssid] ?: Stats(), priority) }
                if (wm.isWifiEnabled) ctx.getSystemService(NotificationManager::class.java).cancel(2)
                when (action) {
                    Action.None -> {}
                    is Action.Notify -> available(ctx, action.ssids)
                    is Action.Suggest -> suggest(ctx, action.ap.ssid)
                }
            }
        } catch (e: SecurityException) { Log.w(TAG, "scan not allowed") }
    }

    private fun visible(wm: WifiManager): List<Ap> {
        val nowUs = SystemClock.elapsedRealtimeNanos() / 1000
        return wm.scanResults.filter { it.SSID.isNotEmpty() && nowUs - it.timestamp < 60_000_000 }
            .groupBy { it.SSID }.map { (ssid, g) ->
                val aps = g.map {
                    Ap(ssid, it.level, it.frequency, gen(it), width(it), securityOf(it))
                }
                aps.maxBy { Score.estimateMbps(it) }
            }
    }

    private fun gen(s: ScanResult) = when (s.wifiStandard) {
        ScanResult.WIFI_STANDARD_11N -> 4
        ScanResult.WIFI_STANDARD_11AC -> 5
        ScanResult.WIFI_STANDARD_11AX -> 6
        8 /* 11BE */ -> 7
        else -> 0
    }

    private fun width(s: ScanResult) = when (s.channelWidth) {
        ScanResult.CHANNEL_WIDTH_40MHZ -> 40
        ScanResult.CHANNEL_WIDTH_80MHZ -> 80
        ScanResult.CHANNEL_WIDTH_20MHZ -> 20
        else -> 160
    }

    fun securityOf(s: ScanResult) = s.capabilities.let {
        when {
            "EAP" in it -> "EAP"
            "PSK" in it -> "WPA2"
            "SAE" in it -> "WPA3"
            "WEP" in it -> "WEP"
            "OWE" in it -> "OWE"
            else -> "OPEN"
        }
    }

    /** Android không cho app tự đổi Wi-Fi: chỉ gợi ý, mỗi mạng tối đa 30 phút một lần. */
    private fun suggest(ctx: Context, target: String) {
        val last = suggested
        if (last?.first == target && now() - last.second < Advisor.REPEAT_MS) return
        suggested = target to now()
        val l = Prefs.localized(ctx)
        post(ctx, 3, l.getString(R.string.better_title, target), l.getString(R.string.better_text))
    }

    private fun available(ctx: Context, ssids: List<String>) {
        val l = Prefs.localized(ctx)
        post(
            ctx, 2, l.resources.getQuantityString(R.plurals.available_title, ssids.size, ssids.size),
            ssids.take(5).joinToString(", ")
        )
    }

    private fun post(ctx: Context, id: Int, title: String, text: String) {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CHANNEL, Prefs.localized(ctx).getString(R.string.channel_smart), NotificationManager.IMPORTANCE_DEFAULT)
        )
        val open = PendingIntent.getActivity(
            ctx, 1, Intent(ctx, MainActivity::class.java).putExtra("tab", 1).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        nm.notify(
            id, Notification.Builder(ctx, CHANNEL).setSmallIcon(R.drawable.ic_stat).setContentTitle(title)
                .setContentText(text).setContentIntent(open).setAutoCancel(true).build()
        )
    }
}
