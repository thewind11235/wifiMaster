import 'dart:async';

import 'package:flutter/material.dart';

import 'community_sheet.dart';
import 'history_page.dart';
import 'l10n.dart';
import 'neon_theme.dart';
import 'places.dart';
import 'route_bar.dart';
import 'routes.dart';
import 'sharing.dart';
import 'wifi.dart';
import 'wifi_map.dart';
import 'wifi_qr.dart';

class MapPage extends StatefulWidget {
  final List<Wifi> wifis;
  final String? current;
  final Position? here;

  /// Mạng cần chỉ đường tới ngay khi mở (từ Lịch sử). [targetSeq] tăng mỗi lần yêu cầu mới.
  final Wifi? target;
  final int targetSeq;

  /// Thay được trong test, vì bản đồ thật là view native.
  final Widget Function(MapView view) map;

  const MapPage({
    super.key,
    required this.wifis,
    required this.current,
    required this.here,
    this.target,
    this.targetSeq = 0,
    this.map = WifiMap.new,
  });
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  MapHandle? _map;
  late List<Wifi> _points = _usable();

  // Điểm đang chọn và tuyến đường tới đó.
  Wifi? _selected;
  String? _address; // địa chỉ vừa tra, khi trong lịch sử chưa có
  bool _addressLoading = false;
  // Kết quả theo từng cách đi: chưa có khoá = đang tải, null = không tìm được.
  Map<TravelMode, RoutePath?> _paths = {};
  TravelMode _mode = TravelMode.motorbike;
  TravelMode? _preferred; // cách đi người dùng đã chọn, nhớ cho lần sau
  int _routeSeq = 0;
  int _seenTargetSeq = 0; // targetSeq đã xử lý, để chỉ chỉ đường khi có yêu cầu mới
  bool _credit = true;
  Timer? _creditTimer;

