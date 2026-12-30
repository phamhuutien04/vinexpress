import 'package:flutter/material.dart';
import '../../../core/utils/shipper_movement_replay_utils.dart';
import 'shipper_movement_replay.dart';

const _jade = Color(0xFF006B54);
String _time(Object? value, {bool date = false}) {
  final t = DateTime.tryParse('$value')?.toLocal();
  if (t == null) return '—';
  return '${date ? '${t.day}/${t.month}/${t.year} ' : ''}${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
}

String _coord(Object? n) => n is num ? n.toStringAsFixed(6) : '—';
String _source(Object? source) => source == 'GPS_THIET_BI'
    ? 'GPS thiết bị'
    : source == 'GPS_MOCK'
    ? 'Thiết bị báo mô phỏng'
    : 'Nguồn ứng dụng';

class ShipperMovementWorkspace extends StatelessWidget {
  const ShipperMovementWorkspace({
    super.key,
    required this.data,
    required this.journey,
    required this.totalLoaded,
    required this.busy,
    required this.hasMore,
    required this.onLoad,
    required this.onBack,
    this.error,
  });
  final MovementReplayWorkspace data;
  final Map<String, dynamic> journey;
  final int totalLoaded;
  final bool busy, hasMore;
  final String? error;
  final VoidCallback onLoad, onBack;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? const Color(0xFF171D1A) : Colors.white;
    final bg = dark ? const Color(0xFF0F1412) : const Color(0xFFF6FBF6);
    final border = dark ? const Color(0xFF3E4944) : const Color(0xFFBDC9C3);
    final current = data.points.isEmpty
        ? null
        : data.points[data.selectedIndex];
    return ColoredBox(
      color: bg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1000;
          final header = Container(
            key: const ValueKey('journey-context-header'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: surface,
              border: Border(bottom: BorderSide(color: border)),
            ),
            child: Wrap(
              spacing: 16,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: wide ? 520 : constraints.maxWidth - 32,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Quay lại danh sách hành trình',
                        onPressed: onBack,
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: _jade,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.two_wheeler,
                          color: Colors.white,
                          size: 23,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${journey['ma_van_don']}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              'VinExpress • ${journey['ho_ten']}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (current != null)
                      _Pill(
                        text:
                            movementPhase(current['trang_thai_don']) ??
                            'Hành trình',
                        icon: Icons.route,
                      ),
                    _Pill(
                      text: 'Đã tải $totalLoaded điểm',
                      icon: Icons.pin_drop_outlined,
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : onLoad,
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh, size: 18),
                      label: Text(
                        hasMore ? 'Tải thêm điểm di chuyển' : 'Lấy điểm mới',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
          final mapPanel = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(padding: const EdgeInsets.all(12), child: data.phaseBar),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: data.map),
                    if (current != null)
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 70,
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 315),
                            child: Material(
                              color: surface.withValues(alpha: .97),
                              elevation: 3,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        const Expanded(
                                          child: Text(
                                            'Vị trí đang xem',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: _jade,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _time(current['thoi_gian']),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${_coord(current['vi_do'])}, ${_coord(current['kinh_do'])}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 7),
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 4,
                                      children: const [
                                        _Legend(color: _jade, text: 'Thiết bị'),
                                        _Legend(
                                          color: Color(0xFFD97706),
                                          text: 'Ứng dụng',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      left: wide ? 20 : 12,
                      right: wide ? 20 : 12,
                      bottom: 16,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 760),
                          child: data.controls,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final timeline = Container(
            key: const ValueKey('journey-timeline-panel'),
            decoration: BoxDecoration(
              color: surface,
              border: Border(left: BorderSide(color: border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0xFF1B211E)
                        : const Color(0xFFF0F5F0),
                    border: Border(bottom: BorderSide(color: border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Nhật ký tọa độ',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          _Pill(text: '${data.points.length} điểm'),
                        ],
                      ),
                      const SizedBox(height: 5),
                      const Text(
                        'Chọn một điểm để định vị nhanh trên bản đồ.',
                        style: TextStyle(fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Đã tải $totalLoaded điểm${hasMore ? ' • Chưa tải hết hành trình' : ''}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (error != null)
                        TextButton(
                          onPressed: onLoad,
                          child: const Text('Thử lại'),
                        ),
                      if (!busy && data.points.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            'Không có điểm di chuyển trong khoảng đã chọn.',
                          ),
                        ),
                      for (var i = 0; i < data.points.length; i++)
                        _TimelinePoint(
                          point: data.points[i],
                          number: i + 1,
                          active: data.selectedIndex == i,
                          onTap: () => data.selectPoint(i),
                        ),
                      if (busy)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      if (hasMore && !busy)
                        OutlinedButton(
                          key: const ValueKey('journey-load-more'),
                          onPressed: onLoad,
                          child: const Text('Tải thêm điểm di chuyển'),
                        ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text(
                          'Thông tin dữ liệu hành trình',
                          style: TextStyle(fontSize: 13),
                        ),
                        children: const [
                          Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Đường nối các điểm đã ghi nhận, không phải tuyến đường dự kiến. Chuyển động giữa hai điểm là nội suy để xem mượt, không phải vị trí GPS đo thực tế. Không nối qua khoảng mất tín hiệu trên 5 phút. Các nguồn dữ liệu được lưu riêng để đối chiếu. GPS do thiết bị cung cấp không phải bằng chứng chống giả mạo. Thời gian là lúc máy chủ nhận điểm.',
                              style: TextStyle(fontSize: 12),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              Expanded(
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: mapPanel),
                          SizedBox(
                            width: (constraints.maxWidth * .32).clamp(340, 440),
                            child: timeline,
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          children: [
                            SizedBox(height: 690, child: mapPanel),
                            SizedBox(height: 600, child: timeline),
                          ],
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, this.icon});
  final String text;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: _jade.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: _jade),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _jade,
          ),
        ),
      ],
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: color),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 11)),
    ],
  );
}

class _TimelinePoint extends StatelessWidget {
  const _TimelinePoint({
    required this.point,
    required this.number,
    required this.active,
    required this.onTap,
  });
  final Map<String, dynamic> point;
  final int number;
  final bool active;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final device = point['nguon'] == 'GPS_THIET_BI';
    final accent = device ? _jade : const Color(0xFFD97706);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: active
            ? (dark ? const Color(0xFF20382F) : const Color(0xFFF0F5F0))
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: active
                ? _jade
                : Theme.of(context).colorScheme.outlineVariant,
            width: active ? 2 : 1,
          ),
        ),
        child: InkWell(
          key: ValueKey('journey-point-${point['id']}'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: active
                          ? _jade
                          : accent.withValues(alpha: .12),
                      child: Text(
                        '$number',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: active ? Colors.white : accent,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            device ? Icons.my_location : Icons.science_outlined,
                            size: 12,
                            color: accent,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _source(point['nguon']),
                            style: TextStyle(
                              fontSize: 11,
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      _time(point['thoi_gian']),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                Text(
                  '${_coord(point['vi_do'])}, ${_coord(point['kinh_do'])}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sai số: ${point['do_chinh_xac_met'] is num ? '±${(point['do_chinh_xac_met'] as num).toStringAsFixed(1)} m' : 'Không có'} • ${movementPhase(point['trang_thai_don']) ?? 'Hành trình'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
