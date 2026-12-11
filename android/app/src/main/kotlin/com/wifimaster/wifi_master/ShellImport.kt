package com.wifimaster.wifi_master

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Binder
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/**
 * Đọc các Wi-Fi hệ thống đã lưu (kèm mật khẩu) bằng quyền shell. App thường không có quyền này
 * (shell có READ_WIFI_CREDENTIAL). Hai lối vào quyền shell:
 *  - [main]: chạy qua adb shell (app_process), xem tool/import_saved_wifi.sh.
 *  - [dumpViaShizuku]: chạy trong app, mượn quyền shell của Shizuku (không cần máy tính).
 */
object ShellDump {
    @JvmStatic
    fun main(args: Array<String>) {
        val out = dump(service("wifi"), android.os.Process.myUid())
        // Chỉ in số lượng, không in mật khẩu, khi chạy kiểm tra.
        if (args.firstOrNull() == "count") {
            val withPw = (0 until out.length()).count { !out.getJSONObject(it).isNull("p") }
            println("${out.length()} mạng, $withPw có mật khẩu")
        } else print(out)
    }

    /** Đọc Wi-Fi đã lưu qua Shizuku, chạy trong tiến trình app. Trả JSON như [main]. */
    fun dumpViaShizuku(): String {
        // Trong app, Android lọc API ẩn khỏi reflection; mở lại để thấy getPrivilegedConfiguredNetworks.
        org.lsposed.hiddenapibypass.HiddenApiBypass.addHiddenApiExemptions("L")
        return dump(rikka.shizuku.ShizukuBinderWrapper(service("wifi")), rikka.shizuku.Shizuku.getUid()).toString()
    }

    private fun service(name: String): IBinder =
        Class.forName("android.os.ServiceManager").getMethod("getService", String::class.java)
            .invoke(null, name) as IBinder

    /**
     * Gọi API ẩn getPrivilegedConfiguredNetworks qua [binder] và trả JSON các mạng.
     * [attrUid] là uid thực hiện lời gọi (shell=2000), phải khớp AttributionSource trên API 31+.
     */
    private fun dump(binder: IBinder, attrUid: Int): JSONArray {
        val svc = Class.forName("android.net.wifi.IWifiManager\$Stub").getMethod("asInterface", IBinder::class.java)
            .invoke(null, binder)
        val m = Class.forName("android.net.wifi.IWifiManager").methods
            .first { it.name == "getPrivilegedConfiguredNetworks" }
        val pkg = "com.android.shell"
        val strings = ArrayDeque(listOf<String?>(pkg, null))
        val slice = m.invoke(svc, *m.parameterTypes.map { t ->
            when (t) {
                String::class.java -> strings.removeFirst()
                Bundle::class.java -> Bundle().apply {
                    if (Build.VERSION.SDK_INT >= 31) putParcelable(
                        "EXTRA_PARAM_KEY_ATTRIBUTION_SOURCE",
                        android.content.AttributionSource.Builder(attrUid).setPackageName(pkg).build()
                    )
                }
                else -> error("unexpected parameter $t")
            }
        }.toTypedArray())
        val list = slice.javaClass.getMethod("getList").apply { isAccessible = true }.invoke(slice) as List<*>
        val out = JSONArray()
        for (c in list.filterNotNull()) {
            fun field(n: String) = c.javaClass.getField(n).get(c)
            val ssid = WifiMonitor.cleanSsid(field("SSID") as String?) ?: continue
            val wep = (field("wepKeys") as Array<*>).firstOrNull { it != null } as String?
            val pw = ((field("preSharedKey") as String?) ?: wep)?.removeSurrounding("\"")
                ?.takeIf { it.isNotEmpty() && it != "*" }
            val km = field("allowedKeyManagement") as java.util.BitSet // chỉ số theo WifiConfiguration.KeyMgmt
            val sec = when {
                wep != null -> "WEP"
                km[1] || km[4] -> "WPA2"
                km[8] -> "WPA3"
                km[2] || km[3] || km[10] -> "EAP"
                km[9] -> "OWE"
                else -> "OPEN"
            }
            out.put(JSONObject().put("s", ssid).put("t", sec).put("p", pw ?: JSONObject.NULL))
        }
        return out
    }
}

/** Nhận JSON của [ShellDump] qua `content write`. Chỉ uid shell được phép. */
class ImportProvider : ContentProvider() {
    override fun onCreate() = true

    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor {
        if (Binder.getCallingUid() != 2000) throw SecurityException("shell only")
        val (read, write) = ParcelFileDescriptor.createPipe()
        val ctx = context!!
        Thread {
            try {
                val text = ParcelFileDescriptor.AutoCloseInputStream(read).bufferedReader().use { it.readText() }
                importJson(ctx, text)
            } catch (e: Exception) {
                Log.e("wifiMaster", "import failed: ${e.javaClass.simpleName}") // không log nội dung
            }
        }.start()
        return write
    }

    override fun query(u: Uri, p: Array<String>?, s: String?, a: Array<String>?, o: String?) = null
    override fun getType(u: Uri) = null
    override fun insert(u: Uri, v: ContentValues?) = null
    override fun delete(u: Uri, s: String?, a: Array<String>?) = 0
    override fun update(u: Uri, v: ContentValues?, s: String?, a: Array<String>?) = 0

    companion object {
        /**
         * Gộp JSON của [ShellDump] và nạp vào kho; trả số mạng đã nạp. KHÔNG ghi log nội dung mật khẩu.
         * Gọi ngoài luồng [WifiMonitor.io] (hàm tự submit vào io rồi chờ).
         */
        fun importJson(ctx: Context, text: String): Int {
            val arr = JSONArray(text)
            // Một SSID có thể có nhiều cấu hình bảo mật: ưu tiên bản có mật khẩu.
            val items = LinkedHashMap<String, Triple<String, String, String?>>()
            for (i in 0 until arr.length()) arr.getJSONObject(i).run {
                val t = Triple(getString("s"), getString("t"), if (isNull("p")) null else getString("p"))
                val old = items[t.first]
                // Android lưu mạng mở/WPA2 thành cặp OPEN+OWE / WPA2+WPA3: lấy loại gốc làm nhãn.
                val pw = old?.third ?: t.third
                val base = old == null || (old.third == null && pw != null) ||
                    t.second in setOf("OPEN", "WPA2") && (t.third != null || pw == null)
                items[t.first] = Triple(t.first, if (base) t.second else old!!.second, pw)
            }
            WifiMonitor.io.submit { WifiStore.get(ctx).import(items.values.toList()) }.get()
            WifiStore.notifyChange()
            Log.i("wifiMaster", "imported ${items.size} networks")
            return items.size
        }
    }
}
