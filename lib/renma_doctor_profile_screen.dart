// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
// RENMA HEALTH — Doctor profile, phase 2.
// Original core details remain read-only; the optional additional editor
// keeps profile photos/documents and professional data in NEW tables.
import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';

class RenmaDoctorProfileScreen extends StatefulWidget {
  const RenmaDoctorProfileScreen({
    super.key,
    required this.fullName,
    required this.primarySpecialty,
    required this.secondarySpecialty,
    required this.city,
    required this.district,
    required this.clinicAddress,
    required this.phone,
    required this.doctorCode,
  });

  final String fullName;
  final String primarySpecialty;
  final String secondarySpecialty;
  final String city;
  final String district;
  final String clinicAddress;
  final String phone;
  final String doctorCode;

  @override
  State<RenmaDoctorProfileScreen> createState() =>
      _RenmaDoctorProfileScreenState();
}

class _RenmaDoctorProfileScreenState extends State<RenmaDoctorProfileScreen> {
  static const Color _blue = Color(0xFF034167);
  static const Color _gold = Color(0xFFF4C542);
  String? _photoUrl;
  // The existing phase-2 uploader is reused by the circular photo control.
  final _photoEditorKey = GlobalKey<_RenmaDoctorProfilePhase2SectionsState>();

  @override
  void initState() {
    super.initState();
    _loadExistingDoctorPhoto();
  }

