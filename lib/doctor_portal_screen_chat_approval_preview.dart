// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/rendering.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_screen.dart';
import 'medical_records_screen.dart';
import 'doctor_patient_archive_screen.dart';
import 'doctor_statistics_screen.dart';
import 'renma_health_statistics_screen.dart';
import 'renma_specialties.dart';
import 'pharmacy_workflow_screen.dart';
import 'renma_language.dart';
import 'renma_secretary_connections.dart';
import 'renma_doctor_appointment_history.dart';
import 'renma_doctor_profile_screen.dart';
import 'renma_professional_chat.dart';
import 'renma_chat_doctor_pharmacy_approval.dart';
import 'renma_clinic_tickets_module.dart';
import 'renma_dentist_dashboard.dart';


// RENMA advertising categories.  These select WHICH approved media appears
// in the same carousel; they do not alter bookings, doctors or Supabase rows.
enum _RenmaAdCategory { privateClinics, privateHospitals, pharmacies }

// Ads are intentionally empty until real media is supplied.  Each ad must
// explicitly belong to one category.  Do not put sample/fabricated ads here.
class _RenmaAdMedia {
  const _RenmaAdMedia.image(
    this.source, {
    required this.category,
    this.id = '',
    this.title = '',
    this.description = '',
    this.authorRole = 'owner',
    this.authorName = 'RENMA HEALTH',
    this.doctorId,
    this.submittedByProfileId,
    this.isVerified = true,
    this.isActive = true,
    this.hiddenByOwner = false,
    this.targetCity = 'all',
    this.targetDistrict = '',
    this.ctaType = 'none',
    this.contactPhone = '',
    this.clinicAddress = '',
    this.clinicLatitude,
    this.clinicLongitude,
    this.expiresAt,
    this.viewsCount = 0,
    this.clicksCount = 0,
    this.storagePath = '',
  }) : isVideo = false, isAssetImage = false;

  const _RenmaAdMedia.assetImage(
    this.source, {
    required this.category,
    this.id = '',
    this.title = '',
    this.description = '',
    this.authorRole = 'owner',
    this.authorName = 'RENMA HEALTH',
    this.doctorId,
    this.submittedByProfileId,
    this.isVerified = true,
    this.isActive = true,
    this.hiddenByOwner = false,
    this.targetCity = 'all',
    this.targetDistrict = '',
    this.ctaType = 'none',
    this.contactPhone = '',
    this.clinicAddress = '',
    this.clinicLatitude,
    this.clinicLongitude,
    this.expiresAt,
    this.viewsCount = 0,
    this.clicksCount = 0,
    this.storagePath = '',
  }) : isVideo = false, isAssetImage = true;

  const _RenmaAdMedia.video(
    this.source, {
    required this.category,
    this.id = '',
    this.title = '',
    this.description = '',
    this.authorRole = 'owner',
    this.authorName = 'RENMA HEALTH',
    this.doctorId,
    this.submittedByProfileId,
    this.isVerified = true,
    this.isActive = true,
    this.hiddenByOwner = false,
    this.targetCity = 'all',
    this.targetDistrict = '',
    this.ctaType = 'none',
    this.contactPhone = '',
    this.clinicAddress = '',
    this.clinicLatitude,
    this.clinicLongitude,
    this.expiresAt,
    this.viewsCount = 0,
    this.clicksCount = 0,
    this.storagePath = '',
  }) : isVideo = true, isAssetImage = false;

  final String source;
  final _RenmaAdCategory category;
  final bool isVideo;
  final bool isAssetImage;
  final String id;
  final String title;
  final String description;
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
  final String storagePath;

  bool get isExpired =>
      expiresAt != null && expiresAt!.toUtc().isBefore(DateTime.now().toUtc());
  bool get isLiveNow => isActive && !hiddenByOwner && !isExpired;
}

const List<_RenmaAdMedia> _renmaDoctorAdvertisements = [
  // Add approved, real ads here when ready, for example:
  // _RenmaAdMedia.image('https://example.com/clinic.jpg',
  //     category: _RenmaAdCategory.privateClinics),
  // _RenmaAdMedia.video('https://example.com/hospital.mp4',
  //     category: _RenmaAdCategory.privateHospitals),
  // _RenmaAdMedia.image('https://example.com/pharmacy.jpg',
  //     category: _RenmaAdCategory.pharmacies),
  // Local images can use _RenmaAdMedia.assetImage(...) after adding the
  // asset path in pubspec.yaml. No new SQL or assets are required here.
];

// Parses the doctor's written hours without changing the stored schedule.
// Ambiguous/unsupported hours are rejected rather than inventing times.
class _AppointmentTimeSlot {
  const _AppointmentTimeSlot(this.minutes, this.label);
  final int minutes;
  final String label;
}

List<_AppointmentTimeSlot> _appointmentTimeSlots(String source) {
  var text = source.toLowerCase().replaceAll('‌', '')
      .replaceAll('ي', 'ی').replaceAll('ك', 'ک').replaceAll('ة', 'ە')
      .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '');
  const digitSets = ['٠١٢٣٤٥٦٧٨٩', '۰۱۲۳۴۵۶۷۸۹'];
  for (final digits in digitSets) {
    for (var i = 0; i < 10; i++) {
      text = text.replaceAll(digits[i], '$i');
    }
  }
  const marker = r'(?:a\.?\s*m\.?|p\.?\s*m\.?|بەیانی|پێش نیوەڕۆ|دوای نیوەڕۆ|ئێوارە|شەو|صباحاً|صباحا|صباح|مساءً|مساءا|مساء|ص|م)';
  final rangePattern = RegExp(
    r'(\d{1,2})(?:\s*[:：]\s*(\d{2}))?\s*(' + marker + r')?\s*'
    r'(?:-|–|—|تا|بۆ|إلى|الی|الى|to)\s*'
    r'(\d{1,2})(?:\s*[:：]\s*(\d{2}))?\s*(' + marker + r')?',
  );
  final matches = rangePattern.allMatches(text).toList();
  if (matches.isEmpty) return [];
  // Only simple ranges are supported; day-specific schedules need structured data.
  final remainder = text.replaceAll(rangePattern, '')
      .replaceAll(RegExp(r'from|and|لە|له|من|و'), '')
      .replaceAll(RegExp(r'[\s,،;؛/|()]+'), '');
  if (remainder.isNotEmpty) return [];

  int? period(String? value) {
    if (value == null) return null;
    final v = value.replaceAll(RegExp(r'[.\s]'), '');
    return v.startsWith('p') || v.startsWith('م') ||
        v == 'ئێوارە' || v == 'شەو' || v == 'دواینیوەڕۆ' ? 1 : 0;
  }

  final output = <int, _AppointmentTimeSlot>{};
  for (final match in matches) {
    final h1 = int.parse(match[1]!);
    final h2 = int.parse(match[4]!);
    final m1 = int.parse(match[2] ?? '0');
    final m2 = int.parse(match[5] ?? '0');
    final p1 = period(match[3]);
    final p2 = period(match[6]);
    final twelveHour = p1 != null || p2 != null;
    if (m1 > 59 || m2 > 59 || h1 > 23 || h2 > 24 ||
        (h2 == 24 && m2 != 0)) return [];
    if (twelveHour && (h1 < 1 || h1 > 12 || h2 < 1 || h2 > 12)) return [];
    var start = h1 * 60 + m1;
    var end = h2 * 60 + m2;
    if (twelveHour) {
      // A single suffix applies to both ends (e.g. 4–8 PM).
      // Cross-period ranges must state both suffixes (e.g. 11 AM–2 PM).
      start = (h1 % 12 + (p1 ?? p2!) * 12) * 60 + m1;
      end = (h2 % 12 + (p2 ?? p1!) * 12) * 60 + m2;
    }
    // A clinic shift can finish after midnight (e.g. 20:00–02:30).
    // After-midnight slots are offset by +1440 minutes from the shift date.
    if (end == start) return [];
    if (end < start) {
      // Fail closed for ambiguous legacy free-text like "8:00 - 4:00".
      // Explicit AM/PM or zero-padded 24-hour ranges are unambiguous.
      final canonical24Hour = RegExp(
        r'^\s*\d{2}:\d{2}\s*-\s*\d{2}:\d{2}\s*$').hasMatch(text);
      if (!twelveHour && !canonical24Hour) return [];
      end += 24 * 60;
    }
    final markers = '${match[3] ?? ''} ${match[6] ?? ''}';
    String label(int minute) {
      final hour = (minute ~/ 60) % 24;
      final mm = (minute % 60).toString().padLeft(2, '0');
      var value = '${hour.toString().padLeft(2, '0')}:$mm';
      if (twelveHour) {
        final pm = hour >= 12;
        String suffix;
        if (RegExp(r'[ap]').hasMatch(markers)) {
          suffix = pm ? 'PM' : 'AM';
        } else if (RegExp(r'ص|م').hasMatch(markers)) {
          suffix = pm ? 'م' : 'ص';
        } else {
          suffix = pm ? (hour >= 18 ? 'شەو' : 'ئێوارە') : 'بەیانی';
        }
        value = '${hour % 12 == 0 ? 12 : hour % 12}:$mm $suffix';
      }
      // Preserve the doctor's numeral family too.
      for (final digits in digitSets) {
        if (source.split('').any((c) => digits.contains(c))) {
          return value.replaceAllMapped(RegExp(r'\d'), (m) => digits[int.parse(m[0]!)]);
        }
      }
      return value;
    }
    // Include only complete ten-minute slots before the closing time.
    for (var minute = start; minute + 10 <= end; minute += 10) {
      output.putIfAbsent(minute, () => _AppointmentTimeSlot(minute, label(minute)));
    }
  }
  final slots = output.values.toList()..sort((a, b) => a.minutes.compareTo(b.minutes));
  return slots;
}

class DoctorModel {
  final String id;
  final String fullName;
  final String specialty;
  final String specialty2;
  final String city;
  final String district;
  final String locationAddress;
  final String sittingDays;
  final String sittingHours;
  final String phone;
  final String providerCode;

  DoctorModel({
    required this.id,
    required this.fullName,
    required this.specialty,
    required this.specialty2,
    required this.city,
    required this.district,
    required this.locationAddress,
    required this.sittingDays,
    required this.sittingHours,
    required this.phone,
    this.providerCode = '',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': fullName,
      'specialty': specialty,
      'specialty2': specialty2,
      'city': city,
      'district': district,
      'clinic_address': locationAddress,
      'sitting_days': sittingDays,
      'sitting_hours': sittingHours,
      'phone': phone,
      'provider_code': providerCode,
    };
  }

  factory DoctorModel.fromMap(Map<String, dynamic> map) {
    return DoctorModel(
      id: (map['id'] ?? map['doctor_id'] ?? 'DOC-2026-000').toString(),
      fullName: (map['name'] ?? map['full_name'] ?? map['fullName'] ?? 'د. پزیشکی بەڕێز').toString(),
      specialty: (map['specialty'] ?? 'پزیشکی گشتی').toString(),
      specialty2: (map['specialty2'] ?? '').toString(),
      city: (map['city'] ?? 'هەولێر').toString(),
      district: (map['district'] ?? 'ناوەند').toString(),
      locationAddress: (map['clinic_address'] ?? map['location_address'] ?? map['locationAddress'] ?? 'نۆرینگەی تایبەت').toString(),
      sittingDays: (map['sitting_days'] ?? map['sittingDays'] ?? 'شەممە تا چوارشەممە').toString(),
      sittingHours: (map['sitting_hours'] ?? map['sittingHours'] ?? '').toString(),
      phone: (map['phone'] ?? '').toString(),
      providerCode: (map['provider_code'] ?? '').toString(),
    );
  }
}

class DoctorHomeScreen extends StatefulWidget {
  final DoctorModel doctor;
  const DoctorHomeScreen({super.key, required this.doctor});

  @override
  State<DoctorHomeScreen> createState() => _DoctorHomeScreenState();
}

class _DoctorHomeScreenState extends State<DoctorHomeScreen> {
  static const Color doctorMedicalBlue = Color(0xFF079447);
  static const Color doctorDarkBlue = Color(0xFF065F46);
  static const Color cyanAccent = Color(0xFF00B4D8);

  // ستایلی هاوشێوەی داشبۆردی دەرمانخانە (بۆردی شینی تۆخ و فۆنتی گەورە و ڕوون)
  static const Color _renmaNavy = Color(0xFF079447);
  static const Color _renmaNavyLight = Color(0xFF14775C);
  static const Color _renmaSurface = Color(0xFFF1F5FB);
  static const Color _renmaBorder = Color(0xFFDCE6F3);
  static const Color _renmaGreen = Color(0xFF079447);
  static const Color _renmaMintText = Color(0xFF4ADE80);
  static const Color _renmaInk = Color(0xFF111111);

  final GlobalKey _docCardBoundaryKey = GlobalKey();

  Uint8List? _docQrCodeBytes;
  bool _isLoadingQr = false;

  List<Map<String, dynamic>> _bookedPatientsList = [];
  String? _selectedPatientBookingId;

  int _selectedLocationTab = 0;
  // Only affects the ad carousel shown under the three advertising buttons.
  _RenmaAdCategory _selectedAdCategory = _RenmaAdCategory.privateClinics;
  late String _selectedDayFilter;

  late DoctorModel _currentDoctor;
  // Exact clinic coordinates remain in the existing doctors table.
  double? _renmaClinicLatitude;
  double? _renmaClinicLongitude;

  // RENMA: Photo saved by the existing doctor profile screen.
  // Read-only; no changes to the clinic, appointments, or account data.
  String? _renmaHeaderPhotoUrl;

  // RENMA Phase 3: Smart medical advertisements (Supabase live + doctor self-service).
  static const String _renmaAdsBucket = 'renma-ads';
  static const String _renmaAdsTable = 'renma_advertisements';
  static const int _renmaMaxAdFileBytes = 25 * 1024 * 1024; // 25 MB
  List<_RenmaAdMedia> _renmaLiveAdvertisements = const [];
  List<_RenmaAdMedia> _renmaMyDoctorAds = const [];
  bool _loadingRenmaAdvertisements = false;
  bool _adMenuExpanded = false;
  bool _isSideMenuOpen = true;

  // بەشی پلیت و خەرجی نۆرینگە (هاوبەش لەگەڵ سکرتێر لە Supabase)
  bool _showTicketsSection = false;
  bool _showDentalChartSection = false;
  bool _showDentalInstallmentsSection = false;
  final Set<String> _recordedViewAdIds = <String>{};
  final Set<String> _busyMyAdIds = <String>{};

  final List<String> _specialties = renmaSpecialties;

  String _tr(String ku, String ar, String en) {
    final language = RenmaLanguageScope.read(context).language;

    switch (language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  String _displayDay(String value) {
    final language = RenmaLanguageScope.read(context).language;
    if (language == RenmaAppLanguage.ku) return value;

    const ar = <String, String>{
      'هەموو ڕۆژەکان': 'جميع الأيام',
      'شەممە': 'السبت',
      'یەکشەممە': 'الأحد',
      'دووشەممە': 'الاثنين',
      'سێشەممە': 'الثلاثاء',
      'چوارشەممە': 'الأربعاء',
      'پێنجشەممە': 'الخميس',
      'هەینی': 'الجمعة',
    };

    const en = <String, String>{
      'هەموو ڕۆژەکان': 'All days',
      'شەممە': 'Saturday',
      'یەکشەممە': 'Sunday',
      'دووشەممە': 'Monday',
      'سێشەممە': 'Tuesday',
      'چوارشەممە': 'Wednesday',
      'پێنجشەممە': 'Thursday',
      'هەینی': 'Friday',
    };

    return language == RenmaAppLanguage.ar
        ? (ar[value] ?? value)
        : (en[value] ?? value);
  }

  String _displaySpecialty(String value) {
    final language = RenmaLanguageScope.read(context).language;
    if (language == RenmaAppLanguage.ku) return value;

    const ar = <String, String>{
      'هەناوی و دڵ': 'القلب والأوعية الدموية',
      'میشک و دەمار': 'الدماغ والأعصاب',
      'نەخۆشی شەکرە': 'السكري',
      'شێرپەنجە': 'الأورام والسرطان',
      'منداڵان': 'طب الأطفال',
      'ئافرەتان و منداڵبوون': 'النسائية والتوليد',
      'پێست و جوانکاری': 'الجلدية والتجميل',
      'ئێسک و شکان': 'العظام والكسور',
      'چاو': 'طب العيون',
      'قورگ و لووت و گوێ': 'الأنف والأذن والحنجرة',
      'ددان': 'طب الأسنان',
      'دەروونی': 'الطب النفسي',
      'گشتی': 'الطب العام',
      'پزیشکی گشتی': 'الطب العام',
      'دەرمانساز': 'صيدلي',
    };

    const en = <String, String>{
      'هەناوی و دڵ': 'Cardiology',
      'میشک و دەمار': 'Neurology',
      'نەخۆشی شەکرە': 'Diabetes',
      'شێرپەنجە': 'Oncology',
      'منداڵان': 'Pediatrics',
      'ئافرەتان و منداڵبوون': 'Obstetrics & Gynecology',
      'پێست و جوانکاری': 'Dermatology & Aesthetics',
      'ئێسک و شکان': 'Orthopedics & Fractures',
      'چاو': 'Ophthalmology',
      'قورگ و لووت و گوێ': 'ENT',
      'ددان': 'Dentistry',
      'دەروونی': 'Psychiatry',
      'گشتی': 'General Medicine',
      'پزیشکی گشتی': 'General Medicine',
      'دەرمانساز': 'Pharmacist',
    };

    return language == RenmaAppLanguage.ar
        ? (ar[value] ?? value)
        : (en[value] ?? value);
  }

  String _displayPlace(String value) {
    final language = RenmaLanguageScope.read(context).language;
    if (language == RenmaAppLanguage.ku) return value;

    const ar = <String, String>{
      'هەولێر': 'أربيل',
      'ناوەندی هەولێر': 'مركز أربيل',
      'سۆران': 'سوران',
      'ڕواندز': 'رواندوز',
      'شەقڵاوە': 'شقلاوة',
      'کۆیە': 'كويسنجق',
      'خەبات': 'خبات',
      'مێرگەسۆر': 'ميرگاسور',
      'سلێمانی': 'السليمانية',
      'ناوەندی سلێمانی': 'مركز السليمانية',
      'ڕانیە': 'رانية',
      'قەڵادزێ': 'قلعة دزة',
      'دەربەندیخان': 'دربنديخان',
      'کەلار': 'كلار',
      'چەمچەماڵ': 'جمجمال',
      'دوکان': 'دوكان',
      'دهۆک': 'دهوك',
      'ناوەندی دهۆک': 'مركز دهوك',
      'زاخۆ': 'زاخو',
      'ئامێدی': 'العمادية',
      'شێخان': 'الشيخان',
      'ئاکرێ': 'عقرة',
      'بەردەڕەش': 'بردرش',
      'سێمێل': 'سميل',
      'کەرکووک': 'كركوك',
      'ناوەندی کەرکووک': 'مركز كركوك',
      'حەویجە': 'الحويجة',
      'داقووق': 'داقوق',
      'دوبز': 'دبس',
      'هەڵەبجە': 'حلبجة',
      'ناوەندی هەڵەبجە': 'مركز حلبجة',
      'شارەزوور': 'شارزور',
      'پێنجوێن': 'بنجوين',
      'سەیدسادق': 'سيد صادق',
      'خورماڵ': 'خورمال',
      'ناوەند': 'المركز',
    };

    const en = <String, String>{
      'هەولێر': 'Erbil',
      'ناوەندی هەولێر': 'Erbil Center',
      'سۆران': 'Soran',
      'ڕواندز': 'Rawanduz',
      'شەقڵاوە': 'Shaqlawa',
      'کۆیە': 'Koya',
      'خەبات': 'Khabat',
      'مێرگەسۆر': 'Mergasor',
      'سلێمانی': 'Sulaymaniyah',
      'ناوەندی سلێمانی': 'Sulaymaniyah Center',
      'ڕانیە': 'Ranya',
      'قەڵادزێ': 'Qaladze',
      'دەربەندیخان': 'Darbandikhan',
      'کەلار': 'Kalar',
      'چەمچەماڵ': 'Chamchamal',
      'دوکان': 'Dukan',
      'دهۆک': 'Duhok',
      'ناوەندی دهۆک': 'Duhok Center',
      'زاخۆ': 'Zakho',
      'ئامێدی': 'Amedi',
      'شێخان': 'Shekhan',
      'ئاکرێ': 'Akre',
      'بەردەڕەش': 'Bardarash',
      'سێمێل': 'Semel',
      'کەرکووک': 'Kirkuk',
      'ناوەندی کەرکووک': 'Kirkuk Center',
      'حەویجە': 'Hawija',
      'داقووق': 'Daquq',
      'دوبز': 'Dibis',
      'هەڵەبجە': 'Halabja',
      'ناوەندی هەڵەبجە': 'Halabja Center',
      'شارەزوور': 'Sharazur',
      'پێنجوێن': 'Penjwen',
      'سەیدسادق': 'Said Sadiq',
      'خورماڵ': 'Khurmal',
      'ناوەند': 'Center',
    };

    return language == RenmaAppLanguage.ar
        ? (ar[value] ?? value)
        : (en[value] ?? value);
  }

  Future<void> _showLanguagePicker() async {
    final controller = RenmaLanguageScope.read(context);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return Directionality(
              textDirection: controller.textDirection,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                title: Row(
                  children: [
                    const Icon(
                      Icons.public_rounded,
                      color: doctorMedicalBlue,
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _tr(
                          'هەڵبژاردنی زمان',
                          'اختيار اللغة',
                          'Choose language',
                        ),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: doctorDarkBlue,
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
                  width: 360,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: RenmaAppLanguage.values.map((language) {
                      final selected = controller.language == language;

                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () async {
                            await controller.setLanguage(language);
                            if (dialogContext.mounted) {
                              Navigator.of(dialogContext).pop();
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 13,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? doctorMedicalBlue.withValues(alpha: 0.09)
                                  : const Color(0xFFF7F9FC),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? doctorMedicalBlue
                                    : Colors.black12,
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 48,
                                  height: 40,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? doctorMedicalBlue
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    language.shortLabel,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900,
                                      color: selected
                                          ? Colors.white
                                          : doctorDarkBlue,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    language.displayName,
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: selected
                                          ? doctorMedicalBlue
                                          : doctorDarkBlue,
                                      fontFamilyFallback: const [
                                        'Noto Sans Arabic',
                                        'Tahoma',
                                        'Arial',
                                      ],
                                    ),
                                  ),
                                ),
                                Icon(
                                  selected
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  color: selected
                                      ? doctorMedicalBlue
                                      : Colors.black38,
                                  size: 24,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (mounted) {
      setState(() {});
    }
  }

  Widget _buildDoctorLanguageButton() {
    final controller = RenmaLanguageScope.watch(context);
    final narrow = MediaQuery.sizeOf(context).width < 560;
    return Tooltip(
      message: _tr('زمان', 'اللغة', 'Language'),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: _showLanguagePicker,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: narrow ? 10 : 17,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white.withValues(alpha: 0.9)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.language_rounded,
                  size: 22,
                  color: _renmaNavy,
                ),
                const SizedBox(width: 8),
                Text(
                  narrow ? controller.shortLabel : controller.language.displayName,
                  style: const TextStyle(
                    color: _renmaNavy,
                    fontWeight: FontWeight.w900,
                    fontSize: 15.5,
                    fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: _renmaNavy,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  final Map<String, List<String>> _cityDistricts = {
    'هەولێر': ['ناوەندی هەولێر', 'سۆران', 'ڕواندز', 'شەقڵاوە', 'کۆیە', 'خەبات', 'مێرگەسۆر'],
    'سلێمانی': ['ناوەندی سلێمانی', 'ڕانیە', 'قەڵادزێ', 'دەربەندیخان', 'کەلار', 'چەمچەماڵ', 'دوکان'],
    'دهۆک': ['ناوەندی دهۆک', 'زاخۆ', 'ئامێدی', 'شێخان', 'ئاکرێ', 'بەردەڕەش', 'سێمێل'],
    'کەرکووک': ['ناوەندی کەرکووک', 'حەویجە', 'داقووق', 'دوبز'],
    'هەڵەبجە': ['ناوەندی هەڵەبجە', 'شارەزوور', 'پێنجوێن', 'سەیدسادق', 'خورماڵ'],
  };

  final List<String> _weekDays = [
    'شەممە',
    'یەکشەممە',
    'دووشەممە',
    'سێشەممە',
    'چوارشەممە',
    'پێنجشەممە',
    'هەینی',
  ];

  Map<String, dynamic> _doctorSchedule = {};

  Timer? _appointmentPoll;
  bool _loadingAppointments = false;
  bool _loadedAppointmentBaseline = false;
  final Set<String> _busyAppointmentIds = {};

  Future<void> _initializeAppointments() async {
    unawaited(_loadRenmaAdvertisements());
    await _loadDoctorDataFromSupabase();
    if (!mounted) return;
    unawaited(_loadRenmaHeaderPhoto());
    unawaited(_loadRenmaAdvertisements());
    await _loadBookedPatientsForThisDoctor();
    if (!mounted) return;
    _appointmentPoll = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) {
        _loadBookedPatientsForThisDoctor();
        unawaited(_loadRenmaAdvertisements());
      }
    });
  }

  @override
  void dispose() {
    _appointmentPoll?.cancel();
    super.dispose();
  }

  // Display only: respect this doctor's saved 12/24-hour sitting-hours format.
  // Stored appointment values and RPC parameters stay unchanged.
  String _displayBookingClock(dynamic raw) {
    final value = (raw ?? '—').toString().trim();
    final schedule = _currentDoctor.sittingHours;
    final use12Hour = RegExp(r'\b(?:am|pm)\b', caseSensitive: false)
            .hasMatch(schedule) ||
        RegExp(r'بەیانی|ئێوارە|شەو|دوای نیوەڕۆ|پێش نیوەڕۆ|صباح|مساء')
            .hasMatch(schedule);
    final use24Hour = RegExp(
      r'^\s*\d{1,2}:\d{2}\s*[-–—]\s*\d{1,2}:\d{2}\s*$',
    ).hasMatch(schedule);
    if (!use12Hour && !use24Hour) return value;

    final clock = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$',
        caseSensitive: false).firstMatch(value);
    if (clock == null) return value;
    var hour = int.parse(clock.group(1)!);
    final minute = int.parse(clock.group(2)!);
    if (minute > 59) return value;
    final period = clock.group(3)?.toUpperCase();
    if (period != null) {
      if (hour < 1 || hour > 12) return value;
      hour = (hour % 12) + (period == 'PM' ? 12 : 0);
    } else if (hour > 23) {
      return value;
    }
    final mm = minute.toString().padLeft(2, '0');
    if (use12Hour) {
      final h12 = hour % 12 == 0 ? 12 : hour % 12;
      return '$h12:$mm ${hour >= 12 ? 'PM' : 'AM'}';
    }
    return '${hour.toString().padLeft(2, '0')}:$mm';
  }

  String _requestStatus(Map<String, dynamic> booking) =>
      (booking['status'] ?? 'pending').toString();

  String _requestStatusLabel(String status) {
    switch (status) {
      case 'confirmed':
      case 'booked':
        return _tr('قبوڵکراو', 'مقبول', 'Accepted');
      case 'proposed':
        return _tr('چاوەڕوانی وەڵامی نەخۆش', 'بانتظار رد المريض', 'Waiting for patient');
      case 'rejected':
        return _tr('ڕەتکراوەتەوە', 'مرفوض', 'Declined');
      case 'completed':
        return _tr('پشکنرا', 'تم الفحص', 'Completed');
      case 'pending':
        return _tr('داواکاریی نوێ', 'طلب جديد', 'New request');
      default:
        return status;
    }
  }

  void _openAppointmentRequests() {
    setState(() => _selectedDayFilter = 'هەموو ڕۆژەکان');
    final requests = _bookedPatientsList
        .where((b) => _requestStatus(b) == 'pending' || _requestStatus(b) == 'proposed')
        .toList();
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          title: Text(_tr('داواکارییەکانی نۆرە', 'طلبات المواعيد', 'Appointment requests')),
          content: SizedBox(
            width: 480,
            child: requests.isEmpty
                ? Text(_tr('داواکارییەکی نوێ نییە.', 'لا توجد طلبات جديدة.', 'No new requests.'))
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: requests.length,
                    itemBuilder: (_, index) {
                      final b = requests[index];
                      return ListTile(
                        title: Text((b['patient_name'] ?? '').toString()),
                        subtitle: Text('${b['appointment_date'] ?? ''} • ${_displayBookingClock(b['appointment_time'])}\n'
                            '${_requestStatusLabel(_requestStatus(b))}'),
                        onTap: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _selectedPatientBookingId = b['id'].toString();
                            _selectedLocationTab = b['is_second_location'] == true ||
                                b['isSecondLocation'] == true ||
                                (b['location']?.toString().contains('دووەم') ?? false) ? 1 : 0;
                          });
                        },
                      );
                    },
                  ),
          ),
          actions: [
TextButton(onPressed: () => Navigator.pop(ctx),
            child: Text(_tr('داخستن', 'إغلاق', 'Close')))
            ],
        ),
      ),
    );
  }

