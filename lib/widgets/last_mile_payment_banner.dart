import 'package:flutter/material.dart';

import '../services/last_mile_staff_service.dart';

class LastMilePaymentBanner extends StatelessWidget {
  const LastMilePaymentBanner({
    super.key,
    required this.info,
    required this.warehouseName,
    this.compact = false,
  });

  final LastMilePaymentInfo info;
  final String warehouseName;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!info.hasData) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mustCollect = info.mustCollectCash;

    final Color accent;
    final Color bg;
    final Color border;
    final IconData icon;
    final String headline;
    final String subline;
    final String amountText;

    if (info.isDelivery) {
      if (mustCollect) {
        accent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        bg = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.16 : 0.11);
        border = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.42 : 0.35);
        icon = Icons.payments_outlined;
        headline = 'Thu tiền COD từ người nhận';
        subline =
            'Thu hộ khách gửi • Trừ ví đối soát và chuyển người gửi';
        amountText = LastMilePaymentInfo.formatMoney(info.amountToCollect);
      } else {
        accent = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
        bg = const Color(0xFF10B981).withValues(alpha: isDark ? 0.14 : 0.09);
        border = const Color(0xFF10B981).withValues(alpha: isDark ? 0.38 : 0.3);
        icon = Icons.verified_outlined;
        headline = 'Không thu tiền người nhận';
        subline = info.isWallet
            ? 'Đơn không COD • Đã trả cước qua Ví'
            : 'Đơn không có tiền thu hộ COD';
        amountText = '0đ';
      }
    } else {
      if (mustCollect) {
        accent = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
        bg = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.16 : 0.11);
        border = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.42 : 0.35);
        icon = Icons.payments_rounded;
        headline = 'Thu tiền mặt từ người gửi';
        subline =
            'Phí vận chuyển • Trừ ví đối soát khi xác nhận lấy hàng';
        amountText = LastMilePaymentInfo.formatMoney(info.amountToCollect);
      } else if (info.cod > 0) {
        accent = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1);
        bg = const Color(0xFF0284C7).withValues(alpha: isDark ? 0.15 : 0.09);
        border = const Color(0xFF0284C7).withValues(alpha: isDark ? 0.4 : 0.28);
        icon = Icons.local_atm_outlined;
        headline = 'Không thu tại điểm lấy';
        subline =
            'COD ${LastMilePaymentInfo.formatMoney(info.cod)} sẽ thu ở đầu người nhận';
        amountText = '0đ';
      } else {
        accent = isDark ? const Color(0xFF34D399) : const Color(0xFF047857);
        bg = const Color(0xFF10B981).withValues(alpha: isDark ? 0.14 : 0.09);
        border = const Color(0xFF10B981).withValues(alpha: isDark ? 0.38 : 0.3);
        icon = Icons.check_circle_outline_rounded;
        headline = 'Không thu tiền người gửi';
        subline = info.isWallet
            ? 'Khách đã thanh toán phí ship qua Ví'
            : info.hasVoucher && info.shippingFee <= 0
            ? 'Voucher ${info.voucherCode} giảm 100% cước'
            : 'Phí ship đã được thanh toán trước';
        amountText = '0đ';
      }
    }

    if (compact) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '$headline: $amountText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final colors = Theme.of(context).colorScheme;
    final detailChips = <Widget>[
      if (info.shippingFee > 0 || info.hasVoucher)
        _MetaChip(
          icon: Icons.receipt_long_outlined,
          label: info.hasVoucher
              ? 'Phí ship: ${LastMilePaymentInfo.formatMoney(info.shippingFee)} (gốc ${LastMilePaymentInfo.formatMoney(info.originalFee)})'
              : 'Phí ship: ${LastMilePaymentInfo.formatMoney(info.shippingFee)}',
          color: colors.onSurfaceVariant,
        ),
      if (info.hasVoucher)
        _MetaChip(
          icon: Icons.confirmation_number_outlined,
          label:
              'Voucher ${info.voucherCode.isEmpty ? 'giảm' : info.voucherCode} -${LastMilePaymentInfo.formatMoney(info.voucherDiscount)}',
          color: isDark ? const Color(0xFF34D399) : const Color(0xFF047857),
        ),
      if (info.cod > 0)
        _MetaChip(
          icon: Icons.inventory_outlined,
          label: 'COD: ${LastMilePaymentInfo.formatMoney(info.cod)}',
          color: isDark ? const Color(0xFF38BDF8) : const Color(0xFF0369A1),
        ),
      if (info.weight > 0)
        _MetaChip(
          icon: Icons.scale_outlined,
          label: '${_formatWeight(info.weight)} kg',
          color: colors.onSurfaceVariant,
        ),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        fontSize: 11.2,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                amountText,
                style: TextStyle(
                  color: accent,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (detailChips.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 5, children: detailChips),
          ],
        ],
      ),
    );
  }

  static String _formatWeight(double weight) =>
      weight == weight.roundToDouble()
      ? weight.round().toString()
      : weight.toStringAsFixed(1);
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
