import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/app_colors.dart';
import '../../widgets/account_settings_card.dart';
import '../../services/customer_auth_service.dart';
import '../../services/warehouse_employee_service.dart';
import '../../widgets/dots_loading_indicator.dart';
import '../auth/login_screen.dart';

class EmployeeHomeScreen extends StatefulWidget {
  const EmployeeHomeScreen({super.key});

  @override
  State<EmployeeHomeScreen> createState() => _EmployeeHomeScreenState();
}

class _EmployeeHomeScreenState extends State<EmployeeHomeScreen> {
  final _service = WarehouseEmployeeService();
  int _tab = 0;
  bool _loading = true;
  bool _quickSaving = false;
  String? _error;
  Map<String, dynamic> _overview = {};
  List<Map<String, dynamic>> _activities = [];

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
      final overview = await _service.overview();
      final staffId = (overview['nhan_vien_id'] as num?)?.toInt();
      final activities = await _service.activityHistory(staffId: staffId);
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _activities = activities;
      });
    } on WarehouseEmployeeException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeBorder = Color(0xFFCBEAE5);
    const surfaceSubtle = Color(0xFFF5F9F9);
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;

    final tabIcon = switch (_tab) {
      0 => Icons.grid_view_rounded,
      1 => Icons.history_rounded,
      2 => Icons.qr_code_scanner_rounded,
      _ => Icons.person_rounded,
    };

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A1413) : surfaceSubtle,
      appBar: AppBar(
        toolbarHeight: 62,
        backgroundColor: isDark ? const Color(0xFF111F1D) : Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: border),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [jadePrimary, jadeDeep],
                ),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(tabIcon, color: jadeBright, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                switch (_tab) {
                  0 => 'Tổng quan công việc',
                  1 => 'Lịch sử thao tác',
                  2 => 'Quét hàng theo chuyến',
                  _ => 'Tài khoản',
                },
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16.5,
                  letterSpacing: -0.2,
                ),
              ),
            ),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: DotsLoadingIndicator())
          : _error != null
          ? _ErrorState(message: _error!, retry: _load)
          : IndexedStack(
              index: _tab,
              children: [
                _Dashboard(
                  service: _service,
                  data: _overview,
                  saving: _quickSaving,
                  onRefresh: _load,
                  onDataChanged: _refreshSilent,
                  onQuickScanReceive: _quickScanReceive,
                  onQuickManualReceive: _quickManualReceive,
                  onOpenTripScanner: () => setState(() => _tab = 2),
                ),
                _ActivityHistoryTab(
                  activities: _activities,
                  onRefresh: _refreshSilent,
                ),
                _TripScanner(
                  service: _service,
                  staffId: (_overview['nhan_vien_id'] as num?)?.toInt(),
                  warehouseId: (_overview['kho_id'] as num?)?.toInt(),
                  onChanged: _refreshSilent,
                  onActivityLogged: _refreshSilent,
                ),
                _Account(
                  data: _overview,
                  onRefresh: _load,
                  onLogout: _logout,
                ),
              ],
            ),
      bottomNavigationBar: _WarehouseFloatingTabBar(
        currentIndex: _tab,
        onSelectTab: (value) {
          setState(() => _tab = value);
          if (value == 1) {
            _refreshSilent();
          }
        },
        onQuickScan: _loading || _quickSaving ? null : _quickScanReceive,
      ),
    );
  }

  Future<void> _refreshSilent() async {
    try {
      final overview = await _service.overview();
      final staffId = (overview['nhan_vien_id'] as num?)?.toInt();
      final activities = await _service.activityHistory(staffId: staffId);
      if (!mounted) return;
      setState(() {
        _overview = overview;
        _activities = activities;
      });
    } on WarehouseEmployeeException {
      // Bỏ qua lỗi làm mới nền.
    }
  }

  Future<void> _submitQuickReceive(String code) async {
    setState(() => _quickSaving = true);
    try {
      await _service.receiveParcel(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã nhập kiện hàng vào kho')),
      );
      await _load();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _quickSaving = false);
    }
  }

  Future<void> _quickScanReceive() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _WarehouseQrScanner(
          title: 'Quét nhập kho',
          onScanCode: (code) async {
            await _service.receiveParcel(code);
            // Cập nhật dữ liệu nền ngay lập tức sau mỗi mã quét thành công
            _load();
            return 'Đã lưu nhập kho';
          },
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _quickManualReceive() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualParcelCodeDialog(
        title: 'Nhập bằng mã',
        helperText: 'Nhập mã vận đơn (ví dụ: VEX...) hoặc mã QR của kiện hàng.',
      ),
    );
    if (code == null || !mounted) return;
    await _submitQuickReceive(code);
  }

  Future<void> _logout() async {
    await CustomerAuthService().logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }
}

class _TripScanner extends StatefulWidget {
  const _TripScanner({
    required this.service,
    required this.staffId,
    required this.warehouseId,
    required this.onChanged,
    required this.onActivityLogged,
  });

  final WarehouseEmployeeService service;
  final int? staffId;
  final int? warehouseId;
  final Future<void> Function() onChanged;
  final Future<void> Function() onActivityLogged;

  @override
  State<_TripScanner> createState() => _TripScannerState();
}

class _TripScannerState extends State<_TripScanner> {
  final _vehicleController = TextEditingController();
  int? _tripId;
  String _action = 'XEP_LEN_XE';
  bool _saving = false;
  bool _searching = false;
  bool _searched = false;
  Map<String, dynamic>? _vehicle;
  List<Map<String, dynamic>> _trips = [];

  Map<String, dynamic>? _tripForId(int? id) {
    for (final trip in _trips) {
      if ((trip['id'] as num).toInt() == id) return trip;
    }
    return null;
  }

  Map<String, dynamic>? get _selectedTrip => _tripForId(_tripId);

  @override
  void dispose() {
    _vehicleController.dispose();
    super.dispose();
  }

  void _clearVehicleResult() {
    if (!_searched && _vehicle == null && _trips.isEmpty) return;
    setState(() {
      _searched = false;
      _vehicle = null;
      _trips = [];
      _tripId = null;
    });
  }

