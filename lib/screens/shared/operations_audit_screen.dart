import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/operations_audit_service.dart';

class OperationsAuditScreen extends StatelessWidget {
  const OperationsAuditScreen({super.key, required this.warehouseId, this.warehouseName});
  final int warehouseId;
  final String? warehouseName;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Nhật ký thao tác')),
    body: OperationsAuditView(warehouseId: warehouseId, warehouseName: warehouseName),
  );
}

class OperationsAuditView extends StatefulWidget {
  const OperationsAuditView({super.key, this.warehouseId, this.warehouseName, this.service});
  final int? warehouseId;
  final String? warehouseName;
  final OperationsAuditService? service;
  @override
  State<OperationsAuditView> createState() => _OperationsAuditViewState();
}

class _OperationsAuditViewState extends State<OperationsAuditView> {
  late final OperationsAuditService _service;
  final _search = TextEditingController();
  Timer? _debounce;
  String? _kind;
  DateTimeRange? _dates;
  List<Map<String, dynamic>> _items = [];
  bool _loading = false, _hasMore = false;
  String? _error;
  int _version = 0;
  int _nextOffset = 0;
  static const _kinds = {
    '': 'Tất cả thao tác', 'NIEM_PHONG': 'Niêm phong xe', 'MO_NIEM_PHONG': 'Mở niêm phong xe',
    'NHAP_KHO': 'Quét nhập kho', 'XEP_LEN_XE': 'Quét xếp lên xe', 'DO_XE': 'Quét dỡ xe',
    'GO_KIEN': 'Gỡ kiện khỏi xe', 'NHAN_HOAN': 'Nhận kiện hoàn', 'QUET_KIEN': 'Thao tác kiện khác',
  };

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OperationsAuditService();
    _load();
  }

  @override
  void didUpdateWidget(covariant OperationsAuditView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.warehouseId != widget.warehouseId) _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && _loading) return;
    final version = ++_version;
    setState(() { _loading = true; _error = null; if (!more) _items = []; });
    final dates = _dates;
    final offset = more ? _nextOffset : 0;
    try {
      final page = await _service.lookup(warehouseId: widget.warehouseId,
        query: _search.text, kind: _kind, from: dates?.start,
        until: dates == null ? null : DateTime(dates.end.year, dates.end.month, dates.end.day + 1),
        offset: offset);
      if (!mounted || version != _version) return;
      setState(() {
        _nextOffset = offset + page.items.length;
        final seen = <Object?>{};
        _items = (more ? [..._items, ...page.items] : page.items)
            .where((event) => seen.add(event['event_id'])).toList();
        _hasMore = page.hasMore;
      });
    } on OperationsAuditException catch (error) {
      if (mounted && version == _version) setState(() => _error = error.message);
    } finally {
      if (mounted && version == _version) setState(() => _loading = false);
    }
  }

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final dates = await showDateRangePicker(context: context, firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31), initialDateRange: _dates);
    if (!mounted || dates == null) return;
    setState(() => _dates = dates);
    _load();
  }

  @override
  void dispose() { _debounce?.cancel(); _search.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(onRefresh: _load, child: ListView(
      physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16),
      children: [Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1100),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Tra cứu niêm phong & quét kiện', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text(widget.warehouseId == null ? 'Phạm vi: toàn hệ thống'
              : 'Phạm vi: ${widget.warehouseName ?? 'Kho #${widget.warehouseId}'}',
            style: TextStyle(color: colors.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextField(controller: _search, textInputAction: TextInputAction.search,
            decoration: const InputDecoration(labelText: 'Tìm thao tác',
              hintText: 'Nhân viên, mã đơn, chuyến xe, biển số, mã seal...',
              prefixIcon: Icon(Icons.search_rounded), border: OutlineInputBorder()),
            onSubmitted: (_) { _debounce?.cancel(); _load(); },
            onChanged: (_) {
              _version++;
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), _load);
            }),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 230, child: DropdownButtonFormField<String>(
              initialValue: _kind ?? '', isExpanded: true,
              decoration: const InputDecoration(labelText: 'Loại thao tác', border: OutlineInputBorder()),
              items: _kinds.entries.map((entry) => DropdownMenuItem(value: entry.key, child: Text(entry.value))).toList(),
              onChanged: (value) { setState(() => _kind = value == '' ? null : value); _load(); })),
            OutlinedButton.icon(onPressed: _pickDates, icon: const Icon(Icons.date_range_outlined),
              label: Text(_dates == null ? 'Chọn khoảng ngày' : '${_date(_dates!.start)} – ${_date(_dates!.end)}')),
            if (_dates != null) IconButton(tooltip: 'Bỏ lọc ngày', icon: const Icon(Icons.close),
              onPressed: () { setState(() => _dates = null); _load(); }),
            IconButton(tooltip: 'Làm mới nhật ký', onPressed: _loading ? null : () => _load(), icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 12),
          Text('Đã tải ${_items.length} thao tác', style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
          const SizedBox(height: 10),
          if (_error != null) Card(child: Padding(padding: const EdgeInsets.all(16),
            child: Column(children: [Icon(Icons.error_outline, color: colors.error),
              const SizedBox(height: 8), Text(_error!, textAlign: TextAlign.center),
              TextButton(onPressed: () => _load(more: _items.isNotEmpty), child: const Text('Thử lại'))]))),
          if (!_loading && _error == null && _items.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Column(children: [
              Icon(Icons.manage_search_outlined, size: 44), SizedBox(height: 10),
              Text('Không có thao tác phù hợp với bộ lọc.'),
            ])),
          for (final item in _items) _AuditEventCard(key: ValueKey(item['event_id']), event: item),
          if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
          if (_hasMore && !_loading && _error == null)
            OutlinedButton(onPressed: () => _load(more: true), child: const Text('Tải thêm thao tác')),
        ]))),
      ],
    ));
  }
}

