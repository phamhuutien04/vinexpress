import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';
import '../services/admin_service.dart';
import '../services/shipper_service.dart';
import 'violation_revocation_dialog.dart';

const _jadePrimary = Color(0xFF00796B);
const _jadeDeep = Color(0xFF005B4F);
const _jadeBorder = Color(0xFFCBEAE5);
const _surfaceSubtle = Color(0xFFF5F9F9);

const Map<String, String> _violationTypeLabels = {
  'TU_CHOI_DON': 'Từ chối đơn',
  'GIAO_TRE': 'Giao hàng trễ',
  'HUY_DON': 'Hủy đơn',
  'THAI_DO': 'Thái độ phục vụ',
  'SAI_QUY_TRINH': 'Sai quy trình',
  'KHAC': 'Vi phạm khác',
  'DANH_GIA_1_SAO': 'Đánh giá 1 sao',
  'THUONG_5_SAO': 'Đánh giá 5 sao',
};

const Map<String, String> _adminAddableViolationTypes = {
  'TU_CHOI_DON': 'Từ chối đơn',
  'GIAO_TRE': 'Giao hàng trễ',
  'HUY_DON': 'Hủy đơn',
  'THAI_DO': 'Thái độ phục vụ',
  'SAI_QUY_TRINH': 'Sai quy trình',
  'KHAC': 'Vi phạm khác',
};

String _violationLabel(dynamic raw) =>
    _violationTypeLabels['${raw ?? ''}'] ?? 'Vi phạm';

String _formatDateTime(dynamic raw) {
  final dt = DateTime.tryParse('${raw ?? ''}')?.toLocal();
  if (dt == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(dt.day)}/${two(dt.month)}/${dt.year} ${two(dt.hour)}:${two(dt.minute)}';
}

/// Mở bảng xem điểm vi phạm và lịch sử vi phạm của nhân viên/shipper đang đăng nhập.
Future<void> showMyViolationsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _MyViolationsSheet(),
  );
}

/// Mở bảng quản lý điểm vi phạm của 1 nhân viên dành cho Admin.
Future<void> showAdminEmployeeViolationsSheet(
  BuildContext context, {
  required int employeeId,
  required String employeeName,
  VoidCallback? onChanged,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _AdminViolationsSheet(
      employeeId: employeeId,
      employeeName: employeeName,
      onChanged: onChanged,
    ),
  );
}

class _MyViolationsSheet extends StatefulWidget {
  const _MyViolationsSheet();

  @override
  State<_MyViolationsSheet> createState() => _MyViolationsSheetState();
}

