import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

class _RgbaJpegPayload {
  const _RgbaJpegPayload({
    required this.rgbaBytes,
    required this.width,
    required this.height,
    required this.quality,
  });

  final Uint8List rgbaBytes;
  final int width;
  final int height;
  final int quality;
}

Uint8List _encodeRgbaToJpeg(_RgbaJpegPayload payload) {
  final rawImage = img.Image.fromBytes(
    width: payload.width,
    height: payload.height,
    bytes: payload.rgbaBytes.buffer,
    bytesOffset: payload.rgbaBytes.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  return Uint8List.fromList(
    img.encodeJpg(rawImage, quality: payload.quality),
  );
}

class EvidenceImageService {
  // Cạnh dài tối đa 600px + xuất JPEG nén giúp dung lượng ảnh sau đóng dấu
  // chỉ còn ~40-65 KB (nhẹ hơn ~20 lần so với PNG ~1 MB), tải lên gần như tức thì.
  static const int _maximumImageDimension = 600;
  static const int _jpegQuality = 72;

  Future<Uint8List> stamp({
    required Uint8List sourceBytes,
    required int orderId,
    required String trackingCode,
    required String evidenceLabel,
    required String employeeName,
    required String address,
    required double latitude,
    required double longitude,
    required DateTime capturedAt,
  }) => _stampLines(
    sourceBytes: sourceBytes,
    lines: [
      'VINEXPRESS - $evidenceLabel',
      'Đơn #$orderId • $trackingCode',
      'Nhân viên: $employeeName',
      'Địa chỉ: $address',
      'GPS: ${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
      'Thời gian: ${_formatDateTime(capturedAt)}',
    ],
  );

  Future<Uint8List> stampTransportIncident({
    required Uint8List sourceBytes,
    required int tripId,
    required String tripCode,
    required String incidentType,
    required String driverName,
    required String vehiclePlate,
    required DateTime capturedAt,
  }) => _stampLines(
    sourceBytes: sourceBytes,
    lines: [
      'VINEXPRESS - MINH CHỨNG SỰ CỐ',
      'Chuyến #$tripId • $tripCode',
      'Loại sự cố: $incidentType',
      'Tài xế: $driverName',
      'Biển số xe: $vehiclePlate',
      'Thời gian: ${_formatDateTime(capturedAt)}',
    ],
  );

  Future<Uint8List> _stampLines({
    required Uint8List sourceBytes,
    required List<String> lines,
  }) async {
    final source = await _decode(sourceBytes);
    final widthInt = source.width;
    final heightInt = source.height;
    final width = widthInt.toDouble();
    final height = heightInt.toDouble();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImage(source, Offset.zero, Paint());

    final text = lines.join('\n');

    // Co chữ theo cả chiều rộng và chiều cao để ảnh dọc, ngang hoặc ảnh nhỏ
    // đều hiển thị đủ phần thông tin mà không tràn khỏi khung.
    var fontSize = (width * .032).clamp(11.5, 36.0);
    final maxPanelHeight = height * .48;
    late TextPainter painter;
    late double padding;
    while (true) {
      padding = (fontSize * .68).clamp(7.0, 26.0);
      painter = _textPainter(text, fontSize)
        ..layout(maxWidth: (width - padding * 2).clamp(1.0, width));
      if (painter.height + padding * 2 <= maxPanelHeight || fontSize <= 9) {
        break;
      }
      fontSize -= 1;
    }
    final panelHeight = painter.height + padding * 2;
    final panelTop = (height - panelHeight).clamp(0.0, height);
    canvas.drawRect(
      Rect.fromLTWH(0, panelTop, width, panelHeight),
      Paint()..color = Colors.black.withValues(alpha: .68),
    );
    painter.paint(canvas, Offset(padding, panelTop + padding));

    final picture = recorder.endRecording();
    source.dispose();

    final result = await picture.toImage(widthInt, heightInt);
    picture.dispose();

    // Lấy rawRgba trực tiếp từ GPU (vài ms, không bị nghẽn nén PNG trên UI thread)
    // rồi mã hóa sang JPEG gọn nhẹ ở isolate nền.
    final byteData = await result.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    result.dispose();

    if (byteData == null) {
      throw Exception('Không thể tạo ảnh minh chứng.');
    }

    final payload = _RgbaJpegPayload(
      rgbaBytes: byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      ),
      width: widthInt,
      height: heightInt,
      quality: _jpegQuality,
    );

    if (kIsWeb) {
      // Nhường 1 frame để vòng xoay loading hiển thị mượt trước khi nén JPEG (~30ms)
      await Future<void>.delayed(Duration.zero);
      return _encodeRgbaToJpeg(payload);
    }
    return compute(_encodeRgbaToJpeg, payload);
  }

  TextPainter _textPainter(String text, double fontSize) {
    return TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          height: 1.25,
          fontWeight: FontWeight.w600,
          shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 9,
      ellipsis: '…',
    );
  }

  Future<ui.Image> _decode(Uint8List bytes) async {
    int? targetWidth;
    int? targetHeight;
    try {
      // Chỉ đọc header kích thước ảnh (< 0.2ms), tránh phóng to ngược ảnh dọc đã nhỏ
      final info = img.findDecoderForData(bytes)?.startDecode(bytes);
      if (info != null) {
        if (info.width > _maximumImageDimension ||
            info.height > _maximumImageDimension) {
          if (info.width >= info.height) {
            targetWidth = _maximumImageDimension;
          } else {
            targetHeight = _maximumImageDimension;
          }
        }
      } else {
        targetWidth = _maximumImageDimension;
      }
    } catch (_) {
      targetWidth = _maximumImageDimension;
    }

    final codec = await ui.instantiateImageCodec(
      bytes,
      targetWidth: targetWidth,
      targetHeight: targetHeight,
    );
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  String _formatDateTime(DateTime value) {
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(value.day)}/${two(value.month)}/${value.year} '
        '${two(value.hour)}:${two(value.minute)}:${two(value.second)}';
  }
}
