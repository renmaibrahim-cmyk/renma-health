// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// ignore: avoid_web_libraries_in_flutter
import 'dart:js' as js;
import 'renma_specialties.dart';
import 'renma_language.dart';
import 'medical_records_screen.dart';
import 'renma_patient_archive_section.dart';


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
    // Overnight shift: minutes >= 1440 mean the following calendar day.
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
    // RENMA UI ADD-ON: one-minute start precision for a ten-minute visit.
    // A start is offered only if the entire 10-minute visit fits inside
    // the doctor's work window. The server keeps its 10-minute overlap guard.
    for (var minute = start; minute + 10 <= end; minute++) {
      output.putIfAbsent(minute, () => _AppointmentTimeSlot(minute, label(minute)));
    }
  }
  final slots = output.values.toList()..sort((a, b) => a.minutes.compareTo(b.minutes));
  return slots;
}

class BookAppointmentScreen extends StatefulWidget {
  const BookAppointmentScreen({super.key});

  @override
  State<BookAppointmentScreen> createState() => _BookAppointmentScreenState();
}

class _BookAppointmentScreenState extends State<BookAppointmentScreen> {
  static const Color navyDark = Color(0xFF060D1A);
  static const Color doctorBlue = Color(0xFF0077B6);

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

  // RENMA ADD-ON: format a canonical 24-hour slot for patients in KU/AR/EN.
  // Stored times stay canonical; AM/PM must come from the doctor's explicit schedule.
  String _renmaPatientTimeLabel(int minute, {bool withPeriod = true}) {
    final hour = (minute ~/ 60) % 24;
    final value = hour % 12 == 0 ? 12 : hour % 12;
    final mm = (minute % 60).toString().padLeft(2, '0');
    if (!withPeriod) return '$value:$mm';
    final part = hour < 12
        ? _tr('بەیانی', 'صباحًا', 'AM')
        : hour < 15
            ? _tr('نیوەڕۆ', 'ظهرًا', 'PM')
            : hour < 19
                ? _tr('ئێوارە', 'مساءً', 'PM')
                : _tr('شەو', 'مساءً', 'PM');
    return '$value:$mm $part';
  }

  String _renmaPatientWorkingHours(
    List<_AppointmentTimeSlot> slots, String fallback,
  ) {
    if (slots.isEmpty) return fallback;
    final spans = <String>[];
    var first = slots.first.minutes;
    var previous = first;
    for (final slot in slots.skip(1)) {
      if (slot.minutes != previous + 1) {
        spans.add('${_renmaPatientTimeLabel(first)} – '
          '${_renmaPatientTimeLabel(previous + 10)}');
        first = slot.minutes;
      }
      previous = slot.minutes;
    }
    spans.add('${_renmaPatientTimeLabel(first)} – '
      '${_renmaPatientTimeLabel(previous + 10)}'
      '${previous + 10 >= 24 * 60 ? _tr(' (ڕۆژی دواتر)', ' (اليوم التالي)', ' (next day)') : ''}');
    return spans.join(' / ');
  }

