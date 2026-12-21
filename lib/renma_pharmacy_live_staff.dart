import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

enum _StaffFilter {
  all,
  pharmacists,
  otherStaff,
  delegated,
}

String _tr(RenmaAppLanguage lang, String ku, String ar, String en) {
  switch (lang) {
    case RenmaAppLanguage.ku:
      return ku;
    case RenmaAppLanguage.ar:
      return ar;
    case RenmaAppLanguage.en:
      return en;
  }
}

class RenmaPharmacyLiveStaff extends StatefulWidget {
  const RenmaPharmacyLiveStaff({
    super.key,
    this.initialPharmacyId,
    this.onOpenFinance,
  });

  final String? initialPharmacyId;
  final VoidCallback? onOpenFinance;

  @override
  State<RenmaPharmacyLiveStaff> createState() => _RenmaPharmacyLiveStaffState();
}

class _RenmaPharmacyLiveStaffState extends State<RenmaPharmacyLiveStaff> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _purple = Color(0xFF7C3AED);
  static const Color _gold = Color(0xFFB57600);
  static const Color _red = Color(0xFFD92D20);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF66758F);
  static const Color _border = Color(0xFFDDE6F2);
  static const String _bucket = 'renma-pharmacy-profile';

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();

  bool _loading = true;
  bool _hasLoadedOnce = false;
  bool _refreshing = false;
  bool _saving = false;
  String? _error;

  String? _pharmacyId;
  String _pharmacyName = '';
  String _currentStaffId = '';
  String _actorRole = '';
  bool _isOwner = false;
  bool _canEdit = false;

  String? _delegatedStaffId;
  String _delegatedStaffName = '';
  DateTime? _delegationExpiresAt;

  List<_StaffMember> _members = const <_StaffMember>[];
  _StaffFilter _filter = _StaffFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  RenmaAppLanguage _langOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<RenmaLanguageScope>()
            ?.notifier
            ?.language ??
        RenmaAppLanguage.ku;
  }

  RenmaAppLanguage _readLang() {
    if (!mounted) return RenmaAppLanguage.ku;
    final element =
        context.getElementForInheritedWidgetOfExactType<RenmaLanguageScope>();
    final scope = element?.widget as RenmaLanguageScope?;
    return scope?.notifier?.language ?? RenmaAppLanguage.ku;
  }

  List<Map<String, dynamic>> _rows(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  DateTime? _parseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final dateOnly = DateTime(parsed.year, parsed.month, parsed.day);
    return _dateOnly(dateOnly) == trimmed ? dateOnly : null;
  }

  String _dateOnly(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  String _dateTimeText(DateTime? value) {
    if (value == null) return '—';
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<dynamic> _safeRpc(
    String fn, {
    Map<String, dynamic>? params,
  }) async {
    try {
      return await _client.rpc(fn, params: params);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    final lang = _readLang();
    final showFullSpinner = !silent || !_hasLoadedOnce;

    setState(() {
      if (showFullSpinner) {
        _loading = true;
        _error = null;
      } else {
        _refreshing = true;
      }
    });

    try {
      var pharmacyId = (_pharmacyId ?? widget.initialPharmacyId ?? '').trim();
      var pharmacyName = _pharmacyName;
      var currentStaffId = _currentStaffId;
      var currentStaffName = '';
      var actorRole = _actorRole;

      if (pharmacyId.isEmpty) {
        var contexts = _rows(await _safeRpc('renma_pharmacy_pos_context_v1'));
        if (contexts.isEmpty) {
          contexts = _rows(await _safeRpc('renma_pharmacy_profit_context_v1'));
        }

        if (contexts.isEmpty) {
          throw StateError(
            _tr(
              lang,
              'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
              'لم يتم العثور على صيدلية نشطة.',
              'No active pharmacy found.',
            ),
          );
        }

        final first = contexts.first;
        pharmacyId = (first['pharmacy_id'] ?? '').toString().trim();
        pharmacyName = (first['pharmacy_name'] ?? '').toString().trim();
        currentStaffId = (first['staff_id'] ?? '').toString().trim();
        currentStaffName = (first['staff_name'] ?? '').toString().trim();
        actorRole = (first['staff_role'] ?? '').toString().trim();
      }

      if (pharmacyId.isEmpty) {
        throw StateError('pharmacy_id is empty.');
      }

      final parallel = await Future.wait<dynamic>(<Future<dynamic>>[
        _safeRpc(
          'renma_pharmacy_profile_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        ),
        _safeRpc(
          'renma_pharmacy_profit_access_status_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        ),
        _safeRpc(
          'renma_pharmacy_profit_delegate_candidates_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        ),
        if (currentStaffId.isEmpty)
          _safeRpc('renma_pharmacy_pos_context_v1')
        else
          Future<dynamic>.value(null),
      ]);

      final ctxRows = _rows(parallel[3]);
      if (ctxRows.isNotEmpty) {
        final first = ctxRows.first;
        if (currentStaffId.isEmpty) {
          currentStaffId = (first['staff_id'] ?? '').toString().trim();
        }
        currentStaffName = (first['staff_name'] ?? '').toString().trim();
        if (pharmacyName.isEmpty) {
          pharmacyName = (first['pharmacy_name'] ?? '').toString().trim();
        }
        if (actorRole.isEmpty) {
          actorRole = (first['staff_role'] ?? '').toString().trim();
        }
      }

      bool canEdit = false;
      final merged = <String, _StaffMember>{};

      if (currentStaffId.isNotEmpty) {
        merged[currentStaffId] = _StaffMember(
          staffId: currentStaffId,
          name: currentStaffName.isEmpty ? 'Staff' : currentStaffName,
          role: actorRole,
          isPharmacistProfile: false,
        );
      }

      // 1. Parse pharmacy profile & pharmacists credentials
      final profileRaw = parallel[0];
      if (profileRaw is Map) {
        final data = Map<String, dynamic>.from(profileRaw);
        canEdit = data['can_edit'] == true;
        final profileRole = (data['actor_role'] ?? '').toString().trim();
        if (profileRole.isNotEmpty) actorRole = profileRole;
        final profileName = (data['name'] ?? '').toString().trim();
        if (profileName.isNotEmpty) pharmacyName = profileName;

        final pharmacistsRaw = data['pharmacists'];
        if (pharmacistsRaw is List) {
          for (final item in pharmacistsRaw.whereType<Map>()) {
            final map = Map<String, dynamic>.from(item);
            final staffId = (map['staff_id'] ?? '').toString().trim();
            if (staffId.isEmpty) continue;

            final yearsRaw = map['service_years'];
            final years = yearsRaw is num
                ? yearsRaw.toInt()
                : int.tryParse(yearsRaw?.toString() ?? '');
            final existing = merged[staffId];

            merged[staffId] = _StaffMember(
              staffId: staffId,
              name: (map['name'] ?? existing?.name ?? '').toString().trim(),
              role: (existing?.role.isNotEmpty ?? false)
                  ? existing!.role
                  : 'pharmacist',
              specialty: (map['specialty'] ?? '').toString().trim(),
              specialty2: (map['specialty2'] ?? '').toString().trim(),
              serviceStartDate: map['service_start_date']?.toString().trim(),
              serviceYears: years,
              degreeTitle: map['degree_title']?.toString().trim(),
              certificatePath: map['certificate_path']?.toString().trim(),
              isPharmacistProfile: true,
            );
          }
        }
      }

      // 2. Parse profit access delegation status & staff candidates (owner)
      bool isOwner = actorRole.toLowerCase() == 'owner';
      String? delegatedStaffId;
      String delegatedStaffName = '';
      DateTime? delegationExpiresAt;

      final statusRows = _rows(parallel[1]);
      if (statusRows.isNotEmpty) {
        final status = statusRows.first;
        isOwner = status['is_owner'] == true || isOwner;
        if (status['delegated'] == true) {
          final dId = status['delegated_staff_id']?.toString().trim();
          delegatedStaffId = (dId == null || dId.isEmpty) ? null : dId;
          delegatedStaffName =
              (status['delegated_staff_name'] ?? '').toString().trim();
          final expRaw = status['expires_at']?.toString().trim();
          if (expRaw != null && expRaw.isNotEmpty) {
            delegationExpiresAt = DateTime.tryParse(expRaw);
          }
        }
      }

      if (isOwner) {
        for (final row in _rows(parallel[2])) {
          final staffId = (row['staff_id'] ?? '').toString().trim();
          if (staffId.isEmpty) continue;
          final fullName = (row['full_name'] ?? '').toString().trim();
          final role = (row['staff_role'] ?? '').toString().trim();

          final existing = merged[staffId];
          if (existing == null) {
            merged[staffId] = _StaffMember(
              staffId: staffId,
              name: fullName.isEmpty ? 'Staff' : fullName,
              role: role,
              isPharmacistProfile: false,
            );
          } else {
            merged[staffId] = existing.copyWith(
              name: fullName.isNotEmpty ? fullName : existing.name,
              role: role.isNotEmpty ? role : existing.role,
            );
          }
        }
      }

      final members = merged.values.toList();
      members.sort((a, b) {
        final aOwner = a.role.toLowerCase() == 'owner' ? 0 : 1;
        final bOwner = b.role.toLowerCase() == 'owner' ? 0 : 1;
        if (aOwner != bOwner) return aOwner.compareTo(bOwner);
        if (a.isPharmacistProfile != b.isPharmacistProfile) {
          return a.isPharmacistProfile ? -1 : 1;
        }
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });

      if (!mounted) return;
      setState(() {
        _pharmacyId = pharmacyId;
        _pharmacyName = pharmacyName;
        _currentStaffId = currentStaffId;
        _actorRole = actorRole;
        _isOwner = isOwner;
        _canEdit = canEdit;
        _delegatedStaffId = delegatedStaffId;
        _delegatedStaffName = delegatedStaffName;
        _delegationExpiresAt = delegationExpiresAt;
        _members = members;
        _hasLoadedOnce = true;
        _loading = false;
        _refreshing = false;
      });
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _loading = false;
        _refreshing = false;
        _error =
            '${_tr(currentLang, 'نەتوانرا لیستی ستاف باربکرێت', 'تعذر تحميل قائمة الموظفين', 'Could not load staff list')}: $error';
      });
    }
  }

  List<_StaffMember> get _visibleMembers {
    final q = _search.text.trim().toLowerCase();

    return _members.where((member) {
      if (q.isNotEmpty) {
        final hay =
            '${member.name} ${member.role} ${member.specialty} ${member.specialty2} ${member.degreeTitle ?? ''}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }

      switch (_filter) {
        case _StaffFilter.all:
          return true;
        case _StaffFilter.pharmacists:
          return member.isPharmacist;
        case _StaffFilter.otherStaff:
          return !member.isPharmacist;
        case _StaffFilter.delegated:
          return _isMemberDelegated(member);
      }
    }).toList(growable: false);
  }

  bool _isMemberDelegated(_StaffMember member) {
    if (_delegatedStaffId != null && _delegatedStaffId == member.staffId) {
      return true;
    }
    if (_delegatedStaffName.isNotEmpty &&
        member.name.toLowerCase() == _delegatedStaffName.toLowerCase()) {
      return true;
    }
    return false;
  }

  String _roleLabel(String rawRole, RenmaAppLanguage lang) {
    switch (rawRole.trim().toLowerCase()) {
      case 'owner':
        return _tr(lang, 'خاوەن', 'المالك', 'Owner');
      case 'pharmacist':
        return _tr(lang, 'دەرمانساز', 'صيدلي', 'Pharmacist');
      case 'manager':
        return _tr(lang, 'بەڕێوەبەر', 'مدير', 'Manager');
      case 'cashier':
        return _tr(lang, 'کاشێر', 'كاشير', 'Cashier');
      case 'assistant':
        return _tr(lang, 'یاریدەدەر', 'مساعد', 'Assistant');
      case 'staff':
      case 'member':
      case '':
        return _tr(lang, 'ستاف', 'موظف', 'Staff');
      default:
        return rawRole;
    }
  }

  Color _roleColor(String rawRole) {
    switch (rawRole.trim().toLowerCase()) {
      case 'owner':
        return _navy;
      case 'pharmacist':
        return _blue;
      case 'manager':
        return _purple;
      case 'cashier':
        return _green;
      default:
        return _gold;
    }
  }

  String _contentTypeFor(String extension) {
    switch (extension.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }

  Future<String?> _uploadCertificate(String staffId) async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null) return null;
    final lang = _readLang();

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['jpg', 'jpeg', 'png', 'webp', 'pdf'],
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw StateError(
        _tr(
          lang,
          'نەتوانرا ناوەڕۆکی فایل بخوێندرێتەوە.',
          'تعذر قراءة محتوى الملف.',
          'Could not read file contents.',
        ),
      );
    }

    final objectPath = '$pharmacyId/pharmacists/$staffId/certificate';
    final extension = (file.extension ?? '').toLowerCase();
    await _client.storage.from(_bucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _contentTypeFor(extension),
          ),
        );
    return objectPath;
  }

  Future<void> _editPharmacist(_StaffMember member) async {
    if (!_canEdit || !member.isPharmacistProfile || _saving) return;
    final lang = _readLang();

    final startDate = TextEditingController(
      text: member.serviceStartDate ?? '',
    );
    final degree = TextEditingController(
      text: member.degreeTitle ?? '',
    );
    String? certificatePath = member.certificatePath;
    bool uploading = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(
            '${_tr(lang, 'زانیاری دەرمانساز', 'بيانات الصيدلي', 'Pharmacist Info')} — ${member.name}',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: startDate,
                    keyboardType: TextInputType.datetime,
                    decoration: InputDecoration(
                      labelText: _tr(
                        lang,
                        'دەستپێکی خزمەت — YYYY-MM-DD',
                        'تاريخ بدء الخدمة — YYYY-MM-DD',
                        'Service Start Date — YYYY-MM-DD',
                      ),
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _tr(
                          lang,
                          'هەڵبژاردنی بەروار',
                          'اختيار التاريخ',
                          'Pick date',
                        ),
                        onPressed: uploading
                            ? null
                            : () async {
                                final now = DateTime.now();
                                final today =
                                    DateTime(now.year, now.month, now.day);
                                final minDate = DateTime(1950, 1, 1);
                                final parsed =
                                    _parseStrictDate(startDate.text);
                                final initial = (parsed != null &&
                                        !parsed.isBefore(minDate) &&
                                        !parsed.isAfter(today))
                                    ? parsed
                                    : today;

                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: initial,
                                  firstDate: minDate,
                                  lastDate: today,
                                );
                                if (picked != null && context.mounted) {
                                  setLocal(() {
                                    startDate.text = _dateOnly(picked);
                                  });
                                }
                              },
                        icon: const Icon(
                          Icons.calendar_today_rounded,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: degree,
                    decoration: InputDecoration(
                      labelText: _tr(
                        lang,
                        'بڕوانامە / پلەی زانستی',
                        'الشهادة / الدرجة العلمية',
                        'Degree / Academic Title',
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: uploading
                        ? null
                        : () async {
                            setLocal(() => uploading = true);
                            try {
                              final path =
                                  await _uploadCertificate(member.staffId);
                              if (path != null) {
                                certificatePath = path;
                              }
                            } finally {
                              if (context.mounted) {
                                setLocal(() => uploading = false);
                              }
                            }
                          },
                    icon: uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.workspace_premium_outlined),
                    label: Text(
                      certificatePath == null || certificatePath!.trim().isEmpty
                          ? _tr(
                              lang,
                              'بارکردنی فایلی بڕوانامە',
                              'رفع ملف الشهادة',
                              'Upload Certificate File',
                            )
                          : _tr(
                              lang,
                              'گۆڕینی فایلی بڕوانامە',
                              'تغيير ملف الشهادة',
                              'Replace Certificate File',
                            ),
                    ),
                  ),
                  if (certificatePath != null &&
                      certificatePath!.trim().isNotEmpty) ...<Widget>[
                    const SizedBox(height: 6),
                    Text(
                      certificatePath!,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton(
              onPressed: uploading
                  ? null
                  : () => Navigator.of(dialogContext).pop(true),
              child: Text(_tr(lang, 'خەزنکردن', 'حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) {
      _disposeControllersLater(<TextEditingController>[startDate, degree]);
      return;
    }

    try {
      setState(() {
        _saving = true;
        _error = null;
      });

      final currentLang = _readLang();
      final dateText = startDate.text.trim();
      DateTime? parsedDate;
      if (dateText.isNotEmpty) {
        parsedDate = _parseStrictDate(dateText);
        if (parsedDate == null) {
          throw FormatException(
            _tr(
              currentLang,
              'ڕێکەوت دەبێت YYYY-MM-DD بێت.',
              'يجب أن يكون التاريخ بصيغة YYYY-MM-DD.',
              'Date must be in YYYY-MM-DD format.',
            ),
          );
        }
      }

      await _client.rpc(
        'renma_pharmacy_update_pharmacist_credential_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': _pharmacyId,
          'p_staff_id': member.staffId,
          'p_service_start_date':
              parsedDate == null ? null : _dateOnly(parsedDate),
          'p_degree_title':
              degree.text.trim().isEmpty ? null : degree.text.trim(),
          'p_certificate_path': certificatePath,
        },
      );

      if (!mounted) return;
      final savedLang = _readLang();
      setState(() => _saving = false);
      _showMessage(
        _tr(
          savedLang,
          'زانیاری دەرمانساز خەزن کرا.',
          'تم حفظ بيانات الصيدلي.',
          'Pharmacist info saved.',
        ),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _saving = false;
        _error =
            '${_tr(currentLang, 'زانیاری دەرمانساز خەزن نەکرا', 'تعذر حفظ بيانات الصيدلي', 'Could not save pharmacist info')}: $error';
      });
    } finally {
      _disposeControllersLater(<TextEditingController>[startDate, degree]);
    }
  }

  void _disposeControllersLater(Iterable<TextEditingController> controllers) {
    final values = List<TextEditingController>.of(controllers);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      for (final controller in values) {
        controller.dispose();
      }
    });
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null && _members.isEmpty) {
      return _errorPage(lang);
    }

    final visible = _visibleMembers;
    final pharmacistsCount = _members.where((m) => m.isPharmacist).length;
    final verifiedCount = _members.where((m) => m.hasCredentials).length;
    final hasDelegated =
        _delegatedStaffId != null || _delegatedStaffName.isNotEmpty;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          _header(lang),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            _errorBanner(),
          ],
          const SizedBox(height: 14),
          _metricsGrid(
            lang: lang,
            totalStaff: _members.length,
            pharmacistsCount: pharmacistsCount,
            verifiedCount: verifiedCount,
            hasDelegated: hasDelegated,
          ),
          if (_isOwner && widget.onOpenFinance != null) ...<Widget>[
            const SizedBox(height: 14),
            _delegationQuickCard(lang, hasDelegated),
          ],
          const SizedBox(height: 14),
          _controlsCard(lang, pharmacistsCount, hasDelegated),
          const SizedBox(height: 14),
          _staffList(lang, visible),
        ],
      ),
    );
  }

  Widget _header(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Row(
        children: <Widget>[
          const Icon(Icons.groups_2_outlined, color: _blue, size: 30),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _tr(
                    lang,
                    'فرۆشیار و ستاف',
                    'الموظفون والصيادلة',
                    'Staff & Pharmacists',
                  ),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (_pharmacyName.isNotEmpty)
                  Text(
                    _pharmacyName,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
              ],
            ),
          ),
          _pill(
            _roleLabel(_actorRole, lang),
            _isOwner ? _green : _blue,
          ),
          const SizedBox(width: 6),
          _pill('LIVE', _green),
          const SizedBox(width: 4),
          IconButton(
            onPressed: _saving || _refreshing ? null : () => _load(silent: true),
            tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
    );
  }

  Widget _metricsGrid({
    required RenmaAppLanguage lang,
    required int totalStaff,
    required int pharmacistsCount,
    required int verifiedCount,
    required bool hasDelegated,
  }) {
    final cards = <Widget>[
      _metricCard(
        icon: Icons.groups_outlined,
        color: _blue,
        title: _tr(lang, 'کۆی ستافی چالاک', 'إجمالي الموظفين', 'Active Staff'),
        value: '$totalStaff',
        note: _tr(
          lang,
          'ئەندامانی تۆمارکراو',
          'الأعضاء المسجلون',
          'Registered members',
        ),
      ),
      _metricCard(
        icon: Icons.medical_services_outlined,
        color: _navy,
        title: _tr(lang, 'دەرمانسازەکان', 'الصيادلة', 'Pharmacists'),
        value: '$pharmacistsCount',
        note: _tr(
          lang,
          'تۆماری پیشەیی',
          'سجل الصيادلة',
          'Pharmacist profiles',
        ),
      ),
      _metricCard(
        icon: Icons.workspace_premium_outlined,
        color: _purple,
        title: _tr(lang, 'بڕوانامەدارەکان', 'أصحاب الشهادات', 'Credentials'),
        value: '$verifiedCount',
        note: _tr(
          lang,
          'خاوەن بڕوانامە یان فایل',
          'شهادة أو ملف مرفوع',
          'Degree or file on record',
        ),
      ),
      _metricCard(
        icon: hasDelegated
            ? Icons.verified_user_outlined
            : Icons.lock_outline_rounded,
        color: hasDelegated ? _green : _gold,
        title: _tr(
          lang,
          'دەسەڵاتی قازانج',
          'صلاحية الأرباح',
          'Profit Delegation',
        ),
        value: hasDelegated ? '1' : '0',
        note: hasDelegated
            ? (_delegatedStaffName.isNotEmpty
                ? _delegatedStaffName
                : _tr(lang, 'چالاکە', 'مفعلة', 'Active'))
            : _tr(lang, 'تەنها خاوەن', 'للمالك فقط', 'Owner only'),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - (gap * (columns - 1))) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((card) => SizedBox(width: width, child: card))
              .toList(growable: false),
        );
      },
    );
  }

  Widget _delegationQuickCard(RenmaAppLanguage lang, bool hasDelegated) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: hasDelegated
            ? const Color(0xFFEAF8EF)
            : const Color(0xFFEFF7FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasDelegated
              ? const Color(0xFFC6EBD4)
              : const Color(0xFFCFE4FF),
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            hasDelegated
                ? Icons.verified_user_rounded
                : Icons.admin_panel_settings_outlined,
            color: hasDelegated ? _green : _blue,
            size: 26,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  hasDelegated
                      ? '${_tr(lang, 'دەسەڵاتی بینینی قازانج دراوە بە', 'صلاحية عرض الأرباح ممنوحة لـ', 'Profit access delegated to')}: $_delegatedStaffName'
                      : _tr(
                          lang,
                          'دەتوانیت کۆدی کاتی یان هەمیشەیی بۆ ستاف دروست بکەیت بۆ بینینی قازانج.',
                          'يمكنك إنشاء رمز مؤقت أو دائم للموظفين لعرض الأرباح.',
                          'You can issue a temporary or permanent code for staff to view profits.',
                        ),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (hasDelegated && _delegationExpiresAt != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    '${_tr(lang, 'تا بەرواری', 'حتى تاريخ', 'Until')}: ${_dateTimeText(_delegationExpiresAt)}',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.tonalIcon(
            onPressed: widget.onOpenFinance,
            icon: const Icon(Icons.key_rounded, size: 18),
            label: Text(
              _tr(
                lang,
                'بەڕێوەبردنی دەسەڵات',
                'إدارة الصلاحية',
                'Manage Access',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controlsCard(
    RenmaAppLanguage lang,
    int pharmacistsCount,
    bool hasDelegated,
  ) {
    final otherCount = _members.length - pharmacistsCount;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              labelText: _tr(
                lang,
                'گەڕان بە ناو، ڕۆڵ، پسپۆڕی یان بڕوانامە',
                'البحث بالاسم، الدور، التخصص أو الشهادة',
                'Search by name, role, specialty, or degree',
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: _search.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _filterChip(
                label:
                    '${_tr(lang, 'هەموو', 'الكل', 'All')} (${_members.length})',
                selected: _filter == _StaffFilter.all,
                onTap: () => setState(() => _filter = _StaffFilter.all),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'دەرمانسازەکان', 'الصيادلة', 'Pharmacists')} ($pharmacistsCount)',
                selected: _filter == _StaffFilter.pharmacists,
                activeColor: _navy,
                onTap: () => setState(() => _filter = _StaffFilter.pharmacists),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'ستافی تر', 'موظفون آخرون', 'Other Staff')} ($otherCount)',
                selected: _filter == _StaffFilter.otherStaff,
                activeColor: _gold,
                onTap: () => setState(() => _filter = _StaffFilter.otherStaff),
              ),
              if (hasDelegated)
                _filterChip(
                  label: _tr(
                    lang,
                    'دەسەڵاتپێدراوی قازانج',
                    'مفوض بالأرباح',
                    'Profit Delegated',
                  ),
                  selected: _filter == _StaffFilter.delegated,
                  activeColor: _green,
                  onTap: () => setState(() => _filter = _StaffFilter.delegated),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _staffList(RenmaAppLanguage lang, List<_StaffMember> rows) {
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                const Icon(Icons.badge_outlined, color: _blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr(
                      lang,
                      'لیستی ئەندامانی تیم',
                      'قائمة أعضاء الفريق',
                      'Team Directory',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F8FD),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _border),
                  ),
                  child: Text(
                    '${rows.length} / ${_members.length}',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                _tr(
                  lang,
                  'هیچ ستافێک بەم گەڕان یان فلتەرە نەدۆزرایەوە.',
                  'لم يتم العثور على موظفين مطابقين لهذا البحث أو الفلتر.',
                  'No staff members match the current search or filter.',
                ),
                style: const TextStyle(color: _muted, fontSize: 14),
              ),
            )
          else
            ...rows.map((member) => _staffTile(member, lang)),
        ],
      ),
    );
  }

  Widget _staffTile(_StaffMember member, RenmaAppLanguage lang) {
    final isMe =
        _currentStaffId.isNotEmpty && member.staffId == _currentStaffId;
    final delegated = _isMemberDelegated(member);
    final roleColor = _roleColor(member.role);
    final subtitle = <String>[
      member.specialty,
      member.strengthLabel,
    ].where((v) => v.trim().isNotEmpty).join(' • ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFF0F3F8))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          CircleAvatar(
            radius: 24,
            backgroundColor: roleColor.withValues(alpha: .12),
            child: Text(
              member.name.trim().isEmpty
                  ? 'S'
                  : member.name.trim().characters.first.toUpperCase(),
              style: TextStyle(
                color: roleColor,
                fontWeight: FontWeight.w900,
                fontSize: 17,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      member.name,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (isMe)
                      _pill(_tr(lang, 'تۆ', 'أنت', 'You'), _blue),
                    _pill(_roleLabel(member.role, lang), roleColor),
                    if (delegated)
                      _pill(
                        _tr(
                          lang,
                          'دەسەڵاتی قازانج ✓',
                          'صلاحية الأرباح ✓',
                          'Profit Access ✓',
                        ),
                        _green,
                      ),
                  ],
                ),
                if (subtitle.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                if (member.isPharmacistProfile) ...<Widget>[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      _pill(
                        member.serviceYears == null
                            ? _tr(
                                lang,
                                'ساڵانی خزمەت: دیاری نەکراوە',
                                'سنوات الخدمة: غير محددة',
                                'Service Years: Not set',
                              )
                            : '${_tr(lang, 'ساڵانی خزمەت', 'سنوات الخدمة', 'Service Years')}: ${member.serviceYears}',
                        _blue,
                      ),
                      _pill(
                        member.degreeTitle == null ||
                                member.degreeTitle!.trim().isEmpty
                            ? _tr(
                                lang,
                                'بڕوانامە: دیاری نەکراوە',
                                'الشهادة: غير محددة',
                                'Degree: Not set',
                              )
                            : member.degreeTitle!,
                        _purple,
                      ),
                      if (member.certificatePath != null &&
                          member.certificatePath!.trim().isNotEmpty)
                        _pill(
                          _tr(
                            lang,
                            'فایلی بڕوانامە ✓',
                            'ملف الشهادة ✓',
                            'Certificate ✓',
                          ),
                          _green,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (_canEdit && member.isPharmacistProfile)
            IconButton(
              onPressed: _saving ? null : () => _editPharmacist(member),
              tooltip: _tr(
                lang,
                'دەستکاری زانیاری دەرمانساز',
                'تعديل بيانات الصيدلي',
                'Edit Pharmacist Credentials',
              ),
              icon: const Icon(Icons.edit_outlined, color: _navy),
            ),
        ],
      ),
    );
  }

  Widget _metricCard({
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    required String note,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 130),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color activeColor = _blue,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : _ink,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
      selected: selected,
      selectedColor: activeColor,
      backgroundColor: const Color(0xFFF5F8FD),
      side: BorderSide(color: selected ? activeColor : _border),
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    );
  }

  Widget _errorBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFCCD3)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: _red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_error!, style: const TextStyle(color: _red)),
          ),
        ],
      ),
    );
  }

  Widget _errorPage(RenmaAppLanguage lang) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        decoration: _cardDecoration(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline_rounded, size: 44, color: _red),
            const SizedBox(height: 12),
            Text(
              _tr(
                lang,
                'بەشی ستاف نەکرایەوە',
                'تعذر فتح قسم الموظفين',
                'Staff module unavailable',
              ),
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(
                _tr(lang, 'دووبارە هەوڵ بدە', 'حاول مرة أخرى', 'Retry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffMember {
  const _StaffMember({
    required this.staffId,
    required this.name,
    required this.role,
    this.specialty = '',
    this.specialty2 = '',
    this.serviceStartDate,
    this.serviceYears,
    this.degreeTitle,
    this.certificatePath,
    required this.isPharmacistProfile,
  });

  final String staffId;
  final String name;
  final String role;
  final String specialty;
  final String specialty2;
  final String? serviceStartDate;
  final int? serviceYears;
  final String? degreeTitle;
  final String? certificatePath;
  final bool isPharmacistProfile;

  bool get isPharmacist =>
      isPharmacistProfile || role.trim().toLowerCase() == 'pharmacist';

  bool get hasCredentials =>
      (degreeTitle != null && degreeTitle!.trim().isNotEmpty) ||
      (certificatePath != null && certificatePath!.trim().isNotEmpty);

  String get strengthLabel {
    if (specialty2.trim().isNotEmpty && specialty2.trim() != specialty.trim()) {
      return specialty2.trim();
    }
    return '';
  }

  _StaffMember copyWith({
    String? name,
    String? role,
  }) {
    return _StaffMember(
      staffId: staffId,
      name: name ?? this.name,
      role: role ?? this.role,
      specialty: specialty,
      specialty2: specialty2,
      serviceStartDate: serviceStartDate,
      serviceYears: serviceYears,
      degreeTitle: degreeTitle,
      certificatePath: certificatePath,
      isPharmacistProfile: isPharmacistProfile,
    );
  }
}
