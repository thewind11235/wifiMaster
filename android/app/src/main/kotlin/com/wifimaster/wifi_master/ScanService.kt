package com.wifimaster.wifi_master

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import io.flutter.plugin.common.EventChannel

/**
 * Cầu nối trạng thái quét mật khẩu, tồn tại độc lập với giao diện: giữ tiến độ mới nhất + danh sách
 * đã tìm được + kết quả cuối, để khi mở lại app thì [state] cho UI gắn lại đúng chỗ. Đồng thời đẩy
 * sự kiện ra [sink] (EventChannel wifimaster/test) khi UI đang mở.
 */
object ScanBridge {
    private val main = Handler(Looper.getMainLooper())
    @Volatile var running = false; private set
    @Volatile var paused = false; private set
    private var last: Map<String, Any?>? = null            // progress gần nhất (để hiện thông báo + gắn lại)
    private val found = ArrayList<Map<String, Any?>>()
    private var results: List<Map<String, Any?>>? = null
    @Volatile private var startAt = 0L                      // lúc bắt đầu quét (cho thời gian + tốc độ)
    @Volatile private var tried = 0                         // tổng số mật khẩu đã thử (mọi mạng)
    @Volatile private var lastPw = ""                       // nhịp đếm: chỉ tăng [tried] khi đổi (ssid,pw)

    /** UI đang nghe (đặt bởi MainActivity khi Flutter lắng nghe wifimaster/test). */
    var sink: EventChannel.EventSink? = null
    /** Service đăng ký để cập nhật thông báo khi có tiến độ/đổi trạng thái. */
    var onUpdate: (() -> Unit)? = null

    fun onStart() {
        running = true; paused = false; last = null; results = null; found.clear()
        startAt = System.currentTimeMillis(); tried = 0; lastPw = ""
        onUpdate?.invoke()
    }

    fun progress(done: Int, total: Int, current: String, password: String, pwDone: Int, pwTotal: Int) {
        // Đếm mỗi mật khẩu thật sự thử (bỏ nhịp "vào mạng mới" có password rỗng), không đếm trùng.
        if (password.isNotEmpty()) {
            val key = "$current\u0000$password"
            if (key != lastPw) { tried++; lastPw = key }
        }
        val m = mapOf("type" to "progress", "done" to done, "total" to total,
            "current" to current, "password" to password, "pwDone" to pwDone, "pwTotal" to pwTotal)
        last = m
        main.post { sink?.success(m) }
        onUpdate?.invoke()
    }

    fun found(ssid: String, password: String) {
        val m = mapOf("type" to "found", "ssid" to ssid, "password" to password)
        found.add(m)
        main.post { sink?.success(m) }
    }

    fun done(res: List<PasswordTester.Result>) {
        running = false; paused = false
        val list = res.map {
            mapOf("ssid" to it.ssid, "password" to it.password,
                "status" to it.status.name.lowercase(), "message" to it.message)
        }
        results = list
        main.post { sink?.success(mapOf("type" to "done", "results" to list)) }
    }

    fun setPaused(p: Boolean) { paused = p; onUpdate?.invoke() }

    /** Tiến độ gần nhất (cho thông báo). */
    fun current(): Map<String, Any?>? = last

    /** Số mạng đã tìm được mật khẩu (cho thông báo). */
    fun foundCount(): Int = found.size

    /** Tổng số mật khẩu đã thử trong lần quét này (cho thống kê). */
    fun triedCount(): Int = tried

    /** Số giây đã trôi từ lúc bắt đầu quét (cho thống kê thời gian + tốc độ). */
    fun elapsedSec(): Long = if (startAt == 0L) 0 else (System.currentTimeMillis() - startAt) / 1000

    /** Toàn bộ trạng thái để UI gắn lại khi mở lại app. */
    fun state(): Map<String, Any?> = mapOf(
        "running" to running, "paused" to paused,
        "progress" to last, "found" to found.toList(), "results" to results,
    )
}

/**
 * Foreground service giữ tiến trình sống trong lúc quét mật khẩu (quét chạy trên luồng nền của
 * PasswordTester) và hiện THÔNG BÁO có nút Tạm dừng/Tiếp tục · Mạng kế · Dừng. Nhờ đó quét vẫn tiếp
 * tục khi tắt màn hình hay chuyển sang app khác. PasswordTester là singleton nên các nút điều khiển
 * tác động trực tiếp lên lần quét đang chạy.
 */
