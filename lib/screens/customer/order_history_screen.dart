import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../services/order_service.dart';
import '../../widgets/evidence_image_dialog.dart';
import 'create_order_screen.dart';
import 'invoice_preview_screen.dart';
import 'order_tracking_screen.dart';
import 'widgets/customer_design.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({
    super.key,
    this.title = 'Lịch sử đơn hàng',
    this.statuses,
  });

  final String title;
  final Set<String>? statuses;

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final _service = OrderService();
  final _searchController = TextEditingController();
  List<Map<String, dynamic>> _orders = [];
  Set<String>? _statusFilter;
  DateTimeRange? _dateRange;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _statusFilter = widget.statuses;
    _searchController.addListener(_applyFilters);
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _applyFilters() => setState(() {});

  List<Map<String, dynamic>> get _filteredOrders {
    final query = _searchController.text.trim().toLowerCase();
    return _orders.where((order) {
      final statusMatches =
          _statusFilter == null ||
          _statusFilter!.contains('${order['trang_thai']}');
      final createdAt = DateTime.tryParse('${order['ngay_tao']}')?.toLocal();
      final dateMatches =
          _dateRange == null ||
          (createdAt != null &&
              !createdAt.isBefore(_dateRange!.start) &&
              createdAt.isBefore(_dateRange!.end.add(const Duration(days: 1))));
      final searchable = [
        order['ma_van_don'],
        order['nguoi_gui_dia_chi'],
        order['nguoi_nhan_dia_chi'],
        order['nguoi_nhan_ten'],
        order['nguoi_nhan_sdt'],
      ].join(' ').toLowerCase();
      return statusMatches &&
          dateMatches &&
          (query.isEmpty || searchable.contains(query));
    }).toList();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final orders = await _service.getCustomerOrders();
      if (mounted) setState(() => _orders = orders);
    } on OrderServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredOrders = _filteredOrders;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: LayoutBuilder(
        builder: (context, constraints) => RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: CustomerUi.pagePadding(constraints.maxWidth),
            children: [
              CustomerConstrained(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _OrderFilters(
                      searchController: _searchController,
                      selectedStatuses: _statusFilter,
                      dateRange: _dateRange,
                      onStatusesChanged: (value) {
                        setState(() => _statusFilter = value);
                      },
                      onPickDate: _pickDateRange,
                      onClearDate: () => setState(() => _dateRange = null),
                      resultCount: filteredOrders.length,
                    ),
                    if (_loading)
                      const Column(
                        children: [
                          CustomerSkeleton(height: 188),
                          SizedBox(height: 10),
                          CustomerSkeleton(height: 188),
                          SizedBox(height: 10),
                          CustomerSkeleton(height: 188),
                        ],
                      )
                    else if (_error != null)
                      CustomerPanel(
                        child: CustomerEmptyState(
                          icon: Icons.cloud_off_outlined,
                          title: 'Chưa tải được đơn hàng',
                          message: _error!,
                          actionLabel: 'Thử lại',
                          onAction: _load,
                        ),
                      )
                    else if (filteredOrders.isEmpty)
                      const CustomerPanel(
                        child: CustomerEmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'Không có đơn phù hợp',
                          message:
                              'Hãy đổi từ khóa, trạng thái hoặc khoảng ngày.',
                        ),
                      )
                    else
                      ...filteredOrders.map(
                        (order) => _OrderHistoryCard(
                          order: order,
                          onRated: _load,
                          onCancelled: _load,
                        ),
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

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _dateRange,
      helpText: 'Chọn khoảng ngày tạo đơn',
      saveText: 'Lọc',
    );
    if (picked != null && mounted) setState(() => _dateRange = picked);
  }
}

class _OrderFilters extends StatelessWidget {
  const _OrderFilters({
    required this.searchController,
    required this.selectedStatuses,
    required this.dateRange,
    required this.onStatusesChanged,
    required this.onPickDate,
    required this.onClearDate,
    required this.resultCount,
  });

  final TextEditingController searchController;
  final Set<String>? selectedStatuses;
  final DateTimeRange? dateRange;
  final ValueChanged<Set<String>?> onStatusesChanged;
  final VoidCallback onPickDate;
  final VoidCallback onClearDate;
  final int resultCount;

