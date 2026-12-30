import 'package:flutter/material.dart';
import '../../services/shipper_performance_service.dart';

const _kinds = {
  'DA_GIAO': 'Giao thành công',
  'DA_HOAN': 'Đã hoàn cho người gửi',
  'DANG_HOAN': 'Đang hoàn',
  'DANG_XU_LY': 'Đang lấy / giao',
};
const _fields = {
  'DA_GIAO': 'da_giao',
  'DA_HOAN': 'da_hoan',
  'DANG_HOAN': 'dang_hoan',
  'DANG_XU_LY': 'dang_xu_ly',
};
const _colors = {
  'DA_GIAO': Colors.teal,
  'DA_HOAN': Colors.orange,
  'DANG_HOAN': Colors.deepOrange,
  'DANG_XU_LY': Colors.blue,
};
String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
String _phone(Map<String, dynamic> row) {
  final value = '${row['so_dien_thoai'] ?? ''}'.trim();
  return value.isEmpty ? 'Chưa cập nhật số điện thoại' : value;
}

class ShipperPerformanceView extends StatefulWidget {
  const ShipperPerformanceView({super.key, this.service});
  final ShipperPerformanceService? service;
  @override
  State<ShipperPerformanceView> createState() => _ShipperPerformanceViewState();
}

