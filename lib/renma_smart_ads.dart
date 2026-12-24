// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
// RENMA HEALTH — Phase 4: Shared Smart Medical Ads Showcase & Provider Publishing
// Standalone reusable module for:
// 1. Public / Patient Main Face Showcase (RenmaPublicAdsShowcase)
// 2. Provider Publishing & Self-Management for Secretaries, Pharmacists,
//    Private Hospitals, and Doctors (RenmaSmartAdsService & RenmaProviderAdsBar)
// Requires 05_RENMA_SMART_ADS_PHASE3.sql and 06_RENMA_ALL_PROVIDERS_ADS.sql.
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;
import 'dart:ui_web' as ui_web;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

class RenmaGeoPoint {
  const RenmaGeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

class RenmaSmartAdItem {
  const RenmaSmartAdItem({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.mediaKind,
    required this.mediaUrl,
    required this.storagePath,
    required this.authorRole,
    required this.authorName,
    required this.isVerified,
    required this.isActive,
    required this.hiddenByOwner,
    required this.targetCity,
    required this.targetDistrict,
    required this.ctaType,
    required this.contactPhone,
    required this.clinicAddress,
    required this.viewsCount,
    required this.clicksCount,
    this.likesCount = 0,
    this.doctorId,
    this.submittedByProfileId,
    this.clinicLatitude,
    this.clinicLongitude,
    this.expiresAt,
    this.isSponsored = false,
    this.sponsorStatus = 'none',
    this.sponsorPlan = 'regular',
    this.sponsorPriority = 0,
    this.sponsorRequestedDays = 0,
    this.sponsorExpiresAt,
    this.sponsorNote = '',
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String mediaKind;
  final String mediaUrl;
  final String storagePath;
  final String authorRole;
  final String authorName;
  final String? doctorId;
  final String? submittedByProfileId;
  final bool isVerified;
  final bool isActive;
  final bool hiddenByOwner;
  final String targetCity;
  final String targetDistrict;
  final String ctaType;
  final String contactPhone;
  final String clinicAddress;
  final double? clinicLatitude;
  final double? clinicLongitude;
  final DateTime? expiresAt;
  final int viewsCount;
  final int clicksCount;
  final int likesCount;
  final bool isSponsored;
  final String sponsorStatus;
  final String sponsorPlan;
  final int sponsorPriority;
  final int sponsorRequestedDays;
  final DateTime? sponsorExpiresAt;
  final String sponsorNote;

  bool get isVideo => mediaKind == 'video';
  bool get isExpired =>
      expiresAt != null && expiresAt!.toUtc().isBefore(DateTime.now().toUtc());
  bool get isLiveNow => isActive && !hiddenByOwner && !isExpired;
  bool get isSponsorExpired =>
      sponsorExpiresAt != null &&
      sponsorExpiresAt!.toUtc().isBefore(DateTime.now().toUtc());
  bool get isSponsoredLive =>
      isSponsored && sponsorStatus != 'rejected' && !isSponsorExpired;
  bool get isSponsorPending => !isSponsoredLive && sponsorStatus == 'pending';
  bool get isKurdistanVip => isSponsoredLive && sponsorPlan == 'kurdistan';
  int get sponsorRemainingDays {
    if (sponsorExpiresAt == null) return 0;
    final diff = sponsorExpiresAt!.toUtc().difference(DateTime.now().toUtc());
    if (diff.isNegative) return 0;
    return (diff.inHours / 24).ceil();
  }

  static int _parseInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? 0;
  }

  static double? _parseDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '');
  }

  static RenmaSmartAdItem? tryFromMap(Map<String, dynamic> map) {
    final mediaUrl = (map['media_url'] ?? '').toString().trim();
    if (!mediaUrl.startsWith('https://')) return null;
    final mediaKind =
        (map['media_kind'] ?? 'image').toString().trim().toLowerCase();
    if (mediaKind != 'image' && mediaKind != 'video') return null;
    final category = (map['category'] ?? '').toString().trim();
    if (category != 'privateClinics' &&
        category != 'privateHospitals' &&
        category != 'pharmacies') {
      return null;
    }
    final rawDocId = (map['doctor_id'] ?? '').toString().trim();
    final rawSub = (map['submitted_by_profile_id'] ?? '').toString().trim();
    final authorName = (map['author_name'] ?? 'RENMA HEALTH').toString().trim();
    final targetCity = (map['target_city'] ?? 'all').toString().trim();
    final ctaType = (map['cta_type'] ?? 'none').toString().trim();

    return RenmaSmartAdItem(
      id: (map['id'] ?? '').toString().trim(),
      title: (map['title'] ?? '').toString().trim(),
      description: (map['description'] ?? '').toString().trim(),
      category: category,
      mediaKind: mediaKind,
      mediaUrl: mediaUrl,
      storagePath: (map['storage_path'] ?? '').toString().trim(),
      authorRole: (map['author_role'] ?? 'owner').toString().trim(),
      authorName: authorName.isEmpty ? 'RENMA HEALTH' : authorName,
      doctorId: rawDocId.isEmpty ? null : rawDocId,
      submittedByProfileId: rawSub.isEmpty ? null : rawSub,
      isVerified: map['is_verified'] != false,
      isActive: map['is_active'] == true,
      hiddenByOwner: map['hidden_by_owner'] == true,
      targetCity: targetCity.isEmpty ? 'all' : targetCity,
      targetDistrict: (map['target_district'] ?? '').toString().trim(),
      ctaType: ctaType.isEmpty ? 'none' : ctaType,
      contactPhone: (map['contact_phone'] ?? '').toString().trim(),
      clinicAddress: (map['clinic_address'] ?? '').toString().trim(),
      clinicLatitude: _parseDouble(map['clinic_latitude']),
      clinicLongitude: _parseDouble(map['clinic_longitude']),
      expiresAt: DateTime.tryParse((map['expires_at'] ?? '').toString()),
      viewsCount: _parseInt(map['views_count']),
      clicksCount: _parseInt(map['clicks_count']),
      likesCount: _parseInt(map['likes_count']),
      isSponsored: map['is_sponsored'] == true,
      sponsorStatus: (map['sponsor_status'] ?? 'none').toString().trim().isEmpty
          ? 'none'
          : (map['sponsor_status'] ?? 'none').toString().trim(),
      sponsorPlan: (map['sponsor_plan'] ?? 'regular').toString().trim().isEmpty
          ? 'regular'
          : (map['sponsor_plan'] ?? 'regular').toString().trim(),
      sponsorPriority: _parseInt(map['sponsor_priority']),
      sponsorRequestedDays: _parseInt(map['sponsor_requested_days']),
      sponsorExpiresAt:
          DateTime.tryParse((map['sponsor_expires_at'] ?? '').toString()),
      sponsorNote: (map['sponsor_note'] ?? '').toString().trim(),
    );
  }
}

class RenmaSmartAdsService {
  static const String adsBucket = 'renma-ads';
  static const String adsTable = 'renma_advertisements';
  static const int maxFileBytes = 25 * 1024 * 1024; // 25 MB

  static const Color navyBlue = Color(0xFF0F2B5B);
  static const Color medicalBlue = Color(0xFF1877F2);

  static const String sponsorPricingTable = 'renma_sponsor_pricing_settings';

  // Live Owner-Controlled Sponsor Contact, FIB Account & Pricing (IQD)
  // Default launch prices are near-free; Owner can update anytime from Owner Dashboard.
  static final ValueNotifier<int> pricingRevision = ValueNotifier<int>(0);
  static String _liveContactPhone = '07803370076';
  static String _liveFibPhone = '07803370076';
  static bool _pricingLoadedOnce = false;
  static final Map<String, Map<int, int>> _liveSponsorPricesIqd = {
    'city': {
      3: 1000,
      7: 2000,
      14: 3000,
      30: 5000,
    },
    'kurdistan': {
      3: 2000,
      7: 4000,
      14: 6000,
      30: 10000,
    },
  };

