# Bàn giao: đưa Dev mode, module trợ năng và Shizuku (tách từ mã nguồn) vào wifiMaster

Tài liệu này viết cho phiên làm việc tiếp theo trên wifiMasterz. Mọi thứ dưới đây đã được làm và **thử thật trên máy của chủ dự án** (Redmi Note 12 Turbo, HyperOS, Android 15) trong dự án anh em **DevSwitch** (`../DevSwitch`, repo `thewind11235/DevSwitch`). Mã tham chiếu nằm ở đó; đọc nó trước khi viết lại.

## Mục tiêu

wifiMaster cần ba khả năng:

1. **Dev mode** (chỉ trong mạng Wi‑Fi, **không có Remote dev / Tailscale**): bật/tắt Developer options, USB debugging, Wireless debugging bằng một chạm, và để máy tính cùng Wi‑Fi tự `adb connect`.
2. **Module trợ năng cài/gỡ được** (như DevSwitch): làm các thao tác tự động trong Cài đặt, gỡ hẳn được khi dùng app ngân hàng.
3. **Shizuku tích hợp sẵn trong wifiMaster, tách từ mã nguồn Shizuku**: wifiMaster tự khởi động một tiến trình chạy quyền shell (uid 2000) ngay trên điện thoại, **không cần cài app Shizuku từ CH Play, không cần cáp, không cần nhập mã pair bằng tay**.

Lý do chính của mục 3: wifiMaster đã có `ShellDump` (`android/app/src/main/kotlin/com/wifimaster/wifi_master/ShellImport.kt`) đọc Wi‑Fi đã lưu kèm mật khẩu bằng quyền shell, nhưng hiện chỉ chạy được qua cáp (`tool/import_saved_wifi.sh`). Có tiến trình shell riêng trên máy thì nút đồng bộ chạy được ngay trên điện thoại.

> **Quan trọng:** KHÔNG tải hay yêu cầu người dùng cài Shizuku từ CH Play. Lấy phần lõi của Shizuku (trình khởi động + server chạy bằng `app_process`) từ mã nguồn, viết lại hoặc chép vào wifiMaster, chạy dưới tên gói của wifiMaster.

---

## 1. Quyền nền tảng: `WRITE_SECURE_SETTINGS`

Cả ba phần đều dựa vào quyền này. Cấp một lần qua cáp:

```bash
adb shell pm grant com.wifimaster.wifi_master android.permission.WRITE_SECURE_SETTINGS
```

Khai báo trong manifest (`tools:ignore="ProtectedPermissions"`). Kiểm tra bằng `checkSelfPermission`. Nếu chưa có, hiện lệnh trên để người dùng copy.

Các khoá dùng (`Settings.Global`):

| Khoá | Ý nghĩa |
|---|---|
| `development_settings_enabled` | Developer options |
| `adb_enabled` | USB debugging |
| `adb_wifi_enabled` | Wireless debugging |

Chỉ ghi khi giá trị khác (`putIfChanged`): mỗi lần ghi làm Cài đặt (nếu đang mở) chạy lại observer, có bản HyperOS bị crash. Tham chiếu: `DevSwitch/app/src/main/java/com/devswitch/DevController.java`.

Lưu ý `targetSdk = 28` của wifiMaster: không ảnh hưởng các phần dưới (PackageInstaller, dịch vụ trợ năng, `Settings.Global` đều chạy được).

---

## 2. Dev mode (không Tailscale)

### Trên điện thoại

