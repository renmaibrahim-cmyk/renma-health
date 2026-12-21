// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:convert';
import 'dart:html' as html;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

class RenmaSavedPharmacist {
  const RenmaSavedPharmacist({
    required this.pharmacistId,
    required this.name,
    required this.code,
    this.city = '',
    this.district = '',
    this.address = '',
  });

  final String pharmacistId;
  final String name;
  final String code;
  final String city;
  final String district;
  final String address;

  Map<String, dynamic> toMap() => <String, dynamic>{
        'pharmacist_id': pharmacistId,
        'pharmacist_name': name,
        'pharmacist_code': code,
        'city': city,
        'district': district,
        'clinic_address': address,
      };

  factory RenmaSavedPharmacist.fromMap(Map<String, dynamic> map) =>
      RenmaSavedPharmacist(
        pharmacistId: (map['pharmacist_id'] ?? '').toString().trim(),
        name: (map['pharmacist_name'] ?? '').toString().trim(),
        code: (map['pharmacist_code'] ?? '').toString().trim(),
        city: (map['city'] ?? '').toString().trim(),
        district: (map['district'] ?? '').toString().trim(),
        address: (map['clinic_address'] ?? '').toString().trim(),
      );
}

class RenmaSavedPharmacistsService {
  static String _storageKey(String doctorUserId) =>
      'renma_saved_pharmacists_$doctorUserId';

  static String _autoKey(String doctorUserId) =>
      'renma_auto_pharmacist_id_$doctorUserId';

  static final Map<String, List<RenmaSavedPharmacist>> _memList =
      <String, List<RenmaSavedPharmacist>>{};
  static final Map<String, String?> _memAutoId = <String, String?>{};

  static String normalizeCode(String input) {
    var code = input.trim().toUpperCase().replaceAll(' ', '');
    if (RegExp(r'^\d{4,6}$').hasMatch(code)) {
      code = 'PH-$code';
    } else if (RegExp(r'^PH\d{4,6}$').hasMatch(code)) {
      code = 'PH-${code.substring(2)}';
    }
    return code;
  }

  static List<RenmaSavedPharmacist> loadSaved(String doctorUserId) {
    if (doctorUserId.isEmpty) return const <RenmaSavedPharmacist>[];
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_storageKey(doctorUserId)];
        if (raw != null && raw.isNotEmpty) {
          final list = (jsonDecode(raw) as List)
              .whereType()
              .map((e) =>
                  RenmaSavedPharmacist.fromMap(Map<String, dynamic>.from(e)))
              .where((p) => p.pharmacistId.isNotEmpty && p.code.isNotEmpty)
              .toList();
          _memList[doctorUserId] = list;
          return list;
        }
      } catch (_) {}
    }
    return List<RenmaSavedPharmacist>.from(
      _memList[doctorUserId] ?? const <RenmaSavedPharmacist>[],
    );
  }

  static void saveList(
    String doctorUserId,
    List<RenmaSavedPharmacist> list,
  ) {
    if (doctorUserId.isEmpty) return;
    _memList[doctorUserId] = List<RenmaSavedPharmacist>.from(list);
    if (kIsWeb) {
      try {
        html.window.localStorage[_storageKey(doctorUserId)] = jsonEncode(
          list.map((e) => e.toMap()).toList(growable: false),
        );
      } catch (_) {}
    }
  }

  static String? loadAutoPharmacistId(String doctorUserId) {
    if (doctorUserId.isEmpty) return null;
    if (kIsWeb) {
      try {
        final raw = html.window.localStorage[_autoKey(doctorUserId)];
        if (raw != null && raw.trim().isNotEmpty) {
          _memAutoId[doctorUserId] = raw.trim();
          return raw.trim();
        }
      } catch (_) {}
    }
    return _memAutoId[doctorUserId];
  }

  static void setAutoPharmacistId(String doctorUserId, String? pharmacistId) {
    if (doctorUserId.isEmpty) return;
    final clean = (pharmacistId ?? '').trim();
    _memAutoId[doctorUserId] = clean.isEmpty ? null : clean;
    if (kIsWeb) {
      try {
        if (clean.isEmpty) {
          html.window.localStorage.remove(_autoKey(doctorUserId));
        } else {
          html.window.localStorage[_autoKey(doctorUserId)] = clean;
        }
      } catch (_) {}
    }
  }

  static RenmaSavedPharmacist? getActiveAutoPharmacist(String doctorUserId) {
    final autoId = loadAutoPharmacistId(doctorUserId);
    if (autoId == null || autoId.isEmpty) return null;
    for (final p in loadSaved(doctorUserId)) {
      if (p.pharmacistId == autoId) return p;
    }
    return null;
  }

  /// Automatically sends the prescription to the active Auto pharmacist
  /// if Auto mode is enabled and [medications] is non-empty.
  /// Returns the pharmacist name if sent, or null if skipped.
  static Future<String?> autoSendIfEnabled({
    required SupabaseClient client,
    required String recordId,
    required String patientPhone,
    required String patientName,
    required String doctorName,
    required String doctorSpecialty,
    required String medications,
  }) async {
    final cleanMeds = medications.trim();
    final user = client.auth.currentUser;
    if (user == null || cleanMeds.isEmpty || recordId.trim().isEmpty) {
      return null;
    }

    final autoPharmacist = getActiveAutoPharmacist(user.id);
    if (autoPharmacist == null) return null;

    final existing = await client
        .from('prescription_requests')
        .select('id, pharmacist_id, status')
        .eq('patient_record_id', recordId.trim())
        .eq('pharmacist_id', autoPharmacist.pharmacistId)
        .eq('status', 'pending')
        .limit(1);

    if (existing.isNotEmpty) {
      await client
          .from('prescription_requests')
          .update(<String, dynamic>{
            'medications': cleanMeds,
          })
          .eq('id', existing.first['id']);
      return '${autoPharmacist.name} (${autoPharmacist.code})';
    }

    await client.from('prescription_requests').insert(<String, dynamic>{
      'patient_record_id': recordId.trim(),
      'patient_phone': patientPhone.trim(),
      'patient_name': patientName.trim(),
      'doctor_id': user.id,
      'doctor_name': doctorName.trim(),
      'doctor_specialty': doctorSpecialty.trim(),
      'medications': cleanMeds,
      'pharmacist_id': autoPharmacist.pharmacistId,
      'pharmacist_name': autoPharmacist.name,
      'pharmacist_code': autoPharmacist.code,
      'status': 'pending',
      'doctor_review_status': 'pending',
    });

    return '${autoPharmacist.name} (${autoPharmacist.code})';
  }
}

