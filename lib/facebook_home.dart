// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:html' as html;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'book_appointment_screen.dart';
import 'login_screen.dart';
import 'medical_records_screen.dart';
import 'renma_emergency_family_module.dart';
import 'renma_health_statistics_screen.dart';
import 'renma_language.dart';
import 'renma_medication_radar_module.dart';
import 'renma_smart_ads.dart';
import 'renma_smart_medical_tools.dart';

class FacebookHome extends StatefulWidget {
  const FacebookHome({super.key});

  @override
  State<FacebookHome> createState() => _FacebookHomeState();
}

class _FacebookHomeState extends State<FacebookHome> {
  static const Color navyDark = Color(0xFF0F2B5B);
  static const Color navyLight = Color(0xFF1877F2);
  static const Color goldAccent = Color(0xFFD4AF37);
  static const Color doctorBlue = Color(0xFF1877F2);

  final GlobalKey _cardBoundaryKey = GlobalKey();

  String patientFullName = '';
  String patientAge = '';
  String patientPhone = '';
  String healthIdCode = '';

  Uint8List? _cardQrBytes;
  bool _isLoadingQr = false;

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
                          fontWeight: FontWeight.w900,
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
                                  ? doctorBlue.withValues(alpha: 0.09)
                                  : const Color(0xFFF0F2F5),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: selected
                                    ? doctorBlue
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

