import 'renma_patient_archive_section.dart';
// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use, use_build_context_synchronously
import 'dart:convert';
import 'dart:html' as html;
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';
import 'renma_saved_pharmacists.dart';
import 'renma_smart_medical_tools.dart';

class MedicalRecordsScreen extends StatefulWidget {
  final String patientPhone;
  final String patientName;
  final bool isDoctorUnlocked;
  final String? doctorName; // زیادکردنی ناوی دکتۆر وەک پارامیتەر
  final String? doctorSpecialty; // زیادکردنی پسپۆڕی وەک پارامیتەر

  const MedicalRecordsScreen({
    super.key,
    required this.patientPhone,
    required this.patientName,
    this.isDoctorUnlocked = false,
    this.doctorName,
    this.doctorSpecialty,
  });

  @override
  State<MedicalRecordsScreen> createState() => _MedicalRecordsScreenState();
}

class _MedicalRecordsScreenState extends State<MedicalRecordsScreen> {

  String _tr(String ku, String ar, String en) {
    switch (RenmaLanguageScope.read(context).language) {
      case RenmaAppLanguage.ku: return ku;
      case RenmaAppLanguage.ar: return ar;
      case RenmaAppLanguage.en: return en;
    }
  }

  // Translate only known built-in labels. Keep stored values and free text intact.
  String _displayKnown(String value) {
    const labels = <String, List<String>>{
      'دکتۆری چارەسەرکار': ['الطبيب المعالج', 'Treating doctor'],
      'پزیشکی پسپۆڕ': ['طبيب اختصاصي', 'Specialist doctor'],
      'پشکنینی گشتی': ['فحص عام', 'General test'],
      'پشکنینی تاقیگە': ['فحص مختبري', 'Laboratory test'],
      'تۆماری تیشک': ['سجل أشعة', 'Radiology record'],
      'سۆنەر و تیشک': ['السونار والأشعة', 'Ultrasound and imaging'],
      'ڕاپۆرتی نەشتەرگەری': ['تقرير جراحي', 'Surgical report'],
      'ڕەچەتەی دەرمان': ['وصفة طبية', 'Prescription'],
      'پەنسیلین (Penicillin)': ['البنسلين (Penicillin)', 'Penicillin'],
      'دەرمانی سولفا (Sulfonamides)': ['السلفوناميدات (Sulfonamides)', 'Sulfonamides'],
      'ئەسپرین (Aspirin)': ['الأسبرين (Aspirin)', 'Aspirin'],
      'ئیبۆپڕۆفین و NSAIDs': ['الإيبوبروفين ومضادات الالتهاب غير الستيرويدية', 'Ibuprofen and NSAIDs'],
      'سێفالۆسپۆرین (Cephalosporins)': ['السيفالوسبورينات (Cephalosporins)', 'Cephalosporins'],
      'هەستیاری هێلکە و شیر': ['حساسية البيض والحليب', 'Egg and milk allergy'],
      'نەخۆشی شەکرە (Diabetes Mellitus)': ['داء السكري (Diabetes Mellitus)', 'Diabetes mellitus'],
      'بەرزبوونەوەی پەستانی خوێن (Hypertension)': ['ارتفاع ضغط الدم (Hypertension)', 'Hypertension'],
      'نەخۆشیی دڵ و بۆرییەکانی خوێن (CVD)': ['أمراض القلب والأوعية الدموية (CVD)', 'Cardiovascular disease (CVD)'],
      'ڕەبۆ و هەستیاری سییەکان (Asthma)': ['الربو وحساسية الجهاز التنفسي', 'Asthma and respiratory allergies'],
      'کێشەی سستی گورچیلە (Chronic Kidney Disease)': ['مرض الكلى المزمن', 'Chronic kidney disease'],
      'تێکچوونی غودەی دەرەقی (Thyroid Disorder)': ['اضطراب الغدة الدرقية', 'Thyroid disorder'],
      'شێرپەنجە (Cancer)': ['السرطان (Cancer)', 'Cancer'],
      'ئەپیلیپسی / سارا (Epilepsy)': ['الصرع (Epilepsy)', 'Epilepsy'],
      'COPD / نەخۆشی درێژخایەنی سی': ['مرض الانسداد الرئوي المزمن (COPD)', 'Chronic obstructive pulmonary disease (COPD)'],
      'پسپۆڕی دیاری نەکراو': ['تخصص غير محدد', 'Unspecified specialty'],
      'دکتۆری دیاری نەکراو': ['طبيب غير محدد', 'Unspecified doctor'],
    };
    final label = labels[value];
    if (label == null) return value;
    return _tr(value, label[0], label[1]);
  }

  static const Color appTeal = Color(0xFF0D534D);
  static const Color lightTealBg = Color(0xFFEBF5F4);
  static const Color alertRed = Color(0xFFD32F2F);
  static const String _medicalFilesBucket = 'medical-records';

  String _currentDoctorName = 'دکتۆری چارەسەرکار';
  String _currentDoctorSpecialty = 'پزیشکی پسپۆڕ';

  // لیستی هەستیاری و نەخۆشییە درێژخایەنەکان
  List<String> _patientAllergies = [];
  List<String> _patientChronicDiseases = [];
  List<String> _patientInfectiousDiseases = [];
  bool _infectiousLoaded = false;
  static const _quickInfectious = <String>[
    'Hepatitis A', 'Hepatitis B (HBV)', 'Hepatitis C (HCV)',
    'Hepatitis D (HDV)', 'HIV infection', 'Syphilis',
    'HSV-1', 'HSV-2', 'Herpes simplex virus', 'Mumps',
    'Typhoid fever', 'Paratyphoid fever',
  ];

  Future<void> _loadInfectiousDiseases() async {
    try {
      final rows = await Supabase.instance.client.rpc(
        'renma_get_infectious_conditions_v1',
        params: {'p_phone': widget.patientPhone.trim()},
      );
      if (rows is! List) throw StateError('Invalid conditions response');
      final names = rows.whereType<Map>()
          .map((row) => (row['disease_name'] ?? '').toString())
          .where((name) => name.isNotEmpty).toList();
      if (!mounted) return;
      setState(() {
        _patientInfectiousDiseases = names;
        _infectiousLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _infectiousLoaded = false);
    }
  }


  List<Map<String, dynamic>> _patientTests = [];
  Map<String, Map<String, dynamic>> _prescriptionRequestsByRecord = {};

  // تەنها بۆ ڕێکخستنی پیشاندانی مێژووی پزیشکی.
  // داتا و فانکشنە ڕەسەنەکان ناگۆڕدرێن.
  String _recordsSection = 'all';
  String? _selectedDoctorSpecialty;
  String? _selectedDoctorName;

  // هەر دکتۆر کارەکانی خۆی جیا خەزن دەکات؛
  // دکتۆری دواتر کاری دکتۆری پێشوو نانووسێتەوە.
  List<Map<String, dynamic>> _doctorPatientHistory = [];

  final List<String> _testTypes = [
    'پشکنینی گشتی',
    'پشکنینی تاقیگە',
    'تۆماری تیشک',
    'سۆنەر و تیشک',
    'ڕاپۆرتی نەشتەرگەری',
    'ڕەچەتەی دەرمان',
  ];

  final List<String> _radiologyTypes = [
    'X-Ray',
    'CT Scan',
    'MRI',
    'Ultrasound / Sonography',
    'Mammography',
    'Dental X-Ray / OPG',
  ];

  // هەڵبژاردنە زانستی و فەرمییەکان بۆ دکتۆر
  final List<String> _quickAllergies = [
    'پەنسیلین (Penicillin)',
    'دەرمانی سولفا (Sulfonamides)',
    'ئەسپرین (Aspirin)',
    'ئیبۆپڕۆفین و NSAIDs',
    'سێفالۆسپۆرین (Cephalosporins)',
    'هەستیاری هێلکە و شیر',
  ];

  final List<String> _quickChronic = [
    'نەخۆشی شەکرە (Diabetes Mellitus)',
    'بەرزبوونەوەی پەستانی خوێن (Hypertension)',
    'نەخۆشیی دڵ و بۆرییەکانی خوێن (CVD)',
    'ڕەبۆ و هەستیاری سییەکان (Asthma)',
    'کێشەی سستی گورچیلە (Chronic Kidney Disease)',
    'تێکچوونی غودەی دەرەقی (Thyroid Disorder)',
    'شێرپەنجە (Cancer)',
    'ئەپیلیپسی / سارا (Epilepsy)',
    'COPD / نەخۆشی درێژخایەنی سی',
  ];

  @override
  void initState() {
    super.initState();
    _loadCurrentDoctorInfo();
    _loadPatientAllergiesAndChronic();
    _loadInfectiousDiseases();
    _loadPatientFilesAndTests();
    _loadPrescriptionRequests();
    _loadDoctorPatientHistory();
  }

  void _loadCurrentDoctorInfo() {
    // ئەگەر ناوی دکتۆر لە پارامیتەرەوە هاتبێت، ڕاستەوخۆ بەکاری بهێنە
    if (widget.doctorName != null && widget.doctorName!.isNotEmpty) {
      setState(() {
        _currentDoctorName = widget.doctorName!;
        if (widget.doctorSpecialty != null && widget.doctorSpecialty!.isNotEmpty) {
          _currentDoctorSpecialty = widget.doctorSpecialty!;
        }
      });
      return;
    }

    if (kIsWeb) {
      try {
        final rawDoc = html.window.localStorage['renma_active_doctor'];
        if (rawDoc != null && rawDoc.isNotEmpty) {
          final docMap = jsonDecode(rawDoc);
          setState(() {
            _currentDoctorName = docMap['fullName'] ?? docMap['name'] ?? _currentDoctorName;
            _currentDoctorSpecialty = docMap['specialty'] ?? _currentDoctorSpecialty;
          });
        }
      } catch (_) {}
    }
  }

  Future<void> _loadPatientAllergiesAndChronic() async {
    final storageKey =
        'renma_patient_health_alerts_${widget.patientPhone.trim()}';

    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[storageKey];
        if (raw != null && raw.isNotEmpty) {
          final map = jsonDecode(raw);
          if (mounted) {
            setState(() {
              _patientAllergies =
                  List<String>.from(map['allergies'] ?? []);
              _patientChronicDiseases =
                  List<String>.from(map['chronic'] ?? []);
            });
          }
        }
      } catch (_) {}
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_patient_chronic_conditions',
        params: {'p_phone': widget.patientPhone.trim()},
      );

