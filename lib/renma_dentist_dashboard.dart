// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use, use_build_context_synchronously
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'book_appointment_screen.dart';
import 'login_screen.dart';
import 'medical_records_screen.dart';
import 'renma_emergency_family_module.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static const Color primaryGreen = Color(0xFF0D534D);
  static const Color lightGreenBg = Color(0xFFEBF5F4);
  static const Color navyDark = Color(0xFF060D1A);

  String _getPatientName() {
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage['renma_active_patient'];
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw);
          return data['name'] ?? data['fullName'] ?? 'نەخۆشی بەڕێز';
        }
        return html.window.localStorage['renma_patient_name'] ?? 'نەخۆشی بەڕێز';
      } catch (_) {}
    }
    return 'نەخۆشی بەڕێز';
  }

  String _getPatientPhone() {
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage['renma_active_patient'];
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw);
          return data['phone'] ?? '';
        }
        return html.window.localStorage['renma_patient_phone'] ?? '';
      } catch (_) {}
    }
    return '';
  }

  String _getPatientBirthYear() {
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage['renma_active_patient'];
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw);
          final b = (data['birthYear'] ?? data['birth_year'] ?? data['age'] ?? '').toString().trim();
          if (b.isNotEmpty) return b;
        }
        return (html.window.localStorage['renma_patient_birth_year'] ?? '').trim();
      } catch (_) {}
    }
    return '';
  }

  String _formatAgeAndBirthYear(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final numVal = int.tryParse(clean);
    if (numVal == null || numVal <= 0) return '';
    final currentYear = DateTime.now().year;
    if (numVal >= 1900 && numVal <= currentYear) {
      final age = currentYear - numVal;
      return 'تەمەن: $age ساڵ  •  موالید: $numVal';
    }
    if (numVal >= 1 && numVal <= 120) {
      final birthYear = currentYear - numVal;
      return 'تەمەن: $numVal ساڵ  •  موالید: $birthYear';
    }
    return '';
  }

  void _logout(BuildContext context) {
    if (kIsWeb) {
      html.window.localStorage.remove('renma_active_patient');
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final patientName = _getPatientName();
    final patientPhone = _getPatientPhone();
    final patientAgeText = _formatAgeAndBirthYear(_getPatientBirthYear());

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F6F9),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          title: const Row(
            children: [
              Icon(Icons.health_and_safety_rounded, color: primaryGreen, size: 24),
              SizedBox(width: 8),
              Text(
                'ڕێنما هێڵس | RENMA HEALTH',
                style: TextStyle(
                  color: primaryGreen,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
              tooltip: 'دەرچوون',
              onPressed: () => _logout(context),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ١. کارتی بەخێرهاتنی نەخۆش
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [primaryGreen, Color(0xFF146C64)],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A0D534D),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.white24,
                            child: Icon(Icons.person_rounded, color: Colors.white, size: 30),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'بەخێربێیت، $patientName',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  patientPhone.isNotEmpty ? 'مۆبایل: $patientPhone' : 'سیستەمی تەندروستی زیرەک',
                                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                                ),
                                if (patientAgeText.isNotEmpty) ...[
                                  const SizedBox(height: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withOpacity(0.18),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '🎂 $patientAgeText',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // ٢. گەڕانی خێرا بە دوای دکتۆردا (ئاسان و ڕاستەوخۆ)
                  const QuickDoctorSearchSection(),

                  const SizedBox(height: 12),

                  // ٣. بەشی ڕیکلامی ڕاستەوخۆ (هەر کەس ئەکاونتی هەبێت دەتوانێت دایبنێت و بیبینێت)
                  LiveAdsFrontSection(
                    userName: patientName,
                    userPhone: patientPhone,
                  ),

                  const SizedBox(height: 8),

                  // ٤. کارتی سڕەی ڕاستەوخۆ (Live Queue Tracker — Supabase + Local)
                  const PatientLiveQueueBanner(),

                  const SizedBox(height: 14),

                  // ٥. بەشی خزمەتگوزارییە سەرەکییەکان
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'خزمەتگوزارییەکان:',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: navyDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      children: [
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.calendar_month_rounded,
                          iconColor: const Color(0xFF0077B6),
                          bgColor: const Color(0xFFE8F4F8),
                          title: 'نۆرەگرتن لای پزیشک',
                          subtitle: 'دیاریکردنی دکتۆر و گرتنی سڕە لە نۆرینگە',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const BookAppointmentScreen(),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.biotech_rounded,
                          iconColor: primaryGreen,
                          bgColor: lightGreenBg,
                          title: 'پشکنین و ڕاپۆرتە پزیشکییەکان',
                          subtitle: 'فەحسەکانت، ڕاپۆرتی پزیشک و هۆشداریی هەستیارییەکان',
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => MedicalRecordsScreen(
                                  patientPhone: patientPhone,
                                  patientName: patientName,
                                  isDoctorUnlocked: false,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.emergency_rounded,
                          iconColor: const Color(0xFFC81E1E),
                          bgColor: const Color(0xFFFEE2E2),
                          title: 'پەساپۆرتی فریاگوزاریی ژیان (QR)',
                          subtitle: 'جۆری خوێن، هەستیاری و پەیوەندیی خێرا بۆ شاشەی داخراوی مۆبایل',
                          badgeText: 'نوێ',
                          badgeColor: const Color(0xFFC81E1E),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RenmaEmergencyPassportScreen(
                                  patientName: patientName,
                                  patientPhone: patientPhone,
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildDashboardCard(
                          context: context,
                          icon: Icons.family_restroom_rounded,
                          iconColor: const Color(0xFF071F73),
                          bgColor: const Color(0xFFE8F0FE),
                          title: 'چاودێریی تەندروستیی خێزان',
                          subtitle: 'پرۆفایل، کارتی QR و نۆرەگرتن بۆ دایک، باوک و منداڵەکانت',
                          badgeText: 'نوێ',
                          badgeColor: const Color(0xFF0E52D9),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => RenmaFamilyGuardianScreen(
                                  guardianName: patientName,
                                  guardianPhone: patientPhone,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardCard({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badgeText,
    Color? badgeColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: iconColor, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: navyDark,
                              ),
                            ),
                          ),
                          if (badgeText != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: badgeColor ?? primaryGreen,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                badgeText,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: Colors.black38),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ==========================================
// گەڕانی خێرا بە دوای دکتۆردا لە پێشەوەی شاشە
// ==========================================
class QuickDoctorSearchSection extends StatefulWidget {
  const QuickDoctorSearchSection({super.key});

  @override
  State<QuickDoctorSearchSection> createState() =>
      _QuickDoctorSearchSectionState();
}

class _QuickDoctorSearchSectionState extends State<QuickDoctorSearchSection> {
  static const Color _primary = Color(0xFF0D534D);
  final TextEditingController _searchCtrl = TextEditingController();
  bool _searching = false;
  List<Map<String, dynamic>> _results = [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _runSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      if (mounted) {
        setState(() {
          _results = [];
          _searching = false;
        });
      }
      return;
    }

    setState(() => _searching = true);
    try {
      final rows = await Supabase.instance.client
          .from('doctors')
          .select('id, name, specialty, city, clinic_name, phone')
          .or('name.ilike.%$q%,specialty.ilike.%$q%,city.ilike.%$q%,clinic_name.ilike.%$q%')
          .limit(6);
      if (mounted) {
        setState(() {
          _results = List<Map<String, dynamic>>.from(rows);
          _searching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFDCE6F3), width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x08000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.person_search_rounded, color: _primary, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'گەڕانی خێرا بە دوای دکتۆردا',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                      color: Color(0xFF060D1A),
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: _primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const BookAppointmentScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.list_alt_rounded, size: 16),
                  label: const Text(
                    'هەموو دکتۆرەکان',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _searchCtrl,
              onChanged: _runSearch,
              decoration: InputDecoration(
                hintText: 'ناوی دکتۆر، پسپۆڕی (ددان، چاو...) یان شار بنووسە...',
                hintStyle: const TextStyle(fontSize: 12.5, color: Colors.black45),
                prefixIcon: const Icon(Icons.search_rounded, color: _primary),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          _runSearch('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFF6F9FC),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _primary, width: 1.5),
                ),
              ),
            ),
            if (_searching)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_results.isNotEmpty) ...[
              const SizedBox(height: 10),
              ..._results.map((doc) {
                final name = (doc['name'] ?? 'پزیشک').toString();
                final spec = (doc['specialty'] ?? '').toString();
                final city = (doc['city'] ?? '').toString();
                return Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: ListTile(
                    dense: true,
                    leading: const CircleAvatar(
                      radius: 18,
                      backgroundColor: Color(0xFFEBF5F4),
                      child: Icon(Icons.medical_services_rounded,
                          color: _primary, size: 18),
                    ),
                    title: Text(
                      name,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                    subtitle: Text(
                      [if (spec.isNotEmpty) spec, if (city.isNotEmpty) city]
                          .join(' • '),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _primary,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        minimumSize: Size.zero,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const BookAppointmentScreen(),
                          ),
                        );
                      },
                      child: const Text('نۆرەگرتن',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ),
                );
              }),
            ] else if (_searchCtrl.text.trim().isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'هیچ دکتۆرێک بەم ناوە نەدۆزرایەوە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ==========================================
// بەشی ڕیکلامی ڕاستەوخۆ لە پێشەوەی شاشە (Live Ads)
// ==========================================
class LiveAdsFrontSection extends StatefulWidget {
  const LiveAdsFrontSection({
    super.key,
    required this.userName,
    required this.userPhone,
  });

  final String userName;
  final String userPhone;

  @override
  State<LiveAdsFrontSection> createState() => _LiveAdsFrontSectionState();
}

class _LiveAdsFrontSectionState extends State<LiveAdsFrontSection> {
  static const Color _primary = Color(0xFF0D534D);
  bool _loading = true;
  List<Map<String, dynamic>> _ads = [];

  @override
  void initState() {
    super.initState();
    _loadAds();
  }

  Future<void> _loadAds() async {
    try {
      final rows = await Supabase.instance.client
          .from('renma_live_ads')
          .select()
          .order('created_at', ascending: false)
          .limit(20);
      if (mounted) {
        setState(() {
          _ads = List<Map<String, dynamic>>.from(rows);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Uint8List? _decodeDataUrl(String raw) {
    try {
      final idx = raw.indexOf('base64,');
      final b64 = idx >= 0 ? raw.substring(idx + 7) : raw;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _pickAdImage() async {
    if (!kIsWeb) return null;
    final completer = Completer<String?>();
    final input = html.FileUploadInputElement()..accept = 'image/*';
    input.onChange.listen((_) {
      final file = input.files?.isNotEmpty == true ? input.files!.first : null;
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final reader = html.FileReader();
      reader.onLoadEnd.listen((_) {
        final rawResult = reader.result?.toString();
        if (rawResult == null || rawResult.isEmpty) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final img = html.ImageElement();
        img.onLoad.listen((_) {
          try {
            const maxDim = 1080;
            int w = img.naturalWidth;
            int h = img.naturalHeight;
            if (w > maxDim || h > maxDim) {
              if (w >= h) {
                h = (h * maxDim / w).round();
                w = maxDim;
              } else {
                w = (w * maxDim / h).round();
                h = maxDim;
              }
            }
            final canvas = html.CanvasElement(width: w, height: h);
            canvas.context2D.drawImageScaled(img, 0, 0, w, h);
            final compressed = canvas.toDataUrl('image/jpeg', 0.82);
            if (!completer.isCompleted) completer.complete(compressed);
          } catch (_) {
            if (!completer.isCompleted) completer.complete(rawResult);
          }
        });
        img.onError.listen((_) {
          if (!completer.isCompleted) completer.complete(rawResult);
        });
        img.src = rawResult;
      });
      reader.readAsDataUrl(file);
    });
    input.click();
    return completer.future;
  }

  Future<void> _openCreateAdDialog() async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: widget.userPhone);
    String? imageDataUrl;
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewBytes =
              imageDataUrl != null ? _decodeDataUrl(imageDataUrl!) : null;
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.campaign_rounded, color: _primary, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'دانانی ڕیکلامی ڕاستەوخۆ',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: _primary),
                  ),
                ],
              ),
              content: SizedBox(
                width: 440,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () async {
                          final picked = await _pickAdImage();
                          if (picked != null) {
                            setDialogState(() => imageDataUrl = picked);
                          }
                        },
                        child: Container(
                          height: 150,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: _primary.withOpacity(0.4), width: 1.3),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: previewBytes != null
                              ? Image.memory(previewBytes, fit: BoxFit.cover)
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_photo_alternate_rounded,
                                        size: 36, color: _primary),
                                    SizedBox(height: 6),
                                    Text(
                                      'کلیک بکە بۆ هەڵبژاردنی وێنەی ڕیکلام',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.bold,
                                          color: _primary),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'ناونیشانی ڕیکلام *',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'وردەکاری ڕیکلامەکە',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          labelText: 'ژمارە مۆبایل بۆ پەیوەندی',
                          prefixIcon: Icon(Icons.phone_rounded, size: 18),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: const Text('پاشگەزبوونەوە'),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _primary),
                  onPressed: saving
                      ? null
                      : () async {
                          final title = titleCtrl.text.trim();
                          if (title.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تکایە ناونیشانی ڕیکلام بنووسە'),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }
                          setDialogState(() => saving = true);
                          try {
                            await Supabase.instance.client
                                .from('renma_live_ads')
                                .insert({
                              'title': title,
                              'description': descCtrl.text.trim(),
                              'image_data': imageDataUrl ?? '',
                              'contact_phone': phoneCtrl.text.trim(),
                              'author_name': widget.userName,
                              'author_phone': widget.userPhone,
                              'created_at':
                                  DateTime.now().toUtc().toIso8601String(),
                            });
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            await _loadAds();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'ڕیکلامەکەت بە سەرکەوتوویی بڵاوکرایەوە ✓'),
                                  backgroundColor: _primary,
                                ),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => saving = false);
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('$e'),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.publish_rounded, size: 18),
                  label: Text(saving ? '...' : 'بڵاوکردنەوەی ڕاستەوخۆ'),
                ),
              ],
            ),
          );
        },
      ),
    );
    titleCtrl.dispose();
    descCtrl.dispose();
    phoneCtrl.dispose();
  }

  void _openAdDetails(Map<String, dynamic> ad) {
    final imgRaw = (ad['image_data'] ?? '').toString();
    final bytes = imgRaw.isNotEmpty ? _decodeDataUrl(imgRaw) : null;
    final title = (ad['title'] ?? '').toString();
    final desc = (ad['description'] ?? '').toString();
    final phone = (ad['contact_phone'] ?? '').toString();
    final author = (ad['author_name'] ?? '').toString();
    final isMine = widget.userPhone.isNotEmpty &&
        (ad['author_phone'] ?? '').toString() == widget.userPhone;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          contentPadding: const EdgeInsets.all(16),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (bytes != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        bytes,
                        width: double.infinity,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF060D1A),
                    ),
                  ),
                  if (author.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'بڵاوکەرەوە: $author',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      desc,
                      style: const TextStyle(fontSize: 13.5, height: 1.5),
                    ),
                  ],
                  if (phone.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEBF5F4),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.phone_in_talk_rounded,
                              color: _primary, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            phone,
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _primary,
                              fontSize: 14,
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
          actions: [
            if (isMine)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
                onPressed: () async {
                  try {
                    await Supabase.instance.client
                        .from('renma_live_ads')
                        .delete()
                        .eq('id', ad['id']);
                    if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                    await _loadAds();
                  } catch (_) {}
                },
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('سڕینەوەی ڕیکلام'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('داخستن'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFDCE6F3), width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_rounded, color: _primary, size: 21),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'ڕیکلامە ڕاستەوخۆکان',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                      color: Color(0xFF060D1A),
                    ),
                  ),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 7),
                    minimumSize: Size.zero,
                  ),
                  onPressed: _openCreateAdDialog,
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text(
                    'دانانی ڕیکلام',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_ads.isEmpty)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Text(
                  'هێشتا هیچ ڕیکلامێک دانەنراوە. یەکەم کەس بە و دوگمەی «دانانی ڕیکلام» دابگرە!',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
              )
            else
              SizedBox(
                height: 168,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _ads.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, idx) {
                    final ad = _ads[idx];
                    final imgRaw = (ad['image_data'] ?? '').toString();
                    final bytes =
                        imgRaw.isNotEmpty ? _decodeDataUrl(imgRaw) : null;
                    final title = (ad['title'] ?? '').toString();
                    final phone = (ad['contact_phone'] ?? '').toString();

                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => _openAdDetails(ad),
                      child: Container(
                        width: 210,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Container(
                                width: double.infinity,
                                color: const Color(0xFFEBF5F4),
                                child: bytes != null
                                    ? Image.memory(bytes, fit: BoxFit.cover)
                                    : const Icon(Icons.campaign_rounded,
                                        size: 36, color: _primary),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 12.5,
                                      color: Color(0xFF060D1A),
                                    ),
                                  ),
                                  if (phone.isNotEmpty)
                                    Text(
                                      phone,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: _primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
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

// ==========================================
// ویجێتی سڕەی ڕاستەوخۆ لای نەخۆش (Live Queue Tracker — Supabase + Local)
// ==========================================
class PatientLiveQueueBanner extends StatefulWidget {
  const PatientLiveQueueBanner({super.key});

  @override
  State<PatientLiveQueueBanner> createState() => _PatientLiveQueueBannerState();
}

class _PatientLiveQueueBannerState extends State<PatientLiveQueueBanner> {
  Timer? _pollTimer;
  int _currentServingQueue = 0;
  int _myQueueNumber = 0;
  String _doctorName = '';
  String _appointmentDay = '';
  bool _hasActiveAppointment = false;

  @override
  void initState() {
    super.initState();
    _checkLiveQueue();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _checkLiveQueue();
    });

    if (kIsWeb) {
      html.window.addEventListener('renma_live_queue_updated', (_) {
        if (mounted) _checkLiveQueue();
      });
      html.window.addEventListener('storage', (_) {
        if (mounted) _checkLiveQueue();
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _checkLiveQueue() async {
    String myPhone = '';
    if (kIsWeb) {
      try {
        final rawActivePatient = html.window.localStorage['renma_active_patient'];
        if (rawActivePatient != null && rawActivePatient.isNotEmpty) {
          final pData = jsonDecode(rawActivePatient);
          myPhone = (pData['phone'] ?? '').toString().trim();
        }
        if (myPhone.isEmpty) {
          myPhone = (html.window.localStorage['renma_patient_phone'] ?? '').trim();
        }
      } catch (_) {}
    }

    // 1. Try Live Supabase queue first for today's active appointment
    if (myPhone.isNotEmpty) {
      try {
        final today = _todayIso();
        final myRows = await Supabase.instance.client
            .from('appointments')
            .select('id, doctor_id, doctor_name, appointment_date, queue_number, status')
            .eq('patient_phone', myPhone)
            .gte('appointment_date', today)
            .inFilter('status', ['confirmed', 'booked', 'pending'])
            .order('appointment_date', ascending: true)
            .limit(1);

        if (myRows.isNotEmpty) {
          final myRow = Map<String, dynamic>.from(myRows.first);
          final docId = (myRow['doctor_id'] ?? '').toString();
          final appDate = (myRow['appointment_date'] ?? '').toString();
          final docName = (myRow['doctor_name'] ?? 'پزیشک').toString();

          int myQueue = (myRow['queue_number'] is num)
              ? (myRow['queue_number'] as num).toInt()
              : 0;
          int servingQueue = 0;

          if (docId.isNotEmpty && appDate.isNotEmpty) {
            final dayRows = await Supabase.instance.client
                .from('appointments')
                .select('id, queue_number, status')
                .eq('doctor_id', docId)
                .eq('appointment_date', appDate)
                .order('created_at', ascending: true);

            int completedCount = 0;
            for (int i = 0; i < dayRows.length; i++) {
              final r = dayRows[i];
              if (r['status'] == 'completed') completedCount++;
              if (r['id'].toString() == myRow['id'].toString() && myQueue == 0) {
                myQueue = i + 1;
              }
            }
            if (completedCount > 0) {
              servingQueue = completedCount + 1;
            }
          }

          if (mounted && myQueue > 0) {
            setState(() {
              _hasActiveAppointment = true;
              _doctorName = docName;
              _appointmentDay = appDate;
              _myQueueNumber = myQueue;
              _currentServingQueue = servingQueue;
            });
            return;
          }
        }
      } catch (_) {
        // Fall back to existing localStorage check smoothly
      }
    }

    // 2. Existing localStorage check (preserved untouched)
    if (!kIsWeb) return;
    try {
      final rawBookings = html.window.localStorage['renma_booked_appointments'];
      if (rawBookings == null || rawBookings.isEmpty) {
        if (mounted) setState(() => _hasActiveAppointment = false);
        return;
      }

      final List allBookings = jsonDecode(rawBookings);

      Map<String, dynamic>? myBooking;
      String targetDoctorId = '';

      for (var item in allBookings) {
        final b = Map<String, dynamic>.from(item);
        if ((b['patientPhone'] ?? '').toString().trim() == myPhone) {
          myBooking = b;
          targetDoctorId = (b['doctorId'] ?? '').toString();
          break;
        }
      }

      if (myBooking == null || targetDoctorId.isEmpty) {
        if (mounted) setState(() => _hasActiveAppointment = false);
        return;
      }

      int queueIndex = 0;
      int myCalculatedQueue = 0;
      final targetDocName = myBooking['doctorName'] ?? '';

      for (var item in allBookings) {
        final b = Map<String, dynamic>.from(item);
        final docMatch = b['doctorId'] == targetDoctorId || b['doctorName'] == targetDocName;
        if (docMatch) {
          queueIndex++;
          if ((b['patientPhone'] ?? '').toString().trim() == myPhone) {
            myCalculatedQueue = queueIndex;
            break;
          }
        }
      }

      final rawServing = html.window.localStorage['renma_live_serving_$targetDoctorId'];
      int currentlyServing = 0;
      if (rawServing != null && rawServing.isNotEmpty) {
        final servingData = jsonDecode(rawServing);
        currentlyServing = servingData['queueNumber'] ?? 0;
      }

      if (mounted) {
        setState(() {
          _hasActiveAppointment = true;
          _doctorName = targetDocName;
          _appointmentDay = myBooking?['appointmentDay'] ?? '';
          _myQueueNumber = myCalculatedQueue;
          _currentServingQueue = currentlyServing;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasActiveAppointment || _myQueueNumber == 0) {
      return const SizedBox.shrink();
    }

    final int peopleAhead = (_myQueueNumber - _currentServingQueue).clamp(0, 999);
    final int estimatedMinutes = peopleAhead * 10;

    Color bannerBg;
    Color borderColor;
    Color titleColor;
    String statusTitle;
    String statusSubtitle;
    IconData statusIcon;

    if (_currentServingQueue == _myQueueNumber && _myQueueNumber > 0) {
      bannerBg = const Color(0xFFF0FDF4);
      borderColor = const Color(0xFF16A34A);
      titleColor = const Color(0xFF15803D);
      statusTitle = '🎉 ئێستا نۆرەی تۆیە!';
      statusSubtitle = 'پزیشک بانگی کردوویت، فەرموو بۆ ژووری دکتۆر $_doctorName.';
      statusIcon = Icons.medical_services_rounded;
    } else if (peopleAhead == 1) {
      bannerBg = const Color(0xFFFFFBEB);
      borderColor = const Color(0xFFD97706);
      titleColor = const Color(0xFFB45309);
      statusTitle = '⚠️ تەنها ١ نەخۆش لە پێشتە!';
      statusSubtitle = 'تکایە بەڕێبکەوە، چەند خولەکێکی تر نۆرەکەت دێت.';
      statusIcon = Icons.directions_run_rounded;
    } else if (_currentServingQueue == 0) {
      bannerBg = const Color(0xFFF8FAFC);
      borderColor = const Color(0xFF94A3B8);
      titleColor = const Color(0xFF334155);
      statusTitle = 'نۆرەکەت تۆمارکراوە لای ($_doctorName)';
      statusSubtitle = 'بەروار: $_appointmentDay • نۆرەی تۆ: #$_myQueueNumber • پزیشک دەستپێدەکات.';
      statusIcon = Icons.access_time_rounded;
    } else {
      bannerBg = const Color(0xFFF0F9FF);
      borderColor = const Color(0xFF0284C7);
      titleColor = const Color(0xFF0369A1);
      statusTitle = 'دکتۆر ئێستا نەخۆشی (#$_currentServingQueue) دەبینێت';
      statusSubtitle = '$peopleAhead نەخۆش لە پێشت ماون • کاتی خەمڵێنراو: نزیکەی $estimatedMinutes خولەک.';
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 2.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: borderColor.withOpacity(0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(statusIcon, color: borderColor, size: 26),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        statusTitle,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: titleColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: borderColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'نۆرەت: #$_myQueueNumber',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  statusSubtitle,
                  style: const TextStyle(fontSize: 12, color: Colors.black87, height: 1.3),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _checkLiveQueue,
            icon: const Icon(Icons.refresh_rounded, size: 20),
            color: borderColor,
            tooltip: 'نوێکردنەوەی سڕە',
          ),
        ],
      ),
    );
  }
}
