import 'package:flutter/foundation.dart';

/// Lựa chọn của người dùng: 'system', 'vi', 'en' hoặc 'ko'.
final language = ValueNotifier<String>('system');

const languages = {'vi': 'Tiếng Việt', 'en': 'English', 'ko': '한국어'};

/// Ngôn ngữ thực sự đang hiển thị. Máy dùng ngôn ngữ khác thì hiện tiếng Anh.
String get languageCode {
  if (languages.containsKey(language.value)) return language.value;
  final c = PlatformDispatcher.instance.locale.languageCode;
  return languages.containsKey(c) ? c : 'en';
}

/// Dịch [vi] (câu tiếng Việt cũng là khoá). `{0}`, `{1}` được thay bằng [args].
String tr(String vi, [List<Object> args = const []]) {
  var s = switch (languageCode) { 'vi' => vi, 'ko' => translations[vi]?.$2 ?? vi, _ => translations[vi]?.$1 ?? vi };
  for (var i = 0; i < args.length; i++) {
    s = s.replaceAll('{$i}', '${args[i]}');
  }
  return s;
}

/// Tiếng Việt -> (English, 한국어). test/app_test.dart kiểm tra không thiếu câu nào.
const translations = <String, (String, String)>{
  // Chung
  'Có lỗi xảy ra': ('Something went wrong', '오류가 발생했습니다'),
  // Tài khoản
  'Tài khoản': ('Account', '계정'),
  'Đăng nhập bằng Google': ('Sign in with Google', 'Google로 로그인'),
  'Đăng nhập để đồng bộ và chia sẻ Wi-Fi.': (
    'Sign in to sync and share your Wi-Fi.',
    'Wi-Fi를 동기화하고 공유하려면 로그인하세요.',
  ),
  'Đăng xuất': ('Sign out', '로그아웃'),
  'Đăng nhập Google chưa được cấu hình.': (
    'Google sign-in is not set up yet.',
    'Google 로그인이 아직 설정되지 않았습니다.',
  ),
  'Đăng nhập thất bại': ('Sign-in failed', '로그인 실패'),
  'Chưa đăng nhập xong': ('Sign-in was not completed', '로그인이 완료되지 않았습니다'),
  'Phiên đăng nhập đã hết hạn, hãy đăng nhập lại': ('Your session expired, please sign in again', '세션이 만료되었습니다. 다시 로그인하세요'),
  'Đăng ký hoặc đăng nhập': ('Sign up or sign in', '가입 또는 로그인'),
  'Tiếp tục với Google': ('Continue with Google', 'Google로 계속하기'),
  'Bạn cần đăng nhập để dùng wifiMaster. Lần đầu đăng nhập, tài khoản được tạo tự động.': (
    'You need to sign in to use wifiMaster. Your account is created the first time you sign in.',
    'wifiMaster를 사용하려면 로그인하세요. 처음 로그인하면 계정이 자동으로 생성됩니다.',
  ),
  'Chọn mạng để chia sẻ': ('Choose networks to share', '공유할 네트워크 선택'),
  'Đưa Wi-Fi bạn chọn lên bản đồ chung.': ('Put the Wi-Fi you choose on the shared map.', '선택한 Wi-Fi를 공유 지도에 올립니다.'),
  'Chọn tất cả ({0})': ('Select all ({0})', '모두 선택 ({0})'),
  'Chia sẻ {0} mạng': ('Share {0} networks', '네트워크 {0}개 공유'),
  'Chia sẻ {0} mạng?': ('Share {0} networks?', '네트워크 {0}개를 공유할까요?'),
  'Mọi người dùng wifiMaster sẽ thấy tên, mật khẩu và vị trí của các mạng này trên bản đồ. Chỉ chia sẻ mạng công cộng hoặc mạng bạn được phép chia sẻ.': (
    'Every wifiMaster user will see the names, passwords and locations of these networks on the map. Only share public networks or ones you are allowed to share.',
    '모든 wifiMaster 사용자가 지도에서 이 네트워크들의 이름, 비밀번호, 위치를 볼 수 있습니다. 공용 네트워크나 공유가 허용된 네트워크만 공유하세요.',
  ),
  'Đang chia sẻ {0}/{1}…': ('Sharing {0}/{1}…', '공유 중 {0}/{1}…'),
  'Đang chia sẻ ({0})': ('Currently shared ({0})', '공유 중 ({0})'),
  'Đã chia sẻ {0} mạng': ('Shared {0} networks', '네트워크 {0}개를 공유했습니다'),
  'Đã chia sẻ {0} mạng, {1} mạng chưa được': ('Shared {0} networks, {1} not shared', '{0}개 공유됨, {1}개 실패'),
  'Không có mạng nào để chia sẻ.': ('No networks to share.', '공유할 네트워크가 없습니다.'),
  '{0} mạng không hiện ở đây vì chưa từng kết nối, chưa có vị trí hoặc mật khẩu.': (
    '{0} networks are not listed because they were never connected or have no location or password.',
    '연결한 적이 없거나 위치 또는 비밀번호가 없는 네트워크 {0}개는 표시되지 않습니다.',
  ),
  'Chia sẻ "{0}"?': ('Share "{0}"?', '"{0}"을(를) 공유할까요?'),
  'Mọi người dùng wifiMaster sẽ thấy tên, mật khẩu và vị trí của mạng này trên bản đồ. Chỉ chia sẻ mạng công cộng hoặc mạng bạn được phép chia sẻ.': (
    'Every wifiMaster user will see this network\'s name, password and location on the map. Only share public networks or ones you are allowed to share.',
    '모든 wifiMaster 사용자가 지도에서 이 네트워크의 이름, 비밀번호, 위치를 볼 수 있습니다. 공용 네트워크나 공유가 허용된 네트워크만 공유하세요.',
  ),
  'Chia sẻ': ('Share', '공유'),
  'Đã chia sẻ lên bản đồ': ('Shared to the map', '지도에 공유했습니다'),
  'Không chia sẻ được mạng này': ('This network can\'t be shared', '이 네트워크는 공유할 수 없습니다'),
  'Đã ngừng chia sẻ': ('Stopped sharing', '공유를 중지했습니다'),
  'Đang chia sẻ lên bản đồ': ('Shared on the map', '지도에 공유 중'),
  'Ngừng chia sẻ': ('Stop sharing', '공유 중지'),
  'Chia sẻ lên bản đồ': ('Share to the map', '지도에 공유'),
  'Cộng đồng chia sẻ': ('Shared by the community', '커뮤니티 공유'),
  '{0} người đã vào được': ('{0} people got in', '{0}명이 접속함'),
  'Dùng gần nhất {0}': ('Last used {0}', '최근 사용 {0}'),
  'Hữu ích': ('Helpful', '도움돼요'),
  'Không dùng được': ('Does not work', '안 돼요'),
  'Điểm {0}': ('Score {0}', '점수 {0}'),
  'Đang kết nối…': ('Connecting…', '연결 중…'),
  'Tôi đã vào được': ('It worked for me', '접속에 성공했어요'),
  'Cảm ơn bạn đã xác nhận': ('Thanks for confirming', '확인해 주셔서 감사합니다'),
  'Báo cáo': ('Report', '신고'),
  'Báo cáo "{0}"': ('Report "{0}"', '"{0}" 신고'),
  'Sai mật khẩu': ('Wrong password', '비밀번호가 틀림'),
  'Mạng riêng, không nên công khai': ('Private network, shouldn\'t be public', '개인 네트워크라 공개하면 안 됨'),
  'Mạng không còn ở đây': ('Network is no longer here', '더 이상 여기에 없는 네트워크'),
  'Đã gửi báo cáo': ('Report sent', '신고를 보냈습니다'),
  'Huỷ': ('Cancel', '취소'),
  'Dừng': ('Stop', '중지'),
  'Đang dừng, giữ lại các mạng đã thử xong…': (
    'Stopping, keeping the networks already tested…',
    '중지하는 중, 이미 테스트한 네트워크는 유지합니다…',
  ),
  'Đã dừng. Chưa tìm được mật khẩu nào trong các mạng đã thử.': (
    'Stopped. No password found among the networks tested.',
    '중지되었습니다. 테스트한 네트워크에서 비밀번호를 찾지 못했습니다.',
  ),
  'Đã dừng. Các mật khẩu tìm được dưới đây đã lưu và dùng được.': (
    'Stopped. The passwords found below are saved and ready to use.',
    '중지되었습니다. 아래 찾은 비밀번호는 저장되어 바로 사용할 수 있습니다.',
  ),
  'Lưu': ('Save', '저장'),
  'Thêm': ('Add', '추가'),
  'Thêm mật khẩu đã lưu vào sổ': ('Add saved passwords to the book', '저장된 비밀번호를 모음에 추가'),
  'Thêm {0} mật khẩu vào sổ?': ('Add {0} passwords to the book?', '비밀번호 {0}개를 모음에 추가할까요?'),
  'Chép mật khẩu của các mạng đã lưu vào sổ mẫu (không kèm tên mạng) để app thử khi quét. Sổ này đồng bộ lên tài khoản.': (
    'Copy the passwords of saved networks into the sample book (without network names) for the scanner to try. The book syncs to your account.',
    '저장된 네트워크의 비밀번호를 (네트워크 이름 없이) 샘플 모음에 복사해 스캔할 때 사용합니다. 이 모음은 계정에 동기화됩니다.',
  ),
  'Đã thêm {0} mật khẩu vào sổ': ('Added {0} passwords to the book', '비밀번호 {0}개를 모음에 추가했습니다'),
  'Mọi mật khẩu đã lưu đều có trong sổ rồi': (
    'Every saved password is already in the book',
    '저장된 비밀번호가 모두 이미 모음에 있습니다',
  ),
  'Xoá': ('Delete', '삭제'),
  'Bật': ('Turn on', '켜기'),
  'Cấp quyền': ('Allow', '허용'),
  'Lịch sử': ('History', '기록'),
  'Quanh đây': ('Nearby', '주변'),
  'Cần quyền vị trí chính xác để nhận biết Wi-Fi và lưu vị trí.': (
    'Precise location permission is needed to detect Wi-Fi and save where it is.',
    'Wi-Fi를 감지하고 위치를 저장하려면 정확한 위치 권한이 필요합니다.',
  ),
  'Hãy bật Vị trí trên máy để quét Wi-Fi và lưu vị trí.': (
    'Turn on Location to scan Wi-Fi and save where it is.',
    'Wi-Fi를 검색하고 위치를 저장하려면 위치 서비스를 켜세요.',
  ),
  'Wi-Fi đang tắt.': ('Wi-Fi is off.', 'Wi-Fi가 꺼져 있습니다.'),
  // Loại bảo mật, mật khẩu, khoảng cách
  'Mở': ('Open', '개방형'),
  'Mở (mã hoá)': ('Open (encrypted)', '개방형(암호화)'),
  'Doanh nghiệp': ('Enterprise', '기업용'),
  'Không rõ': ('Unknown', '알 수 없음'),
  'Mật khẩu phải từ 8 đến 63 ký tự': ('Password must be 8 to 63 characters', '비밀번호는 8~63자여야 합니다'),
  'Hãy nhập mật khẩu': ('Enter the password', '비밀번호를 입력하세요'),
  'Ngay tại đây': ('Right here', '바로 여기'),
  'Cách bạn {0} (đường chim bay)': ('{0} away (straight line)', '{0} 거리(직선)'),
  'Đi bộ {0}': ('{0} walk', '도보 {0}'),
  'Đi xe {0}': ('{0} drive', '차로 {0}'),
  // Lịch sử
  'Tìm trong {0} mạng': ('Search {0} networks', '네트워크 {0}개에서 검색'),
  'Chưa có Wi-Fi nào.\nKết nối một mạng, app sẽ lưu lại kèm vị trí.': (
    'No Wi-Fi yet.\nConnect to a network and it will be saved with its location.',
    '아직 Wi-Fi가 없습니다.\n네트워크에 연결하면 위치와 함께 저장됩니다.',
  ),
  'Không tìm thấy mạng nào.': ('No networks found.', '네트워크를 찾을 수 없습니다.'),
  'Đã chép tên Wi-Fi': ('Wi-Fi name copied', 'Wi-Fi 이름을 복사했습니다'),
  'Đã chép mật khẩu': ('Password copied', '비밀번호를 복사했습니다'),
  'Không đọc được mật khẩu': ('Could not read the password', '비밀번호를 읽을 수 없습니다'),
  'Xoá "{0}"?': ('Delete "{0}"?', '"{0}"을(를) 삭제할까요?'),
  'Xoá tên, mật khẩu và vị trí khỏi wifiMaster. Điện thoại vẫn nhớ mạng này.': (
    'Removes the name, password and location from wifiMaster. Your phone will still remember this network.',
    'wifiMaster에서 이름, 비밀번호, 위치를 삭제합니다. 휴대전화에는 이 네트워크가 그대로 저장되어 있습니다.',
  ),
  'Đã cập nhật vị trí': ('Location updated', '위치를 업데이트했습니다'),
  'Không lấy được vị trí': ('Could not get the location', '위치를 가져올 수 없습니다'),
  'Đã lưu vị trí': ('Location saved', '위치 저장됨'),
  'Cập nhật {0}': ('Updated {0}', '{0} 업데이트'),
  'Đang kết nối': ('Connected', '연결됨'),
  'Chép tên': ('Copy name', '이름 복사'),
  'Sửa mật khẩu': ('Edit password', '비밀번호 수정'),
  'Thêm mật khẩu': ('Add password', '비밀번호 추가'),
  'Xoá khỏi lịch sử': ('Remove from history', '기록에서 삭제'),
  'Hiện mật khẩu': ('Show password', '비밀번호 표시'),
  'Ẩn mật khẩu': ('Hide password', '비밀번호 숨기기'),
  'Chép mật khẩu': ('Copy password', '비밀번호 복사'),
  'Không cần mật khẩu': ('No password needed', '비밀번호 필요 없음'),
  'Chưa có mật khẩu': ('No password saved', '저장된 비밀번호 없음'),
  'Đang lấy vị trí…': ('Getting location…', '위치 확인 중…'),
  'Lấy vị trí hiện tại': ('Use current location', '현재 위치 사용'),
  'Chưa có vị trí': ('No location yet', '위치 정보 없음'),
  'Mật khẩu': ('Password', '비밀번호'),
  // Quanh đây
  'Không quét được': ('Could not scan', '검색할 수 없습니다'),
  'Kết nối': ('Connect', '연결'),
  'Đã gửi yêu cầu kết nối "{0}"': ('Connecting to "{0}"', '"{0}"에 연결을 요청했습니다'),
  'Đã chuyển sang "{0}"': ('Switched to "{0}"', '"{0}"(으)로 전환했습니다'),
  'Sai mật khẩu hoặc không vào được "{0}"': (
    'Wrong password or could not join "{0}"',
    '비밀번호가 틀렸거나 "{0}"에 연결할 수 없습니다',
  ),
  'Máy đã nhớ "{0}" từ trước': ('"{0}" is already saved on this phone', '"{0}"은(는) 이미 저장되어 있습니다'),
  'Đã huỷ': ('Cancelled', '취소했습니다'),
  'Không kết nối được, hãy kiểm tra mật khẩu': (
    'Could not connect, check the password',
    '연결할 수 없습니다. 비밀번호를 확인하세요',
  ),
  'Không kết nối được': ('Could not connect', '연결할 수 없습니다'),
  'Đang quét…': ('Scanning…', '검색 중…'),
  '{0} mạng quanh đây': ('{0} networks nearby', '주변 네트워크 {0}개'),
  '1 mạng quanh đây': ('1 network nearby', '주변 네트워크 1개'),
  'Quét lại': ('Scan again', '다시 검색'),
  'Đã lưu mật khẩu': ('Password saved', '비밀번호 저장됨'),
  'Máy đã lưu': ('Saved on phone', '휴대전화에 저장됨'),
  'Có thể truy cập ({0})': ('Accessible ({0})', '접속 가능 ({0})'),
  'Cần mật khẩu ({0})': ('Password required ({0})', '비밀번호 필요 ({0})'),
  'Vào ngay': ('Ready to join', '바로 연결'),
  'Quét thông minh': ('Smart scan', '스마트 검색'),
  'Đang quét thông minh…': ('Smart scanning…', '스마트 검색 중…'),
  'Đang phân tích tín hiệu và mạng đã lưu': (
    'Analyzing signal strength and saved networks',
    '신호 세기와 저장된 네트워크를 분석 중입니다',
  ),
  '{0} mạng đã biết': ('{0} known networks', '알려진 네트워크 {0}개'),
  '1 mạng đã biết': ('1 known network', '알려진 네트워크 1개'),
  'Không thấy mạng nào đã biết': ('No known networks found', '알려진 네트워크가 없습니다'),
  'Đã biết {0} mạng, xếp lên đầu theo tín hiệu': (
    '{0} known networks, sorted first by signal',
    '알려진 네트워크 {0}개를 신호 순으로 앞에 정렬했습니다',
  ),
  'Đã biết 1 mạng, xếp lên đầu theo tín hiệu': (
    '1 known network, sorted first by signal',
    '알려진 네트워크 1개를 신호 순으로 앞에 정렬했습니다',
  ),
  'Chưa nhận được Wi-Fi đang kết nối': ('Connected Wi-Fi not detected', '연결된 Wi-Fi를 확인할 수 없습니다'),
  'Đang kết nối: {0}': ('Connected: {0}', '연결됨: {0}'),
  'iOS không cho ứng dụng xem danh sách Wi-Fi xung quanh. Nhập tên mạng để kết nối:': (
    'iOS does not let apps list nearby Wi-Fi. Enter a network name to connect:',
    'iOS에서는 앱이 주변 Wi-Fi 목록을 볼 수 없습니다. 네트워크 이름을 입력해 연결하세요:',
  ),
  'Tên Wi-Fi': ('Wi-Fi name', 'Wi-Fi 이름'),
  'Nhập mật khẩu': ('Enter password', '비밀번호 입력'),
  'Mạng mở': ('Open network', '개방형 네트워크'),
  'Kết nối "{0}"': ('Connect to "{0}"', '"{0}"에 연결'),
  'Máy Xiaomi ở nền tối hiển thị lỗi bảng lưu mạng của hệ thống (chữ trắng trên nền trắng).': (
    'In dark mode, Xiaomi phones draw the system save panel incorrectly (white text on white).',
    'Xiaomi 휴대전화는 다크 모드에서 시스템 저장 창을 잘못 표시합니다(흰 배경에 흰 글자).',
  ),
  'Mở Cài đặt Wi-Fi: chọn mạng này trong danh sách, rồi dán mật khẩu (app đã chép sẵn).': (
    'Open Wi-Fi settings: pick this network, then paste the password (already copied).',
    'Wi-Fi 설정 열기: 이 네트워크를 선택하고 비밀번호를 붙여넣으세요(이미 복사됨).',
  ),
  'Mở Cài đặt Wi-Fi: chọn mạng này trong danh sách.': (
    'Open Wi-Fi settings: pick this network from the list.',
    'Wi-Fi 설정 열기: 목록에서 이 네트워크를 선택하세요.',
  ),
  'Vẫn dùng bảng đó: bấm vào góc dưới bên PHẢI để lưu, bên trái để huỷ.': (
    'Use the panel anyway: tap the bottom RIGHT corner to save, bottom left to cancel.',
    '그래도 창 사용: 오른쪽 아래를 탭하면 저장, 왼쪽 아래를 탭하면 취소됩니다.',
  ),
  'Vẫn dùng bảng': ('Use the panel', '창 사용'),
  'Mở Cài đặt Wi-Fi': ('Open Wi-Fi settings', 'Wi-Fi 설정 열기'),
  // Bản đồ
  'Bản đồ': ('Map', '지도'),
  'Chưa có Wi-Fi nào có vị trí.': ('No Wi-Fi has a location yet.', '위치가 저장된 Wi-Fi가 없습니다.'),
  'Không tìm được đường': ('No route found', '경로를 찾을 수 없습니다'),
  'Chưa biết vị trí của bạn': ('Your location is unknown', '현재 위치를 알 수 없습니다'),
  'Đi bộ': ('Walk', '도보'),
  'Xe máy': ('Motorbike', '오토바이'),
  'Ô tô': ('Car', '자동차'),
  'Chi tiết': ('Details', '상세 정보'),
  'Đóng': ('Close', '닫기'),
  '{0}p': ('{0}m', '{0}분'),
  '{0}h{1}p': ('{0}h{1}m', '{0}시간{1}분'),
  '{0} Wi-Fi ở gần nhau, chọn một': ('{0} Wi-Fi close together, pick one', '가까이 있는 Wi-Fi {0}개, 하나를 선택하세요'),
  'Đang tìm địa chỉ…': ('Finding address…', '주소 찾는 중…'),
  'Không tìm được địa chỉ': ('Address not found', '주소를 찾을 수 없습니다'),
  'Gần {0}': ('Near {0}', '{0} 근처'),
  'Địa chỉ': ('Addresses', '주소'),
  // Mã QR
  'Mã QR chia sẻ': ('Share QR code', 'QR 코드 공유'),
  'Mã QR Wi-Fi': ('Wi-Fi QR code', 'Wi-Fi QR 코드'),
  'Mật khẩu: {0}': ('Password: {0}', '비밀번호: {0}'),
  'Đồng bộ từ máy': ('Sync from phone', '기기에서 동기화'),
  'Đồng bộ Wi-Fi từ máy': ('Sync Wi-Fi from phone', '기기의 Wi-Fi 동기화'),
  'Lấy mật khẩu Wi-Fi điện thoại đã lưu vào app, không cần máy tính. Cần Shizuku.':
      ('Import the phone\'s saved Wi-Fi passwords into the app, no computer needed. Requires Shizuku.',
        '컴퓨터 없이 기기에 저장된 Wi-Fi 비밀번호를 앱으로 가져옵니다. Shizuku가 필요합니다.'),
  'Cần cài Shizuku': ('Shizuku required', 'Shizuku 필요'),
  'Tính năng này mượn quyền của Shizuku để đọc Wi-Fi đã lưu. Hãy cài Shizuku rồi quay lại.':
      ('This feature borrows Shizuku\'s permissions to read saved Wi-Fi. Install Shizuku, then come back.',
        '이 기능은 저장된 Wi-Fi를 읽기 위해 Shizuku 권한을 사용합니다. Shizuku를 설치한 뒤 다시 시도하세요.'),
  'Tải Shizuku': ('Get Shizuku', 'Shizuku 받기'),
  'Chưa bật Shizuku': ('Shizuku not running', 'Shizuku가 실행 중이 아님'),
  'Mở Shizuku và kích hoạt (qua Gỡ lỗi không dây hoặc máy tính), rồi thử lại.':
      ('Open Shizuku and start it (via wireless debugging or a computer), then try again.',
        'Shizuku를 열어 (무선 디버깅 또는 컴퓨터로) 실행한 뒤 다시 시도하세요.'),
  'Mở Shizuku': ('Open Shizuku', 'Shizuku 열기'),
  'Shizuku chưa sẵn sàng': ('Shizuku not ready', 'Shizuku 준비 안 됨'),
  'Mở Shizuku và kích hoạt (qua Gỡ lỗi không dây hoặc máy tính), rồi thử lại. Chưa cài thì tải Shizuku trước.':
      ('Open Shizuku and start it (via wireless debugging or a computer), then try again. Install it first if you haven\'t.',
        'Shizuku를 열어 (무선 디버깅 또는 컴퓨터로) 실행한 뒤 다시 시도하세요. 설치하지 않았다면 먼저 설치하세요.'),
  'Chưa được cấp quyền Shizuku.': ('Shizuku permission not granted.', 'Shizuku 권한이 허용되지 않았습니다.'),
  'Đã đồng bộ {0} mạng từ máy.': ('Synced {0} networks from the phone.', '기기에서 네트워크 {0}개를 동기화했습니다.'),
  'Đồng bộ thất bại.': ('Sync failed.', '동기화에 실패했습니다.'),
  'Bản Shizuku này quá cũ.': ('This Shizuku version is too old.', '이 Shizuku 버전이 너무 오래되었습니다.'),
  // Đồng bộ
  'Đồng bộ': ('Sync', '동기화'),
  'Đồng bộ với máy': ('Sync with phone', '휴대전화와 동기화'),
  'Đã đồng bộ với máy': ('Synced with phone', '휴대전화와 동기화했습니다'),
  'Đã khớp với máy, {0} mạng': ('Already in sync, {0} networks', '이미 동기화됨, 네트워크 {0}개'),
  'Không đọc được danh sách mạng của máy': ("Could not read the phone's saved networks", '휴대전화에 저장된 네트워크를 읽을 수 없습니다'),
  'Thêm {0} mạng máy đã lưu. Android không cho biết mật khẩu của chúng.': (
    'Add {0} networks saved on the phone. Android does not reveal their passwords.',
    '휴대전화에 저장된 네트워크 {0}개를 추가합니다. Android는 비밀번호를 알려주지 않습니다.',
  ),
  'Xoá {0} mạng máy không còn lưu, gồm cả mật khẩu và vị trí.': (
    'Remove {0} networks no longer saved on the phone, including passwords and locations.',
    '휴대전화에 더 이상 없는 네트워크 {0}개를 비밀번호, 위치와 함께 삭제합니다.',
  ),
  // Mật khẩu mẫu
  'Mật khẩu mẫu': ('Sample passwords', '샘플 비밀번호'),
  'Mật khẩu mẫu để app thử khi quét Wi-Fi.': (
    'Sample passwords the app tries when scanning Wi-Fi.',
    '스캔할 때 앱이 시도하는 샘플 비밀번호입니다.',
  ),
  'Chưa có mật khẩu Wi-Fi nào.\nBấm Thêm để lưu mật khẩu cho một mạng.': (
    'No Wi-Fi passwords yet.\nTap Add to save a password for a network.',
    '아직 Wi-Fi 비밀번호가 없습니다.\n추가를 눌러 네트워크 비밀번호를 저장하세요.',
  ),
  'Chưa có mật khẩu nào.\nBấm Thêm để lưu một mật khẩu mẫu.': (
    'No sample passwords yet.\nTap Add to save one.',
    '샘플 비밀번호가 없습니다.\n추가를 눌러 저장하세요.',
  ),
  'Các mật khẩu mẫu app sẽ thử cho từng mạng khi quét. Mật khẩu của từng mạng được lưu trong Lịch sử.': (
    'Sample passwords the app tries for each network when scanning. Each network\'s own password is kept in History.',
    '검색할 때 각 네트워크에 시도할 샘플 비밀번호입니다. 각 네트워크의 비밀번호는 기록에 저장됩니다.',
  ),
  'Mật khẩu này đã có trong sổ': ('This password is already in the book', '이미 목록에 있는 비밀번호입니다'),
  'Đã thêm mật khẩu vào sổ': ('Password added to the book', '비밀번호를 목록에 추가했습니다'),
  'Thêm mật khẩu Wi-Fi': ('Add Wi-Fi password', 'Wi-Fi 비밀번호 추가'),
  'Sửa mật khẩu Wi-Fi': ('Edit Wi-Fi password', 'Wi-Fi 비밀번호 수정'),
  'Tên mạng (SSID)': ('Network name (SSID)', '네트워크 이름(SSID)'),
  'Loại bảo mật': ('Security type', '보안 유형'),
  'Tên mạng không được để trống': ('Network name cannot be empty', '네트워크 이름을 입력하세요'),
  'Xoá mật khẩu': ('Remove password', '비밀번호 삭제'),
  'Lưu mật khẩu': ('Save password', '비밀번호 저장'),
  'Xoá mật khẩu của "{0}"?': ('Remove the password for "{0}"?', '"{0}"의 비밀번호를 삭제할까요?'),
  'Mật khẩu bị xoá khỏi sổ. Mạng vẫn còn trong lịch sử và trên điện thoại.': (
    'The password is removed from the book. The network stays in history and on your phone.',
    '보관함에서 비밀번호를 삭제합니다. 네트워크는 기록과 휴대전화에 그대로 남습니다.',
  ),
  'Đã xoá mật khẩu của "{0}"': ('Removed the password for "{0}"', '"{0}"의 비밀번호를 삭제했습니다'),
  'Đã lưu mật khẩu cho "{0}"': ('Saved the password for "{0}"', '"{0}"의 비밀번호를 저장했습니다'),
  'Không lưu được mật khẩu': ('Could not save the password', '비밀번호를 저장할 수 없습니다'),
  'Đã lưu': ('Saved', '저장됨'),
  'Đã lưu ({0})': ('Saved ({0})', '저장됨 ({0})'),
  'Mật khẩu thông dụng': ('Common passwords', '자주 쓰이는 비밀번호'),
  'Mật khẩu thông dụng ({0})': ('Common passwords ({0})', '자주 쓰이는 비밀번호 ({0})'),
  'Tổng cộng {0} mật khẩu mẫu': ('{0} sample passwords in total', '샘플 비밀번호 총 {0}개'),
  'Lưu cho mạng': ('Save for a network', '네트워크에 저장'),
  // Quên mạng
  'Quên mạng này': ('Forget this network', '이 네트워크 저장 안 함'),
  'Quên': ('Forget', '저장 안 함'),
  'Quên "{0}"?': ('Forget "{0}"?', '"{0}"을(를) 저장 안 할까요?'),
  'Điện thoại sẽ quên mạng này và không tự kết nối nữa. Tên, mật khẩu và vị trí trong wifiMaster cũng bị xoá.': (
    'Your phone will forget this network and stop joining it. Its name, password and location are also removed from wifiMaster.',
    '휴대전화에서 이 네트워크를 삭제하고 더 이상 자동으로 연결하지 않습니다. wifiMaster의 이름, 비밀번호, 위치도 삭제됩니다.',
  ),
  'Đã quên "{0}"': ('Forgot "{0}"', '"{0}"을(를) 삭제했습니다'),
  'Không quên được mạng này': ('Could not forget this network', '이 네트워크를 삭제할 수 없습니다'),
  'Cần bạn quên trong Cài đặt': ('Forget it in Settings', '설정에서 삭제하세요'),
  'iOS chỉ cho app quên mạng do chính app kết nối. Bạn hãy mở Cài đặt, vào Wi-Fi, chọn "{0}" rồi bấm Quên mạng này.': (
    'iOS only lets apps forget networks they joined. Open Settings, go to Wi-Fi, choose "{0}", then tap Forget This Network.',
    'iOS에서는 앱이 직접 연결한 네트워크만 삭제할 수 있습니다. 설정의 Wi-Fi에서 "{0}"을(를) 선택하고 이 네트워크 지우기를 누르세요.',
  ),
  'Khi bấm mở, wifiMaster sẽ xoá mạng này khỏi lịch sử.': (
    'Opening Settings also removes this network from wifiMaster.',
    '설정을 열면 wifiMaster 기록에서도 이 네트워크가 삭제됩니다.',
  ),
  'Mở Cài đặt': ('Open Settings', '설정 열기'),
  'Thu gọn': ('Collapse', '접기'),
  'Mở rộng': ('Expand', '펼치기'),
  'Vị trí của tôi': ('My location', '내 위치'),
  'Dữ liệu bản đồ': ('Map data', '지도 데이터'),
  'Chỉ đường': ('Routing', '경로'),
  // Lỗi từ phần native
  'Chưa cấp quyền vị trí': ('Location permission not granted', '위치 권한이 없습니다'),
  'Đang có yêu cầu kết nối khác': ('Another connection is in progress', '다른 연결이 진행 중입니다'),
  'Loại bảo mật này phải kết nối trong Cài đặt': (
    'Connect to this security type from Settings',
    '이 보안 유형은 설정에서 연결하세요',
  ),
  // Cài đặt
  'Cài đặt': ('Settings', '설정'),
  'Ngôn ngữ': ('Language', '언어'),
  'Theo hệ thống': ('System default', '시스템 기본값'),
  'Wi-Fi thông minh': ('Smart Wi-Fi', '스마트 Wi-Fi'),
  'Tự động lưu khi chạy nền': ('Auto-save in the background', '백그라운드에서 자동 저장'),
  'Cần bật để dùng các mục bên dưới.': ('Required for the options below.', '아래 기능을 사용하려면 켜야 합니다.'),
  'Gợi ý Wi-Fi tốt hơn': ('Suggest better Wi-Fi', '더 좋은 Wi-Fi 추천'),
  'Báo khi gần bạn có mạng đã lưu tốt hơn mạng đang dùng.': (
    'Notifies you when a better saved network is nearby.',
    '근처에 더 좋은 저장된 네트워크가 있으면 알려줍니다.',
  ),
  'Ưu tiên': ('Prefer', '우선순위'),
  'Tốc độ': ('Speed', '속도'),
  'Cân bằng': ('Balanced', '균형'),
  'Ổn định': ('Stability', '안정성'),
  'Báo Wi-Fi khả dụng': ('Notify about available Wi-Fi', '사용 가능한 Wi-Fi 알림'),
  'Khi bạn tắt Wi-Fi và tới nơi có mạng đã lưu.': (
    'When Wi-Fi is off and you reach a place with saved networks.',
    'Wi-Fi가 꺼진 상태에서 저장된 네트워크가 있는 곳에 도착하면 알려줍니다.',
  ),
  'Cho phép quét khi Wi-Fi tắt': ('Allow scanning while Wi-Fi is off', 'Wi-Fi가 꺼져 있을 때 검색 허용'),
  'Cần bật để app báo được khi Wi-Fi đang tắt.': (
    'Needed for notifications while Wi-Fi is off.',
    'Wi-Fi가 꺼져 있을 때 알림을 받으려면 필요합니다.',
  ),
  'iOS không cho ứng dụng quét hay tự chuyển Wi-Fi.': (
    'iOS does not let apps scan or switch Wi-Fi automatically.',
    'iOS에서는 앱이 Wi-Fi를 검색하거나 자동으로 전환할 수 없습니다.',
  ),
  // Thử mật khẩu trong sổ
  'Thử mật khẩu trong sổ': ('Test saved passwords', '저장된 비밀번호 테스트'),
  'Đang thử mật khẩu cho các mạng đang thấy…': (
    'Testing passwords for visible networks…',
    '주변 네트워크의 비밀번호를 테스트하는 중…',
  ),
  'Đang chuẩn bị…': ('Preparing…', '준비 중…'),
  'Đã thử {0}/{1}: {2}': ('Tested {0}/{1}: {2}', '{0}/{1} 테스트: {2}'),
  'Đã thử {0}/{1} mật khẩu': ('Tried {0}/{1} passwords', '{0}/{1} 비밀번호 시도'),
  'Tiến độ: {0}/{1} mạng': ('Progress: {0}/{1} networks', '진행: {0}/{1} 네트워크'),
  'Quên mật khẩu đã thử sai (quét lại từ đầu)': (
    'Forget failed passwords (rescan from scratch)',
    '실패한 비밀번호 잊기 (처음부터 다시 검색)',
  ),
  'Xoá nhớ dò mật khẩu của riêng mạng này.': (
    'Clears the password-scan memory for this network only.',
    '이 네트워크의 비밀번호 검색 기록만 지웁니다.',
  ),
  'Chưa nhớ mật khẩu sai nào cho "{0}"': (
    'No failed passwords remembered for "{0}"',
    '"{0}"에 대해 기억된 실패 비밀번호가 없습니다',
  ),
  'Đã quên {0} mật khẩu từng thử sai cho "{1}". Lần sau sẽ thử lại.': (
    'Forgot {0} previously failed passwords for "{1}". They will be retried next time.',
    '"{1}"의 실패한 비밀번호 {0}개를 잊었습니다. 다음에 다시 시도합니다.',
  ),
  'Đang thử mạng:': ('Trying network:', '시도 중인 네트워크:'),
  'Mật khẩu:': ('Password:', '비밀번호:'),
  'Đã tìm được ({0})': ('Found ({0})', '찾음 ({0})'),
  'Mật khẩu đúng': ('Correct passwords', '올바른 비밀번호'),
  '{0} mạng thử nhưng sai mật khẩu': ('{0} networks had wrong passwords', '{0}개 네트워크의 비밀번호가 틀렸습니다'),
  '{0} mạng máy không cho thử tự động': (
    '{0} networks could not be tested on this device',
    '{0}개 네트워크는 이 기기에서 테스트할 수 없습니다',
  ),
  '{0} mạng bị bỏ qua': ('{0} networks skipped', '{0}개 네트워크 건너뜀'),
  'Không có mạng nào để thử': ('No networks to test', '테스트할 네트워크가 없습니다'),
  'Máy không cho app thử tự động trên một số mạng. Hãy kết nối thủ công trong Cài đặt Wi-Fi.': (
    'This device blocks automatic testing for some networks. Connect manually in Wi-Fi settings.',
    '이 기기는 일부 네트워크의 자동 테스트를 차단합니다. Wi-Fi 설정에서 직접 연결하세요.',
  ),
  'Tìm thấy {0} mật khẩu đúng': ('Found {0} correct passwords', '올바른 비밀번호 {0}개를 찾았습니다'),
};