- **Bật:** ghi 3 khoá trên = 1, lưu cờ `want_on = true`, bật module trợ năng (mục 3) để tự đồng ý các hộp hỏi, chạy foreground service canh chừng.
- **Tắt:** cờ `want_on = false`, báo máy tính ngắt (`/disconnect`), ghi 3 khoá = 0, tắt dịch vụ trợ năng. Đây là trạng thái "sạch" cho app ngân hàng.
- **Canh chừng** (`DevSwitch/.../PortService.java`): Wireless debugging hay bị hệ thống tự tắt (đổi mạng, bỏ lỡ hộp hỏi). Nếu `want_on` mà Wireless debugging tắt và đang có Wi‑Fi thì bật lại, tối đa mỗi phút một lần. Dùng `want_on` chứ không dùng "đang bật", nếu không sẽ không bao giờ khôi phục.
- **Tìm máy tính:** NSD/mDNS dịch vụ `_adbt._tcp` (`NetInfo.findAgent`), chỉ nhận IPv4, bỏ IP của chính máy. Nhớ IP tìm được gần nhất làm dự phòng.
- **Cổng adb hiện tại:** mDNS `_adb-tls-connect._tcp` (`NetInfo.adbPort`). Cổng pair: `_adb-tls-pairing._tcp`.
- Gửi `POST /connect {"port": <cổng>, "lan_ip": "<IP Wi‑Fi>"}` tới `http://<máy tính>:5558`.

Bỏ toàn bộ phần Remote dev: Tailscale, danh sách máy, quét tailnet, `TailscaleCtl`.

### Trên máy tính: dùng lại `adbt-agent`

Không viết agent mới. Dùng `DevSwitch/mac/adbt-agent` (Rust, cổng 5558), đã chạy trên macOS và Linux (systemd user service trong `DevSwitch/linux/`). Agent quảng bá `_adbt._tcp` trên Wi‑Fi và nhận:

| Endpoint | Body | Việc làm |
|---|---|---|
| `POST /connect` | `{"port", "lan_ip"}` | `adb connect <IP người gửi>:port` |
| `POST /pair` | `{"pair_port", "code", "port"}` | `adb pair` rồi `adb connect` |
| `POST /disconnect` | `{"lan_ip"}` | ngắt mọi kết nối tới máy đó |
| `GET /ping` | | `{"ok":true,"name":...}` |

IP điện thoại luôn lấy từ địa chỉ người gửi, nên một máy chỉ bảo được máy tính kết nối ngược lại chính nó. Nếu wifiMaster và DevSwitch cùng cài trên một máy thì chỉ nên bật Dev mode ở một app.

Bẫy đã gặp (đã sửa trong agent): adb server chạy lâu trên macOS có thể bị chặn quyền Mạng cục bộ (`No route to host`, `adb pair` chỉ báo `protocol fault`). Agent tự khởi động lại adb server khi gặp lỗi này.

---

## 3. Module trợ năng cài/gỡ được

### Vì sao tách thành app phụ

Techcombank chặn máy có **app trợ năng cài ngoài CH Play, kể cả khi dịch vụ đang tắt**. Vì vậy dịch vụ trợ năng phải nằm trong một **APK phụ** mà app chính cài/gỡ được. Chủ dự án đã xác nhận cách này hết bị chặn.

### Cấu trúc (tham chiếu `DevSwitch/helper/` và `DevSwitch/app/.../Helper.java`)

- Module Gradle `:helper`, gói riêng (ví dụ `com.wifimaster.helper`), ký **cùng khoá** với app chính.
- App chính đóng gói APK của module vào `assets/helper.apk` bằng một task Gradle (xem `DevSwitch/app/build.gradle`, task `copyHelperApk`). Không có link tải; APK nằm sẵn trong app.
- **Cài:** `PackageInstaller` session từ assets. Cần `REQUEST_INSTALL_PACKAGES` và người dùng cho phép "cài app không rõ nguồn" một lần. Kết quả nhận qua `BroadcastReceiver` với **intent chỉ đích danh component** (không chỉ định thì không nhận được). Gặp `STATUS_PENDING_USER_ACTION` thì mở màn hình xác nhận của hệ thống.
- **Gỡ:** `PackageInstaller.uninstall` (cần `REQUEST_DELETE_PACKAGES`). Tắt dịch vụ trước khi gỡ.
- **Bật/tắt dịch vụ** bằng `WRITE_SECURE_SETTINGS`: thêm/bớt `<gói>/<gói>.<Service>` trong `Settings.Secure.enabled_accessibility_services`, giữ nguyên dịch vụ khác của người dùng, đặt `accessibility_enabled`. Chỉ bật khi đang cần (đang pair, Dev mode đang bật, đang khởi động Shizuku), xong thì tắt.
- **Gọi sang module:** ContentProvider `call()` đồng bộ (`<gói module>.bridge`), bảo vệ bằng permission `protectionLevel="signature"`. Các method: `ping`, `scan`, `settingsVisible`, `back`, `reset`, `allowWifi`.
- Khi tắt Dev mode, hỏi người dùng có gỡ module luôn không (để dùng app ngân hàng).

