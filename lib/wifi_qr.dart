import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import 'l10n.dart';
import 'main.dart';
import 'neon_theme.dart';
import 'wifi.dart';

/// Nội dung mã QR Wi-Fi chuẩn, camera của Android và iPhone đều hiểu.
/// WPA3 cũng ghi là WPA, theo đúng đặc tả của Wi-Fi Alliance.
String wifiQr(String ssid, String security, String? password) {
  String esc(String s) => s.replaceAllMapped(RegExp(r'[\\;,":]'), (m) => '\\${m[0]}');
  if (security == 'OPEN' || security == 'OWE') return 'WIFI:T:nopass;S:${esc(ssid)};;';
  return 'WIFI:T:${security == 'WEP' ? 'WEP' : 'WPA'};S:${esc(ssid)};P:${esc(password!)};;';
}

/// Ô chia sẻ Wi-Fi dùng chung cho mọi màn hình (Lịch sử, bản đồ, thẻ cộng đồng):
/// mạng có mật khẩu hiện nút QR để chia sẻ; mạng mở không cần QR nên chỉ ghi "Free".
Widget wifiShareSlot(BuildContext context, Wifi w, {double iconSize = 20, VoidCallback? onQr}) {
  if (!w.shareable) return const SizedBox.shrink();
  if (!w.hasPassword) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: const NeonBadge(text: 'Free', color: NeonColors.green),
    );
  }
  return IconButton(
    tooltip: tr('Mã QR chia sẻ'),
    icon: Icon(Icons.qr_code_rounded, size: iconSize, color: NeonColors.cyan),
    onPressed: onQr ?? () => showWifiQr(context, w),
  );
}

/// Hiện mã QR để người khác quét vào mạng.
Future<void> showWifiQr(BuildContext context, Wifi w) async {
  String? password = w.shared?.password;
  if (w.hasPassword && password == null) {
    try {
      password = await Api.password(w.ssid);
    } on PlatformException {
      // Báo lỗi bên dưới.
    }
    if (!context.mounted) return;
    if (password == null) return toast(context, tr('Không đọc được mật khẩu'));
  }
  final code = wifiQr(w.ssid, w.security, password);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(
          w.ssid,
          textAlign: TextAlign.center,
          style: Theme.of(c).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        if (password != null && password.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: NeonColors.bg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: NeonColors.cyan.withValues(alpha: 0.35)),
            ),
            child: SelectableText(
              tr('Mật khẩu: {0}', [password]),
              textAlign: TextAlign.center,
              style: Theme.of(c).textTheme.titleMedium?.copyWith(
                fontFamily: 'monospace',
                color: NeonColors.cyan,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: NeonColors.cyan.withValues(alpha: 0.65), width: 1.5),
            boxShadow: neonGlow(NeonColors.cyan, blur: 24, alpha: 0.3),
          ),
          child: ClipRRect(borderRadius: BorderRadius.circular(16), child: QrView(code)),
        ),
      ]),
    ),
  );
}

class QrView extends StatelessWidget {
  final String data;
  const QrView(this.data, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: tr('Mã QR Wi-Fi'),
    image: true,
    child: CustomPaint(
      size: const Size.square(264),
      painter: _QrPainter(QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M))),
    ),
  );
}

class _QrPainter extends CustomPainter {
  final QrImage image;
  _QrPainter(this.image);

  @override
  void paint(Canvas canvas, Size size) {
    // Luôn đen trên trắng, kể cả nền tối, chừa viền 4 ô: nhiều máy không quét được nếu thiếu.
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final n = image.moduleCount, cell = size.width / (n + 8);
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        if (image.isDark(r, c)) canvas.drawRect(Rect.fromLTWH((c + 4) * cell, (r + 4) * cell, cell, cell), ink);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
