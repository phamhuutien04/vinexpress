import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../core/config/cloudinary_config.dart';

class CloudinaryUploadException implements Exception {
  const CloudinaryUploadException(this.message);
  final String message;
}

class CloudinaryService {
  Future<String> uploadAvatar(Uint8List bytes) => _upload(
    imageBytes: bytes,
    fileName: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
    context: 'type=account_avatar',
  );

  // Dùng chung HTTP client để tái sử dụng kết nối TCP/TLS keep-alive tới Cloudinary.
  static final http.Client _sharedClient = http.Client();

  Future<String> uploadTransportIncident({
    required Uint8List imageBytes,
    required int tripId,
    required String tripCode,
    required String incidentType,
  }) async {
    final safeType = incidentType.replaceAll('|', ' ').replaceAll('=', '-');
    return _upload(
      imageBytes: imageBytes,
      fileName: '${tripCode}_incident.jpg',
      context:
          'trip_id=$tripId|trip_code=$tripCode|type=transport_incident|incident_type=$safeType',
    );
  }

  Future<String> uploadEvidence({
    required Uint8List imageBytes,
    required String trackingCode,
    required String evidenceType,
    required int orderId,
    required String address,
    required double latitude,
    required double longitude,
  }) async {
    final safeAddress = address.replaceAll('|', ' ').replaceAll('=', '-');
    return _upload(
      imageBytes: imageBytes,
      fileName: '${trackingCode}_$evidenceType.jpg',
      context:
          'order_id=$orderId|tracking_code=$trackingCode|type=$evidenceType|'
          'latitude=$latitude|longitude=$longitude|address=$safeAddress',
    );
  }

  Future<String> _upload({
    required Uint8List imageBytes,
    required String fileName,
    required String context,
  }) async {
    final request =
        http.MultipartRequest('POST', CloudinaryConfig.imageUploadUri)
          ..fields['upload_preset'] = CloudinaryConfig.uploadPreset
          ..fields['context'] = context
          ..files.add(
            http.MultipartFile.fromBytes(
              'file',
              imageBytes,
              filename: fileName,
            ),
          );

    late http.StreamedResponse response;
    try {
      response = await _sharedClient
          .send(request)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      throw const CloudinaryUploadException(
        'Tải ảnh quá 20 giây. Vui lòng kiểm tra mạng và thử lại.',
      );
    }
    final body = await response.stream.bytesToString();
    final data = jsonDecode(body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final cloudinaryError = data['error'];
      final message = cloudinaryError is Map
          ? '${cloudinaryError['message'] ?? 'Tải ảnh thất bại'}'
          : 'Tải ảnh minh chứng thất bại';
      throw CloudinaryUploadException(message);
    }
    final secureUrl = data['secure_url'] as String?;
    if (secureUrl == null || secureUrl.isEmpty) {
      throw const CloudinaryUploadException(
        'Cloudinary không trả về đường dẫn ảnh.',
      );
    }
    return secureUrl;
  }
}
