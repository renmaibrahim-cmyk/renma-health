import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// RENMA HEALTH — queue attendance & earlier-arrival proposals.
/// This is a separate screen; it never writes doctor notes, prescriptions,
/// appointment_time, appointment_date or appointment status.
/// Every action is authorized on the Supabase server.
class RenmaQueueStaffScreen extends StatefulWidget {
  const RenmaQueueStaffScreen({super.key, this.doctorId});

  /// If provided, show only this doctor's queue (server still checks access).
  final String? doctorId;

  @override
  State<RenmaQueueStaffScreen> createState() => _RenmaQueueStaffScreenState();
}

class _RenmaQueueStaffScreenState extends State<RenmaQueueStaffScreen> {
  final _client = Supabase.instance.client;
  List<Map<String, dynamic>> _doctors = [];
  List<Map<String, dynamic>> _rows = [];
  String? _selectedDoctorId;
  DateTime _day = DateTime.now();
  bool _loading = true;
  bool _working = false;
  String? _error;

  String _v(Map<String, dynamic> m, String key) =>
      (m[key] ?? '').toString().trim();

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  List<Map<String, dynamic>> _maps(dynamic result) {
    if (result is! List) throw StateError('شێوەی وەڵامی Supabase نادروستە.');
    return result.map((element) => Map<String, dynamic>.from(element as Map)).toList();
  }

  @override
  void initState() {
    super.initState();
    _loadDoctors();
  }