  Future<void> _findVehicle({bool notifyWhenEmpty = true}) async {
    final keyword = _vehicleController.text.trim();
    final previousTripId = _tripId;
    final previousAction = _action;
    if (keyword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nhập ID xe hoặc biển số xe')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
    });
    try {
      final result = await widget.service.findTripsByVehicle(keyword);
      if (!mounted) return;
      final trips = List<Map<String, dynamic>>.from(
        (result['chuyen_xe'] as List?) ?? const [],
      );
      setState(() {
        _searched = true;
        _vehicle = result['xe'] == null
            ? null
            : Map<String, dynamic>.from(result['xe'] as Map);
        _trips = trips;
        final selected = trips.where((trip) => (trip['id'] as num?)?.toInt() == previousTripId).firstOrNull;
        final nextTrip = selected ?? (trips.length == 1 ? trips.first : null);
        _tripId = (nextTrip?['id'] as num?)?.toInt();
        if (nextTrip != null) {
          _action = previousAction == 'XEP_CHANG_TIEP' && previousTripId == _tripId
              ? previousAction : '${nextTrip['thao_tac'] ?? _action}';
        }
      });
      if (notifyWhenEmpty && trips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Xe tồn tại nhưng chưa có chuyến phù hợp tại kho này',
            ),
          ),
        );
      }
    } on WarehouseEmployeeException catch (error) {
      if (!mounted) return;
      setState(() => _searched = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.message),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<String?> _askManualParcelCode({
    required String title,
    required String helperText,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _ManualParcelCodeDialog(
      title: title,
      helperText: helperText,
    ),
  );

  Future<void> _submitReceiveParcel(String code) async {
    setState(() => _saving = true);
    try {
      await widget.service.receiveParcel(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã nhập kiện hàng vào kho')),
      );
      await widget.onChanged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _receiveAtWarehouse() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _WarehouseQrScanner(
          title: 'Quét nhập kho',
          onScanCode: (code) async {
            await widget.service.receiveParcel(code);
            widget.onChanged();
            return 'Đã lưu nhập kho';
          },
        ),
      ),
    );
    if (mounted) await widget.onChanged();
  }

  Future<void> _receiveAtWarehouseManual() async {
    final code = await _askManualParcelCode(
      title: 'Nhập bằng mã',
      helperText: 'Nhập mã vận đơn (ví dụ: VEX...) hoặc mã QR của kiện hàng.',
    );
    if (code == null || !mounted) return;
    await _submitReceiveParcel(code);
  }

  bool _canScanSelectedTrip() {
    if (_tripId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Hãy chọn chuyến xe trước')));
      return false;
    }
    if (_selectedTrip?['da_niem_phong'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _action == 'NHAP_KHO'
                ? 'Hãy mở niêm phong xe trước khi quét dỡ kiện'
                : 'Xe đã niêm phong, không thể xếp thêm kiện',
          ),
        ),
      );
      return false;
    }
    return true;
  }

  Future<void> _submitTripParcel(String code) async {
    setState(() => _saving = true);
    try {
      final trip = _selectedTrip;
      final result = await widget.service.scanParcel(
        tripId: _tripId!,
        code: code,
        action: 'TU_DONG',
        staffId: widget.staffId,
        warehouseId: widget.warehouseId,
        tripCode: trip?['ma_chuyen']?.toString(),
        plate: trip?['bien_so_xe']?.toString(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == 'DA_XEP_HANG'
                ? 'Đã xếp kiện lên xe'
                : 'Đã nhập kiện vào kho',
          ),
        ),
      );
      await _findVehicle(notifyWhenEmpty: false);
      await widget.onActivityLogged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _scan() async {
    if (!_canScanSelectedTrip()) return;
    final trip = _selectedTrip;
    final tripId = _tripId!;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _WarehouseQrScanner(
          title: 'Quét mã kiện hàng',
          onScanCode: (code) async {
            final result = await widget.service.scanParcel(
              tripId: tripId,
              code: code,
              action: 'TU_DONG',
              staffId: widget.staffId,
              warehouseId: widget.warehouseId,
              tripCode: trip?['ma_chuyen']?.toString(),
              plate: trip?['bien_so_xe']?.toString(),
            );
            // Đồng bộ ngay dữ liệu chuyến & lịch sử sau mỗi kiện vừa quét
            _findVehicle(notifyWhenEmpty: false);
            widget.onActivityLogged();
            return result == 'DA_XEP_HANG'
                ? 'Đã lưu xếp lên xe'
                : 'Đã lưu dỡ nhập kho';
          },
        ),
      ),
    );
    if (!mounted) return;
    await _findVehicle(notifyWhenEmpty: false);
    await widget.onActivityLogged();
  }

  Future<void> _scanManual() async {
    if (!_canScanSelectedTrip()) return;
    final code = await _askManualParcelCode(
      title: 'Nhập mã kiện hàng',
      helperText: 'Nhập chính xác mã vận đơn hoặc mã QR trên kiện hàng.',
    );
    if (code == null || !mounted) return;
    await _submitTripParcel(code);
  }

  Future<void> _confirmUnloadComplete() async {
    final trip = _selectedTrip;
    if (trip == null || _tripId == null) return;
    final total = (trip['so_kien_chang'] as num?)?.toInt() ?? 0;
    final scanned = (trip['so_kien_da_nhap'] as num?)?.toInt() ?? 0;
    if (trip['da_do_xong'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Còn ${total - scanned} kiện chưa quét nhập kho'),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Xác nhận đã dỡ xong'),
        content: Text(
          'Đã quét đủ $scanned/$total kiện. Hãy kiểm tra thùng xe không còn kiện trước khi xác nhận.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Kiểm tra lại'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(dialogContext, true),
            icon: const Icon(Icons.task_alt_rounded),
            label: const Text('Xác nhận dỡ xong'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _saving = true);
    try {
      final result = await widget.service.confirmUnloadComplete(
        tripId: _tripId!,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result == 'DA_HOAN_THANH'
                ? 'Đã dỡ xong và hoàn thành chuyến xe'
                : 'Đã dỡ xong, có thể xếp hàng cho chặng tiếp theo',
          ),
        ),
      );
      await _findVehicle(notifyWhenEmpty: false);
      await widget.onChanged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _askForSealCode({
    required String title,
    required Map<String, dynamic> trip,
    required String helperText,
    required String label,
    required String hint,
    required String confirmLabel,
    required IconData icon,
  }) => showDialog<String>(
    context: context,
    builder: (_) => _SealCodeDialog(
      title: title,
      tripLabel: '${trip['ma_chuyen']} • ${trip['bien_so_xe']}',
      helperText: helperText,
      label: label,
      hint: hint,
      confirmLabel: confirmLabel,
      icon: icon,
    ),
  );

  Future<void> _sealTrip() async {
    final trip = _selectedTrip;
    if (trip == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Hãy chọn chuyến xe trước')));
      return;
    }
    if (trip['thao_tac'] != 'XEP_LEN_XE' &&
        !(trip['thao_tac'] == 'NHAP_KHO' && trip['da_do_xong'] == true && trip['da_niem_phong'] != true)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Chỉ kho xuất phát mới được niêm phong xe'),
        ),
      );
      return;
    }

    final sealCode = await _askForSealCode(
      title: 'Niêm phong xe',
      trip: trip,
      helperText:
          'Xác nhận đã quét đủ kiện, đóng cửa xe và nhập mã trên dây niêm phong.',
      label: 'Mã niêm phong',
      hint: 'Nhập mã trên dây niêm phong',
      confirmLabel: 'Xác nhận niêm phong',
      icon: Icons.lock_rounded,
    );
    if (sealCode == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await widget.service.sealTrip(tripId: _tripId!, sealCode: sealCode);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã niêm phong xe thành công')),
      );
      await _findVehicle(notifyWhenEmpty: false);
      await widget.onActivityLogged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _unsealTrip() async {
    final trip = _selectedTrip;
    final tripId = _tripId;
    if (trip == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Hãy chọn chuyến xe trước')));
      return;
    }
    if (trip['thao_tac'] != 'NHAP_KHO') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chỉ kho đến mới được mở niêm phong xe')),
      );
      return;
    }
    if (trip['trang_thai'] != 'DA_DEN') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tài xế phải xác nhận đã đến kho trước')),
      );
      return;
    }

    final sealCode = await _askForSealCode(
      title: 'Mở niêm phong xe',
      trip: trip,
      helperText:
          'Kiểm tra dây niêm phong còn nguyên vẹn rồi nhập đúng mã đang gắn trên cửa xe.',
      label: 'Mã niêm phong trên xe',
      hint: 'Nhập mã để đối chiếu',
      confirmLabel: 'Xác nhận mở',
      icon: Icons.lock_open_rounded,
    );
    if (sealCode == null || !mounted) return;

    setState(() => _saving = true);
    try {
      await widget.service.unsealTrip(tripId: tripId!, sealCode: sealCode);
      if (!mounted) return;
      // Giữ nguyên xe/chuyến đang chọn. Tải lại màn hình cha ở đây sẽ hủy
      // scanner, khiến nhân viên phải nhập lại xe trước khi quét tiếp.
      setState(() {
        _trips = _trips.map((item) {
          final itemId = (item['id'] as num?)?.toInt();
          return itemId == tripId
              ? {...item, 'da_niem_phong': false}
              : item;
        }).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã mở niêm phong, có thể dỡ kiện')),
      );
      await widget.onActivityLogged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasTrips = _trips.isNotEmpty;
    final selectedTrip = _selectedTrip;
    final selectedTripSealed = selectedTrip?['da_niem_phong'] == true;
    final totalOnTruck = (selectedTrip?['so_kien'] as num?)?.toInt() ?? 0;
    final unloadTotal = (selectedTrip?['so_kien_chang'] as num?)?.toInt() ?? 0;
    final unloadScanned =
        (selectedTrip?['so_kien_da_nhap'] as num?)?.toInt() ?? 0;
    final unloadComplete = selectedTrip?['da_do_xong'] == true;

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth >= 900 ? 32.0 : 16.0;
        return ListView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            20,
            horizontalPadding,
            32,
          ),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _WarehouseReceivePanel(
                      saving: _saving,
                      onScan: _receiveAtWarehouse,
                      onManual: _receiveAtWarehouseManual,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: _saving ? null : () async {
                        await Navigator.of(context).push<void>(MaterialPageRoute(
                          builder: (_) => _WarehouseQrScanner(
                            title: 'Quét xác nhận kiện hoàn',
                            onScanCode: (code) async {
                              await widget.service.confirmReturnedParcel(code);
                              await widget.onActivityLogged();
                              return 'Đã xác nhận nhận lại kiện tại kho';
                            },
                          ),
                        ));
                        if (mounted) await widget.onActivityLogged();
                      },
                      icon: const Icon(Icons.assignment_return_outlined),
                      label: const Text('Quét xác nhận kiện hoàn'),
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Xử lý theo chuyến xe',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Kiểm tra xe để tự động xác định chuyến và thao tác quét kiện',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary10,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _searched
                                ? '${_trips.length} chuyến'
                                : 'Chưa chọn xe',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LayoutBuilder(
                            builder: (context, searchConstraints) {
                              final compact = searchConstraints.maxWidth < 560;
                              final input = TextField(
                                controller: _vehicleController,
                                enabled: !_searching && !_saving,
                                textInputAction: TextInputAction.search,
                                autocorrect: false,
                                textCapitalization:
                                    TextCapitalization.characters,
                                onChanged: (_) => _clearVehicleResult(),
                                onSubmitted: (_) => _findVehicle(),
                                decoration: const InputDecoration(
                                  labelText: 'ID xe hoặc biển số xe',
                                  hintText: 'Ví dụ: 29C346028 hoặc 12',
                                  prefixIcon: Icon(
                                    Icons.directions_car_outlined,
                                  ),
                                ),
                              );
                              final button = SizedBox(
                                height: 56,
                                child: FilledButton.icon(
                                  onPressed: _searching || _saving
                                      ? null
                                      : () => _findVehicle(),
                                  icon: _searching
                                      ? const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.search_rounded),
                                  label: Text(
                                    _searching
                                        ? 'Đang kiểm tra'
                                        : 'Kiểm tra xe',
                                  ),
                                ),
                              );
                              if (compact) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    input,
                                    const SizedBox(height: 10),
                                    button,
                                  ],
                                );
                              }
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: input),
                                  const SizedBox(width: 10),
                                  SizedBox(width: 180, child: button),
                                ],
                              );
                            },
                          ),
                          if (_vehicle != null) ...[
                            const SizedBox(height: 12),
                            _VehicleLookupResult(vehicle: _vehicle!),
                          ],
                          if (hasTrips) ...[
                            const SizedBox(height: 14),
                            DropdownButtonFormField<int>(
                              key: ValueKey(
                                '${_vehicle?['id']}-$_tripId-${_trips.length}',
                              ),
                              initialValue: _tripId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Chuyến của xe tại kho',
                                hintText: 'Chọn chuyến xe để xử lý',
                                prefixIcon: Icon(Icons.local_shipping_outlined),
                              ),
                              items: _trips
                                  .map(
                                    (trip) => DropdownMenuItem(
                                      value: (trip['id'] as num).toInt(),
                                      child: Text(
                                        '${trip['ma_chuyen']} • ${trip['bien_so_xe']} • ${trip['ten_kho_di']} → ${trip['ten_kho_den']}',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: _saving
                                  ? null
                                  : (value) {
                                      final trip = _tripForId(value);
                                      setState(() {
                                        _tripId = value;
                                        if (trip?['thao_tac'] != null) {
                                          _action = '${trip!['thao_tac']}';
                                        }
                                      });
                                    },
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (hasTrips)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 50,
                                  child: FilledButton.icon(
                                    onPressed: _saving || selectedTripSealed
                                        ? null
                                        : _scan,
                                    icon: _saving
                                        ? const SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.qr_code_scanner_rounded,
                                          ),
                                    label: Text(
                                      selectedTripSealed
                                          ? (selectedTrip?['thao_tac'] ==
                                                    'NHAP_KHO')
                                                ? 'Mở niêm phong trước khi dỡ'
                                                : 'Xe đã niêm phong'
                                          : _saving
                                          ? 'Đang xử lý...'
                                          : 'Quét mã kiện hàng',
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 48,
                                  child: OutlinedButton.icon(
                                    onPressed: _saving || selectedTripSealed
                                        ? null
                                        : _scanManual,
                                    icon: const Icon(
                                      Icons.keyboard_alt_outlined,
                                    ),
                                    label: const Text('Nhập bằng mã'),
                                  ),
                                ),
                                if (selectedTrip?['thao_tac'] ==
                                    'XEP_LEN_XE' || _action == 'XEP_CHANG_TIEP') ...[
                                  const SizedBox(height: 10),
                                  if (selectedTripSealed)
                                    const _SealedTripNotice()
                                  else
                                    SizedBox(
                                      height: 50,
                                      child: OutlinedButton.icon(
                                        onPressed: _saving || _tripId == null
                                            ? null
                                            : _sealTrip,
                                        icon: const Icon(Icons.lock_rounded),
                                        label: const Text(
                                          'Đã quét xong • Niêm phong xe',
                                        ),
                                      ),
                                    ),
                                ] else if (selectedTrip?['thao_tac'] ==
                                    'NHAP_KHO') ...[
                                  const SizedBox(height: 10),
                                  if (selectedTripSealed) ...[
                                    const _SealedTripNotice(),
                                    const SizedBox(height: 10),
                                    SizedBox(
                                      height: 50,
                                      child: FilledButton.icon(
                                        onPressed: _saving || _tripId == null
                                            ? null
                                            : _unsealTrip,
                                        icon: const Icon(
                                          Icons.lock_open_rounded,
                                        ),
                                        label: const Text(
                                          'Kiểm tra và mở niêm phong',
                                        ),
                                      ),
                                    ),
                                  ] else
                                    const _OpenedSealNotice(),
                                  const SizedBox(height: 10),
                                  _UnloadProgress(
                                    scanned: unloadScanned,
                                    total: unloadTotal,
                                    totalOnTruck: totalOnTruck,
                                  ),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    height: 50,
                                    child: FilledButton.icon(
                                      onPressed:
                                          _saving ||
                                              selectedTripSealed ||
                                              !unloadComplete
                                          ? null
                                          : _confirmUnloadComplete,
                                      icon: const Icon(Icons.task_alt_rounded),
                                      label: Text(
                                        unloadComplete
                                            ? 'Xác nhận đã dỡ xong'
                                            : 'Còn ${unloadTotal - unloadScanned} kiện chưa quét',
                                      ),
                                    ),
                                  ),
                                  if (!selectedTripSealed && unloadComplete) ...[
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed: _saving ? null : _sealTrip,
                                      icon: const Icon(Icons.lock_rounded),
                                      label: const Text('Niêm phong cho chặng tiếp theo'),
                                    ),
                                  ],
                                ],
                              ],
                            )
                          else
                            _WarehouseVehiclePrompt(
                              searched: _searched,
                              vehicleFound: _vehicle != null,
                              onRetry: _findVehicle,
                            ),
                        ],
                      ),
                    ),
                    if (hasTrips) ...[
                      const SizedBox(height: 24),
                      Text(
                        'Chuyến xe được gán',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._trips.map((trip) {
                        final id = (trip['id'] as num).toInt();
                        return _AssignedTripCard(
                          trip: trip,
                          selected: id == _tripId,
                          onTap: _saving
                              ? null
                              : () => setState(() {
                                  _tripId = id;
                                  if (trip['thao_tac'] != null) {
                                    _action = '${trip['thao_tac']}';
                                  }
                                }),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _UnloadProgress extends StatelessWidget {
  const _UnloadProgress({
    required this.scanned,
    required this.total,
    this.totalOnTruck = 0,
  });

  final int scanned;
  final int total;
  final int totalOnTruck;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final remaining = (total - scanned).clamp(0, total);
    final complete = remaining == 0;
    final progress = total == 0 ? 1.0 : (scanned / total).clamp(0.0, 1.0);
    final transitCount = (totalOnTruck - total).clamp(0, totalOnTruck);
    final titleText = total == 0 && totalOnTruck > 0
        ? 'Không có kiện cần dỡ tại kho này ($transitCount kiện đi tiếp)'
        : complete
        ? 'Đã quét đủ $scanned/$total kiện cần dỡ'
        : 'Đã dỡ $scanned/$total kiện, còn $remaining kiện trên xe';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: complete
            ? AppColors.success.withValues(alpha: 0.09)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: complete
              ? AppColors.success.withValues(alpha: 0.4)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                complete
                    ? Icons.inventory_2_outlined
                    : Icons.downloading_rounded,
                color: complete ? AppColors.success : AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  titleText,
                  style: TextStyle(
                    color: complete ? AppColors.success : colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (totalOnTruck > 0) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _UnloadCountChip(
                    label: 'Tổng trên xe',
                    value: '$totalOnTruck',
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _UnloadCountChip(
                    label: 'Cần dỡ kho này',
                    value: '$scanned/$total',
                    highlight: true,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _UnloadCountChip(
                    label: 'Đi chặng sau',
                    value: '$transitCount',
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          LinearProgressIndicator(
            value: progress,
            minHeight: 6,
            borderRadius: BorderRadius.circular(999),
            backgroundColor: colors.surfaceContainerHighest,
            color: complete ? AppColors.success : AppColors.primary,
          ),
          if (complete) ...[
            const SizedBox(height: 8),
            Text(
              total == 0 && totalOnTruck > 0
                  ? 'Kiểm tra lại thùng xe còn nguyên $transitCount kiện đi chặng sau rồi xác nhận.'
                  : 'Kiểm tra thùng xe rồi xác nhận để kết thúc công đoạn dỡ hàng.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnloadCountChip extends StatelessWidget {
  const _UnloadCountChip({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: highlight
            ? AppColors.primary.withValues(alpha: 0.1)
            : colors.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight
              ? AppColors.primary.withValues(alpha: 0.35)
              : colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              color: highlight ? AppColors.primary : colors.onSurface,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SealedTripNotice extends StatelessWidget {
  const _SealedTripNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: AppColors.success.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
    ),
    child: Row(
      children: [
        const Icon(Icons.lock_rounded, color: AppColors.success),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Xe đã được niêm phong',
            style: TextStyle(
              color: AppColors.success,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class _OpenedSealNotice extends StatelessWidget {
  const _OpenedSealNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: AppColors.primary10,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
    ),
    child: const Row(
      children: [
        Icon(Icons.lock_open_rounded, color: AppColors.primary),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Xe không còn niêm phong đang đóng, có thể quét dỡ kiện',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    ),
  );
}

class _WarehouseReceivePanel extends StatelessWidget {
  const _WarehouseReceivePanel({
    required this.saving,
    required this.onScan,
    required this.onManual,
  });

  final bool saving;
  final VoidCallback onScan;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      gradient: AppColors.primaryGradient,
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryShadow,
          blurRadius: 22,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 620;
        final information = Row(
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.inventory_2_rounded,
                color: Colors.white,
                size: 30,
              ),
            ),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nhập kiện vào kho',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Nhận kiện từ nhân viên lấy hàng bằng QR, Code 128 hoặc nhập mã',
                    style: TextStyle(color: Colors.white, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        );
        final scanButton = SizedBox(
          height: 48,
          child: FilledButton.icon(
            onPressed: saving ? null : onScan,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.primary,
              disabledBackgroundColor: Colors.white54,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text(
              'Quét mã nhập kho',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        );
        final manualButton = SizedBox(
          height: 46,
          child: OutlinedButton.icon(
            onPressed: saving ? null : onManual,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              disabledForegroundColor: Colors.white54,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.65)),
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.keyboard_alt_outlined, size: 19),
            label: const Text(
              'Nhập bằng mã',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              information,
              const SizedBox(height: 18),
              scanButton,
              const SizedBox(height: 10),
              manualButton,
            ],
          );
        }
        return Row(
          children: [
            Expanded(child: information),
            const SizedBox(width: 24),
            SizedBox(
              width: 240,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  scanButton,
                  const SizedBox(height: 10),
                  manualButton,
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _VehicleLookupResult extends StatelessWidget {
  const _VehicleLookupResult({required this.vehicle});

  final Map<String, dynamic> vehicle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primary10,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${vehicle['bien_so_xe']}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'ID xe: ${vehicle['id']}'
                  '${vehicle['ten_tai_xe'] == null ? '' : ' • Tài xế: ${vehicle['ten_tai_xe']}'}',
                  style: TextStyle(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const Text(
            'Đã xác minh',
            style: TextStyle(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _WarehouseVehiclePrompt extends StatelessWidget {
  const _WarehouseVehiclePrompt({
    required this.searched,
    required this.vehicleFound,
    required this.onRetry,
  });

  final bool searched;
  final bool vehicleFound;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Icon(
              searched ? Icons.route_outlined : Icons.search_rounded,
              size: 30,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            searched && vehicleFound
                ? 'Xe chưa có chuyến phù hợp'
                : searched
                ? 'Không tìm thấy xe'
                : 'Nhập xe để tìm chuyến',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            searched && vehicleFound
                ? 'Xe đã được xác minh nhưng không có chuyến đi hoặc đến kho này.'
                : searched
                ? 'Kiểm tra lại ID xe hoặc biển số rồi thử lại.'
                : 'Nhập đúng ID xe hoặc biển số xe. Hệ thống sẽ kiểm tra rồi mới hiển thị chuyến được gán.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          if (searched) ...[
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Kiểm tra lại'),
            ),
          ],
        ],
      ),
    );
  }
}

class _AssignedTripCard extends StatelessWidget {
  const _AssignedTripCard({
    required this.trip,
    this.selected = false,
    this.onTap,
  });

  final Map<String, dynamic> trip;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: selected ? AppColors.primary10 : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected ? AppColors.primary : colors.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.primary10,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${trip['ma_chuyen']}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${trip['ten_kho_di']} → ${trip['ten_kho_den']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${trip['so_kien']} kiện',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${trip['bien_so_xe']}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (trip['da_niem_phong'] == true) ...[
                      const SizedBox(height: 4),
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 14,
                            color: AppColors.success,
                          ),
                          SizedBox(width: 3),
                          Text(
                            'Đã niêm phong',
                            style: TextStyle(
                              color: AppColors.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WarehouseQrScanner extends StatefulWidget {
  const _WarehouseQrScanner({
    this.title = 'Quét mã kiện hàng',
    this.onScanCode,
  });

  final String title;
  final Future<String> Function(String code)? onScanCode;

  @override
  State<_WarehouseQrScanner> createState() => _WarehouseQrScannerState();
}

class _WarehouseQrScannerState extends State<_WarehouseQrScanner>
    with SingleTickerProviderStateMixin {
  static const _scannerBg = Color(0xFF0B1F1C);
  static const _scannerPanel = Color(0xFF112C28);
  static const _scannerBorder = Color(0xFF1E4640);
  static const _jadePrimary = Color(0xFF00796B);
  static const _jadeDeep = Color(0xFF005B4F);
  static const _jadeBright = Color(0xFF00BFA5);
  static const _jadeTintSoft = Color(0xFFF2FAFA);
  static const _jadeBorder = Color(0xFFCBEAE5);
  static const _inkMutedLight = Color(0xFFC7E8E3);

  bool _handled = false;
  bool _processing = false;
  bool _flashOn = false;
  bool _showManual = false;
  int _successCount = 0;
  String? _statusMessage;
  bool _statusIsError = false;
  String? _lastScannedCode;
  DateTime? _lastScannedAt;
  String? _manualError;
  final _manualController = TextEditingController();
  late final AnimationController _laserController;

  bool get _isContinuous => widget.onScanCode != null;

  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128],
  );

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserController.dispose();
    _manualController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggleFlash() async {
    try {
      await _controller.toggleTorch();
      if (mounted) setState(() => _flashOn = !_flashOn);
    } catch (_) {
      // Một số thiết bị web/desktop không có đèn flash.
    }
  }

  Future<void> _switchCamera() async {
    try {
      await _controller.switchCamera();
    } catch (_) {}
  }

  Future<void> _handleCode(String rawCode, {bool fromManual = false}) async {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    if (!_isContinuous) {
      if (_handled) return;
      _handled = true;
      Navigator.pop(context, code);
      return;
    }

    if (_processing) return;
    final now = DateTime.now();
    if (!fromManual &&
        _lastScannedCode == code &&
        _lastScannedAt != null &&
        now.difference(_lastScannedAt!) < const Duration(milliseconds: 2500)) {
      return;
    }

    _lastScannedCode = code;
    _lastScannedAt = now;
    setState(() {
      _processing = true;
      _manualError = null;
    });

    try {
      final msg = await widget.onScanCode!(code);
      if (!mounted) return;
      if (fromManual) _manualController.clear();
      setState(() {
        _successCount++;
        _statusIsError = false;
        _statusMessage = '$msg ($code)';
      });
    } on WarehouseEmployeeException catch (error) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusIsError = true;
        _statusMessage = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  void _submitManualCode() {
    final code = _manualController.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _manualError = 'Vui lòng nhập mã kiện hàng hợp lệ.');
      return;
    }
    _handleCode(code, fromManual: true);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Scaffold(
      backgroundColor: _scannerBg,
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Live Camera Feed
          MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              if (capture.barcodes.isEmpty) return;
              final value = capture.barcodes.first.rawValue;
              if (value == null || value.trim().isEmpty) return;
              _handleCode(value);
            },
          ),

          // Subtle dark-jade vignette for contrast
          IgnorePointer(
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    _scannerBg.withValues(alpha: 0.72),
                    _scannerBg.withValues(alpha: 0.18),
                    _scannerBg.withValues(alpha: 0.18),
                    _scannerBg.withValues(alpha: 0.82),
                  ],
                  stops: const [0.0, 0.22, 0.68, 1.0],
                ),
              ),
            ),
          ),

          // Contextual Task Header
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              decoration: BoxDecoration(
                color: _scannerBg.withValues(alpha: 0.92),
                border: const Border(bottom: BorderSide(color: _scannerBorder)),
              ),
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: _scannerPanel,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: () => Navigator.of(context).maybePop(),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _scannerBorder),
                            ),
                            child: const Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              _isContinuous
                                  ? 'Lưu ngay • Đã quét $_successCount kiện'
                                  : 'Hỗ trợ QR vận đơn & mã vạch',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: _inkMutedLight,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_isContinuous) ...[
                        FilledButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          style: FilledButton.styleFrom(
                            backgroundColor: _jadeBright,
                            foregroundColor: _scannerBg,
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Xong',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Material(
                        color: _flashOn ? _jadePrimary : _scannerPanel,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: _toggleFlash,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _flashOn ? _jadeBright : _scannerBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _flashOn
                                      ? Icons.flashlight_on_rounded
                                      : Icons.flashlight_off_rounded,
                                  size: 18,
                                  color: _flashOn ? Colors.white : _jadeBright,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _flashOn ? 'Đang bật' : 'Đèn',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Continuous Scan Live Status Banner
          if (_isContinuous && (_processing || _statusMessage != null))
            Positioned(
              top: MediaQuery.paddingOf(context).top + 72,
              left: 16,
              right: 16,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: _processing
                      ? _scannerPanel.withValues(alpha: 0.94)
                      : (_statusIsError
                            ? const Color(0xFF991B1B).withValues(alpha: 0.95)
                            : _jadePrimary.withValues(alpha: 0.95)),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _processing
                        ? _jadeBright
                        : (_statusIsError
                              ? const Color(0xFFFCA5A5)
                              : _jadeBright),
                  ),
                ),
                child: Row(
                  children: [
                    if (_processing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _jadeBright,
                        ),
                      )
                    else
                      Icon(
                        _statusIsError
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _processing
                            ? 'Đang xử lý mã kiện hàng...'
                            : _statusMessage!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Center Viewfinder & Instruction Pill
          IgnorePointer(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 70),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: _scannerPanel.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _scannerBorder),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.center_focus_strong_rounded,
                            size: 16,
                            color: _jadeBright,
                          ),
                          SizedBox(width: 7),
                          Text(
                            'Đưa mã QR hoặc mã vạch vào giữa khung',
                            style: TextStyle(
                              color: _inkMutedLight,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: 256,
                      height: 256,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _ScannerCornersPainter(
                                color: _jadeBright,
                              ),
                            ),
                          ),
                          AnimatedBuilder(
                            animation: _laserController,
                            builder: (_, _) {
                              final top = 22 + (_laserController.value * 210);
                              return Positioned(
                                left: 18,
                                right: 18,
                                top: top,
                                child: Container(
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        _jadeBright.withValues(alpha: 0.95),
                                        Colors.transparent,
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _jadeBright.withValues(
                                          alpha: 0.65,
                                        ),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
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
          ),

          // Bottom Action Dock
          Positioned(
            left: 16,
            right: 16,
            bottom: 16 + bottomInset,
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: _jadeBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.32),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () => setState(() {
                                  _showManual = !_showManual;
                                  _manualError = null;
                                }),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _jadePrimary,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  minimumSize: const Size(0, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.keyboard_alt_outlined,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Nhập bằng mã',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _switchCamera,
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: _jadeTintSoft,
                                  foregroundColor: _jadeDeep,
                                  side: const BorderSide(color: _jadeBorder),
                                  minimumSize: const Size(0, 46),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.cameraswitch_outlined,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Đổi camera',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_showManual) ...[
                          const SizedBox(height: 12),
                          const Divider(height: 1, color: _jadeBorder),
                          const SizedBox(height: 10),
                          const Text(
                            'Nhập mã kiện hàng hoặc mã vận đơn',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF4A6360),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _manualController,
                                  autofocus: true,
                                  textCapitalization:
                                      TextCapitalization.characters,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _submitManualCode(),
                                  onChanged: (_) {
                                    if (_manualError != null) {
                                      setState(() => _manualError = null);
                                    }
                                  },
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F2421),
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'VD: VEX...',
                                    isDense: true,
                                    filled: true,
                                    fillColor: const Color(0xFFF5F9F9),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 11,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _jadeBorder,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _jadeBorder,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      borderSide: const BorderSide(
                                        color: _jadePrimary,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: _submitManualCode,
                                style: FilledButton.styleFrom(
                                  backgroundColor: _jadeDeep,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                child: const Text(
                                  'Xác nhận',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_manualError != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              _manualError!,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerCornersPainter extends CustomPainter {
  const _ScannerCornersPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 28.0;
    const r = 14.0;
    final w = size.width;
    final h = size.height;

    // Top-left
    canvas.drawPath(
      Path()
        ..moveTo(0, len)
        ..lineTo(0, r)
        ..quadraticBezierTo(0, 0, r, 0)
        ..lineTo(len, 0),
      paint,
    );
    // Top-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, 0)
        ..lineTo(w - r, 0)
        ..quadraticBezierTo(w, 0, w, r)
        ..lineTo(w, len),
      paint,
    );
    // Bottom-left
    canvas.drawPath(
      Path()
        ..moveTo(0, h - len)
        ..lineTo(0, h - r)
        ..quadraticBezierTo(0, h, r, h)
        ..lineTo(len, h),
      paint,
    );
    // Bottom-right
    canvas.drawPath(
      Path()
        ..moveTo(w - len, h)
        ..lineTo(w - r, h)
        ..quadraticBezierTo(w, h, w, h - r)
        ..lineTo(w, h - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ScannerCornersPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _ManualParcelCodeDialog extends StatefulWidget {
  const _ManualParcelCodeDialog({
    required this.title,
    required this.helperText,
  });

  final String title;
  final String helperText;

  @override
  State<_ManualParcelCodeDialog> createState() =>
      _ManualParcelCodeDialogState();
}

class _ManualParcelCodeDialogState extends State<_ManualParcelCodeDialog> {
  final _controller = TextEditingController();
  String get _code => _controller.text.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_code.isEmpty) return;
    Navigator.of(context).pop(_code);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.helperText),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          autofocus: true,
          cursorColor: AppColors.primary,
          autocorrect: false,
          enableSuggestions: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            labelText: 'Mã vận đơn hoặc mã QR',
            hintText: 'Ví dụ: VEX2026...',
            prefixIcon: Icon(Icons.qr_code_2_rounded),
            filled: true,
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton.icon(
        onPressed: _code.isEmpty ? null : _submit,
        icon: const Icon(Icons.check_rounded),
        label: const Text('Xác nhận'),
      ),
    ],
  );
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({
    required this.service,
    required this.data,
    required this.saving,
    required this.onRefresh,
    required this.onDataChanged,
    required this.onQuickScanReceive,
    required this.onQuickManualReceive,
    required this.onOpenTripScanner,
  });

  final WarehouseEmployeeService service;
  final Map<String, dynamic> data;
  final bool saving;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onDataChanged;
  final Future<void> Function() onQuickScanReceive;
  final Future<void> Function() onQuickManualReceive;
  final VoidCallback onOpenTripScanner;

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  bool _inspecting = false;
  bool _removing = false;
  String? _lastCode;
  Map<String, dynamic>? _inspected;

  int? get _warehouseId => (widget.data['kho_id'] as num?)?.toInt();
  int? get _staffId => (widget.data['nhan_vien_id'] as num?)?.toInt();

  Future<void> _inspectByCode(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _inspecting = true;
      _lastCode = trimmed;
    });
    try {
      final result = await widget.service.inspectParcel(
        trimmed,
        warehouseId: _warehouseId,
      );
      if (!mounted) return;
      setState(() => _inspected = result);
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _inspecting = false);
    }
  }

  Future<void> _scanToInspect() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const _WarehouseQrScanner()),
    );
    if (code == null || !mounted) return;
    await _inspectByCode(code);
  }

  Future<void> _manualToInspect() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _ManualParcelCodeDialog(
        title: 'Kiểm tra trạng thái kiện',
        helperText: 'Nhập mã vận đơn (ví dụ: VEX...) hoặc mã QR cần kiểm tra.',
      ),
    );
    if (code == null || !mounted) return;
    await _inspectByCode(code);
  }

  Future<void> _removeFromTrip() async {
    final inspected = _inspected;
    if (inspected == null) return;
    final order = Map<String, dynamic>.from(
      (inspected['don_hang'] as Map?) ?? const {},
    );
    final trip = inspected['chuyen_xe_hien_tai'] == null
        ? null
        : Map<String, dynamic>.from(inspected['chuyen_xe_hien_tai'] as Map);
    final orderId = (order['id'] as num?)?.toInt();
    final tripId = (trip?['chuyen_xe_id'] as num?)?.toInt();
    if (orderId == null || tripId == null) return;

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RemoveFromTripDialog(
        orderCode: '${order['ma_van_don'] ?? ''}',
        tripCode: '${trip?['ma_chuyen'] ?? ''}',
        plate: '${trip?['bien_so_xe'] ?? ''}',
      ),
    );
    if (reason == null || !mounted) return;

    setState(() => _removing = true);
    try {
      await widget.service.removeParcelFromTrip(
        orderId: orderId,
        tripId: tripId,
        warehouseId: _warehouseId,
        staffId: _staffId,
        reason: reason,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Đã gỡ kiện ${order['ma_van_don']} khỏi chuyến ${trip?['ma_chuyen'] ?? ''}',
          ),
        ),
      );
      final lookupCode = _lastCode ?? '${order['ma_van_don'] ?? ''}';
      if (lookupCode.isNotEmpty) {
        await _inspectByCode(lookupCode);
      }
      await widget.onDataChanged();
    } on WarehouseEmployeeException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.message),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _removing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = widget.data;
    final staffName = '${data['ho_ten'] ?? 'Nhân viên kho'}'.trim();
    final warehouseName = '${data['ten_kho'] ?? 'Kho làm việc'}'.trim();
    final warehouseCode = '${data['ma_kho'] ?? ''}'.trim();
    final warehouseLevel = data['cap_kho'];
    final busy = widget.saving || _inspecting || _removing;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth >= 900 ? 32.0 : 16.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              18,
              horizontalPadding,
              32,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hero Warehouse Card
                      Container(
                        decoration: BoxDecoration(
                          gradient: AppColors.primaryGradient,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryShadow,
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Stack(
                            children: [
                              Positioned(
                                right: -36,
                                top: -36,
                                child: Container(
                                  width: 148,
                                  height: 148,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.12),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(22),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 56,
                                          height: 56,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: 0.22,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.warehouse_rounded,
                                            color: Colors.white,
                                            size: 30,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                staffName.isEmpty
                                                    ? 'Nhân viên kho'
                                                    : staffName,
                                                style: theme
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                warehouseName,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.92),
                                                  fontSize: 14.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        if (warehouseCode.isNotEmpty)
                                          _AccountHeroChip(
                                            icon: Icons.qr_code_2_rounded,
                                            label: warehouseCode,
                                          ),
                                        if (warehouseLevel != null)
                                          _AccountHeroChip(
                                            icon: Icons.layers_outlined,
                                            label: 'Kho cấp $warehouseLevel',
                                          ),
                                        const _AccountHeroChip(
                                          icon: Icons.swap_horiz_rounded,
                                          label: 'Xuất / Nhập kho',
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Kiểm tra trạng thái kiện & gỡ kiện rớt lại khỏi xe
                      Text(
                        'Kiểm tra trạng thái kiện',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: AppColors.primary10,
                                    borderRadius: BorderRadius.circular(13),
                                  ),
                                  child: const Icon(
                                    Icons.fact_check_outlined,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Tra cứu kiện & gỡ khỏi chuyến xe',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14.5,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Xem kiện đang ở kho hay gắn trên chuyến nào; gỡ lại về kho nếu kiện rớt lại.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: colors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: FilledButton.icon(
                                      onPressed: busy ? null : _scanToInspect,
                                      icon: _inspecting
                                          ? const SizedBox.square(
                                              dimension: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.qr_code_scanner_rounded,
                                              size: 19,
                                            ),
                                      label: const Text(
                                        'Quét kiểm tra',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: OutlinedButton.icon(
                                      onPressed: busy ? null : _manualToInspect,
                                      icon: const Icon(
                                        Icons.keyboard_alt_outlined,
                                        size: 19,
                                      ),
                                      label: const Text(
                                        'Nhập bằng mã',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_inspected != null) ...[
                              const SizedBox(height: 14),
                              _ParcelInspectResultCard(
                                result: _inspected!,
                                removing: _removing,
                                onRemoveFromTrip: _removeFromTrip,
                                onClose: () =>
                                    setState(() => _inspected = null),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),

                      // Thao tác xuất / nhập kho
                      Text(
                        'Thao tác xuất / nhập kho',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _WarehouseQuickActionCard(
                        icon: Icons.qr_code_scanner_rounded,
                        iconColor: Colors.white,
                        iconBackground: AppColors.primary,
                        title: 'Quét mã nhập kho',
                        subtitle:
                            'Quét QR hoặc Code 128 để nhận kiện hàng vào kho',
                        highlighted: true,
                        busy: widget.saving,
                        onTap: busy ? null : widget.onQuickScanReceive,
                      ),
                      const SizedBox(height: 10),
                      _WarehouseQuickActionCard(
                        icon: Icons.keyboard_alt_outlined,
                        iconColor: AppColors.info,
                        iconBackground: AppColors.info.withValues(alpha: 0.12),
                        title: 'Nhập kiện bằng mã',
                        subtitle: 'Nhập trực tiếp mã vận đơn hoặc mã QR kiện',
                        busy: widget.saving,
                        onTap: busy ? null : widget.onQuickManualReceive,
                      ),
                      const SizedBox(height: 10),
                      _WarehouseQuickActionCard(
                        icon: Icons.local_shipping_rounded,
                        iconColor: AppColors.warning,
                        iconBackground: AppColors.warning.withValues(
                          alpha: 0.14,
                        ),
                        title: 'Xuất / Dỡ theo chuyến xe',
                        subtitle:
                            'Kiểm tra biển số xe, xếp kiện lên xe, dỡ hàng & niêm phong',
                        onTap: busy ? null : widget.onOpenTripScanner,
                      ),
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

class _ParcelInspectResultCard extends StatelessWidget {
  const _ParcelInspectResultCard({
    required this.result,
    required this.removing,
    required this.onRemoveFromTrip,
    required this.onClose,
  });

  final Map<String, dynamic> result;
  final bool removing;
  final VoidCallback onRemoveFromTrip;
  final VoidCallback onClose;

  String _orderStatusLabel(String status) => switch (status) {
    'CHO_LAY_HANG' => 'Chờ lấy hàng',
    'DA_LAY_HANG' => 'Đã lấy hàng • Đang về kho',
    'DEN_KHO_TRUNG_CHUYEN' => 'Tại kho trung chuyển',
    'DANG_VAN_CHUYEN' => 'Đang vận chuyển',
    'DEN_KHO_DICH' => 'Tại kho đích',
    'DANG_GIAO_HANG' => 'Đang giao hàng',
    'DA_GIAO' => 'Đã giao thành công',
    'HOAN_HANG' => 'Hoàn hàng',
    'DA_HUY' => 'Đã hủy',
    _ => status,
  };

  Color _orderStatusColor(String status) => switch (status) {
    'DA_GIAO' => AppColors.success,
    'DEN_KHO_TRUNG_CHUYEN' || 'DEN_KHO_DICH' => AppColors.primary,
    'DANG_VAN_CHUYEN' || 'DANG_GIAO_HANG' => AppColors.info,
    'DA_HUY' || 'HOAN_HANG' => AppColors.error,
    _ => AppColors.warning,
  };

  String _tripStatusLabel(String status) => switch (status) {
    'CHO_KHOI_HANH' => 'Chờ khởi hành',
    'DANG_XEP_HANG' => 'Đang xếp hàng',
    'DANG_DI' => 'Xe đang di chuyển',
    'DA_DEN' => 'Xe đã đến kho',
    'DA_HOAN_THANH' => 'Đã hoàn thành',
    _ => status,
  };

  String _parcelOnTripLabel(String status, bool unloaded) {
    if (unloaded || status == 'DA_DO_HANG') return 'Đã quét dỡ nhập kho';
    return switch (status) {
      'DA_XEP_HANG' => 'Đã quét xếp lên xe',
      'DANG_VAN_CHUYEN' => 'Đang gắn trên xe đang chạy',
      _ => status,
    };
  }

  String _formatTime(dynamic raw) {
    final parsed = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    if (parsed == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(parsed.day)}/${two(parsed.month)} ${two(parsed.hour)}:${two(parsed.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final order = Map<String, dynamic>.from(
      (result['don_hang'] as Map?) ?? const {},
    );
    final trip = result['chuyen_xe_hien_tai'] == null
        ? null
        : Map<String, dynamic>.from(result['chuyen_xe_hien_tai'] as Map);
    final canRemove = result['co_the_go_khoi_xe'] == true;
    final cannotRemoveReason = result['ly_do_khong_the_go']?.toString();
    final logs = List<Map<String, dynamic>>.from(
      ((result['nhat_ky_gan_day'] as List?) ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );

    final orderCode = '${order['ma_van_don'] ?? ''}';
    final status = '${order['trang_thai'] ?? ''}';
    final statusColor = _orderStatusColor(status);
    final weight = order['can_nang'] ?? 0;
    final atThisWarehouse = order['o_tai_kho_nay'] == true;
    final currentWarehouse =
        '${order['ten_kho_hien_tai'] ?? 'Chưa xác định kho'}';
    final routeText =
        '${order['ten_kho_gui'] ?? '—'} → ${order['ten_kho_dich'] ?? '—'}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: trip != null
              ? AppColors.warning.withValues(alpha: 0.6)
              : AppColors.primary.withValues(alpha: 0.4),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      orderCode,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _orderStatusLabel(status),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$weight kg',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Đóng kết quả',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.warehouse_outlined,
                      size: 17,
                      color: atThisWarehouse
                          ? AppColors.success
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kho hiện tại: $currentWarehouse',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (atThisWarehouse)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Tại kho này',
                          style: TextStyle(
                            color: AppColors.success,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      Icons.alt_route_rounded,
                      size: 17,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tuyến kho: $routeText',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (trip == null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.25),
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: AppColors.success,
                    size: 19,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Kiện chưa gắn trên chuyến xe nào, có thể xếp lên chuyến mới.',
                      style: TextStyle(
                        color: AppColors.success,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.local_shipping_rounded,
                        color: AppColors.warning,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Đang gắn chuyến ${trip['ma_chuyen'] ?? ''}'
                          '${trip['bien_so_xe'] == null ? '' : ' • ${trip['bien_so_xe']}'}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Chặng: ${trip['ten_kho_di'] ?? '—'} → ${trip['ten_kho_den'] ?? '—'}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        'Chuyến: ${_tripStatusLabel('${trip['trang_thai_chuyen'] ?? ''}')}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '• ${_parcelOnTripLabel('${trip['trang_thai_kien_tren_chuyen'] ?? ''}', trip['da_quet_nhap_kho'] == true)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (trip['da_niem_phong'] == true)
                        const Text(
                          '• Xe đã niêm phong',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.error,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  if (canRemove) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 44,
                      child: FilledButton.icon(
                        onPressed: removing ? null : onRemoveFromTrip,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.error,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: removing
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.remove_circle_outline_rounded,
                                size: 19,
                              ),
                        label: Text(
                          removing
                              ? 'Đang gỡ kiện...'
                              : 'Gỡ kiện khỏi chuyến xe',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ] else if (cannotRemoveReason != null &&
                      cannotRemoveReason.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      cannotRemoveReason,
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (logs.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Lịch sử thao tác gần nhất',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            ...logs.take(3).map(
              (log) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 5),
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${log['hanh_dong'] ?? ''}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if ('${log['ghi_chu'] ?? ''}'.trim().isNotEmpty)
                            Text(
                              '${log['ghi_chu']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTime(log['thoi_gian']),
                      style: TextStyle(
                        fontSize: 11,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RemoveFromTripDialog extends StatefulWidget {
  const _RemoveFromTripDialog({
    required this.orderCode,
    required this.tripCode,
    required this.plate,
  });

  final String orderCode;
  final String tripCode;
  final String plate;

  @override
  State<_RemoveFromTripDialog> createState() => _RemoveFromTripDialogState();
}

class _RemoveFromTripDialogState extends State<_RemoveFromTripDialog> {
  static const _quickReasons = [
    'Kiện rớt lại tại kho',
    'Quét nhầm lên xe',
    'Giữ lại để phân chuyến khác',
  ];

  final _controller = TextEditingController(text: _quickReasons.first);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Gỡ kiện khỏi chuyến xe'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Kiện ${widget.orderCode} sẽ được gỡ khỏi chuyến ${widget.tripCode}'
          '${widget.plate.isEmpty ? '' : ' (${widget.plate})'} và đưa về lại trạng thái đang nằm tại kho.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _quickReasons
              .map(
                (reason) => ActionChip(
                  label: Text(reason, style: const TextStyle(fontSize: 12)),
                  onPressed: () => setState(() => _controller.text = reason),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          decoration: const InputDecoration(
            labelText: 'Lý do gỡ kiện',
            hintText: 'Nhập lý do ghi vào nhật ký...',
            filled: true,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton.icon(
        onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.error,
          foregroundColor: Colors.white,
        ),
        icon: const Icon(Icons.remove_circle_outline_rounded, size: 18),
        label: const Text('Xác nhận gỡ'),
      ),
    ],
  );
}

class _WarehouseQuickActionCard extends StatelessWidget {
  const _WarehouseQuickActionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
    this.busy = false,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool highlighted;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: highlighted ? AppColors.primary10 : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: highlighted
                  ? AppColors.primary.withValues(alpha: 0.45)
                  : colors.outlineVariant,
              width: highlighted ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: iconBackground,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: busy
                    ? Padding(
                        padding: const EdgeInsets.all(12),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: iconColor,
                        ),
                      )
                    : Icon(icon, color: iconColor, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: highlighted
                            ? AppColors.primary
                            : colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.chevron_right_rounded,
                color: highlighted
                    ? AppColors.primary
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}



class _ActivityHistoryTab extends StatefulWidget {
  const _ActivityHistoryTab({
    required this.activities,
    required this.onRefresh,
  });

  final List<Map<String, dynamic>> activities;
  final Future<void> Function() onRefresh;

  @override
  State<_ActivityHistoryTab> createState() => _ActivityHistoryTabState();
}

class _ActivityHistoryTabState extends State<_ActivityHistoryTab> {
  final _searchController = TextEditingController();
  String _selectedType = 'ALL';
  String _datePreset = 'ALL';
  DateTime? _customDate;
  DateTimeRange? _customRange;
  String _query = '';

  static const _filters = [
    ('ALL', 'Tất cả'),
    ('NHAP_KHO', 'Nhập kho'),
    ('XEP_LEN_XE', 'Xếp lên xe'),
    ('DO_XE', 'Dỡ xe'),
    ('NIEM_PHONG_GROUP', 'Niêm phong'),
    ('GO_KIEN', 'Gỡ kiện'),
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatShortDate(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year}';
  }

  String _formatDayMonth(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}';
  }

  bool _matchesDate(Map<String, dynamic> item) {
    if (_datePreset == 'ALL' && _customDate == null && _customRange == null) {
      return true;
    }
    final dt = DateTime.tryParse('${item['thoi_gian'] ?? ''}')?.toLocal();
    if (dt == null) return false;
    final day = DateTime(dt.year, dt.month, dt.day);

    if (_customDate != null) {
      final target = DateTime(
        _customDate!.year,
        _customDate!.month,
        _customDate!.day,
      );
      return day == target;
    }
    if (_customRange != null) {
      final start = DateTime(
        _customRange!.start.year,
        _customRange!.start.month,
        _customRange!.start.day,
      );
      final end = DateTime(
        _customRange!.end.year,
        _customRange!.end.month,
        _customRange!.end.day,
      );
      return !day.isBefore(start) && !day.isAfter(end);
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return switch (_datePreset) {
      'LAST_7' =>
        !day.isBefore(today.subtract(const Duration(days: 6))) &&
            !day.isAfter(today),
      _ => true,
    };
  }

  bool _matchesFilter(Map<String, dynamic> item, String filter) {
    final type = '${item['loai'] ?? ''}';
    if (filter == 'ALL') return true;
    if (filter == 'NIEM_PHONG_GROUP') {
      return type == 'NIEM_PHONG' || type == 'MO_NIEM_PHONG';
    }
    return type == filter;
  }

  List<Map<String, dynamic>> get _dateFiltered =>
      widget.activities.where(_matchesDate).toList();

  List<Map<String, dynamic>> get _filtered {
    final needle = _query.trim().toLowerCase();
    return _dateFiltered.where((item) {
      if (!_matchesFilter(item, _selectedType)) return false;
      if (needle.isEmpty) return true;
      final haystack = [
        item['tieu_de'],
        item['ghi_chu'],
        item['ma_van_don'],
        item['ma_chuyen'],
        item['bien_so_xe'],
        item['ma_niem_phong'],
        item['ten_kho'],
      ].join(' ').toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  int _countForFilter(String filter) =>
      _dateFiltered.where((item) => _matchesFilter(item, filter)).length;

  bool get _hasDateFilter =>
      _datePreset != 'ALL' || _customDate != null || _customRange != null;

  bool get _hasActiveFilters =>
      _selectedType != 'ALL' || _hasDateFilter || _query.trim().isNotEmpty;

  void _clearDateFilter() {
    setState(() {
      _datePreset = 'ALL';
      _customDate = null;
      _customRange = null;
    });
  }

  void _clearAllFilters() {
    _searchController.clear();
    setState(() {
      _selectedType = 'ALL';
      _datePreset = 'ALL';
      _customDate = null;
      _customRange = null;
      _query = '';
    });
  }

  Future<void> _pickSingleDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customDate ?? now,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Chọn ngày cần xem lịch sử',
      cancelText: 'Hủy',
      confirmText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _datePreset = 'CUSTOM_DATE';
      _customDate = picked;
      _customRange = null;
    });
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange:
          _customRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 6)),
            end: now,
          ),
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Chọn khoảng ngày',
      cancelText: 'Hủy',
      saveText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _datePreset = 'CUSTOM_RANGE';
      _customDate = null;
      _customRange = picked;
    });
  }

  String _dayHeader(DateTime? dt) {
    if (dt == null) return 'Khác';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    final dateStr = _formatShortDate(dt);
    if (diff == 0) return 'Hôm nay • $dateStr';
    if (diff == 1) return 'Hôm qua • $dateStr';
    return dateStr;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeTint = Color(0xFFE0F7F4);
    const jadeBorder = Color(0xFFCBEAE5);
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final tintBg = isDark ? jadePrimary.withValues(alpha: 0.22) : jadeTint;
    final accentText = isDark ? jadeBright : jadeDeep;
    final items = _filtered;

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final item in items) {
      final dt = DateTime.tryParse('${item['thoi_gian'] ?? ''}')?.toLocal();
      final key = _dayHeader(dt);
      grouped.putIfAbsent(key, () => []).add(item);
    }

    return RefreshIndicator(
      color: jadePrimary,
      onRefresh: widget.onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth >= 900 ? 32.0 : 16.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              14,
              horizontalPadding,
              28,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Thanh tìm kiếm nhanh
                      TextField(
                        controller: _searchController,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          hintText:
                              'Tìm mã vận đơn, biển số xe, mã chuyến...',
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: accentText,
                          ),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close_rounded),
                                ),
                          filled: true,
                          fillColor: cardBg,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: jadePrimary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Bộ lọc theo ngày: 7 ngày • Khoảng ngày • Chọn ngày
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _DateSegmentButton(
                                icon: Icons.history_rounded,
                                label: '7 ngày',
                                selected:
                                    _datePreset == 'LAST_7' &&
                                    _customDate == null &&
                                    _customRange == null,
                                onTap: () => setState(() {
                                  if (_datePreset == 'LAST_7' &&
                                      _customDate == null &&
                                      _customRange == null) {
                                    _datePreset = 'ALL';
                                  } else {
                                    _datePreset = 'LAST_7';
                                    _customDate = null;
                                    _customRange = null;
                                  }
                                }),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _DateSegmentButton(
                                icon: Icons.date_range_rounded,
                                label: _customRange == null
                                    ? 'Khoảng ngày'
                                    : '${_formatDayMonth(_customRange!.start)}-${_formatDayMonth(_customRange!.end)}',
                                selected: _customRange != null,
                                onTap: _pickDateRange,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: _DateSegmentButton(
                                icon: Icons.calendar_today_rounded,
                                label: _customDate == null
                                    ? 'Chọn ngày'
                                    : _formatShortDate(_customDate!),
                                selected: _customDate != null,
                                onTap: _pickSingleDate,
                              ),
                            ),
                            if (_hasDateFilter) ...[
                              const SizedBox(width: 4),
                              Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  onTap: _clearDateFilter,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 16,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Bộ lọc loại tác vụ
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _filters.map((entry) {
                            final code = entry.$1;
                            final label = entry.$2;
                            final count = _countForFilter(code);
                            final selected = _selectedType == code;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Material(
                                color: selected ? tintBg : cardBg,
                                borderRadius: BorderRadius.circular(12),
                                child: InkWell(
                                  onTap: () =>
                                      setState(() => _selectedType = code),
                                  borderRadius: BorderRadius.circular(12),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 7,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: selected ? jadePrimary : border,
                                      ),
                                    ),
                                    child: Text(
                                      '$label ($count)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: selected
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: selected
                                            ? accentText
                                            : colors.onSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (items.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 40,
                          ),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 60,
                                height: 60,
                                decoration: BoxDecoration(
                                  color: tintBg,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.history_toggle_off_rounded,
                                  size: 30,
                                  color: accentText,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                widget.activities.isEmpty
                                    ? 'Chưa có lịch sử thao tác'
                                    : 'Không tìm thấy thao tác phù hợp',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                widget.activities.isEmpty
                                    ? 'Các lần quét nhập kho, xếp lên xe, dỡ xe, gỡ kiện và niêm phong của bạn sẽ được ghi nhận tại đây.'
                                    : 'Thử đổi ngày lọc, loại tác vụ hoặc từ khóa tìm kiếm.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                              if (_hasActiveFilters) ...[
                                const SizedBox(height: 14),
                                OutlinedButton.icon(
                                  onPressed: _clearAllFilters,
                                  icon: const Icon(
                                    Icons.filter_alt_off_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Xóa bộ lọc'),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        ...grouped.entries.map(
                          (group) => Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        group.key,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: tintBg,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                        border: Border.all(color: border),
                                      ),
                                      child: Text(
                                        '${group.value.length} tác vụ',
                                        style: TextStyle(
                                          color: accentText,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ...group.value.map(
                                  (activity) =>
                                      _ActivityHistoryCard(activity: activity),
                                ),
                              ],
                            ),
                          ),
                        ),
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

class _ActivityHistoryCard extends StatelessWidget {
  const _ActivityHistoryCard({required this.activity});

  final Map<String, dynamic> activity;

  (IconData, Color, String) _styleForType(String type) => switch (type) {
    'XEP_LEN_XE' => (Icons.upload_rounded, AppColors.info, 'Xếp lên xe'),
    'DO_XE' => (Icons.download_rounded, AppColors.secondary, 'Dỡ xe nhập kho'),
    'GO_KIEN' => (
      Icons.remove_circle_outline_rounded,
      AppColors.error,
      'Gỡ khỏi xe',
    ),
    'NIEM_PHONG' => (Icons.lock_rounded, AppColors.success, 'Niêm phong'),
    'MO_NIEM_PHONG' => (
      Icons.lock_open_rounded,
      AppColors.warning,
      'Mở niêm phong',
    ),
    _ => (Icons.move_to_inbox_rounded, AppColors.primary, 'Nhập kho'),
  };

  String _formatClock(dynamic raw) {
    final dt = DateTime.tryParse('${raw ?? ''}')?.toLocal();
    if (dt == null) return '--:--';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    const jadeBorder = Color(0xFFCBEAE5);
    const surfaceSubtle = Color(0xFFF5F9F9);
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF172926) : surfaceSubtle;

    final type = '${activity['loai'] ?? 'NHAP_KHO'}';
    final (icon, accent, badgeText) = _styleForType(type);
    final title = '${activity['tieu_de'] ?? badgeText}'.trim();
    final note = '${activity['ghi_chu'] ?? ''}'.trim();
    final orderCode = '${activity['ma_van_don'] ?? ''}'.trim();
    final weight = activity['can_nang'];
    final tripCode = '${activity['ma_chuyen'] ?? ''}'.trim();
    final plate = '${activity['bien_so_xe'] ?? ''}'.trim();
    final sealCode = '${activity['ma_niem_phong'] ?? ''}'.trim();
    final clock = _formatClock(activity['thoi_gian']);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.2 : 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: accent, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      height: 1.3,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: subtleBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      clock,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (orderCode.isNotEmpty ||
              plate.isNotEmpty ||
              tripCode.isNotEmpty ||
              sealCode.isNotEmpty) ...[
            const SizedBox(height: 11),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (orderCode.isNotEmpty)
                  _HistoryTag(
                    icon: Icons.inventory_2_outlined,
                    label: weight == null
                        ? orderCode
                        : '$orderCode • $weight kg',
                    color: const Color(0xFF00796B),
                  ),
                if (plate.isNotEmpty)
                  _HistoryTag(
                    icon: Icons.directions_car_outlined,
                    label: plate,
                    color: const Color(0xFF1E40AF),
                  ),
                if (tripCode.isNotEmpty)
                  _HistoryTag(
                    icon: Icons.local_shipping_outlined,
                    label: tripCode,
                    color: const Color(0xFF92400E),
                  ),
                if (sealCode.isNotEmpty)
                  _HistoryTag(
                    icon: Icons.lock_open_rounded,
                    label: 'Seal: $sealCode',
                    color: const Color(0xFF166534),
                  ),
              ],
            ),
          ],
          if (note.isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              note,
              style: TextStyle(
                fontSize: 12.5,
                color: colors.onSurfaceVariant,
                height: 1.38,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _HistoryTag extends StatelessWidget {
  const _HistoryTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? Color.lerp(color, Colors.white, 0.45)! : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.24 : 0.12),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4.5),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _DateSegmentButton extends StatelessWidget {
  const _DateSegmentButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    return Material(
      color: selected ? jadePrimary : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected
                    ? Colors.white
                    : (isDark ? jadeBright : jadeDeep),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? Colors.white : colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Account extends StatelessWidget {
  const _Account({
    required this.data,
    required this.onRefresh,
    required this.onLogout,
  });

  final Map<String, dynamic> data;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLogout;

  String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'NV';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Future<void> _copyText(
    BuildContext context,
    String label,
    String value,
  ) async {
    if (value.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value.trim()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Đăng xuất tài khoản'),
        content: const Text(
          'Bạn có chắc muốn đăng xuất khỏi tài khoản nhân viên kho?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await onLogout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeTint = Color(0xFFE0F7F4);
    const jadeBorder = Color(0xFFCBEAE5);
    const surfaceSubtle = Color(0xFFF5F9F9);
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final subtleBg = isDark ? const Color(0xFF172926) : surfaceSubtle;
    final tintBg = isDark ? jadePrimary.withValues(alpha: 0.22) : jadeTint;
    final accentText = isDark ? jadeBright : jadeDeep;

    final fullName = '${data['ho_ten'] ?? 'Nhân viên kho'}'.trim();
    final staffId = data['nhan_vien_id'];
    final warehouseName = '${data['ten_kho'] ?? 'Chưa cập nhật kho'}'.trim();
    final warehouseCode = '${data['ma_kho'] ?? ''}'.trim();
    final warehouseLevel = data['cap_kho'];
    final address = '${data['dia_chi'] ?? 'Chưa cập nhật địa chỉ'}'.trim();
    final phone = '${data['so_dien_thoai'] ?? ''}'.trim();
    final email = '${data['email'] ?? ''}'.trim();

    Widget copyBoxButton({
      required String tooltip,
      required VoidCallback onTap,
    }) {
      return Tooltip(
        message: tooltip,
        child: Material(
          color: subtleBg,
          borderRadius: BorderRadius.circular(11),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: border),
              ),
              child: Icon(
                Icons.content_copy_rounded,
                size: 17,
                color: accentText,
              ),
            ),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: jadePrimary,
      onRefresh: onRefresh,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth >= 900 ? 32.0 : 16.0;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              16,
              horizontalPadding,
              32,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Hero Profile Card
                      Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [jadePrimary, jadeDeep],
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: jadePrimary.withValues(alpha: 0.24),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: Stack(
                            children: [
                              Positioned(
                                right: -32,
                                top: -32,
                                child: Container(
                                  width: 144,
                                  height: 144,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withValues(alpha: 0.1),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: -24,
                                bottom: -40,
                                child: Container(
                                  width: 112,
                                  height: 112,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: jadeBright.withValues(alpha: 0.15),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        Container(
                                          width: 64,
                                          height: 64,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: jadeDeep.withValues(
                                              alpha: 0.85,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.8,
                                              ),
                                              width: 2,
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            _initials(fullName),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 21,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          right: 1,
                                          bottom: 1,
                                          child: Container(
                                            width: 15,
                                            height: 15,
                                            decoration: BoxDecoration(
                                              color: jadeBright,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: jadeDeep,
                                                width: 2.5,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            fullName.isEmpty
                                                ? 'Nhân viên kho'
                                                : fullName,
                                            style: theme.textTheme.titleLarge
                                                ?.copyWith(
                                                  color: Colors.white,
                                                  fontSize: 19,
                                                  fontWeight: FontWeight.w800,
                                                  height: 1.25,
                                                ),
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              const _AccountHeroChip(
                                                icon: Icons.work_outline_rounded,
                                                label: 'Nhân viên kho',
                                              ),
                                              if (staffId != null)
                                                _AccountHeroChip(
                                                  icon: Icons.tag_rounded,
                                                  label: 'NV-$staffId',
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Kho phụ trách
                      _AccountSectionTitle(
                        title: 'Kho phụ trách',
                        trailing: warehouseCode.isEmpty
                            ? null
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: tintBg,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(color: border),
                                ),
                                child: Text(
                                  warehouseLevel == null
                                      ? warehouseCode
                                      : '$warehouseCode • Cấp $warehouseLevel',
                                  style: TextStyle(
                                    color: accentText,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.16 : 0.04,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _AccountInfoTile(
                              icon: Icons.warehouse_rounded,
                              iconColor: accentText,
                              iconBackground: tintBg,
                              label: 'Tên kho',
                              value: warehouseName,
                            ),
                            Divider(
                              height: 1,
                              indent: 68,
                              color: border.withValues(alpha: 0.7),
                            ),
                            _AccountInfoTile(
                              icon: Icons.location_on_rounded,
                              iconColor: isDark
                                  ? const Color(0xFF93C5FD)
                                  : const Color(0xFF1E40AF),
                              iconBackground: isDark
                                  ? const Color(0xFF1E3A8A).withValues(
                                      alpha: 0.35,
                                    )
                                  : const Color(0xFFDBEAFE),
                              label: 'Địa chỉ kho',
                              value: address,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Thông tin cá nhân
                      const _AccountSectionTitle(title: 'Thông tin liên hệ'),
                      const SizedBox(height: 10),
                      Container(
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: border),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: isDark ? 0.16 : 0.04,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            _AccountInfoTile(
                              icon: Icons.phone_outlined,
                              iconColor: isDark
                                  ? const Color(0xFF86EFAC)
                                  : const Color(0xFF166534),
                              iconBackground: isDark
                                  ? const Color(0xFF14532D).withValues(
                                      alpha: 0.4,
                                    )
                                  : const Color(0xFFDCFCE7),
                              label: 'Số điện thoại',
                              value: phone.isEmpty ? 'Chưa cập nhật' : phone,
                              trailing: phone.isEmpty
                                  ? null
                                  : copyBoxButton(
                                      tooltip: 'Sao chép số điện thoại',
                                      onTap: () => _copyText(
                                        context,
                                        'số điện thoại',
                                        phone,
                                      ),
                                    ),
                            ),
                            Divider(
                              height: 1,
                              indent: 68,
                              color: border.withValues(alpha: 0.7),
                            ),
                            _AccountInfoTile(
                              icon: Icons.email_outlined,
                              iconColor: isDark
                                  ? const Color(0xFF93C5FD)
                                  : const Color(0xFF1E40AF),
                              iconBackground: isDark
                                  ? const Color(0xFF1E3A8A).withValues(
                                      alpha: 0.35,
                                    )
                                  : const Color(0xFFDBEAFE),
                              label: 'Email công việc',
                              value: email.isEmpty ? 'Chưa cập nhật' : email,
                              trailing: email.isEmpty
                                  ? null
                                  : copyBoxButton(
                                      tooltip: 'Sao chép email',
                                      onTap: () =>
                                          _copyText(context, 'email', email),
                                    ),
                            ),
                            Divider(
                              height: 1,
                              indent: 68,
                              color: border.withValues(alpha: 0.7),
                            ),
                            _AccountInfoTile(
                              icon: Icons.verified_user_outlined,
                              iconColor: accentText,
                              iconBackground: tintBg,
                              label: 'Trạng thái tài khoản',
                              value: 'Đang hoạt động',
                              trailing: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF14532D).withValues(
                                          alpha: 0.45,
                                        )
                                      : const Color(0xFFDCFCE7),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF166534)
                                        : const Color(0xFFBBF7D0),
                                  ),
                                ),
                                child: Text(
                                  'Đã duyệt',
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF86EFAC)
                                        : const Color(0xFF166534),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const AccountSettingsCard(),
                      const SizedBox(height: 22),

                      // Đăng xuất
                      SizedBox(
                        height: 52,
                        child: OutlinedButton.icon(
                          onPressed: () => _confirmLogout(context),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFB91C1C),
                            backgroundColor: isDark
                                ? const Color(0xFF7F1D1D).withValues(
                                    alpha: 0.25,
                                  )
                                : const Color(0xFFFEE2E2).withValues(
                                    alpha: 0.72,
                                  ),
                            side: BorderSide(
                              color: isDark
                                  ? const Color(0xFF991B1B)
                                  : const Color(0xFFFECACA),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.logout_rounded, size: 19),
                          label: const Text(
                            'Đăng xuất',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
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

class _AccountHeroChip extends StatelessWidget {
  const _AccountHeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: const Color(0xFF005B4F).withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: Colors.white),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _AccountSectionTitle extends StatelessWidget {
  const _AccountSectionTitle({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      ?trailing,
    ],
  );
}

class _AccountInfoTile extends StatelessWidget {
  const _AccountInfoTile({
    required this.icon,
    required this.iconColor,
    required this.iconBackground,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBackground;
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.retry});
  final String message;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 48),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: retry,
            icon: const Icon(Icons.refresh),
            label: const Text('Thử lại'),
          ),
        ],
      ),
    ),
  );
}

class _SealCodeDialog extends StatefulWidget {
  const _SealCodeDialog({
    required this.title,
    required this.tripLabel,
    required this.helperText,
    required this.label,
    required this.hint,
    required this.confirmLabel,
    required this.icon,
  });

  final String title;
  final String tripLabel;
  final String helperText;
  final String label;
  final String hint;
  final String confirmLabel;
  final IconData icon;

  @override
  State<_SealCodeDialog> createState() => _SealCodeDialogState();
}

class _SealCodeDialogState extends State<_SealCodeDialog> {
  final _controller = TextEditingController();
  String get _code => _controller.text.trim();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_code.isEmpty) return;
    Navigator.of(context).pop(_code);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.tripLabel,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(widget.helperText),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          autofocus: true,
          cursorColor: AppColors.primary,
          keyboardType: TextInputType.text,
          autocorrect: false,
          enableSuggestions: true,
          textCapitalization: TextCapitalization.characters,
          textInputAction: TextInputAction.done,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            prefixIcon: Icon(widget.icon),
            filled: true,
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Hủy'),
      ),
      FilledButton.icon(
        onPressed: _code.isEmpty ? null : _submit,
        icon: Icon(widget.icon),
        label: Text(widget.confirmLabel),
      ),
    ],
  );
}

class _WarehouseFloatingTabBar extends StatelessWidget {
  const _WarehouseFloatingTabBar({
    required this.currentIndex,
    required this.onSelectTab,
    required this.onQuickScan,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback? onQuickScan;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    const jadePrimary = Color(0xFF00796B);
    const jadeDeep = Color(0xFF005B4F);
    const jadeBright = Color(0xFF00BFA5);
    const jadeBorder = Color(0xFFCBEAE5);
    const surfaceSubtle = Color(0xFFF5F9F9);
    final pageBg = isDark ? const Color(0xFF0A1413) : surfaceSubtle;
    final cardBg = isDark ? const Color(0xFF111F1D) : Colors.white;
    final border = isDark ? const Color(0xFF1F3834) : jadeBorder;
    final activeColor = isDark ? jadeBright : jadeDeep;

    Widget navItem({
      required int index,
      required IconData icon,
      required IconData activeIcon,
      required String label,
    }) {
      final selected = currentIndex == index;
      return Expanded(
        child: InkWell(
          onTap: () => onSelectTab(index),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? activeIcon : icon,
                  size: 21,
                  color: selected ? activeColor : colors.onSurfaceVariant,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    color: selected ? activeColor : colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      color: pageBg,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.topCenter,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: border),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: isDark ? 0.34 : 0.08,
                          ),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        navItem(
                          index: 0,
                          icon: Icons.grid_view_outlined,
                          activeIcon: Icons.grid_view_rounded,
                          label: 'Tổng quan',
                        ),
                        navItem(
                          index: 1,
                          icon: Icons.history_outlined,
                          activeIcon: Icons.history_rounded,
                          label: 'Lịch sử',
                        ),
                        const SizedBox(width: 64),
                        navItem(
                          index: 2,
                          icon: Icons.local_shipping_outlined,
                          activeIcon: Icons.local_shipping_rounded,
                          label: 'Chuyến xe',
                        ),
                        navItem(
                          index: 3,
                          icon: Icons.person_outline_rounded,
                          activeIcon: Icons.person_rounded,
                          label: 'Tài khoản',
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -14,
                    child: Tooltip(
                      message: 'Quét mã nhập kho nhanh',
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: onQuickScan,
                          borderRadius: BorderRadius.circular(18),
                          child: Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [jadePrimary, jadeDeep],
                              ),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: pageBg, width: 4),
                              boxShadow: [
                                BoxShadow(
                                  color: jadePrimary.withValues(alpha: 0.32),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.qr_code_scanner_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
