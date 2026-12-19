package com.wifimaster.helper;

import android.accessibilityservice.AccessibilityService;
import android.content.Context;
import android.content.res.Resources;
import android.provider.Settings;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import java.util.ArrayList;
import java.util.List;

/**
 * Dịch vụ trợ năng của module wifiMaster (app phụ, gỡ được khi dùng app ngân hàng). Viết lại từ
 * module của DevSwitch. wifiMaster bật nó (WRITE_SECURE_SETTINGS) chỉ khi cần (đang pair, Dev mode
 * đang bật, đang chạy lệnh shell) rồi tắt, và điều khiển qua {@link Bridge}:
 *  - Tự pair: bấm "Wireless debugging" → "Pair device with pairing code", đọc mã 6 số (id pairing_code)
 *    và cổng (id ip_addr) để wifiMaster pair (với máy tính hoặc với chính máy); bấm Back để quay về.
 *  - Tự bấm Install ở hộp "Install via USB" (HyperOS) và Allow ở hộp "Allow wireless debugging".
 */
public class PairA11yService extends AccessibilityService {
    static final String SETTINGS = "com.android.settings";
    static final String SYSUI = "com.android.systemui";
    static final String SEC = "com.miui.securitycenter";
    static volatile PairA11yService instance;

    /** Kết quả một lần quét. */
    static final class Found {
        final String code; final int port;
        Found(String code, int port) { this.code = code; this.port = port; }
    }

    private long lastClick, pairClickAt;
    /** Vị trí mục định chạm ở lần quét trước: chỉ chạm khi nó đã đứng yên (danh sách hết cuộn). */
    private final android.graphics.Rect lastRect = new android.graphics.Rect();
    private String wirelessTitle, pairTitle, pairSummary, wifiTitle, wifiAlways, usbDesc, usbDeny;
    private long installClickAt;

    @Override
    protected void onServiceConnected() {
        instance = this;
        wirelessTitle = settingsString("enable_adb_wireless", "Wireless debugging");
        pairTitle = settingsString("adb_pair_method_code_title", "Pair device with pairing code");
        pairSummary = settingsString("adb_pair_method_code_summary", "Pair new devices using six digit code");
        wifiTitle = pkgString(SYSUI, "wifi_debugging_title", "Allow wireless debugging on this network?");
        wifiAlways = pkgString(SYSUI, "wifi_debugging_always", "Always allow on this network");
        usbDesc = pkgString(SEC, "usb_install_desc", "Install this app via USB?");
        usbDeny = pkgString(SEC, "button_text_deny", "Deny");
    }


    @Override public void onAccessibilityEvent(AccessibilityEvent e) {
        CharSequence p = e.getPackageName();
        if (p == null) return;
        if (SEC.contentEquals(p)) allowUsbInstall();
        else if (SYSUI.contentEquals(p)) allowWifiDebugging();
    }

    /**
     * HyperOS hỏi "Install via USB" (nút Deny đếm ngược 10 giây, hết giờ là huỷ cài) mỗi lần
     * adb install: đang bật Dev mode thì bấm Install. Nhận hộp theo id desc + câu hỏi của chính
     * app Security; nút Install là nút không phải Deny (HyperOS để Install ở button2).
     */
    boolean allowUsbInstall() {
        if (System.currentTimeMillis() - installClickAt < 1500) return false;
        if (!adbOn()) return false; // Dev mode tắt thì cũng tắt dịch vụ; phòng hờ
        for (AccessibilityNodeInfo root : rootsOf(SEC)) {
            String desc = textOf(root, SEC + ":id/desc");
            if (desc == null || !desc.trim().equals(usbDesc.trim())) continue;
            for (String id : new String[]{"android:id/button2", "android:id/button1", "android:id/button3"}) {
                AccessibilityNodeInfo b = first(root, id);
                if (b == null || b.getText() == null) continue;
                String t = b.getText().toString();
                if (t.startsWith(usbDeny) || t.matches(".*\\(\\d+\\).*")) continue; // Deny (10)
                if (b.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    installClickAt = System.currentTimeMillis();
                    android.util.Log.i("WMHelper", "allowed USB install: " + t);
                    return true;
                }
            }
        }
        return false;
    }
    @Override public void onInterrupt() { }

    @Override
    public boolean onUnbind(android.content.Intent i) {
        instance = null;
        return super.onUnbind(i);
    }

    /** Chuỗi đã dịch của Cài đặt (để chạy với mọi ngôn ngữ máy), không có thì dùng tiếng Anh. */
    private String settingsString(String name, String fallback) { return pkgString(SETTINGS, name, fallback); }

