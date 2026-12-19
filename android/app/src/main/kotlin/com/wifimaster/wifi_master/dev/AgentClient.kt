package com.wifimaster.wifi_master.dev

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Gọi adbt-agent trên máy tính cùng Wi-Fi (cổng 5558; xem DevSwitch/mac/adbt-agent).
 * Agent luôn lấy IP điện thoại từ địa chỉ người gửi. Gọi trên luồng phụ.
 */
object AgentClient {
    const val PORT = 5558

    /** Body JSON trả về, hoặc null nếu không gọi được. */
    fun post(host: String?, path: String, json: String, timeoutMs: Int): String? {
        if (host.isNullOrEmpty()) return null
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL("http://$host:$PORT$path").openConnection() as HttpURLConnection).apply {
                connectTimeout = timeoutMs
                readTimeout = maxOf(timeoutMs, 40000)
                requestMethod = "POST"
                doOutput = true
                setRequestProperty("Content-Type", "application/json")
            }
            conn.outputStream.use { it.write(json.toByteArray()) }
            val s = if (conn.responseCode < 400) conn.inputStream else conn.errorStream
            s?.bufferedReader()?.use { it.readText() } ?: ""
        } catch (_: Exception) {
            null
        } finally {
            conn?.disconnect()
        }
    }

    fun ok(body: String?) = try { body != null && JSONObject(body).optBoolean("ok", false) } catch (_: Exception) { false }

    fun msg(body: String?): String = try { JSONObject(body!!).optString("msg", body) } catch (_: Exception) { body ?: "" }

    fun lanBody(lanIp: String?) = if (lanIp == null) "{}" else JSONObject().put("lan_ip", lanIp).toString()
}
