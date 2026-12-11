package com.wifimaster.wifi_master

import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.util.Log

/** Giữ app sống để lưu Wi-Fi mới ngay cả khi không mở giao diện. */
class MonitorService : Service() {
    companion object {
        fun enabled(ctx: Context) = prefs(ctx).getBoolean("monitor", true)
        fun setEnabled(ctx: Context, on: Boolean) {
            prefs(ctx).edit().putBoolean("monitor", on).apply()
            if (on) launch(ctx) else ctx.stopService(Intent(ctx, MonitorService::class.java))
        }

        /** Gọi khi app đang ở foreground (điều kiện của service loại location). */
        fun launch(ctx: Context) {
            if (!enabled(ctx) || !WifiMonitor.hasLocation(ctx)) return
            try { ctx.startForegroundService(Intent(ctx, MonitorService::class.java)) }
            catch (e: Exception) { Log.w("wifiMaster", "cannot start service", e) }
        }

        private fun prefs(ctx: Context) = ctx.getSharedPreferences("settings", MODE_PRIVATE)
    }

    override fun onDestroy() {
        SmartWifi.stop(this)
        super.onDestroy()
    }

    override fun onBind(i: Intent?): IBinder? = null

    override fun onStartCommand(i: Intent?, flags: Int, id: Int): Int {
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel("monitor", Prefs.localized(this).getString(R.string.channel_monitor), NotificationManager.IMPORTANCE_MIN)
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        val n = Notification.Builder(this, "monitor").setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(Prefs.localized(this).getString(R.string.monitor_title)).setContentIntent(open).setOngoing(true).build()
        try {
            startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } catch (e: Exception) { // hệ thống khởi động lại service khi app đang ở nền
            Log.w("wifiMaster", "cannot go foreground", e)
            stopSelf()
            return START_NOT_STICKY
        }
        WifiMonitor.start(this)
        SmartWifi.start(this)
        return START_STICKY
    }
}