class ScanService : Service() {
    companion object {
        const val ACTION_START = "scan.start"
        const val ACTION_PAUSE = "scan.pause"
        const val ACTION_RESUME = "scan.resume"
        const val ACTION_NEXT = "scan.next"
        const val ACTION_PREV = "scan.prev"
        const val ACTION_STOP = "scan.stop"
        private const val CHANNEL = "scan_v3" // v3: IMPORTANCE_HIGH để tự bung bản mở rộng (đổi id mới)
        private const val NOTIF_ID = 2
        private const val TAG = "wifiMaster"
        private const val ACCENT = 0xFF0A6E63.toInt() // teal đậm (cùng họ màu icon app), chữ trắng đọc rõ

        fun start(ctx: Context, targets: List<String>?) {
            val i = Intent(ctx, ScanService::class.java).setAction(ACTION_START)
            if (targets != null) i.putStringArrayListExtra("targets", ArrayList(targets))
            try { ctx.startForegroundService(i) }
            catch (e: Exception) { Log.w(TAG, "cannot start ScanService", e) }
        }

        fun control(ctx: Context, action: String) {
            try { ctx.startService(Intent(ctx, ScanService::class.java).setAction(action)) }
            catch (e: Exception) { Log.w(TAG, "cannot send scan control", e) }
        }
    }

    override fun onBind(i: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ScanBridge.onUpdate = { refresh() }
    }

