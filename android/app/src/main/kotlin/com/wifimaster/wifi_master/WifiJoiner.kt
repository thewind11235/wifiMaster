package com.wifimaster.wifi_master

import android.content.Context
import android.net.wifi.SupplicantState
import android.net.wifi.WifiConfiguration
import android.net.wifi.WifiManager
import android.os.SystemClock
import android.util.Log

/**
 * Kết nối thẳng tới Wi-Fi bằng API cũ (app đặt targetSdk=28), không cần bảng xác nhận của hệ thống.
 * Chỉ làm được với mạng mở và WPA/WPA2 (PSK). WPA3/OWE/WEP/EAP, máy chặn addNetwork,
 * hoặc Wi-Fi đang tắt -> trả "manual" để phía trên dùng bảng xác nhận của hệ thống.
 */
object WifiJoiner {
    private const val TAG = "wifiMaster"
    private const val TIMEOUT_MS = 15_000L

    /** "joined" (đã vào mạng) | "wrong" (sai mật khẩu / không vào được) | "manual" (phải nhờ hệ thống). */
    @Suppress("DEPRECATION")
    fun join(ctx: Context, ssid: String, security: String, password: String): String {
        val psk = when (security) {
            "OPEN" -> false
            "WPA", "WPA2" -> true
            else -> return "manual" // WPA3/OWE/WEP/EAP: để hệ thống lo
        }
        if (psk && password.isEmpty()) return "manual"

        val wm = ctx.getSystemService(WifiManager::class.java) ?: return "manual"
        if (!wm.isWifiEnabled) return "manual"

        val cfg = WifiConfiguration().apply {
            SSID = "\"$ssid\""
            if (psk) {
                preSharedKey = "\"$password\""
                allowedKeyManagement.set(WifiConfiguration.KeyMgmt.WPA_PSK)
                allowedGroupCiphers.set(WifiConfiguration.GroupCipher.CCMP)
                allowedGroupCiphers.set(WifiConfiguration.GroupCipher.TKIP)
                allowedPairwiseCiphers.set(WifiConfiguration.PairwiseCipher.CCMP)
                allowedPairwiseCiphers.set(WifiConfiguration.PairwiseCipher.TKIP)
                allowedProtocols.set(WifiConfiguration.Protocol.RSN)
                allowedProtocols.set(WifiConfiguration.Protocol.WPA)
            } else {
                allowedKeyManagement.set(WifiConfiguration.KeyMgmt.NONE)
            }
        }

        // Dọn cấu hình cũ của chính app cho SSID này để không tạo bản trùng.
        runCatching {
            wm.configuredNetworks?.filter { it.SSID == "\"$ssid\"" }?.forEach { wm.removeNetwork(it.networkId) }
        }

        val netId = try {
            wm.addNetwork(cfg)
        } catch (e: Exception) {
            Log.w(TAG, "addNetwork denied: ${e.javaClass.simpleName}")
            return "manual"
        }
        if (netId < 0) return "manual"

        val joined = try {
            wm.disconnect()
            if (!wm.enableNetwork(netId, true)) { wm.removeNetwork(netId); return "manual" }
            wm.reconnect()
            awaitConnected(wm, ssid, netId)
        } catch (e: Exception) {
            Log.w(TAG, "join: ${e.javaClass.simpleName}")
            false
        }

        if (!joined) {
            // Sai mật khẩu hoặc không vào được: gỡ cấu hình tạm để không kẹt máy.
            runCatching { wm.removeNetwork(netId) }
            return "wrong"
        }
        return "joined"
    }

    /** Chờ supplicant hoàn tất đúng mạng vừa bật. */
    @Suppress("DEPRECATION")
    private fun awaitConnected(wm: WifiManager, ssid: String, netId: Int): Boolean {
        val deadline = SystemClock.elapsedRealtime() + TIMEOUT_MS
        while (SystemClock.elapsedRealtime() < deadline) {
            val info = wm.connectionInfo
            if (info != null && info.supplicantState == SupplicantState.COMPLETED &&
                (info.networkId == netId || info.ssid?.trim('"') == ssid)
            ) {
                return true
            }
            Thread.sleep(400)
        }
        return false
    }
}
