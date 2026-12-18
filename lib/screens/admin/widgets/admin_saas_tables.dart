import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import 'admin_vip_charts.dart';

/// Khung phân trang dùng chung cho mọi bảng SaaS Admin.
class _SaasPaginationBar extends StatelessWidget {
  const _SaasPaginationBar({
    required this.startIdx,
    required this.endIdx,
    required this.totalCount,
    required this.unitLabel,
    required this.pageSize,
    required this.currentPage,
    required this.totalPages,
    required this.muted,
    required this.borderColor,
    required this.onPageSizeChanged,
    required this.onPageChanged,
  });

  final int startIdx;
  final int endIdx;
  final int totalCount;
  final String unitLabel;
  final int pageSize;
  final int currentPage;
  final int totalPages;
  final Color muted;
  final Color borderColor;
  final ValueChanged<int> onPageSizeChanged;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    if (totalCount <= 10 && totalPages <= 1) return const SizedBox.shrink();
    return Column(
      children: [
        const SizedBox(height: 8),
        Divider(height: 1, color: borderColor),
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 2),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Hiển thị ${startIdx + 1}–$endIdx / $totalCount $unitLabel',
                    style: TextStyle(
                      color: muted,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    value: pageSize,
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    items: const [10, 20, 50]
                        .map(
                          (size) => DropdownMenuItem<int>(
                            value: size,
                            child: Text(
                              '$size / trang',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) onPageSizeChanged(value);
                    },
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: currentPage > 1
                        ? () => onPageChanged(currentPage - 1)
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.chevron_left_rounded, size: 18),
                    label: const Text('Trước'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'Trang $currentPage / $totalPages',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: currentPage < totalPages
                        ? () => onPageChanged(currentPage + 1)
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: const Icon(Icons.chevron_right_rounded, size: 18),
                    label: const Text('Sau'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 1. Bảng Nhân viên & Tài xế dạng SaaS có phân trang.
class AdminEmployeesTable extends StatefulWidget {
  const AdminEmployeesTable({
    super.key,
    required this.employees,
    required this.onAction,
  });

  final List<Map<String, dynamic>> employees;
  final void Function(Map<String, dynamic>, String) onAction;

  @override
  State<AdminEmployeesTable> createState() => _AdminEmployeesTableState();
}

class _AdminEmployeesTableState extends State<AdminEmployeesTable> {
  final _searchController = TextEditingController();
  String _query = '';
  String _roleFilter = 'ALL';
  String _statusFilter = 'ALL';
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.employees.where((item) {
      final role = '${item['vai_tro'] ?? ''}';
      final status = '${item['trang_thai_duyet'] ?? ''}';
      final accountStatus = '${item['trang_thai'] ?? ''}'.toUpperCase();
      final locked =
          accountStatus == 'TAM_KHOA' ||
          accountStatus == 'KHOA' ||
          item['dang_hoat_dong'] == false;
      if (_roleFilter != 'ALL' && role != _roleFilter) return false;
      if (_statusFilter == 'CHO_DUYET' && status != 'CHO_DUYET') return false;
      if (_statusFilter == 'HOAT_DONG' && (locked || status == 'CHO_DUYET')) {
        return false;
      }
      if (_statusFilter == 'BI_KHOA' && !locked) return false;
      if (q.isNotEmpty) {
        final haystack = [
          '${item['ho_ten'] ?? ''}',
          '${item['email'] ?? ''}',
          '${item['so_dien_thoai'] ?? ''}',
          '${item['ten_kho'] ?? ''}',
          role,
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Tìm họ tên, email, SĐT, kho...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _query = '';
                                      _page = 1;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() {
                        _query = _searchController.text;
                        _page = 1;
                      }),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Tìm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _roleFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: const [
                        DropdownMenuItem(
                          value: 'ALL',
                          child: Text('Tất cả vai trò'),
                        ),
                        DropdownMenuItem(
                          value: 'SHIPPER',
                          child: Text('Shipper giao gần'),
                        ),
                        DropdownMenuItem(
                          value: 'NHAN_VIEN_LAY_HANG',
                          child: Text('NV lấy hàng'),
                        ),
                        DropdownMenuItem(
                          value: 'NHAN_VIEN_GIAO_HANG',
                          child: Text('NV giao hàng'),
                        ),
                        DropdownMenuItem(
                          value: 'NHAN_VIEN_KHO',
                          child: Text('Nhân viên kho'),
                        ),
                        DropdownMenuItem(
                          value: 'QUAN_LY_KHO',
                          child: Text('Quản lý kho'),
                        ),
                        DropdownMenuItem(
                          value: 'TAI_XE_VAN_CHUYEN',
                          child: Text('Tài xế vận chuyển'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _roleFilter = v;
                          _page = 1;
                        });
                      },
                    ),
                    DropdownButton<String>(
                      value: _statusFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: const [
                        DropdownMenuItem(
                          value: 'ALL',
                          child: Text('Tất cả trạng thái'),
                        ),
                        DropdownMenuItem(
                          value: 'CHO_DUYET',
                          child: Text('Chờ duyệt'),
                        ),
                        DropdownMenuItem(
                          value: 'HOAT_DONG',
                          child: Text('Hoạt động'),
                        ),
                        DropdownMenuItem(
                          value: 'BI_KHOA',
                          child: Text('Đã khóa'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _statusFilter = v;
                          _page = 1;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                _emptyCard(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  muted: muted,
                  title: 'Không tìm thấy nhân sự phù hợp',
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(780, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 52,
                              dataRowMaxHeight: 62,
                              horizontalMargin: 16,
                              columnSpacing: 20,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Họ tên')),
                                DataColumn(label: Text('Email / SĐT')),
                                DataColumn(label: Text('Vai trò')),
                                DataColumn(label: Text('Kho phụ trách')),
                                DataColumn(label: Text('Vi phạm')),
                                DataColumn(label: Text('Trạng thái')),
                                DataColumn(label: Text('Thao tác')),
                              ],
                              rows: pageItems.map((item) {
                                final pending =
                                    item['trang_thai_duyet'] == 'CHO_DUYET';
                                final accountStatus =
                                    '${item['trang_thai'] ?? ''}'.toUpperCase();
                                final locked =
                                    accountStatus == 'TAM_KHOA' ||
                                    accountStatus == 'KHOA' ||
                                    item['dang_hoat_dong'] == false;
                                final (stLabel, stColor) = pending
                                    ? ('Chờ duyệt', const Color(0xFFD97706))
                                    : (locked
                                          ? ('Đã khóa', AppColors.error)
                                          : (
                                              'Hoạt động',
                                              const Color(0xFF059669),
                                            ));
                                final rowRole = '${item['vai_tro'] ?? ''}';
                                final hasViolations = rowRole == 'SHIPPER';
                                final violationPoints =
                                    (item['diem_vi_pham'] as num?)?.toInt() ??
                                    0;
                                final violationColor = violationPoints >= 7
                                    ? AppColors.error
                                    : (violationPoints > 0
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFF059669));
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${item['ho_ten'] ?? '---'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            '${item['email'] ?? '---'}',
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                          if ('${item['so_dien_thoai'] ?? ''}'
                                              .isNotEmpty)
                                            Text(
                                              '${item['so_dien_thoai']}',
                                              style: TextStyle(
                                                color: muted,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        _roleName('${item['vai_tro'] ?? ''}'),
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${item['ten_kho'] ?? '---'}',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      !hasViolations
                                          ? Text(
                                              '---',
                                              style: TextStyle(
                                                color: muted,
                                                fontSize: 13,
                                              ),
                                            )
                                          : InkWell(
                                              onTap: () => widget.onAction(
                                                item,
                                                'violations',
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: violationColor
                                                      .withValues(alpha: 0.12),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        999,
                                                      ),
                                                  border: Border.all(
                                                    color: violationColor
                                                        .withValues(alpha: 0.3),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons.gavel_rounded,
                                                      size: 13,
                                                      color: violationColor,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      '$violationPoints/10',
                                                      style: TextStyle(
                                                        color: violationColor,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                    ),
                                    DataCell(
                                      Text(
                                        stLabel,
                                        style: TextStyle(
                                          color: stColor,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      pending
                                          ? Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                FilledButton(
                                                  onPressed: () =>
                                                      widget.onAction(
                                                        item,
                                                        'approve',
                                                      ),
                                                  style: FilledButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.primary,
                                                    foregroundColor:
                                                        Colors.white,
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 12,
                                                          vertical: 6,
                                                        ),
                                                    shape:
                                                        const StadiumBorder(),
                                                  ),
                                                  child: const Text(
                                                    'Duyệt',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                OutlinedButton(
                                                  onPressed: () =>
                                                      widget.onAction(
                                                        item,
                                                        'reject',
                                                      ),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                        foregroundColor:
                                                            AppColors.error,
                                                        side: BorderSide(
                                                          color: AppColors.error
                                                              .withValues(
                                                                alpha: 0.4,
                                                              ),
                                                        ),
                                                        visualDensity:
                                                            VisualDensity
                                                                .compact,
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 10,
                                                              vertical: 6,
                                                            ),
                                                        shape:
                                                            const StadiumBorder(),
                                                      ),
                                                  child: const Text(
                                                    'Từ chối',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            )
                                          : Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                  width: 36,
                                                  height: 36,
                                                  child: !hasViolations
                                                      ? null
                                                      : Tooltip(
                                                          message:
                                                              'Xem / ghi điểm vi phạm',
                                                          child: IconButton(
                                                            padding:
                                                                EdgeInsets.zero,
                                                            onPressed: () =>
                                                                widget.onAction(
                                                                  item,
                                                                  'violations',
                                                                ),
                                                            icon: Icon(
                                                              Icons
                                                                  .gavel_rounded,
                                                              size: 19,
                                                              color:
                                                                  violationPoints >=
                                                                      7
                                                                  ? AppColors
                                                                        .error
                                                                  : AppColors
                                                                        .primary,
                                                            ),
                                                          ),
                                                        ),
                                                ),
                                                const SizedBox(width: 4),
                                                Tooltip(
                                                  message: locked
                                                      ? 'Bật để mở khóa tài khoản'
                                                      : 'Tắt để khóa tài khoản',
                                                  child: Switch(
                                                    value: !locked,
                                                    activeThumbColor:
                                                        AppColors.primary,
                                                    onChanged: (active) =>
                                                        widget.onAction(
                                                          item,
                                                          active
                                                              ? 'unlock'
                                                              : 'lock',
                                                        ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      _SaasPaginationBar(
                        startIdx: startIdx,
                        endIdx: endIdx,
                        totalCount: visible.length,
                        unitLabel: 'nhân sự',
                        pageSize: _pageSize,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        muted: muted,
                        borderColor: borderColor,
                        onPageSizeChanged: (s) => setState(() {
                          _pageSize = s;
                          _page = 1;
                        }),
                        onPageChanged: (p) => setState(() => _page = p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 2. Bảng Khách hàng dạng SaaS có phân trang.
class AdminCustomersTable extends StatefulWidget {
  const AdminCustomersTable({
    super.key,
    required this.customers,
    required this.onToggleLock,
  });

  final List<Map<String, dynamic>> customers;
  final void Function(Map<String, dynamic> customer, bool active) onToggleLock;

  @override
  State<AdminCustomersTable> createState() => _AdminCustomersTableState();
}

class _AdminCustomersTableState extends State<AdminCustomersTable> {
  final _searchController = TextEditingController();
  String _query = '';
  String _statusFilter = 'ALL';
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static bool _isCustomerLocked(Map<String, dynamic> item) {
    final st = '${item['trang_thai'] ?? ''}'.toUpperCase();
    return st == 'TAM_KHOA' ||
        st == 'DA_KHOA' ||
        st == 'KHOA' ||
        item['dang_hoat_dong'] == false;
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.customers.where((item) {
      final locked = _isCustomerLocked(item);
      if (_statusFilter == 'HOAT_DONG' && locked) return false;
      if (_statusFilter == 'BI_KHOA' && !locked) return false;
      if (q.isNotEmpty) {
        final haystack = [
          '${item['ho_ten'] ?? ''}',
          '${item['email'] ?? ''}',
          '${item['so_dien_thoai'] ?? ''}',
          '${item['dia_chi'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Tìm tên, email, số điện thoại...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _query = '';
                                      _page = 1;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() {
                        _query = _searchController.text;
                        _page = 1;
                      }),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Tìm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _statusFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: const [
                        DropdownMenuItem(
                          value: 'ALL',
                          child: Text('Tất cả trạng thái'),
                        ),
                        DropdownMenuItem(
                          value: 'HOAT_DONG',
                          child: Text('Hoạt động'),
                        ),
                        DropdownMenuItem(
                          value: 'BI_KHOA',
                          child: Text('Đã khóa'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setState(() {
                          _statusFilter = v;
                          _page = 1;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                _emptyCard(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  muted: muted,
                  title: 'Không tìm thấy khách hàng phù hợp',
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(700, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 50,
                              dataRowMaxHeight: 58,
                              horizontalMargin: 16,
                              columnSpacing: 22,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Họ tên')),
                                DataColumn(label: Text('Email')),
                                DataColumn(label: Text('Số điện thoại')),
                                DataColumn(label: Text('Địa chỉ')),
                                DataColumn(label: Text('Trạng thái')),
                                DataColumn(label: Text('Thao tác')),
                              ],
                              rows: pageItems.map((item) {
                                final locked = _isCustomerLocked(item);
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${item['ho_ten'] ?? '---'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${item['email'] ?? '---'}',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${item['so_dien_thoai'] ?? '---'}',
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 240,
                                        ),
                                        child: Text(
                                          '${item['dia_chi'] ?? 'Chưa cập nhật'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        locked ? 'Đã khóa' : 'Hoạt động',
                                        style: TextStyle(
                                          color: locked
                                              ? AppColors.error
                                              : const Color(0xFF059669),
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Tooltip(
                                        message: locked
                                            ? 'Bật để mở khóa tài khoản'
                                            : 'Tắt để khóa tài khoản',
                                        child: Switch(
                                          value: !locked,
                                          activeThumbColor: AppColors.primary,
                                          onChanged: (active) =>
                                              widget.onToggleLock(item, active),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      _SaasPaginationBar(
                        startIdx: startIdx,
                        endIdx: endIdx,
                        totalCount: visible.length,
                        unitLabel: 'khách hàng',
                        pageSize: _pageSize,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        muted: muted,
                        borderColor: borderColor,
                        onPageSizeChanged: (s) => setState(() {
                          _pageSize = s;
                          _page = 1;
                        }),
                        onPageChanged: (p) => setState(() => _page = p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 3. Bảng Hệ thống Kho hàng dạng SaaS có phân trang.
class AdminWarehousesTable extends StatefulWidget {
  const AdminWarehousesTable({
    super.key,
    required this.warehouses,
    required this.employees,
    required this.onOpenInOverview,
  });

  final List<Map<String, dynamic>> warehouses;
  final List<Map<String, dynamic>> employees;
  final ValueChanged<int> onOpenInOverview;

  @override
  State<AdminWarehousesTable> createState() => _AdminWarehousesTableState();
}

class _AdminWarehousesTableState extends State<AdminWarehousesTable> {
  final _searchController = TextEditingController();
  String _query = '';
  int? _levelFilter;
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.warehouses.where((w) {
      final level = (w['cap_kho'] as num?)?.toInt();
      if (_levelFilter != null && level != _levelFilter) return false;
      if (q.isNotEmpty) {
        final haystack = [
          '${w['ma_kho'] ?? ''}',
          '${w['ten_kho'] ?? ''}',
          '${w['dia_chi'] ?? ''}',
          '${w['tinh_thanh'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Tìm mã kho, tên kho, địa chỉ...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _query = '';
                                      _page = 1;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() {
                        _query = _searchController.text;
                        _page = 1;
                      }),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Tìm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<int?>(
                      value: _levelFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: const [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Tất cả cấp kho'),
                        ),
                        DropdownMenuItem<int?>(
                          value: 1,
                          child: Text('Kho trung tâm (Cấp 1)'),
                        ),
                        DropdownMenuItem<int?>(
                          value: 2,
                          child: Text('Kho trung chuyển (Cấp 2)'),
                        ),
                      ],
                      onChanged: (v) => setState(() {
                        _levelFilter = v;
                        _page = 1;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                _emptyCard(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  muted: muted,
                  title: 'Không tìm thấy kho hàng phù hợp',
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(760, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 52,
                              dataRowMaxHeight: 60,
                              horizontalMargin: 16,
                              columnSpacing: 20,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Mã kho')),
                                DataColumn(label: Text('Tên kho')),
                                DataColumn(label: Text('Cấp kho')),
                                DataColumn(label: Text('Địa chỉ')),
                                DataColumn(label: Text('Nhân sự')),
                                DataColumn(label: Text('Thống kê')),
                              ],
                              rows: pageItems.map((w) {
                                final id = (w['id'] as num?)?.toInt();
                                final level = (w['cap_kho'] as num?)?.toInt();
                                final staffCount = widget.employees
                                    .where((e) => (e['kho_id'] as num?) == id)
                                    .length;
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${w['ma_kho'] ?? '---'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.primary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${w['ten_kho'] ?? '---'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        level == 1 ? 'Cấp 1' : 'Cấp 2',
                                        style: TextStyle(
                                          color: level == 1
                                              ? AppColors.primary
                                              : muted,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 280,
                                        ),
                                        child: Text(
                                          '${w['dia_chi'] ?? w['tinh_thanh'] ?? '---'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '$staffCount người',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      IconButton(
                                        tooltip: 'Xem thống kê kho',
                                        onPressed: id == null
                                            ? null
                                            : () => widget.onOpenInOverview(id),
                                        icon: const Icon(
                                          Icons.chevron_right_rounded,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      _SaasPaginationBar(
                        startIdx: startIdx,
                        endIdx: endIdx,
                        totalCount: visible.length,
                        unitLabel: 'kho hàng',
                        pageSize: _pageSize,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        muted: muted,
                        borderColor: borderColor,
                        onPageSizeChanged: (s) => setState(() {
                          _pageSize = s;
                          _page = 1;
                        }),
                        onPageChanged: (p) => setState(() => _page = p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4. Bảng Đánh giá dịch vụ dạng SaaS có phân trang.
class AdminRatingsTable extends StatefulWidget {
  const AdminRatingsTable({super.key, required this.ratings});

  final List<Map<String, dynamic>> ratings;

  @override
  State<AdminRatingsTable> createState() => _AdminRatingsTableState();
}

class _AdminRatingsTableState extends State<AdminRatingsTable> {
  final _searchController = TextEditingController();
  String _query = '';
  int? _score;
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.ratings.where((r) {
      if (_score != null && (r['diem_danh_gia'] as num?)?.toInt() != _score) {
        return false;
      }
      if (q.isNotEmpty) {
        final haystack = [
          '${r['ma_van_don'] ?? ''}',
          '${r['khach_hang_ten'] ?? ''}',
          '${r['shipper_ten'] ?? ''}',
          '${r['binh_luan'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AdminVipServiceRatingChart(ratings: widget.ratings),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        decoration: InputDecoration(
                          hintText:
                              'Tìm mã đơn, khách hàng, shipper, nhận xét...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _query = '';
                                      _page = 1;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => setState(() {
                        _query = _searchController.text;
                        _page = 1;
                      }),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                      ),
                      child: const Text(
                        'Tìm',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    DropdownButton<int?>(
                      value: _score,
                      underline: Container(height: 1, color: borderColor),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Tất cả số sao'),
                        ),
                        for (var s = 5; s >= 1; s--)
                          DropdownMenuItem<int?>(
                            value: s,
                            child: Text('$s sao'),
                          ),
                      ],
                      onChanged: (v) => setState(() {
                        _score = v;
                        _page = 1;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                _emptyCard(
                  cardBg: cardBg,
                  borderColor: borderColor,
                  muted: muted,
                  title: 'Không có đánh giá phù hợp',
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(780, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 52,
                              dataRowMaxHeight: 64,
                              horizontalMargin: 16,
                              columnSpacing: 20,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Shipper')),
                                DataColumn(label: Text('Khách hàng')),
                                DataColumn(label: Text('Mã vận đơn')),
                                DataColumn(label: Text('Đánh giá')),
                                DataColumn(label: Text('Nhận xét')),
                                DataColumn(label: Text('Thời gian')),
                              ],
                              rows: pageItems.map((r) {
                                final score =
                                    (r['diem_danh_gia'] as num?)?.toInt() ?? 0;
                                final comment = '${r['binh_luan'] ?? ''}'
                                    .trim();
                                final dt = DateTime.tryParse(
                                  '${r['ngay_tao'] ?? ''}',
                                )?.toLocal();
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        '${r['shipper_ten'] ?? '---'}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${r['khach_hang_ten'] ?? '---'}',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '${r['ma_van_don'] ?? '---'}',
                                        style: const TextStyle(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: List.generate(
                                          5,
                                          (i) => Icon(
                                            i < score
                                                ? Icons.star_rounded
                                                : Icons.star_outline_rounded,
                                            color: const Color(0xFFF59E0B),
                                            size: 16,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 260,
                                        ),
                                        child: Text(
                                          comment.isEmpty ? '---' : comment,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: comment.isEmpty
                                                ? muted
                                                : null,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        dt == null
                                            ? '---'
                                            : '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} ${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}',
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      _SaasPaginationBar(
                        startIdx: startIdx,
                        endIdx: endIdx,
                        totalCount: visible.length,
                        unitLabel: 'đánh giá',
                        pageSize: _pageSize,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        muted: muted,
                        borderColor: borderColor,
                        onPageSizeChanged: (s) => setState(() {
                          _pageSize = s;
                          _page = 1;
                        }),
                        onPageChanged: (p) => setState(() => _page = p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _emptyCard({
  required Color cardBg,
  required Color borderColor,
  required Color muted,
  required String title,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
    decoration: BoxDecoration(
      color: cardBg,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: borderColor),
    ),
    child: Column(
      children: [
        Icon(Icons.search_off_rounded, size: 46, color: muted),
        const SizedBox(height: 10),
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ],
    ),
  );
}

String _roleName(String role) => switch (role.toUpperCase()) {
  'SHIPPER' => 'Shipper giao gần',
  'NHAN_VIEN_LAY_HANG' => 'NV lấy hàng',
  'NHAN_VIEN_GIAO_HANG' => 'NV giao hàng',
  'NHAN_VIEN_KHO' => 'Nhân viên kho',
  'QUAN_LY_KHO' => 'Quản lý kho',
  'TAI_XE_VAN_CHUYEN' => 'Tài xế vận chuyển',
  'ADMIN' => 'Quản trị viên',
  _ => role.isEmpty ? 'Nhân viên' : role,
};

/// 5. Bảng Quản lý Voucher giảm giá (%) chỉ dành cho Admin.
class AdminVouchersTable extends StatefulWidget {
  const AdminVouchersTable({
    super.key,
    required this.vouchers,
    required this.onCreate,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final List<Map<String, dynamic>> vouchers;
  final VoidCallback onCreate;
  final ValueChanged<Map<String, dynamic>> onEdit;
  final void Function(Map<String, dynamic> voucher, bool active) onToggle;
  final ValueChanged<Map<String, dynamic>> onDelete;

  @override
  State<AdminVouchersTable> createState() => _AdminVouchersTableState();
}

class _AdminVouchersTableState extends State<AdminVouchersTable> {
  final _searchController = TextEditingController();
  String _query = '';
  String _statusFilter = 'ALL';
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.vouchers.where((v) {
      final active = v['dang_hoat_dong'] == true;
      if (_statusFilter == 'ACTIVE' && !active) return false;
      if (_statusFilter == 'INACTIVE' && active) return false;
      if (q.isNotEmpty) {
        final haystack = [
          '${v['ma_voucher'] ?? ''}',
          '${v['ten_voucher'] ?? ''}',
          '${v['phan_tram_giam'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  static String _money(dynamic val) {
    final n = (val as num?)?.round() ?? 0;
    return '${n.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')}đ';
  }

  static String _pct(dynamic val) {
    final d = (val as num?)?.toDouble() ?? 0;
    return d == d.roundToDouble() ? '${d.round()}%' : '${d.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 60),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: 260,
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() {
                              _query = v;
                              _page = 1;
                            }),
                            decoration: InputDecoration(
                              hintText: 'Tìm mã hoặc tên voucher...',
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                size: 20,
                              ),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() {
                                          _query = '';
                                          _page = 1;
                                        });
                                      },
                                      icon: const Icon(
                                        Icons.close_rounded,
                                        size: 18,
                                      ),
                                    ),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        DropdownButton<String>(
                          value: _statusFilter,
                          underline: Container(height: 1, color: borderColor),
                          items: const [
                            DropdownMenuItem(
                              value: 'ALL',
                              child: Text('Tất cả trạng thái'),
                            ),
                            DropdownMenuItem(
                              value: 'ACTIVE',
                              child: Text('Đang bật'),
                            ),
                            DropdownMenuItem(
                              value: 'INACTIVE',
                              child: Text('Đang tắt'),
                            ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _statusFilter = v;
                              _page = 1;
                            });
                          },
                        ),
                      ],
                    ),
                    FilledButton.icon(
                      onPressed: widget.onCreate,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 19),
                      label: const Text(
                        'Tạo voucher %',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (visible.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 48,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.confirmation_number_outlined,
                        size: 46,
                        color: muted,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Chưa có mã voucher giảm giá nào',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Nhấn "Tạo voucher %" để phát hành mã giảm giá cho khách hàng.',
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      LayoutBuilder(
                        builder: (context, tableBox) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: tableBox.maxWidth.clamp(820, 2000),
                            ),
                            child: DataTable(
                              headingRowHeight: 46,
                              dataRowMinHeight: 54,
                              dataRowMaxHeight: 64,
                              horizontalMargin: 16,
                              columnSpacing: 18,
                              dividerThickness: 0.7,
                              headingRowColor: WidgetStatePropertyAll(
                                isDark
                                    ? const Color(0xFF1E293B)
                                    : const Color(0xFFEAF7F5),
                              ),
                              headingTextStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFFF8FAFC)
                                    : const Color(0xFF0F172A),
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                              columns: const [
                                DataColumn(label: Text('Mã voucher')),
                                DataColumn(label: Text('Tên chương trình')),
                                DataColumn(label: Text('Giảm (%)')),
                                DataColumn(label: Text('Điều kiện / Tối đa')),
                                DataColumn(label: Text('Lượt dùng')),
                                DataColumn(label: Text('Bật / Tắt')),
                                DataColumn(label: Text('Thao tác')),
                              ],
                              rows: pageItems.map((v) {
                                final active = v['dang_hoat_dong'] == true;
                                final used =
                                    (v['da_su_dung'] as num?)?.toInt() ?? 0;
                                final limit = (v['so_luong_toi_da'] as num?)
                                    ?.toInt();
                                final maxCap = (v['giam_toi_da'] as num?)
                                    ?.round();
                                final minFee =
                                    (v['don_toi_thieu'] as num?)?.round() ?? 0;
                                final condParts = [
                                  if (maxCap != null)
                                    'Tối đa ${_money(maxCap)}',
                                  if (minFee > 0)
                                    'Đơn từ ${_money(minFee)}',
                                ];
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withValues(
                                            alpha: 0.10,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                        ),
                                        child: Text(
                                          '${v['ma_voucher'] ?? ''}',
                                          style: const TextStyle(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 210,
                                        ),
                                        child: Text(
                                          '${v['ten_voucher'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        '-${_pct(v['phan_tram_giam'])}',
                                        style: const TextStyle(
                                          color: Color(0xFF059669),
                                          fontWeight: FontWeight.w900,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        condParts.isEmpty
                                            ? 'Không giới hạn'
                                            : condParts.join(' · '),
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        limit == null
                                            ? '$used / ∞'
                                            : '$used / $limit',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      Switch(
                                        value: active,
                                        activeThumbColor: AppColors.primary,
                                        onChanged: (val) =>
                                            widget.onToggle(v, val),
                                      ),
                                    ),
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          IconButton(
                                            tooltip: 'Chỉnh sửa',
                                            onPressed: () => widget.onEdit(v),
                                            icon: Icon(
                                              Icons.edit_outlined,
                                              size: 19,
                                              color: muted,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: 'Xóa voucher',
                                            onPressed: () => widget.onDelete(v),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 19,
                                              color: AppColors.error,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                      _SaasPaginationBar(
                        startIdx: startIdx,
                        endIdx: endIdx,
                        totalCount: visible.length,
                        unitLabel: 'voucher',
                        pageSize: _pageSize,
                        currentPage: currentPage,
                        totalPages: totalPages,
                        muted: muted,
                        borderColor: borderColor,
                        onPageSizeChanged: (s) => setState(() {
                          _pageSize = s;
                          _page = 1;
                        }),
                        onPageChanged: (p) => setState(() => _page = p),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