### Việc module làm (tham chiếu `DevSwitch/helper/.../PairA11yService.java`)

Nhận diện bằng **view id**, không theo chữ, để không phụ thuộc ngôn ngữ:

| Việc | Cách nhận diện |
|---|---|
| Đọc mã pair | `com.android.settings:id/pairing_code` (6 số), cổng ở `com.android.settings:id/ip_addr` |
| Đi tới hộp mã | Mở `Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS` với `:settings:fragment_args_key = toggle_adb_wireless`, module tự bấm vào Wireless debugging rồi "Pair device with pairing code" |
| Tự đồng ý "Allow wireless debugging on this network?" | Hộp của SystemUI: tick `com.android.systemui:id/alwaysUse`, bấm `android:id/button1`, nhận theo tiêu đề |
| HyperOS "Install via USB" khi `adb install` | `com.miui.securitycenter:id/desc`. Trên HyperOS **Install là `android:id/button2`**, Deny (đếm ngược 10 giây) là `button1`. Bấm nhầm là cài thất bại `INSTALL_FAILED_USER_RESTRICTED` |

Cấu hình: `packageNames` chỉ gồm `com.android.settings`, `com.android.systemui`, `com.miui.securitycenter`; `flagReportViewIds|flagRetrieveInteractiveWindows`.

### Bẫy khi pair

- Chờ Wireless debugging **ổn định** trước khi mở hộp mã: hai lần hỏi mDNS liên tiếp ra cùng một cổng, tối đa 10 giây (`AutoPair.waitWirelessStable`). Mở hộp mã ngay sau khi vừa bật thì máy chủ pair bị đóng giữa chừng.
- Gửi mã **khi hộp mã còn mở**: đóng hộp là cổng pair đóng.
- Hỏng vì lỗi tạm (`protocol fault`, sai mã, mất kết nối) thì đóng hộp bằng Back, chờ ổn định, thử lại một lần với mã mới.
- HyperOS chặn app tự mở màn hình từ nền: quay về app bằng cách bấm Back cho tới khi Cài đặt đóng hết.

---

## 4. Shizuku tách từ mã nguồn, chạy trong wifiMaster

### Shizuku thực chất là gì

Mã nguồn: https://github.com/RikkaApps/Shizuku, giấy phép **Apache‑2.0** (được sửa và đóng gói lại; phải giữ thông báo bản quyền và ghi rõ đã sửa). Bản đã thử: **v13.6.0**. Phần lõi gồm hai thứ:

1. **Trình khởi động** `libshizuku.so` (thực chất là một chương trình, đặt trong thư mục `lib/` để Android cho chạy). Khi chạy dưới quyền shell, nó tắt server cũ rồi dùng `app_process` khởi động server từ APK. Lệnh mà Shizuku dùng khi tự khởi động: `<nativeLibraryDir>/libshizuku.so --apk=<sourceDir>`.
2. **Server** `shizuku_server`: tiến trình Java chạy bằng `app_process` với uid shell (2000). Nó đưa binder cho các app, và các app gọi API hệ thống qua binder đó với quyền shell.

Muốn chạy được dưới quyền shell khi không root thì phải qua **adb**. Shizuku tự làm việc đó: nó tự **pair với Wireless debugging của chính điện thoại** (127.0.0.1), rồi mở `shell:` để chạy trình khởi động. Shizuku trên CH Play bất tiện chính vì bước pair bắt người dùng tự lấy và nhập mã.

### Đã chứng minh được (thử thật trong DevSwitch 5.2, sau đó đã gỡ khỏi DevSwitch)

