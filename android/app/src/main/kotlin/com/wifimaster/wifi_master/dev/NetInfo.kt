package com.wifimaster.wifi_master.dev

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import java.net.Inet4Address
import java.net.InetSocketAddress
import java.net.NetworkInterface
import java.net.Socket
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference

/** Mạng: Wi-Fi, cổng Wireless debugging (đổi mỗi lần bật), tìm adbt-agent qua mDNS. Gọi ngoài main thread. */
object NetInfo {
    fun onWifi(c: Context): Boolean = try {
        val cm = c.getSystemService(ConnectivityManager::class.java)
        @Suppress("DEPRECATION")
        (listOf(cm.activeNetwork) + cm.allNetworks.toList()).any {
            cm.getNetworkCapabilities(it)?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        }
    } catch (_: Exception) { false }

    /** IP Wi-Fi/LAN (192.168.x, 10.x, 172.16-31.x), ưu tiên wlan*. */
    fun wifiIp(): String? = try {
        var best: String? = null
        for (ni in NetworkInterface.getNetworkInterfaces().toList()) {
            if (!ni.isUp || ni.isLoopback) continue
            for (a in ni.inetAddresses.toList()) {
                if (a is Inet4Address && a.isSiteLocalAddress) {
                    if (ni.name.startsWith("wlan")) return a.hostAddress
                    if (best == null) best = a.hostAddress
                }
            }
        }
        best
    } catch (_: Exception) { null }

    private fun ownAddresses(): Set<String> = try {
        NetworkInterface.getNetworkInterfaces().toList()
            .flatMap { it.inetAddresses.toList() }.mapNotNull { it.hostAddress }.toSet()
    } catch (_: Exception) { emptySet() }

    fun isOpen(port: Int): Boolean = try {
        Socket().use { it.connect(InetSocketAddress("127.0.0.1", port), 400) }; true
    } catch (_: Exception) { false }

    /** Cổng adb TLS hiện tại, hoặc -1. Chặn tối đa [timeoutMs]. */
    fun adbPort(c: Context, timeoutMs: Long): Int {
        val p = propPort()
        if (p > 0 && isOpen(p)) return p
        return nsdPort(c, "_adb-tls-connect._tcp", timeoutMs)
    }

    /** Cổng pair (chỉ có khi hộp "Pair device with pairing code" đang mở), hoặc -1. */
    fun pairPort(c: Context, timeoutMs: Long) = nsdPort(c, "_adb-tls-pairing._tcp", timeoutMs)

    private fun propPort(): Int = try {
        val v = Class.forName("android.os.SystemProperties").getMethod("get", String::class.java, String::class.java)
            .invoke(null, "service.adb.tls.port", "") as String?
        v?.trim()?.toIntOrNull() ?: -1
    } catch (_: Throwable) { -1 }

    /**
     * Dò mDNS [type] rồi resolve lần lượt từng dịch vụ (NsdManager chỉ cho resolve một cái một lúc).
     * [accept] trả true khi đã có kết quả (dừng sớm).
     */
    @Suppress("DEPRECATION")
    private fun discover(c: Context, type: String, timeoutMs: Long, accept: (NsdServiceInfo) -> Boolean) {
        val nsd = c.getSystemService(NsdManager::class.java)
        val done = CountDownLatch(1)
        val queue = ArrayDeque<NsdServiceInfo>()
        var resolving = false
        lateinit var next: () -> Unit
        next = next@{
            val info = synchronized(queue) {
                if (resolving || queue.isEmpty()) return@next
                resolving = true
                queue.removeFirst()
            }
            nsd.resolveService(info, object : NsdManager.ResolveListener {
                override fun onResolveFailed(si: NsdServiceInfo, err: Int) {
                    synchronized(queue) { resolving = false }; next()
                }
                override fun onServiceResolved(si: NsdServiceInfo) {
                    if (accept(si)) done.countDown()
                    synchronized(queue) { resolving = false }; next()
                }
            })
        }
        val dl = object : NsdManager.DiscoveryListener {
            override fun onStartDiscoveryFailed(t: String, e: Int) { done.countDown() }
            override fun onStopDiscoveryFailed(t: String, e: Int) {}
            override fun onDiscoveryStarted(t: String) {}
            override fun onDiscoveryStopped(t: String) {}
            override fun onServiceLost(si: NsdServiceInfo) {}
            override fun onServiceFound(si: NsdServiceInfo) { synchronized(queue) { queue.add(si) }; next() }
        }
        try {
            nsd.discoverServices(type, NsdManager.PROTOCOL_DNS_SD, dl)
            done.await(timeoutMs, TimeUnit.MILLISECONDS)
        } catch (_: Exception) {
        } finally {
            try { nsd.stopServiceDiscovery(dl) } catch (_: Exception) {}
        }
    }

    /** Cổng của dịch vụ [type] mà chính máy này quảng bá (bỏ bản cũ trong bộ đệm mDNS có cổng đã đóng). */
    private fun nsdPort(c: Context, type: String, timeoutMs: Long): Int {
        val own = ownAddresses()
        val result = AtomicInteger(-1)
        val fallback = AtomicInteger(-1)
        discover(c, type, timeoutMs) { si ->
            @Suppress("DEPRECATION")
            val host = si.host?.hostAddress ?: ""
            when {
                !isOpen(si.port) -> false
                host in own || host.startsWith("127.") -> { result.set(si.port); true }
                else -> { fallback.compareAndSet(-1, si.port); false }
            }
        }
        return if (result.get() > 0) result.get() else fallback.get()
    }

    /** IPv4 của máy tính chạy adbt-agent (mDNS _adbt._tcp) trong cùng Wi-Fi, hoặc null. */
    fun findAgent(c: Context, timeoutMs: Long): String? {
        val own = ownAddresses()
        val result = AtomicReference<String?>()
        discover(c, "_adbt._tcp", timeoutMs) { si ->
            @Suppress("DEPRECATION")
            val h = si.host
            if (h is Inet4Address && h.hostAddress !in own) { result.compareAndSet(null, h.hostAddress); true } else false
        }
        return result.get()
    }
}
