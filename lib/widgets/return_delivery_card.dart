import 'package:flutter/material.dart';

/// The same delivery-card hierarchy, but always identifies the sender and
/// never reuses the original recipient or COD amount for a returned parcel.
class ReturnDeliveryCard extends StatelessWidget {
  const ReturnDeliveryCard({
    super.key,
    required this.code,
    required this.senderName,
    required this.phone,
    required this.address,
    required this.onOpen,
    this.warehouseName = 'Kho đã phân công',
    this.onCall,
  });

  final String code, senderName, phone, address;
  final String warehouseName;
  final VoidCallback onOpen;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    const jade = Color(0xFF00796B);
    const border = Color(0xFFCBEAE5);
    final colors = Theme.of(context).colorScheme;
    Widget line(IconData icon, String text, {bool strong = false}) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 18, color: jade),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(
          fontSize: 13, fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
        ))),
      ]),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border),
        boxShadow: Theme.of(context).brightness == Brightness.dark ? null : [
          BoxShadow(color: jade.withValues(alpha: 0.05), blurRadius: 14, offset: const Offset(0, 6)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: jade.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
            child: Text(code, style: const TextStyle(
            color: jade, fontSize: 13.5, fontWeight: FontWeight.w800,
          )))),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: jade.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999)),
            child: const Text('Đang giao hoàn', style: TextStyle(
              color: jade, fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 6),
        line(Icons.person_outline_rounded, 'Người gửi: $senderName', strong: true),
        line(Icons.phone_outlined, phone.isEmpty ? 'Chưa tải được số điện thoại' : phone),
        line(Icons.location_on_outlined, address),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: jade.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
          child: const Row(children: [
            Icon(Icons.assignment_return_outlined, color: jade, size: 22),
            SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Không thu tiền người gửi', style: TextStyle(color: jade, fontWeight: FontWeight.w700)),
              Text('Không thu COD khi trả kiện', style: TextStyle(fontSize: 12)),
            ])),
            SizedBox(width: 8),
            Text('0đ', style: TextStyle(color: jade, fontSize: 16.5, fontWeight: FontWeight.w900)),
          ]),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: jade.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
          child: Row(children: [
            const Icon(Icons.warehouse_outlined, color: jade, size: 18),
            const SizedBox(width: 9),
            Expanded(child: Text('Kho nhận hàng: $warehouseName', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5))),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          OutlinedButton(
            onPressed: onCall,
            style: OutlinedButton.styleFrom(foregroundColor: jade,
              minimumSize: const Size(48, 44), side: const BorderSide(color: border)),
            child: const Icon(Icons.phone_outlined, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(
            onPressed: onOpen,
            style: OutlinedButton.styleFrom(foregroundColor: jade,
              minimumSize: const Size(0, 44), side: const BorderSide(color: border)),
            icon: const Icon(Icons.map_outlined, size: 18),
            label: const Text('Chỉ đường'),
          )),
        ]),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: onOpen,
          style: FilledButton.styleFrom(backgroundColor: jade,
            minimumSize: const Size(0, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          icon: const Icon(Icons.delivery_dining_rounded, size: 19),
          label: const Text('Chỉ đường & giao hoàn'),
        ),
      ]),
    );
  }
}