      if (response is List) {
        final chronic = response
            .whereType<Map>()
            .map((row) => (row['disease_name'] ?? '').toString().trim())
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList();

        if (!mounted) return;
        setState(() {
          _patientChronicDiseases = chronic;
        });
      }
    } catch (e) {
      debugPrint('ERROR LOADING PATIENT CHRONIC CONDITIONS: $e');
    }
  }

  Future<void> _savePatientAllergiesAndChronic() async {
    final storageKey =
        'renma_patient_health_alerts_${widget.patientPhone.trim()}';

    if (kIsWeb) {
      final map = {
        'allergies': _patientAllergies,
        'chronic': _patientChronicDiseases,
        'recordedByDoctor': _currentDoctorName,
        'recordedAt': DateTime.now().toIso8601String(),
      };
      html.window.localStorage[storageKey] = jsonEncode(map);
    }

    if (!widget.isDoctorUnlocked) return;

    await Supabase.instance.client.rpc(
      'renma_save_conditions_v1',
      params: {
        'p_phone': widget.patientPhone.trim(),
        'p_diseases': _patientChronicDiseases,
        'p_infectious': _patientInfectiousDiseases,
        'p_doctor_name': _currentDoctorName,
        'p_doctor_specialty': _currentDoctorSpecialty,
      },
    );
  }

  // دیالۆگی فەرمی بۆ دکتۆر تا بە زانستی هەستیاری و نەخۆشییەکان بنووسێت
  void _showDoctorAllergyChronicDialog() {
    if (!widget.isDoctorUnlocked) return;
    if (!_infectiousLoaded) {
      _loadInfectiousDiseases();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        _tr('داتای نەخۆشییە گوازراوەکان نەخوێندراوەتەوە؛ پەیوەندی و ڕێکخستنی SQL بپشکنە و دووبارە هەوڵ بدە.',
            'تعذر تحميل الأمراض المعدية؛ تحقق من الاتصال وإعداد SQL ثم أعد المحاولة.',
            'Infectious conditions could not load. Check connection and SQL setup, then retry.'),
      )));
      return;
    }
    var tempInfectious = List<String>.from(_patientInfectiousDiseases);
    final customInfectiousCtrl = TextEditingController();
    bool saving = false;
    List<String> tempAllergies = List.from(_patientAllergies);
    List<String> tempChronic = List.from(_patientChronicDiseases);
    final customAllergyCtrl = TextEditingController();
    final customChronicCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Row(
              children: [
                Icon(Icons.verified_user_rounded, color: appTeal, size: 26),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('تۆمارکردنی فەرمی هەستیاری و نەخۆشییەکان (${widget.patientName})', 'تسجيل الحساسية والأمراض (${widget.patientName})', 'Record allergies and conditions (${widget.patientName})'),
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: appTeal),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Container(
                constraints: BoxConstraints(maxWidth: 500),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _tr('پزیشکی تۆمارکار: $_currentDoctorName ($_currentDoctorSpecialty)', 'الطبيب المسجل: $_currentDoctorName ($_currentDoctorSpecialty)', 'Recording doctor: $_currentDoctorName ($_currentDoctorSpecialty)'),
                      style: TextStyle(fontSize: 11, color: Colors.black54, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 14),

                    // ١. هەستیارییەکان
                    Text(_tr('١. هەستیاری بە دەرمان یان خواردن (Allergies):', '١. الحساسية للأدوية أو الأطعمة:', '1. Drug or food allergies:'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: alertRed)),
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _quickAllergies.map((item) {
                        final isSelected = tempAllergies.contains(item);
                        return FilterChip(
                          label: Text(_displayKnown(item)),
                          selected: isSelected,
                          selectedColor: Color(0xFFFFEBEE),
                          checkmarkColor: alertRed,
                          backgroundColor: Color(0xFFF1F5F9),
                          labelStyle: TextStyle(
                            color: isSelected ? alertRed : Colors.black87,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 12,
                          ),
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) {
                                tempAllergies.add(item);
                              } else {
                                tempAllergies.remove(item);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customAllergyCtrl,
                            decoration: InputDecoration(
                              hintText: _tr('ناوی هەستیاریی تر (بە شێوازی زانستی)...', 'اسم حساسية أخرى (بالمصطلح الطبي)...', 'Other allergy (medical name)...'),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final text = customAllergyCtrl.text.trim();
                            if (text.isNotEmpty && !tempAllergies.contains(text)) {
                              setDialogState(() {
                                tempAllergies.add(text);
                                customAllergyCtrl.clear();
                              });
                            }
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: alertRed, foregroundColor: Colors.white),
                          child: Text(_tr('زیادکردن', 'إضافة', 'Add')),
                        ),
                      ],
                    ),

                    SizedBox(height: 20),
                    Divider(height: 1),
                    SizedBox(height: 16),

                    // ٢. نەخۆشییە درێژخایەنەکان
                    Text(_tr('٢. نەخۆشییە درێژخایەنەکان (Chronic Diseases):', '٢. الأمراض المزمنة:', '2. Chronic conditions:'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: alertRed)),
                    SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _quickChronic.map((item) {
                        final isSelected = tempChronic.contains(item);
                        return FilterChip(
                          label: Text(_displayKnown(item)),
                          selected: isSelected,
                          selectedColor: lightTealBg,
                          checkmarkColor: appTeal,
                          backgroundColor: Color(0xFFF1F5F9),
                          labelStyle: TextStyle(
                            color: alertRed,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            fontSize: 12,
                          ),
                          onSelected: (val) {
                            setDialogState(() {
                              if (val) {
                                tempChronic.add(item);
                              } else {
                                tempChronic.remove(item);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customChronicCtrl,
                            decoration: InputDecoration(
                              hintText: _tr('نەخۆشییەکی تر بنووسە...', 'اكتب مرضاً آخر...', 'Enter another condition...'),
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                          ),
                        ),
                        SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: () {
                            final text = customChronicCtrl.text.trim();
                            if (text.isNotEmpty && !tempChronic.contains(text)) {
                              setDialogState(() {
                                tempChronic.add(text);
                                customChronicCtrl.clear();
                              });
                            }
                          },
                          style: ElevatedButton.styleFrom(backgroundColor: alertRed, foregroundColor: Colors.white),
                          child: Text(_tr('زیادکردن', 'إضافة', 'Add')),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),
                    const Divider(),
                    Text(_tr('٣. نەخۆشییە گوازراوەکان', '٣. الأمراض المعدية', '3. Infectious diseases'),
                      style: TextStyle(fontWeight: FontWeight.bold, color: alertRed)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8, runSpacing: 8,
                      children: <String>{..._quickInfectious, ...tempInfectious}.map((name) {
                        return FilterChip(
                          label: Text(name, textDirection: TextDirection.ltr, style: TextStyle(color: alertRed)),
                          selected: tempInfectious.contains(name),
                          onSelected: saving ? null : (selected) => setDialogState(() {
                            if (selected) {
                              tempInfectious.add(name);
                            } else {
                              tempInfectious.remove(name);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: customInfectiousCtrl,
                      enabled: !saving,
                      maxLength: 160,
                      decoration: InputDecoration(
                        labelText: _tr('هیتر — ناوی نەخۆشی بنووسە', 'أخرى — اكتب اسم المرض', 'Other — enter disease name'),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(backgroundColor: alertRed, foregroundColor: Colors.white),
                      icon: const Icon(Icons.add),
                      label: Text(_tr('زیادکردن', 'إضافة', 'Add')),
                      onPressed: saving ? null : () {
                        final name = customInfectiousCtrl.text.trim();
                        if (name.isEmpty) return;
                        setDialogState(() {
                          if (!tempInfectious.any((item) => item.toLowerCase() == name.toLowerCase())) {
                            tempInfectious.add(name);
                          }
                          customInfectiousCtrl.clear();
                        });
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: saving ? null : () => Navigator.pop(ctx), child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
              ElevatedButton(
                onPressed: saving ? null : () async {
                  final typed = customInfectiousCtrl.text.trim();
                  if (typed.isNotEmpty && !tempInfectious.any((item) => item.toLowerCase() == typed.toLowerCase())) {
                    tempInfectious.add(typed);
                  }
                  setDialogState(() => saving = true);
                  final oldAllergies = List<String>.from(_patientAllergies);
                  final oldChronic = List<String>.from(_patientChronicDiseases);
                  final oldInfectious = List<String>.from(_patientInfectiousDiseases);
                  setState(() {
                    _patientInfectiousDiseases = List<String>.from(tempInfectious);
                    _patientAllergies = tempAllergies;
                    _patientChronicDiseases = tempChronic;
                  });

                  try {
                    await _savePatientAllergiesAndChronic();

                    if (dialogCtx.mounted) {
                      Navigator.pop(ctx);
                    }

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('مەلەفی هەستیاری و نەخۆشییەکان بە سەرکەوتوویی پاشەکەوت کرا ✓', 'تم حفظ الحساسية والأمراض ✓', 'Allergies and conditions saved ✓'),
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    if (mounted) setState(() {
                      _patientAllergies = oldAllergies;
                      _patientChronicDiseases = oldChronic;
                      _patientInfectiousDiseases = oldInfectious;
                    });
                    if (dialogCtx.mounted) setDialogState(() => saving = false);
                    debugPrint(
                      'ERROR SAVING PATIENT CHRONIC CONDITIONS: $e',
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('کێشە لە پاشەکەوتکردنی نەخۆشییە درێژخایەنەکان:\n$e', 'تعذر حفظ الأمراض المزمنة:\n$e', 'Could not save chronic conditions:\n$e'),
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: appTeal, foregroundColor: Colors.white),
                child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // هێنانی تەنها metadata ـی فایلەکان؛ خودی فایل لە Storage دەمێنێتەوە,
  // بۆیە پەڕەکە زۆر خێراتر دەکرێتەوە.
  Future<void> _loadPatientFilesAndTests() async {
    try {
      final response = await Supabase.instance.client
          .from('patient_records')
          .select(
            'id,patient_phone,title,testType,date,isImage,isPdf,fileName,'
            'file_type,file_size_mb,doctorName,doctorSpecialty,diagnosis,'
            'doctorNotes,medications,treatment,treatment_status,current_session,'
            'total_sessions,next_appointment,radiology_type,body_area,'
            'radiology_center,radiology_report,file_path,category,created_at',
          )
          .eq('patient_phone', widget.patientPhone.trim())
          .order('created_at', ascending: false);

      if (response is List && response.isNotEmpty) {
        if (!mounted) return;
        setState(() {
          _patientTests =
              response.map((e) => Map<String, dynamic>.from(e)).toList();
        });
        return;
      }
    } catch (e) {
      debugPrint('ERROR LOADING PATIENT FILES FROM SUPABASE: $e');
    }

    // پشتیبانی بۆ فایلە کۆنەکان کە لە Local Storage بوون.
    final storageKey =
        'renma_uploaded_tests_${widget.patientPhone.trim()}';
    if (kIsWeb) {
      try {
        final rawFiles = html.window.localStorage[storageKey];
        if (rawFiles != null && rawFiles.isNotEmpty) {
          final List list = jsonDecode(rawFiles);
          if (!mounted) return;
          setState(() {
            _patientTests =
                list.map((e) => Map<String, dynamic>.from(e)).toList();
          });
          return;
        }
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _patientTests = [];
    });
  }


  Future<void> _loadDoctorPatientHistory() async {
    try {
      final response = await Supabase.instance.client.rpc(
        'get_patient_doctor_history',
        params: {'p_phone': widget.patientPhone.trim()},
      );

      final rows = response is List
          ? response
              .map<Map<String, dynamic>>(
                (item) => Map<String, dynamic>.from(item as Map),
              )
              .toList()
          : <Map<String, dynamic>>[];

      debugPrint(
        'RENMA: loaded ${rows.length} permanent doctor-history rows '
        'for ${widget.patientPhone}',
      );

      if (!mounted) return;

      setState(() {
        _doctorPatientHistory = rows;
      });
    } catch (e) {
      // Archive-read failure must not break the original medical-record UI.
      debugPrint('ERROR LOADING DOCTOR PATIENT HISTORY RPC: $e');
    }
  }

  Future<void> _loadPrescriptionRequests() async {
    try {
      final response = await Supabase.instance.client
          .from('prescription_requests')
          .select()
          .eq('patient_phone', widget.patientPhone.trim())
          .order('created_at', ascending: false);

      final map = <String, Map<String, dynamic>>{};
      for (final raw in response) {
        final item = Map<String, dynamic>.from(raw);
        final recordId = (item['patient_record_id'] ?? '').toString();
        if (recordId.isEmpty || map.containsKey(recordId)) continue;
        map[recordId] = item;
      }

      if (!mounted) return;
      setState(() => _prescriptionRequestsByRecord = map);
    } catch (e) {
      debugPrint('ERROR LOADING PRESCRIPTION REQUESTS: $e');
    }
  }

  String _normalizePharmacistCode(String input) {
    var code = input.trim().toUpperCase().replaceAll(' ', '');

    if (RegExp(r'^\d{4,6}$').hasMatch(code)) {
      code = 'PH-$code';
    } else if (RegExp(r'^PH\d{4,6}$').hasMatch(code)) {
      code = 'PH-${code.substring(2)}';
    }

    return code;
  }

  Future<String?> _askForPharmacistCode() async {
    final controller = TextEditingController(text: 'PH-');

    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            title: Row(
              children: [
                const Icon(
                  Icons.local_pharmacy_rounded,
                  color: Color(0xFF6A1B9A),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('کۆدی دەرمانساز', 'رمز الصيدلي', 'Pharmacist code'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: TextField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: _tr('کۆدی دەرمانساز بنووسە', 'أدخل رمز الصيدلي', 'Enter pharmacist code'),
                hintText: 'PH-2994',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.badge_outlined),
              ),
              onSubmitted: (value) {
                final normalized = _normalizePharmacistCode(value);
                if (normalized.isNotEmpty) {
                  Navigator.of(dialogContext).pop(normalized);
                }
              },
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  final normalized =
                      _normalizePharmacistCode(controller.text);
                  if (normalized.isEmpty ||
                      !RegExp(r'^PH-\d{4,6}$').hasMatch(normalized)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('کۆدەکە دەبێت بەم شێوەیە بێت: PH-1234', 'يجب أن يكون الرمز بهذا الشكل: PH-1234', 'Use this code format: PH-1234'),
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(normalized);
                },
                icon: const Icon(Icons.search_rounded),
                label: Text(_tr('دۆزینەوە', 'بحث', 'Find')),
              ),
            ],
          ),
        );
      },
    );

    controller.dispose();
    return code;
  }

  Future<Map<String, dynamic>?> _findPharmacistByCode(
    String pharmacistCode,
  ) async {
    final response = await Supabase.instance.client.rpc(
      'find_pharmacist_by_code',
      params: {'p_code': pharmacistCode},
    );

    if (response is List && response.isNotEmpty) {
      return Map<String, dynamic>.from(response.first as Map);
    }

    return null;
  }

  Future<bool> _confirmSelectedPharmacist(
    Map<String, dynamic> pharmacist,
  ) async {
    final name =
        (pharmacist['pharmacist_name'] ?? '').toString().trim();
    final code =
        (pharmacist['pharmacist_code'] ?? '').toString().trim();
    final city = (pharmacist['city'] ?? '').toString().trim();
    final district = (pharmacist['district'] ?? '').toString().trim();
    final address =
        (pharmacist['clinic_address'] ?? '').toString().trim();

    final locationParts = <String>[
      if (city.isNotEmpty) city,
      if (district.isNotEmpty) district,
    ];
    final location = locationParts.join(' - ');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return Directionality(
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            title: Text(
              _tr('پشتڕاستکردنەوەی دەرمانساز', 'تأكيد الصيدلي', 'Confirm pharmacist'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_tr('ڕاچێتەکە بۆ ئەم دەرمانسازە دەنێردرێت:', 'ستُرسل الوصفة إلى هذا الصيدلي:', 'The prescription will be sent to this pharmacist:')),
                const SizedBox(height: 12),
                Text(
                  name.isEmpty ? _tr('دەرمانساز', 'صيدلي', 'Pharmacist') : name,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF6A1B9A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _tr('کۆدی RENMA: $code', 'رمز RENMA: $code', 'RENMA code: $code'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (location.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(_tr('شوێن: $location', 'الموقع: $location', 'Location: $location')),
                ],
                if (address.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(_tr('ناونیشان: $address', 'العنوان: $address', 'Address: $address')),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(false),
                child: Text(_tr('نەخێر', 'لا', 'No')),
              ),
              ElevatedButton.icon(
                onPressed: () =>
                    Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.send_rounded),
                label: Text(_tr('پشتڕاستکردنەوە و ناردن', 'تأكيد وإرسال', 'Confirm and send')),
              ),
            ],
          ),
        );
      },
    );

    return confirmed == true;
  }

  Future<void> _sendPrescriptionToPharmacy(
    Map<String, dynamic> test,
  ) async {
    final recordId = (test['id'] ?? '').toString();
    final medications = (test['medications'] ?? '').toString().trim();

    if (recordId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('ناسنامەی تۆماری پزیشکی نەدۆزرایەوە.', 'لم يتم العثور على معرف السجل الطبي.', 'Medical record ID not found.')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (medications.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('سەرەتا دەرمانەکان لە پلانی چارەسەر بنووسە.', 'أدخل الأدوية في خطة العلاج أولاً.', 'Enter medications in the treatment plan first.')),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final pharmacistCode = await _askForPharmacistCode();
    if (pharmacistCode == null || pharmacistCode.isEmpty) return;

    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) {
        throw Exception(_tr('دکتۆر Login نەکراوە.', 'الطبيب غير مسجل الدخول.', 'Doctor is not signed in.'));
      }

      final pharmacist = await _findPharmacistByCode(pharmacistCode);

      if (pharmacist == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr('هیچ دەرمانسازێک بە کۆدی $pharmacistCode نەدۆزرایەوە.', 'لم يتم العثور على صيدلي بالرمز $pharmacistCode.', 'No pharmacist found with code $pharmacistCode.'),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      if (!mounted) return;
      final confirmed = await _confirmSelectedPharmacist(pharmacist);
      if (!confirmed) return;

      final pharmacistId =
          (pharmacist['pharmacist_id'] ?? '').toString().trim();
      final pharmacistName =
          (pharmacist['pharmacist_name'] ?? '').toString().trim();
      final confirmedCode =
          (pharmacist['pharmacist_code'] ?? pharmacistCode)
              .toString()
              .trim();

      if (pharmacistId.isEmpty) {
        throw Exception(_tr('ناسنامەی دەرمانساز نەدۆزرایەوە.', 'لم يتم العثور على معرف الصيدلي.', 'Pharmacist ID not found.'));
      }

      final existing = await client
          .from('prescription_requests')
          .select('id,status,pharmacist_id,pharmacist_name,pharmacist_code')
          .eq('patient_record_id', recordId)
          .eq('status', 'pending')
          .order('created_at', ascending: false)
          .limit(1);

      if (existing.isNotEmpty) {
        final old = Map<String, dynamic>.from(existing.first);
        final oldPharmacistId =
            (old['pharmacist_id'] ?? '').toString().trim();
        final oldPharmacistName =
            (old['pharmacist_name'] ?? '').toString().trim();
        final oldPharmacistCode =
            (old['pharmacist_code'] ?? '').toString().trim();

        // Old Phase-3 request: it had no selected pharmacist yet.
        // Assign it now instead of forcing the doctor to delete it.
        if (oldPharmacistId.isEmpty) {
          await client
              .from('prescription_requests')
              .update({
                'pharmacist_id': pharmacistId,
                'pharmacist_name': pharmacistName,
                'pharmacist_code': confirmedCode,
                'medications': medications,
              })
              .eq('id', old['id']);

          await _loadPrescriptionRequests();

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _tr('ڕاچێتە کۆنەکە دیاریکرا بۆ $pharmacistName ($confirmedCode) ✓', 'تم تعيين الوصفة السابقة إلى $pharmacistName ($confirmedCode) ✓', 'Previous prescription assigned to $pharmacistName ($confirmedCode) ✓'),
              ),
              backgroundColor: Colors.green,
            ),
          );
          return;
        }

        if (!mounted) return;
        final sentTo = oldPharmacistName.isNotEmpty
            ? '$oldPharmacistName${oldPharmacistCode.isNotEmpty ? ' ($oldPharmacistCode)' : ''}'
            : (oldPharmacistCode.isNotEmpty
                ? oldPharmacistCode
                : _tr('دەرمانسازێکی تر', 'صيدلي آخر', 'Another pharmacist'));

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr('ئەم ڕاچێتەیە پێشتر بۆ $sentTo نێردراوە و چاوەڕێی وەڵامە.', 'أُرسلت هذه الوصفة سابقاً إلى $sentTo وهي بانتظار الرد.', 'This prescription was already sent to $sentTo and awaits a response.'),
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      await client.from('prescription_requests').insert({
        'patient_record_id': recordId,
        'patient_phone': widget.patientPhone.trim(),
        'patient_name': widget.patientName,
        'doctor_id': user.id,
        'doctor_name': _currentDoctorName,
        'doctor_specialty': _currentDoctorSpecialty,
        'medications': medications,
        'pharmacist_id': pharmacistId,
        'pharmacist_name': pharmacistName,
        'pharmacist_code': confirmedCode,
        'status': 'pending',
        'doctor_review_status': 'pending',
      });

      await _loadPrescriptionRequests();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr('ڕاچێتەکە تەنها بۆ $pharmacistName ($confirmedCode) نێردرا ✓', 'أُرسلت الوصفة إلى $pharmacistName ($confirmedCode) فقط ✓', 'Prescription sent only to $pharmacistName ($confirmedCode) ✓'),
          ),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      debugPrint('ERROR SENDING PRESCRIPTION TO PHARMACY: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('کێشە لە ناردنی ڕاچێتە بۆ دەرمانساز:\n$e', 'تعذر إرسال الوصفة إلى الصيدلي:\n$e', 'Could not send prescription to pharmacist:\n$e')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _reviewPharmacyAlternative(
    Map<String, dynamic> request,
    String decision,
  ) async {
    try {
      await Supabase.instance.client
          .from('prescription_requests')
          .update({'doctor_review_status': decision})
          .eq('id', request['id']);

      await _loadPrescriptionRequests();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approved'
                ? _tr('دەرمانی بەدیل پەسەند کرا ✓', 'تم قبول الدواء البديل ✓', 'Alternative medication approved ✓')
                : _tr('دەرمانی بەدیل ڕەتکرایەوە.', 'تم رفض الدواء البديل.', 'Alternative medication rejected.'),
          ),
          backgroundColor:
              decision == 'approved' ? Colors.green : Colors.orange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('کێشە لە خەزنکردنی وەڵامی دکتۆر:\n$e', 'تعذر حفظ رد الطبيب:\n$e', 'Could not save doctor response:\n$e')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _pharmacyStatusText(String status) {
    switch (status) {
      case 'available':
        return _tr('دەرمانەکان بەردەستن ✓', 'الأدوية متوفرة ✓', 'Medications available ✓');
      case 'unavailable':
        return _tr('دەرمانەکان بەردەست نین', 'الأدوية غير متوفرة', 'Medications unavailable');
      case 'alternative':
        return _tr('دەرمانی بەدیل پێشنیار کراوە', 'تم اقتراح دواء بديل', 'Alternative medication proposed');
      default:
        return _tr('چاوەڕێی وەڵامی دەرمانساز', 'بانتظار رد الصيدلي', 'Awaiting pharmacist response');
    }
  }

  // پاشەکەوتکردنی فایلەکان هەم لە Local Storage و هەم لە Supabase
  Future<void> _saveFilesToStorage() async {
    if (kIsWeb) {
      final storageKey = 'renma_uploaded_tests_${widget.patientPhone.trim()}';
      html.window.localStorage[storageKey] = jsonEncode(_patientTests);
    }
  }

  Future<void> _showDoctorCodeDialog() async {
    final phone = widget.patientPhone.trim();
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;

    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr('تکایە سەرەتا بچۆ ژوورەوە، پاشان کۆدی پزیشک ببینە.', 'سجل الدخول أولاً لعرض رمز السماح للطبيب.', 'Sign in first to view the doctor access code.'),
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    String currentCode = '';

    Future<String> readCodeFromResult(dynamic result) async {
      String code = '';
      if (result is List && result.isNotEmpty) {
        code = (result.first['code'] ?? '').toString().trim();
      } else if (result is Map) {
        code = (result['code'] ?? '').toString().trim();
      } else if (result is String) {
        code = result.trim();
      }

      if (code.length != 4) {
        throw Exception(_tr('کۆدی ٤ ژمارەیی دروست لە server وەرنەگیرا.', 'لم يُرجع الخادم رمزاً صحيحاً من ٤ أرقام.', 'Server did not return a valid four-digit code.'));
      }
      return code;
    }

    try {
      final result = await client.rpc(
        'get_or_create_patient_access_code',
        params: {'p_phone': phone},
      );
      currentCode = await readCodeFromResult(result);
    } catch (e) {
      debugPrint('ERROR GETTING PATIENT ACCESS CODE: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('کێشە لە هێنانی کۆدی پشکنین:\n$e', 'تعذر تحميل رمز السماح:\n$e', 'Could not load access code:\n$e')),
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
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Row(
              children: [
                const Icon(Icons.vpn_key_rounded, color: appTeal, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('کۆدی ڕێپێدانی پزیشک', 'رمز السماح للطبيب', 'Doctor access code'),
                    style: const TextStyle(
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
                Text(
                  _tr('ئەم کۆدە کۆدی ئێستای تۆیە و تا خۆت «کۆدی نوێ» دروست نەکەیت ناگۆڕێت. ', 'هذا رمزك الحالي، ولن يتغير حتى تنشئ «رمزاً جديداً». ', 'This is your current code. It stays the same until you create a new code. ') +
                  _tr('هەر پزیشکێک کۆدەکە داخڵ بکات، بۆ خۆی ١ کاتژمێر دەستگەیشتن وەردەگرێت.', 'يحصل كل طبيب يُدخل الرمز على صلاحية وصول لمدة ساعة.', 'Each doctor who enters the code receives one hour of access.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: Colors.black87),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: lightTealBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: appTeal, width: 1.5),
                  ),
                  child: Text(
                    currentCode,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 8,
                      color: appTeal,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _tr('ئەگەر کۆدی نوێ دروست بکەیت، کۆدی کۆن دەستبەجێ ناچالاک دەبێت ', 'عند إنشاء رمز جديد، يتوقف الرمز القديم فوراً ', 'Creating a new code immediately disables the old code ') +
                  _tr('و مۆڵەتی پێشووی پزیشکەکانیش هەڵدەوەشێتەوە.', 'وتُلغى صلاحيات الوصول السابقة للأطباء.', 'and revokes existing doctor access grants.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(_tr('داخستن', 'إغلاق', 'Close')),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: dialogCtx,
                    builder: (confirmCtx) => Directionality(
                      textDirection: RenmaLanguageScope.watch(context).textDirection,
                      child: AlertDialog(
                        title: Text(_tr('دروستکردنی کۆدی نوێ', 'إنشاء رمز جديد', 'Create new code')),
                        content: Text(
                          _tr('دڵنیایت؟ کۆدی کۆن ناچالاک دەبێت و پزیشکەکان ', 'هل أنت متأكد؟ سيتوقف الرمز القديم وسيحتاج الأطباء ', 'Are you sure? The old code will be disabled and doctors ') +
                  _tr('دەبێت کۆدی نوێ وەربگرن.', 'إلى الحصول على الرمز الجديد.', 'will need the new code.'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () =>
                                Navigator.of(confirmCtx).pop(false),
                            child: Text(_tr('نەخێر', 'لا', 'No')),
                          ),
                          ElevatedButton(
                            onPressed: () =>
                                Navigator.of(confirmCtx).pop(true),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: appTeal,
                              foregroundColor: Colors.white,
                            ),
                            child: Text(_tr('بەڵێ، کۆدی نوێ', 'نعم، رمز جديد', 'Yes, new code')),
                          ),
                        ],
                      ),
                    ),
                  );

                  if (confirmed != true) return;

                  try {
                    final result = await client.rpc(
                      'rotate_patient_access_code',
                      params: {'p_phone': phone},
                    );
                    final newCode = await readCodeFromResult(result);

                    if (!dialogCtx.mounted) return;
                    setDialogState(() => currentCode = newCode);

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('کۆدی نوێ دروست کرا؛ کۆدی کۆن ناچالاک بوو ✓', 'تم إنشاء رمز جديد وإيقاف الرمز القديم ✓', 'New code created; old code disabled ✓'),
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    debugPrint('ERROR ROTATING PATIENT ACCESS CODE: $e');
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(_tr('کێشە لە دروستکردنی کۆدی نوێ:\n$e', 'تعذر إنشاء رمز جديد:\n$e', 'Could not create new code:\n$e')),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.refresh_rounded),
                label: Text(_tr('کۆدی نوێ', 'رمز جديد', 'New code')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAddTestDialog() {
    final TextEditingController nameCtrl = TextEditingController();
    final TextEditingController bodyAreaCtrl = TextEditingController();
    final TextEditingController radiologyCenterCtrl = TextEditingController();
    final TextEditingController radiologyReportCtrl = TextEditingController();

    String selectedType = _testTypes.first;
    String selectedRadiologyType = _radiologyTypes.first;
    DateTime selectedDate = DateTime.now();

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final dateString =
              '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
          final bool isRadiology = selectedType == 'تۆماری تیشک';

          return Directionality(
            textDirection: RenmaLanguageScope.watch(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
              content: SingleChildScrollView(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isRadiology
                            ? _tr('زیادکردنی تۆماری تیشک', 'إضافة سجل أشعة', 'Add radiology record')
                            : _tr('زیادکردنی پشکنینی نوێ', 'إضافة فحص جديد', 'Add new test'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: nameCtrl,
                        decoration: InputDecoration(
                          hintText: isRadiology
                              ? _tr('ناوی تۆمار (بۆ نموونە: MRI ـی مێشک)', 'اسم السجل (مثلاً: رنين مغناطيسي للدماغ)', 'Record title (e.g. brain MRI)')
                              : _tr('ناوی پشکنین (بۆ نموونە: خوێن، سۆنەر...)', 'اسم الفحص (مثلاً: تحليل دم، سونار...)', 'Test title (e.g. blood test, ultrasound...)'),
                          hintStyle: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: Colors.black26),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: appTeal, width: 1.8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        value: selectedType,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: _tr('جۆری تۆمار / پشکنین', 'نوع السجل / الفحص', 'Record / test type'),
                          labelStyle: const TextStyle(
                            color: appTeal,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: appTeal, width: 1.5),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: appTeal, width: 1.5),
                          ),
                        ),
                        items: _testTypes
                            .map(
                              (t) => DropdownMenuItem(
                                value: t,
                                child: Text(
                                  _displayKnown(t),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedType = val);
                          }
                        },
                      ),
                      if (isRadiology) ...[
                        const SizedBox(height: 14),
                        DropdownButtonFormField<String>(
                          value: selectedRadiologyType,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: _tr('جۆری تیشک', 'نوع الأشعة', 'Imaging type'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: _radiologyTypes
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    _displayKnown(t),
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(
                                () => selectedRadiologyType = val,
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: bodyAreaCtrl,
                          decoration: InputDecoration(
                            labelText: _tr('شوێنی جەستە', 'منطقة الجسم', 'Body area'),
                            hintText: _tr('نموونە: مێشک، سینە، پشت، ددان', 'مثلاً: الدماغ، الصدر، الظهر، الأسنان', 'E.g. brain, chest, back, teeth'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: radiologyCenterCtrl,
                          decoration: InputDecoration(
                            labelText: _tr('ناوی ناوەندی تیشک / نەخۆشخانە', 'اسم مركز الأشعة / المستشفى', 'Imaging center / hospital name'),
                            hintText: _tr('ئارەزوومەندانە', 'اختياري', 'Optional'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: radiologyReportCtrl,
                          maxLines: 3,
                          decoration: InputDecoration(
                            labelText: _tr('کورتە ڕاپۆرتی تیشک', 'ملخص تقرير الأشعة', 'Radiology report summary'),
                            hintText:
                                _tr('ئەگەر ڕاپۆرتێکی نووسراو هەیە، کورتەکەی لێرە بنووسە', 'إذا توفر تقرير مكتوب، أدخل ملخصه هنا', 'Enter a summary here if a written report is available'),
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F8FA),
                          borderRadius: BorderRadius.circular(12),
                          border:
                              Border.all(color: const Color(0xFFBCE0EA)),
                        ),
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                    helpText: _tr('بەروار هەڵبژێرە', 'اختر التاريخ', 'Select date'),
                                    cancelText: _tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'),
                                    confirmText: _tr('باشە', 'موافق', 'OK'),
                                    fieldLabelText: _tr('بەروار', 'التاريخ', 'Date'),
                                    errorFormatText: _tr('فۆرماتی بەروار دروست نییە', 'صيغة التاريخ غير صحيحة', 'Invalid date format'),
                                    errorInvalidText: _tr('بەروار لە سنوورەکەدا نییە', 'التاريخ خارج النطاق', 'Date out of range'),
                                  context: ctx,
                                  initialDate: selectedDate,
                                  firstDate: DateTime(2000),
                                  lastDate: DateTime(2035),
                                );
                                if (picked != null) {
                                  setDialogState(
                                    () => selectedDate = picked,
                                  );
                                }
                              },
                              child: Text(
                                _tr('گۆڕین', 'تغيير', 'Change'),
                                style: const TextStyle(
                                  color: appTeal,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const Spacer(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  isRadiology
                                      ? _tr('بەرواری تیشک:', 'تاريخ الأشعة:', 'Imaging date:')
                                      : _tr('بەرواری پشکنین:', 'تاريخ الفحص:', 'Test date:'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  dateString,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.calendar_month_outlined,
                              color: appTeal,
                              size: 22,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                final finalName =
                                    nameCtrl.text.trim().isNotEmpty
                                        ? nameCtrl.text.trim()
                                        : (isRadiology
                                            ? '$selectedRadiologyType - ${bodyAreaCtrl.text.trim().isEmpty ? 'تیشک' : bodyAreaCtrl.text.trim()}'
                                            : selectedType);

                                _pickAndStoreFile(
                                  finalName,
                                  selectedType,
                                  dateString,
                                  dialogCtx,
                                  radiologyType: isRadiology
                                      ? selectedRadiologyType
                                      : '',
                                  bodyArea:
                                      isRadiology ? bodyAreaCtrl.text.trim() : '',
                                  radiologyCenter: isRadiology
                                      ? radiologyCenterCtrl.text.trim()
                                      : '',
                                  radiologyReport: isRadiology
                                      ? radiologyReportCtrl.text.trim()
                                      : '',
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: appTeal,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                ),
                              ),
                              child: Text(
                                isRadiology
                                    ? _tr('هەڵبژاردنی وێنە/PDF و خەزنکردنی تیشک', 'اختيار صورة/PDF وحفظ سجل الأشعة', 'Choose image/PDF and save radiology record')
                                    : _tr('هەڵبژاردنی فایل و پاشەکەوتکردن', 'اختيار ملف وحفظه', 'Choose file and save'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            child: Text(
                              _tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'),
                              style: const TextStyle(
                                color: appTeal,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _pickAndStoreFile(
    String title,
    String type,
    String dateStr,
    BuildContext dialogCtx, {
    String radiologyType = '',
    String bodyArea = '',
    String radiologyCenter = '',
    String radiologyReport = '',
  }) {
    if (!kIsWeb) return;

    final uploadInput = html.FileUploadInputElement()
      ..accept = 'image/*,application/pdf';
    uploadInput.click();

    uploadInput.onChange.listen((_) {
      final files = uploadInput.files;
      if (files == null || files.isEmpty) return;

      final file = files.first;
      final isImg = file.type.startsWith('image/');
      final isPdf = file.type.contains('pdf');

      final reader = html.FileReader();
      // لە Flutter Web ـدا Data URL پایەدارترە لە ArrayBuffer
      // و کێشەی جۆری ByteBuffer دروست ناکات.
      reader.readAsDataUrl(file);

      reader.onLoadEnd.listen((_) async {
        try {
          final result = reader.result;
          if (result is! String || result.isEmpty) {
            throw Exception(_tr('نەتوانرا ناوەڕۆکی فایل بخوێندرێنەوە.', 'تعذرت قراءة محتوى الملف.', 'Could not read file contents.'));
          }

          final commaIndex = result.indexOf(',');
          if (commaIndex == -1) {
            throw Exception(_tr('فۆرماتی فایل دروست نییە.', 'صيغة الملف غير صحيحة.', 'Invalid file format.'));
          }

          final base64Part = result.substring(commaIndex + 1);
          final bytes = base64Decode(base64Part);

          final phoneFolder = widget.patientPhone
              .trim()
              .replaceAll(RegExp(r'[^0-9A-Za-z_-]'), '_');
          final safeFileName =
              file.name.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
          final storagePath =
              '$phoneFolder/${DateTime.now().millisecondsSinceEpoch}_$safeFileName';

          // 1) خودی فایل دەچێتە Supabase Storage.
          await Supabase.instance.client.storage
              .from(_medicalFilesBucket)
              .uploadBinary(
                storagePath,
                bytes,
                fileOptions: FileOptions(
                  contentType:
                      file.type.isNotEmpty ? file.type : 'application/octet-stream',
                  upsert: false,
                ),
              );

          // 2) تەنها metadata + file_path دەچێتە patient_records.
          final newTest = <String, dynamic>{
            'patient_phone': widget.patientPhone.trim(),
            'title': title,
            'testType': type,
            'category': type == 'تۆماری تیشک' ? 'Radiology' : type,
            'date': dateStr,
            'radiology_type': radiologyType,
            'body_area': bodyArea,
            'radiology_center': radiologyCenter,
            'radiology_report': radiologyReport,
            'isImage': isImg,
            'isPdf': isPdf,
            'fileName': file.name,
            'file_type': file.type,
            'file_size_mb': (file.size / (1024 * 1024)),
            'file_path': storagePath,
            'doctorName': '',
            'doctorSpecialty': '',
            'diagnosis': '',
            'doctorNotes': '',
            'medications': '',
            'treatment': '',
            'treatment_status': 'ongoing',
            'current_session': 1,
            'total_sessions': 1,
            'next_appointment': null,
          };

          final inserted = await Supabase.instance.client
              .from('patient_records')
              .insert(newTest)
              .select()
              .single();

          if (!mounted) return;

          setState(() {
            _patientTests.insert(0, Map<String, dynamic>.from(inserted));
          });

          // Local Storage تەنها metadata هەڵدەگرێت؛ base64 ی گەورە نییە.
          await _saveFilesToStorage();

          if (dialogCtx.mounted) {
            Navigator.pop(dialogCtx);
          }

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content:
                  Text(_tr('فایلی ($title) بە سەرکەوتوویی خەزن کرا ✓', 'تم حفظ الملف ($title) ✓', 'File ($title) saved ✓')),
              backgroundColor: appTeal,
            ),
          );
        } catch (e) {
          debugPrint('ERROR UPLOADING MEDICAL FILE: $e');

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                _tr('کێشە لە خەزنکردنی فایل:\n$e', 'تعذر حفظ الملف:\n$e', 'Could not save file:\n$e'),
              ),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 12),
            ),
          );
        }
      });
    });
  }

  void _confirmDeleteTest(int index) {
    final test = _patientTests[index];

    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: RenmaLanguageScope.watch(context).textDirection,
        child: AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            _tr('ڕەشکردنەوەی پشکنین', 'حذف الفحص', 'Delete test'),
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Colors.redAccent,
            ),
          ),
          content:
              Text(_tr('ئایا دڵنیایت دەتەوێت فایلی (${test['title']}) ڕەش بکەیتەوە؟', 'هل تريد حذف الملف (${test['title']})؟', 'Delete file (${test['title']})?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            ElevatedButton(
              onPressed: () async {
                try {
                  final filePath =
                      (test['file_path'] ?? '').toString().trim();

                  // سەرەتا فایلەکە لە Storage بسڕەوە.
                  if (filePath.isNotEmpty) {
                    await Supabase.instance.client.storage
                        .from(_medicalFilesBucket)
                        .remove([filePath]);
                  }

                  // پاشان record ـەکە لە database بسڕەوە.
                  if (test['id'] != null) {
                    await Supabase.instance.client
                        .from('patient_records')
                        .delete()
                        .eq('id', test['id']);
                  }
                } catch (e) {
                  debugPrint('ERROR DELETING MEDICAL FILE: $e');
                }

                if (!mounted) return;
                setState(() {
                  _patientTests.removeAt(index);
                });

                await _saveFilesToStorage();

                if (ctx.mounted) Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
              ),
              child: Text(_tr('بەڵێ، ڕەشی بکەرەوە', 'نعم، احذفه', 'Yes, delete')),
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _resolveMedicalFileUrl(
      Map<String, dynamic> test) async {
    final filePath = (test['file_path'] ?? '').toString().trim();

    if (filePath.isNotEmpty) {
      // Bucket ـەکە private بێت، signed URL دروست دەکەین.
      return Supabase.instance.client.storage
          .from(_medicalFilesBucket)
          .createSignedUrl(filePath, 60 * 10);
    }

    // پشتیبانی بۆ فایلە کۆنە base64 ـەکان.
    final localDataUrl = (test['dataUrl'] ?? '').toString();
    if (localDataUrl.isNotEmpty) return localDataUrl;

    // ئەگەر record ـێکی کۆن لە DB ـدا dataUrl هەبێت,
    // تەنها کاتی کلیککردن ئەو خانەیە دەهێنینەوە.
    final id = test['id'];
    if (id != null) {
      try {
        final row = await Supabase.instance.client
            .from('patient_records')
            .select('dataUrl,file_path,file_type,fileName,isImage,isPdf')
            .eq('id', id)
            .maybeSingle();

        final legacyUrl = (row?['dataUrl'] ?? '').toString();
        if (legacyUrl.isNotEmpty) return legacyUrl;

        final legacyPath = (row?['file_path'] ?? '').toString().trim();
        if (legacyPath.isNotEmpty) {
          return Supabase.instance.client.storage
              .from(_medicalFilesBucket)
              .createSignedUrl(legacyPath, 60 * 10);
        }
      } catch (_) {}
    }

    return null;
  }

  Future<void> _openAndUnlockTestFile(
      Map<String, dynamic> test) async {
    try {
      final url = await _resolveMedicalFileUrl(test);
      if (url == null || url.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_tr('فایلەکە نەدۆزرایەوە.', 'لم يتم العثور على الملف.', 'File not found.')),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final fileType =
          (test['file_type'] ?? '').toString().toLowerCase().trim();
      final fileName =
          (test['fileName'] ?? test['file_name'] ?? '')
              .toString()
              .toLowerCase()
              .trim();
      final filePath =
          (test['file_path'] ?? '').toString().toLowerCase().trim();
      final resolvedUrl = url.toLowerCase();

      final bool isImg =
          test['isImage'] == true ||
          test['is_image'] == true ||
          fileType.startsWith('image/') ||
          fileName.endsWith('.jpg') ||
          fileName.endsWith('.jpeg') ||
          fileName.endsWith('.png') ||
          fileName.endsWith('.webp') ||
          fileName.endsWith('.gif') ||
          fileName.endsWith('.bmp') ||
          filePath.endsWith('.jpg') ||
          filePath.endsWith('.jpeg') ||
          filePath.endsWith('.png') ||
          filePath.endsWith('.webp') ||
          filePath.endsWith('.gif') ||
          filePath.endsWith('.bmp') ||
          resolvedUrl.startsWith('data:image/') ||
          resolvedUrl.contains('.jpg?') ||
          resolvedUrl.contains('.jpeg?') ||
          resolvedUrl.contains('.png?') ||
          resolvedUrl.contains('.webp?') ||
          resolvedUrl.contains('.gif?') ||
          resolvedUrl.contains('.bmp?');

      final bool isPdf =
          test['isPdf'] == true ||
          test['is_pdf'] == true ||
          fileType.contains('pdf') ||
          fileName.endsWith('.pdf') ||
          filePath.endsWith('.pdf') ||
          resolvedUrl.startsWith('data:application/pdf') ||
          resolvedUrl.contains('.pdf?');

      if (isImg) {
        if (!mounted) return;
        showDialog(
          context: context,
          builder: (ctx) => Dialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: 900,
                maxHeight: 750,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppBar(
                    title: Text(
                      test['title'] ?? _tr('پشکنین', 'فحص', 'Test'),
                      style: const TextStyle(fontSize: 14),
                    ),
                    automaticallyImplyLeading: false,
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  Flexible(
                    child: Container(
                      color: Colors.black12,
                      alignment: Alignment.center,
                      child: InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 5,
                        child: Image.network(
                          url,
                          fit: BoxFit.contain,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const Padding(
                              padding: EdgeInsets.all(32),
                              child: CircularProgressIndicator(),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.broken_image_outlined,
                                    size: 48,
                                    color: Colors.redAccent,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    _tr('وێنەکە نەتوانرا پیشان بدرێت.', 'تعذر عرض الصورة.', 'Could not display image.'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    error.toString(),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else if (isPdf && kIsWeb) {
        html.window.open(url, '_blank');
      } else if (kIsWeb) {
        // فایلێکی تر بێت، بە لینکەکەی Storage بکەرەوە.
        html.window.open(url, '_blank');
      }
    } catch (e) {
      debugPrint('ERROR OPENING MEDICAL FILE: $e');
    }
  }

  Future<void> _downloadTestFile(Map<String, dynamic> test) async {
    try {
      final url = await _resolveMedicalFileUrl(test);
      if (!kIsWeb || url == null || url.isEmpty) return;

      final fileName = test['fileName'] ?? 'Medical_Test';
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', fileName.toString())
        ..target = '_blank'
        ..style.display = 'none';

      html.document.body?.children.add(anchor);
      anchor.click();
      anchor.remove();
    } catch (e) {
      debugPrint('ERROR DOWNLOADING MEDICAL FILE: $e');
    }
  }

  List<String> get _allActivePatientMedications {
    final meds = <String>[];
    for (final t in _patientTests) {
      final m = (t['medications'] ?? '').toString().trim();
      if (m.isNotEmpty) meds.add(m);
    }
    for (final h in _doctorPatientHistory) {
      final m = (h['medications'] ?? '').toString().trim();
      if (m.isNotEmpty) meds.add(m);
    }
    return meds.toSet().toList();
  }

  Widget _smartToolTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withOpacity(0.35), width: 1.4),
        ),
        child: Row(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.14),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: accent, size: 26),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: accent,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 11, color: Colors.black54),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_back_ios_new_rounded, size: 15, color: accent),
          ],
        ),
      ),
    );
  }

  void _showDoctorNoteDialog(Map<String, dynamic> test) {
    final diagCtrl = TextEditingController(text: test['diagnosis'] ?? '');
    final treatmentCtrl = TextEditingController(text: test['treatment'] ?? '');
    final notesCtrl = TextEditingController(text: test['doctorNotes'] ?? '');
    final medsCtrl = TextEditingController(text: test['medications'] ?? '');

    final currentSessionCtrl = TextEditingController(
      text: (test['current_session'] ?? 1).toString(),
    );
    final totalSessionsCtrl = TextEditingController(
      text: (test['total_sessions'] ?? 1).toString(),
    );
    final nextAppointmentCtrl = TextEditingController(
      text: (test['next_appointment'] ?? '').toString(),
    );

    String treatmentStatus =
        (test['treatment_status'] ?? 'ongoing').toString();

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              _tr('تەشخیص و پلانی چارەسەر (${test['title']})', 'التشخيص وخطة العلاج (${test['title']})', 'Diagnosis and treatment plan (${test['title']})'),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: appTeal,
              ),
            ),
            content: SingleChildScrollView(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: diagCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: _tr('تەشخیصی نەخۆشی (Diagnosis)', 'تشخيص الحالة', 'Diagnosis'),
                        hintText: _tr('نموونە: کێشەی ڕەگی ددان', 'مثلاً: مشكلة في جذر السن', 'E.g. tooth root problem'),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: diagCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: treatmentCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: _tr('چارەسەر / کارێکی ئەنجامدراو', 'العلاج / الإجراء المنفذ', 'Treatment / procedure performed'),
                        hintText: _tr('نموونە: دەماربڕین (Root Canal Treatment)', 'مثلاً: علاج قناة الجذر', 'E.g. root canal treatment'),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: treatmentCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: treatmentStatus,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _tr('دۆخی چارەسەر', 'حالة العلاج', 'Treatment status'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'ongoing',
                          child: Text(_tr('بەردەوامە', 'مستمر', 'Ongoing')),
                        ),
                        DropdownMenuItem(
                          value: 'completed',
                          child: Text(_tr('تەواوبووە', 'مكتمل', 'Completed')),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          treatmentStatus = value;
                          if (value == 'completed') {
                            nextAppointmentCtrl.clear();
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: currentSessionCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _tr('جەلەسەی ئێستا', 'الجلسة الحالية', 'Current session'),
                              hintText: '1',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: totalSessionsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _tr('کۆی جەلەسەکان', 'إجمالي الجلسات', 'Total sessions'),
                              hintText: '3',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nextAppointmentCtrl,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: _tr('موعیدی داهاتوو', 'الموعد القادم', 'Next appointment'),
                        hintText: _tr('بەروار هەڵبژێرە', 'اختر التاريخ', 'Select date'),
                        suffixIcon: IconButton(
                          icon: const Icon(
                            Icons.calendar_month_rounded,
                            color: appTeal,
                          ),
                          onPressed: treatmentStatus == 'completed'
                              ? null
                              : () async {
                                  final now = DateTime.now();
                                  final picked = await showDatePicker(
                                    helpText: _tr('بەروار هەڵبژێرە', 'اختر التاريخ', 'Select date'),
                                    cancelText: _tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'),
                                    confirmText: _tr('باشە', 'موافق', 'OK'),
                                    fieldLabelText: _tr('بەروار', 'التاريخ', 'Date'),
                                    errorFormatText: _tr('فۆرماتی بەروار دروست نییە', 'صيغة التاريخ غير صحيحة', 'Invalid date format'),
                                    errorInvalidText: _tr('بەروار لە سنوورەکەدا نییە', 'التاريخ خارج النطاق', 'Date out of range'),
                                    context: dialogCtx,
                                    initialDate: now.add(
                                      const Duration(days: 1),
                                    ),
                                    firstDate: now,
                                    lastDate: DateTime(now.year + 3),
                                  );
                                  if (picked == null) return;
                                  setDialogState(() {
                                    nextAppointmentCtrl.text =
                                        '${picked.year.toString().padLeft(4, '0')}-'
                                        '${picked.month.toString().padLeft(2, '0')}-'
                                        '${picked.day.toString().padLeft(2, '0')}';
                                  });
                                },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: _tr('تێبینی و شیکاریی پشکنین', 'ملاحظات وتحليل الفحص', 'Test notes and interpretation'),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: notesCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: medsCtrl,
                      maxLines: 3,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: _tr('دەرمانەکان و شێوازی خواردنیان', 'الأدوية وتعليمات استخدامها', 'Medications and dosage instructions'),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: medsCtrl,
                          langCode: 'en-US',
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    RenmaDrugSafetyBanner(
                      compact: true,
                      warnings: RenmaDrugSafetyEngine.evaluate(
                        newMedicationsText: medsCtrl.text,
                        existingMedicationsList: _allActivePatientMedications,
                        patientAllergies: _patientAllergies,
                        patientChronicDiseases: _patientChronicDiseases,
                      ),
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
              ElevatedButton(
                onPressed: () async {
                  final rawNotes = notesCtrl.text.trim();
                  final newDoctorName = _currentDoctorName;
                  final newDoctorSpecialty = _currentDoctorSpecialty;
                  final newDiagnosis = diagCtrl.text.trim();
                  final newTreatment = treatmentCtrl.text.trim();
                  final newNotes =
                      rawNotes.isNotEmpty ? 'د. $newDoctorName: $rawNotes' : '';
                  final newMedications = medsCtrl.text.trim();

                  final currentSession =
                      int.tryParse(currentSessionCtrl.text.trim()) ?? 1;
                  final totalSessions =
                      int.tryParse(totalSessionsCtrl.text.trim()) ?? 1;

                  if (currentSession < 1 ||
                      totalSessions < 1 ||
                      currentSession > totalSessions) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('ژمارەی جەلەسەکان دروست نییە. جەلەسەی ئێستا نابێت لە کۆی جەلەسەکان زیاتر بێت.', 'أرقام الجلسات غير صحيحة. لا يجوز أن تتجاوز الجلسة الحالية إجمالي الجلسات.', 'Invalid session numbers. Current session cannot exceed total sessions.'),
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                    return;
                  }

                  final nextAppointment =
                      nextAppointmentCtrl.text.trim().isEmpty
                          ? null
                          : nextAppointmentCtrl.text.trim();

                  try {
                    // ١) سەرەتا کاری ئەم دکتۆرە لە ئارشیفی هەمیشەیی خەزن بکە.
                    // ئەگەر archive save هەڵە بدات، patient_records مەنووسەوە؛
                    // چونکە نابێت کاری دکتۆری پێشوو لەدەست بچێت.
                    if (test['id'] != null) {
                      final doctorUser =
                          Supabase.instance.client.auth.currentUser;

                      if (doctorUser == null) {
                        throw Exception(_tr('دکتۆر Login نەکراوە.', 'الطبيب غير مسجل الدخول.', 'Doctor is not signed in.'));
                      }

                      await Supabase.instance.client
                          .from('doctor_patient_history')
                          .upsert(
                        {
                          'patient_phone': widget.patientPhone.trim(),
                          'patient_record_id': test['id'].toString(),
                          'source_type': 'patient_record',
                          'doctor_id': doctorUser.id,
                          'doctor_name': newDoctorName,
                          'doctor_specialty': newDoctorSpecialty,
                          'diagnosis': newDiagnosis,
                          'treatment': newTreatment,
                          'treatment_status': treatmentStatus,
                          'current_session': currentSession,
                          'total_sessions': totalSessions,
                          'next_appointment': nextAppointment,
                          'doctor_notes': newNotes,
                          'medications': newMedications,
                          'updated_at':
                              DateTime.now().toUtc().toIso8601String(),
                        },
                        onConflict: 'patient_record_id,doctor_id',
                      );

                      // ٢) پاش پاراستنی archive، current patient_record نوێ بکەرەوە
                      // بۆ compatibility لەگەڵ feature ـە ڕەسەنەکانی ئێستا.
                      await Supabase.instance.client
                          .from('patient_records')
                          .update({
                            'diagnosis': newDiagnosis,
                            'treatment': newTreatment,
                            'treatment_status': treatmentStatus,
                            'current_session': currentSession,
                            'total_sessions': totalSessions,
                            'next_appointment': nextAppointment,
                            'doctorNotes': newNotes,
                            'medications': newMedications,
                            'doctorName': newDoctorName,
                            'doctorSpecialty': newDoctorSpecialty,
                          })
                          .eq('id', test['id']);

                      await _loadDoctorPatientHistory();
                      try {
                        final autoSentTo = await RenmaSavedPharmacistsService
                            .autoSendIfEnabled(
                          client: Supabase.instance.client,
                          recordId: test['id'].toString(),
                          patientPhone: widget.patientPhone,
                          patientName: widget.patientName,
                          doctorName: newDoctorName,
                          doctorSpecialty: newDoctorSpecialty,
                          medications: newMedications,
                        );
                        if (autoSentTo != null) {
                          await _loadPrescriptionRequests();
                        }
                      } catch (autoErr) {
                        debugPrint('ERROR AUTO-SENDING PRESCRIPTION: $autoErr');
                      }
                    }

                    if (!mounted) return;

                    setState(() {
                      test['doctorName'] = newDoctorName;
                      test['doctorSpecialty'] = newDoctorSpecialty;
                      test['diagnosis'] = newDiagnosis;
                      test['treatment'] = newTreatment;
                      test['treatment_status'] = treatmentStatus;
                      test['current_session'] = currentSession;
                      test['total_sessions'] = totalSessions;
                      test['next_appointment'] = nextAppointment;
                      test['doctorNotes'] = newNotes;
                      test['medications'] = newMedications;
                    });

                    await _saveFilesToStorage();

                    if (dialogCtx.mounted) {
                      Navigator.of(dialogCtx).pop();
                    }

                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('تەشخیص و پلانی چارەسەر بە سەرکەوتوویی خەزنکرا ✓', 'تم حفظ التشخيص وخطة العلاج ✓', 'Diagnosis and treatment plan saved ✓'),
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  } catch (e) {
                    debugPrint('ERROR SAVING TREATMENT PLAN: $e');
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('کێشە لە خەزنکردنی پلانی چارەسەر:\n$e', 'تعذر حفظ خطة العلاج:\n$e', 'Could not save treatment plan:\n$e'),
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: appTeal,
                  foregroundColor: Colors.white,
                ),
                child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }


  bool _recordIsRadiology(Map<String, dynamic> test) {
    final category = (test['category'] ?? '').toString().trim();
    final testType = (test['testType'] ?? '').toString().trim();
    final radiologyType = (test['radiology_type'] ?? '').toString().trim();

    return category == 'Radiology' ||
        testType == 'تۆماری تیشک' ||
        radiologyType.isNotEmpty;
  }

  bool _recordHasDoctorWork(Map<String, dynamic> test) {
    final doctorName = (test['doctorName'] ?? '').toString().trim();
    final doctorSpecialty =
        (test['doctorSpecialty'] ?? '').toString().trim();
    final diagnosis = (test['diagnosis'] ?? '').toString().trim();
    final treatment = (test['treatment'] ?? '').toString().trim();
    final notes = (test['doctorNotes'] ?? '').toString().trim();
    final meds = (test['medications'] ?? '').toString().trim();

    return doctorName.isNotEmpty ||
        doctorSpecialty.isNotEmpty ||
        diagnosis.isNotEmpty ||
        treatment.isNotEmpty ||
        notes.isNotEmpty ||
        meds.isNotEmpty;
  }

  bool _recordHasTreatment(Map<String, dynamic> test) {
    final diagnosis = (test['diagnosis'] ?? '').toString().trim();
    final treatment = (test['treatment'] ?? '').toString().trim();
    final notes = (test['doctorNotes'] ?? '').toString().trim();
    final meds = (test['medications'] ?? '').toString().trim();

    return diagnosis.isNotEmpty ||
        treatment.isNotEmpty ||
        notes.isNotEmpty ||
        meds.isNotEmpty;
  }

  String _recordDoctorSpecialty(Map<String, dynamic> test) {
    final specialty = (test['doctorSpecialty'] ?? '').toString().trim();
    return specialty.isEmpty ? 'پسپۆڕی دیاری نەکراو' : specialty;
  }

  String _recordDoctorName(Map<String, dynamic> test) {
    final name = (test['doctorName'] ?? '').toString().trim();
    return name.isEmpty ? 'دکتۆری دیاری نەکراو' : name;
  }

  List<Map<String, dynamic>> get _visiblePatientRecords {
    Iterable<Map<String, dynamic>> records = _patientTests;

    switch (_recordsSection) {
      case 'doctors':
        records = records.where(_recordHasDoctorWork);

        if (_selectedDoctorName != null) {
          final historyRecordIds = _doctorPatientHistory
              .where(
                (entry) =>
                    (entry['source_type'] ?? '').toString() ==
                        'patient_record' &&
                    _historyDoctorName(entry) == _selectedDoctorName &&
                    _historyDoctorSpecialty(entry) ==
                        _selectedDoctorSpecialty,
              )
              .map(
                (entry) =>
                    (entry['patient_record_id'] ?? '').toString().trim(),
              )
              .where((id) => id.isNotEmpty)
              .toSet();

          records = records.where((test) {
            final testId = (test['id'] ?? '').toString().trim();

            return historyRecordIds.contains(testId) ||
                (_recordDoctorName(test) == _selectedDoctorName &&
                    _recordDoctorSpecialty(test) ==
                        _selectedDoctorSpecialty);
          });
        } else if (_selectedDoctorSpecialty != null) {
          final specialtyRecordIds = _doctorPatientHistory
              .where(
                (entry) =>
                    (entry['source_type'] ?? '').toString() ==
                        'patient_record' &&
                    _historyDoctorSpecialty(entry) ==
                        _selectedDoctorSpecialty,
              )
              .map(
                (entry) =>
                    (entry['patient_record_id'] ?? '').toString().trim(),
              )
              .where((id) => id.isNotEmpty)
              .toSet();

          records = records.where((test) {
            final testId = (test['id'] ?? '').toString().trim();

            return specialtyRecordIds.contains(testId) ||
                _recordDoctorSpecialty(test) ==
                    _selectedDoctorSpecialty;
          });
        }
        break;

      case 'tests':
        records = records.where((test) => !_recordIsRadiology(test));
        break;

      case 'radiology':
        records = records.where(_recordIsRadiology);
        break;

      case 'treatment':
        records = records.where(_recordHasTreatment);
        break;

      default:
        break;
    }

    return records.toList();
  }

  String _historyDoctorName(Map<String, dynamic> entry) {
    final name = (entry['doctor_name'] ?? '').toString().trim();
    return name.isEmpty ? 'دکتۆری دیاری نەکراو' : name;
  }

  String _historyDoctorSpecialty(Map<String, dynamic> entry) {
    final specialty =
        (entry['doctor_specialty'] ?? '').toString().trim();
    return specialty.isEmpty ? 'پسپۆڕی دیاری نەکراو' : specialty;
  }

  Map<String, Set<String>> get _doctorNamesBySpecialty {
    final grouped = <String, Set<String>>{};

    // doctor_patient_history سەرچاوەی سەرەکی و هەمیشەییە.
    for (final entry in _doctorPatientHistory) {
      final doctor = _historyDoctorName(entry);
      final specialty = _historyDoctorSpecialty(entry);

      if (doctor == 'دکتۆری دیاری نەکراو') continue;

      grouped.putIfAbsent(specialty, () => <String>{}).add(doctor);
    }

    // تەنها fallback بۆ تۆمارە کۆنەکان، ئەگەر history هێشتا
    // backfill نەکرابێت. هیچ وابەستەییەک بە appointments نییە.
    for (final test in _patientTests.where(_recordHasDoctorWork)) {
      final specialty = _recordDoctorSpecialty(test);
      final doctor = _recordDoctorName(test);

      if (doctor == 'دکتۆری دیاری نەکراو') continue;

      grouped.putIfAbsent(specialty, () => <String>{}).add(doctor);
    }

    return grouped;
  }

  Map<String, int> get _doctorSpecialtyCounts {
    final grouped = _doctorNamesBySpecialty;
    return {
      for (final entry in grouped.entries)
        entry.key: entry.value.length,
    };
  }

  Map<String, int> _doctorCountsForSpecialty(String specialty) {
    final counts = <String, int>{};

    // سەرەتا history: هەر entry ـێک کار/سەردانێکی ئارشیفکراوە.
    for (final entry in _doctorPatientHistory) {
      if (_historyDoctorSpecialty(entry) != specialty) continue;

      final doctor = _historyDoctorName(entry);
      if (doctor == 'دکتۆری دیاری نەکراو') continue;

      counts[doctor] = (counts[doctor] ?? 0) + 1;
    }

    // fallback بۆ دکتۆرێک کە لە patient_records هەیە بەڵام
    // history ـی بۆ دروست نەکراوە.
    for (final test in _patientTests.where(_recordHasDoctorWork)) {
      if (_recordDoctorSpecialty(test) != specialty) continue;

      final doctor = _recordDoctorName(test);
      if (doctor == 'دکتۆری دیاری نەکراو') continue;

      counts.putIfAbsent(doctor, () => 1);
    }

    return counts;
  }

  int get _doctorRecordsCount {
    final allDoctors = <String>{};

    for (final names in _doctorNamesBySpecialty.values) {
      allDoctors.addAll(names);
    }

    return allDoctors.length;
  }

  int get _generalTestsCount =>
      _patientTests.where((test) => !_recordIsRadiology(test)).length;

  int get _radiologyRecordsCount =>
      _patientTests.where(_recordIsRadiology).length;

  int get _treatmentRecordsCount =>
      _patientTests.where(_recordHasTreatment).length +
      _doctorPatientHistory
          .where(
            (entry) =>
                (entry['source_type'] ?? '').toString() == 'manual',
          )
          .length;

  String _specialtyEmoji(String specialty) {
    if (specialty.contains('ددان')) return '🦷';
    if (specialty.contains('دڵ') || specialty.contains('هەناو')) return '❤️';
    if (specialty.contains('میشک') || specialty.contains('دەمار')) return '🧠';
    if (specialty.contains('چاو')) return '👁️';
    if (specialty.contains('منداڵ')) return '👶';
    if (specialty.contains('ئافرەت')) return '👩';
    if (specialty.contains('ئێسک') || specialty.contains('جومگە')) return '🦴';
    if (specialty.contains('گوێ') ||
        specialty.contains('لووت') ||
        specialty.contains('قورگ')) {
      return '👂';
    }
    if (specialty.contains('دەرمانساز')) return '💊';
    return '🩺';
  }

  Future<void> _showStandaloneDoctorWorkDialog({
    Map<String, dynamic>? existing,
  }) async {
    if (!widget.isDoctorUnlocked) return;

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('دکتۆر Login نەکراوە.', 'الطبيب غير مسجل الدخول.', 'Doctor is not signed in.')),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final diagnosisCtrl = TextEditingController(
      text: (existing?['diagnosis'] ?? '').toString(),
    );
    final treatmentCtrl = TextEditingController(
      text: (existing?['treatment'] ?? '').toString(),
    );
    final notesCtrl = TextEditingController(
      text: (existing?['doctor_notes'] ?? '').toString(),
    );
    final medicationsCtrl = TextEditingController(
      text: (existing?['medications'] ?? '').toString(),
    );
    final currentSessionCtrl = TextEditingController(
      text: (existing?['current_session'] ?? 1).toString(),
    );
    final totalSessionsCtrl = TextEditingController(
      text: (existing?['total_sessions'] ?? 1).toString(),
    );
    final nextAppointmentCtrl = TextEditingController(
      text: (existing?['next_appointment'] ?? '').toString(),
    );

    String treatmentStatus =
        (existing?['treatment_status'] ?? 'ongoing').toString();
    if (treatmentStatus != 'completed') {
      treatmentStatus = 'ongoing';
    }

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => Directionality(
          textDirection: RenmaLanguageScope.watch(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Row(
              children: [
                const Icon(
                  Icons.note_add_rounded,
                  color: appTeal,
                  size: 26,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    existing == null
                        ? _tr('تۆماری پزیشکی نوێ ـ بێ فایل', 'سجل طبي جديد — بدون ملف', 'New medical record — no file')
                        : _tr('دەستکاری تۆماری پزیشکی', 'تعديل السجل الطبي', 'Edit medical record'),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5F3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _tr('دکتۆر: $_currentDoctorName\n', 'الطبيب: $_currentDoctorName\n', 'Doctor: $_currentDoctorName\n') +
                  _tr('پسپۆڕی: $_currentDoctorSpecialty\n', 'التخصص: $_currentDoctorSpecialty\n', 'Specialty: $_currentDoctorSpecialty\n') +
                  _tr('ئەم تۆمارە هیچ پەیوەندییەکی بە فایل یان پشکنین نییە.', 'هذا السجل مستقل عن الملفات والفحوصات.', 'This record is independent of files and tests.'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                          color: appTeal,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: diagnosisCtrl,
                      decoration: InputDecoration(
                        labelText: _tr('دەستنیشانکردن / Diagnosis', 'التشخيص', 'Diagnosis'),
                        border: const OutlineInputBorder(),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: diagnosisCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: treatmentCtrl,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: _tr('چارەسەر / Treatment', 'العلاج', 'Treatment'),
                        border: const OutlineInputBorder(),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: treatmentCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: medicationsCtrl,
                      maxLines: 3,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: InputDecoration(
                        labelText: _tr('دەرمانەکان', 'الأدوية', 'Medications'),
                        border: const OutlineInputBorder(),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: medicationsCtrl,
                          langCode: 'en-US',
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    RenmaDrugSafetyBanner(
                      compact: true,
                      warnings: RenmaDrugSafetyEngine.evaluate(
                        newMedicationsText: medicationsCtrl.text,
                        existingMedicationsList: _allActivePatientMedications,
                        patientAllergies: _patientAllergies,
                        patientChronicDiseases: _patientChronicDiseases,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: _tr('تێبینی و ڕێنمایی پزیشک', 'ملاحظات الطبيب وإرشاداته', 'Doctor notes and instructions'),
                        border: const OutlineInputBorder(),
                        suffixIcon: RenmaVoiceDictationButton(
                          targetController: notesCtrl,
                          onTextAppended: () => setDialogState(() {}),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      value: treatmentStatus,
                      decoration: InputDecoration(
                        labelText: _tr('دۆخی چارەسەر', 'حالة العلاج', 'Treatment status'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'ongoing',
                          child: Text(_tr('بەردەوامە', 'مستمر', 'Ongoing')),
                        ),
                        DropdownMenuItem(
                          value: 'completed',
                          child: Text(_tr('تەواوبووە', 'مكتمل', 'Completed')),
                        ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setDialogState(() {
                          treatmentStatus = value;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: currentSessionCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _tr('جەلەسەی ئێستا', 'الجلسة الحالية', 'Current session'),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: totalSessionsCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: _tr('کۆی جەلەسەکان', 'إجمالي الجلسات', 'Total sessions'),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: nextAppointmentCtrl,
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: _tr('موعیدی داهاتوو', 'الموعد القادم', 'Next appointment'),
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.calendar_month_rounded),
                          onPressed: () async {
                            final initial =
                                DateTime.tryParse(nextAppointmentCtrl.text) ??
                                    DateTime.now();
                            final picked = await showDatePicker(
                                    helpText: _tr('بەروار هەڵبژێرە', 'اختر التاريخ', 'Select date'),
                                    cancelText: _tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'),
                                    confirmText: _tr('باشە', 'موافق', 'OK'),
                                    fieldLabelText: _tr('بەروار', 'التاريخ', 'Date'),
                                    errorFormatText: _tr('فۆرماتی بەروار دروست نییە', 'صيغة التاريخ غير صحيحة', 'Invalid date format'),
                                    errorInvalidText: _tr('بەروار لە سنوورەکەدا نییە', 'التاريخ خارج النطاق', 'Date out of range'),
                              context: dialogCtx,
                              initialDate: initial,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(
                                const Duration(days: 3650),
                              ),
                            );
                            if (picked != null) {
                              nextAppointmentCtrl.text =
                                  '${picked.year.toString().padLeft(4, '0')}-'
                                  '${picked.month.toString().padLeft(2, '0')}-'
                                  '${picked.day.toString().padLeft(2, '0')}';
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final diagnosis = diagnosisCtrl.text.trim();
                  final treatment = treatmentCtrl.text.trim();
                  final notes = notesCtrl.text.trim();
                  final medications = medicationsCtrl.text.trim();

                  if (diagnosis.isEmpty &&
                      treatment.isEmpty &&
                      notes.isEmpty &&
                      medications.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('لانیکەم یەک زانیاری بنووسە: تەشخیص، چارەسەر، دەرمان یان تێبینی.', 'أدخل معلومة واحدة على الأقل: التشخيص، العلاج، الأدوية أو الملاحظات.', 'Enter at least one detail: diagnosis, treatment, medications or notes.'),
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                    return;
                  }

                  final currentSession =
                      int.tryParse(currentSessionCtrl.text.trim()) ?? 1;
                  final totalSessions =
                      int.tryParse(totalSessionsCtrl.text.trim()) ?? 1;

                  if (currentSession < 1 ||
                      totalSessions < 1 ||
                      currentSession > totalSessions) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('ژمارەی جەلەسەکان دروست نییە.', 'أرقام الجلسات غير صحيحة.', 'Invalid session numbers.'),
                        ),
                        backgroundColor: Colors.orange,
                      ),
                    );
                    return;
                  }

                  final nextAppointment =
                      nextAppointmentCtrl.text.trim().isEmpty
                          ? null
                          : nextAppointmentCtrl.text.trim();

                  try {
                    final client = Supabase.instance.client;
                    var targetRecordId =
                        (existing?['patient_record_id'] ?? '').toString().trim();

                    if (existing == null) {
                      final manualKey =
                          'manual:${user.id}:${DateTime.now().microsecondsSinceEpoch}';
                      targetRecordId = manualKey;

                      await client.from('doctor_patient_history').insert({
                        'patient_phone': widget.patientPhone.trim(),
                        'patient_record_id': manualKey,
                        'source_type': 'manual',
                        'doctor_id': user.id,
                        'doctor_name': _currentDoctorName,
                        'doctor_specialty': _currentDoctorSpecialty,
                        'diagnosis': diagnosis,
                        'treatment': treatment,
                        'treatment_status': treatmentStatus,
                        'current_session': currentSession,
                        'total_sessions': totalSessions,
                        'next_appointment': nextAppointment,
                        'doctor_notes': notes,
                        'medications': medications,
                        'updated_at':
                            DateTime.now().toUtc().toIso8601String(),
                      });
                    } else {
                      await client
                          .from('doctor_patient_history')
                          .update({
                            'diagnosis': diagnosis,
                            'treatment': treatment,
                            'treatment_status': treatmentStatus,
                            'current_session': currentSession,
                            'total_sessions': totalSessions,
                            'next_appointment': nextAppointment,
                            'doctor_notes': notes,
                            'medications': medications,
                            'updated_at':
                                DateTime.now().toUtc().toIso8601String(),
                          })
                          .eq('id', existing['id'])
                          .eq('doctor_id', user.id);
                    }

                    await _loadDoctorPatientHistory();
                    if (targetRecordId.isNotEmpty) {
                      try {
                        final autoSentTo = await RenmaSavedPharmacistsService
                            .autoSendIfEnabled(
                          client: client,
                          recordId: targetRecordId,
                          patientPhone: widget.patientPhone,
                          patientName: widget.patientName,
                          doctorName: _currentDoctorName,
                          doctorSpecialty: _currentDoctorSpecialty,
                          medications: medications,
                        );
                        if (autoSentTo != null) {
                          await _loadPrescriptionRequests();
                        }
                      } catch (autoErr) {
                        debugPrint('ERROR AUTO-SENDING STANDALONE PRESCRIPTION: $autoErr');
                      }
                    }

                    if (!mounted) return;
                    setState(() {
                      _recordsSection = 'doctors';
                      _selectedDoctorSpecialty =
                          _currentDoctorSpecialty;
                      _selectedDoctorName = _currentDoctorName;
                    });

                    if (!dialogCtx.mounted) return;
                    Navigator.pop(dialogCtx, true);
                  } catch (e) {
                    debugPrint(
                      'ERROR SAVING STANDALONE DOCTOR WORK: $e',
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr('کێشە لە خەزنکردنی تۆماری پزیشکی:\n$e', 'تعذر حفظ السجل الطبي:\n$e', 'Could not save medical record:\n$e'),
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.save_rounded),
                label: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: appTeal,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    diagnosisCtrl.dispose();
    treatmentCtrl.dispose();
    notesCtrl.dispose();
    medicationsCtrl.dispose();
    currentSessionCtrl.dispose();
    totalSessionsCtrl.dispose();
    nextAppointmentCtrl.dispose();

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr('تۆماری پزیشکی بە سەرکەوتوویی خەزنکرا ✓', 'تم حفظ السجل الطبي ✓', 'Medical record saved ✓'),
          ),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  List<Map<String, dynamic>> get _selectedDoctorVisits {
    if (_selectedDoctorSpecialty == null || _selectedDoctorName == null) {
      return const [];
    }

    return _doctorPatientHistory.where((entry) {
      return (entry['source_type'] ?? '').toString() == 'appointment' &&
          _historyDoctorSpecialty(entry) == _selectedDoctorSpecialty &&
          _historyDoctorName(entry) == _selectedDoctorName;
    }).toList();
  }

  List<Map<String, dynamic>> get _selectedDoctorHistoryEntries {
    if (_selectedDoctorSpecialty == null || _selectedDoctorName == null) {
      return const [];
    }

    return _doctorPatientHistory.where((entry) {
      return (entry['doctor_name'] ?? '').toString().trim() ==
              _selectedDoctorName &&
          (entry['doctor_specialty'] ?? '').toString().trim() ==
              _selectedDoctorSpecialty;
    }).toList();
  }

  int get _selectedDoctorMedicalRecordCount {
    final historyEntries = _selectedDoctorHistoryEntries
        .where((entry) {
          final sourceType =
              (entry['source_type'] ?? '').toString();
          return sourceType == 'patient_record' ||
              sourceType == 'manual';
        })
        .length;

    if (historyEntries > 0) return historyEntries;

    if (_selectedDoctorSpecialty == null || _selectedDoctorName == null) {
      return 0;
    }

    return _patientTests.where((test) {
      return _recordHasDoctorWork(test) &&
          _recordDoctorSpecialty(test) == _selectedDoctorSpecialty &&
          _recordDoctorName(test) == _selectedDoctorName;
    }).length;
  }

  Widget _buildSelectedDoctorOwnWork() {
    if (_selectedDoctorSpecialty == null || _selectedDoctorName == null) {
      return const SizedBox.shrink();
    }

    final visits = _selectedDoctorVisits;
    final ownHistory = _selectedDoctorHistoryEntries
        .where((entry) {
          final sourceType =
              (entry['source_type'] ?? '').toString();
          return sourceType == 'patient_record' ||
              sourceType == 'manual';
        })
        .toList();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF90CAF9),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: Color(0xFFE3F2FD),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Text(
                    '👨‍⚕️',
                    style: TextStyle(fontSize: 30),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedDoctorName!,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedDoctorSpecialty!,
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
          const SizedBox(height: 12),
          Text(
            _tr('کاری ئەم دکتۆرە: $_selectedDoctorMedicalRecordCount تۆماری پزیشکی • ${visits.length} سەردان', 'عمل هذا الطبيب: $_selectedDoctorMedicalRecordCount سجل طبي • ${visits.length} زيارة', 'This doctor: $_selectedDoctorMedicalRecordCount medical records • ${visits.length} visits'),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: appTeal,
            ),
          ),
          if (ownHistory.isNotEmpty) ...[
            const SizedBox(height: 12),
             Text(
              _tr('تەشخیص و چارەسەری تایبەتی ئەم دکتۆرە', 'تشخيص وعلاج هذا الطبيب', 'Diagnosis and treatment by this doctor'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Color(0xFF0D47A1),
              ),
            ),
            const SizedBox(height: 8),
            ...ownHistory.map((entry) {
              final diagnosis =
                  (entry['diagnosis'] ?? '').toString().trim();
              final treatment =
                  (entry['treatment'] ?? '').toString().trim();
              final treatmentStatus =
                  (entry['treatment_status'] ?? '').toString().trim();
              final currentSession =
                  (entry['current_session'] ?? '').toString().trim();
              final totalSessions =
                  (entry['total_sessions'] ?? '').toString().trim();
              final nextAppointment =
                  (entry['next_appointment'] ?? '').toString().trim();
              final notes =
                  (entry['doctor_notes'] ?? '').toString().trim();
              final medications =
                  (entry['medications'] ?? '').toString().trim();
              final updatedAt =
                  (entry['updated_at'] ?? '').toString().trim();
              final sourceType =
                  (entry['source_type'] ?? '').toString().trim();
              final currentUserId =
                  Supabase.instance.client.auth.currentUser?.id ?? '';
              final canEditStandalone =
                  widget.isDoctorUnlocked &&
                  sourceType == 'manual' &&
                  (entry['doctor_id'] ?? '').toString() == currentUserId;

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F8FA),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFB2DFDB),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (updatedAt.isNotEmpty)
                      Text(
                        _tr('نوێکراوەتەوە: $updatedAt', 'آخر تحديث: $updatedAt', 'Updated: $updatedAt'),
                        style: const TextStyle(
                          fontSize: 10,
                          color: Colors.black45,
                        ),
                      ),
                    if (diagnosis.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        _tr('دەستنیشانکردن: $diagnosis', 'التشخيص: $diagnosis', 'Diagnosis: $diagnosis'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: appTeal,
                        ),
                      ),
                    ],
                    if (treatment.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        _tr('چارەسەر: $treatment', 'العلاج: $treatment', 'Treatment: $treatment'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (treatmentStatus.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        treatmentStatus == 'completed'
                            ? _tr('دۆخ: تەواوبووە ✓', 'الحالة: مكتمل ✓', 'Status: completed ✓')
                            : _tr('دۆخ: بەردەوامە', 'الحالة: مستمر', 'Status: ongoing'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: treatmentStatus == 'completed'
                              ? Colors.green
                              : Colors.orange.shade800,
                        ),
                      ),
                    ],
                    if (currentSession.isNotEmpty &&
                        totalSessions.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _tr('جەلەسە: $currentSession لە $totalSessions', 'الجلسة: $currentSession من $totalSessions', 'Session: $currentSession of $totalSessions'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                    if (nextAppointment.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _tr('موعیدی داهاتوو: $nextAppointment', 'الموعد القادم: $nextAppointment', 'Next appointment: $nextAppointment'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: appTeal,
                        ),
                      ),
                    ],
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        _tr('تێبینی: $notes', 'ملاحظات: $notes', 'Notes: $notes'),
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (medications.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        _tr('دەرمانەکان: $medications', 'الأدوية: $medications', 'Medications: $medications'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B5E20),
                        ),
                      ),
                    ],
                    if (sourceType == 'manual') ...[
                      const SizedBox(height: 6),
                       Text(
                        _tr('تۆماری پزیشکی سەربەخۆ ـ بێ فایل', 'سجل طبي مستقل — بدون ملف', 'Standalone medical record — no file'),
                        style: TextStyle(
                          fontSize: 10,
                          color: Color(0xFF6A1B9A),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                    if (canEditStandalone) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          onPressed: () =>
                              _showStandaloneDoctorWorkDialog(
                            existing: entry,
                          ),
                          icon: const Icon(
                            Icons.edit_note_rounded,
                            size: 18,
                          ),
                          label:  Text(_tr('دەستکاری', 'تعديل', 'Edit')),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
          if (visits.isNotEmpty) ...[
            const SizedBox(height: 12),
             Text(
              _tr('مێژووی سەردان و تێبینییەکان', 'سجل الزيارات والملاحظات', 'Visit history and notes'),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 8),
            ...visits.map((visit) {
              final date =
                  (visit['visit_date'] ?? '').toString().trim();
              final time =
                  (visit['visit_time'] ?? '').toString().trim();
              final location =
                  (visit['visit_location'] ?? '').toString().trim();
              final notes =
                  (visit['doctor_notes'] ?? '').toString().trim();
              final status =
                  (visit['appointment_status'] ?? '')
                      .toString()
                      .trim()
                      .toLowerCase();

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFDDE7F2),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.event_available_rounded,
                          color: Color(0xFF1565C0),
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            [
                              if (date.isNotEmpty) date,
                              if (time.isNotEmpty) time,
                            ].join(' • '),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (status == 'completed')
                           Text(
                            _tr('تەواوبوو ✓', 'مكتمل ✓', 'Completed ✓'),
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        _tr('شوێن: $location', 'الموقع: $location', 'Location: $location'),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                    if (notes.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F8FA),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _tr('تێبینی دکتۆر: $notes', 'ملاحظات الطبيب: $notes', 'Doctor notes: $notes'),
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
          const SizedBox(height: 4),
           Text(
            _tr('لە خوارەوە تەنها پشکنین، تەشخیص، چارەسەر و دەرمانەکانی هەمان دکتۆر پیشان دەدرێن.', 'تُعرض أدناه فحوصات وتشخيص وعلاج وأدوية الطبيب نفسه فقط.', 'Only this doctor’s tests, diagnoses, treatments and medications are shown below.'),
            style: TextStyle(
              fontSize: 11,
              color: Colors.black54,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  int _sourceIndexForRecord(Map<String, dynamic> test) {
    final id = test['id'];

    if (id != null) {
      final byId = _patientTests.indexWhere(
        (item) => item['id'] == id,
      );
      if (byId >= 0) return byId;
    }

    return _patientTests.indexOf(test);
  }

  void _selectRecordSection(String section) {
    setState(() {
      if (_recordsSection == section) {
        _recordsSection = 'all';
      } else {
        _recordsSection = section;
      }

      _selectedDoctorSpecialty = null;
      _selectedDoctorName = null;
    });
  }

  Widget _medicalDashboardCard({
    required String section,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
    required Color background,
  }) {
    final selected = _recordsSection == section;

    return InkWell(
      onTap: () => _selectRecordSection(section),
      borderRadius: BorderRadius.circular(24),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minHeight: 178),
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 16,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: selected ? accent : accent.withOpacity(0.28),
            width: selected ? 3 : 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(selected ? 0.18 : 0.08),
              blurRadius: selected ? 16 : 9,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.13),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 60,
                color: accent,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _doctorSpecialtyCard(
    String specialty,
    int recordCount,
  ) {
    final selected = _selectedDoctorSpecialty == specialty;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedDoctorSpecialty =
              selected ? null : specialty;
          _selectedDoctorName = null;
        });
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: 190,
        padding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE3F2FD)
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected
                ? const Color(0xFF1565C0)
                : const Color(0xFFDDE5ED),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              _specialtyEmoji(specialty),
              style: const TextStyle(fontSize: 54),
            ),
            const SizedBox(height: 6),
            Text(
              _displayKnown(specialty),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _tr('$recordCount دکتۆر', '$recordCount طبيب', '$recordCount doctors'),
              style: const TextStyle(
                fontSize: 11,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _doctorNameCard(
    String doctorName,
    int recordCount,
  ) {
    final selected = _selectedDoctorName == doctorName;

    return InkWell(
      onTap: () {
        setState(() {
          _selectedDoctorName =
              selected ? null : doctorName;
        });
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 190,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE8F5E9)
              : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? const Color(0xFF2E7D32)
                : const Color(0xFFDDE5ED),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            const Text(
              '👨‍⚕️',
              style: TextStyle(fontSize: 46),
            ),
            const SizedBox(height: 5),
            Text(
              _displayKnown(doctorName),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              _tr('$recordCount تۆمار', '$recordCount سجل', '$recordCount records'),
              style: const TextStyle(
                fontSize: 11,
                color: Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    RenmaLanguageScope.watch(context);
    final bool hasAlerts = _patientAllergies.isNotEmpty || _patientChronicDiseases.isNotEmpty || _patientInfectiousDiseases.isNotEmpty;

    return Directionality(
      textDirection: RenmaLanguageScope.read(context).textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F4F6),
          
          appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0.5,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.black87),
            onPressed: () => Navigator.pop(context),
          ),
          title:  Text(
            _tr('پشکنین و ڕاپۆرتە...', 'الفحوصات والتقارير...', 'Tests and reports...'),
            style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 16),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: ElevatedButton.icon(
                onPressed: _showDoctorCodeDialog,
                icon: const Icon(Icons.vpn_key_rounded, size: 14, color: Colors.white),
                label:  Text(_tr('کۆدی پزیشک', 'رمز السماح للطبيب', 'Doctor access code'), style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: appTeal,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
        floatingActionButton: ElevatedButton.icon(
          onPressed: _showAddTestDialog,
          icon: const Icon(Icons.add, color: Colors.white, size: 20),
          label:  Text(_tr('فایلی نوێ', 'ملف جديد', 'New file'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
          style: ElevatedButton.styleFrom(
            backgroundColor: appTeal,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            elevation: 3,
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ==========================================
                  // ١. کارتی زانیاری نەخۆش
                  // ==========================================
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: const [
                        BoxShadow(color: Color(0x06000000), blurRadius: 6, offset: Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: appTeal.withOpacity(0.12),
                          child: const Icon(Icons.person_outline_rounded, color: appTeal, size: 26),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.patientName, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 2),
                              Text(_tr('مۆبایل: ${widget.patientPhone}', 'الهاتف: ${widget.patientPhone}', 'Phone: ${widget.patientPhone}'), style: const TextStyle(color: Colors.black54, fontSize: 12)),
                            ],
                          ),
                        ),

                        // بڕیاردان لەسەر دەسەڵاتی دەستکاری (تەنها دکتۆر دەتوانێت دەستکاری بکات)
                        if (widget.isDoctorUnlocked)
                          ElevatedButton.icon(
                            onPressed: _showDoctorAllergyChronicDialog,
                            icon: const Icon(Icons.edit_note_rounded, size: 16, color: Colors.white),
                            label: Text(
                              hasAlerts ? _tr('تۆماری نەخۆشییەکان لەلایەن دکتۆر', 'تسجيل الأمراض بواسطة الطبيب', 'Disease recording by doctor') : _tr('+ تۆمارکردنی هەستیاری', ' + تسجيل الحساسية', '+ Record allergy'),
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: hasAlerts ? alertRed : appTeal,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(8)),
                            child:  Row(
                              children: [
                                Icon(Icons.lock_outline_rounded, size: 13, color: Colors.black54),
                                SizedBox(width: 4),
                                Text(_tr('تۆمارکراوی پزیشک', 'مسجل بواسطة الطبيب', 'Recorded by doctor'), style: TextStyle(color: Colors.black54, fontSize: 10, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),
                  if (widget.isDoctorUnlocked)
                    RenmaSavedPharmacistsCard(
                      onChanged: _loadPrescriptionRequests,
                    ),

                  // ==========================================
                  // ٢. کارتی هۆشداریی سوور: تایبەت بە پزیشک و نەخۆش بە فۆنتێکی زۆر ڕوون
                  // ==========================================
                  if (hasAlerts)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1F2), // پاشبنەمای سوورباو
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFFDA4AF), width: 2.0),
                        boxShadow: const [
                          BoxShadow(color: Color(0x0FFF0000), blurRadius: 10, offset: Offset(0, 3)),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(color: alertRed.withOpacity(0.15), shape: BoxShape.circle),
                                child: const Icon(Icons.warning_amber_rounded, color: alertRed, size: 26),
                              ),
                              const SizedBox(width: 10),
                               Expanded(
                                child: Text(
                                  _tr('دکتۆری بەڕێز ئاگاداربە! ئەم نەخۆشە ئەم نەخۆشی و هەستیارییانەی هەیە:', 'تنبيه للطبيب: لدى هذا المريض الأمراض والحساسيات التالية:', 'Doctor alert: this patient has the following conditions and allergies:'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: alertRed,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // هەستیاری بە دەرمان و خواردن
                          if (_patientAllergies.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFFDA4AF), width: 1.2),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                   Row(
                                    children: [
                                      Icon(Icons.block_rounded, color: alertRed, size: 16),
                                      SizedBox(width: 6),
                                      Text(
                                        _tr('هەستیارییە مەترسیدارەکان (Allergies):', 'الحساسيات الخطيرة:', 'Serious allergies:'),
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF991B1B)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _patientAllergies.map(_displayKnown).join('  •  '),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFFB91C1C), height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],

                          // نەخۆشییە درێژخایەنەکان
                          if (_patientChronicDiseases.isNotEmpty) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF93C5FD), width: 1.2),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                   Row(
                                    children: [
                                      Icon(Icons.monitor_heart_rounded, color: Color(0xFF1D4ED8), size: 16),
                                      SizedBox(width: 6),
                                      Text(
                                        _tr('نەخۆشییە درێژخایەنەکان (Chronic Diseases):', 'الأمراض المزمنة:', 'Chronic conditions:'),
                                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF1E3A8A)),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    _patientChronicDiseases.map(_displayKnown).join('  •  '),
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E40AF), height: 1.4),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (_patientInfectiousDiseases.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: appTeal),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_tr('نەخۆشییە گوازراوەکان', 'الأمراض المعدية', 'Infectious diseases'),
                                    style: TextStyle(fontWeight: FontWeight.bold, color: appTeal)),
                                  const SizedBox(height: 6),
                                  Text(_patientInfectiousDiseases.join('  •  ')),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                  // قەڵغانی سەلامەتیی دەرمان لەسەر هەموو دەرمانە تۆمارکراوەکانی نەخۆش
                  RenmaDrugSafetyBanner(
                    warnings: RenmaDrugSafetyEngine.evaluate(
                      newMedicationsText: '',
                      existingMedicationsList: _allActivePatientMedications,
                      patientAllergies: _patientAllergies,
                      patientChronicDiseases: _patientChronicDiseases,
                    ),
                  ),

                  // ئامرازە زیرەکەکان: هێڵکاریی فەحسەکان + بیرخەرەوەی دەنگیی دەرمان
                  Row(
                    children: [
                      Expanded(
                        child: _smartToolTile(
                          title: _tr('هێڵکاریی فەحسەکان', 'رسوم الفحوصات', 'Lab Charts'),
                          subtitle: _tr('شەکرە، زەخت، چەوری، غوددە...', 'السكر، الضغط، الكوليسترول...', 'Glucose, BP, Lipids, TSH...'),
                          icon: Icons.show_chart_rounded,
                          accent: const Color(0xFF0E52D9),
                          bg: const Color(0xFFEEF4FF),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => RenmaLabTrendsScreen(
                                patientPhone: widget.patientPhone,
                                patientName: widget.patientName,
                                isDoctorUnlocked: widget.isDoctorUnlocked,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _smartToolTile(
                          title: _tr('بیرخەرەوەی دەرمان', 'تذكير الأدوية', 'Med Reminders'),
                          subtitle: _tr('خشتەی ڕۆژانە + خوێندنەوەی دەنگی', 'الجدول اليومي + قراءة صوتية', 'Daily schedule + voice'),
                          icon: Icons.record_voice_over_rounded,
                          accent: const Color(0xFF079447),
                          bg: const Color(0xFFECFDF3),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => RenmaMedicationReminderScreen(
                                patientPhone: widget.patientPhone,
                                patientName: widget.patientName,
                                suggestedMedications: _allActivePatientMedications,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ==========================================
                  // ٣. ڕێکخستنی نوێی مێژووی پزیشکی (UI تەنها)
                  // ==========================================
                   Text(
                    _tr('ڕێکخستنی مێژووی پزیشکی', 'تنظيم السجل الطبي', 'Organize medical history'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: _medicalDashboardCard(
                          section: 'doctors',
                          title: _tr('دکتۆرەکان', 'الأطباء', 'Doctors'),
                          subtitle: _tr('$_doctorRecordsCount دکتۆر', '$_doctorRecordsCount طبيب', '$_doctorRecordsCount doctors'),
                          icon: Icons.medical_services_rounded,
                          accent: const Color(0xFF1565C0),
                          background: const Color(0xFFEAF3FF),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _medicalDashboardCard(
                          section: 'tests',
                          title: _tr('پشکنین و تاقیگە', 'الفحوصات والمختبر', 'Tests and laboratory'),
                          subtitle: _tr('$_generalTestsCount تۆمار', '$_generalTestsCount سجل', '$_generalTestsCount records'),
                          icon: Icons.science_rounded,
                          accent: const Color(0xFFF57C00),
                          background: const Color(0xFFFFF3E0),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: _medicalDashboardCard(
                          section: 'radiology',
                          title: _tr('تیشک و Radiology', 'الأشعة والتصوير الطبي', 'Radiology and imaging'),
                          subtitle: _tr('$_radiologyRecordsCount تۆمار', '$_radiologyRecordsCount سجل', '$_radiologyRecordsCount records'),
                          icon: Icons.image_rounded,
                          accent: const Color(0xFF00838F),
                          background: const Color(0xFFE0F7FA),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _medicalDashboardCard(
                          section: 'treatment',
                          title: _tr('چارەسەر و دەرمان', 'العلاج والأدوية', 'Treatment and medications'),
                          subtitle: _tr('$_treatmentRecordsCount تۆمار', '$_treatmentRecordsCount سجل', '$_treatmentRecordsCount records'),
                          icon: Icons.medication_rounded,
                          accent: const Color(0xFF6A1B9A),
                          background: const Color(0xFFF3E5F5),
                        ),
                      ),
                    ],
                  ),

                  if (widget.isDoctorUnlocked) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () =>
                            _showStandaloneDoctorWorkDialog(),
                        icon: const Icon(
                          Icons.note_add_rounded,
                          size: 24,
                        ),
                        label:  Padding(
                          padding: EdgeInsets.symmetric(vertical: 13),
                          child: Text(
                            _tr('تۆماری پزیشکی نوێ ـ بێ پێویستی بە فایل', 'سجل طبي جديد — لا يتطلب ملفاً', 'New medical record — no file required'),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: appTeal,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                     Text(
                      _tr('دکتۆر دەتوانێت تەشخیص، چارەسەر، دەرمان و تێبینی خۆی جیا لە هەر فایلێکی پشکنین خەزن بکات.', 'يمكن للطبيب حفظ التشخيص والعلاج والأدوية والملاحظات بشكل مستقل عن ملفات الفحوصات.', 'Doctors can save diagnoses, treatments, medications and notes independently of test files.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                    ),
                  ],

                  if (_recordsSection == 'doctors') ...[
                    const SizedBox(height: 18),
                    Row(
                      children: [
                         Expanded(
                          child: Text(
                            _tr('پسپۆڕییەکان', 'التخصصات', 'Specialties'),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF1565C0),
                            ),
                          ),
                        ),
                        if (_selectedDoctorSpecialty != null ||
                            _selectedDoctorName != null)
                          TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _selectedDoctorSpecialty = null;
                                _selectedDoctorName = null;
                              });
                            },
                            icon: const Icon(
                              Icons.refresh_rounded,
                              size: 18,
                            ),
                            label:  Text(_tr('هەموو', 'الكل', 'All')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _doctorSpecialtyCounts.entries
                          .map(
                            (entry) => _doctorSpecialtyCard(
                              entry.key,
                              entry.value,
                            ),
                          )
                          .toList(),
                    ),
                    if (_selectedDoctorSpecialty != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        _tr('دکتۆرەکانی $_selectedDoctorSpecialty', 'أطباء تخصص $_selectedDoctorSpecialty', 'Doctors in $_selectedDoctorSpecialty'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: appTeal,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: _doctorCountsForSpecialty(
                          _selectedDoctorSpecialty!,
                        ).entries
                            .map(
                              (entry) => _doctorNameCard(
                                entry.key,
                                entry.value,
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    if (_selectedDoctorName != null)
                      _buildSelectedDoctorOwnWork(),
                  ],

                  const SizedBox(height: 16),

                  Row(
                    children: [
                      const Icon(
                        Icons.history_rounded,
                        color: appTeal,
                        size: 22,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          _recordsSection == 'all'
                              ? _tr('هەموو تۆمارەکان', 'جميع السجلات', 'All records')
                              : _recordsSection == 'doctors'
                                  ? (_selectedDoctorName != null
                                      ? _tr('کاری پزیشکی ${_selectedDoctorName!}', 'السجلات الطبية للطبيب ${_selectedDoctorName!}', 'Medical records by ${_selectedDoctorName!}')
                                      : _tr('تۆمارەکانی دکتۆر', 'سجلات الطبيب', 'Doctor records'))
                                  : _recordsSection == 'tests'
                                      ? _tr('پشکنین و تاقیگە', 'الفحوصات والمختبر', 'Tests and laboratory')
                                      : _recordsSection == 'radiology'
                                          ? _tr('تیشک و Radiology', 'الأشعة والتصوير الطبي', 'Radiology and imaging')
                                          : _tr('چارەسەر و دەرمان', 'العلاج والأدوية', 'Treatment and medications'),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (_recordsSection != 'all')
                        TextButton(
                          onPressed: () {
                            setState(() {
                              _recordsSection = 'all';
                              _selectedDoctorSpecialty = null;
                              _selectedDoctorName = null;
                            });
                          },
                          child:  Text(_tr('هەموو مێژوو', 'السجل الكامل', 'Full history')),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // ==========================================
                  // ٤. هەمان لیستی ڕەسەنی فەحسەکان
                  // ==========================================
                  if (_visiblePatientRecords.isEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.all(40),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child:  Center(
                        child: Text(
                          _tr('هیچ پشکنینێک تۆمار نەکراوە.\nکلیک لە دوگمەی (+ فایلی نوێ)ی خوارەوە بکە.', 'لا توجد فحوصات مسجلة.\nاضغط على زر (+ ملف جديد) أدناه.', 'No tests recorded.\nSelect (+ New file) below.'),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.black54, fontSize: 13, height: 1.5),
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _visiblePatientRecords.length,
                      itemBuilder: (context, index) {
                        final test = _visiblePatientRecords[index];
                        final sourceIndex = _sourceIndexForRecord(test);
                        final testTitle = test['title'] ?? 'پشکنین';
                        final testType = test['testType'] ?? 'پشکنینی گشتی';
                        final testDate = test['date'] ?? '';
                        final badgeFileType =
                            (test['file_type'] ?? '').toString().toLowerCase();
                        final badgeFileName =
                            (test['fileName'] ?? test['file_name'] ?? '')
                                .toString()
                                .toLowerCase();
                        final isPdf =
                            test['isPdf'] == true ||
                            test['is_pdf'] == true ||
                            badgeFileType.contains('pdf') ||
                            badgeFileName.endsWith('.pdf');
                        final category =
                            (test['category'] ?? '').toString().trim();
                        final radiologyType =
                            (test['radiology_type'] ?? '').toString().trim();
                        final bodyArea =
                            (test['body_area'] ?? '').toString().trim();
                        final radiologyCenter =
                            (test['radiology_center'] ?? '').toString().trim();
                        final radiologyReport =
                            (test['radiology_report'] ?? '').toString().trim();
                        final isRadiologyRecord =
                            category == 'Radiology' ||
                            testType == 'تۆماری تیشک' ||
                            radiologyType.isNotEmpty;

                        final diag = (test['diagnosis'] ?? '').toString().trim();
                        final treatment = (test['treatment'] ?? '').toString().trim();
                        final treatmentStatus =
                            (test['treatment_status'] ?? 'ongoing').toString();
                        final currentSession =
                            int.tryParse((test['current_session'] ?? 1).toString()) ?? 1;
                        final totalSessions =
                            int.tryParse((test['total_sessions'] ?? 1).toString()) ?? 1;
                        final nextAppointment =
                            (test['next_appointment'] ?? '').toString().trim();
                        final notes = (test['doctorNotes'] ?? '').toString().trim();
                        final meds = (test['medications'] ?? '').toString().trim();
                        final hasDoctorNotes =
                            diag.isNotEmpty ||
                            treatment.isNotEmpty ||
                            notes.isNotEmpty ||
                            meds.isNotEmpty;

                        final recordId = (test['id'] ?? '').toString();
                        final pharmacyRequest =
                            _prescriptionRequestsByRecord[recordId];
                        final pharmacyStatus =
                            (pharmacyRequest?['status'] ?? 'pending').toString();
                        final pharmacyResponse =
                            (pharmacyRequest?['pharmacist_response'] ?? '')
                                .toString()
                                .trim();
                        final alternativeMedication =
                            (pharmacyRequest?['alternative_medication'] ?? '')
                                .toString()
                                .trim();
                        final doctorReviewStatus =
                            (pharmacyRequest?['doctor_review_status'] ?? '')
                                .toString();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x0A000000),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _displayKnown(testTitle.toString()),
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.black87),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          _tr('بەرواری پشکنین: $testDate | جۆر: ${_displayKnown(testType.toString())}', 'تاريخ الفحص: $testDate | النوع: ${_displayKnown(testType.toString())}', 'Test date: $testDate | Type: ${_displayKnown(testType.toString())}'),
                                          style: const TextStyle(fontSize: 11, color: Colors.black54),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE8F5E9),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFA5D6A7)),
                                    ),
                                    child: Text(
                                      isPdf ? 'PDF' : 'IMG',
                                      style: const TextStyle(
                                        color: Color(0xFF2E7D32),
                                        fontWeight: FontWeight.bold,
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (isRadiologyRecord) ...[
                                const SizedBox(height: 10),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF8FF),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFF90CAF9),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                       Row(
                                        children: [
                                          Icon(
                                            Icons.image_rounded,
                                            color: Color(0xFF1565C0),
                                            size: 18,
                                          ),
                                          SizedBox(width: 6),
                                          Text(
                                            _tr('تۆماری تیشک', 'سجل أشعة', 'Radiology record'),
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF1565C0),
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (radiologyType.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          _tr('جۆری تیشک: $radiologyType', 'نوع الأشعة: $radiologyType', 'Imaging type: $radiologyType'),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                      if (bodyArea.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          _tr('شوێنی جەستە: $bodyArea', 'منطقة الجسم: $bodyArea', 'Body area: $bodyArea'),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                      if (radiologyCenter.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          _tr('ناوەندی تیشک: $radiologyCenter', 'مركز الأشعة: $radiologyCenter', 'Imaging center: $radiologyCenter'),
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                      if (radiologyReport.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          _tr('کورتە ڕاپۆرت: $radiologyReport', 'ملخص التقرير: $radiologyReport', 'Report summary: $radiologyReport'),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 12),
                              const Divider(height: 1, color: Color(0xFFECEFF1)),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: sourceIndex >= 0
                                        ? () => _confirmDeleteTest(sourceIndex)
                                        : null,
                                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 22),
                                    tooltip: _tr('سڕینەوە', 'حذف', 'Delete'),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    onPressed: () => _downloadTestFile(test),
                                    icon: const Icon(Icons.download_rounded, color: appTeal, size: 20),
                                    tooltip: _tr('داونلۆد', 'تنزيل', 'Download'),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => _openAndUnlockTestFile(test),
                                    borderRadius: BorderRadius.circular(8),
                                    child:  Padding(
                                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      child: Row(
                                        children: [
                                          Icon(Icons.visibility_outlined, size: 18, color: Colors.black87),
                                          SizedBox(width: 6),
                                          Text(
                                            _tr('بینین', 'عرض', 'View'),
                                            style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold, fontSize: 13),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (widget.isDoctorUnlocked) ...[
                                const Divider(height: 1),
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      hasDoctorNotes ? _tr('تێبینی پزیشک هەیە ✓', 'توجد ملاحظات للطبيب ✓', 'Doctor notes available ✓') : _tr('تێبینی پزیشک نییە', 'لا توجد ملاحظات للطبيب', 'No doctor notes'),
                                      style: TextStyle(fontSize: 11, color: hasDoctorNotes ? Colors.green.shade800 : Colors.black45, fontWeight: FontWeight.bold),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => _showDoctorNoteDialog(test),
                                      icon: const Icon(Icons.edit_note_rounded, size: 16, color: appTeal),
                                      label: Text(
                                        hasDoctorNotes
                                            ? _tr('دەستکاریکردنی چارەسەر', 'تعديل العلاج', 'Edit treatment')
                                            : _tr('تەشخیص و پلانی چارەسەر', 'التشخيص وخطة العلاج', 'Diagnosis and treatment plan'),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: appTeal,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (meds.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  SizedBox(
                                    width: double.infinity,
                                    child: OutlinedButton.icon(
                                      onPressed: pharmacyRequest != null &&
                                              pharmacyStatus == 'pending'
                                          ? null
                                          : () => _sendPrescriptionToPharmacy(test),
                                      icon: const Icon(
                                        Icons.local_pharmacy_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        pharmacyRequest != null &&
                                                pharmacyStatus == 'pending'
                                            ? _tr('چاوەڕێی وەڵامی دەرمانساز...', 'بانتظار رد الصيدلي...', 'Awaiting pharmacist response...')
                                            : _tr('ناردنی ڕاچێتە بۆ دەرمانساز', 'إرسال الوصفة إلى الصيدلي', 'Send prescription to pharmacist'),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF6A1B9A),
                                        side: const BorderSide(
                                          color: Color(0xFFAB47BC),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                              if (widget.isDoctorUnlocked &&
                                  pharmacyRequest != null) ...[
                                const SizedBox(height: 8),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF7F0FA),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: const Color(0xFFCE93D8),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(
                                            Icons.local_pharmacy_rounded,
                                            color: Color(0xFF6A1B9A),
                                            size: 18,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              _pharmacyStatusText(
                                                pharmacyStatus,
                                              ),
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFF6A1B9A),
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                                            onPressed:
                                                _loadPrescriptionRequests,
                                            icon: const Icon(
                                              Icons.refresh_rounded,
                                              size: 18,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (pharmacyResponse.isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        Text(
                                          _tr('وەڵامی دەرمانساز: $pharmacyResponse', 'رد الصيدلي: $pharmacyResponse', 'Pharmacist response: $pharmacyResponse'),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            height: 1.4,
                                          ),
                                        ),
                                      ],
                                      if (alternativeMedication.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          _tr('دەرمانی بەدیل: $alternativeMedication', 'الدواء البديل: $alternativeMedication', 'Alternative medication: $alternativeMedication'),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF4527A0),
                                          ),
                                        ),
                                      ],
                                      if (pharmacyStatus == 'alternative' &&
                                          doctorReviewStatus == 'pending') ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                onPressed: () =>
                                                    _reviewPharmacyAlternative(
                                                  pharmacyRequest!,
                                                  'approved',
                                                ),
                                                icon: const Icon(
                                                  Icons.check_rounded,
                                                  size: 16,
                                                ),
                                                label:
                                                     Text(_tr('پەسەندکردن', 'قبول', 'Approve')),
                                                style:
                                                    ElevatedButton.styleFrom(
                                                  backgroundColor:
                                                      Colors.green.shade700,
                                                  foregroundColor:
                                                      Colors.white,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: () =>
                                                    _reviewPharmacyAlternative(
                                                  pharmacyRequest!,
                                                  'rejected',
                                                ),
                                                icon: const Icon(
                                                  Icons.close_rounded,
                                                  size: 16,
                                                ),
                                                label:  Text(_tr('ڕەتکردنەوە', 'رفض', 'Reject')),
                                                style:
                                                    OutlinedButton.styleFrom(
                                                  foregroundColor: Colors.red,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      if (doctorReviewStatus == 'approved')
                                         Padding(
                                          padding: EdgeInsets.only(top: 6),
                                          child: Text(
                                            _tr('دکتۆر دەرمانی بەدیل پەسەند کردووە ✓', 'وافق الطبيب على الدواء البديل ✓', 'Doctor approved the alternative medication ✓'),
                                            style: TextStyle(
                                              color: Colors.green,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                      if (doctorReviewStatus == 'rejected')
                                         Padding(
                                          padding: EdgeInsets.only(top: 6),
                                          child: Text(
                                            _tr('دکتۆر دەرمانی بەدیل ڕەتکردووەتەوە.', 'رفض الطبيب الدواء البديل.', 'Doctor rejected the alternative medication.'),
                                            style: TextStyle(
                                              color: Colors.red,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                              if (hasDoctorNotes) ...[
                                const SizedBox(height: 6),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: lightTealBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: appTeal.withOpacity(0.3)),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (diag.isNotEmpty) ...[
                                        Text(
                                          _tr('دەستنیشانکردن: $diag', 'التشخيص: $diag', 'Diagnosis: $diag'),
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: appTeal, height: 1.3),
                                        ),
                                        const SizedBox(height: 4),
                                      ],
                                      if (treatment.isNotEmpty) ...[
                                        Text(
                                          _tr('چارەسەر: $treatment', 'العلاج: $treatment', 'Treatment: $treatment'),
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black87,
                                            height: 1.4,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                      ],
                                      Text(
                                        treatmentStatus == 'completed'
                                            ? _tr('دۆخ: تەواوبووە ✓', 'الحالة: مكتمل ✓', 'Status: completed ✓')
                                            : _tr('دۆخ: بەردەوامە', 'الحالة: مستمر', 'Status: ongoing'),
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.bold,
                                          color: treatmentStatus == 'completed'
                                              ? Colors.green.shade800
                                              : Colors.orange.shade800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        _tr('جەلەسە: $currentSession لە $totalSessions', 'الجلسة: $currentSession من $totalSessions', 'Session: $currentSession of $totalSessions'),
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      if (nextAppointment.isNotEmpty &&
                                          treatmentStatus != 'completed') ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          _tr('موعیدی داهاتوو: $nextAppointment', 'الموعد القادم: $nextAppointment', 'Next appointment: $nextAppointment'),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: appTeal,
                                          ),
                                        ),
                                      ],
                                      if (notes.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          _tr('تێبینی: $notes', 'ملاحظات: $notes', 'Notes: $notes'),
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87, height: 1.4),
                                        ),
                                        const SizedBox(height: 4),
                                      ],
                                      if (meds.isNotEmpty)
                                        Text(
                                          _tr('دەرمانەکان: $meds', 'الأدوية: $meds', 'Medications: $meds'),
                                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20), height: 1.4),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  RenmaPatientArchiveCard(patientPhone: widget.patientPhone, patientName: widget.patientName),
                  const SizedBox(height: 70),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}