  @override
  void initState() {
    super.initState();
    _loadPreferred();
    community.addListener(_onCommunity);
    myShared.addListener(_onCommunity);
    _seenTargetSeq = widget.targetSeq;
    // Mở từ Lịch sử kèm điểm cần đến: chọn và chỉ đường sau khung hình đầu.
    final t = widget.target;
    if (t != null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _select(t); });
  }

  @override
  void didUpdateWidget(MapPage old) {
    super.didUpdateWidget(old);
    if (!identical(old.wifis, widget.wifis)) _points = _usable();
    // Lịch sử vừa đổi: lấy thông tin mới của điểm đang chọn, bị xoá thì bỏ chọn.
    if (_selected case final old? when !_points.contains(old)) {
      _selected = _points.where((w) => w.ssid == old.ssid && w.shared == null).firstOrNull;
      if (_selected == null) {
        _routeSeq++;
        _paths = {};
      } else if (_selected!.lat != old.lat || _selected!.lng != old.lng) {
        _address = null; // địa chỉ vừa tra là của chỗ cũ
      }
    }
    // Có yêu cầu chỉ đường mới từ Lịch sử.
    if (widget.targetSeq != _seenTargetSeq) {
      _seenTargetSeq = widget.targetSeq;
      final t = widget.target;
      if (t != null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _select(t); });
    } else if (old.here == null && widget.here != null && _selected != null && _paths.isEmpty) {
      // Vừa có vị trí hiện tại: vẽ tuyến cho điểm đang chọn (lúc chọn chưa có vị trí).
      final sel = _selected!;
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _select(sel); });
    }
  }

  @override
  void dispose() {
    _creditTimer?.cancel();
    community.removeListener(_onCommunity);
    myShared.removeListener(_onCommunity);
    super.dispose();
  }

  /// Wi-Fi trong lịch sử có vị trí, cộng với mạng cộng đồng chia sẻ (bỏ mạng máy đã có).
  /// Mạng trong lịch sử được gắn bản ghi cộng đồng trùng (nếu có) để vote / báo cáo.
  List<Wifi> _usable() {
    final all = community.value, mine = myShared.value;
    return [
      for (final w in widget.wifis)
        if (w.hasLocation) switch (communityMatch(w, all, mine: mine)) { final n? => w.linked(n), null => w },
      ...communityWifis(all, widget.wifis),
    ];
  }

  void _onCommunity() {
    if (!mounted) return;
    setState(() {
      _points = _usable();
      // Mạng đang chọn vừa bị ẩn (báo cáo): bỏ chọn.
      if (_selected case final s? when s.shared != null) {
        final now = _points.where((w) => w.shared?.id == s.shared!.id).firstOrNull;
        if (now == null) {
          _selected = null;
          _routeSeq++;
          _paths = {};
        } else {
          _selected = now; // bản ghi mới (vd. vừa báo cáo): ghim đang chọn đổi màu theo
        }
      } else if (_selected case final s?) {
        // Mạng trong lịch sử: lấy bản sao mới (bản ghi cộng đồng vừa đổi).
        _selected = _points.where((w) => w.shared == null && w.ssid == s.ssid).firstOrNull ?? s;
      }
    });
  }

  Future<void> _loadPreferred() async {
    try {
      _preferred ??= TravelMode.values.asNameMap()[await Api.get('travelMode')];
    } catch (_) {
      // Không đọc được thì dùng mặc định: xe máy.
    }
  }

  /// Chạm vào một điểm: lúc này mới hỏi đường và vẽ tuyến.
  Future<void> _select(Wifi wifi) async {
    final seq = ++_routeSeq; // chạm điểm khác trong lúc chờ thì bỏ kết quả cũ
    final here = widget.here;
    setState(() {
      _selected = wifi;
      _address = null;
      _addressLoading = places.of(wifi) == null;
      _paths = {};
      _mode = _preferred ?? TravelMode.motorbike;
    });
    if (!Places.detailed(wifi.address)) unawaited(_findAddress(wifi, seq));
    if (here == null) return;
    // Cách đi đang chọn trước, hai cách còn lại sau, để người dùng so sánh thời gian.
    while (mounted && seq == _routeSeq) {
      final mode = [_mode, ...TravelMode.values].where((m) => !_paths.containsKey(m)).firstOrNull;
      if (mode == null) return;
      await _fetch(here, wifi, mode, seq);
    }
  }

  Future<void> _findAddress(Wifi wifi, int seq) async {
    String? found;
    try {
      found = await places.find(wifi, wanted: () => mounted && seq == _routeSeq);
    } catch (_) {
      // Máy chủ bận: thử dịch vụ của hệ điều hành bên dưới.
    }
    if (!mounted || seq != _routeSeq) return;
    try {
      // Mạng cộng đồng không có trong máy: không lưu địa chỉ vào lịch sử.
      if (found == null && wifi.address == null && wifi.shared == null) found = await Api.address(wifi).timeout(const Duration(seconds: 20));
    } catch (_) {
      // Mất mạng hoặc máy không hỗ trợ: thanh bên dưới báo không tìm được.
    }
    if (!mounted || seq != _routeSeq) return;
    setState(() {
      _address = found;
      _addressLoading = false;
    });
  }

  /// Nhiều Wi-Fi sát nhau thì hỏi người dùng muốn cái nào.
  Future<void> _pick(List<Wifi> group) async {
    if (group.isEmpty) return;
    if (group.length == 1) return _select(group.first);
    bool mine(Wifi w) => w.ssid == widget.current;
    final sorted = [...group]..sort((a, b) {
        if (mine(a) != mine(b)) return mine(a) ? -1 : 1;
        return (b.updated ?? DateTime(0)).compareTo(a.updated ?? DateTime(0));
      });
    final chosen = await showModalBottomSheet<Wifi>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.6),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('{0} Wi-Fi ở gần nhau, chọn một', [sorted.length]), style: Theme.of(c).textTheme.titleMedium),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.builder(
              shrinkWrap: sorted.length < 20,
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: sorted.length,
              itemBuilder: (_, i) {
                final w = sorted[i];
                return ListTile(
                  selected: identical(w, _selected),
                  leading: Icon(w.shared != null ? Icons.public : Icons.wifi_rounded),
                  title: Text(w.ssid, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(mine(w)
                      ? tr('Đang kết nối')
                      : [
                          if (w.shared != null) tr('Cộng đồng chia sẻ'),
                          securityLabel(w.security),
                          if (w.updated case final t?)
                            tr('Cập nhật {0}', [MaterialLocalizations.of(c).formatShortDate(t)]),
                        ].join(' · ')),
                  onTap: () => Navigator.pop(c, w),
                );
              },
            ),
          ),
        ]),
      ),
    );
    if (chosen != null && mounted) await _select(chosen);
  }

  Future<void> _fetch(Position here, Wifi wifi, TravelMode mode, int seq) async {
    bool wanted() => mounted && seq == _routeSeq;
    RoutePath? path;
    try {
      path = await routes.path(here, wifi, mode, wanted: wanted);
    } catch (_) {
      // Mất mạng hoặc máy chủ bận: bảng bên dưới báo không tìm được đường.
    }
    if (!wanted()) return;
    setState(() => _paths[mode] = path);
    if (mode == _mode) _fit(path);
  }

  Future<void> _choose(TravelMode mode) async {
    final here = widget.here, wifi = _selected;
    if (here == null || wifi == null) return;
    setState(() => _mode = _preferred = mode);
    unawaited(Api.set('travelMode', mode.name).catchError((_) {}));
    final failed = _paths.containsKey(mode) && _paths[mode] == null;
    if (failed) {
      setState(() => _paths.remove(mode)); // chạm lại để thử lại
      await _fetch(here, wifi, mode, _routeSeq);
    } else {
      _fit(_paths[mode]);
    }
  }

  void _fit(RoutePath? path) {
    final here = widget.here, wifi = _selected;
    if (path == null || here == null || wifi == null) return;
    unawaited(_map?.fit([here, (lat: wifi.lat!, lng: wifi.lng!), ...path.points]));
  }

  void _clear() {
    if (_selected == null) return;
    _routeSeq++;
    setState(() {
      _selected = null;
      _paths = {};
    });
  }

  void _open(Wifi wifi) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      child: wifi.shared != null ? CommunityCard(wifi: wifi, here: widget.here) : WifiCard(
        wifi: wifi,
        connected: wifi.ssid == widget.current,
        here: widget.here,
        onShowOnMap: (w) { Navigator.pop(c); _select(w); },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final here = widget.here, wifi = _selected;
    return Stack(children: [
      Positioned.fill(
        child: widget.map(MapView(
          points: _points,
          current: widget.current,
          here: here,
          selected: wifi,
          route: _paths[_mode]?.points,
          onReady: (m) {
            _map = m;
            _creditTimer ??= Timer(const Duration(seconds: 5), () => setState(() => _credit = false));
          },
          onSelect: _pick,
          onEmptyTap: _clear,
          onArea: (a) => unawaited(loadArea(a)),
        )),
      ),
      if (_points.isEmpty)
        Align(
          alignment: Alignment.topCenter,
          child: NeonCard(
            accent: NeonColors.cyan,
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.location_off_outlined, size: 18, color: NeonColors.cyan),
              const SizedBox(width: 10),
              Flexible(child: Text(tr('Chưa có Wi-Fi nào có vị trí.'))),
            ]),
          ),
        ),
      // Giấy phép OSM yêu cầu ghi nguồn nhưng cho ẩn sau 5 giây; nguồn đầy đủ ở Cài đặt.
      Positioned(
        left: 8,
        bottom: 2,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: _credit ? 1 : 0,
            duration: const Duration(milliseconds: 400),
            child: Text(
              'OpenFreeMap © OpenMapTiles · © OpenStreetMap',
              style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: .55)),
            ),
          ),
        ),
      ),
      Positioned(
        left: 12,
        right: 12,
        bottom: 18,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          if (here != null)
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: neonGlow(NeonColors.cyan, blur: 14, alpha: 0.35),
              ),
              child: FloatingActionButton.small(
                tooltip: tr('Vị trí của tôi'),
                backgroundColor: NeonColors.surface,
                foregroundColor: NeonColors.cyan,
                shape: CircleBorder(side: BorderSide(color: NeonColors.cyan.withValues(alpha: 0.6))),
                onPressed: () => _map?.moveTo(here, 16),
                child: const Icon(Icons.my_location_rounded),
              ),
            ),
          if (wifi != null) ...[
            const SizedBox(height: 10),
            RouteBar(
              wifi: wifi,
              connected: wifi.ssid == widget.current,
              address: places.of(wifi) ?? _address,
              addressLoading: _addressLoading,
              located: here != null,
              arrived: here != null &&
                  distanceMeters(here, (lat: wifi.lat!, lng: wifi.lng!)) < 20,
              mode: _mode,
              paths: _paths,
              onMode: _choose,
              onDetails: () => _open(wifi),
              onShare: () => showWifiQr(context, wifi),
              onClose: _clear,
            ),
          ],
        ]),
      ),
    ]);
  }
}
