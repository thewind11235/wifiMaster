package com.wifimaster.wifi_master

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.SystemClock
import android.util.Log
import java.util.concurrent.Executors

/** Theo dõi kết nối Wi-Fi: vừa vào mạng là lưu lại ngay, rồi lấy vị trí hiện tại. */
object WifiMonitor {
    private const val TAG = "wifiMaster"
    val io = Executors.newSingleThreadExecutor()
    // Geocoder có thể treo nhiều giây, không để nó chặn việc đọc/ghi lịch sử.
    private val geo = Executors.newSingleThreadExecutor()
    @Volatile var current: String? = null
        private set
    @Volatile var hasInternet = true
        private set
    private var currentNetwork: Network? = null
    private var lastLost: Pair<String, Long>? = null
    private var speedAt = 0L
    private var callback: ConnectivityManager.NetworkCallback? = null

    fun hasLocation(ctx: Context) =
        ctx.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED

    @Synchronized
    fun start(context: Context) {
        val ctx = context.applicationContext
        if (callback != null || !hasLocation(ctx)) return
        val cb = if (Build.VERSION.SDK_INT >= 31) object : ConnectivityManager.NetworkCallback(FLAG_INCLUDE_LOCATION_INFO) {
            override fun onCapabilitiesChanged(n: Network, c: NetworkCapabilities) = seen(ctx, n, c)
            override fun onLost(n: Network) = lost(n)
        } else object : ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(n: Network, c: NetworkCapabilities) = seen(ctx, n, c)
            override fun onLost(n: Network) = lost(n)
        }
        // Bỏ yêu cầu INTERNET để bắt cả Wi-Fi không có mạng ra ngoài.
        val req = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build()
        ctx.getSystemService(ConnectivityManager::class.java).registerNetworkCallback(req, cb)
        callback = cb
    }

    @Suppress("DEPRECATION")
    private fun seen(ctx: Context, n: Network, c: NetworkCapabilities) {
        val info = (c.transportInfo as? WifiInfo)?.takeIf { cleanSsid(it.ssid) != null }
            ?: ctx.getSystemService(WifiManager::class.java).connectionInfo
        val ssid = cleanSsid(info?.ssid) ?: return
        synchronized(this) {
            hasInternet = c.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
            val t = SystemClock.elapsedRealtime()
            if (hasInternet && t - speedAt > 60_000 && c.linkDownstreamBandwidthKbps > 0) {
                speedAt = t
                io.execute { WifiStore.get(ctx).recordSpeed(ssid, c.linkDownstreamBandwidthKbps / 1000.0) }
            }
            if (ssid == current && n == currentNetwork) return
            current = ssid; currentNetwork = n
        }
        // Rớt rồi vào lại đúng mạng đó trong 2 phút = mạng chập chờn.
        val dropped = lastLost?.let { it.first == ssid && SystemClock.elapsedRealtime() - it.second < 120_000 } == true
        val security = if (Build.VERSION.SDK_INT >= 31) when (info?.currentSecurityType) {
            WifiInfo.SECURITY_TYPE_OPEN -> "OPEN"
            WifiInfo.SECURITY_TYPE_OWE -> "OWE"
            WifiInfo.SECURITY_TYPE_WEP -> "WEP"
            WifiInfo.SECURITY_TYPE_PSK -> "WPA2"
            WifiInfo.SECURITY_TYPE_SAE -> "WPA3"
            WifiInfo.SECURITY_TYPE_EAP -> "EAP"
            else -> null
        } else null
        io.execute {
            WifiStore.get(ctx).connected(ssid, security)
            WifiStore.get(ctx).countConnect(ssid, dropped)
            Pending.take(ctx, ssid)?.let { WifiStore.get(ctx).setPassword(ssid, it) }
            WifiStore.notifyChange()
        }
        locate(ctx, ssid)
    }

    private fun lost(n: Network) {
        synchronized(this) {
            if (n != currentNetwork) return
            current?.let { lastLost = it to SystemClock.elapsedRealtime() }
            current = null; currentNetwork = null
        }
        WifiStore.notifyChange()
    }

    fun cleanSsid(raw: String?): String? {
        if (raw.isNullOrEmpty() || raw == WifiManager.UNKNOWN_SSID) return null
        if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) return raw.substring(1, raw.length - 1)
        return raw
    }

    /** Các mạng máy đã lưu: tên -> loại bảo mật. Rỗng nếu Android không cho đọc. */
    @Suppress("DEPRECATION", "MissingPermission")
    fun saved(ctx: Context): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        for (c in ctx.getSystemService(WifiManager::class.java).configuredNetworks.orEmpty()) {
            val ssid = cleanSsid(c.SSID) ?: continue
            val km = c.allowedKeyManagement // chỉ số theo WifiConfiguration.KeyMgmt
            val sec = when {
                c.wepKeys.any { it != null } -> "WEP"
                km[1] || km[4] -> "WPA2"
                km[8] -> "WPA3"
                km[2] || km[3] || km[10] -> "EAP"
                km[9] -> "OWE"
                else -> "OPEN"
            }
            // Android lưu thành cặp OPEN+OWE / WPA2+WPA3: lấy loại gốc làm nhãn.
            if (ssid !in out || sec == "OPEN" || sec == "WPA2") out[ssid] = sec
        }
        return out
    }

    /** Lấy vị trí rồi gắn vào [ssid]; [done] nhận true nếu lấy được. */
    fun locate(ctx: Context, ssid: String, done: ((Boolean) -> Unit)? = null) {
        val lm = ctx.getSystemService(LocationManager::class.java)
        val provider = listOf("fused", LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
            .firstOrNull { lm.isProviderEnabled(it) }
        if (!hasLocation(ctx) || !lm.isLocationEnabled || provider == null) { done?.invoke(false); return }
        try {
            lm.getCurrentLocation(provider, null, geo) { fresh ->
                // Chỉ dùng vị trí cũ nếu mới trong vòng 2 phút, tránh gắn nhầm chỗ.
                val l = fresh ?: recent(lm)
                // Đã rời mạng trong lúc chờ thì vị trí không còn là của mạng này.
                if (l == null || current != ssid) { done?.invoke(false); return@getCurrentLocation }
                io.execute { WifiStore.get(ctx).locate(ssid, l, null); WifiStore.notifyChange() }
                done?.invoke(true)
                address(ctx, l)?.let { a ->
                    io.execute { WifiStore.get(ctx).locate(ssid, l, a); WifiStore.notifyChange() }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "locate failed", e); done?.invoke(false)
        }
    }

    /** Gắn vị trí hiện tại cho các mạng đã lưu vừa thấy khi quét (chưa cần kết nối). */
    fun locateSeen(ctx: Context, ssids: List<String>) = position(ctx) { l ->
        if (l == null || l.accuracy > 100) return@position // vị trí quá thô thì bỏ, lần quét sau thử lại
        geo.execute {
            val a = address(ctx, l)
            io.execute {
                ssids.forEach { WifiStore.get(ctx).locate(it, l, a) }
                WifiStore.notifyChange()
            }
        }
    }

    /** Vị trí hiện tại của máy, null nếu không lấy được. */
    fun position(ctx: Context, done: (Location?) -> Unit) {
        val lm = ctx.getSystemService(LocationManager::class.java)
        val provider = listOf("fused", LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
            .firstOrNull { lm.isProviderEnabled(it) }
        if (!hasLocation(ctx) || !lm.isLocationEnabled || provider == null) { done(null); return }
        recent(lm, 15)?.let { done(it); return }
        try { lm.getCurrentLocation(provider, null, geo) { done(it) } }
        catch (e: Exception) { Log.w(TAG, "position failed", e); done(null) }
    }

    /** Tra địa chỉ cho mạng đã có vị trí nhưng thiếu địa chỉ, rồi lưu lại. */
    fun findAddress(ctx: Context, ssid: String, lat: Double, lng: Double, done: (String?) -> Unit) = geo.execute {
        val a = address(ctx, Location("").apply { latitude = lat; longitude = lng })
        if (a != null) io.execute { WifiStore.get(ctx).setAddress(ssid, lat, lng, a); WifiStore.notifyChange() }
        done(a)
    }

    private fun recent(lm: LocationManager, seconds: Long = 120): Location? = try {
        lm.getProviders(true).mapNotNull { lm.getLastKnownLocation(it) }
            .filter { SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos < seconds * 1_000_000_000L }
            .maxByOrNull { it.elapsedRealtimeNanos }
    } catch (e: SecurityException) { null }

    @Suppress("DEPRECATION")
    private fun address(ctx: Context, l: Location): String? = try {
        Geocoder(ctx, Prefs.locale(ctx)).getFromLocation(l.latitude, l.longitude, 5)
            // Kết quả đầu có khi chỉ tới cấp thành phố: ưu tiên cái có tên đường, rồi cái dài nhất.
            ?.let { all -> all.firstOrNull { it.thoroughfare != null } ?: all.maxByOrNull { it.getAddressLine(0)?.length ?: 0 } }
            ?.getAddressLine(0)
    } catch (e: Exception) { null }
}

/** Mật khẩu vừa nhập: chỉ ghi vào lịch sử khi đã thật sự vào được mạng (tránh lưu mật khẩu sai). */
object Pending {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("pending", Context.MODE_PRIVATE)
    fun put(ctx: Context, ssid: String, pw: String) =
        prefs(ctx).edit().clear().putString("ssid", ssid).putString("pw", Vault.seal(pw)).apply()

    fun clear(ctx: Context) = prefs(ctx).edit().clear().apply()

    fun take(ctx: Context, ssid: String): String? {
        val p = prefs(ctx)
        if (p.getString("ssid", null) != ssid) return null
        val pw = p.getString("pw", null)?.let(Vault::open)
        p.edit().clear().apply()
        return pw
    }
}
