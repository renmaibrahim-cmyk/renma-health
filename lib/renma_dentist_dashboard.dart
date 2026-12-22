// RENMA HEALTH — Dentist Features integrated into Blue General Board
// 1. RenmaDentistDashboard delegates directly to DoctorHomeScreen (blue menu only)
// 2. RenmaDentalChartPanel (3D 32-Tooth Interactive Chart + Multi-Doctor History)
// 3. RenmaDentalInstallmentsPanel (Patient Installments & Accounts)
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:html' as html;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'doctor_portal_screen_chat_approval_preview.dart' as renma_general_board;
import 'renma_language.dart';

class RenmaDentistDashboard extends StatelessWidget {
  const RenmaDentistDashboard({
    super.key,
    required this.doctorRow,
  });

  final Map<String, dynamic> doctorRow;

  @override
  Widget build(BuildContext context) {
    final doctorModel = renma_general_board.DoctorModel.fromMap(doctorRow);
    return renma_general_board.DoctorHomeScreen(
      key: ValueKey('renma_dentist_general_board_${doctorModel.id}'),
      doctor: doctorModel,
    );
  }
}

// ============================================================================
// 1. 3D 32-TOOTH DENTAL CHART PANEL (Shared Multi-Doctor History)
// ============================================================================
class RenmaDentalChartPanel extends StatefulWidget {
  const RenmaDentalChartPanel({
    super.key,
    required this.doctorId,
  });

  final String doctorId;

  @override
  State<RenmaDentalChartPanel> createState() => _RenmaDentalChartPanelState();
}

class _RenmaDentalChartPanelState extends State<RenmaDentalChartPanel> {
  static const Color _navy = Color(0xFF079447);
  static const Color _navyLight = Color(0xFF14775C);
  static const Color _border = Color(0xFFDCE6F3);

  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  bool _loading = false;
  bool _hasSearched = false;
  String _loadedPhone = '';
  String _currentDoctorName = '';
  int? _filterTooth;
  String? _activeCondition;
  Map<int, Map<String, dynamic>> _toothMap = {};
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _xrays = [];
  bool _uploadingXray = false;
  final TextEditingController _accessCodeCtrl = TextEditingController();
  bool _hasOtherDoctorsData = false;
  bool _hasGlobalAccess = false;
  DateTime? _accessExpiresAt;
  bool _verifyingCode = false;

  static const List<Map<String, dynamic>> _xrayTypes = [
    {
      'key': 'opg',
      'ku': 'تیشکی پانۆراما',
      'en': 'OPG (Panoramic)',
      'icon': Icons.panorama_wide_angle_rounded,
      'color': Color(0xFF0E7490),
    },
    {
      'key': 'periapical',
      'ku': 'تیشکی بچووکی ددان',
      'en': 'Periapical (PA)',
      'icon': Icons.center_focus_strong_rounded,
      'color': Color(0xFF1D4ED8),
    },
    {
      'key': 'cbct',
      'ku': 'تیشکی سێ ڕەهەندی',
      'en': 'CBCT (3D Scan)',
      'icon': Icons.view_in_ar_rounded,
      'color': Color(0xFF7C3AED),
    },
    {
      'key': 'ceph',
      'ku': 'تیشکی تەنیشتی سەر',
      'en': 'Cephalometric',
      'icon': Icons.face_retouching_natural_rounded,
      'color': Color(0xFF0F766E),
    },
    {
      'key': 'bitewing',
      'ku': 'تیشکی نێوان ددانەکان',
      'en': 'Bitewing',
      'icon': Icons.view_column_rounded,
      'color': Color(0xFFB45309),
    },
    {
      'key': 'occlusal',
      'ku': 'تیشکی سەقف و بنی دەم',
      'en': 'Occlusal',
      'icon': Icons.hdr_strong_rounded,
      'color': Color(0xFFBE185D),
    },
    {
      'key': 'clinical',
      'ku': 'وێنەی کلینیکی',
      'en': 'Clinical Photos',
      'icon': Icons.photo_camera_rounded,
      'color': Color(0xFF047857),
    },
  ];

  static const List<int> _upperRight = [18, 17, 16, 15, 14, 13, 12, 11];
  static const List<int> _upperLeft = [21, 22, 23, 24, 25, 26, 27, 28];
  static const List<int> _lowerRight = [48, 47, 46, 45, 44, 43, 42, 41];
  static const List<int> _lowerLeft = [31, 32, 33, 34, 35, 36, 37, 38];

  static const Map<String, Color> _conditionColors = {
    'healthy': Color(0xFFFFFFFF),
    'decay': Color(0xFFEF4444),
    'filling': Color(0xFF3B82F6),
    'root_canal': Color(0xFFF59E0B),
    'crown': Color(0xFF8B5CF6),
    'implant': Color(0xFF10B981),
    'extracted': Color(0xFF374151),
    'braces': Color(0xFF06B6D4),
  };

  @override
  void initState() {
    super.initState();
    _loadCurrentDoctorName();
  }

  Future<void> _loadCurrentDoctorName() async {
    if (widget.doctorId.isEmpty) return;
    try {
      final row = await Supabase.instance.client
          .from('doctors')
          .select('name')
          .eq('id', widget.doctorId)
          .maybeSingle();
      final name = (row?['name'] ?? '').toString().trim();
      if (name.isNotEmpty && mounted) {
        setState(() => _currentDoctorName = name);
      }
    } catch (_) {}
  }

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  String _conditionLabel(String key) {
    switch (key) {
      case 'decay':
        return _tr('کلۆر', 'تسوس', 'Decay');
      case 'filling':
        return _tr('پڕکردنەوە', 'حشوة', 'Filling');
      case 'root_canal':
        return _tr('چارەسەری ڕەگی ددان', 'عصب', 'Root Canal');
      case 'crown':
        return _tr('کیف کردن', 'تلبيس (تاج)', 'Crown');
      case 'implant':
        return _tr('چاندنەوە', 'زراعة', 'Implant');
      case 'extracted':
        return _tr('کێشراوە', 'مخلوع', 'Extracted');
      case 'braces':
        return _tr('تەل (ڕاستکردنەوە)', 'تقويم', 'Braces');
      default:
        return _tr('تەندروست', 'سليم', 'Healthy');
    }
  }

  String _normalizePhone(String raw) {
    var text = raw.trim();
    const digitSets = ['٠١٢٣٤٥٦٧٨٩', '۰۱۲۳۴۵۶۷۸۹'];
    for (final digits in digitSets) {
      for (var i = 0; i < 10; i++) {
        text = text.replaceAll(digits[i], '$i');
      }
    }
    text = text.replaceAll(RegExp(r'[^0-9+]'), '');
    if (text.startsWith('+964')) {
      text = '0${text.substring(4)}';
    } else if (text.startsWith('00964')) {
      text = '0${text.substring(5)}';
    }
    return text;
  }

  String _displayDoctorLabel(Map<String, dynamic> item) {
    final recDocId = (item['doctor_id'] ?? '').toString().trim();
    if (recDocId.isNotEmpty && recDocId == widget.doctorId) {
      return _currentDoctorName.isNotEmpty
          ? '$_currentDoctorName (${_tr('تۆ', 'أنت', 'You')})'
          : _tr('تۆ (ئەم نۆرینگەیە)', 'أنت (هذه العيادة)', 'You (This Clinic)');
    }
    return _tr('پزیشکێکی تر', 'طبيب آخر', 'Another Doctor');
  }

  Future<void> _verifyAccessCode() async {
    final phone = _loadedPhone.isNotEmpty
        ? _loadedPhone
        : _normalizePhone(_phoneCtrl.text);
    final code = _accessCodeCtrl.text.trim();
    if (phone.isEmpty || code.isEmpty) {
      _snack(
        _tr('تکایە کۆدی ١٢ کاتژمێری نەخۆش بنووسە', 'أدخل رمز المريض أولاً',
            'Enter patient access code first'),
        color: Colors.orange,
      );
      return;
    }
    setState(() => _verifyingCode = true);
    try {
      final client = Supabase.instance.client;
      final nowUtc = DateTime.now().toUtc();
      final row = await client
          .from('renma_dental_access_codes')
          .select()
          .eq('patient_phone', phone)
          .eq('access_code', code)
          .maybeSingle();

      if (row == null) {
        if (mounted) setState(() => _verifyingCode = false);
        _snack(
          _tr('کۆدەکە هەڵەیە یان بەسەرچووە', 'الرمز غير صحيح أو منتهي الصلاحية',
              'Invalid or expired code'),
          color: Colors.redAccent,
        );
        return;
      }

      final expRaw = (row['expires_at'] ?? '').toString();
      final expDt = DateTime.tryParse(expRaw)?.toUtc();
      if (expDt != null && expDt.isBefore(nowUtc)) {
        if (mounted) setState(() => _verifyingCode = false);
        _snack(
          _tr('ماوەی ١٢ کاتژمێری ئەم کۆدە تەواو بووە، داوای کۆدی نوێ لە نەخۆش بکە',
              'انتهت صلاحية هذا الرمز (١٢ ساعة)',
              'This 12-hour code has expired'),
          color: Colors.redAccent,
        );
        return;
      }

      final newExpiry = nowUtc.add(const Duration(hours: 12));
      await client.from('renma_dental_access_codes').update({
        'granted_doctor_id': widget.doctorId,
        'expires_at': newExpiry.toIso8601String(),
      }).eq('id', row['id']);

      _accessCodeCtrl.clear();
      if (mounted) setState(() => _verifyingCode = false);
      await _loadChart(silent: true);
      _snack(
        _tr('مۆڵەتی بینینی مێژووی تەواوی نەخۆش بۆ ١٢ کاتژمێر کرایەوە ✓',
            'تم فتح سجل المريض الكامل لمدة ١٢ ساعة ✓',
            'Full patient history unlocked for 12 hours ✓'),
        color: _navy,
      );
    } catch (e) {
      if (mounted) setState(() => _verifyingCode = false);
      _snack('$e', color: Colors.redAccent);
    }
  }

