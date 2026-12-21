// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'book_appointment_screen.dart';
import 'medical_records_screen.dart';
import 'renma_language.dart';

/// Phase 1A: Life-Saving Emergency QR Passport (پەساپۆرتی فریاگوزاریی ژیان)
/// Phase 1B: Family Health Guardian (دۆخی چاودێریی خێزان)
/// Works offline-first via localStorage AND auto-syncs to Supabase when signed in.

class _RenmaEmergencyColors {
  static const Color navy = Color(0xFF071F73);
  static const Color navyLight = Color(0xFF0E52D9);
  static const Color green = Color(0xFF0D534D);
  static const Color emergencyRed = Color(0xFFC81E1E);
  static const Color emergencyRedDark = Color(0xFF7F1D1D);
  static const Color surface = Color(0xFFF4F6FA);
  static const Color border = Color(0xFFDCE6F3);
  static const Color ink = Color(0xFF111827);
}

String _safeTr(BuildContext context, String ku, String ar, String en) {
  try {
    final lang = RenmaLanguageScope.read(context).language;
    switch (lang) {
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

TextDirection _safeDirection(BuildContext context) {
  try {
    return RenmaLanguageScope.read(context).textDirection;
  } catch (_) {
    return TextDirection.rtl;
  }
}

// ============================================================================
// 1. LIFE-SAVING EMERGENCY QR PASSPORT SCREEN
// ============================================================================
class RenmaEmergencyPassportScreen extends StatefulWidget {
  const RenmaEmergencyPassportScreen({
    super.key,
    required this.patientName,
    required this.patientPhone,
    this.initialMemberData,
    this.isFamilyMemberCard = false,
  });

  final String patientName;
  final String patientPhone;
  final Map<String, dynamic>? initialMemberData;
  final bool isFamilyMemberCard;

  @override
  State<RenmaEmergencyPassportScreen> createState() =>
      _RenmaEmergencyPassportScreenState();
}

class _RenmaEmergencyPassportScreenState
    extends State<RenmaEmergencyPassportScreen> {
  static const String _table = 'renma_emergency_passports';
  static const List<String> _bloodTypes = [
    'O+',
    'O-',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
  ];
  static const List<String> _commonConditions = [
    'شەکرە (Diabetes)',
    'فشاری خوێن (Hypertension)',
    'نەخۆشیی دڵ / قەستەرە',
    'ڕەبۆ (Asthma)',
    'گەشکە (Epilepsy)',
    'تەنگەنەفەسی / هەستیاری',
    'کێشەی گورچیلە',
  ];

  final GlobalKey _cardBoundaryKey = GlobalKey();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _allergiesCtrl;
  late final TextEditingController _chronicCtrl;
  late final TextEditingController _medsCtrl;
  late final TextEditingController _contact1NameCtrl;
  late final TextEditingController _contact1PhoneCtrl;
  late final TextEditingController _contact2NameCtrl;
  late final TextEditingController _contact2PhoneCtrl;
  late final TextEditingController _noteCtrl;

  String _bloodType = '';
  bool _loading = true;
  bool _saving = false;
  bool _loadingQr = false;
  Uint8List? _qrBytes;
  String _lastQrPayload = '';

  String get _localKey {
    final userId = Supabase.instance.client.auth.currentUser?.id ?? '';
    final cleanPhone = widget.patientPhone.trim();
    final suffix = userId.isNotEmpty
        ? userId
        : (cleanPhone.isNotEmpty ? cleanPhone : 'default');
    return 'renma_emergency_passport_$suffix';
  }

  @override
  void initState() {
    super.initState();
    final m = widget.initialMemberData;
    _nameCtrl = TextEditingController(
      text: (m?['full_name'] ?? widget.patientName).toString(),
    );
    _phoneCtrl = TextEditingController(
      text: (m?['phone'] ?? widget.patientPhone).toString(),
    );
    _bloodType = (m?['blood_type'] ?? '').toString();
    _allergiesCtrl =
        TextEditingController(text: (m?['allergies'] ?? '').toString());
    _chronicCtrl = TextEditingController(
        text: (m?['chronic_conditions'] ?? '').toString());
    _medsCtrl =
        TextEditingController(text: (m?['medications'] ?? '').toString());
    _contact1NameCtrl = TextEditingController(
      text: widget.isFamilyMemberCard
          ? _safeInitialGuardianName()
          : (m?['emergency_contact_1_name'] ?? '').toString(),
    );
    _contact1PhoneCtrl = TextEditingController(
      text: (m?['emergency_phone'] ??
              m?['emergency_contact_1_phone'] ??
              (widget.isFamilyMemberCard ? widget.patientPhone : ''))
          .toString(),
    );
    _contact2NameCtrl = TextEditingController(
        text: (m?['emergency_contact_2_name'] ?? '').toString());
    _contact2PhoneCtrl = TextEditingController(
        text: (m?['emergency_contact_2_phone'] ?? '').toString());
    _noteCtrl =
        TextEditingController(text: (m?['special_note'] ?? '').toString());

    if (widget.isFamilyMemberCard) {
      _loading = false;
      _refreshQrCode();
    } else {
      _loadPassport();
    }
  }

  String _safeInitialGuardianName() {
    if (!kIsWeb) return '';
    try {
      final raw = html.window.localStorage['renma_active_patient'];
      if (raw != null && raw.isNotEmpty) {
        final d = jsonDecode(raw);
        return (d['name'] ?? d['fullName'] ?? '').toString();
      }
      return html.window.localStorage['renma_patient_name'] ?? '';
    } catch (_) {
      return '';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _allergiesCtrl.dispose();
    _chronicCtrl.dispose();
    _medsCtrl.dispose();
    _contact1NameCtrl.dispose();
    _contact1PhoneCtrl.dispose();
    _contact2NameCtrl.dispose();
    _contact2PhoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _applyMap(Map<String, dynamic> data) {
    final name = (data['patient_name'] ?? '').toString().trim();
    if (name.isNotEmpty) _nameCtrl.text = name;
    final phone = (data['patient_phone'] ?? '').toString().trim();
    if (phone.isNotEmpty) _phoneCtrl.text = phone;
    _bloodType = (data['blood_type'] ?? '').toString().trim();
    _allergiesCtrl.text = (data['allergies'] ?? '').toString();
    _chronicCtrl.text = (data['chronic_conditions'] ?? '').toString();
    _medsCtrl.text = (data['medications'] ?? '').toString();
    _contact1NameCtrl.text =
        (data['emergency_contact_1_name'] ?? '').toString();
    _contact1PhoneCtrl.text =
        (data['emergency_contact_1_phone'] ?? '').toString();
    _contact2NameCtrl.text =
        (data['emergency_contact_2_name'] ?? '').toString();
    _contact2PhoneCtrl.text =
        (data['emergency_contact_2_phone'] ?? '').toString();
    _noteCtrl.text = (data['special_note'] ?? '').toString();
  }

  Map<String, dynamic> _collectMap() => {
        'patient_name': _nameCtrl.text.trim(),
        'patient_phone': _phoneCtrl.text.trim(),
        'blood_type': _bloodType,
        'allergies': _allergiesCtrl.text.trim(),
        'chronic_conditions': _chronicCtrl.text.trim(),
        'medications': _medsCtrl.text.trim(),
        'emergency_contact_1_name': _contact1NameCtrl.text.trim(),
        'emergency_contact_1_phone': _contact1PhoneCtrl.text.trim(),
        'emergency_contact_2_name': _contact2NameCtrl.text.trim(),
        'emergency_contact_2_phone': _contact2PhoneCtrl.text.trim(),
        'special_note': _noteCtrl.text.trim(),
      };

  Future<void> _loadPassport() async {
    // 1. Read local cache immediately
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_localKey];
        if (raw != null && raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            _applyMap(Map<String, dynamic>.from(decoded));
          }
        }
      } catch (_) {}
    }

    // 2. Sync from Supabase if authenticated
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final row = await Supabase.instance.client
            .from(_table)
            .select()
            .eq('profile_id', user.id)
            .maybeSingle();
        if (row != null) {
          _applyMap(Map<String, dynamic>.from(row));
          if (kIsWeb) {
            html.window.localStorage[_localKey] = jsonEncode(_collectMap());
          }
        }
      }
    } catch (_) {
      // Offline or SQL not yet run — local cache works seamlessly.
    }

    if (mounted) {
      setState(() => _loading = false);
      unawaited(_refreshQrCode());
    }
  }

  String _buildQrPayload() {
    final name = _nameCtrl.text.trim().isEmpty
        ? widget.patientName
        : _nameCtrl.text.trim();
    final lines = <String>[
      'RENMA HEALTH - EMERGENCY ID',
      'Name: $name',
      if (_bloodType.isNotEmpty) 'Blood: $_bloodType',
      'Allergies: ${_allergiesCtrl.text.trim().isEmpty ? 'None' : _allergiesCtrl.text.trim()}',
      if (_chronicCtrl.text.trim().isNotEmpty)
        'Conditions: ${_chronicCtrl.text.trim()}',
      if (_medsCtrl.text.trim().isNotEmpty)
        'Meds: ${_medsCtrl.text.trim()}',
      if (_contact1PhoneCtrl.text.trim().isNotEmpty)
        'ICE 1: ${_contact1NameCtrl.text.trim()} ${_contact1PhoneCtrl.text.trim()}',
      if (_contact2PhoneCtrl.text.trim().isNotEmpty)
        'ICE 2: ${_contact2NameCtrl.text.trim()} ${_contact2PhoneCtrl.text.trim()}',
      if (_noteCtrl.text.trim().isNotEmpty) 'Note: ${_noteCtrl.text.trim()}',
    ];
    return lines.join('\n');
  }

  Future<void> _refreshQrCode({bool force = false}) async {
    if (!kIsWeb) return;
    final payload = _buildQrPayload();
    if (!force && payload == _lastQrPayload && _qrBytes != null) return;
    _lastQrPayload = payload;
    if (mounted) setState(() => _loadingQr = true);
    try {
      final encoded = Uri.encodeComponent(payload);
      final url =
          'https://api.qrserver.com/v1/create-qr-code/?size=320x320&margin=1&data=$encoded';
      final req =
          await html.HttpRequest.request(url, responseType: 'arraybuffer');
      final buffer = req.response as ByteBuffer;
      if (mounted) {
        setState(() {
          _qrBytes = Uint8List.view(buffer);
          _loadingQr = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingQr = false);
    }
  }

  Future<void> _savePassport() async {
    if (_saving) return;
    setState(() => _saving = true);
    final payload = _collectMap();

    // Always persist locally for instant offline access
    if (kIsWeb && !widget.isFamilyMemberCard) {
      try {
        html.window.localStorage[_localKey] = jsonEncode(payload);
      } catch (_) {}
    }

    // Also sync to Supabase if signed in and not a family member preview card
    bool syncedCloud = false;
    if (!widget.isFamilyMemberCard) {
      try {
        final user = Supabase.instance.client.auth.currentUser;
        if (user != null) {
          await Supabase.instance.client.from(_table).upsert({
            ...payload,
            'profile_id': user.id,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'profile_id');
          syncedCloud = true;
        }
      } catch (_) {}
    }

    await _refreshQrCode(force: true);
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        syncedCloud
            ? _safeTr(
                context,
                'پەساپۆرتی فریاگوزاری لە ئامێرەکەت و کلاود پاشەکەوت کرا ✓',
                'تم حفظ جواز الطوارئ محلياً وفي السحابة ✓',
                'Emergency passport saved locally & synced ✓',
              )
            : _safeTr(
                context,
                'پەساپۆرتی فریاگوزاری بە سەرکەوتوویی پاشەکەوت کرا ✓',
                'تم حفظ جواز الطوارئ بنجاح ✓',
                'Emergency passport saved ✓',
              ),
      ),
      backgroundColor: const Color(0xFF079447),
    ));
  }

  Future<void> _downloadCardPng() async {
    if (_qrBytes == null) await _refreshQrCode(force: true);
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();
      if (kIsWeb) {
        final blob = html.Blob([pngBytes], 'image/png');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', 'RENMA_Emergency_Card.png')
          ..click();
        html.Url.revokeObjectUrl(url);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_safeTr(
          context,
          'وێنەی کارتی فریاگوزاری داگیرا — دەتوانیت بیکەیتە شاشەی داخراوی مۆبایل ✓',
          'تم تنزيل بطاقة الطوارئ — يمكنك وضعها كخلفية لشاشة القفل ✓',
          'Emergency card downloaded — set it on your lock screen ✓',
        )),
        backgroundColor: _RenmaEmergencyColors.navy,
      ));
    } catch (_) {}
  }

  void _printEmergencyCard() {
    if (!kIsWeb) return;
    final name = _nameCtrl.text.trim();
    final blood = _bloodType.isEmpty ? '—' : _bloodType;
    final allergies = _allergiesCtrl.text.trim().isEmpty
        ? _safeTr(context, 'هیچ نییە', 'لا يوجد', 'None')
        : _allergiesCtrl.text.trim();
    final chronic = _chronicCtrl.text.trim().isEmpty
        ? _safeTr(context, 'هیچ نییە', 'لا يوجد', 'None')
        : _chronicCtrl.text.trim();
    final meds = _medsCtrl.text.trim().isEmpty
        ? _safeTr(context, 'هیچ نییە', 'لا يوجد', 'None')
        : _medsCtrl.text.trim();
    final ice1 =
        '${_contact1NameCtrl.text.trim()} ${_contact1PhoneCtrl.text.trim()}'
            .trim();
    final ice2 =
        '${_contact2NameCtrl.text.trim()} ${_contact2PhoneCtrl.text.trim()}'
            .trim();
    final qrImgTag = _qrBytes != null
        ? '<img src="data:image/png;base64,${base64Encode(_qrBytes!)}" style="width:120px;height:120px;border-radius:10px;border:2px solid #fff;" />'
        : '';

    String esc(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');

    final isRtl = _safeDirection(context) == TextDirection.rtl;
    final htmlDoc = '''
<!DOCTYPE html>
<html dir="${isRtl ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8" />
<title>RENMA Emergency Medical Card</title>
<style>
  body { font-family: 'Noto Sans Arabic', Tahoma, Arial, sans-serif; padding: 24px; background: #fff; }
  .card { max-width: 440px; margin: 0 auto; border-radius: 18px; overflow: hidden; border: 2.5px solid #C81E1E; }
  .top { background: linear-gradient(135deg, #C81E1E, #7F1D1D); color: #fff; padding: 16px; display: flex; justify-content: space-between; align-items: center; }
  .title { font-size: 18px; font-weight: 900; }
  .sub { font-size: 11px; opacity: .9; }
  .blood { background: #fff; color: #C81E1E; font-weight: 900; font-size: 22px; padding: 6px 14px; border-radius: 12px; }
  .body { padding: 16px; display: flex; gap: 14px; align-items: flex-start; }
  .info { flex: 1; font-size: 13px; line-height: 1.7; }
  .info b { color: #7F1D1D; }
  .foot { background: #FEF2F2; padding: 10px 16px; font-size: 12px; font-weight: 800; color: #991B1B; text-align: center; }
</style>
</head>
<body onload="window.print();">
  <div class="card">
    <div class="top">
      <div>
        <div class="title">RENMA HEALTH • EMERGENCY ID</div>
        <div class="sub">${esc(_safeTr(context, 'پەساپۆرتی فریاگوزاریی ژیان', 'جواز الطوارئ الطبي', 'Life-Saving Medical ID'))}</div>
      </div>
      <div class="blood">${esc(blood)}</div>
    </div>
    <div class="body">
      <div class="info">
        <div><b>${esc(_safeTr(context, 'ناو', 'الاسم', 'Name'))}:</b> ${esc(name)}</div>
        <div><b>${esc(_safeTr(context, 'هەستیاری', 'الحساسية', 'Allergies'))}:</b> ${esc(allergies)}</div>
        <div><b>${esc(_safeTr(context, 'نەخۆشیی درێژخایەن', 'أمراض مزمنة', 'Conditions'))}:</b> ${esc(chronic)}</div>
        <div><b>${esc(_safeTr(context, 'دەرمانەکان', 'الأدوية', 'Medications'))}:</b> ${esc(meds)}</div>
        ${ice1.isNotEmpty ? '<div><b>${esc(_safeTr(context, 'پەیوەندیی فریاگوزاری ١', 'طوارئ ١', 'ICE 1'))}:</b> ${esc(ice1)}</div>' : ''}
        ${ice2.isNotEmpty ? '<div><b>${esc(_safeTr(context, 'پەیوەندیی فریاگوزاری ٢', 'طوارئ ٢', 'ICE 2'))}:</b> ${esc(ice2)}</div>' : ''}
      </div>
      $qrImgTag
    </div>
    <div class="foot">${esc(_safeTr(context, 'بۆ پزیشکی فریاکەوتن: تەنها کۆدەکە سکان بکە بێ وشەی نهێنی', 'لطبيب الطوارئ: امسح الرمز بدون كلمة مرور', 'For Emergency Responders: Scan QR without password'))}</div>
  </div>
</body>
</html>
''';
    final blob = html.Blob([htmlDoc], 'text/html');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  void _toggleConditionChip(String condition) {
    final current = _chronicCtrl.text.trim();
    if (current.contains(condition)) {
      final parts = current
          .split('،')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != condition)
          .toList();
      _chronicCtrl.text = parts.join('، ');
    } else {
      _chronicCtrl.text =
          current.isEmpty ? condition : '$current، $condition';
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final dir = _safeDirection(context);
    return Directionality(
      textDirection: dir,
      child: Scaffold(
        backgroundColor: _RenmaEmergencyColors.surface,
        appBar: AppBar(
          backgroundColor: _RenmaEmergencyColors.emergencyRedDark,
          foregroundColor: Colors.white,
          title: Text(
            _safeTr(
              context,
              'پەساپۆرتی فریاگوزاریی ژیان (QR)',
              'جواز الطوارئ الطبي (QR)',
              'Life-Saving Emergency QR',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Live Emergency Card Preview (RepaintBoundary for PNG export)
                        RepaintBoundary(
                          key: _cardBoundaryKey,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [
                                  _RenmaEmergencyColors.emergencyRed,
                                  _RenmaEmergencyColors.emergencyRedDark,
                                ],
                                begin: Alignment.topRight,
                                end: Alignment.bottomLeft,
                              ),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(
                                  color: const Color(0xFFFCA5A5), width: 2),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x337F1D1D),
                                  blurRadius: 16,
                                  offset: Offset(0, 6),
                                ),
                              ],
                            ),
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.white.withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: const Icon(
                                        Icons.emergency_rounded,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'RENMA HEALTH • EMERGENCY ID',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.w900,
                                              fontSize: 14.5,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                          Text(
                                            _safeTr(
                                              context,
                                              'پەساپۆرتی فریاگوزاریی ژیان — بێ وشەی نهێنی',
                                              'بطاقة الطوارئ الطبية — بدون كلمة مرور',
                                              'Emergency Medical ID — No Password Needed',
                                            ),
                                            style: const TextStyle(
                                              color: Color(0xFFFECACA),
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 14, vertical: 8),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        _bloodType.isEmpty ? '?' : _bloodType,
                                        style: const TextStyle(
                                          color:
                                              _RenmaEmergencyColors.emergencyRed,
                                          fontWeight: FontWeight.w900,
                                          fontSize: 22,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                const Divider(color: Colors.white24, height: 1),
                                const SizedBox(height: 14),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _nameCtrl.text.trim().isEmpty
                                                ? widget.patientName
                                                : _nameCtrl.text.trim(),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          _cardLine(
                                            _safeTr(context, 'هەستیاری',
                                                'الحساسية', 'Allergies'),
                                            _allergiesCtrl.text.trim().isEmpty
                                                ? _safeTr(context, 'هیچ نییە',
                                                    'لا يوجد', 'None')
                                                : _allergiesCtrl.text.trim(),
                                          ),
                                          _cardLine(
                                            _safeTr(
                                                context,
                                                'نەخۆشیی درێژخایەن',
                                                'أمراض مزمنة',
                                                'Conditions'),
                                            _chronicCtrl.text.trim().isEmpty
                                                ? _safeTr(context, 'هیچ نییە',
                                                    'لا يوجد', 'None')
                                                : _chronicCtrl.text.trim(),
                                          ),
                                          _cardLine(
                                            _safeTr(context, 'دەرمانەکان',
                                                'الأدوية', 'Medications'),
                                            _medsCtrl.text.trim().isEmpty
                                                ? _safeTr(context, 'هیچ نییە',
                                                    'لا يوجد', 'None')
                                                : _medsCtrl.text.trim(),
                                          ),
                                          if (_contact1PhoneCtrl.text
                                              .trim()
                                              .isNotEmpty)
                                            _cardLine(
                                              _safeTr(
                                                  context,
                                                  'پەیوەندیی خێرا ١',
                                                  'اتصال طوارئ ١',
                                                  'ICE 1'),
                                              '${_contact1NameCtrl.text.trim()} (${_contact1PhoneCtrl.text.trim()})',
                                            ),
                                          if (_contact2PhoneCtrl.text
                                              .trim()
                                              .isNotEmpty)
                                            _cardLine(
                                              _safeTr(
                                                  context,
                                                  'پەیوەندیی خێرا ٢',
                                                  'اتصال طوارئ ٢',
                                                  'ICE 2'),
                                              '${_contact2NameCtrl.text.trim()} (${_contact2PhoneCtrl.text.trim()})',
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Container(
                                      width: 112,
                                      height: 112,
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: _loadingQr
                                          ? const Center(
                                              child: CircularProgressIndicator(
                                                  strokeWidth: 2),
                                            )
                                          : (_qrBytes != null
                                              ? Image.memory(
                                                  _qrBytes!,
                                                  fit: BoxFit.contain,
                                                )
                                              : const Icon(
                                                  Icons.qr_code_2_rounded,
                                                  size: 70,
                                                  color: _RenmaEmergencyColors
                                                      .emergencyRedDark,
                                                )),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Action Buttons: Download PNG & Print Card
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: _downloadCardPng,
                              icon: const Icon(Icons.download_rounded),
                              label: Text(
                                _safeTr(
                                  context,
                                  'داگرتن وەک وێنە (بۆ شاشەی داخراو)',
                                  'تنزيل كصورة (لشاشة القفل)',
                                  'Download PNG (Lock Screen)',
                                ),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: _RenmaEmergencyColors.navy,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 13),
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: _printEmergencyCard,
                              icon: const Icon(Icons.print_rounded),
                              label: Text(
                                _safeTr(
                                  context,
                                  'پرێنتکردنی کارت (بۆ جزدان / جانتا)',
                                  'طباعة البطاقة (للمحفظة / الحقيبة)',
                                  'Print Card (Wallet / Bag)',
                                ),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900),
                              ),
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    _RenmaEmergencyColors.emergencyRedDark,
                                side: const BorderSide(
                                    color:
                                        _RenmaEmergencyColors.emergencyRedDark,
                                    width: 1.5),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 13),
                              ),
                            ),
                          ],
                        ),

                        if (!widget.isFamilyMemberCard) ...[
                          const SizedBox(height: 18),
                          // 2. Editable Form
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _RenmaEmergencyColors.border,
                                  width: 1.5),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  _safeTr(
                                    context,
                                    'زانیارییە پزیشکییەکانی فریاگوزاری',
                                    'بيانات الطوارئ الطبية',
                                    'Emergency Medical Information',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: _RenmaEmergencyColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _nameCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: _safeTr(context, 'ناوی تەواو',
                                        'الاسم الكامل', 'Full name'),
                                    prefixIcon:
                                        const Icon(Icons.person_outline_rounded),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _safeTr(context, 'جۆری خوێن (Blood Type):',
                                      'فصيلة الدم:', 'Blood Type:'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                    color: _RenmaEmergencyColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _bloodTypes.map((bt) {
                                    final selected = _bloodType == bt;
                                    return ChoiceChip(
                                      selected: selected,
                                      selectedColor:
                                          _RenmaEmergencyColors.emergencyRed,
                                      label: Text(
                                        bt,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 15,
                                          color: selected
                                              ? Colors.white
                                              : _RenmaEmergencyColors.ink,
                                        ),
                                      ),
                                      onSelected: (_) =>
                                          setState(() => _bloodType = bt),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 14),
                                TextField(
                                  controller: _allergiesCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: _safeTr(
                                      context,
                                      'هەستیاریی مەترسیدار بە دەرمان یان خواردن',
                                      'الحساسية الخطيرة للأدوية أو الطعام',
                                      'Critical drug or food allergies',
                                    ),
                                    hintText: _safeTr(
                                      context,
                                      'بۆ نموونە: پەنسلین، ئەسپرین، پاقلە...',
                                      'مثال: البنسلين، الأسبرين...',
                                      'e.g., Penicillin, Aspirin...',
                                    ),
                                    prefixIcon: const Icon(
                                        Icons.warning_amber_rounded,
                                        color: Colors.deepOrange),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _safeTr(
                                    context,
                                    'نەخۆشییە درێژخایەنەکان (هەڵبژاردنی خێرا):',
                                    'الأمراض المزمنة (اختيار سريع):',
                                    'Chronic conditions (quick select):',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: _RenmaEmergencyColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 7,
                                  runSpacing: 7,
                                  children: _commonConditions.map((cond) {
                                    final active =
                                        _chronicCtrl.text.contains(cond);
                                    return FilterChip(
                                      selected: active,
                                      selectedColor:
                                          _RenmaEmergencyColors.navy,
                                      checkmarkColor: Colors.white,
                                      label: Text(
                                        cond,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                          color: active
                                              ? Colors.white
                                              : _RenmaEmergencyColors.ink,
                                        ),
                                      ),
                                      onSelected: (_) =>
                                          _toggleConditionChip(cond),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 10),
                                TextField(
                                  controller: _chronicCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: _safeTr(
                                      context,
                                      'نەخۆشیی درێژخایەن (دەق)',
                                      'الأمراض المزمنة',
                                      'Chronic conditions',
                                    ),
                                    prefixIcon: const Icon(
                                        Icons.monitor_heart_outlined),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _medsCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: _safeTr(
                                      context,
                                      'دەرمانە بەردەوامەکانی ڕۆژانە',
                                      'الأدوية اليومية المستمرة',
                                      'Current daily medications',
                                    ),
                                    prefixIcon: const Icon(
                                        Icons.medication_outlined),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                const Divider(),
                                const SizedBox(height: 10),
                                Text(
                                  _safeTr(
                                    context,
                                    'کەسانی نزیک بۆ پەیوەندیی خێرا لە کاتی فریاکەوتندا:',
                                    'جهات اتصال الطوارئ:',
                                    'Emergency Contacts (ICE):',
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                    color: _RenmaEmergencyColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _contact1NameCtrl,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          labelText: _safeTr(context,
                                              'ناوی کەسی ١', 'الاسم ١', 'Name 1'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _contact1PhoneCtrl,
                                        keyboardType: TextInputType.phone,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          labelText: _safeTr(context,
                                              'مۆبایلی ١', 'الهاتف ١', 'Phone 1'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _contact2NameCtrl,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          labelText: _safeTr(context,
                                              'ناوی کەسی ٢', 'الاسم ٢', 'Name 2'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: TextField(
                                        controller: _contact2PhoneCtrl,
                                        keyboardType: TextInputType.phone,
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          labelText: _safeTr(context,
                                              'مۆبایلی ٢', 'الهاتف ٢', 'Phone 2'),
                                          border: OutlineInputBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _noteCtrl,
                                  onChanged: (_) => setState(() {}),
                                  decoration: InputDecoration(
                                    labelText: _safeTr(
                                      context,
                                      'تێبینیی تایبەت بۆ پزیشکی فریاکەوتن',
                                      'ملاحظة خاصة لطبيب الطوارئ',
                                      'Special note for emergency doctor',
                                    ),
                                    border: OutlineInputBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
                                  ),
                                ),
                                const SizedBox(height: 18),
                                FilledButton.icon(
                                  onPressed: _saving ? null : _savePassport,
                                  icon: _saving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white),
                                        )
                                      : const Icon(Icons.save_rounded),
                                  label: Text(
                                    _safeTr(
                                      context,
                                      'پاشەکەوتکردن و دروستکردنی کۆدی QR',
                                      'حفظ وتحديث رمز QR',
                                      'Save & Generate QR Code',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 15.5,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor:
                                        _RenmaEmergencyColors.emergencyRed,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 15),
                                    shape: RoundedRectangleBorder(
                                        borderRadius:
                                            BorderRadius.circular(14)),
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
      ),
    );
  }

  Widget _cardLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12.5,
            height: 1.4,
            fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
          ),
          children: [
            TextSpan(
              text: '$label: ',
              style: const TextStyle(
                color: Color(0xFFFECACA),
                fontWeight: FontWeight.w800,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// 2. FAMILY HEALTH GUARDIAN SCREEN (دۆخی چاودێریی خێزان)
// ============================================================================
class RenmaFamilyGuardianScreen extends StatefulWidget {
  const RenmaFamilyGuardianScreen({
    super.key,
    required this.guardianName,
    required this.guardianPhone,
  });

  final String guardianName;
  final String guardianPhone;

  @override
  State<RenmaFamilyGuardianScreen> createState() =>
      _RenmaFamilyGuardianScreenState();
}

class _RenmaFamilyGuardianScreenState extends State<RenmaFamilyGuardianScreen> {
  static const String _table = 'renma_family_members';
  static const List<String> _relations = [
    'دایک',
    'باوک',
    'منداڵ',
    'هاوسەر',
    'برا / خوشک',
    'باپیر / داپیر',
  ];
  static const List<String> _bloodTypes = [
    'دیارینەکراو',
    'O+',
    'O-',
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
  ];

  List<Map<String, dynamic>> _members = [];
  bool _loading = true;

  String get _localKey {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? '';
    final phone = widget.guardianPhone.trim();
    return 'renma_family_members_${uid.isNotEmpty ? uid : (phone.isNotEmpty ? phone : 'default')}';
  }

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    List<Map<String, dynamic>> loaded = [];
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_localKey];
        if (raw != null && raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            loaded = decoded
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
          }
        }
      } catch (_) {}
    }

    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final rows = await Supabase.instance.client
            .from(_table)
            .select()
            .eq('guardian_profile_id', user.id)
            .order('created_at', ascending: false);
        loaded = List<Map<String, dynamic>>.from(rows);
        if (kIsWeb) {
          html.window.localStorage[_localKey] = jsonEncode(loaded);
        }
      }
    } catch (_) {
      // Offline / SQL not yet run — keep localStorage list cleanly.
    }

    if (mounted) {
      setState(() {
        _members = loaded;
        _loading = false;
      });
    }
  }

  void _saveLocalList() {
    if (!kIsWeb) return;
    try {
      html.window.localStorage[_localKey] = jsonEncode(_members);
    } catch (_) {}
  }

  Future<void> _showAddOrEditMemberDialog({
    Map<String, dynamic>? existing,
  }) async {
    final bool isEdit = existing != null;
    final nameCtrl = TextEditingController(
      text: isEdit ? (existing['full_name'] ?? '').toString() : '',
    );
    final ageCtrl = TextEditingController(
      text: isEdit ? (existing['age'] ?? '').toString() : '',
    );
    final phoneCtrl = TextEditingController(
      text: isEdit
          ? (existing['phone'] ?? '').toString()
          : widget.guardianPhone,
    );
    final allergiesCtrl = TextEditingController(
      text: isEdit ? (existing['allergies'] ?? '').toString() : '',
    );
    final chronicCtrl = TextEditingController(
      text: isEdit ? (existing['chronic_conditions'] ?? '').toString() : '',
    );
    final medsCtrl = TextEditingController(
      text: isEdit ? (existing['medications'] ?? '').toString() : '',
    );

    String relation = isEdit
        ? (existing['relation'] ?? 'منداڵ').toString()
        : 'دایک';
    if (!_relations.contains(relation)) relation = _relations.first;

    String bloodType = isEdit && (existing['blood_type'] ?? '').toString().isNotEmpty
        ? existing['blood_type'].toString()
        : 'دیارینەکراو';
    if (!_bloodTypes.contains(bloodType)) bloodType = 'دیارینەکراو';

    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: _safeDirection(context),
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(Icons.family_restroom_rounded,
                      color: _RenmaEmergencyColors.navy, size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEdit
                          ? _safeTr(context, 'دەستکاری ئەندامی خێزان',
                              'تعديل فرد العائلة', 'Edit family member')
                          : _safeTr(context, 'زیادکردنی ئەندامی خێزان',
                              'إضافة فرد للعائلة', 'Add family member'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17.5,
                        color: _RenmaEmergencyColors.navy,
                      ),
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
                      TextField(
                        controller: nameCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _safeTr(context, 'ناوی تەواو',
                              'الاسم الكامل', 'Full name'),
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: relation,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _safeTr(context, 'پەیوەندی',
                                    'صلة القرابة', 'Relation'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                isDense: true,
                              ),
                              items: _relations
                                  .map((r) => DropdownMenuItem(
                                      value: r, child: Text(r)))
                                  .toList(),
                              onChanged: saving
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setDialogState(() => relation = v);
                                      }
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: ageCtrl,
                              enabled: !saving,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: _safeTr(
                                    context, 'تەمەن', 'العمر', 'Age'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: bloodType,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _safeTr(context, 'جۆری خوێن',
                                    'فصيلة الدم', 'Blood type'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                isDense: true,
                              ),
                              items: _bloodTypes
                                  .map((b) => DropdownMenuItem(
                                      value: b, child: Text(b)))
                                  .toList(),
                              onChanged: saving
                                  ? null
                                  : (v) {
                                      if (v != null) {
                                        setDialogState(() => bloodType = v);
                                      }
                                    },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: phoneCtrl,
                              enabled: !saving,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: _safeTr(context, 'مۆبایل',
                                    'الهاتف', 'Phone'),
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14)),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: allergiesCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _safeTr(context, 'هەستیاری بە دەرمان',
                              'حساسية الأدوية', 'Drug allergies'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: chronicCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _safeTr(context, 'نەخۆشیی درێژخایەن',
                              'الأمراض المزمنة', 'Chronic conditions'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: medsCtrl,
                        enabled: !saving,
                        decoration: InputDecoration(
                          labelText: _safeTr(context, 'دەرمانە بەردەوامەکان',
                              'الأدوية المستمرة', 'Daily medications'),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(
                      _safeTr(context, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: _RenmaEmergencyColors.navy),
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    isEdit
                        ? _safeTr(context, 'نوێکردنەوە', 'تحديث', 'Update')
                        : _safeTr(context, 'زیادکردن', 'إضافة', 'Add'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          final name = nameCtrl.text.trim();
                          if (name.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(_safeTr(
                                  context,
                                  'تکایە ناوی ئەندامەکە بنووسە.',
                                  'يرجى إدخال الاسم.',
                                  'Please enter full name.')),
                              backgroundColor: Colors.orange,
                            ));
                            return;
                          }
                          setDialogState(() => saving = true);
                          final record = <String, dynamic>{
                            'full_name': name,
                            'relation': relation,
                            'age': ageCtrl.text.trim(),
                            'phone': phoneCtrl.text.trim(),
                            'blood_type':
                                bloodType == 'دیارینەکراو' ? '' : bloodType,
                            'allergies': allergiesCtrl.text.trim(),
                            'chronic_conditions': chronicCtrl.text.trim(),
                            'medications': medsCtrl.text.trim(),
                            'emergency_phone': widget.guardianPhone,
                          };

                          bool cloudDone = false;
                          try {
                            final user =
                                Supabase.instance.client.auth.currentUser;
                            if (user != null) {
                              if (isEdit &&
                                  !(existing['id']
                                      .toString()
                                      .startsWith('LOCAL-'))) {
                                await Supabase.instance.client
                                    .from(_table)
                                    .update({
                                      ...record,
                                      'updated_at':
                                          DateTime.now().toUtc().toIso8601String(),
                                    })
                                    .eq('id', existing['id'].toString());
                              } else {
                                await Supabase.instance.client
                                    .from(_table)
                                    .insert({
                                  ...record,
                                  'guardian_profile_id': user.id,
                                });
                              }
                              cloudDone = true;
                            }
                          } catch (_) {}

                          if (cloudDone) {
                            await _loadMembers();
                          } else {
                            setState(() {
                              if (isEdit) {
                                final idx = _members.indexWhere((m) =>
                                    m['id'].toString() ==
                                    existing['id'].toString());
                                if (idx >= 0) {
                                  _members[idx] = {
                                    ..._members[idx],
                                    ...record,
                                  };
                                }
                              } else {
                                _members.insert(0, {
                                  'id':
                                      'LOCAL-${DateTime.now().millisecondsSinceEpoch}',
                                  ...record,
                                });
                              }
                            });
                            _saveLocalList();
                          }
                          if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        },
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      nameCtrl.dispose();
      ageCtrl.dispose();
      phoneCtrl.dispose();
      allergiesCtrl.dispose();
      chronicCtrl.dispose();
      medsCtrl.dispose();
    }
  }

  Future<void> _deleteMember(Map<String, dynamic> member) async {
    final id = (member['id'] ?? '').toString();
    try {
      if (!id.startsWith('LOCAL-')) {
        await Supabase.instance.client.from(_table).delete().eq('id', id);
      }
    } catch (_) {}
    setState(() {
      _members.removeWhere((m) => m['id'].toString() == id);
    });
    _saveLocalList();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _safeDirection(context),
      child: Scaffold(
        backgroundColor: _RenmaEmergencyColors.surface,
        appBar: AppBar(
          backgroundColor: _RenmaEmergencyColors.navy,
          foregroundColor: Colors.white,
          title: Text(
            _safeTr(
              context,
              'چاودێریی تەندروستیی خێزان',
              'رعاية صحة العائلة',
              'Family Health Guardian',
            ),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          actions: [
            IconButton(
              onPressed: () => _showAddOrEditMemberDialog(),
              tooltip: _safeTr(context, 'زیادکردنی ئەندام', 'إضافة فرد', 'Add'),
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showAddOrEditMemberDialog(),
          backgroundColor: _RenmaEmergencyColors.navy,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add_rounded),
          label: Text(
            _safeTr(context, 'زیادکردنی ئەندامی خێزان', 'إضافة فرد للعائلة',
                'Add Family Member'),
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [
                                _RenmaEmergencyColors.navyLight,
                                _RenmaEmergencyColors.navy,
                              ],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              const CircleAvatar(
                                radius: 26,
                                backgroundColor: Colors.white24,
                                child: Icon(Icons.family_restroom_rounded,
                                    color: Colors.white, size: 30),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _safeTr(
                                        context,
                                        'هەموو خێزانەکەت لەژێر یەک هەژماردا',
                                        'جميع أفراد عائلتك في حساب واحد',
                                        'Your whole family under one account',
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 16.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _safeTr(
                                        context,
                                        'پرۆفایل، کارتی فریاگوزاری (QR)، فەحس و نۆرەگرتن بۆ دایک، باوک و منداڵەکانت بە یەک کلیک.',
                                        'ملفات، بطاقات طوارئ QR، فحوصات وحجوزات لوالديك وأطفالك بنقرة واحدة.',
                                        'Profiles, Emergency QR cards, medical records, and bookings for parents & children.',
                                      ),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (_members.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(32),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: _RenmaEmergencyColors.border,
                                  width: 1.5),
                            ),
                            child: Column(
                              children: [
                                const Icon(Icons.groups_2_outlined,
                                    size: 52, color: _RenmaEmergencyColors.navy),
                                const SizedBox(height: 12),
                                Text(
                                  _safeTr(
                                    context,
                                    'هێشتا هیچ ئەندامێکی خێزانت زیاد نەکردووە',
                                    'لم تضف أي فرد من العائلة بعد',
                                    'No family members added yet',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: _RenmaEmergencyColors.navy,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _safeTr(
                                    context,
                                    'دەتوانیت دایک، باوک یان منداڵەکانت زیاد بکەیت و کارتی فریاگوزاریی QR بۆ جانتای قوتابخانە یان جزدانەکەیان چاپ بکەیت.',
                                    'يمكنك إضافة والديك أو أطفالك وطباعة بطاقة الطوارئ QR لحقيبة المدرسة أو المحفظة.',
                                    'Add parents or children and print an Emergency QR card for school bags or wallets.',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.black54, fontSize: 13),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._members.map((m) {
                            final name = (m['full_name'] ?? '').toString();
                            final rel = (m['relation'] ?? '').toString();
                            final age = (m['age'] ?? '').toString();
                            final blood = (m['blood_type'] ?? '').toString();
                            final phone = (m['phone'] ?? widget.guardianPhone)
                                .toString();
                            final chronic =
                                (m['chronic_conditions'] ?? '').toString();

                            return Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                    color: _RenmaEmergencyColors.navy,
                                    width: 1.4),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x0A071F73),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundColor:
                                            _RenmaEmergencyColors.navy,
                                        child: Text(
                                          blood.isNotEmpty ? blood : '♥',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              style: const TextStyle(
                                                fontSize: 17.5,
                                                fontWeight: FontWeight.w900,
                                                color:
                                                    _RenmaEmergencyColors.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '$rel${age.isNotEmpty ? ' • $age ${_safeTr(context, 'ساڵ', 'سنة', 'yrs')}' : ''}${chronic.isNotEmpty ? ' • $chronic' : ''}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                color: Colors.black54,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: _safeTr(context, 'دەستکاری',
                                            'تعديل', 'Edit'),
                                        onPressed: () =>
                                            _showAddOrEditMemberDialog(
                                                existing: m),
                                        icon: const Icon(Icons.edit_outlined,
                                            color: _RenmaEmergencyColors.navy),
                                      ),
                                      IconButton(
                                        tooltip: _safeTr(context, 'سڕینەوە',
                                            'حذف', 'Delete'),
                                        onPressed: () => _deleteMember(m),
                                        icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            color: Colors.redAccent),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  const Divider(height: 1),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      FilledButton.icon(
                                        style: FilledButton.styleFrom(
                                          backgroundColor: _RenmaEmergencyColors
                                              .emergencyRed,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  RenmaEmergencyPassportScreen(
                                                patientName: name,
                                                patientPhone:
                                                    widget.guardianPhone,
                                                initialMemberData: m,
                                                isFamilyMemberCard: true,
                                              ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                            Icons.qr_code_2_rounded,
                                            size: 18),
                                        label: Text(
                                          _safeTr(context, 'کارتی فریاگوزاری QR',
                                              'بطاقة طوارئ QR', 'Emergency QR'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 13),
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              _RenmaEmergencyColors.green,
                                          side: const BorderSide(
                                              color:
                                                  _RenmaEmergencyColors.green,
                                              width: 1.3),
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  MedicalRecordsScreen(
                                                patientPhone: phone,
                                                patientName: name,
                                                isDoctorUnlocked: false,
                                              ),
                                            ),
                                          );
                                        },
                                        icon: const Icon(Icons.biotech_rounded,
                                            size: 18),
                                        label: Text(
                                          _safeTr(context, 'فەحس و ڕاپۆرتەکان',
                                              'الفحوصات والتقارير', 'Records'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 13),
                                        ),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              _RenmaEmergencyColors.navy,
                                          side: const BorderSide(
                                              color: _RenmaEmergencyColors.navy,
                                              width: 1.3),
                                        ),
                                        onPressed: () {
                                          Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (_) =>
                                                  const BookAppointmentScreen(),
                                            ),
                                          );
                                        },
                                        icon: const Icon(
                                            Icons.calendar_month_rounded,
                                            size: 18),
                                        label: Text(
                                          _safeTr(context, 'نۆرەگرتن',
                                              'حجز موعد', 'Book'),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900,
                                              fontSize: 13),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