    override fun onDestroy() {
        ScanBridge.onUpdate = null
        super.onDestroy()
    }

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        Log.i(TAG, "ScanService action=${i?.action}")
        when (i?.action) {
            ACTION_PAUSE -> { PasswordTester.pause(); ScanBridge.setPaused(true) }
            ACTION_RESUME -> { PasswordTester.resume(); ScanBridge.setPaused(false) }
            ACTION_NEXT -> PasswordTester.skipNetwork()
            ACTION_PREV -> PasswordTester.previousNetwork()
            ACTION_STOP -> PasswordTester.cancel() // onDone của PasswordTester sẽ gọi stopSelf()
            else -> startScan(i?.getStringArrayListExtra("targets")) // ACTION_START
        }
        return START_NOT_STICKY
    }

    /** Vào foreground RỒI mới chạy quét, để lần quét gắn với vòng đời service (tiếp tục khi app đóng). */
    private fun startScan(targets: List<String>?) {
        createChannel()
        try {
            startForeground(NOTIF_ID, build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } catch (e: Exception) {
            Log.w(TAG, "cannot go foreground", e)
            stopSelf()
            return
        }
        Log.i(TAG, "ScanService foreground OK, starting scan targets=${targets?.size ?: -1}")
        ScanBridge.onStart()
        PasswordTester.run(
            applicationContext, targets,
            onProgress = { done, total, current, password, pwDone, pwTotal ->
                ScanBridge.progress(done, total, current, password, pwDone, pwTotal)
            },
            onFound = { ssid, password -> ScanBridge.found(ssid, password) },
            onDone = { results ->
                Log.i(TAG, "ScanService scan done (${results.size}) -> stopSelf")
                ScanBridge.done(results)
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            },
        )
    }

    private fun refresh() {
        if (!ScanBridge.running) return
        getSystemService(NotificationManager::class.java).notify(NOTIF_ID, build())
    }

    private fun createChannel() {
        // IMPORTANCE_DEFAULT để thông báo nổi bật hơn (đỡ bị MIUI gộp/thu gọn), nhưng tắt âm + rung
        // vì đây là tiến độ chạy nền cập nhật liên tục, không nên kêu.
        // IMPORTANCE_HIGH để thông báo tự bung bản mở rộng (có nút) khi kéo thanh xuống, nhưng tắt âm +
        // rung vì là tiến độ chạy nền cập nhật liên tục. setOnlyAlertOnce đảm bảo chỉ nổi 1 lần lúc đầu.
        val ch = NotificationChannel(CHANNEL, Prefs.localized(this).getString(R.string.channel_scan),
            NotificationManager.IMPORTANCE_HIGH)
        ch.setSound(null, null)
        ch.enableVibration(false)
        ch.setShowBadge(true)
        getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
    }

    /**
     * MIUI bỏ qua setColorized nên nền màu không áp dụng được với thông báo chuẩn. Dùng layout tự vẽ
     * (RemoteViews) để kiểm soát hoàn toàn màu/bố cục: nền teal, chữ trắng, thanh tiến độ, nút bấm.
     */
    private fun build(): Notification {
        val l = Prefs.localized(this)
        val p = ScanBridge.current()
        val paused = ScanBridge.paused
        val done = (p?.get("done") as? Int ?: 0)
        val total = (p?.get("total") as? Int ?: 0)
        val pwDone = (p?.get("pwDone") as? Int ?: 0)
        val pwTotal = (p?.get("pwTotal") as? Int ?: 0)
        val cur = p?.get("current") as? String ?: ""
        val curPw = p?.get("password") as? String ?: ""
        val foundN = ScanBridge.foundCount()
        val triedN = ScanBridge.triedCount()
        val elapsed = ScanBridge.elapsedSec()
        val timeStr = "%d:%02d".format(elapsed / 60, elapsed % 60)
        val speed = if (elapsed > 0) (triedN * 60L / elapsed).toInt() else 0

        val title = (if (paused) "⏸️ " else "📡 ") +
            (if (paused) l.getString(R.string.scan_paused) else l.getString(R.string.scan_title))
        val progressLine = if (total > 0) l.getString(R.string.scan_progress, done + 1, total, pwDone, pwTotal) else ""
        val subLine = when {
            cur.isNotEmpty() && progressLine.isNotEmpty() -> "$cur · $progressLine"
            progressLine.isNotEmpty() -> progressLine
            else -> l.getString(R.string.scan_title)
        }
        val indet = pwTotal <= 0
        val pMax = if (indet) 0 else pwTotal
        val pVal = if (indet) 0 else pwDone

        val small = RemoteViews(packageName, R.layout.notif_scan)
        small.setTextViewText(R.id.n_title, title)
        small.setTextViewText(R.id.n_sub, subLine)
        small.setProgressBar(R.id.n_progress, pMax, pVal, indet)
        small.setTextViewText(R.id.n_count, if (total > 0) "${done + 1}/$total" else "")

        val big = RemoteViews(packageName, R.layout.notif_scan_big)
        big.setTextViewText(R.id.n_title, title)
        big.setTextViewText(R.id.n_sub, subLine)
        big.setProgressBar(R.id.n_progress, pMax, pVal, indet)
        // Lưới thống kê: mạng x/y, mật khẩu của mạng này x/y, tổng đã thử, số tìm được, thời gian, tốc độ.
        big.setTextViewText(R.id.n_stat_net, l.getString(R.string.scan_stat_net, if (total > 0) done + 1 else 0, total))
        big.setTextViewText(R.id.n_stat_pw, l.getString(R.string.scan_stat_pw, pwDone, pwTotal))
        big.setTextViewText(R.id.n_stat_tried, l.getString(R.string.scan_stat_tried, triedN))
        big.setTextViewText(R.id.n_stat_found, l.getString(R.string.scan_stat_found, foundN))
        big.setTextViewText(R.id.n_stat_time, l.getString(R.string.scan_stat_time, timeStr))
        big.setTextViewText(R.id.n_stat_speed, l.getString(R.string.scan_stat_speed, speed))
        // Đang thử mật khẩu nào (ẩn khi chưa có / đang tạm dừng).
        if (curPw.isNotEmpty() && !paused) {
            big.setViewVisibility(R.id.n_trying, View.VISIBLE)
            big.setTextViewText(R.id.n_trying, l.getString(R.string.scan_trying, curPw))
        } else {
            big.setViewVisibility(R.id.n_trying, View.GONE)
        }
        if (foundN > 0) {
            big.setViewVisibility(R.id.n_found, View.VISIBLE)
            big.setTextViewText(R.id.n_found, "✓ " + l.getString(R.string.scan_found, foundN))
        } else {
            big.setViewVisibility(R.id.n_found, View.GONE)
        }
        if (paused) {
            big.setTextViewText(R.id.n_btn_pause, l.getString(R.string.scan_resume))
            big.setOnClickPendingIntent(R.id.n_btn_pause, servicePi(ACTION_RESUME, 11))
        } else {
            big.setTextViewText(R.id.n_btn_pause, l.getString(R.string.scan_pause))
            big.setOnClickPendingIntent(R.id.n_btn_pause, servicePi(ACTION_PAUSE, 11))
        }
        big.setTextViewText(R.id.n_btn_next, l.getString(R.string.scan_next))
        big.setOnClickPendingIntent(R.id.n_btn_next, servicePi(ACTION_NEXT, 12))
        big.setTextViewText(R.id.n_btn_stop, l.getString(R.string.scan_stop))
        big.setOnClickPendingIntent(R.id.n_btn_stop, servicePi(ACTION_STOP, 13))

        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat)
            .setColor(ACCENT)
            .setCustomContentView(small)
            .setCustomBigContentView(big)
            .setContentIntent(open)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .build()
    }

    private fun servicePi(act: String, code: Int): PendingIntent = PendingIntent.getService(
        this, code, Intent(this, ScanService::class.java).setAction(act),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    )
}
