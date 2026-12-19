package com.wifimaster.wifi_master.dev

import android.content.Context

/**
 * Tự bấm "Cho phép" ở hộp "Allow wireless debugging on this network?" của SystemUI, kèm tick
 * "Always allow on this network". Hộp này hiện khi bật Wireless debugging trên mạng chưa tin cậy;
 * bỏ lỡ nó thì hệ thống tắt Wireless debugging. Chỉ chạy một lúc ngắn, xong thì tắt dịch vụ trợ năng.
 */
object AutoAllow {
    @Volatile var active = false
        private set
    @Volatile private var until = 0L

    /** Theo dõi trong [ms] mili giây (gọi lại thì kéo dài thêm). */
    fun watch(c: Context, ms: Long) {
        if (!DevController.hasPermission(c)) return
        until = maxOf(until, System.currentTimeMillis() + ms)
        if (active) return
        val app = c.applicationContext
        if (!Helper.enable(app)) return // chưa cài module thì thôi
        active = true
        Thread({
            try {
                while (System.currentTimeMillis() < until) {
                    Thread.sleep(400)
                    // Đã bấm Cho phép: chờ chút xem còn hộp nào nữa không rồi thôi.
                    if (Helper.allowWifi(app)) until = minOf(until, System.currentTimeMillis() + 2000)
                }
            } finally {
                active = false
                if (!Helper.busy(app)) Helper.disable(app)
            }
        }, "auto-allow").start()
    }
}
