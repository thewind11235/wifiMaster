package com.wifimaster.wifi_master.dev

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import com.wifimaster.wifi_master.MainActivity
import com.wifimaster.wifi_master.R
import org.json.JSONObject

/**
 * Chạy trong lúc Dev mode đang BẬT:
 *  - thông báo "đang bật" kèm nút Tắt hết / Kết nối lại máy tính;
 *  - tìm adbt-agent trong cùng Wi-Fi (mDNS) và báo cổng adb để máy tính tự `adb connect`;
 *  - canh chừng: hệ thống tự tắt Wireless debugging (đổi mạng, bỏ lỡ hộp hỏi) thì bật lại,
 *    tối đa mỗi phút một lần, chỉ khi đang có Wi-Fi.
 * Viết lại từ PortService của DevSwitch, bỏ Remote dev / Tailscale và HTTP 5557.
 */
class DevService : Service() {
    companion object {
        const val ACTION_OFF = "com.wifimaster.dev.OFF"
        const val ACTION_RECONNECT = "com.wifimaster.dev.RECONNECT"
        private const val CHANNEL = "dev"
        private const val ID = 3
        @Volatile var running = false
            private set
    }

    @Volatile private var guard: Thread? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_OFF) {
            DevController.turnOff(this)
            stopSelf()
            return START_NOT_STICKY
        }
        nm().createNotificationChannel(
            NotificationChannel(CHANNEL, text(R.string.dev_channel), NotificationManager.IMPORTANCE_LOW)
        )
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startForeground(ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            } else startForeground(ID, notification())
        } catch (_: Exception) { stopSelf(); return START_NOT_STICKY }
        if (!DevController.wantOn(this)) { stopSelf(); return START_NOT_STICKY }
        running = true
        Helper.enable(this)
        startGuard()
        Thread(::announce, "dev-announce").start()
        return START_STICKY
    }

    /** Tìm máy tính trong cùng Wi-Fi (mDNS) rồi báo nó adb connect qua Wi-Fi. */
    private fun announce() {
        setStatus("finding")
        var lan: String? = null
        var port = -1
        for (i in 0 until 15) {
            lan = NetInfo.wifiIp()
            port = NetInfo.adbPort(this, 2000)
            if (lan != null && port > 0) break
            Thread.sleep(1500)
        }
        if (lan == null) return setStatus("no_wifi")
        if (port <= 0) return setStatus("no_port")
        val json = JSONObject().put("port", port).put("lan_ip", lan).toString()
        val prefs = DevController.prefs(this)
        val cached = prefs.getString(DevController.PREF_AGENT, "") ?: ""
        var body: String? = null
        for (i in 0 until 3) {
            val host = NetInfo.findAgent(this, 4000) ?: cached
            if (host.isEmpty()) { Thread.sleep(1500); continue }
            body = AgentClient.post(host, "/connect", json, 4000)
            if (body != null) { prefs.edit().putString(DevController.PREF_AGENT, host).apply(); break }
            Thread.sleep(1500)
        }
        setStatus(
            when {
                body == null -> "agent_not_found"
                AgentClient.ok(body) -> "connected"
                else -> "error:${AgentClient.msg(body)}"
            }
        )
    }

    private fun startGuard() {
        if (guard?.isAlive == true) return
        guard = Thread({
            var reWifiAt = 0L
            while (guard === Thread.currentThread()) {
                try { Thread.sleep(5000) } catch (_: InterruptedException) { break }
                // Dùng want_on chứ không dùng "đang bật": nếu không sẽ không bao giờ khôi phục.
                if (!DevController.wantOn(this)) continue
                if (!DevController.isWirelessOn(this) && NetInfo.onWifi(this) &&
                    System.currentTimeMillis() - reWifiAt > 60000
                ) {
                    reWifiAt = System.currentTimeMillis()
                    try { Settings.Global.putInt(contentResolver, DevController.ADB_WIFI, 1) } catch (_: Exception) {}
                    AutoAllow.watch(this, 20000)
                    Thread(::announce, "dev-announce").start()
                }
            }
        }, "dev-guard").apply { start() }
    }

    private fun setStatus(s: String) {
        DevController.prefs(this).edit().putString(DevController.PREF_AGENT_STATUS, s).apply()
        main.post { if (running) nm().notify(ID, notification()) }
    }

    private fun nm() = getSystemService(NotificationManager::class.java)

    private fun statusText(): String {
        val s = DevController.prefs(this).getString(DevController.PREF_AGENT_STATUS, "") ?: ""
        return when {
            s == "connected" -> text(R.string.dev_st_connected)
            s == "agent_not_found" -> text(R.string.dev_st_agent_not_found)
            s == "no_wifi" -> text(R.string.dev_st_no_wifi)
            s == "no_port" -> text(R.string.dev_st_no_port)
            s.startsWith("error:") -> text(R.string.dev_error, s.removePrefix("error:"))
            else -> text(R.string.dev_st_finding)
        }
    }

    private fun action(req: Int, act: String, label: Int) = Notification.Action.Builder(
        null, text(label),
        PendingIntent.getService(this, req, Intent(this, DevService::class.java).setAction(act),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT),
    ).build()

    private fun notification(): Notification {
        val open = PendingIntent.getActivity(this, 3, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val body = statusText()
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(text(R.string.dev_notif_title))
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setContentIntent(open)
            .setOngoing(true)
            .addAction(action(1, ACTION_OFF, R.string.dev_off_all))
            .addAction(action(2, ACTION_RECONNECT, R.string.dev_reconnect))
            .build()
    }

    override fun onDestroy() {
        guard = null
        running = false
        super.onDestroy()
    }
}

/** Gói trạng thái cho Flutter (MethodChannel dev_status). */
internal fun devStatus(c: Context): Map<String, Any?> {
    val p = DevController.prefs(c)
    return mapOf(
        "permission" to DevController.hasPermission(c),
        "grantCommand" to DevController.grantCommand(c),
        "devOn" to DevController.isDevOn(c),
        "usbOn" to DevController.isUsbOn(c),
        "wirelessOn" to DevController.isWirelessOn(c),
        "wantOn" to DevController.wantOn(c),
        "module" to Helper.installed(c),
        "moduleOn" to Helper.enabled(c),
        "canInstall" to c.packageManager.canRequestPackageInstalls(),
        "agentStatus" to (if (DevController.wantOn(c)) p.getString(DevController.PREF_AGENT_STATUS, "") else ""),
        "agentHost" to p.getString(DevController.PREF_AGENT, ""),
        // "running" còn sót lại khi tiến trình bị dừng giữa chừng thì coi như chưa chạy.
        "pairState" to p.getString(AutoPair.PREF_STATE, "").takeUnless { it == "running" && !AutoPair.active },
        "pairCode" to p.getString(AutoPair.PREF_CODE, ""),
        "pairMsg" to p.getString(AutoPair.PREF_MSG, ""),
        "selfPaired" to LocalAdb.paired(c),
        "shellState" to p.getString(SelfShell.PREF_STATE, "").takeUnless {
            it == "running" && !SelfShell.active || it == "review" && !SelfShell.reviewing()
        },
        "shellMsg" to p.getString(SelfShell.PREF_MSG, ""),
        "shellCount" to p.getInt(SelfShell.PREF_COUNT, 0),
    )
}
