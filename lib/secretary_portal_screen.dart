import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_screen.dart';
import 'renma_secretary_connections_localized.dart';
import 'renma_language.dart';
import 'renma_queue_staff_screen.dart';
import 'renma_queue_patient_inbox.dart';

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

  static const int _pageSize = 250;
  static const Color _waitingGreen = Color(0xFFEDF9F0);
  static const Color _completedGreen = Color(0xFFC3EBCB);
  Timer? _statusPoll;
  final Set<String> _completingIds = <String>{};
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
      final result = await client.rpc('renma_secretary_assigned_doctors');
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
        'renma_secretary_doctor_week_appointments_v2',
        params: {
          'p_doctor_id': doctorId,
          'p_week_start': _dateIso(_weekStart),
          'p_week_end': _dateIso(_weekStart.add(const Duration(days: 7))),
          'p_limit': _pageSize,
          'p_offset': offset,
        },
      );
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

  Widget _buildAppointment(Map<String, dynamic> booking) {
    final id = _value(booking, 'id');
    final name = _value(booking, 'patient_name');
    final age = _value(booking, 'patient_age');
    final phone = _value(booking, 'patient_phone');
    final status = _value(booking, 'status');
    final completed = status == 'completed';
    final completing = _completingIds.contains(id);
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
                style: TextStyle(fontWeight: FontWeight.w800,
                  color: Color(0xFF146B38), fontSize: 13)),
            if (!completed && canComplete)
              TextButton.icon(
                onPressed: completing ? null : () => _markCompleted(booking),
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
          style: TextStyle(color: Colors.redAccent)),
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
        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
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
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(_tr('نۆرەکانی پزیشکی پەیوەستکراو', 'مواعيد الأطباء المرتبطين', 'Connected doctors’ appointments'),
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold,
                      color: _darkBlue)),
                  const SizedBox(height: 6),
                  Text(_tr('بینینی نۆرەکان و تۆمارکردنی تەواوبوون؛ دەستکاری تێبینی و دەرمان ڕێگەپێدراو نییە.', 'عرض المواعيد وتسجيل اكتمالها؛ لا يُسمح بتعديل الملاحظات أو الأدوية.', 'View appointments and mark them completed; editing notes or medications is not permitted.'),
                    style: TextStyle(color: Colors.black54)),
                  const SizedBox(height: 14),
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
                  const SizedBox(height: 12),
                  _doctorSelector(),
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
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}
