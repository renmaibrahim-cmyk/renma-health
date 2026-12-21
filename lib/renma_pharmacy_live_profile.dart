import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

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

class RenmaPharmacyLiveProfile extends StatefulWidget {
  const RenmaPharmacyLiveProfile({
    super.key,
    this.initialPharmacyId,
    this.onPharmacyNameChanged,
    this.onPharmacyImageChanged,
  });

  final String? initialPharmacyId;
  final ValueChanged<String>? onPharmacyNameChanged;
  final ValueChanged<String?>? onPharmacyImageChanged;

  @override
  State<RenmaPharmacyLiveProfile> createState() =>
      _RenmaPharmacyLiveProfileState();
}

class _RenmaPharmacyLiveProfileState extends State<RenmaPharmacyLiveProfile> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);
  static const String _bucket = 'renma-pharmacy-profile';

  final SupabaseClient _client = Supabase.instance.client;

  final TextEditingController _name = TextEditingController();
  final TextEditingController _licenseNumber = TextEditingController();
  final TextEditingController _about = TextEditingController();

  bool _loading = true;
  bool _hasLoadedOnce = false;
  bool _refreshing = false;
  bool _saving = false;
  bool _uploadingLogo = false;
  bool _uploadingCover = false;
  String? _uploadingPharmacistId;
  String? _error;

  String? _pharmacyId;
  String _currentStaffId = '';
  String? _imagePath;
  String? _licensePath;
  String? _imageSignedUrl;
  String? _coverSignedUrl;
  Uint8List? _localLogoBytes;
  Uint8List? _localCoverBytes;
  bool _canEdit = false;
  String _currency = '';
  String _countryCode = '';
  String _timezone = '';
  List<_PharmacistProfileRow> _pharmacists = const <_PharmacistProfileRow>[];
  Map<String, String> _pharmacistAvatarUrls = const <String, String>{};
  final Map<String, Uint8List> _localPharmacistAvatars = <String, Uint8List>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _licenseNumber.dispose();
    _about.dispose();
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

  Map<String, dynamic> _map(dynamic raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    throw StateError('RENMA profile RPC returned an invalid payload.');
  }

  DateTime? _parseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final dateOnly = DateTime(parsed.year, parsed.month, parsed.day);
    return _dateOnly(dateOnly) == trimmed ? dateOnly : null;
  }

  int _computeServiceYears(DateTime startDate) {
    final now = DateTime.now();
    var years = now.year - startDate.year;
    if (now.month < startDate.month ||
        (now.month == startDate.month && now.day < startDate.day)) {
      years--;
    }
    return years < 0 ? 0 : years;
  }

  DateTime _startDateFromYears(int years) {
    final now = DateTime.now();
    final safeYears = years.clamp(0, 75);
    final targetYear = now.year - safeYears;
    final maxDay = DateTime(targetYear, now.month + 1, 0).day;
    final targetDay = now.day > maxDay ? maxDay : now.day;
    return DateTime(targetYear, now.month, targetDay);
  }

  Future<String?> _safeSignedUrl(String? path) async {
    final clean = path?.trim() ?? '';
    if (clean.isEmpty) return null;
    try {
      final url =
          await _client.storage.from(_bucket).createSignedUrl(clean, 60 * 60);
      return url.trim().isEmpty ? null : url;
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
      var currentStaffId = _currentStaffId;
      dynamic profileRaw;

      if (pharmacyId.isEmpty) {
        final contextRaw = await _client.rpc('renma_pharmacy_pos_context_v1');
        final contexts = _rows(contextRaw);
        if (contexts.isEmpty) {
          throw StateError(
            _tr(
              lang,
              'هیچ دەرمانخانەیەکی چالاک بۆ ئەم هەژمارە نەدۆزرایەوە.',
              'لم يتم العثور على صيدلية نشطة لهذا الحساب.',
              'No active pharmacy found for this account.',
            ),
          );
        }

        pharmacyId = (contexts.first['pharmacy_id'] ?? '').toString().trim();
        currentStaffId = (contexts.first['staff_id'] ?? '').toString().trim();
        if (pharmacyId.isEmpty) {
          throw StateError(
            _tr(
              lang,
              'pharmacy_id بەتاڵە.',
              'معرّف الصيدلية فارغ.',
              'Pharmacy ID is empty.',
            ),
          );
        }

        profileRaw = await _client.rpc(
          'renma_pharmacy_profile_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        );
      } else if (currentStaffId.isEmpty) {
        final results = await Future.wait<dynamic>(<Future<dynamic>>[
          _client.rpc(
            'renma_pharmacy_profile_v1',
            params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
          ),
          _client
              .rpc('renma_pharmacy_pos_context_v1')
              .catchError((_) => const <dynamic>[]),
        ]);
        profileRaw = results[0];
        final contexts = _rows(results[1]);
        if (contexts.isNotEmpty) {
          currentStaffId = (contexts.first['staff_id'] ?? '').toString().trim();
        }
      } else {
        profileRaw = await _client.rpc(
          'renma_pharmacy_profile_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        );
      }

      final data = _map(profileRaw);

      final pharmacistsRaw = data['pharmacists'];
      final pharmacists = pharmacistsRaw is List
          ? pharmacistsRaw
              .whereType<Map>()
              .map(
                (row) => _PharmacistProfileRow.fromMap(
                  Map<String, dynamic>.from(row),
                ),
              )
              .toList(growable: false)
          : const <_PharmacistProfileRow>[];

      final imagePath = data['image_path']?.toString();
      final rawCoverPath = data['cover_path']?.toString().trim();
      final coverPath = (rawCoverPath != null && rawCoverPath.isNotEmpty)
          ? rawCoverPath
          : '$pharmacyId/profile/cover';

      final avatarTargets = pharmacists
          .where((row) => row.staffId.trim().isNotEmpty)
          .toList(growable: false);

      final signedFutures = <Future<String?>>[
        _safeSignedUrl(imagePath),
        _safeSignedUrl(coverPath),
        ...avatarTargets.map((row) {
          final avatarPath = (row.avatarPath != null &&
                  row.avatarPath!.trim().isNotEmpty)
              ? row.avatarPath!.trim()
              : '$pharmacyId/pharmacists/${row.staffId}/avatar';
          return _safeSignedUrl(avatarPath);
        }),
      ];

      final signedResults = await Future.wait<String?>(signedFutures);
      final signedImage = signedResults[0];
      final signedCover = signedResults[1];
      final avatarUrls = <String, String>{};
      for (var i = 0; i < avatarTargets.length; i++) {
        final url = signedResults[i + 2];
        if (url != null) {
          avatarUrls[avatarTargets[i].staffId] = url;
        }
      }

      if (!mounted) return;
      setState(() {
        _pharmacyId = pharmacyId;
        _currentStaffId = currentStaffId;
        _name.text = (data['name'] ?? '').toString();
        _licenseNumber.text = (data['license_number'] ?? '').toString();
        _about.text = (data['about_text'] ?? '').toString();
        _imagePath = imagePath;
        _licensePath = data['license_path']?.toString();
        _imageSignedUrl = signedImage;
        _coverSignedUrl = signedCover;
        _canEdit = data['can_edit'] == true;
        _currency = (data['currency'] ?? '').toString();
        _countryCode = (data['country_code'] ?? '').toString();
        _timezone = (data['timezone'] ?? '').toString();
        _pharmacists = pharmacists;
        _pharmacistAvatarUrls = avatarUrls;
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
            '${_tr(currentLang, 'نەتوانرا پرۆفایلی دەرمانخانە باربکرێت', 'تعذر تحميل ملف الصيدلية', 'Could not load pharmacy profile')}: $error';
      });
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

  Future<_UploadedFile?> _pickAndUpload({
    required String objectPath,
    required List<String> allowedExtensions,
  }) async {
    final lang = _readLang();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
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

    final extension = (file.extension ?? '').toLowerCase();
    await _client.storage.from(_bucket).uploadBinary(
          objectPath,
          bytes,
          fileOptions: FileOptions(
            upsert: true,
            contentType: _contentTypeFor(extension),
          ),
        );

    return _UploadedFile(path: objectPath, bytes: bytes);
  }

  Future<void> _saveProfile({
    String? imagePathOverride,
    String? licensePathOverride,
    Uint8List? localLogoBytes,
  }) async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null || _saving) return;
    final lang = _readLang();

    final name = _name.text.trim();
    if (name.isEmpty) {
      _message(
        _tr(
          lang,
          'ناوی دەرمانخانە نابێت بەتاڵ بێت.',
          'لا يمكن أن يكون اسم الصيدلية فارغاً.',
          'Pharmacy name cannot be empty.',
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final imagePath = imagePathOverride ?? _imagePath;
      final licensePath = licensePathOverride ?? _licensePath;

      final raw = await _client.rpc(
        'renma_pharmacy_update_profile_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_name': name,
          'p_image_path': imagePath,
          'p_license_number': _licenseNumber.text.trim().isEmpty
              ? null
              : _licenseNumber.text.trim(),
          'p_license_path': licensePath,
          'p_about_text':
              _about.text.trim().isEmpty ? null : _about.text.trim(),
        },
      );

      final data = _map(raw);
      String? signedImage;
      final newImagePath = data['image_path']?.toString();
      if (newImagePath != null && newImagePath.trim().isNotEmpty) {
        try {
          signedImage = await _client.storage
              .from(_bucket)
              .createSignedUrl(newImagePath, 60 * 60);
        } catch (_) {
          signedImage = null;
        }
      }

      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _imagePath = newImagePath;
        _licensePath = data['license_path']?.toString();
        _imageSignedUrl = signedImage;
        if (localLogoBytes != null) {
          _localLogoBytes = localLogoBytes;
        }
        _saving = false;
      });
      widget.onPharmacyNameChanged?.call(name);
      if (imagePathOverride != null) {
        widget.onPharmacyImageChanged?.call(signedImage);
      }
      _message(
        _tr(
          currentLang,
          'پرۆفایلی دەرمانخانە خەزن کرا.',
          'تم حفظ ملف الصيدلية.',
          'Pharmacy profile saved.',
        ),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _saving = false;
        _error =
            '${_tr(currentLang, 'خەزنکردنی پرۆفایل سەرکەوتوو نەبوو', 'تعذر حفظ الملف الشخصي', 'Failed to save profile')}: $error';
      });
    }
  }

  Future<void> _uploadLogo() async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null || _saving || _uploadingLogo) return;

    setState(() {
      _uploadingLogo = true;
      _error = null;
    });

    try {
      final uploaded = await _pickAndUpload(
        objectPath: '$pharmacyId/profile/logo',
        allowedExtensions: const <String>['jpg', 'jpeg', 'png', 'webp'],
      );
      if (uploaded == null) return;
      await _saveProfile(
        imagePathOverride: uploaded.path,
        localLogoBytes: uploaded.bytes,
      );
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'وێنەی سەرەکی بارنەکرا', 'تعذر رفع الشعار', 'Could not upload logo')}: $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingLogo = false);
      }
    }
  }

  Future<void> _uploadCover() async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null || _saving || _uploadingCover) return;

    setState(() {
      _uploadingCover = true;
      _error = null;
    });

    try {
      final uploaded = await _pickAndUpload(
        objectPath: '$pharmacyId/profile/cover',
        allowedExtensions: const <String>['jpg', 'jpeg', 'png', 'webp'],
      );
      if (uploaded == null) return;

      String? signedCover;
      try {
        signedCover = await _client.storage
            .from(_bucket)
            .createSignedUrl(uploaded.path, 60 * 60);
      } catch (_) {
        signedCover = null;
      }

      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _localCoverBytes = uploaded.bytes;
        _coverSignedUrl = signedCover;
      });
      _message(
        _tr(
          currentLang,
          'وێنەی پرۆفایل خەزن کرا.',
          'تم حفظ صورة ملف الصيدلية.',
          'Profile cover image saved.',
        ),
      );
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'وێنەی پرۆفایل بارنەکرا', 'تعذر رفع صورة الغلاف', 'Could not upload cover image')}: $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingCover = false);
      }
    }
  }

  Future<void> _uploadLicense() async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null || _saving) return;

    try {
      final uploaded = await _pickAndUpload(
        objectPath: '$pharmacyId/profile/license',
        allowedExtensions: const <String>[
          'jpg',
          'jpeg',
          'png',
          'webp',
          'pdf',
        ],
      );
      if (uploaded == null) return;
      await _saveProfile(licensePathOverride: uploaded.path);
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'فایلی مۆڵەت بارنەکرا', 'تعذر رفع ملف الترخيص', 'Could not upload license file')}: $error',
        );
      }
    }
  }

  Future<String?> _uploadCertificate(String staffId) async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null) return null;

    final uploaded = await _pickAndUpload(
      objectPath: '$pharmacyId/pharmacists/$staffId/certificate',
      allowedExtensions: const <String>[
        'jpg',
        'jpeg',
        'png',
        'webp',
        'pdf',
      ],
    );
    return uploaded?.path;
  }

  Future<Uint8List?> _uploadPharmacistAvatarFile(String staffId) async {
    final pharmacyId = _pharmacyId;
    if (!_canEdit || pharmacyId == null) return null;

    final uploaded = await _pickAndUpload(
      objectPath: '$pharmacyId/pharmacists/$staffId/avatar',
      allowedExtensions: const <String>['jpg', 'jpeg', 'png', 'webp'],
    );
    if (uploaded == null) return null;

    String? signedUrl;
    try {
      signedUrl = await _client.storage
          .from(_bucket)
          .createSignedUrl(uploaded.path, 60 * 60);
    } catch (_) {
      signedUrl = null;
    }

    if (mounted) {
      setState(() {
        _localPharmacistAvatars[staffId] = uploaded.bytes;
        if (signedUrl != null && signedUrl.trim().isNotEmpty) {
          _pharmacistAvatarUrls = <String, String>{
            ..._pharmacistAvatarUrls,
            staffId: signedUrl,
          };
        }
      });
    }
    return uploaded.bytes;
  }

  Future<void> _uploadPharmacistAvatarDirect(_PharmacistProfileRow row) async {
    if (!_canEdit || _saving || _uploadingPharmacistId != null) return;

    setState(() {
      _uploadingPharmacistId = row.staffId;
      _error = null;
    });

    try {
      final bytes = await _uploadPharmacistAvatarFile(row.staffId);
      if (bytes != null && mounted) {
        final currentLang = _readLang();
        _message(
          _tr(
            currentLang,
            'وێنەی دەرمانساز خەزن کرا.',
            'تم حفظ صورة الصيدلي.',
            'Pharmacist photo saved.',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'وێنەی دەرمانساز بارنەکرا', 'تعذر رفع صورة الصيدلي', 'Could not upload pharmacist photo')}: $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _uploadingPharmacistId = null);
      }
    }
  }

  Future<bool> _tryUpdatePharmacistName(
    _PharmacistProfileRow row,
    String newName,
  ) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || newName.trim().isEmpty) return false;

    // 1. Try dedicated RPC if installed in Supabase
    try {
      await _client.rpc(
        'renma_pharmacy_update_pharmacist_name_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_staff_id': row.staffId,
          'p_name': newName,
        },
      );
      return true;
    } catch (_) {}

    var updated = false;
    final currentUser = _client.auth.currentUser;
    final isSelf = (_currentStaffId.isNotEmpty &&
            row.staffId == _currentStaffId) ||
        (currentUser != null &&
            row.profileId != null &&
            row.profileId == currentUser.id);

    // 2. Update doctors table when editing self or when doctor_id is known
    if (isSelf && currentUser != null) {
      try {
        final res = await _client
            .from('doctors')
            .update(<String, dynamic>{'name': newName})
            .eq('profile_id', currentUser.id)
            .select('id');
        if (res.isNotEmpty) {
          updated = true;
        }
      } catch (_) {}

      try {
        await _client.auth.updateUser(
          UserAttributes(data: <String, dynamic>{'full_name': newName}),
        );
      } catch (_) {}
    } else if (row.doctorId != null && row.doctorId!.trim().isNotEmpty) {
      try {
        final res = await _client
            .from('doctors')
            .update(<String, dynamic>{'name': newName})
            .eq('id', row.doctorId!.trim())
            .select('id');
        if (res.isNotEmpty) {
          updated = true;
        }
      } catch (_) {}
    }

    return updated;
  }

  Future<void> _editPharmacist(_PharmacistProfileRow row) async {
    if (!_canEdit || _saving) return;
    final lang = _readLang();

    final pharmacistName = TextEditingController(text: row.name);
    final startDate = TextEditingController(
      text: row.serviceStartDate ?? '',
    );
    final yearsCtrl = TextEditingController(
      text: row.serviceYears != null ? row.serviceYears.toString() : '',
    );
    final degree = TextEditingController(
      text: row.degreeTitle ?? '',
    );
    String? certificatePath = row.certificatePath;
    Uint8List? dialogAvatarBytes = _localPharmacistAvatars[row.staffId];
    final dialogAvatarUrl = _pharmacistAvatarUrls[row.staffId];
    bool uploadingCert = false;
    bool uploadingPhoto = false;
    bool syncingDate = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) {
          final busyDialog = uploadingCert || uploadingPhoto;

          return AlertDialog(
            title: Row(
              children: <Widget>[
                const Icon(Icons.manage_accounts_outlined, color: _navy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr(
                      lang,
                      'دەستکاری پرۆفایلی دەرمانساز',
                      'تعديل ملف الصيدلي',
                      'Edit Pharmacist Profile',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6F9FE),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _border),
                      ),
                      child: Row(
                        children: <Widget>[
                          _pharmacistAvatarWidget(
                            name: pharmacistName.text.trim().isEmpty
                                ? row.name
                                : pharmacistName.text.trim(),
                            localBytes: dialogAvatarBytes,
                            signedUrl: dialogAvatarUrl,
                            size: 68,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _tr(
                                    lang,
                                    'وێنەی پرۆفایلی دەرمانساز',
                                    'صورة ملف الصيدلي',
                                    'Pharmacist Profile Photo',
                                  ),
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                OutlinedButton.icon(
                                  onPressed: busyDialog
                                      ? null
                                      : () async {
                                          setLocal(() => uploadingPhoto = true);
                                          try {
                                            final bytes =
                                                await _uploadPharmacistAvatarFile(
                                              row.staffId,
                                            );
                                            if (bytes != null &&
                                                context.mounted) {
                                              setLocal(
                                                () => dialogAvatarBytes = bytes,
                                              );
                                            }
                                          } finally {
                                            if (context.mounted) {
                                              setLocal(
                                                () => uploadingPhoto = false,
                                              );
                                            }
                                          }
                                        },
                                  icon: uploadingPhoto
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.photo_camera_outlined,
                                          size: 18,
                                        ),
                                  label: Text(
                                    dialogAvatarBytes != null ||
                                            dialogAvatarUrl != null
                                        ? _tr(
                                            lang,
                                            'گۆڕینی وێنە',
                                            'تغيير الصورة',
                                            'Change Photo',
                                          )
                                        : _tr(
                                            lang,
                                            'دانانی وێنەی پرۆفایل',
                                            'إضافة صورة شخصية',
                                            'Upload Photo',
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: pharmacistName,
                      onChanged: (_) => setLocal(() {}),
                      decoration: InputDecoration(
                        labelText: _tr(
                          lang,
                          'ناوی دەرمانساز',
                          'اسم الصيدلي',
                          'Pharmacist Name',
                        ),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: yearsCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              if (syncingDate) return;
                              final parsedYears = int.tryParse(value.trim());
                              if (parsedYears == null || parsedYears < 0) {
                                return;
                              }
                              syncingDate = true;
                              startDate.text =
                                  _dateOnly(_startDateFromYears(parsedYears));
                              syncingDate = false;
                            },
                            decoration: InputDecoration(
                              labelText: _tr(
                                lang,
                                'ساڵانی خزمەت',
                                'سنوات الخدمة',
                                'Service Years',
                              ),
                              prefixIcon: const Icon(
                                Icons.work_history_outlined,
                                size: 20,
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: startDate,
                            keyboardType: TextInputType.datetime,
                            onChanged: (value) {
                              if (syncingDate) return;
                              final parsed = _parseStrictDate(value);
                              if (parsed == null) return;
                              syncingDate = true;
                              yearsCtrl.text =
                                  _computeServiceYears(parsed).toString();
                              syncingDate = false;
                            },
                            decoration: InputDecoration(
                              labelText: _tr(
                                lang,
                                'دەستپێکی خزمەت — YYYY-MM-DD',
                                'تاريخ بدء الخدمة — YYYY-MM-DD',
                                'Service Start — YYYY-MM-DD',
                              ),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                tooltip: _tr(
                                  lang,
                                  'هەڵبژاردنی بەروار',
                                  'اختيار التاريخ',
                                  'Pick date',
                                ),
                                onPressed: busyDialog
                                    ? null
                                    : () async {
                                        final now = DateTime.now();
                                        final today = DateTime(
                                          now.year,
                                          now.month,
                                          now.day,
                                        );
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
                                            syncingDate = true;
                                            startDate.text = _dateOnly(picked);
                                            yearsCtrl.text =
                                                _computeServiceYears(picked)
                                                    .toString();
                                            syncingDate = false;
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
                        ),
                      ],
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
                        prefixIcon: const Icon(Icons.school_outlined),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busyDialog
                          ? null
                          : () async {
                              setLocal(() => uploadingCert = true);
                              try {
                                final path =
                                    await _uploadCertificate(row.staffId);
                                if (path != null && context.mounted) {
                                  setLocal(() => certificatePath = path);
                                }
                              } finally {
                                if (context.mounted) {
                                  setLocal(() => uploadingCert = false);
                                }
                              }
                            },
                      icon: uploadingCert
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.workspace_premium_outlined),
                      label: Text(
                        certificatePath == null ||
                                certificatePath!.trim().isEmpty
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
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF8EF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _green.withValues(alpha: .28),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.verified_rounded,
                              size: 17,
                              color: _green,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _tr(
                                  lang,
                                  'فایلی بڕوانامە ئامادەیە بۆ خەزنکردن',
                                  'ملف الشهادة جاهز للحفظ',
                                  'Certificate file ready',
                                ),
                                style: const TextStyle(
                                  color: _green,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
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
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              FilledButton.icon(
                onPressed: busyDialog
                    ? null
                    : () => Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_tr(lang, 'خەزنکردن', 'حفظ', 'Save')),
              ),
            ],
          );
        },
      ),
    );

    if (ok != true || !mounted) {
      _disposeDialogControllersLater(<TextEditingController>[
        pharmacistName,
        startDate,
        yearsCtrl,
        degree,
      ]);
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
      } else if (yearsCtrl.text.trim().isNotEmpty) {
        final parsedYears = int.tryParse(yearsCtrl.text.trim());
        if (parsedYears != null && parsedYears >= 0) {
          parsedDate = _startDateFromYears(parsedYears);
        }
      }

      await _client.rpc(
        'renma_pharmacy_update_pharmacist_credential_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': _pharmacyId,
          'p_staff_id': row.staffId,
          'p_service_start_date':
              parsedDate == null ? null : _dateOnly(parsedDate),
          'p_degree_title':
              degree.text.trim().isEmpty ? null : degree.text.trim(),
          'p_certificate_path': certificatePath,
        },
      );

      final requestedName = pharmacistName.text.trim();
      final nameChanged =
          requestedName.isNotEmpty && requestedName != row.name.trim();
      var nameSaved = !nameChanged;
      if (nameChanged) {
        nameSaved = await _tryUpdatePharmacistName(row, requestedName);
      }

      if (!mounted) return;
      final savedLang = _readLang();
      setState(() => _saving = false);
      await _load(silent: true);

      if (!mounted) return;
      final matched = _pharmacists
          .where((p) => p.staffId == row.staffId)
          .toList(growable: false);
      final persistedName = matched.isEmpty ? null : matched.first.name.trim();
      final namePersisted =
          !nameChanged || nameSaved || persistedName == requestedName;

      _message(
        namePersisted
            ? _tr(
                savedLang,
                'زانیاری و پرۆفایلی دەرمانساز خەزن کرا.',
                'تم حفظ بيانات وملف الصيدلي.',
                'Pharmacist profile & info saved.',
              )
            : _tr(
                savedLang,
                'ساڵانی خزمەت و بڕوانامە خەزن کران، بەڵام داتابەیس ڕێگەی گۆڕینی ناوی نەدا.',
                'تم حفظ سنوات الخدمة والشهادة، لكن قاعدة البيانات لم تسمح بتغيير الاسم.',
                'Years of service and degree saved, but the database restricted renaming.',
              ),
      );
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _saving = false;
        _error =
            '${_tr(currentLang, 'زانیاری دەرمانساز خەزن نەکرا', 'تعذر حفظ بيانات الصيدلي', 'Could not save pharmacist info')}: $error';
      });
    } finally {
      _disposeDialogControllersLater(<TextEditingController>[
        pharmacistName,
        startDate,
        yearsCtrl,
        degree,
      ]);
    }
  }

  void _disposeDialogControllersLater(
    Iterable<TextEditingController> controllers,
  ) {
    final values = List<TextEditingController>.of(controllers);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      for (final controller in values) {
        controller.dispose();
      }
    });
  }

  String _dateOnly(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          _headerCard(lang),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            _errorCard(),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 920;
              final profile = _profileCard(lang);
              final license = _licenseCard(lang);
              if (!wide) {
                return Column(
                  children: <Widget>[
                    profile,
                    const SizedBox(height: 14),
                    license,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 3, child: profile),
                  const SizedBox(width: 14),
                  Expanded(flex: 2, child: license),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          _pharmacistsCard(lang),
        ],
      ),
    );
  }

  Widget _headerCard(RenmaAppLanguage lang) {
    final meta = <String>[
      _currency,
      _countryCode,
      _timezone,
    ].where((value) => value.trim().isNotEmpty).join(' • ');

    final busy = _saving || _uploadingLogo;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: <Widget>[
          Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              InkWell(
                onTap: _canEdit && !busy ? _uploadLogo : null,
                borderRadius: BorderRadius.circular(18),
                child: _logo(size: 84),
              ),
              if (_canEdit)
                PositionedDirectional(
                  end: -6,
                  bottom: -6,
                  child: Tooltip(
                    message: _tr(
                      lang,
                      'گۆڕینی وێنەی سەرەکی',
                      'تغيير الشعار',
                      'Change Logo',
                    ),
                    child: Material(
                      color: Colors.white,
                      elevation: 3,
                      shadowColor: const Color(0x28071F73),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: _border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: busy ? null : _uploadLogo,
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: _uploadingLogo
                              ? const Padding(
                                  padding: EdgeInsets.all(7),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _navy,
                                  ),
                                )
                              : const Icon(
                                  Icons.edit_outlined,
                                  size: 17,
                                  color: _ink,
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  _name.text.isEmpty
                      ? _tr(
                          lang,
                          'دەرمانخانەی RENMA',
                          'صيدلية RENMA',
                          'RENMA Pharmacy',
                        )
                      : _name.text,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                if (meta.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 5),
                  Text(
                    meta,
                    style: const TextStyle(color: _muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 7),
                _chip('LIVE PROFILE', _green),
              ],
            ),
          ),
          IconButton(
            onPressed: _saving || _refreshing ? null : () => _load(silent: true),
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
          ),
        ],
      ),
    );
  }

  Widget _profileCard(RenmaAppLanguage lang) {
    final busy = _saving || _uploadingCover;

    return _card(
      title: _tr(lang, 'پرۆفایلی دەرمانخانە', 'ملف الصيدلية', 'Pharmacy Profile'),
      icon: Icons.storefront_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _coverBanner(lang, busy: busy),
          const SizedBox(height: 16),
          TextField(
            controller: _name,
            enabled: _canEdit && !_saving,
            decoration: InputDecoration(
              labelText: _tr(
                lang,
                'ناوی دەرمانخانە',
                'اسم الصيدلية',
                'Pharmacy Name',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _about,
            enabled: _canEdit && !_saving,
            minLines: 3,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: _tr(
                lang,
                'دەربارەی دەرمانخانە',
                'نبذة عن الصيدلية',
                'About Pharmacy',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          if (_canEdit) ...<Widget>[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : () => _saveProfile(),
              icon: _saving
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_outlined),
              label: Text(
                _tr(
                  lang,
                  'خەزنکردنی پرۆفایل',
                  'حفظ الملف الشخصي',
                  'Save Profile',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _coverBanner(RenmaAppLanguage lang, {required bool busy}) {
    final hasLocalCover = _localCoverBytes != null;
    final hasRemoteCover =
        _coverSignedUrl != null && _coverSignedUrl!.trim().isNotEmpty;
    final hasCover = hasLocalCover || hasRemoteCover;

    return Container(
      height: 190,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
        color: const Color(0xFFEAF2FF),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (hasLocalCover)
            Image.memory(
              _localCoverBytes!,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
            )
          else if (hasRemoteCover)
            Image.network(
              _coverSignedUrl!,
              key: ValueKey<String>(_coverSignedUrl!),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              errorBuilder: (_, __, ___) => _defaultCoverPlaceholder(lang),
            )
          else
            _defaultCoverPlaceholder(lang),
          if (hasCover)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: <Color>[
                    Color(0x00000000),
                    Color(0x3D071F73),
                  ],
                ),
              ),
            ),
          if (_canEdit)
            PositionedDirectional(
              bottom: 12,
              end: 12,
              child: Material(
                color: Colors.white.withValues(alpha: .94),
                elevation: 3,
                shadowColor: const Color(0x33071F73),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: busy ? null : _uploadCover,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (_uploadingCover)
                          const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _navy,
                            ),
                          )
                        else
                          const Icon(
                            Icons.photo_camera_outlined,
                            size: 19,
                            color: _navy,
                          ),
                        const SizedBox(width: 8),
                        Text(
                          _tr(
                            lang,
                            'گۆڕینی وێنەی پرۆفایل',
                            'تغيير صورة الغلاف',
                            'Change Cover Photo',
                          ),
                          style: const TextStyle(
                            color: _navy,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _defaultCoverPlaceholder(RenmaAppLanguage lang) {
    final displayName = _name.text.trim().isEmpty
        ? _tr(lang, 'دەرمانخانەی RENMA', 'صيدلية RENMA', 'RENMA Pharmacy')
        : _name.text.trim();

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: <Color>[
            Color(0xFF071F73),
            Color(0xFF1049B8),
            Color(0xFF0B7D66),
          ],
        ),
      ),
      child: Stack(
        children: <Widget>[
          PositionedDirectional(
            top: -36,
            start: -24,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .07),
              ),
            ),
          ),
          PositionedDirectional(
            bottom: -48,
            end: 40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: .06),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.local_pharmacy_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'RENMA PHARMACY',
                    style: TextStyle(
                      color: Color(0xFFD6E9FF),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.4,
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

  Widget _licenseCard(RenmaAppLanguage lang) {
    final hasFile = _licensePath != null && _licensePath!.trim().isNotEmpty;

    return _card(
      title: _tr(
        lang,
        'مۆڵەتی دەرمانخانە',
        'ترخيص الصيدلية',
        'Pharmacy License',
      ),
      icon: Icons.verified_user_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _licenseNumber,
            enabled: _canEdit && !_saving,
            decoration: InputDecoration(
              labelText: _tr(
                lang,
                'ژمارەی مۆڵەت',
                'رقم الترخيص',
                'License Number',
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: hasFile
                  ? const Color(0xFFEAF8EF)
                  : const Color(0xFFF6F8FB),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  hasFile
                      ? Icons.verified_rounded
                      : Icons.description_outlined,
                  color: hasFile ? _green : _muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    hasFile
                        ? _tr(
                            lang,
                            'فایلی مۆڵەت خەزن کراوە',
                            'ملف الترخيص محفوظ',
                            'License file uploaded',
                          )
                        : _tr(
                            lang,
                            'هێشتا فایل دانەنراوە',
                            'لم يتم رفع ملف بعد',
                            'No file uploaded yet',
                          ),
                    style: TextStyle(
                      color: hasFile ? _green : _muted,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_canEdit) ...<Widget>[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _saving ? null : _uploadLicense,
              icon: const Icon(Icons.upload_file_outlined),
              label: Text(
                hasFile
                    ? _tr(
                        lang,
                        'گۆڕینی فایلی مۆڵەت',
                        'تغيير ملف الترخيص',
                        'Replace License File',
                      )
                    : _tr(
                        lang,
                        'بارکردنی فایلی مۆڵەت',
                        'رفع ملف الترخيص',
                        'Upload License File',
                      ),
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _saving ? null : () => _saveProfile(),
              icon: const Icon(Icons.save_outlined),
              label: Text(
                _tr(
                  lang,
                  'خەزنکردنی ژمارەی مۆڵەت',
                  'حفظ رقم الترخيص',
                  'Save License Number',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _pharmacistsCard(RenmaAppLanguage lang) {
    return _card(
      title: _tr(
        lang,
        'دکتۆرە دەرمانسازەکان',
        'الصيادلة',
        'Pharmacists',
      ),
      icon: Icons.medical_services_outlined,
      child: _pharmacists.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                _tr(
                  lang,
                  'هیچ دەرمانسازێکی چالاک بۆ ئەم دەرمانخانەیە نەدۆزرایەوە.',
                  'لم يتم العثور على صيادلة نشطين لهذه الصيدلية.',
                  'No active pharmacists found for this pharmacy.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
            )
          : Column(
              children: _pharmacists
                  .map(
                    (row) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _pharmacistTile(row, lang),
                    ),
                  )
                  .toList(growable: false),
            ),
    );
  }

  Widget _pharmacistAvatarWidget({
    required String name,
    Uint8List? localBytes,
    String? signedUrl,
    double size = 58,
  }) {
    final initial = name.trim().isEmpty ? 'D' : name.trim().characters.first;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFE3EEFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border, width: 1.3),
      ),
      clipBehavior: Clip.antiAlias,
      child: localBytes != null
          ? Image.memory(localBytes, fit: BoxFit.cover)
          : signedUrl != null && signedUrl.trim().isNotEmpty
              ? Image.network(
                  signedUrl,
                  key: ValueKey<String>(signedUrl),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Center(
                    child: Text(
                      initial,
                      style: TextStyle(
                        color: _blue,
                        fontSize: size * .36,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                )
              : Center(
                  child: Text(
                    initial,
                    style: TextStyle(
                      color: _blue,
                      fontSize: size * .36,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
    );
  }

  Widget _pharmacistTile(_PharmacistProfileRow row, RenmaAppLanguage lang) {
    final subtitle = <String>[
      row.specialty,
      row.strengthLabel,
    ].where((value) => value.trim().isNotEmpty).join(' • ');
    final uploadingPhoto = _uploadingPharmacistId == row.staffId;
    final hasCert =
        row.certificatePath != null && row.certificatePath!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFD),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  InkWell(
                    onTap: _canEdit && !_saving && !uploadingPhoto
                        ? () => _uploadPharmacistAvatarDirect(row)
                        : null,
                    borderRadius: BorderRadius.circular(16),
                    child: _pharmacistAvatarWidget(
                      name: row.name,
                      localBytes: _localPharmacistAvatars[row.staffId],
                      signedUrl: _pharmacistAvatarUrls[row.staffId],
                      size: 62,
                    ),
                  ),
                  if (_canEdit)
                    PositionedDirectional(
                      end: -5,
                      bottom: -5,
                      child: Tooltip(
                        message: _tr(
                          lang,
                          'گۆڕینی وێنەی دەرمانساز',
                          'تغيير صورة الصيدلي',
                          'Change Pharmacist Photo',
                        ),
                        child: Material(
                          color: Colors.white,
                          elevation: 2,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                            side: const BorderSide(color: _border),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: _saving || uploadingPhoto
                                ? null
                                : () => _uploadPharmacistAvatarDirect(row),
                            child: SizedBox(
                              width: 26,
                              height: 26,
                              child: uploadingPhoto
                                  ? const Padding(
                                      padding: EdgeInsets.all(5),
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: _navy,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.photo_camera_outlined,
                                      size: 14,
                                      color: _navy,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      row.name,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        _chip(
                          row.serviceYears == null
                              ? _tr(
                                  lang,
                                  'ساڵانی خزمەت: دیاری نەکراوە',
                                  'سنوات الخدمة: غير محددة',
                                  'Service Years: Not set',
                                )
                              : '${_tr(lang, 'ساڵانی خزمەت', 'سنوات الخدمة', 'Service Years')}: ${row.serviceYears}',
                          _blue,
                        ),
                        _chip(
                          row.degreeTitle == null ||
                                  row.degreeTitle!.trim().isEmpty
                              ? _tr(
                                  lang,
                                  'بڕوانامە: دیاری نەکراوە',
                                  'الشهادة: غير محددة',
                                  'Degree: Not set',
                                )
                              : row.degreeTitle!,
                          const Color(0xFF8B5CF6),
                        ),
                        _chip(
                          hasCert
                              ? _tr(
                                  lang,
                                  'فایلی بڕوانامە ✓',
                                  'ملف الشهادة ✓',
                                  'Certificate ✓',
                                )
                              : _tr(
                                  lang,
                                  'فایلی بڕوانامە دانەنراوە',
                                  'لم يتم رفع الشهادة',
                                  'No Certificate',
                                ),
                          hasCert ? _green : _muted,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_canEdit) ...<Widget>[
            const SizedBox(height: 12),
            const Divider(height: 1, color: _border),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: _saving ? null : () => _editPharmacist(row),
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(
                    _tr(
                      lang,
                      'دەستکاری ناو، خزمەت و بڕوانامە',
                      'تعديل الاسم والخدمة والشهادة',
                      'Edit Name, Service & Degree',
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _saving || uploadingPhoto
                      ? null
                      : () => _uploadPharmacistAvatarDirect(row),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _navy,
                    side: const BorderSide(color: _border),
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                  icon: uploadingPhoto
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.photo_camera_outlined, size: 18),
                  label: Text(
                    _tr(
                      lang,
                      'گۆڕینی وێنەی پرۆفایل',
                      'تغيير صورة الملف',
                      'Change Profile Photo',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _logo({required double size}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFFEAF2FF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: _localLogoBytes != null
          ? Image.memory(
              _localLogoBytes!,
              fit: BoxFit.cover,
            )
          : _imageSignedUrl == null
              ? Icon(
                  Icons.local_pharmacy_outlined,
                  size: size * .46,
                  color: _blue,
                )
              : Image.network(
                  _imageSignedUrl!,
                  key: ValueKey<String>(_imageSignedUrl!),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Icon(
                    Icons.local_pharmacy_outlined,
                    size: size * .46,
                    color: _blue,
                  ),
                ),
    );
  }

  Widget _card({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, color: _blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }

  Widget _chip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .22)),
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

  Widget _errorCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFCCD3)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: Color(0xFFD93B4D)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: Color(0xFFD93B4D)),
            ),
          ),
        ],
      ),
    );
  }
}

class _UploadedFile {
  const _UploadedFile({
    required this.path,
    required this.bytes,
  });

  final String path;
  final Uint8List bytes;
}

class _PharmacistProfileRow {
  const _PharmacistProfileRow({
    required this.staffId,
    required this.name,
    required this.specialty,
    required this.specialty2,
    required this.serviceStartDate,
    required this.serviceYears,
    required this.degreeTitle,
    required this.certificatePath,
    this.doctorId,
    this.profileId,
    this.avatarPath,
  });

  factory _PharmacistProfileRow.fromMap(Map<String, dynamic> map) {
    final yearsRaw = map['service_years'];
    return _PharmacistProfileRow(
      staffId: (map['staff_id'] ?? '').toString(),
      name: (map['name'] ?? '').toString(),
      specialty: (map['specialty'] ?? '').toString(),
      specialty2: (map['specialty2'] ?? '').toString(),
      serviceStartDate: map['service_start_date']?.toString(),
      serviceYears: yearsRaw is num
          ? yearsRaw.toInt()
          : int.tryParse(yearsRaw?.toString() ?? ''),
      degreeTitle: map['degree_title']?.toString(),
      certificatePath: map['certificate_path']?.toString(),
      doctorId: map['doctor_id']?.toString(),
      profileId: map['profile_id']?.toString(),
      avatarPath: map['avatar_path']?.toString(),
    );
  }

  final String staffId;
  final String name;
  final String specialty;
  final String specialty2;
  final String? serviceStartDate;
  final int? serviceYears;
  final String? degreeTitle;
  final String? certificatePath;
  final String? doctorId;
  final String? profileId;
  final String? avatarPath;

  String get strengthLabel {
    if (specialty2.trim().isNotEmpty && specialty2.trim() != specialty.trim()) {
      return specialty2.trim();
    }
    return '';
  }
}
