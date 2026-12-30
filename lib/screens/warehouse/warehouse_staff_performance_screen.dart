import 'package:flutter/material.dart';
import '../../core/utils/warehouse_staff_period.dart';
import '../../services/warehouse_staff_performance_service.dart';

const _kinds = {
  'DA_LAY': 'Đã lấy hàng',
  'DA_GIAO': 'Giao thành công',
  'THAT_BAI': 'Giao thất bại',
  'DA_HOAN': 'Đã hoàn cho người gửi',
};
const _fields = {
  'DA_LAY': 'da_lay',
  'DA_GIAO': 'da_giao',
  'THAT_BAI': 'giao_that_bai',
  'DA_HOAN': 'da_hoan',
};
const _roles = {
  'NHAN_VIEN_LAY_HANG': 'Nhân viên lấy hàng',
  'NHAN_VIEN_GIAO_HANG': 'Nhân viên giao hàng',
};
const _colors = {
  'DA_LAY': Colors.blue,
  'DA_GIAO': Colors.teal,
  'THAT_BAI': Colors.red,
  'DA_HOAN': Colors.orange,
};
String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
String _phone(Map<String, dynamic> row) {
  final phone = '${row['so_dien_thoai'] ?? ''}'.trim();
  return phone.isEmpty ? 'Chưa cập nhật số điện thoại' : phone;
}

List<String> _visibleKinds(String? role) => role == 'NHAN_VIEN_LAY_HANG'
    ? ['DA_LAY']
    : role == 'NHAN_VIEN_GIAO_HANG'
    ? ['DA_GIAO', 'THAT_BAI', 'DA_HOAN']
    : _kinds.keys.toList();

class WarehouseStaffPerformanceScreen extends StatefulWidget {
  const WarehouseStaffPerformanceScreen({
    super.key,
    required this.warehouseId,
    this.warehouseName,
    this.service,
    this.initialDate,
  });
  final int warehouseId;
  final String? warehouseName;
  final WarehouseStaffPerformanceService? service;
  final DateTime? initialDate;
  @override
  State<WarehouseStaffPerformanceScreen> createState() =>
      _WarehouseStaffPerformanceScreenState();
}