  Widget _buildPatientLanguageButton() {
    final controller = RenmaLanguageScope.watch(context);

    return Tooltip(
      message: _tr('زمان', 'اللغة', 'Language'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _showLanguagePicker,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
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
                  size: 24,
                ),
                const SizedBox(width: 7),
                Text(
                  controller.shortLabel,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.4,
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

  @override
  void initState() {
    super.initState();
    _setupImageClipboardListener();
    _loadActivePatientInfo();
  }

  String _formatAgeDisplay(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final numVal = int.tryParse(clean);
    if (numVal == null || numVal <= 0) return raw;
    final currentYear = DateTime.now().year;
    if (numVal >= 1900 && numVal <= currentYear) {
      final age = currentYear - numVal;
      return '$age ساڵ (موالید $numVal)';
    }
    return '$numVal ساڵ';
  }

  void _loadActivePatientInfo() {
    bool loaded = false;
    if (kIsWeb) {
      try {
        final activeRaw = html.window.localStorage['renma_active_user'];
        if (activeRaw != null && activeRaw.isNotEmpty) {
          final data = jsonDecode(activeRaw);
          setState(() {
            patientFullName = data['fullName'] ?? data['name'] ?? 'نەخۆشی بەڕێز';
            patientAge = (data['birthYear'] ?? data['birth_year'] ?? data['age'] ?? '').toString();
            patientPhone = data['phone'] ?? '';
            healthIdCode = data['healthId'] ?? '';
          });
          loaded = true;
          _fetchRealScannableQrCode();
        }
      } catch (_) {}
    }

    if (!loaded) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final meta = user.userMetadata ?? const <String, dynamic>{};
        final fullName = (meta['fullName'] ?? meta['full_name'] ?? 'نەخۆشی بەڕێز').toString();
        final phone = (meta['phone'] ?? '').toString();
        final age = (meta['birthYear'] ?? meta['birth_year'] ?? meta['age'] ?? '').toString();
        final hId = (meta['healthId'] ?? '').toString();
        setState(() {
          patientFullName = fullName;
          patientAge = age;
          patientPhone = phone;
          healthIdCode = hId;
        });
        if (kIsWeb) {
          html.window.localStorage['renma_active_user'] = jsonEncode({
            'fullName': fullName,
            'phone': phone,
            'age': age,
            'birthYear': age,
            'healthId': hId,
          });
        }
        _fetchRealScannableQrCode();
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LoginScreen()),
          );
        });
      }
    }
  }

  Future<void> _fetchRealScannableQrCode() async {
    if (!kIsWeb || _isLoadingQr || healthIdCode.isEmpty) return;
    setState(() => _isLoadingQr = true);

    try {
      final qrContent =
          'ڕێنما هێڵس | RENMA HEALTH\nنەخۆش: $patientFullName\nتەمەن: ${_formatAgeDisplay(patientAge)}\nمۆبایل: $patientPhone\nناسنامەی تەندروستی: $healthIdCode';
      final encoded = Uri.encodeComponent(qrContent);
      final qrApiUrl =
          'https://api.qrserver.com/v1/create-qr-code/?size=300x300&margin=1&data=$encoded';

      final req = await html.HttpRequest.request(qrApiUrl, responseType: 'arraybuffer');
      final buffer = req.response as ByteBuffer;
      if (mounted) {
        setState(() {
          _cardQrBytes = Uint8List.view(buffer);
          _isLoadingQr = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingQr = false);
    }
  }

  void _setupImageClipboardListener() {
    if (!kIsWeb) return;
    const scriptId = 'renma_patient_clipboard_script';
    if (html.document.getElementById(scriptId) == null) {
      final script = html.ScriptElement()
        ..id = scriptId
        ..innerHtml = '''
          window.addEventListener('renma_patient_copy_request', async function(e) {
            try {
              const res = await fetch(e.detail);
              const blob = await res.blob();
              await navigator.clipboard.write([
                new ClipboardItem({ 'image/png': blob })
              ]);
              window.dispatchEvent(new CustomEvent('renma_patient_copy_done'));
            } catch (err) {
              window.dispatchEvent(new CustomEvent('renma_patient_copy_fail'));
            }
          });
        ''';
      html.document.body?.children.add(script);
    }

    html.window.on['renma_patient_copy_done'].listen((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ناسنامەی تەندروستی بە وێنە کۆپیکرا! لە تیلیگرام پەنجە بنێ بە (Ctrl + V).'),
          backgroundColor: navyLight,
        ),
      );
    });
  }

  Future<void> _copyCardAsRealImage() async {
    if (_cardQrBytes == null) await _fetchRealScannableQrCode();
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();
      final base64Image = 'data:image/png;base64,${base64Encode(pngBytes)}';

      if (kIsWeb) {
        html.window.dispatchEvent(
          html.CustomEvent('renma_patient_copy_request', detail: base64Image),
        );
      }
    } catch (_) {}
  }

  Future<void> _downloadCardAsPng() async {
    if (_cardQrBytes == null) await _fetchRealScannableQrCode();
    try {
      final boundary = _cardBoundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return;
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;
      final pngBytes = byteData.buffer.asUint8List();

      if (kIsWeb) {
        final blob = html.Blob([pngBytes], 'image/png');
        final url = html.Url.createObjectUrlFromBlob(blob);
        html.AnchorElement(href: url)
          ..setAttribute('download', 'Patient_Badge_$healthIdCode.png')
          ..click();
        html.Url.revokeObjectUrl(url);
      }
    } catch (_) {}
  }

  void _showSmartCardDialog() {
    if (_cardQrBytes == null) _fetchRealScannableQrCode();

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                RepaintBoundary(
                  key: _cardBoundaryKey,
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [navyDark, navyLight],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: goldAccent, width: 2.0),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.5),
                          blurRadius: 20,
                          offset: const Offset(0, 8),
                        ),
                      ],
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
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.health_and_safety_rounded, color: goldAccent, size: 24),
                                ),
                                const SizedBox(width: 10),
                                const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('ڕێنما هێڵس | RENMA HEALTH', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                    Text('ناسنامەی تەندروستی دیجیتاڵی (Smart ID)', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                  ],
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: goldAccent.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: goldAccent),
                              ),
                              child: const Text('ACTIVE', style: TextStyle(color: goldAccent, fontWeight: FontWeight.bold, fontSize: 9)),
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
                                  const Text('ناوی نەخۆش:', style: TextStyle(color: Colors.white60, fontSize: 11)),
                                  Text(patientFullName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
                                  const SizedBox(height: 6),
                                  Text('تەمەن: ${patientAge.isNotEmpty ? _formatAgeDisplay(patientAge) : "دیاری نەکراوە"}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                                  Text('مۆبایل: $patientPhone', style: const TextStyle(color: Colors.white70, fontSize: 11)),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.black45,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: goldAccent.withValues(alpha: 0.7)),
                                    ),
                                    child: Text(
                                      healthIdCode,
                                      style: const TextStyle(color: goldAccent, fontWeight: FontWeight.bold, letterSpacing: 2, fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_cardQrBytes != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(_cardQrBytes!, width: 78, height: 78, fit: BoxFit.cover),
                              ),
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
                        onPressed: _copyCardAsRealImage,
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('کۆپیکردنی وێنە'),
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0088CC), foregroundColor: Colors.white),
                      ),
                      ElevatedButton.icon(
                        onPressed: _downloadCardAsPng,
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('داگرتنی وێنە (PNG)'),
                        style: ElevatedButton.styleFrom(backgroundColor: navyLight, foregroundColor: Colors.white),
                      ),
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('داخستن')),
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

  Future<void> _showDoctorCodeDialog() async {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تکایە سەرەتا بچۆ ژوورەوە، پاشان کۆدی دکتۆر ببینە.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (patientPhone.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ژمارەی مۆبایلی نەخۆش نەدۆزرایەوە.'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    String currentCode = '';

    String extractCode(dynamic result) {
      if (result is List && result.isNotEmpty) {
        return (result.first['code'] ?? '').toString().trim();
      }
      if (result is Map) {
        return (result['code'] ?? '').toString().trim();
      }
      if (result is String) {
        return result.trim();
      }
      return '';
    }

    try {
      final result = await client.rpc(
        'get_or_create_patient_access_code',
        params: {'p_phone': patientPhone.trim()},
      );

      currentCode = extractCode(result);

      if (currentCode.length != 4) {
        throw Exception('کۆدی ٤ ژمارەیی دروست لە server وەرنەگیرا.');
      }
    } catch (e) {
      debugPrint('ERROR GETTING PATIENT ACCESS CODE: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('کێشە لە هێنانی کۆدی دکتۆر:\n$e'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (!mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.vpn_key_rounded, color: navyLight),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'کۆدی دکتۆر',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'ئەم کۆدە ٤ ژمارەییە بدە بە دکتۆرەکەت. '
                  'کۆدەکە تا خۆت «کۆدی نوێ» دروست نەکەیت ناگۆڕێت؛ '
                  'هەر دکتۆرێک بە هەمان کۆد ١ کاتژمێر دەستگەیشتنی خۆی وەردەگرێت.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: Colors.black87),
                ),
                const SizedBox(height: 16),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F4F8),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: navyLight, width: 1.5),
                  ),
                  child: Text(
                    currentCode,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 8,
                      color: navyDark,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'تەنها ئەگەر خۆت کۆدی نوێ دروست بکەیت، کۆدی کۆن ناچالاک دەبێت.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
            actions: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: ElevatedButton.icon(
                onPressed: _showServicesSheet,
                icon: const Icon(Icons.grid_view_rounded, size: 16),
                label: Text(
                  _tr('خزمەتگوزارییەکان', 'الخدمات', 'Services'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: doctorBlue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('تەواو'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: dialogCtx,
                    builder: (confirmCtx) => Directionality(
                      textDirection: TextDirection.rtl,
                      child: AlertDialog(
                        title: const Text('دروستکردنی کۆدی نوێ'),
                        content: const Text(
                          'دڵنیایت؟ کۆدی ئێستا ناچالاک دەبێت و کۆدێکی نوێت پێدەدرێت.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.of(confirmCtx).pop(false),
                            child: const Text('نەخێر'),
                          ),
                          ElevatedButton(
                            onPressed: () =>
                                Navigator.of(confirmCtx).pop(true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: navyLight,
                              foregroundColor: Colors.white,
                            ),
                            child: const Text('بەڵێ، کۆدی نوێ'),
                          ),
                        ],
                      ),
                    ),
                  );

                  if (confirmed != true) return;

                  try {
                    final result = await client.rpc(
                      'rotate_patient_access_code',
                      params: {'p_phone': patientPhone.trim()},
                    );

                    final newCode = extractCode(result);

                    if (newCode.length != 4) {
                      throw Exception(
                        'کۆدی ٤ ژمارەیی نوێ لە server وەرنەگیرا.',
                      );
                    }

                    if (!dialogCtx.mounted) return;
                    setDialogState(() {
                      currentCode = newCode;
                    });

                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'کۆدی نوێ دروست کرا و کۆدی کۆن ناچالاک بوو ✓',
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    debugPrint('ERROR ROTATING PATIENT ACCESS CODE: $e');
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'کێشە لە دروستکردنی کۆدی نوێ:\n$e',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('کۆدی نوێ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    if (kIsWeb) {
      html.window.localStorage.remove('renma_active_user');
      html.window.localStorage.remove('renma_active_patient');
    }
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const LoginScreen()),
    );
  }

  Widget _buildSmartActionCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
    Color? badgeColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: iconBg,
                  child: Icon(icon, color: iconColor, size: 28),
                ),
                if (badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: badgeColor ?? iconColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: navyDark,
                fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: Colors.black54,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showServicesSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _tr('خزمەتگوزارییەکان', 'الخدمات', 'Services'),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: navyDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE6F3F8), child: Icon(Icons.calendar_month_rounded, color: doctorBlue)),
                    title: Text(_tr('نۆرەگرتنی خێرا', 'حجز موعد سريع', 'Quick appointment'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const BookAppointmentScreen())); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFEBF1F8), child: Icon(Icons.description_rounded, color: navyLight)),
                    title: Text(_tr('پشکنین و ڕاپۆرت', 'الفحوصات والتقارير', 'Tests & reports'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => MedicalRecordsScreen(patientPhone: patientPhone, patientName: patientFullName, isDoctorUnlocked: false))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFECFDF3), child: Icon(Icons.radar_rounded, color: Color(0xFF079447))),
                    title: Text(_tr('ڕاداری دەرمان', 'رادار الأدوية', 'Medication Radar'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => RenmaMedicationRadarScreen(patientPhone: patientPhone))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFFEE2E2), child: Icon(Icons.emergency_rounded, color: Color(0xFFC81E1E))),
                    title: Text(_tr('پەساپۆرتی فریاگوزاری (QR)', 'جواز الطوارئ (QR)', 'Emergency QR'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => RenmaEmergencyPassportScreen(patientName: patientFullName, patientPhone: patientPhone))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE8F0FE), child: Icon(Icons.family_restroom_rounded, color: Color(0xFF071F73))),
                    title: Text(_tr('چاودێریی خێزان', 'رعاية العائلة', 'Family Guardian'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => RenmaFamilyGuardianScreen(guardianName: patientFullName, guardianPhone: patientPhone))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFEEF4FF), child: Icon(Icons.show_chart_rounded, color: Color(0xFF0E52D9))),
                    title: Text(_tr('هێڵکاریی فەحسەکان', 'رسوم الفحوصات', 'Lab Charts'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => RenmaLabTrendsScreen(patientPhone: patientPhone, patientName: patientFullName, isDoctorUnlocked: false))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFECFDF3), child: Icon(Icons.record_voice_over_rounded, color: Color(0xFF079447))),
                    title: Text(_tr('بیرخەرەوەی دەنگیی دەرمان', 'تذكير الأدوية الصوتي', 'Voice Med Reminders'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => RenmaMedicationReminderScreen(patientPhone: patientPhone, patientName: patientFullName))); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFE6F3F8), child: Icon(Icons.public_rounded, color: doctorBlue)),
                    title: Text(_tr('ئاماری تەندروستی RENMA', 'إحصائيات RENMA الصحية', 'RENMA Health Statistics'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); Navigator.push(context, MaterialPageRoute(builder: (_) => const RenmaHealthStatisticsScreen())); },
                  ),
                  ListTile(
                    leading: const CircleAvatar(backgroundColor: Color(0xFFFFF7E6), child: Icon(Icons.badge_rounded, color: goldAccent)),
                    title: Text(_tr('ناسنامەی دیجیتاڵی (Smart Card)', 'الهوية الصحية الرقمية', 'Smart Card'), style: const TextStyle(fontWeight: FontWeight.bold)),
                    onTap: () { Navigator.pop(ctx); _showSmartCardDialog(); },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);

    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF0F2F5),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          actions: [
            IconButton(
              icon: const Icon(Icons.logout_rounded, color: Colors.redAccent),
              tooltip: _tr('دەرچوون', 'تسجيل الخروج', 'Logout'),
              onPressed: _logout,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              child: ElevatedButton.icon(
                onPressed: _showDoctorCodeDialog,
                icon: const Icon(Icons.vpn_key_rounded, size: 16),
                label: Text(
                  _tr('کۆدی دکتۆر', 'رمز الطبيب', 'Doctor code'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: navyDark,
                  foregroundColor: goldAccent,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
          title: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(color: doctorBlue, shape: BoxShape.circle),
                child: const Center(
                  child: Icon(Icons.local_hospital_rounded, color: Colors.white, size: 18),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'ڕێنما هێڵس | RENMA',
                style: TextStyle(color: navyDark, fontWeight: FontWeight.bold, fontSize: 17),
              ),
            ],
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [navyDark, navyLight],
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: navyDark.withValues(alpha: 0.35),
                          blurRadius: 16,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              radius: 30,
                              backgroundColor: Colors.white12,
                              child: Icon(Icons.person_rounded, color: goldAccent, size: 36),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr(
                                      'نەخۆشی بەڕێز',
                                      'المريض الكريم',
                                      'Dear Patient',
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                      fontFamilyFallback: [
                                        'Noto Sans Arabic',
                                        'Tahoma',
                                        'Arial',
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          patientFullName.isNotEmpty
                                              ? patientFullName
                                              : _tr(
                                                  'ناوی نەخۆش',
                                                  'اسم المريض',
                                                  'Patient name',
                                                ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 19,
                                            fontWeight: FontWeight.bold,
                                            fontFamilyFallback: [
                                              'Noto Sans Arabic',
                                              'Tahoma',
                                              'Arial',
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      _buildPatientLanguageButton(),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      if (patientAge.isNotEmpty) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(color: Colors.white12, borderRadius: BorderRadius.circular(6)),
                                          child: Text(
                                            _tr(
                                              'تەمەن: ${_formatAgeDisplay(patientAge)}',
                                              'العمر: ${_formatAgeDisplay(patientAge)}',
                                              'Age: ${_formatAgeDisplay(patientAge)}',
                                            ),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Text(patientPhone, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(color: Colors.white24, height: 1),
                        const SizedBox(height: 12),
                        InkWell(
                          onTap: _showSmartCardDialog,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                            decoration: BoxDecoration(
                              color: Colors.black26,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: goldAccent, width: 1.2),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.badge_rounded, color: goldAccent, size: 18),
                                const SizedBox(width: 8),
                                Text(
                                  _tr(
                                    'بینین و کۆپیکردنی ناسنامەی دیجیتاڵی نیلی (Smart Card)',
                                    'عرض ونسخ الهوية الصحية الرقمية (Smart Card)',
                                    'View and copy digital health ID (Smart Card)',
                                  ),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: goldAccent,
                                    fontWeight: FontWeight.bold,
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
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // فیدی ڕیکلامی ڕاستەوخۆ وەک فەیسبووک (وێنە + ڤیدیۆ)
                  _RenmaFacebookLiveAdsFeed(
                    userName: patientFullName,
                    userPhone: patientPhone,
                  ),

                  // سڕەی ڕاستەوخۆی ئەمڕۆ (Live Queue from Supabase)
                  if (patientPhone.trim().isNotEmpty)
                    _RenmaPatientLiveQueueCard(patientPhone: patientPhone),

                  const SizedBox(height: 20),

                  // دوو خزمەتگوزارییە سەرەکییەکە (نۆرەگرتن + پشکنین و ڕاپۆرت)
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const BookAppointmentScreen()),
                            );
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            height: 170,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.grey.shade200),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const CircleAvatar(
                                  radius: 34,
                                  backgroundColor: Color(0xFFE6F3F8),
                                  child: Icon(
                                    Icons.calendar_month_rounded,
                                    color: doctorBlue,
                                    size: 34,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr(
                                    'نۆرەگرتنی خێرا',
                                    'حجز موعد سريع',
                                    'Quick appointment',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: navyDark,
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
                      const SizedBox(width: 16),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => MedicalRecordsScreen(
                                  patientPhone: patientPhone,
                                  patientName: patientFullName,
                                  isDoctorUnlocked: false,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            height: 170,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.grey.shade200),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const CircleAvatar(
                                  radius: 34,
                                  backgroundColor: Color(0xFFEBF1F8),
                                  child: Icon(
                                    Icons.description_rounded,
                                    color: navyLight,
                                    size: 34,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr(
                                    'پشکنین و ڕاپۆرت',
                                    'الفحوصات والتقارير',
                                    'Tests & reports',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                    color: navyDark,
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
                  ),

                  const SizedBox(height: 16),

                  // ڕاداری دەرمان (Hero Card)
                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RenmaMedicationRadarScreen(
                            patientPhone: patientPhone,
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(22),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF0D534D),
                            Color(0xFF079447),
                          ],
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                        ),
                        borderRadius: BorderRadius.circular(22),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x28079447),
                            blurRadius: 14,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 30,
                            backgroundColor: Colors.white24,
                            child: Icon(
                              Icons.radar_rounded,
                              color: Colors.white,
                              size: 36,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        _tr(
                                          'ڕاداری دەرمان (Medication Radar)',
                                          'رادار الأدوية المباشر',
                                          'Live Medication Radar',
                                        ),
                                        style: const TextStyle(
                                          color: Colors.white,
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
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius:
                                            BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        _tr('زیندوو', 'مباشر', 'LIVE'),
                                        style: const TextStyle(
                                          color: Color(0xFF079447),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _tr(
                                    'بە یەک کلیک بزانە کام دەرمانخانەی نزیکت دەرمانەکانتی لا هەیە بە نرخ و نەخشەی GPS',
                                    'اعرف بنقرة واحدة أي صيدلية قريبة توفر أدويتك بالسعر وخريطة GPS',
                                    'Find which nearby pharmacy has your prescription in stock with price & GPS',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // چوار تایبەتمەندییە زیرەکەکەی ڕێنما هێڵس (فریاگوزاری QR، خێزان، هێڵکاری، بیرخەرەوەی دەنگی)
                  Row(
                    children: [
                      Expanded(
                        child: _buildSmartActionCard(
                          icon: Icons.emergency_rounded,
                          iconColor: const Color(0xFFC81E1E),
                          iconBg: const Color(0xFFFEE2E2),
                          title: _tr('پەساپۆرتی فریاگوزاری (QR)',
                              'جواز الطوارئ (QR)', 'Emergency QR'),
                          subtitle: _tr(
                              'جۆری خوێن و هەستیاری بۆ شاشەی داخراو',
                              'فصيلة الدم والحساسية لشاشة القفل',
                              'Blood type & allergies for lock screen'),
                          badge: _tr('ژیانڕزگار', 'طوارئ', 'SOS'),
                          badgeColor: const Color(0xFFC81E1E),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RenmaEmergencyPassportScreen(
                                patientName: patientFullName,
                                patientPhone: patientPhone,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _buildSmartActionCard(
                          icon: Icons.family_restroom_rounded,
                          iconColor: const Color(0xFF071F73),
                          iconBg: const Color(0xFFE8F0FE),
                          title: _tr('چاودێریی خێزان', 'رعاية العائلة',
                              'Family Guardian'),
                          subtitle: _tr(
                              'پرۆفایل و کارتی QR بۆ دایک، باوک و منداڵ',
                              'ملفات وبطاقات QR للعائلة',
                              'Profiles & QR cards for your family'),
                          badge: _tr('خێزان', 'عائلة', 'Family'),
                          badgeColor: const Color(0xFF0E52D9),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RenmaFamilyGuardianScreen(
                                guardianName: patientFullName,
                                guardianPhone: patientPhone,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        child: _buildSmartActionCard(
                          icon: Icons.show_chart_rounded,
                          iconColor: const Color(0xFF0E52D9),
                          iconBg: const Color(0xFFEEF4FF),
                          title: _tr('هێڵکاریی فەحسەکان', 'رسوم الفحوصات',
                              'Lab Charts'),
                          subtitle: _tr(
                              'شەکرە، زەخت، چەوری، غوددە و گورچیلە',
                              'السكر والضغط والكوليسترول والغدة',
                              'Track glucose, BP, cholesterol & TSH'),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RenmaLabTrendsScreen(
                                patientPhone: patientPhone,
                                patientName: patientFullName,
                                isDoctorUnlocked: false,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _buildSmartActionCard(
                          icon: Icons.record_voice_over_rounded,
                          iconColor: const Color(0xFF079447),
                          iconBg: const Color(0xFFECFDF3),
                          title: _tr('بیرخەرەوەی دەنگیی دەرمان',
                              'تذكير الأدوية الصوتي', 'Voice Med Reminders'),
                          subtitle: _tr(
                              'خشتەی خواردنی دەرمان + خوێندنەوەی دەنگی',
                              'جدول الأدوية اليومي مع قراءة صوتية',
                              'Daily pill schedule with voice guidance'),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RenmaMedicationReminderScreen(
                                patientPhone: patientPhone,
                                patientName: patientFullName,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  RenmaPublicAdsShowcase(
                    onBookTap: (_) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const BookAppointmentScreen(),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              const RenmaHealthStatisticsScreen(),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 18,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFF023E8A),
                            Color(0xFF1877F2),
                            Color(0xFF00A896),
                          ],
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: doctorBlue.withValues(alpha: 0.16),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 31,
                            backgroundColor: Colors.white24,
                            child: Icon(
                              Icons.public_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                          ),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _tr(
                                    'ئاماری تەندروستی RENMA',
                                    'إحصائيات RENMA الصحية',
                                    'RENMA Health Statistics',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                    fontFamilyFallback: [
                                      'Noto Sans Arabic',
                                      'Tahoma',
                                      'Arial',
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _tr(
                                    'ئاماری گشتی نەخۆشییە تۆمارکراوەکان',
                                    'الإحصائيات العامة للأمراض المسجلة',
                                    'General statistics of registered diseases',
                                  ),
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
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
                          const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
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
    );
  }
}

// ============================================================================
// فیدی ڕیکلامی ڕاستەوخۆ وەک فەیسبووک (وێنە + ڤیدیۆ)
// ============================================================================
class _RenmaFacebookLiveAdsFeed extends StatefulWidget {
  const _RenmaFacebookLiveAdsFeed({
    required this.userName,
    required this.userPhone,
  });

  final String userName;
  final String userPhone;

  @override
  State<_RenmaFacebookLiveAdsFeed> createState() =>
      _RenmaFacebookLiveAdsFeedState();
}

class _RenmaFacebookLiveAdsFeedState extends State<_RenmaFacebookLiveAdsFeed> {
  static const Color _primaryGreen = Color(0xFF1877F2);
  static const Color _accentGreen = Color(0xFF145DBF);
  static final Set<String> _registeredVideoViews = <String>{};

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
          .limit(25);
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

  void _downloadAdMedia({
    required String mediaUrl,
    required String imgData,
    required String title,
    required bool isVideo,
  }) {
    if (!kIsWeb) return;
    final safeName = title.trim().isEmpty
        ? 'renma_media'
        : title.trim().replaceAll(RegExp(r'[^\w\u0600-\u06FF]+'), '_');
    final ext = isVideo ? 'mp4' : 'png';
    final href = mediaUrl.isNotEmpty ? mediaUrl : imgData;
    if (href.isEmpty) return;
    html.AnchorElement(href: href)
      ..setAttribute('download', '$safeName.$ext')
      ..setAttribute('target', '_blank')
      ..click();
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

  Widget _buildVideoPlayer(String videoUrl, String uniqueId) {
    if (!kIsWeb) {
      return const Center(
        child: Icon(Icons.play_circle_fill_rounded, size: 48, color: _primaryGreen),
      );
    }
    final viewType = 'renma-ad-video-$uniqueId';
    if (!_registeredVideoViews.contains(viewType)) {
      _registeredVideoViews.add(viewType);
      ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
        final video = html.VideoElement()
          ..src = videoUrl
          ..controls = true
          ..setAttribute('playsinline', 'true')
          ..style.width = '100%'
          ..style.height = '100%'
          ..style.objectFit = 'cover'
          ..style.backgroundColor = '#000000'
          ..style.borderRadius = '12px';
        return video;
      });
    }
    return HtmlElementView(viewType: viewType);
  }

  Future<Map<String, dynamic>?> _pickMediaFile({required bool isVideo}) async {
    if (!kIsWeb) return null;
    final completer = Completer<Map<String, dynamic>?>();
    final input = html.FileUploadInputElement()
      ..accept = isVideo ? 'video/*' : 'image/*';
    input.onChange.listen((_) {
      final file = input.files?.isNotEmpty == true ? input.files!.first : null;
      if (file == null) {
        if (!completer.isCompleted) completer.complete(null);
        return;
      }
      final reader = html.FileReader();
      reader.onLoadEnd.listen((_) {
        final result = reader.result;
        if (result is ByteBuffer) {
          final bytes = Uint8List.view(result);
          if (!completer.isCompleted) {
            completer.complete({
              'bytes': bytes,
              'name': file.name,
              'type': file.type.isNotEmpty
                  ? file.type
                  : (isVideo ? 'video/mp4' : 'image/jpeg'),
              'isVideo': isVideo,
            });
          }
        } else {
          if (!completer.isCompleted) completer.complete(null);
        }
      });
      reader.readAsArrayBuffer(file);
    });
    input.click();
    return completer.future;
  }

  Future<void> _openComposerDialog({bool startWithVideo = false}) async {
    final titleCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final phoneCtrl = TextEditingController(text: widget.userPhone);
    Map<String, dynamic>? pickedMedia;
    bool saving = false;

    if (startWithVideo) {
      pickedMedia = await _pickMediaFile(isVideo: true);
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final hasMedia = pickedMedia != null;
          final isVideo = pickedMedia?['isVideo'] == true;
          final Uint8List? mediaBytes =
              hasMedia ? pickedMedia!['bytes'] as Uint8List : null;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: const Row(
                children: [
                  Icon(Icons.campaign_rounded, color: _primaryGreen, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'بڵاوکردنەوەی ڕیکلام (وێنە یان ڤیدیۆ)',
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15.5,
                        color: _primaryGreen),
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
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final res =
                                          await _pickMediaFile(isVideo: false);
                                      if (res != null) {
                                        setDialogState(() => pickedMedia = res);
                                      }
                                    },
                              icon: const Icon(Icons.photo_library_rounded,
                                  color: Colors.green),
                              label: const Text('هەڵبژاردنی وێنە'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final res =
                                          await _pickMediaFile(isVideo: true);
                                      if (res != null) {
                                        setDialogState(() => pickedMedia = res);
                                      }
                                    },
                              icon: const Icon(Icons.videocam_rounded,
                                  color: Colors.redAccent),
                              label: const Text('هەڵبژاردنی ڤیدیۆ'),
                            ),
                          ),
                        ],
                      ),
                      if (hasMedia) ...[
                        const SizedBox(height: 10),
                        Container(
                          height: 160,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _accentGreen),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: isVideo
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.video_file_rounded,
                                          size: 46, color: Colors.redAccent),
                                      const SizedBox(height: 6),
                                      Text(
                                        'ڤیدیۆ ئامادەیە: ${pickedMedia!['name']}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 12.5),
                                      ),
                                    ],
                                  ),
                                )
                              : Image.memory(mediaBytes!, fit: BoxFit.cover),
                        ),
                      ],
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
                          labelText: 'وردەکاری و زانیاری ڕیکلامەکە',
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
                  style: FilledButton.styleFrom(backgroundColor: _primaryGreen),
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
                            final client = Supabase.instance.client;
                            String mediaUrl = '';
                            String mediaType = 'text';
                            String imageDataFallback = '';

                            if (hasMedia && mediaBytes != null) {
                              mediaType = isVideo ? 'video' : 'image';
                              final ext = (pickedMedia!['name'] as String)
                                  .split('.')
                                  .last
                                  .toLowerCase();
                              final safeExt = ext.length <= 5 ? ext : (isVideo ? 'mp4' : 'jpg');
                              final filePath =
                                  'ads/${DateTime.now().millisecondsSinceEpoch}.$safeExt';

                              try {
                                await client.storage
                                    .from('renma_ads_media')
                                    .uploadBinary(
                                      filePath,
                                      mediaBytes,
                                      fileOptions: FileOptions(
                                        contentType:
                                            pickedMedia!['type'] as String,
                                        upsert: true,
                                      ),
                                    );
                                mediaUrl = client.storage
                                    .from('renma_ads_media')
                                    .getPublicUrl(filePath);
                              } catch (storageErr) {
                                if (!isVideo && mediaBytes.length < 1500000) {
                                  imageDataFallback =
                                      'data:${pickedMedia!['type']};base64,${base64Encode(mediaBytes)}';
                                } else {
                                  throw Exception(
                                      'تکایە لە Supabase → Storage فۆڵدەری Public بە ناوی renma_ads_media دروست بکە بۆ بڵاوکردنەوەی ڤیدیۆ.\n($storageErr)');
                                }
                              }
                            }

                            final baseRow = <String, dynamic>{
                              'title': title,
                              'description': descCtrl.text.trim(),
                              'image_data': imageDataFallback,
                              'contact_phone': phoneCtrl.text.trim(),
                              'author_name': widget.userName,
                              'author_phone': widget.userPhone,
                              'created_at':
                                  DateTime.now().toUtc().toIso8601String(),
                            };

                            try {
                              await client.from('renma_live_ads').insert({
                                ...baseRow,
                                'media_url': mediaUrl,
                                'media_type': mediaType,
                              });
                            } catch (_) {
                              await client.from('renma_live_ads').insert(baseRow);
                            }

                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            await _loadAds();
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'ڕیکلامەکەت بە سەرکەوتوویی بڵاوکرایەوە ✓'),
                                  backgroundColor: _primaryGreen,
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
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.publish_rounded, size: 18),
                  label: Text(saving ? 'بڵاودەکرێتەوە...' : 'بڵاوکردنەوەی ڕاستەوخۆ'),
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

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // سەندوقی دانانی ڕیکلام وەک فەیسبووک
          InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _openComposerDialog(startWithVideo: false),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F6FA),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 18,
                    backgroundColor: _primaryGreen,
                    child: Icon(Icons.campaign_rounded,
                        color: Colors.white, size: 19),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'ڕیکلامێک دابنێ (وێنە یان ڤیدیۆ)، ${widget.userName.isNotEmpty ? widget.userName : "بەڕێز"}...',
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: () => _openComposerDialog(startWithVideo: false),
                  icon: const Icon(Icons.photo_library_rounded,
                      color: Colors.green, size: 20),
                  label: const Text('وێنە',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: Colors.black87)),
                ),
              ),
              Container(width: 1, height: 22, color: Colors.grey.shade300),
              Expanded(
                child: TextButton.icon(
                  onPressed: () => _openComposerDialog(startWithVideo: true),
                  icon: const Icon(Icons.videocam_rounded,
                      color: Colors.redAccent, size: 20),
                  label: const Text('ڤیدیۆ',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, color: Colors.black87)),
                ),
              ),
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_ads.isNotEmpty) ...[
            const Divider(height: 18),
            ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _ads.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (_, idx) {
                  final ad = _ads[idx];
                  final adId = (ad['id'] ?? idx).toString();
                  final title = (ad['title'] ?? '').toString();
                  final desc = (ad['description'] ?? '').toString();
                  final phone = (ad['contact_phone'] ?? '').toString();
                  final author = (ad['author_name'] ?? '').toString();
                  final mediaUrl = (ad['media_url'] ?? '').toString();
                  final mediaType = (ad['media_type'] ?? '').toString();
                  final imgData = (ad['image_data'] ?? '').toString();
                  final isVideo = mediaType == 'video' && mediaUrl.isNotEmpty;
                  final bytes =
                      imgData.isNotEmpty ? _decodeDataUrl(imgData) : null;
                  final isMine = widget.userPhone.isNotEmpty &&
                      (ad['author_phone'] ?? '').toString() == widget.userPhone;

                  return Container(
                    width: double.infinity,
                    height: 390,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 280,
                          width: double.infinity,
                          child: isVideo
                              ? _buildVideoPlayer(mediaUrl, adId)
                              : (mediaUrl.isNotEmpty
                                  ? Image.network(mediaUrl, fit: BoxFit.cover)
                                  : (bytes != null
                                      ? Image.memory(bytes, fit: BoxFit.cover)
                                      : Container(
                                          color: const Color(0xFFE7F3FF),
                                          child: const Icon(
                                            Icons.campaign_rounded,
                                            size: 42,
                                            color: _primaryGreen,
                                          ),
                                        ))),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13.5,
                                          color: Color(0xFF0F2B5B),
                                        ),
                                      ),
                                    ),
                                    if (mediaUrl.isNotEmpty || bytes != null)
                                      InkWell(
                                        onTap: () => _downloadAdMedia(
                                          mediaUrl: mediaUrl,
                                          imgData: imgData,
                                          title: title,
                                          isVideo: isVideo,
                                        ),
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 6),
                                          child: Icon(
                                            Icons.download_rounded,
                                            size: 20,
                                            color: _primaryGreen,
                                          ),
                                        ),
                                      ),
                                    if (isMine)
                                      InkWell(
                                        onTap: () async {
                                          try {
                                            await Supabase.instance.client
                                                .from('renma_live_ads')
                                                .delete()
                                                .eq('id', ad['id']);
                                            await _loadAds();
                                          } catch (_) {}
                                        },
                                        child: const Icon(
                                          Icons.delete_outline_rounded,
                                          size: 18,
                                          color: Colors.redAccent,
                                        ),
                                      ),
                                  ],
                                ),
                                if (desc.isNotEmpty)
                                  Text(
                                    desc,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11.5, color: Colors.black54),
                                  ),
                                const Spacer(),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        author,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 11,
                                            color: Colors.black45),
                                      ),
                                    ),
                                    if (phone.isNotEmpty)
                                      Text(
                                        '📞 $phone',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.bold,
                                          color: _primaryGreen,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ],
      ),
    );
  }
}