- Module trợ năng đọc mã pair; app tự **pair với 127.0.0.1** bằng thư viện adb trong app. Pair thành công trong vài giây, không chạm tay.
- Sau đó app tự kết nối adb tới chính máy và chạy trình khởi động: server lên ngay. Bật/tắt nhiều lần đều được; các lần sau **không cần pair lại** (khoá lưu trong bộ nhớ riêng của app).
- **Tắt Wireless debugging sau khi khởi động: server vẫn chạy.** Chỉ cần Wireless debugging (tức là cần Wi‑Fi) trong lúc bật hoặc tắt.
- **Chưa thử:** server có sống khi tắt hẳn Developer options / USB debugging (`adb_enabled = 0`) không. Phải thử trước khi thiết kế nút "Tắt hết".
- Khởi động lại máy thì server mất (giới hạn của Android, không khắc phục được khi không root).

Mã thử nghiệm không còn trong nhánh `main` của DevSwitch. Phần cốt lõi được tóm lại dưới đây để viết lại.

### Cách tích hợp vào wifiMaster (không dùng app Shizuku)

**a. adb client trong app** (để pair và chạy lệnh dưới quyền shell)

Thư viện đã thử: `com.github.MuntashirAkon:libadb-android:3.1.1` (JitPack), cộng `org.conscrypt:conscrypt-android:2.5.3` (thư viện tự dùng Conscrypt đi kèm qua reflection, không cần bypass hidden API) và `org.bouncycastle:bcpkix-jdk15to18:1.81` để tạo chứng chỉ.

- Cần `android.useAndroidX=true` trong `gradle.properties` (Flutter thường đã bật).
- Có thể giới hạn `abiFilters 'arm64-v8a'` để giảm dung lượng; `libconscrypt_jni.so` khoảng 2 MB.
- Lớp con của `AbsAdbConnectionManager`: tạo cặp khoá RSA 2048 và chứng chỉ tự ký (BouncyCastle, `SHA256withRSA`) **một lần**, lưu vào `filesDir` (PKCS8 + DER). `setApi(SDK_INT)`, host `127.0.0.1`.
- `pair("127.0.0.1", pairPort, code)` với mã và cổng do module trợ năng đọc. Thành công thì lưu cờ "đã pair".
- `connect("127.0.0.1", connectPort)` (cổng lấy từ mDNS `_adb-tls-connect._tcp`), rồi `openStream("shell:<lệnh>")` và đọc đầu ra.
- **Bẫy đã gặp 1:** khi lệnh tách tiến trình (trình khởi động làm vậy), luồng adb bị đóng ngang và `AdbInputStream.read` **ném `IOException("Stream closed.")`** thay vì trả -1. Phải coi lỗi đó là hết dữ liệu. Nếu không, app tưởng thất bại và đi pair lại.
- Chỉ pair lại khi gặp `AdbPairingRequiredException` hoặc `SSLException` (người dùng bấm "Forget" trong Wireless debugging). Không pair lại với lỗi khác.

**b. Server shell của riêng wifiMaster** (phần "tách từ Shizuku")

Không gọi `libshizuku.so` của app Shizuku. Lấy cơ chế của Shizuku và đặt vào wifiMaster:

- **Cách đơn giản, làm trước:** lệnh một lần qua adb trong app. wifiMaster đã có `ShellDump` với `main()` chạy bằng `app_process`. Qua adb trong app, chạy:
  `CLASSPATH=<sourceDir của wifiMaster> app_process /system/bin com.wifimaster.wifi_master.ShellDump`
  rồi đọc JSON trả về. Cách này không cần server chạy nền, nhưng mỗi lần đồng bộ phải bật Wireless debugging trong chốc lát.