    private String pkgString(String pkg, String name, String fallback) {
        try {
            Resources r = getPackageManager().getResourcesForApplication(pkg);
            int id = r.getIdentifier(name, "string", pkg);
            if (id != 0) return r.getString(id);
        } catch (Exception ignored) { }
        return fallback;
    }

    /**
     * Quét các cửa sổ Cài đặt: có mã thì trả về; chưa có thì bấm bước tiếp theo để mở hộp mã.
     * Gọi lặp lại từ AutoPair.
     */
    Found scan() {
        android.util.Log.i("WMHelper", "scan roots=" + settingsRoots().size());
        for (AccessibilityNodeInfo root : settingsRoots()) {
            String code = textOf(root, SETTINGS + ":id/pairing_code");
            if (code != null) {
                code = code.replaceAll("\\D", "");
                if (code.length() == 6) return new Found(code, portOf(textOf(root, SETTINGS + ":id/ip_addr")));
            }
        }
        if (System.currentTimeMillis() - lastClick < 1200) return null;
        // Hộp mã đã mở (chưa kịp hiện số) thì chờ, đừng bấm mở thêm hộp nữa.
        for (AccessibilityNodeInfo root : settingsRoots()) {
            if (has(root, SETTINGS + ":id/pairing_code") || has(root, SETTINGS + ":id/ip_addr")
                    || has(root, SETTINGS + ":id/alertTitle")) return null;
        }
        for (AccessibilityNodeInfo root : settingsRoots()) {
            AccessibilityNodeInfo n = findText(root, pairTitle);
            if (n == null) n = findText(root, pairSummary);
            if (n != null) {
                // Vừa bấm thì cho hộp mã vài giây để hiện ra trước khi thử lại.
                if (System.currentTimeMillis() - pairClickAt < 6000) return null;
                if (stable(n)) {
                    android.util.Log.i("WMHelper", "click pair item");
                    click(n);
                    pairClickAt = System.currentTimeMillis();
                }
                return null;
            }
            // Đang ở trang Wireless debugging nhưng mục pair bị khuất: cuộn xuống.
            if (findTitle(root, wirelessTitle, SETTINGS + ":id/action_bar_title") != null) {
                AccessibilityNodeInfo list = scrollable(root);
                if (list != null) { list.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD); lastClick = System.currentTimeMillis() - 1500; }
                return null;
            }
            // Ở Developer options: mở Wireless debugging (bấm vào dòng chữ, không phải công tắc).
            // Trên HyperOS cả dòng này là công tắc: bấm cả dòng sẽ TẮT Wireless debugging.
            // Nên chạm đúng vào chữ tiêu đề (giống ngón tay) để mở trang.
            AccessibilityNodeInfo w = findTitle(root, wirelessTitle, "android:id/title");
            if (w != null) { if (stable(w)) { android.util.Log.i("WMHelper", "tap wireless title"); tapOn(w); } return null; }
        }
        return null;
    }

    /**
     * Hộp "Allow wireless debugging on this network?" của hệ thống đang hiện thì tick
     * "Always allow on this network" rồi bấm Cho phép. Trả về true khi đã bấm Cho phép.
     * Chỉ đụng tới đúng hộp này (nhận theo tiêu đề), không bấm hộp nào khác của SystemUI.
     */
    boolean allowWifiDebugging() {
        for (AccessibilityNodeInfo root : rootsOf(SYSUI)) {
            if (findText(root, wifiTitle) == null) continue;
            AccessibilityNodeInfo box = first(root, "android:id/alwaysUse");
            if (box == null) box = first(root, SYSUI + ":id/alwaysUse");
            if (box == null) {
                AccessibilityNodeInfo t = findText(root, wifiAlways);
                for (AccessibilityNodeInfo p = t; p != null && box == null; p = p.getParent())
                    if (p.isCheckable()) box = p;
            }
            if (box != null && box.isCheckable() && !box.isChecked()) {
                box.performAction(AccessibilityNodeInfo.ACTION_CLICK);
                return false; // lần quét sau mới bấm Cho phép
            }
            AccessibilityNodeInfo ok = first(root, "android:id/button1");
            if (ok != null && ok.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                android.util.Log.i("WMHelper", "allowed wireless debugging on this network");
                return true;
            }
        }
        return false;
    }

    private static AccessibilityNodeInfo first(AccessibilityNodeInfo root, String viewId) {
        List<AccessibilityNodeInfo> l = root.findAccessibilityNodeInfosByViewId(viewId);
        return l == null || l.isEmpty() ? null : l.get(0);
    }

    private boolean adbOn() {
        return Settings.Global.getInt(getContentResolver(), Settings.Global.ADB_ENABLED, 0) == 1;
    }

    /** Quên trạng thái bấm của lần trước (để mở lại hộp mã ngay). */
    void reset() { lastClick = 0; pairClickAt = 0; lastRect.setEmpty(); }

    /** Còn cửa sổ Cài đặt nào trên màn hình không (để biết Cài đặt có bị crash / đóng mất). */
    boolean settingsVisible() { return !settingsRoots().isEmpty(); }

    private List<AccessibilityNodeInfo> settingsRoots() { return rootsOf(SETTINGS); }

    private List<AccessibilityNodeInfo> rootsOf(String pkg) {
        List<AccessibilityNodeInfo> out = new ArrayList<>();
        try {
            for (AccessibilityWindowInfo w : getWindows()) {
                AccessibilityNodeInfo r = w.getRoot();
                if (r != null && r.getPackageName() != null && pkg.contentEquals(r.getPackageName())) out.add(r);
            }
        } catch (Exception ignored) { }
        if (out.isEmpty()) {
            AccessibilityNodeInfo r = getRootInActiveWindow();
            if (r != null && r.getPackageName() != null && pkg.contentEquals(r.getPackageName())) out.add(r);
        }
        return out;
    }

    private static boolean has(AccessibilityNodeInfo root, String viewId) {
        List<AccessibilityNodeInfo> l = root.findAccessibilityNodeInfosByViewId(viewId);
        return l != null && !l.isEmpty();
    }

    private static String textOf(AccessibilityNodeInfo root, String viewId) {
        List<AccessibilityNodeInfo> l = root.findAccessibilityNodeInfosByViewId(viewId);
        if (l == null) return null;
        for (AccessibilityNodeInfo n : l) if (n.getText() != null) return n.getText().toString();
        return null;
    }

    private static int portOf(String ipPort) {
        if (ipPort == null) return -1;
        int i = ipPort.lastIndexOf(':');
        try { return i < 0 ? -1 : Integer.parseInt(ipPort.substring(i + 1).trim()); }
        catch (NumberFormatException e) { return -1; }
    }

    private static AccessibilityNodeInfo findText(AccessibilityNodeInfo root, String text) {
        List<AccessibilityNodeInfo> l = root.findAccessibilityNodeInfosByText(text);
        if (l == null) return null;
        for (AccessibilityNodeInfo n : l) {
            if (n.getText() != null && text.contentEquals(n.getText())) return n;
        }
        return null;
    }

    private static AccessibilityNodeInfo findTitle(AccessibilityNodeInfo root, String text, String viewId) {
        List<AccessibilityNodeInfo> l = root.findAccessibilityNodeInfosByViewId(viewId);
        if (l == null) return null;
        for (AccessibilityNodeInfo n : l) {
            if (n.getText() != null && text.contentEquals(n.getText())) return n;
        }
        return null;
    }

    private static AccessibilityNodeInfo scrollable(AccessibilityNodeInfo n) {
        if (n == null) return null;
        if (n.isScrollable()) return n;
        for (int i = 0; i < n.getChildCount(); i++) {
            AccessibilityNodeInfo r = scrollable(n.getChild(i));
            if (r != null) return r;
        }
        return null;
    }

    /** true nếu node nằm đúng chỗ như lần quét trước (không còn cuộn / chuyển cảnh). */
    private boolean stable(AccessibilityNodeInfo n) {
        android.graphics.Rect r = new android.graphics.Rect();
        n.getBoundsInScreen(r);
        boolean same = !r.isEmpty() && r.equals(lastRect);
        lastRect.set(r);
        return same;
    }

    /** Chạm (cử chỉ) vào giữa chữ của node. */
    private void tapOn(AccessibilityNodeInfo n) {
        android.graphics.Rect r = new android.graphics.Rect();
        n.getBoundsInScreen(r);
        if (r.isEmpty()) return;
        android.graphics.Path path = new android.graphics.Path();
        path.moveTo(r.centerX(), r.centerY());
        dispatchGesture(new android.accessibilityservice.GestureDescription.Builder()
                .addStroke(new android.accessibilityservice.GestureDescription.StrokeDescription(path, 0, 60))
                .build(), null, null);
        lastClick = System.currentTimeMillis();
        lastRect.setEmpty();
    }

    private void click(AccessibilityNodeInfo n) {
        for (AccessibilityNodeInfo p = n; p != null; p = p.getParent()) {
            if (p.isCheckable()) return; // không bao giờ gạt công tắc
            if (p.isClickable()) {
                p.performAction(AccessibilityNodeInfo.ACTION_CLICK);
                lastClick = System.currentTimeMillis();
                lastRect.setEmpty();
                return;
            }
        }
    }
}
