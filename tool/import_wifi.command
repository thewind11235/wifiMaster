#!/bin/bash
# Đồng bộ toàn bộ Wi-Fi (kèm mật khẩu) điện thoại Android đã lưu vào app wifiMaster.
# Cách dùng: NHẤP ĐÚP file này (macOS). Cần:
#   - Đã cài wifiMaster trên điện thoại.
#   - Bật "Tuỳ chọn nhà phát triển" + "Gỡ lỗi USB" trên điện thoại.
#   - Cắm cáp USB (hoặc đã nối adb không dây) và bấm "Cho phép" khi máy hỏi.
# Dữ liệu đi thẳng trong máy (shell -> app); mật khẩu KHÔNG in ra, KHÔNG gì rời khỏi điện thoại.

PKG=com.wifimaster.wifi_master

say() { printf '%s\n' "$*"; }
pause() { printf '\nNhấn phím bất kỳ để đóng...'; read -r -n1 -s _; echo; }

# 1) Tìm adb (PATH hoặc các vị trí hay gặp).
ADB="$(command -v adb 2>/dev/null)"
for p in "$HOME/Library/Android/sdk/platform-tools/adb" "$HOME/Android/Sdk/platform-tools/adb" \
         /opt/homebrew/bin/adb /usr/local/bin/adb; do
  [ -z "$ADB" ] && [ -x "$p" ] && ADB="$p"
done
if [ -z "$ADB" ]; then
  say "✗ Không tìm thấy adb trên máy tính."
  say "  Cài 'Android Platform Tools' rồi chạy lại: https://developer.android.com/tools/releases/platform-tools"
  pause; exit 1
fi

# 2) Chờ đúng một điện thoại ở trạng thái sẵn sàng.
"$ADB" start-server >/dev/null 2>&1
DEV="$("$ADB" devices | awk '$2=="device"{print $1; exit}')"
if [ -z "$DEV" ]; then
  if "$ADB" devices | awk '$2=="unauthorized"{found=1} END{exit !found}'; then
    say "✗ Điện thoại chưa cho phép gỡ lỗi. Nhìn màn hình điện thoại và bấm 'Cho phép', rồi chạy lại."
  else
    say "✗ Chưa thấy điện thoại. Cắm cáp + bật Gỡ lỗi USB (hoặc nối adb không dây), rồi chạy lại."
  fi
  pause; exit 1
fi

# 3) Tìm app trên điện thoại.
APK="$("$ADB" -s "$DEV" shell pm path "$PKG" | head -1 | sed 's/^package://' | tr -d '\r')"
if [ -z "$APK" ]; then
  say "✗ Chưa cài wifiMaster trên điện thoại này. Cài app rồi chạy lại."
  pause; exit 1
fi

# 4) Đọc Wi-Fi đã lưu (kèm mật khẩu) dưới quyền shell và nạp thẳng vào app.
say "• Đang đọc Wi-Fi đã lưu và nạp vào app..."
if "$ADB" -s "$DEV" shell "CLASSPATH=$APK app_process /system/bin $PKG.ShellDump | content write --uri content://$PKG.import/wifi"; then
  CNT="$("$ADB" -s "$DEV" shell "CLASSPATH=$APK app_process /system/bin $PKG.ShellDump count" 2>/dev/null | tr -d '\r')"
  say "✓ Xong. ${CNT:+($CNT) }Mở wifiMaster → Lịch sử để xem (kéo xuống để làm mới nếu cần)."
else
  say "✗ Nạp thất bại. Mở khoá điện thoại rồi thử lại; nếu vẫn lỗi hãy báo lại."
fi
pause