  Future<bool> _respondToAppointment(Map<String, dynamic> booking, String action,
      {String? proposedTime}) async {
    final id = (booking['id'] ?? '').toString();
    if (id.isEmpty || _busyAppointmentIds.contains(id)) return false;
    setState(() => _busyAppointmentIds.add(id));
    try {
      await Supabase.instance.client.rpc('renma_doctor_appointment_response', params: {
        'p_booking_id': id,
        'p_action': action,
        'p_expected_version': booking['appointment_response_version'] ?? 0,
        'p_proposed_time': proposedTime,
      });
      if (!mounted) return true;
      await _loadBookedPatientsForThisDoctor();
      if (!mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(action == 'propose'
          ? _tr('کاتی نوێ پێشنیار کرا؛ چاوەڕوانی وەڵامی نەخۆشە.', 'تم اقتراح الوقت؛ بانتظار رد المريض.', 'Time proposed; waiting for the patient.')
          : _tr('وەڵامەکەت خەزن کرا.', 'تم حفظ ردك.', 'Your response was saved.')),
      ));
      return true;
    } catch (e) {
      if (mounted) {
        final message = e is PostgrestException &&
            (e.code == '23P01' || e.code == '23505' || e.message.contains('SLOT_TAKEN'))
          ? _tr('ئەم کاتە گیراوە؛ کاتێکی تر هەڵبژێرە.', 'هذا الوقت محجوز؛ اختر وقتاً آخر.', 'This time is taken; choose another.')
          : e is PostgrestException && e.message.contains('STALE_REQUEST')
            ? _tr('داواکارییەکە گۆڕاوە؛ لیستەکە نوێ بکەرەوە.', 'تغير الطلب؛ حدّث القائمة.', 'The request changed; refresh the list.')
            : _tr('وەڵامەکە خەزن نەکرا.', 'لم يتم حفظ الرد.', 'The response was not saved.');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$message\n$e')));
        await _loadBookedPatientsForThisDoctor();
      }
      return false;
    } finally {
      if (mounted) setState(() => _busyAppointmentIds.remove(id));
    }
  }

  Future<void> _proposeAppointmentTime(Map<String, dynamic> booking) async {
    // A proposed time keeps its booking date in the existing workflow.
    // Do not offer next-day minutes here without changing that date as well.
    final slots = _appointmentTimeSlots(_currentDoctor.sittingHours)
        .where((slot) => slot.minutes < 24 * 60).toList();
    _AppointmentTimeSlot? selection;
    bool saving = false;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(builder: (dialogContext, update) {
        return Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            title: Text(_tr('پێشنیاری کاتێکی تر', 'اقتراح وقت آخر', 'Propose another time')),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${booking['appointment_date'] ?? ''}\n${_currentDoctor.sittingHours}'),
                const SizedBox(height: 12),
                if (slots.isEmpty)
                  Text(_tr('کاتی کارکردن بە شێوەی ڕوون بنووسە، وەک 16:00 - 20:00.',
                    'اكتب ساعات العمل بوضوح مثل 16:00 - 20:00.', 'Use clear working hours, such as 16:00 - 20:00.'))
                else SizedBox(height: 260, child: ListView.builder(
                  itemCount: slots.length,
                  itemBuilder: (_, index) {
                    final slot = slots[index];
                    final selected = selection?.minutes == slot.minutes;
                    return ListTile(
                      selected: selected,
                      selectedTileColor: const Color(0xFFE3F2FD),
                      leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
                      title: Text(slot.label),
                      onTap: saving ? null : () => update(() => selection = slot),
                    );
                  },
                )),
                const SizedBox(height: 8),
                Text(_tr('پێشنیارەکە پێویستی بە قبوڵکردنی نەخۆش هەیە.',
                  'الاقتراح يحتاج إلى موافقة المريض.', 'The patient must accept this proposal.')),
              ]),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx),
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
              ElevatedButton(onPressed: saving || selection == null ? null : () async {
                update(() => saving = true);
                final success = await _respondToAppointment(booking, 'propose', proposedTime: selection!.label);
                if (!ctx.mounted) return;
                if (success) { Navigator.pop(ctx); } else { update(() => saving = false); }
              }, child: Text(_tr('ناردنی پێشنیار', 'إرسال الاقتراح', 'Send proposal'))),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildAppointmentResponse(
    Map<String, dynamic> booking, {
    bool showSummary = true,
  }) {
    final status = _requestStatus(booking);
    final busy = _busyAppointmentIds.contains(booking['id'].toString());
    final proposed = (booking['proposed_time'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (showSummary) ...[
          Text('${_tr('کات', 'الوقت', 'Time')}: ${_displayBookingClock(booking['appointment_time'])}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: _renmaNavy)),
          const SizedBox(height: 6),
          Text(_requestStatusLabel(status), style: TextStyle(
            color: status == 'rejected' ? Colors.redAccent : _renmaNavyLight,
            fontSize: 13.5,
            fontWeight: FontWeight.w800)),
        ],
        if (status == 'proposed' && proposed.isNotEmpty)
          Text('${_tr('کاتی پێشنیارکراو', 'الوقت المقترح', 'Proposed time')}: ${_displayBookingClock(proposed)}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
        if (status == 'pending' || status == 'proposed') ...[
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (status == 'pending') ElevatedButton.icon(
              onPressed: busy ? null : () => _respondToAppointment(booking, 'accept'),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(_tr('قبوڵکردن', 'قبول', 'Accept'),
                style: const TextStyle(fontWeight: FontWeight.w900)),
              style: ElevatedButton.styleFrom(backgroundColor: _renmaGreen, foregroundColor: Colors.white),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _proposeAppointmentTime(booking),
              icon: const Icon(Icons.schedule_rounded, size: 18),
              label: Text(_tr('کاتێکی تر', 'وقت آخر', 'Another time'),
                style: const TextStyle(fontWeight: FontWeight.w900)),
              style: OutlinedButton.styleFrom(
                foregroundColor: _renmaNavy,
                side: const BorderSide(color: _renmaNavy, width: 1.4),
              ),
            ),
            TextButton.icon(
              onPressed: busy ? null : () => _respondToAppointment(booking, 'reject'),
              icon: const Icon(Icons.close_rounded, size: 18),
              label: Text(_tr('ڕەتکردنەوە', 'رفض', 'Decline'),
                style: const TextStyle(fontWeight: FontWeight.w900)),
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            ),
          ]),
        ],
      ]),
    );
  }

  @override
  void initState() {
    super.initState();
    _currentDoctor = widget.doctor;
    _selectedDayFilter = _dayNameFromDate(DateTime.now());
    _setupImageClipboardListener();
    _fetchDoctorScannableQrCode();
    unawaited(_loadRenmaAdvertisements());
    _initializeAppointments();
  }

  Future<void> _loadDoctorDataFromSupabase() async {
    try {
      final user = Supabase.instance.client.auth.currentUser;

      if (user == null) {
        debugPrint('No logged-in user found.');
        return;
      }

      final response = await Supabase.instance.client
          .from('doctors')
          .select()
          .eq('profile_id', user.id)
          .maybeSingle();

      if (response != null && mounted) {
        setState(() {
          _currentDoctor = DoctorModel.fromMap(response);
          _renmaClinicLatitude = response['latitude'] is num
              ? (response['latitude'] as num).toDouble() : null;
          _renmaClinicLongitude = response['longitude'] is num
              ? (response['longitude'] as num).toDouble() : null;

          if (response['schedule'] != null) {
            _doctorSchedule =
                Map<String, dynamic>.from(response['schedule']);
          }
        });
          } else {
        debugPrint('No doctor row found for profile_id: ${user.id}');
      }
    } catch (e) {
      debugPrint('Error loading doctor data: $e');
    }
  }

  // Read the same PRIVATE photo used by renma_doctor_profile_screen.dart.
  // The signed URL is for this logged-in doctor only; never exposes the bucket.
  Future<void> _loadRenmaHeaderPhoto() async {
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) return;
    try {
      final extended = await client
          .from('renma_doctor_extended_profiles')
          .select('photo_path')
          .eq('doctor_id', _currentDoctor.id)
          .maybeSingle();
      final path = (extended?['photo_path'] ?? '').toString().trim();
      if (path.isEmpty) {
        if (mounted && _renmaHeaderPhotoUrl != null) {
          setState(() => _renmaHeaderPhotoUrl = null);
        }
        return;
      }
      final url = await client.storage
          .from('renma-doctor-profiles')
          .createSignedUrl(path, 3600);
      if (mounted) setState(() => _renmaHeaderPhotoUrl = url);
    } catch (e) {
      // A missing photo or insufficient permission must not break Doctor Portal.
      debugPrint('RENMA: Doctor header photo could not be loaded: $e');
    }
  }

  _RenmaAdCategory? _parseRenmaAdCategory(String raw) {
    switch (raw.trim()) {
      case 'privateClinics':
        return _RenmaAdCategory.privateClinics;
      case 'privateHospitals':
        return _RenmaAdCategory.privateHospitals;
      case 'pharmacies':
        return _RenmaAdCategory.pharmacies;
      default:
        return null;
    }
  }

  String _adCategoryToKey(_RenmaAdCategory category) {
    switch (category) {
      case _RenmaAdCategory.privateClinics:
        return 'privateClinics';
      case _RenmaAdCategory.privateHospitals:
        return 'privateHospitals';
      case _RenmaAdCategory.pharmacies:
        return 'pharmacies';
    }
  }

  String _adCategoryDisplayTitle(_RenmaAdCategory category) {
    switch (category) {
      case _RenmaAdCategory.privateClinics:
        return _tr('ڕیکلامی نۆرینگە تایبەتییەکان',
            'إعلانات العيادات الخاصة', 'Private clinic ads');
      case _RenmaAdCategory.privateHospitals:
        return _tr('ڕیکلامی نەخۆشخانە تایبەتییەکان',
            'إعلانات المستشفيات الخاصة', 'Private hospital ads');
      case _RenmaAdCategory.pharmacies:
        return _tr('ڕیکلامی دەرمانخانەکان',
            'إعلانات الصيدليات', 'Pharmacy ads');
    }
  }

  String _adCtaDisplayLabel(String ctaType) {
    switch (ctaType) {
      case 'call':
        return _tr('پەیوەندیکردن', 'اتصال هاتفي', 'Call now');
      case 'book':
        return _tr('نۆرەگرتن', 'حجز موعد', 'Book appointment');
      case 'profile_gps':
        return _tr('ناونیشان و GPS', 'العنوان و GPS', 'Address & GPS');
      default:
        return _tr('وردەکاری', 'التفاصيل', 'Details');
    }
  }

  IconData _adCtaIcon(String ctaType) {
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

  String _adLocationDisplay(_RenmaAdMedia ad) {
    if (ad.targetCity.isEmpty || ad.targetCity == 'all') {
      return _tr('هەموو شارەکان', 'جميع المحافظات', 'All cities');
    }
    final cityText = _displayPlace(ad.targetCity);
    if (ad.targetDistrict.isNotEmpty) {
      return '$cityText • ${_displayPlace(ad.targetDistrict)}';
    }
    return cityText;
  }

  static String? _renmaAdMimeForExtension(String ext) {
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

  static String _renmaFormatAdBytes(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '$bytes B';
  }

  static int _renmaParseAdInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static double? _renmaParseAdDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '');
  }

  _RenmaAdMedia? _parseRenmaAdRow(Map<String, dynamic> item) {
    final category = _parseRenmaAdCategory((item['category'] ?? '').toString());
    if (category == null) return null;
    final mediaUrl = (item['media_url'] ?? '').toString().trim();
    if (!mediaUrl.startsWith('https://')) return null;
    final mediaKind =
        (item['media_kind'] ?? 'image').toString().trim().toLowerCase();
    final id = (item['id'] ?? '').toString().trim();
    final title = (item['title'] ?? '').toString().trim();
    final description = (item['description'] ?? '').toString().trim();
    final authorRole = (item['author_role'] ?? 'owner').toString().trim();
    final authorName = (item['author_name'] ?? 'RENMA HEALTH').toString().trim();
    final rawDoctorId = (item['doctor_id'] ?? '').toString().trim();
    final rawSubmitter =
        (item['submitted_by_profile_id'] ?? '').toString().trim();
    final isVerified = item['is_verified'] != false;
    final isActive = item['is_active'] == true;
    final hiddenByOwner = item['hidden_by_owner'] == true;
    final targetCity = (item['target_city'] ?? 'all').toString().trim();
    final targetDistrict = (item['target_district'] ?? '').toString().trim();
    final ctaType = (item['cta_type'] ?? 'none').toString().trim();
    final contactPhone = (item['contact_phone'] ?? '').toString().trim();
    final clinicAddress = (item['clinic_address'] ?? '').toString().trim();
    final clinicLat = _renmaParseAdDouble(item['clinic_latitude']);
    final clinicLng = _renmaParseAdDouble(item['clinic_longitude']);
    final expiresAt = DateTime.tryParse((item['expires_at'] ?? '').toString());
    final viewsCount = _renmaParseAdInt(item['views_count']);
    final clicksCount = _renmaParseAdInt(item['clicks_count']);
    final storagePath = (item['storage_path'] ?? '').toString().trim();

    if (mediaKind == 'video') {
      return _RenmaAdMedia.video(
        mediaUrl,
        category: category,
        id: id,
        title: title,
        description: description,
        authorRole: authorRole,
        authorName: authorName.isEmpty ? 'RENMA HEALTH' : authorName,
        doctorId: rawDoctorId.isEmpty ? null : rawDoctorId,
        submittedByProfileId: rawSubmitter.isEmpty ? null : rawSubmitter,
        isVerified: isVerified,
        isActive: isActive,
        hiddenByOwner: hiddenByOwner,
        targetCity: targetCity.isEmpty ? 'all' : targetCity,
        targetDistrict: targetDistrict,
        ctaType: ctaType.isEmpty ? 'none' : ctaType,
        contactPhone: contactPhone,
        clinicAddress: clinicAddress,
        clinicLatitude: clinicLat,
        clinicLongitude: clinicLng,
        expiresAt: expiresAt,
        viewsCount: viewsCount,
        clicksCount: clicksCount,
        storagePath: storagePath,
      );
    }
    if (mediaKind == 'image') {
      return _RenmaAdMedia.image(
        mediaUrl,
        category: category,
        id: id,
        title: title,
        description: description,
        authorRole: authorRole,
        authorName: authorName.isEmpty ? 'RENMA HEALTH' : authorName,
        doctorId: rawDoctorId.isEmpty ? null : rawDoctorId,
        submittedByProfileId: rawSubmitter.isEmpty ? null : rawSubmitter,
        isVerified: isVerified,
        isActive: isActive,
        hiddenByOwner: hiddenByOwner,
        targetCity: targetCity.isEmpty ? 'all' : targetCity,
        targetDistrict: targetDistrict,
        ctaType: ctaType.isEmpty ? 'none' : ctaType,
        contactPhone: contactPhone,
        clinicAddress: clinicAddress,
        clinicLatitude: clinicLat,
        clinicLongitude: clinicLng,
        expiresAt: expiresAt,
        viewsCount: viewsCount,
        clicksCount: clicksCount,
        storagePath: storagePath,
      );
    }
    return null;
  }

  bool _sameRenmaAdList(List<_RenmaAdMedia> a, List<_RenmaAdMedia> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].source != b[i].source ||
          a[i].title != b[i].title ||
          a[i].description != b[i].description ||
          a[i].category != b[i].category ||
          a[i].isVideo != b[i].isVideo ||
          a[i].isActive != b[i].isActive ||
          a[i].hiddenByOwner != b[i].hiddenByOwner ||
          a[i].targetCity != b[i].targetCity ||
          a[i].targetDistrict != b[i].targetDistrict ||
          a[i].ctaType != b[i].ctaType ||
          a[i].viewsCount != b[i].viewsCount ||
          a[i].clicksCount != b[i].clicksCount) {
        return false;
      }
    }
    return true;
  }

  bool _matchesDoctorGeography(_RenmaAdMedia ad, String? currentUserId) {
    if (currentUserId != null && ad.submittedByProfileId == currentUserId) {
      return true;
    }
    if (ad.targetCity.isEmpty || ad.targetCity == 'all') return true;
    if (ad.targetCity != _currentDoctor.city) return false;
    if (ad.targetDistrict.isNotEmpty &&
        ad.targetDistrict != _currentDoctor.district) {
      return false;
    }
    return true;
  }

  // Loads active non-expired ads (with geographic targeting) + this doctor's own ads.
  Future<void> _loadRenmaAdvertisements() async {
    if (_loadingRenmaAdvertisements || !mounted) return;
    _loadingRenmaAdvertisements = true;
    try {
      final client = Supabase.instance.client;
      final currentUser = client.auth.currentUser;

      final rows = await client
          .from(_renmaAdsTable)
          .select()
          .eq('is_active', true)
          .eq('hidden_by_owner', false)
          .order('sort_order', ascending: true)
          .order('created_at', ascending: false);

      final liveParsed = <_RenmaAdMedia>[];
      for (final item in List<Map<String, dynamic>>.from(rows)) {
        final ad = _parseRenmaAdRow(item);
        if (ad == null || !ad.isLiveNow) continue;
        if (!_matchesDoctorGeography(ad, currentUser?.id)) continue;
        liveParsed.add(ad);
      }

      final myAdsParsed = <_RenmaAdMedia>[];
      if (currentUser != null) {
        try {
          final myRows = await client
              .from(_renmaAdsTable)
              .select()
              .eq('submitted_by_profile_id', currentUser.id)
              .order('created_at', ascending: false);
          for (final item in List<Map<String, dynamic>>.from(myRows)) {
            final ad = _parseRenmaAdRow(item);
            if (ad != null) myAdsParsed.add(ad);
          }
        } catch (e) {
          debugPrint('RENMA: Doctor own ads could not be loaded: $e');
        }
      }

      if (!mounted) return;
      final liveChanged = !_sameRenmaAdList(_renmaLiveAdvertisements, liveParsed);
      final mineChanged = !_sameRenmaAdList(_renmaMyDoctorAds, myAdsParsed);
      if (liveChanged || mineChanged) {
        setState(() {
          _renmaLiveAdvertisements = liveParsed;
          _renmaMyDoctorAds = myAdsParsed;
        });
      }
    } catch (e) {
      debugPrint('RENMA: Active advertisements could not be loaded: $e');
    } finally {
      _loadingRenmaAdvertisements = false;
    }
  }

  Future<void> _recordRenmaAdView(_RenmaAdMedia ad) async {
    if (ad.id.isEmpty || _recordedViewAdIds.contains(ad.id)) return;
    _recordedViewAdIds.add(ad.id);
    try {
      await Supabase.instance.client
          .rpc('renma_ad_record_view', params: {'p_ad_id': ad.id});
    } catch (e) {
      debugPrint('RENMA: Ad view count failed: $e');
    }
  }

  Future<void> _recordRenmaAdClick(_RenmaAdMedia ad) async {
    if (ad.id.isEmpty) return;
    try {
      await Supabase.instance.client
          .rpc('renma_ad_record_click', params: {'p_ad_id': ad.id});
    } catch (e) {
      debugPrint('RENMA: Ad click count failed: $e');
    }
  }

  void _openRenmaAdExternalUrl(String url) {
    if (kIsWeb) {
      html.window.open(url, '_blank');
    }
  }

  void _handleRenmaAdAction(_RenmaAdMedia ad) {
    unawaited(_recordRenmaAdClick(ad));
    _showRenmaAdDetailsDialog(ad);
  }

  void _showRenmaAdDetailsDialog(_RenmaAdMedia ad) {
    final hasGps = ad.clinicLatitude != null && ad.clinicLongitude != null;
    final mapsQuery = hasGps
        ? '${ad.clinicLatitude},${ad.clinicLongitude}'
        : (ad.clinicAddress.isNotEmpty
            ? '${ad.clinicAddress} ${ad.targetCity == 'all' ? '' : ad.targetCity}'
                .trim()
            : '');

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          titlePadding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          title: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: doctorDarkBlue,
                child: Icon(
                  ad.authorRole == 'doctor'
                      ? Icons.medical_services_rounded
                      : Icons.campaign_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            ad.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: doctorDarkBlue,
                            ),
                          ),
                        ),
                        if (ad.isVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: doctorMedicalBlue,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${_tr('سپۆنسەرکراو', 'ممّول', 'Sponsored')} • ${_adLocationDisplay(ad)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.black54,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!ad.isVideo)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.network(
                        ad.source,
                        height: 200,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (ad.title.isNotEmpty)
                    Text(
                      ad.title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: doctorDarkBlue,
                      ),
                    ),
                  if (ad.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      ad.description,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.55,
                        color: Colors.black87,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  if (ad.contactPhone.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(11),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F7FC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.phone_rounded,
                              color: doctorMedicalBlue, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SelectableText(
                              ad.contactPhone,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: doctorDarkBlue,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          if (kIsWeb)
                            FilledButton.icon(
                              onPressed: () =>
                                  _openRenmaAdExternalUrl('tel:${ad.contactPhone}'),
                              icon: const Icon(Icons.call_rounded, size: 16),
                              label: Text(_tr('پەیوەندی', 'اتصال', 'Call')),
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF14775C),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (ad.clinicAddress.isNotEmpty || hasGps)
                    Container(
                      padding: const EdgeInsets.all(11),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F7FC),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.place_rounded,
                              color: doctorMedicalBlue, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              ad.clinicAddress.isNotEmpty
                                  ? ad.clinicAddress
                                  : _adLocationDisplay(ad),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: doctorDarkBlue,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          if (kIsWeb && mapsQuery.isNotEmpty)
                            OutlinedButton.icon(
                              onPressed: () => _openRenmaAdExternalUrl(
                                'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(mapsQuery)}',
                              ),
                              icon: const Icon(Icons.map_outlined, size: 16),
                              label: Text(_tr('نەخشە', 'الخريطة', 'Map')),
                            ),
                        ],
                      ),
                    ),
                  if (ad.ctaType == 'book')
                    Padding(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      child: Text(
                        _tr(
                          'بۆ نۆرەگرتن دەتوانیت ڕاستەوخۆ پەیوەندی بە نۆرینگەوە بکەیت یان لە بەشی نەخۆشەکانەوە ناوی پزیشکەکە هەڵبژێریت.',
                          'لحجز موعد يمكنك الاتصال بالعيادة مباشرة أو اختيار الطبيب من بوابة المرضى.',
                          'To book, call the clinic directly or select this doctor in the patient portal.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                          height: 1.45,
                        ),
                      ),
                    ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.visibility_outlined,
                            size: 15, color: doctorMedicalBlue),
                        label: Text(
                          '${ad.viewsCount} ${_tr('بینین', 'مشاهدة', 'views')}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.ads_click_rounded,
                            size: 15, color: doctorDarkBlue),
                        label: Text(
                          '${ad.clicksCount} ${_tr('کلیک', 'نقرة', 'clicks')}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(_tr('داخستن', 'إغلاق', 'Close')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteOwnDoctorAd(
    _RenmaAdMedia ad, {
    VoidCallback? onAfterDelete,
  }) async {
    if (ad.id.isEmpty || _busyMyAdIds.contains(ad.id)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (confirmCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(_tr('سڕینەوەی ڕیکلام', 'حذف الإعلان', 'Delete ad')),
          content: Text(_tr(
            'دڵنیایت دەتەوێت ڕیکلامی "${ad.title}" بسڕیتەوە؟ فایلەکەش لە سیستەم لا دەبرێت.',
            'هل أنت متأكد من حذف إعلان "${ad.title}"؟ سيتم حذف الملف أيضاً.',
            'Are you sure you want to delete "${ad.title}"? The media file will also be removed.',
          )),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(confirmCtx).pop(false),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.of(confirmCtx).pop(true),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(_tr('سڕینەوە', 'حذف', 'Delete')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;

    setState(() => _busyMyAdIds.add(ad.id));
    final client = Supabase.instance.client;
    try {
      await client.from(_renmaAdsTable).delete().eq('id', ad.id);
      if (ad.storagePath.isNotEmpty) {
        try {
          await client.storage.from(_renmaAdsBucket).remove([ad.storagePath]);
        } catch (_) {}
      }
      await _loadRenmaAdvertisements();
      onAfterDelete?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'ڕیکلامەکەت بە سەرکەوتوویی سڕایەوە ✓',
          'تم حذف إعلانك بنجاح ✓',
          'Your advertisement was deleted ✓',
        )),
        backgroundColor: Colors.green.shade700,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          '${_tr('سڕینەوەی ڕیکلام سەرکەوتوو نەبوو', 'تعذر حذف الإعلان', 'Could not delete ad')}: $e',
        ),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) setState(() => _busyMyAdIds.remove(ad.id));
    }
  }

  Future<void> _showDoctorPublishAdDialog() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr(
          'تکایە سەرەتا بە هەژماری پزیشک بچۆ ژوورەوە.',
          'يرجى تسجيل الدخول بحساب الطبيب أولاً.',
          'Please sign in with your doctor account first.',
        )),
        backgroundColor: Colors.orange,
      ));
      return;
    }

    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: _currentDoctor.phone);
    final addressCtrl = TextEditingController(
      text: _currentDoctor.locationAddress == 'نۆرینگەی تایبەت'
          ? ''
          : _currentDoctor.locationAddress,
    );

    _RenmaAdCategory chosenCategory = _RenmaAdCategory.privateClinics;
    String mediaKind = 'image';
    String targetCity = _cityDistricts.containsKey(_currentDoctor.city)
        ? _currentDoctor.city
        : 'all';
    String targetDistrict = '';
    int durationDays = 7;
    String ctaType =
        _currentDoctor.phone.trim().isNotEmpty ? 'call' : 'profile_gps';

    Uint8List? pickedBytes;
    String? pickedName;
    String? pickedExt;
    bool publishing = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final districtsForCity = targetCity == 'all'
                ? const <String>[]
                : (_cityDistricts[targetCity] ?? const <String>[]);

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
                if (bytes.length > _renmaMaxAdFileBytes) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(_tr(
                      'قەبارەی فایل لە 25 MB زیاترە.',
                      'حجم الملف يتجاوز 25 MB.',
                      'File size exceeds 25 MB.',
                    )),
                    backgroundColor: Colors.redAccent,
                  ));
                  return;
                }
                final dot = file.name.lastIndexOf('.');
                final ext = dot >= 0
                    ? file.name.substring(dot + 1).toLowerCase()
                    : '';
                final mime = _renmaAdMimeForExtension(ext);
                final expected = mediaKind == 'image' ? 'image/' : 'video/';
                if (mime == null || !mime.startsWith(expected)) {
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(_tr(
                      'جۆری فایلەکە لەگەڵ وێنە/ڤیدیۆ ناگونجێت.',
                      'نوع الملف لا يطابق الاختيار.',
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
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent),
                  );
                }
              }
            }

            Future<void> submitAd() async {
              if (publishing) return;
              final title = titleCtrl.text.trim();
              final desc = descCtrl.text.trim();
              final phone = phoneCtrl.text.trim();
              final address = addressCtrl.text.trim();

              if (title.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(_tr(
                    'تکایە ناونیشانی ڕیکلام بنووسە.',
                    'يرجى إدخال عنوان الإعلان.',
                    'Please enter an ad title.',
                  )),
                ));
                return;
              }
              if (pickedBytes == null || pickedExt == null) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(_tr(
                    'تکایە وێنە یان ڤیدیۆیەک هەڵبژێرە.',
                    'يرجى اختيار صورة أو فيديو.',
                    'Please choose an image or video.',
                  )),
                ));
                return;
              }
              if (ctaType == 'call' && phone.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(_tr(
                    'بۆ دوگمەی پەیوەندیکردن تکایە ژمارەی تەلەفۆن بنووسە.',
                    'يرجى إدخال رقم الهاتف لزر الاتصال.',
                    'Please enter a phone number for the Call button.',
                  )),
                ));
                return;
              }
              final mime = _renmaAdMimeForExtension(pickedExt!);
              if (mime == null) return;

              setDialogState(() => publishing = true);
              final rand = math.Random().nextInt(999999).toString().padLeft(6, '0');
              final storagePath =
                  'doctor-ads/${user.id}/${DateTime.now().millisecondsSinceEpoch}_$rand.$pickedExt';
              final nowUtc = DateTime.now().toUtc();
              final expiresIso = durationDays > 0
                  ? nowUtc.add(Duration(days: durationDays)).toIso8601String()
                  : null;

              bool uploaded = false;
              try {
                await client.storage.from(_renmaAdsBucket).uploadBinary(
                      storagePath,
                      pickedBytes!,
                      fileOptions: FileOptions(contentType: mime, upsert: false),
                    );
                uploaded = true;
                final publicUrl = client.storage
                    .from(_renmaAdsBucket)
                    .getPublicUrl(storagePath);

                await client.from(_renmaAdsTable).insert({
                  'title': title,
                  'description': desc,
                  'category': _adCategoryToKey(chosenCategory),
                  'media_kind': mediaKind,
                  'storage_path': storagePath,
                  'media_url': publicUrl,
                  'is_active': true,
                  'hidden_by_owner': false,
                  'author_role': 'doctor',
                  'author_name': _currentDoctor.fullName,
                  'doctor_id': _currentDoctor.id,
                  'submitted_by_profile_id': user.id,
                  'is_verified': true,
                  'target_city': targetCity,
                  'target_district': targetCity == 'all' ? '' : targetDistrict,
                  'cta_type': ctaType,
                  'contact_phone': phone,
                  'clinic_address': address,
                  'clinic_latitude': _renmaClinicLatitude,
                  'clinic_longitude': _renmaClinicLongitude,
                  'starts_at': nowUtc.toIso8601String(),
                  'expires_at': expiresIso,
                });

                if (mounted) {
                  setState(() => _selectedAdCategory = chosenCategory);
                }
                await _loadRenmaAdvertisements();
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(_tr(
                    'ڕیکلامەکەت بە سەرکەوتوویی بڵاوکرایەوە ✓',
                    'تم نشر إعلانك بنجاح ✓',
                    'Your advertisement is now live ✓',
                  )),
                  backgroundColor: const Color(0xFF14775C),
                ));
              } catch (e) {
                if (uploaded) {
                  try {
                    await client.storage.from(_renmaAdsBucket).remove([storagePath]);
                  } catch (_) {}
                }
                if (dialogCtx.mounted) {
                  setDialogState(() => publishing = false);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(
                      '${_tr('بڵاوکردنەوەی ڕیکلام سەرکەوتوو نەبوو', 'فشل نشر الإعلان', 'Failed to publish ad')}: $e',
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
                        color: doctorMedicalBlue, size: 25),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _tr('بڵاوکردنەوەی ڕیکلامی نۆرینگە',
                            'نشر إعلان العيادة', 'Publish clinic ad'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                          color: doctorDarkBlue,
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
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F7FC),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            _tr(
                              'ڕیکلامەکەت ڕاستەوخۆ بڵاو دەبێتەوە و لەژێر چاودێریی ئەدمین دەبێت. هەر کاتێک بتەوێت دەتوانیت لە بەشی «ڕیکلامەکانم» بیسڕیتەوە.',
                              'سيُنشر إعلانك فوراً تحت إشراف المالك، ويمكنك حذفه في أي وقت من قسم «إعلاناتي».',
                              'Your ad goes live immediately under owner supervision, and you can delete it anytime from My Ads.',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              color: doctorDarkBlue,
                              height: 1.45,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<_RenmaAdCategory>(
                          value: chosenCategory,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: _tr('پۆلی ڕیکلام', 'فئة الإعلان', 'Ad category'),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                          items: _RenmaAdCategory.values
                              .map((c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(_adCategoryDisplayTitle(c)),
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
                              label: Text(_tr('وێنە', 'صورة', 'Image')),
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
                              label: Text(_tr('ڤیدیۆ', 'فيديو', 'Video')),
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
                            labelText: _tr('ناونیشانی ڕیکلام', 'عنوان الإعلان', 'Ad title'),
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
                            labelText: _tr(
                              'دەقی کورت (ئۆفەر، خزمەتگوزاری، کاتی دانیشتن...)',
                              'وصف قصير (الخدمات، العرض، ساعات العمل...)',
                              'Short caption (services, hours, offer...)',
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
                                  labelText: _tr('پارێزگا', 'المحافظة', 'Governorate'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'all',
                                    child: Text(_tr('هەموو شارەکان',
                                        'جميع المحافظات', 'All cities')),
                                  ),
                                  ..._cityDistricts.keys.map((city) =>
                                      DropdownMenuItem(
                                        value: city,
                                        child: Text(_displayPlace(city)),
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
                                  key: ValueKey('doc_ad_dist_$targetCity'),
                                  value: districtsForCity.contains(targetDistrict)
                                      ? targetDistrict
                                      : '',
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: _tr('قەزا / ناوچە',
                                        'القضاء / المنطقة', 'District'),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: [
                                    DropdownMenuItem(
                                      value: '',
                                      child: Text(_tr('هەموو قەزاکان',
                                          'كل الأقضية', 'All districts')),
                                    ),
                                    ...districtsForCity.map((d) =>
                                        DropdownMenuItem(
                                          value: d,
                                          child: Text(_displayPlace(d)),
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
                                  labelText: _tr('ماوەی ڕیکلام',
                                      'مدة العرض', 'Display duration'),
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
                                      child: Text(_tr('بێ سنووری کات',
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
                                  labelText: _tr('دوگمەی کردار',
                                      'زر الإجراء', 'Action button'),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'call',
                                    child: Text(_tr('پەیوەندیکردن',
                                        'اتصال هاتفي', 'Call now')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'book',
                                    child: Text(_tr('نۆرەگرتن',
                                        'حجز موعد', 'Book appointment')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'profile_gps',
                                    child: Text(_tr('ناونیشان و GPS',
                                        'العنوان و GPS', 'Address & GPS')),
                                  ),
                                  DropdownMenuItem(
                                    value: 'none',
                                    child: Text(_tr('بێ دوگمە',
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
                              labelText: _tr('ژمارەی پەیوەندی نۆرینگە',
                                  'رقم هاتف العيادة', 'Clinic phone'),
                              prefixIcon: const Icon(Icons.phone_outlined, size: 18),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: addressCtrl,
                            enabled: !publishing,
                            decoration: InputDecoration(
                              labelText: _tr('ناونیشانی نۆرینگە',
                                  'عنوان العيادة', 'Clinic address'),
                              prefixIcon: const Icon(Icons.place_outlined, size: 18),
                              border: const OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ],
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
                                    ? _tr('هەڵبژاردنی وێنە (تا 25 MB)',
                                        'اختيار صورة (حتى 25 MB)',
                                        'Choose image (max 25 MB)')
                                    : _tr('هەڵبژاردنی ڤیدیۆ (تا 25 MB)',
                                        'اختيار فيديو (حتى 25 MB)',
                                        'Choose video (max 25 MB)')),
                              ),
                              if (pickedName != null && pickedBytes != null) ...[
                                const SizedBox(height: 8),
                                Text(
                                  '$pickedName (${_renmaFormatAdBytes(pickedBytes!.length)})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: doctorDarkBlue,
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
                    child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                  ),
                  FilledButton.icon(
                    onPressed: publishing ? null : submitAd,
                    style: FilledButton.styleFrom(
                      backgroundColor: doctorMedicalBlue,
                    ),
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
                        ? _tr('بڵاوکردنەوە...', 'جارٍ النشر...', 'Publishing...')
                        : _tr('بڵاوکردنەوەی ڕیکلام',
                            'نشر الإعلان', 'Publish ad')),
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
    }
  }

  Future<void> _showDoctorMyAdsDialog() async {
    await _loadRenmaAdvertisements();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final myAds = _renmaMyDoctorAds;
          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(Icons.campaign_rounded,
                      color: doctorMedicalBlue, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('ڕیکلامەکانم (${myAds.length})',
                          'إعلاناتي (${myAds.length})',
                          'My ads (${myAds.length})'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: doctorDarkBlue,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(dialogCtx).pop();
                      _showDoctorPublishAdDialog();
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(_tr('نوێ', 'جديد', 'New')),
                  ),
                ],
              ),
              content: SizedBox(
                width: 500,
                child: myAds.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          _tr(
                            'هێشتا هیچ ڕیکلامێکت بڵاو نەکردووەتەوە. دەتوانیت لە دوگمەی «بڵاوکردنەوەی ڕیکلام» یەکەم ڕیکلامی نۆرینگەکەت دابنێیت.',
                            'لم تنشر أي إعلان بعد. يمكنك نشر أول إعلان لعيادتك من زر «نشر إعلان».',
                            'You have not published any ads yet. Use Publish ad to post your first clinic ad.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.black54),
                        ),
                      )
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: myAds.map((ad) {
                            final busy = _busyMyAdIds.contains(ad.id);
                            final Color badgeBg;
                            final Color badgeFg;
                            final String badgeText;
                            if (ad.hiddenByOwner || !ad.isActive) {
                              badgeBg = const Color(0xFFFDECEC);
                              badgeFg = const Color(0xFFB42318);
                              badgeText = _tr('بزرکراوە لە لایەن ئەدمینەوە',
                                  'مخفي بواسطة المالك', 'Hidden by owner');
                            } else if (ad.isExpired) {
                              badgeBg = const Color(0xFFFFF4E5);
                              badgeFg = const Color(0xFFB25E09);
                              badgeText = _tr('ماوەی بەسەرچووە',
                                  'منتهي الصلاحية', 'Expired');
                            } else {
                              badgeBg = const Color(0xFFE6F6F0);
                              badgeFg = const Color(0xFF14775C);
                              badgeText = _tr('چالاک (پیشان دەدرێت)',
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              ad.title.isEmpty
                                                  ? _adCategoryDisplayTitle(
                                                      ad.category)
                                                  : ad.title,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                color: doctorDarkBlue,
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
                                                    color:
                                                        const Color(0xFFEDF7F3),
                                                    borderRadius:
                                                        BorderRadius.circular(7),
                                                  ),
                                                  child: Text(
                                                    '${ad.viewsCount} ${_tr('بینین', 'مشاهدة', 'views')}',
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
                                                    color:
                                                        const Color(0xFFEEF3FF),
                                                    borderRadius:
                                                        BorderRadius.circular(7),
                                                  ),
                                                  child: Text(
                                                    '${ad.clicksCount} ${_tr('کلیک', 'نقرة', 'clicks')}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                      color: Color(0xFF1D4ED8),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: _tr('سڕینەوەی ڕیکلامەکەم',
                                            'حذف إعلاني', 'Delete my ad'),
                                        onPressed: busy
                                            ? null
                                            : () => _deleteOwnDoctorAd(
                                                  ad,
                                                  onAfterDelete: () {
                                                    if (dialogCtx.mounted) {
                                                      setDialogState(() {});
                                                    }
                                                  },
                                                ),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (ad.description.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      ad.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ],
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
                  child: Text(_tr('داخستن', 'إغلاق', 'Close')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _dayNameFromDate(DateTime date) {
    switch (date.weekday) {
      case DateTime.monday:
        return 'دووشەممە';
      case DateTime.tuesday:
        return 'سێشەممە';
      case DateTime.wednesday:
        return 'چوارشەممە';
      case DateTime.thursday:
        return 'پێنجشەممە';
      case DateTime.friday:
        return 'هەینی';
      case DateTime.saturday:
        return 'شەممە';
      case DateTime.sunday:
        return 'یەکشەممە';
      default:
        return '';
    }
  }

  String _bookingDayName(Map<String, dynamic> booking) {
    final rawDate =
        (booking['appointment_date'] ?? '').toString().trim();

    if (rawDate.isNotEmpty) {
      try {
        return _dayNameFromDate(DateTime.parse(rawDate));
      } catch (_) {}
    }

    return (booking['appointmentDay'] ?? '').toString().trim();
  }

  // RENMA ADDITION: Appointment history is retained; there is no timed deletion.

  Future<void> _loadBookedPatientsForThisDoctor() async {
    if (_loadingAppointments || !mounted) return;
    _loadingAppointments = true;
    try {
      final response = await Supabase.instance.client
          .from('appointments')
          .select()
          .eq('doctor_id', _currentDoctor.id);

      final matching =
          List<Map<String, dynamic>>.from(response);

      matching.sort((a, b) {
        final dateA =
            (a['appointment_date'] ?? '').toString();
        final dateB =
            (b['appointment_date'] ?? '').toString();

        final byDate = dateA.compareTo(dateB);
        if (byDate != 0) return byDate;

        final timeA = DateTime.parse(
          (a['created_at'] ??
                  DateTime.now().toIso8601String())
              .toString(),
        ).millisecondsSinceEpoch;

        final timeB = DateTime.parse(
          (b['created_at'] ??
                  DateTime.now().toIso8601String())
              .toString(),
        ).millisecondsSinceEpoch;

        return timeA.compareTo(timeB);
      });

      if (!mounted) return;

      final previous = {for (final b in _bookedPatientsList) b['id'].toString():
          '${b['status']}:${b['appointment_response_version'] ?? 0}'};
      final changed = matching.where((b) =>
          previous[b['id'].toString()] != '${b['status']}:${b['appointment_response_version'] ?? 0}' &&
          (b['status'] == 'pending' || b['status'] == 'confirmed' || b['status'] == 'rejected')).toList();
      final notify = _loadedAppointmentBaseline && changed.isNotEmpty;
      setState(() {
        _bookedPatientsList = matching;
        _loadedAppointmentBaseline = true;
      });
      if (notify) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_tr('داواکاری یان وەڵامێکی نوێی نۆرە هەیە.',
            'يوجد طلب أو رد جديد لموعد.', 'There is a new appointment request or response.')),
          action: SnackBarAction(label: _tr('بینین', 'عرض', 'View'), onPressed: _openAppointmentRequests),
        ));
      }
    } catch (e) {
      debugPrint('Error loading appointments: $e');
    } finally {
      _loadingAppointments = false;
    }
  }

  Future<void> _togglePatientCompletion(String bookingId, String currentStatus) async {
    try {
      final newStatus = currentStatus == 'completed' ? 'confirmed' : 'completed';
      await Supabase.instance.client
          .from('appointments')
          .update({'status': newStatus})
          .eq('doctor_id', _currentDoctor.id)
          .eq('id', bookingId);
      
      _loadBookedPatientsForThisDoctor();
    } catch (e) {
      debugPrint('Error updating status: $e');
    }
  }

  // پەنجەرەی نووسینی تێبینی و دەرمان کە ناوی دکتۆر بە خۆکارانە لە سەرەتایەوە زیاد دەکات
  void _showDoctorNotesDialog(Map<String, dynamic> booking) {
    final bookingId = (booking['id'] ?? '').toString();
    final notesController = TextEditingController(text: booking['doctor_notes'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(Icons.note_alt_rounded, color: doctorMedicalBlue, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_tr('تێبینی و دەرمان بۆ', 'ملاحظات وأدوية للمريض', 'Notes and medications for')} (${booking['patient_name'] ?? booking['patientName']})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: doctorDarkBlue,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr(
                    'تێبینی، ڕێنمایی پزیشکی و ناوی دەرمانەکان لێرە بنووسە:',
                    'اكتب الملاحظات والإرشادات الطبية وأسماء الأدوية هنا:',
                    'Write medical notes, instructions and medication names here:',
                  ),
                  style: const TextStyle(fontSize: 13, color: Colors.black54),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  maxLines: 5,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: doctorDarkBlue),
                  decoration: InputDecoration(
                    hintText: _tr(
                      'بۆ نموونە: ١. حەبی پاراسیتۆل... ٢. پشوو...',
                      'مثال: ١. باراسيتامول... ٢. الراحة...',
                      'Example: 1. Paracetamol... 2. Rest...',
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    filled: true,
                    fillColor: const Color(0xFFF0F4F8),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                final rawNotes = notesController.text.trim();
                // زیادکردنی ناوی دکتۆر بە شێوەیەکی ئۆتۆماتیکی لە سەرەتای تێبینییەکەدا
                final notesText = rawNotes.isNotEmpty 
                    ? '${_currentDoctor.fullName}: $rawNotes' 
                    : '';

                try {
                  await Supabase.instance.client
                      .from('appointments')
                      .update({'doctor_notes': notesText})
                      .eq('id', bookingId);

                  if (mounted) {
                    setState(() {
                      booking['doctor_notes'] = notesText;
                    });
                  }

                  if (!ctx.mounted) return;
                  Navigator.pop(ctx);

                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تێبینی و ڕێنماییەکان بە سەرکەوتوویی خەزنکران ✓'), backgroundColor: Colors.green),
                  );
                } catch (e) {
                  debugPrint('Error saving doctor notes: $e');
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('کێشە لە خەزنکردن: $e'), backgroundColor: Colors.red),
                  );
                }
              },
              style: ElevatedButton.styleFrom(backgroundColor: doctorMedicalBlue, foregroundColor: Colors.white),
              child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );
  }

  // RENMA PROFILE PHASE 1: Open the doctor's read-only profile page.
  // Existing doctor settings, booking actions, and database writes are unchanged.
  Future<void> _openRenmaDoctorProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RenmaDoctorProfileScreen(
          fullName: _currentDoctor.fullName,
          primarySpecialty: _displaySpecialty(_currentDoctor.specialty),
          secondarySpecialty: _currentDoctor.specialty2.isEmpty
              ? ''
              : _displaySpecialty(_currentDoctor.specialty2),
          city: _displayPlace(_currentDoctor.city),
          district: _displayPlace(_currentDoctor.district),
          clinicAddress: _currentDoctor.locationAddress,
          phone: _currentDoctor.phone,
          doctorCode: _currentDoctor.providerCode.isNotEmpty
              ? _currentDoctor.providerCode
              : _currentDoctor.id,
        ),
      ),
    );
    if (mounted) await _loadRenmaHeaderPhoto();
  }

  void _showEditProfileDialog() {
    final nameCtrl = TextEditingController(text: _currentDoctor.fullName);
    
    String? selectedSpec1 = _specialties.contains(_currentDoctor.specialty) ? _currentDoctor.specialty : _specialties.first;
    String? selectedSpec2 = _currentDoctor.specialty2.isNotEmpty ? (_specialties.contains(_currentDoctor.specialty2) ? _currentDoctor.specialty2 : null) : null;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Row(
              children: [
                const Icon(Icons.person_pin_rounded, color: doctorMedicalBlue, size: 24),
                const SizedBox(width: 8),
                Text(
                  _tr(
                    'دەستکاری زانیارییەکانی پزیشک',
                    'تعديل معلومات الطبيب',
                    'Edit doctor information',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: InputDecoration(labelText: _tr('ناوی سیانی پزیشک', 'اسم الطبيب الكامل', 'Doctor full name'), border: const OutlineInputBorder()),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedSpec1,
                      decoration: InputDecoration(labelText: _tr('پسپۆڕی یەکەم (سەرەکی)', 'الاختصاص الأول (الرئيسي)', 'Primary specialty'), border: const OutlineInputBorder()),
                      items: _specialties
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(_displaySpecialty(s)),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedSpec1 = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedSpec2,
                      decoration: InputDecoration(labelText: _tr('پسپۆڕی دووەم (ئارەزوومەندانە)', 'الاختصاص الثاني (اختياري)', 'Second specialty (optional)'), border: const OutlineInputBorder()),
                      items: [
                        DropdownMenuItem<String>(
                          value: null,
                          child: Text(
                            _tr(
                              'بێ پسپۆڕی دووەم',
                              'بدون اختصاص ثانٍ',
                              'No second specialty',
                            ),
                          ),
                        ),
                        ..._specialties.map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(_displaySpecialty(s)),
                          ),
                        ),
                      ],
                      onChanged: (val) {
                        setDialogState(() => selectedSpec2 = val);
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
              ElevatedButton(
                onPressed: () async {
                  try {
                    final user = Supabase.instance.client.auth.currentUser;

                    if (user == null) {
                      throw Exception('User is not logged in.');
                    }

                    final response = await Supabase.instance.client
                        .from('doctors')
                        .update({
                          'name': nameCtrl.text.trim(),
                          'specialty': selectedSpec1 ?? 'پزیشکی گشتی',
                          'specialty2': selectedSpec2 ?? '',
                        })
                        .eq('profile_id', user.id)
                        .select();

                    debugPrint('Doctor profile update result: $response');

                    if (response.isEmpty) {
                      throw Exception(
                        'No doctor row was updated for profile_id ${user.id}',
                      );
                    }

                    await _loadDoctorDataFromSupabase();

                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'زانیارییەکان بە سەرکەوتوویی نوێکرانەوە ✓',
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    debugPrint('Error updating profile: $e');

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'کێشەیەک هەیە لە نوێکردنەوە:\n$e',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: doctorDarkBlue, foregroundColor: Colors.white),
                child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // RENMA location relocation: same Geolocator GPS flow from doctor
  // registration. Saving remains a separate action in the Schedule dialog.
  Future<Position?> _renmaGetClinicLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('GPS / Location چالاک نییە. تکایە چالاکی بکە.'),
            backgroundColor: Colors.orange));
        return null;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('مۆڵەتی Location نەدرا. تکایە ڕێگە بدە.'),
            backgroundColor: Colors.redAccent));
        return null;
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('مۆڵەتی Location بە هەمیشەیی داخراوە. لە Settings ڕێگەی پێ بدە.'),
          backgroundColor: Colors.redAccent,
          action: SnackBarAction(label: 'Settings', textColor: Colors.white,
            onPressed: () => Geolocator.openAppSettings()),
        ));
        return null;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('شوێنی نۆرینگە بە سەرکەوتوویی دیاریکرا ✓'),
          backgroundColor: Colors.green));
      return position;
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('نەتوانرا شوێنی نۆرینگە دیاری بکرێت:\n$e'),
        backgroundColor: Colors.redAccent));
      return null;
    }
  }

  // RENMA ADD-ON: 12/24-hour controls inside the EXISTING doctor schedule dialog.
  // The selected format changes only sitting_hours when the doctor saves.
  Widget _renmaWorkingTimeSelector({
    required String heading,
    required int hour,
    required int minute,
    required bool isPm,
    required bool use24HourClock,
    required ValueChanged<int> onHourChanged,
    required ValueChanged<int> onMinuteChanged,
    required ValueChanged<bool> onPeriodChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(heading, style: const TextStyle(
          color: doctorDarkBlue, fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(
            width: 100,
            child: DropdownButtonFormField<int>(
              key: ValueKey('renma_hour_${heading}_${use24HourClock}_${isPm}'),
              value: (!use24HourClock && !isPm && hour == 12) ? null : hour,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _tr('کاتژمێر', 'الساعة', 'Hour'),
                border: const OutlineInputBorder(), isDense: true,
              ),
              items: [for (var h = use24HourClock ? 0 : 1;
                  h <= (use24HourClock ? 23 : 12); h++)
                if (use24HourClock || isPm || h != 12)
                  DropdownMenuItem(value: h,
                    child: Text(use24HourClock
                        ? h.toString().padLeft(2, '0')
                        : '$h'))],
              onChanged: (v) { if (v != null) onHourChanged(v); },
            ),
          ),
          SizedBox(
            width: 105,
            child: DropdownButtonFormField<int>(
              value: minute,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _tr('خولەک', 'الدقيقة', 'Minute'),
                border: const OutlineInputBorder(), isDense: true,
              ),
              items: [for (var m = 0; m < 60; m += 10)
                DropdownMenuItem(value: m,
                  child: Text(m.toString().padLeft(2, '0')))],
              onChanged: (v) { if (v != null) onMinuteChanged(v); },
            ),
          ),
          if (!use24HourClock) SizedBox(
            width: 200,
            child: DropdownButtonFormField<bool>(
              value: isPm,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _tr('کاتی ڕۆژ', 'الفترة', 'Period'),
                border: const OutlineInputBorder(), isDense: true,
              ),
              items: [
                DropdownMenuItem(value: false,
                  child: Text(_tr('بەیانی', 'صباحاً', 'AM'))),
                DropdownMenuItem(value: true,
                  child: Text(_tr('دوای نیوەڕۆ / ئێوارە', 'بعد الظهر / مساء', 'PM'),
                    overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) { if (v != null) onPeriodChanged(v); },
            ),
          ),
        ]),
      ],
    );
  }

  void _showDoctorScheduleManagementDialog() {
    List<String> workingDays = _doctorSchedule.containsKey('workingDays')
        ? List<String>.from(_doctorSchedule['workingDays'])
        : _weekDays.where((d) => !(_doctorSchedule['offDays'] ?? ['پێنجشەممە', 'هەینی']).contains(d)).toList();

    final savedTimeSlots = _appointmentTimeSlots(_currentDoctor.sittingHours);
    final contiguousSavedRange = savedTimeSlots.isNotEmpty &&
        List.generate(savedTimeSlots.length - 1, (i) => i).every((i) =>
          savedTimeSlots[i + 1].minutes - savedTimeSlots[i].minutes == 10);
    final initialStart = contiguousSavedRange
        ? savedTimeSlots.first.minutes : 9 * 60;
    final initialEnd = contiguousSavedRange
        ? savedTimeSlots.last.minutes + 10 : 17 * 60;
    final hasTwelveHourSuffix = RegExp(
      r'a\.?\s*m\.?|p\.?\s*m\.?|بەیانی|پێش نیوەڕۆ|دوای نیوەڕۆ|ئێوارە|شەو|صباح|مساء',
      caseSensitive: false,
    ).hasMatch(_currentDoctor.sittingHours);
    bool use24HourClock = !hasTwelveHourSuffix;
    int startHour = (initialStart ~/ 60) % 24;
    int endHour = (initialEnd ~/ 60) % 24;
    int startMinute = ((initialStart % 60) ~/ 10) * 10;
    int endMinute = ((initialEnd % 60) ~/ 10) * 10;
    bool startIsPm = startHour >= 12;
    bool endIsPm = endHour >= 12;
    if (!use24HourClock) {
      startHour = startHour % 12 == 0 ? 12 : startHour % 12;
      endHour = endHour % 12 == 0 ? 12 : endHour % 12;
    }
    bool workingTimeChanged = false;
    bool workingDaysEdited = false;

    void setClockFormat(bool to24HourClock, void Function(void Function()) refresh) {
      if (use24HourClock == to24HourClock) return;
      refresh(() {
        if (to24HourClock) {
          startHour = startHour % 12 + (startIsPm ? 12 : 0);
          endHour = endHour % 12 + (endIsPm ? 12 : 0);
        } else {
          startIsPm = startHour >= 12;
          endIsPm = endHour >= 12;
          startHour = startHour % 12 == 0 ? 12 : startHour % 12;
          endHour = endHour % 12 == 0 ? 12 : endHour % 12;
        }
        use24HourClock = to24HourClock;
        workingTimeChanged = true;
      });
    }

    String formatWorkingTime(int hour, int minute, bool isPm) {
      final mm = minute.toString().padLeft(2, '0');
      return use24HourClock
          ? '${hour.toString().padLeft(2, '0')}:$mm'
          : '$hour:$mm ${isPm ? 'PM' : 'AM'}';
    }
    String selectedWorkingHours() =>
        '${formatWorkingTime(startHour, startMinute, startIsPm)} - '
        '${formatWorkingTime(endHour, endMinute, endIsPm)}';
    String visibleWorkingTime(int hour, int minute, bool isPm) {
      final mm = minute.toString().padLeft(2, '0');
      return use24HourClock
          ? '${hour.toString().padLeft(2, '0')}:$mm'
          : '$hour:$mm '
            '${isPm ? _tr('دوای نیوەڕۆ / ئێوارە', 'بعد الظهر / مساءً', 'PM') : _tr('بەیانی', 'صباحاً', 'AM')}';
    }
    String selectedHoursForDisplay() =>
        '${visibleWorkingTime(startHour, startMinute, startIsPm)} - '
        '${visibleWorkingTime(endHour, endMinute, endIsPm)}';

    final TextEditingController offNoteCtrl = TextEditingController(text: _doctorSchedule['offNote'] ?? 'دکتۆر لەم ڕۆژەدا دانانیشێت.');
    final savedBranchCity = (_doctorSchedule['branchCity'] ?? '').toString().trim();
    String? selectedBranchCity = savedBranchCity.isEmpty ? null : savedBranchCity;
    final savedBranchDistrict = (_doctorSchedule['branchDistrict'] ?? '').toString().trim();
    String? selectedBranchDistrict = savedBranchDistrict.isEmpty ? null : savedBranchDistrict;
    final branchAddrCtrl = TextEditingController(
        text: (_doctorSchedule['branchAddress'] ?? '').toString());
    final branchOffNoteCtrl = TextEditingController(
        text: (_doctorSchedule['branchOffNote'] ?? '').toString());
    List<String> branchDays = List<String>.from(_doctorSchedule['branchDays'] ?? []);
    double? branchLatitude = _doctorSchedule['branchLatitude'] is num
        ? (_doctorSchedule['branchLatitude'] as num).toDouble() : null;
    double? branchLongitude = _doctorSchedule['branchLongitude'] is num
        ? (_doctorSchedule['branchLongitude'] as num).toDouble() : null;
    bool branchLocationEdited = false;
    bool branchGpsCapturedInDialog = false;
    bool isGettingBranchLocation = false;

    final savedBranchHours = (_doctorSchedule['branchHours'] ?? '').toString();
    final branchSavedSlots = _appointmentTimeSlots(savedBranchHours);
    final branchRangeIsContiguous = branchSavedSlots.isNotEmpty &&
        List.generate(branchSavedSlots.length - 1, (i) => i).every((i) =>
            branchSavedSlots[i + 1].minutes - branchSavedSlots[i].minutes == 10);
    final branchInitialStart = branchRangeIsContiguous
        ? branchSavedSlots.first.minutes : 9 * 60;
    final branchInitialEnd = branchRangeIsContiguous
        ? branchSavedSlots.last.minutes + 10 : 17 * 60;
    bool branchUse24HourClock = !RegExp(
        r'a\.?\s*m\.?|p\.?\s*m\.?|بەیانی|پێش نیوەڕۆ|دوای نیوەڕۆ|ئێوارە|شەو|صباح|مساء',
        caseSensitive: false).hasMatch(savedBranchHours);
    int branchStartHour = (branchInitialStart ~/ 60) % 24;
    int branchEndHour = (branchInitialEnd ~/ 60) % 24;
    int branchStartMinute = ((branchInitialStart % 60) ~/ 10) * 10;
    int branchEndMinute = ((branchInitialEnd % 60) ~/ 10) * 10;
    bool branchStartIsPm = branchStartHour >= 12;
    bool branchEndIsPm = branchEndHour >= 12;
    if (!branchUse24HourClock) {
      branchStartHour = branchStartHour % 12 == 0 ? 12 : branchStartHour % 12;
      branchEndHour = branchEndHour % 12 == 0 ? 12 : branchEndHour % 12;
    }
    bool branchTimeChanged = false;

    void setBranchClockFormat(bool to24HourClock,
        void Function(void Function()) refresh) {
      if (branchUse24HourClock == to24HourClock) return;
      refresh(() {
        if (to24HourClock) {
          branchStartHour = branchStartHour % 12 + (branchStartIsPm ? 12 : 0);
          branchEndHour = branchEndHour % 12 + (branchEndIsPm ? 12 : 0);
        } else {
          branchStartIsPm = branchStartHour >= 12;
          branchEndIsPm = branchEndHour >= 12;
          branchStartHour = branchStartHour % 12 == 0 ? 12 : branchStartHour % 12;
          branchEndHour = branchEndHour % 12 == 0 ? 12 : branchEndHour % 12;
        }
        branchUse24HourClock = to24HourClock;
        branchTimeChanged = true;
      });
    }

    String formatBranchTime(int hour, int minute, bool isPm) {
      final mm = minute.toString().padLeft(2, '0');
      return branchUse24HourClock
          ? '${hour.toString().padLeft(2, '0')}:$mm'
          : '$hour:$mm ${isPm ? 'PM' : 'AM'}';
    }
    String selectedBranchHours() =>
        '${formatBranchTime(branchStartHour, branchStartMinute, branchStartIsPm)} - '
        '${formatBranchTime(branchEndHour, branchEndMinute, branchEndIsPm)}';

    String selectedCity = _cityDistricts.containsKey(_currentDoctor.city)
        ? _currentDoctor.city : 'هەولێر';
    String selectedDistrict = _cityDistricts[selectedCity]!.contains(_currentDoctor.district)
        ? _currentDoctor.district : _cityDistricts[selectedCity]!.first;
    final clinicAddressCtrl = TextEditingController(
      text: _currentDoctor.locationAddress == 'نۆرینگەی تایبەت'
          ? '' : _currentDoctor.locationAddress);
    double? clinicLatitude = _renmaClinicLatitude;
    double? clinicLongitude = _renmaClinicLongitude;
    bool isGettingLocation = false;
    bool locationEdited = false;
    bool gpsCapturedInDialog = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: Row(
              children: [
                const Icon(Icons.edit_calendar_rounded, color: doctorMedicalBlue, size: 24),
                const SizedBox(width: 8),
                Text(
                  _tr(
                    'ڕێکخستنی دەوام، پشوو و شوێنی دووەم',
                    'تنظيم الدوام والعطلة والموقع الثاني',
                    'Schedule, days off and second location',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr(
                        '١. ڕۆژانی دانیشتنی دکتۆر لە شوێنی سەرەکی دیاری بکە:',
                        '١. حدد أيام دوام الطبيب في الموقع الرئيسي:',
                        '1. Select the doctor working days at the primary location:',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: doctorDarkBlue,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8, runSpacing: 8,
                      children: _weekDays.map((day) {
                        final isWorking = workingDays.contains(day);
                        return FilterChip(
                          label: Text(_displayDay(day)),
                          selected: isWorking,
                          selectedColor: doctorDarkBlue,
                          checkmarkColor: Colors.white,
                          backgroundColor: const Color(0xFFE9ECEF),
                          labelStyle: TextStyle(color: isWorking ? Colors.white : Colors.black87, fontWeight: isWorking ? FontWeight.bold : FontWeight.normal),
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) workingDays.add(day); else workingDays.remove(day);
                              workingDaysEdited = true;
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: offNoteCtrl,
                      decoration: InputDecoration(
                        labelText: _tr(
                          'تێبینی بۆ پشوو',
                          'ملاحظة عن العطلة',
                          'Day-off note',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _tr('کاتژمێرەکانی دەوامی پزیشک',
                        'ساعات دوام الطبيب', 'Doctor working hours'),
                      style: const TextStyle(fontWeight: FontWeight.bold,
                        fontSize: 13, color: doctorDarkBlue),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_tr('کاتی تۆمارکراوی ئێستا', 'الساعات الحالية', 'Current hours')}: '
                      '${_currentDoctor.sittingHours.trim().isEmpty ? _tr('دیارینەکراو', 'غير محدد', 'Not specified') : _currentDoctor.sittingHours}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    if (!contiguousSavedRange)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(_tr(
                          'کاتە کۆنەکان بە تەواوی نەخوێندراونەتەوە. '
                          'تەنها ئەگەر کاتی نوێ دیاری بکەیت، کاتی دەوام دەگۆڕێت.',
                          'لا يمكن قراءة الفترة القديمة كاملة. لن تتغير الساعات إلا عند اختيار وقت جديد.',
                          'The existing time range is not fully supported. It will only change if you edit a time.'),
                          style: const TextStyle(color: Colors.deepOrange, fontSize: 12)),
                      ),
                    const SizedBox(height: 10),
                    Text(
                      _tr('شێوازی نیشاندانی کات', 'نظام عرض الوقت', 'Time format'),
                      style: const TextStyle(fontWeight: FontWeight.w600,
                        color: doctorDarkBlue),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ChoiceChip(
                        label: Text(_tr('١٢ کاتژمێری (بەیانی/ئێوارە)',
                          '١٢ ساعة (صباحاً/مساءً)', '12-hour (AM/PM)')),
                        selected: !use24HourClock,
                        onSelected: (v) { if (v) setClockFormat(false, setDialogState); },
                      ),
                      ChoiceChip(
                        label: Text(_tr('٢٤ کاتژمێری (00–23)',
                          '٢٤ ساعة (00–23)', '24-hour (00–23)')),
                        selected: use24HourClock,
                        onSelected: (v) { if (v) setClockFormat(true, setDialogState); },
                      ),
                    ]),
                    const SizedBox(height: 10),
                    _renmaWorkingTimeSelector(
                      heading: _tr('دەستپێکی دەوام', 'بداية الدوام', 'Start time'),
                      hour: startHour, minute: startMinute, isPm: startIsPm,
                      use24HourClock: use24HourClock,
                      onHourChanged: (v) => setDialogState(() {
                        startHour = v; workingTimeChanged = true;
                      }),
                      onMinuteChanged: (v) => setDialogState(() {
                        startMinute = v; workingTimeChanged = true;
                      }),
                      onPeriodChanged: (v) => setDialogState(() {
                        startIsPm = v; workingTimeChanged = true;
                      }),
                    ),
                    const SizedBox(height: 12),
                    _renmaWorkingTimeSelector(
                      heading: _tr('کۆتایی دەوام', 'نهاية الدوام', 'End time'),
                      hour: endHour, minute: endMinute, isPm: endIsPm,
                      use24HourClock: use24HourClock,
                      onHourChanged: (v) => setDialogState(() {
                        endHour = v; workingTimeChanged = true;
                      }),
                      onMinuteChanged: (v) => setDialogState(() {
                        endMinute = v; workingTimeChanged = true;
                      }),
                      onPeriodChanged: (v) => setDialogState(() {
                        endIsPm = v; workingTimeChanged = true;
                      }),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _tr('نموونە: ٨:٠٠ بەیانی تا ٢:٣٠ دوای نیوەڕۆ = 08:00–14:30',
                        'مثال: ٨ صباحاً حتى ٢:٣٠ مساءً = 08:00–14:30',
                        'Example: 8:00 AM–2:30 PM = 08:00–14:30'),
                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${_tr('کاتی دەوامی دیاریکراو', 'الساعات المحددة', 'Selected hours')}: '
                      '${workingTimeChanged ? selectedHoursForDisplay() : (_currentDoctor.sittingHours.trim().isEmpty ? _tr('دیارینەکراو', 'غير محدد', 'Not specified') : _currentDoctor.sittingHours)}',
                      style: const TextStyle(fontSize: 12,
                        fontWeight: FontWeight.w700, color: doctorMedicalBlue),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      _tr('کاتەکانی سەردانی نەخۆش هەر ١٠ خولەک دەبن. '
                        'گۆڕینی دەوام نۆرە تۆمارکراوە کۆنەکان ناگۆڕێت.',
                        'تظهر مواعيد المرضى كل ١٠ دقائق. تغيير ساعات الدوام لا يغير الحجوزات السابقة.',
                        'Patients choose ten-minute slots. Existing bookings are not moved.'),
                      style: const TextStyle(fontSize: 11, color: Colors.black54),
                    ),
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    Text(
                      _tr('٢. شوێنی سەرەکی نۆرینگە',
                        '٢. موقع العيادة الرئيسي',
                        '2. Primary clinic location'),
                      style: const TextStyle(fontWeight: FontWeight.bold,
                        fontSize: 13, color: doctorDarkBlue),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: selectedCity,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tr('پارێزگا', 'المحافظة', 'Governorate'),
                        prefixIcon: const Icon(Icons.location_city_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                      items: _cityDistricts.keys.map((city) => DropdownMenuItem(
                        value: city, child: Text(_displayPlace(city)))).toList(),
                      onChanged: (city) { if (city != null) setDialogState(() {
                        selectedCity = city;
                        selectedDistrict = _cityDistricts[city]!.first;
                        locationEdited = true;
                      }); },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('renma_schedule_district_$selectedCity'),
                      value: selectedDistrict,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tr('قەزا / ناوچە', 'القضاء / المنطقة', 'District / Area'),
                        prefixIcon: const Icon(Icons.map_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                      items: _cityDistricts[selectedCity]!.map((district) => DropdownMenuItem(
                        value: district, child: Text(_displayPlace(district)))).toList(),
                      onChanged: (district) { if (district != null) setDialogState(() {
                        selectedDistrict = district;
                        locationEdited = true;
                      }); },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: clinicAddressCtrl,
                      onChanged: (_) => setDialogState(() => locationEdited = true),
                      decoration: InputDecoration(
                        labelText: _tr('ناونیشانی نۆرینگە', 'عنوان العيادة', 'Clinic address'),
                        hintText: 'نموونە: سۆران - نزیک نەخۆشخانەی گشتی',
                        prefixIcon: const Icon(Icons.place_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: clinicLatitude != null
                          ? const Color(0xFFF0FDF4) : const Color(0xFFF0F7FA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: clinicLatitude != null
                          ? Colors.green.shade300
                          : doctorMedicalBlue.withValues(alpha: 0.25)),
                      ),
                      child: Column(children: [
                        Row(children: [
                          Icon(clinicLatitude != null ? Icons.location_on
                            : Icons.location_on_outlined,
                            color: clinicLatitude != null ? Colors.green : doctorMedicalBlue),
                          const SizedBox(width: 10),
                          Expanded(child: Text(
                            clinicLatitude != null
                              ? 'شوێنی نۆرینگە دیاریکراوە ✓'
                              : 'کاتێک لە نۆرینگەکەتیت، دوگمەی خوارەوە دابگرە تا شوێنی ڕاستەقینەی نۆرینگە تۆمار بکرێت.',
                            style: TextStyle(fontSize: 12, height: 1.5,
                              fontWeight: clinicLatitude != null ? FontWeight.bold : FontWeight.normal,
                              color: clinicLatitude != null ? Colors.green.shade800 : Colors.black87),
                          )),
                        ]),
                        if (clinicLatitude != null && clinicLongitude != null) ...[
                          const SizedBox(height: 8),
                          Directionality(textDirection: TextDirection.ltr,
                            child: Text('GPS: '
                              '${clinicLatitude!.toStringAsFixed(6)}, '
                              '${clinicLongitude!.toStringAsFixed(6)}',
                              style: const TextStyle(fontSize: 10, color: Colors.black54))),
                        ],
                        const SizedBox(height: 10),
                        SizedBox(width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: isGettingLocation ? null : () async {
                              setDialogState(() => isGettingLocation = true);
                              try {
                                final position = await _renmaGetClinicLocation();
                                if (!ctx.mounted) return;
                                if (position != null) setDialogState(() {
                                  clinicLatitude = position.latitude;
                                  clinicLongitude = position.longitude;
                                  gpsCapturedInDialog = true;
                                  locationEdited = true;
                                });
                              } finally {
                                if (ctx.mounted) setDialogState(() => isGettingLocation = false);
                              }
                            },
                            icon: isGettingLocation
                              ? const SizedBox(width: 18, height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.my_location_rounded),
                            label: Text(isGettingLocation
                              ? 'شوێن دیاری دەکرێت...'
                              : clinicLatitude == null
                                ? 'دیاریکردنی شوێنی نۆرینگە'
                                : 'نوێکردنەوەی شوێنی نۆرینگە',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: doctorMedicalBlue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    Text(_tr(
                      'بۆ گۆڕینی GPS، لە شوێنی نۆرینگەی نوێدا دوگمەکە دابگرە. تا پاشەکەوت نەکەیت شوێنی کۆن ناگۆڕێت.',
                      'لتغيير GPS، اضغط الزر في العيادة الجديدة. الموقع القديم يبقى حتى الحفظ.',
                      'To change GPS, capture the new clinic position. The old pin stays until you save.'),
                      style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    const SizedBox(height: 18),
                    const Divider(height: 1),
                    const SizedBox(height: 14),
                    Text(
                      _tr(
                        '٣. زانیاری شوێنی دووەم:',
                        '٢. معلومات الموقع الثاني:',
                        '2. Second location information:',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: doctorDarkBlue,
                      ),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      value: selectedBranchCity,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tr('پارێزگای شوێنی دووەم', 'محافظة الموقع الثاني', 'Second location governorate'),
                        prefixIcon: const Icon(Icons.location_city_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                      items: [
                        ..._cityDistricts.keys.map((city) => DropdownMenuItem(
                          value: city, child: Text(_displayPlace(city)))),
                        if (selectedBranchCity != null &&
                            !_cityDistricts.containsKey(selectedBranchCity))
                          DropdownMenuItem(value: selectedBranchCity,
                            child: Text(selectedBranchCity!)),
                      ],
                      onChanged: (city) { if (city != null) setDialogState(() {
                        if (city != selectedBranchCity) {
                          selectedBranchCity = city;
                          selectedBranchDistrict = _cityDistricts[city]?.first;
                          branchLocationEdited = true;
                        }
                      }); },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: ValueKey('renma_branch_district_$selectedBranchCity'),
                      value: selectedBranchDistrict != null &&
                          (_cityDistricts[selectedBranchCity] ?? const <String>[])
                              .contains(selectedBranchDistrict)
                          ? selectedBranchDistrict : null,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tr('قەزا / ناوچەی شوێنی دووەم', 'قضاء / منطقة الموقع الثاني', 'Second location district / area'),
                        prefixIcon: const Icon(Icons.map_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                      items: (_cityDistricts[selectedBranchCity] ?? const <String>[])
                          .map((district) => DropdownMenuItem(
                            value: district, child: Text(_displayPlace(district))))
                          .toList(),
                      onChanged: _cityDistricts.containsKey(selectedBranchCity)
                          ? (district) { if (district != null) setDialogState(() {
                              selectedBranchDistrict = district;
                              branchLocationEdited = true;
                            }); } : null,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: branchAddrCtrl,
                      onChanged: (_) => setDialogState(() => branchLocationEdited = true),
                      decoration: InputDecoration(
                        labelText: _tr('ناونیشانی شوێنی دووەم', 'عنوان الموقع الثاني', 'Second location address'),
                        prefixIcon: const Icon(Icons.place_outlined, color: doctorMedicalBlue),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: branchLatitude != null && branchLongitude != null
                          ? const Color(0xFFF0FDF4) : const Color(0xFFF0F7FA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: branchLatitude != null && branchLongitude != null
                          ? Colors.green.shade300
                          : doctorMedicalBlue.withValues(alpha: 0.25)),
                      ),
                      child: Column(children: [
                        Row(children: [
                          Icon(branchLatitude != null && branchLongitude != null
                            ? Icons.location_on : Icons.location_on_outlined,
                            color: branchLatitude != null && branchLongitude != null
                              ? Colors.green : doctorMedicalBlue),
                          const SizedBox(width: 10),
                          Expanded(child: Text(
                            branchLatitude != null && branchLongitude != null
                              ? _tr('GPS ـی شوێنی دووەم دیاریکراوە ✓', 'تم تحديد GPS للموقع الثاني ✓', 'Second location GPS saved ✓')
                              : _tr('لە شوێنی دووەم دوگمەکە دابگرە بۆ تۆمارکردنی GPS.',
                                    'اضغط الزر في الموقع الثاني لتحديد GPS.',
                                    'Capture GPS while at the second location.'),
                            style: const TextStyle(fontSize: 12, height: 1.5),
                          )),
                        ]),
                        if (branchLatitude != null && branchLongitude != null) ...[
                          const SizedBox(height: 8),
                          Directionality(textDirection: TextDirection.ltr,
                            child: Text('GPS: '
                              '${branchLatitude!.toStringAsFixed(6)}, '
                              '${branchLongitude!.toStringAsFixed(6)}',
                              style: const TextStyle(fontSize: 10, color: Colors.black54))),
                        ],
                        const SizedBox(height: 10),
                        SizedBox(width: double.infinity, child: ElevatedButton.icon(
                          onPressed: isGettingBranchLocation ? null : () async {
                            setDialogState(() => isGettingBranchLocation = true);
                            try {
                              final position = await _renmaGetClinicLocation();
                              if (!ctx.mounted) return;
                              if (position != null) setDialogState(() {
                                branchLatitude = position.latitude;
                                branchLongitude = position.longitude;
                                branchGpsCapturedInDialog = true;
                                branchLocationEdited = true;
                              });
                            } finally {
                              if (ctx.mounted) setDialogState(() => isGettingBranchLocation = false);
                            }
                          },
                          icon: isGettingBranchLocation
                            ? const SizedBox(width: 18, height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.my_location_rounded),
                          label: Text(isGettingBranchLocation
                            ? _tr('شوێن دیاری دەکرێت...', 'جارٍ تحديد الموقع...', 'Locating...')
                            : _tr('دیاریکردنی GPS ـی شوێنی دووەم', 'تحديد GPS للموقع الثاني', 'Capture second location GPS')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: doctorMedicalBlue, foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                        )),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _tr('ڕۆژانی دانیشتن لە شوێنی دووەم:',
                          'أيام الدوام في الموقع الثاني:',
                          'Working days at the second location:'),
                      style: const TextStyle(fontWeight: FontWeight.bold,
                          fontSize: 12, color: doctorDarkBlue),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8, runSpacing: 8,
                      children: _weekDays.map((day) {
                        final isBranchWorking = branchDays.contains(day);
                        return FilterChip(
                          label: Text(_displayDay(day)),
                          selected: isBranchWorking,
                          selectedColor: doctorDarkBlue,
                          checkmarkColor: Colors.white,
                          backgroundColor: const Color(0xFFE9ECEF),
                          labelStyle: TextStyle(color: isBranchWorking ? Colors.white : Colors.black87,
                              fontWeight: isBranchWorking ? FontWeight.bold : FontWeight.normal),
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) branchDays.add(day); else branchDays.remove(day);
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: branchOffNoteCtrl,
                      decoration: InputDecoration(
                        labelText: _tr('تێبینی پشوو بۆ شوێنی دووەم',
                            'ملاحظة العطلة للموقع الثاني', 'Second location day-off note'),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(_tr('کاتژمێرەکانی دەوام لە شوێنی دووەم',
                        'ساعات الدوام في الموقع الثاني', 'Second location working hours'),
                      style: const TextStyle(fontWeight: FontWeight.bold,
                          fontSize: 13, color: doctorDarkBlue)),
                    const SizedBox(height: 5),
                    Text('${_tr('کاتی تۆمارکراوی ئێستا', 'الساعات الحالية', 'Current hours')}: '
                        '${savedBranchHours.isEmpty ? '—' : savedBranchHours}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    if (savedBranchHours.isNotEmpty && !branchRangeIsContiguous)
                      Padding(padding: const EdgeInsets.only(top: 5), child: Text(
                        _tr('کاتە کۆنەکان بە تەواوی نەخوێندراونەتەوە؛ تەنها بە هەڵبژاردنی نوێ دەگۆڕێن.',
                            'تعذر قراءة الساعات القديمة؛ لن تتغير إلا إذا اخترت ساعات جديدة.',
                            'Legacy hours could not be parsed; they change only when you select new hours.'),
                        style: const TextStyle(color: Colors.deepOrange, fontSize: 12))),
                    const SizedBox(height: 10),
                    Text(_tr('شێوازی نیشاندانی کات', 'نظام عرض الوقت', 'Time format'),
                      style: const TextStyle(fontWeight: FontWeight.w600, color: doctorDarkBlue)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      ChoiceChip(
                        label: Text(_tr('١٢ کاتژمێری (بەیانی/ئێوارە)',
                            '١٢ ساعة (صباحاً/مساءً)', '12-hour (AM/PM)')),
                        selected: !branchUse24HourClock,
                        onSelected: (v) { if (v) setBranchClockFormat(false, setDialogState); },
                      ),
                      ChoiceChip(
                        label: Text(_tr('٢٤ کاتژمێری (00–23)',
                            '٢٤ ساعة (00–23)', '24-hour (00–23)')),
                        selected: branchUse24HourClock,
                        onSelected: (v) { if (v) setBranchClockFormat(true, setDialogState); },
                      ),
                    ]),
                    const SizedBox(height: 10),
                    _renmaWorkingTimeSelector(
                      heading: _tr('دەستپێکی دەوامی شوێنی دووەم',
                          'بداية دوام الموقع الثاني', 'Second location start time'),
                      hour: branchStartHour, minute: branchStartMinute,
                      isPm: branchStartIsPm, use24HourClock: branchUse24HourClock,
                      onHourChanged: (v) => setDialogState(() {
                        branchStartHour = v; branchTimeChanged = true;
                      }),
                      onMinuteChanged: (v) => setDialogState(() {
                        branchStartMinute = v; branchTimeChanged = true;
                      }),
                      onPeriodChanged: (v) => setDialogState(() {
                        branchStartIsPm = v; branchTimeChanged = true;
                      }),
                    ),
                    const SizedBox(height: 12),
                    _renmaWorkingTimeSelector(
                      heading: _tr('کۆتایی دەوامی شوێنی دووەم',
                          'نهاية دوام الموقع الثاني', 'Second location end time'),
                      hour: branchEndHour, minute: branchEndMinute,
                      isPm: branchEndIsPm, use24HourClock: branchUse24HourClock,
                      onHourChanged: (v) => setDialogState(() {
                        branchEndHour = v; branchTimeChanged = true;
                      }),
                      onMinuteChanged: (v) => setDialogState(() {
                        branchEndMinute = v; branchTimeChanged = true;
                      }),
                      onPeriodChanged: (v) => setDialogState(() {
                        branchEndIsPm = v; branchTimeChanged = true;
                      }),
                    ),
                    const SizedBox(height: 8),
                    Text('${_tr('کاتی دەوامی دیاریکراو', 'الساعات المحددة', 'Selected hours')}: '
                        '${branchTimeChanged ? selectedBranchHours() : (savedBranchHours.isEmpty ? '—' : savedBranchHours)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                          color: doctorMedicalBlue)),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
              ElevatedButton(
                onPressed: () async {
                  bool saveWorkingTime = workingTimeChanged;
                  if (!saveWorkingTime &&
                      _currentDoctor.sittingHours.trim().isEmpty) {
                    final confirmedInitialHours = await showDialog<bool>(
                      context: ctx,
                      builder: (warningCtx) => AlertDialog(
                        title: Text(_tr(
                          'پشتڕاستکردنەوەی کاتی دەوام',
                          'تأكيد ساعات الدوام',
                          'Confirm working hours',
                        )),
                        content: Text(
                          '${_tr(
                            'هێشتا هیچ کاتژمێرێکی دەوام لە داتابەیس تۆمار نەکراوە. '
                            'ئایا دەتەوێت ئەم کاتەی خوارەوە خەزن بکەیت؟',
                            'لا توجد ساعات عمل محفوظة بعد. هل تريد حفظ الساعات المعروضة؟',
                            'No working hours have been saved yet. Save the hours shown below?',
                          )}\n${selectedHoursForDisplay()}',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(warningCtx, false),
                            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(warningCtx, true),
                            child: Text(_tr('بەڵێ، خەزن بکە', 'نعم، احفظ', 'Yes, save')),
                          ),
                        ],
                      ),
                    );
                    if (confirmedInitialHours != true || !ctx.mounted) return;
                    saveWorkingTime = true;
                  }
                  if (saveWorkingTime) {
                    if (!use24HourClock &&
                        ((!startIsPm && startHour == 12) ||
                         (!endIsPm && endHour == 12))) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'لە بەشی بەیانی کاتژمێرێک لە ١ تا ١١ هەڵبژێرە؛ ١٢ی شەو لێرە بەردەست نییە.',
                          'اختر ساعة من ١ إلى ١١ صباحاً؛ منتصف الليل غير متاح هنا.',
                          'Choose an AM hour from 1 to 11; midnight is not available here.')),
                        backgroundColor: Colors.redAccent,
                      ));
                      return;
                    }
                    final start = (use24HourClock ? startHour
                        : (startHour % 12) + (startIsPm ? 12 : 0)) * 60 + startMinute;
                    final end = (use24HourClock ? endHour
                        : (endHour % 12) + (endIsPm ? 12 : 0)) * 60 + endMinute;
                    if (end == start) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'کاتی دەستپێک و کۆتایی نابێت یەکسان بن.',
                          'لا يمكن أن تتطابق ساعة البداية والنهاية.',
                          'Start and end times must differ.')),
                        backgroundColor: Colors.redAccent,
                      ));
                      return;
                    }
                    if (end < start) {
                      final confirmedOvernight = await showDialog<bool>(
                        context: ctx,
                        builder: (warningCtx) => AlertDialog(
                          title: Text(_tr('دەوامی شەوانە',
                            'دوام يمتد بعد منتصف الليل', 'Overnight shift')),
                          content: Text(_tr(
                            'کۆتایی دەوام لە ڕۆژی دواتردایە، دوای نیوەشەو. '
                            'ئایا دڵنیایت دەتەوێت ئەم دەوامە خەزن بکەیت؟',
                            'ستنتهي المناوبة في اليوم التالي بعد منتصف الليل. هل تريد الحفظ؟',
                            'The shift ends after midnight on the following day. Save these hours?')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(warningCtx, false),
                              child: Text(_tr('پاشگەزبوونەوە','إلغاء','Cancel'))),
                            FilledButton(onPressed: () => Navigator.pop(warningCtx, true),
                              child: Text(_tr('بەڵێ، خەزن بکە','نعم، احفظ','Yes, save'))),
                          ],
                        ),
                      );
                      if (confirmedOvernight != true || !ctx.mounted) return;
                    }
                    final shiftEnd = end <= start ? end + 24 * 60 : end;
                    if (shiftEnd - start < 10) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'درێژی دەوام دەبێت لانیکەم ١٠ خولەک بێت.',
                          'يجب أن لا تقل مدة الدوام عن ١٠ دقائق.',
                          'The shift must be at least 10 minutes long.'),
                        ), backgroundColor: Colors.redAccent,
                      ));
                      return;
                    }
                  }
                  if (locationEdited) {
                    if (clinicAddressCtrl.text.trim().isEmpty ||
                        clinicLatitude == null || clinicLongitude == null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'تکایە ناونیشان و شوێنی GPS دیاری بکە.',
                          'يرجى إدخال العنوان وتحديد GPS.',
                          'Please enter an address and capture your GPS location.')),
                        backgroundColor: Colors.orange));
                      return;
                    }
                    final areaChanged = selectedCity != _currentDoctor.city ||
                        selectedDistrict != _currentDoctor.district;
                    if (areaChanged && !gpsCapturedInDialog &&
                        _renmaClinicLatitude != null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'پارێزگا یان قەزات گۆڕیوە؛ تکایە شوێنی GPS ـی نوێ دیاری بکە.',
                          'لقد غيّرت المنطقة؛ حدّد GPS الجديد.',
                          'You changed the area; please capture the new GPS location.')),
                        backgroundColor: Colors.orange));
                      return;
                    }
                  }
                  if (branchLocationEdited) {
                    if (selectedBranchCity == null ||
                        !_cityDistricts.containsKey(selectedBranchCity) ||
                        selectedBranchDistrict == null ||
                        !_cityDistricts[selectedBranchCity]!.contains(selectedBranchDistrict) ||
                        branchAddrCtrl.text.trim().isEmpty ||
                        branchLatitude == null || branchLongitude == null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr(
                          'بۆ شوێنی دووەم پارێزگا، قەزا، ناونیشان و GPS دیاری بکە.',
                          'حدد المحافظة والمنطقة والعنوان وGPS للموقع الثاني.',
                          'Choose governorate, district, address and GPS for the second location.')),
                        backgroundColor: Colors.orange));
                      return;
                    }
                    final oldBranchCity = (_doctorSchedule['branchCity'] ?? '').toString();
                    final oldBranchDistrict = (_doctorSchedule['branchDistrict'] ?? '').toString();
                    if ((selectedBranchCity != oldBranchCity ||
                         selectedBranchDistrict != oldBranchDistrict) &&
                        !branchGpsCapturedInDialog &&
                        _doctorSchedule['branchLatitude'] != null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr('شوێنی دووەمت گۆڕیوە؛ تکایە GPS ـی نوێ دیاری بکە.',
                            'لقد غيّرت الموقع الثاني؛ حدّد GPS الجديد.',
                            'The second location area changed; capture a new GPS position.')),
                        backgroundColor: Colors.orange));
                      return;
                    }
                  }
                  if (branchTimeChanged) {
                    if (!branchUse24HourClock &&
                        ((!branchStartIsPm && branchStartHour == 12) ||
                         (!branchEndIsPm && branchEndHour == 12))) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr('لە بەشی بەیانی کاتژمێرێک لە ١ تا ١١ هەڵبژێرە.',
                            'اختر ساعة من ١ إلى ١١ صباحاً.',
                            'Choose an AM hour from 1 to 11.')),
                        backgroundColor: Colors.redAccent));
                      return;
                    }
                    final branchStart = (branchUse24HourClock ? branchStartHour
                        : branchStartHour % 12 + (branchStartIsPm ? 12 : 0)) * 60
                        + branchStartMinute;
                    final branchEnd = (branchUse24HourClock ? branchEndHour
                        : branchEndHour % 12 + (branchEndIsPm ? 12 : 0)) * 60
                        + branchEndMinute;
                    if (branchEnd == branchStart) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr('کاتی دەستپێک و کۆتایی شوێنی دووەم نابێت یەکسان بن.',
                            'لا يمكن أن تتطابق ساعات البداية والنهاية للموقع الثاني.',
                            'Second location start and end times must differ.')),
                        backgroundColor: Colors.redAccent));
                      return;
                    }
                    if (branchEnd < branchStart) {
                      final confirmedOvernight = await showDialog<bool>(
                        context: ctx,
                        builder: (warningCtx) => AlertDialog(
                          title: Text(_tr('دەوامی شەوانەی شوێنی دووەم',
                              'دوام ليلي للموقع الثاني', 'Second location overnight shift')),
                          content: Text(_tr('کۆتایی دەوام لە ڕۆژی دواتردایە. دڵنیایت؟',
                              'ستنتهي المناوبة في اليوم التالي. هل أنت متأكد؟',
                              'This shift ends on the next day. Save it?')),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(warningCtx, false),
                                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
                            FilledButton(onPressed: () => Navigator.pop(warningCtx, true),
                                child: Text(_tr('بەڵێ، خەزن بکە', 'نعم، احفظ', 'Yes, save'))),
                          ],
                        ),
                      );
                      if (confirmedOvernight != true || !ctx.mounted) return;
                    }
                    final branchShiftEnd = branchEnd < branchStart
                        ? branchEnd + 24 * 60 : branchEnd;
                    if (branchShiftEnd - branchStart < 10) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(_tr('دەوامی شوێنی دووەم دەبێت لانیکەم ١٠ خولەک بێت.',
                            'يجب أن يكون دوام الموقع الثاني ١٠ دقائق على الأقل.',
                            'Second location shift must be at least 10 minutes.')),
                        backgroundColor: Colors.redAccent));
                      return;
                    }
                  }
                  final offDays = _weekDays.where((d) => !workingDays.contains(d)).toList();
                  final newSchedule = {
                    ..._doctorSchedule,
                    'workingDays': workingDays,
                    'offDays': offDays,
                    'offNote': offNoteCtrl.text.trim(),
                    'branchCity': selectedBranchCity ?? '',
                    'branchDistrict': selectedBranchDistrict ?? '',
                    'branchAddress': branchAddrCtrl.text.trim(),
                    'branchDays': branchDays,
                    'branchOffNote': branchOffNoteCtrl.text.trim(),
                    if (branchTimeChanged) 'branchHours': selectedBranchHours(),
                    if (branchLocationEdited) ...{
                      'branchLatitude': branchLatitude,
                      'branchLongitude': branchLongitude,
                    },
                  };

                  try {
                    final user = Supabase.instance.client.auth.currentUser;

                    if (user == null) {
                      throw Exception('User is not logged in.');
                    }

                    final savedDoctorRows = await Supabase.instance.client
                        .from('doctors')
                        .update({
                          'schedule': newSchedule,
                          if (workingDaysEdited) 'sitting_days': workingDays.join('، '),
                          if (saveWorkingTime) 'sitting_hours': selectedWorkingHours(),
                          if (locationEdited) ...{
                            'city': selectedCity,
                            'district': selectedDistrict,
                            'clinic_address': clinicAddressCtrl.text.trim(),
                            'latitude': clinicLatitude,
                            'longitude': clinicLongitude,
                          },
                        })
                        .eq('profile_id', user.id)
                        .select('id, sitting_hours');

                    if (savedDoctorRows.isEmpty) {
                      throw StateError('RENMA: no doctor row was updated.');
                    }
                    if (saveWorkingTime &&
                        (savedDoctorRows.first['sitting_hours'] ?? '')
                            .toString().trim() != selectedWorkingHours()) {
                      throw StateError('RENMA: working hours were not saved.');
                    }
                    if (mounted) {
                      setState(() => _doctorSchedule = newSchedule);
                    }
                    if (saveWorkingTime || locationEdited || workingDaysEdited) {
                      await _loadDoctorDataFromSupabase();
                    }

                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('خشتەی دەوام نوێکرایەوە ✓'),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    debugPrint('Error updating schedule: $e');

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('کێشەیەک هەیە لە نوێکردنەوەی خشتە:\n$e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: doctorDarkBlue, foregroundColor: Colors.white),
                child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPatientCodeDialog(Map<String, dynamic> booking) async {
    final TextEditingController codeController = TextEditingController();
    final bookingId = (booking['id'] ?? '').toString();
    final patientPhone =
        (booking['patient_phone'] ?? booking['patientPhone'] ?? '')
            .toString()
            .trim();

    setState(() => _selectedPatientBookingId = bookingId);

    showDialog(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              const Icon(
                Icons.vpn_key_rounded,
                color: doctorMedicalBlue,
                size: 24,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_tr('پشکنینی', 'فحص', 'Examination of')} (${booking['patient_name'] ?? booking['patientName']})',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: doctorDarkBlue,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _tr(
                  'کۆدی ٤ ژمارەیی نەخۆش بنووسە. کۆدەکە تەنها تا ١ کاتژمێر لە کاتی دروستبوونەوە کارا دەبێت:',
                  'أدخل رمز المريض المكوّن من ٤ أرقام. يتيح الرمز للطبيب الوصول لمدة ساعة واحدة:',
                  'Enter the patient 4-digit code. It gives the doctor access for one hour:',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: codeController,
                keyboardType: TextInputType.number,
                maxLength: 4,
                autofocus: true,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 8,
                  color: doctorDarkBlue,
                ),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: '----',
                  filled: true,
                  fillColor: const Color(0xFFF0F4F8),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(_tr('داخستن', 'إغلاق', 'Close')),
            ),
            ElevatedButton(
              onPressed: () async {
                final enteredCode = codeController.text.trim();

                if (enteredCode.length != 4) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content:
                          Text('تکایە کۆدی ٤ ژمارەیی بە تەواوی بنووسە.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }

                try {
                  final result = await Supabase.instance.client.rpc(
                    'validate_patient_access_code',
                    params: {
                      'p_code': enteredCode,
                      'p_phone': patientPhone,
                    },
                  );

                  final isCodeValid = result == true;

                  if (!isCodeValid) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'کۆدەکە هەڵەیە یان زیاتر لە ١ کاتژمێر بەسەرچووە.',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }

                  if (!mounted) return;
                  _openPatientRecordsAndComplete(booking);
                } catch (e) {
                  debugPrint(
                    'ERROR VALIDATING PATIENT ACCESS CODE: $e',
                  );
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'کێشە لە پشکنینی کۆدەکە:\n$e',
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: doctorMedicalBlue,
                foregroundColor: Colors.white,
              ),
              child: Text(_tr('کردنەوە', 'فتح', 'Open')),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPatientRecordsAndComplete(Map<String, dynamic> booking) async {
    final bookingId = (booking['id'] ?? '').toString();
    final currentStatus = booking['status'] ?? 'pending';

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MedicalRecordsScreen(
          patientPhone: booking['patient_phone'] ?? booking['patientPhone'] ?? '',
          patientName: booking['patient_name'] ?? booking['patientName'] ?? '',
          isDoctorUnlocked: true,
          doctorName: _currentDoctor.fullName,
          doctorSpecialty: _currentDoctor.specialty,
        ),
      ),
    );

    if (bookingId.isNotEmpty && currentStatus != 'completed') {
      _togglePatientCompletion(bookingId, currentStatus);
    }
  }

  Future<void> _fetchDoctorScannableQrCode() async {
    if (!kIsWeb || _isLoadingQr) return;
    setState(() => _isLoadingQr = true);
    try {
      final qrText = 'ڕێنما هێڵس | RENMA HEALTH\nپزیشک: ${_currentDoctor.fullName}\nپسپۆڕی: ${_currentDoctor.specialty}\nناسنامەی پزیشک: ${_currentDoctor.id}\nمۆبایل: ${_currentDoctor.phone}';
      final encodedText = Uri.encodeComponent(qrText);
      final qrApiUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=300x300&margin=1&data=$encodedText';
      final req = await html.HttpRequest.request(qrApiUrl, responseType: 'arraybuffer');
      final buffer = req.response as ByteBuffer;
      if (mounted) setState(() { _docQrCodeBytes = Uint8List.view(buffer); _isLoadingQr = false; });
    } catch (_) {
      if (mounted) setState(() => _isLoadingQr = false);
    }
  }

  void _setupImageClipboardListener() {
    if (!kIsWeb) return;
    const scriptId = 'renma_doc_clipboard_script';
    if (html.document.getElementById(scriptId) == null) {
      final script = html.ScriptElement()
        ..id = scriptId
        ..innerHtml = '''
          window.addEventListener('renma_doc_copy_request', async function(e) {
            try {
              const res = await fetch(e.detail);
              const blob = await res.blob();
              await navigator.clipboard.write([new ClipboardItem({ 'image/png': blob })]);
              window.dispatchEvent(new CustomEvent('renma_doc_copy_done'));
            } catch (err) { window.dispatchEvent(new CustomEvent('renma_doc_copy_fail')); }
          });
        ''';
      html.document.body?.children.add(script);
    }
    html.window.on['renma_doc_copy_done'].listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ناسنامەی پزیشکی کۆپیکرا!'), backgroundColor: doctorDarkBlue));
    });
  }

  Future<void> _copyDoctorCardAsRealImage() async {
    if (_docQrCodeBytes == null) await _fetchDoctorScannableQrCode();
    try {
      final boundary = _docCardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();
      final base64Image = 'data:image/png;base64,${base64Encode(pngBytes)}';
      if (kIsWeb) html.window.dispatchEvent(html.CustomEvent('renma_doc_copy_request', detail: base64Image));
    } catch (_) {}
  }

  Future<void> _downloadDoctorCardAsPng() async {
    if (_docQrCodeBytes == null) await _fetchDoctorScannableQrCode();
    try {
      final boundary = _docCardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();
      if (kIsWeb) {
        final blob = html.Blob([pngBytes], 'image/png');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)..setAttribute('download', 'Doctor_Badge_${_currentDoctor.id}.png')..click();
        html.Url.revokeObjectUrl(url);
      }
    } catch (_) {}
  }

  void _showDoctorBadgeDialog() {
    if (_docQrCodeBytes == null) _fetchDoctorScannableQrCode();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 490),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: _docCardBoundaryKey,
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFF03045E), Color(0xFF065F46), Color(0xFF079447)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: cyanAccent, width: 2.0),
                    ),
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.medical_services_rounded, color: Colors.white, size: 24),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'ڕێنما هێڵس | RENMA DOCTOR',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Text(
                                      _tr(
                                        'ناسنامەی پزیشکی دیجیتاڵی (Doctor ID)',
                                        'هوية الطبيب الرقمية (Doctor ID)',
                                        'Digital Doctor ID',
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: Colors.white24, height: 1),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_currentDoctor.fullName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_tr('پسپۆڕی', 'الاختصاص', 'Specialty')}: ${_displaySpecialty(_currentDoctor.specialty)}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_displayPlace(_currentDoctor.city)} - ${_currentDoctor.locationAddress}',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(8)),
                                    child: Text(
                                      _currentDoctor.providerCode.isNotEmpty
                                          ? _currentDoctor.providerCode
                                          : _currentDoctor.id,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 2,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_docQrCodeBytes != null) ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.memory(_docQrCodeBytes!, width: 78, height: 78, fit: BoxFit.cover)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      ElevatedButton.icon(
                        onPressed: _copyDoctorCardAsRealImage,
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(
                          _tr('کۆپیکردنی وێنە', 'نسخ الصورة', 'Copy image'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0088CC),
                          foregroundColor: Colors.white,
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: _downloadDoctorCardAsPng,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: Text(
                          _tr('داگرتنی وێنە', 'تنزيل الصورة', 'Download image'),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: doctorMedicalBlue,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_tr('داخستن', 'إغلاق', 'Close'))),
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

  Future<void> _logout() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (e) {
      debugPrint('Supabase sign-out error: $e');
    }

    if (kIsWeb) {
      html.window.localStorage.remove('renma_active_doctor');
    }

    if (!mounted) return;

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => const LoginScreen(),
      ),
    );
  }

  Widget _buildMobilePatientCard(Map<String, dynamic> booking, int index) {
    final bookingId = (booking['id'] ?? '').toString();
    final queueNumber = (booking['queue_number'] ?? index + 1).toString();
    final patientName = (booking['patient_name'] ??
            booking['patientName'] ??
            _tr('نەخۆش', 'مريض', 'Patient'))
        .toString();
    final patientAge = (booking['patient_age'] ?? '').toString().trim();
    final phone = (booking['patient_phone'] ?? booking['patientPhone'] ?? '')
        .toString()
        .trim();
    final appointmentDate = (booking['appointment_date'] ?? '').toString().trim();
    final appointmentTime = _displayBookingClock(booking['appointment_time']);
    final status = _requestStatus(booking);
    final isCompleted = status == 'completed';
    final canExamine = isCompleted || status == 'confirmed' || status == 'booked';
    final isSelected = _selectedPatientBookingId == bookingId;

    final cardBorder = isCompleted
        ? _renmaGreen
        : (isSelected ? _renmaNavyLight : _renmaNavy);
    final cardColor = isCompleted
        ? const Color(0xFFF1FBF5)
        : (isSelected ? const Color(0xFFEFF5FF) : Colors.white);
    final nameColor = isCompleted ? _renmaGreen : _renmaInk;
    final avatarColor = isCompleted ? _renmaGreen : _renmaNavy;
    final statusColor = status == 'rejected'
        ? Colors.red.shade700
        : isCompleted
            ? _renmaGreen
            : _renmaNavy;

    return InkWell(
      onTap: () => setState(() => _selectedPatientBookingId = bookingId),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cardBorder, width: isSelected ? 2.2 : 1.5),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D071F73),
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
                Container(
                  width: 50,
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: isCompleted
                        ? null
                        : const LinearGradient(
                            colors: [_renmaNavyLight, _renmaNavy],
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                          ),
                    color: isCompleted ? avatarColor : null,
                    shape: BoxShape.circle,
                  ),
                  child: isCompleted
                      ? const Icon(Icons.check_rounded,
                          color: Colors.white, size: 28)
                      : Text(
                          '#$queueNumber',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        patientName,
                        softWrap: true,
                        style: TextStyle(
                          color: nameColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          fontFamilyFallback: const [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (patientAge.isNotEmpty || phone.isNotEmpty)
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            if (patientAge.isNotEmpty)
                              Text(
                                _tr('تەمەن: $patientAge ساڵ',
                                    'العمر: $patientAge سنة',
                                    'Age: $patientAge years'),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                              ),
                            if (phone.isNotEmpty)
                              Text(
                                phone,
                                softWrap: true,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: _renmaNavy,
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                ),
                child: Text(
                  _requestStatusLabel(status),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: _renmaBorder),
            const SizedBox(height: 10),
            if (appointmentDate.isNotEmpty) ...[
              Row(
                children: [
                  const Icon(Icons.calendar_today_outlined,
                      color: _renmaNavy, size: 17),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('بەروار: $appointmentDate',
                          'التاريخ: $appointmentDate',
                          'Date: $appointmentDate'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _renmaInk,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                const Icon(Icons.access_time_rounded,
                    color: _renmaNavy, size: 18),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _tr('کات: $appointmentTime',
                        'الوقت: $appointmentTime',
                        'Time: $appointmentTime'),
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w900,
                      color: _renmaNavy,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final noteButton = OutlinedButton.icon(
                  onPressed: () => _showDoctorNotesDialog(booking),
                  icon: const Icon(Icons.note_add_rounded, size: 18),
                  label: Text(
                    _tr('تێبینی', 'ملاحظات', 'Notes'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _renmaNavy,
                    side: const BorderSide(color: _renmaNavy, width: 1.5),
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                  ),
                );
                final examineButton = ElevatedButton.icon(
                  onPressed: canExamine
                      ? () => _showPatientCodeDialog(booking)
                      : null,
                  icon: Icon(
                    isCompleted
                        ? Icons.lock_open_rounded
                        : Icons.vpn_key_rounded,
                    size: 18,
                  ),
                  label: Text(
                    isCompleted
                        ? _tr('سەردانەوە', 'زيارة أخرى', 'Revisit')
                        : _tr('پشکنین', 'فحص', 'Examine'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isCompleted ? _renmaGreen : _renmaNavy,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13)),
                  ),
                );
                if (constraints.maxWidth < 285) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      noteButton,
                      const SizedBox(height: 8),
                      examineButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: noteButton),
                    const SizedBox(width: 8),
                    Expanded(child: examineButton),
                  ],
                );
              },
            ),
            if (status == 'pending' || status == 'proposed')
              _buildAppointmentResponse(booking, showSummary: false),
          ],
        ),
      ),
    );
  }

  Widget _buildDayBox({
    required String dayName,
    required int patientCount,
    required bool isSelected,
    required VoidCallback onTap,
    double? width,
    EdgeInsetsGeometry margin = const EdgeInsets.only(left: 10),
  }) {
    return Container(
      margin: margin,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: width,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            decoration: BoxDecoration(
              gradient: isSelected
                  ? const LinearGradient(
                      colors: [_renmaNavyLight, _renmaNavy],
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                    )
                  : null,
              color: isSelected ? null : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _renmaNavy,
                width: isSelected ? 1.8 : 1.4,
              ),
              boxShadow: isSelected
                  ? const [
                      BoxShadow(
                        color: Color(0x260E52D9),
                        blurRadius: 10,
                        offset: Offset(0, 4),
                      ),
                    ]
                  : const [
                      BoxShadow(
                        color: Color(0x0A071F73),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _displayDay(dayName),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isSelected ? Colors.white : _renmaInk,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    fontFamilyFallback: const [
                      'Noto Sans Arabic',
                      'Tahoma',
                      'Arial',
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.2)
                        : const Color(0xFFEAF1FF),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _tr(
                      '$patientCount نۆرە',
                      '$patientCount موعد',
                      '$patientCount appointments',
                    ),
                    style: TextStyle(
                      color: isSelected ? Colors.white : _renmaNavy,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Secretary management is additive; existing doctor workflows remain unchanged.
  Future<void> _showSecretaryManagement() async {
    final emailController = TextEditingController();
    final client = Supabase.instance.client;
    var assignments = <Map<String, dynamic>>[];
    var loading = true;
    var saving = false;
    var initialLoadStarted = false;
    String? error;

    Future<void> refresh(StateSetter update) async {
      update(() { loading = true; error = null; });
      try {
        final rows = await client.from('doctor_secretaries')
            .select('secretary_profile_id,is_active')
            .eq('doctor_id', _currentDoctor.id);
        update(() => assignments = List<Map<String, dynamic>>.from(rows));
      } catch (e) {
        update(() => error = e.toString());
      } finally {
        update(() => loading = false);
      }
    }

    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, update) {
            if (!initialLoadStarted) {
              initialLoadStarted = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (dialogContext.mounted) refresh(update);
              });
            }
            final activeCount = assignments.where((a) => a['is_active'] == true).length;
            return AlertDialog(
              title: Text(_tr('بەڕێوەبردنی سکرتێرەکان', 'إدارة السكرتارية', 'Manage secretaries')),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_tr('سکرتێری چالاک: $activeCount / 2', 'السكرتارية النشطة: $activeCount / 2', 'Active secretaries: $activeCount / 2')),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: _tr('ئیمەیڵی سکرتێری تۆمارکراو', 'بريد السكرتير المسجل', 'Registered secretary email'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: saving || loading || activeCount >= 2 ? null : () async {
                        final email = emailController.text.trim().toLowerCase();
                        if (email.isEmpty || !email.contains('@')) {
                          update(() => error = _tr('ئیمەیڵێکی دروست بنووسە.', 'أدخل بريداً صحيحاً.', 'Enter a valid email.'));
                          return;
                        }
                        update(() { saving = true; error = null; });
                        try {
                          await client.rpc('renma_approve_secretary', params: {
                            'p_email': email,
                          });
                          emailController.clear();
                          if (dialogContext.mounted) await refresh(update);
                        } catch (e) {
                          if (dialogContext.mounted) update(() => error = e.toString());
                        } finally {
                          if (dialogContext.mounted) update(() => saving = false);
                        }
                      },
                      icon: const Icon(Icons.person_add_alt_1_rounded),
                      label: Text(_tr('پەسەندکردن و چالاککردن', 'الموافقة والتفعيل', 'Approve and activate')),
                    ),
                    if (loading) const Padding(
                      padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
                    if (error != null) Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: SelectableText(error!, style: const TextStyle(color: Colors.red)),
                    ),
                    const Divider(),
                    ...assignments.map((a) {
                      final profileId = a['secretary_profile_id'].toString();
                      final active = a['is_active'] == true;
                      return ListTile(
                        dense: true,
                        title: Text(profileId, style: const TextStyle(fontSize: 12)),
                        subtitle: Text(active
                            ? _tr('چالاک', 'نشط', 'Active')
                            : _tr('ناچالاک', 'غير نشط', 'Inactive')),
                        trailing: Switch(
                          value: active,
                          onChanged: saving || loading || (!active && activeCount >= 2) ? null : (value) async {
                            update(() { saving = true; error = null; });
                            try {
                              await client.from('doctor_secretaries')
                                  .update({'is_active': value})
                                  .eq('doctor_id', _currentDoctor.id)
                                  .eq('secretary_profile_id', profileId);
                              if (dialogContext.mounted) await refresh(update);
                            } catch (e) {
                              if (dialogContext.mounted) update(() => error = e.toString());
                            } finally {
                              if (dialogContext.mounted) update(() => saving = false);
                            }
                          },
                        ),
                      );
                    }),
                  ]),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext),
                  child: Text(_tr('داخستن', 'إغلاق', 'Close'))),
              ],
            );
          },
        ),
      );
    } finally {
      emailController.dispose();
    }
  }

  Widget _renmaBrandIcon(double size) {
    return ClipOval(
      child: Image.network(
        'icons/Icon-192.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFF00A678),
            shape: BoxShape.circle,
          ),
          child: Text(
            'N',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: size * 0.64,
            ),
          ),
        ),
      ),
    );
  }

  Widget _doctorSideAdCategoryItem({
    required _RenmaAdCategory category,
    required IconData icon,
    required String title,
  }) {
    final selected = _selectedAdCategory == category;
    final count = [
      ..._renmaDoctorAdvertisements,
      ..._renmaLiveAdvertisements,
    ].where((ad) => ad.category == category).length;

    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: Builder(
          builder: (itemContext) => InkWell(
            onTap: () {
              setState(() => _selectedAdCategory = category);
              if (Scaffold.maybeOf(itemContext)?.isDrawerOpen ?? false) {
                Navigator.of(itemContext).pop();
              }
            },
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: <Color>[_renmaNavyLight, _renmaNavy],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      )
                    : null,
                color: selected ? null : const Color(0xFFF8FAFE),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: selected
                      ? _renmaNavy
                      : _renmaNavy.withValues(alpha: 0.45),
                  width: selected ? 1.5 : 1.1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: selected ? Colors.white : _renmaNavy,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: selected ? Colors.white : _renmaInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        fontFamilyFallback: const [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ),
                  if (count > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? Colors.white.withValues(alpha: 0.22)
                            : _renmaNavy.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          color: selected ? Colors.white : _renmaNavy,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoctorSideAdSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _renmaNavy,
            width: 1.5,
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x0A071F73),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => setState(() => _adMenuExpanded = !_adMenuExpanded),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(
                  children: [
                    const Icon(
                      Icons.campaign_outlined,
                      size: 24,
                      color: _renmaNavy,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        _tr('ڕیکلام', 'الإعلانات', 'Advertisements'),
                        style: const TextStyle(
                          color: _renmaInk,
                          fontWeight: FontWeight.w900,
                          fontSize: 17,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                    ),
                    Icon(
                      _adMenuExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: _renmaNavy,
                      size: 24,
                    ),
                  ],
                ),
              ),
            ),
            if (_adMenuExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(height: 1, color: _renmaBorder),
                    _doctorSideAdCategoryItem(
                      category: _RenmaAdCategory.privateClinics,
                      icon: Icons.medical_services_outlined,
                      title: _tr(
                        'ڕیکلامی نۆرینگە تایبەتییەکان',
                        'إعلانات العيادات الخاصة',
                        'Private clinic ads',
                      ),
                    ),
                    _doctorSideAdCategoryItem(
                      category: _RenmaAdCategory.privateHospitals,
                      icon: Icons.local_hospital_outlined,
                      title: _tr(
                        'ڕیکلامی نەخۆشخانە تایبەتییەکان',
                        'إعلانات المستشفيات الخاصة',
                        'Private hospital ads',
                      ),
                    ),
                    _doctorSideAdCategoryItem(
                      category: _RenmaAdCategory.pharmacies,
                      icon: Icons.local_pharmacy_outlined,
                      title: _tr(
                        'ڕیکلامی دەرمانخانەکان',
                        'إعلانات الصيدليات',
                        'Pharmacy ads',
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 10, bottom: 2),
                      child: Divider(height: 1, color: _renmaBorder),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Material(
                        color: const Color(0xFFEAF8EF),
                        borderRadius: BorderRadius.circular(14),
                        child: Builder(
                          builder: (actionCtx) => InkWell(
                            onTap: () {
                              if (Scaffold.maybeOf(actionCtx)?.isDrawerOpen ??
                                  false) {
                                Navigator.of(actionCtx).pop();
                              }
                              _showDoctorPublishAdDialog();
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _renmaGreen,
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.add_circle_outline_rounded,
                                    size: 20,
                                    color: _renmaGreen,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      _tr(
                                        'بڵاوکردنەوەی ڕیکلام',
                                        'نشر إعلان جديد',
                                        'Publish an ad',
                                      ),
                                      style: const TextStyle(
                                        color: _renmaGreen,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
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
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 7),
                      child: Material(
                        color: const Color(0xFFE8F1FF),
                        borderRadius: BorderRadius.circular(14),
                        child: Builder(
                          builder: (actionCtx) => InkWell(
                            onTap: () {
                              if (Scaffold.maybeOf(actionCtx)?.isDrawerOpen ??
                                  false) {
                                Navigator.of(actionCtx).pop();
                              }
                              _showDoctorMyAdsDialog();
                            },
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: _renmaNavy,
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.manage_accounts_outlined,
                                    size: 20,
                                    color: _renmaNavy,
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Text(
                                      _tr(
                                        'ڕیکلامەکانم',
                                        'إعلاناتي',
                                        'My ads',
                                      ),
                                      style: const TextStyle(
                                        color: _renmaInk,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
                                        fontFamilyFallback: [
                                          'Noto Sans Arabic',
                                          'Tahoma',
                                          'Arial',
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_renmaMyDoctorAds.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _renmaNavy
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        '${_renmaMyDoctorAds.length}',
                                        style: const TextStyle(
                                          color: _renmaNavy,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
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

  String _renmaSelectedAdEmptyTitle() {
    switch (_selectedAdCategory) {
      case _RenmaAdCategory.privateClinics:
        return _tr('هیچ ڕیکلامێکی نۆرینگەی تایبەتی زیاد نەکراوە',
            'لا توجد إعلانات للعيادات الخاصة بعد',
            'No private clinic ads yet');
      case _RenmaAdCategory.privateHospitals:
        return _tr('هیچ ڕیکلامێکی نەخۆشخانەی تایبەتی زیاد نەکراوە',
            'لا توجد إعلانات للمستشفيات الخاصة بعد',
            'No private hospital ads yet');
      case _RenmaAdCategory.pharmacies:
        return _tr('هیچ ڕیکلامێکی دەرمانخانە زیاد نەکراوە',
            'لا توجد إعلانات للصيدليات بعد',
            'No pharmacy ads yet');
    }
  }

  Widget _doctorSideCommand({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool active = false,
    bool isDanger = false,
  }) {
    final bool isRtl =
        RenmaLanguageScope.read(context).textDirection == TextDirection.rtl;
    final IconData chevron =
        isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: Builder(
          builder: (tileContext) => InkWell(
            onTap: () {
              if (Scaffold.maybeOf(tileContext)?.isDrawerOpen ?? false) {
                Navigator.of(tileContext).pop();
              }
              onTap();
            },
            borderRadius: BorderRadius.circular(16),
            child: Ink(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                gradient: isDanger
                    ? const LinearGradient(
                        colors: <Color>[Color(0xFFE03131), Color(0xFFB91C1C)],
                        begin: Alignment.centerRight,
                        end: Alignment.centerLeft,
                      )
                    : active
                        ? const LinearGradient(
                            colors: <Color>[_renmaNavyLight, _renmaNavy],
                            begin: Alignment.centerRight,
                            end: Alignment.centerLeft,
                          )
                        : null,
                color: (active || isDanger) ? null : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDanger ? const Color(0xFFB91C1C) : _renmaNavy,
                  width: 1.5,
                ),
                boxShadow: active
                    ? const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x260E52D9),
                          blurRadius: 14,
                          offset: Offset(0, 5),
                        ),
                      ]
                    : const <BoxShadow>[
                        BoxShadow(
                          color: Color(0x0A071F73),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: 24,
                    color: (active || isDanger) ? Colors.white : _renmaNavy,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        color: (active || isDanger) ? Colors.white : _renmaInk,
                        fontWeight: FontWeight.w900,
                        fontSize: 16.5,
                        fontFamilyFallback: const [
                          'Noto Sans Arabic',
                          'Tahoma',
                          'Arial',
                        ],
                      ),
                    ),
                  ),
                  Icon(
                    chevron,
                    color: (active || isDanger) ? Colors.white : _renmaNavy,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDoctorSideMenu(bool isPharmacist) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFE),
        border: Border(
          left: BorderSide(color: _renmaBorder, width: 1.4),
          right: BorderSide(color: _renmaBorder, width: 1.4),
        ),
      ),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
          children: [
            // کارتی پرۆفایلی پزیشک لە سەرەوەی لیستی لای ڕاست (گەورەکراو و ڕوون)
            Tooltip(
              message: _tr('پرۆفایل', 'الملف الشخصي', 'Profile'),
              child: InkWell(
                onTap: _openRenmaDoctorProfile,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _renmaNavy, width: 2.0),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x18071F73),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: _renmaNavyLight,
                              shape: BoxShape.circle,
                              border: Border.all(color: _renmaNavy, width: 2.2),
                            ),
                            child: CircleAvatar(
                              radius: 34,
                              backgroundColor: const Color(0xFF079447),
                              child: _renmaHeaderPhotoUrl == null
                                  ? const Icon(
                                      Icons.health_and_safety_rounded,
                                      color: Color(0xFFF4C542),
                                      size: 36,
                                    )
                                  : ClipOval(
                                      child: Image.network(
                                        _renmaHeaderPhotoUrl!,
                                        width: 68,
                                        height: 68,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                          Icons.health_and_safety_rounded,
                                          color: Color(0xFFF4C542),
                                          size: 36,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _tr('پرۆفایل', 'الملف الشخصي', 'Profile'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: _renmaNavy,
                              fontFamilyFallback: [
                                'Noto Sans Arabic',
                                'Segoe UI',
                                'Tahoma',
                                'Arial',
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              () {
                                final rawName = _currentDoctor.fullName.trim();
                                final lower = rawName.toLowerCase();
                                if (rawName.startsWith('د.') ||
                                    rawName.startsWith('د ') ||
                                    lower.startsWith('dr.') ||
                                    lower.startsWith('dr ')) {
                                  return rawName;
                                }
                                return '${_tr('د.', 'د.', 'Dr.')} $rawName';
                              }(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 25,
                                height: 1.25,
                                fontWeight: FontWeight.w900,
                                color: _renmaNavy,
                                fontFamilyFallback: [
                                  'Noto Sans Arabic',
                                  'Segoe UI',
                                  'Tahoma',
                                  'Arial',
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${_displaySpecialty(_currentDoctor.specialty)}${_currentDoctor.specialty2.isNotEmpty ? ' | ${_displaySpecialty(_currentDoctor.specialty2)}' : ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 18,
                                height: 1.25,
                                fontWeight: FontWeight.w800,
                                color: _renmaGreen,
                                fontFamilyFallback: [
                                  'Noto Sans Arabic',
                                  'Segoe UI',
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
                ),
              ),
            ),
            if (_currentDoctor.specialty.contains('\u062f\u062f\u0627\u0646') || _currentDoctor.specialty2.contains('\u062f\u062f\u0627\u0646') || _currentDoctor.specialty.toLowerCase().contains('dent')) ...[
              _doctorSideCommand(
                icon: Icons.grid_view_rounded,
                title: _tr('\u0646\u06d5\u062e\u0634\u06d5\u06cc \u0663\u0662 \u062f\u062f\u0627\u0646 (3D)', '\u0645\u062e\u0637\u0637 \u0663\u0662 \u0633\u0646\u0627\u064b (3D)', '32-Tooth Chart (3D)'),
                active: _showDentalChartSection,
                onTap: () => setState(() {
                  _showTicketsSection = false;
                  _showDentalChartSection = true;
                  _showDentalInstallmentsSection = false;
                }),
              ),
              _doctorSideCommand(
                icon: Icons.payments_rounded,
                title: _tr('\u0628\u0644\u06cc\u062a\u06cc \u0633\u06d5\u0631\u062f\u0627\u0646\u06d5\u06a9\u0627\u0646', '\u062a\u0630\u0627\u0643\u0631 \u0627\u0644\u0632\u064a\u0627\u0631\u0627\u062a', 'Visit Tickets'),
                active: _showDentalInstallmentsSection,
                onTap: () => setState(() {
                  _showTicketsSection = false;
                  _showDentalChartSection = false;
                  _showDentalInstallmentsSection = true;
                }),
              ),
                          _doctorSideCommand(
                icon: Icons.summarize_rounded,
                title: _tr('\u0633\u06d5\u0631\u062c\u06d5\u0645\u06cc \u06af\u0634\u062a\u06cc', '\u0627\u0644\u0625\u062c\u0645\u0627\u0644\u064a \u0627\u0644\u0639\u0627\u0645', 'Total Summary'),
                active: _showTicketsSection,
                onTap: () => setState(() {
                  _showTicketsSection = true;
                  _showDentalChartSection = false;
                  _showDentalInstallmentsSection = false;
                }),
              ),
            ],
            _doctorSideCommand(
              icon: Icons.location_on_outlined,
              title: _tr('شوێنی یەکەم', 'الموقع الأول', 'First location'),
              active: !_showTicketsSection && !_showDentalChartSection && !_showDentalInstallmentsSection && _selectedLocationTab == 0,
              onTap: () => setState(() {
                _showTicketsSection = false;
                _selectedLocationTab = 0;
              }),
            ),
            _doctorSideCommand(
              icon: Icons.add_location_alt_outlined,
              title: _tr('شوێنی دووەم', 'الموقع الثاني', 'Second location'),
              active: !_showTicketsSection && !_showDentalChartSection && !_showDentalInstallmentsSection && _selectedLocationTab == 1,
              onTap: () => setState(() {
                _showTicketsSection = false;
                _selectedLocationTab = 1;
              }),
            ),
            _doctorSideCommand(
              icon: Icons.badge_outlined,
              title: _tr('ناسنامەی پزیشک', 'هوية الطبيب', 'Doctor ID'),
              onTap: _showDoctorBadgeDialog,
            ),
            _doctorSideCommand(
              icon: Icons.calendar_month_rounded,
              title: _tr('ڕێکخستنی دەوام', 'تنظيم الدوام', 'Working schedule'),
              onTap: _showDoctorScheduleManagementDialog,
            ),
            _doctorSideCommand(
              icon: Icons.folder_shared_outlined,
              title: _tr('ئەرشیفی نەخۆشەکان', 'أرشيف المرضى', 'Patient archive'),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => DoctorPatientArchiveScreen(
                    doctorName: _currentDoctor.fullName,
                    doctorSpecialty: _currentDoctor.specialty,
                  ),
                ),
              ),
            ),
            _doctorSideCommand(
              icon: Icons.bar_chart_rounded,
              title: _tr('ئاماری پزیشک', 'إحصائيات الطبيب', 'Doctor statistics'),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => DoctorStatisticsScreen(
                    doctorName: _currentDoctor.fullName,
                    doctorSpecialty: _currentDoctor.specialty,
                  ),
                ),
              ),
            ),
            _doctorSideCommand(
              icon: Icons.map_rounded,
              title: _tr(
                'ئاماری کوردستان',
                'إحصائيات كردستان',
                'Kurdistan statistics',
              ),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const RenmaHealthStatisticsScreen(),
                ),
              ),
            ),
            _doctorSideCommand(
              icon: Icons.public_rounded,
              title: _tr(
                'ئاماری جیهان',
                'الإحصائيات العالمية',
                'World statistics',
              ),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const RenmaHealthStatisticsScreen(),
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1, color: _renmaBorder),
            const SizedBox(height: 6),
            _doctorSideCommand(
              icon: Icons.edit_rounded,
              title: _tr(
                'دەستکاری زانیاریی پزیشک',
                'تعديل بيانات الطبيب',
                'Edit doctor information',
              ),
              onTap: _showEditProfileDialog,
            ),
            _doctorSideCommand(
              icon: Icons.badge_rounded,
              title: _tr(
                'پەیوەستکردنی سکرتێر بە کۆد',
                'ربط السكرتير بالرمز',
                'Connect secretary by code',
              ),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => RenmaDoctorSecretaryCodesDialog(
                  doctorCode: _currentDoctor.providerCode,
                ),
              ),
            ),
            if (!isPharmacist)
              _doctorSideCommand(
                icon: Icons.verified_user_outlined,
                title: _tr(
                  'پەسەندکردنی دەرمانساز',
                  'اعتماد الصيادلة',
                  'Pharmacist approvals',
                ),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const RenmaDoctorPharmacyApprovalScreen(),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            _doctorSideCommand(
              icon: Icons.dashboard_rounded,
              title: _tr('\u062f\u0627\u0634\u0628\u06c6\u0631\u062f\u06cc \u06af\u0634\u062a\u06cc', '\u0627\u0644\u0644\u0648\u062d\u0629 \u0627\u0644\u0639\u0627\u0645\u0629', 'General Dashboard'),
              active: !_showTicketsSection && !_showDentalChartSection && !_showDentalInstallmentsSection,
              onTap: () => setState(() {
                _showTicketsSection = false;
                _showDentalChartSection = false;
                _showDentalInstallmentsSection = false;
              }),
            ),
            _doctorSideCommand(
              icon: Icons.logout_rounded,
              title: _tr('چوونەدەرەوە', 'تسجيل الخروج', 'Logout'),
              isDanger: true,
              onTap: _logout,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBarAdsButton({required bool compact}) {
    return Tooltip(
      message: _tr('ڕیکلام', 'الإعلانات', 'Advertisements'),
      child: PopupMenuButton<String>(
        tooltip: '',
        offset: const Offset(0, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: _renmaNavy, width: 1.4),
        ),
        onSelected: (value) {
          if (value == 'publish') {
            _showDoctorPublishAdDialog();
          } else if (value == 'my_ads') {
            _showDoctorMyAdsDialog();
          } else if (value == 'privateClinics') {
            setState(() => _selectedAdCategory = _RenmaAdCategory.privateClinics);
            _showDoctorMyAdsDialog();
          } else if (value == 'privateHospitals') {
            setState(() => _selectedAdCategory = _RenmaAdCategory.privateHospitals);
            _showDoctorMyAdsDialog();
          } else if (value == 'pharmacies') {
            setState(() => _selectedAdCategory = _RenmaAdCategory.pharmacies);
            _showDoctorMyAdsDialog();
          }
        },
        itemBuilder: (ctx) => [
          PopupMenuItem<String>(
            value: 'publish',
            child: Row(
              children: [
                const Icon(Icons.add_circle_outline_rounded,
                    color: _renmaGreen, size: 20),
                const SizedBox(width: 10),
                Text(
                  _tr('بڵاوکردنەوەی ڕیکلام', 'نشر إعلان جديد', 'Publish an ad'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _renmaGreen,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'my_ads',
            child: Row(
              children: [
                const Icon(Icons.manage_accounts_outlined,
                    color: _renmaNavy, size: 20),
                const SizedBox(width: 10),
                Text(
                  _tr('ڕیکلامەکانم (${_renmaMyDoctorAds.length})',
                      'إعلاناتي (${_renmaMyDoctorAds.length})',
                      'My ads (${_renmaMyDoctorAds.length})'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _renmaNavy,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'privateClinics',
            child: Row(
              children: [
                const Icon(Icons.medical_services_outlined,
                    color: _renmaNavy, size: 19),
                const SizedBox(width: 10),
                Text(
                  _tr('ڕیکلامی نۆرینگە تایبەتییەکان',
                      'إعلانات العيادات الخاصة', 'Private clinic ads'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'privateHospitals',
            child: Row(
              children: [
                const Icon(Icons.local_hospital_outlined,
                    color: _renmaNavy, size: 19),
                const SizedBox(width: 10),
                Text(
                  _tr('ڕیکلامی نەخۆشخانە تایبەتییەکان',
                      'إعلانات المستشفيات الخاصة', 'Private hospital ads'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'pharmacies',
            child: Row(
              children: [
                const Icon(Icons.local_pharmacy_outlined,
                    color: _renmaNavy, size: 19),
                const SizedBox(width: 10),
                Text(
                  _tr('ڕیکلامی دەرمانخانەکان',
                      'إعلانات الصيدليات', 'Pharmacy ads'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
              ],
            ),
          ),
        ],
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 11 : 17,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _renmaNavy.withValues(alpha: 0.18),
                width: 1.2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.campaign_rounded,
                  size: 22,
                  color: _renmaNavy,
                ),
                if (!compact) ...[
                  const SizedBox(width: 8),
                  Text(
                    _tr('ڕیکلام', 'الإعلانات', 'Ads'),
                    style: const TextStyle(
                      color: _renmaNavy,
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                      fontFamilyFallback: [
                        'Noto Sans Arabic',
                        'Tahoma',
                        'Arial',
                      ],
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: _renmaNavy,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopBarPill({
    required IconData icon,
    required String label,
    required String tooltip,
    required VoidCallback onTap,
    required bool compact,
    Color iconColor = _renmaNavy,
    int badgeCount = 0,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 11 : 17,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _renmaNavy.withValues(alpha: 0.18),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 22, color: iconColor),
                    if (!compact) ...[
                      const SizedBox(width: 8),
                      Text(
                        label,
                        style: const TextStyle(
                          color: _renmaNavy,
                          fontWeight: FontWeight.w900,
                          fontSize: 15.5,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDC2626),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDoctorKpiCard({
    required IconData icon,
    required String title,
    required String value,
    Color valueColor = Colors.white,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [_renmaNavyLight, _renmaNavy],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: _renmaNavyLight.withValues(alpha: 0.65),
              width: 1.5,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x28071F73),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 32),
              const SizedBox(height: 12),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17.5,
                  fontWeight: FontWeight.w900,
                  fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 31,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    final double screenWidth = MediaQuery.sizeOf(context).width;
    final bool wideSideMenu = screenWidth >= 980;
    final bool narrowToolbar = screenWidth < 760;

    final bool isPharmacist =
        _currentDoctor.specialty == 'دەرمانساز' ||
        _currentDoctor.specialty2 == 'دەرمانساز';

    final primaryPatients = _bookedPatientsList.where((p) {
      final isSecond =
          p['is_second_location'] == true ||
          p['isSecondLocation'] == true ||
          (p['location']?.toString().contains('دووەم') ?? false);
      return !isSecond;
    }).toList();

    final secondLocationPatients = _bookedPatientsList.where((p) {
      return p['is_second_location'] == true ||
          p['isSecondLocation'] == true ||
          (p['location']?.toString().contains('دووەم') ?? false);
    }).toList();

    final locationPatients = _selectedLocationTab == 0
        ? primaryPatients
        : secondLocationPatients;

    final displayedPatients = _selectedDayFilter == 'هەموو ڕۆژەکان'
        ? locationPatients
        : locationPatients.where((p) {
            return _bookingDayName(p) == _selectedDayFilter;
          }).toList();

    final int pendingCount = _bookedPatientsList
        .where((b) => _requestStatus(b) == 'pending')
        .length;
    final int locationPendingCount = locationPatients
        .where((b) => _requestStatus(b) == 'pending')
        .length;
    final int locationCompletedCount = locationPatients
        .where((b) => _requestStatus(b) == 'completed')
        .length;

    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: _renmaSurface,
        drawer: wideSideMenu
            ? null
            : Drawer(
                child: SafeArea(child: _buildDoctorSideMenu(isPharmacist)),
              ),
        appBar: AppBar(
          backgroundColor: const Color(0xFF079447),
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          elevation: 2,
          toolbarHeight: narrowToolbar ? 70 : 82,
          automaticallyImplyLeading: !wideSideMenu,
          titleSpacing: narrowToolbar ? 4 : 16,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: _renmaBrandIcon(narrowToolbar ? 30 : 36),
              ),
              if (screenWidth >= 420) ...[
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Renma Health',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 19,
                          letterSpacing: 0.2,
                        ),
                      ),
                      if (!narrowToolbar)
                        Text(
                          _tr(
                            'سیستەمی بەڕێوەبردنی نۆرینگە',
                            'نظام إدارة العيادة',
                            'Clinic Management System',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.82),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (narrowToolbar)
              SizedBox(
                width: (screenWidth - 64).clamp(180.0, 700.0),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [

            Visibility(
              visible: false,
              child: IconButton(
                tooltip: _tr('بەڕێوەبردنی سکرتێرەکان', 'إدارة السكرتارية',
                    'Manage secretaries'),
                onPressed: _showSecretaryManagement,
                icon: const Icon(Icons.support_agent_rounded,
                    color: Colors.white),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildDoctorLanguageButton(),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarAdsButton(compact: narrowToolbar),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.history_rounded,
                  label: _tr('مێژوو', 'السجل', 'History'),
                  tooltip: _tr('گەڕان لە مێژووی نۆرەکان',
                      'البحث في سجل المواعيد', 'Search appointment history'),
                  compact: narrowToolbar,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RenmaDoctorAppointmentHistoryScreen(
                        doctorId: _currentDoctor.id,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.event_note_rounded,
                  label: _tr('داواکاری', 'الطلبات', 'Requests'),
                  tooltip: _tr('داواکارییەکانی نۆرە', 'طلبات المواعيد',
                      'Appointment requests'),
                  compact: narrowToolbar,
                  badgeCount: pendingCount,
                  onTap: _openAppointmentRequests,
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: isPharmacist
                      ? Icons.local_pharmacy_rounded
                      : Icons.notifications_rounded,
                  label: isPharmacist
                      ? _tr('ڕەچەتەکان', 'الوصفات', 'Rx')
                      : _tr('دەرمانساز', 'الصيدلي', 'Pharmacy'),
                  tooltip: isPharmacist
                      ? _tr('ڕاچێتەکانی دەرمانخانە', 'وصفات الصيدلية',
                          'Pharmacy prescriptions')
                      : _tr('ئاگادارییەکانی دەرمانساز', 'تنبيهات الصيدلي',
                          'Pharmacist notifications'),
                  compact: narrowToolbar,
                  iconColor: const Color(0xFF6A1B9A),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PharmacyWorkflowScreen(
                          currentName: _currentDoctor.fullName,
                          isPharmacist: isPharmacist,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: _buildTopBarPill(
                  icon: Icons.chat_rounded,
                  label: _tr('چاتی پیشەیی', 'الدردشة المهنية', 'Pro Chat'),
                  tooltip: _tr('چاتی پیشەیی RENMA', 'دردشة RENMA المهنية',
                      'RENMA professional chat'),
                  compact: narrowToolbar,
                  iconColor: _renmaNavyLight,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const RenmaProfessionalChatScreen(),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.refresh_rounded,
                  label: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                  tooltip: _tr('نوێکردنەوەی نۆرەکان', 'تحديث المواعيد',
                      'Refresh appointments'),
                  compact: true,
                  onTap: () {
                    _loadBookedPatientsForThisDoctor();
                    unawaited(_loadRenmaAdvertisements());
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
          
                    ],
                  ),
                ),
              )
            else ...[

            Visibility(
              visible: false,
              child: IconButton(
                tooltip: _tr('بەڕێوەبردنی سکرتێرەکان', 'إدارة السكرتارية',
                    'Manage secretaries'),
                onPressed: _showSecretaryManagement,
                icon: const Icon(Icons.support_agent_rounded,
                    color: Colors.white),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildDoctorLanguageButton(),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarAdsButton(compact: narrowToolbar),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.history_rounded,
                  label: _tr('مێژوو', 'السجل', 'History'),
                  tooltip: _tr('گەڕان لە مێژووی نۆرەکان',
                      'البحث في سجل المواعيد', 'Search appointment history'),
                  compact: narrowToolbar,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => RenmaDoctorAppointmentHistoryScreen(
                        doctorId: _currentDoctor.id,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.event_note_rounded,
                  label: _tr('داواکاری', 'الطلبات', 'Requests'),
                  tooltip: _tr('داواکارییەکانی نۆرە', 'طلبات المواعيد',
                      'Appointment requests'),
                  compact: narrowToolbar,
                  badgeCount: pendingCount,
                  onTap: _openAppointmentRequests,
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: isPharmacist
                      ? Icons.local_pharmacy_rounded
                      : Icons.notifications_rounded,
                  label: isPharmacist
                      ? _tr('ڕەچەتەکان', 'الوصفات', 'Rx')
                      : _tr('دەرمانساز', 'الصيدلي', 'Pharmacy'),
                  tooltip: isPharmacist
                      ? _tr('ڕاچێتەکانی دەرمانخانە', 'وصفات الصيدلية',
                          'Pharmacy prescriptions')
                      : _tr('ئاگادارییەکانی دەرمانساز', 'تنبيهات الصيدلي',
                          'Pharmacist notifications'),
                  compact: narrowToolbar,
                  iconColor: const Color(0xFF6A1B9A),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PharmacyWorkflowScreen(
                          currentName: _currentDoctor.fullName,
                          isPharmacist: isPharmacist,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: _buildTopBarPill(
                  icon: Icons.chat_rounded,
                  label: _tr('چاتی پیشەیی', 'الدردشة المهنية', 'Pro Chat'),
                  tooltip: _tr('چاتی پیشەیی RENMA', 'دردشة RENMA المهنية',
                      'RENMA professional chat'),
                  compact: narrowToolbar,
                  iconColor: _renmaNavyLight,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const RenmaProfessionalChatScreen(),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildTopBarPill(
                  icon: Icons.refresh_rounded,
                  label: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                  tooltip: _tr('نوێکردنەوەی نۆرەکان', 'تحديث المواعيد',
                      'Refresh appointments'),
                  compact: true,
                  onTap: () {
                    _loadBookedPatientsForThisDoctor();
                    unawaited(_loadRenmaAdvertisements());
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
          
            ],],
        ),
        body: Row(
          children: [
            if (wideSideMenu)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeInOut,
                width: _isSideMenuOpen ? (screenWidth >= 1450 ? 320 : 284) : 0,
                clipBehavior: Clip.hardEdge,
                decoration: const BoxDecoration(),
                child: OverflowBox(
                  alignment: AlignmentDirectional.topStart,
                  minWidth: screenWidth >= 1450 ? 320 : 284,
                  maxWidth: screenWidth >= 1450 ? 320 : 284,
                  child: _buildDoctorSideMenu(isPharmacist),
                ),
              ),
            if (wideSideMenu)
              Center(
                child: Tooltip(
                  message: _isSideMenuOpen
                      ? _tr('شاردنەوەی مینیو', 'إخفاء القائمة', 'Hide menu')
                      : _tr('کردنەوەی مینیو', 'إظهار القائمة', 'Show menu'),
                  child: Material(
                    color: Colors.white,
                    elevation: 3,
                    shadowColor: const Color(0x33071F73),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      onTap: () =>
                          setState(() => _isSideMenuOpen = !_isSideMenuOpen),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 24,
                        height: 68,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _renmaNavy, width: 1.5),
                        ),
                        child: Icon(
                          languageController.textDirection == TextDirection.rtl
                              ? (_isSideMenuOpen
                                  ? Icons.chevron_right_rounded
                                  : Icons.chevron_left_rounded)
                              : (_isSideMenuOpen
                                  ? Icons.chevron_left_rounded
                                  : Icons.chevron_right_rounded),
                          color: _renmaNavy,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _showDentalChartSection ? RenmaDentalChartPanel(doctorId: _currentDoctor.id) : _showDentalInstallmentsSection ? RenmaDentalInstallmentsPanel(doctorId: _currentDoctor.id) : _showTicketsSection ? ((_currentDoctor.specialty.contains('\u062f\u062f\u0627\u0646') || _currentDoctor.specialty2.contains('\u062f\u062f\u0627\u0646') || _currentDoctor.specialty.toLowerCase().contains('dent')) ? RenmaDentalFinanceExpensesPanel(doctorId: _currentDoctor.id) : RenmaClinicTicketsPanel(
                        doctorId: _currentDoctor.id,
                        doctorName: _currentDoctor.fullName,
                        doctorSpecialty:
                            _displaySpecialty(_currentDoctor.specialty),
                        doctorCity: _displayPlace(_currentDoctor.city),
                        doctorAddress: _currentDoctor.locationAddress,
                        isDoctor: true,
                        bookings: _bookedPatientsList,
                      )) : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ١. شریتی سەرەوەی زانیاری نۆرینگە (هاوشێوەی شریتی LIVE لە دەرمانخانە)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: _renmaNavy, width: 1.5),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A071F73),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.dashboard_rounded,
                                color: _renmaNavy,
                                size: 24,
                              ),
                              const SizedBox(width: 9),
                              Flexible(
                                child: Text(
                                  '${_currentDoctor.fullName} — ${_selectedLocationTab == 0 ? _tr('شوێنی یەکەم', 'الموقع الأول', 'First location') : _tr('شوێنی دووەم', 'الموقع الثاني', 'Second location')}',
                                  style: const TextStyle(
                                    color: _renmaNavy,
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w900,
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
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (_currentDoctor.providerCode.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF1FF),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _renmaNavy.withValues(alpha: 0.4),
                                    ),
                                  ),
                                  child: Text(
                                    'RENMA: ${_currentDoctor.providerCode}',
                                    style: const TextStyle(
                                      color: _renmaNavy,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE6F7EE),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: _renmaGreen.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Text(
                                  _tr('LIVE • چالاک', 'LIVE • نشط',
                                      'LIVE • Active'),
                                  style: const TextStyle(
                                    color: _renmaGreen,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              FilledButton.icon(
                                onPressed: () {
                                  final allAds = [
                                    ..._renmaDoctorAdvertisements,
                                    ..._renmaLiveAdvertisements,
                                  ];
                                  if (allAds.isNotEmpty) {
                                    _handleRenmaAdAction(allAds.first);
                                  } else if (_currentDoctor.phone.trim().isNotEmpty) {
                                    _openRenmaAdExternalUrl('tel:${_currentDoctor.phone.trim()}');
                                  } else {
                                    _showDoctorMyAdsDialog();
                                  }
                                },
                                icon: const Icon(Icons.call_rounded, size: 17),
                                label: Text(
                                  _tr('پەیوەندیکردن', 'اتصال هاتفي', 'Call now'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                    fontFamilyFallback: [
                                      'Noto Sans Arabic',
                                      'Tahoma',
                                      'Arial',
                                    ],
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _renmaNavyLight,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                                onPressed: () {
                                  _loadBookedPatientsForThisDoctor();
                                  unawaited(_loadRenmaAdvertisements());
                                },
                                icon: const Icon(
                                  Icons.refresh_rounded,
                                  color: _renmaNavy,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ٢. چوار کارتی ئاماری گرادیێنتی شین (ڕێک وەک دەرمانخانە)
                    LayoutBuilder(
                      builder: (context, kpiConstraints) {
                        final kpiCards = [
                          _buildDoctorKpiCard(
                            icon: Icons.people_alt_rounded,
                            title: _tr('کۆی نۆرەکان', 'إجمالي المواعيد',
                                'Total appointments'),
                            value: '${locationPatients.length}',
                            onTap: () => setState(
                                () => _selectedDayFilter = 'هەموو ڕۆژەکان'),
                          ),
                          _buildDoctorKpiCard(
                            icon: Icons.pending_actions_rounded,
                            title: _tr('داواکارییە نوێیەکان',
                                'الطلبات الجديدة', 'New requests'),
                            value: '$locationPendingCount',
                            onTap: _openAppointmentRequests,
                          ),
                          _buildDoctorKpiCard(
                            icon: Icons.verified_rounded,
                            title: _tr('پشکنراوەکان', 'تم فحصهم', 'Examined'),
                            value: '$locationCompletedCount',
                            valueColor: _renmaMintText,
                          ),
                          _buildDoctorKpiCard(
                            icon: Icons.today_rounded,
                            title: _selectedDayFilter == 'هەموو ڕۆژەکان'
                                ? _tr('نۆرە پیشاندراوەکان', 'المواعيد المعروضة',
                                    'Displayed')
                                : _tr(
                                    'نۆرەکانی ${_displayDay(_selectedDayFilter)}',
                                    'مواعيد ${_displayDay(_selectedDayFilter)}',
                                    _displayDay(_selectedDayFilter),
                                  ),
                            value: '${displayedPatients.length}',
                          ),
                        ];

                        if (kpiConstraints.maxWidth >= 860) {
                          return Row(
                            children: [
                              for (int i = 0; i < kpiCards.length; i++) ...[
                                if (i > 0) const SizedBox(width: 12),
                                Expanded(child: kpiCards[i]),
                              ],
                            ],
                          );
                        }
                        return Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: kpiCards[0]),
                                const SizedBox(width: 10),
                                Expanded(child: kpiCards[1]),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(child: kpiCards[2]),
                                const SizedBox(width: 10),
                                Expanded(child: kpiCards[3]),
                              ],
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 16),

                    const RenmaDoctorSecretaryRequestsBanner(),
                    const SizedBox(height: 14),

                    // ٤. پانێڵی ڕۆژەکانی هەفتە لەناو چوارچێوەی سپی بە بۆردی شین
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _renmaNavy, width: 1.5),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0A071F73),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.date_range_rounded,
                                    color: _renmaNavy,
                                    size: 24,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    _tr('ڕۆژەکانی هەفتە', 'أيام الأسبوع',
                                        'Days of the week'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 18,
                                      color: _renmaInk,
                                      fontFamilyFallback: [
                                        'Noto Sans Arabic',
                                        'Tahoma',
                                        'Arial',
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              OutlinedButton.icon(
                                onPressed: () => setState(() =>
                                    _selectedDayFilter = 'هەموو ڕۆژەکان'),
                                icon: const Icon(Icons.view_agenda_outlined,
                                    size: 17),
                                label: Text(
                                  _tr('بینینی هەموو', 'عرض الكل', 'View all'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _renmaNavy,
                                  side: const BorderSide(
                                      color: _renmaNavy, width: 1.3),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, dayConstraints) {
                              if (dayConstraints.maxWidth >= 680) {
                                return Row(
                                  children: [
                                    for (int i = 0; i < _weekDays.length; i++) ...[
                                      if (i > 0) const SizedBox(width: 8),
                                      Expanded(
                                        child: _buildDayBox(
                                          dayName: _weekDays[i],
                                          patientCount: locationPatients
                                              .where((p) =>
                                                  _bookingDayName(p) ==
                                                  _weekDays[i])
                                              .length,
                                          isSelected:
                                              _selectedDayFilter == _weekDays[i],
                                          margin: EdgeInsets.zero,
                                          onTap: () => setState(
                                            () =>
                                                _selectedDayFilter = _weekDays[i],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                );
                              }
                              return SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                child: Row(
                                  children: [
                                    ..._weekDays.map((day) {
                                      final count = locationPatients
                                          .where((p) => _bookingDayName(p) == day)
                                          .length;

                                      return _buildDayBox(
                                        dayName: day,
                                        patientCount: count,
                                        isSelected: _selectedDayFilter == day,
                                        width: 132,
                                        onTap: () => setState(
                                          () => _selectedDayFilter = day,
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ٥. پانێڵی سڕەی نەخۆشەکان لەناو چوارچێوەی سپی بە بۆردی شینی تۆخ
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: _renmaNavy, width: 1.5),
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
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.format_list_numbered_rounded,
                                      color: _renmaNavy,
                                      size: 24,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        _selectedDayFilter == 'هەموو ڕۆژەکان'
                                            ? _tr(
                                                'سڕەی هەموو نەخۆشەکان',
                                                'قائمة جميع المرضى',
                                                'All patients',
                                              )
                                            : _tr(
                                                'سڕەی نەخۆشەکانی ${_displayDay(_selectedDayFilter)}',
                                                'قائمة مرضى ${_displayDay(_selectedDayFilter)}',
                                                'Patients for ${_displayDay(_selectedDayFilter)}',
                                              ),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w900,
                                          color: _renmaInk,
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
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [_renmaNavyLight, _renmaNavy],
                                    begin: Alignment.centerRight,
                                    end: Alignment.centerLeft,
                                  ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  _tr(
                                    '${displayedPatients.length} نۆرە',
                                    '${displayedPatients.length} موعد',
                                    '${displayedPatients.length} appointments',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Divider(height: 1, color: _renmaBorder),
                          const SizedBox(height: 14),
                          if (displayedPatients.isEmpty)
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(28),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8FAFE),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _renmaBorder,
                                  width: 1.4,
                                ),
                              ),
                              child: Center(
                                child: Column(
                                  children: [
                                    const Icon(
                                      Icons.event_busy_rounded,
                                      size: 44,
                                      color: _renmaNavy,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      _selectedDayFilter == 'هەموو ڕۆژەکان'
                                          ? _tr(
                                              'هیچ نەخۆشێک نۆرەی تۆمار نەکردووە.',
                                              'لا توجد مواعيد مسجلة لأي مريض.',
                                              'No patients have registered an appointment.',
                                            )
                                          : _tr(
                                              'هیچ نۆرەیەک بۆ ڕۆژی ${_displayDay(_selectedDayFilter)} نییە.',
                                              'لا توجد مواعيد ليوم ${_displayDay(_selectedDayFilter)}.',
                                              'No appointments for ${_displayDay(_selectedDayFilter)}.',
                                            ),
                                      style: const TextStyle(
                                        color: _renmaNavy,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          else
                            ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: displayedPatients.length,
                              itemBuilder: (context, index) {
                                final booking = displayedPatients[index];
                                final bookingId =
                                    (booking['id'] ?? '').toString();
                                final queueNumber =
                                    booking['queue_number'] ?? index + 1;
                                final patientAge =
                                    booking['patient_age']?.toString() ?? '';
                                final appointmentDay =
                                    booking['appointment_date'] ?? '';
                                final isCompleted =
                                    booking['status'] == 'completed';
                                final canExamine = isCompleted ||
                                    booking['status'] == 'confirmed' ||
                                    booking['status'] == 'booked';
                                final isSelected =
                                    _selectedPatientBookingId == bookingId;

                                if (MediaQuery.sizeOf(context).width < 700) {
                                  return _buildMobilePatientCard(
                                      booking, index);
                                }

                                final Color cardBorderColor = isCompleted
                                    ? _renmaGreen
                                    : (isSelected
                                        ? _renmaNavyLight
                                        : _renmaNavy);
                                final Color cardBgColor = isCompleted
                                    ? const Color(0xFFF1FBF5)
                                    : (isSelected
                                        ? const Color(0xFFEFF5FF)
                                        : Colors.white);
                                final Color nameColor =
                                    isCompleted ? _renmaGreen : _renmaInk;

                                return InkWell(
                                  onTap: () => setState(() =>
                                      _selectedPatientBookingId = bookingId),
                                  borderRadius: BorderRadius.circular(18),
                                  child: Container(
                                    margin: const EdgeInsets.only(bottom: 14),
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: cardBgColor,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(
                                        color: cardBorderColor,
                                        width: isSelected ? 2.2 : 1.5,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x0A071F73),
                                          blurRadius: 8,
                                          offset: Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Container(
                                              width: 48,
                                              height: 48,
                                              decoration: BoxDecoration(
                                                gradient: isCompleted
                                                    ? null
                                                    : const LinearGradient(
                                                        colors: [
                                                          _renmaNavyLight,
                                                          _renmaNavy
                                                        ],
                                                        begin:
                                                            Alignment.topRight,
                                                        end:
                                                            Alignment.bottomLeft,
                                                      ),
                                                color: isCompleted
                                                    ? _renmaGreen
                                                    : null,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Center(
                                                child: isCompleted
                                                    ? const Icon(
                                                        Icons.check_rounded,
                                                        color: Colors.white,
                                                        size: 26,
                                                      )
                                                    : Text(
                                                        '#$queueNumber',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          fontSize: 17,
                                                        ),
                                                      ),
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Row(
                                                    children: [
                                                      Flexible(
                                                        child: Text(
                                                          booking['patient_name'] ??
                                                              booking[
                                                                  'patientName'] ??
                                                              _tr(
                                                                  'نەخۆش',
                                                                  'مريض',
                                                                  'Patient'),
                                                          style: TextStyle(
                                                            fontWeight:
                                                                FontWeight.w900,
                                                            fontSize: 18,
                                                            color: nameColor,
                                                            fontFamilyFallback:
                                                                const [
                                                              'Noto Sans Arabic',
                                                              'Tahoma',
                                                              'Arial',
                                                            ],
                                                          ),
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 8),
                                                      if (isCompleted)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 10,
                                                            vertical: 3,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFFE6F7EE),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        8),
                                                            border: Border.all(
                                                              color: _renmaGreen
                                                                  .withValues(
                                                                      alpha:
                                                                          0.4),
                                                            ),
                                                          ),
                                                          child: Text(
                                                            _tr(
                                                                'پشکنرا ✓',
                                                                'تم الفحص ✓',
                                                                'Examined ✓'),
                                                            style:
                                                                const TextStyle(
                                                              color:
                                                                  _renmaGreen,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w900,
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                        )
                                                      else if (isSelected &&
                                                          canExamine)
                                                        Container(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 10,
                                                            vertical: 3,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: const Color(
                                                                0xFFEAF1FF),
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        8),
                                                          ),
                                                          child: Text(
                                                            _tr(
                                                              'لەژێر پشکنیندایە 🩺',
                                                              'قيد الفحص 🩺',
                                                              'Under examination 🩺',
                                                            ),
                                                            style:
                                                                const TextStyle(
                                                              color: _renmaNavy,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w900,
                                                              fontSize: 12,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Row(
                                                    children: [
                                                      if (patientAge
                                                          .isNotEmpty) ...[
                                                        Text(
                                                          _tr(
                                                            'تەمەن: $patientAge ساڵ',
                                                            'العمر: $patientAge سنة',
                                                            'Age: $patientAge years',
                                                          ),
                                                          style:
                                                              const TextStyle(
                                                            fontSize: 14,
                                                            color:
                                                                Colors.black87,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 8),
                                                        const Text('•',
                                                            style: TextStyle(
                                                                color: Colors
                                                                    .grey)),
                                                        const SizedBox(
                                                            width: 8),
                                                      ],
                                                      Text(
                                                        booking['patient_phone'] ??
                                                            booking[
                                                                'patientPhone'] ??
                                                            '',
                                                        style: const TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                          color: _renmaNavy,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Wrap(
                                              spacing: 8,
                                              children: [
                                                OutlinedButton.icon(
                                                  onPressed: () =>
                                                      _showDoctorNotesDialog(
                                                          booking),
                                                  icon: const Icon(
                                                      Icons.note_add_rounded,
                                                      size: 17),
                                                  label: Text(
                                                    _tr('تێبینی', 'ملاحظات',
                                                        'Notes'),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    foregroundColor: _renmaNavy,
                                                    side: const BorderSide(
                                                      color: _renmaNavy,
                                                      width: 1.5,
                                                    ),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 12,
                                                      vertical: 12,
                                                    ),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                    ),
                                                  ),
                                                ),
                                                ElevatedButton.icon(
                                                  onPressed: canExamine
                                                      ? () =>
                                                          _showPatientCodeDialog(
                                                              booking)
                                                      : null,
                                                  icon: Icon(
                                                    isCompleted
                                                        ? Icons
                                                            .lock_open_rounded
                                                        : Icons.vpn_key_rounded,
                                                    size: 17,
                                                  ),
                                                  label: Text(
                                                    isCompleted
                                                        ? _tr(
                                                            'سەردانەوە',
                                                            'زيارة أخرى',
                                                            'Revisit')
                                                        : _tr('پشکنین', 'فحص',
                                                            'Examine'),
                                                    style: const TextStyle(
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      fontSize: 13.5,
                                                    ),
                                                  ),
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor: isCompleted
                                                        ? _renmaGreen
                                                        : _renmaNavy,
                                                    foregroundColor:
                                                        Colors.white,
                                                    elevation: 0,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 14,
                                                      vertical: 12,
                                                    ),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              12),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        const Divider(
                                            height: 1, color: _renmaBorder),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 12,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            if (appointmentDay.isNotEmpty)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFFEAF1FF),
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: _renmaNavy
                                                        .withValues(alpha: 0.35),
                                                  ),
                                                ),
                                                child: Text(
                                                  _tr(
                                                    'بەروار: $appointmentDay',
                                                    'التاريخ: $appointmentDay',
                                                    'Date: $appointmentDay',
                                                  ),
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.w900,
                                                    color: _renmaNavy,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                        _buildAppointmentResponse(booking),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Keep the same header controls; move them below the profile on narrow screens.
class _ResponsiveDoctorHeader extends StatelessWidget {
  const _ResponsiveDoctorHeader({
    required this.profileChildren,
    required this.actions,
  });

  final List<Widget> profileChildren;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 840) {
          return Row(
            children: [
              ...profileChildren,
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                actions[i],
              ],
            ],
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: profileChildren,
            ),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ],
          ],
        );
      },
    );
  }
}

// Decorative-only wave: draws beneath content; does not intercept taps.
// Keep the original RENMA gradient and the profile photo unchanged.
class _RenmaHeaderWavePainter extends CustomPainter {
  const _RenmaHeaderWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final w = size.width;
    final h = size.height;

    final boundary = Path()
      ..moveTo(0, h * 0.68)
      ..cubicTo(w * 0.11, h * 0.54, w * 0.18, h * 0.70,
          w * 0.27, h * 0.48)
      ..cubicTo(w * 0.35, h * 0.30, w * 0.40, h * 0.12,
          w * 0.47, 0);

    final shadedRegion = Path.from(boundary)
      ..lineTo(0, 0)
      ..close();
    canvas.drawPath(
      shadedRegion,
      Paint()..color = const Color(0xFF012F4A).withValues(alpha: 0.19),
    );

    canvas.drawPath(
      boundary,
      Paint()
        ..color = const Color(0xFF6CBCD8).withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      boundary,
      Paint()
        ..color = const Color(0xFF43B0DA).withValues(alpha: 0.56)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RenmaHeaderWavePainter oldDelegate) => false;
}


// Display-only advertising carousel for RENMA Web/PWA.
// Swiping works in RTL and LTR using Flutter's PageView.
class _RenmaDoctorAdCarousel extends StatefulWidget {
  const _RenmaDoctorAdCarousel({
    super.key,
    required this.media,
    required this.height,
    required this.emptyLabel,
    required this.emptyHelpText,
    required this.sponsoredLabel,
    required this.viewsLabel,
    required this.locationBuilder,
    required this.ctaLabelBuilder,
    required this.ctaIconBuilder,
    this.onAdViewed,
    this.onAdActionTap,
  });

  final List<_RenmaAdMedia> media;
  final double height;
  final String emptyLabel;
  final String emptyHelpText;
  final String sponsoredLabel;
  final String viewsLabel;
  final String Function(_RenmaAdMedia) locationBuilder;
  final String Function(String) ctaLabelBuilder;
  final IconData Function(String) ctaIconBuilder;
  final ValueChanged<_RenmaAdMedia>? onAdViewed;
  final ValueChanged<_RenmaAdMedia>? onAdActionTap;

  @override
  State<_RenmaDoctorAdCarousel> createState() => _RenmaDoctorAdCarouselState();
}

class _RenmaDoctorAdCarouselState extends State<_RenmaDoctorAdCarousel> {
  final PageController _controller = PageController();
  int _activePage = 0;

  @override
  void initState() {
    super.initState();
    _notifyVisibleAd();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _notifyVisibleAd() {
    if (widget.media.isEmpty) return;
    final idx = _activePage.clamp(0, widget.media.length - 1);
    final ad = widget.media[idx];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onAdViewed?.call(ad);
    });
  }

  @override
  void didUpdateWidget(covariant _RenmaDoctorAdCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_activePage >= widget.media.length) {
      _activePage = 0;
      if (_controller.hasClients) _controller.jumpToPage(0);
    }
    _notifyVisibleAd();
  }

  Widget _buildSponsoredCard(_RenmaAdMedia item, int index, int total) {
    final hasCta = item.ctaType != 'none' ||
        item.contactPhone.isNotEmpty ||
        item.clinicAddress.isNotEmpty ||
        item.description.isNotEmpty;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFBCE3F7), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: const Color(0xFFF4F9FD),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: const Color(0xFF065F46),
                  child: Icon(
                    item.authorRole == 'doctor'
                        ? Icons.medical_services_rounded
                        : Icons.campaign_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          item.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF065F46),
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            fontFamilyFallback: [
                              'Noto Sans Arabic',
                              'Tahoma',
                              'Arial',
                            ],
                          ),
                        ),
                      ),
                      if (item.isVerified) ...[
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.verified_rounded,
                          size: 15,
                          color: Color(0xFF079447),
                        ),
                      ],
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3F2FD),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          widget.sponsoredLabel,
                          style: const TextStyle(
                            color: Color(0xFF005B8F),
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.location_on_outlined,
                      size: 13,
                      color: Color(0xFF536B82),
                    ),
                    const SizedBox(width: 2),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 115),
                      child: Text(
                        widget.locationBuilder(item),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF536B82),
                          fontSize: 10.5,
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
                  _RenmaWebAdVideo(
                    key: ValueKey('renma-ad-video-${item.source}-$index'),
                    source: item.source,
                    active: index == _activePage,
                  )
                else
                  InkWell(
                    onTap: () => widget.onAdActionTap?.call(item),
                    child: item.isAssetImage
                        ? Image.asset(
                            item.source,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) =>
                                const _RenmaAdMediaError(),
                          )
                        : Image.network(
                            item.source,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) =>
                                const _RenmaAdMediaError(),
                          ),
                  ),
                if (total > 1)
                  PositionedDirectional(
                    bottom: 8,
                    start: 10,
                    end: 10,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: List.generate(total, (dotIndex) {
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 170),
                              margin: const EdgeInsets.symmetric(horizontal: 3),
                              width: dotIndex == _activePage ? 16 : 6,
                              height: 6,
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
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => widget.onAdActionTap?.call(item),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.title.isNotEmpty)
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF065F46),
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                              fontFamilyFallback: [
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
                            style: const TextStyle(
                              color: Color(0xFF536579),
                              fontSize: 11.5,
                            ),
                          )
                        else
                          Text(
                            '${item.viewsCount} ${widget.viewsLabel}',
                            maxLines: 1,
                            style: const TextStyle(
                              color: Color(0xFF687A8D),
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (hasCta) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => widget.onAdActionTap?.call(item),
                    icon: Icon(widget.ctaIconBuilder(item.ctaType), size: 15),
                    label: Text(
                      widget.ctaLabelBuilder(item.ctaType),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF079447),
                      foregroundColor: Colors.white,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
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
    final items = widget.media;
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF0C527A).withValues(alpha: 0.84),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: const Color(0xFF98DFFF), width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.perm_media_outlined,
                color: Colors.white, size: 35),
            const SizedBox(height: 8),
            Text(
              widget.emptyLabel,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              widget.emptyHelpText,
              maxLines: 3,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFD7EFFF),
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: widget.height,
      child: PageView.builder(
        controller: _controller,
        itemCount: items.length,
        onPageChanged: (index) {
          setState(() => _activePage = index);
          _notifyVisibleAd();
        },
        itemBuilder: (context, index) =>
            _buildSponsoredCard(items[index], index, items.length),
      ),
    );
  }
}

class _RenmaAdMediaError extends StatelessWidget {
  const _RenmaAdMediaError();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0A3957),
      alignment: Alignment.center,
      child: const Icon(Icons.broken_image_outlined,
          color: Colors.white70, size: 36),
    );
  }
}

// An HTML5 video element is already supported by the existing Flutter Web
// target, without changing pubspec.yaml or adding SQL. Swiping remains under
// Flutter's PageView; tap the video to play/pause with audio muted by default.
class _RenmaWebAdVideo extends StatefulWidget {
  const _RenmaWebAdVideo({
    super.key,
    required this.source,
    required this.active,
  });

  final String source;
  final bool active;

  @override
  State<_RenmaWebAdVideo> createState() => _RenmaWebAdVideoState();
}

class _RenmaWebAdVideoState extends State<_RenmaWebAdVideo> {
  static int _serial = 0;
  late final String _viewType;
  late final html.VideoElement _video;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _viewType = 'renma-ad-video-view-${_serial++}';
    _video = html.VideoElement()
      ..src = widget.source
      ..autoplay = false
      ..loop = true
      ..muted = true
      ..controls = false
      ..preload = 'metadata';
    _video.setAttribute('playsinline', 'true');
    _video.style
      ..height = '100%'
      ..width = '100%'
      ..objectFit = 'contain'
      ..backgroundColor = '#062D48'
      ..pointerEvents = 'none';
    ui_web.platformViewRegistry.registerViewFactory(
      _viewType, (int viewId) => _video,
    );
  }

  @override
  void didUpdateWidget(covariant _RenmaWebAdVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && oldWidget.active) {
      _video.pause();
      _playing = false;
    }
  }

  void _togglePlayback() {
    if (!widget.active) return;
    if (_playing) {
      _video.pause();
      setState(() => _playing = false);
    } else {
      // Play only after the viewer taps; no unexpected sound on mobile.
      unawaited(_video.play().catchError((Object error) {
        if (mounted) setState(() => _playing = false);
      }));
      setState(() => _playing = true);
    }
  }

  @override
  void dispose() {
    _video.pause();
    _video.src = '';
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        HtmlElementView(
          viewType: _viewType,
          hitTestBehavior: PlatformViewHitTestBehavior.transparent,
        ),
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _togglePlayback,
            child: Center(
              child: AnimatedOpacity(
                opacity: _playing ? 0 : 1,
                duration: const Duration(milliseconds: 180),
                child: const CircleAvatar(
                  radius: 25,
                  backgroundColor: Color(0xAA000000),
                  child: Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 34),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}



