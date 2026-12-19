package com.wifimaster.wifi_master.dev

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentSender
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.widget.Toast
import com.wifimaster.wifi_master.Prefs
import com.wifimaster.wifi_master.R

/**
 * Module trợ năng = app phụ com.wifimaster.helper, đóng gói sẵn trong assets/helper.apk.
 * Tách riêng để gỡ hẳn được khi dùng app ngân hàng (ngân hàng chặn máy có app trợ năng cài ngoài
 * CH Play, kể cả khi dịch vụ đang tắt). wifiMaster tự cài / gỡ (người dùng xác nhận), bật / tắt dịch vụ
 * bằng WRITE_SECURE_SETTINGS (chỉ khi đang cần) và gọi nó qua ContentProvider "bridge".
 */
object Helper {
    const val PKG = "com.wifimaster.helper"
    private const val SERVICE = "$PKG/$PKG.PairA11yService"
    private val BRIDGE = Uri.parse("content://$PKG.bridge")

    /** Kết quả một lần quét hộp mã pair. */
    data class Found(val code: String, val port: Int)

    // ---------- Cài / gỡ module ----------

    fun installed(c: Context) = try { c.packageManager.getPackageInfo(PKG, 0); true }
    catch (_: PackageManager.NameNotFoundException) { false }

    /**
     * Cài module từ assets (Android hỏi xác nhận). Trả false nếu còn thiếu quyền "cài app không rõ nguồn":
     * khi đó mở màn hình cho phép để người dùng bật rồi bấm lại.
     */
    fun install(c: Context): Boolean {
        val app = c.applicationContext
        if (!app.packageManager.canRequestPackageInstalls()) {
            app.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${app.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            return false
        }
        Thread({
            try {
                val pi = app.packageManager.packageInstaller
                val sp = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                sp.setAppPackageName(PKG)
                val id = pi.createSession(sp)
                pi.openSession(id).use { s ->
                    app.assets.open("helper.apk").use { input ->
                        s.openWrite("helper.apk", 0, -1).use { out ->
                            input.copyTo(out, 65536)
                            s.fsync(out)
                        }
                    }
                    s.commit(resultSender(app, 1))
                }
            } catch (e: Exception) {
                toast(app, app.text(R.string.dev_error, e.message ?: e.javaClass.simpleName))
            }
        }, "helper-install").start()
        return true
    }

    /** Gỡ module (Android hỏi xác nhận). Tắt dịch vụ trước. */
    fun uninstall(c: Context) {
        val app = c.applicationContext
        disable(app)
        try {
            app.packageManager.packageInstaller.uninstall(PKG, resultSender(app, 2))
        } catch (e: Exception) {
            toast(app, app.text(R.string.dev_error, e.message ?: e.javaClass.simpleName))
        }
    }

    // Intent chỉ đích danh component: PendingIntent mutable mà không chỉ định thì không nhận được kết quả.
    private fun resultSender(app: Context, req: Int): IntentSender =
        PendingIntent.getBroadcast(
            app, req, Intent(app, HelperResult::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
        ).intentSender

    fun toast(c: Context, msg: String) {
        Handler(Looper.getMainLooper()).post { Toast.makeText(c, msg, Toast.LENGTH_LONG).show() }
    }

    // ---------- Bật / tắt dịch vụ (WRITE_SECURE_SETTINGS) ----------

    /** Dịch vụ còn đang được dùng thì chưa tắt. */
    fun busy(c: Context) = AutoPair.active || AutoAllow.active || SelfShell.active || DevController.wantOn(c)

    fun enabled(c: Context): Boolean {
        val cur = Settings.Secure.getString(c.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
        return SERVICE in cur.split(':')
    }

    /** Bật dịch vụ của module. false nếu chưa cài module hoặc chưa có quyền. */
    fun enable(c: Context): Boolean {
        if (!DevController.hasPermission(c) || !installed(c)) return false
        return try {
            val cr = c.contentResolver
            val cur = Settings.Secure.getString(cr, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
            if (SERVICE !in cur.split(':')) {
                Settings.Secure.putString(
                    cr, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, if (cur.isEmpty()) SERVICE else "$cur:$SERVICE"
                )
            }
            Settings.Secure.putInt(cr, Settings.Secure.ACCESSIBILITY_ENABLED, 1)
            true
        } catch (e: Exception) {
            Log.w("wifiMaster", "cannot enable helper", e); false
        }
    }

    /** Tắt dịch vụ, giữ nguyên các dịch vụ trợ năng khác của người dùng. */
    fun disable(c: Context) {
        if (!DevController.hasPermission(c)) return
        try {
            val cr = c.contentResolver
            val cur = Settings.Secure.getString(cr, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            if (cur.isNullOrEmpty()) return
            val rest = cur.split(':').filter { it.isNotEmpty() && it != SERVICE }.joinToString(":")
            if (rest == cur) return
            Settings.Secure.putString(cr, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES, rest)
            if (rest.isEmpty()) Settings.Secure.putInt(cr, Settings.Secure.ACCESSIBILITY_ENABLED, 0)
        } catch (_: Exception) {}
    }

    // ---------- Gọi sang dịch vụ ----------

    private fun call(c: Context, method: String): Bundle? =
        try { c.contentResolver.call(BRIDGE, method, null, null) } catch (_: Exception) { null }

    private fun flag(c: Context, method: String) = call(c, method)?.getBoolean("v") == true

    /** Dịch vụ đã được hệ thống gắn chưa. */
    fun connected(c: Context) = call(c, "ping")?.getBoolean("connected") == true

    fun waitConnected(c: Context, ms: Long): Boolean {
        val end = System.currentTimeMillis() + ms
        while (System.currentTimeMillis() < end) {
            if (connected(c)) return true
            Thread.sleep(200)
        }
        return connected(c)
    }

    fun scan(c: Context): Found? {
        val b = call(c, "scan") ?: return null
        val code = b.getString("code") ?: return null
        return Found(code, b.getInt("port", -1))
    }

    fun settingsVisible(c: Context) = flag(c, "settingsVisible")
    fun back(c: Context) = flag(c, "back")
    fun reset(c: Context) { call(c, "reset") }
    fun allowWifi(c: Context) = flag(c, "allowWifi")
}

/** Chuỗi theo ngôn ngữ đã chọn trong app. */
internal fun Context.text(id: Int, vararg args: Any): String = Prefs.localized(this).getString(id, *args)

/** Nhận kết quả cài / gỡ module: cần người dùng xác nhận thì mở màn hình xác nhận của hệ thống. */
class HelperResult : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val st = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (st == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            @Suppress("DEPRECATION")
            val confirm = i.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
            if (confirm != null) c.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return
        }
        val installed = Helper.installed(c)
        when (st) {
            PackageInstaller.STATUS_SUCCESS -> {
                if (installed && DevController.wantOn(c)) Helper.enable(c)
                Helper.toast(c, c.text(if (installed) R.string.dev_module_installed else R.string.dev_module_removed))
            }
            PackageInstaller.STATUS_FAILURE_ABORTED -> {}
            else -> Helper.toast(
                c, c.text(R.string.dev_error, i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: st.toString())
            )
        }
    }
}