class _ShipperPerformanceViewState extends State<ShipperPerformanceView> {
  late final ShipperPerformanceService _service;
  final _search = TextEditingController();
  DateTime? _from, _until;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _summary;
  bool _busy = false, _more = false;
  String? _error;
  String _query = '';
  int _version = 0, _offset = 0;
  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ShipperPerformanceService();
    final now = DateTime.now();
    _until = DateTime(now.year, now.month, now.day + 1);
    _from = _until!.subtract(const Duration(days: 30));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more && _busy) return;
    final version = ++_version, offset = more ? _offset : 0;
    if (!more) _query = _search.text.trim();
    setState(() {
      _busy = true;
      _error = null;
      if (!more) {
        _items = [];
        _summary = null;
      }
    });
    try {
      final page = await _service.lookup(
        from: _from,
        until: _until,
        query: _query,
        offset: offset,
      );
      if (!mounted || version != _version) return;
      setState(() {
        final seen = <Object?>{};
        _items = (more ? [..._items, ...page.items] : page.items)
            .where((r) => seen.add(r['nhan_vien_id']))
            .toList();
        _summary = page.summary;
        _more = page.hasMore;
        _offset = offset + page.items.length;
      });
    } on ShipperPerformanceException catch (e) {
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
      initialDateRange: _from == null
          ? null
          : DateTimeRange(
              start: _from!,
              end: _until!.subtract(const Duration(days: 1)),
            ),
      helpText: 'Chọn tối đa 366 ngày',
    );
    if (!mounted || range == null) return;
    final end = DateTime(range.end.year, range.end.month, range.end.day + 1);
    if (end.difference(range.start) > const Duration(days: 366)) {
      setState(
        () => _error = 'Chọn tối đa 366 ngày hoặc chọn Toàn bộ thời gian.',
      );
      return;
    }
    setState(() {
      _from = range.start;
      _until = end;
    });
    _load();
  }

  void _detail(Map<String, dynamic> employee, String kind) {
    final from = _from, until = _until;
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _ShipperResultsScreen(
          service: _service,
          employee: employee,
          kind: kind,
          from: from,
          until: until,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _load,
    child: ListView(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Text(
          'Hiệu suất shipper chặng ngắn',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const Text(
          'Giao thành công và đã hoàn: đếm đơn theo thời điểm xác nhận trong nhật ký, ghi cho đúng người thực hiện. Đang hoàn và đang lấy/giao: số đơn hiện tại, không phụ thuộc khoảng ngày.',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _search,
          onSubmitted: (_) => _load(),
          decoration: InputDecoration(
            labelText: 'Tìm tên shipper',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: IconButton(
              tooltip: 'Tìm shipper',
              onPressed: () => _load(),
              icon: const Icon(Icons.arrow_forward),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _dates,
              icon: const Icon(Icons.date_range),
              label: Text(
                _from == null
                    ? 'Chọn khoảng ngày'
                    : '${_date(_from!)} – ${_date(_until!.subtract(const Duration(days: 1)))}',
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() {
                  _from = null;
                  _until = null;
                });
                _load();
              },
              child: const Text('Toàn bộ thời gian'),
            ),
            IconButton(
              tooltip: 'Làm mới thống kê shipper',
              onPressed: _busy ? null : () => _load(),
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_summary != null) ...[
          Text(
            'Phạm vi: ${_summary!['so_shipper']} shipper${_from == null ? ' • Toàn bộ thời gian' : ''}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final kind in _kinds.keys)
                SizedBox(
                  width: 220,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_summary![_fields[kind]] ?? 0}',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: _colors[kind],
                            ),
                          ),
                          Text(
                            '${_kinds[kind]}${kind == 'DA_GIAO' || kind == 'DA_HOAN' ? ' trong kỳ' : ' hiện tại'}',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (_error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _load(),
                    child: const Text('Thử lại'),
                  ),
                ],
              ),
            ),
          ),
        if (!_busy && _error == null && _items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Text('Không có shipper phù hợp.'),
          ),
        for (final row in _items)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(child: Icon(Icons.two_wheeler)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${row['ho_ten']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              '${_phone(row)} • ${row['trang_thai'] == 'HOAT_DONG' ? 'Hoạt động' : 'Ngừng hoạt động'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final kind in _kinds.keys)
                        OutlinedButton.icon(
                          key: ValueKey('shipper-${row['nhan_vien_id']}-$kind'),
                          onPressed: () => _detail(row, kind),
                          icon: Icon(
                            Icons.list_alt,
                            size: 17,
                            color: _colors[kind],
                          ),
                          label: Text(
                            '${_kinds[kind]}: ${row[_fields[kind]] ?? 0}',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        if (_busy)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          ),
        if (_more && !_busy && _error == null)
          OutlinedButton(
            onPressed: () => _load(more: true),
            child: const Text('Tải thêm shipper'),
          ),
      ],
    ),
  );
}

class _ShipperResultsScreen extends StatefulWidget {
  const _ShipperResultsScreen({
    required this.service,
    required this.employee,
    required this.kind,
    required this.from,
    required this.until,
  });
  final ShipperPerformanceService service;
  final Map<String, dynamic> employee;
  final String kind;
  final DateTime? from, until;
  @override
  State<_ShipperResultsScreen> createState() => _ShipperResultsScreenState();
}

class _ShipperResultsScreenState extends State<_ShipperResultsScreen> {
  List<Map<String, dynamic>> _items = [];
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
      final page = await widget.service.lookup(
        employeeId: (widget.employee['nhan_vien_id'] as num).toInt(),
        kind: widget.kind,
        from: widget.from,
        until: widget.until,
        offset: _items.length,
      );
      if (mounted) {
        setState(() {
          _items = [..._items, ...page.items];
          _more = page.hasMore;
        });
      }
    } on ShipperPerformanceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(_kinds[widget.kind]!)),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${widget.employee['ho_ten']}',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(_phone(widget.employee)),
        Text(
          widget.kind == 'DA_GIAO' || widget.kind == 'DA_HOAN'
              ? 'Theo thời gian xác nhận kết quả${widget.from == null ? ' • Toàn bộ thời gian' : ''}.'
              : 'Danh sách đơn đang phụ trách hiện tại.',
        ),
        const SizedBox(height: 12),
        for (final row in _items)
          Card(
            child: ListTile(
              leading: Icon(
                Icons.inventory_2_outlined,
                color: _colors[widget.kind],
              ),
              title: Text('${row['ma_van_don']}'),
              subtitle: Text(
                '${_kinds[row['loai']] ?? row['loai']} • ${DateTime.tryParse('${row['thoi_gian']}')?.toLocal() ?? 'Không rõ thời gian'}',
              ),
            ),
          ),
        if (_error != null) ...[
          Text(_error!),
          TextButton(onPressed: _load, child: const Text('Thử lại')),
        ],
        if (!_busy && _error == null && _items.isEmpty)
          const Text('Không có đơn thuộc nhóm này.'),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (_more && !_busy && _error == null)
          OutlinedButton(onPressed: _load, child: const Text('Tải thêm đơn')),
      ],
    ),
  );
}
