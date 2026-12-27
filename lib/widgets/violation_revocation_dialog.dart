import 'package:flutter/material.dart';

class ViolationRevocationDialog extends StatefulWidget {
  const ViolationRevocationDialog({super.key, required this.points, this.employeeName = ''});
  final int points;
  final String employeeName;
  @override
  State<ViolationRevocationDialog> createState() => _ViolationRevocationDialogState();
}

class _ViolationRevocationDialogState extends State<ViolationRevocationDialog> {
  final _reason = TextEditingController();
  final _form = GlobalKey<FormState>();
  @override
  void dispose() { _reason.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    title: const Text('Xác nhận gỡ điểm vi phạm'),
    content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: _form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Gỡ ${widget.points} điểm vi phạm${widget.employeeName.isEmpty ? '' : ' của ${widget.employeeName}'}?'),
        const SizedBox(height: 10),
        const Text('Bản ghi vẫn được giữ trong lịch sử với trạng thái “Đã gỡ”, kèm người thực hiện, thời gian và lý do.',
          style: TextStyle(fontSize: 13, height: 1.4)),
        const SizedBox(height: 16),
        TextFormField(controller: _reason, minLines: 2, maxLines: 4, maxLength: 1000,
          decoration: const InputDecoration(labelText: 'Lý do gỡ điểm', hintText: 'Nhập kết quả kiểm tra hoặc lý do chấp nhận khiếu nại',
            border: OutlineInputBorder()),
          validator: (value) => value == null || value.trim().isEmpty ? 'Vui lòng nhập lý do gỡ điểm.' : null),
      ])))),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Giữ nguyên')),
      FilledButton(onPressed: () {
        if (_form.currentState!.validate()) Navigator.of(context).pop(_reason.text.trim());
      }, child: const Text('Xác nhận gỡ điểm')),
    ],
  );
}
