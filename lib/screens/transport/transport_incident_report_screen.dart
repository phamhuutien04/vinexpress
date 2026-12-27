import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/constants/app_colors.dart';
import '../../services/cloudinary_service.dart';
import '../../services/customer_auth_service.dart';
import '../../services/evidence_image_service.dart';
import '../../services/transport_driver_service.dart';
import 'widgets/transport_driver_design.dart';

class TransportIncidentReportScreen extends StatefulWidget {
  const TransportIncidentReportScreen({super.key, required this.trip});

  final Map<String, dynamic> trip;

  @override
  State<TransportIncidentReportScreen> createState() =>
      _TransportIncidentReportScreenState();
}

class _TransportIncidentReportScreenState
    extends State<TransportIncidentReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _picker = ImagePicker();
  final _cloudinary = CloudinaryService();
  final _evidenceImageService = EvidenceImageService();
  final _service = TransportDriverService();
  String _type = 'HONG_XE';
  Uint8List? _imageBytes;
  bool _submitting = false;

  static const _types = <String, (String, IconData)>{
    'HONG_XE': ('Hỏng xe', Icons.car_repair_rounded),
    'TAI_NAN': ('Tai nạn giao thông', Icons.car_crash_rounded),
    'UN_TAC': ('Ùn tắc nghiêm trọng', Icons.traffic_rounded),
    'HU_HONG_HANG': ('Hư hỏng hàng hóa', Icons.inventory_2_outlined),
    'MAT_NIEM_PHONG': ('Mất / hỏng niêm phong', Icons.lock_open_rounded),
    'THOI_TIET': ('Thời tiết nguy hiểm', Icons.thunderstorm_rounded),
    'KHAC': ('Sự cố khác', Icons.report_problem_outlined),
  };

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final image = await _picker.pickImage(
      source: source,
      imageQuality: 65,
      maxWidth: 640,
      maxHeight: 640,
    );
    if (image == null) return;
    final bytes = await image.readAsBytes();
    if (mounted) setState(() => _imageBytes = bytes);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_imageBytes == null) {
      _message('Vui lòng chụp hoặc chọn ảnh minh chứng.');
      return;
    }
    setState(() => _submitting = true);
    try {
      final tripId = (widget.trip['id'] as num).toInt();
      final tripCode = '${widget.trip['ma_chuyen']}';
      final stampedImage = await _evidenceImageService.stampTransportIncident(
        sourceBytes: _imageBytes!,
        tripId: tripId,
        tripCode: tripCode,
        incidentType: _types[_type]?.$1 ?? _type,
        driverName:
            '${CustomerAuthService.currentEmployee?['ho_ten'] ?? 'Tài xế vận chuyển'}',
        vehiclePlate: '${widget.trip['bien_so_xe'] ?? 'Chưa xác định'}',
        capturedAt: DateTime.now(),
      );
      final url = await _cloudinary.uploadTransportIncident(
        imageBytes: stampedImage,
        tripId: tripId,
        tripCode: tripCode,
        incidentType: _type,
      );
      await _service.reportIncident(
        tripId: tripId,
        type: _type,
        description: _description.text,
        evidenceUrl: url,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on CloudinaryUploadException catch (error) {
      _message(error.message);
    } on TransportDriverException catch (error) {
      _message(error.message);
    } catch (error) {
      _message('Không thể gửi báo cáo: $error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(content: Text(value), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final plate = widget.trip['bien_so_xe']?.toString();

    return Scaffold(
      backgroundColor: colors.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Báo cáo sự cố',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            DriverConstrained(
              maxWidth: 720,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          DriverUi.amber.withValues(alpha: 0.16),
                          DriverUi.coral.withValues(alpha: 0.08),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: DriverUi.amber.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: DriverUi.amber,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.report_problem_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${widget.trip['ma_chuyen']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 17.5,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Xe ${plate ?? 'chưa xác định'} · Gửi trực tiếp cho Admin',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const DriverSectionHeader(
                    title: 'Loại sự cố',
                    subtitle: 'Chọn tình huống gần nhất với sự cố đang gặp',
                  ),
                  const SizedBox(height: 10),
                  DriverSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _types.entries.map((entry) {
                        final selected = _type == entry.key;
                        return ChoiceChip(
                          showCheckmark: false,
                          avatar: Icon(
                            entry.value.$2,
                            size: 17,
                            color: selected
                                ? Colors.white
                                : colors.onSurfaceVariant,
                          ),
                          label: Text(
                            entry.value.$1,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: selected ? Colors.white : colors.onSurface,
                            ),
                          ),
                          selected: selected,
                          selectedColor: AppColors.primary,
                          backgroundColor: colors.surfaceContainerLow,
                          side: BorderSide(
                            color: selected
                                ? AppColors.primary
                                : colors.outlineVariant,
                          ),
                          onSelected: _submitting
                              ? null
                              : (_) => setState(() => _type = entry.key),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const DriverSectionHeader(
                    title: 'Chi tiết sự cố',
                    subtitle: 'Mô tả vị trí, thời điểm và tình trạng hàng hóa',
                  ),
                  const SizedBox(height: 10),
                  DriverSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: TextFormField(
                      controller: _description,
                      minLines: 4,
                      maxLines: 7,
                      maxLength: 800,
                      decoration: InputDecoration(
                        hintText:
                            'Ghi rõ thời điểm, vị trí, tình trạng xe hoặc hàng hóa và cách đã xử lý...',
                        filled: true,
                        fillColor: colors.surfaceContainerLow,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: colors.outlineVariant),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                      validator: (value) => (value?.trim().length ?? 0) < 10
                          ? 'Mô tả phải có ít nhất 10 ký tự'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const DriverSectionHeader(
                    title: 'Ảnh minh chứng',
                    subtitle: 'Ảnh sẽ được đóng dấu thời gian và mã chuyến tự động',
                  ),
                  const SizedBox(height: 10),
                  DriverSurfaceCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: 230,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: _imageBytes != null
                                  ? AppColors.primary.withValues(alpha: 0.45)
                                  : colors.outlineVariant,
                            ),
                          ),
                          child: _imageBytes == null
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 56,
                                        height: 56,
                                        decoration: BoxDecoration(
                                          color: AppColors.primary10,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.add_a_photo_outlined,
                                          size: 28,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      const Text(
                                        'Chưa có ảnh minh chứng',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'Chụp trực tiếp hoặc chọn từ thư viện',
                                        style: TextStyle(
                                          color: colors.onSurfaceVariant,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.memory(
                                      _imageBytes!,
                                      fit: BoxFit.cover,
                                    ),
                                    Positioned(
                                      top: 10,
                                      right: 10,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.65,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.check_circle_rounded,
                                              color: Color(0xFF69F0AE),
                                              size: 15,
                                            ),
                                            SizedBox(width: 5),
                                            Text(
                                              'Đã chọn ảnh',
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 46,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : () => _pick(ImageSource.camera),
                                  icon: const Icon(Icons.camera_alt_outlined),
                                  label: const Text(
                                    'Chụp ảnh',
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
                                  style: OutlinedButton.styleFrom(
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : () => _pick(ImageSource.gallery),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                  ),
                                  label: const Text(
                                    'Thư viện',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(15),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox.square(
                              dimension: 19,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.cloud_upload_rounded),
                      label: Text(
                        _submitting
                            ? 'Đang gửi báo cáo...'
                            : 'Gửi Admin duyệt',
                      ),
                    ),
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
