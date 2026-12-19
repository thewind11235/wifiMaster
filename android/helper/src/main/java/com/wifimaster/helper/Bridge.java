package com.wifimaster.helper;

import android.accessibilityservice.AccessibilityService;
import android.content.ContentProvider;
import android.content.ContentValues;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;

/**
 * Cầu nối gọi đồng bộ từ wifiMaster sang dịch vụ trợ năng (ContentResolver.call).
 * Chỉ app cùng chữ ký mới gọi được (quyền com.wifimaster.permission.HELPER, mức signature).
 */
public class Bridge extends ContentProvider {
    @Override public boolean onCreate() { return true; }

    @Override
    public Bundle call(String method, String arg, Bundle extras) {
        Bundle out = new Bundle();
        PairA11yService svc = PairA11yService.instance;
        out.putBoolean("connected", svc != null);
        if (svc == null) return out;
        switch (method) {
            case "scan": {
                PairA11yService.Found f = svc.scan();
                if (f != null) { out.putString("code", f.code); out.putInt("port", f.port); }
                break;
            }
            case "settingsVisible": out.putBoolean("v", svc.settingsVisible()); break;
            case "back": out.putBoolean("v", svc.performGlobalAction(AccessibilityService.GLOBAL_ACTION_BACK)); break;
            case "reset": svc.reset(); break;
            case "allowWifi": out.putBoolean("v", svc.allowWifiDebugging()); break;
            default: break; // "ping"
        }
        return out;
    }

    @Override public Cursor query(Uri u, String[] p, String s, String[] a, String o) { return null; }
    @Override public String getType(Uri u) { return null; }
    @Override public Uri insert(Uri u, ContentValues v) { return null; }
    @Override public int delete(Uri u, String s, String[] a) { return 0; }
    @Override public int update(Uri u, ContentValues v, String s, String[] a) { return 0; }
}
