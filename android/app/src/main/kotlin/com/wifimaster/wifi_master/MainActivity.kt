package com.wifimaster.wifi_master

import android.Manifest
import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.location.LocationManager
import android.net.Uri
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSuggestion
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import rikka.shizuku.Shizuku

class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val wm by lazy { applicationContext.getSystemService(WifiManager::class.java) }
    private var permissionResult: MethodChannel.Result? = null
    private var connectResult: MethodChannel.Result? = null
    private var testSink: EventChannel.EventSink? = null

    private var shizukuResult: MethodChannel.Result? = null
    private val shizukuPerm = Shizuku.OnRequestPermissionResultListener { code, grant ->
        if (code == SHIZUKU_REQ) {
            shizukuResult?.success(grant == PackageManager.PERMISSION_GRANTED); shizukuResult = null
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        Shizuku.addRequestPermissionResultListener(shizukuPerm)
        MethodChannel(engine.dartExecutor.binaryMessenger, "wifimaster").setMethodCallHandler { call, r ->
            try { handle(call, r) } catch (e: Exception) { r.error("error", e.message, null) }
        }
        EventChannel(engine.dartExecutor.binaryMessenger, "wifimaster/events")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(a: Any?, sink: EventChannel.EventSink) { WifiStore.onChange = { sink.success(null) } }
                override fun onCancel(a: Any?) { WifiStore.onChange = null }
            })
        EventChannel(engine.dartExecutor.binaryMessenger, "wifimaster/test")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(a: Any?, sink: EventChannel.EventSink) { testSink = sink }
                override fun onCancel(a: Any?) { testSink = null }
            })
    }

    override fun onResume() {
        super.onResume()
        WifiMonitor.start(this)
        MonitorService.launch(this)
    }

    override fun onDestroy() {
        Shizuku.removeRequestPermissionResultListener(shizukuPerm)
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) { super.onNewIntent(intent); setIntent(intent) }

    /** Tab mà thông báo muốn mở, chỉ dùng một lần. */
    private fun takeTab(): Int? = intent?.getIntExtra("tab", -1)?.takeIf { it >= 0 }?.also { intent.removeExtra("tab") }

    /** Chạy việc DB trên luồng nền, trả kết quả về main. */
    private fun bg(r: MethodChannel.Result, notify: Boolean = false, work: () -> Any?) = WifiMonitor.io.execute {
        val out = runCatching(work)
        main.post {
            out.fold({ r.success(if (it is Unit) null else it) }, { r.error("error", it.message, null) })
            if (notify) WifiStore.notifyChange()
        }
    }

    private fun handle(c: MethodCall, r: MethodChannel.Result) {
        val store = WifiStore.get(this)
        fun str(k: String) = c.argument<String>(k)!!
        when (c.method) {
            "status" -> r.success(
                mapOf(
                    "platform" to "android", "ssid" to WifiMonitor.current,
                    "permission" to WifiMonitor.hasLocation(this), "wifiOn" to wm.isWifiEnabled,
                    "locationOn" to getSystemService(LocationManager::class.java).isLocationEnabled,
                    "monitor" to MonitorService.enabled(this),
                    "notify" to Prefs.notify(this), "autoSwitch" to Prefs.autoSwitch(this),
                    "priority" to Prefs.priority(this).name,
                    "scanAlways" to wm.isScanAlwaysAvailable, "tab" to takeTab(),
                    "xiaomi" to Build.MANUFACTURER.equals("xiaomi", ignoreCase = true),
                )
            )
            "language" -> r.success(Prefs.language(this))
            // Mã riêng của máy (theo khoá ký app), giữ nguyên khi cài lại app.
            "deviceId" -> r.success(Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID))
            "get" -> r.success(Prefs.of(this).getString(str("key"), null))
            "set" -> {
                val key = str("key")
                Prefs.of(this).edit().apply {
                    when (val v = c.argument<Any>("value")) { is Boolean -> putBoolean(key, v); is String -> putString(key, v) }
                }.apply()
                if (key == "language") MonitorService.launch(this) // vẽ lại thông báo theo ngôn ngữ mới
                r.success(null)
            }
            "enableScanAlways" -> {
                startActivity(Intent(WifiManager.ACTION_REQUEST_SCAN_ALWAYS_AVAILABLE)); r.success(null)
            }
            "requestPermission" -> {
                if (permissionResult != null) { r.success(false); return }
                permissionResult = r
                requestPermissions(buildList {
                    add(Manifest.permission.ACCESS_FINE_LOCATION); add(Manifest.permission.ACCESS_COARSE_LOCATION)
                    if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
                }.toTypedArray(), 1)
            }
            "saved" -> bg(r) { WifiMonitor.saved(applicationContext) }
            "sync" -> {
                val add = c.argument<Map<String, String>>("add")!!; val remove = c.argument<List<String>>("remove")!!
                bg(r, true) { store.sync(add, remove) }
            }
            "list" -> bg(r) { store.list() }
            "password" -> { val s = str("ssid"); bg(r) { store.password(s) } }
            "passwordCounts" -> bg(r) { store.passwordCounts() }
            "setPassword" -> { val s = str("ssid"); val p = str("password"); bg(r, true) { store.setPassword(s, p) } }
            "saveNetwork" -> {
                val s = str("ssid"); val sec = c.argument<String>("security") ?: "WPA2"
                val p = c.argument<String>("password") ?: ""
                bg(r, true) { store.saveNetwork(s, sec, p) }
            }
            "delete" -> { val s = str("ssid"); bg(r, true) { store.delete(s) } }
            "locate" -> WifiMonitor.locate(applicationContext, str("ssid")) { ok -> main.post { r.success(ok) } }
            "position" -> WifiMonitor.position(applicationContext) { l ->
                main.post { r.success(l?.let { mapOf("lat" to it.latitude, "lng" to it.longitude) }) }
            }
            "address" -> WifiMonitor.findAddress(
                applicationContext, str("ssid"), c.argument<Double>("lat")!!, c.argument<Double>("lng")!!,
            ) { a -> main.post { r.success(a) } }
            "scan" -> scan(r)
            "testPasswords" -> PasswordTester.run(
                applicationContext,
                onProgress = { done, total, current, password, pwDone, pwTotal ->
                    main.post {
                        testSink?.success(mapOf("type" to "progress", "done" to done, "total" to total,
                            "current" to current, "password" to password, "pwDone" to pwDone, "pwTotal" to pwTotal))
                    }
                },
                onFound = { ssid, password ->
                    main.post { testSink?.success(mapOf("type" to "found", "ssid" to ssid, "password" to password)) }
                },
                onDone = { results ->
                    main.post {
                        r.success(results.map {
                            mapOf("ssid" to it.ssid, "password" to it.password,
                                "status" to it.status.name.lowercase(), "message" to it.message)
                        })
                    }
                },
            )
            "cancelTest" -> { PasswordTester.cancel(); r.success(null) }
            // Xoá nhớ mật khẩu-thất-bại của MỘT mạng (trả về số mục đã xoá), hoặc của tất cả.
            "clearPwCache" -> r.success(PasswordTester.clearFailed(applicationContext, str("ssid")))
            "clearAllPwCache" -> { PasswordTester.clearAllFailed(applicationContext); r.success(null) }
            "connect" -> connect(str("ssid"), str("security"), c.argument<String>("password") ?: "", r)
            "connectSystem" -> connectSystem(str("ssid"), str("security"), c.argument<String>("password") ?: "", r)
            // Người dùng sẽ tự kết nối trong Cài đặt: nhớ mật khẩu để lưu khi vào được mạng.
            "remember" -> { Pending.put(this, str("ssid"), str("password")); r.success(null) }
            "setMonitor" -> { MonitorService.setEnabled(this, c.argument<Boolean>("on")!!); r.success(null) }
            "openMap" -> {
                val q = "${c.argument<Double>("lat")},${c.argument<Double>("lng")}"
                val label = Uri.encode(str("label"))
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("geo:$q?q=$q($label)")))
                r.success(null)
            }
            "openWifiSettings" -> {
                val panels = if (Build.VERSION.SDK_INT >= 29) listOf(
                    Settings.Panel.ACTION_INTERNET_CONNECTIVITY,
                    Settings.Panel.ACTION_WIFI,
                    Settings.ACTION_WIFI_SETTINGS,
                ) else listOf(Settings.ACTION_WIFI_SETTINGS)
                for (action in panels) {
                    try {
                        startActivity(Intent(action))
                        break
                    } catch (_: Exception) {
                        // Thử hành động dự phòng tiếp theo.
                    }
                }
                r.success(null)
            }
            "shizukuStatus" -> r.success(shizukuStatus())
            "openShizuku" -> { openShizuku(); r.success(null) }
            "shizukuPermission" -> when {
                !Shizuku.pingBinder() -> r.success(false)
                Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED -> r.success(true)
                shizukuResult != null -> r.success(false)
                else -> { shizukuResult = r; Shizuku.requestPermission(SHIZUKU_REQ) }
            }
            "shizukuSync" ->
                if (!Shizuku.pingBinder() || Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
                    r.error("shizuku", "Shizuku chưa sẵn sàng", null)
                } else Thread {
                    // Không dùng WifiMonitor.io: importJson tự submit vào io rồi chờ (io đơn luồng -> kẹt).
                    val out = runCatching { ImportProvider.importJson(applicationContext, ShellDump.dumpViaShizuku()) }
                    out.exceptionOrNull()?.let { android.util.Log.e("wifiMaster", "shizukuSync failed", it) }
                    main.post { out.fold({ r.success(it) }, { r.error("error", it.message ?: it.javaClass.simpleName, null) }) }
                }.start()
            "openLocationSettings" -> { startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)); r.success(null) }
            "openAppSettings" -> {
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName")))
                r.success(null)
            }
            else -> r.notImplemented()
        }
    }

    override fun onRequestPermissionsResult(code: Int, perms: Array<out String>, res: IntArray) {
        super.onRequestPermissionsResult(code, perms, res)
        if (code != 1) return
        WifiMonitor.start(this); MonitorService.launch(this)
        permissionResult?.success(WifiMonitor.hasLocation(this)); permissionResult = null
    }

    /**
     * notReady | needPermission | ready (hoặc unsupported với Shizuku quá cũ).
     * Không dò gói Shizuku: MIUI chặn app nhìn thấy gói khác, nên "chưa cài" và "chưa bật" gộp làm "notReady".
     */
    private fun shizukuStatus(): String {
        if (!Shizuku.pingBinder()) return "notReady"
        if (Shizuku.isPreV11()) return "unsupported"
        return if (Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED) "ready" else "needPermission"
    }

    /** Mở app Shizuku nếu đã cài, không thì mở trang tải. */
    private fun openShizuku() {
        val launch = packageManager.getLaunchIntentForPackage("moe.shizuku.privileged.api")
        startActivity(launch ?: Intent(Intent.ACTION_VIEW, Uri.parse("https://shizuku.rikka.app/download/")))
    }

    @Suppress("DEPRECATION")
    private fun scan(r: MethodChannel.Result) {
        if (!WifiMonitor.hasLocation(this)) { r.error("permission", "Chưa cấp quyền vị trí", null); return }
        var finished = false
        lateinit var rx: BroadcastReceiver
        fun finish() {
            if (finished) return
            finished = true
            unregisterReceiver(rx)
            try { r.success(results()) } catch (e: SecurityException) { r.error("permission", e.message, null) }
        }
        rx = object : BroadcastReceiver() { override fun onReceive(c: Context, i: Intent) = finish() }
        registerReceiver(rx, IntentFilter(WifiManager.SCAN_RESULTS_AVAILABLE_ACTION))
        // Android giới hạn 4 lần quét/2 phút: bị từ chối thì dùng kết quả gần nhất.
        if (!wm.startScan()) finish() else main.postDelayed({ if (!isDestroyed) finish() }, 6000)
    }

    @Suppress("DEPRECATION")
    private fun results() = wm.scanResults.filter { it.SSID.isNotEmpty() }
        .groupBy { it.SSID }.map { (ssid, g) ->
            val best = g.maxBy { it.level }
            mapOf("ssid" to ssid, "level" to WifiManager.calculateSignalLevel(best.level, 5),
                "dbm" to best.level, "security" to SmartWifi.securityOf(best))
        }.sortedByDescending { it["dbm"] as Int }

    /**
     * Kết nối thẳng không cần thao tác thêm (API cũ, targetSdk=28).
     * Trả "joined"/"wrong", hoặc "manual" khi không tự vào được -> Dart gọi connectSystem.
     */
    private fun connect(ssid: String, security: String, password: String, r: MethodChannel.Result) {
        if (password.isNotEmpty()) Pending.put(this, ssid, password)
        WifiMonitor.io.execute {
            val out = runCatching { WifiJoiner.join(applicationContext, ssid, security, password) }.getOrElse { "manual" }
            main.post {
                // "joined": giữ Pending để WifiMonitor lưu mật khẩu khi thấy đã vào mạng.
                if (out != "joined") Pending.clear(this)
                r.success(out)
                if (out == "joined") WifiStore.notifyChange()
            }
        }
    }

    /** Nhờ hệ thống lưu và kết nối (hộp thoại xác nhận của Android). */
    private fun connectSystem(ssid: String, security: String, password: String, r: MethodChannel.Result) {
        if (connectResult != null) { r.error("busy", "Đang có yêu cầu kết nối khác", null); return }
        val s = WifiNetworkSuggestion.Builder().setSsid(ssid).apply {
            when (security) {
                "WPA2" -> setWpa2Passphrase(password)
                "WPA3" -> setWpa3Passphrase(password)
                "OWE" -> setIsEnhancedOpen(true)
                "OPEN" -> {}
                else -> { r.error("unsupported", "Loại bảo mật này phải kết nối trong Cài đặt", null); return }
            }
        }.build()
        if (password.isNotEmpty()) Pending.put(this, ssid, password)
        connectResult = r
        try {
            startActivityForResult(
                Intent(Settings.ACTION_WIFI_ADD_NETWORKS)
                    .putParcelableArrayListExtra(Settings.EXTRA_WIFI_NETWORK_LIST, arrayListOf(s)), 2
            )
        } catch (e: Exception) { connectResult = null; Pending.clear(this); throw e }
    }

    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        super.onActivityResult(code, result, data)
        if (code != 2) return
        val status = data?.getIntegerArrayListExtra(Settings.EXTRA_WIFI_NETWORK_RESULT_LIST)?.firstOrNull()
        val out = when {
            result != Activity.RESULT_OK -> "cancelled"
            status == Settings.ADD_WIFI_RESULT_ADD_OR_UPDATE_FAILED -> "failed"
            status == Settings.ADD_WIFI_RESULT_ALREADY_EXISTS -> "exists"
            else -> "ok"
        }
        if (out == "cancelled" || out == "failed") Pending.clear(this)
        connectResult?.success(out); connectResult = null
    }

    companion object {
        private const val SHIZUKU_REQ = 3 // mã yêu cầu quyền Shizuku (1=vị trí, 2=thêm mạng)
    }
}