class _WarehouseStaffPerformanceScreenState
    extends State<WarehouseStaffPerformanceScreen> {
  late final WarehouseStaffPerformanceService _service;
  late DateTime _anchor;
  WarehouseStaffPeriod _period = WarehouseStaffPeriod.day;
  final _search = TextEditingController();
  String? _role, _error;
  String _query = '';
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _items = [];
  bool _busy = false, _more = false;
  int _version = 0, _offset = 0;
  @override
  void initState() {
    super.initState();
    _service = widget.service ?? WarehouseStaffPerformanceService();
    _anchor = widget.initialDate ?? DateTime.now();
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
    final range = warehouseStaffPeriodBounds(_anchor, _period);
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
        warehouseId: widget.warehouseId,
        from: range.from,
        until: range.until,
        role: _role,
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
    } on WarehouseStaffPerformanceException catch (e) {
      if (mounted && version == _version) setState(() => _error = e.message);
    } finally {
      if (mounted && version == _version) setState(() => _busy = false);
    }
  }

  void _move(int step) {
    setState(() => _anchor = shiftWarehouseStaffPeriod(_anchor, _period, step));
    _load();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final value = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 2, 12, 31),
    );
    if (!mounted || value == null) return;
    setState(() => _anchor = value);
    _load();
  }

  void _detail(Map<String, dynamic> employee, String kind) {
    final range = warehouseStaffPeriodBounds(_anchor, _period);
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _StaffPerformanceOrders(
          service: _service,
          warehouseId: widget.warehouseId,
          employee: employee,
          kind: kind,
          from: range.from,
          until: range.until,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final range = warehouseStaffPeriodBounds(_anchor, _period);
    final label = switch (_period) {
      WarehouseStaffPeriod.day => _date(range.from),
      WarehouseStaffPeriod.week =>
        '${_date(range.from)} – ${_date(range.until.subtract(const Duration(days: 1)))}',
      WarehouseStaffPeriod.month =>
        'Tháng ${range.from.month}/${range.from.year}',
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Hiệu suất lấy & giao hàng')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.warehouseName ?? 'Kho #${widget.warehouseId}',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'Đếm theo thời gian thực hiện tại kho trong nhật ký. Mỗi kiện chỉ đếm một lần cho mỗi nhân viên và nhóm kết quả trong kỳ; các nhóm không cộng thành tổng đơn.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in WarehouseStaffPeriod.values)
                  ChoiceChip(
                    label: Text(switch (p) {
                      WarehouseStaffPeriod.day => 'Ngày',
                      WarehouseStaffPeriod.week => 'Tuần',
                      WarehouseStaffPeriod.month => 'Tháng',
                    }),
                    selected: _period == p,
                    onSelected: (_) {
                      setState(() => _period = p);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton(
                  tooltip: 'Kỳ trước',
                  onPressed: () => _move(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: TextButton.icon(
                    onPressed: _pickDate,
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(label, textAlign: TextAlign.center),
                  ),
                ),
                IconButton(
                  tooltip: 'Kỳ sau',
                  onPressed: () => _move(1),
                  icon: const Icon(Icons.chevron_right),
                ),
                IconButton(
                  tooltip: 'Hôm nay',
                  onPressed: () {
                    setState(() => _anchor = DateTime.now());
                    _load();
                  },
                  icon: const Icon(Icons.today),
                ),
              ],
            ),
            TextField(
              controller: _search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                labelText: 'Tên hoặc số điện thoại nhân viên',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Tìm nhân viên',
                  onPressed: () => _load(),
                  icon: const Icon(Icons.arrow_forward),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final role in <String?>[null, ..._roles.keys])
                  ChoiceChip(
                    label: Text(
                      role == null
                          ? 'Tất cả'
                          : role == 'NHAN_VIEN_LAY_HANG'
                          ? 'Lấy hàng'
                          : 'Giao hàng',
                    ),
                    selected: _role == role,
                    onSelected: (_) {
                      setState(() => _role = role);
                      _load();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_summary != null) ...[
              Text(
                'Phạm vi: ${_summary!['so_nhan_vien']} nhân viên • $label',
                key: const ValueKey('staff-period-summary'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final kind in _visibleKinds(_role))
                    SizedBox(
                      width: 215,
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
                              Text(_kinds[kind]!),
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
                padding: EdgeInsets.all(24),
                child: Text('Không có nhân viên phù hợp tại kho trong kỳ này.'),
              ),
            for (final row in _items)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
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
                        '${_phone(row)} • ${_roles[row['vai_tro']] ?? row['vai_tro']}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (row['da_chuyen_kho'] == true)
                        const Text(
                          'Kết quả lịch sử • Nhân viên không còn thuộc kho này.',
                          style: TextStyle(fontSize: 12),
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final kind in _visibleKinds(
                            row['vai_tro'] as String?,
                          ))
                            OutlinedButton.icon(
                              key: ValueKey(
                                'staff-${row['nhan_vien_id']}-$kind',
                              ),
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
                child: const Text('Tải thêm nhân viên'),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaffPerformanceOrders extends StatefulWidget {
  const _StaffPerformanceOrders({
    required this.service,
    required this.warehouseId,
    required this.employee,
    required this.kind,
    required this.from,
    required this.until,
  });
  final WarehouseStaffPerformanceService service;
  final int warehouseId;
  final Map<String, dynamic> employee;
  final String kind;
  final DateTime from, until;
  @override
  State<_StaffPerformanceOrders> createState() =>
      _StaffPerformanceOrdersState();
}

class _StaffPerformanceOrdersState extends State<_StaffPerformanceOrders> {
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
        warehouseId: widget.warehouseId,
        from: widget.from,
        until: widget.until,
        employeeId: (widget.employee['nhan_vien_id'] as num).toInt(),
        kind: widget.kind,
        offset: _items.length,
      );
      if (mounted) {
        setState(() {
          _items = [..._items, ...page.items];
          _more = page.hasMore;
        });
      }
    } on WarehouseStaffPerformanceException catch (e) {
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
        Text(
          '${_date(widget.from)} – ${_date(widget.until.subtract(const Duration(days: 1)))}',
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
          const Text('Không có kiện thuộc nhóm này trong kỳ.'),
        if (_busy) const Center(child: CircularProgressIndicator()),
        if (_more && !_busy && _error == null)
          OutlinedButton(onPressed: _load, child: const Text('Tải thêm kiện')),
      ],
    ),
  );
}