- **Cách như Shizuku (server chạy nền), làm sau:** chép/viết lại phần server của Shizuku (`server/` trong repo Shizuku: khởi động bằng `app_process`, đổi tên tiến trình, gửi binder cho app chính) thành một lớp trong wifiMaster, ví dụ `com.wifimaster.wifi_master.shell.Server`. Khởi động bằng `app_process` như trên, đặt tên tiến trình riêng (ví dụ `wifimaster_shell`). Server đưa binder cho wifiMaster qua một ContentProvider chỉ app cùng chữ ký gọi được. Lúc đó đồng bộ Wi‑Fi gọi qua binder, không cần Wireless debugging nữa cho tới khi khởi động lại máy.
  - Chỉ wifiMaster dùng server này, nên **không cần** giữ tương thích API Shizuku cho app khác. Như vậy tránh được gói `moe.shizuku.privileged.api`, mà ngân hàng có thể nhận ra.
  - Ghi chú giấy phép Apache‑2.0 của Shizuku trong mã đã chép và trong màn hình Giới thiệu.
- **Tắt:** qua adb chạy `kill $(pidof <tên tiến trình>)`. **Bẫy đã gặp 2:** đừng dùng `pkill -f <tên>`, vì dòng lệnh của chính `sh -c` chứa tên đó nên nó tự giết mình. Hoặc cho server một lệnh `exit` qua binder.
- Kiểm tra đang chạy hay không: ping binder (cách b), hoặc `pidof` qua adb.

**c. Luồng bật/tắt một chạm**

1. Kiểm tra quyền `WRITE_SECURE_SETTINGS` và Wi‑Fi (không có Wi‑Fi thì báo; Wireless debugging chỉ chạy trên Wi‑Fi).
2. Nhớ trạng thái cũ của Developer options và Wireless debugging; bật cả hai; bật module để tự đồng ý hộp "Allow on this network".
3. Chờ cổng `_adb-tls-connect` (tối đa khoảng 20 giây).
4. Chưa pair thì chạy luồng pair tự động (mục 3) nhưng **pair với 127.0.0.1 trong app**, không gửi sang máy tính.
5. Chạy lệnh khởi động server, rồi `pidof` để xác nhận.
6. Ngắt adb; trả Wireless debugging và Developer options về như cũ (trừ khi Dev mode đang bật); tắt dịch vụ trợ năng nếu không còn cần.

---

## 5. Thứ tự làm đề xuất

1. Quyền `WRITE_SECURE_SETTINGS` và bật/tắt 3 khoá (MethodChannel `wifimaster`, thêm các lệnh `dev_on`, `dev_off`, `dev_status`).
2. Module trợ năng `:helper` cài/gỡ được, kèm đọc mã pair và tự đồng ý hộp hỏi.
3. Dev mode với `adbt-agent` (mDNS, `/connect`, `/pair`, canh chừng).
4. adb client trong app, pair với 127.0.0.1, chạy `ShellDump` qua `app_process` (cách đơn giản). Nối vào nút đồng bộ Wi‑Fi đã lưu.
5. Server shell chạy nền tách từ Shizuku (cách như Shizuku), nếu cách 4 chưa đủ tiện.
6. Thử trên máy thật: server có sống khi `adb_enabled = 0` hoặc khi tắt Developer options không; ảnh hưởng tới app ngân hàng khi module đã gỡ nhưng server còn chạy.

## 6. Tham chiếu nhanh trong DevSwitch

| File | Nội dung |
|---|---|
| `app/src/main/java/com/devswitch/DevController.java` | Bật/tắt 3 khoá, `want_on` |
| `app/src/main/java/com/devswitch/PortService.java` | Canh chừng, gửi `/connect` qua LAN |
| `app/src/main/java/com/devswitch/NetInfo.java` | mDNS: cổng adb, cổng pair, tìm agent |
| `app/src/main/java/com/devswitch/AutoPair.java` | Luồng pair tự động, chờ ổn định, thử lại |
| `app/src/main/java/com/devswitch/AutoAllow.java` | Tự đồng ý "Allow on this network" |
| `app/src/main/java/com/devswitch/Helper.java` | Cài/gỡ module, bật/tắt dịch vụ, gọi bridge |
| `helper/` | Module trợ năng (dịch vụ + bridge) |
| `mac/adbt-agent/` | Agent máy tính (macOS + Linux) |
| `linux/adbt-agent.service` | systemd user service cho Linux |