class RenmaSavedPharmacistsCard extends StatefulWidget {
  const RenmaSavedPharmacistsCard({
    super.key,
    this.onChanged,
  });

  final VoidCallback? onChanged;

  @override
  State<RenmaSavedPharmacistsCard> createState() =>
      _RenmaSavedPharmacistsCardState();
}

class _RenmaSavedPharmacistsCardState extends State<RenmaSavedPharmacistsCard> {
  static const Color _purple = Color(0xFF6A1B9A);
  static const Color _green = Color(0xFF079447);

  List<RenmaSavedPharmacist> _saved = const <RenmaSavedPharmacist>[];
  String? _autoPharmacistId;
  bool _searching = false;

  String get _doctorUserId =>
      Supabase.instance.client.auth.currentUser?.id ?? '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    final uid = _doctorUserId;
    if (uid.isEmpty) return;
    setState(() {
      _saved = RenmaSavedPharmacistsService.loadSaved(uid);
      _autoPharmacistId =
          RenmaSavedPharmacistsService.loadAutoPharmacistId(uid);
    });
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

  Future<void> _addPharmacistByCode() async {
    final controller = TextEditingController(text: 'PH-');
    final code = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => Directionality(
        textDirection: RenmaLanguageScope.read(context).textDirection,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Row(
            children: <Widget>[
              const Icon(Icons.local_pharmacy_rounded, color: _purple),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    'خەزنکردنی کۆدی دەرمانساز',
                    'حفظ رمز الصيدلي',
                    'Save Pharmacist Code',
                  ),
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
              labelText: _tr(
                'کۆدی دەرمانساز (نموونە: PH-2994)',
                'رمز الصيدلي (مثال: PH-2994)',
                'Pharmacist code (e.g. PH-2994)',
              ),
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.badge_outlined),
            ),
            onSubmitted: (val) {
              final norm = RenmaSavedPharmacistsService.normalizeCode(val);
              if (norm.isNotEmpty) Navigator.of(dialogCtx).pop(norm);
            },
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final norm =
                    RenmaSavedPharmacistsService.normalizeCode(controller.text);
                if (!RegExp(r'^PH-\d{4,6}$').hasMatch(norm)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _tr(
                          'کۆدەکە دەبێت بەم شێوەیە بێت: PH-1234',
                          'يجب أن يكون الرمز بهذا الشكل: PH-1234',
                          'Use format: PH-1234',
                        ),
                      ),
                      backgroundColor: Colors.orange,
                    ),
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(norm);
              },
              icon: const Icon(Icons.search_rounded),
              label: Text(_tr('دۆزینەوە و خەزنکردن', 'بحث وحفظ', 'Find & Save')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();

    if (code == null || code.isEmpty || !mounted) return;
    setState(() => _searching = true);

    try {
      final response = await Supabase.instance.client.rpc(
        'find_pharmacist_by_code',
        params: <String, dynamic>{'p_code': code},
      );

      if (!mounted) return;
      if (response is! List || response.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr(
                'هیچ دەرمانسازێک بە کۆدی $code نەدۆزرایەوە.',
                'لم يتم العثور على صيدلي بالرمز $code.',
                'No pharmacist found with code $code.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      final row = Map<String, dynamic>.from(response.first as Map);
      final entry = RenmaSavedPharmacist.fromMap(row);
      if (entry.pharmacistId.isEmpty) return;

      final uid = _doctorUserId;
      final nextList = List<RenmaSavedPharmacist>.from(_saved)
        ..removeWhere((p) => p.pharmacistId == entry.pharmacistId)
        ..insert(0, entry);

      RenmaSavedPharmacistsService.saveList(uid, nextList);
      setState(() => _saved = nextList);
      widget.onChanged?.call();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'دەرمانساز ${entry.name} (${entry.code}) خەزن کرا ✓',
              'تم حفظ الصيدلي ${entry.name} (${entry.code}) ✓',
              'Saved pharmacist ${entry.name} (${entry.code}) ✓',
            ),
          ),
          backgroundColor: _green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'کێشە لە دۆزینەوەی دەرمانساز:\n$e',
              'تعذر العثور على الصيدلي:\n$e',
              'Error finding pharmacist:\n$e',
            ),
          ),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _toggleAuto(RenmaSavedPharmacist p, bool enabled) {
    final uid = _doctorUserId;
    final nextId = enabled ? p.pharmacistId : null;
    RenmaSavedPharmacistsService.setAutoPharmacistId(uid, nextId);
    setState(() => _autoPharmacistId = nextId);
    widget.onChanged?.call();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? _tr(
                  'ئۆتۆ چالاک کرا بۆ ${p.name} (${p.code}) — هەر دەرمانێک بنووسیت ڕاستەوخۆ دەچێتە لای ✓',
                  'تم تفعيل الإرسال التلقائي إلى ${p.name} (${p.code}) ✓',
                  'Auto-send enabled for ${p.name} (${p.code}) ✓',
                )
              : _tr(
                  'ناردنی ئۆتۆ ناچالاک کرا.',
                  'تم إيقاف الإرسال التلقائي.',
                  'Auto-send turned off.',
                ),
        ),
        backgroundColor: enabled ? _green : Colors.blueGrey,
      ),
    );
  }

  void _removePharmacist(RenmaSavedPharmacist p) {
    final uid = _doctorUserId;
    final nextList = List<RenmaSavedPharmacist>.from(_saved)
      ..removeWhere((item) => item.pharmacistId == p.pharmacistId);
    RenmaSavedPharmacistsService.saveList(uid, nextList);

    if (_autoPharmacistId == p.pharmacistId) {
      RenmaSavedPharmacistsService.setAutoPharmacistId(uid, null);
      _autoPharmacistId = null;
    }

    setState(() => _saved = nextList);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _autoPharmacistId != null
              ? _green.withValues(alpha: 0.6)
              : const Color(0xFFD8C6E8),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.local_pharmacy_rounded, color: _purple, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    'دەرمانسازە خەزنکراوەکان (ناردنی ئۆتۆ)',
                    'الصيادلة المحفوظون (إرسال تلقائي)',
                    'Saved Pharmacists (Auto-Send)',
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: _purple,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _searching ? null : _addPharmacistByCode,
                icon: _searching
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_rounded, size: 17),
                label: Text(
                  _tr('+ کۆدی دەرمانساز', '+ رمز صيدلي', '+ Add Code'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _purple,
                  side: const BorderSide(color: _purple),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
          if (_saved.isEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _tr(
                'کۆدی دەرمانساز (PH-XXXX) خەزن بکە و دوگمەی «ئۆتۆ» دابگرە تا هەر دەرمانێک بۆ نەخۆش نووسیت ڕاستەوخۆ بچێتە لای دەرمانساز.',
                'احفظ رمز الصيدلي (PH-XXXX) وفعّل زر «تلقائي» لإرسال الأدوية مباشرة إلى الصيدلي عند الحفظ.',
                'Save a pharmacist code (PH-XXXX) and turn on Auto to send medications directly when saved.',
              ),
              style: const TextStyle(
                fontSize: 11.5,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
          ] else ...<Widget>[
            const SizedBox(height: 10),
            ..._saved.map((p) {
              final isAuto = _autoPharmacistId == p.pharmacistId;
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isAuto
                      ? const Color(0xFFE8F8EE)
                      : const Color(0xFFF8F6FB),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isAuto
                        ? _green.withValues(alpha: 0.5)
                        : const Color(0xFFE2D8EC),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            p.name.isEmpty ? p.code : p.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            p.code,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: _purple,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          _tr('ئۆتۆ', 'تلقائي', 'Auto'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isAuto ? _green : Colors.black54,
                          ),
                        ),
                        Switch(
                          value: isAuto,
                          activeThumbColor: _green,
                          onChanged: (val) => _toggleAuto(p, val),
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: _tr('سڕینەوە', 'حذف', 'Remove'),
                      onPressed: () => _removePharmacist(p),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: Colors.redAccent,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}