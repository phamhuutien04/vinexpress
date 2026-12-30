import 'package:flutter/material.dart';
import '../../../core/utils/shipper_movement_replay_utils.dart';

class MovementReplayWorkspace {
  const MovementReplayWorkspace({
    required this.points,
    required this.progress,
    required this.phaseBar,
    required this.map,
    required this.controls,
    required this.selectPoint,
  });
  final List<Map<String, dynamic>> points;
  final double progress;
  final Widget phaseBar, map, controls;
  final ValueChanged<int> selectPoint;
  int get selectedIndex => progress.floor();
}

class ShipperMovementReplay extends StatefulWidget {
  const ShipperMovementReplay({
    super.key,
    required this.points,
    required this.mapBuilder,
    this.animatedMapBuilder,
    this.workspaceBuilder,
    this.interactiveMapBuilder,
  });
  final List<Map<String, dynamic>> points;
  final Widget Function(List<Map<String, dynamic>> points, int selectedIndex)
  mapBuilder;
  final Widget Function(List<Map<String, dynamic>> points, double progress)?
  animatedMapBuilder;
  final Widget Function(BuildContext, MovementReplayWorkspace)?
  workspaceBuilder;
  final Widget Function(List<Map<String, dynamic>>, double, ValueChanged<int>)?
  interactiveMapBuilder;
  @override
  State<ShipperMovementReplay> createState() => _ShipperMovementReplayState();
}

class _ShipperMovementReplayState extends State<ShipperMovementReplay>
    with SingleTickerProviderStateMixin {
  static const _jade = Color(0xFF00BFA5);
  late final AnimationController _playhead;
  int _speed = 1;
  String? _phase;
  List<Map<String, dynamic>> get _points => _phase == null
      ? widget.points
      : widget.points
            .where((p) => movementPhase(p['trang_thai_don']) == _phase)
            .toList();
  @override
  void initState() {
    super.initState();
    _playhead =
        AnimationController.unbounded(
            vsync: this,
            value: widget.points.isEmpty
                ? 0
                : (widget.points.length - 1).toDouble(),
          )
          ..addListener(_changed)
          ..addStatusListener((_) => _changed());
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant ShipperMovementReplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old =
        (_phase == null
                ? oldWidget.points
                : oldWidget.points.where(
                    (p) => movementPhase(p['trang_thai_don']) == _phase,
                  ))
            .length;
    final count = _points.length;
    if (!_playhead.isAnimating && _playhead.value >= old - 1) {
      _playhead.value = count == 0 ? 0 : (count - 1).toDouble();
    }
    if (count < 2) {
      _playhead.stop();
      _playhead.value = 0;
    }
  }

  void _start() {
    final last = (_points.length - 1).toDouble();
    if (_playhead.value >= last) _playhead.value = 0;
    final ms = ((last - _playhead.value) * 800 / _speed).round().clamp(
      1,
      3600000,
    );
    _playhead.animateTo(
      last,
      duration: Duration(milliseconds: ms),
      curve: Curves.linear,
    );
  }

  void _seek(double value) {
    _playhead.stop();
    _playhead.value = value;
  }

  @override
  void dispose() {
    _playhead.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final count = points.length;
    final progress = count == 0
        ? 0.0
        : _playhead.value.clamp(0, count - 1).toDouble();
    final index = progress.floor();
    final current = count == 0 ? null : points[index];
    final time = DateTime.tryParse('${current?['thoi_gian']}')?.toLocal();
    final stamp = time == null
        ? 'Chưa có thời gian'
        : '${time.day}/${time.month}/${time.year} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}';
    final phaseBar = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final phase in <String?>[
          null,
          'Lấy hàng',
          'Giao hàng',
          if (widget.points.any(
            (p) => movementPhase(p['trang_thai_don']) == 'Hoàn hàng',
          ))
            'Hoàn hàng',
        ])
          ChoiceChip(
            label: Text(
              '${phase ?? 'Tất cả'} (${phase == null ? widget.points.length : widget.points.where((p) => movementPhase(p['trang_thai_don']) == phase).length})',
            ),
            selected: _phase == phase,
            selectedColor: _jade.withValues(alpha: .18),
            onSelected: (_) {
              _playhead.stop();
              _phase = phase;
              _playhead.value = _points.isEmpty
                  ? 0
                  : (_points.length - 1).toDouble();
              setState(() {});
            },
          ),
      ],
    );
    final map = count == 0
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Chưa có điểm di chuyển ở giai đoạn này.'),
            ),
          )
        : widget.interactiveMapBuilder?.call(
                points,
                progress,
                (n) => _seek(n.clamp(0, count - 1).toDouble()),
              ) ??
              widget.animatedMapBuilder?.call(points, progress) ??
              widget.mapBuilder(points, index);
    final controls = Card(
      color: widget.workspaceBuilder == null
          ? null
          : Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF171D1A)
          : Colors.white,
      margin: EdgeInsets.zero,
      elevation: widget.workspaceBuilder == null ? 0 : 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Xem lại hành trình${movementPhase(current?['trang_thai_don']) == null ? '' : ' • ${movementPhase(current?['trang_thai_don'])}'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              'Điểm ${count == 0 ? 0 : index + 1}/$count • $stamp',
              key: const ValueKey('replay-position'),
            ),
            Slider(
              key: const ValueKey('replay-slider'),
              value: progress,
              min: 0,
              max: count < 2 ? 1 : (count - 1).toDouble(),
              activeColor: _jade,
              label: 'Điểm ${index + 1}',
              onChanged: count < 2 ? null : _seek,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF00796B),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: count < 2
                      ? null
                      : () {
                          setState(() {
                            if (_playhead.isAnimating) {
                              _playhead.stop();
                            } else {
                              _start();
                            }
                          });
                        },
                  icon: Icon(
                    _playhead.isAnimating ? Icons.pause : Icons.play_arrow,
                  ),
                  label: Text(
                    _playhead.isAnimating ? 'Tạm dừng' : 'Phát lại hành trình',
                  ),
                ),
                IconButton(
                  tooltip: 'Về điểm đầu',
                  onPressed: count == 0 ? null : () => _seek(0),
                  icon: const Icon(Icons.first_page),
                ),
                DropdownButton<int>(
                  value: _speed,
                  items: [1, 2, 4]
                      .map(
                        (n) => DropdownMenuItem(value: n, child: Text('$n×')),
                      )
                      .toList(),
                  onChanged: (value) {
                    final playing = _playhead.isAnimating;
                    _playhead.stop();
                    setState(() => _speed = value ?? 1);
                    if (playing) _start();
                  },
                ),
              ],
            ),
            Text(
              count < 2
                  ? 'Cần ít nhất 2 điểm đã lưu để phát lại.'
                  : widget.workspaceBuilder != null
                  ? 'Phát theo điểm đã tải • Không phản ánh tốc độ thực tế.'
                  : 'Chuyển động nội suy để xem mượt giữa các điểm đã tải, không phải tốc độ/vị trí GPS đo thực tế. Không nối qua khoảng thiếu tín hiệu hoặc đổi giai đoạn.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
    final workspace = MovementReplayWorkspace(
      points: points,
      progress: progress,
      phaseBar: phaseBar,
      map: map,
      controls: controls,
      selectPoint: (selected) => _seek(selected.clamp(0, count - 1).toDouble()),
    );
    if (widget.workspaceBuilder != null) {
      return widget.workspaceBuilder!(context, workspace);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        phaseBar,
        const SizedBox(height: 12),
        SizedBox(height: 350, child: map),
        const SizedBox(height: 12),
        controls,
      ],
    );
  }
}
