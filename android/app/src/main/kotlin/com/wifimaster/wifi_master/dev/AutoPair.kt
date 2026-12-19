package com.wifimaster.wifi_master.dev

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import org.json.JSONObject

/**
 * Tự pair với Wireless debugging (module trợ năng đọc mã, không chạm tay):
 *  1. Bật dịch vụ trợ năng, chờ Wireless debugging ổn định.
 *  2. Mở Cài đặt → Wireless debugging → "Pair device with pairing code" (dịch vụ tự bấm).
 *  3. Đọc mã + cổng pair, pair NGAY khi hộp mã còn mở (đóng hộp là cổng pair đóng):
 *     [Target.COMPUTER] gửi sang adbt-agent trên máy tính; [Target.SELF] pair với 127.0.0.1 trong app.
 *  4. Lỗi tạm thì đóng hộp, chờ ổn định, thử lại một lần với mã mới. Xong thì Back về wifiMaster.
 * Viết lại từ AutoPair của DevSwitch.
 */
object AutoPair {
    enum class Target { COMPUTER, SELF }

    /** Trạng thái pair với máy tính cho giao diện: running | done | error | (rỗng). */
    const val PREF_STATE = "pair_state"
    const val PREF_CODE = "pair_code"
    /** Mã kết quả: xem [run]. */
    const val PREF_MSG = "pair_msg"

    @Volatile var active = false
        private set

    /** Pair với máy tính (chạy nền, kết quả trong prefs). */
    fun startComputer(c: Context) {
        if (active) return
        val app = c.applicationContext
        DevController.prefs(app).edit().putString(PREF_STATE, "running").putString(PREF_CODE, "")
            .putString(PREF_MSG, "").commit()
        Thread({
            val err = try { run(app, Target.COMPUTER) } catch (e: Exception) { "error:${e.message}" }
            DevController.prefs(app).edit().putString(PREF_STATE, if (err == null) "done" else "error")
                .putString(PREF_MSG, err ?: "paired").apply()
            if (err == null) {
                app.startForegroundService(Intent(app, DevService::class.java).setAction(DevService.ACTION_RECONNECT))
            }
        }, "auto-pair").start()
    }

    /**
     * Chạy luồng pair (chặn luồng gọi). Trả null khi thành công, hoặc mã lỗi:
     * no_module | a11y_fail | pair_timeout | no_pair_port | agent_not_found | pair_failed:<chi tiết>.
     */
    fun run(app: Context, target: Target): String? {
        if (!Helper.installed(app)) return "no_module"
        if (!Helper.enable(app)) return "a11y_fail"
        synchronized(this) { if (active) return "busy"; active = true }
        try {
            if (!Helper.waitConnected(app, 5000)) return "a11y_fail"
            // Vừa bật / vừa "Allow on this network" thì máy chủ adb Wi-Fi còn đang khởi động lại: mở hộp
            // mã lúc này là máy chủ pair bị đóng giữa chừng (protocol fault).
            waitWirelessStable(app)
            var err: String? = null
            for (attempt in 0 until 2) {
                if (attempt > 0) {
                    closeSettings(app)
                    waitWirelessStable(app)
                }
                val f = findCode(app) ?: return "pair_timeout"
                DevController.prefs(app).edit().putString(PREF_CODE, f.code).apply()
                err = send(app, target, f)
                if (err == null || !retryable(err)) break
                Log.i("wifiMaster", "pair failed, retrying: $err")
            }
            return err
        } finally {
            active = false
            backToApp(app)
            if (!Helper.busy(app)) Helper.disable(app)
        }
    }

    private fun retryable(err: String): Boolean {
        if (!err.startsWith("pair_failed") && err != "no_pair_port") return false
        val m = err.lowercase()
        return err == "no_pair_port" || listOf(
            "protocol fault", "failed to connect", "connection refused", "no route", "dropped",
            "wrong password", "closed", "reset", "timeout", "eof", "handshake",
        ).any { it in m }
    }