  static String get sponsorContactPhone => _liveContactPhone;
  static String get sponsorFibPhone => _liveFibPhone;
  static String get sponsorWhatsAppNumber {
    final digits = _liveContactPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '9647803370076';
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.startsWith('0') && digits.length >= 10) {
      return '964${digits.substring(1)}';
    }
    if (digits.startsWith('7') && digits.length == 10) {
      return '964$digits';
    }
    return digits;
  }

  static void _applyPricingMap(Map<String, dynamic> map) {
    int readPrice(String key, int fallback) {
      final raw = map[key];
      if (raw is int) return math.max(0, raw);
      if (raw is num) return math.max(0, raw.toInt());
      final parsed = int.tryParse(raw?.toString() ?? '');
      return parsed == null ? fallback : math.max(0, parsed);
    }

    final contact = (map['contact_phone'] ?? '').toString().trim();
    final fib = (map['fib_phone'] ?? '').toString().trim();
    if (contact.isNotEmpty) _liveContactPhone = contact;
    if (fib.isNotEmpty) {
      _liveFibPhone = fib;
    } else if (contact.isNotEmpty) {
      _liveFibPhone = contact;
    }

    _liveSponsorPricesIqd['city']![3] =
        readPrice('city_3_iqd', _liveSponsorPricesIqd['city']![3]!);
    _liveSponsorPricesIqd['city']![7] =
        readPrice('city_7_iqd', _liveSponsorPricesIqd['city']![7]!);
    _liveSponsorPricesIqd['city']![14] =
        readPrice('city_14_iqd', _liveSponsorPricesIqd['city']![14]!);
    _liveSponsorPricesIqd['city']![30] =
        readPrice('city_30_iqd', _liveSponsorPricesIqd['city']![30]!);

    _liveSponsorPricesIqd['kurdistan']![3] =
        readPrice('kurdistan_3_iqd', _liveSponsorPricesIqd['kurdistan']![3]!);
    _liveSponsorPricesIqd['kurdistan']![7] =
        readPrice('kurdistan_7_iqd', _liveSponsorPricesIqd['kurdistan']![7]!);
    _liveSponsorPricesIqd['kurdistan']![14] =
        readPrice('kurdistan_14_iqd', _liveSponsorPricesIqd['kurdistan']![14]!);
    _liveSponsorPricesIqd['kurdistan']![30] =
        readPrice('kurdistan_30_iqd', _liveSponsorPricesIqd['kurdistan']![30]!);

    pricingRevision.value = pricingRevision.value + 1;
  }

  static Future<void> loadSponsorPricing({bool force = false}) async {
    if (_pricingLoadedOnce && !force) return;
    final client = Supabase.instance.client;
    try {
      final res = await client.rpc('renma_get_sponsor_pricing_v1');
      if (res is Map) {
        _applyPricingMap(Map<String, dynamic>.from(res));
        _pricingLoadedOnce = true;
        return;
      }
    } catch (_) {
      try {
        final row = await client
            .from(sponsorPricingTable)
            .select()
            .eq('id', 1)
            .maybeSingle();
        if (row != null) {
          _applyPricingMap(Map<String, dynamic>.from(row));
          _pricingLoadedOnce = true;
        }
      } catch (_) {}
    }
  }

  static Future<void> ownerUpdateSponsorPricing({
    required String contactPhone,
    required String fibPhone,
    required int city3,
    required int city7,
    required int city14,
    required int city30,
    required int kurdistan3,
    required int kurdistan7,
    required int kurdistan14,
    required int kurdistan30,
  }) async {
    final res = await Supabase.instance.client.rpc(
      'renma_owner_update_sponsor_pricing_v1',
      params: {
        'p_contact_phone': contactPhone.trim(),
        'p_fib_phone': fibPhone.trim(),
        'p_city_3_iqd': math.max(0, city3),
        'p_city_7_iqd': math.max(0, city7),
        'p_city_14_iqd': math.max(0, city14),
        'p_city_30_iqd': math.max(0, city30),
        'p_kurdistan_3_iqd': math.max(0, kurdistan3),
        'p_kurdistan_7_iqd': math.max(0, kurdistan7),
        'p_kurdistan_14_iqd': math.max(0, kurdistan14),
        'p_kurdistan_30_iqd': math.max(0, kurdistan30),
      },
    );
    if (res is Map) {
      _applyPricingMap(Map<String, dynamic>.from(res));
      _pricingLoadedOnce = true;
    } else {
      await loadSponsorPricing(force: true);
    }
  }

  static int sponsorPriceIqd(String plan, int days) {
    final planMap =
        _liveSponsorPricesIqd[plan] ?? _liveSponsorPricesIqd['city']!;
    return planMap[days] ?? planMap[7] ?? 2000;
  }

  static String formatIqdNumber(int amount) {
    final digits = math.max(0, amount).toString();
    return digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (m) => ',',
    );
  }

  static String formatIqdPrice(BuildContext context, int amount) {
    if (amount <= 0) {
      return tr(context, 'خۆڕایی', 'مجاني', 'Free');
    }
    final formatted = formatIqdNumber(amount);
    return tr(context, '$formatted دینار', '$formatted د.ع', '$formatted IQD');
  }

  static String sponsorDurationLabel(BuildContext context, int days) {
    switch (days) {
      case 3:
        return tr(context, '٣ ڕۆژ', '٣ أيام', '3 days');
      case 7:
        return tr(context, '٧ ڕۆژ', '٧ أيام', '7 days');
      case 14:
        return tr(context, '١٤ ڕۆژ', '١٤ يوماً', '14 days');
      case 30:
        return tr(context, '٣٠ ڕۆژ', '٣٠ يوماً', '30 days');
      default:
        return tr(context, '$days ڕۆژ', '$days يوم', '$days days');
    }
  }

  static String buildSponsorWhatsAppUrl(
    BuildContext context, {
    required String authorName,
    required String adTitle,
    required String plan,
    required int days,
  }) {
    final price = formatIqdPrice(context, sponsorPriceIqd(plan, days));
    final planName = sponsorPlanLabel(context, plan);
    final duration = sponsorDurationLabel(context, days);
    final safeAuthor = authorName.trim().isEmpty ? 'RENMA HEALTH' : authorName.trim();
    final safeTitle = adTitle.trim();
    final fib = sponsorFibPhone;
    final msg = tr(
      context,
      'سڵاو، دەخوازم ڕیکلامەکەم لە ڕێنما هێڵس سپۆنسەر (VIP) بکەم:\n'
          '• ناو: $safeAuthor\n'
          '${safeTitle.isNotEmpty ? '• ڕیکلام: $safeTitle\n' : ''}'
          '• پاکێج: $planName\n'
          '• ماوە: $duration\n'
          '• نرخ: $price\n'
          '• پارەدان بە FIB: $fib',
      'مرحباً، أرغب في ترويج إعلاني (VIP) في رينما هيلث:\n'
          '• الاسم: $safeAuthor\n'
          '${safeTitle.isNotEmpty ? '• الإعلان: $safeTitle\n' : ''}'
          '• الباقة: $planName\n'
          '• المدة: $duration\n'
          '• السعر: $price\n'
          '• الدفع عبر FIB: $fib',
      'Hello, I would like to sponsor (VIP) my ad on RENMA HEALTH:\n'
          '• Name: $safeAuthor\n'
          '${safeTitle.isNotEmpty ? '• Ad: $safeTitle\n' : ''}'
          '• Package: $planName\n'
          '• Duration: $duration\n'
          '• Price: $price\n'
          '• FIB Payment: $fib',
    );
    return 'https://wa.me/$sponsorWhatsAppNumber?text=${Uri.encodeComponent(msg)}';
  }

  static Widget buildSponsorPriceContactBox(
    BuildContext context, {
    required String authorName,
    required String adTitle,
    required String plan,
    required int days,
    bool showContactButtons = true,
  }) {
    final priceText = formatIqdPrice(context, sponsorPriceIqd(plan, days));
    final phone = sponsorContactPhone;
    final fib = sponsorFibPhone;
    final sameFib = phone == fib;
    final waUrl = buildSponsorWhatsAppUrl(
      context,
      authorName: authorName,
      adTitle: adTitle,
      plan: plan,
      days: days,
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF1877F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                size: 18,
                color: Color(0xFF8A5A00),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr(context, 'نرخی پاکێجەکە:', 'سعر الباقة:', 'Package price:'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF6B4700),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF14775C),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  priceText,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFFD5E3F2)),
            ),
            child: Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF007F5F),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'FIB',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    sameFib
                        ? '${tr(context, 'حسابی FIB و واتساپ / پەیوەندی', 'حساب FIB وواتساب / اتصال', 'FIB Account & WhatsApp / Call')}: $fib'
                        : 'FIB: $fib • ${tr(context, 'پەیوەندی', 'اتصال', 'Call')}: $phone',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: navyBlue,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (showContactButtons) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF1877F2),
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                  ),
                  onPressed: () => openExternalUrl(waUrl),
                  icon: const Icon(Icons.chat_rounded, size: 15),
                  label: Text(
                    tr(context, 'نامەی واتساپ', 'رسالة واتساب', 'WhatsApp'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: navyBlue,
                    side: const BorderSide(color: navyBlue),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                  ),
                  onPressed: () => openExternalUrl('tel:$phone'),
                  icon: const Icon(Icons.call_rounded, size: 15),
                  label: Text(
                    '${tr(context, 'پەیوەندی', 'اتصال', 'Call')} • $phone',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF007F5F),
                    side: const BorderSide(color: Color(0xFF007F5F)),
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 7,
                    ),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: fib));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(tr(
                          context,
                          'ژمارەی FIB ($fib) کۆپی کرا ✓',
                          'تم نسخ رقم FIB ($fib) ✓',
                          'Copied FIB number ($fib) ✓',
                        )),
                        backgroundColor: const Color(0xFF14775C),
                        duration: const Duration(seconds: 2),
                      ));
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: Text(
                    tr(context, 'کۆپیی FIB', 'نسخ FIB', 'Copy FIB'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// Owner-only dynamic pricing editor (stored in Supabase so Owner can adjust
  /// prices from free/symbolic launch pricing up to standard rates anytime).
  static Future<bool> showOwnerSponsorPricingDialog(
    BuildContext context,
  ) async {
    await loadSponsorPricing(force: true);
    if (!context.mounted) return false;

    final contactCtrl = TextEditingController(text: sponsorContactPhone);
    final fibCtrl = TextEditingController(text: sponsorFibPhone);
    final city3Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('city', 3)}');
    final city7Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('city', 7)}');
    final city14Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('city', 14)}');
    final city30Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('city', 30)}');
    final kurd3Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('kurdistan', 3)}');
    final kurd7Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('kurdistan', 7)}');
    final kurd14Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('kurdistan', 14)}');
    final kurd30Ctrl =
        TextEditingController(text: '${sponsorPriceIqd('kurdistan', 30)}');

    bool saving = false;
    bool didSave = false;

    int parseIqd(TextEditingController c) {
      final cleaned = c.text.replaceAll(RegExp(r'[^0-9]'), '');
      return int.tryParse(cleaned) ?? 0;
    }

    Widget priceField(
      BuildContext ctx,
      String label,
      TextEditingController ctrl,
    ) {
      return SizedBox(
        width: 118,
        child: TextField(
          controller: ctrl,
          enabled: !saving,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: label,
            suffixText: tr(ctx, 'د.ع', 'د.ع', 'IQD'),
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
      );
    }

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            void applyPreset({
              required int c3,
              required int c7,
              required int c14,
              required int c30,
              required int k3,
              required int k7,
              required int k14,
              required int k30,
            }) {
              setDialogState(() {
                city3Ctrl.text = '$c3';
                city7Ctrl.text = '$c7';
                city14Ctrl.text = '$c14';
                city30Ctrl.text = '$c30';
                kurd3Ctrl.text = '$k3';
                kurd7Ctrl.text = '$k7';
                kurd14Ctrl.text = '$k14';
                kurd30Ctrl.text = '$k30';
              });
            }

            Future<void> save() async {
              if (saving) return;
              setDialogState(() => saving = true);
              try {
                await ownerUpdateSponsorPricing(
                  contactPhone: contactCtrl.text.trim().isEmpty
                      ? '07803370076'
                      : contactCtrl.text.trim(),
                  fibPhone: fibCtrl.text.trim().isEmpty
                      ? contactCtrl.text.trim()
                      : fibCtrl.text.trim(),
                  city3: parseIqd(city3Ctrl),
                  city7: parseIqd(city7Ctrl),
                  city14: parseIqd(city14Ctrl),
                  city30: parseIqd(city30Ctrl),
                  kurdistan3: parseIqd(kurd3Ctrl),
                  kurdistan7: parseIqd(kurd7Ctrl),
                  kurdistan14: parseIqd(kurd14Ctrl),
                  kurdistan30: parseIqd(kurd30Ctrl),
                );
                didSave = true;
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(tr(
                      context,
                      'نرخەکانی سپۆنسەر و ژمارەی FIB بە سەرکەوتوویی نوێکرانەوە ✓',
                      'تم تحديث أسعار الترويج ورقم FIB بنجاح ✓',
                      'Sponsor pricing & FIB number updated ✓',
                    )),
                    backgroundColor: const Color(0xFF14775C),
                  ));
                }
              } catch (e) {
                if (dialogCtx.mounted) {
                  setDialogState(() => saving = false);
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(
                      '${tr(context, 'خەزنکردن سەرکەوتوو نەبوو (دڵنیابە 09_RENMA_SPONSOR_PRICING_SETTINGS.sql ڕەن کراوە)', 'فشل الحفظ (تأكد من تشغيل ملف SQL 09)', 'Save failed (ensure SQL 09 is run)')}: $e',
                    ),
                    backgroundColor: Colors.redAccent,
                  ));
                }
              }
            }

            return Directionality(
              textDirection: RenmaLanguageScope.read(context).textDirection,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                title: Row(
                  children: [
                    const Icon(
                      Icons.price_change_rounded,
                      color: Color(0xFF14775C),
                      size: 26,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          context,
                          'دەستکاریکردنی نرخەکانی سپۆنسەر و FIB',
                          'تعديل أسعار الترويج وحساب FIB',
                          'Edit Sponsor Pricing & FIB',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                          color: navyBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 520,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F7FC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFD5E3F2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                tr(
                                  context,
                                  'قالبە خێراکان (بە یەک کلیک نرخەکان بگۆڕە، یان 0 بنووسە بۆ خۆڕایی):',
                                  'قوالب سريعة (غيّر الأسعار بنقرة واحدة، أو اكتب 0 للمجاني):',
                                  'Quick presets (1-tap pricing, or enter 0 for Free):',
                                ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: navyBlue,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 7,
                                runSpacing: 6,
                                children: [
                                  ActionChip(
                                    avatar: const Icon(
                                      Icons.card_giftcard_rounded,
                                      size: 16,
                                      color: Color(0xFF14775C),
                                    ),
                                    label: Text(
                                      tr(
                                        context,
                                        'خۆڕایی (0 دینار)',
                                        'مجاني (0 د.ع)',
                                        'Free (0 IQD)',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    onPressed: saving
                                        ? null
                                        : () => applyPreset(
                                              c3: 0,
                                              c7: 0,
                                              c14: 0,
                                              c30: 0,
                                              k3: 0,
                                              k7: 0,
                                              k14: 0,
                                              k30: 0,
                                            ),
                                  ),
                                  ActionChip(
                                    backgroundColor: const Color(0xFFE6F6F0),
                                    avatar: const Icon(
                                      Icons.rocket_launch_rounded,
                                      size: 15,
                                      color: Color(0xFF14775C),
                                    ),
                                    label: Text(
                                      tr(
                                        context,
                                        'دەستپێک (هەرزان)',
                                        'انطلاق (رمزي)',
                                        'Launch (Low)',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    onPressed: saving
                                        ? null
                                        : () => applyPreset(
                                              c3: 1000,
                                              c7: 2000,
                                              c14: 3000,
                                              c30: 5000,
                                              k3: 2000,
                                              k7: 4000,
                                              k14: 6000,
                                              k30: 10000,
                                            ),
                                  ),
                                  ActionChip(
                                    backgroundColor: const Color(0xFFFFF4D1),
                                    avatar: const Icon(
                                      Icons.trending_up_rounded,
                                      size: 16,
                                      color: Color(0xFF9A6700),
                                    ),
                                    label: Text(
                                      tr(
                                        context,
                                        'کاتی قەرەباڵغی',
                                        'أسعار الذروة',
                                        'Growth / Standard',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    onPressed: saving
                                        ? null
                                        : () => applyPreset(
                                              c3: 5000,
                                              c7: 10000,
                                              c14: 18000,
                                              c30: 30000,
                                              k3: 10000,
                                              k7: 20000,
                                              k14: 35000,
                                              k30: 60000,
                                            ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            SizedBox(
                              width: 240,
                              child: TextField(
                                controller: contactCtrl,
                                enabled: !saving,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  labelText: tr(
                                    context,
                                    'ژمارەی پەیوەندی و واتساپ',
                                    'رقم الهاتف والواتساب',
                                    'Contact & WhatsApp phone',
                                  ),
                                  prefixIcon:
                                      const Icon(Icons.phone_outlined, size: 18),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 240,
                              child: TextField(
                                controller: fibCtrl,
                                enabled: !saving,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  labelText: tr(
                                    context,
                                    'ژمارەی حسابی FIB',
                                    'رقم حساب FIB',
                                    'FIB Account number',
                                  ),
                                  prefixIcon: const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 18,
                                  ),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          tr(
                            context,
                            'سپۆنسەری شارێک (دیناری عێراقی):',
                            'ترويج محافظة واحدة (دينار عراقي):',
                            'Single City Sponsor (IQD):',
                          ),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: navyBlue,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 3),
                              city3Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 7),
                              city7Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 14),
                              city14Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 30),
                              city30Ctrl,
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            const Icon(
                              Icons.star_rounded,
                              size: 17,
                              color: Color(0xFFD99B00),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                tr(
                                  context,
                                  'سپۆنسەری هەموو کوردستان VIP (دیناری عێراقی):',
                                  'ترويج كل كوردستان VIP (دينار عراقي):',
                                  'All Kurdistan VIP (IQD):',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF7A4F00),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 3),
                              kurd3Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 7),
                              kurd7Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 14),
                              kurd14Ctrl,
                            ),
                            priceField(
                              ctx,
                              sponsorDurationLabel(ctx, 30),
                              kurd30Ctrl,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed:
                        saving ? null : () => Navigator.of(dialogCtx).pop(),
                    child:
                        Text(tr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF14775C),
                    ),
                    onPressed: saving ? null : save,
                    icon: saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(
                      saving
                          ? tr(context, 'خەزنکردن...', 'جارٍ الحفظ...',
                              'Saving...')
                          : tr(context, 'خەزنکردنی نرخەکان', 'حفظ الأسعار',
                              'Save prices'),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      contactCtrl.dispose();
      fibCtrl.dispose();
      city3Ctrl.dispose();
      city7Ctrl.dispose();
      city14Ctrl.dispose();
      city30Ctrl.dispose();
      kurd3Ctrl.dispose();
      kurd7Ctrl.dispose();
      kurd14Ctrl.dispose();
      kurd30Ctrl.dispose();
    }
    return didSave;
  }

  /// Shown right after an ad is published to ask the clinic/provider if they want
  /// to sponsor (VIP) their ad, displaying live owner prices and FIB + WhatsApp/Call.
  static Future<void> showPostPublishSponsorPromptDialog(
    BuildContext context, {
    required String authorName,
    required String adTitle,
    required bool alreadyRequestedSponsor,
    String initialPlan = 'city',
    int initialDays = 7,
  }) async {
    await loadSponsorPricing();
    if (!context.mounted) return;

    String selectedPlan =
        initialPlan == 'kurdistan' ? 'kurdistan' : 'city';
    int selectedDays =
        const [3, 7, 14, 30].contains(initialDays) ? initialDays : 7;

    await showDialog<void>(
      context: context,
      builder: (promptCtx) => StatefulBuilder(
        builder: (ctx, setPromptState) {
          final phone = sponsorContactPhone;
          final fib = sponsorFibPhone;
          final sameFib = phone == fib;
          final currentPrice = formatIqdPrice(
            context,
            sponsorPriceIqd(selectedPlan, selectedDays),
          );
          final waUrl = buildSponsorWhatsAppUrl(
            context,
            authorName: authorName,
            adTitle: adTitle,
            plan: selectedPlan,
            days: selectedDays,
          );

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0C2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.workspace_premium_rounded,
                      color: Color(0xFF9A6700),
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      alreadyRequestedSponsor
                          ? tr(
                              context,
                              'داواکاریی سپۆنسەر نێردرا ⭐',
                              'تم إرسال طلب الترويج ⭐',
                              'Sponsor request sent ⭐',
                            )
                          : tr(
                              context,
                              'دەتەوێت ڕیکلامەکەت سپۆنسەر (VIP) بکەیت؟ ⭐',
                              'هل تريد ترويج إعلانك (VIP)؟ ⭐',
                              'Want to sponsor (VIP) your ad? ⭐',
                            ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                        color: navyBlue,
                        fontFamilyFallback: [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 470,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F6F0),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFB7E4D3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF14775C),
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                alreadyRequestedSponsor
                                    ? tr(
                                        context,
                                        'ڕیکلامەکەت بڵاوکرایەوە! دەتوانیت پارەکە بە FIB بنێریت بۆ هەمان ژمارە و لە واتساپ وێنەی پسووڵە بنێریت تا سپۆنسەرەکەت یەکسەر چالاک بکرێت.',
                                        'تم نشر إعلانك! يمكنك التحويل عبر FIB لنفس الرقم وإرسال الإيصال على واتساب للتفعيل الفوري.',
                                        'Your ad is live! Transfer via FIB to the same number and send a WhatsApp message for instant VIP activation.',
                                      )
                                    : tr(
                                        context,
                                        'ڕیکلامەکەت بە سەرکەوتوویی بڵاوکرایەوە! ئەگەر دەتەوێت بە نرخێکی ڕەمزی لە یەکەم ڕیزدا (VIP) پیشان بدرێت، پاکێجێک هەڵبژێرە و پەیوەندی یان نامە بنێرە (حسابی FIB لەسەر هەمان ژمارەیە).',
                                        'تم نشر إعلانك بنجاح! إذا أردت ظهوره في الصف الأول (VIP) بسعر رمزي، اختر باقة وتواصل معنا (حساب FIB على نفس الرقم).',
                                        'Your ad is live! To appear first (VIP) at launch pricing, choose a package and contact us (FIB account on the same number).',
                                      ),
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0E5340),
                                  height: 1.45,
                                  fontFamilyFallback: [
                                    'Noto Sans Arabic',
                                    'Tahoma',
                                    'Arial',
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr(
                          context,
                          'پاکێج و نرخی سپۆنسەر هەڵبژێرە:',
                          'اختر باقة وسعر الترويج:',
                          'Select sponsor package & price:',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: navyBlue,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ChoiceChip(
                            selected: selectedPlan == 'city',
                            selectedColor: const Color(0xFFE2F3FF),
                            label: Text(
                              tr(
                                context,
                                'سپۆنسەری شارێک',
                                'ترويج محافظة واحدة',
                                'Single City',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                            onSelected: (_) =>
                                setPromptState(() => selectedPlan = 'city'),
                          ),
                          ChoiceChip(
                            selected: selectedPlan == 'kurdistan',
                            selectedColor: const Color(0xFFFFE69C),
                            avatar: const Icon(
                              Icons.star_rounded,
                              size: 16,
                              color: Color(0xFF9A6700),
                            ),
                            label: Text(
                              tr(
                                context,
                                'هەموو کوردستان (VIP)',
                                'كل كوردستان (VIP)',
                                'All Kurdistan (VIP)',
                              ),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: Color(0xFF6B4700),
                              ),
                            ),
                            onSelected: (_) => setPromptState(
                              () => selectedPlan = 'kurdistan',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: const [3, 7, 14, 30].map((d) {
                          final selected = selectedDays == d;
                          final price = formatIqdPrice(
                            context,
                            sponsorPriceIqd(selectedPlan, d),
                          );
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                setPromptState(() => selectedDays = d),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? const Color(0xFFFFF4D1)
                                    : const Color(0xFFF6F9FC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: selected
                                      ? const Color(0xFF1877F2)
                                      : const Color(0xFFD5E3F2),
                                  width: selected ? 1.6 : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    sponsorDurationLabel(context, d),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                      color: selected
                                          ? const Color(0xFF6B4700)
                                          : navyBlue,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    price,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: selected
                                          ? const Color(0xFF14775C)
                                          : const Color(0xFF536579),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F7FC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFF9AD3BC)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF007F5F),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Text(
                                    'FIB',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sameFib
                                            ? tr(
                                                context,
                                                'حسابی FIB و واتساپ / پەیوەندی:',
                                                'حساب FIB وواتساب / اتصال:',
                                                'FIB Account & WhatsApp / Call:',
                                              )
                                            : tr(
                                                context,
                                                'حسابی FIB / ژمارەی پەیوەندی:',
                                                'حساب FIB / رقم التواصل:',
                                                'FIB / Contact number:',
                                              ),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF536579),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      SelectableText(
                                        fib,
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          color: navyBlue,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      if (!sameFib)
                                        Text(
                                          '${tr(context, 'پەیوەندی', 'اتصال', 'Call')}: $phone',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: navyBlue,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr(
                                    context,
                                    'کۆپیکردنی ژمارەی FIB',
                                    'نسخ رقم FIB',
                                    'Copy FIB number',
                                  ),
                                  onPressed: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: fib),
                                    );
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text(tr(
                                          context,
                                          'ژمارەی FIB ($fib) کۆپی کرا ✓',
                                          'تم نسخ رقم FIB ($fib) ✓',
                                          'Copied FIB number ($fib) ✓',
                                        )),
                                        backgroundColor:
                                            const Color(0xFF14775C),
                                        duration: const Duration(seconds: 2),
                                      ));
                                    }
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    color: medicalBlue,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${sponsorPlanLabel(context, selectedPlan)} • ${sponsorDurationLabel(context, selectedDays)} • $currentPrice',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF14775C),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF1877F2),
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => openExternalUrl(waUrl),
                                  icon: const Icon(Icons.chat_rounded, size: 17),
                                  label: Text(
                                    tr(
                                      context,
                                      'نامە بنێرە لە واتساپ',
                                      'أرسل رسالة واتساب',
                                      'Message on WhatsApp',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: medicalBlue,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: () => openExternalUrl(
                                    'tel:$phone',
                                  ),
                                  icon: const Icon(Icons.call_rounded, size: 17),
                                  label: Text(
                                    tr(
                                      context,
                                      'پەیوەندیکردن',
                                      'اتصال مباشر',
                                      'Call now',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                              ],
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
                  onPressed: () => Navigator.of(promptCtx).pop(),
                  child: Text(
                    alreadyRequestedSponsor
                        ? tr(context, 'تەواو', 'تم', 'Done')
                        : tr(
                            context,
                            'نەخێر، با بە ئاسایی بمێنێتەوە',
                            'لا، أبقِه إعلاناً عادياً',
                            'No thanks, keep regular',
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static const Map<String, List<String>> cityDistricts = {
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

  static String tr(BuildContext context, String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  static String? mimeTypeForExtension(String ext) {
    switch (ext.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'mp4':
        return 'video/mp4';
      case 'webm':
        return 'video/webm';
      default:
        return null;
    }
  }

  static String formatBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  static String storageFolderForRole(String authorRole) {
    switch (authorRole) {
      case 'secretary':
        return 'secretary-ads';
      case 'pharmacy':
        return 'pharmacy-ads';
      case 'hospital':
        return 'hospital-ads';
      default:
        return 'doctor-ads';
    }
  }

  static String categoryLabel(BuildContext context, String category) {
    switch (category) {
      case 'all':
        return tr(context, 'هەموو ڕیکلامەکان', 'جميع الإعلانات', 'All ads');
      case 'privateClinics':
        return tr(
          context,
          'نۆرینگە تایبەتییەکان',
          'العيادات الخاصة',
          'Private clinics',
        );
      case 'privateHospitals':
        return tr(
          context,
          'نەخۆشخانە تایبەتییەکان',
          'المستشفيات الخاصة',
          'Private hospitals',
        );
      case 'pharmacies':
        return tr(context, 'دەرمانخانەکان', 'الصيدليات', 'Pharmacies');
      default:
        return category;
    }
  }

  static IconData categoryIcon(String category) {
    switch (category) {
      case 'privateClinics':
        return Icons.medical_services_outlined;
      case 'privateHospitals':
        return Icons.local_hospital_outlined;
      case 'pharmacies':
        return Icons.local_pharmacy_outlined;
      default:
        return Icons.campaign_outlined;
    }
  }

  static IconData roleIcon(String role) {
    switch (role) {
      case 'doctor':
        return Icons.medical_services_rounded;
      case 'pharmacy':
        return Icons.local_pharmacy_rounded;
      case 'hospital':
        return Icons.local_hospital_rounded;
      case 'secretary':
        return Icons.support_agent_rounded;
      default:
        return Icons.campaign_rounded;
    }
  }

  static String roleLabel(BuildContext context, String role) {
    switch (role) {
      case 'doctor':
        return tr(context, 'پزیشک', 'طبيب', 'Doctor');
      case 'pharmacy':
        return tr(context, 'دەرمانخانە', 'صيدلية', 'Pharmacy');
      case 'hospital':
        return tr(context, 'نەخۆشخانە', 'مستشفى', 'Hospital');
      case 'secretary':
        return tr(context, 'سکرتێر', 'سكرتير', 'Secretary');
      default:
        return 'RENMA HEALTH';
    }
  }

  static String ctaLabel(BuildContext context, String ctaType) {
    switch (ctaType) {
      case 'call':
        return tr(context, 'پەیوەندیکردن', 'اتصال هاتفي', 'Call now');
      case 'book':
        return tr(context, 'نۆرەگرتن', 'حجز موعد', 'Book appointment');
      case 'profile_gps':
        return tr(context, 'ناونیشان و GPS', 'العنوان و GPS', 'Address & GPS');
      default:
        return tr(context, 'وردەکاری', 'التفاصيل', 'Details');
    }
  }

  static IconData ctaIcon(String ctaType) {
    switch (ctaType) {
      case 'call':
        return Icons.call_rounded;
      case 'book':
        return Icons.event_available_rounded;
      case 'profile_gps':
        return Icons.location_on_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  static String locationText(BuildContext context, RenmaSmartAdItem ad) {
    if (ad.targetCity.isEmpty || ad.targetCity == 'all') {
      return tr(context, 'هەموو شارەکان', 'جميع المحافظات', 'All cities');
    }
    if (ad.targetDistrict.isNotEmpty) {
      return '${ad.targetCity} • ${ad.targetDistrict}';
    }
    return ad.targetCity;
  }

  static String shortCategoryBadge(BuildContext context, String category) {
    switch (category) {
      case 'privateClinics':
        return tr(context, 'نۆرینگە', 'عيادة', 'Clinic');
      case 'privateHospitals':
        return tr(context, 'نەخۆشخانە', 'مستشفى', 'Hospital');
      case 'pharmacies':
        return tr(context, 'دەرمانخانە', 'صيدلية', 'Pharmacy');
      default:
        return tr(context, 'ڕیکلام', 'إعلان', 'Ad');
    }
  }

  static String sponsorPlanLabel(BuildContext context, String plan) {
    switch (plan) {
      case 'kurdistan':
        return tr(
          context,
          'سپۆنسەری کوردستان (VIP)',
          'ترويج كل كوردستان (VIP)',
          'All Kurdistan VIP',
        );
      case 'city':
        return tr(
          context,
          'سپۆنسەری شار',
          'ترويج المحافظة',
          'City Sponsored',
        );
      default:
        return tr(context, 'ڕیکلامی ئاسایی', 'إعلان عادي', 'Regular ad');
    }
  }

  /// Two-tier ranking:
  /// 1. Paid/Active Sponsored ads appear FIRST (Kurdistan VIP > City Sponsored),
  ///    with fair rotation within the same priority tier so every sponsor gets #1 exposure.
  /// 2. Regular (free) ads appear right after sponsored ads in newest-first order.
  static List<RenmaSmartAdItem> buildSmartFeed(
    List<RenmaSmartAdItem> ads, {
    int rotationSeed = 0,
  }) {
    if (ads.length <= 1) return List<RenmaSmartAdItem>.from(ads);
    final sponsored = <RenmaSmartAdItem>[];
    final regular = <RenmaSmartAdItem>[];
    for (final ad in ads) {
      if (ad.isSponsoredLive) {
        sponsored.add(ad);
      } else {
        regular.add(ad);
      }
    }
    if (sponsored.isEmpty) return regular;

    // Group active sponsored ads by priority descending
    final priorityGroups = <int, List<RenmaSmartAdItem>>{};
    for (final ad in sponsored) {
      final p = ad.sponsorPriority > 0
          ? ad.sponsorPriority
          : (ad.sponsorPlan == 'kurdistan' ? 20 : 10);
      priorityGroups.putIfAbsent(p, () => <RenmaSmartAdItem>[]).add(ad);
    }

    final sortedPriorities = priorityGroups.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    final rankedSponsored = <RenmaSmartAdItem>[];
    for (final p in sortedPriorities) {
      final group = priorityGroups[p]!;
      if (group.length > 1) {
        final shift = rotationSeed.abs() % group.length;
        rankedSponsored.addAll(group.sublist(shift));
        rankedSponsored.addAll(group.sublist(0, shift));
      } else {
        rankedSponsored.addAll(group);
      }
    }

    return <RenmaSmartAdItem>[...rankedSponsored, ...regular];
  }

  static Future<bool> isCurrentUserOwner() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return false;
    try {
      final res =
          await Supabase.instance.client.rpc('renma_owner_is_authorized_v1');
      return res == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestSponsorForAd({
    required String adId,
    required String plan,
    required int days,
    String note = '',
  }) async {
    final res = await Supabase.instance.client.rpc(
      'renma_provider_request_ad_sponsor_v1',
      params: {
        'p_ad_id': adId,
        'p_plan': plan,
        'p_days': days,
        'p_note': note.trim(),
      },
    );
    return res == true;
  }

  static Future<List<RenmaSmartAdItem>> ownerFetchAllAds() async {
    final client = Supabase.instance.client;
    try {
      final rows = await client.rpc('renma_owner_list_ads_v1');
      final output = <RenmaSmartAdItem>[];
      for (final row in List<Map<String, dynamic>>.from(rows as List)) {
        final ad = RenmaSmartAdItem.tryFromMap(row);
        if (ad != null) output.add(ad);
      }
      return output;
    } catch (_) {
      final rows = await client
          .from(adsTable)
          .select()
          .order('created_at', ascending: false);
      final output = <RenmaSmartAdItem>[];
      for (final row in List<Map<String, dynamic>>.from(rows)) {
        final ad = RenmaSmartAdItem.tryFromMap(row);
        if (ad != null) output.add(ad);
      }
      return output;
    }
  }

  static Future<bool> ownerSetAdSponsor({
    required String adId,
    required bool activate,
    String plan = 'city',
    int days = 7,
    int? priority,
    String note = '',
  }) async {
    final resolvedPriority = priority ?? (plan == 'kurdistan' ? 20 : 10);
    final res = await Supabase.instance.client.rpc(
      'renma_owner_set_ad_sponsor_v1',
      params: {
        'p_ad_id': adId,
        'p_activate': activate,
        'p_plan': plan,
        'p_days': days,
        'p_priority': resolvedPriority,
        'p_note': note.trim(),
      },
    );
    return res == true;
  }

  static Future<List<RenmaSmartAdItem>> fetchActiveAds() async {
    final rows = await Supabase.instance.client
        .from(adsTable)
        .select()
        .eq('is_active', true)
        .eq('hidden_by_owner', false)
        .order('sort_order', ascending: true)
        .order('created_at', ascending: false);

    final output = <RenmaSmartAdItem>[];
    for (final row in List<Map<String, dynamic>>.from(rows)) {
      final ad = RenmaSmartAdItem.tryFromMap(row);
      if (ad != null && ad.isLiveNow) {
        output.add(ad);
      }
    }
    return output;
  }

  static Future<List<RenmaSmartAdItem>> fetchMyAds() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const [];
    final rows = await Supabase.instance.client
        .from(adsTable)
        .select()
        .eq('submitted_by_profile_id', user.id)
        .order('created_at', ascending: false);

    final output = <RenmaSmartAdItem>[];
    for (final row in List<Map<String, dynamic>>.from(rows)) {
      final ad = RenmaSmartAdItem.tryFromMap(row);
      if (ad != null) output.add(ad);
    }
    return output;
  }

  static final ValueNotifier<int> statsRevision = ValueNotifier<int>(0);
  static final Map<String, int> _liveViews = <String, int>{};
  static final Map<String, int> _liveClicks = <String, int>{};
  static final Map<String, int> _liveLikes = <String, int>{};
  static final Set<String> _likedAdIds = <String>{};

  static int displayViews(RenmaSmartAdItem ad) {
    final live = _liveViews[ad.id];
    if (live == null) return ad.viewsCount;
    return math.max(ad.viewsCount, live);
  }

  static int displayClicks(RenmaSmartAdItem ad) {
    final live = _liveClicks[ad.id];
    if (live == null) return ad.clicksCount;
    return math.max(ad.clicksCount, live);
  }

  static int displayLikes(RenmaSmartAdItem ad) {
    return _liveLikes[ad.id] ?? ad.likesCount;
  }

  static bool isAdLiked(String adId) => _likedAdIds.contains(adId);

  static void _notifyStats() {
    statsRevision.value = statsRevision.value + 1;
  }

  static int? _parseRpcInt(dynamic res) {
    if (res is int) return res;
    if (res is num) return res.toInt();
    if (res is String) return int.tryParse(res.trim());
    return null;
  }

  static Future<void> recordView(String adId, {int? baselineCount}) async {
    if (adId.isEmpty) return;
    final current = _liveViews[adId] ?? baselineCount ?? 0;
    _liveViews[adId] = current + 1;
    _notifyStats();
    try {
      final res = await Supabase.instance.client
          .rpc('renma_ad_record_view', params: {'p_ad_id': adId});
      final serverCount = _parseRpcInt(res);
      if (serverCount != null && serverCount > 0) {
        _liveViews[adId] = math.max(_liveViews[adId] ?? 0, serverCount);
        _notifyStats();
      }
    } catch (_) {}
  }

  static Future<void> recordClick(String adId, {int? baselineCount}) async {
    if (adId.isEmpty) return;
    final current = _liveClicks[adId] ?? baselineCount ?? 0;
    _liveClicks[adId] = current + 1;
    _notifyStats();
    try {
      final res = await Supabase.instance.client
          .rpc('renma_ad_record_click', params: {'p_ad_id': adId});
      final serverCount = _parseRpcInt(res);
      if (serverCount != null && serverCount > 0) {
        _liveClicks[adId] = math.max(_liveClicks[adId] ?? 0, serverCount);
        _notifyStats();
      }
    } catch (_) {}
  }

  static Future<void> toggleLike(RenmaSmartAdItem ad) async {
    if (ad.id.isEmpty) return;
    final wasLiked = _likedAdIds.contains(ad.id);
    final current = displayLikes(ad);
    final int delta;
    if (wasLiked) {
      _likedAdIds.remove(ad.id);
      _liveLikes[ad.id] = math.max(0, current - 1);
      delta = -1;
    } else {
      _likedAdIds.add(ad.id);
      _liveLikes[ad.id] = current + 1;
      delta = 1;
    }
    _notifyStats();
    try {
      final res = await Supabase.instance.client.rpc(
        'renma_ad_toggle_like',
        params: {'p_ad_id': ad.id, 'p_delta': delta},
      );
      final serverCount = _parseRpcInt(res);
      if (serverCount != null && serverCount >= 0) {
        _liveLikes[ad.id] = serverCount;
        _notifyStats();
      }
    } catch (_) {}
  }

  static void openExternalUrl(String url) {
    if (kIsWeb && url.trim().isNotEmpty) {
      html.window.open(url.trim(), '_blank');
    }
  }

  static bool isExternalMapsUrl(String text) {
    final t = text.trim().toLowerCase();
    return t.startsWith('http://') || t.startsWith('https://');
  }

  static bool isGoogleMapsLink(String text) {
    final t = text.trim().toLowerCase();
    if (!isExternalMapsUrl(t)) return false;
    return t.contains('google.com/maps') ||
        t.contains('maps.google.') ||
        t.contains('maps.app.goo.gl') ||
        t.contains('goo.gl/maps') ||
        t.contains('g.page/') ||
        t.contains('maps.apple.com');
  }

  static RenmaGeoPoint? tryParseCoordinates(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    RenmaGeoPoint? validate(String? latStr, String? lngStr) {
      final lat = double.tryParse(latStr ?? '');
      final lng = double.tryParse(lngStr ?? '');
      if (lat == null || lng == null) return null;
      if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
      if (lat == 0 && lng == 0) return null;
      return RenmaGeoPoint(lat, lng);
    }

    // 1. Google Maps exact pin (!3dLAT!4dLNG)
    final bangMatch =
        RegExp(r'!3d(-?\d{1,2}\.\d+)!4d(-?\d{1,3}\.\d+)').firstMatch(text);
    if (bangMatch != null) {
      final p = validate(bangMatch.group(1), bangMatch.group(2));
      if (p != null) return p;
    }

    // 2. Google Maps query params (q=, query=, ll=, destination=, daddr=)
    final paramMatch = RegExp(
      r'(?:[?&](?:q|query|ll|destination|daddr)=)(-?\d{1,2}\.\d+)(?:,|%2C)\s*(-?\d{1,3}\.\d+)',
      caseSensitive: false,
    ).firstMatch(text);
    if (paramMatch != null) {
      final p = validate(paramMatch.group(1), paramMatch.group(2));
      if (p != null) return p;
    }

    // 3. Google Maps @lat,lng viewport format
    final atMatch =
        RegExp(r'@(-?\d{1,2}\.\d+),(-?\d{1,3}\.\d+)').firstMatch(text);
    if (atMatch != null) {
      final p = validate(atMatch.group(1), atMatch.group(2));
      if (p != null) return p;
    }

    // 4. Plain coordinates "36.191113, 44.009167"
    final plainMatch = RegExp(
      r'^\s*(-?\d{1,2}\.\d+)\s*[,،\s]+\s*(-?\d{1,3}\.\d+)\s*$',
    ).firstMatch(text);
    if (plainMatch != null) {
      final p = validate(plainMatch.group(1), plainMatch.group(2));
      if (p != null) return p;
    }

    return null;
  }

  static String buildDirectionsUrlFromCoords(double lat, double lng) {
    return 'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng&travelmode=driving';
  }

  static String buildNavigationUrl(RenmaSmartAdItem ad) {
    if (ad.clinicLatitude != null && ad.clinicLongitude != null) {
      return buildDirectionsUrlFromCoords(
        ad.clinicLatitude!,
        ad.clinicLongitude!,
      );
    }
    final rawAddr = ad.clinicAddress.trim();
    if (rawAddr.isNotEmpty) {
      final parsed = tryParseCoordinates(rawAddr);
      if (parsed != null) {
        return buildDirectionsUrlFromCoords(parsed.latitude, parsed.longitude);
      }
      if (isExternalMapsUrl(rawAddr)) {
        return rawAddr;
      }
      final q = '$rawAddr ${ad.targetCity == 'all' ? '' : ad.targetCity}'.trim();
      if (q.isNotEmpty) {
        return 'https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent(q)}&travelmode=driving';
      }
    }
    return '';
  }

  static Future<RenmaGeoPoint?> detectCurrentGpsLocation() async {
    if (!kIsWeb) return null;
    final pos = await html.window.navigator.geolocation.getCurrentPosition(
      enableHighAccuracy: true,
      timeout: const Duration(seconds: 12),
      maximumAge: const Duration(minutes: 2),
    );
    final coords = pos.coords;
    final lat = coords?.latitude?.toDouble();
    final lng = coords?.longitude?.toDouble();
    if (lat == null || lng == null) return null;
    return RenmaGeoPoint(lat, lng);
  }

  static bool _sharedAdHandled = false;

  static String? consumePendingSharedAdId() {
    if (!kIsWeb || _sharedAdHandled) return null;
    final base = Uri.base;
    String? id = base.queryParameters['ad']?.trim();
    if ((id == null || id.isEmpty) && base.fragment.contains('ad=')) {
      final fragUri = Uri.tryParse(
        base.fragment.startsWith('/') ? base.fragment : '/${base.fragment}',
      );
      id = fragUri?.queryParameters['ad']?.trim();
    }
    if (id == null || id.isEmpty) return null;
    _sharedAdHandled = true;
    return id;
  }

  static String buildAdShareUrl(RenmaSmartAdItem ad) {
    if (!kIsWeb) return ad.mediaUrl;
    final base = Uri.base;
    final params = Map<String, String>.from(base.queryParameters);
    if (ad.id.isNotEmpty) {
      params['ad'] = ad.id;
    }
    return base.replace(queryParameters: params, fragment: '').toString();
  }

  static String buildAdShareMessage(BuildContext context, RenmaSmartAdItem ad) {
    final shareUrl = buildAdShareUrl(ad);
    final navUrl = buildNavigationUrl(ad);
    final loc = locationText(context, ad);
    final lines = <String>[
      '${ad.authorName} • RENMA HEALTH',
      if (ad.title.isNotEmpty) ad.title,
      if (ad.description.isNotEmpty) ad.description,
      '📍 $loc',
      if (ad.contactPhone.isNotEmpty) '📞 ${ad.contactPhone}',
      if (navUrl.isNotEmpty)
        '${tr(context, 'شوێن (GPS)', 'الموقع (GPS)', 'Location (GPS)')}: $navUrl',
      '🔗 $shareUrl',
    ];
    return lines.join('\n');
  }

  static Future<void> showShareAdSheet(
    BuildContext context,
    RenmaSmartAdItem ad,
  ) async {
    final shareUrl = buildAdShareUrl(ad);
    final shareMessage = buildAdShareMessage(context, ad);
    final shortCaption = ad.title.isNotEmpty
        ? '${ad.authorName} — ${ad.title} | RENMA HEALTH'
        : '${ad.authorName} | RENMA HEALTH';

    void trackShareClick() {
      unawaited(recordClick(ad.id, baselineCount: ad.clicksCount));
    }

    Future<void> copyText(
      BuildContext sheetCtx,
      String text,
      String toastMessage,
    ) async {
      trackShareClick();
      await Clipboard.setData(ClipboardData(text: text));
      if (sheetCtx.mounted) {
        Navigator.of(sheetCtx).pop();
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(toastMessage),
          backgroundColor: const Color(0xFF14775C),
          duration: const Duration(seconds: 2),
        ));
      }
    }

    Widget shareOption({
      required IconData icon,
      required String label,
      required Color bgColor,
      required VoidCallback onTap,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 82,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: bgColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: bgColor.withValues(alpha: 0.35),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: Colors.white, size: 23),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: navyBlue,
                    fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: SafeArea(
          top: false,
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD0DCE7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.share_rounded, color: medicalBlue, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          context,
                          'هاوبەشکردنی ڕیکلام',
                          'مشاركة الإعلان',
                          'Share advertisement',
                        ),
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: navyBlue,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      icon: const Icon(Icons.close_rounded, color: Colors.black54),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${ad.authorName}${ad.title.isNotEmpty ? ' • ${ad.title}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF536579),
                    fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  spacing: 6,
                  runSpacing: 10,
                  children: [
                    shareOption(
                      icon: Icons.chat_rounded,
                      label: tr(context, 'واتساپ', 'واتساب', 'WhatsApp'),
                      bgColor: const Color(0xFF1877F2),
                      onTap: () {
                        trackShareClick();
                        Navigator.of(sheetCtx).pop();
                        openExternalUrl(
                          'https://wa.me/?text=${Uri.encodeComponent(shareMessage)}',
                        );
                      },
                    ),
                    shareOption(
                      icon: Icons.send_rounded,
                      label: tr(context, 'تێلیگرام', 'تيليغرام', 'Telegram'),
                      bgColor: const Color(0xFF229ED9),
                      onTap: () {
                        trackShareClick();
                        Navigator.of(sheetCtx).pop();
                        openExternalUrl(
                          'https://t.me/share/url?url=${Uri.encodeComponent(shareUrl)}&text=${Uri.encodeComponent(shortCaption)}',
                        );
                      },
                    ),
                    shareOption(
                      icon: Icons.public_rounded,
                      label: tr(context, 'فەیسبووک', 'فيسبوك', 'Facebook'),
                      bgColor: const Color(0xFF1877F2),
                      onTap: () {
                        trackShareClick();
                        Navigator.of(sheetCtx).pop();
                        openExternalUrl(
                          'https://www.facebook.com/sharer/sharer.php?u=${Uri.encodeComponent(shareUrl)}',
                        );
                      },
                    ),
                    shareOption(
                      icon: Icons.link_rounded,
                      label: tr(context, 'کۆپیی لینک', 'نسخ الرابط', 'Copy link'),
                      bgColor: navyBlue,
                      onTap: () => copyText(
                        sheetCtx,
                        shareUrl,
                        tr(
                          context,
                          'لینکی ڕیکلامەکە کۆپی کرا ✓',
                          'تم نسخ رابط الإعلان ✓',
                          'Ad link copied ✓',
                        ),
                      ),
                    ),
                    shareOption(
                      icon: Icons.copy_all_rounded,
                      label: tr(
                        context,
                        'دەق و زانیاری',
                        'النص والرابط',
                        'Full info',
                      ),
                      bgColor: medicalBlue,
                      onTap: () => copyText(
                        sheetCtx,
                        shareMessage,
                        tr(
                          context,
                          'زانیاری و لینکی ڕیکلامەکە کۆپی کرا ✓',
                          'تم نسخ تفاصيل ورابط الإعلان ✓',
                          'Ad details and link copied ✓',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F8FC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD5E3F2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.link_rounded, size: 16, color: medicalBlue),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          shareUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF3E5063),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => copyText(
                          sheetCtx,
                          shareUrl,
                          tr(
                            context,
                            'لینکی ڕیکلامەکە کۆپی کرا ✓',
                            'تم نسخ رابط الإعلان ✓',
                            'Ad link copied ✓',
                          ),
                        ),
                        child: Text(
                          tr(context, 'کۆپی', 'نسخ', 'Copy'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Future<void> showAdDetailsDialog(
    BuildContext context,
    RenmaSmartAdItem ad, {
    List<RenmaSmartAdItem>? allAds,
    int initialIndex = 0,
    ValueChanged<int>? onIndexChanged,
    void Function(RenmaSmartAdItem ad)? onBookTap,
  }) async {
    final List<RenmaSmartAdItem> items =
        (allAds != null && allAds.isNotEmpty) ? allAds : <RenmaSmartAdItem>[ad];
    final int safeIndex = initialIndex.clamp(0, items.length - 1);
    final openedAd = items[safeIndex];
    unawaited(recordClick(openedAd.id, baselineCount: openedAd.clicksCount));

    await showDialog<void>(
      context: context,
      useSafeArea: false,
      barrierColor: Colors.black,
      builder: (dialogCtx) => _RenmaAdDetailsPagerDialog(
        ads: items,
        initialIndex: safeIndex,
        onIndexChanged: onIndexChanged,
        onBookTap: onBookTap,
      ),
    );
  }

  /// Publish dialog for Secretaries, Pharmacists, Hospitals, and Doctors.
  static Future<bool> showPublishAdDialog(
    BuildContext context, {
    required String authorRole,
    required String authorName,
    String? doctorId,
    String defaultCategory = 'privateClinics',
    String defaultCity = 'all',
    String defaultPhone = '',
    String defaultAddress = '',
    double? clinicLatitude,
    double? clinicLongitude,
  }) async {
    await loadSponsorPricing();
    if (!context.mounted) return false;
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr(
          context,
          'تکایە سەرەتا بچۆ ژوورەوە.',
          'يرجى تسجيل الدخول أولاً.',
          'Please sign in first.',
        )),
        backgroundColor: Colors.orange,
      ));
      return false;
    }

    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: defaultPhone);
    final addressCtrl = TextEditingController(text: defaultAddress);
    final sponsorNoteCtrl = TextEditingController();

    String chosenCategory = defaultCategory;
    String mediaKind = 'image';
    String targetCity =
        cityDistricts.containsKey(defaultCity) ? defaultCity : 'all';
    String targetDistrict = '';
    int durationDays = 7;
    String ctaType = defaultPhone.trim().isNotEmpty ? 'call' : 'profile_gps';
    bool wantSponsor = false;
    String sponsorPlan = 'city';
    int sponsorDays = 7;

    double? selectedLat = clinicLatitude;
    double? selectedLng = clinicLongitude;
    bool locatingGps = false;

    Uint8List? pickedBytes;
    String? pickedName;
    String? pickedExt;
    bool publishing = false;
    bool didPublish = false;
    String publishedTitle = '';
    bool publishedWantSponsor = false;
    String publishedSponsorPlan = 'city';
    int publishedSponsorDays = 7;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final districtsForCity = targetCity == 'all'
                ? const <String>[]
                : (cityDistricts[targetCity] ?? const <String>[]);

            Future<void> pickFile() async {
              if (publishing) return;
              final allowed = mediaKind == 'image'
                  ? const ['jpg', 'jpeg', 'png', 'webp', 'gif']
                  : const ['mp4', 'webm'];
              try {
                final result = await FilePicker.platform.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: allowed,
                  withData: true,
                  allowMultiple: false,
                );
                if (result == null || result.files.isEmpty) return;
                final file = result.files.first;
                final bytes = file.bytes;
                if (bytes == null || bytes.isEmpty) return;
                if (bytes.length > maxFileBytes) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(tr(
                      context,
                      'قەبارەی فایل لە 25 MB زیاترە.',
                      'حجم الملف يتجاوز 25 MB.',
                      'File exceeds 25 MB.',
                    )),
                    backgroundColor: Colors.redAccent,
                  ));
                  return;
                }
                final dot = file.name.lastIndexOf('.');
                final ext = dot >= 0
                    ? file.name.substring(dot + 1).toLowerCase()
                    : '';
                final mime = mimeTypeForExtension(ext);
                final expected = mediaKind == 'image' ? 'image/' : 'video/';
                if (mime == null || !mime.startsWith(expected)) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(tr(
                      context,
                      'جۆری فایلەکە لەگەڵ هەڵبژاردەکەت ناگونجێت.',
                      'نوع الملف لا يطابق اختيارك.',
                      'File type does not match selection.',
                    )),
                    backgroundColor: Colors.redAccent,
                  ));
                  return;
                }
                if (dialogCtx.mounted) {
                  setDialogState(() {
                    pickedBytes = bytes;
                    pickedName = file.name;
                    pickedExt = ext;
                  });
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text('$e'),
                    backgroundColor: Colors.redAccent,
                  ));
                }
              }
            }

            Future<void> submit() async {
              if (publishing) return;
              final title = titleCtrl.text.trim();
              final desc = descCtrl.text.trim();
              final phone = phoneCtrl.text.trim();
              final rawAddress = addressCtrl.text.trim();
              final parsedFromField = tryParseCoordinates(rawAddress);
              final double? finalLat = selectedLat ?? parsedFromField?.latitude;
              final double? finalLng = selectedLng ?? parsedFromField?.longitude;
              // If the user pasted a raw Maps URL or raw coordinates that were parsed into GPS,
              // keep clinic_address clean; preserve short Maps links (e.g. maps.app.goo.gl) when no coords exist.
              final String address = (finalLat != null &&
                      finalLng != null &&
                      (isExternalMapsUrl(rawAddress) ||
                          (parsedFromField != null &&
                              RegExp(r'^\s*-?\d{1,2}\.\d+\s*[,،\s]+\s*-?\d{1,3}\.\d+\s*$')
                                  .hasMatch(rawAddress))))
                  ? ''
                  : rawAddress;

              if (title.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(
                    context,
                    'تکایە ناونیشانی ڕیکلام بنووسە.',
                    'يرجى إدخال عنوان الإعلان.',
                    'Please enter an ad title.',
                  )),
                ));
                return;
              }
              if (pickedBytes == null || pickedExt == null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(
                    context,
                    'تکایە وێنە یان ڤیدیۆیەک هەڵبژێرە.',
                    'يرجى اختيار صورة أو فيديو.',
                    'Please choose an image or video.',
                  )),
                ));
                return;
              }
              if (ctaType == 'call' && phone.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(
                    context,
                    'بۆ دوگمەی پەیوەندیکردن تکایە ژمارەی تەلەفۆن بنووسە.',
                    'يرجى إدخال رقم الهاتف لزر الاتصال.',
                    'Please enter a phone number for Call.',
                  )),
                ));
                return;
              }
              final mime = mimeTypeForExtension(pickedExt!);
              if (mime == null) return;

              setDialogState(() => publishing = true);
              final rand =
                  math.Random().nextInt(999999).toString().padLeft(6, '0');
              final folder = storageFolderForRole(authorRole);
              final storagePath =
                  '$folder/${user.id}/${DateTime.now().millisecondsSinceEpoch}_$rand.$pickedExt';
              final nowUtc = DateTime.now().toUtc();

              bool uploaded = false;
              try {
                await client.storage.from(adsBucket).uploadBinary(
                      storagePath,
                      pickedBytes!,
                      fileOptions: FileOptions(contentType: mime, upsert: false),
                    );
                uploaded = true;
                final publicUrl =
                    client.storage.from(adsBucket).getPublicUrl(storagePath);

                final effectiveTargetCity =
                    (wantSponsor && sponsorPlan == 'kurdistan')
                        ? 'all'
                        : targetCity;
                final effectiveDurationDays =
                    wantSponsor && durationDays > 0 && durationDays < sponsorDays
                        ? sponsorDays
                        : durationDays;
                final effectiveExpiresIso = effectiveDurationDays > 0
                    ? nowUtc
                        .add(Duration(days: effectiveDurationDays))
                        .toIso8601String()
                    : null;

                final basePayload = <String, dynamic>{
                  'title': title,
                  'description': desc,
                  'category': chosenCategory,
                  'media_kind': mediaKind,
                  'storage_path': storagePath,
                  'media_url': publicUrl,
                  'is_active': true,
                  'hidden_by_owner': false,
                  'author_role': authorRole,
                  'author_name':
                      authorName.trim().isEmpty ? 'RENMA HEALTH' : authorName.trim(),
                  if (doctorId != null && doctorId.trim().isNotEmpty)
                    'doctor_id': doctorId.trim(),
                  'submitted_by_profile_id': user.id,
                  'is_verified': true,
                  'target_city': effectiveTargetCity,
                  'target_district':
                      effectiveTargetCity == 'all' ? '' : targetDistrict,
                  'cta_type': ctaType,
                  'contact_phone': phone,
                  'clinic_address': address,
                  if (finalLat != null) 'clinic_latitude': finalLat,
                  if (finalLng != null) 'clinic_longitude': finalLng,
                  'starts_at': nowUtc.toIso8601String(),
                  'expires_at': effectiveExpiresIso,
                };

                final fullPayload = <String, dynamic>{
                  ...basePayload,
                  'is_sponsored': false,
                  'sponsor_status': wantSponsor ? 'pending' : 'none',
                  'sponsor_plan': wantSponsor ? sponsorPlan : 'regular',
                  'sponsor_priority': 0,
                  'sponsor_requested_days': wantSponsor ? sponsorDays : 0,
                  'sponsor_note':
                      wantSponsor ? sponsorNoteCtrl.text.trim() : '',
                };

                bool sponsorColumnsMissing = false;
                try {
                  await client.from(adsTable).insert(fullPayload);
                } catch (insertErr) {
                  final errText = insertErr.toString().toLowerCase();
                  if (errText.contains('is_sponsored') ||
                      errText.contains('sponsor_status') ||
                      errText.contains('42703') ||
                      errText.contains('pgrst204')) {
                    sponsorColumnsMissing = true;
                    await client.from(adsTable).insert(basePayload);
                  } else {
                    rethrow;
                  }
                }

                didPublish = true;
                publishedTitle = title;
                publishedWantSponsor = wantSponsor && !sponsorColumnsMissing;
                publishedSponsorPlan = sponsorPlan;
                publishedSponsorDays = sponsorDays;
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              } catch (e) {
                if (uploaded) {
                  try {
                    await client.storage.from(adsBucket).remove([storagePath]);
                  } catch (_) {}
                }
                if (dialogCtx.mounted) {
                  setDialogState(() => publishing = false);
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(
                      '${tr(context, 'بڵاوکردنەوەی ڕیکلام سەرکەوتوو نەبوو', 'فشل نشر الإعلان', 'Publish failed')}: $e',
                    ),
                    backgroundColor: Colors.redAccent,
                  ));
                }
              }
            }

            return Directionality(
              textDirection: RenmaLanguageScope.read(context).textDirection,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                title: Row(
                  children: [
                    const Icon(Icons.campaign_rounded,
                        color: medicalBlue, size: 25),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        tr(
                          context,
                          'بڵاوکردنەوەی ڕیکلامی نوێ',
                          'نشر إعلان جديد',
                          'Publish new advertisement',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: navyBlue,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 500,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: wantSponsor
                                ? const Color(0xFFFFFBF0)
                                : const Color(0xFFF0F7FC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: wantSponsor
                                  ? const Color(0xFF1877F2)
                                  : const Color(0xFFD5E3F2),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                tr(
                                  context,
                                  'جۆری پیشاندانی ڕیکلام هەڵبژێرە:',
                                  'اختر مستوى عرض الإعلان:',
                                  'Choose advertisement tier:',
                                ),
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: navyBlue,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ChoiceChip(
                                    selected: !wantSponsor,
                                    label: Text(
                                      tr(
                                        context,
                                        'ڕیکلامی ئاسایی (خۆڕایی)',
                                        'إعلان عادي (مجاني)',
                                        'Regular (Free)',
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                    onSelected: publishing
                                        ? null
                                        : (_) => setDialogState(
                                            () => wantSponsor = false),
                                  ),
                                  ChoiceChip(
                                    selected: wantSponsor,
                                    selectedColor: const Color(0xFFFFE69C),
                                    avatar: const Icon(
                                      Icons.star_rounded,
                                      size: 16,
                                      color: Color(0xFF9A6700),
                                    ),
                                    label: Text(
                                      tr(
                                        context,
                                        'داواکاریی سپۆنسەر (VIP)',
                                        'طلب ترويج (VIP)',
                                        'Request Sponsor (VIP)',
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: Color(0xFF6B4700),
                                      ),
                                    ),
                                    onSelected: publishing
                                        ? null
                                        : (_) => setDialogState(
                                            () => wantSponsor = true),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                wantSponsor
                                    ? tr(
                                        context,
                                        'ڕیکلامی سپۆنسەرکراو لە یەکەم ڕیزدا و بە نیشانەی زێڕین پیشانی هەموو بەکارهێنەران دەدرێت. دوای پەسەندکردنی خاوەن ئەپ یەکسەر چالاک دەبێت.',
                                        'يظهر الإعلان المموّل في الصف الأول وبشارة ذهبية لجميع المستخدمين فور تفعيله من المالك.',
                                        'Sponsored ads appear first with a gold badge right after owner activation.',
                                      )
                                    : tr(
                                        context,
                                        'ڕیکلامی ئاسایی یەکسەر بڵاو دەبێتەوە و دوای ڕیکلامە سپۆنسەرکراوەکان پیشان دەدرێت. هەر کاتێک بتەوێت دەتوانیت لە «ڕیکلامەکانم» داوای سپۆنسەری بۆ بکەیت یان بیسڕیتەوە.',
                                        'ينشر الإعلان العادي فوراً ويظهر بعد الإعلانات المموّلة، ويمكنك طلب ترويجه أو حذفه متى شئت من «إعلاناتي».',
                                        'Regular ads go live immediately after sponsored slots, and can be boosted or deleted anytime from My Ads.',
                                      ),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: navyBlue,
                                  height: 1.45,
                                ),
                              ),
                              if (wantSponsor) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    SizedBox(
                                      width: 220,
                                      child: DropdownButtonFormField<String>(
                                        value: sponsorPlan,
                                        isExpanded: true,
                                        decoration: InputDecoration(
                                          labelText: tr(context, 'پاکێجی سپۆنسەر',
                                              'باقة الترويج', 'Sponsor package'),
                                          border: const OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        items: [
                                          DropdownMenuItem(
                                            value: 'city',
                                            child: Text(tr(
                                              context,
                                              'سپۆنسەری شارێک',
                                              'ترويج محافظة واحدة',
                                              'Single City',
                                            )),
                                          ),
                                          DropdownMenuItem(
                                            value: 'kurdistan',
                                            child: Text(tr(
                                              context,
                                              'هەموو کوردستان (VIP)',
                                              'كل كوردستان (VIP)',
                                              'All Kurdistan (VIP)',
                                            )),
                                          ),
                                        ],
                                        onChanged: publishing
                                            ? null
                                            : (val) {
                                                if (val == null) return;
                                                setDialogState(() {
                                                  sponsorPlan = val;
                                                  if (val == 'kurdistan') {
                                                    targetCity = 'all';
                                                    targetDistrict = '';
                                                  }
                                                });
                                              },
                                      ),
                                    ),
                                    SizedBox(
                                      width: 230,
                                      child: DropdownButtonFormField<int>(
                                        value: sponsorDays,
                                        isExpanded: true,
                                        decoration: InputDecoration(
                                          labelText: tr(context, 'ماوەی سپۆنسەر',
                                              'مدة الترويج', 'Sponsor duration'),
                                          border: const OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                        items: const [3, 7, 14, 30]
                                            .map((d) => DropdownMenuItem(
                                                  value: d,
                                                  child: Text(
                                                    '${sponsorDurationLabel(context, d)} — ${formatIqdPrice(context, sponsorPriceIqd(sponsorPlan, d))}',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ))
                                            .toList(),
                                        onChanged: publishing
                                            ? null
                                            : (val) {
                                                if (val != null) {
                                                  setDialogState(
                                                      () => sponsorDays = val);
                                                }
                                              },
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: sponsorNoteCtrl,
                                  enabled: !publishing,
                                  maxLength: 200,
                                  decoration: InputDecoration(
                                    labelText: tr(
                                      context,
                                      'تێبینی بۆ ئەدمین (ژمارەی واتساپ / FIB / FastPay / کاش)',
                                      'ملاحظة للمالك (واتساب / FIB / FastPay / نقداً)',
                                      'Note for owner (WhatsApp / FIB / FastPay / Cash)',
                                    ),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    counterText: '',
                                  ),
                                ),
                                const SizedBox(height: 8),
                                buildSponsorPriceContactBox(
                                  context,
                                  authorName: authorName,
                                  adTitle: titleCtrl.text,
                                  plan: sponsorPlan,
                                  days: sponsorDays,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          value: chosenCategory,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText:
                                tr(context, 'پۆلی ڕیکلام', 'فئة الإعلان', 'Category'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: const [
                            'privateClinics',
                            'privateHospitals',
                            'pharmacies',
                          ]
                              .map((key) => DropdownMenuItem(
                                    value: key,
                                    child: Text(categoryLabel(context, key)),
                                  ))
                              .toList(),
                          onChanged: publishing
                              ? null
                              : (val) {
                                  if (val != null) {
                                    setDialogState(() => chosenCategory = val);
                                  }
                                },
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            ChoiceChip(
                              selected: mediaKind == 'image',
                              label: Text(tr(context, 'وێنە', 'صورة', 'Image')),
                              onSelected: publishing
                                  ? null
                                  : (_) {
                                      if (mediaKind != 'image') {
                                        setDialogState(() {
                                          mediaKind = 'image';
                                          pickedBytes = null;
                                          pickedName = null;
                                          pickedExt = null;
                                        });
                                      }
                                    },
                            ),
                            ChoiceChip(
                              selected: mediaKind == 'video',
                              label: Text(tr(context, 'ڤیدیۆ', 'فيديو', 'Video')),
                              onSelected: publishing
                                  ? null
                                  : (_) {
                                      if (mediaKind != 'video') {
                                        setDialogState(() {
                                          mediaKind = 'video';
                                          pickedBytes = null;
                                          pickedName = null;
                                          pickedExt = null;
                                        });
                                      }
                                    },
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: titleCtrl,
                          enabled: !publishing,
                          maxLength: 100,
                          decoration: InputDecoration(
                            labelText: tr(context, 'ناونیشانی ڕیکلام',
                                'عنوان الإعلان', 'Ad title'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: descCtrl,
                          enabled: !publishing,
                          maxLength: 350,
                          maxLines: 2,
                          decoration: InputDecoration(
                            labelText: tr(
                              context,
                              'دەقی کورت (خزمەتگوزاری، ئۆفەر، کاتی کراوەیی...)',
                              'وصف قصير (الخدمات، العروض، ساعات العمل...)',
                              'Short caption (services, offers, hours...)',
                            ),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: 220,
                              child: DropdownButtonFormField<String>(
                                value: targetCity,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: tr(context, 'پارێزگا', 'المحافظة',
                                      'Governorate'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'all',
                                    child: Text(tr(context, 'هەموو شارەکان',
                                        'جميع المحافظات', 'All cities')),
                                  ),
                                  ...cityDistricts.keys.map((city) =>
                                      DropdownMenuItem(
                                        value: city,
                                        child: Text(city),
                                      )),
                                ],
                                onChanged: publishing
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          setDialogState(() {
                                            targetCity = val;
                                            targetDistrict = '';
                                          });
                                        }
                                      },
                              ),
                            ),
                            if (districtsForCity.isNotEmpty)
                              SizedBox(
                                width: 220,
                                child: DropdownButtonFormField<String>(
                                  key: ValueKey('shared_ad_dist_$targetCity'),
                                  value: districtsForCity.contains(targetDistrict)
                                      ? targetDistrict
                                      : '',
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: tr(context, 'قەزا / ناوچە',
                                        'القضاء / المنطقة', 'District'),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: '',
                                      child: Text(tr(context, 'هەموو قەزاکان',
                                          'كل الأقضية', 'All districts')),
                                    ),
                                    ...districtsForCity.map((d) =>
                                        DropdownMenuItem(
                                          value: d,
                                          child: Text(d),
                                        )),
                                  ],
                                  onChanged: publishing
                                      ? null
                                      : (val) => setDialogState(
                                          () => targetDistrict = val ?? ''),
                                ),
                              ),
                            SizedBox(
                              width: 220,
                              child: DropdownButtonFormField<int>(
                                value: durationDays,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: tr(context, 'ماوەی ڕیکلام',
                                      'مدة العرض', 'Duration'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                      value: 3,
                                      child: Text(tr(
                                          context, '٣ ڕۆژ', '٣ أيام', '3 days'))),
                                  DropdownMenuItem(
                                      value: 7,
                                      child: Text(tr(
                                          context, '٧ ڕۆژ', '٧ أيام', '7 days'))),
                                  DropdownMenuItem(
                                      value: 14,
                                      child: Text(tr(context, '١٤ ڕۆژ',
                                          '١٤ يوماً', '14 days'))),
                                  DropdownMenuItem(
                                      value: 30,
                                      child: Text(tr(context, '٣٠ ڕۆژ',
                                          '٣٠ يوماً', '30 days'))),
                                  DropdownMenuItem(
                                      value: 0,
                                      child: Text(tr(context, 'بێ سنووری کات',
                                          'بدون انتهاء', 'No expiry'))),
                                ],
                                onChanged: publishing
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          setDialogState(() => durationDays = val);
                                        }
                                      },
                              ),
                            ),
                            SizedBox(
                              width: 220,
                              child: DropdownButtonFormField<String>(
                                value: ctaType,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: tr(context, 'دوگمەی کردار',
                                      'زر الإجراء', 'Action button'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'call',
                                    child: Text(tr(context, 'پەیوەندیکردن',
                                        'اتصال هاتفي', 'Call now')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'book',
                                    child: Text(tr(context, 'نۆرەگرتن',
                                        'حجز موعد', 'Book appointment')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'profile_gps',
                                    child: Text(tr(context, 'ناونیشان و GPS',
                                        'العنوان و GPS', 'Address & GPS')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'none',
                                    child: Text(tr(context, 'بێ دوگمە',
                                        'بدون زر', 'No button')),
                                  ),
                                ],
                                onChanged: publishing
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          setDialogState(() => ctaType = val);
                                        }
                                      },
                              ),
                            ),
                          ],
                        ),
                        if (ctaType != 'none') ...[
                          const SizedBox(height: 10),
                          TextField(
                            controller: phoneCtrl,
                            enabled: !publishing,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: tr(context, 'ژمارەی پەیوەندی',
                                  'رقم الهاتف', 'Contact phone'),
                              prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F7FC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: (selectedLat != null && selectedLng != null) ||
                                      isGoogleMapsLink(addressCtrl.text)
                                  ? const Color(0xFF14775C)
                                  : const Color(0xFFD5E3F2),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.location_on_rounded,
                                      color: medicalBlue, size: 18),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      tr(
                                        context,
                                        'شوێن و لۆکێشن (GPS یان لینکی Google Maps)',
                                        'الموقع واللوكيشن (GPS أو رابط Google Maps)',
                                        'Location (GPS or Google Maps link)',
                                      ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: navyBlue,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  FilledButton.tonalIcon(
                                    onPressed: (publishing || locatingGps)
                                        ? null
                                        : () async {
                                            setDialogState(
                                                () => locatingGps = true);
                                            try {
                                              final pt =
                                                  await detectCurrentGpsLocation();
                                              if (!dialogCtx.mounted) return;
                                              if (pt != null) {
                                                setDialogState(() {
                                                  selectedLat = pt.latitude;
                                                  selectedLng = pt.longitude;
                                                  locatingGps = false;
                                                });
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(SnackBar(
                                                    content: Text(tr(
                                                      context,
                                                      'لۆکێشنی ئێستات بە وردی وەرگیرا ✓',
                                                      'تم التقاط موقعك الحالي بدقة ✓',
                                                      'Current GPS location captured ✓',
                                                    )),
                                                    backgroundColor:
                                                        const Color(0xFF14775C),
                                                  ));
                                                }
                                              } else {
                                                setDialogState(
                                                    () => locatingGps = false);
                                              }
                                            } catch (_) {
                                              if (dialogCtx.mounted) {
                                                setDialogState(
                                                    () => locatingGps = false);
                                              }
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(SnackBar(
                                                  content: Text(tr(
                                                    context,
                                                    'تکایە ڕێگە بە Location بدە لە وێبگەڕدا، یان لینکی Google Maps لە خوارەوە پەیست بکە.',
                                                    'يرجى السماح بصلاحية الموقع في المتصفح، أو لصق رابط Google Maps بالأسفل.',
                                                    'Please allow browser location permission, or paste a Google Maps link below.',
                                                  )),
                                                  backgroundColor:
                                                      Colors.orange.shade800,
                                                ));
                                              }
                                            }
                                          },
                                    icon: locatingGps
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(Icons.my_location_rounded,
                                            size: 16),
                                    label: Text(
                                      locatingGps
                                          ? tr(context, 'وەرگرتنی شوێن...',
                                              'جارٍ تحديد الموقع...',
                                              'Detecting GPS...')
                                          : tr(
                                              context,
                                              'وەرگرتنی لۆکێشنی ئێستام (GPS)',
                                              'تحديد موقعي الحالي (GPS)',
                                              'Use my current GPS',
                                            ),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  if (selectedLat != null &&
                                      selectedLng != null) ...[
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE6F6F0),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.check_circle_rounded,
                                            size: 14,
                                            color: Color(0xFF14775C),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${selectedLat!.toStringAsFixed(5)}, ${selectedLng!.toStringAsFixed(5)}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF14775C),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => openExternalUrl(
                                        buildDirectionsUrlFromCoords(
                                          selectedLat!,
                                          selectedLng!,
                                        ),
                                      ),
                                      icon: const Icon(Icons.open_in_new_rounded,
                                          size: 14),
                                      label: Text(
                                        tr(context, 'تاقیکردنەوە', 'معاينة',
                                            'Test'),
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      tooltip: tr(context, 'لابردنی GPS',
                                          'إزالة GPS', 'Clear GPS'),
                                      onPressed: publishing
                                          ? null
                                          : () => setDialogState(() {
                                                selectedLat = null;
                                                selectedLng = null;
                                              }),
                                      icon: const Icon(Icons.close_rounded,
                                          size: 16),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: addressCtrl,
                                enabled: !publishing,
                                onChanged: (val) {
                                  final parsed = tryParseCoordinates(val);
                                  if (parsed != null) {
                                    setDialogState(() {
                                      selectedLat = parsed.latitude;
                                      selectedLng = parsed.longitude;
                                    });
                                  } else {
                                    setDialogState(() {});
                                  }
                                },
                                decoration: InputDecoration(
                                  labelText: tr(
                                    context,
                                    'ناونیشان یان پەیستکردنی لینکی Google Maps (ئارەزوومەندانە)',
                                    'العنوان أو لصق رابط Google Maps (اختياري)',
                                    'Address or paste Google Maps link (optional)',
                                  ),
                                  hintText: tr(
                                    context,
                                    'بۆ نموونە: شەقامی پزیشکان، یان https://maps.app.goo.gl/...',
                                    'مثال: شارع الأطباء، أو رابط Google Maps',
                                    'e.g. Doctors St., or https://maps.app.goo.gl/...',
                                  ),
                                  prefixIcon: const Icon(Icons.place_outlined,
                                      size: 18),
                                  border: const OutlineInputBorder(),
                                  fillColor: Colors.white,
                                  filled: true,
                                  isDense: true,
                                ),
                              ),
                              if (isGoogleMapsLink(addressCtrl.text) &&
                                  (selectedLat == null || selectedLng == null)) ...[
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded,
                                        size: 14, color: Color(0xFF14775C)),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        tr(
                                          context,
                                          'لینکی Google Maps ناسرایەوە؛ نەخۆش بە کلیک لە «شوێن» ڕاستەوخۆ دەگاتە شوێنەکەت ✓',
                                          'تم التعرف على رابط Google Maps؛ سينتقل المريض مباشرة إلى موقعك ✓',
                                          'Google Maps link detected; patients will navigate directly to your location ✓',
                                        ),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF14775C),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF6F9FC),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFD5E3F2)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton.icon(
                                onPressed: publishing ? null : pickFile,
                                icon: Icon(mediaKind == 'image'
                                    ? Icons.add_photo_alternate_outlined
                                    : Icons.video_file_outlined),
                                label: Text(mediaKind == 'image'
                                    ? tr(context, 'هەڵبژاردنی وێنە (تا 25 MB)',
                                        'اختيار صورة (حتى 25 MB)',
                                        'Choose image (max 25 MB)')
                                    : tr(context, 'هەڵبژاردنی ڤیدیۆ (تا 25 MB)',
                                        'اختيار فيديو (حتى 25 MB)',
                                        'Choose video (max 25 MB)')),
                              ),
                              if (pickedName != null && pickedBytes != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '$pickedName (${formatBytes(pickedBytes!.length)})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: navyBlue,
                                  ),
                                ),
                                if (mediaKind == 'image') ...[
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Image.memory(
                                      pickedBytes!,
                                      height: 125,
                                      width: double.infinity,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed:
                        publishing ? null : () => Navigator.of(dialogCtx).pop(),
                    child: Text(tr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                  ),
                  FilledButton.icon(
                    onPressed: publishing ? null : submit,
                    style: FilledButton.styleFrom(backgroundColor: medicalBlue),
                    icon: publishing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: Text(publishing
                        ? tr(context, 'بڵاوکردنەوە...', 'جارٍ النشر...',
                            'Publishing...')
                        : tr(context, 'بڵاوکردنەوەی ڕیکلام', 'نشر الإعلان',
                            'Publish ad')),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      titleCtrl.dispose();
      descCtrl.dispose();
      phoneCtrl.dispose();
      addressCtrl.dispose();
      sponsorNoteCtrl.dispose();
    }
    if (didPublish && context.mounted) {
      await showPostPublishSponsorPromptDialog(
        context,
        authorName: authorName,
        adTitle: publishedTitle,
        alreadyRequestedSponsor: publishedWantSponsor,
        initialPlan: publishedSponsorPlan,
        initialDays: publishedSponsorDays,
      );
    }
    return didPublish;
  }

  /// "My Ads" dialog for any provider to view analytics & delete only their own ads.
  static Future<bool> showRequestSponsorDialog(
    BuildContext context,
    RenmaSmartAdItem ad,
  ) async {
    await loadSponsorPricing();
    if (!context.mounted) return false;
    String selectedPlan = ad.targetCity == 'all' ? 'kurdistan' : 'city';
    int selectedDays = 7;
    final noteCtrl = TextEditingController(text: ad.sponsorNote);
    bool saving = false;
    bool submitted = false;

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: Row(
                children: [
                  const Icon(Icons.star_rounded,
                      color: Color(0xFFD99B00), size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        context,
                        'داواکاریی سپۆنسەر بۆ ڕیکلام',
                        'طلب ترويج الإعلان',
                        'Request ad sponsorship',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: navyBlue,
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        ad.title.isEmpty ? ad.authorName : ad.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: navyBlue,
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: selectedPlan,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: tr(context, 'پاکێجی سپۆنسەر',
                            'باقة الترويج', 'Sponsor package'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'city',
                          child: Text(tr(context, 'سپۆنسەری شارێک',
                              'ترويج محافظة واحدة', 'City Sponsored')),
                        ),
                        DropdownMenuItem(
                          value: 'kurdistan',
                          child: Text(tr(context, 'هەموو کوردستان (VIP)',
                              'كل كوردستان (VIP)', 'All Kurdistan VIP')),
                        ),
                      ],
                      onChanged: saving
                          ? null
                          : (v) {
                              if (v != null) {
                                setDialogState(() => selectedPlan = v);
                              }
                            },
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: selectedDays,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: tr(context, 'ماوەی سپۆنسەر', 'مدة الترويج',
                            'Duration'),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [3, 7, 14, 30]
                          .map((d) => DropdownMenuItem(
                                value: d,
                                child: Text(
                                  '${sponsorDurationLabel(context, d)} — ${formatIqdPrice(context, sponsorPriceIqd(selectedPlan, d))}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ))
                          .toList(),
                      onChanged: saving
                          ? null
                          : (v) {
                              if (v != null) {
                                setDialogState(() => selectedDays = v);
                              }
                            },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      enabled: !saving,
                      maxLength: 200,
                      decoration: InputDecoration(
                        labelText: tr(
                          context,
                          'تێبینی (واتساپ / FIB / FastPay / کاش)',
                          'ملاحظة (واتساب / FIB / FastPay / نقداً)',
                          'Note (WhatsApp / FIB / FastPay / Cash)',
                        ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 10),
                    buildSponsorPriceContactBox(
                      context,
                      authorName: ad.authorName,
                      adTitle: ad.title,
                      plan: selectedPlan,
                      days: selectedDays,
                    ),
                  ],
                ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      saving ? null : () => Navigator.of(dialogCtx).pop(),
                  child: Text(tr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFD99B00),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            final ok = await requestSponsorForAd(
                              adId: ad.id,
                              plan: selectedPlan,
                              days: selectedDays,
                              note: noteCtrl.text,
                            );
                            submitted = ok;
                            if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                            if (context.mounted) {
                              await showPostPublishSponsorPromptDialog(
                                context,
                                authorName: ad.authorName,
                                adTitle: ad.title,
                                alreadyRequestedSponsor: true,
                                initialPlan: selectedPlan,
                                initialDays: selectedDays,
                              );
                            }
                          } catch (e) {
                            if (dialogCtx.mounted) {
                              setDialogState(() => saving = false);
                            }
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text('$e'),
                                backgroundColor: Colors.redAccent,
                              ));
                            }
                          }
                        },
                  icon: const Icon(Icons.star_rounded, size: 18),
                  label: Text(tr(context, 'ناردنی داواکاری', 'إرسال الطلب',
                      'Send request')),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      noteCtrl.dispose();
    }
    return submitted;
  }

  /// Owner Sponsor Control Center: approve pending requests, activate/revoke VIP sponsorship.
  static Future<void> showOwnerSponsorManagerDialog(BuildContext context) async {
    var allAds = await ownerFetchAllAds();
    if (!context.mounted) return;
    String filter = 'all';
    final busyIds = <String>{};

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final pendingCount = allAds.where((a) => a.isSponsorPending).length;
          final sponsoredCount = allAds.where((a) => a.isSponsoredLive).length;
          final visibleAds = allAds.where((a) {
            if (filter == 'pending') return a.isSponsorPending;
            if (filter == 'sponsored') return a.isSponsoredLive;
            return true;
          }).toList(growable: false);

          Future<void> reload() async {
            allAds = await ownerFetchAllAds();
            if (dialogCtx.mounted) setDialogState(() {});
          }

          Future<void> openActivatePicker(RenmaSmartAdItem ad) async {
            String plan = ad.sponsorPlan == 'kurdistan' ? 'kurdistan' : 'city';
            int days = ad.sponsorRequestedDays > 0 ? ad.sponsorRequestedDays : 7;
            bool working = false;

            await showDialog<void>(
              context: dialogCtx,
              builder: (pickCtx) => StatefulBuilder(
                builder: (_, setPickState) => Directionality(
                  textDirection: RenmaLanguageScope.read(context).textDirection,
                  child: AlertDialog(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    title: Text(
                      tr(context, 'چالاککردنی سپۆنسەر ⭐', 'تفعيل الترويج ⭐',
                          'Activate sponsor ⭐'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: navyBlue,
                      ),
                    ),
                    content: SizedBox(
                      width: 380,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${ad.authorName} — ${ad.title}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: navyBlue,
                            ),
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            value: plan,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: tr(context, 'ئاستی سپۆنسەر',
                                  'مستوى الترويج', 'Sponsor tier'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              DropdownMenuItem(
                                value: 'city',
                                child: Text(tr(context, 'سپۆنسەری شار (پێشینە ١٠)',
                                    'ترويج المحافظة (أولوية ١٠)',
                                    'City Sponsored (Priority 10)')),
                              ),
                              DropdownMenuItem(
                                value: 'kurdistan',
                                child: Text(tr(
                                    context,
                                    'سپۆنسەری هەموو کوردستان VIP (پێشینە ٢٠)',
                                    'ترويج كل كوردستان VIP (أولوية ٢٠)',
                                    'All Kurdistan VIP (Priority 20)')),
                              ),
                            ],
                            onChanged: working
                                ? null
                                : (v) {
                                    if (v != null) setPickState(() => plan = v);
                                  },
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<int>(
                            value: const [3, 7, 14, 30, 0].contains(days)
                                ? days
                                : 7,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: tr(context, 'ماوەی سپۆنسەر',
                                  'مدة الترويج', 'Duration'),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                            items: [
                              DropdownMenuItem(
                                  value: 3,
                                  child: Text(
                                      tr(context, '٣ ڕۆژ', '٣ أيام', '3 days'))),
                              DropdownMenuItem(
                                  value: 7,
                                  child: Text(
                                      tr(context, '٧ ڕۆژ', '٧ أيام', '7 days'))),
                              DropdownMenuItem(
                                  value: 14,
                                  child: Text(tr(
                                      context, '١٤ ڕۆژ', '١٤ يوماً', '14 days'))),
                              DropdownMenuItem(
                                  value: 30,
                                  child: Text(tr(
                                      context, '٣٠ ڕۆژ', '٣٠ يوماً', '30 days'))),
                              DropdownMenuItem(
                                  value: 0,
                                  child: Text(tr(context, 'بێ سنووری کات',
                                      'بدون انتهاء', 'No expiry'))),
                            ],
                            onChanged: working
                                ? null
                                : (v) {
                                    if (v != null) setPickState(() => days = v);
                                  },
                          ),
                        ],
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed:
                            working ? null : () => Navigator.of(pickCtx).pop(),
                        child: Text(
                            tr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF14775C),
                        ),
                        onPressed: working
                            ? null
                            : () async {
                                setPickState(() => working = true);
                                try {
                                  await ownerSetAdSponsor(
                                    adId: ad.id,
                                    activate: true,
                                    plan: plan,
                                    days: days,
                                    priority: plan == 'kurdistan' ? 20 : 10,
                                  );
                                  if (pickCtx.mounted) {
                                    Navigator.of(pickCtx).pop();
                                  }
                                  await reload();
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(
                                      content: Text(tr(
                                        context,
                                        'سپۆنسەر چالاک کرا ✓',
                                        'تم تفعيل الترويج ✓',
                                        'Sponsorship activated ✓',
                                      )),
                                      backgroundColor: const Color(0xFF14775C),
                                    ));
                                  }
                                } catch (e) {
                                  if (pickCtx.mounted) {
                                    setPickState(() => working = false);
                                  }
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context)
                                        .showSnackBar(SnackBar(
                                      content: Text('$e'),
                                      backgroundColor: Colors.redAccent,
                                    ));
                                  }
                                }
                              },
                        icon: const Icon(Icons.check_circle_rounded, size: 18),
                        label: Text(tr(context, 'چالاککردن', 'تفعيل',
                            'Activate')),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          Future<void> disableSponsor(RenmaSmartAdItem ad) async {
            if (busyIds.contains(ad.id)) return;
            setDialogState(() => busyIds.add(ad.id));
            try {
              await ownerSetAdSponsor(adId: ad.id, activate: false);
              await reload();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(
                    context,
                    'سپۆنسەرەکە گەڕێندرایەوە بۆ ڕیکلامی ئاسایی',
                    'تم تحويل الإعلان إلى عادي',
                    'Converted back to regular ad',
                  )),
                ));
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('$e'),
                  backgroundColor: Colors.redAccent,
                ));
              }
            } finally {
              if (dialogCtx.mounted) {
                setDialogState(() => busyIds.remove(ad.id));
              }
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(Icons.workspace_premium_rounded,
                      color: Color(0xFFD99B00), size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr(
                        context,
                        'بەڕێوەبردنی سپۆنسەرەکان (ئەدمین)',
                        'إدارة الترويج والسبونسر (المالك)',
                        'Sponsor Manager (Owner)',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: navyBlue,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      await showOwnerSponsorPricingDialog(context);
                    },
                    icon: const Icon(
                      Icons.price_change_rounded,
                      size: 18,
                      color: Color(0xFF14775C),
                    ),
                    label: Text(
                      tr(context, 'نرخەکان', 'الأسعار', 'Prices'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF14775C),
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: reload,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
              content: SizedBox(
                width: 560,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          selected: filter == 'all',
                          label: Text(
                            '${tr(context, 'هەمووی', 'الكل', 'All')} (${allAds.length})',
                          ),
                          onSelected: (_) => setDialogState(() => filter = 'all'),
                        ),
                        ChoiceChip(
                          selected: filter == 'pending',
                          selectedColor: const Color(0xFFFFF3CD),
                          label: Text(
                            '${tr(context, 'داواکاریی نوێ', 'طلبات جديدة', 'Pending')} ($pendingCount)',
                          ),
                          onSelected: (_) =>
                              setDialogState(() => filter = 'pending'),
                        ),
                        ChoiceChip(
                          selected: filter == 'sponsored',
                          selectedColor: const Color(0xFFE6F6F0),
                          label: Text(
                            '${tr(context, 'سپۆنسەرکراو', 'مموّل نشط', 'Sponsored')} ($sponsoredCount)',
                          ),
                          onSelected: (_) =>
                              setDialogState(() => filter = 'sponsored'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: math.min(
                          MediaQuery.sizeOf(context).height * 0.52,
                          420,
                        ),
                      ),
                      child: visibleAds.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Text(
                                tr(context, 'هیچ ڕیکلامێک لەم بەشەدا نییە.',
                                    'لا توجد إعلانات في هذا القسم.',
                                    'No ads in this filter.'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.black54),
                              ),
                            )
                          : SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: visibleAds.map((ad) {
                                final busy = busyIds.contains(ad.id);
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 9),
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    color: ad.isSponsoredLive
                                        ? const Color(0xFFFFFDF4)
                                        : ad.isSponsorPending
                                            ? const Color(0xFFFFF9E6)
                                            : const Color(0xFFF8FBFE),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: ad.isSponsoredLive
                                          ? const Color(0xFF1877F2)
                                          : ad.isSponsorPending
                                              ? const Color(0xFFF2C94C)
                                              : const Color(0xFFD5E3F2),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${ad.authorName} • ${ad.title}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: navyBlue,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          if (ad.isSponsoredLive)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFE69C),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                ad.isKurdistanVip
                                                    ? '⭐ VIP'
                                                    : '⭐ ${tr(context, 'سپۆنسەر', 'مموّل', 'Sponsored')}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w900,
                                                  color: Color(0xFF7A4F00),
                                                ),
                                              ),
                                            )
                                          else if (ad.isSponsorPending)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFFFF0C2),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '⏳ ${tr(context, 'داوای سپۆنسەر', 'طلب ترويج', 'Pending')} (${ad.sponsorRequestedDays}d)',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: Color(0xFF9A6700),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${locationText(context, ad)} • ${ad.viewsCount} ${tr(context, 'بینین', 'مشاهدة', 'views')} • ${ad.clicksCount} ${tr(context, 'کلیک', 'نقرة', 'clicks')}'
                                        '${ad.isSponsoredLive && ad.sponsorRemainingDays > 0 ? ' • ${ad.sponsorRemainingDays} ${tr(context, 'ڕۆژ ماوە', 'يوم متبقي', 'days left')}' : ''}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.black54,
                                        ),
                                      ),
                                      if (ad.sponsorNote.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${tr(context, 'تێبینی', 'ملاحظة', 'Note')}: ${ad.sponsorNote}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF5A4500),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          FilledButton.icon(
                                            style: FilledButton.styleFrom(
                                              backgroundColor:
                                                  const Color(0xFF14775C),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: busy
                                                ? null
                                                : () => openActivatePicker(ad),
                                            icon: const Icon(Icons.star_rounded,
                                                size: 16),
                                            label: Text(
                                              ad.isSponsoredLive
                                                  ? tr(context, 'نوێکردنەوەی سپۆنسەر',
                                                      'تجديد الترويج',
                                                      'Update sponsor')
                                                  : tr(context, 'چالاککردنی سپۆنسەر',
                                                      'تفعيل الترويج',
                                                      'Activate sponsor'),
                                              style:
                                                  const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                          if (ad.isSponsoredLive ||
                                              ad.isSponsorPending)
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    Colors.redAccent,
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                              onPressed: busy
                                                  ? null
                                                  : () => disableSponsor(ad),
                                              icon: const Icon(
                                                  Icons.cancel_outlined,
                                                  size: 16),
                                              label: Text(
                                                ad.isSponsorPending
                                                    ? tr(context, 'ڕەتکردنەوە',
                                                        'رفض', 'Reject')
                                                    : tr(context, 'لابردنی سپۆنسەر',
                                                        'إيقاف الترويج',
                                                        'Remove sponsor'),
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(tr(context, 'داخستن', 'إغلاق', 'Close')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Future<void> showMyAdsDialog(
    BuildContext context, {
    required String authorRole,
    required String authorName,
    String? doctorId,
    String defaultCategory = 'privateClinics',
    String defaultCity = 'all',
    String defaultPhone = '',
    String defaultAddress = '',
  }) async {
    var ads = await fetchMyAds();
    final isOwner = await isCurrentUserOwner();
    if (!context.mounted) return;
    final busyIds = <String>{};

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> deleteAd(RenmaSmartAdItem ad) async {
            if (ad.id.isEmpty || busyIds.contains(ad.id)) return;
            final ok = await showDialog<bool>(
              context: dialogCtx,
              builder: (confirmCtx) => Directionality(
                textDirection: RenmaLanguageScope.read(context).textDirection,
                child: AlertDialog(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  title: Text(tr(context, 'سڕینەوەی ڕیکلام', 'حذف الإعلان',
                      'Delete ad')),
                  content: Text(tr(
                    context,
                    'دڵنیایت دەتەوێت "${ad.title}" بسڕیتەوە؟',
                    'هل أنت متأكد من حذف "${ad.title}"؟',
                    'Delete "${ad.title}"?',
                  )),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(confirmCtx).pop(false),
                      child:
                          Text(tr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                    ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                      ),
                      onPressed: () => Navigator.of(confirmCtx).pop(true),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: Text(tr(context, 'سڕینەوە', 'حذف', 'Delete')),
                    ),
                  ],
                ),
              ),
            );
            if (ok != true) return;
            setDialogState(() => busyIds.add(ad.id));
            final client = Supabase.instance.client;
            try {
              await client.from(adsTable).delete().eq('id', ad.id);
              if (ad.storagePath.isNotEmpty) {
                try {
                  await client.storage.from(adsBucket).remove([ad.storagePath]);
                } catch (_) {}
              }
              ads = await fetchMyAds();
              if (dialogCtx.mounted) setDialogState(() {});
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(tr(context, 'ڕیکلامەکەت سڕایەوە ✓',
                      'تم حذف إعلانك ✓', 'Your ad was deleted ✓')),
                  backgroundColor: Colors.green.shade700,
                ));
              }
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('$e'),
                  backgroundColor: Colors.redAccent,
                ));
              }
            } finally {
              if (dialogCtx.mounted) {
                setDialogState(() => busyIds.remove(ad.id));
              }
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(Icons.campaign_rounded,
                      color: medicalBlue, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${tr(context, 'ڕیکلامەکانم', 'إعلاناتي', 'My ads')} (${ads.length})',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: navyBlue,
                      ),
                    ),
                  ),
                  if (isOwner)
                    TextButton.icon(
                      onPressed: () async {
                        Navigator.of(dialogCtx).pop();
                        await showOwnerSponsorManagerDialog(context);
                      },
                      icon: const Icon(
                        Icons.workspace_premium_rounded,
                        size: 18,
                        color: Color(0xFFD99B00),
                      ),
                      label: Text(
                        tr(context, 'سپۆنسەرەکان', 'الترويج', 'Sponsors'),
                        style: const TextStyle(
                          color: Color(0xFF8A5A00),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.of(dialogCtx).pop();
                      await showPublishAdDialog(
                        context,
                        authorRole: authorRole,
                        authorName: authorName,
                        doctorId: doctorId,
                        defaultCategory: defaultCategory,
                        defaultCity: defaultCity,
                        defaultPhone: defaultPhone,
                        defaultAddress: defaultAddress,
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(tr(context, 'نوێ', 'جديد', 'New')),
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: ads.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          tr(
                            context,
                            'هێشتا هیچ ڕیکلامێکت بڵاو نەکردووەتەوە.',
                            'لم تنشر أي إعلان بعد.',
                            'You have not published any ads yet.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black54),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: ads.map((ad) {
                            final busy = busyIds.contains(ad.id);
                            final Color badgeBg;
                            final Color badgeFg;
                            final String badgeText;
                            if (ad.hiddenByOwner || !ad.isActive) {
                              badgeBg = const Color(0xFFFDECEC);
                              badgeFg = const Color(0xFFB42318);
                              badgeText = tr(
                                context,
                                'بزرکراوە لە لایەن ئەدمینەوە',
                                'مخفي بواسطة المالك',
                                'Hidden by owner',
                              );
                            } else if (ad.isExpired) {
                              badgeBg = const Color(0xFFFFF4E5);
                              badgeFg = const Color(0xFFB25E09);
                              badgeText = tr(context, 'ماوەی بەسەرچووە',
                                  'منتهي الصلاحية', 'Expired');
                            } else {
                              badgeBg = const Color(0xFFE6F6F0);
                              badgeFg = const Color(0xFF14775C);
                              badgeText = tr(context, 'چالاک (پیشان دەدرێت)',
                                  'نشط (يظهر الآن)', 'Active (live)');
                            }

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FBFE),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: const Color(0xFFD5E3F2),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ad.title.isEmpty
                                              ? categoryLabel(
                                                  context, ad.category)
                                              : ad.title,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            color: navyBlue,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: badgeBg,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Text(
                                                badgeText,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: badgeFg,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEDF7F3),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Text(
                                                '${ad.viewsCount} ${tr(context, 'بینین', 'مشاهدة', 'views')}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF14775C),
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFEEF3FF),
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                              ),
                                              child: Text(
                                                '${ad.clicksCount} ${tr(context, 'کلیک', 'نقرة', 'clicks')}',
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF1D4ED8),
                                                ),
                                              ),
                                            ),
                                            if (ad.isSponsoredLive)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFFFE69C),
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                                child: Text(
                                                  '⭐ ${sponsorPlanLabel(context, ad.sponsorPlan)}'
                                                  '${ad.sponsorRemainingDays > 0 ? ' (${ad.sponsorRemainingDays}d)' : ''}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF7A4F00),
                                                  ),
                                                ),
                                              )
                                            else if (ad.isSponsorPending)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 3,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFFFF3CD),
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                                child: Text(
                                                  '⏳ ${tr(context, 'چاوەڕوانی سپۆنسەر', 'بانتظار الترويج', 'Sponsor pending')}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                    color: Color(0xFF9A6700),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        if (ad.isLiveNow &&
                                            !ad.isSponsoredLive &&
                                            !ad.isSponsorPending) ...[
                                          const SizedBox(height: 7),
                                          OutlinedButton.icon(
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor:
                                                  const Color(0xFF8A5A00),
                                              side: const BorderSide(
                                                color: Color(0xFF1877F2),
                                              ),
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                            onPressed: busy
                                                ? null
                                                : () async {
                                                    final ok =
                                                        await showRequestSponsorDialog(
                                                      context,
                                                      ad,
                                                    );
                                                    if (ok) {
                                                      ads = await fetchMyAds();
                                                      if (dialogCtx.mounted) {
                                                        setDialogState(() {});
                                                      }
                                                    }
                                                  },
                                            icon: const Icon(
                                              Icons.star_rounded,
                                              size: 16,
                                              color: Color(0xFFD99B00),
                                            ),
                                            label: Text(
                                              tr(
                                                context,
                                                'داوای سپۆنسەر (یەکەم ڕیز)',
                                                'طلب ترويج (الصف الأول)',
                                                'Boost / Sponsor ad',
                                              ),
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: tr(context, 'سڕینەوەی ڕیکلامەکەم',
                                        'حذف إعلاني', 'Delete my ad'),
                                    onPressed: busy ? null : () => deleteAd(ad),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: Colors.redAccent,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  child: Text(tr(context, 'داخستن', 'إغلاق', 'Close')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Drop-in compact action bar for Secretary, Pharmacy, and Hospital dashboards.
class RenmaProviderAdsBar extends StatelessWidget {
  const RenmaProviderAdsBar({
    super.key,
    required this.authorRole,
    required this.authorName,
    this.doctorId,
    this.defaultCategory = 'privateClinics',
    this.defaultCity = 'all',
    this.defaultPhone = '',
    this.defaultAddress = '',
    this.onChanged,
  });

  final String authorRole;
  final String authorName;
  final String? doctorId;
  final String defaultCategory;
  final String defaultCity;
  final String defaultPhone;
  final String defaultAddress;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    RenmaLanguageScope.watch(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD5E3F2)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.campaign_rounded,
              color: RenmaSmartAdsService.medicalBlue, size: 22),
          Text(
            RenmaSmartAdsService.tr(
              context,
              'بەشی ڕیکلامەکانی RENMA',
              'إعلانات RENMA',
              'RENMA Ads',
            ),
            style: const TextStyle(
              color: RenmaSmartAdsService.navyBlue,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
          FilledButton.icon(
            onPressed: () async {
              final published = await RenmaSmartAdsService.showPublishAdDialog(
                context,
                authorRole: authorRole,
                authorName: authorName,
                doctorId: doctorId,
                defaultCategory: defaultCategory,
                defaultCity: defaultCity,
                defaultPhone: defaultPhone,
                defaultAddress: defaultAddress,
              );
              if (published) onChanged?.call();
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF0E6B4F),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
            label: Text(
              RenmaSmartAdsService.tr(
                context,
                'بڵاوکردنەوەی ڕیکلام',
                'نشر إعلان',
                'Publish ad',
              ),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              await RenmaSmartAdsService.showMyAdsDialog(
                context,
                authorRole: authorRole,
                authorName: authorName,
                doctorId: doctorId,
                defaultCategory: defaultCategory,
                defaultCity: defaultCity,
                defaultPhone: defaultPhone,
                defaultAddress: defaultAddress,
              );
              onChanged?.call();
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: RenmaSmartAdsService.navyBlue,
              side: const BorderSide(color: Color(0xFF9AC2E4)),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.manage_accounts_outlined, size: 17),
            label: Text(
              RenmaSmartAdsService.tr(
                context,
                'ڕیکلامەکانم',
                'إعلاناتي',
                'My ads',
              ),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Public Sponsored Medical Ads Showcase for the Main App Face & Patient Home.
class RenmaPublicAdsShowcase extends StatefulWidget {
  const RenmaPublicAdsShowcase({
    super.key,
    this.initialCity = 'all',
    this.showHeader = true,
    this.showCategoryFilter = true,
    this.showCityFilter = true,
    this.hideWhenEmpty = false,
    this.compactMode = false,
    this.onBookTap,
  });

  final String initialCity;
  final bool showHeader;
  final bool showCategoryFilter;
  final bool showCityFilter;
  final bool hideWhenEmpty;
  final bool compactMode;
  final void Function(RenmaSmartAdItem ad)? onBookTap;

  @override
  State<RenmaPublicAdsShowcase> createState() => _RenmaPublicAdsShowcaseState();
}

class _RenmaPublicAdsShowcaseState extends State<RenmaPublicAdsShowcase> {
  final PageController _pageController = PageController();
  final Set<String> _recordedViews = <String>{};
  List<RenmaSmartAdItem> _allAds = const [];
  bool _loading = true;
  String _selectedCategory = 'all';
  late String _selectedCity;
  int _activePage = 0;
  bool _detailsDialogOpen = false;
  DateTime? _lastWheelFlip;
  late final int _rotationSeed = math.Random().nextInt(10000);

  @override
  void initState() {
    super.initState();
    _selectedCity = widget.initialCity;
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final ads = await RenmaSmartAdsService.fetchActiveAds();
      if (!mounted) return;
      final sharedAdId = RenmaSmartAdsService.consumePendingSharedAdId();
      setState(() {
        _allAds = ads;
        _loading = false;
        _activePage = 0;
        if (sharedAdId != null && ads.any((a) => a.id == sharedAdId)) {
          _selectedCategory = 'all';
          _selectedCity = 'all';
        }
      });
      if (sharedAdId != null) {
        final targetIndex =
            _filteredAds.indexWhere((a) => a.id == sharedAdId);
        if (targetIndex >= 0) {
          setState(() => _activePage = targetIndex);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (_pageController.hasClients) {
              _pageController.jumpToPage(targetIndex);
            }
            _recordCurrentView();
            unawaited(_openDetailsDialog(targetIndex));
          });
          return;
        }
      }
      _recordCurrentView();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<RenmaSmartAdItem> get _filteredAds {
    final matching = _allAds.where((ad) {
      if (_selectedCategory != 'all' && ad.category != _selectedCategory) {
        return false;
      }
      if (_selectedCity != 'all' &&
          ad.targetCity != 'all' &&
          ad.targetCity != _selectedCity) {
        return false;
      }
      return true;
    }).toList(growable: false);
    return RenmaSmartAdsService.buildSmartFeed(
      matching,
      rotationSeed: _rotationSeed,
    );
  }

  void _recordCurrentView() {
    final items = _filteredAds;
    if (items.isEmpty) return;
    final idx = _activePage.clamp(0, items.length - 1);
    final ad = items[idx];
    if (ad.id.isEmpty || _recordedViews.contains(ad.id)) return;
    _recordedViews.add(ad.id);
    unawaited(RenmaSmartAdsService.recordView(ad.id, baselineCount: ad.viewsCount));
  }

  void _resetPage() {
    _activePage = 0;
    if (_pageController.hasClients) {
      _pageController.jumpToPage(0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _recordCurrentView();
    });
  }

  void _handlePointerSignal(PointerSignalEvent event, int total) {
    if (total <= 1 || event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy.abs() < 12) return;
    final now = DateTime.now();
    if (_lastWheelFlip != null &&
        now.difference(_lastWheelFlip!).inMilliseconds < 320) {
      return;
    }
    if (dy > 0 && _activePage < total - 1) {
      _lastWheelFlip = now;
      _pageController.nextPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    } else if (dy < 0 && _activePage > 0) {
      _lastWheelFlip = now;
      _pageController.previousPage(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  Widget _buildCityDropdown(BuildContext context, bool compact) {
    final cityOptions = <String>[
      'all',
      ...RenmaSmartAdsService.cityDistricts.keys,
    ];
    final isAll = _selectedCity == 'all';
    final selectedText = isAll
        ? RenmaSmartAdsService.tr(
            context,
            'ڕیکلامی کام شار هەڵدەبژێریت؟ (هەموو شارەکان)',
            'أي محافظة تختار لإعلاناتها؟ (كل المحافظات)',
            'Choose city ads (All cities)',
          )
        : '${RenmaSmartAdsService.tr(context, 'شاری هەڵبژێردراو', 'المحافظة المختارة', 'Selected city')}: $_selectedCity';

    return PopupMenuButton<String>(
      tooltip: RenmaSmartAdsService.tr(
        context,
        'هەڵبژاردنی شاری ڕیکلامەکان',
        'اختيار محافظة الإعلانات',
        'Select city for ads',
      ),
      position: PopupMenuPosition.under,
      color: Colors.white,
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (city) {
        if (_selectedCity == city) return;
        setState(() => _selectedCity = city);
        _resetPage();
      },
      itemBuilder: (menuCtx) {
        return cityOptions.map((city) {
          final isSelected = _selectedCity == city;
          final label = city == 'all'
              ? RenmaSmartAdsService.tr(
                  context,
                  'هەموو شارەکان',
                  'جميع المحافظات',
                  'All cities',
                )
              : city;
          return PopupMenuItem<String>(
            value: city,
            height: 40,
            child: Directionality(
              textDirection: RenmaLanguageScope.read(context).textDirection,
              child: Row(
                children: [
                  Icon(
                    isSelected
                        ? Icons.check_circle_rounded
                        : Icons.location_on_outlined,
                    size: 18,
                    color: isSelected
                        ? RenmaSmartAdsService.medicalBlue
                        : const Color(0xFF607489),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w900 : FontWeight.w600,
                        color: isSelected
                            ? RenmaSmartAdsService.navyBlue
                            : Colors.black87,
                        fontFamilyFallback: const [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList();
      },
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 6 : 7,
        ),
        decoration: BoxDecoration(
          color: isAll
              ? Colors.white.withValues(alpha: 0.14)
              : const Color(0xFFF4C542),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isAll ? Colors.white38 : const Color(0xFFF4C542),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.location_on_rounded,
              size: compact ? 16 : 18,
              color: isAll ? const Color(0xFFF4C542) : const Color(0xFF062A42),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                selectedText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isAll ? Colors.white : const Color(0xFF062A42),
                  fontSize: compact ? 11.5 : 12.5,
                  fontWeight: FontWeight.w800,
                  fontFamilyFallback: const [
                    'Noto Sans Arabic',
                    'Tahoma',
                    'Arial',
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 19,
              color: isAll ? Colors.white : const Color(0xFF062A42),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDetailsDialog(int startIndex) async {
    final items = _filteredAds;
    if (items.isEmpty) return;
    final safeIdx = startIndex.clamp(0, items.length - 1);
    if (mounted) {
      setState(() => _detailsDialogOpen = true);
    }
    try {
      await RenmaSmartAdsService.showAdDetailsDialog(
        context,
        items[safeIdx],
        allAds: items,
        initialIndex: safeIdx,
        onBookTap: widget.onBookTap,
        onIndexChanged: (newIndex) {
          if (!mounted || newIndex < 0 || newIndex >= items.length) return;
          if (_activePage != newIndex) {
            setState(() => _activePage = newIndex);
            if (_pageController.hasClients) {
              _pageController.jumpToPage(newIndex);
            }
            _recordCurrentView();
          }
        },
      );
    } finally {
      if (mounted) {
        setState(() => _detailsDialogOpen = false);
      }
    }
  }

  Widget _buildSponsoredCard(
    BuildContext context,
    RenmaSmartAdItem item,
    int index,
    int total,
    bool compact,
  ) {
    final hasCta = item.ctaType != 'none' ||
        item.contactPhone.isNotEmpty ||
        item.clinicAddress.isNotEmpty ||
        (item.clinicLatitude != null && item.clinicLongitude != null) ||
        item.description.isNotEmpty;

    final bool sponsoredLive = item.isSponsoredLive;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(compact ? 14 : 18),
        border: Border.all(
          color: sponsoredLive
              ? const Color(0xFF1877F2)
              : const Color(0xFF9AD3BC),
          width: sponsoredLive ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: sponsoredLive
                ? const Color(0xFFD99B00).withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: sponsoredLive ? 14 : 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: sponsoredLive
                ? const Color(0xFFFFFDF4)
                : const Color(0xFFF2FAF6),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 9 : 12,
              vertical: compact ? 6 : 8,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: compact ? 12 : 15,
                  backgroundColor: RenmaSmartAdsService.navyBlue,
                  child: Icon(
                    RenmaSmartAdsService.roleIcon(item.authorRole),
                    size: compact ? 13 : 15,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: RenmaSmartAdsService.navyBlue,
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 11.5 : 13,
                            fontFamilyFallback: const [
                              'Noto Sans Arabic',
                              'Tahoma',
                              'Arial',
                            ],
                          ),
                        ),
                      ),
                      if (item.isVerified) ...[
                        const SizedBox(width: 3),
                        Icon(
                          Icons.verified_rounded,
                          size: compact ? 13 : 15,
                          color: RenmaSmartAdsService.medicalBlue,
                        ),
                      ],
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: sponsoredLive
                              ? const Color(0xFFFFE69C)
                              : const Color(0xFFE8F1F8),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (sponsoredLive) ...[
                              Icon(
                                Icons.star_rounded,
                                size: compact ? 10.5 : 11.5,
                                color: const Color(0xFF8A5A00),
                              ),
                              const SizedBox(width: 2),
                            ],
                            Text(
                              sponsoredLive
                                  ? (item.isKurdistanVip
                                      ? RenmaSmartAdsService.tr(
                                          context,
                                          'VIP سپۆنسەر',
                                          'VIP ممّول',
                                          'VIP Sponsored',
                                        )
                                      : RenmaSmartAdsService.tr(
                                          context,
                                          'سپۆنسەرکراو',
                                          'ممّول',
                                          'Sponsored',
                                        ))
                                  : RenmaSmartAdsService.shortCategoryBadge(
                                      context,
                                      item.category,
                                    ),
                              style: TextStyle(
                                color: sponsoredLive
                                    ? const Color(0xFF7A4F00)
                                    : const Color(0xFF3E5B74),
                                fontSize: compact ? 9 : 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 12,
                      color: Color(0xFF536B82),
                    ),
                    const SizedBox(width: 2),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: compact ? 86 : 120),
                      child: Text(
                        RenmaSmartAdsService.locationText(context, item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF536B82),
                          fontSize: compact ? 9.5 : 10.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (item.isVideo)
                  _RenmaSharedWebAdVideo(
                    key: ValueKey('shared-ad-video-${item.mediaUrl}-$index'),
                    source: item.mediaUrl,
                    active: !_detailsDialogOpen && index == _activePage,
                    onTapOverride: () => _openDetailsDialog(index),
                    showInlineSoundButton: false,
                    showFullscreenHint: true,
                  )
                else
                  InkWell(
                    onTap: () => _openDetailsDialog(index),
                    child: Container(
                      width: double.infinity,
                      height: double.infinity,
                      color: const Color(0xFFF2FAF6),
                      alignment: Alignment.center,
                      child: Image.network(
                        item.mediaUrl,
                        fit: BoxFit.contain,
                        alignment: Alignment.center,
                        width: double.infinity,
                        height: double.infinity,
                        filterQuality: FilterQuality.medium,
                        errorBuilder: (_, __, ___) => Container(
                          color: const Color(0xFF0A3957),
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: Colors.white70,
                            size: 30,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (total > 1) ...[
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.52),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.swipe_vertical_rounded,
                            color: Colors.white,
                            size: 13,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${index + 1}/$total',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    end: 8,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.42),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(total, (dotIndex) {
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 170),
                              margin: const EdgeInsets.symmetric(vertical: 2.5),
                              width: 5.5,
                              height: dotIndex == _activePage ? 14 : 5.5,
                              decoration: BoxDecoration(
                                color: dotIndex == _activePage
                                    ? Colors.white
                                    : Colors.white54,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            color: Colors.white,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 9 : 12,
              vertical: compact ? 6 : 9,
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => _openDetailsDialog(index),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.title.isNotEmpty)
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: RenmaSmartAdsService.navyBlue,
                              fontWeight: FontWeight.w800,
                              fontSize: compact ? 12 : 13.5,
                              fontFamilyFallback: const [
                                'Noto Sans Arabic',
                                'Tahoma',
                                'Arial',
                              ],
                            ),
                          ),
                        if (item.description.isNotEmpty)
                          Text(
                            item.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: const Color(0xFF536579),
                              fontSize: compact ? 10.5 : 11.5,
                            ),
                          ),
                        const SizedBox(height: 3),
                        ValueListenableBuilder<int>(
                          valueListenable: RenmaSmartAdsService.statsRevision,
                          builder: (_, __, ___) {
                            final views =
                                RenmaSmartAdsService.displayViews(item);
                            final likes =
                                RenmaSmartAdsService.displayLikes(item);
                            final liked =
                                RenmaSmartAdsService.isAdLiked(item.id);
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () =>
                                      RenmaSmartAdsService.toggleLike(item),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          liked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          size: 14,
                                          color: liked
                                              ? const Color(0xFFE11D48)
                                              : const Color(0xFF607489),
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          '$likes',
                                          style: TextStyle(
                                            color: liked
                                                ? const Color(0xFFE11D48)
                                                : const Color(0xFF536579),
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.visibility_outlined,
                                  size: 13.5,
                                  color: RenmaSmartAdsService.medicalBlue,
                                ),
                                const SizedBox(width: 3),
                                Text(
                                  '$views ${RenmaSmartAdsService.tr(context, 'بینین', 'مشاهدة', 'views')}',
                                  style: const TextStyle(
                                    color: Color(0xFF536579),
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () =>
                                      RenmaSmartAdsService.showShareAdSheet(
                                    context,
                                    item,
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.share_rounded,
                                          size: 13.5,
                                          color: RenmaSmartAdsService.navyBlue,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          RenmaSmartAdsService.tr(
                                            context,
                                            'هاوبەشی',
                                            'مشاركة',
                                            'Share',
                                          ),
                                          style: const TextStyle(
                                            color: RenmaSmartAdsService.navyBlue,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                if (hasCta) ...[
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    onPressed: () => _openDetailsDialog(index),
                    icon: Icon(
                      RenmaSmartAdsService.ctaIcon(item.ctaType),
                      size: compact ? 13.5 : 15,
                    ),
                    label: Text(
                      RenmaSmartAdsService.ctaLabel(context, item.ctaType),
                      style: TextStyle(
                        fontSize: compact ? 10.5 : 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: RenmaSmartAdsService.medicalBlue,
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 8 : 10,
                        vertical: compact ? 6 : 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RenmaLanguageScope.watch(context);
    if (!_loading && _allAds.isEmpty && widget.hideWhenEmpty) {
      return const SizedBox.shrink();
    }

    final items = _filteredAds;
    final compact =
        widget.compactMode || MediaQuery.sizeOf(context).width < 700;
    final bool pureTikTokMode =
        !widget.showHeader && !widget.showCategoryFilter && !widget.showCityFilter;
    final cardHeight = pureTikTokMode
        ? (widget.compactMode ? 255.0 : 310.0)
        : (widget.compactMode ? 235.0 : (compact ? 268.0 : 320.0));

    if (pureTikTokMode) {
      if (_loading) {
        return Container(
          width: double.infinity,
          height: 150,
          decoration: BoxDecoration(
            color: const Color(0xFF0F2B5B),
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: const CircularProgressIndicator(color: Colors.white),
        );
      }

      if (items.isEmpty) {
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _load,
          child: Container(
            width: double.infinity,
            height: 145,
            padding: const EdgeInsets.all(14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0F2B5B), Color(0xFF1877F2)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.perm_media_outlined,
                  color: Colors.white,
                  size: 28,
                ),
                const SizedBox(height: 6),
                Text(
                  RenmaSmartAdsService.tr(
                    context,
                    'هێشتا ڕیکلامی چالاک نییە',
                    'لا توجد إعلانات نشطة حالياً',
                    'No active ads right now',
                  ),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    fontFamilyFallback: [
                      'Noto Sans Arabic',
                      'Tahoma',
                      'Arial',
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }

      return SizedBox(
        width: double.infinity,
        height: cardHeight,
        child: Listener(
          onPointerSignal: (event) => _handlePointerSignal(event, items.length),
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: PointerDeviceKind.values.toSet(),
            ),
            child: PageView.builder(
              controller: _pageController,
              scrollDirection: Axis.vertical,
              dragStartBehavior: DragStartBehavior.down,
              physics: const PageScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              itemCount: items.length,
              onPageChanged: (index) {
                setState(() => _activePage = index);
                _recordCurrentView();
              },
              itemBuilder: (context, index) => _buildSponsoredCard(
                context,
                items[index],
                index,
                items.length,
                widget.compactMode,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(widget.compactMode ? 10 : (compact ? 12 : 16)),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F2B5B), Color(0xFF1877F2)],
        ),
        borderRadius: BorderRadius.circular(widget.compactMode ? 16 : 22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader)
          Row(
            children: [
              Icon(
                Icons.campaign_rounded,
                color: const Color(0xFFF4C542),
                size: widget.compactMode ? 20 : 24,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  RenmaSmartAdsService.tr(
                    context,
                    'ڕیکلامە پزیشکییە باوەڕپێکراوەکانی RENMA',
                    'إعلانات RENMA الطبية الموثّقة',
                    'RENMA Verified Medical Ads',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: widget.compactMode ? 12.5 : (compact ? 14 : 16),
                    fontFamilyFallback: const [
                      'Noto Sans Arabic',
                      'Tahoma',
                      'Arial',
                    ],
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: RenmaSmartAdsService.tr(
                  context,
                  'نوێکردنەوە',
                  'تحديث',
                  'Refresh',
                ),
                onPressed: _loading ? null : _load,
                icon: Icon(
                  Icons.refresh_rounded,
                  color: Colors.white,
                  size: widget.compactMode ? 18 : 20,
                ),
              ),
            ],
          ),
          if (widget.showCategoryFilter) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: const [
                  'all',
                  'privateClinics',
                  'privateHospitals',
                  'pharmacies',
                ].map((cat) {
                  final selected = _selectedCategory == cat;
                  final count = cat == 'all'
                      ? _allAds.length
                      : _allAds.where((a) => a.category == cat).length;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () {
                        setState(() => _selectedCategory = cat);
                        _resetPage();
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compactMode ? 9 : 11,
                          vertical: widget.compactMode ? 5 : 6,
                        ),
                        decoration: BoxDecoration(
                          color: selected
                              ? const Color(0xFFE2F3FF)
                              : const Color(0xFF0C4C72),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: selected
                                ? const Color(0xFF56C9FA)
                                : Colors.white38,
                            width: selected ? 1.4 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              RenmaSmartAdsService.categoryIcon(cat),
                              size: widget.compactMode ? 13.5 : 15,
                              color: selected
                                  ? RenmaSmartAdsService.navyBlue
                                  : Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '${RenmaSmartAdsService.categoryLabel(context, cat)} ($count)',
                              style: TextStyle(
                                color: selected
                                    ? RenmaSmartAdsService.navyBlue
                                    : Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: widget.compactMode ? 11 : 12,
                                fontFamilyFallback: const [
                                  'Noto Sans Arabic',
                                  'Tahoma',
                                  'Arial',
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          if (widget.showCityFilter) ...[
            const SizedBox(height: 7),
            _buildCityDropdown(context, widget.compactMode),
          ],
          SizedBox(height: widget.compactMode ? 8 : 12),
          if (_loading)
            SizedBox(
              height: widget.compactMode ? 105 : 150,
              child: const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            )
          else if (items.isEmpty)
            Container(
              height: widget.compactMode ? 102 : 145,
              padding: const EdgeInsets.all(12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF0C527A).withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFF98DFFF), width: 1.1),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.perm_media_outlined,
                    color: Colors.white,
                    size: widget.compactMode ? 24 : 32,
                  ),
                  const SizedBox(height: 5),
                  Text(
                    RenmaSmartAdsService.tr(
                      context,
                      'لەم پۆل یان شارەدا هێشتا ڕیکلامی چالاک نییە',
                      'لا توجد إعلانات نشطة في هذه الفئة أو المحافظة حالياً',
                      'No active ads in this category or city right now',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: widget.compactMode ? 12 : 14,
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: cardHeight,
              child: Stack(
                children: [
                  ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: PointerDeviceKind.values.toSet(),
                    ),
                    child: PageView.builder(
                      controller: _pageController,
                      scrollDirection: Axis.vertical,
                      dragStartBehavior: DragStartBehavior.down,
                      physics: const PageScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      itemCount: items.length,
                      onPageChanged: (index) {
                        setState(() => _activePage = index);
                        _recordCurrentView();
                      },
                      itemBuilder: (context, index) => _buildSponsoredCard(
                        context,
                        items[index],
                        index,
                        items.length,
                        widget.compactMode,
                      ),
                    ),
                  ),
                  if (items.length > 1)
                    PositionedDirectional(
                      start: 8,
                      top: 0,
                      bottom: 0,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton.filled(
                              visualDensity: VisualDensity.compact,
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    Colors.black.withValues(alpha: 0.42),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(30, 30),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: _activePage > 0
                                  ? () => _pageController.previousPage(
                                        duration:
                                            const Duration(milliseconds: 240),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                              icon: const Icon(
                                Icons.keyboard_arrow_up_rounded,
                                size: 20,
                              ),
                            ),
                            const SizedBox(height: 6),
                            IconButton.filled(
                              visualDensity: VisualDensity.compact,
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    Colors.black.withValues(alpha: 0.42),
                                foregroundColor: Colors.white,
                                minimumSize: const Size(30, 30),
                                padding: EdgeInsets.zero,
                              ),
                              onPressed: _activePage < items.length - 1
                                  ? () => _pageController.nextPage(
                                        duration:
                                            const Duration(milliseconds: 240),
                                        curve: Curves.easeOut,
                                      )
                                  : null,
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 20,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _RenmaWebVideoController extends ChangeNotifier {
  bool _playing = false;
  bool _muted = false;
  VoidCallback? _togglePlayCallback;
  VoidCallback? _toggleMuteCallback;

  bool get isPlaying => _playing;
  bool get isMuted => _muted;

  void _attach({
    required VoidCallback onTogglePlay,
    required VoidCallback onToggleMute,
    required bool playing,
    required bool muted,
  }) {
    _togglePlayCallback = onTogglePlay;
    _toggleMuteCallback = onToggleMute;
    _playing = playing;
    _muted = muted;
  }

  void _detach() {
    _togglePlayCallback = null;
    _toggleMuteCallback = null;
  }

  void _syncState({bool? playing, bool? muted}) {
    bool changed = false;
    if (playing != null && _playing != playing) {
      _playing = playing;
      changed = true;
    }
    if (muted != null && _muted != muted) {
      _muted = muted;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void togglePlay() => _togglePlayCallback?.call();
  void toggleMute() => _toggleMuteCallback?.call();
}

class _RenmaAdDetailsPagerDialog extends StatefulWidget {
  const _RenmaAdDetailsPagerDialog({
    required this.ads,
    required this.initialIndex,
    this.onIndexChanged,
    this.onBookTap,
  });

  final List<RenmaSmartAdItem> ads;
  final int initialIndex;
  final ValueChanged<int>? onIndexChanged;
  final void Function(RenmaSmartAdItem ad)? onBookTap;

  @override
  State<_RenmaAdDetailsPagerDialog> createState() =>
      _RenmaAdDetailsPagerDialogState();
}

class _RenmaAdDetailsPagerDialogState
    extends State<_RenmaAdDetailsPagerDialog> {
  late final PageController _pageController;
  final FocusNode _keyboardFocusNode = FocusNode();
  final Set<String> _recordedIds = <String>{};
  final Map<int, _RenmaWebVideoController> _videoControllers =
      <int, _RenmaWebVideoController>{};
  final Set<String> _expandedDescIds = <String>{};
  late int _currentIndex;
  late int _currentVirtualPage;
  late bool _isLooping;
  DateTime? _lastWheelFlip;
  bool _fillVideoCover = true;
  bool _fillImageCover = false;
  bool _showLikeBurst = false;

  static const List<Shadow> _overlayTextShadows = <Shadow>[
    Shadow(color: Color(0xCC000000), blurRadius: 8, offset: Offset(0, 1)),
    Shadow(color: Color(0x88000000), blurRadius: 14, offset: Offset(0, 2)),
  ];

  int _realIndexOf(int virtualPage) {
    final total = widget.ads.length;
    if (total <= 1) return 0;
    return ((virtualPage % total) + total) % total;
  }

  void _goToNextAd() {
    if (widget.ads.length <= 1 || !_pageController.hasClients) return;
    _pageController.nextPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  void _goToPreviousAd() {
    if (widget.ads.length <= 1 || !_pageController.hasClients) return;
    if (!_isLooping && _currentVirtualPage <= 0) return;
    _pageController.previousPage(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOut,
    );
  }

  @override
  void initState() {
    super.initState();
    final total = widget.ads.length;
    _currentIndex = widget.initialIndex.clamp(0, math.max(0, total - 1));
    _isLooping = total > 1;
    final loopBase = _isLooping ? (10000 ~/ total) * total : 0;
    _currentVirtualPage = loopBase + _currentIndex;
    _pageController = PageController(initialPage: _currentVirtualPage);
    final firstAd = widget.ads[_currentIndex];
    if (firstAd.id.isNotEmpty) {
      _recordedIds.add(firstAd.id);
      if (RenmaSmartAdsService.displayViews(firstAd) == 0) {
        unawaited(RenmaSmartAdsService.recordView(
          firstAd.id,
          baselineCount: firstAd.viewsCount,
        ));
      }
    }
  }

  _RenmaWebVideoController _videoControllerFor(int pageIndex) {
    return _videoControllers.putIfAbsent(
      pageIndex,
      () => _RenmaWebVideoController(),
    );
  }

  @override
  void dispose() {
    for (final c in _videoControllers.values) {
      c.dispose();
    }
    _videoControllers.clear();
    _keyboardFocusNode.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _handlePageChanged(int virtualIndex) {
    final realIndex = _realIndexOf(virtualIndex);
    setState(() {
      _currentVirtualPage = virtualIndex;
      _currentIndex = realIndex;
    });
    widget.onIndexChanged?.call(realIndex);
    final ad = widget.ads[realIndex];
    if (ad.id.isNotEmpty && !_recordedIds.contains(ad.id)) {
      _recordedIds.add(ad.id);
      unawaited(
        RenmaSmartAdsService.recordView(ad.id, baselineCount: ad.viewsCount),
      );
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (widget.ads.length <= 1 || event is! PointerScrollEvent) return;
    final dy = event.scrollDelta.dy;
    if (dy.abs() < 10) return;
    final now = DateTime.now();
    if (_lastWheelFlip != null &&
        now.difference(_lastWheelFlip!).inMilliseconds < 280) {
      return;
    }
    if (dy > 0) {
      _lastWheelFlip = now;
      _goToNextAd();
    } else if (dy < 0) {
      _lastWheelFlip = now;
      _goToPreviousAd();
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
        event.logicalKey == LogicalKeyboardKey.pageDown) {
      _goToNextAd();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
        event.logicalKey == LogicalKeyboardKey.pageUp) {
      _goToPreviousAd();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _triggerDoubleTapLike(RenmaSmartAdItem ad) {
    if (!RenmaSmartAdsService.isAdLiked(ad.id)) {
      unawaited(RenmaSmartAdsService.toggleLike(ad));
    }
    setState(() => _showLikeBurst = true);
    Future<void>.delayed(const Duration(milliseconds: 650), () {
      if (mounted) setState(() => _showLikeBurst = false);
    });
  }

  Widget _buildRailItem({
    required IconData icon,
    required String label,
    Color iconColor = Colors.white,
    Color? badgeBg,
    VoidCallback? onTap,
    VoidCallback? onPointerDown,
  }) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: badgeBg ?? Colors.black.withValues(alpha: 0.34),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.24),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            color: iconColor,
            size: 25,
            shadows: _overlayTextShadows,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            fontWeight: FontWeight.w800,
            shadows: _overlayTextShadows,
            fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
          ),
        ),
      ],
    );

    if (onPointerDown != null) {
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onPointerDown(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: content,
        ),
      );
    }
    if (onTap != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: content,
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: content,
    );
  }

  Widget _buildFullScreenMedia(
    BuildContext context,
    RenmaSmartAdItem ad,
    int virtualIndex,
  ) {
    if (ad.isVideo) {
      final ctrl = _videoControllerFor(virtualIndex);
      return _RenmaSharedWebAdVideo(
        key: ValueKey('fullscreen-ad-video-${ad.mediaUrl}-$virtualIndex'),
        source: ad.mediaUrl,
        active: virtualIndex == _currentVirtualPage,
        fillCover: _fillVideoCover,
        autoPlayWhenActive: true,
        showInlineSoundButton: false,
        controller: ctrl,
        onDoubleTap: () => _triggerDoubleTapLike(ad),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: () => _triggerDoubleTapLike(ad),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Edge-to-edge full-bleed background so behind all controls is always media
          Opacity(
            opacity: _fillImageCover ? 1.0 : 0.32,
            child: Image.network(
              ad.mediaUrl,
              fit: BoxFit.cover,
              alignment: Alignment.center,
              width: double.infinity,
              height: double.infinity,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, __, ___) => Container(color: Colors.black),
            ),
          ),
          if (!_fillImageCover)
            Image.network(
              ad.mediaUrl,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              width: double.infinity,
              height: double.infinity,
              filterQuality: FilterQuality.high,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  Widget _buildAdPage(
    BuildContext context,
    RenmaSmartAdItem ad,
    int realIndex,
    int virtualIndex,
  ) {
    final hasGps = ad.clinicLatitude != null && ad.clinicLongitude != null;
    final navUrl = RenmaSmartAdsService.buildNavigationUrl(ad);
    final hasReadableAddress = ad.clinicAddress.isNotEmpty &&
        !RenmaSmartAdsService.isExternalMapsUrl(ad.clinicAddress) &&
        RenmaSmartAdsService.tryParseCoordinates(ad.clinicAddress) == null;
    final isDescExpanded = _expandedDescIds.contains(ad.id);
    final videoCtrl = ad.isVideo ? _videoControllerFor(virtualIndex) : null;
    final bool fillEnabled = ad.isVideo ? _fillVideoCover : _fillImageCover;

    return Stack(
      fit: StackFit.expand,
      children: [
        // 1. Full-screen video or image directly behind ALL tools/controls
        Positioned.fill(
          child: ColoredBox(
            color: Colors.black,
            child: _buildFullScreenMedia(context, ad, virtualIndex),
          ),
        ),

        // 2. Top subtle gradient so top icons stay readable over bright scenes
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: 112,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xAA000000), Colors.transparent],
                ),
              ),
            ),
          ),
        ),

        // 3. Bottom subtle gradient so captions & actions stay readable while video shows behind
        const Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          height: 270,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Color(0xD9000000),
                    Color(0x7A000000),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
        ),

        // 4. Double-tap heart flash feedback
        if (_showLikeBurst)
          const Center(
            child: IgnorePointer(
              child: Icon(
                Icons.favorite_rounded,
                color: Color(0xEEFF2D55),
                size: 88,
              ),
            ),
          ),

        // 5. Top floating bar (Back/Close, Sponsored badge, Fill/Fit toggle, Counter)
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Row(
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: 0.42),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.all(9),
                        child: Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: ad.isSponsoredLive
                          ? const Color(0xD9F4C542)
                          : Colors.black.withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: ad.isSponsoredLive
                            ? const Color(0xFFFFE69C)
                            : Colors.white24,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (ad.isSponsoredLive) ...[
                          const Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: Color(0xFF3A2400),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          ad.isSponsoredLive
                              ? (ad.isKurdistanVip
                                  ? RenmaSmartAdsService.tr(
                                      context,
                                      'VIP سپۆنسەر',
                                      'VIP ممّول',
                                      'VIP Sponsored',
                                    )
                                  : RenmaSmartAdsService.tr(
                                      context,
                                      'سپۆنسەرکراو',
                                      'ممّول',
                                      'Sponsored',
                                    ))
                              : RenmaSmartAdsService.shortCategoryBadge(
                                  context,
                                  ad.category,
                                ),
                          style: TextStyle(
                            color: ad.isSponsoredLive
                                ? const Color(0xFF3A2400)
                                : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            fontFamilyFallback: const [
                              'Noto Sans Arabic',
                              'Tahoma',
                              'Arial',
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Tooltip(
                    message: fillEnabled
                        ? RenmaSmartAdsService.tr(
                            context,
                            'پیشاندانی تەواوی چوارچێوە',
                            'عرض الإطار بالكامل',
                            'Fit entire frame',
                          )
                        : RenmaSmartAdsService.tr(
                            context,
                            'پڕکردنی شاشە',
                            'ملء الشاشة',
                            'Fill screen',
                          ),
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.42),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          setState(() {
                            if (ad.isVideo) {
                              _fillVideoCover = !_fillVideoCover;
                            } else {
                              _fillImageCover = !_fillImageCover;
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            fillEnabled
                                ? Icons.fit_screen_rounded
                                : Icons.fullscreen_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (widget.ads.length > 1) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.46),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.swipe_vertical_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${realIndex + 1}/${widget.ads.length}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),

        // 6. Side TikTok Action Rail (Avatar, Like, Views, Clicks, Sound, Location, Up/Down)
        PositionedDirectional(
          end: 12,
          bottom: 24,
          child: SafeArea(
            top: false,
            child: ValueListenableBuilder<int>(
              valueListenable: RenmaSmartAdsService.statsRevision,
              builder: (_, __, ___) {
                final views = RenmaSmartAdsService.displayViews(ad);
                final clicks = RenmaSmartAdsService.displayClicks(ad);
                final likes = RenmaSmartAdsService.displayLikes(ad);
                final liked = RenmaSmartAdsService.isAdLiked(ad.id);

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Creator / Clinic avatar with verified badge
                    SizedBox(
                      width: 50,
                      height: 54,
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: RenmaSmartAdsService.navyBlue,
                              border: Border.all(
                                color: ad.isSponsoredLive
                                    ? const Color(0xFFF4C542)
                                    : Colors.white,
                                width: 2,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x66000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Icon(
                              RenmaSmartAdsService.roleIcon(ad.authorRole),
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          if (ad.isVerified)
                            Positioned(
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.verified_rounded,
                                  size: 14,
                                  color: RenmaSmartAdsService.medicalBlue,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Active Like Button
                    _buildRailItem(
                      icon: liked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      iconColor:
                          liked ? const Color(0xFFFF2D55) : Colors.white,
                      badgeBg: liked
                          ? const Color(0x55FF2D55)
                          : Colors.black.withValues(alpha: 0.34),
                      label: '$likes',
                      onTap: () => RenmaSmartAdsService.toggleLike(ad),
                    ),

                    // Live Views Counter
                    _buildRailItem(
                      icon: Icons.visibility_rounded,
                      label: '$views',
                    ),

                    // Live Clicks Counter
                    _buildRailItem(
                      icon: Icons.ads_click_rounded,
                      label: '$clicks',
                    ),

                    // Direct Video Sound / Mute Control (when ad is video)
                    if (videoCtrl != null)
                      AnimatedBuilder(
                        animation: videoCtrl,
                        builder: (_, __) {
                          final muted = videoCtrl.isMuted;
                          return _buildRailItem(
                            icon: muted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            iconColor: Colors.white,
                            badgeBg: muted
                                ? const Color(0xD9B42318)
                                : Colors.black.withValues(alpha: 0.34),
                            label: muted
                                ? RenmaSmartAdsService.tr(
                                    context, 'بێدەنگ', 'صامت', 'Muted')
                                : RenmaSmartAdsService.tr(
                                    context, 'دەنگ', 'الصوت', 'Sound'),
                            onPointerDown: videoCtrl.toggleMute,
                          );
                        },
                      ),

                    // Location ("شوێن") direct GPS navigation on rail
                    if (navUrl.isNotEmpty)
                      _buildRailItem(
                        icon: hasGps
                            ? Icons.directions_rounded
                            : Icons.location_on_rounded,
                        iconColor: hasGps
                            ? const Color(0xFF4ADE80)
                            : Colors.white,
                        label: RenmaSmartAdsService.tr(
                          context,
                          'شوێن',
                          'الموقع',
                          'Location',
                        ),
                        onTap: () {
                          unawaited(RenmaSmartAdsService.recordClick(
                            ad.id,
                            baselineCount: ad.clicksCount,
                          ));
                          RenmaSmartAdsService.openExternalUrl(navUrl);
                        },
                      ),

                    // Share ("هاوبەشی") action on rail
                    _buildRailItem(
                      icon: Icons.share_rounded,
                      label: RenmaSmartAdsService.tr(
                        context,
                        'هاوبەشی',
                        'مشاركة',
                        'Share',
                      ),
                      onTap: () => RenmaSmartAdsService.showShareAdSheet(
                        context,
                        ad,
                      ),
                    ),

                    // Vertical Prev/Next Arrows when multiple ads exist
                    if (widget.ads.length > 1) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Material(
                            color: Colors.black.withValues(alpha: 0.42),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _goToPreviousAd,
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Material(
                            color: Colors.black.withValues(alpha: 0.42),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _goToNextAd,
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),

        // 7. Bottom Floating Caption & Action Pills (transparent over the video)
        PositionedDirectional(
          start: 14,
          end: 82,
          bottom: 20,
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Author Name + Verified + City
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        ad.authorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          shadows: _overlayTextShadows,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                    ),
                    if (ad.isVerified) ...[
                      const SizedBox(width: 5),
                      const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: Color(0xFF4CC9F0),
                        shadows: _overlayTextShadows,
                      ),
                    ],
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '• ${RenmaSmartAdsService.locationText(context, ad)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          shadows: _overlayTextShadows,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                    ),
                  ],
                ),

                if (ad.title.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    ad.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      shadows: _overlayTextShadows,
                      fontFamilyFallback: [
                        'Noto Sans Arabic',
                        'Tahoma',
                        'Arial',
                      ],
                    ),
                  ),
                ],

                if (ad.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        if (isDescExpanded) {
                          _expandedDescIds.remove(ad.id);
                        } else {
                          _expandedDescIds.add(ad.id);
                        }
                      });
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          ad.description,
                          maxLines: isDescExpanded ? 8 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xF0FFFFFF),
                            fontSize: 13,
                            height: 1.45,
                            shadows: _overlayTextShadows,
                            fontFamilyFallback: [
                              'Noto Sans Arabic',
                              'Tahoma',
                              'Arial',
                            ],
                          ),
                        ),
                        if (ad.description.length > 70)
                          Text(
                            isDescExpanded
                                ? RenmaSmartAdsService.tr(
                                    context, 'کەمتر', 'أقل', 'Less')
                                : RenmaSmartAdsService.tr(
                                    context, '...زیاتر', '...المزيد', '...more'),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              shadows: _overlayTextShadows,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (ad.contactPhone.isNotEmpty)
                      FilledButton.icon(
                        onPressed: () {
                          unawaited(RenmaSmartAdsService.recordClick(
                            ad.id,
                            baselineCount: ad.clicksCount,
                          ));
                          RenmaSmartAdsService.openExternalUrl(
                            'tel:${ad.contactPhone}',
                          );
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xE614775C),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: const Icon(Icons.call_rounded, size: 15),
                        label: Text(
                          '${RenmaSmartAdsService.tr(context, 'پەیوەندی', 'اتصال', 'Call')} • ${ad.contactPhone}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    if (navUrl.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () {
                          unawaited(RenmaSmartAdsService.recordClick(
                            ad.id,
                            baselineCount: ad.clicksCount,
                          ));
                          RenmaSmartAdsService.openExternalUrl(navUrl);
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: hasGps
                              ? const Color(0xCC0D4F3C)
                              : Colors.black.withValues(alpha: 0.42),
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: hasGps
                                ? const Color(0xFF4ADE80)
                                : Colors.white38,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: Icon(
                          hasGps
                              ? Icons.directions_rounded
                              : Icons.location_on_outlined,
                          size: 16,
                          color: hasGps
                              ? const Color(0xFF86EFAC)
                              : Colors.white,
                        ),
                        label: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 215),
                          child: Text(
                            hasReadableAddress
                                ? '${RenmaSmartAdsService.tr(context, 'شوێن', 'الموقع', 'Location')}: ${ad.clinicAddress}'
                                : RenmaSmartAdsService.tr(
                                    context,
                                    'شوێن • گەیاندن بە GPS',
                                    'الموقع • التوجيه عبر GPS',
                                    'Location • GPS Directions',
                                  ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              fontFamilyFallback: [
                                'Noto Sans Arabic',
                                'Tahoma',
                                'Arial',
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (ad.ctaType == 'book' && widget.onBookTap != null)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onBookTap!(ad);
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xE60077B6),
                          foregroundColor: Colors.white,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        icon: const Icon(Icons.event_available_rounded,
                            size: 15),
                        label: Text(
                          RenmaSmartAdsService.tr(
                            context,
                            'چوون بۆ نۆرەگرتن',
                            'الانتقال لحجز موعد',
                            'Book appointment',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: RenmaLanguageScope.read(context).textDirection,
      child: Focus(
        focusNode: _keyboardFocusNode,
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: Dialog(
          backgroundColor: Colors.black,
          surfaceTintColor: Colors.transparent,
          insetPadding: EdgeInsets.zero,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          child: SizedBox.expand(
            child: Listener(
              onPointerSignal: _handlePointerSignal,
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: PointerDeviceKind.values.toSet(),
                ),
                child: PageView.builder(
                  controller: _pageController,
                  scrollDirection: Axis.vertical,
                  dragStartBehavior: DragStartBehavior.down,
                  physics: const PageScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  itemCount: _isLooping ? null : widget.ads.length,
                  onPageChanged: _handlePageChanged,
                  itemBuilder: (pageCtx, virtualIndex) {
                    final realIndex = _realIndexOf(virtualIndex);
                    return _buildAdPage(
                      pageCtx,
                      widget.ads[realIndex],
                      realIndex,
                      virtualIndex,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RenmaSharedWebAdVideo extends StatefulWidget {
  const _RenmaSharedWebAdVideo({
    super.key,
    required this.source,
    required this.active,
    this.fillCover = false,
    this.autoPlayWhenActive = false,
    this.showInlineSoundButton = true,
    this.showFullscreenHint = false,
    this.onTapOverride,
    this.onDoubleTap,
    this.controller,
  });

  final String source;
  final bool active;
  final bool fillCover;
  final bool autoPlayWhenActive;
  final bool showInlineSoundButton;
  final bool showFullscreenHint;
  final VoidCallback? onTapOverride;
  final VoidCallback? onDoubleTap;
  final _RenmaWebVideoController? controller;

  @override
  State<_RenmaSharedWebAdVideo> createState() => _RenmaSharedWebAdVideoState();
}

class _RenmaSharedWebAdVideoState extends State<_RenmaSharedWebAdVideo> {
  static int _serial = 0;
  late final String _viewType;
  late final html.VideoElement _video;
  StreamSubscription<html.Event>? _playSub;
  StreamSubscription<html.Event>? _pauseSub;
  StreamSubscription<html.Event>? _volumeSub;
  Offset? _pointerDownPos;
  DateTime? _lastTapAt;
  bool _playing = false;
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'renma-shared-ad-video-${_serial++}';
    _video = html.VideoElement()
      ..src = widget.source
      ..autoplay = false
      ..loop = true
      ..defaultMuted = false
      ..muted = false
      ..volume = 1.0
      ..controls = false
      ..preload = 'auto';
    _video.removeAttribute('muted');
    _video.setAttribute('playsinline', 'true');
    _video.setAttribute('webkit-playsinline', 'true');
    _video.style
      ..height = '100%'
      ..width = '100%'
      ..maxHeight = '100%'
      ..maxWidth = '100%'
      ..display = 'block'
      ..objectFit = widget.fillCover ? 'cover' : 'contain'
      ..objectPosition = 'center center'
      ..backgroundColor = widget.fillCover ? '#000000' : '#075E54'
      ..pointerEvents = 'none';

    _playSub = _video.onPlay.listen((_) {
      if (mounted && !_playing) {
        setState(() => _playing = true);
      }
      widget.controller?._syncState(playing: true);
    });
    _pauseSub = _video.onPause.listen((_) {
      if (mounted && _playing) {
        setState(() => _playing = false);
      }
      widget.controller?._syncState(playing: false);
    });
    _volumeSub = _video.onVolumeChange.listen((_) {
      final isNowMuted = _video.muted || _video.volume <= 0.01;
      if (mounted && _muted != isNowMuted) {
        setState(() => _muted = isNowMuted);
      }
      widget.controller?._syncState(muted: isNowMuted);
    });

    widget.controller?._attach(
      onTogglePlay: _togglePlayback,
      onToggleMute: _toggleMute,
      playing: _playing,
      muted: _muted,
    );

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) => _video,
    );

    if (widget.autoPlayWhenActive && widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.active) {
          _startPlaybackWithFallback();
        }
      });
    }
  }

  @override
  void didUpdateWidget(covariant _RenmaSharedWebAdVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      widget.controller?._attach(
        onTogglePlay: _togglePlayback,
        onToggleMute: _toggleMute,
        playing: _playing,
        muted: _muted,
      );
    }
    if (oldWidget.fillCover != widget.fillCover) {
      _video.style.objectFit = widget.fillCover ? 'cover' : 'contain';
      _video.style.backgroundColor = widget.fillCover ? '#000000' : '#075E54';
    }
    if (!widget.active && oldWidget.active) {
      _video.pause();
      if (_playing) setState(() => _playing = false);
      widget.controller?._syncState(playing: false);
    } else if (widget.active && !oldWidget.active && widget.autoPlayWhenActive) {
      _startPlaybackWithFallback();
    }
  }

  void _applyAudioState(bool muted) {
    _video.defaultMuted = muted;
    _video.muted = muted;
    if (muted) {
      _video.setAttribute('muted', '');
      _video.volume = 0.0;
    } else {
      _video.removeAttribute('muted');
      _video.volume = 1.0;
    }
    widget.controller?._syncState(muted: muted);
  }

  void _startPlaybackWithFallback() {
    if (!widget.active) return;
    _applyAudioState(_muted);
    final playFuture = _video.play();
    if (mounted && !_playing) setState(() => _playing = true);
    widget.controller?._syncState(playing: true);
    unawaited(playFuture.catchError((Object _) async {
      // Browser blocked unmuted autoplay: fall back to muted play so video starts smoothly
      _applyAudioState(true);
      if (mounted) setState(() => _muted = true);
      try {
        await _video.play();
      } catch (_) {
        if (mounted) setState(() => _playing = false);
        widget.controller?._syncState(playing: false);
      }
    }));
  }

  void _togglePlayback() {
    if (!widget.active) return;
    if (!_video.paused && _playing) {
      _video.pause();
      setState(() => _playing = false);
      widget.controller?._syncState(playing: false);
      return;
    }
    _startPlaybackWithFallback();
  }

  void _toggleMute() {
    final nextMuted = !_muted;
    _applyAudioState(nextMuted);
    setState(() => _muted = nextMuted);
    if (!nextMuted && _video.paused && widget.active) {
      unawaited(_video.play().catchError((Object _) {}));
      setState(() => _playing = true);
      widget.controller?._syncState(playing: true);
    }
  }

  void _handleSurfaceTap() {
    if (widget.onTapOverride != null) {
      widget.onTapOverride!();
      return;
    }
    final now = DateTime.now();
    if (widget.onDoubleTap != null &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!).inMilliseconds < 290) {
      _lastTapAt = null;
      widget.onDoubleTap!();
      if (_video.paused && widget.active) {
        _startPlaybackWithFallback();
      }
      return;
    }
    _lastTapAt = now;
    _togglePlayback();
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _playSub?.cancel();
    _pauseSub?.cancel();
    _volumeSub?.cancel();
    _video.pause();
    _video.src = '';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: HtmlElementView(
            viewType: _viewType,
            hitTestBehavior: PlatformViewHitTestBehavior.transparent,
          ),
        ),
        Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) => _pointerDownPos = e.position,
          onPointerUp: (e) {
            final start = _pointerDownPos;
            _pointerDownPos = null;
            if (start != null && (e.position - start).distance < 10) {
              _handleSurfaceTap();
            }
          },
          onPointerCancel: (_) => _pointerDownPos = null,
          child: Center(
            child: AnimatedOpacity(
              opacity: _playing ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: const CircleAvatar(
                radius: 28,
                backgroundColor: Color(0xAA000000),
                child: Icon(
                  Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 38,
                ),
              ),
            ),
          ),
        ),
        if (widget.showFullscreenHint)
          PositionedDirectional(
            bottom: 8,
            end: 8,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.56),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.white30, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.fullscreen_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      RenmaSmartAdsService.tr(
                        context,
                        'شاشەی تەواو',
                        'ملء الشاشة',
                        'Full screen',
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        fontFamilyFallback: [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (widget.showInlineSoundButton)
          PositionedDirectional(
            bottom: 8,
            end: 8,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _toggleMute(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: _muted
                      ? const Color(0xD9B42318)
                      : const Color(0xB8000000),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white38, width: 0.8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _muted
                          ? RenmaSmartAdsService.tr(
                              context, 'دەنگ بکەرەوە', 'تفعيل الصوت', 'Unmute')
                          : RenmaSmartAdsService.tr(
                              context, 'دەنگ', 'الصوت', 'Sound'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        fontFamilyFallback: [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}