class _RenmaPatientLiveQueueCard extends StatefulWidget {
  const _RenmaPatientLiveQueueCard({required this.patientPhone});

  final String patientPhone;

  @override
  State<_RenmaPatientLiveQueueCard> createState() =>
      _RenmaPatientLiveQueueCardState();
}

class _RenmaPatientLiveQueueCardState
    extends State<_RenmaPatientLiveQueueCard> {
  Timer? _timer;
  bool _hasActive = false;
  int _myQueue = 0;
  int _servingQueue = 0;
  String _doctorName = '';
  String _appDate = '';

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _todayIso() {
    final n = DateTime.now();
    return '${n.year.toString().padLeft(4, '0')}-'
        '${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  Future<void> _load() async {
    final phone = widget.patientPhone.trim();
    if (phone.isEmpty) return;
    try {
      final today = _todayIso();
      final myRows = await Supabase.instance.client
          .from('appointments')
          .select('id, doctor_id, doctor_name, appointment_date, queue_number, status')
          .eq('patient_phone', phone)
          .gte('appointment_date', today)
          .inFilter('status', ['confirmed', 'booked', 'pending'])
          .order('appointment_date', ascending: true)
          .limit(1);

      if (myRows.isEmpty) {
        if (mounted) setState(() => _hasActive = false);
        return;
      }

      final row = Map<String, dynamic>.from(myRows.first);
      final docId = (row['doctor_id'] ?? '').toString();
      final appDate = (row['appointment_date'] ?? '').toString();
      final docName = (row['doctor_name'] ?? 'پزیشک').toString();
      int myQ = (row['queue_number'] is num)
          ? (row['queue_number'] as num).toInt()
          : 0;
      int servingQ = 0;

      if (docId.isNotEmpty && appDate.isNotEmpty) {
        final dayRows = await Supabase.instance.client
            .from('appointments')
            .select('id, queue_number, status')
            .eq('doctor_id', docId)
            .eq('appointment_date', appDate)
            .order('created_at', ascending: true);

        int completed = 0;
        for (int i = 0; i < dayRows.length; i++) {
          final r = dayRows[i];
          if (r['status'] == 'completed') completed++;
          if (r['id'].toString() == row['id'].toString() && myQ == 0) {
            myQ = i + 1;
          }
        }
        if (completed > 0) servingQ = completed + 1;
      }

      if (mounted && myQ > 0) {
        setState(() {
          _hasActive = true;
          _doctorName = docName;
          _appDate = appDate;
          _myQueue = myQ;
          _servingQueue = servingQ;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_hasActive || _myQueue == 0) return const SizedBox.shrink();
    final ahead = (_myQueue - _servingQueue).clamp(0, 999);
    final mins = ahead * 10;

    final Color bg;
    final Color border;
    final String title;
    final String sub;

    if (_servingQueue == _myQueue) {
      bg = const Color(0xFFF0FDF4);
      border = const Color(0xFF16A34A);
      title = '🎉 ئێستا نۆرەی تۆیە! (#$_myQueue)';
      sub = 'فەرموو بۆ ژووری $_doctorName.';
    } else if (ahead <= 2 && _servingQueue > 0) {
      bg = const Color(0xFFFFFBEB);
      border = const Color(0xFFD97706);
      title = '⚠️ تەنها $ahead نەخۆش لە پێشت ماوە!';
      sub = 'ئامادەبە و بەرەو نۆرینگەی $_doctorName بەڕێ بکەوە (~$mins خولەک).';
    } else if (_servingQueue == 0) {
      bg = const Color(0xFFF0F9FF);
      border = const Color(0xFF0284C7);
      title = 'نۆرەکەت تۆمارکراوە لای $_doctorName';
      sub = 'بەروار: $_appDate • ژمارەی سڕەت: #$_myQueue';
    } else {
      bg = const Color(0xFFF0F9FF);
      border = const Color(0xFF0284C7);
      title = 'ئێستا ژمارە (#$_servingQueue) لە ژوورەوەیە — سڕەی تۆ #$_myQueue';
      sub = '$ahead نەخۆش لە پێشت ماون • نزیکەی $mins خولەک.';
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.8),
      ),
      child: Row(
        children: [
          Icon(Icons.hourglass_top_rounded, color: border, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: border,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sub,
                  style: const TextStyle(fontSize: 12.5, color: Colors.black87),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _load,
            icon: Icon(Icons.refresh_rounded, color: border),
          ),
        ],
      ),
    );
  }
}