class _MyViolationsSheetState extends State<_MyViolationsSheet> {
  final _service = ShipperService();
  bool _loading = true;
  String? _error;
  int _points = 0;
  int _threshold = 10;
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getMyViolations();
      final list = (data['danh_sach'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _points = (data['diem_vi_pham'] as num?)?.toInt() ?? 0;
        _threshold = (data['nguong_khoa'] as num?)?.toInt() ?? 10;
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final ratio = (_points / _threshold).clamp(0.0, 1.0);
    final danger = _points >= 7;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Điểm vi phạm của tôi',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: danger
                    ? AppColors.error.withValues(alpha: 0.1)
                    : (isDark ? const Color(0xFF172926) : _surfaceSubtle),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: danger
                      ? AppColors.error.withValues(alpha: 0.4)
                      : border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Tổng điểm vi phạm hiện tại',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '$_points / $_threshold điểm',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: danger ? AppColors.error : _jadePrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 8,
                      backgroundColor: border,
                      color: danger ? AppColors.error : _jadePrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Từ chối đơn +1 điểm • Đánh giá 1★ +1 điểm • Đánh giá 5★ giảm 1 điểm khi đang có điểm vi phạm; đang 0 điểm thì giữ nguyên • Khi 2 shipper gần nhau (≤ 5 km), ưu tiên người ít điểm vi phạm hơn • Đủ $_threshold điểm tự động tạm khóa.',
                    style: TextStyle(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(child: Text(_error!))
                  : _items.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 46,
                            color: _jadePrimary.withValues(alpha: 0.8),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Bạn chưa có vi phạm nào',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Hãy tiếp tục duy trì tỷ lệ nhận và giao đơn tốt nhé!',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      controller: controller,
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final item = _items[index];
                        return ViolationItemCard(item: item);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AdminViolationsSheet extends StatefulWidget {
  const _AdminViolationsSheet({
    required this.employeeId,
    required this.employeeName,
    this.onChanged,
  });

  final int employeeId;
  final String employeeName;
  final VoidCallback? onChanged;

  @override
  State<_AdminViolationsSheet> createState() => _AdminViolationsSheetState();
}

class _AdminViolationsSheetState extends State<_AdminViolationsSheet> {
  final _service = AdminService();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _items = const [];

  int get _totalPoints {
    if (_items.isNotEmpty && _items.first['diem_hien_tai'] is num) {
      return (_items.first['diem_hien_tai'] as num).toInt();
    }
    final sum = _items.fold<int>(
      0,
      (acc, e) => acc + (e['da_go'] == true ? 0 : ((e['so_diem'] as num?)?.toInt() ?? 0)),
    );
    return sum < 0 ? 0 : sum;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.getViolations(employeeId: widget.employeeId);
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _openAddDialog() async {
    String selectedType = 'GIAO_TRE';
    int selectedPoints = 1;
    final reasonController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Ghi nhận điểm vi phạm'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Nhân viên: ${widget.employeeName}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(
                    labelText: 'Loại vi phạm',
                    border: OutlineInputBorder(),
                  ),
                  items: _adminAddableViolationTypes.entries
                      .map(
                        (e) => DropdownMenuItem(
                          value: e.key,
                          child: Text(e.value),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedType = v);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: selectedPoints,
                  decoration: const InputDecoration(
                    labelText: 'Số điểm cộng (ngưỡng khóa: 10 điểm)',
                    border: OutlineInputBorder(),
                  ),
                  items: const [1, 2, 3, 5, 10]
                      .map(
                        (p) => DropdownMenuItem(
                          value: p,
                          child: Text('+$p điểm'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => selectedPoints = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Lý do chi tiết',
                    hintText: 'Ví dụ: Giao hàng trễ hẹn khách phàn nàn...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () {
                if (reasonController.text.trim().isEmpty) return;
                Navigator.pop(dialogContext, true);
              },
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
              ),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ),
    );

    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (ok != true || reason.isEmpty || !mounted) return;

    setState(() => _saving = true);
    try {
      await _service.addViolation(
        employeeId: widget.employeeId,
        type: selectedType,
        points: selectedPoints,
        reason: reason,
      );
      widget.onChanged?.call();
      await _load();
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text(
              'Đã ghi nhận +$selectedPoints điểm vi phạm cho ${widget.employeeName}.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteItem(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null || _saving || item['da_go'] == true) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ViolationRevocationDialog(
        points: (item['so_diem'] as num?)?.toInt() ?? 0,
        employeeName: '${item['ten_nhan_vien'] ?? ''}',
      ),
    );
    if (!mounted || reason == null) return;
    setState(() => _saving = true);
    try {
      await _service.revokeViolation(violationId: id, reason: reason);
      widget.onChanged?.call();
      await _load();
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text('Đã gỡ điểm vi phạm và giữ lại lịch sử.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final danger = _totalPoints >= 7;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      builder: (_, controller) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Quản lý điểm vi phạm',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.employeeName} • Tổng: $_totalPoints / 10 điểm',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: danger
                              ? AppColors.error
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: _saving ? null : _openAddDialog,
                  style: FilledButton.styleFrom(
                    backgroundColor: _jadePrimary,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Ghi vi phạm'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(child: Text(_error!))
                  : _items.isEmpty
                  ? Center(
                      child: Text(
                        'Nhân viên này chưa có lịch sử vi phạm.',
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      controller: controller,
                      itemCount: _items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) {
                        final item = _items[index];
                        return ViolationItemCard(
                          item: item,
                          onDelete: _saving ? null : () => _deleteItem(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class ViolationItemCard extends StatelessWidget {
  const ViolationItemCard({super.key, required this.item, this.onDelete});

  final Map<String, dynamic> item;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final border = isDark ? const Color(0xFF1F3834) : _jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final pts = (item['so_diem'] as num?)?.toInt() ?? 1;
    final isBonus = pts < 0;
    final revoked = item['da_go'] == true;
    final badgeColor = revoked ? colors.onSurfaceVariant : isBonus ? _jadePrimary : AppColors.error;
    final code = '${item['ma_van_don'] ?? ''}'.trim();
    final recorder = '${item['nguoi_ghi_nhan'] ?? ''}'.trim();

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              revoked ? '$pts điểm' : isBonus ? '$pts' : '+$pts',
              style: TextStyle(
                color: badgeColor,
                fontWeight: FontWeight.w800,
                fontSize: 13.5,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      _violationLabel(item['loai_vi_pham']),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                      ),
                    ),
                    if (revoked) Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: _jadePrimary.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
                      child: const Text('Đã gỡ', style: TextStyle(color: _jadePrimary, fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                    if (code.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _jadePrimary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          code,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _jadeDeep,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${item['ly_do'] ?? ''}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: colors.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    _formatDateTime(item['ngay_tao']),
                    if (recorder.isNotEmpty) recorder,
                  ].where((s) => s.isNotEmpty).join(' • '),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (revoked) ...[
                  const SizedBox(height: 8),
                  Text('Không tính vào tổng điểm • Gỡ bởi ${item['nguoi_go'] ?? item['nguoi_go_ten'] ?? 'Quản trị viên'} • ${_formatDateTime(item['ngay_go'])}',
                    style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text('Lý do gỡ: ${item['ly_do_go'] ?? ''}', style: const TextStyle(fontSize: 12.5, height: 1.35)),
                ],
              ],
            ),
          ),
          if (onDelete != null && !isBonus && !revoked)
            IconButton(
              tooltip: 'Gỡ điểm vi phạm',
              onPressed: onDelete,
              icon: const Icon(
                Icons.undo_rounded,
                size: 20,
                color: AppColors.error,
              ),
            ),
        ],
      ),
    );
  }
}

/// Màn hình quản lý điểm vi phạm tổng hợp dành cho Admin.
class AdminViolationsView extends StatefulWidget {
  const AdminViolationsView({
    super.key,
    required this.employees,
    required this.onOpenEmployee,
    this.onChanged,
  });

  final List<Map<String, dynamic>> employees;
  final void Function(Map<String, dynamic> employee) onOpenEmployee;
  final VoidCallback? onChanged;

  @override
  State<AdminViolationsView> createState() => _AdminViolationsViewState();
}

class _AdminViolationsViewState extends State<AdminViolationsView> {
  final _service = AdminService();
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _query = '';
  String _typeFilter = 'ALL';
  List<Map<String, dynamic>> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.getViolations();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _deleteItem(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null || _saving || item['da_go'] == true) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => ViolationRevocationDialog(
        points: (item['so_diem'] as num?)?.toInt() ?? 0,
        employeeName: '${item['ten_nhan_vien'] ?? ''}',
      ),
    );
    if (!mounted || reason == null) return;
    setState(() => _saving = true);
    try {
      await _service.revokeViolation(violationId: id, reason: reason);
      widget.onChanged?.call();
      await _load();
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text('Đã gỡ điểm vi phạm và giữ lại lịch sử.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        AppNotice.show(context,
          AppSnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickEmployeeToRecord() async {
    final candidates = widget.employees
        .where((e) => e['vai_tro'] == 'SHIPPER')
        .toList();
    if (candidates.isEmpty) return;

    final picked = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chọn nhân viên để quản lý vi phạm'),
        content: SizedBox(
          width: 420,
          height: 360,
          child: ListView.separated(
            itemCount: candidates.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final emp = candidates[i];
              final pts = (emp['diem_vi_pham'] as num?)?.toInt() ?? 0;
              return ListTile(
                title: Text(
                  '${emp['ho_ten'] ?? 'Nhân viên'}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${emp['vai_tro'] ?? ''} • ${emp['so_dien_thoai'] ?? ''}',
                ),
                trailing: Text(
                  '$pts/10',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: pts >= 7 ? AppColors.error : _jadePrimary,
                  ),
                ),
                onTap: () => Navigator.pop(ctx, emp),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );

    if (picked == null || !mounted) return;
    final empId = (picked['id'] as num?)?.toInt();
    if (empId == null) return;
    await showAdminEmployeeViolationsSheet(
      context,
      employeeId: empId,
      employeeName: '${picked['ho_ten'] ?? 'Nhân viên'}',
      onChanged: () {
        widget.onChanged?.call();
        _load();
      },
    );
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return _items.where((item) {
      final pts = (item['so_diem'] as num?)?.toInt() ?? 0;
      if (_typeFilter == 'PENALTY' && pts <= 0) return false;
      if (_typeFilter == 'BONUS' && pts >= 0) return false;
      if (q.isNotEmpty) {
        final hay = [
          '${item['ten_nhan_vien'] ?? ''}',
          '${item['ma_van_don'] ?? ''}',
          '${item['ly_do'] ?? ''}',
          _violationLabel(item['loai_vi_pham']),
        ].join(' ').toLowerCase();
        if (!hay.contains(q)) return false;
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

    final nonAdmins = widget.employees
        .where((e) => e['vai_tro'] == 'SHIPPER')
        .toList();
    final withViolations = nonAdmins
        .where((e) => ((e['diem_vi_pham'] as num?)?.toInt() ?? 0) > 0)
        .toList()
      ..sort(
        (a, b) => ((b['diem_vi_pham'] as num?)?.toInt() ?? 0).compareTo(
          (a['diem_vi_pham'] as num?)?.toInt() ?? 0,
        ),
      );
    final atRiskCount = withViolations
        .where((e) => ((e['diem_vi_pham'] as num?)?.toInt() ?? 0) >= 7)
        .length;
    final visible = _filtered;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Thanh công cụ & tổng quan nhanh
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _statBox(
                    cardBg: cardBg,
                    borderColor: borderColor,
                    label: 'Nhân viên có điểm vi phạm',
                    value: '${withViolations.length}',
                    color: const Color(0xFFD97706),
                    icon: Icons.people_outline_rounded,
                  ),
                  _statBox(
                    cardBg: cardBg,
                    borderColor: borderColor,
                    label: 'Cảnh báo / Đã khóa (≥ 7đ)',
                    value: '$atRiskCount',
                    color: AppColors.error,
                    icon: Icons.warning_amber_rounded,
                  ),
                  _statBox(
                    cardBg: cardBg,
                    borderColor: borderColor,
                    label: 'Tổng lịch sử ghi nhận',
                    value: '${_items.length}',
                    color: _jadePrimary,
                    icon: Icons.gavel_rounded,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Thanh tìm kiếm & hành động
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
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _query = v),
                        decoration: InputDecoration(
                          hintText: 'Tìm tên nhân viên, mã vận đơn...',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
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
                      value: _typeFilter,
                      underline: Container(height: 1, color: borderColor),
                      items: const [
                        DropdownMenuItem(value: 'ALL', child: Text('Tất cả')),
                        DropdownMenuItem(
                          value: 'PENALTY',
                          child: Text('Vi phạm (+điểm)'),
                        ),
                        DropdownMenuItem(
                          value: 'BONUS',
                          child: Text('Đánh giá 5★ (-1 điểm)'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _typeFilter = v);
                      },
                    ),
                    OutlinedButton.icon(
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Làm mới'),
                    ),
                    FilledButton.icon(
                      onPressed: _saving ? null : _pickEmployeeToRecord,
                      style: FilledButton.styleFrom(
                        backgroundColor: _jadePrimary,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Ghi nhận vi phạm'),
                    ),
                  ],
                ),
              ),
              if (withViolations.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Nhân viên đang có điểm vi phạm',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: withViolations.map((emp) {
                          final pts =
                              (emp['diem_vi_pham'] as num?)?.toInt() ?? 0;
                          final color = pts >= 7
                              ? AppColors.error
                              : const Color(0xFFD97706);
                          return ActionChip(
                            avatar: Icon(
                              Icons.gavel_rounded,
                              size: 16,
                              color: color,
                            ),
                            label: Text(
                              '${emp['ho_ten'] ?? 'NV'} ($pts/10)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                            backgroundColor: color.withValues(alpha: 0.1),
                            side: BorderSide(
                              color: color.withValues(alpha: 0.3),
                            ),
                            onPressed: () => widget.onOpenEmployee(emp),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Lịch sử ghi nhận toàn hệ thống',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (_error != null)
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      )
                    else if (visible.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Text(
                            'Chưa có lịch sử vi phạm nào.',
                            style: TextStyle(color: muted),
                          ),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: visible.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, index) {
                          final item = visible[index];
                          final empName = '${item['ten_nhan_vien'] ?? '---'}';
                          final curPts =
                              (item['diem_hien_tai'] as num?)?.toInt() ?? 0;
                          final enriched = {
                            ...item,
                            'ly_do':
                                '$empName ($curPts/10 điểm) • ${item['ly_do'] ?? ''}',
                          };
                          return ViolationItemCard(
                            item: enriched,
                            onDelete: _saving ? null : () => _deleteItem(item),
                          );
                        },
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

  Widget _statBox({
    required Color cardBg,
    required Color borderColor,
    required String label,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
