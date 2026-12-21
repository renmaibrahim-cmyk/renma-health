// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'renma_pharmacy_main_bridge_preview.dart';
import 'dart:convert';
import 'dart:html' as html;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'book_appointment_screen.dart';
import 'doctor_portal_screen_chat_approval_preview.dart';
import 'doctor_register_screen.dart';
import 'facebook_home.dart';
import 'renma_language.dart';
import 'renma_dentist_dashboard.dart';
import 'renma_owner_dashboard.dart';

import 'renma_secretary_portal_chat_preview.dart';
import 'renma_smart_ads.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  // WhatsApp-inspired green palette
  static const Color navyDark = Color(0xFF075E54);
  static const Color doctorBlue = Color(0xFF128C7E);
  static const Color whatsappBright = Color(0xFF25D366);
  static const Color greenSurface = Color(0xFFEFF7F3);
  static const Color greenFieldFill = Color(0xFFF6FBF8);
  static const Color greenBorder = Color(0xFF9AD3BC);
  static const Color goldAccent = Color(0xFFD4AF37);
  late TabController _tabController;

  // فۆرمی نەخۆش
  final TextEditingController _patientPhoneCtrl = TextEditingController();
  final TextEditingController _patientPasswordCtrl = TextEditingController();
  final TextEditingController _patientNameCtrl = TextEditingController();
  final TextEditingController _patientAgeCtrl = TextEditingController();
  bool _isNewPatientRegister = false;
  bool _showLegacyPatientPassword = false;
  bool _patientBusy = false;
  bool _obscurePatientPass = true;

  // زیادکراوەی سکرتێر؛ فۆرمە ڕەسەنەکانی پزیشک و نەخۆش نەگۆڕدراون.
  bool _secretarySelected = false;
  bool _secretaryRegister = false;
  bool _secretaryBusy = false;
  bool _obscureSecretaryPassword = true;
  final _secretaryEmailCtrl = TextEditingController();
  final _secretaryPasswordCtrl = TextEditingController();
  final _secretaryNameCtrl = TextEditingController();
  final _secretaryPhoneCtrl = TextEditingController();

  // RENMA pharmacy: same Supabase login, an independent doctor-specialty gate.
  bool _pharmacySelected = false;
  bool _pharmacyBusy = false;
  bool _obscurePharmacyPassword = true;
  final _pharmacyEmailCtrl = TextEditingController();
  final _pharmacyPasswordCtrl = TextEditingController();

  // RENMA dentist: same Supabase login, specialty == 'ددان' gate.
  bool _dentistSelected = false;
  bool _dentistBusy = false;
  bool _obscureDentistPassword = true;
  final _dentistEmailCtrl = TextEditingController();
  final _dentistPasswordCtrl = TextEditingController();

  // فۆرمی دکتۆر
  final TextEditingController _doctorIdOrPhoneCtrl = TextEditingController();
  final TextEditingController _doctorPasswordCtrl = TextEditingController();
  bool _obscureDoctorPass = true;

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

  InputDecoration _greenInputDecoration({
    required String labelText,
    IconData? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: const TextStyle(
        color: navyDark,
        fontWeight: FontWeight.w700,
      ),
      filled: true,
      fillColor: greenFieldFill,
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, color: doctorBlue),
      suffixIcon: suffixIcon,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: greenBorder, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: navyDark, width: 2),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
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
                titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                title: Row(
                  children: [
                    const Icon(
                      Icons.public_rounded,
                      color: doctorBlue,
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
                          fontWeight: FontWeight.w800,
                          color: navyDark,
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
                                  ? doctorBlue.withValues(alpha: 0.11)
                                  : greenFieldFill,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? doctorBlue
                                    : greenBorder,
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
                                        ? doctorBlue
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
                                          : navyDark,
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
                                          ? doctorBlue
                                          : navyDark,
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
                                      ? doctorBlue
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

  Widget _buildLanguageButton() {
    final controller = RenmaLanguageScope.watch(context);

    return Tooltip(
      message: _tr('زمان', 'اللغة', 'Language'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _showLanguagePicker,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.38),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.public_rounded,
                  color: Colors.white,
                  size: 27,
                ),
                const SizedBox(width: 8),
                Text(
                  controller.shortLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.5,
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
    );
  }

  void _handleTabChange() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_handleTabChange);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    _patientPhoneCtrl.dispose();
    _patientPasswordCtrl.dispose();
    _patientNameCtrl.dispose();
    _patientAgeCtrl.dispose();
    _doctorIdOrPhoneCtrl.dispose();
    _doctorPasswordCtrl.dispose();
    _secretaryEmailCtrl.dispose();
    _secretaryPasswordCtrl.dispose();
    _secretaryNameCtrl.dispose();
    _secretaryPhoneCtrl.dispose();
    _pharmacyEmailCtrl.dispose();
    _pharmacyPasswordCtrl.dispose();
    _dentistEmailCtrl.dispose();
    _dentistPasswordCtrl.dispose();
    super.dispose();
  }

  void _showAccountCreatedDialog({
    required String title,
    required String name,
    required String generatedId,
    required VoidCallback onProceed,
  }) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: whatsappBright, size: 28),
              SizedBox(width: 8),
              Text('هەژمارەکەت سەرکەوتووانە دروستکرا 🎉', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('بەڕێز ($name)، سیستەم ئەم ناسنامەیەی بۆ دیاری کردیت کە لە هەمان کاتدا وشەی نهێنیشتە:'),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: greenFieldFill,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: doctorBlue, width: 1.5),
                ),
                child: Column(
                  children: [
                    const Text('ناسنامە و وشەی نهێنی تۆ (ID & Password):', style: TextStyle(fontSize: 12, color: Colors.black54)),
                    const SizedBox(height: 6),
                    SelectableText(
                      generatedId,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: navyDark, letterSpacing: 1.5),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: generatedId));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('کۆپی کرا! لە شوێنێکی پارێزراو پاشەکەوتی بکە.'), backgroundColor: doctorBlue),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('کۆپیکردنی کۆدەکە'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: navyDark, elevation: 0),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text('تێبینی: لەمەودوا دەتوانیت بە ژمارەی مۆبایلەکەت و ئەم کۆدە بچیتە ژوورەوە.', style: TextStyle(fontSize: 11, color: Colors.black54)),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                onProceed();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('چوونەژوورەوەی دەستبەجێ', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  String _normalizePhone(String phone) {
    var clean = phone.trim();
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    for (var i = 0; i < 10; i++) {
      clean = clean.replaceAll(eastern[i], '$i').replaceAll(persian[i], '$i');
    }
    return clean.replaceAll(RegExp(r'[^0-9]'), '');
  }

  String _patientAuthEmail(String phone) {
    final normalized = _normalizePhone(phone);
    return '$normalized@patient.renma.app';
  }

  String _instantPatientPassword(String normalizedPhone) {
    return 'RNM-PHONE-$normalizedPhone-964';
  }

  Future<void> _cacheActivePatient(User user) async {
    final meta = user.userMetadata ?? const <String, dynamic>{};
    final patientData = <String, dynamic>{
      'fullName': (meta['fullName'] ?? meta['full_name'] ?? 'نەخۆشی بەڕێز').toString(),
      'phone': (meta['phone'] ?? '').toString(),
      'age': (meta['age'] ?? '').toString(),
      'healthId': (meta['healthId'] ?? '').toString(),
    };

    if (kIsWeb) {
      html.window.localStorage['renma_active_user'] = jsonEncode(patientData);
    }
  }

  void _openPatientHomeAndBookDoctor({bool openBookingDirectly = true}) {
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const FacebookHome()),
    );
    if (openBookingDirectly) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BookAppointmentScreen()),
      );
    }
  }

  // --- چوونەژوورەوەی خێرای نەخۆش تەنها بە ژمارەی مۆبایل (لەگەڵ پاراستنی هەژمارە کۆنەکان) ---
  Future<void> _submitPatient() async {
    if (_patientBusy) return;
    final phone = _patientPhoneCtrl.text.trim();
    final normalizedPhone = _normalizePhone(phone);

    if (normalizedPhone.length < 7) {
      _showSnack(
        _tr('تکایە ژمارەی مۆبایلێکی دروست بنووسە', 'يرجى إدخال رقم هاتف صحيح', 'Please enter a valid mobile number'),
        Colors.orange,
      );
      return;
    }

    final authEmail = _patientAuthEmail(normalizedPhone);
    setState(() => _patientBusy = true);

    try {
      // ١) ئەگەر نەخۆش ویستی بە وشەی نهێنییە کۆنەکەی بچێتە ژوورەوە
      if (_showLegacyPatientPassword && !_isNewPatientRegister) {
        final password = _patientPasswordCtrl.text.trim();
        if (password.isEmpty) {
          _showSnack('تکایە کۆدی هەژمار / وشەی نهێنی بنووسە', Colors.orange);
          return;
        }
        final authResponse = await Supabase.instance.client.auth.signInWithPassword(
          email: authEmail,
          password: password,
        );
        final user = authResponse.user;
        if (user == null) throw Exception('چوونەژوورەوە سەرکەوتوو نەبوو.');
        final role = (user.userMetadata?['role'] ?? '').toString();
        if (role == 'doctor') {
          await Supabase.instance.client.auth.signOut();
          _showSnack('ئەم ژمارەیە هی هەژماری پزیشکە، نەک نەخۆش.', Colors.redAccent);
          return;
        }
        await _cacheActivePatient(user);
        _openPatientHomeAndBookDoctor(openBookingDirectly: true);
        return;
      }

      // ٢) چوونەژوورەوەی خێرا و ئۆتۆماتیکی تەنها بە ژمارەی مۆبایل
      final doctorWithPhone = await Supabase.instance.client
          .from('doctors')
          .select('id')
          .eq('phone', phone)
          .maybeSingle();

      if (doctorWithPhone != null) {
        _showSnack(
          'ئەم ژمارە مۆبایلە بۆ پزیشک تۆمارکراوە! ناتوانیت وەک نەخۆش بەکاری بهێنیت.',
          Colors.redAccent,
        );
        return;
      }

      final instantPass = _instantPatientPassword(normalizedPhone);

      // سەرەتا هەوڵی چوونەژوورەوەی خێرا دەدەین ئەگەر پێشتر بەم شێوازە تۆمارکرابێت
      try {
        final signInRes = await Supabase.instance.client.auth.signInWithPassword(
          email: authEmail,
          password: instantPass,
        );
        final existingUser = signInRes.user;
        if (existingUser != null) {
          final role = (existingUser.userMetadata?['role'] ?? '').toString();
          if (role == 'doctor') {
            await Supabase.instance.client.auth.signOut();
            _showSnack('ئەم ژمارەیە هی هەژماری پزیشکە، نەک نەخۆش.', Colors.redAccent);
            return;
          }
          await _cacheActivePatient(existingUser);
          _openPatientHomeAndBookDoctor(openBookingDirectly: true);
          return;
        }
      } on AuthException {
        // ئەگەر هەژمارەکە نەبوو یان بە وشەی نهێنی کۆن بوو، هەنگاوی خوارەوە چارەسەری دەکات
      }

      // ئەگەر هەژمارەکە نوێ بێت، ڕاستەوخۆ دروستی دەکەین و دەیباتە هەڵبژاردنی دکتۆر
      final typedName = _patientNameCtrl.text.trim();
      final displayName = typedName.isNotEmpty ? typedName : 'نەخۆش ($normalizedPhone)';
      final age = _patientAgeCtrl.text.trim();
      final healthId =
          'RNM-${normalizedPhone.length >= 4 ? normalizedPhone.substring(normalizedPhone.length - 4) : normalizedPhone}-${DateTime.now().millisecondsSinceEpoch.toString().substring(8)}';

      try {
        final signUpRes = await Supabase.instance.client.auth.signUp(
          email: authEmail,
          password: instantPass,
          data: {
            'fullName': displayName,
            'full_name': displayName,
            'phone': phone,
            'age': age.isNotEmpty ? age : 'دیاری نەکراوە',
            'healthId': healthId,
            'role': 'patient',
          },
        );
        final newUser = signUpRes.user;
        if (newUser == null) {
          throw Exception('دروستکردنی هەژمار سەرکەوتوو نەبوو.');
        }

        await Supabase.instance.client.from('profiles').upsert(
          {
            'id': newUser.id,
            'full_name': displayName,
            'phone': phone,
            'role': 'patient',
            'email': authEmail,
          },
          onConflict: 'id',
        );

        await _cacheActivePatient(newUser);
        _openPatientHomeAndBookDoctor(openBookingDirectly: true);
      } on AuthException catch (e) {
        final alreadyExists =
            e.code == 'user_already_exists' ||
            e.message.toLowerCase().contains('already registered');
        if (alreadyExists) {
          if (mounted) {
            setState(() {
              _showLegacyPatientPassword = true;
              _isNewPatientRegister = false;
            });
          }
          _showSnack(
            _tr(
              'ئەم ژمارەیە پێشتر بە کۆدی هەژمار تۆمارکراوە. تکایە وشەی نهێنی کۆنەکەت بنووسە.',
              'هذا الرقم مسجل مسبقاً برمز قديم. يرجى إدخال كلمة المرور السابقة.',
              'This number was registered with a previous password. Please enter it below.',
            ),
            Colors.orange,
          );
        } else {
          _showSnack('کێشە لە دروستکردنی هەژمار: ${e.message}', Colors.redAccent);
        }
      }
    } catch (e) {
      _showSnack('کێشە لە چوونەژوورەوە:\n$e', Colors.redAccent);
    } finally {
      if (mounted) setState(() => _patientBusy = false);
    }
  }

  // --- چوونەژوورەوەی پزیشک بە Supabase Auth ---
  Future<void> _submitDoctor() async {
    final email = _doctorIdOrPhoneCtrl.text.trim();
    final password = _doctorPasswordCtrl.text;

    if (email.isEmpty) {
      _showSnack('تکایە ئیمەیڵی پزیشک بنووسە', Colors.orange);
      return;
    }

    if (!email.contains('@')) {
      _showSnack('تکایە ئیمەیڵێکی دروست بنووسە', Colors.orange);
      return;
    }

    if (password.isEmpty) {
      _showSnack('تکایە وشەی نهێنی بنووسە', Colors.orange);
      return;
    }

    try {
      final authResponse =
          await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final user = authResponse.user;

      if (user == null) {
        throw Exception('چوونەژوورەوە سەرکەوتوو نەبوو.');
      }

      // RENMA OWNER add-only: verify permission server-side before doctor routing.
      // The existing doctor/patient/secretary flows below remain unchanged.
      try {
        final ownerAuthorized = await Supabase.instance.client
            .rpc('renma_owner_is_authorized_v1');
        if (ownerAuthorized == true) {
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => const RenmaOwnerDashboard(),
            ),
          );
          return;
        }
      } catch (ownerCheckError) {
        debugPrint('RENMA owner permission check: $ownerCheckError');
      }

      final doctorRow = await Supabase.instance.client
          .from('doctors')
          .select()
          .eq('profile_id', user.id)
          .maybeSingle();

      if (doctorRow == null) {
        await Supabase.instance.client.auth.signOut();

        if (!mounted) return;

        _showSnack(
          'هەژماری Auth هەیە، بەڵام پرۆفایلی پزیشک تۆمار نەکراوە. '
          'تکایە لە «دروستکردنی هەژماری پزیشکی نوێ» تۆماری تەواو بکە.',
          Colors.orange,
        );
        return;
      }

      final doctorModel = DoctorModel.fromMap(
        Map<String, dynamic>.from(doctorRow),
      );

      if (kIsWeb) {
        html.window.localStorage['renma_active_doctor'] =
            jsonEncode(doctorRow);
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => DoctorHomeScreen(
            doctor: doctorModel,
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;

      _showSnack(
        'ئیمەیڵ یان وشەی نهێنی هەڵەیە: ${e.message}',
        Colors.redAccent,
      );
    } catch (e) {
      if (!mounted) return;

      _showSnack(
        'کێشەیەک هەیە لە چوونەژوورەوە:\n$e',
        Colors.redAccent,
      );
    }
  }

  Future<void> _submitPharmacy() async {
    if (_pharmacyBusy) return;
    final email = _pharmacyEmailCtrl.text.trim();
    final password = _pharmacyPasswordCtrl.text;
    if (!email.contains('@') || password.isEmpty) {
      _showSnack(
        _tr('ئیمەیڵ و وشەی نهێنی دروست بنووسە.',
            'أدخل البريد الإلكتروني وكلمة المرور.',
            'Enter a valid email and password.'),
        Colors.orange,
      );
      return;
    }

    setState(() => _pharmacyBusy = true);
    var signedIn = false;
    try {
      final client = Supabase.instance.client;
      final response = await client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) throw StateError('Pharmacy sign-in failed.');
      signedIn = true;

      final doctor = await client.from('doctors')
          .select('specialty, specialty2')
          .eq('profile_id', user.id)
          .maybeSingle();
      final pharmacist = doctor != null &&
          ((doctor['specialty'] ?? '').toString().trim() == 'دەرمانساز' ||
           (doctor['specialty2'] ?? '').toString().trim() == 'دەرمانساز');
      if (!pharmacist) {
        await client.auth.signOut();
        signedIn = false;
        if (!mounted) return;
        _showSnack(_tr('ئەم هەژمارە وەک دەرمانساز تۆمار نەکراوە.',
            'هذا الحساب غير مسجل كصيدلي.',
            'This account is not registered as a pharmacist.'),
          Colors.orange);
        return;
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => const RenmaPharmacyMainBridgePreview(),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      _showSnack('${_tr('چوونەژوورەوەی دەرمانساز سەرکەوتوو نەبوو.',
          'فشل تسجيل دخول الصيدلي.',
          'Pharmacist sign-in failed.')} ${e.message}', Colors.redAccent);
    } catch (error) {
      if (signedIn) {
        try { await Supabase.instance.client.auth.signOut(); } catch (_) {}
      }
      if (!mounted) return;
      _showSnack('${_tr('پشکنینی هەژماری دەرمانساز سەرکەوتوو نەبوو.',
          'تعذر التحقق من حساب الصيدلي.',
          'Could not verify the pharmacist account.')} $error',
        Colors.redAccent);
    } finally {
      if (mounted) setState(() => _pharmacyBusy = false);
    }
  }

  Widget _buildPharmacyTab() {
    return SingleChildScrollView(
      child: Column(children: [
        TextField(
          controller: _pharmacyEmailCtrl,
          keyboardType: TextInputType.emailAddress,
          decoration: _greenInputDecoration(
            labelText: _tr('ئیمەیڵی دەرمانساز', 'البريد الإلكتروني للصيدلي', 'Pharmacist email'),
            prefixIcon: Icons.email_rounded,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _pharmacyPasswordCtrl,
          obscureText: _obscurePharmacyPassword,
          onSubmitted: (_) => _submitPharmacy(),
          decoration: _greenInputDecoration(
            labelText: _tr('وشەی نهێنی', 'كلمة المرور', 'Password'),
            prefixIcon: Icons.lock_rounded,
            suffixIcon: IconButton(
              icon: Icon(_obscurePharmacyPassword
                  ? Icons.visibility_off_rounded : Icons.visibility_rounded),
              onPressed: () => setState(
                () => _obscurePharmacyPassword = !_obscurePharmacyPassword,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _pharmacyBusy ? null : _submitPharmacy,
            icon: const Icon(Icons.local_pharmacy_rounded),
            style: ElevatedButton.styleFrom(
              backgroundColor: navyDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            label: Text(_pharmacyBusy
                ? _tr('پشکنینی هەژمار...', 'التحقق من الحساب...', 'Checking account...')
                : _tr('چوونەژوورەوەی دەرمانساز', 'دخول الصيدلي', 'Pharmacist login')),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          _tr('ئەم داشبۆردە هێشتا پێشبینینە؛ کۆگا و فرۆشتن داتای نموونەییە.',
              'هذه لوحة تجريبية؛ بيانات المخزون والمبيعات تجريبية.',
              'This is a preview; inventory and sales contain sample data.'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: Colors.black54),
        ),
      ]),
    );
  }

  Future<void> _submitDentist() async {
    if (_dentistBusy) return;
    final email = _dentistEmailCtrl.text.trim();
    final password = _dentistPasswordCtrl.text;
    if (!email.contains('@') || password.isEmpty) {
      _showSnack(
        _tr('ئیمەیڵ و وشەی نهێنی دروست بنووسە.',
            'أدخل البريد الإلكتروني وكلمة المرور.',
            'Enter a valid email and password.'),
        Colors.orange,
      );
      return;
    }

    setState(() => _dentistBusy = true);
    var signedIn = false;
    try {
      final client = Supabase.instance.client;
      final response = await client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final user = response.user;
      if (user == null) throw StateError('Dentist sign-in failed.');
      signedIn = true;

      final doctor = await client
          .from('doctors')
          .select()
          .eq('profile_id', user.id)
          .maybeSingle();

      final isDentist = doctor != null &&
          ((doctor['specialty'] ?? '').toString().trim() == 'ددان' ||
              (doctor['specialty2'] ?? '').toString().trim() == 'ددان');

      if (!isDentist) {
        await client.auth.signOut();
        signedIn = false;
        if (!mounted) return;
        _showSnack(
          _tr('ئەم هەژمارە وەک ددانساز (پسپۆڕی ددان) تۆمار نەکراوە.',
              'هذا الحساب غير مسجل كطبيب أسنان.',
              'This account is not registered as a dentist.'),
          Colors.orange,
        );
        return;
      }

      if (kIsWeb) {
        html.window.localStorage['renma_active_doctor'] = jsonEncode(doctor);
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => RenmaDentistDashboard(
            doctorRow: Map<String, dynamic>.from(doctor),
          ),
        ),
      );
    } on AuthException catch (e) {
      if (!mounted) return;
      _showSnack(
        '${_tr('چوونەژوورەوەی ددانساز سەرکەوتوو نەبوو.', 'فشل تسجيل دخول طبيب الأسنان.', 'Dentist sign-in failed.')} ${e.message}',
        Colors.redAccent,
      );
    } catch (error) {
      if (signedIn) {
        try {
          await Supabase.instance.client.auth.signOut();
        } catch (_) {}
      }
      if (!mounted) return;
      _showSnack(
        '${_tr('پشکنینی هەژماری ددانساز سەرکەوتوو نەبوو.', 'تعذر التحقق من حساب طبيب الأسنان.', 'Could not verify the dentist account.')} $error',
        Colors.redAccent,
      );
    } finally {
      if (mounted) setState(() => _dentistBusy = false);
    }
  }

  Widget _buildDentistTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
            controller: _dentistEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: _greenInputDecoration(
              labelText: _tr('ئیمەیڵی ددانساز', 'البريد الإلكتروني لطبيب الأسنان', 'Dentist email'),
              prefixIcon: Icons.email_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _dentistPasswordCtrl,
            obscureText: _obscureDentistPassword,
            onSubmitted: (_) => _submitDentist(),
            decoration: _greenInputDecoration(
              labelText: _tr('وشەی نهێنی', 'كلمة المرور', 'Password'),
              prefixIcon: Icons.lock_rounded,
              suffixIcon: IconButton(
                icon: Icon(_obscureDentistPassword
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded),
                onPressed: () => setState(
                  () => _obscureDentistPassword = !_obscureDentistPassword,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _dentistBusy ? null : _submitDentist,
              icon: const Icon(Icons.medical_services_rounded),
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              label: Text(
                _dentistBusy
                    ? _tr('پشکنینی هەژمار...', 'التحقق من الحساب...', 'Checking account...')
                    : _tr('چوونەژوورەوەی ددانساز', 'دخول طبيب الأسنان', 'Dentist login'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _tr(
              'بۆ چوونەژوورەوەی ددانساز، پێویستە پسپۆڕی هەژمارەکەت «ددان» بێت.',
              'لدخول طبيب الأسنان، يجب أن يكون التخصص المسجل «ددان».',
              'Dentist login requires your registered specialty to be Dental.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Future<void> _submitSecretary() async {
    if (_secretaryBusy) return;
    final email = _secretaryEmailCtrl.text.trim();
    final password = _secretaryPasswordCtrl.text;
    if (!email.contains('@') || password.isEmpty) {
      _showSnack('تکایە ئیمەیڵ و وشەی نهێنی دروست بنووسە.', Colors.orange);
      return;
    }
    final name = _secretaryNameCtrl.text.trim();
    final phone = _secretaryPhoneCtrl.text.trim();
    if (_secretaryRegister && (name.isEmpty || phone.isEmpty || password.length < 6)) {
      _showSnack('ناو، ژمارەی مۆبایل و وشەی نهێنی لانیکەم ٦ پیت پێویستن.', Colors.orange);
      return;
    }
    setState(() => _secretaryBusy = true);
    try {
      final client = Supabase.instance.client;
      if (_secretaryRegister) {
        final result = await client.auth.signUp(
          email: email,
          password: password,
          data: {'full_name': name, 'phone': phone, 'role': 'secretary'},
        );
        if (result.user == null) throw Exception('هەژمارەکە دروست نەکرا.');
        if (result.session != null) {
          await client.from('profiles').upsert({
            'id': result.user!.id,
            'full_name': name,
            'phone': phone,
            'email': email,
            'role': 'secretary',
          }, onConflict: 'id');
          await client.auth.signOut();
        }
        if (!mounted) return;
        setState(() => _secretaryRegister = false);
        _showSnack('هەژمارەکە تۆمارکرا. ئەگەر داوا کرا، ئیمەیڵەکەت پشتڕاست بکەرەوە. بۆ بینینی نۆرەکانی پزیشک پێویستت بە پەسەندی ئەو هەیە.', Colors.green);
        return;
      }
      final response = await client.auth.signInWithPassword(email: email, password: password);
      final user = response.user;
      if (user == null) throw Exception('چوونەژوورەوە سەرکەوتوو نەبوو.');
      try {
        final secretaryInfo = await client.rpc('renma_secretary_my_code');
        if (secretaryInfo is! Map ||
            secretaryInfo['code'] is! String ||
            (secretaryInfo['code'] as String).isEmpty) {
          throw StateError('هەژماری سکرتێر پشتڕاست نەکرایەوە.');
        }
      } catch (_) {
        await client.auth.signOut();
        rethrow;
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const RenmaSecretaryPortalQueueScreen()),
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('کێشە لە هەژماری سکرتێر: $e', Colors.redAccent);
    } finally {
      if (mounted) setState(() => _secretaryBusy = false);
    }
  }

  Widget _buildSecretaryTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
            controller: _secretaryEmailCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: _greenInputDecoration(
              labelText: _tr('ئیمەیڵی سکرتێر', 'بريد السكرتير الإلكتروني', 'Secretary email'),
              prefixIcon: Icons.email_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _secretaryPasswordCtrl,
            obscureText: _obscureSecretaryPassword,
            decoration: _greenInputDecoration(
              labelText: _tr('وشەی نهێنی', 'كلمة المرور', 'Password'),
              prefixIcon: Icons.lock_rounded,
              suffixIcon: IconButton(
                icon: Icon(_obscureSecretaryPassword ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscureSecretaryPassword = !_obscureSecretaryPassword),
              ),
            ),
          ),
          if (_secretaryRegister) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _secretaryNameCtrl,
              decoration: _greenInputDecoration(
                labelText: _tr('ناوی تەواو', 'الاسم الكامل', 'Full name'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _secretaryPhoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: _greenInputDecoration(
                labelText: _tr('ژمارەی مۆبایل', 'رقم الهاتف', 'Mobile number'),
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: _secretaryBusy ? null : _submitSecretary,
              icon: const Icon(Icons.login_rounded),
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              label: Text(_secretaryRegister
                  ? _tr('دروستکردنی هەژماری سکرتێر', 'إنشاء حساب سكرتير', 'Create secretary account')
                  : _tr('چوونەژوورەوەی سکرتێر', 'دخول السكرتير', 'Secretary login')),
            ),
          ),
          TextButton(
            onPressed: _secretaryBusy ? null : () => setState(() => _secretaryRegister = !_secretaryRegister),
            style: TextButton.styleFrom(foregroundColor: navyDark),
            child: Text(_secretaryRegister
                ? _tr('هەژمارم هەیە', 'لدي حساب', 'I have an account')
                : _tr('دروستکردنی هەژماری سکرتێری نوێ', 'إنشاء حساب سكرتير جديد', 'Register secretary')),
          ),
        ],
      ),
    );
  }

  void _openDoctorRegistration() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const DoctorRegisterScreen(),
      ),
    );
  }

  // --- گەڕاندنەوەی ناسنامە و وشەی نهێنی بە ژمارەی مۆبایل ---
  void _showForgotPasswordDialog() {
    final TextEditingController searchPhoneCtrl = TextEditingController();
    int searchType = _tabController.index;
    Map<String, dynamic>? searchResult;
    String? notFoundMessage;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            title: const Row(
              children: [
                Icon(Icons.lock_reset_rounded, color: doctorBlue, size: 26),
                SizedBox(width: 8),
                Text('دۆزینەوەی ناسنامە و وشەی نهێنی', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: navyDark)),
              ],
            ),
            content: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ژمارەی مۆبایلەکەت بنووسە بۆ پیشاندانی ناسنامە و وشەی نهێنییەکەت:',
                      style: TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setDialogState(() {
                                searchType = 0;
                                searchResult = null;
                                notFoundMessage = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: searchType == 0 ? doctorBlue : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  'هەژماری نەخۆش',
                                  style: TextStyle(
                                    color: searchType == 0 ? Colors.white : Colors.black87,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setDialogState(() {
                                searchType = 1;
                                searchResult = null;
                                notFoundMessage = null;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: searchType == 1 ? doctorBlue : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  'هەژماری پزیشک',
                                  style: TextStyle(
                                    color: searchType == 1 ? Colors.white : Colors.black87,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: searchPhoneCtrl,
                      keyboardType: TextInputType.phone,
                      autofocus: true,
                      decoration: _greenInputDecoration(
                        labelText: _tr('ژمارەی مۆبایل', 'رقم الهاتف', 'Phone number'),
                        prefixIcon: Icons.phone_rounded,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 42,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final queryPhone = searchPhoneCtrl.text.trim();
                          if (queryPhone.isEmpty) return;
                          setDialogState(() {
                            searchResult = null;
                            notFoundMessage = null;
                          });
                          if (searchType == 1) {
                            if (kIsWeb) {
                              try {
                                final raw = html.window.localStorage['renma_registered_doctors'];
                                if (raw != null) {
                                  final List docs = jsonDecode(raw);
                                  for (var d in docs) {
                                    final p = (d['phone'] ?? '').toString().trim();
                                    if (p == queryPhone) {
                                      setDialogState(() {
                                        searchResult = Map<String, dynamic>.from(d);
                                      });
                                      return;
                                    }
                                  }
                                }
                              } catch (_) {}
                            }
                            setDialogState(() {
                              notFoundMessage = 'هیچ هەژمارێکی پزیشک بەم ژمارە مۆبایلە نەدۆزرایەوە!';
                            });
                          } else {
                            if (kIsWeb) {
                              try {
                                final rawUsers = html.window.localStorage['renma_registered_users'];
                                if (rawUsers != null) {
                                  final List users = jsonDecode(rawUsers);
                                  for (var u in users) {
                                    final p = (u['phone'] ?? '').toString().trim();
                                    if (p == queryPhone) {
                                      setDialogState(() {
                                        searchResult = Map<String, dynamic>.from(u);
                                      });
                                      return;
                                    }
                                  }
                                }
                                final rawBookings = html.window.localStorage['renma_booked_appointments'];
                                if (rawBookings != null) {
                                  final List bookings = jsonDecode(rawBookings);
                                  for (var b in bookings) {
                                    final p = (b['patientPhone'] ?? '').toString().trim();
                                    if (p == queryPhone) {
                                      final id = b['patientHealthId'] ?? 'RNM-ID';
                                      setDialogState(() {
                                        searchResult = {
                                          'fullName': b['patientName'] ?? 'نەخۆش',
                                          'phone': p,
                                          'password': id,
                                          'healthId': id,
                                        };
                                      });
                                      return;
                                    }
                                  }
                                }
                              } catch (_) {}
                            }
                            setDialogState(() {
                              notFoundMessage = 'هیچ هەژمارێکی نەخۆش بەم ژمارە مۆبایلە نەدۆزرایەوە!';
                            });
                          }
                        },
                        icon: const Icon(Icons.search_rounded, size: 18),
                        label: const Text('دۆزینەوەی زانیاری', style: TextStyle(fontWeight: FontWeight.bold)),
                        style: ElevatedButton.styleFrom(backgroundColor: navyDark, foregroundColor: Colors.white),
                      ),
                    ),
                    if (searchResult != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.green.shade300, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.check_circle_rounded, color: Colors.green, size: 20),
                                SizedBox(width: 6),
                                Text('هەژمارەکەت دۆزرایەوە:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green, fontSize: 13)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('👤 ناو: ${searchResult!['fullName'] ?? searchResult!['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.green.shade400),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    searchType == 1 ? 'ناسنامەی پزیشک و وشەی نهێنی:' : 'ناسنامەی تەندروستی و وشەی نهێنی:',
                                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                                  ),
                                  const SizedBox(height: 4),
                                  SelectableText(
                                    (searchType == 1
                                        ? (searchResult!['doctorId'] ?? searchResult!['id'])
                                        : (searchResult!['healthId'] ?? searchResult!['password'])).toString(),
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.green.shade900, letterSpacing: 1),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  if (searchType == 1) {
                                    _showSnack(
                                      'بۆ چوونەژوورەوەی پزیشک، تکایە ئیمەیڵ و وشەی نهێنی Supabase بەکاربهێنە.',
                                      Colors.orange,
                                    );
                                  } else {
                                    if (kIsWeb) html.window.localStorage['renma_active_user'] = jsonEncode(searchResult!);
                                    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const FacebookHome()));
                                  }
                                },
                                icon: const Icon(Icons.login_rounded, size: 18),
                                label: const Text('چوونەژوورەوەی ڕاستەوخۆ', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (notFoundMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.red.shade200)),
                        child: Text(notFoundMessage!, style: const TextStyle(color: Colors.red, fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('داخستن')),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnack(String msg, Color bg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: bg));
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    final double tabViewHeight = _tabController.index == 0
        ? (_showLegacyPatientPassword ? 280 : 250)
        : 400;

    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: greenSurface,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 460),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: greenBorder.withValues(alpha: 0.7), width: 1.4),
                boxShadow: [
                  BoxShadow(
                    color: navyDark.withValues(alpha: 0.12),
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [navyDark, doctorBlue],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(23)),
                    ),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: _buildLanguageButton(),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: whatsappBright.withValues(alpha: 0.65),
                              width: 1.5,
                            ),
                          ),
                          child: const Icon(Icons.health_and_safety_rounded, color: goldAccent, size: 36),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'ڕێنما هێڵس | RENMA HEALTH',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _tr(
                            'سیستەمی نۆرەگرتن و مەلەفی پزیشکی دیجیتاڵی',
                            'نظام المواعيد والملف الطبي الرقمي',
                            'Digital appointments and medical records',
                          ),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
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
                  TabBar(
                    controller: _tabController,
                    labelColor: navyDark,
                    unselectedLabelColor: Colors.black54,
                    indicatorColor: whatsappBright,
                    indicatorWeight: 3.5,
                    tabs: [
                      Tab(
                        icon: const Icon(Icons.person_rounded),
                        text: _tr('هەژماری نەخۆش', 'حساب المريض', 'Patient'),
                      ),
                      Tab(
                        icon: const Icon(Icons.medical_services_rounded),
                        text: _tr('هەژماری پزیشک', 'حساب الطبيب', 'Doctor'),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      height: tabViewHeight,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildPatientTab(),
                          _buildDoctorTab(),
                        ],
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 2, 16, 10),
                    child: RenmaPublicAdsShowcase(
                      compactMode: true,
                      showHeader: false,
                      showCategoryFilter: false,
                      showCityFilter: false,
                      hideWhenEmpty: false,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: TextButton.icon(
                      onPressed: _showForgotPasswordDialog,
                      icon: const Icon(Icons.lock_reset_rounded, size: 18, color: doctorBlue),
                      label: Text(
                        _tr(
                          'ناسنامە یان وشەی نهێنیت بیرچووە؟ (گەڕاندنەوە بە مۆبایل)',
                          'هل نسيت المعرّف أو كلمة المرور؟ (استرجاع عبر الهاتف)',
                          'Forgot ID or password? (Recover by phone)',
                        ),
                        style: const TextStyle(
                          color: navyDark,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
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

  // --- تابی نەخۆش: چوونەژوورەوەی خێرا تەنها بە ژمارەی مۆبایل ---
  Widget _buildPatientTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
            controller: _patientPhoneCtrl,
            keyboardType: TextInputType.phone,
            onSubmitted: (_) => _submitPatient(),
            decoration: _greenInputDecoration(
              labelText: _tr('ژمارەی مۆبایل', 'رقم الهاتف', 'Mobile number'),
              prefixIcon: Icons.phone_rounded,
            ),
          ),
          const SizedBox(height: 12),
          if (_showLegacyPatientPassword) ...[
            TextField(
              controller: _patientPasswordCtrl,
              obscureText: _obscurePatientPass,
              onSubmitted: (_) => _submitPatient(),
              decoration: _greenInputDecoration(
                labelText: _tr('وشەی نهێنی (بۆ هەژماری کۆن)', 'كلمة المرور (للحساب القديم)', 'Password (legacy account)'),
                prefixIcon: Icons.lock_rounded,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePatientPass ? Icons.visibility_off_rounded : Icons.visibility_rounded,
                    color: doctorBlue,
                  ),
                  onPressed: () => setState(() => _obscurePatientPass = !_obscurePatientPass),
                ),
              ),
            ),
          ] else ...[
            TextField(
              controller: _patientNameCtrl,
              onSubmitted: (_) => _submitPatient(),
              decoration: _greenInputDecoration(
                labelText: _tr(
                  'ناوی نەخۆش (ئارەزوومەندانە)',
                  'اسم المريض (اختياري)',
                  'Patient name (optional)',
                ),
                prefixIcon: Icons.badge_rounded,
              ),
            ),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton.icon(
              onPressed: _patientBusy ? null : _submitPatient,
              icon: _patientBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.bolt_rounded),
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              label: Text(
                _patientBusy
                    ? _tr('چاوەڕوان بە...', 'يرجى الانتظار...', 'Please wait...')
                    : _tr(
                        'چوونەژوورەوەی خێرا و هەڵبژاردنی دکتۆر',
                        'دخول سريع واختيار الطبيب',
                        'Instant login & choose doctor',
                      ),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: _patientBusy
                ? null
                : () {
                    setState(() {
                      _showLegacyPatientPassword = !_showLegacyPatientPassword;
                    });
                  },
            style: TextButton.styleFrom(foregroundColor: doctorBlue),
            child: Text(
              _showLegacyPatientPassword
                  ? _tr(
                      'گەڕانەوە بۆ چوونەژوورەوەی خێرا تەنها بە مۆبایل',
                      'العودة للدخول السريع بالهاتف فقط',
                      'Back to instant phone-only login',
                    )
                  : _tr(
                      'هەژماری کۆنت هەیە بە وشەی نهێنی؟',
                      'لديك حساب قديم بكلمة مرور؟',
                      'Have a legacy account with password?',
                    ),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // --- تابی دکتۆر ---
  Widget _buildDoctorTab() {
    return Column(
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            ChoiceChip(
              label: Text(_tr('پزیشک', 'طبيب', 'Doctor')),
              selected: !_secretarySelected && !_pharmacySelected && !_dentistSelected,
              selectedColor: doctorBlue.withValues(alpha: 0.2),
              onSelected: (_) => setState(() {
                _secretarySelected = false;
                _pharmacySelected = false;
                _dentistSelected = false;
              }),
            ),
            ChoiceChip(
              label: Text(_tr('ددانساز', 'طبيب أسنان', 'Dentist')),
              selected: _dentistSelected,
              selectedColor: doctorBlue.withValues(alpha: 0.2),
              onSelected: (_) => setState(() {
                _secretarySelected = false;
                _pharmacySelected = false;
                _dentistSelected = true;
              }),
            ),
            ChoiceChip(
              label: Text(_tr('سکرتێر', 'سكرتير', 'Secretary')),
              selected: _secretarySelected,
              selectedColor: doctorBlue.withValues(alpha: 0.2),
              onSelected: (_) => setState(() {
                _secretarySelected = true;
                _pharmacySelected = false;
                _dentistSelected = false;
              }),
            ),
            ChoiceChip(
              label: Text(_tr('دەرمانساز', 'صيدلي', 'Pharmacist')),
              selected: _pharmacySelected,
              selectedColor: doctorBlue.withValues(alpha: 0.2),
              onSelected: (_) => setState(() {
                _secretarySelected = false;
                _pharmacySelected = true;
                _dentistSelected = false;
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(child: _secretarySelected
            ? _buildSecretaryTab()
            : _pharmacySelected
                ? _buildPharmacyTab()
                : _dentistSelected
                    ? _buildDentistTab()
                    : _buildOriginalDoctorTab()),
      ],
    );
  }

  Widget _buildOriginalDoctorTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          TextField(
            controller: _doctorIdOrPhoneCtrl,
            keyboardType: TextInputType.emailAddress,
            decoration: _greenInputDecoration(
              labelText: _tr('ئیمەیڵی پزیشک', 'بريد الطبيب الإلكتروني', 'Doctor email'),
              prefixIcon: Icons.email_rounded,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _doctorPasswordCtrl,
            obscureText: _obscureDoctorPass,
            decoration: _greenInputDecoration(
              labelText: _tr('وشەی نهێنی', 'كلمة المرور', 'Password'),
              prefixIcon: Icons.lock_rounded,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureDoctorPass
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  color: doctorBlue,
                ),
                onPressed: () => setState(
                  () => _obscureDoctorPass = !_obscureDoctorPass,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton.icon(
              onPressed: () async => _submitDoctor(),
              icon: const Icon(Icons.login_rounded),
              style: ElevatedButton.styleFrom(
                backgroundColor: navyDark,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: Text(
                _tr(
                  'چوونەژوورەوەی پزیشک',
                  'دخول الطبيب',
                  'Doctor login',
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  fontFamilyFallback: [
                    'Noto Sans Arabic',
                    'Tahoma',
                    'Arial',
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'یان',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
              Expanded(child: Divider()),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _openDoctorRegistration,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              style: OutlinedButton.styleFrom(
                foregroundColor: navyDark,
                side: const BorderSide(color: doctorBlue, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              label: Text(
                _tr(
                  'دروستکردنی هەژماری پزیشکی نوێ',
                  'إنشاء حساب طبيب جديد',
                  'Create new doctor account',
                ),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  fontFamilyFallback: [
                    'Noto Sans Arabic',
                    'Tahoma',
                    'Arial',
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _tr(
              'پزیشکی نوێ ڕاستەوخۆ دەچێتە فۆرمی تەواوی تۆمارکردن؛ زانیارییەکان تەنها یەکجار پڕ دەکرێنەوە.',
              'سينتقل الطبيب الجديد مباشرةً إلى نموذج التسجيل الكامل؛ وتُملأ البيانات مرة واحدة فقط.',
              'A new doctor goes directly to the full registration form; information is entered only once.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Colors.black54,
              height: 1.5,
              fontFamilyFallback: [
                'Noto Sans Arabic',
                'Tahoma',
                'Arial',
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// پانێڵی سنوورداری سکرتێر؛ هیچ دەستڕاگەیشتنێکی پزیشکی لێرە نادرێت.
class _RenmaSecretaryWelcome extends StatelessWidget {
  const _RenmaSecretaryWelcome();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ڕێنما هێڵس | سکرتێر')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.admin_panel_settings_outlined, size: 60, color: Color(0xFF128C7E)),
            const SizedBox(height: 12),
            const Text('بەخێربێیت بۆ هەژماری سکرتێر'),
            const SizedBox(height: 8),
            const Text('پانێڵی کارگێڕی سکرتێر لە هەنگاوی داهاتوودا زیاد دەکرێت.'),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () async {
                await Supabase.instance.client.auth.signOut();
                if (!context.mounted) return;
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              },
              child: const Text('چوونەدەرەوە'),
            ),
          ],
        ),
      ),
    );
  }
}