  String _formatDateTime(dynamic raw) {
    final dt = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (dt == null) return '';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d  $hh:$mm';
  }

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _nameCtrl.dispose();
    _accessCodeCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {Color color = _navyLight}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  Future<void> _loadChart({bool silent = false}) async {
    final phone = _normalizePhone(_phoneCtrl.text);
    if (phone.isEmpty) {
      if (!silent) {
        _snack(
          _tr('سەرەتا ژمارە مۆبایلی نەخۆش بنووسە', 'أدخل رقم هاتف المريض أولاً',
              'Enter patient phone first'),
          color: Colors.orange,
        );
      }
      return;
    }
    if (_phoneCtrl.text.trim() != phone) {
      _phoneCtrl.text = phone;
    }
    setState(() {
      _loading = true;
      _hasSearched = true;
      _filterTooth = null;
    });

    try {
      final client = Supabase.instance.client;

      // 1. Check if current doctor has an active 12-hour access grant for this patient
      bool hasGlobalAccess = false;
      DateTime? accessExpiresAt;
      try {
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final grantRow = await client
            .from('renma_dental_access_codes')
            .select()
            .eq('patient_phone', phone)
            .eq('granted_doctor_id', widget.doctorId)
            .gt('expires_at', nowIso)
            .order('expires_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (grantRow != null) {
          hasGlobalAccess = true;
          accessExpiresAt =
              DateTime.tryParse((grantRow['expires_at'] ?? '').toString())
                  ?.toLocal();
        }
      } catch (_) {}

      // 2. Fetch all chart records, history, and X-rays for this phone
      final chartRows = await client
          .from('renma_dental_chart_records')
          .select()
          .eq('patient_phone', phone)
          .order('updated_at', ascending: true);
      final allChartList = List<Map<String, dynamic>>.from(chartRows);

      List<Map<String, dynamic>> allHistoryList = [];
      try {
        final histRows = await client
            .from('renma_dental_treatment_history')
            .select()
            .eq('patient_phone', phone)
            .order('created_at', ascending: false);
        allHistoryList = List<Map<String, dynamic>>.from(histRows);
      } catch (_) {
        allHistoryList = allChartList.reversed
            .map((item) => <String, dynamic>{
                  ...item,
                  'created_at': item['updated_at'],
                })
            .toList();
      }

      List<Map<String, dynamic>> allXrayList = [];
      try {
        final xrayRows = await client
            .from('renma_dental_xrays')
            .select()
            .eq('patient_phone', phone)
            .order('created_at', ascending: false);
        allXrayList = List<Map<String, dynamic>>.from(xrayRows);
      } catch (_) {}

      // Detect if other doctors have records for this patient
      bool hasOtherDocs = false;
      for (final row in [...allChartList, ...allHistoryList, ...allXrayList]) {
        final dId = (row['doctor_id'] ?? '').toString().trim();
        if (dId.isNotEmpty && dId != widget.doctorId) {
          hasOtherDocs = true;
          break;
        }
      }

      // Filter: if no 12-hour global access, show only this doctor's own records
      final chartList = hasGlobalAccess
          ? allChartList
          : allChartList
              .where((r) => (r['doctor_id'] ?? '').toString() == widget.doctorId)
              .toList();
      final historyList = hasGlobalAccess
          ? allHistoryList
          : allHistoryList
              .where((r) => (r['doctor_id'] ?? '').toString() == widget.doctorId)
              .toList();
      final xrayList = hasGlobalAccess
          ? allXrayList
          : allXrayList
              .where((r) => (r['doctor_id'] ?? '').toString() == widget.doctorId)
              .toList();

      final map = <int, Map<String, dynamic>>{};
      String foundPatientName = '';

      for (final item in chartList) {
        final numVal = int.tryParse('${item['tooth_number']}');
        if (numVal != null) map[numVal] = item;
        final pName = (item['patient_name'] ?? '').toString().trim();
        if (pName.isNotEmpty && pName != phone) {
          foundPatientName = pName;
        }
      }

      for (final item in allHistoryList) {
        if (foundPatientName.isEmpty) {
          final pName = (item['patient_name'] ?? '').toString().trim();
          if (pName.isNotEmpty && pName != phone) {
            foundPatientName = pName;
          }
        }
      }

      if (!mounted) return;
      if (_nameCtrl.text.trim().isEmpty && foundPatientName.isNotEmpty) {
        _nameCtrl.text = foundPatientName;
      }

      setState(() {
        _toothMap = map;
        _history = historyList;
        _xrays = xrayList;
        _loadedPhone = phone;
        _hasOtherDoctorsData = hasOtherDocs;
        _hasGlobalAccess = hasGlobalAccess;
        _accessExpiresAt = accessExpiresAt;
        _loading = false;
      });

      if (!silent) {
        if (map.isEmpty && historyList.isEmpty) {
          _snack(
            _tr(
              'هیچ تۆمارێکی پێشوو بۆ $phone نەدۆزرایەوە (نەخۆشی نوێ)',
              'لا يوجد سجل سابق للرقم $phone (مريض جديد)',
              'No previous dental records for $phone',
            ),
            color: Colors.blueGrey,
          );
        } else {
          _snack(
            _tr(
              '${map.length} ددان و ${historyList.length} تۆماری مێژوویی هەموو دکتۆرەکان دۆزرایەوە ✓',
              'تم تحميل ${map.length} سن و ${historyList.length} سجل لجميع الأطباء ✓',
              'Loaded ${map.length} teeth & ${historyList.length} records ✓',
            ),
            color: _navy,
          );
        }
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack('$e', color: Colors.redAccent);
    }
  }

  Future<void> _editToothDialog(int toothNumber) async {
    final phone = _normalizePhone(_phoneCtrl.text);
    if (phone.isEmpty) {
      _snack(
        _tr('سەرەتا ژمارە مۆبایلی نەخۆش بنووسە', 'أدخل رقم الهاتف أولاً',
            'Enter patient phone first'),
        color: Colors.orange,
      );
      return;
    }
    if (_phoneCtrl.text.trim() != phone) {
      _phoneCtrl.text = phone;
    }

    final existing = _toothMap[toothNumber];
    final toothHistory = _history
        .where((h) => int.tryParse('${h['tooth_number']}') == toothNumber)
        .toList();
    String selectedCondition = _activeCondition ?? (existing?['condition'] ?? 'healthy').toString();
    final notesCtrl =
        TextEditingController(text: (existing?['notes'] ?? '').toString());
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              '${_tr('ددانی ژمارە', 'السن رقم', 'Tooth #')} $toothNumber',
              style: const TextStyle(fontWeight: FontWeight.w900, color: _navy),
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _conditionColors.keys.map((key) {
                        final active = selectedCondition == key;
                        final c = _conditionColors[key]!;
                        return ChoiceChip(
                          selected: active,
                          selectedColor: _navyLight.withValues(alpha: 0.2),
                          avatar: CircleAvatar(
                            backgroundColor:
                                c == Colors.white ? Colors.grey.shade200 : c,
                            radius: 8,
                          ),
                          label: Text(_conditionLabel(key)),
                          onSelected: (_) =>
                              setDialogState(() => selectedCondition = key),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: _tr('تێبینی چارەسەری نوێ',
                            'ملاحظات العلاج الجديد', 'Treatment notes'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (toothHistory.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Divider(height: 1),
                      const SizedBox(height: 10),
                      Text(
                        _tr(
                          'کارەکانی پێشووی ئەم ددانە (${toothHistory.length}):',
                          'الأعمال السابقة لهذا السن (${toothHistory.length}):',
                          'Previous work on this tooth (${toothHistory.length}):',
                        ),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          color: _navy,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...toothHistory.take(5).map((h) {
                        final hCond = (h['condition'] ?? 'healthy').toString();
                        final hDoc = _displayDoctorLabel(h);
                        final hNote = (h['notes'] ?? '').toString().trim();
                        final hDate =
                            _formatDateTime(h['created_at'] ?? h['updated_at']);
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF6F9FC),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_conditionLabel(hCond)}  •  ${hDoc.isEmpty ? _tr('دکتۆر', 'طبيب', 'Doctor') : hDoc}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: _navy,
                                ),
                              ),
                              if (hDate.isNotEmpty)
                                Text(
                                  hDate,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                              if (hNote.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                    hNote,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() => saving = true);
                        try {
                          final nowIso = DateTime.now().toUtc().toIso8601String();
                          final patientName = _nameCtrl.text.trim().isEmpty
                              ? phone
                              : _nameCtrl.text.trim();
                          final doctorName = _currentDoctorName.isNotEmpty
                              ? _currentDoctorName
                              : _tr('دکتۆری ددان', 'طبيب أسنان', 'Dentist');
                          final noteText = notesCtrl.text.trim();

                          try {
                            await Supabase.instance.client
                                .from('renma_dental_chart_records')
                                .upsert(
                              {
                                'doctor_id': widget.doctorId,
                                'doctor_name': doctorName,
                                'patient_name': patientName,
                                'patient_phone': phone,
                                'tooth_number': toothNumber,
                                'condition': selectedCondition,
                                'notes': noteText,
                                'updated_at': nowIso,
                              },
                              onConflict: 'doctor_id,patient_phone,tooth_number',
                            );
                          } catch (_) {
                            await Supabase.instance.client
                                .from('renma_dental_chart_records')
                                .upsert(
                              {
                                'doctor_id': widget.doctorId,
                                'patient_name': patientName,
                                'patient_phone': phone,
                                'tooth_number': toothNumber,
                                'condition': selectedCondition,
                                'notes': noteText,
                                'updated_at': nowIso,
                              },
                              onConflict: 'doctor_id,patient_phone,tooth_number',
                            );
                          }

                          try {
                            await Supabase.instance.client
                                .from('renma_dental_treatment_history')
                                .insert({
                              'doctor_id': widget.doctorId,
                              'doctor_name': doctorName,
                              'patient_phone': phone,
                              'patient_name': patientName,
                              'tooth_number': toothNumber,
                              'condition': selectedCondition,
                              'notes': noteText,
                              'created_at': nowIso,
                            });
                          } catch (_) {}

                          if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                          await _loadChart(silent: true);
                          _snack(_tr(
                            'ددانی $toothNumber خەزن کرا و لە مێژوو تۆمار کرا ✓',
                            'تم حفظ السن $toothNumber في السجل ✓',
                            'Tooth $toothNumber saved to history ✓',
                          ));
                        } catch (e) {
                          setDialogState(() => saving = false);
                          _snack('$e', color: Colors.redAccent);
                        }
                      },
                child: Text(saving ? '...' : _tr('خەزنکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
    notesCtrl.dispose();
  }

  Widget _buildToothTile(int number) {
    final rec = _toothMap[number];
    final cond = (rec?['condition'] ?? 'healthy').toString();
    final noteText = (rec?['notes'] ?? '').toString().trim();
    final docName = rec != null ? _displayDoctorLabel(rec) : '';
    final hasNote = noteText.isNotEmpty;
    final isUpper = number < 30;
    final lastDigit = number % 10;
    final toothKind = lastDigit >= 6
        ? 'molar'
        : (lastDigit >= 4 ? 'premolar' : 'incisor');
    final fillColor = _conditionColors[cond] ?? Colors.white;
    final isHealthy = cond == 'healthy' || fillColor == Colors.white;
    final tooltipText = [
      '$number • ${_conditionLabel(cond)}',
      if (docName.isNotEmpty) docName,
      if (noteText.isNotEmpty) noteText,
    ].join('\n');

    return _RenmaInteractiveToothTile(
      number: number,
      condition: cond,
      fillColor: fillColor,
      isHealthy: isHealthy,
      isUpper: isUpper,
      toothKind: toothKind,
      hasNote: hasNote,
      tooltip: tooltipText,
      onTap: () => _editToothDialog(number),
    );
  }

  Widget _buildJawArch({
    required bool isUpper,
    required String title,
    required List<int> rightTeeth,
    required List<int> leftTeeth,
  }) {
    final allTeeth = [...rightTeeth, ...leftTeeth];
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white24),
          ),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            height: 118,
            child: Row(
              crossAxisAlignment:
                  isUpper ? CrossAxisAlignment.start : CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < allTeeth.length; i++) ...[
                  if (i == rightTeeth.length) const SizedBox(width: 16),
                  Builder(
                    builder: (_) {
                      final dist = (i - (allTeeth.length / 2 - 0.5)).abs();
                      final offset = dist * dist * 0.42;
                      return Transform.translate(
                        offset: Offset(0, isUpper ? offset : -offset),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2.5),
                          child: _buildToothTile(allTeeth[i]),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Map<String, dynamic> _xrayTypeMeta(String key) {
    return _xrayTypes.firstWhere(
      (t) => t['key'] == key,
      orElse: () => _xrayTypes.first,
    );
  }

  Uint8List? _decodeDataUrlBytes(String raw) {
    try {
      final idx = raw.indexOf('base64,');
      final b64 = idx >= 0 ? raw.substring(idx + 7) : raw;
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _pickCompressedImageDataUrl() async {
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
            const maxDim = 1600;
            int w = img.naturalWidth;
            int h = img.naturalHeight;
            if (w <= 0 || h <= 0) {
              if (!completer.isCompleted) completer.complete(rawResult);
              return;
            }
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
            final ctx = canvas.context2D;
            ctx.drawImageScaled(img, 0, 0, w, h);
            final compressed = canvas.toDataUrl('image/jpeg', 0.85);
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

  Future<void> _uploadXrayForType(String typeKey) async {
    final phone = _normalizePhone(_phoneCtrl.text);
    if (phone.isEmpty) {
      _snack(
        _tr('سەرەتا ژمارە مۆبایلی نەخۆش بنووسە', 'أدخل رقم هاتف المريض أولاً',
            'Enter patient phone first'),
        color: Colors.orange,
      );
      return;
    }
    if (_phoneCtrl.text.trim() != phone) {
      _phoneCtrl.text = phone;
    }

    final dataUrl = await _pickCompressedImageDataUrl();
    if (dataUrl == null || dataUrl.isEmpty || !mounted) return;

    final meta = _xrayTypeMeta(typeKey);
    final noteCtrl = TextEditingController();
    bool saving = false;

    final savedItem = await showDialog<Map<String, dynamic>?>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewBytes = _decodeDataUrlBytes(dataUrl);
          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(meta['icon'] as IconData,
                      color: meta['color'] as Color, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${meta['ku']} (${meta['en']})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15.5,
                              color: _navy),
                        ),
                        Text(
                          '${_nameCtrl.text.trim().isEmpty ? phone : _nameCtrl.text.trim()} • $phone',
                          style: const TextStyle(
                              fontSize: 11.5, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 480,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (previewBytes != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            color: Colors.black,
                            height: 220,
                            width: double.infinity,
                            child: Image.memory(
                              previewBytes,
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noteCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('تێبینی لەسەر عەکسەکە (ئارەزوومەندانە)',
                              'ملاحظات على الأشعة (اختياري)',
                              'X-Ray Notes (Optional)'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: saving
                      ? null
                      : () async {
                          setDialogState(() => saving = true);
                          try {
                            final nowIso =
                                DateTime.now().toUtc().toIso8601String();
                            final patientName = _nameCtrl.text.trim().isEmpty
                                ? phone
                                : _nameCtrl.text.trim();
                            final doctorName = _currentDoctorName.isNotEmpty
                                ? _currentDoctorName
                                : _tr('دکتۆری ددان', 'طبيب أسنان', 'Dentist');
                            final inserted = await Supabase.instance.client
                                .from('renma_dental_xrays')
                                .insert({
                                  'doctor_id': widget.doctorId,
                                  'doctor_name': doctorName,
                                  'patient_phone': phone,
                                  'patient_name': patientName,
                                  'xray_type': typeKey,
                                  'image_data': dataUrl,
                                  'notes': noteCtrl.text.trim(),
                                  'created_at': nowIso,
                                })
                                .select()
                                .maybeSingle();
                            if (dialogCtx.mounted) {
                              Navigator.pop(
                                dialogCtx,
                                inserted != null
                                    ? Map<String, dynamic>.from(inserted)
                                    : null,
                              );
                            }
                          } catch (e) {
                            setDialogState(() => saving = false);
                            _snack('$e', color: Colors.redAccent);
                          }
                        },
                  icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                  label: Text(
                      saving ? '...' : _tr('خەزنکردنی عەکس', 'حفظ الأشعة', 'Save X-Ray')),
                ),
              ],
            ),
          );
        },
      ),
    );
    noteCtrl.dispose();

    if (savedItem != null && mounted) {
      await _loadChart(silent: true);
      _snack(
        _tr('عەکسەکە بە سەرکەوتوویی خەزن کرا ✓', 'تم حفظ الأشعة بنجاح ✓',
            'X-Ray saved ✓'),
        color: _navy,
      );
      final updatedList =
          _xrays.where((x) => (x['xray_type'] ?? '') == typeKey).toList();
      if (updatedList.isNotEmpty && mounted) {
        _openXrayFullScreenViewer(typeKey, updatedList);
      }
    }
  }

  Future<void> _openXrayFullScreenViewer(
    String typeKey,
    List<Map<String, dynamic>> items,
  ) async {
    final meta = _xrayTypeMeta(typeKey);
    final transformCtrl = TransformationController();
    int activeIndex = 0;
    double currentScale = 1.0;

    void setZoom(double scale) {
      currentScale = scale.clamp(0.5, 6.0);
      transformCtrl.value = Matrix4.identity()..scale(currentScale);
    }

    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'XRayViewer',
      barrierColor: Colors.black.withValues(alpha: 0.94),
      pageBuilder: (dialogCtx, _, __) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final current = items[activeIndex.clamp(0, items.length - 1)];
          final bytes =
              _decodeDataUrlBytes((current['image_data'] ?? '').toString());
          final docName = _displayDoctorLabel(current);
          final note = (current['notes'] ?? '').toString().trim();
          final dateStr = _formatDateTime(current['created_at']);

          return Material(
            color: Colors.black,
            child: SafeArea(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Column(
                  children: [
                    // Top Full-Screen Toolbar
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      color: const Color(0xFF0F172A),
                      child: Row(
                        children: [
                          Icon(meta['icon'] as IconData,
                              color: Colors.white, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${meta['ku']}  •  ${meta['en']}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${docName.isEmpty ? '' : '$docName  •  '}$dateStr${note.isNotEmpty ? '  •  $note' : ''}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          // Zoom controls
                          IconButton(
                            tooltip: _tr('گەورەکردن (Zoom In)', 'تكبير', 'Zoom In'),
                            onPressed: () =>
                                setDialogState(() => setZoom(currentScale + 0.5)),
                            icon: const Icon(Icons.zoom_in_rounded,
                                color: Colors.white),
                          ),
                          IconButton(
                            tooltip: _tr('بچووککردنەوە (Zoom Out)', 'تصغير', 'Zoom Out'),
                            onPressed: () =>
                                setDialogState(() => setZoom(currentScale - 0.5)),
                            icon: const Icon(Icons.zoom_out_rounded,
                                color: Colors.white),
                          ),
                          IconButton(
                            tooltip: _tr('قەبارەی ئاسایی', 'إعادة ضبط', 'Reset Zoom'),
                            onPressed: () => setDialogState(() => setZoom(1.0)),
                            icon: const Icon(Icons.fit_screen_rounded,
                                color: Colors.white),
                          ),
                          IconButton(
                            tooltip: _tr('داونلۆدکردنی عەکس', 'تحميل الأشعة', 'Download X-Ray'),
                            onPressed: () {
                              if (!kIsWeb) return;
                              final dataUrl = (current['image_data'] ?? '').toString();
                              if (dataUrl.isEmpty) return;
                              final phone = _loadedPhone.isNotEmpty
                                  ? _loadedPhone
                                  : _normalizePhone(_phoneCtrl.text);
                              final fileName = 'RENMA_${typeKey.toUpperCase()}_${phone}_${activeIndex + 1}.jpg';
                              html.AnchorElement(href: dataUrl)
                                ..setAttribute('download', fileName)
                                ..click();
                              _snack(
                                _tr('عەکسەکە داگیرا ✓', 'تم تحميل الأشعة ✓', 'X-Ray downloaded ✓'),
                                color: _navy,
                              );
                            },
                            icon: const Icon(Icons.download_rounded,
                                color: Color(0xFF34D399)),
                          ),
                          const SizedBox(width: 6),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _navy,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                            onPressed: () {
                              Navigator.pop(dialogCtx);
                              _uploadXrayForType(typeKey);
                            },
                            icon: const Icon(Icons.add_a_photo_rounded, size: 17),
                            label: Text(_tr('+ زیادکردن', '+ إضافة', '+ Add')),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: _tr('سڕینەوەی ئەم عەکسە', 'حذف الأشعة', 'Delete'),
                            onPressed: () async {
                              final id = current['id'];
                              if (id == null) return;
                              try {
                                await Supabase.instance.client
                                    .from('renma_dental_xrays')
                                    .delete()
                                    .eq('id', id);
                                items.removeAt(activeIndex);
                                await _loadChart(silent: true);
                                if (items.isEmpty) {
                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx);
                                  }
                                } else {
                                  setDialogState(() {
                                    activeIndex = activeIndex.clamp(
                                        0, items.length - 1);
                                    setZoom(1.0);
                                  });
                                }
                              } catch (e) {
                                _snack('$e', color: Colors.redAccent);
                              }
                            },
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: Colors.redAccent),
                          ),
                          IconButton(
                            tooltip: _tr('داخستن', 'إغلاق', 'Close'),
                            onPressed: () => Navigator.pop(dialogCtx),
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white, size: 26),
                          ),
                        ],
                      ),
                    ),
                    // Full-screen interactive zoomable image canvas
                    Expanded(
                      child: SizedBox(
                        width: double.infinity,
                        child: bytes == null
                            ? Center(
                                child: Text(
                                  _tr('وێنەکە نەکرایەوە', 'تعذر فتح الصورة',
                                      'Could not load image'),
                                  style: const TextStyle(color: Colors.white70),
                                ),
                              )
                            : InteractiveViewer(
                                transformationController: transformCtrl,
                                minScale: 0.5,
                                maxScale: 6.0,
                                panEnabled: true,
                                scaleEnabled: true,
                                child: Center(
                                  child: Image.memory(
                                    bytes,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                      ),
                    ),
                    // Bottom thumbnail switcher if multiple X-rays exist for this type
                    if (items.length > 1)
                      Container(
                        height: 82,
                        color: const Color(0xFF0F172A),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 8),
                          itemBuilder: (_, idx) {
                            final thumbBytes = _decodeDataUrlBytes(
                                (items[idx]['image_data'] ?? '').toString());
                            final isAct = idx == activeIndex;
                            return GestureDetector(
                              onTap: () => setDialogState(() {
                                activeIndex = idx;
                                setZoom(1.0);
                              }),
                              child: Container(
                                width: 84,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isAct
                                        ? const Color(0xFF10B981)
                                        : Colors.white24,
                                    width: isAct ? 2.5 : 1,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: thumbBytes != null
                                    ? Image.memory(thumbBytes,
                                        fit: BoxFit.cover)
                                    : const Icon(Icons.image_rounded,
                                        color: Colors.white38),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    transformCtrl.dispose();
  }

  Widget _buildXraysHorizontalBar() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F9F7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _navy.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.medical_information_rounded,
                    color: Colors.white, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr('عەکس و تیشکەکانی ددان (کلیک بکە بۆ بینینی فول سکرین و زووم)',
                          'أشعة وصور الأسنان (اضغط للعرض بملء الشاشة والتكبير)',
                          'Dental X-Rays & Imaging (Tap for Full Screen & Zoom)'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: _navy,
                      ),
                    ),
                    Text(
                      _tr('هەر جۆرێک عەکسی تێدابێت یەکسەر دەکرێتەوە، ئەگەر بەتاڵ بێت دەتوانیت عەکس زیاد بکەیت',
                          'اضغط على أي نوع لفتح الأشعة مباشرة أو رفع صورة جديدة',
                          'Opens saved X-ray immediately, or lets you upload a new one'),
                      style: const TextStyle(
                          fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.rtl,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _xrayTypes.map((meta) {
                  final key = meta['key'] as String;
                  final ku = meta['ku'] as String;
                  final en = meta['en'] as String;
                  final icon = meta['icon'] as IconData;
                  final color = meta['color'] as Color;
                  final items = _xrays
                      .where((x) => (x['xray_type'] ?? '') == key)
                      .toList();
                  final hasImages = items.isNotEmpty;

                  return Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: _uploadingXray
                          ? null
                          : () {
                              if (hasImages) {
                                _openXrayFullScreenViewer(key, items);
                              } else {
                                _uploadXrayForType(key);
                              }
                            },
                      child: Container(
                        width: 158,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: hasImages
                              ? color.withValues(alpha: 0.10)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: hasImages ? color : _border,
                            width: hasImages ? 1.8 : 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Icon(icon, color: color, size: 19),
                                ),
                                if (hasImages)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: color,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${items.length}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  )
                                else
                                  Icon(Icons.add_circle_outline_rounded,
                                      size: 18,
                                      color: color.withValues(alpha: 0.65)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ku,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: hasImages ? color : Colors.black87,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              en,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.black54,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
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
        ],
      ),
    );
  }

  Widget _buildAccessCodeBanner() {
    if (!_hasSearched || _loadedPhone.isEmpty) return const SizedBox.shrink();

    if (_hasGlobalAccess && _accessExpiresAt != null) {
      final hh = _accessExpiresAt!.hour.toString().padLeft(2, '0');
      final mm = _accessExpiresAt!.minute.toString().padLeft(2, '0');
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _navy.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            const Icon(Icons.verified_user_rounded, color: _navy, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _tr(
                  'مۆڵەتی ١٢ کاتژمێری چالاکە تا کاتژمێر $hh:$mm • مێژووی پزیشکانی تر بەبێ ناوی پزیشک کراوەتەوە',
                  'صلاحية ١٢ ساعة نشطة حتى الساعة $hh:$mm • تم فتح السجل الكامل بدون أسماء الأطباء',
                  '12-hour access active until $hh:$mm • Full history unlocked (doctor names hidden)',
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
      );
    }

    if (!_hasOtherDoctorsData) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF59E0B), width: 1.4),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.lock_clock_rounded,
              color: Color(0xFFD97706), size: 22),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(
              _tr(
                'ئەم نەخۆشە تۆماری پزیشکانی تری هەیە. بۆ بینینی کار و عەکسەکانی پزیشکانی تر (بەبێ ناوی پزیشک)، کۆدی ١٢ کاتژمێری نەخۆش بنووسە:',
                'لهذا المريض سجلات لدى أطباء آخرين. لعرضها لمدة ١٢ ساعة أدخل رمز المريض:',
                'This patient has records from other doctors. Enter the patient 12-hour code to unlock:',
              ),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFF92400E),
              ),
            ),
          ),
          SizedBox(
            width: 150,
            child: TextField(
              controller: _accessCodeCtrl,
              keyboardType: TextInputType.number,
              onSubmitted: (_) => _verifyAccessCode(),
              decoration: InputDecoration(
                labelText: _tr('کۆدی نەخۆش', 'رمز المريض', 'Patient Code'),
                border: const OutlineInputBorder(),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
              ),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD97706)),
            onPressed: _verifyingCode ? null : _verifyAccessCode,
            icon: _verifyingCode
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.lock_open_rounded, size: 17),
            label: Text(_tr('کردنەوە (١٢ کاتژمێر)', 'فتح (١٢ ساعة)', 'Unlock 12h')),
          ),
        ],
      ),
    );
  }

  Widget _buildAllDoctorsHistorySection() {
    if (!_hasSearched && _history.isEmpty) return const SizedBox.shrink();

    final teethWithHistory = <int>{};
    for (final h in _history) {
      final t = int.tryParse('${h['tooth_number']}');
      if (t != null) teethWithHistory.add(t);
    }
    final sortedTeeth = teethWithHistory.toList()..sort();

    final visibleHistory = _filterTooth == null
        ? _history
        : _history
            .where((h) => int.tryParse('${h['tooth_number']}') == _filterTooth)
            .toList();

    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _navy.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.history_rounded,
                    color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_tr('مێژووی تەواوی کارەکانی هەموو دکتۆرەکان', 'سجل جميع أعمال الأطباء', 'Complete Treatment History (All Doctors)')} (${_history.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: _navy,
                      ),
                    ),
                    if (_loadedPhone.isNotEmpty)
                      Text(
                        '${_tr('نەخۆش', 'المريض', 'Patient')}: ${_nameCtrl.text.trim().isEmpty ? _loadedPhone : _nameCtrl.text.trim()}  •  $_loadedPhone',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.black54,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (sortedTeeth.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  selected: _filterTooth == null,
                  selectedColor: _navy,
                  label: Text(
                    _tr('هەموو ددانەکان', 'كل الأسنان', 'All teeth'),
                    style: TextStyle(
                      color: _filterTooth == null ? Colors.white : _navy,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  onSelected: (_) => setState(() => _filterTooth = null),
                ),
                ...sortedTeeth.map((t) {
                  final active = _filterTooth == t;
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    selected: active,
                    selectedColor: _navyLight,
                    label: Text(
                      '${_tr('ددان', 'سن', 'Tooth')} $t',
                      style: TextStyle(
                        color: active ? Colors.white : _navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    onSelected: (_) => setState(() => _filterTooth = t),
                  );
                }),
              ],
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          if (visibleHistory.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  _tr(
                    'هیچ کارێکی پێشوو بۆ ئەم ژمارە مۆبایلە تۆمار نەکراوە.',
                    'لا توجد أعمال سابقة مسجلة لهذا الرقم.',
                    'No previous treatments recorded for this phone number.',
                  ),
                  style: const TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ),
            )
          else
            ...visibleHistory.map((item) {
              final toothNum = int.tryParse('${item['tooth_number']}') ?? 0;
              final cond = (item['condition'] ?? 'healthy').toString();
              final badgeColor = _conditionColors[cond] ?? Colors.grey;
              final isWhiteBadge = badgeColor == Colors.white;
              final docName = _displayDoctorLabel(item);
              final note = (item['notes'] ?? '').toString().trim();
              final dateStr =
                  _formatDateTime(item['created_at'] ?? item['updated_at']);

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: _border),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: toothNum > 0 ? () => _editToothDialog(toothNum) : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 52,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: isWhiteBadge
                                ? Colors.grey.shade200
                                : badgeColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                '$toothNum',
                                style: TextStyle(
                                  color: isWhiteBadge
                                      ? Colors.black87
                                      : Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                _tr('ددان', 'سن', 'Tooth'),
                                style: TextStyle(
                                  color: isWhiteBadge
                                      ? Colors.black54
                                      : Colors.white70,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: (isWhiteBadge
                                              ? Colors.grey
                                              : badgeColor)
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      _conditionLabel(cond),
                                      style: TextStyle(
                                        color: isWhiteBadge
                                            ? Colors.black87
                                            : badgeColor,
                                        fontWeight: FontWeight.w900,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.medical_services_rounded,
                                          size: 14, color: _navy),
                                      const SizedBox(width: 4),
                                      Text(
                                        docName.isEmpty
                                            ? _tr('دکتۆری ددان', 'طبيب أسنان',
                                                'Dentist')
                                            : docName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: _navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                              if (note.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Text(
                                  note,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: Colors.black87,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                              if (dateStr.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  '🕒 $dateStr',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Colors.black54,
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
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _navy, width: 1.5),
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
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.grid_view_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tr('نەخشەی ٣٢ ددان (3D)', 'مخطط ٣٢ سناً (3D)',
                          '32-Tooth Dental Chart (3D)'),
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: _navy,
                      ),
                    ),
                    Text(
                      _tr('کلیک لە هەر ددانێک بکە بۆ تۆمارکردنی دۆخ و تێبینی',
                          'اضغط على أي سن لتسجيل الحالة والملاحظات',
                          'Tap any tooth to record condition and notes'),
                      style: const TextStyle(
                          fontSize: 12.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  onSubmitted: (_) => _loadChart(),
                  decoration: InputDecoration(
                    labelText: _tr('مۆبایلی نەخۆش', 'هاتف المريض', 'Phone'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              SizedBox(
                width: 220,
                child: TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('ناوی نەخۆش', 'اسم المريض', 'Name'),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: _loading ? null : () => _loadChart(),
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.search_rounded, size: 18),
                label: Text(_tr('پشکنین', 'بحث', 'Load')),
              ),
            ],
          ),
          _buildAccessCodeBanner(),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: _conditionColors.entries.map((e) {
              final isSelected = _activeCondition == e.key;
              final chipColor =
                  e.value == Colors.white ? _navy : e.value;
              return ChoiceChip(
                selected: isSelected,
                visualDensity: VisualDensity.compact,
                showCheckmark: true,
                checkmarkColor: Colors.white,
                selectedColor: chipColor,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: isSelected ? chipColor : _border,
                  width: isSelected ? 1.8 : 1.1,
                ),
                avatar: CircleAvatar(
                  backgroundColor:
                      e.value == Colors.white ? Colors.grey.shade200 : e.value,
                  radius: 7,
                ),
                label: Text(
                  _conditionLabel(e.key),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: isSelected ? Colors.white : Colors.black87,
                  ),
                ),
                onSelected: (selected) {
                  setState(() {
                    _activeCondition = selected ? e.key : null;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
            decoration: BoxDecoration(
              gradient: const RadialGradient(
                center: Alignment(0, 0),
                radius: 1.15,
                colors: [
                  Color(0xFF4A1826),
                  Color(0xFF7B2B3F),
                  Color(0xFFD68C9E),
                  Color(0xFFF7DDE4),
                ],
                stops: [0.0, 0.32, 0.72, 1.0],
              ),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: const Color(0xFFC97B8E), width: 2.2),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF3E121E).withValues(alpha: 0.28),
                  blurRadius: 24,
                  spreadRadius: 2,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              children: [
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateX(0.10),
                  child: _buildJawArch(
                    isUpper: true,
                    title: _tr('شەویلگەی سەرەوە (3D)', 'الفك العلوي (3D)',
                        'Upper Jaw (3D)'),
                    rightTeeth: _upperRight,
                    leftTeeth: _upperLeft,
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 36),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    gradient: LinearGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.08),
                        Colors.white.withValues(alpha: 0.45),
                        Colors.white.withValues(alpha: 0.08),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0012)
                    ..rotateX(-0.10),
                  child: _buildJawArch(
                    isUpper: false,
                    title: _tr('شەویلگەی خوارەوە (3D)', 'الفك السفلي (3D)',
                        'Lower Jaw (3D)'),
                    rightTeeth: _lowerRight,
                    leftTeeth: _lowerLeft,
                  ),
                ),
              ],
            ),
          ),
          _buildXraysHorizontalBar(),
          _buildAllDoctorsHistorySection(),
        ],
      ),
    );
  }
}


// ============================================================================
// 2. DENTAL TICKETS, 1-15 TREATMENT VISITS & ARCHIVE PANEL (Year -> 12 Months -> Days)
// ============================================================================
class RenmaDentalInstallmentsPanel extends StatefulWidget {
  const RenmaDentalInstallmentsPanel({
    super.key,
    required this.doctorId,
  });

  final String doctorId;

  @override
  State<RenmaDentalInstallmentsPanel> createState() =>
      _RenmaDentalInstallmentsPanelState();
}

class _RenmaDentalInstallmentsPanelState
    extends State<RenmaDentalInstallmentsPanel> {
  static const Color _navy = Color(0xFF079447);
  static const Color _navyLight = Color(0xFF14775C);
  static const Color _green = Color(0xFF079447);
  static const Color _border = Color(0xFFDCE6F3);

  bool _loading = true;
  List<Map<String, dynamic>> _tickets = [];
  Map<String, dynamic> _doctorProfile = {};
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';

  int? _selectedYear;
  int? _selectedMonth;
  int? _selectedDay;

  static const List<int> _allToothNumbers = [
    18, 17, 16, 15, 14, 13, 12, 11,
    21, 22, 23, 24, 25, 26, 27, 28,
    48, 47, 46, 45, 44, 43, 42, 41,
    31, 32, 33, 34, 35, 36, 37, 38,
  ];

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  String _visitLabel(int visitNumber) {
    const ku = [
      'سەردانی یەکەم (١)',
      'سەردانی دووەم (٢)',
      'سەردانی سێیەم (٣)',
      'سەردانی چوارەم (٤)',
      'سەردانی پێنجەم (٥)',
      'سەردانی شەشەم (٦)',
      'سەردانی حەوتەم (٧)',
      'سەردانی هەشتەم (٨)',
      'سەردانی نۆیەم (٩)',
      'سەردانی دەیەم (١٠)',
      'سەردانی یازدەهەم (١١)',
      'سەردانی دوازدەهەم (١٢)',
      'سەردانی سێزدەهەم (١٣)',
      'سەردانی چواردەهەم (١٤)',
      'سەردانی پازدەهەم (١٥)',
    ];
    const ar = [
      'الزيارة الأولى (1)',
      'الزيارة الثانية (2)',
      'الزيارة الثالثة (3)',
      'الزيارة الرابعة (4)',
      'الزيارة الخامسة (5)',
      'الزيارة السادسة (6)',
      'الزيارة السابعة (7)',
      'الزيارة الثامنة (8)',
      'الزيارة التاسعة (9)',
      'الزيارة العاشرة (10)',
      'الزيارة الحادية عشرة (11)',
      'الزيارة الثانية عشرة (12)',
      'الزيارة الثالثة عشرة (13)',
      'الزيارة الرابعة عشرة (14)',
      'الزيارة الخامسة عشرة (15)',
    ];
    final idx = (visitNumber - 1).clamp(0, 14);
    return _tr(ku[idx], ar[idx], 'Visit #$visitNumber');
  }

  List<String> _workTypeOptions() => [
        _tr('پشکنین و ڕاوێژ', 'فحص واستشارة', 'Checkup & Consult'),
        _tr('پڕکردنەوە', 'حشوة', 'Filling'),
        _tr('چارەسەری ڕەگی ددان', 'علاج عصب', 'Root Canal'),
        _tr('کیف کردن (زیرکۆن)', 'تلبيس وتاج', 'Crown / Veneer'),
        _tr('چاندنەوە (ئیمپلانت)', 'زراعة أسنان', 'Dental Implant'),
        _tr('تەل (ڕاستکردنەوە)', 'تقويم أسنان', 'Braces / Ortho'),
        _tr('کێشانی ددان', 'خلع سن', 'Extraction'),
        _tr('پاککردنەوە و سپیکردنەوە', 'تنظيف وتبييض', 'Scaling & Whitening'),
        _tr('تاقم و ددانی دەستکرد', 'طقم أسنان', 'Denture'),
        _tr('نەشتەرگەری پووک', 'جراحة لثة', 'Gum Surgery'),
      ];

  String _monthName(int month) {
    const ku = [
      'مانگی ١ (کانوونی دووەم)',
      'مانگی ٢ (شوبات)',
      'مانگی ٣ (ئازار)',
      'مانگی ٤ (نیسان)',
      'مانگی ٥ (ئایار)',
      'مانگی ٦ (حوزەیران)',
      'مانگی ٧ (تەممووز)',
      'مانگی ٨ (ئاب)',
      'مانگی ٩ (ئەیلوول)',
      'مانگی ١٠ (تشرینی یەکەم)',
      'مانگی ١١ (تشرینی دووەم)',
      'مانگی ١٢ (کانوونی یەکەم)',
    ];
    const ar = [
      'الشهر ١ (يناير)',
      'الشهر ٢ (فبراير)',
      'الشهر ٣ (مارس)',
      'الشهر ٤ (أبريل)',
      'الشهر ٥ (مايو)',
      'الشهر ٦ (يونيو)',
      'الشهر ٧ (يوليو)',
      'الشهر ٨ (أغسطس)',
      'الشهر ٩ (سبتمبر)',
      'الشهر ١٠ (أكتوبر)',
      'الشهر ١١ (نوفمبر)',
      'الشهر ١٢ (ديسمبر)',
    ];
    const en = [
      'Month 1 (Jan)',
      'Month 2 (Feb)',
      'Month 3 (Mar)',
      'Month 4 (Apr)',
      'Month 5 (May)',
      'Month 6 (Jun)',
      'Month 7 (Jul)',
      'Month 8 (Aug)',
      'Month 9 (Sep)',
      'Month 10 (Oct)',
      'Month 11 (Nov)',
      'Month 12 (Dec)',
    ];
    final idx = (month - 1).clamp(0, 11);
    return _tr(ku[idx], ar[idx], en[idx]);
  }

  @override
  void initState() {
    super.initState();
    _loadDoctorProfile();
    _loadTickets();
  }

  Future<void> _loadDoctorProfile() async {
    if (widget.doctorId.isEmpty) return;
    try {
      final row = await Supabase.instance.client
          .from('doctors')
          .select()
          .eq('id', widget.doctorId)
          .maybeSingle();
      if (row != null && mounted) {
        setState(() {
          _doctorProfile = Map<String, dynamic>.from(row);
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg, {Color color = _navy}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  DateTime _ticketDate(Map<String, dynamic> row) {
    final raw = (row['created_at'] ?? '').toString().trim();
    return DateTime.tryParse(raw)?.toLocal() ?? DateTime.now();
  }

  String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d  $hh:$mm';
  }

  String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _generateTicketCode(DateTime dt) {
    final rand = (1000 + math.Random().nextInt(9000)).toString();
    return 'DN-${dt.year}-$rand';
  }

  String _metaStorageKey(String id) => 'renma_dental_ticket_meta_$id';

  Map<String, dynamic> _readLocalMeta(String id) {
    if (!kIsWeb || id.isEmpty) return {};
    try {
      final raw = html.window.localStorage[_metaStorageKey(id)];
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  void _writeLocalMeta(String id, Map<String, dynamic> meta) {
    if (!kIsWeb || id.isEmpty) return;
    try {
      html.window.localStorage[_metaStorageKey(id)] = jsonEncode(meta);
    } catch (_) {}
  }

  String _ticketCodeOf(Map<String, dynamic> row) {
    final dbCode = (row['ticket_code'] ?? '').toString().trim();
    if (dbCode.isNotEmpty) return dbCode;
    final id = (row['id'] ?? '').toString();
    final local = _readLocalMeta(id);
    final localCode = (local['ticket_code'] ?? '').toString().trim();
    if (localCode.isNotEmpty) return localCode;
    final dt = _ticketDate(row);
    final shortId = id.length >= 4
        ? id.substring(id.length - 4).toUpperCase()
        : id.padLeft(4, '0').toUpperCase();
    return 'DN-${dt.year}-$shortId';
  }

  List<Map<String, dynamic>> _visitsOf(Map<String, dynamic> row) {
    final rawDb = row['history_log'];
    if (rawDb is List && rawDb.isNotEmpty) {
      return rawDb
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    final id = (row['id'] ?? '').toString();
    final local = _readLocalMeta(id);
    final rawLocal = local['history_log'];
    if (rawLocal is List && rawLocal.isNotEmpty) {
      return rawLocal
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    final dt = _ticketDate(row);
    final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
    final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
    final remain = (total - paid).clamp(0, double.infinity);
    final curr = (row['currency'] ?? 'IQD').toString();
    return [
      {
        'visit_number': 1,
        'visit_label': _visitLabel(1),
        'date': _formatDateTime(dt),
        'work_type': (row['treatment_title'] ?? '').toString(),
        'teeth': '',
        'procedure': (row['treatment_title'] ?? '').toString(),
        'treatments': '',
        'amount': paid,
        'remaining': remain,
        'currency': curr,
        'next_visit': (row['next_visit_date'] ?? '').toString(),
      },
    ];
  }

  String _teethSummaryOf(Map<String, dynamic> row) {
    final visits = _visitsOf(row);
    final set = <String>{};
    for (final v in visits) {
      final raw = (v['teeth'] ?? '').toString().trim();
      if (raw.isNotEmpty) {
        for (final part in raw.split(',')) {
          final p = part.trim();
          if (p.isNotEmpty) set.add(p);
        }
      }
    }
    return set.join(', ');
  }

  Future<void> _loadTickets() async {
    if (widget.doctorId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('renma_dental_installments')
          .select()
          .eq('doctor_id', widget.doctorId)
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _tickets = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickTeethSelectorDialog({
    required Set<int> selectedTeeth,
    required VoidCallback onUpdated,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Text(
              _tr('هەڵبژاردنی ژمارەی ددانەکان', 'اختيار أرقام الأسنان',
                  'Select Tooth Numbers'),
              style: const TextStyle(fontWeight: FontWeight.w900, color: _navy),
            ),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _allToothNumbers.map((numVal) {
                    final active = selectedTeeth.contains(numVal);
                    return FilterChip(
                      selected: active,
                      selectedColor: _navy,
                      checkmarkColor: Colors.white,
                      label: Text(
                        '$numVal',
                        style: TextStyle(
                          color: active ? Colors.white : _navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onSelected: (v) {
                        setDialogState(() {
                          if (v) {
                            selectedTeeth.add(numVal);
                          } else {
                            selectedTeeth.remove(numVal);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  setDialogState(() => selectedTeeth.clear());
                },
                child: Text(_tr('پاککردنەوە', 'مسح', 'Clear')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: () {
                  onUpdated();
                  Navigator.pop(dialogCtx);
                },
                child: Text(_tr('تەواو', 'تم', 'Done')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLargeFinanceSummaryBox({
    required double total,
    required double previousPaid,
    required double currentPaid,
    required String currency,
    bool showPrevious = false,
  }) {
    final totalPaid = previousPaid + currentPaid;
    final remaining = (total - totalPaid).clamp(0, double.infinity);

    Widget rowItem(String label, String value, Color valueColor,
        {bool isBig = false}) {
      return Container(
        padding: EdgeInsets.symmetric(
            horizontal: 14, vertical: isBig ? 12 : 9),
        decoration: BoxDecoration(
          color: isBig
              ? (remaining > 0
                  ? const Color(0xFFFFF1F2)
                  : const Color(0xFFECFDF5))
              : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isBig
                ? (remaining > 0 ? Colors.redAccent : _green)
                : _border,
            width: isBig ? 1.8 : 1.1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: isBig ? 16 : 14,
                color: isBig
                    ? (remaining > 0 ? Colors.red.shade800 : _green)
                    : _navy,
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: isBig ? 20 : 16,
                color: valueColor,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy.withValues(alpha: 0.35), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          rowItem(
            _tr('پارەی گشتی:', 'المبلغ الكلي:', 'Total Amount:'),
            '${total.toStringAsFixed(0)} $currency',
            _navy,
          ),
          const SizedBox(height: 8),
          if (showPrevious) ...[
            rowItem(
              _tr('پارەی دراوی پێشوو:', 'المدفوع سابقاً:', 'Previously Paid:'),
              '${previousPaid.toStringAsFixed(0)} $currency',
              _navyLight,
            ),
            const SizedBox(height: 8),
          ],
          rowItem(
            _tr('پارەی وەرگیراو لەم قۆناغەدا:', 'المدفوع في هذه المرحلة:',
                'Paid This Stage:'),
            '- ${currentPaid.toStringAsFixed(0)} $currency',
            _green,
          ),
          if (showPrevious) ...[
            const SizedBox(height: 8),
            rowItem(
              _tr('کۆی پارەی دراو:', 'مجموع المدفوع:', 'Total Paid:'),
              '${totalPaid.toStringAsFixed(0)} $currency',
              _green,
            ),
          ],
          const SizedBox(height: 10),
          rowItem(
            _tr('پارەی ماوە:', 'المبلغ المتبقي:', 'Remaining Amount:'),
            '${remaining.toStringAsFixed(0)} $currency',
            remaining > 0 ? Colors.red.shade700 : _green,
            isBig: true,
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _paymentsListOf(Map<String, dynamic> row) {
    final id = (row['id'] ?? '').toString();
    final local = _readLocalMeta(id);
    final rawLocal = local['payments_list'];
    if (rawLocal is List && rawLocal.isNotEmpty) {
      return rawLocal
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    final visits = _visitsOf(row);
    final fromVisits = <Map<String, dynamic>>[];
    for (final v in visits) {
      final amt = (v['amount'] as num?)?.toDouble() ??
          double.tryParse((v['amount'] ?? '0').toString()) ??
          0;
      if (amt > 0) {
        final rawDate = (v['date'] ?? '').toString().trim();
        final dateOnly = rawDate.length >= 10
            ? rawDate.substring(0, 10)
            : _formatIsoDate(_ticketDate(row));
        fromVisits.add({
          'amount': amt,
          'date': dateOnly,
        });
      }
    }
    if (fromVisits.isNotEmpty) return fromVisits;
    final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
    return [
      {
        'amount': paid,
        'date': _formatIsoDate(_ticketDate(row)),
      },
    ];
  }

  Future<void> _showEditPaymentsDialog(Map<String, dynamic> row) async {
    final totalInit = (row['total_amount'] as num?)?.toDouble() ?? 0;
    String currency = (row['currency'] ?? 'IQD').toString();
    final totalCtrl = TextEditingController(
      text: totalInit == 0 ? '' : totalInit.toStringAsFixed(0),
    );

    final existingPayments = _paymentsListOf(row);
    final amountCtrls = <TextEditingController>[];
    final dateCtrls = <TextEditingController>[];

    for (final p in existingPayments) {
      final a = (p['amount'] as num?)?.toDouble() ??
          double.tryParse((p['amount'] ?? '0').toString()) ??
          0;
      amountCtrls.add(
        TextEditingController(text: a == 0 ? '' : a.toStringAsFixed(0)),
      );
      dateCtrls.add(
        TextEditingController(
          text: (p['date'] ?? _formatIsoDate(DateTime.now())).toString(),
        ),
      );
    }
    if (amountCtrls.isEmpty) {
      amountCtrls.add(TextEditingController());
      dateCtrls.add(TextEditingController(text: _formatIsoDate(DateTime.now())));
    }

    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final totalVal = double.tryParse(totalCtrl.text.trim()) ?? 0;
          double sumPaid = 0;
          for (final c in amountCtrls) {
            sumPaid += double.tryParse(c.text.trim()) ?? 0;
          }
          Future<void> savePayments({required bool printAfter}) async {
            setDialogState(() => saving = true);
            final now = DateTime.now();
            final id = (row['id'] ?? '').toString();
            final code = _ticketCodeOf(row);

            final newPayments = <Map<String, dynamic>>[];
            double finalSum = 0;
            for (var i = 0; i < amountCtrls.length; i++) {
              final amt = double.tryParse(amountCtrls[i].text.trim()) ?? 0;
              final dtStr = dateCtrls[i].text.trim().isEmpty
                  ? _formatIsoDate(now)
                  : dateCtrls[i].text.trim();
              finalSum += amt;
              newPayments.add({
                'index': i + 1,
                'amount': amt,
                'date': dtStr,
              });
            }

            final existingVisits = _visitsOf(row).where((v) {
              final lbl = (v['visit_label'] ?? '').toString().trim();
              return lbl != 'نوێکردنەوەی پارەدان' &&
                  lbl != 'تحديث الدفعات' &&
                  lbl != 'Payments Updated';
            }).toList();

            final maxLen = math.max(existingVisits.length, newPayments.length);
            final updatedVisits = <Map<String, dynamic>>[];
            double runningPaid = 0;
            for (var i = 0; i < maxLen; i++) {
              final hasVisit = i < existingVisits.length;
              final baseVisit = hasVisit
                  ? Map<String, dynamic>.from(existingVisits[i])
                  : <String, dynamic>{
                      'visit_number': i + 1,
                      'visit_label':
                          i < 15 ? _visitLabel(i + 1) : 'سەردانی (${i + 1})',
                      'date': i < newPayments.length
                          ? (newPayments[i]['date'] ?? _formatIsoDate(now))
                              .toString()
                          : _formatDateTime(now),
                      'work_type': (row['treatment_title'] ?? '').toString(),
                      'teeth': _teethSummaryOf(row),
                      'procedure': '',
                      'treatments': '',
                      'currency': currency,
                      'next_visit': (row['next_visit_date'] ?? '').toString(),
                    };
              final payAmt = i < newPayments.length
                  ? ((newPayments[i]['amount'] as num?)?.toDouble() ?? 0)
                  : 0.0;
              runningPaid += payAmt;
              final remAfter =
                  (totalVal - runningPaid).clamp(0, double.infinity);
              baseVisit['visit_number'] = i + 1;
              baseVisit['visit_label'] =
                  i < 15 ? _visitLabel(i + 1) : 'سەردانی (${i + 1})';
              baseVisit['amount'] = payAmt;
              baseVisit['remaining'] = remAfter;
              baseVisit['currency'] = currency;
              if (i < newPayments.length) {
                final payDate = (newPayments[i]['date'] ?? '').toString().trim();
                if (payDate.isNotEmpty) {
                  baseVisit['date'] = payDate;
                }
              }
              updatedVisits.add(baseVisit);
            }

            try {
              try {
                await Supabase.instance.client
                    .from('renma_dental_installments')
                    .update({
                      'total_amount': totalVal,
                      'paid_amount': finalSum,
                      'currency': currency,
                      'history_log': updatedVisits,
                      'updated_at': now.toUtc().toIso8601String(),
                    })
                    .eq('id', row['id']);
              } catch (_) {
                await Supabase.instance.client
                    .from('renma_dental_installments')
                    .update({
                      'total_amount': totalVal,
                      'paid_amount': finalSum,
                      'currency': currency,
                      'updated_at': now.toUtc().toIso8601String(),
                    })
                    .eq('id', row['id']);
              }

              _writeLocalMeta(id, {
                'ticket_code': code,
                'history_log': updatedVisits,
                'payments_list': newPayments,
              });

              final updatedRow = <String, dynamic>{
                ...row,
                'total_amount': totalVal,
                'paid_amount': finalSum,
                'currency': currency,
                'ticket_code': code,
                'history_log': updatedVisits,
              };

              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              await _loadTickets();
              _snack(
                _tr('پارەدانەکان و پارەی ماوە خەزن کران ✓',
                    'تم حفظ الدفعات والمتبقي ✓', 'Payments & balance saved ✓'),
                color: _green,
              );
              if (printAfter) {
                _printTicket(updatedRow);
              }
            } catch (e) {
              setDialogState(() => saving = false);
              _snack('$e', color: Colors.redAccent);
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _ticketCodeOf(row),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_tr('دەستکاریکردنی پارە و قیستەکان', 'تعديل المبالغ والدفعات', 'Edit Payments')} — ${row['patient_name'] ?? ''}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: _navy,
                          fontSize: 15),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 560,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: totalCtrl,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setDialogState(() {}),
                              style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                  color: _navy),
                              decoration: InputDecoration(
                                labelText: _tr('بڕی پارەی گشتی',
                                    'المبلغ الكلي', 'Total Amount'),
                                prefixIcon: const Icon(
                                    Icons.account_balance_wallet_rounded,
                                    color: _navy),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 1,
                            child: DropdownButtonFormField<String>(
                              initialValue: currency,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'IQD', child: Text('IQD')),
                                DropdownMenuItem(
                                    value: 'USD', child: Text('USD')),
                              ],
                              onChanged: (v) =>
                                  setDialogState(() => currency = v ?? 'IQD'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _tr('خانەکانی پارەی دراو (ئازادانە زیاد بکە):',
                                'خانات المبالغ المدفوعة:',
                                'Payment Rows (Add Freely):'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: _navy,
                                fontSize: 13.5),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _navyLight,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                            ),
                            onPressed: () {
                              setDialogState(() {
                                amountCtrls.add(TextEditingController());
                                dateCtrls.add(TextEditingController(
                                  text: _formatIsoDate(DateTime.now()),
                                ));
                              });
                            },
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(_tr('+ زیادکردنی خانە', '+ إضافة خانة',
                                '+ Add Row')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (var i = 0; i < amountCtrls.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: amountCtrls[i],
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setDialogState(() {}),
                                  style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: _green),
                                  decoration: InputDecoration(
                                    labelText:
                                        '${_tr('بڕی پارەی دراو', 'المبلغ المدفوع', 'Paid Amount')} (${i + 1})',
                                    prefixIcon: const Icon(
                                        Icons.payments_rounded,
                                        color: _green,
                                        size: 20),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: dateCtrls[i],
                                  decoration: InputDecoration(
                                    labelText: _tr('بەرواری پارەدان',
                                        'تاريخ الدفع', 'Date'),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    suffixIcon: IconButton(
                                      icon: const Icon(
                                          Icons.calendar_today_rounded,
                                          size: 16,
                                          color: _navy),
                                      onPressed: () async {
                                        final picked = await showDatePicker(
                                          context: ctx,
                                          initialDate: DateTime.tryParse(
                                                  dateCtrls[i].text.trim()) ??
                                              DateTime.now(),
                                          firstDate: DateTime(2020),
                                          lastDate: DateTime(2035),
                                        );
                                        if (picked != null) {
                                          setDialogState(() {
                                            dateCtrls[i].text =
                                                _formatIsoDate(picked);
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              if (amountCtrls.length > 1)
                                IconButton(
                                  tooltip: _tr('سڕینەوەی خانە', 'حذف الخانة',
                                      'Remove row'),
                                  onPressed: () {
                                    setDialogState(() {
                                      amountCtrls.removeAt(i);
                                      dateCtrls.removeAt(i);
                                    });
                                  },
                                  icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      color: Colors.redAccent),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      _buildLargeFinanceSummaryBox(
                        total: totalVal,
                        previousPaid: 0,
                        currentPaid: sumPaid,
                        currency: currency,
                        showPrevious: false,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                OutlinedButton.icon(
                  onPressed:
                      saving ? null : () => savePayments(printAfter: true),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                      _tr('خەزن و پرینت', 'حفظ وطباعة', 'Save & Print')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed:
                      saving ? null : () => savePayments(printAfter: false),
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(saving ? '...' : _tr('خەزنکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }


  Future<void> _showAddTicketDialog() async {
    final nowInit = DateTime.now();
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController(text: _generateTicketCode(nowInit));
    final phoneCtrl = TextEditingController();
    final workTypeCtrl = TextEditingController();
    final teethCtrl = TextEditingController();
    final procedureCtrl = TextEditingController();
    final treatmentsCtrl = TextEditingController();
    final totalCtrl = TextEditingController();
    final addPayCtrls = <TextEditingController>[TextEditingController()];
    final addDateCtrls = <TextEditingController>[
      TextEditingController(text: _formatIsoDate(nowInit)),
    ];
    final nextDateCtrl = TextEditingController();

    int selectedVisit = 1;
    String currency = 'IQD';
    final selectedTeeth = <int>{};
    bool saving = false;
    final workPresets = _workTypeOptions();

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final totalVal = double.tryParse(totalCtrl.text.trim()) ?? 0;
          double paidVal = 0;
          for (final c in addPayCtrls) {
            paidVal += double.tryParse(c.text.trim()) ?? 0;
          }
          final remainVal = (totalVal - paidVal).clamp(0, double.infinity);

          Future<void> saveTicket({required bool printAfter}) async {
            if (nameCtrl.text.trim().isEmpty || phoneCtrl.text.trim().isEmpty) {
              _snack(
                _tr('تکایە ناوی نەخۆش و ژمارە مۆبایل بنووسە',
                    'يرجى إدخال اسم المريض ورقم الهاتف',
                    'Please enter patient name and phone'),
                color: Colors.orange,
              );
              return;
            }
            setDialogState(() => saving = true);
            final now = DateTime.now();
            final code = codeCtrl.text.trim().isEmpty
                ? _generateTicketCode(now)
                : codeCtrl.text.trim();
            final workTitle = workTypeCtrl.text.trim().isEmpty
                ? (procedureCtrl.text.trim().isEmpty
                    ? _tr('چارەسەری ددان', 'علاج أسنان', 'Dental treatment')
                    : procedureCtrl.text.trim())
                : workTypeCtrl.text.trim();
            final teethStr = teethCtrl.text.trim();
            final nextDateStr = nextDateCtrl.text.trim();

            final firstVisit = {
              'visit_number': selectedVisit,
              'visit_label': _visitLabel(selectedVisit),
              'date': _formatDateTime(now),
              'work_type': workTitle,
              'teeth': teethStr,
              'procedure': procedureCtrl.text.trim(),
              'treatments': treatmentsCtrl.text.trim(),
              'amount': paidVal,
              'remaining': remainVal,
              'currency': currency,
              'next_visit': nextDateStr,
            };
            final historyList = [firstVisit];

            final basePayload = {
              'doctor_id': widget.doctorId,
              'patient_name': nameCtrl.text.trim(),
              'patient_phone': phoneCtrl.text.trim(),
              'treatment_title': workTitle,
              'total_amount': totalVal,
              'paid_amount': paidVal,
              'currency': currency,
              'next_visit_date': nextDateStr,
            };

            try {
              Map<String, dynamic>? inserted;
              try {
                inserted = await Supabase.instance.client
                    .from('renma_dental_installments')
                    .insert({
                      ...basePayload,
                      'ticket_code': code,
                      'history_log': historyList,
                    })
                    .select()
                    .maybeSingle();
              } catch (_) {
                inserted = await Supabase.instance.client
                    .from('renma_dental_installments')
                    .insert(basePayload)
                    .select()
                    .maybeSingle();
              }

              final initialPayments = <Map<String, dynamic>>[];
              for (var i = 0; i < addPayCtrls.length; i++) {
                initialPayments.add({
                  'index': i + 1,
                  'amount': double.tryParse(addPayCtrls[i].text.trim()) ?? 0,
                  'date': addDateCtrls[i].text.trim().isEmpty
                      ? _formatIsoDate(now)
                      : addDateCtrls[i].text.trim(),
                });
              }
              final newId = (inserted?['id'] ?? '').toString();
              if (newId.isNotEmpty) {
                _writeLocalMeta(newId, {
                  'ticket_code': code,
                  'history_log': historyList,
                  'payments_list': initialPayments,
                });
              }

              final printableRow = <String, dynamic>{
                ...?inserted,
                ...basePayload,
                'id': newId,
                'ticket_code': code,
                'history_log': historyList,
                'created_at':
                    (inserted?['created_at'] ?? now.toUtc().toIso8601String()),
              };

              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              await _loadTickets();
              _snack(
                _tr('بلیت بە کۆدی $code خەزن کرا ✓',
                    'تم حفظ التذكرة برمز $code ✓', 'Ticket $code saved ✓'),
                color: _green,
              );
              if (printAfter) {
                _printTicket(printableRow);
              }
            } catch (e) {
              setDialogState(() => saving = false);
              _snack('$e', color: Colors.redAccent);
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(Icons.confirmation_number_rounded,
                      color: _navy, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr('دروستکردنی بلیتی نوێی ددانسازی',
                          'إنشاء تذكرة أسنان جديدة', 'Create Dental Ticket'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, color: _navy),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 540,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        _tr('١. زانیاری نەخۆش و کۆدی بلیت',
                            '١. معلومات المريض ورمز التذكرة',
                            '1. Patient Info & Ticket Code'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: _navy,
                            fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          labelText: _tr('ناوی نەخۆش *', 'اسم المريض *',
                              'Patient Name *'),
                          prefixIcon: const Icon(Icons.person_rounded),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: codeCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('کۆدی بلیت', 'رمز التذكرة',
                                    'Ticket Code'),
                                prefixIcon: const Icon(Icons.qr_code_rounded),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: phoneCtrl,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                labelText: _tr('ژمارە مۆبایل *',
                                    'رقم الهاتف *', 'Phone Number *'),
                                prefixIcon: const Icon(Icons.phone_rounded),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _tr('٢. قۆناغی چارەسەر، جۆری کار و ژمارەی ددان',
                            '٢. مرحلة العلاج ونوع العمل والسن',
                            '2. Visit Stage, Work Type & Tooth'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: _navy,
                            fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<int>(
                        initialValue: selectedVisit,
                        decoration: InputDecoration(
                          labelText: _tr('قۆناغی سەردان (١ تا ١٥)',
                              'مرحلة الزيارة (١ إلى ١٥)',
                              'Visit Stage (1 to 15)'),
                          prefixIcon: const Icon(Icons.event_repeat_rounded),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: List.generate(
                          15,
                          (idx) => DropdownMenuItem<int>(
                            value: idx + 1,
                            child: Text(_visitLabel(idx + 1)),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedVisit = v);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: workPresets.map((w) {
                          final active = workTypeCtrl.text.trim() == w;
                          return ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(w, style: const TextStyle(fontSize: 11.5)),
                            selected: active,
                            onSelected: (_) {
                              setDialogState(() => workTypeCtrl.text = w);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: workTypeCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('جۆری کارەکە', 'نوع العمل',
                                    'Work Type'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: teethCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('کام ددان (نموونە: 16, 21)',
                                    'رقم السن (مثال: 16)', 'Tooth #'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                                suffixIcon: IconButton(
                                  tooltip: _tr('هەڵبژاردنی ددان',
                                      'اختيار الأسنان', 'Pick Teeth'),
                                  icon: const Icon(Icons.grid_view_rounded,
                                      size: 18, color: _navy),
                                  onPressed: () {
                                    _pickTeethSelectorDialog(
                                      selectedTeeth: selectedTeeth,
                                      onUpdated: () {
                                        final sorted = selectedTeeth.toList()
                                          ..sort();
                                        setDialogState(() {
                                          teethCtrl.text = sorted.join(', ');
                                        });
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: procedureCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('لەم سەردانەدا چی بۆ کراوە؟',
                              'ما الذي تم عمله في هذه الزيارة؟',
                              'What was done in this visit?'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: treatmentsCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('چارەسەر و دەرمانە پێدراوەکان',
                              'العلاجات والأدوية المصروفة',
                              'Treatments & Medications'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _tr('٣. پارەدان و ڕۆژی سەردانی داهاتوو',
                            '٣. الدفع وتاريخ الزيارة القادمة',
                            '3. Payment & Next Visit Date'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            color: _navy,
                            fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: totalCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setDialogState(() {}),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w900),
                        decoration: InputDecoration(
                          labelText: _tr('پارەی گشتی', 'المبلغ الكلي',
                              'Total Amount'),
                          prefixIcon: const Icon(Icons.account_balance_wallet_rounded),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _tr('خانەکانی پارەی دراو:', 'خانات المبالغ المدفوعة:',
                                'Payment Rows:'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: _navy,
                                fontSize: 13),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: _navyLight,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                            ),
                            onPressed: () {
                              setDialogState(() {
                                addPayCtrls.add(TextEditingController());
                                addDateCtrls.add(TextEditingController(
                                  text: _formatIsoDate(DateTime.now()),
                                ));
                              });
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: Text(_tr('+ زیادکردنی خانە', '+ إضافة خانة',
                                '+ Add Row')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      for (var i = 0; i < addPayCtrls.length; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: addPayCtrls[i],
                                  keyboardType: TextInputType.number,
                                  onChanged: (_) => setDialogState(() {}),
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w900,
                                      color: _green),
                                  decoration: InputDecoration(
                                    labelText:
                                        '${_tr('بڕی پارەی دراو', 'المبلغ المدفوع', 'Paid Amount')} (${i + 1})',
                                    prefixIcon: const Icon(
                                        Icons.payments_rounded,
                                        color: _green,
                                        size: 19),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: addDateCtrls[i],
                                  decoration: InputDecoration(
                                    labelText: _tr('بەروار', 'التاريخ', 'Date'),
                                    border: const OutlineInputBorder(),
                                    isDense: true,
                                    suffixIcon: IconButton(
                                      icon: const Icon(
                                          Icons.calendar_today_rounded,
                                          size: 15,
                                          color: _navy),
                                      onPressed: () async {
                                        final picked = await showDatePicker(
                                          context: ctx,
                                          initialDate: DateTime.tryParse(
                                                  addDateCtrls[i].text.trim()) ??
                                              DateTime.now(),
                                          firstDate: DateTime(2020),
                                          lastDate: DateTime(2035),
                                        );
                                        if (picked != null) {
                                          setDialogState(() {
                                            addDateCtrls[i].text =
                                                _formatIsoDate(picked);
                                          });
                                        }
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              if (addPayCtrls.length > 1)
                                IconButton(
                                  onPressed: () {
                                    setDialogState(() {
                                      addPayCtrls.removeAt(i);
                                      addDateCtrls.removeAt(i);
                                    });
                                  },
                                  icon: const Icon(
                                      Icons.remove_circle_outline_rounded,
                                      color: Colors.redAccent),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        initialValue: currency,
                        decoration: InputDecoration(
                          labelText: _tr('دراو (جۆری پارە)', 'العملة', 'Currency'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem(value: 'IQD', child: Text('IQD')),
                          DropdownMenuItem(value: 'USD', child: Text('USD')),
                        ],
                        onChanged: (v) =>
                            setDialogState(() => currency = v ?? 'IQD'),
                      ),
                      const SizedBox(height: 12),
                      _buildLargeFinanceSummaryBox(
                        total: totalVal,
                        previousPaid: 0,
                        currentPaid: paidVal,
                        currency: currency,
                        showPrevious: false,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nextDateCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('ڕۆژی سەردانی داهاتوو',
                                    'تاريخ الزيارة القادمة', 'Next Visit Date'),
                                prefixIcon:
                                    const Icon(Icons.calendar_month_rounded),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate:
                                    DateTime.now().add(const Duration(days: 7)),
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now()
                                    .add(const Duration(days: 730)),
                              );
                              if (picked != null) {
                                setDialogState(() {
                                  nextDateCtrl.text = _formatIsoDate(picked);
                                });
                              }
                            },
                            icon: const Icon(Icons.date_range_rounded, size: 18),
                            label: Text(_tr('بەروار', 'تاريخ', 'Date')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                OutlinedButton.icon(
                  onPressed: saving ? null : () => saveTicket(printAfter: true),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                      _tr('خەزن و پرینت', 'حفظ وطباعة', 'Save & Print')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed:
                      saving ? null : () => saveTicket(printAfter: false),
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                      saving ? '...' : _tr('خەزنکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAddVisitToTicketDialog(Map<String, dynamic> row) async {
    final existingVisits = _visitsOf(row);
    int maxVisit = 0;
    for (final v in existingVisits) {
      final n = v['visit_number'];
      if (n is int && n > maxVisit) maxVisit = n;
    }
    int selectedVisit = (maxVisit + 1).clamp(1, 15);

    final totalAmount = (row['total_amount'] as num?)?.toDouble() ?? 0;
    final currentPaid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
    final curr = (row['currency'] ?? 'IQD').toString();

    final workTypeCtrl =
        TextEditingController(text: (row['treatment_title'] ?? '').toString());
    final teethCtrl = TextEditingController(text: _teethSummaryOf(row));
    final procedureCtrl = TextEditingController();
    final treatmentsCtrl = TextEditingController();
    final addPayCtrl = TextEditingController(text: '0');
    final nextDateCtrl =
        TextEditingController(text: (row['next_visit_date'] ?? '').toString());
    final selectedTeeth = <int>{};
    bool saving = false;
    final workPresets = _workTypeOptions();

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final addedPay = double.tryParse(addPayCtrl.text.trim()) ?? 0;
          final newTotalPaid = currentPaid + addedPay;
          final newRemain =
              (totalAmount - newTotalPaid).clamp(0, double.infinity);

          Future<void> saveVisit({required bool printAfter}) async {
            setDialogState(() => saving = true);
            final now = DateTime.now();
            final id = (row['id'] ?? '').toString();
            final code = _ticketCodeOf(row);
            final nextDateStr = nextDateCtrl.text.trim();

            final visitEntry = {
              'visit_number': selectedVisit,
              'visit_label': _visitLabel(selectedVisit),
              'date': _formatDateTime(now),
              'work_type': workTypeCtrl.text.trim(),
              'teeth': teethCtrl.text.trim(),
              'procedure': procedureCtrl.text.trim(),
              'treatments': treatmentsCtrl.text.trim(),
              'amount': addedPay,
              'remaining': newRemain,
              'currency': curr,
              'next_visit': nextDateStr,
            };

            final updatedVisits = [...existingVisits, visitEntry];

            try {
              try {
                await Supabase.instance.client
                    .from('renma_dental_installments')
                    .update({
                      'paid_amount': newTotalPaid,
                      'next_visit_date': nextDateStr,
                      'history_log': updatedVisits,
                      'updated_at': now.toUtc().toIso8601String(),
                    })
                    .eq('id', row['id']);
              } catch (_) {
                await Supabase.instance.client
                    .from('renma_dental_installments')
                    .update({
                      'paid_amount': newTotalPaid,
                      'next_visit_date': nextDateStr,
                      'updated_at': now.toUtc().toIso8601String(),
                    })
                    .eq('id', row['id']);
              }

              _writeLocalMeta(id, {
                'ticket_code': code,
                'history_log': updatedVisits,
              });

              final updatedRow = <String, dynamic>{
                ...row,
                'paid_amount': newTotalPaid,
                'next_visit_date': nextDateStr,
                'ticket_code': code,
                'history_log': updatedVisits,
              };

              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
              await _loadTickets();
              _snack(
                _tr('${_visitLabel(selectedVisit)} لە بلیت $code تۆمار کرا ✓',
                    'تم تسجيل ${_visitLabel(selectedVisit)} في التذكرة $code ✓',
                    '${_visitLabel(selectedVisit)} saved to $code ✓'),
                color: _green,
              );
              if (printAfter) {
                _printTicket(updatedRow);
              }
            } catch (e) {
              setDialogState(() => saving = false);
              _snack('$e', color: Colors.redAccent);
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _ticketCodeOf(row),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w900),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_tr('تۆمارکردنی سەردانی نوێ', 'تسجيل زيارة جديدة', 'Record New Visit')} — ${row['patient_name'] ?? ''}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: _navy,
                          fontSize: 15),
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
                      DropdownButtonFormField<int>(
                        initialValue: selectedVisit,
                        decoration: InputDecoration(
                          labelText: _tr('هەڵبژاردنی سەردان (١ تا ١٥)',
                              'اختر الزيارة (١ إلى ١٥)',
                              'Select Visit (1 to 15)'),
                          prefixIcon: const Icon(Icons.event_repeat_rounded),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: List.generate(
                          15,
                          (idx) => DropdownMenuItem<int>(
                            value: idx + 1,
                            child: Text(_visitLabel(idx + 1)),
                          ),
                        ),
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedVisit = v);
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: workPresets.map((w) {
                          final active = workTypeCtrl.text.trim() == w;
                          return ChoiceChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(w, style: const TextStyle(fontSize: 11.5)),
                            selected: active,
                            onSelected: (_) {
                              setDialogState(() => workTypeCtrl.text = w);
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: workTypeCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('جۆری کارەکە', 'نوع العمل',
                                    'Work Type'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: TextField(
                              controller: teethCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('کام ددان', 'السن', 'Tooth #'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.grid_view_rounded,
                                      size: 18, color: _navy),
                                  onPressed: () {
                                    _pickTeethSelectorDialog(
                                      selectedTeeth: selectedTeeth,
                                      onUpdated: () {
                                        final sorted = selectedTeeth.toList()
                                          ..sort();
                                        setDialogState(() {
                                          teethCtrl.text = sorted.join(', ');
                                        });
                                      },
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: procedureCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('لەم سەردانەدا چی بۆ کراوە؟',
                              'ما الذي تم عمله في هذه الزيارة؟',
                              'What was done in this visit?'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: treatmentsCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('چارەسەر و دەرمانەکان',
                              'العلاجات والأدوية', 'Treatments & Meds'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: addPayCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          labelText:
                              '${_tr('پارەی وەرگیراو لەم سەردانەدا', 'المبلغ المستلم في هذه الزيارة', 'Amount Received')} ($curr)',
                          prefixIcon: const Icon(Icons.payments_rounded),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildLargeFinanceSummaryBox(
                        total: totalAmount,
                        previousPaid: currentPaid,
                        currentPaid: addedPay,
                        currency: curr,
                        showPrevious: true,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: nextDateCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('ڕۆژی سەردانی داهاتوو',
                                    'تاريخ الزيارة القادمة', 'Next Visit Date'),
                                prefixIcon:
                                    const Icon(Icons.calendar_month_rounded),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate:
                                    DateTime.now().add(const Duration(days: 7)),
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now()
                                    .add(const Duration(days: 730)),
                              );
                              if (picked != null) {
                                setDialogState(() {
                                  nextDateCtrl.text = _formatIsoDate(picked);
                                });
                              }
                            },
                            icon: const Icon(Icons.date_range_rounded, size: 18),
                            label: Text(_tr('بەروار', 'تاريخ', 'Date')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                OutlinedButton.icon(
                  onPressed: saving ? null : () => saveVisit(printAfter: true),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                      _tr('خەزن و پرینت', 'حفظ وطباعة', 'Save & Print')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: saving ? null : () => saveVisit(printAfter: false),
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(saving ? '...' : _tr('خەزنکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }


  String _formatMoney(num value) {
    final intVal = value.round();
    final neg = intVal < 0;
    final s = intVal.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromRight = s.length - i;
      if (i > 0 && posFromRight % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return neg ? '-${buf.toString()}' : buf.toString();
  }

  String _kurdishUnder1000(int n) {
    const ones = [
      '',
      'یەک',
      'دوو',
      'سێ',
      'چوار',
      'پێنج',
      'شەش',
      'حەوت',
      'هەشت',
      'نۆ',
    ];
    const teens = [
      'دە',
      'یازدە',
      'دوازدە',
      'سێزدە',
      'چواردە',
      'پازدە',
      'شازدە',
      'حەڤدە',
      'هەژدە',
      'نۆزدە',
    ];
    const tens = [
      '',
      '',
      'بیست',
      'سی',
      'چل',
      'پەنجا',
      'شەست',
      'حەفتا',
      'هەشتا',
      'نەوەد',
    ];
    const hundreds = [
      '',
      'سەد',
      'دووسەد',
      'سێسەد',
      'چوارسەد',
      'پێنجسەد',
      'شەشسەد',
      'حەوتسەد',
      'هەشتسەد',
      'نۆسەد',
    ];

    final parts = <String>[];
    final h = n ~/ 100;
    final rem = n % 100;
    if (h > 0) parts.add(hundreds[h]);
    if (rem >= 10 && rem < 20) {
      parts.add(teens[rem - 10]);
    } else {
      final t = rem ~/ 10;
      final o = rem % 10;
      if (t > 0) parts.add(tens[t]);
      if (o > 0) parts.add(ones[o]);
    }
    return parts.join(' و ');
  }

  String _numberToKurdishWords(num amount, String currency) {
    final n = amount.round();
    final currWord = currency.toUpperCase() == 'USD' ? 'دۆلار' : 'دینار';
    if (n <= 0) return 'سفر $currWord';

    final parts = <String>[];
    final billions = n ~/ 1000000000;
    final millions = (n % 1000000000) ~/ 1000000;
    final thousands = (n % 1000000) ~/ 1000;
    final rest = n % 1000;

    if (billions > 0) {
      parts.add('${_kurdishUnder1000(billions)} ملیار');
    }
    if (millions > 0) {
      parts.add('${_kurdishUnder1000(millions)} ملیۆن');
    }
    if (thousands > 0) {
      if (thousands == 1) {
        parts.add('یەک هەزار');
      } else {
        parts.add('${_kurdishUnder1000(thousands)} هەزار');
      }
    }
    if (rest > 0) {
      parts.add(_kurdishUnder1000(rest));
    }
    return 'تەنها ${parts.join(' و ')} $currWord';
  }

  String _buildPrintableHtml(Map<String, dynamic> row) {
    final code = _ticketCodeOf(row);
    final dt = _ticketDate(row);
    final name = (row['patient_name'] ?? '').toString();
    final phone = (row['patient_phone'] ?? '').toString();
    final treatment = (row['treatment_title'] ?? '').toString();
    final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
    final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
    final remain = (total - paid).clamp(0, double.infinity);
    final curr = (row['currency'] ?? 'IQD').toString();
    final nextVisit = (row['next_visit_date'] ?? '').toString();
    final teethSummary = _teethSummaryOf(row);

    final rawVisits = _visitsOf(row).where((v) {
      final lbl = (v['visit_label'] ?? '').toString().trim();
      return lbl != 'نوێکردنەوەی پارەدان' &&
          lbl != 'تحديث الدفعات' &&
          lbl != 'Payments Updated';
    }).toList();
    final idStr = (row['id'] ?? '').toString();
    final localMeta = _readLocalMeta(idStr);
    final rawLocalPays = localMeta['payments_list'];
    final localPays = rawLocalPays is List
        ? rawLocalPays
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    final mergedVisits = <Map<String, dynamic>>[];
    if (localPays.isNotEmpty) {
      final maxLen = math.max(rawVisits.length, localPays.length);
      for (var i = 0; i < maxLen; i++) {
        final v = i < rawVisits.length
            ? Map<String, dynamic>.from(rawVisits[i])
            : <String, dynamic>{
                'work_type': treatment,
                'teeth': teethSummary,
                'procedure': '',
                'treatments': '',
                'next_visit': nextVisit,
              };
        if (i < localPays.length) {
          v['amount'] = (localPays[i]['amount'] as num?)?.toDouble() ??
              double.tryParse((localPays[i]['amount'] ?? '0').toString()) ??
              0;
          final pDate = (localPays[i]['date'] ?? '').toString().trim();
          if (pDate.isNotEmpty) v['date'] = pDate;
        } else {
          v['amount'] = 0.0;
        }
        mergedVisits.add(v);
      }
    } else {
      mergedVisits.addAll(rawVisits.map((e) => Map<String, dynamic>.from(e)));
    }

    final sortedVisits = [...mergedVisits];
    sortedVisits.sort((a, b) {
      final aAmt = (a['amount'] as num?)?.toDouble() ??
          double.tryParse((a['amount'] ?? '0').toString()) ??
          0;
      final bAmt = (b['amount'] as num?)?.toDouble() ??
          double.tryParse((b['amount'] ?? '0').toString()) ??
          0;
      final cmp = bAmt.compareTo(aAmt);
      if (cmp != 0) return cmp;
      final aDate = (a['date'] ?? '').toString();
      final bDate = (b['date'] ?? '').toString();
      return bDate.compareTo(aDate);
    });

    double runningPaidForPrint = 0;
    for (final v in sortedVisits) {
      final amt = (v['amount'] as num?)?.toDouble() ??
          double.tryParse((v['amount'] ?? '0').toString()) ??
          0;
      runningPaidForPrint += amt;
      v['remaining'] = (total - runningPaidForPrint).clamp(0, double.infinity);
    }

    final docNameRaw =
        (_doctorProfile['name'] ?? _doctorProfile['full_name'] ?? '')
            .toString()
            .trim();
    final docName = docNameRaw.isEmpty
        ? 'پزیشکی ددانساز'
        : (docNameRaw.startsWith('د.') ||
                docNameRaw.startsWith('د ') ||
                docNameRaw.toLowerCase().startsWith('dr'))
            ? docNameRaw
            : 'د. $docNameRaw';
    final docSpecialty = (_doctorProfile['specialty'] ?? '').toString().trim();
    final clinicName = (_doctorProfile['clinic_name'] ?? '').toString().trim();
    final docCity = (_doctorProfile['city'] ?? '').toString().trim();
    final docDistrict = (_doctorProfile['district'] ?? '').toString().trim();
    final docAddress = (_doctorProfile['clinic_address'] ??
            _doctorProfile['location_address'] ??
            '')
        .toString()
        .trim();
    final docPhone = (_doctorProfile['phone'] ?? '').toString().trim();

    final locationParts = <String>[
      if (docCity.isNotEmpty) docCity,
      if (docDistrict.isNotEmpty) docDistrict,
      if (docAddress.isNotEmpty) docAddress,
    ];
    final fullLocation = locationParts.join(' — ');

    final doctorBannerHtml = '''
  <div class="doc-header">
    <div class="doc-title-row">
      <div>
        <div class="doc-name">$docName${docSpecialty.isNotEmpty ? ' <span class="doc-spec">($docSpecialty)</span>' : ''}</div>
        ${clinicName.isNotEmpty ? '<div class="clinic-name">$clinicName</div>' : ''}
      </div>
      <div class="code">$code</div>
    </div>
    <div class="doc-meta">
      ${fullLocation.isNotEmpty ? '<span><strong>شوێن:</strong> $fullLocation</span>' : ''}
      ${docPhone.isNotEmpty ? '<span><strong>تەلەفۆن:</strong> $docPhone</span>' : ''}
      <span><strong>بەرواری دروستکردن:</strong> ${_formatDateTime(dt)}</span>
    </div>
  </div>
''';

    final visitRowsBuffer = StringBuffer();
    for (var i = 0; i < sortedVisits.length; i++) {
      final v = sortedVisits[i];
      final vLabel = i < 15 ? _visitLabel(i + 1) : 'سەردانی (${i + 1})';
      final vDate = (v['date'] ?? '').toString();
      final vWork = (v['work_type'] ?? '').toString();
      final vTeeth = (v['teeth'] ?? '').toString();
      final rawProc = (v['procedure'] ?? v['note'] ?? '').toString().trim();
      final isAutoPayText = rawProc.startsWith('دەستکاری پارەی گشتی') ||
          rawProc.startsWith('تعديل الكلي') ||
          rawProc.startsWith('Updated total');
      final vProc = isAutoPayText ? '' : rawProc;
      final vTreat = (v['treatments'] ?? '').toString().trim();
      final vAmtNum = (v['amount'] as num?)?.toDouble() ??
          double.tryParse((v['amount'] ?? '0').toString()) ??
          0;
      final vRemNum = (v['remaining'] as num?)?.toDouble() ??
          double.tryParse((v['remaining'] ?? '').toString());
      final vRemStr = vRemNum != null ? '${_formatMoney(vRemNum)} $curr' : '-';
      final vNext = (v['next_visit'] ?? '-').toString();
      final workAndTeeth =
          vTeeth.isNotEmpty ? '$vWork (ددان: $vTeeth)' : vWork;
      final procAndTreat = vTreat.isNotEmpty
          ? '${vProc.isNotEmpty ? '$vProc<br>' : ''}<span class="treat-note">چارەسەر: $vTreat</span>'
          : vProc;
      visitRowsBuffer.write(
        '<tr>'
        '<td><strong>$vLabel</strong></td>'
        '<td class="nowrap">$vDate</td>'
        '<td>$workAndTeeth</td>'
        '<td>$procAndTreat</td>'
        '<td class="num-cell"><strong>${_formatMoney(vAmtNum)} $curr</strong></td>'
        '<td class="num-cell">$vRemStr</td>'
        '<td>$vNext</td>'
        '</tr>',
      );
    }
    final visitRows = visitRowsBuffer.toString();

    final totalWords = _numberToKurdishWords(total, curr);
    final paidWords = _numberToKurdishWords(paid, curr);
    final remainWords = _numberToKurdishWords(remain, curr);

    return '''
<!DOCTYPE html>
<html dir="rtl" lang="ku">
<head>
<meta charset="UTF-8">
<title>RENMA Ticket $code</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+Arabic:wght@400;600;700;800;900&display=swap" rel="stylesheet">
<style>
- { box-sizing: border-box; }
  body {
    font-family: 'Noto Sans Arabic', 'Segoe UI', Tahoma, Arial, sans-serif;
    padding: 18px;
    color: #0F172A;
    background: #FFFFFF;
    line-height: 1.55;
  }
  .box {
    max-width: 880px;
    margin: auto;
    border: 1.5px solid #071F73;
    border-radius: 10px;
    padding: 20px 22px;
  }
  .doc-header {
    border: 1px solid #071F73;
    border-radius: 8px;
    padding: 12px 16px;
    margin-bottom: 14px;
    background: #F8FAFF;
  }
  .doc-title-row {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 12px;
    border-bottom: 1px solid #CBD5E1;
    padding-bottom: 8px;
    margin-bottom: 8px;
  }
  .doc-name { font-size: 21px; font-weight: 800; color: #071F73; }
  .doc-spec { font-size: 14px; color: #0E52D9; font-weight: 700; }
  .clinic-name { font-size: 14px; color: #079447; font-weight: 700; margin-top: 2px; }
  .doc-meta { display: flex; flex-wrap: wrap; gap: 18px; font-size: 13px; color: #1E293B; }
  .doc-meta strong { color: #071F73; }
  .code {
    background: #071F73;
    color: #FFFFFF;
    padding: 6px 16px;
    border-radius: 6px;
    font-weight: 800;
    font-size: 15px;
    letter-spacing: 0.4px;
  }
  .info-table {
    width: 100%;
    border-collapse: collapse;
    margin-bottom: 16px;
    border: 1px solid #071F73;
  }
  .info-table td {
    border: 1px solid #94A3B8;
    padding: 8px 12px;
    font-size: 13.5px;
    background: #FFFFFF;
    width: 33.33%;
  }
  .info-table strong { color: #071F73; font-weight: 800; }
  .section-title {
    color: #071F73;
    font-size: 15.5px;
    font-weight: 800;
    margin: 0 0 8px 0;
  }
  .visits-table {
    width: 100%;
    border-collapse: collapse;
    border: 1px solid #071F73;
  }
  .visits-table th, .visits-table td {
    border: 1px solid #94A3B8;
    padding: 8px 9px;
    text-align: right;
    font-size: 13px;
    vertical-align: top;
  }
  .visits-table th {
    background: #071F73;
    color: #FFFFFF;
    font-weight: 700;
    border-color: #071F73;
  }
  .visits-table tbody tr:nth-child(even) { background: #F8FAFC; }
  .num-cell { white-space: nowrap; direction: ltr; text-align: center !important; }
  .nowrap { white-space: nowrap; }
  .treat-note { color: #075E54; font-size: 12px; font-weight: 600; }
  .summary-table {
    width: 100%;
    border-collapse: collapse;
    margin-top: 16px;
    border: 1.2px solid #071F73;
  }
  .summary-table td {
    border: 1px solid #94A3B8;
    padding: 9px 12px;
    font-size: 14px;
  }
  .summary-label {
    font-weight: 800;
    color: #071F73;
    background: #F1F5FB;
    width: 22%;
  }
  .summary-num {
    font-weight: 900;
    font-size: 15px;
    width: 24%;
    direction: ltr;
    text-align: center;
  }
  .summary-words {
    font-weight: 700;
    color: #1E293B;
    width: 54%;
  }
  .paid-text { color: #079447; }
  .remain-text { color: #DC2626; }
  .signatures {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 24px;
    margin-top: 28px;
    padding-top: 16px;
    border-top: 1px solid #CBD5E1;
  }
  .sig-box {
    width: 44%;
    font-size: 13.5px;
  }
  .sig-box.left { text-align: left; }
  .sig-name { font-weight: 800; color: #071F73; margin-bottom: 18px; }
  .sig-line {
    border-bottom: 1px solid #475569;
    height: 24px;
    margin-top: 4px;
  }
  @media print {
    body { padding: 0; }
    .no-print { display: none; }
  }
</style>
</head>
<body>
<div class="box">
$doctorBannerHtml
  <table class="info-table">
    <tr>
      <td><strong>ناوی نەخۆش:</strong> $name</td>
      <td><strong>مۆبایل:</strong> $phone</td>
      <td><strong>جۆری کاری سەرەکی:</strong> $treatment</td>
    </tr>
    <tr>
      <td><strong>ددانە کارپێکراوەکان:</strong> ${teethSummary.isEmpty ? '-' : teethSummary}</td>
      <td><strong>کۆی گشتی:</strong> ${_formatMoney(total)} $curr</td>
      <td><strong>ڕۆژی سەردانی داهاتوو:</strong> ${nextVisit.isEmpty ? '-' : nextVisit}</td>
    </tr>
  </table>

  <div class="section-title">قۆناغەکانی سەردان و مێژووی پارەدان</div>
  <table class="visits-table">
    <thead>
      <tr>
        <th>سەردان</th>
        <th>بەروار و کات</th>
        <th>جۆری کار و ددان</th>
        <th>چی بۆ کراوە و چارەسەرەکان</th>
        <th>پارەی وەرگیراو</th>
        <th>پارەی ماوە</th>
        <th>سەردانی داهاتوو</th>
      </tr>
    </thead>
    <tbody>$visitRows</tbody>
  </table>

  <table class="summary-table">
    <tr>
      <td class="summary-label">کۆی گشتی پارە</td>
      <td class="summary-num">${_formatMoney(total)} $curr</td>
      <td class="summary-words">$totalWords</td>
    </tr>
    <tr>
      <td class="summary-label">کۆی گشتی پارەی دراو</td>
      <td class="summary-num paid-text">${_formatMoney(paid)} $curr</td>
      <td class="summary-words paid-text">$paidWords</td>
    </tr>
    <tr>
      <td class="summary-label">پارەی ماوە</td>
      <td class="summary-num ${remain > 0 ? 'remain-text' : 'paid-text'}">${_formatMoney(remain)} $curr</td>
      <td class="summary-words ${remain > 0 ? 'remain-text' : 'paid-text'}">$remainWords</td>
    </tr>
  </table>

  <div class="signatures">
    <div class="sig-box">
      <div class="sig-name">ناوی دکتۆر: $docName</div>
      <div><strong>واژووی دکتۆر:</strong></div>
      <div class="sig-line"></div>
    </div>
    <div class="sig-box left">
      <div class="sig-name">ناوی نەخۆش: $name</div>
      <div><strong>واژووی نەخۆش:</strong></div>
      <div class="sig-line"></div>
    </div>
  </div>

  <div class="no-print" style="margin-top:18px;text-align:center;">
    <button onclick="window.print()" style="background:#071F73;color:#fff;border:none;padding:10px 28px;border-radius:8px;cursor:pointer;font-size:14px;font-family:inherit;font-weight:700;">پرینتکردن</button>
  </div>
</div>
</body>
</html>
''';
  }

  void _printTicket(Map<String, dynamic> row) {
    if (!kIsWeb) return;
    final htmlDoc = _buildPrintableHtml(row);
    final blob = html.Blob([htmlDoc], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  void _downloadTicket(Map<String, dynamic> row) {
    if (!kIsWeb) return;
    final code = _ticketCodeOf(row);
    final htmlDoc = _buildPrintableHtml(row);
    final blob = html.Blob([htmlDoc], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', 'RENMA_Ticket_$code.html')
      ..click();
    html.Url.revokeObjectUrl(url);
    _snack(
      _tr('بلیت $code داگیرا ✓', 'تم حفظ التذكرة $code ✓',
          'Ticket $code downloaded ✓'),
      color: _green,
    );
  }

  Future<void> _deleteTicket(Map<String, dynamic> row) async {
    final code = _ticketCodeOf(row);
    final name = (row['patient_name'] ?? '').toString();
    final id = (row['id'] ?? '').toString();
    if (id.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Row(
            children: [
              const Icon(Icons.delete_forever_rounded,
                  color: Colors.redAccent, size: 26),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('سڕینەوەی بلیت', 'حذف التذكرة', 'Delete Ticket'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, color: Colors.redAccent),
                ),
              ),
            ],
          ),
          content: Text(
            _tr(
              'دڵنیایت دەتەوێت بلیتی ($code) هی نەخۆش ($name) بە یەکجاری بسڕیتەوە؟',
              'هل أنت متأكد من حذف التذكرة ($code) للمريض ($name) نهائياً؟',
              'Are you sure you want to permanently delete ticket ($code) for ($name)?',
            ),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx, false),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () => Navigator.pop(dialogCtx, true),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(_tr('بەڵێ، بیسڕەوە', 'نعم، احذف', 'Yes, Delete')),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await Supabase.instance.client
          .from('renma_dental_installments')
          .delete()
          .eq('id', row['id']);

      if (kIsWeb) {
        try {
          html.window.localStorage.remove(_metaStorageKey(id));
        } catch (_) {}
      }

      await _loadTickets();
      _snack(
        _tr('بلیت $code بە سەرکەوتوویی سڕایەوە ✓',
            'تم حذف التذكرة $code بنجاح ✓', 'Ticket $code deleted ✓'),
        color: Colors.redAccent,
      );
    } catch (e) {
      _snack(
        '${_tr('کێشە لە سڕینەوە', 'خطأ في الحذف', 'Delete failed')}: $e',
        color: Colors.redAccent,
      );
    }
  }

  Future<void> _showTicketDetailsDialog(Map<String, dynamic> row) async {
    final code = _ticketCodeOf(row);
    final dt = _ticketDate(row);
    final total = (row['total_amount'] as num?)?.toDouble() ?? 0;
    final paid = (row['paid_amount'] as num?)?.toDouble() ?? 0;
    final curr = (row['currency'] ?? 'IQD').toString();
    final teethSummary = _teethSummaryOf(row);
    final nextVisit = (row['next_visit_date'] ?? '').toString();
    final visits = _visitsOf(row);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _navy,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  code,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  (row['patient_name'] ?? '').toString(),
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, color: _navy, fontSize: 16),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${_tr('جۆری کار', 'نوع العمل', 'Work')}: ${row['treatment_title'] ?? ''}'
                    '${teethSummary.isNotEmpty ? '  •  ${_tr('ددان', 'الأسنان', 'Teeth')}: $teethSummary' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${_tr('مۆبایل', 'الهاتف', 'Phone')}: ${row['patient_phone'] ?? ''}  •  '
                    '${_tr('بەروار', 'التاريخ', 'Date')}: ${_formatDateTime(dt)}'
                    '${nextVisit.isNotEmpty ? '  •  ${_tr('سەردانی داهاتوو', 'الزيارة القادمة', 'Next')}: $nextVisit' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                  ),
                  const SizedBox(height: 10),
                  _buildLargeFinanceSummaryBox(
                    total: total,
                    previousPaid: 0,
                    currentPaid: paid,
                    currency: curr,
                    showPrevious: false,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    '${_tr('قۆناغەکانی سەردان و چارەسەر', 'مراحل الزيارات والعلاج', 'Treatment Visits History')} (${visits.length}):',
                    style: const TextStyle(
                        fontWeight: FontWeight.w900, color: _navy),
                  ),
                  const SizedBox(height: 8),
                  ...visits.reversed.map((v) {
                    final vLabel = (v['visit_label'] ??
                            (v['visit_number'] != null
                                ? _visitLabel(
                                    (v['visit_number'] as num).toInt())
                                : (v['action'] ?? '')))
                        .toString();
                    final vWork = (v['work_type'] ?? '').toString();
                    final vTeeth = (v['teeth'] ?? '').toString();
                    final rawProc =
                        (v['procedure'] ?? v['note'] ?? '').toString().trim();
                    final isAutoPayText =
                        rawProc.startsWith('دەستکاری پارەی گشتی') ||
                            rawProc.startsWith('تعديل الكلي') ||
                            rawProc.startsWith('Updated total');
                    final vProc = isAutoPayText ? '' : rawProc;
                    final vTreat = (v['treatments'] ?? '').toString();
                    final vAmt = (v['amount'] ?? 0).toString();
                    final vRem = v['remaining']?.toString() ?? '';
                    final vNext = (v['next_visit'] ?? '').toString();

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF1FF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  vLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: _navy,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              Text(
                                (v['date'] ?? '').toString(),
                                style: const TextStyle(
                                    fontSize: 11.5, color: Colors.black54),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (vWork.isNotEmpty || vTeeth.isNotEmpty)
                            Text(
                              '${vWork.isNotEmpty ? '${_tr('کار', 'العمل', 'Work')}: $vWork' : ''}'
                              '${vTeeth.isNotEmpty ? '  •  ${_tr('ددان', 'السن', 'Tooth')}: $vTeeth' : ''}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: _navyLight),
                            ),
                          if (vProc.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '${_tr('ئەنجامدراو', 'الإجراء', 'Procedure')}: $vProc',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          if (vTreat.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                '${_tr('چارەسەر', 'العلاج', 'Treatment')}: $vTreat',
                                style: const TextStyle(
                                    fontSize: 12.5, color: _green),
                              ),
                            ),
                          const SizedBox(height: 5),
                          Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              Text(
                                '${_tr('وەرگیراو', 'المدفوع', 'Paid')}: $vAmt ${v['currency'] ?? curr}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    color: _green),
                              ),
                              if (vRem.isNotEmpty)
                                Text(
                                  '${_tr('پارەی ماوە', 'المبلغ المتبقي', 'Remaining')}: $vRem ${v['currency'] ?? curr}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                      color: Colors.redAccent),
                                ),
                              if (vNext.isNotEmpty)
                                Text(
                                  '📅 ${_tr('سەردانی داهاتوو', 'القادم', 'Next')}: $vNext',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                      color: _navy),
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
          actions: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _navy),
              onPressed: () {
                Navigator.pop(dialogCtx);
                _showEditPaymentsDialog(row);
              },
              icon: const Icon(Icons.edit_rounded, size: 18),
              label: Text(_tr('دەستکاری پارە', 'تعديل الدفع', 'Edit Payments')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _navyLight),
              onPressed: () {
                Navigator.pop(dialogCtx);
                _showAddVisitToTicketDialog(row);
              },
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text(_tr('+ سەردانی نوێ', '+ زيارة جديدة', '+ Add Visit')),
            ),
            OutlinedButton.icon(
              onPressed: () => _printTicket(row),
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(_tr('پرینت', 'طباعة', 'Print')),
            ),
            OutlinedButton.icon(
              onPressed: () => _downloadTicket(row),
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(_tr('خەزنکردن', 'حفظ', 'Save')),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.redAccent,
                side: const BorderSide(color: Colors.redAccent),
              ),
              onPressed: () {
                Navigator.pop(dialogCtx);
                _deleteTicket(row);
              },
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: Text(_tr('سڕینەوە', 'حذف', 'Delete')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text(_tr('داخستن', 'إغلاق', 'Close')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTicketCard(Map<String, dynamic> r) {
    final code = _ticketCodeOf(r);
    final dt = _ticketDate(r);
    final total = (r['total_amount'] as num?)?.toDouble() ?? 0;
    final paid = (r['paid_amount'] as num?)?.toDouble() ?? 0;
    final remain = (total - paid).clamp(0, double.infinity);
    final curr = (r['currency'] ?? 'IQD').toString();
    final visitsCount = _visitsOf(r).length;
    final teethSummary = _teethSummaryOf(r);
    final nextVisit = (r['next_visit_date'] ?? '').toString().trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: _border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showTicketDetailsDialog(r),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Column(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      code,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$visitsCount ${_tr('سەردان', 'زيارة', 'visits')}',
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _navyLight),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${r['patient_name']} — ${r['treatment_title']}'
                      '${teethSummary.isNotEmpty ? ' (ددان: $teethSummary)' : ''}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          color: _navy,
                          fontSize: 14.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_tr('پارەی گشتی', 'المبلغ الكلي', 'Total')}: ${total.toStringAsFixed(0)} $curr  •  '
                      '${_tr('دراو', 'الواصل', 'Paid')}: ${paid.toStringAsFixed(0)} $curr',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${_tr('پارەی ماوە', 'المبلغ المتبقي', 'Remaining')}: ${remain.toStringAsFixed(0)} $curr',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: remain > 0 ? Colors.red.shade700 : _green,
                      ),
                    ),
                    Text(
                      '📅 ${_formatDateTime(dt)}  •  📞 ${r['patient_phone'] ?? ''}'
                      '${nextVisit.isNotEmpty ? '  •  ⏭️ $nextVisit' : ''}',
                      style:
                          const TextStyle(fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    tooltip: _tr('وردەکاری و سەردانەکان', 'التفاصيل والزيارات',
                        'Visits & History'),
                    onPressed: () => _showTicketDetailsDialog(r),
                    icon: const Icon(Icons.history_rounded, color: _navyLight),
                  ),
                  IconButton(
                    tooltip: _tr('پرینت', 'طباعة', 'Print'),
                    onPressed: () => _printTicket(r),
                    icon: const Icon(Icons.print_rounded, color: _navy),
                  ),
                  IconButton(
                    tooltip: _tr('خەزنکردن', 'حفظ', 'Save'),
                    onPressed: () => _downloadTicket(r),
                    icon: const Icon(Icons.download_rounded, color: _green),
                  ),
                  IconButton(
                    tooltip: _tr('سڕینەوەی بلیت', 'حذف التذكرة', 'Delete'),
                    onPressed: () => _deleteTicket(r),
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: Colors.redAccent),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _navy,
                      side: const BorderSide(color: _navy),
                    ),
                    onPressed: () => _showEditPaymentsDialog(r),
                    icon: const Icon(Icons.edit_rounded, size: 16),
                    label: Text(_tr('دەستکاری پارە', 'تعديل الدفع', 'Edit Pay')),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _navy),
                    onPressed: () => _showAddVisitToTicketDialog(r),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(_tr('سەردانی نوێ', 'زيارة جديدة', 'New Visit')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildYearsView() {
    final yearsSet = <int>{DateTime.now().year};
    for (final t in _tickets) {
      yearsSet.add(_ticketDate(t).year);
    }
    final years = yearsSet.toList()..sort((a, b) => b.compareTo(a));

    return Wrap(
      spacing: 14,
      runSpacing: 14,
      children: years.map((y) {
        final count =
            _tickets.where((t) => _ticketDate(t).year == y).length;
        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() {
            _selectedYear = y;
            _selectedMonth = null;
            _selectedDay = null;
          }),
          child: Container(
            width: 190,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_navyLight, _navy],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22071F73),
                  blurRadius: 12,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                const Icon(Icons.calendar_today_rounded,
                    color: Colors.white, size: 30),
                const SizedBox(height: 8),
                Text(
                  '$y',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$count ${_tr('بلیت', 'تذكرة', 'tickets')}',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMonthsView(int year) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 230,
        mainAxisExtent: 100,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: 12,
      itemBuilder: (ctx, i) {
        final month = i + 1;
        final count = _tickets.where((t) {
          final dt = _ticketDate(t);
          return dt.year == year && dt.month == month;
        }).length;
        return InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            _selectedMonth = month;
            _selectedDay = null;
          }),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: count > 0 ? const Color(0xFFEAF1FF) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: count > 0 ? _navyLight : _border,
                width: count > 0 ? 1.6 : 1.2,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _monthName(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _navy,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: count > 0 ? _navy : Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count ${_tr('بلیت', 'تذكرة', 'tickets')}',
                    style: TextStyle(
                      color: count > 0 ? Colors.white : Colors.black54,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDaysAndTicketsView(int year, int month) {
    final monthTickets = _tickets.where((t) {
      final dt = _ticketDate(t);
      return dt.year == year && dt.month == month;
    }).toList();

    final daysSet = <int>{};
    for (final t in monthTickets) {
      daysSet.add(_ticketDate(t).day);
    }
    final days = daysSet.toList()..sort((a, b) => b.compareTo(a));

    final visibleTickets = _selectedDay == null
        ? monthTickets
        : monthTickets
            .where((t) => _ticketDate(t).day == _selectedDay)
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: Text(_tr('هەموو ڕۆژەکان (${monthTickets.length})',
                  'كل الأيام (${monthTickets.length})',
                  'All days (${monthTickets.length})')),
              selected: _selectedDay == null,
              onSelected: (_) => setState(() => _selectedDay = null),
            ),
            ...days.map((d) {
              final c = monthTickets
                  .where((t) => _ticketDate(t).day == d)
                  .length;
              return ChoiceChip(
                label: Text('${_tr('ڕۆژی', 'يوم', 'Day')} $d ($c)'),
                selected: _selectedDay == d,
                onSelected: (_) => setState(() => _selectedDay = d),
              );
            }),
          ],
        ),
        const SizedBox(height: 14),
        if (visibleTickets.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(
                _tr('هیچ بلیتێک لەم بەشەدا نییە.',
                    'لا توجد تذاكر في هذا القسم.', 'No tickets in this period.'),
                style: const TextStyle(color: Colors.black54),
              ),
            ),
          )
        else
          ...visibleTickets.map(_buildTicketCard),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.trim().toLowerCase();
    final searchResults = q.isEmpty
        ? const <Map<String, dynamic>>[]
        : _tickets.where((r) {
            final code = _ticketCodeOf(r).toLowerCase();
            final name = (r['patient_name'] ?? '').toString().toLowerCase();
            final phone = (r['patient_phone'] ?? '').toString().toLowerCase();
            final treat = (r['treatment_title'] ?? '').toString().toLowerCase();
            final teeth = _teethSummaryOf(r).toLowerCase();
            return code.contains(q) ||
                name.contains(q) ||
                phone.contains(q) ||
                treat.contains(q) ||
                teeth.contains(q);
          }).toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _navy, width: 1.5),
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
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.confirmation_number_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('بلیت و قۆناغەکانی چارەسەر (١ تا ١٥)',
                            'التذاكر ومراحل العلاج (١ إلى ١٥)',
                            'Dental Tickets & Visits (1–15)'),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: _navy,
                        ),
                      ),
                      Text(
                        _tr('ئەرشیفی ساڵ و مانگ و ڕۆژ • پرینت و خەزنکردن',
                            'أرشيف السنوات والشهور والأيام • طباعة وحفظ',
                            'Year / Month / Day Archive • Print & Save'),
                        style: const TextStyle(
                            fontSize: 12.5, color: Colors.black54),
                      ),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _navy),
                    onPressed: _showAddTicketDialog,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label:
                        Text(_tr('+ بلیتی نوێ', '+ تذكرة جديدة', '+ New Ticket')),
                  ),
                  IconButton(
                    onPressed: _loadTickets,
                    icon: const Icon(Icons.refresh_rounded, color: _navy),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded, color: _navy),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              hintText: _tr(
                'گەڕان بە کۆدی بلیت (DN-2026-...) یان ناوی نەخۆش یان مۆبایل یان ژمارەی ددان...',
                'ابحث برمز التذكرة أو اسم المريض أو الهاتف أو رقم السن...',
                'Search by ticket code, patient name, phone, or tooth #...',
              ),
              filled: true,
              fillColor: const Color(0xFFF5F8FF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (q.isNotEmpty) ...[
            Text(
              '${_tr('ئەنجامی گەڕان', 'نتائج البحث', 'Search results')} (${searchResults.length})',
              style:
                  const TextStyle(fontWeight: FontWeight.w900, color: _navy),
            ),
            const SizedBox(height: 10),
            if (searchResults.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    _tr('هیچ بلیتێک بەم ناو یان کۆدە نەدۆزرایەوە.',
                        'لم يتم العثور على تذكرة مطابقة.',
                        'No matching ticket found.'),
                    style: const TextStyle(color: Colors.black54),
                  ),
                ),
              )
            else
              ...searchResults.map(_buildTicketCard),
          ] else ...[
            if (_selectedYear != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() {
                        _selectedYear = null;
                        _selectedMonth = null;
                        _selectedDay = null;
                      }),
                      icon: const Icon(Icons.folder_rounded, size: 18),
                      label: Text(_tr('ساڵەکان', 'السنوات', 'Years')),
                    ),
                    const Icon(Icons.chevron_left_rounded,
                        size: 18, color: Colors.black45),
                    TextButton(
                      onPressed: () => setState(() {
                        _selectedMonth = null;
                        _selectedDay = null;
                      }),
                      child: Text(
                        '$_selectedYear',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, color: _navy),
                      ),
                    ),
                    if (_selectedMonth != null) ...[
                      const Icon(Icons.chevron_left_rounded,
                          size: 18, color: Colors.black45),
                      Text(
                        _monthName(_selectedMonth!),
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, color: _navyLight),
                      ),
                    ],
                  ],
                ),
              ),
            if (_selectedYear == null)
              _buildYearsView()
            else if (_selectedMonth == null)
              _buildMonthsView(_selectedYear!)
            else
              _buildDaysAndTicketsView(_selectedYear!, _selectedMonth!),
          ],
        ],
      ),
    );
  }
}


// ============================================================================
// 2B. DENTIST FINANCE, MISC EXPENSES & MATERIAL PURCHASE TICKETS PANEL
// ============================================================================
class RenmaDentalFinanceExpensesPanel extends StatefulWidget {
  const RenmaDentalFinanceExpensesPanel({
    super.key,
    required this.doctorId,
  });

  final String doctorId;

  @override
  State<RenmaDentalFinanceExpensesPanel> createState() =>
      _RenmaDentalFinanceExpensesPanelState();
}

class _RenmaDentalFinanceExpensesPanelState
    extends State<RenmaDentalFinanceExpensesPanel> {
  static const Color _navy = Color(0xFF079447);
  static const Color _navyLight = Color(0xFF14775C);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _amber = Color(0xFFD97706);
  static const Color _border = Color(0xFFDCE6F3);

  bool _loading = true;
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _expenses = [];
  Map<String, dynamic> _doctorProfile = {};
  DateTime _selectedDate = DateTime.now();
  bool _showAllDates = false;
  int _activeTab = 0;

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadDoctorProfile();
    _loadAll();
  }

  Future<void> _loadDoctorProfile() async {
    if (widget.doctorId.isEmpty) return;
    try {
      final row = await Supabase.instance.client
          .from('doctors')
          .select()
          .eq('id', widget.doctorId)
          .maybeSingle();
      if (row != null && mounted) {
        setState(() {
          _doctorProfile = Map<String, dynamic>.from(row);
        });
      }
    } catch (_) {}
  }

  String _doctorDisplayName() {
    final raw = (_doctorProfile['name'] ?? _doctorProfile['full_name'] ?? '')
        .toString()
        .trim();
    if (raw.isEmpty) return _tr('دکتۆری ددانساز', 'طبيب الأسنان', 'Dentist');
    if (raw.startsWith('د.') ||
        raw.startsWith('د ') ||
        raw.toLowerCase().startsWith('dr')) {
      return raw;
    }
    return 'د. $raw';
  }

  String _expensesStorageKey() => 'renma_dental_expenses_${widget.doctorId}';

  String _ticketMetaKey(String id) => 'renma_dental_ticket_meta_$id';

  Map<String, dynamic> _readTicketLocalMeta(String id) {
    if (!kIsWeb || id.isEmpty) return {};
    try {
      final raw = html.window.localStorage[_ticketMetaKey(id)];
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return {};
  }

  List<Map<String, dynamic>> _readLocalExpenses() {
    if (!kIsWeb || widget.doctorId.isEmpty) return [];
    try {
      final raw = html.window.localStorage[_expensesStorageKey()];
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  void _writeLocalExpenses(List<Map<String, dynamic>> list) {
    if (!kIsWeb || widget.doctorId.isEmpty) return;
    try {
      html.window.localStorage[_expensesStorageKey()] = jsonEncode(list);
    } catch (_) {}
  }

  Future<void> _loadAll() async {
    if (widget.doctorId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('renma_dental_installments')
          .select()
          .eq('doctor_id', widget.doctorId)
          .order('created_at', ascending: false);
      final localExp = _readLocalExpenses();
      if (!mounted) return;
      setState(() {
        _tickets = List<Map<String, dynamic>>.from(rows);
        _expenses = localExp;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _expenses = _readLocalExpenses();
          _loading = false;
        });
      }
    }
  }

  void _snack(String msg, {Color color = _navy}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  String _formatMoney(num value) {
    final intVal = value.round();
    final neg = intVal < 0;
    final s = intVal.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromRight = s.length - i;
      if (i > 0 && posFromRight % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return neg ? '-${buf.toString()}' : buf.toString();
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$d-$m-${dt.year}';
  }

  String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _dayName(DateTime dt) {
    const ku = [
      'دووشەممە',
      'سێشەممە',
      'چوارشەممە',
      'پێنجشەممە',
      'هەینی',
      'شەممە',
      'یەکشەممە',
    ];
    const ar = [
      'الاثنين',
      'الثلاثاء',
      'الأربعاء',
      'الخميس',
      'الجمعة',
      'السبت',
      'الأحد',
    ];
    const en = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final i = (dt.weekday - 1).clamp(0, 6);
    return _tr(ku[i], ar[i], en[i]);
  }

  DateTime _parseDate(dynamic raw) {
    if (raw == null) return DateTime.now();
    return DateTime.tryParse(raw.toString().trim())?.toLocal() ?? DateTime.now();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isInSameWeek(DateTime dt, DateTime ref) {
    final refDay = DateTime(ref.year, ref.month, ref.day);
    final dtDay = DateTime(dt.year, dt.month, dt.day);
    final diff = refDay.difference(dtDay).inDays;
    return diff >= 0 && diff < 7;
  }

  bool _isSameMonth(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month;

  bool _isSameYear(DateTime a, DateTime b) => a.year == b.year;

  String _generateExpenseCode(String category, DateTime dt) {
    final prefix = category == 'material' ? 'MAT' : 'EXP';
    final rand = (1000 + math.Random().nextInt(9000)).toString();
    return '$prefix-${dt.year}-$rand';
  }

  String _expenseCategoryOf(Map<String, dynamic> e) {
    final cat = (e['category'] ?? 'misc').toString().trim().toLowerCase();
    return cat == 'material' ? 'material' : 'misc';
  }

  String _buildExpenseTicketHtml(Map<String, dynamic> e) {
    final cat = _expenseCategoryOf(e);
    final isMat = cat == 'material';
    final code = (e['ticket_code'] ?? '').toString().trim();
    final doctorName = (e['doctor_name'] ?? _doctorDisplayName()).toString();
    final title = (e['title'] ?? '').toString();
    final reason = (e['reason'] ?? e['note'] ?? '').toString();
    final supplier = (e['supplier'] ?? '').toString();
    final amt = (e['amount'] as num?)?.toDouble() ?? 0;
    final curr = (e['currency'] ?? 'IQD').toString();
    final dtStr = (e['date'] ?? '').toString();
    final dt = _parseDate(dtStr);
    final clinicName = (_doctorProfile['clinic_name'] ?? '').toString().trim();
    final docPhone = (_doctorProfile['phone'] ?? '').toString().trim();
    final accent = isMat ? '#B45309' : '#B91C1C';
    final badgeTitle = isMat
        ? 'پلیتی کڕینی مەوادەکان'
        : 'بلیتی خەرجی هەمەجۆر';

    return '''
<!DOCTYPE html>
<html dir="rtl" lang="ku">
<head>
<meta charset="UTF-8">
<title>$badgeTitle $code</title>
<link href="https://fonts.googleapis.com/css2?family=Noto+Sans+Arabic:wght@400;600;700;800;900&display=swap" rel="stylesheet">
<style>
- { box-sizing: border-box; }
  body { font-family: 'Noto Sans Arabic', Tahoma, Arial, sans-serif; padding: 20px; color: #0F172A; }
  .box { max-width: 720px; margin: auto; border: 1.5px solid $accent; border-radius: 10px; padding: 20px; }
  .head { display: flex; justify-content: space-between; align-items: center; border-bottom: 1.5px solid #CBD5E1; padding-bottom: 10px; margin-bottom: 14px; }
  .title { font-size: 20px; font-weight: 900; color: $accent; }
  .code { background: $accent; color: #fff; padding: 6px 14px; border-radius: 6px; font-weight: 800; font-size: 14px; }
  table { width: 100%; border-collapse: collapse; border: 1px solid $accent; }
  th, td { border: 1px solid #94A3B8; padding: 10px 12px; text-align: right; font-size: 14px; }
  th { background: #F8FAFC; color: #071F73; width: 32%; font-weight: 800; }
  .amt { font-size: 18px; font-weight: 900; color: $accent; direction: ltr; text-align: right; }
  .sig { display: flex; justify-content: space-between; margin-top: 28px; padding-top: 14px; border-top: 1px solid #CBD5E1; font-size: 13.5px; }
  @media print { .no-print { display: none; } }
</style>
</head>
<body>
<div class="box">
  <div class="head">
    <div>
      <div class="title">$badgeTitle</div>
      <div style="font-size:13px;color:#475569;">$doctorName${clinicName.isNotEmpty ? ' • $clinicName' : ''}${docPhone.isNotEmpty ? ' • $docPhone' : ''}</div>
    </div>
    <div class="code">${code.isEmpty ? _formatIsoDate(dt) : code}</div>
  </div>
  <table>
    <tr><th>بەرواری پلیت</th><td>${_formatIsoDate(dt)} (${_dayName(dt)})</td></tr>
    <tr><th>ناوی دکتۆر</th><td>$doctorName</td></tr>
    <tr><th>جۆری خەرجی</th><td>$badgeTitle</td></tr>
    <tr><th>بابەت / ناونیشان</th><td>$title</td></tr>
    ${supplier.isNotEmpty ? '<tr><th>فرۆشیار / کۆمپانیا</th><td>$supplier</td></tr>' : ''}
    <tr><th>بۆچی خەرج کراوە؟</th><td>${reason.isEmpty ? '-' : reason}</td></tr>
    <tr><th>بڕی پارەی خەرجکراو</th><td class="amt">${_formatMoney(amt)} $curr</td></tr>
  </table>
  <div class="sig">
    <div><strong>واژووی دکتۆر:</strong> ____________________</div>
    <div><strong>واژووی وەرگر / ژمێریار:</strong> ____________________</div>
  </div>
  <div class="no-print" style="margin-top:16px;text-align:center;">
    <button onclick="window.print()" style="background:$accent;color:#fff;border:none;padding:10px 24px;border-radius:8px;cursor:pointer;font-family:inherit;font-weight:700;">پرینتکردن</button>
  </div>
</div>
</body>
</html>
''';
  }

  void _printExpenseTicket(Map<String, dynamic> e) {
    if (!kIsWeb) return;
    final htmlDoc = _buildExpenseTicketHtml(e);
    final blob = html.Blob([htmlDoc], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  void _downloadExpenseTicket(Map<String, dynamic> e) {
    if (!kIsWeb) return;
    final code = (e['ticket_code'] ?? e['id'] ?? 'ticket').toString();
    final htmlDoc = _buildExpenseTicketHtml(e);
    final blob = html.Blob([htmlDoc], 'text/html;charset=utf-8');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.AnchorElement(href: url)
      ..setAttribute('download', 'RENMA_Expense_$code.html')
      ..click();
    html.Url.revokeObjectUrl(url);
    _snack(
      _tr('پلیتی خەرجی $code داگیرا ✓', 'تم حفظ تذكرة المصروف $code ✓',
          'Expense ticket $code saved ✓'),
      color: _green,
    );
  }

  Future<void> _showAddExpenseTicketDialog({required String initialCategory}) async {
    String category = initialCategory;
    DateTime ticketDate = _selectedDate;
    final codeCtrl =
        TextEditingController(text: _generateExpenseCode(category, ticketDate));
    final doctorCtrl = TextEditingController(text: _doctorDisplayName());
    final titleCtrl = TextEditingController();
    final supplierCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: _formatIsoDate(ticketDate));
    String currency = 'IQD';

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isMat = category == 'material';
          final accent = isMat ? _amber : _red;

          void saveTicket({required bool printAfter}) {
            final title = titleCtrl.text.trim();
            final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
            if (title.isEmpty || amt <= 0) {
              _snack(
                _tr('تکایە ناونیشان و بڕی پارە بنووسە',
                    'يرجى إدخال العنوان والمبلغ',
                    'Please enter title and amount'),
                color: Colors.orange,
              );
              return;
            }
            final parsedDt =
                DateTime.tryParse(dateCtrl.text.trim()) ?? ticketDate;
            final code = codeCtrl.text.trim().isEmpty
                ? _generateExpenseCode(category, parsedDt)
                : codeCtrl.text.trim();
            final newItem = <String, dynamic>{
              'id': DateTime.now().millisecondsSinceEpoch.toString(),
              'ticket_code': code,
              'category': category,
              'doctor_name': doctorCtrl.text.trim().isEmpty
                  ? _doctorDisplayName()
                  : doctorCtrl.text.trim(),
              'title': title,
              'supplier': supplierCtrl.text.trim(),
              'reason': reasonCtrl.text.trim(),
              'note': reasonCtrl.text.trim(),
              'amount': amt,
              'currency': currency,
              'date': parsedDt.toIso8601String(),
            };
            final updated = [newItem, ..._expenses];
            _writeLocalExpenses(updated);
            setState(() {
              _expenses = updated;
              _activeTab = isMat ? 2 : 1;
            });
            Navigator.pop(dialogCtx);
            _snack(
              _tr('پلیت ($code) بە سەرکەوتوویی خەزن کرا ✓',
                  'تم حفظ التذكرة ($code) بنجاح ✓', 'Ticket ($code) saved ✓'),
              color: _green,
            );
            if (printAfter) {
              _printExpenseTicket(newItem);
            }
          }

          return Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20)),
              title: Row(
                children: [
                  Icon(
                    isMat
                        ? Icons.inventory_2_rounded
                        : Icons.receipt_long_rounded,
                    color: accent,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isMat
                          ? _tr('تۆمارکردنی پلیتی کڕینی مەوادەکان',
                              'تسجيل وصل شراء المواد',
                              'Record Material Purchase Ticket')
                          : _tr('تۆمارکردنی بلیتی خەرجی هەمەجۆر',
                              'تسجيل تذكرة مصروفات متنوعة',
                              'Record Misc Expense Ticket'),
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: accent,
                          fontSize: 16),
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
                      Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            selected: !isMat,
                            selectedColor: _red,
                            label: Text(
                              _tr('خەرجی هەمەجۆر', 'مصاريف متنوعة',
                                  'Misc Expense'),
                              style: TextStyle(
                                color: !isMat ? Colors.white : _red,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onSelected: (_) {
                              setDialogState(() {
                                category = 'misc';
                                codeCtrl.text =
                                    _generateExpenseCode(category, ticketDate);
                              });
                            },
                          ),
                          ChoiceChip(
                            selected: isMat,
                            selectedColor: _amber,
                            label: Text(
                              _tr('پلیتی کڕینی مەوادەکان', 'وصل شراء المواد',
                                  'Material Purchase'),
                              style: TextStyle(
                                color: isMat ? Colors.white : _amber,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onSelected: (_) {
                              setDialogState(() {
                                category = 'material';
                                codeCtrl.text =
                                    _generateExpenseCode(category, ticketDate);
                              });
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: codeCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('کۆدی پلیت', 'رمز الوصل',
                                    'Ticket Code'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: dateCtrl,
                              decoration: InputDecoration(
                                labelText: _tr('بەرواری خەرجی *',
                                    'تاريخ المصروف *', 'Expense Date *'),
                                border: const OutlineInputBorder(),
                                isDense: true,
                                suffixIcon: IconButton(
                                  icon: const Icon(Icons.calendar_today_rounded,
                                      size: 16, color: _navy),
                                  onPressed: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: ticketDate,
                                      firstDate: DateTime(2020),
                                      lastDate: DateTime(2035),
                                    );
                                    if (picked != null) {
                                      setDialogState(() {
                                        ticketDate = picked;
                                        dateCtrl.text = _formatIsoDate(picked);
                                      });
                                    }
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: doctorCtrl,
                        decoration: InputDecoration(
                          labelText:
                              _tr('ناوی دکتۆر', 'اسم الطبيب', 'Doctor Name'),
                          prefixIcon: const Icon(Icons.person_rounded),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: titleCtrl,
                        decoration: InputDecoration(
                          labelText: isMat
                              ? _tr('ناوی مەوادە کڕدراوەکان *',
                                  'اسم المواد المشتراة *', 'Purchased Materials *')
                              : _tr('بابەتی خەرجی * (نموونە: کارەبا، کرێ، مووچە)',
                                  'عنوان المصروف *', 'Expense Title *'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      if (isMat) ...[
                        const SizedBox(height: 10),
                        TextField(
                          controller: supplierCtrl,
                          decoration: InputDecoration(
                            labelText: _tr('ناوی کۆمپانیا یان فرۆشیاری مەواد',
                                'اسم الشركة أو المورد', 'Supplier / Store'),
                            prefixIcon: const Icon(Icons.store_rounded),
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      TextField(
                        controller: reasonCtrl,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: _tr('بۆچی خەرج کراوە؟ (وردەکاری و تێبینی)',
                              'سبب الصرف والتفاصيل', 'Reason / Details'),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: amountCtrl,
                              keyboardType: TextInputType.number,
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  color: accent),
                              decoration: InputDecoration(
                                labelText: _tr('بڕی پارەی خەرجکراو *',
                                    'المبلغ المصروف *', 'Amount *'),
                                prefixIcon:
                                    Icon(Icons.payments_rounded, color: accent),
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 1,
                            child: DropdownButtonFormField<String>(
                              initialValue: currency,
                              decoration: const InputDecoration(
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'IQD', child: Text('IQD')),
                                DropdownMenuItem(
                                    value: 'USD', child: Text('USD')),
                              ],
                              onChanged: (v) =>
                                  setDialogState(() => currency = v ?? 'IQD'),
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
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                OutlinedButton.icon(
                  onPressed: () => saveTicket(printAfter: true),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                      _tr('خەزن و پرینت', 'حفظ وطباعة', 'Save & Print')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: accent),
                  onPressed: () => saveTicket(printAfter: false),
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(_tr('خەزنکردن', 'حفظ', 'Save')),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _summaryCard({
    required String title,
    required String mainValue,
    required String subText,
    required String badge,
    required IconData icon,
    required List<Color> colors,
    required double width,
  }) {
    return Container(
      width: width,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: colors.last.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: Colors.white, size: 19),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            mainValue,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18.5,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10.8,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseCard(Map<String, dynamic> e) {
    final isMat = _expenseCategoryOf(e) == 'material';
    final accent = isMat ? _amber : _red;
    final amt = (e['amount'] as num?)?.toDouble() ?? 0;
    final curr = (e['currency'] ?? 'IQD').toString();
    final dt = _parseDate(e['date']);
    final code = (e['ticket_code'] ?? '').toString().trim();
    final docName = (e['doctor_name'] ?? _doctorDisplayName()).toString();
    final reason = (e['reason'] ?? e['note'] ?? '').toString().trim();
    final supplier = (e['supplier'] ?? '').toString().trim();

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Icon(
                    isMat
                        ? Icons.inventory_2_rounded
                        : Icons.receipt_long_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  if (code.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      code,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (e['title'] ?? '').toString(),
                    style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        color: _navy,
                        fontSize: 14.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '👨‍⚕️ $docName  •  📅 ${_formatIsoDate(dt)}'
                    '${supplier.isNotEmpty ? '  •  🏪 $supplier' : ''}',
                    style:
                        const TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                  if (reason.isNotEmpty)
                    Text(
                      '${_tr('بۆچی خەرج کراوە', 'السبب', 'Reason')}: $reason',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.black54),
                    ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '- ${_formatMoney(amt)} $curr',
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: accent,
                      fontSize: 15),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: _tr('پرینت', 'طباعة', 'Print'),
                      onPressed: () => _printExpenseTicket(e),
                      icon: const Icon(Icons.print_rounded,
                          color: _navy, size: 20),
                    ),
                    IconButton(
                      tooltip: _tr('خەزنکردن', 'حفظ', 'Save'),
                      onPressed: () => _downloadExpenseTicket(e),
                      icon: const Icon(Icons.download_rounded,
                          color: _green, size: 20),
                    ),
                    IconButton(
                      tooltip: _tr('سڕینەوە', 'حذف', 'Delete'),
                      onPressed: () {
                        final updated = _expenses
                            .where((x) => x['id'] != e['id'])
                            .toList();
                        _writeLocalExpenses(updated);
                        setState(() => _expenses = updated);
                      },
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: Colors.redAccent, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double dailyIncome = 0;
    double weeklyIncome = 0;
    double monthlyIncome = 0;
    double yearlyIncome = 0;
    double grandTotalIncome = 0;
    double totalRemaining = 0;
    int dailyTicketCount = 0;
    int weeklyTicketCount = 0;
    int monthlyTicketCount = 0;
    int yearlyTicketCount = 0;

    for (final t in _tickets) {
      final total = (t['total_amount'] as num?)?.toDouble() ?? 0;
      final paid = (t['paid_amount'] as num?)?.toDouble() ?? 0;
      final rem = (total - paid).clamp(0, double.infinity);
      totalRemaining += rem;
      grandTotalIncome += paid;

      final idStr = (t['id'] ?? '').toString();
      final meta = _readTicketLocalMeta(idStr);
      final rawPays = meta['payments_list'];

      if (rawPays is List && rawPays.isNotEmpty) {
        bool countedDay = false;
        bool countedWeek = false;
        bool countedMonth = false;
        bool countedYear = false;
        for (final p in rawPays.whereType<Map>()) {
          final pAmt = (p['amount'] as num?)?.toDouble() ??
              double.tryParse((p['amount'] ?? '0').toString()) ??
              0;
          final pDt = _parseDate(p['date'] ?? t['created_at']);
          if (_isSameDay(pDt, _selectedDate)) {
            dailyIncome += pAmt;
            countedDay = true;
          }
          if (_isInSameWeek(pDt, _selectedDate)) {
            weeklyIncome += pAmt;
            countedWeek = true;
          }
          if (_isSameMonth(pDt, _selectedDate)) {
            monthlyIncome += pAmt;
            countedMonth = true;
          }
          if (_isSameYear(pDt, _selectedDate)) {
            yearlyIncome += pAmt;
            countedYear = true;
          }
        }
        if (countedDay) dailyTicketCount++;
        if (countedWeek) weeklyTicketCount++;
        if (countedMonth) monthlyTicketCount++;
        if (countedYear) yearlyTicketCount++;
      } else {
        final dt = _parseDate(t['created_at']);
        if (_isSameDay(dt, _selectedDate)) {
          dailyIncome += paid;
          dailyTicketCount++;
        }
        if (_isInSameWeek(dt, _selectedDate)) {
          weeklyIncome += paid;
          weeklyTicketCount++;
        }
        if (_isSameMonth(dt, _selectedDate)) {
          monthlyIncome += paid;
          monthlyTicketCount++;
        }
        if (_isSameYear(dt, _selectedDate)) {
          yearlyIncome += paid;
          yearlyTicketCount++;
        }
      }
    }

    double dailyExp = 0;
    double weeklyExp = 0;
    double monthlyExp = 0;
    double yearlyExp = 0;
    double grandTotalExp = 0;
    double totalMiscExp = 0;
    double totalMaterialExp = 0;

    for (final e in _expenses) {
      final dt = _parseDate(e['date']);
      final amt = (e['amount'] as num?)?.toDouble() ?? 0;
      grandTotalExp += amt;
      if (_expenseCategoryOf(e) == 'material') {
        totalMaterialExp += amt;
      } else {
        totalMiscExp += amt;
      }
      if (_isSameDay(dt, _selectedDate)) dailyExp += amt;
      if (_isInSameWeek(dt, _selectedDate)) weeklyExp += amt;
      if (_isSameMonth(dt, _selectedDate)) monthlyExp += amt;
      if (_isSameYear(dt, _selectedDate)) yearlyExp += amt;
    }

    final visibleTickets = _showAllDates
        ? _tickets
        : _tickets
            .where((t) => _isSameDay(
                _parseDate(t['updated_at'] ?? t['created_at']), _selectedDate))
            .toList();

    final miscExpenses =
        _expenses.where((e) => _expenseCategoryOf(e) == 'misc').toList();
    final materialExpenses =
        _expenses.where((e) => _expenseCategoryOf(e) == 'material').toList();

    final visibleMisc = _showAllDates
        ? miscExpenses
        : miscExpenses
            .where((e) => _isSameDay(_parseDate(e['date']), _selectedDate))
            .toList();

    final visibleMaterials = _showAllDates
        ? materialExpenses
        : materialExpenses
            .where((e) => _isSameDay(_parseDate(e['date']), _selectedDate))
            .toList();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _navy, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _navy,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.account_balance_wallet_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('سەرجەمی گشتی و خەرجی نۆرینگەی ددان',
                            'الإجمالي العام ومصاريف عيادة الأسنان',
                            'Dental Clinic Total Summary & Expenses'),
                        style: const TextStyle(
                          fontSize: 18.5,
                          fontWeight: FontWeight.w900,
                          color: _navy,
                        ),
                      ),
                      Text(
                        _tr('حسابی ڕۆژانە، هەفتانە، مانگانە، ساڵانە و کۆی گشتی بەپێی بەرواری بلیتەکان',
                            'حساب يومي وأسبوعي وشهري وسنوي وإجمالي تلقائي حسب تاريخ التذاكر',
                            'Automatic Daily, Weekly, Monthly, Yearly & Grand Total by Ticket Date'),
                        style: const TextStyle(
                            fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _amber),
                    onPressed: () =>
                        _showAddExpenseTicketDialog(initialCategory: 'material'),
                    icon: const Icon(Icons.inventory_2_rounded, size: 17),
                    label: Text(_tr('+ پلیتی کڕینی مەواد', '+ وصل شراء مواد',
                        '+ Material Ticket')),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _red),
                    onPressed: () =>
                        _showAddExpenseTicketDialog(initialCategory: 'misc'),
                    icon: const Icon(Icons.receipt_long_rounded, size: 17),
                    label: Text(_tr('+ خەرجی هەمەجۆر', '+ مصروف متنوع',
                        '+ Misc Expense')),
                  ),
                  IconButton(
                    onPressed: _loadAll,
                    icon: const Icon(Icons.refresh_rounded, color: _navy),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            LayoutBuilder(
              builder: (ctx, constraints) {
                final maxW = constraints.maxWidth;
                final cols = maxW >= 1050 ? 6 : (maxW >= 680 ? 3 : 2);
                const gap = 10.0;
                final cardW = (maxW - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    _summaryCard(
                      width: cardW,
                      badge: _dayName(_selectedDate),
                      title: _tr('ڕۆژانە ($dailyTicketCount بلیت)',
                          'يومي ($dailyTicketCount)', 'Daily ($dailyTicketCount)'),
                      mainValue: '${_formatMoney(dailyIncome - dailyExp)} د.ع',
                      subText:
                          '${_tr('داهات', 'دخل', 'In')}: ${_formatMoney(dailyIncome)} | ${_tr('خەرجی', 'صرف', 'Out')}: ${_formatMoney(dailyExp)}',
                      icon: Icons.today_rounded,
                      colors: const [_navyLight, _navy],
                    ),
                    _summaryCard(
                      width: cardW,
                      badge: _tr('٧ ڕۆژ', '٧ أيام', '7 Days'),
                      title: _tr('هەفتانە ($weeklyTicketCount بلیت)',
                          'أسبوعي ($weeklyTicketCount)', 'Weekly ($weeklyTicketCount)'),
                      mainValue: '${_formatMoney(weeklyIncome - weeklyExp)} د.ع',
                      subText:
                          '${_tr('داهات', 'دخل', 'In')}: ${_formatMoney(weeklyIncome)} | ${_tr('خەرجی', 'صرف', 'Out')}: ${_formatMoney(weeklyExp)}',
                      icon: Icons.date_range_rounded,
                      colors: const [_navyLight, _navy],
                    ),
                    _summaryCard(
                      width: cardW,
                      badge: '${_selectedDate.month}/${_selectedDate.year}',
                      title: _tr('مانگانە ($monthlyTicketCount بلیت)',
                          'شهري ($monthlyTicketCount)', 'Monthly ($monthlyTicketCount)'),
                      mainValue:
                          '${_formatMoney(monthlyIncome - monthlyExp)} د.ع',
                      subText:
                          '${_tr('داهات', 'دخل', 'In')}: ${_formatMoney(monthlyIncome)} | ${_tr('خەرجی', 'صرف', 'Out')}: ${_formatMoney(monthlyExp)}',
                      icon: Icons.calendar_month_rounded,
                      colors: const [_navyLight, _navy],
                    ),
                    _summaryCard(
                      width: cardW,
                      badge: '${_selectedDate.year}',
                      title: _tr('ساڵانە ($yearlyTicketCount بلیت)',
                          'سنوي ($yearlyTicketCount)', 'Yearly ($yearlyTicketCount)'),
                      mainValue: '${_formatMoney(yearlyIncome - yearlyExp)} د.ع',
                      subText:
                          '${_tr('داهات', 'دخل', 'In')}: ${_formatMoney(yearlyIncome)} | ${_tr('خەرجی', 'صرف', 'Out')}: ${_formatMoney(yearlyExp)}',
                      icon: Icons.calendar_today_rounded,
                      colors: const [Color(0xFF1D4ED8), _navy],
                    ),
                    _summaryCard(
                      width: cardW,
                      badge: _tr('سەرجەم', 'الكل', 'All'),
                      title: _tr('کۆی گشتی (سافی)', 'الإجمالي الصافي',
                          'Grand Total (Net)'),
                      mainValue:
                          '${_formatMoney(grandTotalIncome - grandTotalExp)} د.ع',
                      subText:
                          '${_tr('دراو', 'الواصل', 'Paid')}: ${_formatMoney(grandTotalIncome)} | ${_tr('ماوە', 'متبقي', 'Left')}: ${_formatMoney(totalRemaining)}',
                      icon: Icons.account_balance_rounded,
                      colors: const [Color(0xFF047857), _green],
                    ),
                    _summaryCard(
                      width: cardW,
                      badge: '${_expenses.length} ${_tr('پلیت', 'وصل', 'tkt')}',
                      title: _tr('کۆی گشتی خەرجی', 'إجمالي المصاريف',
                          'Total Expenses'),
                      mainValue: '${_formatMoney(grandTotalExp)} د.ع',
                      subText:
                          '${_tr('هەمەجۆر', 'متنوع', 'Misc')}: ${_formatMoney(totalMiscExp)} | ${_tr('مەواد', 'مواد', 'Mat')}: ${_formatMoney(totalMaterialExp)}',
                      icon: Icons.trending_down_rounded,
                      colors: const [Color(0xFFDC2626), _red],
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      selected: _activeTab == 0,
                      selectedColor: _navy,
                      label: Text(
                        '${_tr('بلیتەکانی ددانساز', 'تذاكر الأسنان', 'Dental Tickets')} (${visibleTickets.length})',
                        style: TextStyle(
                          color: _activeTab == 0 ? Colors.white : _navy,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onSelected: (_) => setState(() => _activeTab = 0),
                    ),
                    ChoiceChip(
                      selected: _activeTab == 1,
                      selectedColor: _red,
                      label: Text(
                        '${_tr('خەرجی هەمەجۆر', 'مصاريف متنوعة', 'Misc Expenses')} (${visibleMisc.length})',
                        style: TextStyle(
                          color: _activeTab == 1 ? Colors.white : _red,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onSelected: (_) => setState(() => _activeTab = 1),
                    ),
                    ChoiceChip(
                      selected: _activeTab == 2,
                      selectedColor: _amber,
                      label: Text(
                        '${_tr('پلیتی کڕینی مەوادەکان', 'وصولات شراء المواد', 'Material Purchases')} (${visibleMaterials.length})',
                        style: TextStyle(
                          color: _activeTab == 2 ? Colors.white : _amber,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onSelected: (_) => setState(() => _activeTab = 2),
                    ),
                    ChoiceChip(
                      selected: _activeTab == 3,
                      selectedColor: _green,
                      label: Text(
                        _tr('سەرجەمی داهات', 'إجمالي الدخل', 'Total Income'),
                        style: TextStyle(
                          color: _activeTab == 3 ? Colors.white : _green,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onSelected: (_) => setState(() => _activeTab = 3),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () => setState(() {
                        _showAllDates = false;
                        _selectedDate =
                            _selectedDate.subtract(const Duration(days: 1));
                      }),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: _selectedDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setState(() {
                            _showAllDates = false;
                            _selectedDate = picked;
                          });
                        }
                      },
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      label: Text(
                        '${_dayName(_selectedDate)} • ${_formatDate(_selectedDate)}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() {
                        _showAllDates = false;
                        _selectedDate =
                            _selectedDate.add(const Duration(days: 1));
                      }),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        _showAllDates = false;
                        _selectedDate = DateTime.now();
                      }),
                      child: Text(_tr('ئەمڕۆ', 'اليوم', 'Today')),
                    ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _showAllDates = !_showAllDates),
                      child: Text(
                        _showAllDates
                            ? _tr('تەنها ئەم ڕۆژە', 'هذا اليوم', 'This day')
                            : _tr('هەموو', 'الكل', 'All'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Builder(
              builder: (_) {
                final Color boxColor = _activeTab == 0
                    ? _navy
                    : (_activeTab == 1
                        ? _red
                        : (_activeTab == 2 ? _amber : _green));
                final String boxTitle = _activeTab == 0
                    ? '${_tr('بلیتەکانی ددانساز', 'تذاكر الأسنان', 'Dental Tickets')} (${visibleTickets.length})'
                    : (_activeTab == 1
                        ? '${_tr('خەرجی هەمەجۆر', 'مصاريف متنوعة', 'Misc Expenses')} (${visibleMisc.length})'
                        : (_activeTab == 2
                            ? '${_tr('پلیتی کڕینی مەوادەکان', 'وصولات شراء المواد', 'Material Purchases')} (${visibleMaterials.length})'
                            : _tr('سەرجەمی داهات', 'إجمالي الدخل',
                                'Total Income')));
                final IconData boxIcon = _activeTab == 0
                    ? Icons.confirmation_number_rounded
                    : (_activeTab == 1
                        ? Icons.receipt_long_rounded
                        : (_activeTab == 2
                            ? Icons.inventory_2_rounded
                            : Icons.account_balance_wallet_rounded));

                Widget incomeRow(String label, String value, Color valColor,
                    {bool highlight = false}) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11),
                    decoration: BoxDecoration(
                      color: highlight
                          ? valColor.withValues(alpha: 0.08)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: highlight
                            ? valColor.withValues(alpha: 0.45)
                            : _border,
                        width: highlight ? 1.5 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: highlight ? 15 : 13.5,
                            color: _navy,
                          ),
                        ),
                        Text(
                          value,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: highlight ? 17 : 15,
                            color: valColor,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: boxColor.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: boxColor, width: 1.6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(boxIcon, color: boxColor, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            boxTitle,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w900,
                              color: boxColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Divider(
                          height: 1, color: boxColor.withValues(alpha: 0.25)),
                      const SizedBox(height: 12),
                      if (_activeTab == 0) ...[
                        if (visibleTickets.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                _tr('هیچ بلیتێکی ددانساز بۆ ئەم بەروارە نییە.',
                                    'لا توجد تذاكر أسنان لهذا التاريخ.',
                                    'No dental tickets for this date.'),
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ),
                          )
                        else
                          ...visibleTickets.map((t) {
                            final total =
                                (t['total_amount'] as num?)?.toDouble() ?? 0;
                            final paid =
                                (t['paid_amount'] as num?)?.toDouble() ?? 0;
                            final rem =
                                (total - paid).clamp(0, double.infinity);
                            final curr = (t['currency'] ?? 'IQD').toString();
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: _border),
                              ),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  backgroundColor: _navy,
                                  child: Icon(Icons.confirmation_number_rounded,
                                      color: Colors.white, size: 18),
                                ),
                                title: Text(
                                  '${t['patient_name'] ?? ''} — ${t['treatment_title'] ?? ''}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: _navy),
                                ),
                                subtitle: Text(
                                  '${_tr('کۆی گشتی', 'الكلي', 'Total')}: ${_formatMoney(total)} $curr  •  '
                                  '${_tr('دراو', 'الواصل', 'Paid')}: ${_formatMoney(paid)} $curr  •  '
                                  '${_tr('ماوە', 'المتبقي', 'Left')}: ${_formatMoney(rem)} $curr',
                                ),
                                trailing: Text(
                                  '${_formatMoney(paid)} $curr',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: _green,
                                      fontSize: 14),
                                ),
                              ),
                            );
                          }),
                      ] else if (_activeTab == 1) ...[
                        if (visibleMisc.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                _tr('هیچ بلیتێکی خەرجی هەمەجۆر بۆ ئەم بەروارە تۆمار نەکراوە.',
                                    'لا توجد مصاريف متنوعة لهذا التاريخ.',
                                    'No misc expense tickets for this date.'),
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ),
                          )
                        else
                          ...visibleMisc.map(_buildExpenseCard),
                      ] else if (_activeTab == 2) ...[
                        if (visibleMaterials.isEmpty)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                _tr('هیچ پلیتێکی کڕینی مەواد بۆ ئەم بەروارە تۆمار نەکراوە.',
                                    'لا توجد وصولات شراء مواد لهذا التاريخ.',
                                    'No material purchase tickets for this date.'),
                                style: const TextStyle(color: Colors.black54),
                              ),
                            ),
                          )
                        else
                          ...visibleMaterials.map(_buildExpenseCard),
                      ] else ...[
                        incomeRow(
                          '${_tr('داهاتی ڕۆژانە', 'الدخل اليومي', 'Daily Income')} (${_dayName(_selectedDate)})',
                          '${_formatMoney(dailyIncome)} د.ع',
                          _navy,
                        ),
                        incomeRow(
                          _tr('داهاتی هەفتانە (٧ ڕۆژ)', 'الدخل الأسبوعي',
                              'Weekly Income (7 Days)'),
                          '${_formatMoney(weeklyIncome)} د.ع',
                          _navy,
                        ),
                        incomeRow(
                          '${_tr('داهاتی مانگانە', 'الدخل الشهري', 'Monthly Income')} (${_selectedDate.month}/${_selectedDate.year})',
                          '${_formatMoney(monthlyIncome)} د.ع',
                          _navy,
                        ),
                        incomeRow(
                          '${_tr('داهاتی ساڵانە', 'الدخل السنوي', 'Yearly Income')} (${_selectedDate.year})',
                          '${_formatMoney(yearlyIncome)} د.ع',
                          _navy,
                        ),
                        incomeRow(
                          _tr('کۆی گشتی داهاتی وەرگیراو',
                              'إجمالي الدخل المستلم', 'Total Received Income'),
                          '${_formatMoney(grandTotalIncome)} د.ع',
                          _green,
                          highlight: true,
                        ),
                        incomeRow(
                          _tr('کۆی پارەی ماوە لەسەر نەخۆشەکان',
                              'إجمالي المتبقي على المرضى',
                              'Total Remaining from Patients'),
                          '${_formatMoney(totalRemaining)} د.ع',
                          _amber,
                        ),
                        incomeRow(
                          _tr('کۆی گشتی خەرجی (هەمەجۆر + مەواد)',
                              'إجمالي المصاريف', 'Total Expenses'),
                          '- ${_formatMoney(grandTotalExp)} د.ع',
                          _red,
                        ),
                        incomeRow(
                          _tr('سافیی داهات (داهات - خەرجی)',
                              'صافي الدخل (الدخل - المصاريف)',
                              'Net Income (Income - Expenses)'),
                          '${_formatMoney(grandTotalIncome - grandTotalExp)} د.ع',
                          _green,
                          highlight: true,
                        ),
                      ],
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

// ============================================================================
// 2C. PATIENT FILE — LINKED DENTAL TICKETS BOX (Auto-fetched by patient_phone)
// ============================================================================
class RenmaPatientDentalTicketsBox extends StatefulWidget {
  const RenmaPatientDentalTicketsBox({
    super.key,
    required this.doctorId,
    required this.patientPhone,
    this.patientName = '',
  });

  final String doctorId;
  final String patientPhone;
  final String patientName;

  @override
  State<RenmaPatientDentalTicketsBox> createState() =>
      _RenmaPatientDentalTicketsBoxState();
}

class _RenmaPatientDentalTicketsBoxState
    extends State<RenmaPatientDentalTicketsBox> {
  static const Color _navy = Color(0xFF079447);
  static const Color _green = Color(0xFF079447);
  static const Color _border = Color(0xFFDCE6F3);

  bool _loading = true;
  List<Map<String, dynamic>> _tickets = [];

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  @override
  void initState() {
    super.initState();
    _loadPatientTickets();
  }

  @override
  void didUpdateWidget(covariant RenmaPatientDentalTicketsBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.patientPhone != widget.patientPhone ||
        oldWidget.doctorId != widget.doctorId) {
      _loadPatientTickets();
    }
  }

  String _normalizePhone(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9+]'), '').trim();

  Future<void> _loadPatientTickets() async {
    final phone = _normalizePhone(widget.patientPhone);
    if (phone.isEmpty || widget.doctorId.isEmpty) {
      if (mounted) {
        setState(() {
          _tickets = [];
          _loading = false;
        });
      }
      return;
    }
    if (mounted) setState(() => _loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('renma_dental_installments')
          .select()
          .eq('doctor_id', widget.doctorId)
          .order('created_at', ascending: false);

      final matched = <Map<String, dynamic>>[];
      for (final raw in rows) {
        final item = Map<String, dynamic>.from(raw);
        final rowPhone = _normalizePhone((item['patient_phone'] ?? '').toString());
        if (rowPhone == phone ||
            (rowPhone.length >= 7 &&
                phone.length >= 7 &&
                (rowPhone.endsWith(phone.substring(phone.length - 7)) ||
                    phone.endsWith(rowPhone.substring(rowPhone.length - 7))))) {
          matched.add(item);
        }
      }
      if (!mounted) return;
      setState(() {
        _tickets = matched;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatMoney(num value) {
    final intVal = value.round();
    final s = intVal.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final posFromRight = s.length - i;
      if (i > 0 && posFromRight % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return intVal < 0 ? '-${buf.toString()}' : buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    double sumTotal = 0;
    double sumPaid = 0;
    for (final t in _tickets) {
      sumTotal += (t['total_amount'] as num?)?.toDouble() ?? 0;
      sumPaid += (t['paid_amount'] as num?)?.toDouble() ?? 0;
    }
    final sumRemain = (sumTotal - sumPaid).clamp(0, double.infinity);

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy.withValues(alpha: 0.4), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.confirmation_number_rounded,
                  color: _navy, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_tr('پلیتەکانی ئەم نەخۆشە', 'تذاكر هذا المريض', 'Patient Dental Tickets')} (${_tickets.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    color: _navy,
                    fontSize: 15,
                  ),
                ),
              ),
              IconButton(
                tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                onPressed: _loadPatientTickets,
                icon: const Icon(Icons.refresh_rounded, color: _navy, size: 19),
              ),
            ],
          ),
          if (_tickets.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              children: [
                Text(
                  '${_tr('کۆی گشتی', 'الكلي', 'Total')}: ${_formatMoney(sumTotal)} IQD',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: _navy, fontSize: 12.5),
                ),
                Text(
                  '${_tr('دراو', 'الواصل', 'Paid')}: ${_formatMoney(sumPaid)} IQD',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: _green, fontSize: 12.5),
                ),
                Text(
                  '${_tr('ماوە', 'المتبقي', 'Remaining')}: ${_formatMoney(sumRemain)} IQD',
                  style: TextStyle(
                      fontWeight: FontWeight.w900,
                      color: sumRemain > 0 ? Colors.red.shade700 : _green,
                      fontSize: 12.5),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          const Divider(height: 1, color: _border),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.2)),
            )
          else if (_tickets.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: Text(
                  _tr('هیچ پلیتێک بۆ ئەم نەخۆشە تۆمار نەکراوە.',
                      'لا توجد تذاكر مسجلة لهذا المريض.',
                      'No dental tickets recorded for this patient.'),
                  style: const TextStyle(color: Colors.black54, fontSize: 12.5),
                ),
              ),
            )
          else
            ..._tickets.map((t) {
              final code = (t['ticket_code'] ?? '').toString().trim();
              final total = (t['total_amount'] as num?)?.toDouble() ?? 0;
              final paid = (t['paid_amount'] as num?)?.toDouble() ?? 0;
              final remain = (total - paid).clamp(0, double.infinity);
              final curr = (t['currency'] ?? 'IQD').toString();
              final rawDate = (t['created_at'] ?? '').toString();
              final dateStr =
                  rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
              final nextVisit = (t['next_visit_date'] ?? '').toString().trim();

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: _border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      if (code.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 5),
                          margin: const EdgeInsets.only(left: 10),
                          decoration: BoxDecoration(
                            color: _navy,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            code,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (t['treatment_title'] ?? '').toString(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: _navy,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_tr('کۆی گشتی', 'الكلي', 'Total')}: ${_formatMoney(total)} $curr  •  '
                              '${_tr('دراو', 'الواصل', 'Paid')}: ${_formatMoney(paid)} $curr  •  '
                              '${_tr('ماوە', 'المتبقي', 'Left')}: ${_formatMoney(remain)} $curr',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '📅 $dateStr${nextVisit.isNotEmpty ? '  •  ⏭️ $nextVisit' : ''}',
                              style: const TextStyle(
                                  fontSize: 11, color: Colors.black54),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        remain > 0
                            ? '${_formatMoney(remain)} $curr'
                            : _tr('تەواو دراوە ✓', 'مدفوع ✓', 'Paid ✓'),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                          color: remain > 0 ? Colors.red.shade700 : _green,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}


// ============================================================================
// 3. 3D ANATOMICAL TOOTH WIDGET & PAINTER
// ============================================================================
class _RenmaInteractiveToothTile extends StatefulWidget {
  const _RenmaInteractiveToothTile({
    required this.number,
    required this.condition,
    required this.fillColor,
    required this.isHealthy,
    required this.isUpper,
    required this.toothKind,
    required this.hasNote,
    required this.tooltip,
    required this.onTap,
  });

  final int number;
  final String condition;
  final Color fillColor;
  final bool isHealthy;
  final bool isUpper;
  final String toothKind;
  final bool hasNote;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_RenmaInteractiveToothTile> createState() =>
      _RenmaInteractiveToothTileState();
}

class _RenmaInteractiveToothTileState
    extends State<_RenmaInteractiveToothTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final width = widget.toothKind == 'molar'
        ? 58.0
        : (widget.toothKind == 'premolar' ? 50.0 : 45.0);
    const height = 104.0;
    final labelColor = widget.isHealthy
        ? const Color(0xFF3A312A)
        : (widget.condition == 'decay' || widget.condition == 'extracted'
            ? Colors.white
            : const Color(0xFF0E241E));

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            transformAlignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(
                  0.0, _hovered ? (widget.isUpper ? 5.0 : -5.0) : 0.0, 0.0, 1.0)
              ..scaleByDouble(
                  _hovered ? 1.12 : 1.0, _hovered ? 1.12 : 1.0, 1.0, 1.0),
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: Size(width, height),
                    painter: _RenmaAnatomicalToothPainter(
                      condition: widget.condition,
                      fillColor: widget.fillColor,
                      isHealthy: widget.isHealthy,
                      isUpper: widget.isUpper,
                      toothKind: widget.toothKind,
                      hovered: _hovered,
                    ),
                  ),
                  Positioned(
                    top: widget.isUpper ? 58 : 20,
                    child: Text(
                      '${widget.number}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        color: labelColor,
                        shadows: widget.isHealthy
                            ? const [
                                Shadow(color: Colors.white, blurRadius: 3),
                              ]
                            : const [
                                Shadow(color: Color(0x77000000), blurRadius: 3),
                              ],
                      ),
                    ),
                  ),
                  if (widget.hasNote)
                    Positioned(
                      top: widget.isUpper ? 75 : 6,
                      child: Container(
                        width: 7.5,
                        height: 7.5,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF59E0B),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.2),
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

class _RenmaAnatomicalToothPainter extends CustomPainter {
  const _RenmaAnatomicalToothPainter({
    required this.condition,
    required this.fillColor,
    required this.isHealthy,
    required this.isUpper,
    required this.toothKind,
    required this.hovered,
  });

  final String condition;
  final Color fillColor;
  final bool isHealthy;
  final bool isUpper;
  final String toothKind;
  final bool hovered;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final rootPath = Path();
    final crownPath = Path();
    final gumPath = Path();

    if (isUpper) {
      final splitY = h * 0.46;
      if (toothKind == 'molar') {
        rootPath.moveTo(w * 0.16, splitY + 5);
        rootPath.quadraticBezierTo(w * 0.14, h * 0.12, w * 0.28, h * 0.04);
        rootPath.quadraticBezierTo(w * 0.38, h * 0.19, w * 0.45, splitY + 3);
        rootPath.lineTo(w * 0.55, splitY + 3);
        rootPath.quadraticBezierTo(w * 0.62, h * 0.19, w * 0.72, h * 0.04);
        rootPath.quadraticBezierTo(w * 0.86, h * 0.12, w * 0.84, splitY + 5);
        rootPath.close();
      } else if (toothKind == 'premolar') {
        rootPath.moveTo(w * 0.24, splitY + 5);
        rootPath.quadraticBezierTo(w * 0.30, h * 0.08, w * 0.50, h * 0.04);
        rootPath.quadraticBezierTo(w * 0.70, h * 0.08, w * 0.76, splitY + 5);
        rootPath.close();
      } else {
        rootPath.moveTo(w * 0.30, splitY + 5);
        rootPath.quadraticBezierTo(w * 0.42, h * 0.10, w * 0.50, h * 0.03);
        rootPath.quadraticBezierTo(w * 0.58, h * 0.10, w * 0.70, splitY + 5);
        rootPath.close();
      }

      crownPath.moveTo(w * 0.10, splitY);
      crownPath.quadraticBezierTo(w * 0.50, splitY - 8, w * 0.90, splitY);
      crownPath.quadraticBezierTo(w * 0.98, h * 0.74, w * 0.84, h * 0.92);
      if (toothKind == 'molar') {
        crownPath.quadraticBezierTo(w * 0.68, h * 0.99, w * 0.50, h * 0.93);
        crownPath.quadraticBezierTo(w * 0.32, h * 0.99, w * 0.16, h * 0.92);
      } else {
        crownPath.quadraticBezierTo(w * 0.50, h * 1.00, w * 0.16, h * 0.92);
      }
      crownPath.quadraticBezierTo(w * 0.02, h * 0.74, w * 0.10, splitY);
      crownPath.close();

      gumPath.moveTo(0, splitY - 6);
      gumPath.quadraticBezierTo(w * 0.50, splitY - 14, w, splitY - 6);
      gumPath.lineTo(w, splitY + 6);
      gumPath.quadraticBezierTo(w * 0.50, splitY - 2, 0, splitY + 6);
      gumPath.close();
    } else {
      final splitY = h * 0.54;
      crownPath.moveTo(w * 0.16, h * 0.08);
      if (toothKind == 'molar') {
        crownPath.quadraticBezierTo(w * 0.32, h * 0.01, w * 0.50, h * 0.07);
        crownPath.quadraticBezierTo(w * 0.68, h * 0.01, w * 0.84, h * 0.08);
      } else {
        crownPath.quadraticBezierTo(w * 0.50, h * 0.00, w * 0.84, h * 0.08);
      }
      crownPath.quadraticBezierTo(w * 0.98, h * 0.26, w * 0.90, splitY);
      crownPath.quadraticBezierTo(w * 0.50, splitY + 8, w * 0.10, splitY);
      crownPath.quadraticBezierTo(w * 0.02, h * 0.26, w * 0.16, h * 0.08);
      crownPath.close();

      if (toothKind == 'molar') {
        rootPath.moveTo(w * 0.16, splitY - 5);
        rootPath.quadraticBezierTo(w * 0.14, h * 0.88, w * 0.28, h * 0.96);
        rootPath.quadraticBezierTo(w * 0.38, h * 0.81, w * 0.45, splitY - 3);
        rootPath.lineTo(w * 0.55, splitY - 3);
        rootPath.quadraticBezierTo(w * 0.62, h * 0.81, w * 0.72, h * 0.96);
        rootPath.quadraticBezierTo(w * 0.86, h * 0.88, w * 0.84, splitY - 5);
        rootPath.close();
      } else if (toothKind == 'premolar') {
        rootPath.moveTo(w * 0.24, splitY - 5);
        rootPath.quadraticBezierTo(w * 0.30, h * 0.92, w * 0.50, h * 0.96);
        rootPath.quadraticBezierTo(w * 0.70, h * 0.92, w * 0.76, splitY - 5);
        rootPath.close();
      } else {
        rootPath.moveTo(w * 0.30, splitY - 5);
        rootPath.quadraticBezierTo(w * 0.42, h * 0.90, w * 0.50, h * 0.97);
        rootPath.quadraticBezierTo(w * 0.58, h * 0.90, w * 0.70, splitY - 5);
        rootPath.close();
      }

      gumPath.moveTo(0, splitY - 6);
      gumPath.quadraticBezierTo(w * 0.50, splitY + 2, w, splitY - 6);
      gumPath.lineTo(w, splitY + 6);
      gumPath.quadraticBezierTo(w * 0.50, splitY + 14, 0, splitY + 6);
      gumPath.close();
    }

    final bounds = Rect.fromLTWH(0, 0, w, h);

    final rootShader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: isHealthy
          ? const [
              Color(0xFFA68B64),
              Color(0xFFECDDC4),
              Color(0xFFF6EBD8),
              Color(0xFF9C7E54),
            ]
          : [
              fillColor.withValues(alpha: 0.40),
              fillColor.withValues(alpha: 0.78),
              fillColor.withValues(alpha: 0.45),
            ],
      stops: isHealthy ? const [0.0, 0.32, 0.65, 1.0] : const [0.0, 0.5, 1.0],
    ).createShader(bounds);

    final crownShader = RadialGradient(
      center: Alignment(-0.28, isUpper ? 0.18 : -0.25),
      radius: 0.95,
      colors: isHealthy
          ? const [
              Color(0xFFFFFFFF),
              Color(0xFFF7F4EC),
              Color(0xFFDAD2C5),
              Color(0xFFB1A798),
            ]
          : [
              Color.lerp(fillColor, Colors.white, 0.35)!,
              fillColor,
              Color.lerp(fillColor, Colors.black, 0.25)!,
            ],
      stops: isHealthy ? const [0.0, 0.42, 0.78, 1.0] : const [0.0, 0.55, 1.0],
    ).createShader(bounds);

    canvas.drawPath(
      rootPath.shift(const Offset(1.5, 3.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.26)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawPath(rootPath, Paint()..shader = rootShader);

    canvas.drawPath(
      gumPath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFC86D82), Color(0xFFE79BAD), Color(0xFFB5566C)],
        ).createShader(bounds),
    );

    canvas.drawPath(
      crownPath.shift(Offset(1.5, hovered ? 6.0 : 3.5)),
      Paint()
        ..color = Colors.black.withValues(alpha: hovered ? 0.38 : 0.25)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, hovered ? 8 : 5),
    );
    canvas.drawPath(crownPath, Paint()..shader = crownShader);

    final glossY = isUpper ? h * 0.58 : h * 0.17;
    final glossRect = Rect.fromLTWH(w * 0.22, glossY, w * 0.20, h * 0.20);
    canvas.drawOval(
      glossRect,
      Paint()
        ..color = Colors.white.withValues(alpha: isHealthy ? 0.78 : 0.32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5),
    );

    canvas.drawPath(
      crownPath,
      Paint()
        ..color = hovered ? const Color(0xFF14775C) : const Color(0xFF7D7469)
        ..style = PaintingStyle.stroke
        ..strokeWidth = hovered ? 2.2 : 1.1,
    );

    if (condition == 'extracted') {
      final xPaint = Paint()
        ..color = const Color(0xFFDC2626)
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
          Offset(w * 0.20, h * 0.22), Offset(w * 0.80, h * 0.78), xPaint);
      canvas.drawLine(
          Offset(w * 0.80, h * 0.22), Offset(w * 0.20, h * 0.78), xPaint);
    } else if (condition == 'braces') {
      final wireY = isUpper ? h * 0.74 : h * 0.26;
      canvas.drawLine(
        Offset(0, wireY),
        Offset(w, wireY),
        Paint()
          ..color = const Color(0xFF0E7490)
          ..strokeWidth = 2.4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.5, wireY), width: 13, height: 11),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xFFF8FAFC),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(w * 0.5, wireY), width: 13, height: 11),
          const Radius.circular(3),
        ),
        Paint()
          ..color = const Color(0xFF0E7490)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RenmaAnatomicalToothPainter old) {
    return old.condition != condition ||
        old.fillColor != fillColor ||
        old.isHealthy != isHealthy ||
        old.isUpper != isUpper ||
        old.toothKind != toothKind ||
        old.hovered != hovered;
  }
}