  static const _delivering = {
    'DA_LAY_HANG',
    'DANG_VAN_CHUYEN',
    // Đơn đang nằm tại kho trung chuyển/kho đích vẫn là đơn trong luồng giao,
    // nên phải xuất hiện ở tab “Đang giao”.
    'DEN_KHO_TRUNG_CHUYEN',
    'DEN_KHO_DICH',
    'GIAO_CHO_SHIPPER',
    'DANG_GIAO_HANG',
  };

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: CustomerPanel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: searchController,
              decoration: InputDecoration(
                hintText: 'Tìm mã vận đơn, người nhận, địa chỉ...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searchController.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: searchController.clear,
                        icon: const Icon(Icons.close),
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('Tất cả', null),
                  _chip('Chờ lấy', const {'CHO_LAY_HANG'}),
                  _chip('Đang giao', _delivering),
                  _chip('Đã giao', const {'DA_GIAO_HANG'}),
                  _chip('Đã hủy', const {'DA_HUY'}),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onPickDate,
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(
                      dateRange == null
                          ? 'Chọn khoảng ngày'
                          : '${_date(dateRange!.start)} - ${_date(dateRange!.end)}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (dateRange != null)
                  IconButton(
                    tooltip: 'Bỏ lọc ngày',
                    onPressed: onClearDate,
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              resultCount == 0 ? 'Không có kết quả' : '$resultCount đơn hàng',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, Set<String>? statuses) {
    final selected = _sameStatuses(selectedStatuses, statuses);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onStatusesChanged(statuses),
      ),
    );
  }

  static bool _sameStatuses(Set<String>? first, Set<String>? second) {
    if (first == null || second == null) return first == null && second == null;
    return first.length == second.length && first.containsAll(second);
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year}';
}

class _OrderHistoryCard extends StatelessWidget {
  const _OrderHistoryCard({
    required this.order,
    required this.onRated,
    required this.onCancelled,
  });
  final Map<String, dynamic> order;
  final Future<void> Function() onRated;
  final Future<void> Function() onCancelled;

