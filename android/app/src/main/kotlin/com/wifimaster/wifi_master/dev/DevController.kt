package com.wifimaster.wifi_master.dev

import android.Manifest
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.provider.Settings
import android.util.Log

/**
 * Dev mode (chỉ trong mạng Wi-Fi): bật/tắt Developer options, USB debugging, Wireless debugging
 * qua Settings.Global. Cần WRITE_SECURE_SETTINGS, cấp một lần qua cáp:
 * `adb shell pm grant com.wifimaster.wifi_master android.permission.WRITE_SECURE_SETTINGS`.
 * Viết lại từ DevController của DevSwitch, bỏ phần Remote dev / Tailscale.
 */
object DevController {
    const val ADB_WIFI = "adb_wifi_enabled"
    /** Người dùng đang muốn bật (để bật lại Wireless debugging khi hệ thống tự tắt). */
    const val PREF_WANT_ON = "want_on"
    /** IP Wi-Fi của máy tính (adbt-agent) tìm được gần nhất, dùng dự phòng khi mDNS không thấy. */
    const val PREF_AGENT = "agent_host"
    /** Trạng thái báo máy tính: finding | connected | agent_not_found | no_wifi | no_port | error:<msg>. */
    const val PREF_AGENT_STATUS = "agent_status"

    fun prefs(c: Context): SharedPreferences = c.getSharedPreferences("dev", Context.MODE_PRIVATE)

    fun grantCommand(c: Context) =
        "adb shell pm grant ${c.packageName} android.permission.WRITE_SECURE_SETTINGS"

    fun hasPermission(c: Context) =
        c.checkSelfPermission(Manifest.permission.WRITE_SECURE_SETTINGS) == PackageManager.PERMISSION_GRANTED

    private fun global(c: Context, key: String) = Settings.Global.getInt(c.contentResolver, key, 0) == 1
    fun isDevOn(c: Context) = global(c, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED)
    fun isUsbOn(c: Context) = global(c, Settings.Global.ADB_ENABLED)
    fun isWirelessOn(c: Context) = global(c, ADB_WIFI)

    /** Đang bật theo ý người dùng, kể cả khi hệ thống vừa tự tắt Wireless debugging. */
    fun wantOn(c: Context) = isDevOn(c) && prefs(c).getBoolean(PREF_WANT_ON, false)

    /**
     * Chỉ ghi khi khác: mỗi lần ghi làm Cài đặt (nếu đang mở) chạy lại observer, có bản HyperOS bị crash.
     */
    fun putIfChanged(cr: ContentResolver, key: String, v: Int) {
        if (Settings.Global.getInt(cr, key, -1) != v) Settings.Global.putInt(cr, key, v)
    }

    /** Bật hết. Ném SecurityException nếu chưa được cấp quyền. */
    fun turnOn(c: Context) {
        val cr = c.contentResolver
        putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 1)
        putIfChanged(cr, Settings.Global.ADB_ENABLED, 1)
        putIfChanged(cr, ADB_WIFI, 1)
        prefs(c).edit().putBoolean(PREF_WANT_ON, true).commit()
        Helper.enable(c) // (nếu đã cài module) tự bấm Install ở hộp "Install via USB" của HyperOS
        // Mạng Wi-Fi chưa tin cậy thì hệ thống hỏi "Allow wireless debugging on this network?": tự đồng ý.
        AutoAllow.watch(c, 20000)
        c.startForegroundService(Intent(c, DevService::class.java))
    }

    /** Tắt hết: trạng thái "sạch" cho app ngân hàng. Báo máy tính ngắt trước khi tắt adb. */
    fun turnOff(c: Context) {
        val app = c.applicationContext
        prefs(app).edit().putBoolean(PREF_WANT_ON, false).putString(PREF_AGENT_STATUS, "").commit()
        if (!Helper.busy(app)) Helper.disable(app)
        app.stopService(Intent(app, DevService::class.java))
        val host = prefs(app).getString(PREF_AGENT, "") ?: ""
        val lanIp = NetInfo.wifiIp()
        Thread {
            AgentClient.post(host, "/disconnect", AgentClient.lanBody(lanIp), 1500)
            val cr = app.contentResolver
            // Lệnh shell đang chạy (SelfShell) cần Wireless debugging: để nó tự trả lại khi xong.
            if (SelfShell.active || wantOn(app)) return@Thread
            putIfChanged(cr, ADB_WIFI, 0)
            putIfChanged(cr, Settings.Global.ADB_ENABLED, 0)
            putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0)
            // Tắt xong thì adb Wi-Fi cũng mất: ghi log để đọc lại sau khi máy tính nối lại.
            Log.i(
                "wifiMaster", "dev off: dev=${isDevOn(app)} usb=${isUsbOn(app)} wireless=${isWirelessOn(app)} " +
                    "helper=${Helper.enabled(app)} service=${DevService.running}"
            )
        }.start()
    }
}
