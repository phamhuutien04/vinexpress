import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';

class AdminNavItemData {
  const AdminNavItemData({
    required this.index,
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final int index;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class AdminNavGroupData {
  const AdminNavGroupData({required this.title, required this.items});

  final String title;
  final List<AdminNavItemData> items;
}

/// Sidebar quản trị tối giản theo nhóm (phong cách SaaS hiện đại, hỗ trợ Sáng & Tối).
class AdminCleanSidebar extends StatelessWidget {
  const AdminCleanSidebar({
    super.key,
    required this.selectedIndex,
    required this.expanded,
    required this.badges,
    required this.adminName,
    required this.onDestinationSelected,
    required this.onLogout,
  });

  final int selectedIndex;
  final bool expanded;
  final Map<int, int> badges;
  final String adminName;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onLogout;

  static const List<AdminNavGroupData> groups = [
    AdminNavGroupData(
      title: 'Cài đặt',
      items: [
        AdminNavItemData(
          index: 8,
          label: 'Cài đặt bảo mật',
          icon: Icons.shield_outlined,
          selectedIcon: Icons.shield_rounded,
        ),
      ],
    ),
    AdminNavGroupData(
      title: 'Vận hành',
      items: [
        AdminNavItemData(
          index: 0,
          label: 'Tổng quan',
          icon: Icons.space_dashboard_outlined,
          selectedIcon: Icons.space_dashboard_rounded,
        ),
        AdminNavItemData(
          index: 3,
          label: 'Đơn hàng hệ thống',
          icon: Icons.local_shipping_outlined,
          selectedIcon: Icons.local_shipping_rounded,
        ),
        AdminNavItemData(
          index: 9,
          label: 'Quản lý và xét duyệt',
          icon: Icons.fact_check_outlined,
          selectedIcon: Icons.fact_check_rounded,
        ),
        AdminNavItemData(
          index: 7,
          label: 'Đánh giá',
          icon: Icons.star_outline_rounded,
          selectedIcon: Icons.star_rounded,
        ),
      ],
    ),
    AdminNavGroupData(
      title: 'Tài chính',
      items: [
        AdminNavItemData(
          index: 10,
          label: 'Lịch sử nạp tiền',
          icon: Icons.add_card_outlined,
          selectedIcon: Icons.add_card_rounded,
        ),
        AdminNavItemData(
          index: 11,
          label: 'Giao dịch ví',
          icon: Icons.swap_horiz_rounded,
          selectedIcon: Icons.swap_horiz_rounded,
        ),
      ],
    ),
  ];

  static const Set<int> hubSubTabs = {1, 2, 4, 5, 6};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1E293B)
        : const Color(0xFFE5E7EB);
    final textPrimary = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF1E293B);
    final textMuted = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final width = expanded ? 248.0 : 80.0;

    return Container(
      width: width,
      decoration: BoxDecoration(
        color: bg,
        border: Border(right: BorderSide(color: borderColor, width: 1)),
      ),
      child: Column(
        children: [
          // Brand Header
          Padding(
            padding: EdgeInsets.fromLTRB(expanded ? 20 : 14, 20, 16, 16),
            child: Row(
              mainAxisAlignment: expanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(
                      alpha: isDark ? 0.18 : 0.12,
                    ),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(
                    Icons.local_shipping_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                ),
                if (expanded) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'VinExpress',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          'Quản trị hệ thống',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),

          Divider(height: 1, color: borderColor),

          // Grouped Nav List
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: expanded ? 12 : 10,
                vertical: 14,
              ),
              children: [
                for (var g = 0; g < groups.length; g++) ...[
                  if (expanded)
                    Padding(
                      padding: EdgeInsets.fromLTRB(10, g == 0 ? 0 : 16, 10, 6),
                      child: Text(
                        groups[g].title,
                        style: TextStyle(
                          color: textMuted,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  else if (g > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Divider(height: 1, color: borderColor),
                    ),
                  for (final item in groups[g].items)
                    _SidebarNavTile(
                      item: item,
                      expanded: expanded,
                      selected:
                          selectedIndex == item.index ||
                          (item.index == 9 &&
                              hubSubTabs.contains(selectedIndex)),
                      badgeCount: badges[item.index] ?? 0,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      isDark: isDark,
                      onTap: () => onDestinationSelected(item.index),
                    ),
                ],
              ],
            ),
          ),

          // Bottom Admin Footer
          Divider(height: 1, color: borderColor),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: expanded ? 16 : 10,
              vertical: 12,
            ),
            child: Row(
              mainAxisAlignment: expanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                if (expanded) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.18 : 0.12,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_outline_rounded,
                      color: AppColors.primary,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          adminName.isEmpty ? 'admin' : adminName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Quản trị viên',
                          style: TextStyle(color: textMuted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
                IconButton(
                  tooltip: 'Đăng xuất',
                  onPressed: onLogout,
                  icon: Icon(
                    Icons.logout_rounded,
                    size: 20,
                    color: textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavTile extends StatefulWidget {
  const _SidebarNavTile({
    required this.item,
    required this.expanded,
    required this.selected,
    required this.badgeCount,
    required this.textPrimary,
    required this.textMuted,
    required this.isDark,
    required this.onTap,
  });

  final AdminNavItemData item;
  final bool expanded;
  final bool selected;
  final int badgeCount;
  final Color textPrimary;
  final Color textMuted;
  final bool isDark;
  final VoidCallback onTap;

  @override
  State<_SidebarNavTile> createState() => _SidebarNavTileState();
}

class _SidebarNavTileState extends State<_SidebarNavTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppColors.primary;
    final hoverBg = widget.isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF1F5F9);
    final activeBg = activeColor.withValues(alpha: widget.isDark ? 0.14 : 0.08);

    return Tooltip(
      message: widget.expanded ? '' : widget.item.label,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.only(bottom: 2),
            padding: EdgeInsets.symmetric(
              horizontal: widget.expanded ? 10 : 0,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: widget.selected
                  ? activeBg
                  : (_hovered ? hoverBg : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: widget.expanded
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: !widget.expanded && widget.badgeCount > 0,
                  label: Text('${widget.badgeCount}'),
                  backgroundColor: AppColors.error,
                  child: Icon(
                    widget.selected ? widget.item.selectedIcon : widget.item.icon,
                    size: 19,
                    color: widget.selected ? activeColor : widget.textMuted,
                  ),
                ),
                if (widget.expanded) ...[
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      widget.item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: widget.selected
                            ? activeColor
                            : widget.textPrimary,
                        fontSize: 13.5,
                        fontWeight: widget.selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (widget.badgeCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${widget.badgeCount}',
                        style: const TextStyle(
                          color: AppColors.error,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Trang Hub "Quản lý và xét duyệt" dạng lưới thẻ 3 cột tối giản, hiện đại.
class AdminManagementHub extends StatelessWidget {
  const AdminManagementHub({
    super.key,
    required this.employeesCount,
    required this.customersCount,
    required this.warehousesCount,
    required this.pendingWalletsCount,
    required this.pendingIncidentsCount,
    required this.ordersCount,
    required this.onNavigateTab,
    required this.onEditCommission,
  });

  final int employeesCount;
  final int customersCount;
  final int warehousesCount;
  final int pendingWalletsCount;
  final int pendingIncidentsCount;
  final int ordersCount;
  final ValueChanged<int> onNavigateTab;
  final VoidCallback onEditCommission;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canvasBg = isDark ? const Color(0xFF0B1120) : const Color(0xFFF5F7FA);

    final cards = <_HubCardData>[
      _HubCardData(
        icon: Icons.badge_outlined,
        title: 'Hồ sơ nhân viên & Tài xế',
        description:
            'Xem hồ sơ nhân sự, duyệt tài khoản shipper, tài xế hoặc khóa quyền truy cập.',
        badge: '$employeesCount nhân sự',
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(1),
      ),
      _HubCardData(
        icon: Icons.warehouse_outlined,
        title: 'Hệ thống kho hàng',
        description:
            'Quản lý mạng lưới kho trung tâm cấp 1, kho cấp 2 và phân bổ nhân sự kho.',
        badge: '$warehousesCount kho',
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(4),
      ),
      _HubCardData(
        icon: Icons.local_shipping_outlined,
        title: 'Đơn hàng hệ thống',
        description:
            'Theo dõi toàn bộ vận đơn, lịch sử xử lý, minh chứng giao hàng và trạng thái.',
        badge: '$ordersCount đơn',
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(3),
      ),
      _HubCardData(
        icon: Icons.account_balance_wallet_outlined,
        title: 'Yêu cầu rút tiền',
        description:
            'Kiểm tra và duyệt yêu cầu rút tiền về ngân hàng của khách hàng và tài xế.',
        badge: pendingWalletsCount > 0
            ? '$pendingWalletsCount chờ duyệt'
            : null,
        highlightBadge: pendingWalletsCount > 0,
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(5),
      ),
      _HubCardData(
        icon: Icons.tune_rounded,
        title: 'Cước phí & Chiết khấu',
        description:
            'Cài đặt % chiết khấu sàn, giá cước xe máy theo km và công thức cước xe tải.',
        actionLabel: 'Cấu hình ngay',
        onTap: onEditCommission,
      ),
      _HubCardData(
        icon: Icons.report_problem_outlined,
        title: 'Sự cố vận chuyển',
        description:
            'Kiểm tra ảnh minh chứng sự cố trên đường, xét duyệt và điều phối xử lý.',
        badge: pendingIncidentsCount > 0
            ? '$pendingIncidentsCount chờ xử lý'
            : null,
        highlightBadge: pendingIncidentsCount > 0,
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(6),
      ),
      _HubCardData(
        icon: Icons.manage_accounts_outlined,
        title: 'Tài khoản khách hàng',
        description:
            'Kiểm tra danh sách tài khoản khách hàng, thông tin liên hệ và trạng thái.',
        badge: '$customersCount khách',
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(2),
      ),
    ];

    return Container(
      color: canvasBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 1040
              ? 3
              : width >= 660
              ? 2
              : 1;
          const gap = 18.0;
          final horizontalPadding = width >= 900 ? 28.0 : 16.0;
          final contentWidth =
              (width - horizontalPadding * 2).clamp(260.0, 1280.0);
          final cardWidth = (contentWidth - gap * (columns - 1)) / columns;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              24,
              horizontalPadding,
              36,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1280),
                child: Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: cards
                      .map(
                        (card) => SizedBox(
                          width: cardWidth,
                          child: _AdminHubCard(data: card),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _HubCardData {
  const _HubCardData({
    required this.icon,
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onTap,
    this.badge,
    this.highlightBadge = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onTap;
  final String? badge;
  final bool highlightBadge;
}

class _AdminHubCard extends StatefulWidget {
  const _AdminHubCard({required this.data});

  final _HubCardData data;

  @override
  State<_AdminHubCard> createState() => _AdminHubCardState();
}

class _AdminHubCardState extends State<_AdminHubCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = _hovered
        ? AppColors.primary.withValues(alpha: 0.45)
        : (isDark ? const Color(0xFF1F2937) : const Color(0xFFE5E7EB));
    final titleColor = isDark
        ? const Color(0xFFF8FAFC)
        : const Color(0xFF0F172A);
    final descColor = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.data.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _hovered ? -2.5 : 0, 0),
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: isDark ? (_hovered ? 0.35 : 0.2) : (_hovered ? 0.07 : 0.03),
                ),
                blurRadius: _hovered ? 20 : 12,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(
                        alpha: isDark ? 0.16 : 0.11,
                      ),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      widget.data.icon,
                      color: AppColors.primary,
                      size: 21,
                    ),
                  ),
                  if (widget.data.badge != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: widget.data.highlightBadge
                            ? AppColors.error.withValues(alpha: 0.12)
                            : AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.data.badge!,
                        style: TextStyle(
                          color: widget.data.highlightBadge
                              ? AppColors.error
                              : AppColors.primary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                widget.data.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: titleColor,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 38,
                child: Text(
                  widget.data.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: descColor,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: widget.data.onTap,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  backgroundColor: _hovered
                      ? AppColors.primary.withValues(alpha: 0.06)
                      : Colors.transparent,
                  side: BorderSide(
                    color: _hovered
                        ? AppColors.primary.withValues(alpha: 0.55)
                        : (isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFCBD5E1)),
                  ),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                label: Text(
                  widget.data.actionLabel,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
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

/// Màn hình Tài chính: Lịch sử nạp tiền & Giao dịch ví tổng hợp cho Admin.
class AdminFinanceView extends StatefulWidget {
  const AdminFinanceView({
    super.key,
    required this.topUpRequests,
    required this.withdrawalRequests,
    required this.topUpOnly,
  });

  final List<Map<String, dynamic>> topUpRequests;
  final List<Map<String, dynamic>> withdrawalRequests;
  final bool topUpOnly;

  @override
  State<AdminFinanceView> createState() => _AdminFinanceViewState();
}

class _AdminFinanceViewState extends State<AdminFinanceView> {
  final _searchController = TextEditingController();
  String _query = '';
  String _statusFilter = 'ALL';
  String _typeFilter = 'ALL'; // ALL, NAP_TIEN, RUT_TIEN
  DateTimeRange? _dateRange;
  int _page = 1;
  int _pageSize = 10;

  @override
  void initState() {
    super.initState();
    _statusFilter = 'ALL';
  }

  @override
  void didUpdateWidget(covariant AdminFinanceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.topUpOnly != widget.topUpOnly) {
      setState(() {
        _typeFilter = 'ALL';
        _statusFilter = 'ALL';
        _page = 1;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _allItems {
    if (widget.topUpOnly) {
      return widget.topUpRequests
          .map((e) => {...e, '_finance_type': 'NAP_TIEN'})
          .toList();
    }
    final combined = <Map<String, dynamic>>[
      ...widget.topUpRequests.map((e) => {...e, '_finance_type': 'NAP_TIEN'}),
      ...widget.withdrawalRequests.map(
        (e) => {...e, '_finance_type': 'RUT_TIEN'},
      ),
    ];
    combined.sort((a, b) {
      final da =
          DateTime.tryParse('${a['ngay_tao'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          DateTime.tryParse('${b['ngay_tao'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return combined;
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return _allItems.where((item) {
      final type = '${item['_finance_type'] ?? item['loai'] ?? ''}';
      final status = '${item['trang_thai'] ?? ''}';
      if (!widget.topUpOnly && _typeFilter != 'ALL' && type != _typeFilter) {
        return false;
      }
      if (_statusFilter != 'ALL' && status != _statusFilter) {
        return false;
      }
      if (_dateRange != null) {
        final dt = DateTime.tryParse('${item['ngay_tao'] ?? ''}')?.toLocal();
        if (dt == null) return false;
        final day = DateTime(dt.year, dt.month, dt.day);
        final start = DateTime(
          _dateRange!.start.year,
          _dateRange!.start.month,
          _dateRange!.start.day,
        );
        final end = DateTime(
          _dateRange!.end.year,
          _dateRange!.end.month,
          _dateRange!.end.day,
        );
        if (day.isBefore(start) || day.isAfter(end)) return false;
      }
      if (q.isNotEmpty) {
        final codePrefix = type == 'NAP_TIEN' ? 'nap' : 'rut';
        final payosCode = '${item['ma_don_payos'] ?? ''}'.trim();
        final paymentContent = payosCode.isNotEmpty
            ? 'vxn$payosCode'
            : (type == 'NAP_TIEN'
                  ? 'vex nap ${item['id'] ?? ''}'
                  : 'vex rut ${item['id'] ?? ''}');
        final haystack = [
          '${item['chu_vi'] ?? item['ten_chu_vi'] ?? item['ho_ten'] ?? ''}',
          '${item['email'] ?? ''}',
          '${item['so_dien_thoai'] ?? item['sdt_chu_vi'] ?? ''}',
          '${item['id'] ?? ''}',
          '$codePrefix-${item['id'] ?? ''}',
          payosCode,
          paymentContent,
          '${item['ma_tham_chieu'] ?? ''}',
          '${item['phuong_thuc'] ?? ''}',
          '${item['ngan_hang'] ?? ''}',
          '${item['so_tai_khoan'] ?? ''}',
          '${item['chu_tai_khoan'] ?? ''}',
        ].join(' ').toLowerCase();
        if (!haystack.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  int _sumAmount(List<Map<String, dynamic>> list, {String? status, String? type}) {
    var total = 0;
    for (final item in list) {
      if (status != null && '${item['trang_thai'] ?? ''}' != status) continue;
      if (type != null && '${item['_finance_type'] ?? ''}' != type) continue;
      total += (item['so_tien'] as num?)?.round() ?? 0;
    }
    return total;
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _dateRange,
      helpText: 'Chọn khoảng ngày',
      cancelText: 'Hủy',
      confirmText: 'Áp dụng',
    );
    if (picked != null && mounted) {
      setState(() {
        _dateRange = picked;
        _page = 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF111827) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF1F2937)
        : const Color(0xFFE5E7EB);
    final muted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final all = _allItems;
    final visible = _filtered;
    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    final totalTopUpSuccess = _sumAmount(
      all,
      status: 'DA_DUYET',
      type: 'NAP_TIEN',
    );
    final topUpSuccessCount = all
        .where(
          (e) =>
              e['_finance_type'] == 'NAP_TIEN' &&
              e['trang_thai'] == 'DA_DUYET',
        )
        .length;
    final totalWithdrawSuccess = _sumAmount(
      all,
      status: 'DA_DUYET',
      type: 'RUT_TIEN',
    );
    final pendingTopUps = all
        .where(
          (e) =>
              e['_finance_type'] == 'NAP_TIEN' &&
              e['trang_thai'] == 'CHO_DUYET',
        )
        .length;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Summary KPI Cards
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _FinanceKpiTile(
                    icon: Icons.add_card_rounded,
                    color: const Color(0xFF059669),
                    label: 'Tổng tiền nạp thành công',
                    value: _formatMoney(totalTopUpSuccess),
                    sub: '$topUpSuccessCount lượt nạp đã cộng ví',
                    cardBg: cardBg,
                    borderColor: borderColor,
                    muted: muted,
                  ),
                  if (!widget.topUpOnly)
                    _FinanceKpiTile(
                      icon: Icons.account_balance_rounded,
                      color: const Color(0xFFD97706),
                      label: 'Tổng tiền rút đã duyệt',
                      value: _formatMoney(totalWithdrawSuccess),
                      sub: 'Đã chuyển khoản về ngân hàng',
                      cardBg: cardBg,
                      borderColor: borderColor,
                      muted: muted,
                    )
                  else
                    _FinanceKpiTile(
                      icon: Icons.hourglass_top_rounded,
                      color: const Color(0xFFF59E0B),
                      label: 'Lệnh nạp đang chờ',
                      value: '$pendingTopUps lượt',
                      sub: 'Chờ hoàn tất thanh toán',
                      cardBg: cardBg,
                      borderColor: borderColor,
                      muted: muted,
                    ),
                  _FinanceKpiTile(
                    icon: Icons.receipt_long_rounded,
                    color: AppColors.primary,
                    label: 'Giao dịch đang hiển thị',
                    value: '${visible.length} giao dịch',
                    sub: 'Tổng giá trị: ${_formatMoney(_sumAmount(visible))}',
                    cardBg: cardBg,
                    borderColor: borderColor,
                    muted: muted,
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Search & Filters Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (v) => setState(() {
                              _query = v;
                              _page = 1;
                            }),
                            decoration: InputDecoration(
                              hintText:
                                  'Tìm theo tên người nạp, số điện thoại, mã giao dịch...',
                              prefixIcon: const Icon(Icons.search_rounded),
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
                                      icon: const Icon(Icons.close_rounded),
                                    ),
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: _pickDateRange,
                          icon: const Icon(Icons.date_range_rounded, size: 18),
                          label: Text(
                            _dateRange == null
                                ? 'Lọc theo ngày'
                                : '${_shortDate(_dateRange!.start)} - ${_shortDate(_dateRange!.end)}',
                          ),
                        ),
                        if (_dateRange != null)
                          IconButton(
                            tooltip: 'Bỏ lọc ngày',
                            onPressed: () => setState(() {
                              _dateRange = null;
                              _page = 1;
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!widget.topUpOnly) ...[
                          ChoiceChip(
                            label: const Text('Tất cả loại'),
                            selected: _typeFilter == 'ALL',
                            onSelected: (_) => setState(() {
                              _typeFilter = 'ALL';
                              _page = 1;
                            }),
                          ),
                          ChoiceChip(
                            label: const Text('Nạp tiền'),
                            selected: _typeFilter == 'NAP_TIEN',
                            onSelected: (_) => setState(() {
                              _typeFilter = 'NAP_TIEN';
                              _page = 1;
                            }),
                          ),
                          ChoiceChip(
                            label: const Text('Rút tiền'),
                            selected: _typeFilter == 'RUT_TIEN',
                            onSelected: (_) => setState(() {
                              _typeFilter = 'RUT_TIEN';
                              _page = 1;
                            }),
                          ),
                        ],
                        ChoiceChip(
                          label: const Text('Mọi trạng thái'),
                          selected: _statusFilter == 'ALL',
                          onSelected: (_) => setState(() {
                            _statusFilter = 'ALL';
                            _page = 1;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Thành công'),
                          selected: _statusFilter == 'DA_DUYET',
                          onSelected: (_) => setState(() {
                            _statusFilter = 'DA_DUYET';
                            _page = 1;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Chờ xử lý'),
                          selected: _statusFilter == 'CHO_DUYET',
                          onSelected: (_) => setState(() {
                            _statusFilter = 'CHO_DUYET';
                            _page = 1;
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Từ chối / Hủy'),
                          selected: _statusFilter == 'TU_CHOI',
                          onSelected: (_) => setState(() {
                            _statusFilter = 'TU_CHOI';
                            _page = 1;
                          }),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Transaction List
              if (visible.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 48,
                    horizontal: 20,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 46,
                        color: muted,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Chưa có giao dịch phù hợp',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Khi người dùng nạp tiền hoặc rút ví, thông tin sẽ tự động hiển thị tại đây.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                    ],
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < pageItems.length; i++) ...[
                        _buildRow(pageItems[i], muted),
                        if (i < pageItems.length - 1)
                          Divider(height: 1, color: borderColor),
                      ],
                      if (visible.length > 10 || totalPages > 1) ...[
                        Divider(height: 1, color: borderColor),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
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
                                    'Hiển thị ${startIdx + 1}–$endIdx / ${visible.length} giao dịch',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  DropdownButton<int>(
                                    value: _pageSize,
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
                                      if (value == null) return;
                                      setState(() {
                                        _pageSize = value;
                                        _page = 1;
                                      });
                                    },
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: currentPage > 1
                                        ? () => setState(
                                            () => _page = currentPage - 1,
                                          )
                                        : null,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    icon: const Icon(
                                      Icons.chevron_left_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Trước'),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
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
                                        ? () => setState(
                                            () => _page = currentPage + 1,
                                          )
                                        : null,
                                    style: OutlinedButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    iconAlignment: IconAlignment.end,
                                    icon: const Icon(
                                      Icons.chevron_right_rounded,
                                      size: 18,
                                    ),
                                    label: const Text('Sau'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> item, Color muted) {
    final isTopUp = '${item['_finance_type'] ?? ''}' == 'NAP_TIEN';
    final status = '${item['trang_thai'] ?? ''}';
    final amount = (item['so_tien'] as num?)?.round() ?? 0;
    final name =
        '${item['chu_vi'] ?? item['ten_chu_vi'] ?? item['ho_ten'] ?? 'Người dùng VinExpress'}'
            .trim();
    final email = '${item['email'] ?? ''}'.trim();
    final phone = '${item['so_dien_thoai'] ?? item['sdt_chu_vi'] ?? ''}'.trim();
    final ownerType = '${item['loai_chu_vi'] ?? ''}'.toUpperCase();
    final ownerLabel = ownerType == 'NHAN_VIEN' ? 'Nhân viên' : 'Khách hàng';
    final payosCode = '${item['ma_don_payos'] ?? ''}'.trim();
    final refCode = '${item['ma_tham_chieu'] ?? ''}'.trim();
    final paymentContent = isTopUp
        ? (payosCode.isNotEmpty
              ? 'VXN$payosCode'
              : 'VEX NAP ${item['id'] ?? ''}')
        : 'VEX RUT ${item['id'] ?? ''}';
    final bankInfo = [
      if ('${item['ngan_hang'] ?? ''}'.trim().isNotEmpty)
        '${item['ngan_hang']}',
      if ('${item['so_tai_khoan'] ?? ''}'.trim().isNotEmpty)
        '${item['so_tai_khoan']}',
      if ('${item['chu_tai_khoan'] ?? ''}'.trim().isNotEmpty)
        '${item['chu_tai_khoan']}',
    ].join(' • ');
    final balance = (item['so_du_hien_tai'] as num?)?.round();
    final dt = DateTime.tryParse('${item['ngay_tao'] ?? ''}')?.toLocal();

    final (statusLabel, statusColor) = switch (status) {
      'DA_DUYET' => (
        isTopUp ? 'Đã cộng ví' : 'Đã duyệt rút',
        const Color(0xFF059669),
      ),
      'CHO_DUYET' => (
        isTopUp ? 'Chờ thanh toán' : 'Chờ duyệt',
        const Color(0xFFD97706),
      ),
      'TU_CHOI' => ('Đã hủy / Từ chối', AppColors.error),
      _ => (status, muted),
    };

    final accent = isTopUp ? const Color(0xFF059669) : const Color(0xFFD97706);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isTopUp ? Icons.south_west_rounded : Icons.north_east_rounded,
              color: accent,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name.isEmpty ? 'Người dùng VinExpress' : name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        ownerLabel,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          color: statusColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: paymentContent));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Đã sao chép nội dung: $paymentContent'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Nội dung TT: $paymentContent',
                              style: const TextStyle(
                                color: AppColors.primary,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Icon(
                              Icons.copy_rounded,
                              size: 13,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (refCode.isNotEmpty)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: refCode));
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Đã sao chép mã tham chiếu: $refCode'),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: muted.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Mã tham chiếu: $refCode',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Icon(Icons.copy_rounded, size: 12.5, color: muted),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    if (phone.isNotEmpty) phone,
                    if (email.isNotEmpty) email,
                    if (!widget.topUpOnly)
                      (isTopUp ? 'Nạp tiền' : 'Rút tiền ngân hàng'),
                    if (balance != null) 'Số dư ví: ${_formatMoney(balance)}',
                  ].join(' • '),
                  style: TextStyle(color: muted, fontSize: 12.5),
                ),
                if (bankInfo.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    bankInfo,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isTopUp ? '+' : '-'}${_formatMoney(amount)}',
                style: TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w900,
                  fontSize: 15.5,
                ),
              ),
              if (dt != null) ...[
                const SizedBox(height: 3),
                Text(
                  _formatDateTime(dt),
                  style: TextStyle(color: muted, fontSize: 11.5),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  static String _formatMoney(int value) {
    final formatted = value.abs().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '$formattedđ';
  }

  static String _shortDate(DateTime dt) =>
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';

  static String _formatDateTime(DateTime dt) =>
      '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} '
      '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
}

class _FinanceKpiTile extends StatelessWidget {
  const _FinanceKpiTile({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    required this.cardBg,
    required this.borderColor,
    required this.muted,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;
  final String sub;
  final Color cardBg;
  final Color borderColor;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 250, maxWidth: 380),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
