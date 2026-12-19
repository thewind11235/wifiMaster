package com.wifimaster.wifi_master.dev

import android.content.Context
import android.provider.Settings
import android.util.Log
import com.wifimaster.wifi_master.ImportProvider
import com.wifimaster.wifi_master.ShellDump
import com.wifimaster.wifi_master.WifiMonitor
import com.wifimaster.wifi_master.WifiStore
import io.github.muntashirakon.adb.AdbPairingRequiredException
import javax.net.ssl.SSLException

/**
 * Nhập Wi-Fi đã lưu (kèm mật khẩu) ngay trên điện thoại, không cần cáp: adb trong app nối tới
 * Wireless debugging của chính máy (127.0.0.1) rồi chạy [ShellDump] bằng app_process dưới quyền shell.
 * Luồng một chạm:
 *  1. Kiểm tra WRITE_SECURE_SETTINGS và Wi-Fi (Wireless debugging chỉ chạy trên Wi-Fi).
 *  2. Nhớ trạng thái cũ của Developer options và Wireless debugging; bật cả hai; tự đồng ý hộp
 *     "Allow on this network" (module trợ năng).
 *  3. Chờ cổng _adb-tls-connect (tối đa ~20 giây).
 *  4. Chưa pair (hoặc người dùng đã "Forget") thì tự pair với 127.0.0.1 ([AutoPair]).
 *  5. Chạy ShellDump. Mạng đã có trong app mà mật khẩu khác thì dừng lại cho người dùng chọn
 *     ghi đè hay giữ ([apply]); còn lại nạp luôn. Dữ liệu chỉ đi trong máy: shell -> app.
 *  6. Ngắt adb; trả Wireless debugging và Developer options về như cũ (trừ khi Dev mode đang bật);
 *     tắt dịch vụ trợ năng nếu không còn cần.
 */
object SelfShell {
    /** Trạng thái cho giao diện: running | review (chờ chọn ghi đè) | done | error | (rỗng). */
    const val PREF_STATE = "shell_state"
    /** Bước đang làm (running) hoặc mã lỗi (error). */
    const val PREF_MSG = "shell_msg"
    const val PREF_COUNT = "shell_count"

    @Volatile var active = false
        private set

    private class Fail(val code: String) : Exception(code)

    fun start(c: Context) {
        val app = c.applicationContext
        synchronized(this) { if (active) return; active = true }
        step(app, "starting")
        Thread({
            try {
                val n = run(app)
                if (n >= 0) {
                    DevController.prefs(app).edit().putString(PREF_STATE, "done").putString(PREF_MSG, "")
                        .putInt(PREF_COUNT, n).apply()
                }
            } catch (e: Exception) {
                Log.w("wifiMaster", "self shell import failed: ${e.javaClass.simpleName}") // không log nội dung
                val code = (e as? Fail)?.code ?: "error:${e.message ?: e.javaClass.simpleName}"
                DevController.prefs(app).edit().putString(PREF_STATE, "error").putString(PREF_MSG, code).apply()
            } finally {
                active = false
                if (!Helper.busy(app)) Helper.disable(app)
            }
        }, "self-shell").start()
    }

    /** Kết quả đọc được, chờ người dùng chọn mạng nào được ghi đè mật khẩu. Chỉ giữ trong bộ nhớ. */
    @Volatile private var pending: List<Triple<String, String, String?>>? = null
    @Volatile private var conflicts: List<Map<String, String>> = emptyList()
    @Volatile private var newCount = 0

    /**
     * So với kho: mạng mới và mạng trùng cùng mật khẩu thì nạp luôn được; mạng đã có mật khẩu KHÁC
     * thì phải hỏi. Không có mạng nào cần hỏi thì nạp ngay (trả số mạng); có thì giữ lại, trả -1.
     */
    private fun review(app: Context, items: List<Triple<String, String, String?>>): Int {
        val have = WifiMonitor.io.submit<Map<String, String?>> { WifiStore.get(app).passwords() }.get()
        val diff = items.filter { (s, _, p) -> p != null && have[s] != null && have[s] != p }
        if (diff.isEmpty()) return ImportProvider.importItems(app, items)
        newCount = items.count { it.first !in have }
        conflicts = diff.map { (s, _, p) -> mapOf("ssid" to s, "current" to have[s]!!, "phone" to p!!) }
        pending = items
        DevController.prefs(app).edit().putString(PREF_STATE, "review").putString(PREF_MSG, "")
            .putInt(PREF_COUNT, items.size).apply()
        return -1
    }

    /** Có kết quả đang chờ chọn không ("review" còn sót khi tiến trình đã bị dừng thì coi như không). */
    fun reviewing() = pending != null

    /** Cho giao diện: số mạng, số mạng mới, và các mạng có mật khẩu khác (kèm hai mật khẩu). */
    fun reviewData(): Map<String, Any> =
        mapOf("total" to (pending?.size ?: 0), "new" to newCount, "conflicts" to conflicts)

