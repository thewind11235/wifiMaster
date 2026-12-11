#!/bin/sh
# Nhập các Wi-Fi (kèm mật khẩu) mà máy Android đã lưu vào app wifiMaster, qua adb.
# Dữ liệu đi thẳng trong điện thoại: shell -> app. Không có gì chép về máy tính hay in ra màn hình.
#   tool/import_saved_wifi.sh [serial] [count]      thêm "count" để chỉ đếm, không nhập
set -e
ADB="${ADB:-$(command -v adb || echo "$HOME/Library/Android/sdk/platform-tools/adb")}"
[ -n "$1" ] && [ "$1" != count ] && { ADB="$ADB -s $1"; shift; }
P=com.wifimaster.wifi_master
APK=$($ADB shell pm path $P | head -1 | sed 's/^package://' | tr -d '\r')
[ -n "$APK" ] || { echo "Chưa cài wifiMaster trên máy"; exit 1; }
RUN="CLASSPATH=$APK app_process /system/bin $P.ShellDump"
if [ "$1" = count ]; then $ADB shell "$RUN count"; exit; fi
$ADB shell "$RUN | content write --uri content://$P.import/wifi"
echo "Đã gửi vào app. Mở wifiMaster để xem."
