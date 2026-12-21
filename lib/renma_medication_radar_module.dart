// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

/// RENMA HEALTH — Phase 3: Live Medication Radar (ڕاداری دەرمان)
/// 1) RenmaMedicationRadarSync: auto-syncs pharmacy stock & prices + GPS setup
/// 2) RenmaMedicationRadarScreen: 1-click patient search across nearby pharmacies

class _RadarColors {
  static const Color navy = Color(0xFF071F73);
  static const Color navyLight = Color(0xFF0E52D9);
  static const Color teal = Color(0xFF0D534D);
  static const Color green = Color(0xFF079447);
  static const Color greenBg = Color(0xFFECFDF3);
  static const Color amber = Color(0xFFB45309);
  static const Color amberBg = Color(0xFFFFFBEB);
  static const Color surface = Color(0xFFF4F6FA);
  static const Color border = Color(0xFFDCE6F3);
  static const Color ink = Color(0xFF111827);
  static const Color muted = Color(0xFF64748B);
}

const Map<String, List<String>> _kRadarCities = {
  'هەولێر': [
    'ناوەندی هەولێر',
    'سۆران',
    'ڕواندز',
    'شەقڵاوە',
    'کۆیە',
    'خەبات',
    'مێرگەسۆر',
  ],
  'سلێمانی': [
    'ناوەندی سلێمانی',
    'ڕانیە',
    'قەڵادزێ',
    'دەربەندیخان',
    'کەلار',
    'چەمچەماڵ',
    'دوکان',
  ],
  'دهۆک': [
    'ناوەندی دهۆک',
    'زاخۆ',
    'ئامێدی',
    'شێخان',
    'ئاکرێ',
    'بەردەڕەش',
    'سێمێل',
  ],
  'کەرکووک': ['ناوەندی کەرکووک', 'حەویجە', 'داقووق', 'دوبز'],
  'هەڵەبجە': ['ناوەندی هەڵەبجە', 'شارەزوور', 'پێنجوێن', 'سەیدسادق', 'خورماڵ'],
};

String _rTr(BuildContext context, String ku, String ar, String en) {
  try {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  } catch (_) {
    return ku;
  }
}

TextDirection _rDir(BuildContext context) {
  try {
    return RenmaLanguageScope.read(context).textDirection;
  } catch (_) {
    return TextDirection.rtl;
  }
}

String _formatMoney(int value, String currency) {
  final neg = value < 0;
  final raw = value.abs().toString();
  final buf = StringBuffer();
  for (int i = 0; i < raw.length; i++) {
    if (i > 0 && (raw.length - i) % 3 == 0) buf.write(',');
    buf.write(raw[i]);
  }
  return '${neg ? '-' : ''}${buf.toString()} $currency';
}

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const double r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180.0;
  final dLon = (lon2 - lon1) * math.pi / 180.0;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180.0) *
          math.cos(lat2 * math.pi / 180.0) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return r * c;
}

class RenmaRadarInventoryItem {
  const RenmaRadarInventoryItem({
    required this.packageId,
    required this.tradeName,
    required this.genericName,
    required this.strength,
    required this.packageName,
    required this.availablePackages,
    required this.sellingPriceMinor,
    required this.nextExpiryDate,
    required this.isExpired,
  });

  final String packageId;
  final String tradeName;
  final String genericName;
  final String strength;
  final String packageName;
  final int availablePackages;
  final int sellingPriceMinor;
  final String nextExpiryDate;
  final bool isExpired;
}

// ============================================================================
// 1. PHARMACY-SIDE RADAR SYNC & LOCATION/GPS CONFIGURATION
// ============================================================================
class RenmaMedicationRadarSync {
  static const String profilesTable = 'renma_pharmacy_radar_profiles';
  static const String listingsTable = 'renma_medication_radar_listings';