  Future<void> _loadDoctors() async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final doctors = _maps(await _client.rpc('renma_queue_staff_doctors_v1'));
      final selected = widget.doctorId ??
          (_selectedDoctorId ?? (doctors.isEmpty ? null : _v(doctors.first, 'doctor_id')));
      if (selected != null && !doctors.any((d) => _v(d, 'doctor_id') == selected)) {
        throw StateError('ئەم پزیشکە ڕێگەی بەکارهێنانی سکرتێری نەداوە.');
      }
      if (!mounted) return;
      setState(() { _doctors = doctors; _selectedDoctorId = selected; });
      await _loadDay();
    } catch (error) {
      if (mounted) setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _loadDay() async {
    if (!mounted) return;
    final id = _selectedDoctorId;
    if (id == null) {
      setState(() { _rows = []; _loading = false; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final result = await _client.rpc('renma_queue_staff_day_v1', params: {
        'p_doctor_id': id, 'p_day': _date(_day),
      });
      if (!mounted) return;
      setState(() => _rows = _maps(result));
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _call(String procedure, Map<String, dynamic> params,
      String success) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await _client.rpc(procedure, params: params);
      await _loadDay();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(success)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('هەڵە: $error'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<bool> _confirm(String title, String message) async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false),
              child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true),
              child: const Text('پشتڕاستکردنەوە')),
        ],
      ),
    ) ?? false;
  }

  Future<void> _mark(Map<String, dynamic> row, String state) async {
    final message = state == 'late'
        ? 'تکایە دڵنیا ببەوە نەخۆشەکە بەڕاستی دواکەوتووە (پێشنیار: پاش ٥ خولەک). نۆرەکەی ناسڕدرێتەوە؛ تەنها ئاگادارکردنەوەی ناو بەرنامەی بۆ دەنێردرێت.'
        : state == 'arrived'
            ? 'ئایا نەخۆشەکە لە نۆرینگە ئامادەیە؟'
            : 'ئایا دەتەوێت دۆخی نەخۆشەکە بگەڕێنیتەوە بۆ ئاسایی؟';
    if (!await _confirm('دۆخی نەخۆش', message)) return;
    await _call('renma_queue_staff_attendance_v1', {
      'p_appointment_id': _v(row, 'id'), 'p_state': state,
    }, 'دۆخی نەخۆش نوێکرایەوە.');
  }

  Future<void> _remind(Map<String, dynamic> row) async {
    if (!await _confirm('ناردنی یادخستنەوە',
        'ئاگادارکردنەوەی ناو بەرنامە بۆ ئەم نەخۆشە بنێردرێت؟')) return;
    await _call('renma_queue_staff_remind_v1', {
      'p_appointment_id': _v(row, 'id'),
    }, 'یادخستنەوەکە نێردرا (لەناو بەرنامە).');
  }

  Future<void> _propose(Map<String, dynamic> missed) async {
    final sourceIndex = _rows.indexOf(missed);
    final candidates = _rows.skip(sourceIndex + 1).where((r) {
      return _v(r, 'id') != _v(missed, 'id') &&
          _v(r, 'attendance') != 'late' &&
          ['pending','booked','confirmed'].contains(_v(r, 'status'));
    }).toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('نەخۆشی دواتر لە لیستەکەدا نییە.')));
      return;
    }
    final selectedId = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('پێشنیاری زووترهاتن بۆ نەخۆشێکی تر'),
        content: SizedBox(
          width: 460,
          height: 340,
          child: ListView.builder(
            itemCount: candidates.length,
            itemBuilder: (_, index) {
              final r = candidates[index];
              return ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(_v(r, 'patient_name')),
                subtitle: Text('کاتی نۆرە: ${_v(r, 'appointment_time')}'),
                onTap: () => Navigator.pop(ctx, _v(r, 'id')),
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx),
          child: const Text('داخستن'))],
      ),
    );
    if (selectedId == null || !mounted) return;
    if (!await _confirm('پشتڕاستکردنەوەی پێشنیار',
        'پێشنیاری زووترهاتن بۆ نەخۆشی هەڵبژێردراو دەنێردرێت. '
        'نۆرەی هیچ کەسێک بە خۆکار ناگۆڕێت.')) return;
    await _call('renma_queue_staff_offer_v1', {
      'p_missed_appointment_id': _v(missed, 'id'),
      'p_target_appointment_id': selectedId,
    }, 'پێشنیارەکە نێردرا؛ چاوەڕوانی وەڵامی نەخۆشە.');
  }

  Future<void> _cancelOffer(Map<String, dynamic> row) async {
    if (!await _confirm('هەڵوەشاندنەوەی پێشنیار',
        'دەتەوێت پێشنیارەکە هەڵبوەشێنیتەوە؟ نەخۆش ئاگادار دەکرێتەوە.')) return;
    await _call('renma_queue_staff_cancel_offer_v1', {
      'p_offer_id': _v(row, 'active_offer_id'),
    }, 'پێشنیارەکە هەڵوەشایەوە.');
  }

  Future<void> _copyPhone(Map<String, dynamic> row) async {
    final phone = _v(row, 'patient_phone');
    if (phone.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: phone));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ژمارەکە کۆپی کرا؛ دەتوانیت پەیوەندی بکەیت.')));
  }

  Widget _card(Map<String, dynamic> row) {
    final attendance = _v(row, 'attendance');
    final status = _v(row, 'status');
    final eligible = ['pending','booked','confirmed'].contains(status);
    final activeOffer = _v(row, 'active_offer_id');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.person_outline, color: Color(0xFF0077B6)),
            const SizedBox(width: 8),
            Expanded(child: Text(_v(row, 'patient_name'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Chip(label: Text(attendance == 'late' ? 'دواکەوتوو'
                : attendance == 'arrived' ? 'ئامادەیە' : status)),
          ]),
          Text('کات: ${_v(row, 'appointment_time')}'),
          if (_v(row, 'patient_phone').isNotEmpty)
            TextButton.icon(
              icon: const Icon(Icons.phone),
              label: Text('کۆپیکردنی ژمارە: ${_v(row, 'patient_phone')}'),
              onPressed: _working ? null : () => _copyPhone(row)),
          if (activeOffer.isNotEmpty)
            Padding(padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('پێشنیار بۆ ${_v(row, 'offer_target_name')} — '
                  '${_v(row, 'offer_status')}',
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          Wrap(spacing: 6, runSpacing: 4, children: [
            OutlinedButton.icon(
              onPressed: _working || !eligible ? null : () => _mark(row, 'arrived'),
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: const Text('ئامادەیە')),
            OutlinedButton.icon(
              onPressed: _working || !eligible ? null : () => _mark(row, 'late'),
              icon: const Icon(Icons.schedule, size: 18),
              label: const Text('دواکەوتووە')),
            TextButton.icon(
              onPressed: _working || !eligible ? null : () => _remind(row),
              icon: const Icon(Icons.notifications_outlined, size: 18),
              label: const Text('یادخستنەوە')),
            if (attendance == 'late' && activeOffer.isEmpty && eligible)
              FilledButton.icon(
                onPressed: _working ? null : () => _propose(row),
                icon: const Icon(Icons.person_add_alt_1, size: 18),
                label: const Text('پێشنیاری نەخۆشی تر')),
            if (activeOffer.isNotEmpty)
              TextButton.icon(
                onPressed: _working ? null : () => _cancelOffer(row),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('هەڵوەشاندنەوەی پێشنیار')),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('بەڕێوەبردنی نۆرە و ئاگادارکردنەوە'),
          actions: [IconButton(
            tooltip: 'نوێکردنەوە', icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadDay)],
        ),
        body: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              const Text('نۆرەی دواکەوتوو ناسڕدرێتەوە. '
                'پێشنیارەکان پێویستیان بە ڕەزامەندی نەخۆش هەیە.',
                textAlign: TextAlign.center),
              const SizedBox(height: 12),
              if (widget.doctorId == null && _doctors.isNotEmpty)
                DropdownButtonFormField<String>(
                  value: _selectedDoctorId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'پزیشک', border: OutlineInputBorder()),
                  items: _doctors.map((d) => DropdownMenuItem<String>(
                    value: _v(d,'doctor_id'),
                    child: Text(_v(d,'doctor_name')))).toList(),
                  onChanged: _working ? null : (value) {
                    if (value == null) return;
                    setState(() => _selectedDoctorId = value);
                    _loadDay();
                  },
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final day = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (day != null && mounted) {
                    setState(() => _day = day);
                    _loadDay();
                  }
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text('ڕۆژ: ${_date(_day)}')),
              const SizedBox(height: 10),
              if (_error != null)
                SelectableText(_error!, style: const TextStyle(color: Colors.red)),
              Expanded(child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _rows.isEmpty
                  ? const Center(child: Text('نۆرەیەک لەم ڕۆژەدا نییە.'))
                  : RefreshIndicator(
                      onRefresh: _loadDay,
                      child: ListView.builder(
                        itemCount: _rows.length,
                        itemBuilder: (_, index) => _card(_rows[index])))),
            ]),
          ),
        )),
      ),
    );
  }
}