  @override
  Widget build(BuildContext context) {
    final status = '${order['trang_thai']}';
    final statusInfo = _status(order);
    final createdAt = DateTime.tryParse('${order['ngay_tao']}')?.toLocal();
    final canTrack = const {
      'CHO_LAY_HANG',
      'DA_LAY_HANG',
      'DANG_VAN_CHUYEN',
      'DEN_KHO_TRUNG_CHUYEN',
      'DEN_KHO_DICH',
      'GIAO_CHO_SHIPPER',
      'DANG_GIAO_HANG',
      'GIAO_HANG_THAT_BAI',
    }.contains(status);
    final rating = (order['diem_danh_gia'] as num?)?.toInt();
    final canCancel =
        status == 'CHO_LAY_HANG' && order['nhan_vien_giao_id'] == null;
    final canPrintInvoice =
        ((order['khoang_cach_km'] as num?)?.toDouble() ?? 0) > 50 &&
        status != 'DA_HUY';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: CustomerPanel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${order['ma_van_don']}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: statusInfo.color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusInfo.label,
                    style: TextStyle(
                      color: statusInfo.color,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (createdAt != null) ...[
              const SizedBox(height: 4),
              Text(
                _date(createdAt),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const Divider(height: 24),
            _line(
              Icons.radio_button_checked,
              '${order['nguoi_gui_dia_chi']}',
              AppColors.primary,
            ),
            _line(
              Icons.location_on,
              '${order['nguoi_nhan_dia_chi']}',
              Colors.red,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${_distance(order['khoang_cach_km'])} km'),
                Text(
                  _money(order['phi_van_chuyen']),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (status == 'GIAO_HANG_THAT_BAI' || status == 'HOAN_HANG') ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: .22),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        status == 'GIAO_HANG_THAT_BAI'
                            ? 'Shipper báo giao không thành công và đang hoàn kiện về người gửi. Bấm "Xem chi tiết" để xem lý do & ảnh minh chứng.'
                            : 'Đơn hàng đã được hoàn trả lại cho người gửi. Bấm "Xem chi tiết" để xem nhật ký xử lý.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (canTrack) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => OrderTrackingScreen(
                        orderId: (order['id'] as num).toInt(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    status == 'GIAO_HANG_THAT_BAI'
                        ? 'Theo dõi hoàn hàng'
                        : 'Theo dõi đơn hàng',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _showOrderDetailSheet(context),
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('Xem chi tiết đơn hàng'),
              ),
            ),
            if (canPrintInvoice) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => InvoicePreviewScreen(order: order),
                    ),
                  ),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('Xem / In phiếu gửi hàng'),
                ),
              ),
            ],
            if (canCancel) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _confirmCancel(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                  ),
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Hủy đơn hàng'),
                ),
              ),
            ],
            if (status == 'DA_HUY') ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${order['ghi_chu'] ?? 'Không tìm thấy shipper. Vui lòng đặt lại đơn.'}',
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreateOrderScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.replay),
                  label: const Text('Tạo lại đơn hàng'),
                ),
              ),
            ],
            if (status == 'DA_GIAO_HANG') ...[
              const SizedBox(height: 12),
              if (rating == null)
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _showRatingDialog(context),
                    icon: const Icon(Icons.star_outline),
                    label: Text(
                      'Đánh giá ${order['nhan_vien_giao_ten'] ?? 'nhân viên giao hàng'}',
                    ),
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ...List.generate(
                            5,
                            (index) => Icon(
                              index < rating ? Icons.star : Icons.star_border,
                              color: Colors.amber,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Đã đánh giá',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if ('${order['binh_luan_danh_gia'] ?? ''}'.isNotEmpty)
                        Text('${order['binh_luan_danh_gia']}'),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmCancel(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hủy đơn hàng?'),
        content: const Text(
          'Bạn chỉ có thể hủy khi chưa có shipper nhận đơn. Bạn có chắc muốn hủy không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Không'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Hủy đơn'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await OrderService().cancelCustomerOrder(
        orderId: (order['id'] as num).toInt(),
        reason: 'Khách hàng chủ động hủy trước khi shipper nhận',
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã hủy đơn hàng')));
      await onCancelled();
    } on OrderServiceException catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
      await onCancelled();
    }
  }

  Future<void> _showRatingDialog(BuildContext context) async {
    final comment = TextEditingController();
    var stars = 5;
    var saving = false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Đánh giá nhân viên giao hàng'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${order['nhan_vien_giao_ten'] ?? 'Nhân viên giao hàng'}'),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    5,
                    (index) => IconButton(
                      onPressed: saving
                          ? null
                          : () => setDialogState(() => stars = index + 1),
                      iconSize: 34,
                      icon: Icon(
                        index < stars ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                ),
                TextField(
                  controller: comment,
                  enabled: !saving,
                  maxLines: 3,
                  maxLength: 500,
                  decoration: const InputDecoration(
                    labelText: 'Nhận xét (không bắt buộc)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(context, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDialogState(() => saving = true);
                      try {
                        await OrderService().rateDeliveredOrder(
                          orderId: (order['id'] as num).toInt(),
                          stars: stars,
                          comment: comment.text,
                        );
                        if (context.mounted) Navigator.pop(context, true);
                      } on OrderServiceException catch (error) {
                        setDialogState(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(error.message),
                              backgroundColor: AppColors.error,
                            ),
                          );
                        }
                      }
                    },
              child: saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Gửi đánh giá'),
            ),
          ],
        ),
      ),
    );
    comment.dispose();
    if (saved == true) await onRated();
  }

  Widget _line(IconData icon, String text, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );

  static String _money(dynamic value) {
    final number = (value as num?)?.round() ?? 0;
    return '${number.toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (match) => '${match[1]}.')}đ';
  }

  static String _distance(dynamic value) {
    final distance = (value as num?)?.toDouble() ?? 0;
    return distance.toStringAsFixed(2).replaceFirst('.', ',');
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year} '
      '${value.hour.toString().padLeft(2, '0')}:'
      '${value.minute.toString().padLeft(2, '0')}';

  static _StatusInfo _status(Map<String, dynamic> order) {
    final status = '${order['trang_thai']}';
    switch (status) {
      case 'CHO_LAY_HANG':
        return const _StatusInfo('Chờ lấy hàng', Colors.orange);
      case 'DA_LAY_HANG':
        final distance = (order['khoang_cach_km'] as num?)?.toDouble();
        final isDirectDelivery =
            order['phuong_tien'] == 'XE_MAY' ||
            (distance != null && distance <= 50);
        if (isDirectDelivery) {
          return const _StatusInfo('Đang giao', Colors.blue);
        }
        return const _StatusInfo('Đang chuyển về kho', Colors.blue);
      case 'DANG_VAN_CHUYEN':
        return const _StatusInfo('Đang vận chuyển', Colors.blue);
      case 'DEN_KHO_TRUNG_CHUYEN':
        return const _StatusInfo('Đã đến kho trung chuyển', AppColors.primary);
      case 'DEN_KHO_DICH':
        return const _StatusInfo('Đã đến kho đích', AppColors.primary);
      case 'GIAO_CHO_SHIPPER':
        return const _StatusInfo('Chờ giao hàng', Colors.blue);
      case 'DANG_GIAO_HANG':
        return const _StatusInfo('Đang giao hàng', Colors.blue);
      case 'DA_GIAO_HANG':
        return const _StatusInfo('Đã giao', AppColors.success);
      case 'GIAO_HANG_THAT_BAI':
        return const _StatusInfo('Giao hàng thất bại', AppColors.error);
      case 'HOAN_HANG':
        return const _StatusInfo('Đã hoàn hàng', Colors.deepOrange);
      case 'DA_HUY':
        return const _StatusInfo('Đã hủy', AppColors.error);
      default:
        return _StatusInfo(status.replaceAll('_', ' '), Colors.grey);
    }
  }

  void _showOrderDetailSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CustomerOrderDetailSheet(
        order: order,
        statusInfo: _status(order),
      ),
    );
  }
}

