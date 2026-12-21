// ignore_for_file: deprecated_member_use
// RENMA HEALTH — Owner Dashboard (Phase 3: Smart Medical Ads & Moderation)
// Additive owner management screen. Does NOT modify Portal / booking files.
// Requires 01_RENMA_OWNER_DASHBOARD_SETUP.sql, 02_RENMA_OWNER_GRANT.sql,
// 03_RENMA_ADVERTISEMENTS_SETUP.sql, 04_RENMA_ADS_PUBLIC_READ_FIX.sql,
// and 05_RENMA_SMART_ADS_PHASE3.sql.
// NO service_role key here. Every operation is authorized on the server.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';
import 'renma_owner_appointment_trend.dart';
import 'login_screen.dart';
import 'renma_smart_ads.dart';

class _RenmaOwnerAdItem {
  const _RenmaOwnerAdItem({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.mediaKind,
    required this.storagePath,
    required this.mediaUrl,
    required this.isActive,
    required this.hiddenByOwner,
    required this.authorRole,
    required this.authorName,
    required this.isVerified,
    required this.targetCity,
    required this.targetDistrict,
    required this.ctaType,
    required this.contactPhone,
    required this.clinicAddress,
    required this.viewsCount,
    required this.clicksCount,
    this.doctorId,
    this.clinicLatitude,
    this.clinicLongitude,
    this.startsAt,
    this.expiresAt,
    this.createdAt,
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
  final String storagePath;
  final String mediaUrl;
  final bool isActive;
  final bool hiddenByOwner;
  final String authorRole;
  final String authorName;
  final String? doctorId;
  final bool isVerified;
  final String targetCity;
  final String targetDistrict;
  final String ctaType;
  final String contactPhone;
  final String clinicAddress;
  final double? clinicLatitude;
  final double? clinicLongitude;
  final DateTime? startsAt;
  final DateTime? expiresAt;
  final int viewsCount;
  final int clicksCount;
  final DateTime? createdAt;
  final bool isSponsored;
  final String sponsorStatus;
  final String sponsorPlan;
  final int sponsorPriority;
  final int sponsorRequestedDays;
  final DateTime? sponsorExpiresAt;
  final String sponsorNote;

  bool get isDoctorAd => authorRole == 'doctor';
  bool get isProviderAd => authorRole != 'owner';
  bool get isExpired =>
      expiresAt != null && expiresAt!.toUtc().isBefore(DateTime.now().toUtc());
  bool get isVisible => isActive && !hiddenByOwner;
  bool get isLiveNow => isVisible && !isExpired;
  bool get hasGps => clinicLatitude != null && clinicLongitude != null;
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

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double? _parseDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  factory _RenmaOwnerAdItem.fromMap(Map<String, dynamic> map) {
    final rawDoctorId = (map['doctor_id'] ?? '').toString().trim();
    return _RenmaOwnerAdItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      description: (map['description'] ?? '').toString(),
      category: (map['category'] ?? 'privateClinics').toString(),
      mediaKind: (map['media_kind'] ?? 'image').toString(),
      storagePath: (map['storage_path'] ?? '').toString(),
      mediaUrl: (map['media_url'] ?? '').toString(),
      isActive: map['is_active'] == true,
      hiddenByOwner: map['hidden_by_owner'] == true,
      authorRole: (map['author_role'] ?? 'owner').toString(),
      authorName: (map['author_name'] ?? 'RENMA HEALTH').toString(),
      doctorId: rawDoctorId.isEmpty ? null : rawDoctorId,
      isVerified: map['is_verified'] != false,
      targetCity: (map['target_city'] ?? 'all').toString(),
      targetDistrict: (map['target_district'] ?? '').toString(),
      ctaType: (map['cta_type'] ?? 'none').toString(),
      contactPhone: (map['contact_phone'] ?? '').toString(),
      clinicAddress: (map['clinic_address'] ?? '').toString(),
      clinicLatitude: _parseDouble(map['clinic_latitude']),
      clinicLongitude: _parseDouble(map['clinic_longitude']),
      startsAt: DateTime.tryParse((map['starts_at'] ?? '').toString()),
      expiresAt: DateTime.tryParse((map['expires_at'] ?? '').toString()),
      viewsCount: _parseInt(map['views_count']),
      clicksCount: _parseInt(map['clicks_count']),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()),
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

class RenmaOwnerDashboard extends StatefulWidget {
  const RenmaOwnerDashboard({super.key});

  @override
  State<RenmaOwnerDashboard> createState() => _RenmaOwnerDashboardState();
}

class _RenmaOwnerDashboardState extends State<RenmaOwnerDashboard> {
  static const Color _navy = Color(0xFF034167);
  static const Color _gold = Color(0xFFF4C542);
  static const Color _background = Color(0xFFF5F8FB);
  static const String _adsBucket = 'renma-ads';
  static const String _adsTable = 'renma_advertisements';
  static const int _maxAdFileBytes = 25 * 1024 * 1024; // 25 MB

  late Future<Map<String, dynamic>> _future;
  bool _signingOut = false;

  // Owner advertisement workspace (Phase 3: Smart Medical Ads + Moderation)
  static const _adCategoryKeys = [
    'privateClinics',
    'privateHospitals',
    'pharmacies',
  ];
  static const _adSourceFilterKeys = ['all', 'pending', 'sponsored', 'doctor', 'owner'];
  static const _adDurationDayOptions = [7, 14, 30, 3, 0];
  static const _adCtaKeys = ['none', 'call', 'book', 'profile_gps'];
  static const Map<String, List<String>> _adCityDistricts = {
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

  String _selectedAdCategory = 'privateClinics';
  String _selectedAdSourceFilter = 'all';
  String _selectedMediaKind = 'image';
  String _selectedTargetCity = 'all';
  String _selectedTargetDistrict = '';
  int _selectedDurationDays = 7;
  String _selectedCtaType = 'none';

  final TextEditingController _adTitle = TextEditingController();
  final TextEditingController _adDescription = TextEditingController();
  final TextEditingController _adContactPhone = TextEditingController();
  final TextEditingController _adClinicAddress = TextEditingController();
  double? _adLatitude;
  double? _adLongitude;
  bool _locatingAdGps = false;

  Uint8List? _pickedFileBytes;
  String? _pickedFileName;
  String? _pickedFileExtension;

  List<_RenmaOwnerAdItem> _ads = [];
  bool _loadingAds = false;
  bool _uploadingAd = false;
  String? _adsError;
  final Set<String> _busyAdIds = <String>{};

  @override
  void dispose() {
    _adTitle.dispose();
    _adDescription.dispose();
    _adContactPhone.dispose();
    _adClinicAddress.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _future = _fetch();
    _loadAdvertisements();
    RenmaSmartAdsService.loadSponsorPricing(force: true).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<Map<String, dynamic>> _fetch() async {
    if (Supabase.instance.client.auth.currentUser == null) {
      throw StateError('Not signed in');
    }
    final result = await Supabase.instance.client.rpc('renma_owner_dashboard_v1');
    if (result is! Map) throw const FormatException('Unexpected dashboard response');
    return _object(result);
  }

  static Map<String, dynamic> _object(dynamic value) {
    if (value is! Map) return <String, dynamic>{};
    return value.map((key, item) => MapEntry(key.toString(), item));
  }

  static num _number(dynamic value) {
    if (value is num) return value;
    return num.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _formatNumber(num value) {
    final digits = value.round().toString();
    return digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => ',');
  }

  static String _formatBytes(num bytes) {
    final n = math.max(0, bytes).toDouble();
    if (n >= 1024 * 1024 * 1024) {
      return '${(n / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (n >= 1024 * 1024) return '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (n >= 1024) return '${(n / 1024).toStringAsFixed(1)} KB';
    return '${n.round()} B';
  }

  static String? _mimeTypeForExtension(String ext) {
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

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ku:
        return ku;
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
    }
  }

  // Logout is only wired in this owner screen. Other app routes are unchanged.
  Future<void> _signOut() async {
    if (_signingOut) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('چوونەدەرەوە', 'تسجيل الخروج', 'Log out')),
        content: Text(_tr(
          'دەتەوێت لە هەژماری بەڕێوەبەر بچیتە دەرەوە؟',
          'هل تريد تسجيل الخروج من حساب المالك؟',
          'Sign out of the owner account?',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.logout_rounded),
            label: Text(_tr('چوونەدەرەوە', 'تسجيل الخروج', 'Log out')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _signingOut = true);
    try {
      await Supabase.instance.client.auth.signOut();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _signingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_tr('چوونەدەرەوە سەرکەوتوو نەبوو', 'تعذر تسجيل الخروج', 'Logout failed')}: $error'),
      ));
    }
  }

  void _reload() {
    setState(() {
      _future = _fetch();
    });
    _loadAdvertisements();
  }

  Widget _sectionTitle(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(top: 23, bottom: 12),
    child: Row(children: [
      Icon(icon, color: _navy, size: 22),
      const SizedBox(width: 9),
      Expanded(child: Text(title, style: const TextStyle(
        color: _navy, fontSize: 19, fontWeight: FontWeight.w800,
        fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
      ))),
    ]),
  );

  Widget _statCard(String title, num value, IconData icon) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFE2E9EF)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: _navy, size: 23),
      const Spacer(),
      Text(_formatNumber(value), maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _navy, fontSize: 27, fontWeight: FontWeight.w900)),
      const SizedBox(height: 5),
      Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFF536579), fontSize: 12,
          fontWeight: FontWeight.w600,
          fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
    ]),
  );

  Widget _usageCard({
    required String title,
    required num used,
    required num quota,
    required String note,
  }) {
    final remaining = math.max(0, quota - used);
    final fraction = quota == 0 ? 0.0 : (used / quota).clamp(0.0, 1.0).toDouble();
    final percent = quota == 0 ? 0.0 : (used / quota) * 100;
    final barColor = percent >= 85 ? const Color(0xFFC13535)
        : percent >= 70 ? const Color(0xFFBF7C13) : const Color(0xFF14775C);
    return Container(
      padding: const EdgeInsets.all(17),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFE2E9EF)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: const TextStyle(color: _navy, fontSize: 16,
          fontWeight: FontWeight.w800,
          fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('${_tr('بەکارهاتوو', 'المستخدم', 'Used')}: ${_formatBytes(used)}',
            style: const TextStyle(fontSize: 13))),
          Text('${percent.toStringAsFixed(1)}%',
            style: TextStyle(fontWeight: FontWeight.w800, color: barColor)),
        ]),
        const SizedBox(height: 7),
        ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(
          value: fraction, minHeight: 11, color: barColor,
          backgroundColor: const Color(0xFFE7EDF2),
        )),
        const SizedBox(height: 9),
        Row(children: [
          Expanded(child: Text('${_tr('ماوە', 'المتبقي', 'Remaining')}: ${_formatBytes(remaining)}',
            style: const TextStyle(color: Color(0xFF14775C), fontWeight: FontWeight.w700,
              fontSize: 13))),
          Text('${_tr('سنوور', 'الحد', 'Reference')}: ${_formatBytes(quota)}',
            style: const TextStyle(color: Color(0xFF68798C), fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(note, style: const TextStyle(color: Color(0xFF66778A), fontSize: 11,
          height: 1.45, fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
      ]),
    );
  }

  Widget _infoLine(String text) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: const Color(0xFFF0F5FA),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.info_outline, size: 19, color: _navy),
      const SizedBox(width: 9),
      Expanded(child: Text(text, style: const TextStyle(color: _navy,
        fontSize: 12, height: 1.55,
        fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial']))),
    ]),
  );

  String _adCategoryLabel(String value) {
    switch (value) {
      case 'privateClinics':
        return _tr('ڕیکلامی نۆرینگە تایبەتییەکان',
            'إعلانات العيادات الخاصة', 'Private clinic ads');
      case 'privateHospitals':
        return _tr('ڕیکلامی نەخۆشخانە تایبەتییەکان',
            'إعلانات المستشفيات الخاصة', 'Private hospital ads');
      case 'pharmacies':
        return _tr('ڕیکلامی دەرمانخانەکان',
            'إعلانات الصيدليات', 'Pharmacy ads');
      default:
        return value;
    }
  }

  IconData _adCategoryIcon(String category) {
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

  String _adSourceFilterLabel(String key) {
    switch (key) {
      case 'pending':
        return _tr('داواکاریی سپۆنسەر', 'طلبات الترويج', 'Sponsor requests');
      case 'sponsored':
        return _tr('سپۆنسەرکراو (VIP)', 'مموّل (VIP)', 'Sponsored (VIP)');
      case 'doctor':
        return _tr('ڕیکلامی پزیشک و بنکەکان', 'إعلانات الأطباء والمراكز', 'Provider ads');
      case 'owner':
        return _tr('ڕیکلامی ئەدمین', 'إعلانات المالك', 'Owner ads');
      default:
        return _tr('هەموویان', 'الكل', 'All');
    }
  }

  String _adDurationLabel(int days) {
    if (days <= 0) {
      return _tr('بێ سنووری کات', 'بدون تاريخ انتهاء', 'No expiry');
    }
    return _tr('$days ڕۆژ', '$days يوم', '$days days');
  }

  String _adCtaLabel(String key) {
    switch (key) {
      case 'call':
        return _tr('پەیوەندیکردن', 'اتصال هاتفي', 'Call');
      case 'book':
        return _tr('نۆرەگرتن', 'حجز موعد', 'Book appointment');
      case 'profile_gps':
        return _tr('ناونیشان و GPS', 'العنوان و GPS', 'Address & GPS');
      default:
        return _tr('بێ دوگمە', 'بدون زر', 'No button');
    }
  }

  String _adCityDisplay(String value) {
    if (value.isEmpty || value == 'all') {
      return _tr('هەموو شارەکان', 'جميع المحافظات', 'All governorates');
    }
    return value;
  }

  String _formatDateShort(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _loadAdvertisements() async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    if (mounted) {
      setState(() {
        _loadingAds = true;
        _adsError = null;
      });
    }
    try {
      final rows = await client
          .from(_adsTable)
          .select()
          .order('sort_order', ascending: true)
          .order('created_at', ascending: false);

      final parsed = List<Map<String, dynamic>>.from(rows)
          .map(_RenmaOwnerAdItem.fromMap)
          .toList(growable: false);

      if (!mounted) return;
      setState(() {
        _ads = parsed;
        _loadingAds = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingAds = false;
        _adsError = error.toString();
      });
    }
  }

  Future<void> _pickAdMediaFile() async {
    if (_uploadingAd) return;
    final allowedExtensions = _selectedMediaKind == 'image'
        ? const ['jpg', 'jpeg', 'png', 'webp', 'gif']
        : const ['mp4', 'webm'];

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: allowedExtensions,
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;

      final picked = result.files.first;
      final bytes = picked.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_tr(
            'نەتوانرا فایلەکە بخوێندرێتەوە؛ تکایە دووبارە هەڵیبژێرە.',
            'تعذر قراءة الملف؛ يرجى اختياره مرة أخرى.',
            'Could not read the selected file; please try again.',
          )),
        ));
        return;
      }

      if (bytes.length > _maxAdFileBytes) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_tr(
            'قەبارەی فایل زۆر گەورەیە (سنوور: 25 MB).',
            'حجم الملف كبير جداً (الحد الأقصى: 25 MB).',
            'File size exceeds the 25 MB limit.',
          )),
          backgroundColor: Colors.redAccent,
        ));
        return;
      }

      final dotIndex = picked.name.lastIndexOf('.');
      final ext = dotIndex >= 0
          ? picked.name.substring(dotIndex + 1).toLowerCase()
          : '';
      final mimeType = _mimeTypeForExtension(ext);
      final expectedPrefix = _selectedMediaKind == 'image' ? 'image/' : 'video/';
      if (mimeType == null || !mimeType.startsWith(expectedPrefix)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_tr(
            'جۆری فایلەکە لەگەڵ هەڵبژاردەکەت ناگونجێت.',
            'نوع الملف لا يطابق نوع الإعلان المحدد.',
            'Selected file type does not match the chosen media type.',
          )),
          backgroundColor: Colors.redAccent,
        ));
        return;
      }

      if (!mounted) return;
      setState(() {
        _pickedFileBytes = bytes;
        _pickedFileName = picked.name;
        _pickedFileExtension = ext;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_tr('هەڵبژاردنی فایل سەرکەوتوو نەبوو', 'فشل اختيار الملف', 'File selection failed')}: $error'),
      ));
    }
  }

  void _clearPickedAdFile() {
    setState(() {
      _pickedFileBytes = null;
      _pickedFileName = null;
      _pickedFileExtension = null;
    });
  }

  Future<void> _captureOwnerAdGps() async {
    if (_uploadingAd || _locatingAdGps) return;
    setState(() => _locatingAdGps = true);
    try {
      final pt = await RenmaSmartAdsService.detectCurrentGpsLocation();
      if (!mounted) return;
      if (pt != null) {
        setState(() {
          _adLatitude = pt.latitude;
          _adLongitude = pt.longitude;
          _locatingAdGps = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_tr(
            'لۆکێشنی ئێستات بە وردی وەرگیرا ✓',
            'تم التقاط موقعك الحالي بدقة ✓',
            'Current GPS location captured ✓',
          )),
          backgroundColor: const Color(0xFF14775C),
        ));
      } else {
        setState(() => _locatingAdGps = false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _locatingAdGps = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'تکایە ڕێگە بە Location بدە لە وێبگەڕدا، یان لینکی Google Maps لە خانەی شوێن پەیست بکە.',
          'يرجى السماح بصلاحية الموقع في المتصفح، أو لصق رابط Google Maps في حقل الموقع.',
          'Please allow browser location permission, or paste a Google Maps link below.',
        )),
        backgroundColor: Colors.orange.shade800,
      ));
    }
  }

  Future<void> _uploadAndPublishAd() async {
    if (_uploadingAd) return;
    final title = _adTitle.text.trim();
    final description = _adDescription.text.trim();
    final contactPhone = _adContactPhone.text.trim();
    final rawClinicAddress = _adClinicAddress.text.trim();
    final parsedCoords =
        RenmaSmartAdsService.tryParseCoordinates(rawClinicAddress);
    final double? finalLat = _adLatitude ?? parsedCoords?.latitude;
    final double? finalLng = _adLongitude ?? parsedCoords?.longitude;
    final String clinicAddress = (finalLat != null &&
            finalLng != null &&
            (RenmaSmartAdsService.isExternalMapsUrl(rawClinicAddress) ||
                (parsedCoords != null &&
                    RegExp(r'^\s*-?\d{1,2}\.\d+\s*[,،\s]+\s*-?\d{1,3}\.\d+\s*$')
                        .hasMatch(rawClinicAddress))))
        ? ''
        : rawClinicAddress;
    final bytes = _pickedFileBytes;
    final ext = _pickedFileExtension;

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'تکایە ناونیشانی ڕیکلام بنووسە.',
          'يرجى إدخال عنوان الإعلان.',
          'Please enter an advertisement title.',
        )),
      ));
      return;
    }

    if (bytes == null || bytes.isEmpty || ext == null || ext.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'تکایە سەرەتا وێنە یان ڤیدیۆیەک هەڵبژێرە.',
          'يرجى اختيار صورة أو فيديو أولاً.',
          'Please select an image or video file first.',
        )),
      ));
      return;
    }

    if (_selectedCtaType == 'call' && contactPhone.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'بۆ دوگمەی پەیوەندیکردن تکایە ژمارەی تەلەفۆن بنووسە.',
          'يرجى إدخال رقم الهاتف لزر الاتصال.',
          'Please enter a phone number for the Call button.',
        )),
      ));
      return;
    }

    final mimeType = _mimeTypeForExtension(ext);
    if (mimeType == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'جۆری فایلەکە پشتگیری ناکرێت.',
          'نوع الملف غير مدعوم.',
          'Unsupported file format.',
        )),
      ));
      return;
    }

    final client = Supabase.instance.client;
    final currentUser = client.auth.currentUser;
    if (currentUser == null) return;

    setState(() => _uploadingAd = true);

    final randomSuffix =
        math.Random().nextInt(999999).toString().padLeft(6, '0');
    final storagePath =
        '$_selectedAdCategory/${DateTime.now().millisecondsSinceEpoch}_$randomSuffix.$ext';

    final nowUtc = DateTime.now().toUtc();
    final String? expiresAtIso = _selectedDurationDays > 0
        ? nowUtc.add(Duration(days: _selectedDurationDays)).toIso8601String()
        : null;

    bool uploadedToStorage = false;
    try {
      await client.storage.from(_adsBucket).uploadBinary(
            storagePath,
            bytes,
            fileOptions: FileOptions(
              contentType: mimeType,
              upsert: false,
            ),
          );
      uploadedToStorage = true;

      final publicUrl =
          client.storage.from(_adsBucket).getPublicUrl(storagePath);

      await client.from(_adsTable).insert({
        'title': title,
        'description': description,
        'category': _selectedAdCategory,
        'media_kind': _selectedMediaKind,
        'storage_path': storagePath,
        'media_url': publicUrl,
        'is_active': true,
        'hidden_by_owner': false,
        'author_role': 'owner',
        'author_name': 'RENMA HEALTH',
        'submitted_by_profile_id': currentUser.id,
        'is_verified': true,
        'target_city': _selectedTargetCity,
        'target_district':
            _selectedTargetCity == 'all' ? '' : _selectedTargetDistrict,
        'cta_type': _selectedCtaType,
        'contact_phone': contactPhone,
        'clinic_address': clinicAddress,
        if (finalLat != null) 'clinic_latitude': finalLat,
        if (finalLng != null) 'clinic_longitude': finalLng,
        'starts_at': nowUtc.toIso8601String(),
        'expires_at': expiresAtIso,
      });

      if (!mounted) return;
      _adTitle.clear();
      _adDescription.clear();
      _adContactPhone.clear();
      _adClinicAddress.clear();
      setState(() {
        _adLatitude = null;
        _adLongitude = null;
        _pickedFileBytes = null;
        _pickedFileName = null;
        _pickedFileExtension = null;
        _uploadingAd = false;
      });
      await _loadAdvertisements();
      if (!mounted) return;
      setState(() {
        _future = _fetch();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'ڕیکلامەکە بە سەرکەوتوویی بارکرا و بڵاوکرایەوە ✓',
          'تم رفع الإعلان ونشره بنجاح ✓',
          'Advertisement uploaded and published ✓',
        )),
        backgroundColor: const Color(0xFF14775C),
      ));
    } catch (error) {
      if (uploadedToStorage) {
        try {
          await client.storage.from(_adsBucket).remove([storagePath]);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _uploadingAd = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_tr('بارکردنی ڕیکلام سەرکەوتوو نەبوو', 'فشل رفع الإعلان', 'Ad upload failed')}: $error'),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  Future<void> _toggleAdActive(_RenmaOwnerAdItem ad, bool nextValue) async {
    if (_busyAdIds.contains(ad.id)) return;
    setState(() => _busyAdIds.add(ad.id));
    try {
      await Supabase.instance.client.from(_adsTable).update({
        'is_active': nextValue,
        'hidden_by_owner': !nextValue,
      }).eq('id', ad.id);

      await _loadAdvertisements();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(nextValue
            ? _tr('ڕیکلامەکە دەرخرا و چالاک کرا.',
                'تم إظهار الإعلان وتفعيله.', 'Ad restored and active.')
            : _tr('ڕیکلامەکە لە لایەن ئەدمینەوە بزر کرا.',
                'تم إخفاء الإعلان بواسطة المالك.', 'Ad hidden by owner.')),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_tr('گۆڕینی دۆخ سەرکەوتوو نەبوو', 'فشل تحديث الحالة', 'Status update failed')}: $error'),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) {
        setState(() => _busyAdIds.remove(ad.id));
      }
    }
  }

  Future<void> _deleteAd(_RenmaOwnerAdItem ad) async {
    if (_busyAdIds.contains(ad.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('سڕینەوەی ڕیکلام', 'حذف الإعلان', 'Delete advertisement')),
        content: Text(_tr(
          'دڵنیایت لە سڕینەوەی "${ad.title}"؟ فایلەکەش لە Supabase Storage دەسڕێتەوە.',
          'هل أنت متأكد من حذف "${ad.title}"؟ سيتم حذف الملف من التخزين أيضاً.',
          'Delete "${ad.title}"? The media file will also be removed from storage.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline),
            label: Text(_tr('سڕینەوە', 'حذف', 'Delete')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _busyAdIds.add(ad.id));
    final client = Supabase.instance.client;
    try {
      await client.from(_adsTable).delete().eq('id', ad.id);
      if (ad.storagePath.isNotEmpty) {
        try {
          await client.storage.from(_adsBucket).remove([ad.storagePath]);
        } catch (_) {}
      }
      await _loadAdvertisements();
      if (!mounted) return;
      setState(() {
        _future = _fetch();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'ڕیکلامەکە و فایلەکەی سڕانەوە.',
          'تم حذف الإعلان وملفه.',
          'Advertisement and media file deleted.',
        )),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${_tr('سڕینەوە سەرکەوتوو نەبوو', 'فشل الحذف', 'Delete failed')}: $error'),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) {
        setState(() => _busyAdIds.remove(ad.id));
      }
    }
  }

  Widget _savedAdPreview(_RenmaOwnerAdItem ad) {
    if (ad.mediaKind != 'image') {
      return Container(
        height: 110,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFEAF2F8),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.video_library_outlined, color: _navy, size: 32),
          const SizedBox(height: 6),
          Text(
            _tr(
              'فایلی ڤیدیۆ لە Supabase Storage خەزنکراوە و لە سلایدەری پزیشک پیشان دەدرێت.',
              'ملف الفيديو محفوظ في التخزين ويظهر في شريط الطبيب.',
              'Video stored in Supabase Storage; plays in Doctor Portal.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: _navy),
          ),
        ]),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        ad.mediaUrl,
        height: 140,
        width: double.infinity,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Container(
          height: 125,
          color: const Color(0xFFEAF2F8),
          alignment: Alignment.center,
          child: Text(
            _tr('وێنەکە بار نەبوو؛ پەیوەندی بپشکنە.',
                'تعذر تحميل الصورة.', 'Image failed to load.'),
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }

  Widget _adMetaPill({
    required IconData icon,
    required String text,
    Color bgColor = const Color(0xFFF0F5FA),
    Color fgColor = _navy,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fgColor),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fgColor,
              fontFamilyFallback: const ['Noto Sans Arabic', 'Tahoma', 'Arial'],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openSponsorManager() async {
    await RenmaSmartAdsService.showOwnerSponsorManagerDialog(context);
    if (mounted) {
      await _loadAdvertisements();
    }
  }

  Future<void> _openSponsorPricingEditor() async {
    final saved =
        await RenmaSmartAdsService.showOwnerSponsorPricingDialog(context);
    if (saved && mounted) {
      setState(() {});
    }
  }

  Future<void> _quickActivateAdSponsor(_RenmaOwnerAdItem ad) async {
    String plan = ad.sponsorPlan == 'kurdistan' ? 'kurdistan' : 'city';
    int days = ad.sponsorRequestedDays > 0 ? ad.sponsorRequestedDays : 7;
    bool working = false;

    await showDialog<void>(
      context: context,
      builder: (pickCtx) => StatefulBuilder(
        builder: (_, setPickState) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                const Icon(Icons.workspace_premium_rounded,
                    color: Color(0xFFD99B00), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('چالاککردنی سپۆنسەر ⭐', 'تفعيل الترويج ⭐',
                        'Activate sponsor ⭐'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                      color: _navy,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 390,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${ad.authorName} — ${ad.title}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: _navy,
                    ),
                  ),
                  if (ad.sponsorNote.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${_tr('تێبینی', 'ملاحظة', 'Note')}: ${ad.sponsorNote}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF7A4F00),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: plan,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _tr('ئاستی سپۆنسەر', 'مستوى الترويج',
                          'Sponsor tier'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'city',
                        child: Text(_tr('سپۆنسەری شار (پێشینە ١٠)',
                            'ترويج المحافظة (أولوية ١٠)',
                            'City Sponsored (Priority 10)')),
                      ),
                      DropdownMenuItem(
                        value: 'kurdistan',
                        child: Text(_tr(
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
                    value: const [3, 7, 14, 30, 0].contains(days) ? days : 7,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText:
                          _tr('ماوەی سپۆنسەر', 'مدة الترويج', 'Duration'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(
                          value: 3,
                          child: Text(_tr('٣ ڕۆژ', '٣ أيام', '3 days'))),
                      DropdownMenuItem(
                          value: 7,
                          child: Text(_tr('٧ ڕۆژ', '٧ أيام', '7 days'))),
                      DropdownMenuItem(
                          value: 14,
                          child: Text(_tr('١٤ ڕۆژ', '١٤ يوماً', '14 days'))),
                      DropdownMenuItem(
                          value: 30,
                          child: Text(_tr('٣٠ ڕۆژ', '٣٠ يوماً', '30 days'))),
                      DropdownMenuItem(
                          value: 0,
                          child: Text(_tr('بێ سنووری کات', 'بدون انتهاء',
                              'No expiry'))),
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
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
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
                          await RenmaSmartAdsService.ownerSetAdSponsor(
                            adId: ad.id,
                            activate: true,
                            plan: plan,
                            days: days,
                            priority: plan == 'kurdistan' ? 20 : 10,
                          );
                          if (pickCtx.mounted) Navigator.of(pickCtx).pop();
                          await _loadAdvertisements();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(_tr(
                              'سپۆنسەر چالاک کرا ✓',
                              'تم تفعيل الترويج ✓',
                              'Sponsorship activated ✓',
                            )),
                            backgroundColor: const Color(0xFF14775C),
                          ));
                        } catch (e) {
                          if (pickCtx.mounted) {
                            setPickState(() => working = false);
                          }
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('$e'),
                            backgroundColor: Colors.redAccent,
                          ));
                        }
                      },
                icon: const Icon(Icons.check_circle_rounded, size: 18),
                label: Text(_tr('چالاککردن', 'تفعيل', 'Activate')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _quickDisableAdSponsor(_RenmaOwnerAdItem ad) async {
    if (_busyAdIds.contains(ad.id)) return;
    setState(() => _busyAdIds.add(ad.id));
    try {
      await RenmaSmartAdsService.ownerSetAdSponsor(
        adId: ad.id,
        activate: false,
      );
      await _loadAdvertisements();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'سپۆنسەرەکە گەڕێندرایەوە بۆ ڕیکلامی ئاسایی.',
          'تم تحويل الإعلان إلى عادي.',
          'Converted back to regular ad.',
        )),
      ));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$error'),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) {
        setState(() => _busyAdIds.remove(ad.id));
      }
    }
  }

  Widget _sponsorControlCard() {
    final pendingCount = _ads.where((a) => a.isSponsorPending).length;
    final sponsoredCount = _ads.where((a) => a.isSponsoredLive).length;
    final hasPending = pendingCount > 0;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: hasPending ? const Color(0xFFFFFBF0) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: hasPending
              ? const Color(0xFFE8B931)
              : const Color(0xFFD9E4ED),
          width: hasPending ? 1.6 : 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF0C2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.workspace_premium_rounded,
                  color: Color(0xFF9A6700),
                  size: 24,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr(
                        'بەڕێوەبردنی سپۆنسەرەکان (VIP)',
                        'إدارة الترويج والسبونسر (VIP)',
                        'Sponsor Management (VIP)',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: _navy,
                        fontFamilyFallback: [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _tr(
                        'پەسەندکردنی داواکاریی سپۆنسەر، دیاریکردنی ماوە و لابردنی سپۆنسەر بە یەک کلیک',
                        'تفعيل طلبات الترويج وتحديد المدة أو إيقافها بنقرة واحدة',
                        'Approve sponsor requests, set VIP duration, or revoke in one click',
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF536579),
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
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _adMetaPill(
                icon: Icons.hourglass_top_rounded,
                text:
                    '${_tr('داواکاریی نوێ', 'طلبات جديدة', 'Pending')}: $pendingCount',
                bgColor: hasPending
                    ? const Color(0xFFFFE69C)
                    : const Color(0xFFF0F5FA),
                fgColor:
                    hasPending ? const Color(0xFF7A4F00) : const Color(0xFF536579),
              ),
              _adMetaPill(
                icon: Icons.star_rounded,
                text:
                    '${_tr('سپۆنسەری چالاک', 'مموّل نشط', 'Active VIP')}: $sponsoredCount',
                bgColor: const Color(0xFFE6F6F0),
                fgColor: const Color(0xFF14775C),
              ),
              ValueListenableBuilder<int>(
                valueListenable: RenmaSmartAdsService.pricingRevision,
                builder: (_, __, ___) {
                  final city7 = RenmaSmartAdsService.formatIqdPrice(
                    context,
                    RenmaSmartAdsService.sponsorPriceIqd('city', 7),
                  );
                  final vip7 = RenmaSmartAdsService.formatIqdPrice(
                    context,
                    RenmaSmartAdsService.sponsorPriceIqd('kurdistan', 7),
                  );
                  return _adMetaPill(
                    icon: Icons.payments_outlined,
                    text:
                        'FIB: ${RenmaSmartAdsService.sponsorFibPhone} • ${_tr('٧ ڕۆژ', '٧ أيام', '7d')}: $city7 / VIP $vip7',
                    bgColor: const Color(0xFFEEF6FF),
                    fgColor: _navy,
                  );
                },
              ),
              FilledButton.icon(
                onPressed: _openSponsorManager,
                style: FilledButton.styleFrom(
                  backgroundColor: _navy,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.workspace_premium_rounded,
                    size: 18, color: _gold),
                label: Text(
                  _tr(
                    'کردنەوەی بەڕێوەبردنی سپۆنسەرەکان',
                    'فتح إدارة السبونسر',
                    'Open Sponsor Manager',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontFamilyFallback: [
                      'Noto Sans Arabic',
                      'Tahoma',
                      'Arial',
                    ],
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _openSponsorPricingEditor,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF14775C),
                  side: const BorderSide(color: Color(0xFF14775C)),
                ),
                icon: const Icon(Icons.price_change_rounded, size: 18),
                label: Text(
                  _tr(
                    'دەستکاریکردنی نرخەکانی سپۆنسەر',
                    'تعديل أسعار الترويج',
                    'Edit Sponsor Prices',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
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
        ],
      ),
    );
  }

  Widget _advertisementManagement() {
    final categoryAds = _ads
        .where((ad) => ad.category == _selectedAdCategory)
        .toList(growable: false);

    final visibleAds = categoryAds.where((ad) {
      if (_selectedAdSourceFilter == 'pending') return ad.isSponsorPending;
      if (_selectedAdSourceFilter == 'sponsored') return ad.isSponsoredLive;
      if (_selectedAdSourceFilter == 'doctor') return ad.isProviderAd;
      if (_selectedAdSourceFilter == 'owner') return !ad.isProviderAd;
      return true;
    }).toList(growable: false);

    final districtsForCity = _selectedTargetCity == 'all'
        ? const <String>[]
        : (_adCityDistricts[_selectedTargetCity] ?? const <String>[]);

    final pendingAdsCount =
        categoryAds.where((a) => a.isSponsorPending).length;
    final sponsoredAdsCount =
        categoryAds.where((a) => a.isSponsoredLive).length;
    final doctorAdsCount = categoryAds.where((a) => a.isProviderAd).length;
    final ownerAdsCount = categoryAds.where((a) => !a.isProviderAd).length;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFFD9E4ED)),
      ),
      child: ExpansionTile(
        leading: const Icon(Icons.campaign_outlined, color: _navy),
        title: Text(_tr('بەڕێوەبردن و چاودێریی ڕیکلامەکان',
            'إدارة ومراقبة الإعلانات', 'Advertisement management & moderation'),
          style: const TextStyle(fontWeight: FontWeight.bold, color: _navy)),
        subtitle: Text(_tr(
          'قۆناغی سێیەم: کارتی سپۆنسەر، شار، ماوە، ئامار و چاودێریی پزیشکان',
          'المرحلة الثالثة: بطاقة ممولة، استهداف، انتهاء تلقائي وإحصاءات',
          'Phase 3: sponsored cards, targeting, expiry, analytics & moderation',
        )),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        children: [
          const Divider(height: 14),
          _infoLine(_tr(
            'هەموو ڕیکلامەکانی ئەدمین و پزیشکان لێرەدا دەردەکەون لەگەڵ ژمارەی بینین و کلیک. ئەگەر ڕیکلامێکی پزیشکت بە دڵ نەبوو دەتوانیت یەکسەر بزری بکەیت (ناچالاک) یان بە هەمیشەیی بیسڕیتەوە.',
            'تظهر هنا جميع إعلانات المالك والأطباء مع المشاهدات والنقرات. يمكنك إخفاء أي إعلان لطبيب أو حذفه نهائياً فوراً.',
            'All owner and doctor ads appear here with live views and clicks. You can immediately hide or permanently delete any doctor ad.',
          )),
          const SizedBox(height: 16),
          Text(_tr('پۆلی ڕیکلام', 'فئة الإعلان', 'Ad category'),
            style: const TextStyle(fontWeight: FontWeight.w800, color: _navy)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _adCategoryKeys.map((category) {
              final count = _ads.where((a) => a.category == category).length;
              return ChoiceChip(
                avatar: Icon(_adCategoryIcon(category), size: 18,
                  color: _selectedAdCategory == category ? Colors.white : _navy),
                selected: _selectedAdCategory == category,
                selectedColor: _navy,
                showCheckmark: false,
                label: Text('${_adCategoryLabel(category)} ($count)'),
                labelStyle: TextStyle(
                  color: _selectedAdCategory == category ? Colors.white : _navy,
                  fontWeight: FontWeight.w700,
                ),
                onSelected: _uploadingAd
                    ? null
                    : (_) => setState(() => _selectedAdCategory = category),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text(_tr('جۆری ڕیکلام', 'نوع الإعلان', 'Media type'),
            style: const TextStyle(fontWeight: FontWeight.w800, color: _navy)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            ChoiceChip(
              selected: _selectedMediaKind == 'image',
              label: Text(_tr('وێنە (JPG, PNG, WEBP)', 'صورة (JPG, PNG, WEBP)', 'Image (JPG, PNG, WEBP)')),
              onSelected: _uploadingAd
                  ? null
                  : (_) {
                      if (_selectedMediaKind != 'image') {
                        setState(() {
                          _selectedMediaKind = 'image';
                          _pickedFileBytes = null;
                          _pickedFileName = null;
                          _pickedFileExtension = null;
                        });
                      }
                    },
            ),
            ChoiceChip(
              selected: _selectedMediaKind == 'video',
              label: Text(_tr('ڤیدیۆ (MP4, WEBM)', 'فيديو (MP4, WEBM)', 'Video (MP4, WEBM)')),
              onSelected: _uploadingAd
                  ? null
                  : (_) {
                      if (_selectedMediaKind != 'video') {
                        setState(() {
                          _selectedMediaKind = 'video';
                          _pickedFileBytes = null;
                          _pickedFileName = null;
                          _pickedFileExtension = null;
                        });
                      }
                    },
            ),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: _adTitle,
            enabled: !_uploadingAd,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: _tr('ناونیشانی ڕیکلام', 'عنوان الإعلان', 'Ad title'),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _adDescription,
            enabled: !_uploadingAd,
            maxLength: 350,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: _tr(
                'دەقی کورتی ڕیکلام (ئارەزوومەندانە)',
                'وصف قصير للإعلان (اختياري)',
                'Short ad caption (optional)',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 220,
                child: DropdownButtonFormField<String>(
                  value: _selectedTargetCity,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _tr('ئامانجی جوگرافی (پارێزگا)',
                        'الاستهداف الجغرافي (المحافظة)', 'Target governorate'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text(_tr('هەموو شارەکان', 'جميع المحافظات', 'All governorates')),
                    ),
                    ..._adCityDistricts.keys.map(
                      (city) => DropdownMenuItem(value: city, child: Text(city)),
                    ),
                  ],
                  onChanged: _uploadingAd
                      ? null
                      : (val) {
                          if (val == null) return;
                          setState(() {
                            _selectedTargetCity = val;
                            _selectedTargetDistrict = '';
                          });
                        },
                ),
              ),
              if (districtsForCity.isNotEmpty)
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('owner_ad_district_$_selectedTargetCity'),
                    value: districtsForCity.contains(_selectedTargetDistrict)
                        ? _selectedTargetDistrict
                        : '',
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: _tr('قەزا / ناوچە (ئارەزوومەندانە)',
                          'القضاء / المنطقة (اختياري)', 'District (optional)'),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: [
                      DropdownMenuItem(
                        value: '',
                        child: Text(_tr('هەموو قەزاکان', 'كل الأقضية', 'All districts')),
                      ),
                      ...districtsForCity.map(
                        (d) => DropdownMenuItem(value: d, child: Text(d)),
                      ),
                    ],
                    onChanged: _uploadingAd
                        ? null
                        : (val) => setState(() => _selectedTargetDistrict = val ?? ''),
                  ),
                ),
              SizedBox(
                width: 190,
                child: DropdownButtonFormField<int>(
                  value: _selectedDurationDays,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _tr('ماوەی پیشاندان', 'مدة العرض', 'Display duration'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _adDurationDayOptions
                      .map((days) => DropdownMenuItem(
                            value: days,
                            child: Text(_adDurationLabel(days)),
                          ))
                      .toList(),
                  onChanged: _uploadingAd
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _selectedDurationDays = val);
                          }
                        },
                ),
              ),
              SizedBox(
                width: 210,
                child: DropdownButtonFormField<String>(
                  value: _selectedCtaType,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: _tr('دوگمەی کردار (CTA)', 'زر الإجراء (CTA)', 'Action button (CTA)'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _adCtaKeys
                      .map((key) => DropdownMenuItem(
                            value: key,
                            child: Text(_adCtaLabel(key)),
                          ))
                      .toList(),
                  onChanged: _uploadingAd
                      ? null
                      : (val) {
                          if (val != null) {
                            setState(() => _selectedCtaType = val);
                          }
                        },
                ),
              ),
            ],
          ),
          if (_selectedCtaType != 'none') ...[
            const SizedBox(height: 10),
            SizedBox(
              width: 260,
              child: TextField(
                controller: _adContactPhone,
                enabled: !_uploadingAd,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: _tr('ژمارەی تەلەفۆن', 'رقم الهاتف', 'Contact phone'),
                  prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFFF0F7FC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: (_adLatitude != null && _adLongitude != null) ||
                        RenmaSmartAdsService.isGoogleMapsLink(
                            _adClinicAddress.text)
                    ? const Color(0xFF14775C)
                    : const Color(0xFFD5E1EC),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on_rounded,
                        color: _navy, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _tr(
                          'شوێن و لۆکێشن (GPS یان لینکی Google Maps)',
                          'الموقع واللوكيشن (GPS أو رابط Google Maps)',
                          'Location (GPS or Google Maps link)',
                        ),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _navy,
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
                      onPressed: (_uploadingAd || _locatingAdGps)
                          ? null
                          : _captureOwnerAdGps,
                      icon: _locatingAdGps
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 16),
                      label: Text(
                        _locatingAdGps
                            ? _tr('وەرگرتنی شوێن...', 'جارٍ تحديد الموقع...',
                                'Detecting GPS...')
                            : _tr(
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
                    if (_adLatitude != null && _adLongitude != null) ...[
                      _adMetaPill(
                        icon: Icons.check_circle_rounded,
                        text:
                            '${_adLatitude!.toStringAsFixed(5)}, ${_adLongitude!.toStringAsFixed(5)}',
                        bgColor: const Color(0xFFE6F6F0),
                        fgColor: const Color(0xFF14775C),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => RenmaSmartAdsService.openExternalUrl(
                          RenmaSmartAdsService.buildDirectionsUrlFromCoords(
                            _adLatitude!,
                            _adLongitude!,
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 14),
                        label: Text(
                          _tr('تاقیکردنەوە', 'معاينة', 'Test'),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: _tr('لابردنی GPS', 'إزالة GPS', 'Clear GPS'),
                        onPressed: _uploadingAd
                            ? null
                            : () => setState(() {
                                  _adLatitude = null;
                                  _adLongitude = null;
                                }),
                        icon: const Icon(Icons.close_rounded, size: 16),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _adClinicAddress,
                  enabled: !_uploadingAd,
                  onChanged: (val) {
                    final parsed =
                        RenmaSmartAdsService.tryParseCoordinates(val);
                    if (parsed != null) {
                      setState(() {
                        _adLatitude = parsed.latitude;
                        _adLongitude = parsed.longitude;
                      });
                    } else {
                      setState(() {});
                    }
                  },
                  decoration: InputDecoration(
                    labelText: _tr(
                      'ناونیشان یان پەیستکردنی لینکی Google Maps (ئارەزوومەندانە)',
                      'العنوان أو لصق رابط Google Maps (اختياري)',
                      'Address or paste Google Maps link (optional)',
                    ),
                    hintText: _tr(
                      'بۆ نموونە: شەقامی پزیشکان، یان https://maps.app.goo.gl/...',
                      'مثال: شارع الأطباء، أو رابط Google Maps',
                      'e.g. Doctors St., or https://maps.app.goo.gl/...',
                    ),
                    prefixIcon: const Icon(Icons.place_outlined, size: 18),
                    border: const OutlineInputBorder(),
                    fillColor: Colors.white,
                    filled: true,
                    isDense: true,
                  ),
                ),
                if (RenmaSmartAdsService.isGoogleMapsLink(
                        _adClinicAddress.text) &&
                    (_adLatitude == null || _adLongitude == null)) ...[
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          size: 14, color: Color(0xFF14775C)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _tr(
                            'لینکی Google Maps ناسرایەوە؛ نەخۆش بە کلیک لە «شوێن» ڕاستەوخۆ دەگاتە شوێنەکەت ✓',
                            'تم التعرف على رابط Google Maps؛ سينتقل المريض مباشرة إلى موقعك ✓',
                            'Google Maps link detected; patients will navigate directly ✓',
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
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFD5E1EC)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _uploadingAd ? null : _pickAdMediaFile,
                      icon: Icon(_selectedMediaKind == 'image'
                          ? Icons.add_photo_alternate_outlined
                          : Icons.video_file_outlined),
                      label: Text(_selectedMediaKind == 'image'
                          ? _tr('هەڵبژاردنی وێنە لە ئامێرەکە',
                              'اختيار صورة من الجهاز',
                              'Choose image from device')
                          : _tr('هەڵبژاردنی ڤیدیۆ لە ئامێرەکە',
                              'اختيار فيديو من الجهاز',
                              'Choose video from device')),
                    ),
                    if (_pickedFileName != null)
                      TextButton.icon(
                        onPressed: _uploadingAd ? null : _clearPickedAdFile,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: Text(_tr('لابردنی فایل', 'إزالة الملف', 'Clear file')),
                      ),
                  ],
                ),
                if (_pickedFileName != null && _pickedFileBytes != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    '$_pickedFileName (${_formatBytes(_pickedFileBytes!.length)})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _navy,
                    ),
                  ),
                  if (_selectedMediaKind == 'image') ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        _pickedFileBytes!,
                        height: 130,
                        width: double.infinity,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ],
                ] else ...[
                  const SizedBox(height: 6),
                  Text(
                    _tr('زۆرترین قەبارەی ڕێگەپێدراو: 25 MB',
                        'الحد الأقصى لحجم الملف: 25 MB',
                        'Maximum allowed file size: 25 MB'),
                    style: const TextStyle(fontSize: 11, color: Color(0xFF667789)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: _uploadingAd ? null : _uploadAndPublishAd,
              icon: _uploadingAd
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.cloud_upload_outlined),
              label: Text(_uploadingAd
                  ? _tr('بارکردن...', 'جارٍ الرفع...', 'Uploading...')
                  : _tr('بارکردن و بڵاوکردنەوە',
                      'رفع ونشر الإعلان', 'Upload & publish')),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  _tr('ڕیکلامە تۆمارکراوەکانی ئەم پۆلە',
                      'الإعلانات المحفوظة في هذه الفئة',
                      'Saved advertisements in this category'),
                  style: const TextStyle(fontWeight: FontWeight.w800, color: _navy),
                ),
              ),
              IconButton(
                tooltip: _tr('نوێکردنەوەی لیست', 'تحديث القائمة', 'Refresh list'),
                onPressed: _loadingAds ? null : _loadAdvertisements,
                icon: const Icon(Icons.refresh_rounded, color: _navy, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _adSourceFilterKeys.map((key) {
              final int count;
              switch (key) {
                case 'pending':
                  count = pendingAdsCount;
                  break;
                case 'sponsored':
                  count = sponsoredAdsCount;
                  break;
                case 'doctor':
                  count = doctorAdsCount;
                  break;
                case 'owner':
                  count = ownerAdsCount;
                  break;
                default:
                  count = categoryAds.length;
              }
              final selected = _selectedAdSourceFilter == key;
              return ChoiceChip(
                selected: selected,
                label: Text('${_adSourceFilterLabel(key)} ($count)'),
                onSelected: (_) => setState(() => _selectedAdSourceFilter = key),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          if (_loadingAds)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_adsError != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                '${_tr('کێشە لە هێنانی ڕیکلامەکان', 'تعذر تحميل الإعلانات', 'Failed to load ads')}: $_adsError',
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            )
          else if (visibleAds.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(_tr('هێشتا هیچ ڕیکلامێک لەم پۆلەدا تۆمار نەکراوە.',
                'لا توجد إعلانات محفوظة في هذه الفئة بعد.',
                'No saved advertisements in this category yet.'),
                style: const TextStyle(color: Color(0xFF677789))),
            )
          else
            ...visibleAds.map((ad) {
              final busy = _busyAdIds.contains(ad.id);
              final Color statusBg;
              final Color statusFg;
              final String statusText;
              if (!ad.isVisible) {
                statusBg = const Color(0xFFFDECEC);
                statusFg = const Color(0xFFB42318);
                statusText = ad.hiddenByOwner
                    ? _tr('بزرکراوە لە لایەن ئەدمینەوە',
                        'مخفي بواسطة المالك', 'Hidden by owner')
                    : _tr('ناچالاک (ڕاگیراوە)', 'غير نشط (متوقف)', 'Inactive');
              } else if (ad.isExpired) {
                statusBg = const Color(0xFFFFF4E5);
                statusFg = const Color(0xFFB25E09);
                statusText = _tr('ماوەی بەسەرچووە', 'منتهي الصلاحية', 'Expired');
              } else {
                statusBg = const Color(0xFFE6F6F0);
                statusFg = const Color(0xFF14775C);
                statusText = _tr('چالاک (پیشان دەدرێت)',
                    'نشط (يظهر الآن)', 'Active (live)');
              }

              final locationText = ad.targetDistrict.isNotEmpty
                  ? '${_adCityDisplay(ad.targetCity)} • ${ad.targetDistrict}'
                  : _adCityDisplay(ad.targetCity);

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ad.isSponsoredLive
                        ? const Color(0xFFFFFDF4)
                        : ad.isSponsorPending
                            ? const Color(0xFFFFF9E6)
                            : (ad.isLiveNow
                                ? Colors.white
                                : const Color(0xFFF6F8FA)),
                    border: Border.all(
                      color: ad.isSponsoredLive
                          ? const Color(0xFFE8B931)
                          : ad.isSponsorPending
                              ? const Color(0xFFF2C94C)
                              : (ad.isLiveNow
                                  ? const Color(0xFFCCE0EE)
                                  : const Color(0xFFE0E7EE)),
                      width: ad.isSponsoredLive ? 1.6 : 1.0,
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      ad.title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: _navy,
                                        fontSize: 14,
                                      ),
                                    ),
                                    _adMetaPill(
                                      icon: ad.isProviderAd
                                          ? Icons.medical_services_rounded
                                          : Icons.admin_panel_settings_rounded,
                                      text: ad.isProviderAd
                                          ? ad.authorName
                                          : _tr('ئەدمین', 'المالك', 'Owner'),
                                      bgColor: ad.isProviderAd
                                          ? const Color(0xFFE8F4FD)
                                          : const Color(0xFFFFF6DC),
                                      fgColor: ad.isProviderAd
                                          ? const Color(0xFF005B8F)
                                          : const Color(0xFF8A6100),
                                    ),
                                    if (ad.isSponsoredLive)
                                      _adMetaPill(
                                        icon: Icons.star_rounded,
                                        text: ad.isKurdistanVip
                                            ? _tr('VIP سپۆنسەر', 'VIP مموّل',
                                                'VIP Sponsored')
                                            : _tr('سپۆنسەرکراو', 'مموّل',
                                                'Sponsored'),
                                        bgColor: const Color(0xFFFFE69C),
                                        fgColor: const Color(0xFF7A4F00),
                                      )
                                    else if (ad.isSponsorPending)
                                      _adMetaPill(
                                        icon: Icons.hourglass_top_rounded,
                                        text:
                                            '${_tr('داواکاریی سپۆنسەر', 'طلب ترويج', 'Sponsor request')} (${ad.sponsorRequestedDays}d)',
                                        bgColor: const Color(0xFFFFF0C2),
                                        fgColor: const Color(0xFF9A6700),
                                      ),
                                    if (ad.isVerified)
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 16,
                                        color: Color(0xFF0077B6),
                                      ),
                                  ],
                                ),
                                if (ad.description.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Text(
                                    ad.description,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF3E5063),
                                      height: 1.45,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 7),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusBg,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        statusText,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: statusFg,
                                        ),
                                      ),
                                    ),
                                    _adMetaPill(
                                      icon: Icons.location_on_outlined,
                                      text: locationText,
                                    ),
                                    _adMetaPill(
                                      icon: Icons.schedule_rounded,
                                      text: ad.expiresAt == null
                                          ? _tr('کراوە', 'مفتوح', 'No expiry')
                                          : '${_tr('تا', 'حتى', 'Until')} ${_formatDateShort(ad.expiresAt!)}',
                                    ),
                                    if (ad.ctaType != 'none')
                                      _adMetaPill(
                                        icon: Icons.touch_app_outlined,
                                        text: _adCtaLabel(ad.ctaType),
                                      ),
                                    if (ad.contactPhone.isNotEmpty)
                                      _adMetaPill(
                                        icon: Icons.phone_outlined,
                                        text: ad.contactPhone,
                                      ),
                                    if (ad.clinicAddress.isNotEmpty &&
                                        !RenmaSmartAdsService.isExternalMapsUrl(
                                            ad.clinicAddress))
                                      _adMetaPill(
                                        icon: Icons.place_outlined,
                                        text: ad.clinicAddress,
                                      ),
                                    if (ad.hasGps ||
                                        RenmaSmartAdsService.isExternalMapsUrl(
                                            ad.clinicAddress))
                                      InkWell(
                                        borderRadius: BorderRadius.circular(7),
                                        onTap: () {
                                          final url = ad.hasGps
                                              ? RenmaSmartAdsService
                                                  .buildDirectionsUrlFromCoords(
                                                  ad.clinicLatitude!,
                                                  ad.clinicLongitude!,
                                                )
                                              : ad.clinicAddress.trim();
                                          RenmaSmartAdsService.openExternalUrl(
                                              url);
                                        },
                                        child: _adMetaPill(
                                          icon: Icons.directions_rounded,
                                          text: ad.hasGps
                                              ? _tr('شوێن (GPS)', 'الموقع (GPS)',
                                                  'Location (GPS)')
                                              : _tr('شوێن (Google Maps)',
                                                  'الموقع (Google Maps)',
                                                  'Location (Maps)'),
                                          bgColor: const Color(0xFFE6F6F0),
                                          fgColor: const Color(0xFF14775C),
                                        ),
                                      ),
                                    _adMetaPill(
                                      icon: Icons.visibility_outlined,
                                      text: '${_formatNumber(ad.viewsCount)} ${_tr('بینین', 'مشاهدة', 'views')}',
                                      bgColor: const Color(0xFFEDF7F3),
                                      fgColor: const Color(0xFF14775C),
                                    ),
                                    _adMetaPill(
                                      icon: Icons.ads_click_rounded,
                                      text: '${_formatNumber(ad.clicksCount)} ${_tr('کلیک', 'نقرة', 'clicks')}',
                                      bgColor: const Color(0xFFEEF3FF),
                                      fgColor: const Color(0xFF1D4ED8),
                                    ),
                                    if (ad.isSponsoredLive &&
                                        ad.sponsorRemainingDays > 0)
                                      _adMetaPill(
                                        icon: Icons.workspace_premium_rounded,
                                        text:
                                            '${ad.sponsorRemainingDays} ${_tr('ڕۆژ سپۆنسەر ماوە', 'يوم ترويج متبقي', 'sponsor days left')}',
                                        bgColor: const Color(0xFFFFF4D1),
                                        fgColor: const Color(0xFF7A4F00),
                                      ),
                                  ],
                                ),
                                if (ad.sponsorNote.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    '${_tr('تێبینیی سپۆنسەر', 'ملاحظة الترويج', 'Sponsor note')}: ${ad.sponsorNote}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF7A4F00),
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
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: busy
                                          ? null
                                          : () => _quickActivateAdSponsor(ad),
                                      icon: const Icon(Icons.star_rounded,
                                          size: 16),
                                      label: Text(
                                        ad.isSponsoredLive
                                            ? _tr('نوێکردنەوەی سپۆنسەر',
                                                'تجديد الترويج',
                                                'Update sponsor')
                                            : _tr('چالاککردنی سپۆنسەر',
                                                'تفعيل الترويج',
                                                'Activate sponsor'),
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                                    if (ad.isSponsoredLive ||
                                        ad.isSponsorPending)
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.redAccent,
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        onPressed: busy
                                            ? null
                                            : () => _quickDisableAdSponsor(ad),
                                        icon: const Icon(Icons.cancel_outlined,
                                            size: 16),
                                        label: Text(
                                          ad.isSponsorPending
                                              ? _tr('ڕەتکردنەوە', 'رفض',
                                                  'Reject')
                                              : _tr('لابردنی سپۆنسەر',
                                                  'إيقاف الترويج',
                                                  'Remove sponsor'),
                                          style:
                                              const TextStyle(fontSize: 11.5),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Column(
                            children: [
                              Tooltip(
                                message: ad.isVisible
                                    ? _tr('بزرکردن (شاردنەوە)', 'إخفاء الإعلان', 'Hide ad')
                                    : _tr('دەرخستنەوە (چالاککردن)', 'إظهار الإعلان', 'Show ad'),
                                child: Switch(
                                  value: ad.isVisible,
                                  onChanged: busy
                                      ? null
                                      : (val) => _toggleAdActive(ad, val),
                                ),
                              ),
                              IconButton(
                                tooltip: _tr('سڕینەوەی ڕیکلام', 'حذف الإعلان',
                                    'Delete advertisement'),
                                onPressed: busy ? null : () => _deleteAd(ad),
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _savedAdPreview(ad),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _dashboard(Map<String, dynamic> data) {
    final counts = _object(data['counts']);
    final appointments = _object(data['appointments']);
    final usage = _object(data['usage']);
    final statTiles = <Widget>[
      _statCard(_tr('هەژمارە تۆمارکراوەکان', 'الحسابات المسجلة', 'Registered accounts'),
        _number(counts['registered_accounts']), Icons.people_alt_outlined),
      _statCard(_tr('دکتۆرەکان', 'الأطباء', 'Doctors'),
        _number(counts['doctors']), Icons.medical_services_outlined),
      _statCard(_tr('نەخۆشەکان', 'المرضى', 'Patients'),
        _number(counts['patient_profiles']), Icons.person_outline),
      _statCard(_tr('سکرتێرەکان', 'السكرتارية', 'Secretaries'),
        _number(counts['secretary_profiles']), Icons.badge_outlined),
      _statCard(_tr('بڕوانامەکان', 'الشهادات', 'Certificates'),
        _number(counts['certificates']), Icons.description_outlined),
      _statCard(_tr('فایلە هەڵگیراوەکان', 'الملفات المخزنة', 'Stored objects'),
        _number(counts['storage_objects']), Icons.folder_outlined),
    ];
    final appointmentTiles = <Widget>[
      _statCard(_tr('کۆی نۆرەکان', 'كل المواعيد', 'All appointments'),
        _number(appointments['all']), Icons.event_note_outlined),
      _statCard(_tr('نۆرەی ئەمڕۆ', 'مواعيد اليوم', 'Today'),
        _number(appointments['today']), Icons.today_outlined),
      _statCard(_tr('نۆرەی ئەم مانگە', 'مواعيد الشهر', 'This month'),
        _number(appointments['month']), Icons.calendar_month_outlined),
      _statCard(_tr('چاوەڕوان', 'قيد الانتظار', 'Pending'),
        _number(appointments['pending']), Icons.hourglass_empty),
      _statCard(_tr('تەواوبوو', 'مكتمل', 'Completed'),
        _number(appointments['completed']), Icons.check_circle_outline),
    ];

    final stamp = DateTime.tryParse((data['as_of'] ?? '').toString());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [_navy, Color(0xFF146487)]),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.admin_panel_settings_outlined, color: _gold, size: 36),
          const SizedBox(height: 10),
          Text(_tr('داشبۆردی تایبەتی خاوەنی سیستەم',
            'لوحة تحكم مالك النظام', 'Private owner dashboard'),
            style: const TextStyle(color: Colors.white, fontSize: 22,
              fontWeight: FontWeight.w900,
              fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
          const SizedBox(height: 7),
          Text(_tr('ئاماری پارێزراو ـ تەنها بۆ Owner',
            'إحصاءات محمية — للمالك فقط', 'Protected statistics — owner only'),
            style: const TextStyle(color: Colors.white70, fontSize: 13)),
          if (stamp != null) ...[
            const SizedBox(height: 8),
            Text('${_tr('نوێکراوەتەوە', 'آخر تحديث', 'Updated')}: ${stamp.toLocal().toString().split('.').first}',
              style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ]),
      ),
      const SizedBox(height: 18),
      _sponsorControlCard(),
      const SizedBox(height: 12),
      _advertisementManagement(),
      _sectionTitle(_tr('بەکارهێنەران و فایلەکان', 'المستخدمون والملفات',
        'Accounts & files'), Icons.groups_outlined),
      LayoutBuilder(builder: (context, constraints) => GridView.count(
        crossAxisCount: constraints.maxWidth >= 650 ? 3 : 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10, mainAxisSpacing: 10,
        childAspectRatio: constraints.maxWidth >= 650 ? 2.0 : 1.42,
        children: statTiles,
      )),
      _sectionTitle(_tr('ئاماری نۆرەکان', 'إحصاءات المواعيد', 'Appointments'),
        Icons.calendar_month_outlined),
      LayoutBuilder(builder: (context, constraints) => GridView.count(
        crossAxisCount: constraints.maxWidth >= 650 ? 3 : 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10, mainAxisSpacing: 10,
        childAspectRatio: constraints.maxWidth >= 650 ? 2.0 : 1.42,
        children: appointmentTiles,
      )),
      // Phase 2: new owner-only appointment-date trend; existing tiles unchanged.
      _sectionTitle(_tr('نۆرەکان بەپێی ڕۆژ', 'المواعيد حسب اليوم',
        'Daily appointment trends'), Icons.bar_chart_rounded),
      const RenmaOwnerAppointmentTrend(),
      const SizedBox(height: 4),
      _sectionTitle(_tr('قەبارە و بۆشایی ماوە', 'المساحة المستخدمة والمتبقية',
        'Usage & remaining space'), Icons.storage_outlined),
      _usageCard(
        title: _tr('داتابەیس', 'قاعدة البيانات', 'Database'),
        used: _number(usage['database_bytes']),
        quota: _number(usage['free_database_reference_bytes']),
        note: _tr('قەبارەی ئێستای Postgres؛ پێوانەی یەکسان بە کۆی دیسک/WAL نییە.',
          'الحجم الحالي لـ Postgres، وليس إجمالي القرص وسجلات WAL.',
          'Current PostgreSQL size; excludes disk/WAL accounting.'),
      ),
      _usageCard(
        title: _tr('هەموو فایلە هەڵگیراوەکان', 'كل الملفات المخزنة', 'Stored files'),
        used: _number(usage['storage_bytes_estimate']),
        quota: _number(usage['free_storage_reference_bytes']),
        note: _tr('خەمڵاندنی قەبارەی فایلەکانی ئەم پڕۆژەیە، نەک ژمارەی کۆتایی Billing ـی Supabase.',
          'تقدير حجم ملفات هذا المشروع، وليس المبلغ النهائي في فواتير Supabase.',
          'Live estimate for this project, not official Supabase billing usage.'),
      ),
      const SizedBox(height: 10),
      _infoLine(_tr(
        'ئاماری MAU، داتاگواستنەوە (Egress) و Netlify لەم قۆناغەدا بەردەست نین. بۆ سنووری ڕاستەقینەی پلانی Free و ئەوەی لە هەموو پڕۆژەکاندا بەکارهاتووە، Supabase → Usage بپشکنە.',
        'MAU والنقل والبيانات الخاصة بـ Netlify غير متوفرة هنا. راجع صفحة Usage في Supabase للاستهلاك الرسمي.',
        'MAU, bandwidth and Netlify usage are not included yet. Check Supabase Usage for official organization-wide billing metrics.'
      )),
      const SizedBox(height: 24),
      OutlinedButton.icon(
        onPressed: _reload,
        icon: const Icon(Icons.refresh),
        label: Text(_tr('نوێکردنەوەی ئامارەکان', 'تحديث الإحصاءات', 'Refresh statistics')),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _signingOut ? null : _signOut,
        icon: const Icon(Icons.logout_rounded),
        label: Text(_tr('چوونەدەرەوە', 'تسجيل الخروج', 'Log out')),
      ),
      const SizedBox(height: 20),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final language = RenmaLanguageScope.watch(context);
    return Directionality(
      textDirection: language.textDirection,
      child: Scaffold(
        backgroundColor: _background,
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _navy,
          title: Text(_tr('بەڕێوەبەری سیستەم', 'إدارة النظام', 'Owner dashboard')),
          actions: [
            IconButton(
              tooltip: _tr('دەستکاریکردنی نرخەکانی سپۆنسەر',
                  'تعديل أسعار الترويج', 'Edit sponsor prices'),
              onPressed: _openSponsorPricingEditor,
              icon: const Icon(Icons.price_change_rounded,
                  color: Color(0xFF14775C)),
            ),
            IconButton(
              tooltip: _tr('بەڕێوەبردنی سپۆنسەرەکان',
                  'إدارة السبونسر', 'Sponsor manager'),
              onPressed: _openSponsorManager,
              icon: const Icon(Icons.workspace_premium_rounded,
                  color: Color(0xFFD99B00)),
            ),
            IconButton(
              tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: _tr('چوونەدەرەوە', 'تسجيل الخروج', 'Log out'),
              onPressed: _signingOut ? null : _signOut,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: FutureBuilder<Map<String, dynamic>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.lock_outline, size: 45, color: _navy),
                  const SizedBox(height: 12),
                  Text(_tr(
                    'ئەم بەشە تەنها بۆ خاوەنی سیستەمە. ئەگەر تۆ خاوەنەکەیت، هەردوو فایلی SQL جێبەجێ بکە و UID ـی هەژمارەکەت دیاری بکە.',
                    'هذا القسم للمالك فقط. إذا كنت المالك، تحقق من إعدادات SQL ومعرّف حسابك.',
                    'Owner access only. If you are the owner, verify the SQL setup and your account UID.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _navy, height: 1.6,
                      fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
                  const SizedBox(height: 13),
                  OutlinedButton.icon(onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                    label: Text(_tr('هەوڵدانەوە', 'إعادة المحاولة', 'Retry'))),
                ]),
              ));
            }
            return _dashboard(snapshot.data ?? <String, dynamic>{});
          },
        ),
      ),
    );
  }
}