import 'package:flutter/material.dart';

import 'community_sheet.dart';
import 'l10n.dart';
import 'neon_theme.dart';
import 'routes.dart';
import 'wifi.dart';
import 'wifi_qr.dart';

/// Thanh nổi: thông tin Wi-Fi và địa chỉ ở trên, một hàng chọn cách đi ở dưới. Thu gọn thì chỉ còn hàng dưới.
class RouteBar extends StatefulWidget {
  final Wifi wifi;
  final bool connected;

  /// Null: không có địa chỉ, hoặc đang tra nếu [addressLoading].
  final String? address;
  final bool addressLoading;
  final bool located; // đã biết vị trí người dùng
  final bool arrived; // điểm đến ngay tại đây
  final TravelMode mode;

  /// Chưa có khoá = đang tải, null = không có đường.
  final Map<TravelMode, RoutePath?> paths;
  final ValueChanged<TravelMode> onMode;
  final VoidCallback onDetails, onShare, onClose;

  const RouteBar({
    super.key,
    required this.wifi,
    required this.connected,
    required this.address,
    required this.addressLoading,
    required this.located,
    required this.arrived,
    required this.mode,
    required this.paths,
    required this.onMode,
    required this.onDetails,
    required this.onShare,
    required this.onClose,
  });

  @override
  State<RouteBar> createState() => _RouteBarState();
}

class _RouteBarState extends State<RouteBar> {
  static const _anim = Duration(milliseconds: 220);
  bool _open = true;

  static IconData _icon(TravelMode m) => switch (m) {
    TravelMode.foot => Icons.directions_walk_rounded,
    TravelMode.motorbike => Icons.two_wheeler_rounded,
    TravelMode.car => Icons.directions_car_rounded,
  };

  static String _name(TravelMode m) => switch (m) {
    TravelMode.foot => tr('Đi bộ'),
    TravelMode.motorbike => tr('Xe máy'),
    TravelMode.car => tr('Ô tô'),
  };

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final w = widget.wifi;
    final small = Theme.of(context).textTheme.bodySmall!.copyWith(color: c.onSurfaceVariant);
    final failed = widget.paths.containsKey(widget.mode) && widget.paths[widget.mode] == null;
    final problem = !widget.located
        ? tr('Chưa biết vị trí của bạn')
        : failed
        ? tr('Không tìm được đường')
        : null;
    return Container(
      decoration: BoxDecoration(
        color: NeonColors.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: NeonColors.cyan.withValues(alpha: 0.4), width: 1.2),
        boxShadow: [
          ...neonGlow(NeonColors.cyan, blur: 20, alpha: 0.2),
          const BoxShadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: AnimatedSize(
          duration: _anim,
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (_open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(w.ssid,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        securityLabel(w.security),
                        if (widget.connected)
                          tr('Đang kết nối')
                        else if (w.updated case final t?)
                          tr('Cập nhật {0}', [timeLabel(t)]),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: small,
                    ),
                    const SizedBox(height: 4),
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(Icons.place_outlined, size: 16, color: c.primary),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          widget.address ?? (widget.addressLoading ? tr('Đang tìm địa chỉ…') : tr('Không tìm được địa chỉ')),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      ),
                    ]),
                    // Mạng có trên bản đồ chung: vote và báo cáo ngay tại đây.
                    if (w.community case final n?)
                      CommunityActions(key: ValueKey(n.id), network: n, onDeleted: widget.onClose),
                  ]),
                ),
                wifiShareSlot(context, w, iconSize: 22, onQr: widget.onShare),
                _button(Icons.info_outline_rounded, tr('Chi tiết'), widget.onDetails),
              ]),
            ),
          // Có lỗi thì luôn hiện dòng này để người dùng biết.
          if (problem != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(problem, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.error, fontSize: 13)),
              ),
            ),
          SizedBox(
            height: 50,
            child: Row(children: [
              const SizedBox(width: 7),
              if (widget.located)
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, box) => Row(children: [
                      for (final m in TravelMode.values)
                        AnimatedContainer(
                          duration: _anim,
                          curve: Curves.easeOutCubic,
                          width: box.maxWidth * (m == widget.mode ? .46 : .27),
                          child: _chip(m, c),
                        ),
                    ]),
                  ),
                )
              else
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 9),
                    child: Text(w.ssid, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              _button(
                _open ? Icons.expand_more_rounded : Icons.expand_less_rounded,
                _open ? tr('Thu gọn') : tr('Mở rộng'),
                () => setState(() => _open = !_open),
              ),
              _button(Icons.close_rounded, tr('Đóng'), widget.onClose),
              const SizedBox(width: 6),
            ]),
          ),
        ]),
      ),
      ),
    );
  }

  Widget _chip(TravelMode m, ColorScheme c) {
    final on = m == widget.mode;
    final path = widget.paths[m];
    final loading = !widget.paths.containsKey(m);
    final fg = on ? c.onPrimary : c.onSurfaceVariant;
    final text = loading
        ? '…'
        : path == null
        ? '—'
        : !on
        ? durationShort(path.seconds)
        : widget.arrived
        ? tr('Ngay tại đây')
        : '${durationShort(path.seconds)} · ${lengthLabel(path.meters)}';
    return Tooltip(
      message: _name(m),
      child: Semantics(
        button: true,
        selected: on,
        label: _name(m),
        child: InkWell(
          borderRadius: BorderRadius.circular(19),
          onTap: () => widget.onMode(m),
          child: Center(
            child: AnimatedContainer(
              duration: _anim,
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: on ? NeonColors.cyan : Colors.transparent,
                borderRadius: BorderRadius.circular(19),
                boxShadow: on ? neonGlow(NeonColors.cyan, blur: 12, alpha: 0.35) : null,
              ),
              alignment: Alignment.center,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (on && loading)
                    SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                  else
                    Icon(_icon(m), size: 19, color: fg),
                  const SizedBox(width: 4),
                  Text(text, style: TextStyle(fontSize: 13, color: fg, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static Widget _button(IconData icon, String tip, VoidCallback onTap) => IconButton(
    tooltip: tip,
    icon: Icon(icon, size: 22),
    onPressed: onTap,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 36, height: 44),
    style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
  );
}