    /**
     * Nạp kết quả đang chờ: mạng trong [overwrite] lấy mật khẩu của máy, mạng khác có mật khẩu khác thì
     * giữ mật khẩu trong app. [overwrite] = null là huỷ, không nạp gì. Gọi ngoài main thread.
     */
    fun apply(app: Context, overwrite: Set<String>?) {
        val items = pending ?: return
        pending = null
        val keep = conflicts.map { it["ssid"] }.toSet() - (overwrite ?: emptySet())
        conflicts = emptyList()
        val p = DevController.prefs(app)
        if (overwrite == null) { p.edit().putString(PREF_STATE, "").apply(); return }
        val n = ImportProvider.importItems(app, items.map { if (it.first in keep) it.copy(third = null) else it })
        p.edit().putString(PREF_STATE, "done").putString(PREF_MSG, "").putInt(PREF_COUNT, n).apply()
    }

    private fun step(app: Context, s: String) {
        DevController.prefs(app).edit().putString(PREF_STATE, "running").putString(PREF_MSG, s).apply()
    }

    private fun run(app: Context): Int {
        if (!DevController.hasPermission(app)) throw Fail("no_permission")
        if (!NetInfo.onWifi(app)) throw Fail("no_wifi")
        val cr = app.contentResolver
        val prevDev = DevController.isDevOn(app)
        val prevWireless = DevController.isWirelessOn(app)
        try {
            step(app, "wireless")
            DevController.putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 1)
            DevController.putIfChanged(cr, DevController.ADB_WIFI, 1)
            AutoAllow.watch(app, 20000)
            var port = waitPort(app)
            val adb = try {
                connect(app, port)
            } catch (e: Exception) {
                if (!needsPair(e)) throw Fail("connect_failed:${e.message ?: e.javaClass.simpleName}")
                LocalAdb.setPaired(app, false)
                step(app, "pairing")
                AutoPair.run(app, AutoPair.Target.SELF)?.let { throw Fail(it) }
                port = waitPort(app)
                step(app, "connecting")
                try { connect(app, port) } catch (e2: Exception) {
                    throw Fail("connect_failed:${e2.message ?: e2.javaClass.simpleName}")
                }
            }
            try {
                val it = adb
                step(app, "reading")
                val out = it.shell("CLASSPATH=${app.applicationInfo.sourceDir} app_process /system/bin ${ShellDump::class.java.name}")
                val a = out.indexOf('[')
                val b = out.lastIndexOf(']')
                // Không có JSON thì đầu ra là thông báo lỗi (không chứa mật khẩu).
                if (a < 0 || b < a) throw Fail("shell_failed:${out.trim().take(200)}")
                step(app, "importing")
                return review(app, ImportProvider.parse(out.substring(a, b + 1)))
            } finally {
                // disconnect() thay vì close(): close() cố huỷ khoá RSA và in stack trace vô hại.
                try { adb.disconnect() } catch (_: Exception) {}
            }
        } finally {
            // Dev mode đang bật (hoặc vừa được bật trong lúc chạy) thì giữ nguyên.
            if (!DevController.wantOn(app)) {
                if (!prevWireless) DevController.putIfChanged(cr, DevController.ADB_WIFI, 0)
                if (!prevDev) DevController.putIfChanged(cr, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0)
            }
        }
    }

    /** Chờ Wireless debugging có cổng (tối đa ~20 giây); bật lại nếu hệ thống tự tắt. */
    private fun waitPort(app: Context): Int {
        val end = System.currentTimeMillis() + 20000
        while (System.currentTimeMillis() < end) {
            if (!DevController.isWirelessOn(app) && !AutoAllow.active) {
                DevController.putIfChanged(app.contentResolver, DevController.ADB_WIFI, 1)
                AutoAllow.watch(app, 15000)
            }
            val p = if (DevController.isWirelessOn(app)) NetInfo.adbPort(app, 2000) else -1
            if (p > 0) return p
            Thread.sleep(500)
        }
        throw Fail("no_port")
    }

    /** Nối adb tới chính máy. Chưa pair thì ném AdbPairingRequiredException để luồng gọi đi pair. */
    private fun connect(app: Context, port: Int): LocalAdb {
        if (!LocalAdb.paired(app)) throw AdbPairingRequiredException("not paired")
        val adb = LocalAdb(app)
        try {
            if (!adb.connect("127.0.0.1", port)) throw AdbPairingRequiredException("not authorised")
            return adb
        } catch (e: Exception) {
            try { adb.disconnect() } catch (_: Exception) {}
            throw e
        }
    }

    /** Chỉ pair lại khi máy đòi pair hoặc TLS bị từ chối (người dùng bấm "Forget"); lỗi khác thì không. */
    private fun needsPair(e: Throwable): Boolean {
        var t: Throwable? = e
        while (t != null) {
            if (t is AdbPairingRequiredException || t is SSLException) return true
            t = t.cause
        }
        return false
    }
}
