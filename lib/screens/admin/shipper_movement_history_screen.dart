import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../services/shipper_movement_history_service.dart';
import 'widgets/shipper_movement_replay.dart';
import 'widgets/shipper_movement_workspace.dart';
import '../../core/utils/shipper_movement_replay_utils.dart';

String movementSourceLabel(String? source) => switch (source) {
  'GIA_LAP' => 'Nguồn ứng dụng',
  'GPS_MOCK' => 'Thiết bị báo vị trí mô phỏng',
  'GPS_THIET_BI' => 'GPS do thiết bị gửi',
  _ => 'Không rõ nguồn',
};
String _time(Object? value) {
  final t = DateTime.tryParse('$value')?.toLocal();
  if (t == null) return 'Không rõ thời gian';
  return '${t.day}/${t.month}/${t.year} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
}

class ShipperMovementHistoryView extends StatefulWidget {
  const ShipperMovementHistoryView({
    super.key,
    this.service,
    this.refreshInterval = const Duration(seconds: 10),
  });
  final ShipperMovementHistoryService? service;
  final Duration refreshInterval;
  @override
  State<ShipperMovementHistoryView> createState() =>
      _ShipperMovementHistoryViewState();
}

class _ShipperMovementHistoryViewState
    extends State<ShipperMovementHistoryView> {
  late final ShipperMovementHistoryService _service;
  final _search = TextEditingController();
  late DateTime _from, _until;
  List<Map<String, dynamic>> _items = [];
  bool _busy = false, _more = false;
  int _version = 0, _offset = 0;
  String _loadedQuery = '';
  String? _error;
  Timer? _refreshTimer;
  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ShipperMovementHistoryService();
    final now = DateTime.now();
    _until = DateTime(now.year, now.month, now.day + 1);
    _from = _until.subtract(const Duration(days: 7));
    _load();
    if (widget.refreshInterval > Duration.zero) {
      _refreshTimer = Timer.periodic(widget.refreshInterval, (_) {
        if (!_busy && _offset <= 30) _load(automatic: true);
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false, bool automatic = false}) async {
    if (more && _busy) return;
    final version = ++_version;
    final offset = more ? _offset : 0;
    if (!more && !automatic) _loadedQuery = _search.text.trim();
    setState(() {
      _busy = true;
      _error = null;
      if (!more && !automatic) _items = [];
    });
    try {
      final page = await _service.lookup(
        from: _from,
        until: _until,
        query: _loadedQuery,
        offset: offset,
      );
      if (!mounted || version != _version) return;
      setState(() {
        final seen = <String>{};
        _items = (more ? [..._items, ...page.items] : page.items)
            .where((r) => seen.add('${r['nhan_vien_id']}:${r['don_hang_id']}'))
            .toList();
        _offset = offset + page.items.length;
        _more = page.hasMore;
      });
    } on MovementHistoryException catch (e) {
      if (mounted && version == _version) setState(() => _error = e.message);
    } finally {
      if (mounted && version == _version) setState(() => _busy = false);
    }
  }

  Future<void> _dates() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31),
      initialDateRange: DateTimeRange(
        start: _from,
        end: _until.subtract(const Duration(days: 1)),
      ),
      helpText: 'Chọn tối đa 31 ngày',
    );
    if (range == null || !mounted) return;
    final end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    if (end.difference(range.start) > const Duration(days: 31)) {
      setState(() => _error = 'Chọn khoảng thời gian tối đa 31 ngày.');
      return;
    }
    setState(() {
      _from = range.start;
      _until = end;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Text(
          'Lịch sử di chuyển shipper chặng ngắn',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Đối chiếu hành trình theo từng đơn. Chỉ có dữ liệu từ khi bật chức năng và khi shipper mở màn dẫn đường; mất mạng hoặc đóng ứng dụng có thể thiếu điểm.',
        ),
        const SizedBox(height: 12),
        const Text('Danh sách tự làm mới mỗi 10 giây ở trang đầu.'),
        TextField(
          controller: _search,
          onSubmitted: (_) => _load(),
          decoration: InputDecoration(
            labelText: 'Tên shipper hoặc mã vận đơn',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Tìm hành trình',
              onPressed: () => _load(),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _dates,
              icon: const Icon(Icons.date_range),
              label: Text(
                '${_from.day}/${_from.month}/${_from.year} – ${_until.subtract(const Duration(days: 1)).day}/${_until.subtract(const Duration(days: 1)).month}/${_until.subtract(const Duration(days: 1)).year}',
              ),
            ),
            IconButton(
              tooltip: 'Làm mới hành trình',
              onPressed: _busy ? null : () => _load(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        if (!_busy && _error == null && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'Chưa có lịch sử di chuyển trong khoảng đã chọn. Không thể dựng lại hành trình cũ từ vị trí cuối cùng.',
            ),
          ),
        for (final row in _items)
          Card(
            child: ListTile(
              isThreeLine: true,
              leading: const Icon(Icons.route_outlined),
              title: Text('${row['ho_ten']} • ${row['ma_van_don']}'),
              subtitle: Text(
                '${_time(row['bat_dau'])} → ${_time(row['ket_thuc'])}\n${row['so_diem_gps']} điểm thiết bị · ${row['so_diem_gia_lap']} điểm ứng dụng/mô phỏng',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ShipperMovementDetailScreen(
                    journey: row,
                    from: _from,
                    until: _until,
                    service: _service,
                  ),
                ),
              ),
            ),
          ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_more && !_busy)
          OutlinedButton(
            onPressed: () => _load(more: true),
            child: const Text('Tải thêm hành trình'),
          ),
      ],
    ),
  );
}

