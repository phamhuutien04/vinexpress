import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../widgets/vinexpress_logo.dart';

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
          index: 16,
          label: 'Nhật ký thao tác',
          icon: Icons.history_outlined,
          selectedIcon: Icons.history_rounded,
        ),
        AdminNavItemData(
          index: 17,
          label: 'Hành trình shipper',
          icon: Icons.route_outlined,
          selectedIcon: Icons.route,
        ),
        AdminNavItemData(
          index: 18,
          label: 'Hiệu suất shipper',
          icon: Icons.query_stats_outlined,
          selectedIcon: Icons.query_stats,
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
        AdminNavItemData(
          index: 15,
          label: 'Điểm vi phạm',
          icon: Icons.gavel_outlined,
          selectedIcon: Icons.gavel_rounded,
        ),
        AdminNavItemData(
          index: 14,
          label: 'Hỗ trợ CSKH',
          icon: Icons.support_agent_outlined,
          selectedIcon: Icons.support_agent_rounded,
        ),
      ],
    ),
    AdminNavGroupData(
      title: 'Tài chính',
      items: [
        AdminNavItemData(
          index: 12,
          label: 'Ví điện tử',
          icon: Icons.account_balance_wallet_outlined,
          selectedIcon: Icons.account_balance_wallet_rounded,
        ),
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

  static const Set<int> hubSubTabs = {1, 2, 4, 5, 6, 13};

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
                const VinExpressLogo(size: 40),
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
                  icon: Icon(Icons.logout_rounded, size: 20, color: textMuted),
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
                    widget.selected
                        ? widget.item.selectedIcon
                        : widget.item.icon,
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
    required this.vouchersCount,
    required this.onNavigateTab,
    required this.onEditCommission,
  });

  final int employeesCount;
  final int customersCount;
  final int warehousesCount;
  final int pendingWalletsCount;
  final int pendingIncidentsCount;
  final int ordersCount;
  final int vouchersCount;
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
        icon: Icons.confirmation_number_outlined,
        title: 'Voucher giảm giá',
        description:
            'Tạo mã voucher giảm theo %, giới hạn mức giảm tối đa và bật hoặc tắt cho khách hàng.',
        badge: vouchersCount > 0 ? '$vouchersCount mã' : null,
        actionLabel: 'Mở danh sách',
        onTap: () => onNavigateTab(13),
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
          final contentWidth = (width - horizontalPadding * 2).clamp(
            260.0,
            1280.0,
          );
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
                  alpha: isDark
                      ? (_hovered ? 0.35 : 0.2)
                      : (_hovered ? 0.07 : 0.03),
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
                  style: TextStyle(color: descColor, fontSize: 13, height: 1.4),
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

  int _sumAmount(
    List<Map<String, dynamic>> list, {
    String? status,
    String? type,
  }) {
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
              e['_finance_type'] == 'NAP_TIEN' && e['trang_thai'] == 'DA_DUYET',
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

              // Compact Single-Row Filter Toolbar (kiểu bảng SaaS tối giản)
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
                        onSubmitted: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        onChanged: (v) => setState(() {
                          _query = v;
                          _page = 1;
                        }),
                        decoration: InputDecoration(
                          hintText: 'Tìm kiếm tên, SĐT, mã TT...',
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
                    if (!widget.topUpOnly)
                      DropdownButton<String>(
                        value: _typeFilter,
                        underline: Container(height: 1, color: borderColor),
                        items: const [
                          DropdownMenuItem(
                            value: 'ALL',
                            child: Text('Tất cả loại'),
                          ),
                          DropdownMenuItem(
                            value: 'NAP_TIEN',
                            child: Text('Nạp tiền'),
                          ),
                          DropdownMenuItem(
                            value: 'RUT_TIEN',
                            child: Text('Rút tiền'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setState(() {
                            _typeFilter = v;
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
                          value: 'DA_DUYET',
                          child: Text('Thành công'),
                        ),
                        DropdownMenuItem(
                          value: 'CHO_DUYET',
                          child: Text('Chờ xử lý'),
                        ),
                        DropdownMenuItem(
                          value: 'TU_CHOI',
                          child: Text('Từ chối / Hủy'),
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
                    OutlinedButton.icon(
                      onPressed: _pickDateRange,
                      style: OutlinedButton.styleFrom(
                        shape: const StadiumBorder(),
                        side: BorderSide(color: borderColor),
                      ),
                      icon: const Icon(Icons.date_range_rounded, size: 17),
                      label: Text(
                        _dateRange == null
                            ? 'Khoảng ngày'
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
              ),
              const SizedBox(height: 16),

              // Clean SaaS Data Table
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
                                DataColumn(label: Text('Họ tên')),
                                DataColumn(label: Text('Nội dung thanh toán')),
                                DataColumn(label: Text('Số tiền')),
                                DataColumn(label: Text('Trạng thái')),
                                DataColumn(label: Text('Thời gian')),
                                DataColumn(label: Text('Chi tiết')),
                              ],
                              rows: pageItems
                                  .map((item) => _buildDataRow(item, muted))
                                  .toList(),
                            ),
                          ),
                        ),
                      ),
                      if (visible.length > 10 || totalPages > 1) ...[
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

  DataRow _buildDataRow(Map<String, dynamic> item, Color muted) {
    final isTopUp = '${item['_finance_type'] ?? ''}' == 'NAP_TIEN';
    final status = '${item['trang_thai'] ?? ''}';
    final amount = (item['so_tien'] as num?)?.round() ?? 0;
    final name =
        '${item['chu_vi'] ?? item['ten_chu_vi'] ?? item['ho_ten'] ?? 'Người dùng VinExpress'}'
            .trim();
    final email = '${item['email'] ?? ''}'.trim();
    final payosCode = '${item['ma_don_payos'] ?? ''}'.trim();
    final paymentContent = isTopUp
        ? (payosCode.isNotEmpty
              ? 'VXN$payosCode'
              : 'VEX NAP ${item['id'] ?? ''}')
        : 'VEX RUT ${item['id'] ?? ''}';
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
      'TU_CHOI' => ('Từ chối / Hủy', AppColors.error),
      _ => (status, muted),
    };
    final accent = isTopUp ? const Color(0xFF059669) : const Color(0xFFD97706);

    return DataRow(
      cells: [
        DataCell(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                name.isEmpty ? 'Người dùng VinExpress' : name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              if (email.isNotEmpty)
                Text(email, style: TextStyle(color: muted, fontSize: 11.5)),
            ],
          ),
          onTap: () => _showDetailDialog(item),
        ),
        DataCell(
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () {
              Clipboard.setData(ClipboardData(text: paymentContent));
              AppNotice.show(
                context,
                AppSnackBar(
                  content: Text('Đã sao chép: $paymentContent'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  paymentContent,
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 5),
                const Icon(
                  Icons.copy_rounded,
                  size: 13.5,
                  color: AppColors.primary,
                ),
              ],
            ),
          ),
        ),
        DataCell(
          Text(
            '${isTopUp ? '+' : '-'}${_formatMoney(amount)}',
            style: TextStyle(
              color: accent,
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
          onTap: () => _showDetailDialog(item),
        ),
        DataCell(
          Text(
            statusLabel,
            style: TextStyle(
              color: statusColor,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
          onTap: () => _showDetailDialog(item),
        ),
        DataCell(
          Text(
            dt == null ? '---' : _formatDateTime(dt),
            style: TextStyle(color: muted, fontSize: 12.5),
          ),
          onTap: () => _showDetailDialog(item),
        ),
        DataCell(
          IconButton(
            tooltip: 'Xem chi tiết',
            onPressed: () => _showDetailDialog(item),
            icon: Icon(Icons.chevron_right_rounded, color: muted),
          ),
        ),
      ],
    );
  }

  void _showDetailDialog(Map<String, dynamic> item) {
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
    final statusLabel = switch (status) {
      'DA_DUYET' => isTopUp ? 'Đã cộng ví' : 'Đã duyệt rút',
      'CHO_DUYET' => isTopUp ? 'Chờ thanh toán' : 'Chờ duyệt',
      'TU_CHOI' => 'Từ chối / Hủy',
      _ => status,
    };

    Widget infoRow(String label, String value, {bool copyable = false}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 135,
              child: Text(
                label,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
            ),
            if (copyable)
              IconButton(
                tooltip: 'Sao chép',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: value));
                  AppNotice.show(
                    context,
                    AppSnackBar(content: Text('Đã sao chép: $value')),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
              ),
          ],
        ),
      );
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(isTopUp ? 'Chi tiết nạp tiền' : 'Chi tiết rút tiền'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              infoRow('Họ tên', name),
              infoRow('Vai trò', ownerLabel),
              if (phone.isNotEmpty) infoRow('Số điện thoại', phone),
              if (email.isNotEmpty) infoRow('Email', email),
              const Divider(height: 18),
              infoRow('Nội dung TT', paymentContent, copyable: true),
              if (refCode.isNotEmpty)
                infoRow('Mã tham chiếu', refCode, copyable: true),
              infoRow(
                'Số tiền',
                '${isTopUp ? '+' : '-'}${_formatMoney(amount)}',
              ),
              infoRow('Trạng thái', statusLabel),
              if (balance != null)
                infoRow('Số dư ví hiện tại', _formatMoney(balance)),
              if (bankInfo.isNotEmpty) infoRow('Ngân hàng', bankInfo),
              if (dt != null) infoRow('Thời gian tạo', _formatDateTime(dt)),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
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

/// Màn hình Ví điện tử (tra cứu số dư & trạng thái ví của toàn bộ người dùng).
class AdminWalletsView extends StatefulWidget {
  const AdminWalletsView({
    super.key,
    required this.wallets,
    required this.topUpRequests,
    required this.withdrawalRequests,
  });

  final List<Map<String, dynamic>> wallets;
  final List<Map<String, dynamic>> topUpRequests;
  final List<Map<String, dynamic>> withdrawalRequests;

  @override
  State<AdminWalletsView> createState() => _AdminWalletsViewState();
}

class _AdminWalletsViewState extends State<AdminWalletsView> {
  final _searchController = TextEditingController();
  String _query = '';
  String _roleFilter = 'ALL'; // ALL, KHACH_HANG, NHAN_VIEN
  String _statusFilter = 'ALL'; // ALL, HOAT_DONG, BI_KHOA
  int _page = 1;
  int _pageSize = 10;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return widget.wallets.where((w) {
      final ownerType = '${w['loai_chu_vi'] ?? ''}'.toUpperCase();
      final rawStatus = '${w['trang_thai'] ?? 'HOAT_DONG'}'.toUpperCase();
      final isActive =
          rawStatus == 'HOAT_DONG' ||
          rawStatus == 'ACTIVE' ||
          rawStatus == 'DA_DUYET';
      if (_roleFilter != 'ALL' && ownerType != _roleFilter) return false;
      if (_statusFilter == 'HOAT_DONG' && !isActive) return false;
      if (_statusFilter == 'BI_KHOA' && isActive) return false;
      if (q.isNotEmpty) {
        final haystack = [
          '${w['ho_ten'] ?? ''}',
          '${w['email'] ?? ''}',
          '${w['so_dien_thoai'] ?? ''}',
          '${w['vai_tro'] ?? ''}',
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
    final totalBalance = widget.wallets.fold<int>(
      0,
      (sum, w) => sum + ((w['so_du'] as num?)?.round() ?? 0),
    );
    final positiveCount = widget.wallets
        .where((w) => ((w['so_du'] as num?) ?? 0) > 0)
        .length;

    final totalPages = (visible.length / _pageSize).ceil().clamp(1, 9999);
    final currentPage = _page.clamp(1, totalPages);
    final startIdx = (currentPage - 1) * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, visible.length);
    final pageItems = visible.isEmpty
        ? const <Map<String, dynamic>>[]
        : visible.sublist(startIdx, endIdx);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  _FinanceKpiTile(
                    icon: Icons.account_balance_wallet_rounded,
                    color: AppColors.primary,
                    label: 'Tổng số dư ví toàn hệ thống',
                    value: _formatMoney(totalBalance),
                    sub: '$positiveCount ví đang có số dư > 0đ',
                    cardBg: cardBg,
                    borderColor: borderColor,
                    muted: muted,
                  ),
                  _FinanceKpiTile(
                    icon: Icons.people_outline_rounded,
                    color: const Color(0xFF0284C7),
                    label: 'Tổng số ví người dùng',
                    value: '${widget.wallets.length} ví',
                    sub: 'Bao gồm Khách hàng & Nhân sự',
                    cardBg: cardBg,
                    borderColor: borderColor,
                    muted: muted,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Filter Toolbar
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
                          hintText: 'Tìm kiếm họ tên, email, SĐT...',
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
                          child: Text('Tất cả đối tượng'),
                        ),
                        DropdownMenuItem(
                          value: 'KHACH_HANG',
                          child: Text('Khách hàng'),
                        ),
                        DropdownMenuItem(
                          value: 'NHAN_VIEN',
                          child: Text('Nhân viên / Shipper'),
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
                          value: 'HOAT_DONG',
                          child: Text('Hoạt động'),
                        ),
                        DropdownMenuItem(
                          value: 'BI_KHOA',
                          child: Text('Bị khóa'),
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

              // Table Card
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
                        Icons.account_balance_wallet_outlined,
                        size: 46,
                        color: muted,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Không tìm thấy ví người dùng phù hợp',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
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
                              minWidth: tableBox.maxWidth.clamp(720, 2000),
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
                                DataColumn(label: Text('Vai trò')),
                                DataColumn(label: Text('Số dư')),
                                DataColumn(label: Text('Trạng thái')),
                                DataColumn(label: Text('Chi tiết')),
                              ],
                              rows: pageItems.map((w) {
                                final name = '${w['ho_ten'] ?? 'Không rõ'}';
                                final email = '${w['email'] ?? ''}';
                                final phone = '${w['so_dien_thoai'] ?? ''}';
                                final balance =
                                    (w['so_du'] as num?)?.round() ?? 0;
                                final rawStatus =
                                    '${w['trang_thai'] ?? 'HOAT_DONG'}'
                                        .toUpperCase();
                                final active =
                                    rawStatus == 'HOAT_DONG' ||
                                    rawStatus == 'ACTIVE' ||
                                    rawStatus == 'DA_DUYET';
                                return DataRow(
                                  cells: [
                                    DataCell(
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      onTap: () => _showWalletDetail(w),
                                    ),
                                    DataCell(
                                      Text(
                                        email.isNotEmpty
                                            ? email
                                            : (phone.isNotEmpty
                                                  ? phone
                                                  : '---'),
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onTap: () => _showWalletDetail(w),
                                    ),
                                    DataCell(
                                      Text(
                                        _roleLabel('${w['vai_tro'] ?? ''}'),
                                        style: TextStyle(
                                          color: muted,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onTap: () => _showWalletDetail(w),
                                    ),
                                    DataCell(
                                      Text(
                                        _formatMoney(balance),
                                        style: TextStyle(
                                          color: balance > 0
                                              ? AppColors.primary
                                              : null,
                                          fontWeight: balance > 0
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                      onTap: () => _showWalletDetail(w),
                                    ),
                                    DataCell(
                                      Text(
                                        active ? 'Hoạt động' : 'Bị khóa',
                                        style: TextStyle(
                                          color: active
                                              ? const Color(0xFF059669)
                                              : AppColors.error,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                        ),
                                      ),
                                      onTap: () => _showWalletDetail(w),
                                    ),
                                    DataCell(
                                      IconButton(
                                        tooltip: 'Xem chi tiết ví',
                                        onPressed: () => _showWalletDetail(w),
                                        icon: Icon(
                                          Icons.chevron_right_rounded,
                                          color: muted,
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
                      if (visible.length > 10 || totalPages > 1) ...[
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
                                    'Hiển thị ${startIdx + 1}–$endIdx / ${visible.length} ví',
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

  void _showWalletDetail(Map<String, dynamic> w) {
    final name = '${w['ho_ten'] ?? 'Không rõ'}';
    final email = '${w['email'] ?? ''}'.trim();
    final phone = '${w['so_dien_thoai'] ?? ''}'.trim();
    final balance = (w['so_du'] as num?)?.round() ?? 0;

    bool belongsToUser(Map<String, dynamic> req) {
      final rEmail = '${req['email'] ?? ''}'.trim().toLowerCase();
      final rPhone = '${req['so_dien_thoai'] ?? ''}'.trim();
      if (email.isNotEmpty && rEmail == email.toLowerCase()) return true;
      if (phone.isNotEmpty && rPhone == phone) return true;
      return false;
    }

    final userTopUps = widget.topUpRequests.where(belongsToUser).toList();
    final userWithdrawals = widget.withdrawalRequests
        .where(belongsToUser)
        .toList();
    final totalTopUp = userTopUps
        .where((e) => e['trang_thai'] == 'DA_DUYET')
        .fold<int>(0, (s, e) => s + ((e['so_tien'] as num?)?.round() ?? 0));
    final totalWithdraw = userWithdrawals
        .where((e) => e['trang_thai'] == 'DA_DUYET')
        .fold<int>(0, (s, e) => s + ((e['so_tien'] as num?)?.round() ?? 0));

    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(
            width: 145,
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
      ),
    );

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Chi tiết ví điện tử'),
        content: SizedBox(
          width: 430,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row('Chủ ví', name),
              row('Vai trò', _roleLabel('${w['vai_tro'] ?? ''}')),
              if (email.isNotEmpty) row('Email', email),
              if (phone.isNotEmpty) row('Số điện thoại', phone),
              const Divider(height: 18),
              row('Số dư hiện tại', _formatMoney(balance)),
              row('Tổng đã nạp', _formatMoney(totalTopUp)),
              row('Tổng đã rút', _formatMoney(totalWithdraw)),
              row(
                'Số lượt nạp / rút',
                '${userTopUps.length} nạp • ${userWithdrawals.length} rút',
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  static String _roleLabel(String role) => switch (role.toUpperCase()) {
    'KHACH_HANG' => 'Khách hàng',
    'SHIPPER' => 'Shipper giao gần',
    'NHAN_VIEN_LAY_HANG' => 'NV lấy hàng',
    'NHAN_VIEN_GIAO_HANG' => 'NV giao hàng',
    'NHAN_VIEN_KHO' => 'NV kho',
    'QUAN_LY_KHO' => 'Quản lý kho',
    'TAI_XE_VAN_CHUYEN' => 'Tài xế vận chuyển',
    'ADMIN' => 'Quản trị viên',
    _ => role.isEmpty ? 'Người dùng' : role,
  };

  static String _formatMoney(int value) {
    final formatted = value.abs().toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]}.',
    );
    return '$formatted đ';
  }
}
