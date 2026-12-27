import 'package:flutter/material.dart';

class AdminAccountCard extends StatelessWidget {
  const AdminAccountCard({super.key, required this.name, required this.email,
    required this.phone, required this.avatar});
  final String name, email, phone;
  final Widget avatar;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    const jade = Color(0xFF00796B);
    Widget contact(IconData icon, String label, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: jade.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 19, color: jade)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant)),
          const SizedBox(height: 4),
          SelectableText(value.trim().isEmpty ? 'Chưa cập nhật' : value,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: colors.onSurface)),
        ])),
      ],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: colors.surface, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: jade.withValues(alpha: 0.18))),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final identity = Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          avatar,
          const SizedBox(width: 18),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('TÀI KHOẢN QUẢN TRỊ', style: TextStyle(fontSize: 11, letterSpacing: 0.8,
              color: colors.onSurfaceVariant, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(name.trim().isEmpty ? 'Quản trị viên' : name, style: TextStyle(
              fontSize: compact ? 20 : 24, fontWeight: FontWeight.w800, color: colors.onSurface)),
            const SizedBox(height: 6),
            const Text('Quản trị hệ thống VinExpress', style: TextStyle(color: jade, fontSize: 13)),
          ])),
        ]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          identity,
          const SizedBox(height: 20),
          Divider(height: 1, color: jade.withValues(alpha: 0.14)),
          const SizedBox(height: 20),
          if (compact) ...[
            contact(Icons.mail_outline_rounded, 'Email', email),
            const SizedBox(height: 18),
            contact(Icons.phone_outlined, 'Số điện thoại', phone),
          ] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: contact(Icons.mail_outline_rounded, 'Email', email)),
            const SizedBox(width: 28),
            Expanded(child: contact(Icons.phone_outlined, 'Số điện thoại', phone)),
          ]),
        ]);
      }),
    );
  }
}