/// Never join across long gaps, stages or different GPS/simulation sources.
List<List<Map<String, dynamic>>> movementSegments(
  List<Map<String, dynamic>> points,
) {
  final segments = <List<Map<String, dynamic>>>[];
  for (final point in points) {
    final lat = point['vi_do'], lon = point['kinh_do'];
    if (lat is! num ||
        lon is! num ||
        !lat.isFinite ||
        !lon.isFinite ||
        lat.abs() > 90 ||
        lon.abs() > 180) {
      segments.add([]);
      continue;
    }
    final previous = segments.isEmpty || segments.last.isEmpty
        ? null
        : segments.last.last;
    final time = DateTime.tryParse('${point['thoi_gian']}');
    final last = DateTime.tryParse('${previous?['thoi_gian']}');
    if (previous == null ||
        previous['nguon'] != point['nguon'] ||
        previous['trang_thai_don'] != point['trang_thai_don'] ||
        time == null ||
        last == null ||
        time.difference(last).isNegative ||
        time.difference(last) > const Duration(minutes: 5)) {
      segments.add([]);
    }
    segments.last.add(point);
  }
  return segments.where((s) => s.isNotEmpty).toList();
}

class ShipperMovementDetailScreen extends StatefulWidget {
  const ShipperMovementDetailScreen({
    super.key,
    required this.journey,
    required this.from,
    required this.until,
    required this.service,
    this.mapBuilder,
  });
  final Map<String, dynamic> journey;
  final DateTime from, until;
  final ShipperMovementHistoryService service;
  final Widget Function(List<Map<String, dynamic>>)? mapBuilder;
  @override
  State<ShipperMovementDetailScreen> createState() =>
      _ShipperMovementDetailScreenState();
}

class _ShipperMovementDetailScreenState
    extends State<ShipperMovementDetailScreen> {
  List<Map<String, dynamic>> _points = [];
  bool _busy = false, _more = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final page = await widget.service.points(
        employeeId: (widget.journey['nhan_vien_id'] as num).toInt(),
        orderId: (widget.journey['don_hang_id'] as num).toInt(),
        from: widget.from,
        until: widget.until,
        afterId: _points.isEmpty ? 0 : (_points.last['id'] as num).toInt(),
      );
      if (!mounted) return;
      setState(() {
        _points = [..._points, ...page.items];
        _more = page.hasMore;
      });
    } on MovementHistoryException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ShipperMovementReplay(
        points: _points,
        interactiveMapBuilder: (points, progress, onSelect) =>
            widget.mapBuilder?.call(points.sublist(0, progress.floor() + 1)) ??
            _MovementMap(
              key: ValueKey('${points.first['id']}-${points.last['id']}'),
              points: points,
              progress: progress,
              onSelect: onSelect,
            ),
        mapBuilder: (points, selectedIndex) =>
            widget.mapBuilder?.call(points.sublist(0, selectedIndex + 1)) ??
            _MovementMap(points: points, progress: selectedIndex.toDouble()),
        animatedMapBuilder: (points, progress) =>
            widget.mapBuilder?.call(points.sublist(0, progress.floor() + 1)) ??
            _MovementMap(
              key: ValueKey('${points.first['id']}-${points.last['id']}'),
              points: points,
              progress: progress,
            ),
        workspaceBuilder: (context, data) => ShipperMovementWorkspace(
          data: data,
          journey: widget.journey,
          totalLoaded: _points.length,
          busy: _busy,
          hasMore: _more,
          error: _error,
          onLoad: _load,
          onBack: () => Navigator.maybePop(context),
        ),
      ),
    ),
  );
}

