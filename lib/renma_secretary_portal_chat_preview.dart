import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_screen.dart';
import 'renma_secretary_connections_localized.dart';
import 'renma_language.dart';
import 'renma_queue_staff_screen.dart';
import 'renma_queue_patient_inbox.dart';
import 'renma_professional_chat.dart';
import 'renma_smart_ads.dart';
import 'renma_clinic_tickets_module.dart';

// Parses the doctor's written hours without changing the stored schedule.
// Ambiguous/unsupported hours are rejected rather than inventing times.
class _AppointmentTimeSlot {
  const _AppointmentTimeSlot(this.minutes, this.label);
  final int minutes;
  final String label;
}

List<_AppointmentTimeSlot> _appointmentTimeSlots(String source) {
  var text = source.toLowerCase().replaceAll('‌', '')
      .replaceAll('ي', 'ی').replaceAll('ك', 'ک').replaceAll('ة', 'ە')
      .replaceAll(RegExp(r'[\u200e\u200f\u202a-\u202e\u2066-\u2069]'), '');
  const digitSets = ['٠١٢٣٤٥٦٧٨٩', '۰۱۲۳۴۵۶۷۸۹'];
  for (final digits in digitSets) {
    for (var i = 0; i < 10; i++) {
      text = text.replaceAll(digits[i], '$i');
    }
  }
  const marker = r'(?:a\.?\s*m\.?|p\.?\s*m\.?|بەیانی|پێش نیوەڕۆ|دوای نیوەڕۆ|ئێوارە|شەو|صباحاً|صباحا|صباح|مساءً|مساءا|مساء|ص|م)';
  final rangePattern = RegExp(
    r'(\d{1,2})(?:\s*[:：]\s*(\d{2}))?\s*(' + marker + r')?\s*'
    r'(?:-|–|—|تا|بۆ|إلى|الی|الى|to)\s*'
    r'(\d{1,2})(?:\s*[:：]\s*(\d{2}))?\s*(' + marker + r')?',
  );
  final matches = rangePattern.allMatches(text).toList();
  if (matches.isEmpty) return [];
  // Only simple ranges are supported; day-specific schedules need structured data.
  final remainder = text.replaceAll(rangePattern, '')
      .replaceAll(RegExp(r'from|and|لە|له|من|و'), '')
      .replaceAll(RegExp(r'[\s,،;؛/|()]+'), '');
  if (remainder.isNotEmpty) return [];

  int? period(String? value) {
    if (value == null) return null;
    final v = value.replaceAll(RegExp(r'[.\s]'), '');
    return v.startsWith('p') || v.startsWith('م') ||
        v == 'ئێوارە' || v == 'شەو' || v == 'دواینیوەڕۆ' ? 1 : 0;
  }

  final output = <int, _AppointmentTimeSlot>{};
  for (final match in matches) {
    final h1 = int.parse(match[1]!);
    final h2 = int.parse(match[4]!);
    final m1 = int.parse(match[2] ?? '0');
    final m2 = int.parse(match[5] ?? '0');
    final p1 = period(match[3]);
    final p2 = period(match[6]);
    final twelveHour = p1 != null || p2 != null;
    if (m1 > 59 || m2 > 59 || h1 > 23 || h2 > 24 ||
        (h2 == 24 && m2 != 0)) return [];
    if (twelveHour && (h1 < 1 || h1 > 12 || h2 < 1 || h2 > 12)) return [];
    var start = h1 * 60 + m1;
    var end = h2 * 60 + m2;
    if (twelveHour) {
      // A single suffix applies to both ends (e.g. 4–8 PM).
      // Cross-period ranges must state both suffixes (e.g. 11 AM–2 PM).
      start = (h1 % 12 + (p1 ?? p2!) * 12) * 60 + m1;
      end = (h2 % 12 + (p2 ?? p1!) * 12) * 60 + m2;
    }
    // A clinic shift can finish after midnight (e.g. 20:00–02:30).
    // After-midnight slots are offset by +1440 minutes from the shift date.
    if (end == start) return [];
    if (end < start) {
      // Fail closed for ambiguous legacy free-text like "8:00 - 4:00".
      // Explicit AM/PM or zero-padded 24-hour ranges are unambiguous.
      final canonical24Hour = RegExp(
        r'^\s*\d{2}:\d{2}\s*-\s*\d{2}:\d{2}\s*$').hasMatch(text);
      if (!twelveHour && !canonical24Hour) return [];
      end += 24 * 60;
    }
    final markers = '${match[3] ?? ''} ${match[6] ?? ''}';
    String label(int minute) {
      final hour = (minute ~/ 60) % 24;
      final mm = (minute % 60).toString().padLeft(2, '0');
      var value = '${hour.toString().padLeft(2, '0')}:$mm';
      if (twelveHour) {
        final pm = hour >= 12;
        String suffix;
        if (RegExp(r'[ap]').hasMatch(markers)) {
          suffix = pm ? 'PM' : 'AM';
        } else if (RegExp(r'ص|م').hasMatch(markers)) {
          suffix = pm ? 'م' : 'ص';
        } else {
          suffix = pm ? (hour >= 18 ? 'شەو' : 'ئێوارە') : 'بەیانی';
        }
        value = '${hour % 12 == 0 ? 12 : hour % 12}:$mm $suffix';
      }
      // Preserve the doctor's numeral family too.
      for (final digits in digitSets) {
        if (source.split('').any((c) => digits.contains(c))) {
          return value.replaceAllMapped(RegExp(r'\d'), (m) => digits[int.parse(m[0]!)]);
        }
      }
      return value;
    }
    // Include only complete ten-minute slots before the closing time.
    for (var minute = start; minute + 10 <= end; minute += 10) {
      output.putIfAbsent(minute, () => _AppointmentTimeSlot(minute, label(minute)));
    }
  }
  final slots = output.values.toList()..sort((a, b) => a.minutes.compareTo(b.minutes));
  return slots;
}