  // Only read the authenticated doctor's existing avatar_url.
  // If it is absent or inaccessible, the safe placeholder remains visible.
  Future<void> _loadExistingDoctorPhoto() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    // Phase 2: prefer this doctor's private photo, if one was uploaded.
    // Fall back to the original profiles.avatar_url path unchanged.
    try {
      final doctor = await Supabase.instance.client.from('doctors')
          .select('id').eq('profile_id', user.id).maybeSingle();
      if (doctor != null) {
        final extended = await Supabase.instance.client
            .from('renma_doctor_extended_profiles')
            .select('photo_path').eq('doctor_id', doctor['id']).maybeSingle();
        final path = (extended?['photo_path'] ?? '').toString();
        if (path.isNotEmpty) {
          final signedUrl = await Supabase.instance.client.storage
              .from('renma-doctor-profiles').createSignedUrl(path, 3600);
          if (mounted) setState(() => _photoUrl = signedUrl);
          return;
        }
      }
    } catch (error) {
      debugPrint('RENMA: Optional phase 2 photo not yet available: $error');
    }
    try {
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();
      final url = (profile?['avatar_url'] ?? '').toString().trim();
      if (mounted && url.isNotEmpty &&
          (url.startsWith('https://') || url.startsWith('http://'))) {
        setState(() => _photoUrl = url);
      }
    } catch (error) {
      debugPrint('RENMA: Doctor profile photo could not be loaded: $error');
    }
  }

  String _tr(String ku, String ar, String en) {
    final language = RenmaLanguageScope.read(context).language;
    switch (language) {
      case RenmaAppLanguage.ku:
        return ku;
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
    }
  }

  Widget _photoPlaceholder() => const ColoredBox(
    color: Color(0xFFE7F0F6),
    child: Center(child: Icon(Icons.person_rounded, size: 69, color: _blue)),
  );

  Widget _portrait() {
    return Tooltip(
      message: _tr('بارکردنی وێنەی دکتۆر', 'رفع صورة الطبيب', 'Upload doctor photo'),
      child: Semantics(
        button: true,
        label: _tr('بارکردنی وێنەی دکتۆر', 'رفع صورة الطبيب', 'Upload doctor photo'),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _photoEditorKey.currentState?._uploadPhoto(),
          child: Stack(
            children: [
              Container(
                width: 132,
                height: 132,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _gold, width: 3),
                ),
                child: ClipOval(
                  child: _photoUrl == null
                      ? _photoPlaceholder()
                      : Image.network(
                          _photoUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _photoPlaceholder(),
                        ),
                ),
              ),
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: _blue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(Icons.camera_alt_rounded,
                      color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 21, color: _blue),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                  style: const TextStyle(color: Colors.black54, fontSize: 12,
                      fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                SelectableText(value,
                  style: const TextStyle(
                    color: _blue, fontSize: 16, fontWeight: FontWeight.w700,
                    fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                  )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _blue,
          elevation: 0.5,
          title: Text(_tr('پرۆفایل', 'الملف الشخصي', 'Profile'),
            style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 28),
                    decoration: BoxDecoration(
                      color: _blue,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF14516E),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          child: const CircleAvatar(
                            radius: 24,
                            backgroundColor: Color(0xFF14516E),
                            child: Icon(Icons.health_and_safety_rounded,
                                color: _gold, size: 30),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _portrait(),
                        const SizedBox(height: 15),
                        Text(widget.fullName, textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white, fontSize: 24,
                            fontWeight: FontWeight.w900,
                            fontFamilyFallback: [
                              'Noto Sans Arabic', 'Tahoma', 'Arial',
                            ],
                          )),
                        const SizedBox(height: 6),
                        Text(widget.primarySpecialty,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white,
                              fontSize: 15, fontWeight: FontWeight.w700)),
                        if (widget.secondarySpecialty.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(widget.secondarySpecialty,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70, fontSize: 14)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFE2EAF0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_tr('زانیارییە سەرەکییەکان',
                              'المعلومات الأساسية', 'Basic information'),
                          style: const TextStyle(color: _blue, fontSize: 19,
                              fontWeight: FontWeight.w900)),
                        const Divider(height: 23),
                        _detailRow(Icons.badge_outlined,
                          _tr('ناوی چواری پزیشک', 'اسم الطبيب الكامل',
                              'Doctor full name'), widget.fullName),
                        _detailRow(Icons.medical_services_outlined,
                          _tr('پسپۆڕی سەرەکی', 'التخصص الرئيسي',
                              'Primary specialty'), widget.primarySpecialty),
                        _detailRow(Icons.workspace_premium_outlined,
                          _tr('پسپۆڕی دووەم', 'التخصص الثاني',
                              'Secondary specialty'), widget.secondarySpecialty),
                        _detailRow(Icons.pin_drop_outlined,
                          _tr('شار و ناوچە', 'المدينة والمنطقة',
                              'City and district'),
                          [widget.city, widget.district]
                              .where((v) => v.trim().isNotEmpty).join(' - ')),
                        _detailRow(Icons.place_outlined,
                          _tr('ناونیشانی نۆرینگە', 'عنوان العيادة',
                              'Clinic address'), widget.clinicAddress),
                        _detailRow(Icons.phone_outlined,
                          _tr('ژمارەی پەیوەندی', 'رقم الاتصال',
                              'Contact number'), widget.phone),
                        _detailRow(Icons.verified_outlined,
                          _tr('کۆدی پزیشک', 'رمز الطبيب',
                              'Doctor code'), widget.doctorCode),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  RenmaDoctorProfilePhase2Sections(
                    key: _photoEditorKey,
                    onPhotoChanged: _loadExistingDoctorPhoto,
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

// RENMA HEALTH — Phase 2 editor kept in this same file.
class RenmaDoctorProfilePhase2Sections extends StatefulWidget {
  const RenmaDoctorProfilePhase2Sections({super.key, this.onPhotoChanged});

  final Future<void> Function()? onPhotoChanged;

  @override
  State<RenmaDoctorProfilePhase2Sections> createState() =>
      _RenmaDoctorProfilePhase2SectionsState();
}

class _RenmaDoctorProfilePhase2SectionsState
    extends State<RenmaDoctorProfilePhase2Sections> {
  static const _blue = Color(0xFF034167);
  static const _bucket = 'renma-doctor-profiles';
  static const _maxPhotoBytes = 5 * 1024 * 1024;
  static const _maxDocumentBytes = 10 * 1024 * 1024;
  static const _fontFallback = ['Noto Sans Arabic', 'Tahoma', 'Arial'];

  final _bio = TextEditingController();
  final _years = TextEditingController();
  final _university = TextEditingController();
  final _studyCountry = TextEditingController();
  final _graduationYear = TextEditingController();
  final _degree = TextEditingController();
  final _professionalTitle = TextEditingController();
  final _otherLanguages = TextEditingController();
  final Set<String> _selectedLanguages = {};
  List<String> _services = [];
  List<String> _procedures = [];
  List<Map<String, String>> _conferences = [];
  List<Map<String, dynamic>> _certificates = [];
  String? _doctorId;
  String? _photoPath;
  String? _message;
  bool _loading = true;
  bool _busy = false;

  SupabaseClient get _db => Supabase.instance.client;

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _bio, _years, _university, _studyCountry, _graduationYear,
      _degree, _professionalTitle, _otherLanguages,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  List<String> _strings(dynamic value) {
    if (value is! List) return [];
    return value.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();
  }

  List<Map<String, String>> _conferenceList(dynamic value) {
    if (value is! List) return [];
    return value.whereType<Map>().map((entry) => <String, String>{
      'name': (entry['name'] ?? '').toString(),
      'place': (entry['place'] ?? '').toString(),
      'date': (entry['date'] ?? '').toString(),
      'notes': (entry['notes'] ?? '').toString(),
    }).toList();
  }

  Future<void> _load() async {
    final user = _db.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() {
        _loading = false;
        _message = _tr('تکایە بچۆ ژوورەوە.', 'يرجى تسجيل الدخول.', 'Please sign in.');
      });
      return;
    }
    try {
      // Never trust a doctor id supplied by the UI for writing.
      final doctor = await _db.from('doctors')
          .select('id').eq('profile_id', user.id).maybeSingle();
      if (doctor == null) throw StateError('No doctor account belongs to this user.');
      final id = doctor['id'].toString();
      final details = await _db.from('renma_doctor_extended_profiles')
          .select().eq('doctor_id', id).maybeSingle();
      final files = await _db.from('renma_doctor_certificates')
          .select('id,file_name,mime_type,storage_path,created_at')
          .eq('doctor_id', id).order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _doctorId = id;
        _photoPath = (details?['photo_path'] ?? '').toString();
        _bio.text = (details?['bio'] ?? '').toString();
        _years.text = (details?['experience_years'] ?? '').toString();
        _university.text = (details?['university'] ?? '').toString();
        _studyCountry.text = (details?['study_country'] ?? '').toString();
        _graduationYear.text = (details?['graduation_year'] ?? '').toString();
        _degree.text = (details?['degree'] ?? '').toString();
        _professionalTitle.text = (details?['professional_title'] ?? '').toString();
        _selectedLanguages..clear()..addAll(_strings(details?['languages']));
        _otherLanguages.text = (details?['other_languages'] ?? '').toString();
        _services = _strings(details?['services']);
        _procedures = _strings(details?['procedures']);
        _conferences = _conferenceList(details?['conferences']);
        _certificates = List<Map<String, dynamic>>.from(files);
        _message = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _message = _tr(
          'نەتوانرا زانیارییەکانی قۆناغی دووەم بخوێنرێنەوە. تکایە سەرەتا فایلی SQL ـی قۆناغی دووەم جێبەجێ بکە و مۆڵەتەکان بپشکنە.',
          'تعذّر تحميل بيانات المرحلة الثانية. شغّل ملف SQL المرفق وتحقق من الصلاحيات.',
          'Phase 2 data could not be loaded. Run the supplied SQL migration and check permissions.',
        );
        debugPrint('RENMA profile phase2 load: $error');
      });
    }
  }

  void _notice(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? Colors.red.shade700 : _blue,
    ));
  }

  Future<void> _save() async {
    if (_busy || _doctorId == null) return;
    final years = _years.text.trim().isEmpty ? null : int.tryParse(_years.text.trim());
    final graduation = _graduationYear.text.trim().isEmpty
        ? null : int.tryParse(_graduationYear.text.trim());
    if ((_years.text.trim().isNotEmpty && (years == null || years < 0 || years > 80)) ||
        (_graduationYear.text.trim().isNotEmpty &&
            (graduation == null || graduation < 1900 || graduation > 2100))) {
      _notice(_tr('ساڵەکان بە ژمارەی دروست بنووسە.',
          'أدخل سنوات صحيحة.', 'Enter valid years.'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _db.from('renma_doctor_extended_profiles').upsert({
        'doctor_id': _doctorId,
        'bio': _bio.text.trim(),
        'experience_years': years,
        'university': _university.text.trim(),
        'study_country': _studyCountry.text.trim(),
        'graduation_year': graduation,
        'degree': _degree.text.trim(),
        'professional_title': _professionalTitle.text.trim(),
        'languages': _selectedLanguages.toList()..sort(),
        'other_languages': _otherLanguages.text.trim(),
        'services': _services,
        'procedures': _procedures,
        'conferences': _conferences,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'doctor_id');
      _notice(_tr('زانیارییەکانی پرۆفایل پاشەکەوت کران ✓',
          'تم حفظ معلومات الملف الشخصي ✓', 'Profile information saved ✓'));
    } catch (error) {
      _notice('${_tr('پاشەکەوت نەکرا:', 'فشل الحفظ:', 'Save failed:')} $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // A native browser picker; only the selected file is read into memory.
  Future<html.File?> _pickFile(String acceptedTypes) async {
    final input = html.FileUploadInputElement()..accept = acceptedTypes;
    input.click();
    await input.onChange.first;
    return input.files?.isNotEmpty == true ? input.files!.first : null;
  }

  Future<Uint8List> _fileBytes(html.Blob file) async {
    final reader = html.FileReader();
    reader.readAsArrayBuffer(file);
    await reader.onLoad.first;
    final result = reader.result;
    if (result is Uint8List) return result;
    if (result is ByteBuffer) return result.asUint8List();
    throw StateError('Unsupported file data type: ${result.runtimeType}');
  }

  // iPhone may provide HEIC/HEIF instead of JPG. Convert only when the
  // browser itself can decode the selected image; never upload disguised HEIC.
  // No new dependency or server-side image processing is required.
  Future<Uint8List> _heicToJpeg(html.File file) async {
    final objectUrl = html.Url.createObjectUrlFromBlob(file);
    final image = html.ImageElement();
    final ready = Completer<void>();
    late final StreamSubscription<html.Event> loadSub;
    late final StreamSubscription<html.Event> errorSub;
    loadSub = image.onLoad.listen((_) {
      if (!ready.isCompleted) ready.complete();
    });
    errorSub = image.onError.listen((_) {
      if (!ready.isCompleted) {
        ready.completeError(StateError('The browser cannot decode this HEIC image.'));
      }
    });
    try {
      image.src = objectUrl;
      try {
        await ready.future.timeout(const Duration(seconds: 20));
      } finally {
        await loadSub.cancel();
        await errorSub.cancel();
      }
      final width = image.naturalWidth;
      final height = image.naturalHeight;
      if (width <= 0 || height <= 0) {
        throw StateError('The image has no readable dimensions.');
      }
      // Keep high-quality certificate text while avoiding huge phone canvases.
      const maxSide = 3200;
      final longest = width > height ? width : height;
      final scale = longest > maxSide ? maxSide / longest : 1.0;
      final canvasWidth = (width * scale).round();
      final canvasHeight = (height * scale).round();
      final canvas = html.CanvasElement(width: canvasWidth, height: canvasHeight);
      canvas.context2D.drawImageScaled(image, 0, 0, canvasWidth, canvasHeight);
      final jpg = await canvas.toBlob('image/jpeg', 0.92);
      if (jpg.type != 'image/jpeg') {
        throw StateError('JPEG export is not supported on this device.');
      }
      return _fileBytes(jpg);
    } finally {
      html.Url.revokeObjectUrl(objectUrl);
    }
  }

  Future<void> _uploadPhoto() async {
    if (_busy || _doctorId == null) return;
    final file = await _pickFile('image/jpeg,image/png,image/webp');
    if (file == null) return;
    final fileName = file.name.toLowerCase();
    final ext = fileName.endsWith('.png') ? 'png'
        : fileName.endsWith('.jpg') || fileName.endsWith('.jpeg') ? 'jpg'
        : fileName.endsWith('.webp') ? 'webp' : '';
    if (ext.isEmpty || file.size > _maxPhotoBytes || file.size == 0) {
      _notice(_tr('تەنها وێنەی JPG/PNG/WEBP تا ٥ مێگابایت.',
          'صورة JPG/PNG/WEBP حتى ٥ ميغابايت فقط.',
          'Use a JPG/PNG/WEBP photo up to 5 MB.'), error: true);
      return;
    }
    final user = _db.auth.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    final path = '${user.id}/photos/${DateTime.now().microsecondsSinceEpoch}.$ext';
    var uploaded = false;
    try {
      final data = await _fileBytes(file);
      final mime = ext == 'png' ? 'image/png' : ext == 'webp' ? 'image/webp' : 'image/jpeg';
      await _db.storage.from(_bucket).uploadBinary(path, data,
          fileOptions: FileOptions(contentType: mime, upsert: false));
      uploaded = true;
      await _db.from('renma_doctor_extended_profiles').upsert({
        'doctor_id': _doctorId,
        'photo_path': path,
      }, onConflict: 'doctor_id');
      // The database write succeeded: do not delete this photo if a later
      // display refresh or old-file cleanup fails.
      uploaded = false;
      final oldPath = _photoPath;
      _photoPath = path;
      if (widget.onPhotoChanged != null) {
        try { await widget.onPhotoChanged!(); }
        catch (error) { debugPrint('RENMA doctor photo refresh: $error'); }
      }
      // Remove only an older phase-2 photo belonging to the current account.
      if (oldPath != null && oldPath.startsWith('${user.id}/photos/') && oldPath != path) {
        try { await _db.storage.from(_bucket).remove([oldPath]); } catch (_) {}
      }
      _notice(_tr('وێنەی دکتۆر پاشەکەوت کرا ✓',
          'تم حفظ صورة الطبيب ✓', 'Doctor photo saved ✓'));
    } catch (error) {
      if (uploaded) {
        try { await _db.storage.from(_bucket).remove([path]); } catch (_) {}
      }
      _notice('${_tr('وێنە بارنەکرا:', 'فشل رفع الصورة:', 'Photo upload failed:')} $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _uploadCertificate() async {
    if (_busy || _doctorId == null) return;
    // Explicit formats keep iOS Safari's photo/file picker predictable.
    final file = await _pickFile(
      'application/pdf,image/jpeg,image/png,image/heic,image/heif,'
      '.pdf,.jpg,.jpeg,.png,.heic,.heif',
    );
    if (file == null) return;
    final originalName = file.name;
    final lower = originalName.toLowerCase();
    final isHeic = lower.endsWith('.heic') || lower.endsWith('.heif') ||
        file.type == 'image/heic' || file.type == 'image/heif';
    var ext = isHeic ? 'jpg' : lower.endsWith('.pdf') ? 'pdf'
        : lower.endsWith('.png') ? 'png'
        : lower.endsWith('.jpg') || lower.endsWith('.jpeg') ? 'jpg' : '';
    if (ext.isEmpty) {
      _notice(_tr(
        'فۆرماتی ئەم فایلە پشتگیری ناکرێت. PDF، JPG، PNG یان وێنەی HEIC هەڵبژێرە.',
        'هذه الصيغة غير مدعومة. اختر PDF أو JPG أو PNG أو صورة HEIC.',
        'Unsupported file type. Choose PDF, JPG, PNG or a HEIC photo.'), error: true);
      return;
    }
    if (file.size == 0 || file.size > _maxDocumentBytes) {
      _notice(_tr('فایلەکە دەبێت لە ١٠ مێگابایت کەمتر بێت.',
          'يجب أن يكون الملف أقل من ١٠ ميغابايت.',
          'The file must be 10 MB or smaller.'), error: true);
      return;
    }
    final user = _db.auth.currentUser;
    if (user == null) return;
    setState(() => _busy = true);
    var uploaded = false;
    String? path;
    try {
      Uint8List data;
      var storedName = originalName;
      if (isHeic) {
        try {
          data = await _heicToJpeg(file);
        } catch (error) {
          debugPrint('RENMA HEIC decoding on this browser: $error');
          _notice(_tr(
            'ئایفۆنەکە نەتوانی HEIC بگۆڕێت. تکایە وێنەکە وەک JPG یان PDF پاشەکەوت بکە و دووبارە باری بکە.',
            'تعذّر تحويل HEIC. احفظ الصورة بصيغة JPG أو PDF ثم أعد المحاولة.',
            'This browser could not convert HEIC. Save it as JPG or PDF and retry.'), error: true);
          return;
        }
        storedName = originalName.replaceFirst(
          RegExp(r'\.(heic|heif)$', caseSensitive: false), '.jpg');
        if (storedName == originalName) storedName = '$originalName.jpg';
      } else {
        data = await _fileBytes(file);
      }
      if (data.isEmpty || data.lengthInBytes > _maxDocumentBytes) {
        _notice(_tr('دوای ئامادەکردن، فایلەکە نابێت لە ١٠ مێگابایت زیاتر بێت.',
            'حجم الملف بعد المعالجة يجب ألا يتجاوز ١٠ ميغابايت.',
            'The prepared file must not exceed 10 MB.'), error: true);
        return;
      }
      final mime = ext == 'pdf' ? 'application/pdf'
          : ext == 'png' ? 'image/png' : 'image/jpeg';
      path = '${user.id}/certificates/${DateTime.now().microsecondsSinceEpoch}.$ext';
      await _db.storage.from(_bucket).uploadBinary(path, data,
          fileOptions: FileOptions(contentType: mime, upsert: false));
      uploaded = true;
      await _db.from('renma_doctor_certificates').insert({
        'doctor_id': _doctorId,
        'storage_path': path,
        'file_name': storedName,
        'mime_type': mime,
      });
      uploaded = false; // Database now references this file; preserve it.
      _notice(_tr('بڕوانامەکە بارکرا ✓', 'تم رفع الشهادة ✓', 'Certificate uploaded ✓'));
      try { await _reloadCertificates(); }
      catch (error) {
        debugPrint('RENMA certificate list refresh: $error');
        _notice(_tr('فایلەکە خەزنکرا، بەڵام لیستەکە نوێ نەبووەوە؛ پەڕەکە نوێ بکەرەوە.',
          'تم حفظ الملف، لكن تعذّر تحديث القائمة؛ أعد تحميل الصفحة.',
          'File saved, but the list did not refresh; reload the page.'), error: true);
      }
    } catch (error) {
      if (uploaded && path != null) {
        try { await _db.storage.from(_bucket).remove([path]); } catch (_) {}
      }
      _notice('${_tr('فایلەکە بارنەکرا:', 'فشل رفع الملف:', 'Upload failed:')} $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reloadCertificates() async {
    if (_doctorId == null) return;
    final rows = await _db.from('renma_doctor_certificates')
        .select('id,file_name,mime_type,storage_path,created_at')
        .eq('doctor_id', _doctorId!).order('created_at', ascending: false);
    if (mounted) setState(() => _certificates = List<Map<String, dynamic>>.from(rows));
  }

  Future<void> _viewCertificate(Map<String, dynamic> file) async {
    final mime = (file['mime_type'] ?? '').toString();
    final isImage = mime.startsWith('image/');
    // For PDFs, open the new browser tab synchronously for iOS pop-up rules.
    final tab = isImage ? null : html.window.open('about:blank', '_blank');
    try {
      final signedUrl = await _db.storage.from(_bucket)
          .createSignedUrl(file['storage_path'].toString(), 300);
      if (!mounted) { tab?.close(); return; }
      if (isImage) {
        await showDialog<void>(context: context, builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: Text((file['file_name'] ?? '').toString(),
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700))),
                IconButton(tooltip: _tr('داخستن', 'إغلاق', 'Close'),
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded)),
              ]),
              Flexible(child: InteractiveViewer(
                minScale: 0.5, maxScale: 4,
                child: Image.network(signedUrl, fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(_tr('نەتوانرا وێنەکە پیشان بدرێت.',
                        'تعذّر عرض الصورة.', 'Could not display the image.')))),
              )),
            ]),
          ),
        ));
      } else if (tab != null) {
        tab.location.href = signedUrl;
      } else {
        _notice(_tr('تکایە ڕێگە بە کردنەوەی تاب لە Safari/Chrome بدە.',
            'يرجى السماح بفتح النوافذ في Safari/Chrome.',
            'Allow pop-ups in Safari/Chrome to view the PDF.'), error: true);
      }
    } catch (error) {
      tab?.close();
      _notice('${_tr('کردنەوە سەرکەوتوو نەبوو:', 'تعذّر الفتح:', 'Could not open file:')} $error', error: true);
    }
  }

  Future<void> _removeCertificate(Map<String, dynamic> file) async {
    final confirmed = await showDialog<bool>(context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('سڕینەوەی بڕوانامە', 'حذف الشهادة', 'Delete certificate')),
        content: Text(file['file_name'].toString()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true),
              child: Text(_tr('سڕینەوە', 'حذف', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || _busy || _doctorId == null) return;
    setState(() => _busy = true);
    try {
      // Keep metadata intact if Storage refuses deletion (permissions/error).
      await _db.storage.from(_bucket).remove([file['storage_path'].toString()]);
      await _db.from('renma_doctor_certificates').delete()
          .eq('id', file['id'].toString()).eq('doctor_id', _doctorId!);
      await _reloadCertificates();
      _notice(_tr('بڕوانامەکە سڕایەوە.',
          'تم حذف الشهادة.', 'Certificate deleted.'));
    } catch (error) {
      _notice('${_tr('سڕینەوە سەرکەوتوو نەبوو:', 'فشل الحذف:', 'Delete failed:')} $error', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addListItem(bool procedure) async {
    final editor = TextEditingController();
    final result = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: Text(procedure
          ? _tr('زیادکردنی عملیەت/ڕێکاری پزیشکی', 'إضافة إجراء طبي', 'Add procedure')
          : _tr('زیادکردنی خزمەت', 'إضافة خدمة', 'Add service')),
      content: TextField(controller: editor, maxLength: 180, autofocus: true,
        decoration: InputDecoration(border: const OutlineInputBorder(),
          labelText: _tr('ناو', 'الاسم', 'Name'))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, editor.text.trim()),
            child: Text(_tr('زیادکردن', 'إضافة', 'Add'))),
      ],
    ));
    editor.dispose();
    if (result == null || result.isEmpty || !mounted) return;
    setState(() {
      if (procedure) { _procedures.add(result); }
      else { _services.add(result); }
    });
    _notice(_tr('بۆ پاشەکەوتکردن دوگمەی «پاشەکەوتکردنی زانیاری» دابگرە.',
      'اضغط حفظ المعلومات للاحتفاظ بالتغيير.', 'Press Save information to keep this change.'));
  }

  Future<void> _addConference() async {
    final name = TextEditingController();
    final place = TextEditingController();
    final date = TextEditingController();
    final notes = TextEditingController();
    final entry = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_tr('کۆنفرانس / سیمینار / توێژینەوە',
            'مؤتمر / ندوة / بحث', 'Conference / seminar / research')),
        content: SizedBox(width: 420, child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _entryField(name, _tr('ناوی بەژداری', 'اسم المشاركة', 'Title')),
            _entryField(place, _tr('شوێن', 'المكان', 'Place')),
            _entryField(date, _tr('بەروار (YYYY-MM-DD)', 'التاريخ', 'Date (YYYY-MM-DD)')),
            _entryField(notes, _tr('تێبینی', 'ملاحظات', 'Notes'), lines: 2),
          ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
          FilledButton(onPressed: () {
            if (name.text.trim().isEmpty) return;
            Navigator.pop(ctx, {
              'name': name.text.trim(), 'place': place.text.trim(),
              'date': date.text.trim(), 'notes': notes.text.trim(),
            });
          }, child: Text(_tr('زیادکردن', 'إضافة', 'Add'))),
        ],
      ),
    );
    for (final c in [name, place, date, notes]) { c.dispose(); }
    if (entry != null && mounted) setState(() => _conferences.add(entry));
  }

  Widget _entryField(TextEditingController controller, String label, {int lines = 1}) =>
      Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(
        controller: controller, maxLines: lines, maxLength: lines == 1 ? 160 : 500,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(),
            isDense: true),
      ));

  Widget _panel(String title, IconData icon, List<Widget> children) => Container(
    margin: const EdgeInsets.only(top: 16), padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2EAF0))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Icon(icon, color: _blue), const SizedBox(width: 8),
        Expanded(child: Text(title, style: const TextStyle(color: _blue,
            fontSize: 18, fontWeight: FontWeight.w900,
            fontFamilyFallback: _fontFallback)))]),
      const Divider(height: 26), ...children,
    ]),
  );

  Widget _textField(TextEditingController controller, String label,
      {int lines = 1, TextInputType? keyboardType}) =>
    Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
      controller: controller, maxLines: lines, keyboardType: keyboardType,
      maxLength: lines == 1 ? 180 : 1200,
      decoration: InputDecoration(labelText: label, isDense: true,
          alignLabelWithHint: lines > 1, border: const OutlineInputBorder()),
      style: const TextStyle(fontFamilyFallback: _fontFallback),
    ));

  Widget _listEditor({required bool procedure}) {
    final items = procedure ? _procedures : _services;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < items.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(procedure ? Icons.medical_services_outlined : Icons.check_circle_outline,
              color: _blue),
          title: Text(items[i], style: const TextStyle(fontFamilyFallback: _fontFallback)),
          trailing: IconButton(
              tooltip: _tr('لابردن', 'إزالة', 'Remove'),
              onPressed: _busy ? null : () => setState(() { items.removeAt(i); }),
              icon: const Icon(Icons.close, color: Colors.redAccent)),
        ),
      Align(alignment: AlignmentDirectional.centerStart, child: OutlinedButton.icon(
        onPressed: _busy ? null : () => _addListItem(procedure),
        icon: const Icon(Icons.add),
        label: Text(_tr('زیادکردن', 'إضافة', 'Add')),
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    RenmaLanguageScope.watch(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading)
        const Padding(padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator()))
      else if (_message != null)
        _panel(_tr('قۆناغی دووەم', 'المرحلة الثانية', 'Phase 2'),
          Icons.info_outline, [Text(_message!), const SizedBox(height: 10),
            OutlinedButton.icon(onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: Text(_tr('هەوڵدانەوە', 'إعادة المحاولة', 'Retry')))] )
      else ...[
        _panel(_tr('دەربارە و خوێندن', 'نبذة والدراسة', 'About & education'),
            Icons.school_outlined, [
          _textField(_professionalTitle, _tr('پلەی پیشەیی / تایتڵ',
              'اللقب المهني', 'Professional title')),
          _textField(_bio, _tr('دەربارەی دکتۆر', 'نبذة عن الطبيب', 'About the doctor'), lines: 4),
          _textField(_years, _tr('ساڵانی ئەزموون', 'سنوات الخبرة', 'Years of experience'),
              keyboardType: TextInputType.number),
          _textField(_university, _tr('زانکۆ / کۆلێژ', 'الجامعة / الكلية', 'University / college')),
          _textField(_studyCountry, _tr('وڵاتی خوێندن', 'بلد الدراسة', 'Country of study')),
          _textField(_graduationYear, _tr('ساڵی دەرچوون', 'سنة التخرج', 'Graduation year'),
              keyboardType: TextInputType.number),
          _textField(_degree, _tr('بڕوانامە / پلەی ئەکادیمی', 'الشهادة العلمية', 'Academic degree')),
          Text(_tr('زمانەکانی دکتۆر', 'لغات الطبيب', 'Languages spoken'),
              style: const TextStyle(fontWeight: FontWeight.w700, color: _blue)),
          Wrap(spacing: 8, children: [
            for (final language in ['کوردی', 'العربية', 'English'])
              FilterChip(label: Text(language),
                selected: _selectedLanguages.contains(language),
                onSelected: _busy ? null : (selected) => setState(() {
                  if (selected) { _selectedLanguages.add(language); }
                  else { _selectedLanguages.remove(language); }
                })),
          ]),
          const SizedBox(height: 12),
          _textField(_otherLanguages, _tr('زمانی تر (ئەگەر هەیە)',
              'لغات أخرى (إن وجدت)', 'Other languages (optional)')),
        ]),
        _panel(_tr('خزمەتەکان', 'الخدمات', 'Medical services'),
            Icons.volunteer_activism_outlined, [_listEditor(procedure: false)]),
        _panel(_tr('عملیەت و ڕێکارە پزیشکییەکان', 'الإجراءات والعمليات',
            'Procedures & operations'), Icons.medical_services_outlined,
            [_listEditor(procedure: true)]),
        _panel(_tr('کۆنفرانس و بەژداریی زانستی', 'المؤتمرات والمشاركات العلمية',
            'Conferences & academic activities'), Icons.workspace_premium_outlined, [
          for (var i = 0; i < _conferences.length; i++)
            ListTile(contentPadding: EdgeInsets.zero,
              title: Text(_conferences[i]['name'] ?? ''),
              subtitle: Text([
                _conferences[i]['place'], _conferences[i]['date'], _conferences[i]['notes']
              ].where((v) => v != null && v.isNotEmpty).join(' • ')),
              trailing: IconButton(
                tooltip: _tr('سڕینەوەی بەژداری', 'حذف المشاركة', 'Remove activity'),
                onPressed: _busy ? null : () => setState(() { _conferences.removeAt(i); }),
                icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFF647785)))),
          Align(alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(onPressed: _busy ? null : _addConference,
              icon: const Icon(Icons.add),
              label: Text(_tr('زیادکردنی بەژداری', 'إضافة مشاركة', 'Add activity')))),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: _busy ? const SizedBox(width: 16, height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.save_outlined),
          label: Text(_tr('پاشەکەوتکردنی زانیاری', 'حفظ المعلومات', 'Save information')),
          style: FilledButton.styleFrom(backgroundColor: _blue,
              padding: const EdgeInsets.symmetric(vertical: 16)),
        ),
        _panel(_tr('بڕوانامە و بەڵگەنامەکان', 'الشهادات والمستندات',
            'Certificates & documents'), Icons.file_copy_outlined, [
          Text(_tr(
            'PDF / JPG / PNG تا ١٠ MB. بۆ وێنەکانی HEIC ـی ئایفۆن، هەوڵی گۆڕینیان بۆ JPG دەدرێت. فایلەکان تایبەتن بە هەژماری دکتۆر.',
            'PDF / JPG / PNG حتى ١٠ MB. سنحاول تحويل صور HEIC من iPhone إلى JPG. الملفات خاصة بحساب الطبيب.',
            'PDF / JPG / PNG up to 10 MB. We will try to convert iPhone HEIC photos to JPG. Files are private to the doctor.')),
          const SizedBox(height: 12),
          if (_certificates.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F7FA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                const Icon(Icons.folder_open_outlined, color: Color(0xFF647785)),
                const SizedBox(width: 12),
                Expanded(child: Text(_tr('هێشتا هیچ بڕوانامەیەک بارنەکراوە.',
                    'لم يتم رفع أي شهادة بعد.',
                    'No certificates have been uploaded yet.'),
                    style: const TextStyle(color: Color(0xFF536778)))),
              ]),
            ),
          for (final cert in _certificates)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                border: Border.all(color: const Color(0xFFE2EAF0)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon((cert['mime_type'] ?? '').toString().startsWith('image/')
                        ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
                        color: _blue, size: 25),
                    const SizedBox(width: 10),
                    Expanded(child: Text((cert['file_name'] ?? '').toString(),
                      maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700,
                          color: _blue, fontFamilyFallback: _fontFallback))),
                  ]),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: () => _viewCertificate(cert),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                      label: Text(_tr('بینین', 'عرض', 'View')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _removeCertificate(cert),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: Text(_tr('سڕینەوە', 'حذف', 'Delete')),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF617382)),
                    ),
                  ]),
                ],
              ),
            ),
          const SizedBox(height: 6),
          Align(alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(onPressed: _busy ? null : _uploadCertificate,
              icon: const Icon(Icons.upload_file),
              label: Text(_tr('بارکردنی بڕوانامە', 'رفع شهادة', 'Upload certificate')))),
        ]),
      ],
    ]);
  }
}
