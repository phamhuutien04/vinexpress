import 'package:vinexpress/widgets/app_snack_bar.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart' as native_geocoding;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../core/constants/app_colors.dart';

class AdministrativeAddressSelection {
  const AdministrativeAddressSelection({
    required this.address,
    required this.province,
    required this.ward,
  });

  final String address;
  final String province;
  final String ward;
}

class AddressInput extends StatefulWidget {
  const AddressInput({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.allowCurrentLocation = false,
    this.onCurrentLocationSelected,
    this.onAddressChanged,
    this.onAddressSelected,
    this.onAdministrativeAddressSelected,
    this.fixedProvince,
    this.includeSubArea = true,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool allowCurrentLocation;
  final void Function(double latitude, double longitude)?
  onCurrentLocationSelected;
  final VoidCallback? onAddressChanged;
  final VoidCallback? onAddressSelected;
  final ValueChanged<AdministrativeAddressSelection>?
  onAdministrativeAddressSelected;
  final String? fixedProvince;
  final bool includeSubArea;
  final String? Function(String?)? validator;

  @override
  State<AddressInput> createState() => _AddressInputState();
}

class _AddressInputState extends State<AddressInput> {
  bool _locating = false;

  Future<void> _showLocationPermissionHelp({
    required bool permanentlyDenied,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cần quyền truy cập vị trí'),
        content: Text(
          kIsWeb
              ? 'Quyền vị trí chưa được trình duyệt xác nhận hoặc vừa bị từ chối. Hãy chọn Cho phép, bấm Xong (Done), đóng hộp thoại này rồi thử lại. Nếu vẫn lỗi, tải lại trang.'
              : permanentlyDenied
              ? 'Quyền vị trí đã bị từ chối vĩnh viễn. Hãy mở Cài đặt, chọn Quyền và bật Vị trí cho ứng dụng.'
              : 'Hãy chọn Cho phép khi điện thoại hỏi quyền vị trí rồi thử lại.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Đóng'),
          ),
          if (!kIsWeb && permanentlyDenied)
            FilledButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await Geolocator.openAppSettings();
              },
              child: const Text('Mở cài đặt'),
            ),
        ],
      ),
    );
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Vui lòng bật dịch vụ vị trí trên thiết bị.');
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        try {
          permission = await Geolocator.requestPermission();
        } on PermissionDeniedException {
          await _showLocationPermissionHelp(permanentlyDenied: false);
          return;
        }
      }
      if (permission == LocationPermission.denied) {
        await _showLocationPermissionHelp(permanentlyDenied: false);
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        await _showLocationPermissionHelp(permanentlyDenied: true);
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        if (!kIsWeb) {
          position = await Geolocator.getLastKnownPosition();
        }
      }
      if (position == null) {
        throw Exception(
          'Chưa lấy được tín hiệu GPS. Hãy bật vị trí chính xác rồi thử lại.',
        );
      }

      // Lưu tọa độ GPS ngay, không phụ thuộc API đổi tọa độ thành tên đường.
      widget.onCurrentLocationSelected?.call(
        position.latitude,
        position.longitude,
      );

      final resolvedAddress = await _reverseGeocodeAddress(
        position.latitude,
        position.longitude,
      );
      if (resolvedAddress != null && resolvedAddress.isNotEmpty) {
        widget.controller.text = resolvedAddress;
        widget.onAddressSelected?.call();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            AppSnackBar(
              content: Text(
                'Đã lấy tọa độ GPS nhưng chưa đổi được tên đường. Hãy chọn Tỉnh/Thành, Phường/Xã.',
              ),
            ),
          );
        }
        await _selectAddress();
      }
    } on PermissionDeniedException {
      await _showLocationPermissionHelp(permanentlyDenied: false);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  static bool _isPlusCodeOrNoise(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return true;
    // Loại bỏ Google Plus Code (VD: "XMPHC+5C", "WGJ9+2P Thủ Dầu Một") hoặc chuỗi toàn mã bưu chính
    if (RegExp(r'^[23456789CFGHJMPQRVWX]{4,8}\+', caseSensitive: false)
        .hasMatch(trimmed)) {
      return true;
    }
    if (RegExp(r'^\d{5,6}$').hasMatch(trimmed)) return true;
    final lower = trimmed.toLowerCase();
    return lower == 'việt nam' || lower == 'vietnam' || lower == 'vn';
  }

  static bool _isWardPrefixed(String text) => RegExp(
    r'^(phường|xã|thị\s*trấn|p\.|x\.|tt\.)\b',
    caseSensitive: false,
    unicode: true,
  ).hasMatch(text.trim());

  static bool _isDistrictPrefixed(String text) => RegExp(
    r'^(quận|huyện|thị\s*xã|thành\s*phố|tp\.|q\.|tx\.)\b',
    caseSensitive: false,
    unicode: true,
  ).hasMatch(text.trim());

  static bool _isProvincePrefixed(String text) => RegExp(
    r'^(tỉnh|thành\s*phố|tp\.)\b',
    caseSensitive: false,
    unicode: true,
  ).hasMatch(text.trim());

  Future<String> _composeVietnameseAddress({
    String street = '',
    String ward = '',
    String district = '',
    String province = '',
  }) async {
    final cleanStreet = _isPlusCodeOrNoise(street) ? '' : street.trim();
    var cleanWard = _isPlusCodeOrNoise(ward) ? '' : ward.trim();
    final cleanDistrict = _isPlusCodeOrNoise(district) ? '' : district.trim();
    final cleanProvince = _isPlusCodeOrNoise(province) ? '' : province.trim();

    // Ưu tiên ánh xạ Phường/Xã sang đơn vị hành chính 2 cấp mới (thử cả có và không có chữ "Phường/Xã")
    String? mappedAdmin;
    if (cleanWard.isNotEmpty) {
      mappedAdmin = await _mapLegacyWard(cleanWard);
    }

    // Nếu chưa khớp API ánh xạ mà tên phường chưa có tiền tố "Phường/Xã", tự bổ sung rõ ràng
    if (mappedAdmin == null &&
        cleanWard.isNotEmpty &&
        !_isWardPrefixed(cleanWard) &&
        !_isDistrictPrefixed(cleanWard) &&
        !_isProvincePrefixed(cleanWard)) {
      final isRural = RegExp(
        r'^huyện\b',
        caseSensitive: false,
        unicode: true,
      ).hasMatch(cleanDistrict);
      cleanWard = isRural ? 'Xã $cleanWard' : 'Phường $cleanWard';
    }

    final parts = <String>[];
    void addPart(String candidate) {
      final value = candidate.trim();
      if (value.isEmpty || _isPlusCodeOrNoise(value)) return;
      final lower = value.toLowerCase();
      final alreadyContained = parts.any((existing) {
        final e = existing.toLowerCase();
        return e == lower || e.contains(lower);
      });
      if (!alreadyContained) {
        parts.add(value);
      }
    }

    addPart(cleanStreet);
    if (mappedAdmin != null && mappedAdmin.isNotEmpty) {
      for (final seg in mappedAdmin.split(',')) {
        addPart(seg);
      }
    } else {
      addPart(cleanWard);
      addPart(cleanDistrict);
      addPart(cleanProvince);
    }

    return parts.join(', ');
  }

  Future<String?> _reverseGeocodeAddress(
    double latitude,
    double longitude,
  ) async {
    var bestStreet = '';
    var bestWard = '';
    var bestDistrict = '';
    var bestProvince = '';

    void mergeParts(({String street, String ward, String district, String province})? p) {
      if (p == null) return;
      if (bestStreet.isEmpty && p.street.isNotEmpty) bestStreet = p.street;
      if (bestWard.isEmpty && p.ward.isNotEmpty) bestWard = p.ward;
      if (bestDistrict.isEmpty && p.district.isNotEmpty) {
        bestDistrict = p.district;
      }
      if (bestProvince.isEmpty && p.province.isNotEmpty) {
        bestProvince = p.province;
      }
    }

    // 1. Lấy tên đường/số nhà từ Geocoder gốc của Android/iOS (nếu có cả Phường thì dùng ngay)
    mergeParts(await _reversePartsFromDevice(latitude, longitude));
    if (bestWard.isNotEmpty &&
        (bestProvince.isNotEmpty || bestDistrict.isNotEmpty)) {
      return _composeVietnameseAddress(
        street: bestStreet,
        ward: bestWard,
        district: bestDistrict,
        province: bestProvince,
      );
    }

    // 2. Nếu Android ROM (Vivo/Xiaomi/Oppo...) không trả về Phường (subLocality rỗng),
    //    gọi tiếp Nominatim (zoom=18) để lấy chính xác tên Phường/Xã & Đường.
    mergeParts(await _reversePartsFromNominatim(latitude, longitude));
    if (bestWard.isNotEmpty &&
        (bestProvince.isNotEmpty || bestDistrict.isNotEmpty)) {
      return _composeVietnameseAddress(
        street: bestStreet,
        ward: bestWard,
        district: bestDistrict,
        province: bestProvince,
      );
    }

    // 3. Dự phòng BigDataCloud (adminLevel 8 = Phường/Xã tiếng Việt, chạy tốt cả Android & Web)
    mergeParts(await _reversePartsFromBigDataCloud(latitude, longitude));
    if (bestWard.isNotEmpty &&
        (bestProvince.isNotEmpty || bestDistrict.isNotEmpty)) {
      return _composeVietnameseAddress(
        street: bestStreet,
        ward: bestWard,
        district: bestDistrict,
        province: bestProvince,
      );
    }

    // 4. Dự phòng cuối cùng qua Photon
    mergeParts(await _reversePartsFromPhoton(latitude, longitude));
    final composed = await _composeVietnameseAddress(
      street: bestStreet,
      ward: bestWard,
      district: bestDistrict,
      province: bestProvince,
    );
    return composed.isEmpty ? null : composed;
  }

  Future<({String street, String ward, String district, String province})?>
  _reversePartsFromDevice(double latitude, double longitude) async {
    if (kIsWeb) return null;
    try {
      try {
        await native_geocoding.setLocaleIdentifier('vi_VN');
      } catch (_) {}
      final placemarks = await native_geocoding
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 5));
      if (placemarks.isEmpty) return null;

      var street = '';
      var ward = '';
      var district = '';
      var province = '';

      for (final place in placemarks) {
        final subThoroughfare = (place.subThoroughfare ?? '').trim();
        final thoroughfare = (place.thoroughfare ?? '').trim();
        if (street.isEmpty) {
          if (thoroughfare.isNotEmpty && !_isPlusCodeOrNoise(thoroughfare)) {
            street =
                subThoroughfare.isNotEmpty &&
                    !thoroughfare.toLowerCase().startsWith(
                      subThoroughfare.toLowerCase(),
                    )
                ? '$subThoroughfare $thoroughfare'
                : thoroughfare;
          } else if ((place.street ?? '').trim().isNotEmpty &&
              !_isPlusCodeOrNoise(place.street!)) {
            final rawStreet = place.street!.trim();
            if (!_isProvincePrefixed(rawStreet) &&
                !_isDistrictPrefixed(rawStreet)) {
              street = rawStreet;
            }
          }
        }

        // Một số máy Android nhét "..., Phường X, ..." vào street hoặc name
        for (final raw in [place.subLocality, place.street, place.name]) {
          if (ward.isNotEmpty) break;
          final text = (raw ?? '').trim();
          if (text.isEmpty) continue;
          if (raw == place.subLocality && !_isPlusCodeOrNoise(text)) {
            ward = text;
            break;
          }
          for (final token in text.split(',')) {
            final seg = token.trim();
            if (_isWardPrefixed(seg)) {
              ward = seg;
              break;
            }
          }
        }

        if (district.isEmpty) {
          final subAdmin = (place.subAdministrativeArea ?? '').trim();
          final loc = (place.locality ?? '').trim();
          district = subAdmin.isNotEmpty ? subAdmin : loc;
        }
        if (province.isEmpty) {
          province = (place.administrativeArea ?? '').trim();
        }
        if (ward.isNotEmpty && street.isNotEmpty) break;
      }

      if (street == ward || street == district || street == province) {
        street = '';
      }
      return (
        street: street,
        ward: ward,
        district: district,
        province: province,
      );
    } catch (_) {
      return null;
    }
  }

  Future<({String street, String ward, String district, String province})?>
  _reversePartsFromNominatim(double latitude, double longitude) async {
    if (kIsWeb) return null;
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'zoom': '18',
        'format': 'jsonv2',
        'addressdetails': '1',
        'accept-language': 'vi',
      });
      final response = await http
          .get(
            uri,
            headers: const {
              'User-Agent': 'VinExpress/1.0 (reverse-geocoding)',
              'Accept-Language': 'vi',
            },
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return null;
      final addr = Map<String, dynamic>.from(
        decoded['address'] as Map? ?? const {},
      );
      final house = _firstAddressValue(addr, const ['house_number']);
      final road = _firstAddressValue(addr, const [
        'road',
        'pedestrian',
        'residential',
        'street',
        'amenity',
      ]);
      final street = [house, road].where((s) => s.isNotEmpty).join(' ');
      var ward = _firstAddressValue(addr, const [
        'suburb',
        'quarter',
        'ward',
        'borough',
        'city_block',
        'neighbourhood',
        'village',
        'town',
        'hamlet',
      ]);
      final district = _firstAddressValue(addr, const [
        'city_district',
        'district',
        'county',
        'municipality',
        'city',
      ]);
      final province = _firstAddressValue(addr, const [
        'state',
        'province',
        'city',
      ]);

      // Nếu key trong address chưa có Phường/Xã, quét trực tiếp từ display_name của OSM
      final displayName = '${decoded['display_name'] ?? ''}'.trim();
      if (ward.isEmpty && displayName.isNotEmpty) {
        final tokens = displayName
            .split(',')
            .map((e) => e.trim())
            .where((e) => !_isPlusCodeOrNoise(e))
            .toList();
        for (final token in tokens) {
          if (_isWardPrefixed(token)) {
            ward = token;
            break;
          }
        }
        // Trường hợp OSM ghi tên phường không kèm chữ "Phường" (VD: "..., Phú Hòa, Thành phố Thủ Dầu Một, Tỉnh Bình Dương")
        if (ward.isEmpty) {
          for (var i = 0; i < tokens.length - 1; i++) {
            final next = tokens[i + 1];
            if (_isDistrictPrefixed(next) &&
                !_isDistrictPrefixed(tokens[i]) &&
                !_isProvincePrefixed(tokens[i]) &&
                tokens[i].toLowerCase() != road.toLowerCase()) {
              ward = tokens[i];
              break;
            }
          }
        }
      }

      return (
        street: street,
        ward: ward,
        district: district,
        province: province,
      );
    } catch (_) {
      return null;
    }
  }

  Future<({String street, String ward, String district, String province})?>
  _reversePartsFromBigDataCloud(double latitude, double longitude) async {
    try {
      final uri = Uri.https(
        'api.bigdatacloud.net',
        '/data/reverse-geocode-client',
        {
          'latitude': latitude.toString(),
          'longitude': longitude.toString(),
          'localityLanguage': 'vi',
        },
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map) return null;

      var ward = '';
      var district = '';
      var province = '${decoded['principalSubdivision'] ?? ''}'.trim();

      final localityInfo = decoded['localityInfo'];
      if (localityInfo is Map && localityInfo['administrative'] is List) {
        final adminList = List<Map<String, dynamic>>.from(
          (localityInfo['administrative'] as List)
              .whereType<Map>()
              .map(Map<String, dynamic>.from),
        );
        for (final item in adminList) {
          final level = (item['adminLevel'] as num?)?.toInt();
          final name = '${item['name'] ?? ''}'.trim();
          if (name.isEmpty || _isPlusCodeOrNoise(name)) continue;
          if (level == 4 && province.isEmpty) {
            province = name;
          } else if (level == 6 && district.isEmpty) {
            district = name;
          } else if ((level == 8 || level == 9 || level == 7) && ward.isEmpty) {
            ward = name;
          }
        }
      }

      final locality = '${decoded['locality'] ?? ''}'.trim();
      if (ward.isEmpty &&
          locality.isNotEmpty &&
          locality.toLowerCase() != district.toLowerCase() &&
          locality.toLowerCase() != province.toLowerCase()) {
        ward = locality;
      }

      return (street: '', ward: ward, district: district, province: province);
    } catch (_) {
      return null;
    }
  }

  Future<({String street, String ward, String district, String province})?>
  _reversePartsFromPhoton(double latitude, double longitude) async {
    try {
      final uri = Uri.https('photon.komoot.io', '/reverse', {
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'limit': '1',
      });
      final response = await http
          .get(
            uri,
            headers: kIsWeb
                ? null
                : const {
                    'User-Agent': 'VinExpress/1.0 (reverse-geocoding)',
                    'Accept-Language': 'vi',
                  },
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map || decoded['features'] is! List) return null;
      final features = decoded['features'] as List;
      if (features.isEmpty) return null;
      final feature = Map<String, dynamic>.from(features.first as Map);
      final properties = Map<String, dynamic>.from(
        feature['properties'] as Map? ?? const {},
      );
      final house = _firstAddressValue(properties, const ['housenumber']);
      final road = _firstAddressValue(properties, const ['street', 'name']);
      final street = [house, road].where((s) => s.isNotEmpty).join(' ');
      final oldWard = _firstAddressValue(properties, const [
        'suburb',
        'quarter',
        'locality',
      ]);
      final district = _firstAddressValue(properties, const [
        'district',
        'city',
        'county',
      ]);
      final oldProvince = _firstAddressValue(properties, const [
        'state',
        'city',
      ]);
      return (
        street: street,
        ward: oldWard,
        district: district,
        province: oldProvince,
      );
    } catch (_) {
      return null;
    }
  }

  String _firstAddressValue(Map<String, dynamic> values, List<String> keys) {
    for (final key in keys) {
      final value = '${values[key] ?? ''}'.trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static List<Map<String, dynamic>>? _cachedProvinceHeaders;

  Future<String?> _mapLegacyWard(String legacyName) async {
    final trimmed = legacyName.trim();
    if (trimmed.isEmpty) return null;

    // Thử cả tên gốc lẫn tên có tiền tố Phường / Xã / Thị trấn vì OSM có lúc trả "Phú Hòa" không kèm "Phường"
    final candidates = <String>[
      trimmed,
      if (!_isWardPrefixed(trimmed)) ...[
        'Phường $trimmed',
        'Xã $trimmed',
        'Thị trấn $trimmed',
      ],
    ];

    for (final candidate in candidates) {
      try {
        final mappingUri = Uri.https(
          'provinces.open-api.vn',
          '/api/v2/w/from-legacy/',
          {'legacy_name': candidate},
        );
        final mappingResponse = await http
            .get(mappingUri)
            .timeout(const Duration(seconds: 4));
        if (mappingResponse.statusCode != 200) continue;
        final mappings = jsonDecode(utf8.decode(mappingResponse.bodyBytes));
        if (mappings is! List || mappings.isEmpty) continue;
        final mapping = Map<String, dynamic>.from(mappings.first as Map);
        final wardValue = mapping['ward'];
        if (wardValue is! Map) continue;
        final ward = Map<String, dynamic>.from(wardValue);
        final wardName = '${ward['name'] ?? ''}'.trim();
        final provinceCode = ward['province_code'];
        if (wardName.isEmpty || provinceCode == null) continue;

        var provinces =
            _AdministrativeAddressPickerState._cachedProvinces ??
            _cachedProvinceHeaders;
        if (provinces == null) {
          final provinceResponse = await http
              .get(Uri.parse('https://provinces.open-api.vn/api/v2/?depth=1'))
              .timeout(const Duration(seconds: 5));
          if (provinceResponse.statusCode == 200) {
            final decoded = jsonDecode(utf8.decode(provinceResponse.bodyBytes));
            if (decoded is List) {
              provinces = decoded
                  .whereType<Map>()
                  .map(Map<String, dynamic>.from)
                  .toList();
              _cachedProvinceHeaders = provinces;
            }
          }
        }
        if (provinces != null) {
          for (final province in provinces) {
            if ('${province['code']}' == '$provinceCode') {
              return '$wardName, ${province['name']}';
            }
          }
        }
        return wardName;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<void> _selectAddress() async {
    final selection =
        await showModalBottomSheet<AdministrativeAddressSelection>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (_) => _AdministrativeAddressPicker(
            fixedProvince: widget.fixedProvince,
            includeSubArea: widget.includeSubArea,
          ),
        );
    if (selection != null && selection.address.isNotEmpty) {
      widget.controller.text = selection.address;
      widget.onAddressChanged?.call();
      widget.onAddressSelected?.call();
      widget.onAdministrativeAddressSelected?.call(selection);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.controller,
          onChanged: (_) => widget.onAddressChanged?.call(),
          maxLines: 2,
          validator: widget.validator,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint,
            prefixIcon: const Icon(Icons.location_on_outlined),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _selectAddress,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 10,
                ),
                textStyle: const TextStyle(fontSize: 12.5),
              ),
              icon: const Icon(Icons.account_tree_outlined, size: 17),
              label: const Text(
                'Chọn Tỉnh/Thành, Phường/Xã',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (widget.allowCurrentLocation)
              OutlinedButton.icon(
                onPressed: _locating ? null : _useCurrentLocation,
                icon: _locating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location_rounded, size: 18),
                label: const Text('Vị trí hiện tại'),
              ),
          ],
        ),
      ],
    );
  }
}