  /// Silently syncs a pharmacy's live in-stock, non-expired inventory & prices
  /// to the public Medication Radar index. Never throws into UI callers.
  static Future<void> syncInventory({
    required String pharmacyId,
    required String pharmacyName,
    required String currency,
    required List<RenmaRadarInventoryItem> items,
  }) async {
    final pid = pharmacyId.trim();
    if (pid.isEmpty) return;
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;

    try {
      final existingProfile = await client
          .from(profilesTable)
          .select('pharmacy_id, radar_enabled')
          .eq('pharmacy_id', pid)
          .maybeSingle();

      if (existingProfile == null) {
        await client.from(profilesTable).insert({
          'pharmacy_id': pid,
          'pharmacy_name': pharmacyName.trim().isEmpty
              ? 'دەرمانخانەی RENMA'
              : pharmacyName.trim(),
          'currency': currency.trim().isEmpty ? 'IQD' : currency.trim(),
          'radar_enabled': true,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      } else {
        await client.from(profilesTable).update({
          if (pharmacyName.trim().isNotEmpty)
            'pharmacy_name': pharmacyName.trim(),
          if (currency.trim().isNotEmpty) 'currency': currency.trim(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('pharmacy_id', pid);

        if (existingProfile['radar_enabled'] == false) {
          return;
        }
      }

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final payload = <Map<String, dynamic>>[];

      for (final item in items) {
        if (item.packageId.trim().isEmpty || item.tradeName.trim().isEmpty) {
          continue;
        }
        final effectiveQty = item.isExpired ? 0 : math.max(0, item.availablePackages);
        payload.add({
          'pharmacy_id': pid,
          'package_id': item.packageId.trim(),
          'trade_name': item.tradeName.trim(),
          'generic_name': item.genericName.trim(),
          'strength': item.strength.trim(),
          'package_name': item.packageName.trim(),
          'available_packages': effectiveQty,
          'selling_price_minor': math.max(0, item.sellingPriceMinor),
          'next_expiry_date': item.nextExpiryDate.trim(),
          'updated_at': nowIso,
        });
      }

      if (payload.isNotEmpty) {
        await client
            .from(listingsTable)
            .upsert(payload, onConflict: 'pharmacy_id,package_id');
      }
    } catch (e) {
      // Safe no-op if SQL script hasn't been executed yet or user is offline.
      debugPrint('RENMA Radar sync skipped: $e');
    }
  }

  /// Opens a clean dialog inside Pharmacy Inventory so the owner/staff can set
  /// their Governorate, District, Address, Phone, GPS pin, and Radar ON/OFF.
  static Future<void> showPharmacyLocationDialog(
    BuildContext context, {
    required String pharmacyId,
    required String pharmacyName,
    String currency = 'IQD',
    VoidCallback? onSaved,
  }) async {
    final client = Supabase.instance.client;
    Map<String, dynamic>? existing;
    try {
      existing = await client
          .from(profilesTable)
          .select()
          .eq('pharmacy_id', pharmacyId)
          .maybeSingle();
    } catch (_) {}

    if (!context.mounted) return;

    final nameCtrl = TextEditingController(
      text: (existing?['pharmacy_name'] ?? pharmacyName).toString(),
    );
    final phoneCtrl = TextEditingController(
      text: (existing?['phone'] ?? '').toString(),
    );
    final addressCtrl = TextEditingController(
      text: (existing?['address'] ?? '').toString(),
    );

    String selectedCity =
        _kRadarCities.containsKey((existing?['city'] ?? '').toString())
            ? existing!['city'].toString()
            : 'هەولێر';
    final distList = _kRadarCities[selectedCity]!;
    String selectedDistrict =
        distList.contains((existing?['district'] ?? '').toString())
            ? existing!['district'].toString()
            : distList.first;

    double? lat = existing?['latitude'] is num
        ? (existing!['latitude'] as num).toDouble()
        : null;
    double? lng = existing?['longitude'] is num
        ? (existing!['longitude'] as num).toDouble()
        : null;
    bool radarEnabled = existing == null ? true : existing['radar_enabled'] != false;
    bool gettingGps = false;
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: _rDir(context),
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(Icons.radar_rounded,
                      color: _RadarColors.green, size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _rTr(
                        context,
                        'ڕێکخستنی ڕاداری دەرمان و GPS',
                        'إعدادات رادار الأدوية و GPS',
                        'Medication Radar & GPS Settings',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: _RadarColors.navy,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: radarEnabled,
                        activeColor: _RadarColors.green,
                        onChanged: saving
                            ? null
                            : (v) => setDialogState(() => radarEnabled = v),
                        title: Text(
                          _rTr(
                            context,
                            'دەرکەوتنی دەرمانخانە لە ڕاداری نەخۆشەکاندا',
                            'ظهور الصيدلية في رادار المرضى',
                            'Show pharmacy in Patient Medication Radar',
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: nameCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _rTr(context, 'ناوی دەرمانخانە',
                              'اسم الصيدلية', 'Pharmacy Name'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: selectedCity,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _rTr(
                                    context, 'پارێزگا', 'المحافظة', 'City'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                isDense: true,
                              ),
                              items: _kRadarCities.keys
                                  .map((c) => DropdownMenuItem(
                                      value: c, child: Text(c)))
                                  .toList(),
                              onChanged: saving
                                  ? null
                                  : (c) {
                                      if (c != null) {
                                        setDialogState(() {
                                          selectedCity = c;
                                          selectedDistrict =
                                              _kRadarCities[c]!.first;
                                        });
                                      }
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('radar_dist_$selectedCity'),
                              value: selectedDistrict,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _rTr(context, 'قەزا / ناوچە',
                                    'القضاء / المنطقة', 'District'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12)),
                                isDense: true,
                              ),
                              items: _kRadarCities[selectedCity]!
                                  .map((d) => DropdownMenuItem(
                                      value: d, child: Text(d)))
                                  .toList(),
                              onChanged: saving
                                  ? null
                                  : (d) {
                                      if (d != null) {
                                        setDialogState(
                                            () => selectedDistrict = d);
                                      }
                                    },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: addressCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _rTr(context, 'ناونیشانی وردی دەرمانخانە',
                              'عنوان الصيدلية التفصيلي', 'Detailed Address'),
                          prefixIcon: const Icon(Icons.place_outlined),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneCtrl,
                        enabled: !saving,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: _rTr(context, 'ژمارەی تەلەفۆنی دەرمانخانە',
                              'رقم هاتف الصيدلية', 'Pharmacy Phone'),
                          prefixIcon: const Icon(Icons.phone_outlined),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: lat != null
                              ? _RadarColors.greenBg
                              : const Color(0xFFF6F9FE),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: lat != null
                                ? _RadarColors.green.withValues(alpha: 0.45)
                                : _RadarColors.border,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              lat != null && lng != null
                                  ? '${_rTr(context, 'شوێنی GPS دیاریکراوە ✓', 'تم تحديد موقع GPS ✓', 'GPS Captured ✓')} (${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)})'
                                  : _rTr(
                                      context,
                                      'لەناو دەرمانخانەکەت دوگمەی خوارەوە دابگرە تا نەخۆشە نزیکەکان بە GPS بتدۆزنەوە.',
                                      'اضغط الزر وأنت في الصيدلية ليصل إليك المرضى عبر GPS.',
                                      'Capture GPS at your pharmacy so nearby patients can navigate directly.',
                                    ),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton.icon(
                              onPressed: gettingGps || saving
                                  ? null
                                  : () async {
                                      setDialogState(() => gettingGps = true);
                                      try {
                                        var perm =
                                            await Geolocator.checkPermission();
                                        if (perm == LocationPermission.denied) {
                                          perm = await Geolocator
                                              .requestPermission();
                                        }
                                        if (perm ==
                                                LocationPermission.denied ||
                                            perm ==
                                                LocationPermission
                                                    .deniedForever) {
                                          throw StateError('Permission denied');
                                        }
                                        final pos =
                                            await Geolocator.getCurrentPosition(
                                          locationSettings:
                                              const LocationSettings(
                                            accuracy: LocationAccuracy.high,
                                          ),
                                        );
                                        if (dialogCtx.mounted) {
                                          setDialogState(() {
                                            lat = pos.latitude;
                                            lng = pos.longitude;
                                          });
                                        }
                                      } catch (e) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(SnackBar(
                                            content: Text('GPS: $e'),
                                            backgroundColor: Colors.orange,
                                          ));
                                        }
                                      } finally {
                                        if (dialogCtx.mounted) {
                                          setDialogState(
                                              () => gettingGps = false);
                                        }
                                      }
                                    },
                              icon: gettingGps
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Icon(Icons.my_location_rounded),
                              label: Text(_rTr(
                                context,
                                'دیاریکردنی شوێنی GPS ـی دەرمانخانە',
                                'تحديد موقع GPS للصيدلية',
                                'Capture Pharmacy GPS',
                              )),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_rTr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _RadarColors.green,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            await client.from(profilesTable).upsert({
                              'pharmacy_id': pharmacyId,
                              'pharmacy_name': nameCtrl.text.trim().isEmpty
                                  ? pharmacyName
                                  : nameCtrl.text.trim(),
                              'city': selectedCity,
                              'district': selectedDistrict,
                              'address': addressCtrl.text.trim(),
                              'phone': phoneCtrl.text.trim(),
                              'latitude': lat,
                              'longitude': lng,
                              'currency': currency,
                              'radar_enabled': radarEnabled,
                              'updated_at':
                                  DateTime.now().toUtc().toIso8601String(),
                            }, onConflict: 'pharmacy_id');

                            onSaved?.call();
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(_rTr(
                                    context,
                                    'زانیارییەکانی ڕادار و GPSـی دەرمانخانە خەزن کران ✓',
                                    'تم حفظ إعدادات الرادار و GPS بنجاح ✓',
                                    'Pharmacy Radar & GPS settings saved ✓',
                                  )),
                                  backgroundColor: _RadarColors.green,
                                ),
                              );
                            }
                          } catch (e) {
                            if (dialogCtx.mounted) {
                              setDialogState(() => saving = false);
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    '${_rTr(context, 'تکایە سەرەتا SQLـی ڕادار ڕەن بکە', 'يرجى تشغيل ملف SQL أولاً', 'Please run Radar SQL first')}: $e',
                                  ),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            }
                          }
                        },
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(_rTr(context, 'پاشەکەوتکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      addressCtrl.dispose();
    }
  }
}

// ============================================================================
// 2. PATIENT MEDICATION RADAR SCREEN (ڕاداری دەرمان بۆ نەخۆش)
// ============================================================================
class _RadarPharmacyMatch {
  const _RadarPharmacyMatch({
    required this.pharmacyId,
    required this.pharmacyName,
    required this.city,
    required this.district,
    required this.address,
    required this.phone,
    required this.currency,
    required this.latitude,
    required this.longitude,
    required this.distanceKm,
    required this.matchedQueriesCount,
    required this.totalQueriesCount,
    required this.matchedItems,
    required this.estimatedTotal,
  });

  final String pharmacyId;
  final String pharmacyName;
  final String city;
  final String district;
  final String address;
  final String phone;
  final String currency;
  final double? latitude;
  final double? longitude;
  final double? distanceKm;
  final int matchedQueriesCount;
  final int totalQueriesCount;
  final List<Map<String, dynamic>> matchedItems;
  final int estimatedTotal;
}

class RenmaMedicationRadarScreen extends StatefulWidget {
  const RenmaMedicationRadarScreen({
    super.key,
    required this.patientPhone,
    this.initialQuery = '',
  });

  final String patientPhone;
  final String initialQuery;

  @override
  State<RenmaMedicationRadarScreen> createState() =>
      _RenmaMedicationRadarScreenState();
}

class _RenmaMedicationRadarScreenState
    extends State<RenmaMedicationRadarScreen> {
  final TextEditingController _queryCtrl = TextEditingController();
  final SupabaseClient _client = Supabase.instance.client;

  String _selectedCity = 'all';
  bool _loading = true;
  bool _gettingGps = false;
  bool _isLivePosFeed = false;
  String? _loadError;

  double? _userLat;
  double? _userLng;

  List<Map<String, dynamic>> _pharmacyProfiles = [];
  List<Map<String, dynamic>> _allListings = [];
  List<String> _myPrescriptions = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.trim().isNotEmpty) {
      _queryCtrl.text = widget.initialQuery.trim();
    }
    _queryCtrl.addListener(() {
      if (mounted) setState(() {});
    });
    _loadRadarData();
    _loadMyPrescriptions();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMyPrescriptions() async {
    final phone = widget.patientPhone.trim();
    if (phone.isEmpty) return;
    final found = <String>[];
    try {
      final rows = await _client
          .from('patient_records')
          .select('medications')
          .eq('patient_phone', phone)
          .order('created_at', ascending: false)
          .limit(10);
      for (final r in rows) {
        final m = (r['medications'] ?? '').toString().trim();
        if (m.isNotEmpty && !found.contains(m)) found.add(m);
      }
    } catch (_) {}
    try {
      final hist = await _client.rpc(
        'get_patient_doctor_history',
        params: {'p_phone': phone},
      );
      if (hist is List) {
        for (final item in hist.whereType<Map>()) {
          final m = (item['medications'] ?? '').toString().trim();
          if (m.isNotEmpty && !found.contains(m)) found.add(m);
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _myPrescriptions = found);
    }
  }

  Future<void> _loadRadarData() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }

    // 1. Primary: Real-time live POS stock RPC (renma_live_medication_radar_v1)
    try {
      final rpcRes = await _client.rpc(
        'renma_live_medication_radar_v1',
        params: {'p_city': null},
      );
      if (rpcRes is List) {
        final profilesById = <String, Map<String, dynamic>>{};
        final listings = <Map<String, dynamic>>[];

        for (final raw in rpcRes.whereType<Map>()) {
          final row = Map<String, dynamic>.from(raw);
          final pid = (row['pharmacy_id'] ?? '').toString().trim();
          final pkgId = (row['package_id'] ?? '').toString().trim();
          if (pid.isEmpty || pkgId.isEmpty) continue;

          profilesById.putIfAbsent(
            pid,
            () => <String, dynamic>{
              'pharmacy_id': pid,
              'pharmacy_name': (row['pharmacy_name'] ?? 'دەرمانخانە').toString(),
              'city': (row['city'] ?? 'هەولێر').toString(),
              'district': (row['district'] ?? '').toString(),
              'address': (row['address'] ?? '').toString(),
              'phone': (row['phone'] ?? '').toString(),
              'latitude': row['latitude'],
              'longitude': row['longitude'],
              'currency': (row['currency'] ?? 'IQD').toString(),
              'radar_enabled': true,
            },
          );

          listings.add(<String, dynamic>{
            'id': '${pid}_$pkgId',
            'pharmacy_id': pid,
            'package_id': pkgId,
            'trade_name': (row['trade_name'] ?? '').toString(),
            'generic_name': (row['generic_name'] ?? '').toString(),
            'strength': (row['strength'] ?? '').toString(),
            'package_name': (row['package_name'] ?? '').toString(),
            'available_packages': row['available_packages'] ?? 0,
            'selling_price_minor': row['selling_price_minor'] ?? 0,
            'next_expiry_date': (row['next_expiry_date'] ?? '').toString(),
          });
        }

        if (!mounted) return;
        setState(() {
          _pharmacyProfiles = profilesById.values.toList(growable: false);
          _allListings = listings;
          _isLivePosFeed = true;
          _loading = false;
        });
        return;
      }
    } catch (_) {
      // Fallback to synced tables below if v2 RPC is not installed yet
    }

    // 2. Fallback: Read synced radar tables directly
    try {
      final results = await Future.wait<dynamic>([
        _client
            .from(RenmaMedicationRadarSync.profilesTable)
            .select()
            .eq('radar_enabled', true),
        _client
            .from(RenmaMedicationRadarSync.listingsTable)
            .select()
            .gt('available_packages', 0)
            .limit(1500),
      ]);
      if (!mounted) return;
      setState(() {
        _pharmacyProfiles = List<Map<String, dynamic>>.from(results[0] as List);
        _allListings = List<Map<String, dynamic>>.from(results[1] as List);
        _isLivePosFeed = false;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _isLivePosFeed = false;
        _loadError = e.toString();
      });
    }
  }

  Future<void> _captureMyLocation() async {
    if (_gettingGps) return;
    setState(() => _gettingGps = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        throw StateError('Location permission denied');
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
        ),
      );
      if (mounted) {
        setState(() {
          _userLat = pos.latitude;
          _userLng = pos.longitude;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_rTr(
            context,
            'شوێنی تۆ دیاریکرا — دەرمانخانەکان بەپێی نزیکترین دووری ڕیزکران ✓',
            'تم تحديد موقعك — تم ترتيب الصيدليات حسب الأقرب ✓',
            'Your location captured — sorted by nearest pharmacy ✓',
          )),
          backgroundColor: _RadarColors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('GPS: $e'),
          backgroundColor: Colors.orange,
        ));
      }
    } finally {
      if (mounted) setState(() => _gettingGps = false);
    }
  }

  List<String> _extractSearchTokens(String raw) {
    final cleaned = raw
        .replaceAll('،', ',')
        .replaceAll('؛', ',')
        .replaceAll('+', ',')
        .replaceAll('\n', ',');
    final parts = cleaned
        .split(',')
        .map((s) => s
            .replaceAll(RegExp(r'^\s*\d+[\.\)\-]\s*'), '')
            .trim()
            .toLowerCase())
        .where((s) => s.length >= 2)
        .toList();
    return parts.toSet().toList();
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? 0;
  }

  double? _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse((v ?? '').toString());
  }

  List<_RadarPharmacyMatch> _computeMatches() {
    final tokens = _extractSearchTokens(_queryCtrl.text);
    final profileMap = <String, Map<String, dynamic>>{
      for (final p in _pharmacyProfiles)
        (p['pharmacy_id'] ?? '').toString(): p,
    };

    final byPharmacy = <String, List<Map<String, dynamic>>>{};
    for (final l in _allListings) {
      final pid = (l['pharmacy_id'] ?? '').toString();
      if (!profileMap.containsKey(pid)) continue;
      final city = (profileMap[pid]!['city'] ?? '').toString();
      if (_selectedCity != 'all' && city != _selectedCity) continue;
      byPharmacy.putIfAbsent(pid, () => []).add(l);
    }

    final results = <_RadarPharmacyMatch>[];
    for (final entry in byPharmacy.entries) {
      final pid = entry.key;
      final profile = profileMap[pid]!;
      final stock = entry.value;

      final List<Map<String, dynamic>> matchedItems = [];
      int matchedTokens = 0;

      if (tokens.isEmpty) {
        matchedItems.addAll(stock.take(5));
      } else {
        for (final token in tokens) {
          // Try exact phrase match first, then first word match (e.g., "Amoxicillin 500mg" -> "amoxicillin")
          final firstWord = token.split(RegExp(r'\s+')).first;
          Map<String, dynamic>? bestMatch;
          for (final item in stock) {
            final hay =
                '${item['trade_name'] ?? ''} ${item['generic_name'] ?? ''} ${item['strength'] ?? ''}'
                    .toLowerCase();
            if (hay.contains(token)) {
              bestMatch = item;
              break;
            }
          }
          if (bestMatch == null && firstWord.length >= 3) {
            for (final item in stock) {
              final hay =
                  '${item['trade_name'] ?? ''} ${item['generic_name'] ?? ''}'
                      .toLowerCase();
              if (hay.contains(firstWord)) {
                bestMatch = item;
                break;
              }
            }
          }
          if (bestMatch != null) {
            matchedTokens++;
            if (!matchedItems.any((x) => x['id'] == bestMatch!['id'])) {
              matchedItems.add(bestMatch);
            }
          }
        }
        if (matchedTokens == 0) continue;
      }

      final pLat = _asDouble(profile['latitude']);
      final pLng = _asDouble(profile['longitude']);
      final dist = (_userLat != null &&
              _userLng != null &&
              pLat != null &&
              pLng != null)
          ? _haversineKm(_userLat!, _userLng!, pLat, pLng)
          : null;

      final totalCost = matchedItems.fold<int>(
        0,
        (sum, item) => sum + _asInt(item['selling_price_minor']),
      );

      results.add(_RadarPharmacyMatch(
        pharmacyId: pid,
        pharmacyName: (profile['pharmacy_name'] ?? 'دەرمانخانە').toString(),
        city: (profile['city'] ?? '').toString(),
        district: (profile['district'] ?? '').toString(),
        address: (profile['address'] ?? '').toString(),
        phone: (profile['phone'] ?? '').toString(),
        currency: (profile['currency'] ?? 'IQD').toString(),
        latitude: pLat,
        longitude: pLng,
        distanceKm: dist,
        matchedQueriesCount: tokens.isEmpty ? stock.length : matchedTokens,
        totalQueriesCount: tokens.length,
        matchedItems: matchedItems,
        estimatedTotal: totalCost,
      ));
    }

    // Sort: 1) Most matched prescription items, 2) Closest GPS distance, 3) Lowest total price
    results.sort((a, b) {
      if (tokens.isNotEmpty) {
        final byMatch = b.matchedQueriesCount.compareTo(a.matchedQueriesCount);
        if (byMatch != 0) return byMatch;
      }
      if (a.distanceKm != null && b.distanceKm != null) {
        final byDist = a.distanceKm!.compareTo(b.distanceKm!);
        if (byDist != 0) return byDist;
      } else if (a.distanceKm != null) {
        return -1;
      } else if (b.distanceKm != null) {
        return 1;
      }
      if (a.estimatedTotal > 0 && b.estimatedTotal > 0) {
        return a.estimatedTotal.compareTo(b.estimatedTotal);
      }
      return a.pharmacyName.compareTo(b.pharmacyName);
    });

    return results;
  }

  void _openExternalUrl(String url) {
    if (kIsWeb) {
      html.window.open(url, '_blank');
    }
  }

  @override
  Widget build(BuildContext context) {
    final matches = _computeMatches();
    final tokens = _extractSearchTokens(_queryCtrl.text);

    return Directionality(
      textDirection: _rDir(context),
      child: Scaffold(
        backgroundColor: _RadarColors.surface,
        appBar: AppBar(
          backgroundColor: _RadarColors.teal,
          foregroundColor: Colors.white,
          title: Text(
            _rTr(
              context,
              'ڕاداری دەرمان — دەرمانخانە نزیکەکان',
              'رادار الأدوية — أقرب الصيدليات',
              'Live Medication Radar',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          actions: [
            IconButton(
              tooltip: _rTr(context, 'نوێکردنەوە', 'تحديث', 'Refresh'),
              onPressed: _loadRadarData,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Hero Search Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _RadarColors.teal, width: 1.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D0D534D),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: _RadarColors.greenBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.radar_rounded,
                                  color: _RadarColors.green, size: 26),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _rTr(
                                      context,
                                      'لە کام دەرمانخانەی نزیکم دەرمانەکانم هەیە؟',
                                      'في أي صيدلية قريبة تتوفر أدويتي؟',
                                      'Which nearby pharmacy has my medicines?',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: _RadarColors.navy,
                                    ),
                                  ),
                                  Text(
                                    _rTr(
                                      context,
                                      'ناوی یەک دەرمان یان هەموو ڕەچەتەکەت بنووسە (بە کۆما جیایان بکەرەوە)',
                                      'أدخل اسم دواء واحد أو كل أدوية الوصفة (افصل بينها بفاصلة)',
                                      'Type one medicine or your full prescription (comma-separated)',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: _RadarColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _queryCtrl,
                          minLines: 1,
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText: _rTr(
                              context,
                              'بۆ نموونە: Augmentin, Paracetamol, Vitamin D',
                              'مثال: Augmentin, Paracetamol, Vitamin D',
                              'e.g. Augmentin, Paracetamol, Vitamin D',
                            ),
                            prefixIcon: const Icon(Icons.search_rounded,
                                color: _RadarColors.teal),
                            suffixIcon: _queryCtrl.text.isEmpty
                                ? null
                                : IconButton(
                                    onPressed: () => _queryCtrl.clear(),
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed:
                                  _gettingGps ? null : _captureMyLocation,
                              style: FilledButton.styleFrom(
                                backgroundColor: _userLat != null
                                    ? _RadarColors.green
                                    : _RadarColors.navy,
                              ),
                              icon: _gettingGps
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.my_location_rounded,
                                      size: 18),
                              label: Text(
                                _userLat != null
                                    ? _rTr(context, 'GPS چالاکە ✓',
                                        'GPS مفعّل ✓', 'GPS Active ✓')
                                    : _rTr(context, 'نزیکترین بە GPS',
                                        'الأقرب عبر GPS', 'Nearest via GPS'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 13),
                              ),
                            ),
                            ChoiceChip(
                              selected: _selectedCity == 'all',
                              selectedColor: _RadarColors.teal,
                              label: Text(
                                _rTr(context, 'هەموو شارەکان', 'كل المدن',
                                    'All cities'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: _selectedCity == 'all'
                                      ? Colors.white
                                      : _RadarColors.ink,
                                ),
                              ),
                              onSelected: (_) =>
                                  setState(() => _selectedCity = 'all'),
                            ),
                            ..._kRadarCities.keys.map((city) {
                              final sel = _selectedCity == city;
                              return ChoiceChip(
                                selected: sel,
                                selectedColor: _RadarColors.teal,
                                label: Text(
                                  city,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: sel
                                        ? Colors.white
                                        : _RadarColors.ink,
                                  ),
                                ),
                                onSelected: (_) =>
                                    setState(() => _selectedCity = city),
                              );
                            }),
                          ],
                        ),
                        if (_myPrescriptions.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          const SizedBox(height: 10),
                          Text(
                            _rTr(
                              context,
                              'گەڕانی یەک کلیک لەسەر ڕەچەتە تۆمارکراوەکانت:',
                              'بحث بنقرة واحدة من وصفاتك المسجلة:',
                              '1-Click search from your saved prescriptions:',
                            ),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: _RadarColors.teal,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _myPrescriptions.take(5).map((rx) {
                              return ActionChip(
                                avatar: const Icon(Icons.medication_rounded,
                                    size: 16, color: _RadarColors.teal),
                                label: Text(
                                  rx.length > 42
                                      ? '${rx.substring(0, 42)}...'
                                      : rx,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12),
                                ),
                                onPressed: () {
                                  _queryCtrl.text = rx;
                                },
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (_loadError != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.redAccent),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _rTr(
                              context,
                              'تکایە سەرەتا فایلی renma_medication_radar_live_v2.sql لە Supabase ڕەن بکە.',
                              'يرجى تشغيل renma_medication_radar_live_v2.sql في Supabase أولاً.',
                              'Please run renma_medication_radar_live_v2.sql in Supabase first.',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(_loadError!,
                              style: const TextStyle(fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (matches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _RadarColors.border),
                      ),
                      child: Column(
                        children: [
                          const Icon(Icons.local_pharmacy_outlined,
                              size: 52, color: _RadarColors.teal),
                          const SizedBox(height: 10),
                          Text(
                            tokens.isEmpty
                                ? _rTr(
                                    context,
                                    'هێشتا هیچ دەرمانخانەیەک ستۆکی خۆی لە ڕاداردا بڵاو نەکردووەتەوە',
                                    'لم تقم أي صيدلية بنشر مخزونها في الرادار بعد',
                                    'No pharmacies have synced stock to Radar yet',
                                  )
                                : _rTr(
                                    context,
                                    'هیچ دەرمانخانەیەکی نزیک بەم ناوە نەدۆزرایەوە',
                                    'لم يتم العثور على صيدلية قريبة بهذا الدواء',
                                    'No matching pharmacy found for this medicine',
                                  ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              color: _RadarColors.navy,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _rTr(
                              context,
                              'هەر کە دەرمانخانەیەک پەڕەی کۆگای خۆی بکاتەوە، دەرمانە بەردەستەکانی ئۆتۆماتیکی لێرە دەردەکەون.',
                              'بمجرد فتح الصيدلية لصفحة المخزون ستظهر الأدوية المتوفرة هنا تلقائياً.',
                              'As soon as a pharmacy opens its Warehouse page, in-stock items appear here automatically.',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: _RadarColors.muted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _rTr(
                              context,
                              '${matches.length} دەرمانخانەی بەردەست دۆزرایەوە',
                              'تم العثور على ${matches.length} صيدلية متوفرة',
                              '${matches.length} pharmacies found',
                            ),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: _RadarColors.navy,
                            ),
                          ),
                          if (_isLivePosFeed)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 9, vertical: 3),
                              decoration: BoxDecoration(
                                color: _RadarColors.greenBg,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                    color: _RadarColors.green
                                        .withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                _rTr(context, 'زیندوو لە کۆگای POS ✓',
                                    'مباشر من مخزون POS ✓', 'Live POS Stock ✓'),
                                style: const TextStyle(
                                  color: _RadarColors.green,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    ...matches.map(_buildPharmacyResultCard),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPharmacyResultCard(_RadarPharmacyMatch m) {
    final fullMatch =
        m.totalQueriesCount > 0 && m.matchedQueriesCount == m.totalQueriesCount;
    final hasGps = m.latitude != null && m.longitude != null;
    final mapsQuery = hasGps
        ? '${m.latitude},${m.longitude}'
        : '${m.pharmacyName} ${m.address} ${m.city}'.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: fullMatch ? _RadarColors.green : _RadarColors.navy,
          width: fullMatch ? 2.0 : 1.4,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A071F73),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor:
                    fullMatch ? _RadarColors.green : _RadarColors.navy,
                child: const Icon(Icons.local_pharmacy_rounded,
                    color: Colors.white, size: 25),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.pharmacyName,
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w900,
                        color: _RadarColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (m.city.isNotEmpty) m.city,
                        if (m.district.isNotEmpty) m.district,
                        if (m.address.isNotEmpty) m.address,
                      ].join(' • '),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: _RadarColors.muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (m.totalQueriesCount > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: fullMatch
                            ? _RadarColors.greenBg
                            : _RadarColors.amberBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: fullMatch
                              ? _RadarColors.green
                              : _RadarColors.amber,
                        ),
                      ),
                      child: Text(
                        _rTr(
                          context,
                          '${m.matchedQueriesCount} لە ${m.totalQueriesCount} بەردەستە${fullMatch ? ' ✓' : ''}',
                          '${m.matchedQueriesCount} من ${m.totalQueriesCount} متوفر${fullMatch ? ' ✓' : ''}',
                          '${m.matchedQueriesCount}/${m.totalQueriesCount} available${fullMatch ? ' ✓' : ''}',
                        ),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          color: fullMatch
                              ? _RadarColors.green
                              : _RadarColors.amber,
                        ),
                      ),
                    ),
                  if (m.distanceKm != null) ...[
                    const SizedBox(height: 5),
                    Text(
                      '${m.distanceKm!.toStringAsFixed(1)} ${_rTr(context, 'کم', 'كم', 'km')}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: _RadarColors.navyLight,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _RadarColors.border),
          const SizedBox(height: 10),
          ...m.matchedItems.map((item) {
            final trade = (item['trade_name'] ?? '').toString();
            final generic = (item['generic_name'] ?? '').toString();
            final strength = (item['strength'] ?? '').toString();
            final qty = _asInt(item['available_packages']);
            final price = _asInt(item['selling_price_minor']);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(Icons.check_circle_rounded,
                      size: 16, color: _RadarColors.green),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '$trade${strength.isNotEmpty ? ' ($strength)' : ''}${generic.isNotEmpty ? ' — $generic' : ''}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: _RadarColors.ink,
                      ),
                    ),
                  ),
                  Text(
                    price > 0
                        ? _formatMoney(price, m.currency)
                        : '$qty ${_rTr(context, 'پاکەت', 'علبة', 'pkg')}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: _RadarColors.navy,
                    ),
                  ),
                ],
              ),
            );
          }),
          if (m.estimatedTotal > 0 && m.totalQueriesCount > 0) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5FB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _rTr(context, 'کۆی نرخی خەمڵێنراو:', 'السعر التقديري:',
                        'Estimated Total:'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  Text(
                    _formatMoney(m.estimatedTotal, m.currency),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                      color: _RadarColors.green,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (m.phone.isNotEmpty)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _RadarColors.green,
                  ),
                  onPressed: () => _openExternalUrl('tel:${m.phone}'),
                  icon: const Icon(Icons.call_rounded, size: 17),
                  label: Text(
                    '${_rTr(context, 'پەیوەندی', 'اتصال', 'Call')} (${m.phone})',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              if (mapsQuery.isNotEmpty)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _RadarColors.navy,
                    side: const BorderSide(color: _RadarColors.navy, width: 1.3),
                  ),
                  onPressed: () => _openExternalUrl(
                    'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(mapsQuery)}',
                  ),
                  icon: const Icon(Icons.directions_rounded, size: 18),
                  label: Text(
                    _rTr(context, 'نەخشەی گەیشتن (GPS)', 'خريطة الوصول',
                        'Directions (GPS)'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