class _MovementMap extends StatefulWidget {
  const _MovementMap({
    super.key,
    required this.points,
    required this.progress,
    this.onSelect,
  });
  final List<Map<String, dynamic>> points;
  final double progress;
  final ValueChanged<int>? onSelect;
  @override
  State<_MovementMap> createState() => _MovementMapState();
}

class _MovementMapState extends State<_MovementMap> {
  final _controller = MapController();
  bool _ready = false;
  List<Map<String, dynamic>> get points => widget.points;
  double get progress => widget.progress;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  LatLng _latLng(Map<String, dynamic> p) =>
      LatLng((p['vi_do'] as num).toDouble(), (p['kinh_do'] as num).toDouble());
  @override
  Widget build(BuildContext context) {
    final segments = movementSegments(points);
    final valid = segments.expand((s) => s).toList();
    if (valid.isEmpty) {
      return const Center(child: Text('Chưa có tọa độ hợp lệ.'));
    }
    final coords = valid.map(_latLng).toList();
    final selectedIndex = progress.floor();
    final selected = movementReplayPoint(points, progress);
    final shownPoints = points.sublist(0, selectedIndex + 1);
    if (progress > selectedIndex &&
        selectedIndex < points.length - 1 &&
        movementCanInterpolate(
          points[selectedIndex],
          points[selectedIndex + 1],
        )) {
      shownPoints.add(selected);
    }
    final shownSegments = movementSegments(shownPoints);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          Positioned.fill(
            child: FlutterMap(
              mapController: _controller,
              options: MapOptions(
                onMapReady: () => _ready = true,
                initialCenter: coords.first,
                initialZoom: 15,
                initialCameraFit: coords.length < 2
                    ? null
                    : CameraFit.coordinates(
                        coordinates: coords,
                        padding: const EdgeInsets.all(35),
                        maxZoom: 17,
                      ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.vinexpress.app',
                ),
                PolylineLayer(
                  polylines: segments
                      .where((s) => s.length > 1)
                      .map(
                        (s) => Polyline(
                          points: s.map(_latLng).toList(),
                          color: const Color(0xFF006B54).withValues(alpha: .24),
                          strokeWidth: 4,
                        ),
                      )
                      .toList(),
                ),
                PolylineLayer(
                  polylines: shownSegments
                      .where((s) => s.length > 1)
                      .map(
                        (s) => Polyline(
                          points: s.map(_latLng).toList(),
                          strokeWidth: 5,
                          color: const Color(0xFF00BFA5),
                        ),
                      )
                      .toList(),
                ),
                MarkerLayer(
                  markers: [
                    if (selected['vi_do'] is num && selected['kinh_do'] is num)
                      Marker(
                        point: _latLng(selected),
                        width: 44,
                        height: 44,
                        child: Tooltip(
                          message:
                              'Điểm đang xem: ${_time(selected['thoi_gian'])}',
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF00796B),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [
                                BoxShadow(color: Colors.black26, blurRadius: 8),
                              ],
                            ),
                            child: const Icon(
                              Icons.delivery_dining,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              elevation: 3,
              borderRadius: BorderRadius.circular(12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Phóng to bản đồ',
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      if (_ready) {
                        _controller.move(
                          _controller.camera.center,
                          (_controller.camera.zoom + 1).clamp(3, 19),
                        );
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Thu nhỏ bản đồ',
                    icon: const Icon(Icons.remove),
                    onPressed: () {
                      if (_ready) {
                        _controller.move(
                          _controller.camera.center,
                          (_controller.camera.zoom - 1).clamp(3, 19),
                        );
                      }
                    },
                  ),
                  IconButton(
                    tooltip: 'Căn giữa tuyến đường',
                    icon: const Icon(
                      Icons.center_focus_strong,
                      color: Color(0xFF006B54),
                    ),
                    onPressed: () {
                      if (_ready) {
                        _controller.fitCamera(
                          CameraFit.coordinates(
                            coordinates: coords,
                            padding: const EdgeInsets.all(55),
                            maxZoom: 17,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