  String _renmaPatientStoredTimeLabel(String source) {
    final value = source.trim();
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value);
    if (m == null) return source;
    final hh = int.tryParse(m.group(1)!);
    final mm = int.tryParse(m.group(2)!);
    if (hh == null || mm == null || hh > 23 || mm > 59) return source;
    return _renmaPatientTimeLabel(hh * 60 + mm);
  }

  String _displayDay(String value) {
    final language = RenmaLanguageScope.read(context).language;
    if (language == RenmaAppLanguage.ku) return value;

    const ar = <String, String>{
      'شەممە': 'السبت',
      'یەکشەممە': 'الأحد',
      'دووشەممە': 'الاثنين',
      'سێشەممە': 'الثلاثاء',
      'چوارشەممە': 'الأربعاء',
      'پێنجشەممە': 'الخميس',
      'هەینی': 'الجمعة',
    };

    const en = <String, String>{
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
    };

    return language == RenmaAppLanguage.ar
        ? (ar[value] ?? value)
        : (en[value] ?? value);
  }

  String _displaySimpleValue(String value) {
    switch (value) {
      case 'دیارینەکراو':
        return _tr('دیارینەکراو', 'غير محدد', 'Not specified');
      case 'بە پێی نۆرە':
        return _tr('بە پێی نۆرە', 'حسب الموعد', 'According to appointment');
      default:
        return value;
    }
  }

  final Map<String, List<String>> _cityDistricts = {
    'هەولێر': ['ناوەندی هەولێر', 'سۆران', 'ڕواندز', 'شەقڵاوە', 'کۆیە', 'خەبات', 'مێرگەسۆر'],
    'سلێمانی': ['ناوەندی سلێمانی', 'ڕانیە', 'قەڵادزێ', 'دەربەندیخان', 'کەلار', 'چەمچەماڵ', 'دوکان'],
    'دهۆک': ['ناوەندی دهۆک', 'زاخۆ', 'ئامێدی', 'شێخان', 'ئاکرێ', 'بەردەڕەش', 'سێمێل'],
    'کەرکووک': ['ناوەندی کەرکووک', 'حەویجە', 'داقووق', 'دوبز'],
    'هەڵەبجە': ['ناوەندی هەڵەبجە', 'شارەزوور', 'پێنجوێن', 'سەیدسادق', 'خورماڵ'],
  };

  final List<String> _specialties = renmaSpecialties;

  final List<String> _weekDays = [
    'شەممە',
    'یەکشەممە',
    'دووشەممە',
    'سێشەممە',
    'چوارشەممە',
    'پێنجشەممە',
    'هەینی',
  ];

  String? _selectedCity;
  String? _selectedDistrict;
  String? _selectedSpecialty;

  List<Map<String, dynamic>> _allRegisteredDoctors = [];
  Map<String, dynamic>? _selectedDoctor;

  // RENMA PHOTO ADD-ON: signed URLs to a doctor's published profile photo.
  // No private certificates or unrelated storage objects are used.
  final Map<String, String> _renmaDoctorPhotoUrls = {};
  final Set<String> _renmaDoctorPhotoLookups = {};

  String patientName = '';
  String patientPhone = '';
  String patientAge = '';
  String patientHealthId = '';

  List<Map<String, dynamic>> _activePatientBookings = [];

  @override
  void initState() {
    super.initState();
    _loadActivePatientInfo();
    _loadAllRegisteredDoctors();
    _loadCurrentPatientActiveBookings();
  }

  // Track bookings dismissed from the Quick Booking banner only.
  // Dismissing here hides the top card on this screen without deleting from Patient Account Archive.
  String _dismissedBannerKey() {
    final norm = patientPhone.replaceAll(RegExp(r'[^0-9+]'), '').trim();
    return 'renma_dismissed_quick_bookings_$norm';
  }

  Set<String> _readDismissedBannerIds() {
    if (!kIsWeb || patientPhone.trim().isEmpty) return <String>{};
    try {
      final raw = html.window.localStorage[_dismissedBannerKey()];
      if (raw == null || raw.isEmpty) return <String>{};
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => e.toString()).toSet();
      }
    } catch (_) {}
    return <String>{};
  }

  void _markBannerBookingDismissed(String bookingId) {
    if (!kIsWeb || bookingId.isEmpty || patientPhone.trim().isEmpty) return;
    try {
      final ids = _readDismissedBannerIds()..add(bookingId);
      html.window.localStorage[_dismissedBannerKey()] = jsonEncode(ids.toList());
    } catch (_) {}
  }

  // Only the doctor's published profile photo is shown here. The dedicated
  // database view exposes professional profile fields; no private certificates.
  Future<void> _renmaLoadDoctorPhotoUrl(String doctorId) async {
    if (doctorId.isEmpty || _renmaDoctorPhotoLookups.contains(doctorId)) return;
    _renmaDoctorPhotoLookups.add(doctorId);
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) return;
      final record = await client
          .from('renma_patient_doctor_public_profiles')
          .select('photo_path')
          .eq('doctor_id', doctorId)
          .maybeSingle();
      final path = (record?['photo_path'] ?? '').toString().trim();
      if (path.isEmpty) return;
      final url = await client.storage
          .from('renma-doctor-profiles')
          .createSignedUrl(path, 3600);
      if (mounted) setState(() => _renmaDoctorPhotoUrls[doctorId] = url);
    } catch (e) {
      // A missing photo or missing read policy never blocks booking.
      debugPrint('RENMA: patient doctor photo unavailable: $e');
    }
  }

  Widget _renmaDoctorPortrait(String doctorId, {double diameter = 120}) {
    final url = _renmaDoctorPhotoUrls[doctorId];
    final placeholder = Container(
      color: const Color(0xFFE8F1F7),
      alignment: Alignment.center,
      child: Icon(Icons.person_rounded, size: diameter * 0.57,
          color: const Color(0xFF034167)),
    );
    return Container(
      width: diameter,
      height: diameter,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFF4C542), width: 3),
      ),
      child: ClipOval(
        child: url == null
            ? placeholder
            : Image.network(url, fit: BoxFit.cover,
                width: diameter, height: diameter,
                errorBuilder: (_, __, ___) => placeholder),
      ),
    );
  }

  void _renmaOpenReadOnlyDoctorProfile(Map<String, dynamic> doctor) {
    final id = (doctor['doctorId'] ?? doctor['id'] ?? '').toString();
    final displayed = <String, dynamic>{...doctor};
    displayed['specialty'] =
        _displaySpecialty((doctor['specialty'] ?? '').toString());
    displayed['specialty2'] =
        _displaySpecialty((doctor['specialty2'] ?? '').toString());
    displayed['city'] = _displayPlace((doctor['city'] ?? '').toString());
    displayed['district'] = _displayPlace((doctor['district'] ?? '').toString());
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _RenmaPatientDoctorReadOnlyProfile(
        doctor: displayed,
        initialPhotoUrl: _renmaDoctorPhotoUrls[id],
      ),
    ));
  }

  Map<String, dynamic> _renmaDoctorForExistingBooking(
      Map<String, dynamic> booking) {
    final id = (booking['doctor_id'] ?? '').toString();
    for (final doctor in _allRegisteredDoctors) {
      if ((doctor['doctorId'] ?? doctor['id'] ?? '').toString() == id) {
        return doctor;
      }
    }
    // Show the already recorded doctor info if the doctor list hasn't loaded.
    return <String, dynamic>{
      'doctorId': id,
      'fullName': (booking['doctorName'] ?? '').toString(),
      'specialty': (booking['specialty'] ?? '').toString(),
      'specialty2': (booking['specialty2'] ?? '').toString(),
      'locationAddress': (booking['location'] ?? '').toString(),
      'phone': (booking['doctorPhone'] ?? '').toString(),
    };
  }

  // Explicitly confirm the doctor's identity BEFORE the existing date/time
  // booking dialog opens. The original booking RPC and validations are untouched.
  Future<void> _renmaConfirmDoctorIdentity(Map<String, dynamic> doctor) async {
    final id = (doctor['doctorId'] ?? doctor['id'] ?? '').toString();

    // RENMA PATIENT HOURS REFRESH: The doctor list was loaded when this screen
    // opened, and can contain OLD working minutes after the doctor saves.
    // Read this doctor's CURRENT database row immediately before opening the
    // existing confirmation/booking dialogs. Keep the same Map instance so
    // Flutter's selected DropdownMenuItem identity remains unchanged.
    try {
      if (id.isEmpty) throw StateError('Missing doctor ID');
      final latest = await Supabase.instance.client
          .from('doctors')
          .select()
          .eq('id', id)
          .maybeSingle();
      if (latest == null) throw StateError('Doctor is not available');
      if (!mounted) return;
      setState(() {
        doctor['fullName'] = (latest['name'] ?? '').toString();
        doctor['specialty'] = (latest['specialty'] ?? '').toString();
        doctor['specialty2'] = (latest['specialty2'] ?? '').toString();
        doctor['sittingHours'] = (latest['sitting_hours'] ?? '').toString();
        doctor['sittingDays'] = (latest['sitting_days'] ?? '').toString();
        doctor['city'] = (latest['city'] ?? '').toString();
        doctor['district'] = (latest['district'] ?? '').toString();
        doctor['locationAddress'] = (latest['clinic_address'] ?? '').toString();
        doctor['phone'] = (latest['phone'] ?? '').toString();
        doctor['latitude'] = latest['latitude'];
        doctor['longitude'] = latest['longitude'];
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _selectedDoctor = null);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: Colors.redAccent,
        content: Text(_tr(
          'نەتوانرا نوێترین کاتژمێری دکتۆر بهێنرێت؛ تکایە دووبارە هەوڵ بدەرەوە.',
          'تعذر تحميل أحدث ساعات الطبيب؛ يرجى المحاولة مرة أخرى.',
          'Could not load the doctor’s latest working hours. Please try again.',
        )),
      ));
      debugPrint('RENMA: latest doctor hours query failed: $e');
      return;
    }

    await _renmaLoadDoctorPhotoUrl(id);
    if (!mounted) return;
    final name = (doctor['fullName'] ?? '').toString();
    final specialty = _displaySpecialty((doctor['specialty'] ?? '').toString());
    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(_tr('پشتڕاستکردنەوەی پزیشک',
              'تأكيد هوية الطبيب', 'Confirm your doctor'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w800,
                  color: navyDark, fontSize: 18)),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _renmaDoctorPortrait(id, diameter: 132),
                const SizedBox(height: 12),
                Text(name, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20,
                        fontWeight: FontWeight.w900, color: navyDark)),
                const SizedBox(height: 5),
                Text(specialty, textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 15,
                        fontWeight: FontWeight.w700, color: doctorBlue)),
                const SizedBox(height: 11),
                OutlinedButton.icon(
                  onPressed: () => _renmaOpenReadOnlyDoctorProfile(doctor),
                  icon: const Icon(Icons.info_outline_rounded),
                  label: Text(_tr('بینینی پرۆفایلی دکتۆر',
                      'عرض الملف الشخصي للطبيب', 'View doctor profile')),
                ),
                const SizedBox(height: 14),
                Text(_tr(
                  'ئایا ئەمە دکتۆر $name، پسپۆڕی $specialty ـە کە تۆ دەتەوێت نۆرەی بۆ بگریت؟',
                  'هل هذا هو الطبيب $name، اختصاص $specialty، الذي تريد حجز موعد لديه؟',
                  'Is this Dr. $name ($specialty), whom you want to book an appointment with?'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(_tr('نەخێر', 'لا', 'No')),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(_tr('بەڵێ، ئەم دکتۆرەیە',
                  'نعم، هذا الطبيب', 'Yes, this doctor')),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (approved == true) {
      _showBookingConfirmationDialog(doctor);
    } else {
      setState(() => _selectedDoctor = null);
    }
  }

  void _loadActivePatientInfo() {
    if (kIsWeb) {
      try {
        final rawUser = html.window.localStorage['renma_active_user'];
        if (rawUser != null && rawUser.isNotEmpty) {
          final uData = jsonDecode(rawUser);
          setState(() {
            patientName = uData['fullName'] ?? 'نەخۆشی بەڕێز';
            patientPhone = uData['phone'] ?? '';
            patientAge = uData['age']?.toString() ?? '';
            patientHealthId = uData['healthId'] ?? '';
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _loadCurrentPatientActiveBookings() async {
    if (patientPhone.trim().isEmpty) return;

    try {
      final response = await Supabase.instance.client
          .from('appointments')
          .select(
            '*, doctors(id, name, phone, specialty, specialty2, sitting_hours, '
            'clinic_address, city, district, latitude, longitude)',
          )
          .eq('patient_phone', patientPhone.trim())
          .inFilter('status', ['pending', 'booked', 'confirmed'])
          .order('created_at', ascending: false);

      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      const int twentyFourHoursMs = 24 * 60 * 60 * 1000;
      final dismissedIds = _readDismissedBannerIds();
      final List<Map<String, dynamic>> active = [];

      for (final rawItem in response) {
        final item = Map<String, dynamic>.from(rawItem);
        final String createdAtStr =
            (item['created_at'] ?? DateTime.now().toIso8601String()).toString();
        final int bookingTime =
            DateTime.parse(createdAtStr).millisecondsSinceEpoch;
        final int difference = nowMs - bookingTime;

        final doctorData = item['doctors'] is Map
            ? Map<String, dynamic>.from(item['doctors'])
            : <String, dynamic>{};

        item['doctorName'] = (doctorData['name'] ?? 'پزیشک').toString();
        item['doctor_name'] = item['doctorName'];
        item['doctorPhone'] = (doctorData['phone'] ?? '').toString();
        item['specialty'] = (doctorData['specialty'] ?? '').toString();
        item['specialty2'] = (doctorData['specialty2'] ?? '').toString();

        final savedBookingSpecialty =
            (item['booking_specialty'] ?? '').toString().trim();
        item['bookingSpecialty'] = savedBookingSpecialty.isNotEmpty
            ? savedBookingSpecialty
            : (doctorData['specialty'] ?? '').toString();
        item['appointmentDay'] = item['appointment_date'];
        item['sittingHours'] =
            (item['appointment_time'] ?? doctorData['sitting_hours'] ?? 'دیارینەکراو')
                .toString();
        item['location'] = item['location'] ?? 'بە پێی نۆرە';
        item['timestamp'] = bookingTime;
        item['latitude'] = doctorData['latitude'];
        item['longitude'] = doctorData['longitude'];

        // Always keep a copy in the Patient Account Archive
        RenmaPatientArchiveStore.saveToArchive(patientPhone, item);

        // If dismissed from Quick Booking banner, hide only here (remains in archive)
        final itemId = (item['id'] ?? '').toString();
        if (itemId.isNotEmpty && dismissedIds.contains(itemId)) {
          continue;
        }

        // RENMA ADD-ON: a visit booked for next month must remain visible
        // after the original 24-hour display window has passed.
        final visitDate = DateTime.tryParse(
          (item['appointment_date'] ?? '').toString().trim());
        final today = DateTime.now();
        final startOfToday = DateTime(today.year, today.month, today.day);
        final isFutureVisit = visitDate != null && !visitDate.isBefore(startOfToday);
        if (!isFutureVisit && (difference < 0 || difference >= twentyFourHoursMs)) {
          continue;
        }

        active.add(item);
      }

      if (!mounted) return;
      setState(() {
        _activePatientBookings = active;
      });
      // Photos are optional; an unavailable photo cannot hide an appointment.
      for (final booking in active) {
        final id = (booking['doctor_id'] ?? '').toString();
        if (id.isNotEmpty) await _renmaLoadDoctorPhotoUrl(id);
      }
    } catch (e) {
      debugPrint('کێشە لە هێنانی نۆرە چالاکەکان: $e');
    }
  }

  void _cancelPatientBooking(Map<String, dynamic> booking) {
    final doctorName = (booking['doctorName'] ?? 'پزیشک').toString();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            _tr(
              'لابردنی سڕە لەم شاشەیە',
              'إزالة الموعد من هذه الشاشة',
              'Remove from this screen',
            ),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.redAccent,
            ),
          ),
          content: Text(
            _tr(
              'ئایا دڵنیایت دەتەوێت کارتی سڕەکەت لای ($doctorName) تەنها لەم شاشەیە لابەریت؟ (لەناو ئەکاونتی نەخۆش بە ئەرشیف دەمێنێتەوە)',
              'هل أنت متأكد من إزالة بطاقة موعدك لدى ($doctorName) من هذه الشاشة فقط؟ (ستبقى محفوظة في أرشيف حساب المريض)',
              'Remove the appointment card with ($doctorName) from this screen only? (It will remain saved in your Patient Account Archive)',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_tr('پاشگەزبوونەوە', 'تراجع', 'Back')),
            ),
            ElevatedButton(
              onPressed: () {
                // Always archive before hiding from this screen
                RenmaPatientArchiveStore.saveToArchive(patientPhone, booking);

                final bookingId = booking['id']?.toString() ?? '';
                if (bookingId.isNotEmpty) {
                  _markBannerBookingDismissed(bookingId);
                }

                if (!mounted) return;
                setState(() {
                  _activePatientBookings.removeWhere(
                    (item) => item['id']?.toString() == bookingId,
                  );
                  _selectedDoctor = null;
                });

                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }

                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      _tr(
                        'تەنها لەم شاشەیە لابرا؛ لەناو ئەکاونتی نەخۆش بە ئەرشیف ماوەتەوە ✓',
                        'تمت الإزالة من هذه الشاشة فقط؛ وبقيت في أرشيف حساب المريض ✓',
                        'Removed from this screen only; kept in Patient Account Archive ✓',
                      ),
                    ),
                    backgroundColor: const Color(0xFF071F73),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: Text(_tr('بەڵێ، لێرە ڕەشی بکەرەوە', 'نعم، احذفها من هنا', 'Yes, remove here')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveBookingCard(Map<String, dynamic> booking) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.green.shade400, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _tr(
                    booking['status'] == 'pending' ? 'چاوەڕوانی وەڵامی دکتۆر ⏳' : 'سڕەی چالاکی تۆ 🎫',
                    booking['status'] == 'pending' ? 'بانتظار رد الطبيب ⏳' : 'موعدك النشط 🎫',
                    booking['status'] == 'pending' ? 'Waiting for the doctor ⏳' : 'Your active appointment 🎫',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: Colors.green,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _cancelPatientBooking(booking),
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: Text(_tr('ڕەشکردنەوە', 'إلغاء', 'Remove')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(child: _renmaDoctorPortrait(
              (booking['doctor_id'] ?? '').toString(), diameter: 94)),
          Center(child: TextButton.icon(
            onPressed: () => _renmaOpenReadOnlyDoctorProfile(
                _renmaDoctorForExistingBooking(booking)),
            icon: const Icon(Icons.person_search_outlined),
            label: Text(_tr('بینینی پرۆفایلی دکتۆر',
                'عرض ملف الطبيب', 'View doctor profile')),
          )),
          const SizedBox(height: 8),
          Text(
            '🩺 ${_tr('دکتۆر', 'الطبيب', 'Doctor')}: '
            '${booking['doctorName']} '
            '(${_displaySpecialty((booking['specialty'] ?? '').toString())})',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Text(
            '📅 ${_tr('بەروار', 'التاريخ', 'Date')}: '
            '${booking['appointmentDay'] ?? ''}',
          ),
          Text(
            '🕒 ${_tr('کات', 'الوقت', 'Time')}: '
            '${_renmaPatientStoredTimeLabel(_displaySimpleValue((booking['sittingHours'] ?? '').toString()))}',
          ),
          Text(
            '📍 ${_tr('شوێن', 'الموقع', 'Location')}: '
            '${_displaySimpleValue((booking['location'] ?? '').toString())}',
          ),
          const SizedBox(height: 10),
          InkWell(
            onTap: () {
              _openMapDirection(
                booking['latitude'],
                booking['longitude'],
                booking['location']?.toString() ?? '',
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: doctorBlue,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.navigation_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _tr(
                        'ڕێنمایی شوێنی دکتۆر لەسەر نەخشە (Google Maps ↗)',
                        'الاتجاه إلى موقع الطبيب على الخريطة (Google Maps ↗)',
                        'Directions to doctor location (Google Maps ↗)',
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  int? _parseBookingAge(String raw) {
    var value = raw.trim();
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      value = value.replaceAll(eastern[i], '$i').replaceAll(persian[i], '$i');
    }
    if (value.isEmpty) return null;
    if (!RegExp(r'^\d+$').hasMatch(value)) {
      throw FormatException(_tr('تەمەن بە ژمارەی تەواو بنووسە.', 'أدخل العمر كعدد صحيح.', 'Enter age as a whole number.'));
    }
    final age = int.tryParse(value);
    if (age == null || age > 2147483647) {
      throw FormatException(_tr('ژمارەی تەمەن دروست نییە.', 'قيمة العمر غير صالحة.', 'Invalid age value.'));
    }
    return age;
  }

  String _norm(dynamic val) {
    if (val == null) return '';
    return val
        .toString()
        .trim()
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('ة', 'ە')
        .replaceAll('‌', '')
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  Future<void> _loadAllRegisteredDoctors() async {
    try {
      final response = await Supabase.instance.client
          .from('doctors')
          .select()
          .order('name');

      final List<Map<String, dynamic>> all = [];
      final Set<String> seenIds = {};

      for (final rawItem in response) {
        final m = Map<String, dynamic>.from(rawItem);
        final id = (m['id'] ?? '').toString().trim();
        final name = (m['name'] ?? '').toString().trim();
        final specialty1 = (m['specialty'] ?? '').toString().trim();
        final specialty2 = (m['specialty2'] ?? '').toString().trim();

        if (id.isEmpty || name.isEmpty || seenIds.contains(id)) {
          continue;
        }
        seenIds.add(id);

        all.add({
          'id': id,
          'doctorId': id,
          'profileId': (m['profile_id'] ?? '').toString(),
          'fullName': name,
          'providerCode': (m['provider_code'] ?? '').toString(),
          'specialty': specialty1,
          'specialty2': specialty2,
          'city': (m['city'] ?? '').toString(),
          'district': (m['district'] ?? '').toString(),
          'locationAddress': (m['clinic_address'] ?? '').toString(),
          'sittingDays': (m['sitting_days'] ?? '').toString(),
          'sittingHours': (m['sitting_hours'] ?? '').toString(),
          'phone': (m['phone'] ?? '').toString(),
          'latitude': m['latitude'],
          'longitude': m['longitude'],
        });
      }

      if (!mounted) return;
      setState(() {
        _allRegisteredDoctors = all;
        _selectedDoctor = null;
      });

      debugPrint('RENMA: ${all.length} دکتۆر لە Supabase هێنران.');
    } catch (e) {
      debugPrint('کێشە لە هێنانی دکتۆرەکان: $e');

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${_tr('کێشە لە هێنانی لیستی دکتۆرەکان', 'خطأ في جلب قائمة الأطباء', 'Error loading doctor list')}: $e',
          ),
          backgroundColor: Colors.redAccent,
        ),
      );
    }
  }

  List<Map<String, dynamic>> _getFilteredDoctors() {
    return _allRegisteredDoctors.where((doc) {
      final docCity = _norm(doc['city']);
      final docDistrict = _norm(doc['district']);
      final docSpec1 = _norm(doc['specialty']);
      final docSpec2 = _norm(doc['specialty2']);

      final selCity = _selectedCity != null ? _norm(_selectedCity!) : '';
      final selDistrict = _selectedDistrict != null ? _norm(_selectedDistrict!) : '';
      final selSpec = _selectedSpecialty != null ? _norm(_selectedSpecialty!) : '';

      bool matchesCity = selCity.isEmpty || docCity == selCity;
      bool matchesDistrict = selDistrict.isEmpty || docDistrict == selDistrict;

      bool matchesSpecialty = true;
      if (selSpec.isNotEmpty) {
        final specialtyWords = selSpec.split(' ');
        bool hasMatch = false;
        for (final word in specialtyWords) {
          if (word.length > 1 && (docSpec1.contains(word) || docSpec2.contains(word))) {
            hasMatch = true;
            break;
          }
        }
        matchesSpecialty = hasMatch || docSpec1.contains(selSpec) || selSpec.contains(docSpec1) ||
            (docSpec2.isNotEmpty && (docSpec2.contains(selSpec) || selSpec.contains(docSpec2)));
      }

      return matchesCity && matchesDistrict && matchesSpecialty;
    }).toList();
  }

  String _normalizeDoctorName(dynamic value) {
    return _norm(value).toLowerCase();
  }

  String _normalizeDoctorPhone(dynamic value) {
    var phone = (value ?? '').toString();
    const localDigits = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < localDigits.length; i++) {
      phone = phone.replaceAll(localDigits[i], (i % 10).toString());
    }
    phone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone.startsWith('00964') && phone.length == 15) {
      phone = phone.substring(5);
    } else if (phone.startsWith('964') && phone.length == 13) {
      phone = phone.substring(3);
    }
    if (phone.startsWith('0') && phone.length == 11) {
      phone = phone.substring(1);
    }
    if (phone.length == 10 && phone.startsWith('7')) {
      return '964$phone';
    }
    return phone;
  }

  bool _sameBookingDoctor(
    Map<String, dynamic> booking,
    Map<String, dynamic> selectedDoctor,
  ) {
    final joined = booking['doctors'] is Map
        ? Map<String, dynamic>.from(booking['doctors'])
        : <String, dynamic>{};
    final bookedId = (booking['doctor_id'] ?? joined['id'] ?? '')
        .toString().trim();
    final selectedId = (selectedDoctor['doctorId'] ?? selectedDoctor['id'] ?? '')
        .toString().trim();
    // A stable ID still identifies the same doctor after a name/phone edit.
    if (bookedId.isNotEmpty && selectedId.isNotEmpty && bookedId == selectedId) {
      return true;
    }
    final bookedName = _normalizeDoctorName(
      joined['name'] ?? booking['doctorName'],
    );
    final selectedName = _normalizeDoctorName(
      selectedDoctor['fullName'] ?? selectedDoctor['name'],
    );
    final bookedPhone = _normalizeDoctorPhone(
      joined['phone'] ?? booking['doctorPhone'],
    );
    final selectedPhone = _normalizeDoctorPhone(selectedDoctor['phone']);
    // Match the entire name AND phone; never match a specialty or name alone.
    return bookedName.isNotEmpty && selectedName.isNotEmpty &&
        bookedPhone.isNotEmpty && selectedPhone.isNotEmpty &&
        bookedName == selectedName && bookedPhone == selectedPhone;
  }

  Map<String, dynamic>? _checkIfDoctorBlockedBy24Hours(
    Map<String, dynamic> selectedDoctor,
  ) {
    for (final booking in _activePatientBookings) {
      if (!_sameBookingDoctor(booking, selectedDoctor)) {
        continue;
      }

      final int nowMs = DateTime.now().millisecondsSinceEpoch;
      final int bookingTime = booking['timestamp'] ?? nowMs;
      const int twentyFourHoursMs = 24 * 60 * 60 * 1000;
      final int difference = nowMs - bookingTime;

      if (difference >= 0 && difference < twentyFourHoursMs) {
        final int remainingMs = twentyFourHoursMs - difference;
        return {
          'doctorName': booking['doctorName'] ?? 'پزیشک',
          'remainingHours': remainingMs ~/ (1000 * 60 * 60),
          'remainingMinutes':
              (remainingMs % (1000 * 60 * 60)) ~/ (1000 * 60),
        };
      }
    }

    return null;
  }

  void _show24HourBlockDialog(Map<String, dynamic> blockInfo) {
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Text(
            _tr(
              'ئاگاداری: سڕەگرتن سنووردارە',
              'تنبيه: حجز الموعد مقيّد',
              'Notice: appointment booking is limited',
            ),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.redAccent,
            ),
          ),
          content: Text(
            _tr(
              'تۆ لە ٢٤ کاتژمێری ڕابردوودا لای دکتۆر '
              '(${blockInfo['doctorName']}) نۆرەت گرتووە. '
              'تا تەواوبوونی ٢٤ کاتژمێر ناتوانیت لای هەمان دکتۆر نۆرەی دووەم بگریت، '
              'مەگەر نۆرەکەی پێشوو ڕەش بکەیتەوە. '
              'دەتوانیت لای دکتۆرێکی تر، تەنانەت بە هەمان پسپۆڕی، نۆرە بگریت.',
              'لقد حجزت موعداً لدى الطبيب (${blockInfo['doctorName']}) خلال آخر ٢٤ ساعة. '
              'لا يمكنك الحجز لدى الطبيب نفسه مرة ثانية قبل مرور ٢٤ ساعة، '
              'إلا إذا ألغيت الموعد السابق. '
              'يمكنك الحجز لدى طبيب آخر، حتى في الاختصاص نفسه.',
              'You booked with Dr ${blockInfo['doctorName']} within the last 24 hours. '
              'You cannot book with the same doctor again until 24 hours have passed, '
              'unless you cancel the previous appointment. '
              'You may book another doctor, including one with the same specialty.',
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                setState(() => _selectedDoctor = null);
                Navigator.pop(ctx);
              },
              child: Text(_tr('تێگەیشتم', 'فهمت', 'Got it')),
            ),
          ],
        ),
      ),
    );
  }

  void _showBookingConfirmationDialog(Map<String, dynamic> doctor) {
    final docId = (doctor['doctorId'] ?? doctor['id'] ?? '').toString();
    // RENMA UI ADD-ON: minute-precise starts, 10-minute visit duration.
    // The patient can book any future visit time inside the doctor's shift.
    final now = DateTime.now();
    DateTime selectedDate = DateTime(now.year, now.month, now.day);
    final writtenHours = (doctor['sittingHours'] ?? '').toString();
    final timeSlots = _appointmentTimeSlots(writtenHours);
    // Match the patient's time display to the doctor's chosen clock format.
    final doctorUses24HourClock = !RegExp(
      r'a\.?\s*m\.?|p\.?\s*m\.?|بەیانی|پێش نیوەڕۆ|دوای نیوەڕۆ|ئێوارە|شەو|صباح|مساء',
      caseSensitive: false,
    ).hasMatch(writtenHours);
    String visitTimeLabel(int minute, {bool withPeriod = true}) {
      if (!doctorUses24HourClock) {
        return _renmaPatientTimeLabel(minute, withPeriod: withPeriod);
      }
      final hour = ((minute ~/ 60) % 24).toString().padLeft(2, '0');
      final mm = (minute % 60).toString().padLeft(2, '0');
      return '$hour:$mm';
    }
    // While an overnight clinic is still open after midnight, allow the
    // previous day's shift to be selected for today's early-morning visits.
    final afterMidnightMinutes = timeSlots.where((slot) => slot.minutes >= 24 * 60)
        .map((slot) => slot.minutes - 24 * 60).toList();
    if (afterMidnightMinutes.isNotEmpty &&
        now.hour * 60 + now.minute <= afterMidnightMinutes.last) {
      selectedDate = selectedDate.subtract(const Duration(days: 1));
    }
    final doctorHours = timeSlots.map((slot) => slot.minutes ~/ 60).toSet().toList()..sort();
    int chosenHour = doctorHours.isEmpty ? 0 : doctorHours.first;
    _AppointmentTimeSlot? selectedTime;
    bool isSaving = false;
    bool availabilityStarted = false;
    bool availabilityLoading = true;
    bool availabilityLoaded = false;
    String? availabilityError;
    Set<int> occupiedMinutes = <int>{};
    int availabilityRequest = 0;

    String isoDate(DateTime date) =>
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';

    Future<void> refreshAvailability(
      BuildContext dialogContext,
      StateSetter update,
      DateTime date,
    ) async {
      final request = ++availabilityRequest;
      if (!dialogContext.mounted) return;
      update(() {
        availabilityLoading = true;
        availabilityLoaded = false;
        availabilityError = null;
        occupiedMinutes = <int>{};
        selectedTime = null;
      });
      try {
        // Server returns minutes only, never another patient's private data.
        // A shift crossing midnight has slots on TWO actual dates.
        // Fetch both dates so the same physical time is never offered twice.
        final needsNextDay = timeSlots.any((slot) => slot.minutes >= 24 * 60);
        final queried = await Future.wait([
          Supabase.instance.client.rpc('renma_patient_busy_slots',
            params: {'p_doctor_id': docId, 'p_date': isoDate(date)}),
          if (needsNextDay) Supabase.instance.client.rpc('renma_patient_busy_slots',
            params: {'p_doctor_id': docId,
              'p_date': isoDate(date.add(const Duration(days: 1)))}),
        ]);
        final taken = <int>{};
        for (var day = 0; day < queried.length; day++) {
          final response = queried[day];
          if (response is! List) throw StateError('Invalid availability response');
          for (final value in response) {
            if (value is! Map) continue;
            final minute = int.tryParse((value['slot_minutes'] ?? '').toString());
            if (minute != null) taken.add(minute + day * 24 * 60);
          }
        }
        if (!dialogContext.mounted || request != availabilityRequest) return;
        update(() {
          occupiedMinutes = taken;
          availabilityLoading = false;
          availabilityLoaded = true;
        });
      } catch (e) {
        if (!dialogContext.mounted || request != availabilityRequest) return;
        update(() {
          availabilityLoading = false;
          availabilityLoaded = false;
          availabilityError = e.toString();
        });
      }
    }

    Future<void> showTakenSlotWarning(BuildContext dialogContext) async {
      if (!dialogContext.mounted) return;
      await showDialog<void>(
        context: dialogContext,
        builder: (warningContext) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            title: Text(_tr('ئەم کاتە گیراوە', 'هذا الوقت محجوز', 'This time is taken')),
            content: Text(_tr(
              'نەخۆشی بەڕێز، ئەم کاتەی تۆ هەڵتبژاردووە نەخۆشێکی تر لە نۆرەیە. تکایە کاتێکی تر هەڵبژێرە.',
              'عزيزي المريض، هذا الوقت محجوز لمريض آخر. يرجى اختيار وقت آخر.',
              'Dear patient, another patient has booked this time. Please choose another time.',
            )),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(warningContext),
                child: Text(_tr('تێگەیشتم', 'حسناً', 'OK')),
              ),
            ],
          ),
        ),
      );
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          if (!availabilityStarted) {
            availabilityStarted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) {
                refreshAvailability(ctx, setDialogState, selectedDate);
              }
            });
          }
          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(
                    Icons.assignment_turned_in_rounded,
                    color: doctorBlue,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _tr(
                      'دڵنیابوونەوە و خەزنکردنی نۆرە',
                      'تأكيد وحفظ الموعد',
                      'Confirm and save appointment',
                    ),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: navyDark,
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
                        'تکایە دڵنیا ببەوە لە زانیارییەکانت پێش خەزنکردن:',
                        'يرجى التأكد من معلوماتك قبل حفظ الموعد:',
                        'Please review your information before saving:',
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F7FA),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: doctorBlue.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '👤 ${_tr('ناوی نەخۆش', 'اسم المريض', 'Patient name')}: $patientName',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: navyDark,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '📞 ${_tr('مۆبایل', 'الهاتف', 'Phone')}: $patientPhone',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '🎂 ${_tr('تەمەن', 'العمر', 'Age')}: '
                            '${patientAge.isNotEmpty ? patientAge : '-'} '
                            '${_tr('ساڵ', 'سنة', 'years')}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                          const Divider(height: 16),
                          Text(
                            '🩺 ${_tr('دکتۆر', 'الطبيب', 'Doctor')}: ${doctor['fullName']}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                              color: doctorBlue,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '🏥 ${_tr('پسپۆڕی', 'الاختصاص', 'Specialty')}: '
                            '${_displaySpecialty((doctor['specialty'] ?? '').toString())}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '📍 ${_tr('ناونیشان', 'العنوان', 'Address')}: '
                            '${_displayPlace((doctor['city'] ?? '').toString())} - '
                            '${_displayPlace((doctor['district'] ?? '').toString())} '
                            '(${doctor['locationAddress']})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _tr(
                        'ڕۆژی سەردان هەڵبژێرە:',
                        'اختر يوم الزيارة:',
                        'Choose visit day:',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // RENMA DISPLAY ONLY: seven Kurdish-labeled days; the
                    // existing calendar remains available for any future date.
                    // Both choices use the same existing availability refresh.
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(7, (offset) {
                        final today = DateTime.now();
                        final todayDate = DateTime(today.year, today.month, today.day);
                        final showCurrentWeek = !selectedDate.isBefore(todayDate) &&
                          selectedDate.isBefore(todayDate.add(const Duration(days: 7)));
                        final start = showCurrentWeek ? todayDate : selectedDate;
                        final date = start.add(Duration(days: offset));
                        final selected = date.year == selectedDate.year &&
                          date.month == selectedDate.month &&
                          date.day == selectedDate.day;
                        final dayName = _displayDay(
                          _weekDays[(date.weekday + 1) % 7]);
                        final shortDate =
                          '${date.day.toString().padLeft(2, '0')}/'
                          '${date.month.toString().padLeft(2, '0')}';
                        return OutlinedButton(
                          onPressed: isSaving ? null : () async {
                            setDialogState(() => selectedDate = date);
                            await refreshAvailability(ctx, setDialogState, date);
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: selected
                                ? const Color(0xFFD7F1EC) : Colors.white,
                            foregroundColor: navyDark,
                            side: BorderSide(
                              color: selected
                                  ? const Color(0xFF008E80)
                                  : const Color(0xFFDDE3EA)),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 9),
                            visualDensity: VisualDensity.compact,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(dayName, style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w700)),
                              Text(shortDate, style: const TextStyle(
                                fontSize: 11)),
                            ],
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 7),
                    // The original date picker is unchanged.
                    OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_month_rounded),
                      label: Text(
                        '${_displayDay(_weekDays[(selectedDate.weekday + 1) % 7])} — ${isoDate(selectedDate)}',
                      ),
                      onPressed: isSaving ? null : () async {
                        final clock = DateTime.now();
                        final today = DateTime(clock.year, clock.month, clock.day);
                        final firstShiftDate = (afterMidnightMinutes.isNotEmpty &&
                            clock.hour * 60 + clock.minute <= afterMidnightMinutes.last)
                            ? today.subtract(const Duration(days: 1)) : today;
                        final date = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDate.isBefore(firstShiftDate) ? firstShiftDate : selectedDate,
                          firstDate: firstShiftDate,
                          // Flutter needs a lastDate; this is not a 7-day limit.
                          lastDate: DateTime(today.year + 100, 12, 31),
                          helpText: _tr('ڕۆژی سەردان', 'تاريخ الزيارة', 'Visit date'),
                          cancelText: _tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'),
                          confirmText: _tr('هەڵبژاردن', 'اختيار', 'Select'),
                        );
                        if (date != null && ctx.mounted) {
                          setDialogState(() => selectedDate = date);
                          await refreshAvailability(ctx, setDialogState, date);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F7FA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(children: [
                        const Icon(Icons.access_time_rounded, color: doctorBlue),
                        const SizedBox(width: 10),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_tr('کاتی کارکردنی دکتۆر', 'ساعات عمل الطبيب', 'Doctor working hours'),
                              style: const TextStyle(color: doctorBlue, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text(writtenHours.isEmpty
                              ? _tr('دیارینەکراو', 'غير محدد', 'Not specified')
                              : doctorUses24HourClock ? writtenHours
                                : _renmaPatientWorkingHours(timeSlots, writtenHours)),
                              if ((doctor['sittingDays'] ?? '').toString().trim().isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  '${_tr('ڕۆژەکانی دەوام', 'أيام الدوام', 'Working days')}: '
                                  '${doctor['sittingDays']}',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                          ],
                        )),
                      ]),
                    ),
                    if (timeSlots.any((slot) => slot.minutes >= 24 * 60)) ...[
                      const SizedBox(height: 5),
                      Text(_tr(
                        'دەوامەکە دوای نیوەشەو بەردەوامە. کاتەکانی دوای نیوەشەو بە مێژووی ڕۆژی دواتر تۆمار دەکرێن.',
                        'الدوام يمتد بعد منتصف الليل. مواعيد ما بعد منتصف الليل تُسجّل بتاريخ اليوم التالي.',
                        'This shift crosses midnight; after-midnight appointments are dated the next day.'),
                        style: const TextStyle(fontSize: 11, color: Colors.deepOrange)),
                    ],
                    const SizedBox(height: 14),
                    Text(_tr('کاتی سەردان هەڵبژێرە', 'اختر وقت الزيارة', 'Choose visit time'),
                      style: const TextStyle(fontWeight: FontWeight.bold, color: navyDark)),
                    const SizedBox(height: 4),
                    Text(_tr('بە وردیی یەک خولەک (ماوەی نۆرە: ١٠ خولەک)',
                      'بدقة دقيقة واحدة (مدة الموعد: ١٠ دقائق)',
                      'Choose the minute (10-minute visit)'),
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    const SizedBox(height: 8),
                    if (availabilityLoading)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_tr(
                            'پشکنینی کاتە گیراوەکان...',
                            'جارٍ التحقق من الأوقات المحجوزة...',
                            'Checking booked times...',
                          ))),
                        ]),
                      ),
                    if (availabilityError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(_tr(
                          'پشکنینی کاتەکان سەرکەوتوو نەبوو. سەرەتا SQL ـی نوێ جێبەجێ بکە، پاشان مێژووکە دووبارە هەڵبژێرە.',
                          'تعذر التحقق من الأوقات. نفّذ SQL الجديد ثم اختر التاريخ مجدداً.',
                          'Could not check availability. Install the new SQL, then select the date again.',
                        ), style: const TextStyle(color: Colors.red)),
                      ),
                    if (timeSlots.isEmpty)
                      Text(_tr(
                        'کاتەکان ڕوون نین یان ماوەکە لە ١٠ خولەک کەمترە. تکایە پەیوەندی بە دکتۆرەوە بکە. نموونە: 16:00 - 20:00 یان 4:00 PM - 8:00 PM.',
                        'الساعات غير واضحة أو المدة أقل من ١٠ دقائق. يرجى التواصل مع الطبيب. مثال: 16:00 - 20:00 أو 4:00 PM - 8:00 PM.',
                        'Hours are unclear or shorter than 10 minutes. Please contact the doctor. Example: 16:00 - 20:00 or 4:00 PM - 8:00 PM.'),
                        style: const TextStyle(color: Colors.orange, fontSize: 12))
                    else ...[
                      // RENMA DISPLAY ONLY: mobile/desktop-friendly hour picker.
                      // Show all 24 clock hours, while allowing selection only
                      // for hours present in the doctor's actual ten-minute slots.
                      Text(
                        _tr('٢. کاتژمێری سەردان', '٢. ساعة الزيارة', '2. Visit hour'),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<int>(
                        key: ValueKey('renma_visit_hour_${chosenHour}_$doctorUses24HourClock'),
                        value: chosenHour,
                        isExpanded: true,
                        menuMaxHeight: 330,
                        decoration: InputDecoration(
                          labelText: _tr('کاتژمێر هەڵبژێرە',
                              'اختر الساعة', 'Choose an hour'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                          prefixIcon: const Icon(Icons.schedule_rounded),
                        ),
                        items: (<int>{
                          for (var hour = 0; hour < 24; hour++) hour,
                          ...doctorHours,
                        }.toList()..sort()).map((hour) {
                            final working = doctorHours.contains(hour);
                            final timeText = visitTimeLabel(hour * 60);
                            final nextDay = hour >= 24
                                ? _tr(' (ڕۆژی دواتر)', ' (اليوم التالي)', ' (next day)')
                                : '';
                            return DropdownMenuItem<int>(
                              value: hour,
                              enabled: working,
                              child: Text(
                                '$timeText$nextDay${working ? '' : _tr(' — دەوام نییە', ' — خارج الدوام', ' — off duty')}',
                                style: TextStyle(
                                  color: working ? navyDark : Colors.grey,
                                  fontSize: 13,
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                            );
                          }).toList(),
                        onChanged: isSaving ? null : (hour) {
                          if (hour == null || !doctorHours.contains(hour)) return;
                          setDialogState(() {
                            chosenHour = hour;
                            selectedTime = null;
                          });
                        },
                      ),
                      const SizedBox(height: 5),
                      Text(_tr(
                        'کاتژمێرە خاکییەکان دەرەوەی کاتی کارکردنی پزیشکن.',
                        'الساعات الرمادية خارج دوام الطبيب.',
                        'Gray hours are outside the doctor’s working hours.'),
                        style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      const SizedBox(height: 8),
                      Text(
                        '${_tr('کاتی هەڵبژێردراو', 'الفترة المختارة', 'Selected hour')}: '
                        '${visitTimeLabel(chosenHour * 60)}'
                        '${chosenHour >= 24 ? _tr(' (ڕۆژی دواتر)', ' (اليوم التالي)', ' (next day)') : ''}',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF006F60)),
                      ),
                      const SizedBox(height: 7),
                      // 00..59 dropdown is much shorter than 60 separate chips.
                      InputDecorator(
                        decoration: InputDecoration(
                          labelText: _tr('٣. خولەک (٠٠–٥٩)', '٣. الدقيقة (00–59)', '3. Minute (00–59)'),
                          isDense: true,
                          border: const OutlineInputBorder(),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                        value: selectedTime?.minutes,
                        isExpanded: true,
                        menuMaxHeight: 320,
                        hint: Text(_tr('خولەک هەڵبژێرە', 'اختر الدقيقة', 'Choose minute')),
                        items: timeSlots.where((slot) => slot.minutes ~/ 60 == chosenHour)
                          .map((slot) {
                            final occupied = occupiedMinutes.any(
                              (taken) => (taken - slot.minutes).abs() < 10);
                            final visitStart = DateTime(selectedDate.year,
                              selectedDate.month, selectedDate.day)
                              .add(Duration(minutes: slot.minutes));
                            final elapsed = !visitStart.isAfter(DateTime.now());
                            return DropdownMenuItem<int>(
                              value: slot.minutes,
                              child: Row(children: [
                                Text((slot.minutes % 60).toString().padLeft(2, '0'),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: occupied ? Colors.redAccent
                                      : elapsed ? Colors.grey : navyDark,
                                  )),
                                if (occupied) ...[
                                  const SizedBox(width: 8),
                                  const Icon(Icons.lock_outline_rounded,
                                    size: 14, color: Colors.redAccent),
                                ],
                                if (!occupied && elapsed) ...[
                                  const SizedBox(width: 8),
                                  const Icon(Icons.history_rounded,
                                    size: 14, color: Colors.grey),
                                ],
                              ]),
                            );
                          }).toList(),
                        onChanged: isSaving || !availabilityLoaded ? null : (minute) async {
                          if (minute == null) return;
                          final slot = _AppointmentTimeSlot(minute, visitTimeLabel(minute));
                          final occupied = occupiedMinutes.any(
                            (taken) => (taken - minute).abs() < 10);
                          final visitStart = DateTime(selectedDate.year,
                            selectedDate.month, selectedDate.day)
                            .add(Duration(minutes: minute));
                          if (occupied) {
                            await showTakenSlotWarning(ctx);
                          } else if (!visitStart.isAfter(DateTime.now())) {
                            if (ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
                              content: Text(_tr('ئەم کاتە تێپەڕیوە.',
                                'هذا الوقت قد مضى.', 'This time is in the past.')),
                            ));
                          } else if (ctx.mounted) {
                            setDialogState(() => selectedTime = slot);
                          }
                        },
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(_tr('سوور: گیراوە • خاکی: تێپەڕیوە',
                        'أحمر: محجوز • رمادي: مضى',
                        'Red: booked • Gray: past'),
                        style: const TextStyle(fontSize: 11, color: Colors.black54)),
                      if (selectedTime != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE9F8F3),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF95D5BE)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_tr('پوختەی نۆرەکەت',
                                'ملخص الموعد', 'Your appointment summary'),
                                style: const TextStyle(fontWeight: FontWeight.bold,
                                  color: Color(0xFF006F60))),
                              const SizedBox(height: 5),
                              Text(
                                '${_displayDay(_weekDays[(DateTime(selectedDate.year,
                                  selectedDate.month, selectedDate.day)
                                  .add(Duration(minutes: selectedTime!.minutes))
                                  .weekday + 1) % 7])} — '
                                '${isoDate(DateTime(selectedDate.year, selectedDate.month,
                                  selectedDate.day).add(Duration(minutes: selectedTime!.minutes)))}',
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text(visitTimeLabel(selectedTime!.minutes),
                                style: const TextStyle(fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF006F60))),
                              Text(_tr('ماوەی نۆرە: ١٠ خولەک',
                                'مدة الموعد: ١٠ دقائق',
                                'Appointment duration: 10 minutes'),
                                style: const TextStyle(fontSize: 12,
                                  color: Colors.black54)),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 12),
                    Text(_tr(
                      'نۆرەکە پێویستی بە قبوڵکردنی دکتۆر هەیە.',
                      'الموعد يحتاج إلى موافقة الطبيب.',
                      'The appointment needs the doctor’s approval.'),
                      style: const TextStyle(fontSize: 12, color: Colors.black54)),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() => _selectedDoctor = null);
                    Navigator.pop(dialogCtx);
                  },
                  child: Text(
                    _tr('ڕەتکردنەوە', 'إلغاء', 'Cancel'),
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: isSaving || selectedTime == null || !availabilityLoaded
                      ? null
                      : () async {
                          final now = DateTime.now();
                          final chosenStart = DateTime(selectedDate.year, selectedDate.month,
                            selectedDate.day).add(Duration(minutes: selectedTime!.minutes));
                          if (!chosenStart.isAfter(now)) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(_tr(
                                'ناتوانیت نۆرە بۆ کات یان مێژووی ڕابردوو بگریت.',
                                'لا يمكنك الحجز في تاريخ أو وقت مضى.',
                                'You cannot book a past date or time.',
                              )),
                            ));
                            return;
                          }
                          setDialogState(() => isSaving = true);

                          // A 01:30 appointment following a Saturday night shift
                          // has Sunday's actual appointment_date in the database.
                          final String upcomingDate = isoDate(chosenStart);
                          final chosenLocationName =
                              '${doctor['city']} - ${doctor['district']} (${doctor['locationAddress']})';
                          final selectedBookingSpecialty =
                              (_selectedSpecialty ?? doctor['specialty'] ?? '')
                                  .toString()
                                  .trim();

                          try {
                            final client = Supabase.instance.client;

                            final cutoff = DateTime.now()
                                .toUtc()
                                .subtract(const Duration(hours: 24))
                                .toIso8601String();

                            final existing = await client
                                .from('appointments')
                                .select(
                                  'id,doctor_id,created_at,status,booking_specialty,'
                                  'doctors(id,name,phone)',
                                )
                                .eq('patient_phone', patientPhone.trim())
                                .gte('created_at', cutoff)
                                .inFilter(
                                  'status',
                                  ['pending', 'booked', 'confirmed'],
                                )
                                .order('created_at', ascending: false);

                            bool hasSameDoctor = false;
                            final nowUtc = DateTime.now().toUtc();
                            for (final rawRow in existing) {
                              final row = Map<String, dynamic>.from(rawRow);
                              final createdAt = DateTime.tryParse(
                                (row['created_at'] ?? '').toString(),
                              );
                              if (createdAt == null) continue;
                              final elapsed = nowUtc.difference(createdAt.toUtc());
                              if (!elapsed.isNegative &&
                                  elapsed < const Duration(hours: 24) &&
                                  _sameBookingDoctor(row, doctor)) {
                                hasSameDoctor = true;
                                break;
                              }
                            }

                            if (hasSameDoctor) {
                              await _loadCurrentPatientActiveBookings();

                              if (dialogCtx.mounted) {
                                Navigator.pop(dialogCtx);
                              }

                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      _tr(
                                        'تۆ پێشتر لای دکتۆر ${doctor['fullName']} نۆرەیەکی چالاکت هەیە. '
                                        'تا ٢٤ کاتژمێر نۆرەی دووەم لای هەمان دکتۆر نادرێت، '
                                        'مەگەر نۆرەکەی پێشوو ڕەش بکەیتەوە.',
                                        'لديك بالفعل موعد نشط لدى الطبيب ${doctor['fullName']}. '
                                        'لا يمكن الحجز لدى الطبيب نفسه خلال ٢٤ ساعة، '
                                        'إلا إذا ألغيت الموعد السابق.',
                                        'You already have an active appointment with Dr ${doctor['fullName']}. '
                                        'A second appointment with the same doctor is not allowed within 24 hours '
                                        'unless you cancel the previous appointment.',
                                      ),
                                    ),
                                    backgroundColor: Colors.orange,
                                  ),
                                );
                              }
                              return;
                            }

                            final currentUser = client.auth.currentUser;

                            final insertData = {
                              'patient_id': currentUser?.id,
                              'doctor_id': docId,
                              'patient_name': patientName,
                              'patient_phone': patientPhone,
                              'patient_age': _parseBookingAge(patientAge),
                              'appointment_date': upcomingDate,
                              'appointment_time': '${((selectedTime!.minutes % (24 * 60)) ~/ 60).toString().padLeft(2, '0')}:${(selectedTime!.minutes % 60).toString().padLeft(2, '0')}',
                              'location': chosenLocationName,
                              'is_second_location': false,
                              'queue_number': 1,
                              'status': 'pending',
                              'booking_specialty': selectedBookingSpecialty,
                            };

                            final inserted = await client
                                .from('appointments')
                                .insert(insertData)
                                .select()
                                .single();

                            // Immediately archive into Patient Account Archive
                            RenmaPatientArchiveStore.saveToArchive(
                              patientPhone,
                              {
                                ...Map<String, dynamic>.from(inserted),
                                'doctor_name': (doctor['fullName'] ?? '').toString(),
                                'doctorName': (doctor['fullName'] ?? '').toString(),
                                'specialty': (doctor['specialty'] ?? '').toString(),
                                'location': chosenLocationName,
                              },
                            );

                            if (!mounted) return;

                            await _loadCurrentPatientActiveBookings();

                            if (dialogCtx.mounted) {
                              Navigator.pop(dialogCtx);
                            }

                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  _tr(
                                    'داواکارییەکەت نێردرا و لە ئەکاونتی نەخۆشدا ئەرشیف کرا ✓',
                                    'تم إرسال طلبك وحفظه في أرشيف حساب المريض ✓',
                                    'Request sent and saved to Patient Account Archive ✓',
                                  ),
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                          } catch (e) {
                            debugPrint('Error booking appointment: $e');

                            if (dialogCtx.mounted) {
                              setDialogState(() => isSaving = false);
                            }
                            // RENMA: the database trigger is the final atomic
                            // guard if two patients tap Save simultaneously.
                            if (e is PostgrestException &&
                                e.message.contains('RENMA_SLOT_TAKEN')) {
                              if (dialogCtx.mounted) {
                                await refreshAvailability(
                                  dialogCtx, setDialogState, selectedDate);
                              }
                              if (mounted && dialogCtx.mounted) {
                                await showTakenSlotWarning(dialogCtx);
                              }
                              return;
                            }

                            if (mounted && dialogCtx.mounted) {
                              final details = e is PostgrestException
                                  ? 'Code: ${e.code}\n${e.message}\nDetails: ${e.details ?? ""}\nHint: ${e.hint ?? ""}'
                                  : e.toString();
                              await showDialog<void>(
                                context: dialogCtx,
                                builder: (errorCtx) => AlertDialog(
                                  title: Text(_tr('کێشە لە تۆمارکردنی نۆرە', 'خطأ في تسجيل الموعد', 'Error booking appointment')),
                                  content: SingleChildScrollView(
                                    child: SelectableText(details),
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(errorCtx),
                                      child: Text(_tr('داخستن', 'إغلاق', 'Close')),
                                    ),
                                  ],
                                ),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: doctorBlue,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    isSaving
                        ? _tr(
                            'چاوەڕوان بە...',
                            'يرجى الانتظار...',
                            'Please wait...',
                          )
                        : _tr(
                            'ناردنی داواکاری',
                            'إرسال الطلب',
                            'Send request',
                          ),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openMapDirection(double? lat, double? lng, String address) {
    if (lat != null && lng != null) {
      final url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
      if (kIsWeb) {
        js.context.callMethod('open', [url, '_blank']);
      }
    } else {
      final url = 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}';
      if (kIsWeb) {
        js.context.callMethod('open', [url, '_blank']);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    final availableDoctors = _getFilteredDoctors();

    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: Text(
            _tr(
              'نۆرەگرتنی خێرا',
              'حجز موعد سريع',
              'Quick appointment',
            ),
            style: const TextStyle(
              color: navyDark,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          leading: IconButton(
            icon: Icon(
              languageController.textDirection == TextDirection.rtl
                  ? Icons.arrow_forward_ios_rounded
                  : Icons.arrow_back_ios_new_rounded,
              color: navyDark,
              size: 20,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF071F73),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => MedicalRecordsScreen(
                        patientPhone: patientPhone,
                        patientName: patientName,
                      ),
                    ),
                  );
                },
                icon: const Icon(Icons.person_pin_rounded, size: 18),
                label: Text(
                  _tr(
                    'داخڵبوون بۆ ئەکاونتی نەخۆش',
                    'دخول حساب المريض',
                    'Patient Account',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ),
          ],
        ),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 580),
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_activePatientBookings.isNotEmpty) ...[
                    Text(
                      _tr(
                        'نۆرە چالاکەکانت',
                        'مواعيدك النشطة',
                        'Your active appointments',
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: navyDark,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ..._activePatientBookings.map(
                      (booking) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _buildActiveBookingCard(booking),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFEFF6FF), Color(0xFFDBEAFE)],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFF1D4ED8), width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF1D4ED8).withValues(alpha: 0.12),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0D47A1),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.event_available_rounded,
                                color: Colors.white,
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr(
                                      'شوێنی نۆرەی نەخۆش',
                                      'مكان حجز المريض',
                                      'Patient appointment selection',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0B2559),
                                    ),
                                  ),
                                  Text(
                                    _tr(
                                      'هەنگاو بە هەنگاو شوێن و پزیشکی مەبەست هەڵبژێرە',
                                      'اختر الموقع والطبيب خطوة بخطوة',
                                      'Select location and doctor step by step',
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1E40AF),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                          ),
                          child: DropdownButtonFormField<String>(
                            value: _selectedCity,
                            hint: Text(
                              _tr('پارێزگا هەڵبژێرە', 'اختر المحافظة', 'Choose governorate'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                            ),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0B2559)),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _tr('١. پارێزگا', '١. المحافظة', '1. Governorate'),
                              labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0D47A1)),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                            items: _cityDistricts.keys.map((c) => DropdownMenuItem(value: c, child: Text(_displayPlace(c)))).toList(),
                            onChanged: (val) async {
                              setState(() {
                                _selectedCity = val;
                                _selectedDistrict = null;
                                _selectedDoctor = null;
                              });
                              await _loadAllRegisteredDoctors();
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                          ),
                          child: DropdownButtonFormField<String>(
                            value: _selectedDistrict,
                            hint: Text(
                              _tr('قەزا / ناوچە هەڵبژێرە', 'اختر القضاء / المنطقة', 'Choose district / area'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                            ),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0B2559)),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _tr('٢. قەزا / ناوچە', '٢. القضاء / المنطقة', '2. District / Area'),
                              labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0D47A1)),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                            items: _selectedCity != null && _cityDistricts.containsKey(_selectedCity)
                                ? _cityDistricts[_selectedCity]!.map((d) => DropdownMenuItem(value: d, child: Text(_displayPlace(d)))).toList()
                                : [],
                            onChanged: (val) async {
                              setState(() {
                                _selectedDistrict = val;
                                _selectedDoctor = null;
                              });
                              await _loadAllRegisteredDoctors();
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                          ),
                          child: DropdownButtonFormField<String>(
                            value: _selectedSpecialty,
                            hint: Text(
                              _tr('پسپۆڕی پزیشک هەڵبژێرە', 'اختر اختصاص الطبيب', 'Choose doctor specialty'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                            ),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0B2559)),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _tr('٣. پسپۆڕی پزیشک', '٣. اختصاص الطبيب', '3. Doctor specialty'),
                              labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0D47A1)),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                            items: _specialties.map((s) => DropdownMenuItem<String>(value: s, child: Text(_displaySpecialty(s)))).toList(),
                            onChanged: (val) async {
                              setState(() {
                                _selectedSpecialty = val;
                                _selectedDoctor = null;
                              });
                              await _loadAllRegisteredDoctors();
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFF3B82F6), width: 1.5),
                          ),
                          child: DropdownButtonFormField<Map<String, dynamic>>(
                            value: _selectedDoctor,
                            hint: Text(
                              _tr('دکتۆری تۆمارکراو هەڵبژێرە...', 'اختر طبيباً مسجلاً...', 'Choose a registered doctor...'),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                            ),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0B2559)),
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _tr('٤. ناوی دکتۆر (تۆمارکراو)', '٤. اسم الطبيب (المسجل)', '4. Doctor name (registered)'),
                              labelStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0D47A1)),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                            ),
                            items: availableDoctors.map((doc) {
                              final customSpecialty = (doc['specialty'] ?? '').toString();
                              return DropdownMenuItem<Map<String, dynamic>>(
                                value: doc,
                                child: Text(
                                  '${doc['fullName']} - (${_displaySpecialty(customSpecialty)})',
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                final blockInfo = _checkIfDoctorBlockedBy24Hours(val);

                                if (blockInfo != null) {
                                  _show24HourBlockDialog(blockInfo);
                                  return;
                                }

                                setState(() => _selectedDoctor = val);
                                _renmaConfirmDoctorIdentity(val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  // Bottom Patient Account Login Button (clean, no archive subtitle)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0E52D9),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: Color(0xFF071F73), width: 1.5),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MedicalRecordsScreen(
                              patientPhone: patientPhone,
                              patientName: patientName,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.login_rounded, size: 22),
                      label: Text(
                        _tr(
                          'داخڵبوون بۆ ئەکاونتی نەخۆش',
                          'الدخول إلى حساب المريض',
                          'Enter Patient Account',
                        ),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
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
}

// RENMA PATIENT READ-ONLY DOCTOR PROFILE.
// This page does NOT import the doctor's editable profile screen and contains
// no insert/update/delete/upload actions or secret certificate file links.
class _RenmaPatientDoctorReadOnlyProfile extends StatefulWidget {
  const _RenmaPatientDoctorReadOnlyProfile({
    required this.doctor,
    this.initialPhotoUrl,
  });
  final Map<String, dynamic> doctor;
  final String? initialPhotoUrl;

  @override
  State<_RenmaPatientDoctorReadOnlyProfile> createState() =>
      _RenmaPatientDoctorReadOnlyProfileState();
}

class _RenmaPatientDoctorReadOnlyProfileState
    extends State<_RenmaPatientDoctorReadOnlyProfile> {
  static const Color _blue = Color(0xFF034167);
  static const Color _gold = Color(0xFFF4C542);
  bool _loading = true;
  String? _error;
  String? _photoUrl;
  Map<String, dynamic> _details = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _photoUrl = widget.initialPhotoUrl;
    _loadPublishedDetails();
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

  String _value(String key) => (_details[key] ?? '').toString().trim();

  Future<void> _loadPublishedDetails() async {
    final id = (widget.doctor['doctorId'] ?? widget.doctor['id'] ?? '').toString();
    if (id.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final client = Supabase.instance.client;
      // The view exposes only professional fields that can be shared with
      // authenticated patients, never the editable table or private documents.
      final record = await client.from('renma_patient_doctor_public_profiles')
          .select().eq('doctor_id', id).maybeSingle();
      String? url = _photoUrl;
      final photoPath = (record?['photo_path'] ?? '').toString().trim();
      if (photoPath.isNotEmpty && client.auth.currentUser != null && url == null) {
        try {
          url = await client.storage.from('renma-doctor-profiles')
              .createSignedUrl(photoPath, 3600);
        } catch (e) {
          debugPrint('RENMA patient doctor portrait unavailable: $e');
        }
      }
      if (!mounted) return;
      setState(() {
        _details = record == null ? <String, dynamic>{} : Map<String, dynamic>.from(record);
        _photoUrl = url;
        _loading = false;
      });
    } catch (e) {
      debugPrint('RENMA patient doctor profile read-only lookup: $e');
      if (!mounted) return;
      setState(() {
        _error = _tr('زانیارییە زیادەکان بەردەست نین.',
            'التفاصيل الإضافية غير متاحة.', 'Additional details are unavailable.');
        _loading = false;
      });
    }
  }

  Widget _portrait() {
    final placeholder = const ColoredBox(
      color: Color(0xFFE7F0F6),
      child: Center(child: Icon(Icons.person_rounded, size: 70, color: _blue)),
    );
    return Container(
      height: 142,
      width: 142,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(shape: BoxShape.circle,
        border: Border.all(color: _gold, width: 3)),
      child: ClipOval(child: _photoUrl == null ? placeholder
        : Image.network(_photoUrl!, fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => placeholder)),
    );
  }

  Widget _info(IconData icon, String label, dynamic value) {
    final text = (value ?? '').toString().trim();
    if (text.isEmpty || text == 'null' || text == '[]') {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: _blue, size: 21),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
            const SizedBox(height: 3),
            SelectableText(text, style: const TextStyle(
              color: _blue, fontSize: 16, fontWeight: FontWeight.w700,
              fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'])),
          ])),
      ]),
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) =>
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFE2EAF0))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [Icon(icon, color: _blue),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(
                color: _blue, fontSize: 18, fontWeight: FontWeight.w900)))]),
            const Divider(height: 24),
            ...children,
          ]),
      );

  List<String> _textList(String key) {
    final value = _details[key];
    if (value is! List) return <String>[];
    return value.map((e) => e.toString().trim())
        .where((s) => s.isNotEmpty).toList();
  }

  Widget _simpleList(String title, IconData icon, List<String> items) =>
      _section(title, icon, items.isEmpty
          ? [Text(_tr('زانیارییەک تۆمار نەکراوە.', 'لا توجد معلومات مدخلة.',
                      'No information provided.'))]
          : [for (final item in items)
              ListTile(dense: true, contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_circle_outline, color: _blue),
                title: SelectableText(item))]);

  @override
  Widget build(BuildContext context) {
    final controller = RenmaLanguageScope.watch(context);
    final name = (widget.doctor['fullName'] ?? '').toString();
    final specialty = (widget.doctor['specialty'] ?? '').toString();
    final second = (widget.doctor['specialty2'] ?? '').toString();
    final city = (widget.doctor['city'] ?? '').toString().trim();
    final district = (widget.doctor['district'] ?? '').toString().trim();
    final address = (widget.doctor['locationAddress'] ?? '').toString();
    final phone = (widget.doctor['phone'] ?? '').toString();
    final providerCode = (widget.doctor['providerCode'] ?? '').toString();
    final languages = _textList('languages');
    final otherLanguages = _value('other_languages');
    if (otherLanguages.isNotEmpty) languages.add(otherLanguages);
    final conferenceList = _details['conferences'] is List
        ? (_details['conferences'] as List) : <dynamic>[];

    return Directionality(
      textDirection: controller.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(backgroundColor: Colors.white, foregroundColor: _blue,
          title: Text(_tr('پرۆفایلی دکتۆر', 'الملف الشخصي للطبيب',
              'Doctor profile'))),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(26),
                  decoration: BoxDecoration(color: _blue,
                    borderRadius: BorderRadius.circular(22)),
                  child: Column(children: [
                    const Icon(Icons.health_and_safety_rounded,
                      color: _gold, size: 38),
                    const SizedBox(height: 12),
                    _portrait(),
                    const SizedBox(height: 14),
                    Text(name, textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white,
                        fontSize: 23, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 5),
                    Text(specialty, textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white,
                        fontWeight: FontWeight.w700)),
                    if (second.isNotEmpty) Text(second, textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70)),
                  ]),
                ),
                _section(_tr('زانیارییە سەرەکییەکان', 'المعلومات الأساسية',
                    'Basic information'), Icons.badge_outlined, [
                  _info(Icons.person_outline, _tr('ناوی چواری دکتۆر',
                      'الاسم الكامل', 'Full name'), name),
                  _info(Icons.medical_services_outlined, _tr('پسپۆڕی سەرەکی',
                      'التخصص الرئيسي', 'Primary specialty'), specialty),
                  _info(Icons.workspace_premium_outlined, _tr('پسپۆڕی دووەم',
                      'التخصص الثاني', 'Secondary specialty'), second),
                  _info(Icons.place_outlined, _tr('شار و ناوچە',
                      'المدينة والمنطقة', 'City and district'),
                      [city, district].where((v) => v.isNotEmpty).join(' - ')),
                  _info(Icons.location_on_outlined, _tr('ناونیشانی نۆرینگە',
                      'عنوان العيادة', 'Clinic address'), address),
                  _info(Icons.phone_outlined, _tr('ژمارەی پەیوەندی',
                      'رقم التواصل', 'Contact phone'), phone),
                  _info(Icons.verified_outlined, _tr('کۆدی دکتۆر',
                      'رمز الطبيب', 'Doctor code'), providerCode),
                  _info(Icons.calendar_today_outlined, _tr('ڕۆژەکانی دەوام',
                      'أيام العمل', 'Working days'), widget.doctor['sittingDays']),
                  _info(Icons.access_time_outlined, _tr('کاتژمێری کار',
                      'ساعات العمل', 'Working hours'), widget.doctor['sittingHours']),
                ]),
                if (_loading) const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(child: CircularProgressIndicator()))
                else ...[
                  if (_error != null) Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_error!, style: const TextStyle(color: Colors.deepOrange))),
                  _section(_tr('دەربارە و خوێندن', 'نبذة والتعليم',
                      'About & education'), Icons.school_outlined, [
                    _info(Icons.stars_outlined, _tr('پلەی پیشەیی',
                        'اللقب المهني', 'Professional title'), _value('professional_title')),
                    _info(Icons.notes_outlined, _tr('دەربارەی دکتۆر',
                        'نبذة عن الطبيب', 'About the doctor'), _value('bio')),
                    _info(Icons.timeline_outlined, _tr('ساڵانی ئەزموون',
                        'سنوات الخبرة', 'Years of experience'), _details['experience_years']),
                    _info(Icons.school_outlined, _tr('زانکۆ / کۆلێژ',
                        'الجامعة / الكلية', 'University / college'), _value('university')),
                    _info(Icons.public_outlined, _tr('وڵاتی خوێندن',
                        'بلد الدراسة', 'Country of study'), _value('study_country')),
                    _info(Icons.event_outlined, _tr('ساڵی دەرچوون',
                        'سنة التخرج', 'Graduation year'), _details['graduation_year']),
                    _info(Icons.menu_book_outlined, _tr('پلەی ئەکادیمی',
                        'الدرجة العلمية', 'Academic degree'), _value('degree')),
                    _info(Icons.language_outlined, _tr('زمانەکانی دکتۆر',
                        'لغات الطبيب', 'Languages spoken'), languages.join('، ')),
                  ]),
                  _simpleList(_tr('خزمەتە پزیشکییەکان', 'الخدمات الطبية',
                      'Medical services'), Icons.volunteer_activism_outlined,
                      _textList('services')),
                  _simpleList(_tr('عملیەت و ڕێکارە پزیشکییەکان',
                      'الإجراءات والعمليات', 'Procedures & operations'),
                      Icons.medical_services_outlined, _textList('procedures')),
                  _section(_tr('کۆنفرانس و بەژداریی زانستی',
                      'المؤتمرات والنشاطات العلمية',
                      'Conferences & academic activities'),
                      Icons.workspace_premium_outlined, [
                    if (conferenceList.isEmpty)
                      Text(_tr('زانیارییەک تۆمار نەکراوە.', 'لا توجد مشاركات.',
                          'No activities recorded.')),
                    for (final item in conferenceList)
                      if (item is Map)
                        ListTile(contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.emoji_events_outlined, color: _blue),
                          title: SelectableText((item['name'] ?? '').toString()),
                          subtitle: Text([
                            item['place'], item['date'], item['notes']
                          ].where((v) => v != null && v.toString().trim().isNotEmpty)
                           .map((v) => v.toString()).join(' • '))),
                  ]),
                  _section(_tr('بڕوانامە و بەڵگەنامەکان',
                      'الشهادات والمستندات', 'Certificates & documents'),
                      Icons.file_copy_outlined, [
                    Text(_tr(
                      'فایلە ڕەسەنەکانی بڕوانامەکان تایبەتن. تا دکتۆر مۆڵەتی بڵاوکردنەوەیان نەدات، لێرە پیشان نادرێن.',
                      'ملفات الشهادات الأصلية خاصة بالطبيب، ولا تُعرض دون موافقته على نشرها.',
                      'Original certificate files remain private until the doctor approves sharing them.')),
                  ]),
                ],
                const SizedBox(height: 14),
                Center(child: Text(_tr('تەنها بۆ بینین — دەستکاری ڕێگەپێنەدراوە',
                    'للعرض فقط — التعديل غير مسموح', 'Read only — editing is not allowed'),
                    style: const TextStyle(color: Colors.black54,
                      fontWeight: FontWeight.w600))),
              ],
            ),
          )),
        ),
      ),
    );
  }
}