String _date(DateTime value) => '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

class _AuditEventCard extends StatelessWidget {
  const _AuditEventCard({super.key, required this.event});
  final Map<String, dynamic> event;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final kind = '${event['loai']}';
    final icon = switch (kind) {
      'NIEM_PHONG' => Icons.lock_outline, 'MO_NIEM_PHONG' => Icons.lock_open_outlined,
      'XEP_LEN_XE' => Icons.upload_outlined, 'DO_XE' => Icons.download_outlined,
      'GO_KIEN' => Icons.remove_circle_outline, 'NHAN_HOAN' => Icons.assignment_return_outlined,
      _ => Icons.qr_code_scanner,
    };
    final actor = '${event['ten_nhan_vien'] ?? ''}'.trim();
    final time = DateTime.tryParse('${event['thoi_gian'] ?? ''}')?.toLocal();
    final metadata = <(IconData, String)>[
      (Icons.person_outline, actor.isEmpty
          ? 'Không có thông tin người thực hiện${event['nhan_vien_id'] == null ? '' : ' (#${event['nhan_vien_id']})'}'
          : '$actor${event['nhan_vien_id'] == null ? '' : ' · NV #${event['nhan_vien_id']}'}'),
      if (event['ten_kho'] != null) (Icons.warehouse_outlined, '${event['ten_kho']}'),
      if (event['ma_van_don'] != null) (Icons.inventory_2_outlined, 'Kiện: ${event['ma_van_don']}'),
      if (event['ma_chuyen'] != null) (Icons.route_outlined, 'Chuyến: ${event['ma_chuyen']}'),
      if (event['bien_so_xe'] != null) (Icons.local_shipping_outlined, 'Xe: ${event['bien_so_xe']}'),
      if (event['ma_niem_phong'] != null) (Icons.verified_user_outlined, 'Mã seal: ${event['ma_niem_phong']}'),
      if (event['thu_tu_chang'] != null) (Icons.alt_route, 'Chặng ${event['thu_tu_chang']}'),
    ];
    return Card(margin: const EdgeInsets.only(bottom: 12), elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: colors.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(9), decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: colors.primary, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${event['hanh_dong'] ?? 'Thao tác kho'}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(time == null ? 'Chưa có thời gian' : '${_date(time)} ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:${time.second.toString().padLeft(2, '0')}',
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          ])),
        ]),
        const SizedBox(height: 12),
        for (final (symbol, label) in metadata) Padding(padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(symbol, size: 17, color: colors.onSurfaceVariant), const SizedBox(width: 8),
            Expanded(child: SelectableText(label, style: const TextStyle(fontSize: 13))),
          ])),
        if ('${event['ghi_chu'] ?? ''}'.trim().isNotEmpty)
          Text('${event['ghi_chu']}', style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
      ])),
    );
  }
}