// RENMA HEALTH — Secretary dashboard (multi-doctor / week view).
// Patient appointment cards only: no notes, prescriptions or medications.
// A server-authorized RPC can mark an approved doctor's confirmed booking as completed.
// Other screens and their existing logic are unchanged.
class RenmaSecretaryPortalQueueScreen extends StatefulWidget {
  const RenmaSecretaryPortalQueueScreen({super.key});

  @override
  State<RenmaSecretaryPortalQueueScreen> createState() =>
      _RenmaSecretaryPortalQueueScreenState();
}

class _RenmaSecretaryPortalQueueScreenState
    extends State<RenmaSecretaryPortalQueueScreen> {
  static const Color _medicalBlue = Color(0xFF0077B6);
  static const Color _darkBlue = Color(0xFF023E8A);

  // Match the language already selected in the doctor/login screens.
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

  String _weekdayName(int index) {
    const arabic = ['السبت', 'الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
    const english = ['Saturday', 'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
    return _tr(_weekdayNames[index], arabic[index], english[index]);
  }

  Future<void> _showLanguagePicker() async {
    final controller = RenmaLanguageScope.read(context);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AnimatedBuilder(
        animation: controller,
        builder: (context, _) => Directionality(
          textDirection: controller.textDirection,
          child: AlertDialog(
            title: Text(_tr('هەڵبژاردنی زمان', 'اختيار اللغة', 'Choose language')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: RenmaAppLanguage.values.map((language) => ListTile(
                title: Text(language.displayName),
                leading: controller.language == language
                    ? const Icon(Icons.check_circle_rounded, color: _medicalBlue)
                    : const Icon(Icons.language_rounded),
                onTap: () async {
                  await controller.setLanguage(language);
                  if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                },
              )).toList(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageButton() {
    final controller = RenmaLanguageScope.watch(context);
    return Tooltip(
      message: _tr('زمان', 'اللغة', 'Language'),
      child: TextButton.icon(
        onPressed: _showLanguagePicker,
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        icon: const Icon(Icons.public_rounded, color: Colors.white),
        label: Text(controller.shortLabel,
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
      ),
    );
  }

  static const int _pageSize = 80; // Faster first page; existing Load more stays available.
  static const Color _waitingGreen = Color(0xFFEDF9F0);
  static const Color _completedGreen = Color(0xFFC3EBCB);
  Timer? _statusPoll;
  final Set<String> _completingIds = <String>{};
  final Set<String> _respondingIds = <String>{};
  static const List<String> _weekdayNames = [
    'شەممە', 'یەکشەممە', 'دووشەممە', 'سێشەممە',
    'چوارشەممە', 'پێنجشەممە', 'هەینی',
  ];
  static const List<Color> _doctorCardColors = [
    Color(0xFFE4F3FC), Color(0xFFEDE9FA), Color(0xFFE6F5EE),
    Color(0xFFFFF2E5), Color(0xFFFCEBF0), Color(0xFFEAF3F4),
  ];

  List<Map<String, dynamic>> _doctors = const [];
  List<Map<String, dynamic>> _appointments = const [];
  String? _selectedDoctorId;
  bool _showTicketsSection = false;
  DateTime _weekStart = _startOfWeek(DateTime.now());
  int? _selectedDayIndex; // null = all days in the selected week.
  bool _loadingDoctors = true;
  bool _loadingAppointments = false;
  bool _hasMoreAppointments = false;
  String? _doctorsError;
  String? _appointmentsError;
  String _search = '';
  String _filter = 'all';
  int _doctorRequestSequence = 0;
  int _appointmentsRequestSequence = 0;

  static DateTime _startOfWeek(DateTime date) {
    final midnight = DateTime(date.year, date.month, date.day);
    // The clinic week starts on Saturday; Dart weekdays start on Monday.
    return midnight.subtract(Duration(days: (date.weekday + 1) % 7));
  }

  static String _dateIso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String _shortDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}';

  static DateTime? _parseBookingDate(String input) {
    final date = input.trim();
    final iso = DateTime.tryParse(date);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final local = RegExp(r'^(\d{2})[-/](\d{2})[-/](\d{4})').firstMatch(date);
    if (local == null) return null;
    final day = int.tryParse(local.group(1)!);
    final month = int.tryParse(local.group(2)!);
    final year = int.tryParse(local.group(3)!);
    if (day == null || month == null || year == null) return null;
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  @override
  void initState() {
    super.initState();
    _loadDoctors();
    // Reflect the doctor's completed appointments without interrupting the view.
    // Very large paged lists keep manual refresh rather than replacing loaded pages.
    _statusPoll = Timer.periodic(const Duration(seconds: 25), (_) {
      if (!mounted || _loadingDoctors || _loadingAppointments ||
          _selectedDoctorId == null || _completingIds.isNotEmpty ||
          _appointments.length > _pageSize) return;
      _loadAppointments(silent: true);
    });
  }

  @override
  void dispose() {
    _statusPoll?.cancel();
    ++_appointmentsRequestSequence;
    ++_doctorRequestSequence;
    super.dispose();
  }

  List<Map<String, dynamic>> _decodeRows(dynamic result) {
    if (result is! List) {
      throw StateError(_tr('شێوازی وەڵامی داتابەیس نەناسراوە.', 'تنسيق استجابة قاعدة البيانات غير معروف.', 'Unknown database response format.'));
    }
    return result.map<Map<String, dynamic>>((item) {
      if (item is! Map) {
        throw StateError(_tr('زانیاری گەڕاوە لە داتابەیس نەناسراوە.', 'البيانات المسترجعة غير معروفة.', 'Unrecognized data received.'));
      }
      return Map<String, dynamic>.from(item);
    }).toList();
  }

  Future<void> _loadDoctors() async {
    final request = ++_doctorRequestSequence;
    setState(() {
      _loadingDoctors = true;
      _doctorsError = null;
    });
    try {
      final client = Supabase.instance.client;
      if (client.auth.currentUser == null) {
        throw StateError(_tr('هەژماری سکرتێر چوونەژوورەوەی نییە.', 'لم يسجل السكرتير الدخول.', 'Secretary is not signed in.'));
      }
      final result = await client.rpc('renma_secretary_assigned_doctors')
          .timeout(const Duration(seconds: 25));
      final doctors = _decodeRows(result);
      if (!mounted || request != _doctorRequestSequence) return;
      final approvedIds = doctors.map((d) => _value(d, 'doctor_id')).toSet();
      final chosenId = approvedIds.contains(_selectedDoctorId)
          ? _selectedDoctorId
          : (doctors.isNotEmpty ? _value(doctors.first, 'doctor_id') : null);
      setState(() {
        _doctors = doctors;
        _selectedDoctorId = chosenId;
        _appointments = const [];
        _hasMoreAppointments = false;
        _selectedDayIndex = null;
        _loadingDoctors = false; // Allow navigation while appointments download.
      });
      if (chosenId != null && chosenId.isNotEmpty) {
        await _loadAppointments();
      } else {
        // Invalidate an in-flight request after the approval has been revoked.
        ++_appointmentsRequestSequence;
      }
    } catch (error) {
      if (!mounted || request != _doctorRequestSequence) return;
      setState(() => _doctorsError = error.toString());
    } finally {
      if (mounted && request == _doctorRequestSequence) {
        setState(() => _loadingDoctors = false);
      }
    }
  }

  Future<void> _loadAppointments({bool loadMore = false, bool silent = false}) async {
    final doctorId = _selectedDoctorId;
    if (doctorId == null || doctorId.isEmpty) return;
    if (loadMore && (_loadingAppointments || !_hasMoreAppointments)) return;
    if (silent && (_loadingAppointments || _appointments.length > _pageSize)) return;
    final request = ++_appointmentsRequestSequence;
    final offset = loadMore ? _appointments.length : 0;
    if (!mounted) return;
    setState(() {
      _loadingAppointments = true;
      _appointmentsError = null;
      if (!loadMore && !silent) {
        _appointments = const [];
        _hasMoreAppointments = false;
      }
    });
    try {
      final result = await Supabase.instance.client.rpc(
        'renma_secretary_doctor_week_appointments_v3',
        params: {
          'p_doctor_id': doctorId,
          'p_week_start': _dateIso(_weekStart),
          'p_week_end': _dateIso(_weekStart.add(const Duration(days: 7))),
          'p_limit': _pageSize,
          'p_offset': offset,
        },
      ).timeout(const Duration(seconds: 25));
      final newRows = _decodeRows(result);
      if (!mounted || request != _appointmentsRequestSequence) return;
      setState(() {
        _appointments = loadMore ? [..._appointments, ...newRows] : newRows;
        _hasMoreAppointments = newRows.length == _pageSize;
      });
    } catch (error) {
      if (!mounted || request != _appointmentsRequestSequence) return;
      setState(() => _appointmentsError = error.toString());
    } finally {
      if (mounted && request == _appointmentsRequestSequence) {
        setState(() => _loadingAppointments = false);
      }
    }
  }

  void _selectDoctor(String doctorId) {
    if (_selectedDoctorId == doctorId) return;
    setState(() {
      _selectedDoctorId = doctorId;
      _selectedDayIndex = null;
    });
    _loadAppointments();
  }

  void _changeWeek(int weeks) {
    setState(() {
      _weekStart = _weekStart.add(Duration(days: 7 * weeks));
      _selectedDayIndex = null;
    });
    _loadAppointments();
  }

  Future<void> _refresh() => _loadDoctors();

  Map<String, dynamic>? _selectedDoctorMap() {
    if (_selectedDoctorId == null) return null;
    for (final d in _doctors) {
      if (_value(d, 'doctor_id') == _selectedDoctorId) return d;
    }
    return null;
  }

  String _secretaryAdAuthorName() {
    if (_selectedDoctorId != null) {
      for (final d in _doctors) {
        if (_value(d, 'doctor_id') == _selectedDoctorId) {
          final docName = _value(d, 'doctor_name');
          if (docName.isNotEmpty) return docName;
        }
      }
    }
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    final fullName = (meta?['full_name'] ?? meta?['fullName'] ?? '').toString().trim();
    if (fullName.isNotEmpty) return fullName;
    return _tr('سکرتێری نۆرینگە', 'سكرتير العيادة', 'Clinic secretary');
  }

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (_) => false,
    );
  }

  String _value(Map<String, dynamic> row, String key) =>
      (row[key] ?? '').toString().trim();

  // Display only: follow the doctor's saved 12/24-hour schedule format.
  // Never change the appointment time stored in Supabase or sent to RPCs.
  String _displayAppointmentTime(Map<String, dynamic> booking, String field) {
    final value = _value(booking, field);
    final schedule = _value(booking, 'doctor_sitting_hours');
    final use12Hour = RegExp(r'\b(?:am|pm)\b', caseSensitive: false)
            .hasMatch(schedule) ||
        RegExp(r'بەیانی|ئێوارە|شەو|دوای نیوەڕۆ|پێش نیوەڕۆ|صباح|مساء')
            .hasMatch(schedule);
    final use24Hour = RegExp(
      r'^\s*\d{1,2}:\d{2}\s*[-–—]\s*\d{1,2}:\d{2}\s*$',
    ).hasMatch(schedule);
    // An ambiguous/legacy schedule does not authorize guessing the format.
    if (!use12Hour && !use24Hour) return value;

    // Do not reinterpret ranges, ambiguous values or free-text appointments.
    final clock = RegExp(r'^(\d{1,2}):(\d{2})(?:\s*(AM|PM))?$',
        caseSensitive: false).firstMatch(value);
    if (clock == null) return value;
    var hour = int.parse(clock.group(1)!);
    final minute = int.parse(clock.group(2)!);
    if (minute > 59) return value;
    final period = clock.group(3)?.toUpperCase();
    if (period != null) {
      if (hour < 1 || hour > 12) return value;
      hour = (hour % 12) + (period == 'PM' ? 12 : 0);
    } else if (hour > 23) {
      return value;
    }
    final mm = minute.toString().padLeft(2, '0');
    if (use12Hour) {
      final h12 = hour % 12 == 0 ? 12 : hour % 12;
      return '$h12:$mm ${hour >= 12 ? 'PM' : 'AM'}';
    }
    return '${hour.toString().padLeft(2, '0')}:$mm';
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pending':
        return _tr('چاوەڕوانی پەسەندکردن', 'بانتظار الموافقة', 'Awaiting approval');
      case 'confirmed':
      case 'booked':
        return _tr('پەسەندکراو', 'مؤكد', 'Confirmed');
      case 'proposed':
        return _tr('کاتی تر پێشنیارکراوە', 'تم اقتراح وقت آخر', 'Another time proposed');
      case 'completed':
        return _tr('تەواوبوو', 'مكتمل', 'Completed');
      case 'rejected':
        return _tr('ڕەتکراوە', 'مرفوض', 'Rejected');
      default:
        return status.isEmpty ? _tr('دیاری نەکراوە', 'غير محدد', 'Not specified') : status;
    }
  }

  bool _matchesFilter(Map<String, dynamic> row) {
    final status = _value(row, 'status');
    if (_filter == 'pending' && status != 'pending' && status != 'proposed') {
      return false;
    }
    if (_filter == 'confirmed' && status != 'confirmed' && status != 'booked') {
      return false;
    }
    if (_filter == 'completed' && status != 'completed') return false;
    if (_selectedDayIndex != null) {
      final date = _parseBookingDate(_value(row, 'appointment_date'));
      if (date == null || _startOfWeek(date) != _weekStart ||
          ((date.weekday + 1) % 7) != _selectedDayIndex) {
        return false;
      }
    }
    final needle = _search.trim().toLowerCase();
    if (needle.isEmpty) return true;
    return _value(row, 'patient_name').toLowerCase().contains(needle) ||
        _value(row, 'patient_phone').toLowerCase().contains(needle) ||
        _value(row, 'appointment_date').toLowerCase().contains(needle);
  }

  Future<void> _markCompleted(Map<String, dynamic> booking) async {
    final id = _value(booking, 'id');
    final doctorId = _value(booking, 'doctor_id');
    final status = _value(booking, 'status');
    if (id.isEmpty || doctorId.isEmpty || _completingIds.contains(id) ||
        (status != 'confirmed' && status != 'booked')) return;

    // Do not silently mark clinical treatment; this is an administrative
    // appointment-completion action and requires deliberate confirmation.
    final accept = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_tr('تەواوکردنی نۆرە', 'إكمال الموعد', 'Complete appointment')),
        content: Text(_tr('نۆرەی ${_value(booking, 'patient_name')} بە «تەواوبوو» تۆمار بکرێت؟', 'هل تريد تسجيل موعد ${_value(booking, 'patient_name')} كمكتمل؟', 'Mark ${_value(booking, 'patient_name')} appointment as completed?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(_tr('بەڵێ، تەواوبوو', 'نعم، مكتمل', 'Yes, complete')),
          ),
        ],
      ),
    );
    if (accept != true || !mounted) return;
    setState(() => _completingIds.add(id));
    try {
      final response = await Supabase.instance.client.rpc(
        'renma_secretary_complete_appointment',
        params: {'p_booking_id': id, 'p_doctor_id': doctorId},
      );
      if (response != 'completed') {
        throw StateError(_tr('نۆرەکە نەگۆڕدرا؛ ڕەنگە دۆخی لەلایەن پزیشکەوە گۆڕابێت.', 'لم يتغير الموعد؛ ربما عدّل الطبيب حالته.', 'Appointment was not updated; the doctor may have changed its status.'));
      }
      if (!mounted) return;
      setState(() {
        _appointments = _appointments.map((item) {
          if (_value(item, 'id') != id ||
              _value(item, 'doctor_id') != doctorId) return item;
          return <String, dynamic>{...item, 'status': 'completed'};
        }).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_tr('نۆرەکە بە «تەواوبوو» تۆمار کرا.', 'تم تسجيل الموعد كمكتمل.', 'Appointment marked as completed.'))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tr('نۆرەکە تەواو نەکرا: $error', 'تعذر إكمال الموعد: $error', 'Unable to complete appointment: $error')),
        backgroundColor: Colors.redAccent,
      ));
    } finally {
      if (mounted) setState(() => _completingIds.remove(id));
    }
  }


  // Secretary's administrative decision is final. The backend verifies the
  // approved active doctor relationship and prevents stale/double responses.
  Future<void> _respondToAppointment(Map<String, dynamic> booking, String action,
      {String? proposedTime}) async {
    final id = _value(booking, 'id');
    if (id.isEmpty || _respondingIds.contains(id) || _completingIds.contains(id)) return;
    setState(() => _respondingIds.add(id));
    try {
      final result = await Supabase.instance.client.rpc(
        'renma_secretary_appointment_response',
        params: {
          'p_booking_id': id,
          'p_action': action,
          'p_expected_version': booking['appointment_response_version'] ?? 0,
          'p_proposed_time': proposedTime,
        },
      ).timeout(const Duration(seconds: 25));
      if (!mounted) return;
      final response = Map<String, dynamic>.from(result as Map);
      if (response['success'] != true) throw StateError('APPOINTMENT_RESPONSE_FAILED');
      // Update only the selected appointment; no second full-page network load.
      setState(() {
        _appointments = _appointments.map((item) {
          if (_value(item, 'id') != id) return item;
          return <String, dynamic>{
            ...item,
            'status': response['status'],
            'proposed_time': response['proposed_time'],
            'appointment_response_version': response['appointment_response_version'],
          };
        }).toList();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        action == 'accept'
          ? _tr('نۆرەکە قبوڵکرا؛ پزیشک پێویستی بە دووبارەکردنەوە نییە.', 'تم قبول الموعد؛ لا يحتاج الطبيب لتأكيده مجدداً.', 'Appointment accepted; no second doctor approval is needed.')
          : action == 'reject'
            ? _tr('نۆرەکە ڕەتکرایەوە.', 'تم رفض الموعد.', 'Appointment rejected.')
            : _tr('کاتی نوێ پێشنیار کرا؛ چاوەڕوانی وەڵامی نەخۆشە.', 'تم اقتراح وقت آخر؛ بانتظار رد المريض.', 'A new time was proposed; waiting for the patient.'),
      )));
    } catch (error) {
      if (!mounted) return;
      final raw = error.toString();
      final message = raw.contains('STALE_REQUEST')
          ? _tr('نۆرەکە گۆڕاوە؛ نوێی بکەرەوە.', 'تغير الموعد؛ حدّث الصفحة.', 'Appointment changed; refresh.')
          : raw.contains('SLOT_TAKEN')
              ? _tr('ئەم کاتە گیراوە؛ کاتی تر هەڵبژێرە.', 'هذا الوقت محجوز؛ اختر وقتاً آخر.', 'This time is taken; choose another.')
              : _tr('کردارەکە سەرکەوتوو نەبوو.', 'تعذر تنفيذ الإجراء.', 'Action failed.');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$message\n$error'), backgroundColor: Colors.redAccent,
      ));
      // Restore the server's latest version only when an action fails.
      await _loadAppointments(silent: true);
    } finally {
      if (mounted) setState(() => _respondingIds.remove(id));
    }
  }

  Future<void> _confirmAppointmentResponse(
      Map<String, dynamic> booking, String action) async {
    final name = _value(booking, 'patient_name');
    final accept = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'accept'
          ? _tr('قبوڵکردنی نۆرە', 'قبول الموعد', 'Accept appointment')
          : _tr('ڕەتکردنەوەی نۆرە', 'رفض الموعد', 'Reject appointment')),
        content: Text(action == 'accept'
          ? _tr('نۆرەی $name قبوڵ بکرێت؟ بڕیارەکەت خۆکارانە لای پزیشک تۆمار دەبێت.',
              'قبول موعد $name؟ سيظهر القرار للطبيب تلقائياً.',
              'Accept $name appointment? The doctor will see this decision automatically.')
          : _tr('نۆرەی $name ڕەت بکرێتەوە؟', 'هل تريد رفض موعد $name؟', 'Reject $name appointment?')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_tr('پشتڕاستکردنەوە', 'تأكيد', 'Confirm'))),
        ],
      ),
    );
    if (accept == true && mounted) await _respondToAppointment(booking, action);
  }

  Future<void> _proposeAppointmentTime(Map<String, dynamic> booking) async {
    // Match the doctor's existing appointment time selector, including its
    // strict parsing of free-text shift hours. No arbitrary time is invented.
    final source = _value(booking, 'doctor_sitting_hours');
    final slots = _appointmentTimeSlots(source)
        .where((slot) => slot.minutes < 24 * 60).toList();
    if (slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        _tr('کاتەکانی دانیشتنی پزیشک ڕوون نین؛ پێشنیاری کاتی نوێ ناکرێت.',
            'ساعات دوام الطبيب غير واضحة؛ لا يمكن اقتراح وقت.',
            'Doctor sitting hours are unclear; a new time cannot be proposed.'),
      )));
      return;
    }
    _AppointmentTimeSlot? choice;
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) {
        return AlertDialog(
          title: Text(_tr('پێشنیاری کاتی تر', 'اقتراح وقت آخر', 'Propose another time')),
          content: SizedBox(width: 420, child: Column(
            mainAxisSize: MainAxisSize.min, children: [
              Text('${_value(booking, 'appointment_date')}\n$source'),
              const SizedBox(height: 8),
              SizedBox(height: 250, width: double.infinity,
                child: ListView.builder(itemCount: slots.length,
                  itemBuilder: (_, index) {
                    final slot = slots[index];
                    return RadioListTile<int>(
                      title: Text(slot.label),
                      value: slot.minutes,
                      groupValue: choice?.minutes,
                      onChanged: (_) => update(() => choice = slot),
                    );
                  })),
              Text(_tr('پێشنیارەکە پێویستی بە وەڵامی نەخۆشە.',
                'الاقتراح يحتاج إلى رد المريض.',
                'The patient must respond to the proposal.')),
            ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel'))),
            FilledButton(onPressed: choice == null ? null :
              () => Navigator.pop(ctx, choice!.label),
              child: Text(_tr('ناردنی پێشنیار', 'إرسال الاقتراح', 'Send proposal'))),
          ],
        );
      }),
    );
    if (selected != null && mounted) {
      await _respondToAppointment(booking, 'propose', proposedTime: selected);
    }
  }

  Widget _buildAppointment(Map<String, dynamic> booking) {
    final id = _value(booking, 'id');
    final name = _value(booking, 'patient_name');
    final age = _value(booking, 'patient_age');
    final phone = _value(booking, 'patient_phone');
    final status = _value(booking, 'status');
    final completed = status == 'completed';
    final completing = _completingIds.contains(id);
    final responding = _respondingIds.contains(id);
    final locked = completing || responding;
    final proposed = _value(booking, 'proposed_time');
    final canRespond = status == 'pending' || status == 'proposed';
    final canComplete = status == 'confirmed' || status == 'booked';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: completed ? _completedGreen : _waitingGreen,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: completed ? const Color(0xFF31975B) : const Color(0xFFB6DEC2),
          width: completed ? 1.8 : 1.1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(completed ? Icons.check_circle_rounded : Icons.person_rounded,
              size: 21, color: const Color(0xFF197447)),
            const SizedBox(width: 8),
            Expanded(child: Text(
              name.isEmpty ? _tr('نەخۆش', 'مريض', 'Patient') : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold,
                color: Color(0xFF145F39),
              ),
            )),
            if (completed)
              Text(_tr('✓ تەواوبوو', '✓ مكتمل', '✓ Completed'),
                style: const TextStyle(fontWeight: FontWeight.w800,
                  color: Color(0xFF146B38), fontSize: 13)),
            if (!completed && canComplete)
              TextButton.icon(
                onPressed: locked ? null : () => _markCompleted(booking),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF176F41),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: completing
                  ? const SizedBox(height: 15, width: 15,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(_tr('تەواوکردن', 'إكمال', 'Complete')),
              ),
          ]),
          const SizedBox(height: 4),
          Wrap(spacing: 16, runSpacing: 3, children: [
            Text(_tr('تەمەن: ${age.isEmpty ? 'دیاری نەکراوە' : '$age ساڵ'}', 'العمر: ${age.isEmpty ? 'غير محدد' : '$age سنة'}', 'Age: ${age.isEmpty ? 'Not specified' : '$age years'}'),
              style: const TextStyle(fontSize: 13, color: Color(0xFF255B3E))),
            Text(_tr('مۆبایل: ${phone.isEmpty ? '—' : phone}', 'الهاتف: ${phone.isEmpty ? '—' : phone}', 'Mobile: ${phone.isEmpty ? '—' : phone}'),
              style: const TextStyle(fontSize: 13, color: Color(0xFF255B3E))),
          ]),
          const SizedBox(height: 5),
          Text('${_value(booking, 'appointment_date')} • '
               '${_displayAppointmentTime(booking, 'appointment_time')} • ${_statusLabel(status)}',
            style: const TextStyle(fontSize: 12, color: _darkBlue)),
          if (status == 'proposed' && proposed.isNotEmpty)
            Text('${_tr('کاتی پێشنیارکراو', 'الوقت المقترح', 'Proposed time')}: ${_displayAppointmentTime(booking, 'proposed_time')}',
              style: const TextStyle(fontWeight: FontWeight.w600, color: _darkBlue)),
          if (canRespond) ...[
            const SizedBox(height: 9),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (status == 'pending')
                ElevatedButton.icon(
                  onPressed: locked ? null : () => _confirmAppointmentResponse(booking, 'accept'),
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: Text(_tr('قبوڵکردن', 'قبول', 'Accept')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF237B47), foregroundColor: Colors.white),
                ),
              OutlinedButton.icon(
                onPressed: locked ? null : () => _proposeAppointmentTime(booking),
                icon: const Icon(Icons.schedule_rounded, size: 17),
                label: Text(_tr('کاتێکی تر', 'وقت آخر', 'Another time')),
              ),
              TextButton.icon(
                onPressed: locked ? null : () => _confirmAppointmentResponse(booking, 'reject'),
                icon: const Icon(Icons.close_rounded, size: 17),
                label: Text(_tr('ڕەتکردنەوە', 'رفض', 'Decline')),
                style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              ),
              if (responding)
                const SizedBox(height: 19, width: 19,
                  child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ],
        ],
      ),
    );
  }

  Widget _doctorSelector() {
    if (_loadingDoctors) return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Center(child: CircularProgressIndicator()),
    );
    if (_doctorsError != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_tr('ناوی پزیشکەکان بار نەکرا.', 'تعذر تحميل أسماء الأطباء.', 'Could not load doctors.'),
          style: const TextStyle(color: Colors.redAccent)),
        SelectableText(_doctorsError!),
        TextButton(onPressed: _loadDoctors, child: Text(_tr('دووبارە هەوڵبدە', 'إعادة المحاولة', 'Retry'))),
      ]);
    }
    if (_doctors.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(_tr('هیچ پزیشکێک بۆ ئەم سکرتێرە چالاک نەکراوە.', 'لا يوجد طبيب وافق على هذا السكرتير حتى الآن.', 'No doctor has approved this secretary yet.')),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_tr('پزیشکە پەسەندکەرەکان', 'الأطباء الموافقون', 'Approved doctors'),
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
          color: _darkBlue)),
      const SizedBox(height: 8),
      SizedBox(
        height: 94,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _doctors.length,
          separatorBuilder: (_, index) => const SizedBox(width: 9),
          itemBuilder: (context, index) {
            final doctor = _doctors[index];
            final id = _value(doctor, 'doctor_id');
            final isSelected = id == _selectedDoctorId;
            final doctorName = _value(doctor, 'doctor_name');
            final specialty = _value(doctor, 'specialty');
            return Semantics(
              button: true,
              selected: isSelected,
              child: InkWell(
                onTap: () => _selectDoctor(id),
                borderRadius: BorderRadius.circular(16),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 194,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _doctorCardColors[index % _doctorCardColors.length],
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isSelected ? _darkBlue : Colors.transparent,
                      width: isSelected ? 2.2 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center, children: [
                    Row(children: [
                      const Icon(Icons.medical_services_outlined,
                        color: _darkBlue, size: 20),
                      const SizedBox(width: 6),
                      Expanded(child: Text(doctorName.isEmpty ? _tr('پزیشک', 'طبيب', 'Doctor') : doctorName,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold,
                          color: _darkBlue, fontSize: 14))),
                      if (isSelected) const Icon(Icons.check_circle,
                        size: 18, color: _darkBlue),
                    ]),
                    if (specialty.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(specialty, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.black54)),
                    ],
                  ]),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _weekDaySelector() {
    if (_selectedDoctorId == null || _doctorsError != null) {
      return const SizedBox.shrink();
    }
    final doctor = _doctors.where(
      (d) => _value(d, 'doctor_id') == _selectedDoctorId).toList();
    final chosenName = doctor.isEmpty ? '' : _value(doctor.first, 'doctor_name');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: Text(_tr('نۆرەکانی $chosenName', 'مواعيد $chosenName', '$chosenName appointments'),
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
            color: _darkBlue))),
        IconButton(tooltip: _tr('هەفتەی پێشوو', 'الأسبوع السابق', 'Previous week'),
          onPressed: () => _changeWeek(-1),
          icon: const Icon(Icons.chevron_right_rounded)),
        Text('${_shortDate(_weekStart)} – '
             '${_shortDate(_weekStart.add(const Duration(days: 6)))}',
          style: const TextStyle(fontWeight: FontWeight.bold)),
        IconButton(tooltip: _tr('هەفتەی داهاتوو', 'الأسبوع التالي', 'Next week'),
          onPressed: () => _changeWeek(1),
          icon: const Icon(Icons.chevron_left_rounded)),
      ]),
      const SizedBox(height: 5),
      SizedBox(height: 68, child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 8,
        separatorBuilder: (_, index) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final isAll = index == 0;
          final day = isAll ? null : index - 1;
          final selected = _selectedDayIndex == day;
          final date = isAll ? null : _weekStart.add(Duration(days: day!));
          return InkWell(
            onTap: () => setState(() => _selectedDayIndex = day),
            borderRadius: BorderRadius.circular(13),
            child: Container(
              width: isAll ? 108 : 103,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFFD4E9F8)
                  : _doctorCardColors[(index + 1) % _doctorCardColors.length],
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: selected ? _darkBlue : Colors.transparent,
                  width: selected ? 2 : 1),
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(isAll ? _tr('هەموو ڕۆژەکان', 'كل الأيام', 'All days') : _weekdayName(day!),
                    style: const TextStyle(color: _darkBlue,
                      fontWeight: FontWeight.bold, fontSize: 12)),
                  if (date != null) Text(_shortDate(date),
                    style: const TextStyle(color: Colors.black54,
                      fontSize: 12)),
                ]),
            ),
          );
        },
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final languageController = RenmaLanguageScope.watch(context);
    final visible = _appointments.where(_matchesFilter).toList();
    final selectedDoc = _selectedDoctorMap();
    return Directionality(
      textDirection: languageController.textDirection,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: _darkBlue,
          foregroundColor: Colors.white,
          title: Text(_tr('ڕێنما هێڵس | پانێڵی سکرتێر', 'رينما هيلث | لوحة السكرتير', 'RENMA HEALTH | Secretary portal')),
          actions: [
            _buildLanguageButton(),
            // Queue management is available only after an approved doctor is selected.
            IconButton(
              tooltip: _tr('بەڕێوەبردنی نۆرەکان',
                  'إدارة قائمة الانتظار', 'Manage queue'),
              icon: const Icon(Icons.groups_rounded),
              onPressed: _loadingDoctors || _selectedDoctorId == null
                  ? null
                  : () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => RenmaQueueStaffScreen(
                            doctorId: _selectedDoctorId,
                          ),
                        ),
                      ),
            ),
            IconButton(
              tooltip: _tr('ئاگادارکردنەوەکان',
                  'الإشعارات', 'Notifications'),
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const RenmaQueuePatientInbox(),
                ),
              ),
            ),
            IconButton(
              tooltip: _tr('کۆدی سکرتێر و داواکاری بۆ پزیشک', 'رمز السكرتير وطلبات الأطباء', 'Secretary code and doctor requests'),
              icon: const Icon(Icons.badge_outlined),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 600,
                      maxHeight: 680,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(12),
                      child: RenmaSecretaryConnectionsLocalizedPanel(
                        onConnectionsChanged: _loadDoctors,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: _tr('نوێکردنەوەی نۆرەکان', 'تحديث المواعيد', 'Refresh appointments'),
              onPressed: _loadingDoctors ? null : _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
            IconButton(
              tooltip: _tr('چوونەدەرەوە', 'تسجيل الخروج', 'Log out'),
              onPressed: _logout,
              icon: const Icon(Icons.logout_rounded),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_tr('نۆرەکانی پزیشکی پەیوەستکراو', 'مواعيد الأطباء المرتبطين', 'Connected doctors’ appointments'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                      color: _darkBlue)),
                  const SizedBox(height: 6),
                  Text(_tr('بینین و وەڵامدانەوەی نۆرەکان، بڕینی پلیت و تۆمارکردنی خەرجی؛ دەستکاری تێبینی و دەرمان ڕێگەپێدراو نییە.', 'عرض المواعيد والرد عليها وإصدار التذاكر وتسجيل المصروفات؛ لا يُسمح بتعديل الملاحظات أو الأدوية.', 'View and respond to appointments, issue tickets and log expenses; editing notes or medications is not permitted.'),
                    style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 14),
                  // RENMA CHAT + Smart Ads + Tickets & Expenses toggle
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _showTicketsSection
                              ? const Color(0xFF071F73)
                              : const Color(0xFF0E52D9),
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          _showTicketsSection
                              ? Icons.calendar_month_rounded
                              : Icons.confirmation_number_rounded,
                          size: 19,
                        ),
                        label: Text(
                          _showTicketsSection
                              ? _tr('گەڕانەوە بۆ نۆرەکان', 'العودة للمواعيد', 'Back to appointments')
                              : _tr('پلیت و خەرجی', 'التذاكر والمصروفات', 'Tickets & Expenses'),
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                        onPressed: _loadingDoctors || _selectedDoctorId == null
                            ? null
                            : () => setState(() =>
                                _showTicketsSection = !_showTicketsSection),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        label: Text(_tr('چاتی پیشەیی RENMA',
                            'دردشة RENMA المهنية', 'RENMA Professional Chat')),
                        onPressed: _loadingDoctors || _doctors.isEmpty
                            ? null
                            : () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const RenmaProfessionalChatScreen(),
                                  ),
                                ),
                      ),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0E6B4F),
                        ),
                        icon: const Icon(Icons.campaign_rounded, size: 18),
                        label: Text(_tr('بڵاوکردنەوەی ڕیکلام',
                            'نشر إعلان', 'Publish ad')),
                        onPressed: () => RenmaSmartAdsService.showPublishAdDialog(
                          context,
                          authorRole: 'secretary',
                          authorName: _secretaryAdAuthorName(),
                          doctorId: _selectedDoctorId,
                          defaultCategory: 'privateClinics',
                        ),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                        label: Text(_tr('ڕیکلامەکانم', 'إعلاناتي', 'My ads')),
                        onPressed: () => RenmaSmartAdsService.showMyAdsDialog(
                          context,
                          authorRole: 'secretary',
                          authorName: _secretaryAdAuthorName(),
                          doctorId: _selectedDoctorId,
                          defaultCategory: 'privateClinics',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _doctorSelector(),
                  if (_showTicketsSection) ...[
                    const SizedBox(height: 12),
                    Expanded(
                      child: _selectedDoctorId == null
                          ? Center(
                              child: Text(_tr(
                                'پزیشکێک هەڵبژێرە بۆ بەشی پلیت و خەرجی.',
                                'اختر طبيباً لفتح قسم التذاكر والمصروفات.',
                                'Select a doctor to open Tickets & Expenses.',
                              )),
                            )
                          : SingleChildScrollView(
                              child: RenmaClinicTicketsPanel(
                                key: ValueKey('sec_tickets_$_selectedDoctorId'),
                                doctorId: _selectedDoctorId!,
                                doctorName: selectedDoc != null
                                    ? _value(selectedDoc, 'doctor_name')
                                    : _tr('پزیشک', 'طبيب', 'Doctor'),
                                doctorSpecialty: selectedDoc != null
                                    ? _value(selectedDoc, 'specialty')
                                    : '',
                                isDoctor: false,
                                bookings: _appointments,
                              ),
                            ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    TextField(
                      onChanged: (value) => setState(() => _search = value),
                      decoration: InputDecoration(
                        hintText: _tr('گەڕان بە ناوی نەخۆش، ژمارە یان ڕۆژ', 'بحث بالاسم أو الهاتف أو التاريخ', 'Search patient, phone, or date'),
                        prefixIcon: const Icon(Icons.search_rounded),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(label: Text(_tr('هەموو نۆرەکان', 'كل المواعيد', 'All appointments')),
                          selected: _filter == 'all',
                          onSelected: (_) => setState(() => _filter = 'all')),
                        ChoiceChip(label: Text(_tr('چاوەڕوان', 'قيد الانتظار', 'Pending')),
                          selected: _filter == 'pending',
                          onSelected: (_) => setState(() => _filter = 'pending')),
                        ChoiceChip(label: Text(_tr('پەسەندکراو', 'مؤكد', 'Confirmed')),
                          selected: _filter == 'confirmed',
                          onSelected: (_) => setState(() => _filter = 'confirmed')),
                        ChoiceChip(label: Text(_tr('تەواوبوو', 'مكتمل', 'Completed')),
                          selected: _filter == 'completed',
                          onSelected: (_) => setState(() => _filter = 'completed')),
                      ],
                    ),
                    _weekDaySelector(),
                    const SizedBox(height: 10),
                    Text(_tr('ژمارەی نۆرە دیارەکان: ${visible.length}${_hasMoreAppointments ? ' (نۆرەی زیاتر هەیە)' : ''}', 'المواعيد المعروضة: ${visible.length}${_hasMoreAppointments ? ' (توجد مواعيد إضافية)' : ''}', 'Visible appointments: ${visible.length}${_hasMoreAppointments ? ' (more appointments available)' : ''}'),
                      style: const TextStyle(color: Colors.black54)),
                    const SizedBox(height: 8),
                    Expanded(
                      child: _loadingDoctors || (_loadingAppointments && _appointments.isEmpty)
                        ? const Center(child: CircularProgressIndicator())
                        : _doctorsError != null || _appointmentsError != null
                          ? Center(child: SingleChildScrollView(
                              child: Column(mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.error_outline_rounded,
                                    color: Colors.redAccent, size: 42),
                                  const SizedBox(height: 12),
                                  Text(_tr('نۆرەکان بار نەکران.', 'تعذر تحميل المواعيد.', 'Could not load appointments.')),
                                  const SizedBox(height: 8),
                                  SelectableText(_doctorsError ?? _appointmentsError!,
                                    textAlign: TextAlign.center),
                                  const SizedBox(height: 12),
                                  ElevatedButton(onPressed: _loadDoctors,
                                    child: Text(_tr('دووبارە هەوڵبدە', 'إعادة المحاولة', 'Retry'))),
                                ],
                              ),
                            ))
                          : _selectedDoctorId == null
                            ? Center(child: Text(_tr('پزیشکێک هەڵبژێرە بۆ بینینی نۆرەکان.', 'اختر طبيباً لعرض المواعيد.', 'Select a doctor to view appointments.')))
                            : RefreshIndicator(
                                onRefresh: () => _loadAppointments(),
                                child: ListView.builder(
                                  physics: const AlwaysScrollableScrollPhysics(),
                                  itemCount: visible.length + 1,
                                  itemBuilder: (context, index) {
                                    if (index < visible.length) {
                                      return _buildAppointment(visible[index]);
                                    }
                                    if (_hasMoreAppointments || _loadingAppointments) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 10),
                                        child: Center(child: _loadingAppointments
                                          ? const CircularProgressIndicator()
                                          : OutlinedButton.icon(
                                            onPressed: () => _loadAppointments(loadMore: true),
                                            icon: const Icon(Icons.expand_more),
                                            label: Text(_tr('بارکردنی نۆرەی زیاتر', 'تحميل مواعيد إضافية', 'Load more appointments')),
                                          )),
                                      );
                                    }
                                    if (visible.isEmpty) {
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(vertical: 45),
                                        child: Center(child: Text(_tr('هیچ نۆرەیەک بۆ ئەم ڕۆژە نییە.', 'لا توجد مواعيد لهذا اليوم.', 'No appointments for this day.'))),
                                      );
                                    }
                                    return const SizedBox(height: 6);
                                  },
                                ),
                              ),
                    ),
                  ],
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}