class _CustomerOrderDetailSheet extends StatefulWidget {
  const _CustomerOrderDetailSheet({
    required this.order,
    required this.statusInfo,
  });

  final Map<String, dynamic> order;
  final _StatusInfo statusInfo;

  @override
  State<_CustomerOrderDetailSheet> createState() =>
      _CustomerOrderDetailSheetState();
}

class _CustomerOrderDetailSheetState extends State<_CustomerOrderDetailSheet> {
  bool _loadingHistory = true;
  List<Map<String, dynamic>> _history = const [];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final orderId = (widget.order['id'] as num?)?.toInt();
    if (orderId == null) {
      if (mounted) setState(() => _loadingHistory = false);
      return;
    }
    try {
      final data = await OrderService().getCustomerOrderTracking(orderId);
      final raw = (data['lich_su'] as List?) ?? const [];
      if (!mounted) return;
      setState(() {
        _history = raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _loadingHistory = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingHistory = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final status = '${order['trang_thai'] ?? ''}';
    final createdAt = DateTime.tryParse('${order['ngay_tao'] ?? ''}')?.toLocal();
    final failureEntry = _history.cast<Map<String, dynamic>?>().firstWhere(
      (item) =>
          item != null &&
          (item['trang_thai_moi'] == 'GIAO_HANG_THAT_BAI' ||
              item['trang_thai'] == 'GIAO_HANG_THAT_BAI' ||
              '${item['hanh_dong'] ?? ''}'.toLowerCase().contains('thất bại')),
      orElse: () => null,
    );
    final returnEntry = _history.cast<Map<String, dynamic>?>().firstWhere(
      (item) =>
          item != null &&
          (item['trang_thai_moi'] == 'HOAN_HANG' ||
              item['trang_thai'] == 'HOAN_HANG'),
      orElse: () => null,
    );
    final evidenceUrl =
        '${failureEntry?['minh_chung'] ?? returnEntry?['minh_chung'] ?? ''}'
            .trim();
    final hasEvidenceImage =
        evidenceUrl.startsWith('http://') || evidenceUrl.startsWith('https://');
    final failureNote =
        '${failureEntry?['ghi_chu'] ?? failureEntry?['hanh_dong'] ?? ''}'.trim();

    return DraggableScrollableSheet(
      initialChildSize: .84,
      minChildSize: .55,
      maxChildSize: .96,
      expand: false,
      builder: (context, controller) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${order['ma_van_don'] ?? ''}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (createdAt != null)
                        Text(
                          'Tạo lúc ${_OrderHistoryCard._date(createdAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: widget.statusInfo.color.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    widget.statusInfo.label,
                    style: TextStyle(
                      color: widget.statusInfo.color,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            if (status == 'GIAO_HANG_THAT_BAI' || status == 'HOAN_HANG') ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: .28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.error,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            status == 'GIAO_HANG_THAT_BAI'
                                ? 'Chi tiết giao hàng thất bại'
                                : 'Chi tiết hoàn trả đơn hàng',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      failureNote.isNotEmpty
                          ? failureNote
                          : (_loadingHistory
                                ? 'Đang tải lý do từ nhật ký giao hàng...'
                                : 'Shipper đã báo giao không thành công cho người nhận.'),
                      style: const TextStyle(height: 1.4),
                    ),
                    if (hasEvidenceImage) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: () => showEvidenceImageDialog(
                          context,
                          imageUrl: evidenceUrl,
                          title: 'Ảnh minh chứng • ${order['ma_van_don'] ?? ''}',
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.network(
                            evidenceUrl,
                            height: 190,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          onPressed: () => showEvidenceImageDialog(
                            context,
                            imageUrl: evidenceUrl,
                            title:
                                'Ảnh minh chứng • ${order['ma_van_don'] ?? ''}',
                          ),
                          icon: const Icon(Icons.zoom_in_rounded, size: 18),
                          label: const Text('Phóng to ảnh minh chứng'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            _sectionCard(
              context,
              title: 'Người gửi',
              icon: Icons.outbox_outlined,
              rows: [
                ('Họ tên', '${order['nguoi_gui_ten'] ?? '---'}'),
                ('Số điện thoại', '${order['nguoi_gui_sdt'] ?? '---'}'),
                ('Địa chỉ', '${order['nguoi_gui_dia_chi'] ?? '---'}'),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Người nhận',
              icon: Icons.move_to_inbox_outlined,
              rows: [
                ('Họ tên', '${order['nguoi_nhan_ten'] ?? '---'}'),
                ('Số điện thoại', '${order['nguoi_nhan_sdt'] ?? '---'}'),
                ('Địa chỉ', '${order['nguoi_nhan_dia_chi'] ?? '---'}'),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              context,
              title: 'Thông tin kiện hàng & cước phí',
              icon: Icons.inventory_2_outlined,
              rows: [
                ('Khối lượng', '${order['can_nang'] ?? 0} kg'),
                ('Giá trị hàng', _OrderHistoryCard._money(order['gia_tri_hang'])),
                ('Thu hộ (COD)', _OrderHistoryCard._money(order['cod'])),
                (
                  'Phí vận chuyển',
                  _OrderHistoryCard._money(order['phi_van_chuyen']),
                ),
                (
                  'Quãng đường',
                  '${_OrderHistoryCard._distance(order['khoang_cach_km'])} km',
                ),
                if ('${order['nhan_vien_giao_ten'] ?? ''}'.trim().isNotEmpty)
                  ('Nhân viên phụ trách', '${order['nhan_vien_giao_ten']}'),
                if ('${order['ghi_chu'] ?? ''}'.trim().isNotEmpty)
                  ('Ghi chú', '${order['ghi_chu']}'),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Nhật ký xử lý đơn hàng',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (_loadingHistory)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_history.isEmpty)
              Text(
                'Chưa có nhật ký chi tiết cho đơn hàng này.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: _history.map((item) {
                    final dt = DateTime.tryParse(
                      '${item['thoi_gian'] ?? ''}',
                    )?.toLocal();
                    final action =
                        '${item['hanh_dong'] ?? item['trang_thai'] ?? 'Cập nhật đơn hàng'}';
                    final note = '${item['ghi_chu'] ?? ''}'.trim();
                    final img = '${item['minh_chung'] ?? ''}'.trim();
                    final hasImg =
                        img.startsWith('http://') || img.startsWith('https://');
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 5),
                            child: Icon(
                              Icons.circle,
                              size: 8,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  action,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      note,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                if (hasImg)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        GestureDetector(
                                          onTap: () => showEvidenceImageDialog(
                                            context,
                                            imageUrl: img,
                                            title: action,
                                          ),
                                          child: ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            child: Image.network(
                                              img,
                                              height: 120,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, _, _) =>
                                                  const SizedBox.shrink(),
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          style: TextButton.styleFrom(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 0,
                                              vertical: 2,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                          ),
                                          onPressed: () =>
                                              showEvidenceImageDialog(
                                                context,
                                                imageUrl: img,
                                                title: action,
                                              ),
                                          icon: const Icon(
                                            Icons.image_outlined,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Xem ảnh minh chứng',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (dt != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      _OrderHistoryCard._date(dt),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<(String, String)> rows,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...rows.map(
            (row) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 118,
                    child: Text(
                      row.$1,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      row.$2,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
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

class _StatusInfo {
  const _StatusInfo(this.label, this.color);
  final String label;
  final Color color;
}