    /** Gửi mã + cổng pair. Trả null khi thành công, hoặc mã lỗi. */
    private fun send(app: Context, target: Target, f: Helper.Found): String? {
        val pairPort = if (f.port > 0) f.port else NetInfo.pairPort(app, 5000)
        if (pairPort <= 0) return "no_pair_port"
        return when (target) {
            Target.SELF -> try {
                // Không gọi close(): thư viện cố huỷ khoá RSA và in stack trace vô hại; chỉ pair, không giữ kết nối.
                if (LocalAdb(app).pair("127.0.0.1", pairPort, f.code)) { LocalAdb.setPaired(app, true); null }
                else "pair_failed:"
            } catch (e: Exception) {
                Log.w("wifiMaster", "self pair failed", e)
                "pair_failed:${e.message ?: e.javaClass.simpleName}"
            }
            Target.COMPUTER -> {
                val connectPort = NetInfo.adbPort(app, 3000)
                val json = JSONObject().put("pair_port", pairPort).put("code", f.code).put("port", connectPort)
                val prefs = DevController.prefs(app)
                val host = NetInfo.findAgent(app, 4000) ?: prefs.getString(DevController.PREF_AGENT, "")
                if (host.isNullOrEmpty()) return "agent_not_found"
                val body = AgentClient.post(host, "/pair", json.toString(), 35000) ?: return "agent_not_found"
                prefs.edit().putString(DevController.PREF_AGENT, host).apply()
                if (AgentClient.ok(body)) null else "pair_failed:${AgentClient.msg(body)}"
            }
        }
    }

    /** Chờ (tối đa 10 giây) tới khi Wireless debugging bật, có cổng adb và hai lần hỏi mDNS ra cùng cổng. */
    fun waitWirelessStable(app: Context) {
        val end = System.currentTimeMillis() + 10000
        var last = -2
        while (System.currentTimeMillis() < end) {
            val p = if (DevController.isWirelessOn(app) && !AutoAllow.active) NetInfo.adbPort(app, 1200) else -1
            if (p > 0 && p == last) return
            last = p
            Thread.sleep(if (p > 0) 500 else 300)
        }
    }

    /** Bấm Back đóng các hộp của Cài đặt (hộp mã / hộp báo lỗi pair). */
    private fun closeSettings(app: Context) {
        var i = 0
        while (i++ < 6 && Helper.settingsVisible(app)) { Helper.back(app); Thread.sleep(600) }
        Helper.reset(app)
    }

    /** Mở Cài đặt, để dịch vụ trợ năng đi tới hộp mã; trả về mã + cổng, hoặc null nếu quá giờ (45 giây). */
    private fun findCode(app: Context): Helper.Found? {
        openSettings(app)
        val end = System.currentTimeMillis() + 45000
        var reopens = 0
        var seen = System.currentTimeMillis()
        while (System.currentTimeMillis() < end) {
            Thread.sleep(350)
            // Phòng hờ: Wireless debugging bị tắt giữa chừng thì bật lại.
            if (!DevController.isWirelessOn(app)) {
                try { Settings.Global.putInt(app.contentResolver, DevController.ADB_WIFI, 1) } catch (_: Exception) {}
            }
            if (Helper.settingsVisible(app)) seen = System.currentTimeMillis()
            else if (System.currentTimeMillis() - seen > 4000 && reopens < 2) {
                reopens++; seen = System.currentTimeMillis(); openSettings(app) // Cài đặt bị đóng / crash
            }
            Helper.scan(app)?.let { return it }
        }
        return null
    }

    /** Mở Developer options, cuộn tới Wireless debugging; làm mới hẳn task Cài đặt cũ. */
    private fun openSettings(app: Context) {
        val args = Bundle().apply { putString(":settings:fragment_args_key", "toggle_adb_wireless") }
        val i = Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
            .putExtra(":settings:fragment_args_key", "toggle_adb_wireless")
            .putExtra(":settings:show_fragment_args", args)
        try { app.startActivity(i) } catch (_: Exception) {}
    }

    /**
     * HyperOS chặn app tự mở màn hình từ nền, nên đóng Cài đặt bằng phím Back (như người dùng bấm):
     * Cài đặt đóng hết thì wifiMaster hiện lại. Dự phòng: đưa task wifiMaster lên trước.
     */
    private fun backToApp(app: Context) {
        // Pair với chính máy xong rất nhanh: hộp mã đang đóng dở thì có lúc không thấy cửa sổ Cài đặt nào.
        // Chỉ dừng khi ba lần liền không thấy Cài đặt; tối đa ~8 giây.
        val end = System.currentTimeMillis() + 8000
        var misses = 0
        var backs = 0
        while (misses < 3 && backs < 8 && System.currentTimeMillis() < end) {
            if (Helper.settingsVisible(app)) {
                misses = 0; backs++
                Helper.back(app)
                Thread.sleep(700)
            } else {
                misses++
                Thread.sleep(300)
            }
        }
        Log.i("wifiMaster", "back to app after $backs back press(es)")
        try {
            app.packageManager.getLaunchIntentForPackage(app.packageName)?.let {
                app.startActivity(it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED))
            }
        } catch (_: Exception) {}
    }
}
