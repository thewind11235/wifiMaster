package com.wifimaster.wifi_master.dev

import android.content.Context
import android.provider.Settings
import android.util.Log
import io.github.muntashirakon.adb.AdbPairingRequiredException
import javax.net.ssl.SSLException

/**
 * Backend dò mật khẩu qua adb của CHÍNH máy (F), dùng khi [android.net.wifi.WifiManager.addNetwork] bị
 * máy chặn (Android 13+ Samsung/Xiaomi). Lệnh `cmd wifi connect-network` chạy dưới quyền shell (uid 2000)
 * nên không bị chặn như app thường. Phần đặc quyền (thêm + bật mạng, quên mạng) đi qua adb; còn việc
 * phát hiện đúng/sai vẫn do [PasswordTester.awaitConnected] quan sát qua WifiManager — không cần adb
 * trong lúc chờ, nên vẫn chạy khi Wi-Fi chập chờn lúc thử.
 *
 * Vòng đời: [begin] một lần đầu phiên dò (bật Wireless debugging, nối/pair adb); [connect]/[forget] mỗi
 * mật khẩu; [end] khi xong (ngắt adb, trả Wireless debugging về như cũ trừ khi Dev mode đang bật).
 * Dùng chung hạ tầng với [SelfShell]; không dùng app Shizuku.
 */
object CrackAdb {
    private const val TAG = "wifiMaster"

    @Volatile private var adb: LocalAdb? = null
    @Volatile private var port = -1
    private var prevDev = false
    private var prevWireless = false
    private var turnedOn = false

    /** Có thể dùng backend này không: có WRITE_SECURE_SETTINGS và (đã pair sẵn hoặc có module để pair). */
    fun available(ctx: Context): Boolean =
        DevController.hasPermission(ctx) && NetInfo.onWifi(ctx) &&
            (LocalAdb.paired(ctx) || Helper.installed(ctx))

    /** Bật Wireless debugging rồi nối adb tới chính máy (pair nếu cần). true nếu sẵn sàng dùng. */
    fun begin(ctx: Context): Boolean {
        if (adb != null) return true
        if (!available(ctx)) return false
        val cr = ctx.contentResolver
        prevDev = DevController.isDevOn(ctx)
        prevWireless = DevController.isWirelessOn(ctx)
        turnedOn = !prevWireless
        return try {
            DevController.putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 1)
            DevController.putIfChanged(cr, DevController.ADB_WIFI, 1)
            AutoAllow.watch(ctx, 20000)
            port = waitPort(ctx)
            adb = open(ctx, port)
            true
        } catch (e: Exception) {
            Log.w(TAG, "CrackAdb begin failed: ${e.javaClass.simpleName}")
            end(ctx)
            false
        }
    }

    /**
     * Thêm + bật mạng (ssid, pw) qua shell để supplicant bắt đầu bắt tay; không lưu lâu dài
     * (`-r non_persistent`). Trả false nếu không gửi được lệnh (adb hỏng và nối lại cũng không xong).
     */
    fun connect(ctx: Context, ssid: String, pw: String): Boolean {
        val cmd = "cmd wifi connect-network ${q(ssid)} wpa2 ${q(pw)} -r non_persistent"
        return run(ctx, cmd) != null
    }

    /** Quên cấu hình tạm của mạng [ssid] (nếu shell có lưu) để không tự nối lại / không lẫn lần sau. */
    fun forget(ctx: Context, ssid: String) {
        val list = run(ctx, "cmd wifi list-networks") ?: return
        // Mỗi dòng: "<id>   <ssid>   <security>"; cột đầu là networkId.
        for (line in list.lineSequence()) {
            val cols = line.trim().split(Regex("\\s{2,}|\\t"))
            if (cols.size >= 2 && cols[1].trim() == ssid) {
                cols[0].trim().toIntOrNull()?.let { run(ctx, "cmd wifi forget-network $it") }
            }
        }
    }

    /** Ngắt adb và trả Wireless debugging + Developer options về như cũ (trừ khi Dev mode đang bật). */
    fun end(ctx: Context) {
        try { adb?.disconnect() } catch (_: Exception) {}
        adb = null
        port = -1
        if (turnedOn && !DevController.wantOn(ctx)) {
            val cr = ctx.contentResolver
            if (!prevWireless) DevController.putIfChanged(cr, DevController.ADB_WIFI, 0)
            if (!prevDev) DevController.putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0)
        }
        turnedOn = false
    }

    /** Chạy một lệnh shell; nối lại adb một lần nếu luồng hỏng (Wi-Fi chập trong lúc thử). null nếu hỏng. */
    private fun run(ctx: Context, cmd: String): String? {
        val a = adb ?: return null
        return try {
            a.shell(cmd)
        } catch (e: Exception) {
            Log.w(TAG, "CrackAdb shell failed, reconnecting: ${e.javaClass.simpleName}")
            try { a.disconnect() } catch (_: Exception) {}
            adb = null
            try {
                port = waitPort(ctx)
                val b = open(ctx, port)
                adb = b
                b.shell(cmd)
            } catch (e2: Exception) {
                Log.w(TAG, "CrackAdb reconnect failed: ${e2.javaClass.simpleName}")
                null
            }
        }
    }

    /** Bọc tham số shell trong nháy đơn, thoát nháy đơn bên trong, để SSID/mật khẩu có ký tự lạ vẫn an toàn. */
    private fun q(s: String): String = "'" + s.replace("'", "'\\''") + "'"

    /** Nối adb tới 127.0.0.1; chưa pair thì tự pair qua module ([AutoPair]). */
    private fun open(ctx: Context, port: Int): LocalAdb {
        if (!LocalAdb.paired(ctx)) {
            AutoPair.run(ctx, AutoPair.Target.SELF)?.let { throw Exception("pair_failed:$it") }
        }
        val a = LocalAdb(ctx)
        try {
            if (!a.connect("127.0.0.1", port)) throw AdbPairingRequiredException("not authorised")
            return a
        } catch (e: Exception) {
            try { a.disconnect() } catch (_: Exception) {}
            if (needsPair(e) && LocalAdb.paired(ctx)) {
                // TLS bị từ chối (người dùng đã "Forget") → pair lại một lần rồi thử lại.
                LocalAdb.setPaired(ctx, false)
                AutoPair.run(ctx, AutoPair.Target.SELF)?.let { throw Exception("pair_failed:$it") }
                val b = LocalAdb(ctx)
                if (!b.connect("127.0.0.1", waitPort(ctx))) { b.disconnect(); throw e }
                return b
            }
            throw e
        }
    }

    private fun waitPort(ctx: Context): Int {
        val end = System.currentTimeMillis() + 20000
        while (System.currentTimeMillis() < end) {
            if (!DevController.isWirelessOn(ctx) && !AutoAllow.active) {
                DevController.putIfChanged(ctx.contentResolver, DevController.ADB_WIFI, 1)
                AutoAllow.watch(ctx, 15000)
            }
            val p = if (DevController.isWirelessOn(ctx)) NetInfo.adbPort(ctx, 2000) else -1
            if (p > 0) return p
            Thread.sleep(500)
        }
        throw Exception("no_port")
    }

    private fun needsPair(e: Throwable): Boolean {
        var t: Throwable? = e
        while (t != null) {
            if (t is AdbPairingRequiredException || t is SSLException) return true
            t = t.cause
        }
        return false
    }
}