class _AdministrativeAddressPicker extends StatefulWidget {
  const _AdministrativeAddressPicker({
    this.fixedProvince,
    required this.includeSubArea,
  });

  final String? fixedProvince;
  final bool includeSubArea;

  @override
  State<_AdministrativeAddressPicker> createState() =>
      _AdministrativeAddressPickerState();
}

class _AdministrativeAddressPickerState
    extends State<_AdministrativeAddressPicker> {
  static List<Map<String, dynamic>>? _cachedProvinces;
  final _street = TextEditingController();
  final _subArea = TextEditingController();
  List<Map<String, dynamic>> _provinces = [];
  Map<String, dynamic>? _province;
  Map<String, dynamic>? _ward;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAdministrativeData();
  }

  Future<void> _loadAdministrativeData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cached = _cachedProvinces;
      if (cached != null) {
        _setData(cached);
        return;
      }

      final response = await http
          .get(Uri.parse('https://provinces.open-api.vn/api/v2/?depth=2'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw Exception('Máy chủ địa chỉ trả về lỗi ${response.statusCode}.');
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as List;
      final provinces =
          decoded.map((item) => Map<String, dynamic>.from(item as Map)).toList()
            ..sort(
              (a, b) => (a['name'] as String).compareTo(b['name'] as String),
            );
      _cachedProvinces = provinces;
      _setData(provinces);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Không tải được danh sách địa chỉ toàn quốc.';
      });
    }
  }

  void _setData(List<Map<String, dynamic>> provinces) {
    if (!mounted) return;
    final fixedName = widget.fixedProvince?.trim().toLowerCase();
    final fixedProvince = fixedName == null || fixedName.isEmpty
        ? null
        : provinces.where((item) {
            final name = '${item['name']}'.trim().toLowerCase();
            return name == fixedName ||
                name.contains(fixedName) ||
                fixedName.contains(name);
          }).firstOrNull;
    setState(() {
      _provinces = provinces;
      _province = fixedProvince ?? (provinces.isEmpty ? null : provinces.first);
      _ward = _wards.isEmpty ? null : _wards.first;
      _loading = false;
    });
  }

  List<Map<String, dynamic>> get _wards {
    final wards = _province?['wards'];
    if (wards is! List) return [];
    return wards.map((item) => Map<String, dynamic>.from(item as Map)).toList();
  }

  Future<void> _pickProvince() async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddressSearchSheet(
        title: 'Tìm Tỉnh/Thành phố',
        hint: 'Gõ tên tỉnh hoặc thành phố...',
        items: _provinces,
      ),
    );
    if (selected == null) return;
    setState(() {
      _province = selected;
      _ward = _wards.isEmpty ? null : _wards.first;
    });
  }

  Future<void> _pickWard() async {
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddressSearchSheet(
        title: 'Tìm Phường/Xã/Đặc khu',
        hint: 'Gõ tên phường, xã hoặc đặc khu...',
        items: _wards,
      ),
    );
    if (selected != null) setState(() => _ward = selected);
  }

  @override
  void dispose() {
    _street.dispose();
    _subArea.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        4,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.fixedProvince == null
                  ? 'Chọn địa chỉ toàn quốc'
                  : 'Chọn phường/xã tại ${widget.fixedProvince}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Dữ liệu hành chính 34 tỉnh/thành sau sáp nhập 07/2025',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 18),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Column(
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 42,
                    color: AppColors.error,
                  ),
                  const SizedBox(height: 10),
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _loadAdministrativeData,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Thử lại'),
                  ),
                ],
              )
            else ...[
              if (widget.fixedProvince == null) ...[
                _SearchSelectionField(
                  label: 'Tỉnh/Thành phố',
                  value: _province?['name'] as String?,
                  onTap: _pickProvince,
                ),
                const SizedBox(height: 12),
              ],
              _SearchSelectionField(
                label: 'Phường/Xã/Đặc khu',
                value: _ward?['name'] as String?,
                onTap: _pickWard,
              ),
              if (widget.includeSubArea) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _subArea,
                  decoration: InputDecoration(
                    labelText: _isCommune ? 'Ấp/thôn' : 'Khu phố',
                    hintText: _isCommune
                        ? 'Ví dụ: Ấp 1 hoặc Thôn Đông'
                        : 'Ví dụ: Khu phố 3',
                    prefixIcon: const Icon(Icons.map_outlined),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _street,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Số nhà, tên đường',
                  hintText: 'Ví dụ: 12 Nguyễn Huệ',
                  prefixIcon: Icon(Icons.home_outlined),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () {
                  final street = _street.text.trim();
                  final subArea = _subArea.text.trim();
                  if (street.isEmpty ||
                      (widget.includeSubArea && subArea.isEmpty) ||
                      _province == null ||
                      _ward == null) {
                    return;
                  }
                  Navigator.pop(
                    context,
                    AdministrativeAddressSelection(
                      address: widget.includeSubArea
                          ? '$street, $subArea, ${_ward!['name']}, ${_province!['name']}'
                          : '$street, ${_ward!['name']}, ${_province!['name']}',
                      province: '${_province!['name']}',
                      ward: '${_ward!['name']}',
                    ),
                  );
                },
                child: const Text('Sử dụng địa chỉ này'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _isCommune {
    final name = '${_ward?['name'] ?? ''}'.toLowerCase();
    return name.startsWith('xã ');
  }
}

class _SearchSelectionField extends StatelessWidget {
  const _SearchSelectionField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(
          value ?? 'Chạm để tìm kiếm',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _AddressSearchSheet extends StatefulWidget {
  const _AddressSearchSheet({
    required this.title,
    required this.hint,
    required this.items,
  });

  final String title;
  final String hint;
  final List<Map<String, dynamic>> items;

  @override
  State<_AddressSearchSheet> createState() => _AddressSearchSheetState();
}

class _AddressSearchSheetState extends State<_AddressSearchSheet> {
  final _search = TextEditingController();
  late List<Map<String, dynamic>> _filtered;

  @override
  void initState() {
    super.initState();
    _filtered = widget.items;
    _search.addListener(_filter);
  }

  void _filter() {
    final keyword = _search.text.trim().toLowerCase();
    setState(() {
      _filtered = keyword.isEmpty
          ? widget.items
          : widget.items.where((item) {
              final name = (item['name'] as String).toLowerCase();
              final codename = (item['codename'] as String? ?? '').replaceAll(
                '_',
                ' ',
              );
              return name.contains(keyword) || codename.contains(keyword);
            }).toList();
    });
  }

  @override
  void dispose() {
    _search
      ..removeListener(_filter)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                hintText: widget.hint,
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: _search.clear,
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_filtered.length} kết quả',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _filtered.isEmpty
                  ? const Center(child: Text('Không tìm thấy địa chỉ phù hợp'))
                  : ListView.separated(
                      itemCount: _filtered.length,
                      separatorBuilder: (_, __) => const Divider(),
                      itemBuilder: (context, index) {
                        final item = _filtered[index];
                        return ListTile(
                          leading: const Icon(
                            Icons.location_on_outlined,
                            color: AppColors.primary,
                          ),
                          title: Text(item['name'] as String),
                          onTap: () => Navigator.pop(context, item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
