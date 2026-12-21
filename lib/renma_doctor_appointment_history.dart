// RENMA HEALTH — Read-only doctor appointment history.
// Added independently. No writes, updates, or deletes.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RenmaDoctorAppointmentHistoryScreen extends StatefulWidget {
  const RenmaDoctorAppointmentHistoryScreen({
    super.key,
    required this.doctorId,
  });

  final String doctorId;

  @override
  State<RenmaDoctorAppointmentHistoryScreen> createState() =>
      _RenmaDoctorAppointmentHistoryScreenState();
}

class _RenmaDoctorAppointmentHistoryScreenState
    extends State<RenmaDoctorAppointmentHistoryScreen> {
  static const int _pageSize = 100;
  static const Color _blue = Color(0xFF023E8A);
  final TextEditingController _searchController = TextEditingController();
  late final TextEditingController _yearController;
  DateTime _selectedDate = DateTime.now();
  bool _wholeYear = false;
  bool _loading = false;
  bool _hasMore = false;
  String? _error;
  List<Map<String, dynamic>> _results = <Map<String, dynamic>>[];
  int _requestVersion = 0;

  @override
  void initState() {
    super.initState();
    _yearController = TextEditingController(text: '${_selectedDate.year}');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  @override
  void dispose() {
    ++_requestVersion;
    _searchController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  String _iso(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _text(Map<String, dynamic> row, String key) =>
      (row[key] ?? '').toString().trim();

  String _status(String status) {
    switch (status) {
      case 'pending': return 'چاوەڕوان';
      case 'confirmed':
      case 'booked': return 'پەسەندکراو';
      case 'completed': return 'تەواوبوو';
      case 'rejected': return 'ڕەتکراوە';
      case 'proposed': return 'کاتێکی تر پێشنیارکراوە';
      default: return status.isEmpty ? 'دیاری نەکراوە' : status;
    }
  }

  // The search is server-filtered, so paging does not hide matching patients.
  // Remove PostgREST filter punctuation from user-entered name/phone text.
  String _safeSearch(String value) => value.trim()
      .replaceAll(RegExp(r'[(),.*%\\]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _load({bool more = false}) async {
    if (_loading || !mounted) return;
    if (more && !_hasMore) return;

    final year = int.tryParse(_yearController.text.trim());
    if (_wholeYear && (year == null || year < 1900 || year > 2100)) {
      setState(() => _error = 'تکایە ساڵێکی دروست لە نێوان 1900 و 2100 بنووسە.');
      return;
    }
    if (Supabase.instance.client.auth.currentUser == null) {
      setState(() => _error = 'پێویستە بە هەژماری پزیشک بچیتە ژوورەوە.');
      return;
    }

    final request = ++_requestVersion;
    final start = _wholeYear
        ? DateTime(year!, 1, 1)
        : DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    final end = _wholeYear
        ? DateTime(year! + 1, 1, 1)
        : DateTime(start.year, start.month, start.day + 1);
    final offset = more ? _results.length : 0;
    final search = _safeSearch(_searchController.text);

    setState(() {
      _loading = true;
      _error = null;
      if (!more) {
        _results = <Map<String, dynamic>>[];
        _hasMore = false;
      }
    });

    try {
      var query = Supabase.instance.client
          .from('appointments')
          .select('id, patient_name, patient_phone, patient_age, '
              'appointment_date, appointment_time, status, created_at')
          .eq('doctor_id', widget.doctorId)
          .gte('appointment_date', _iso(start))
          .lt('appointment_date', _iso(end));
      if (search.isNotEmpty) {
        query = query.or('patient_name.ilike.*$search*,'
            'patient_phone.ilike.*$search*');
      }
      final response = await query
          .order('appointment_date', ascending: false)
          .order('created_at', ascending: false)
          .range(offset, offset + _pageSize - 1);
      if (!mounted || request != _requestVersion) return;
      final rows = List<Map<String, dynamic>>.from(response);
      setState(() {
        _results = more ? <Map<String, dynamic>>[..._results, ...rows] : rows;
        _hasMore = rows.length == _pageSize;
      });
    } catch (error) {
      if (!mounted || request != _requestVersion) return;
      setState(() => _error = 'بارکردنی مێژووی نۆرەکان سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted && request == _requestVersion) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _chooseDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100, 12, 31),
      helpText: 'بەرواری نۆرەکان هەڵبژێرە',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selectedDate = picked;
      _yearController.text = '${picked.year}';
    });
    await _load();
  }

  Widget _filterPanel() {
    return Card(
      elevation: 0,
      color: const Color(0xFFEAF4FD),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              ChoiceChip(
                label: const Text('بەروارێکی دیاریکراو'),
                selected: !_wholeYear,
                onSelected: _loading ? null : (_) { setState(() => _wholeYear = false); _load(); },
              ),
              ChoiceChip(
                label: const Text('هەموو نۆرەکانی ساڵ'),
                selected: _wholeYear,
                onSelected: _loading ? null : (_) { setState(() => _wholeYear = true); _load(); },
              ),
            ]),
            const SizedBox(height: 10),
            if (!_wholeYear)
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: _loading ? null : _chooseDate,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text('هەڵبژاردنی بەروار: ${_iso(_selectedDate)}'),
                ),
              )
            else
              Row(children: [
                const Text('ساڵ:'),
                const SizedBox(width: 8),
                SizedBox(
                  width: 125,
                  child: TextField(
                    controller: _yearController,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    decoration: const InputDecoration(
                      isDense: true,
                      counterText: '',
                      border: OutlineInputBorder(),
                      hintText: '2026',
                    ),
                    onSubmitted: (_) => _load(),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _loading ? null : _load,
                    child: const Text('پیشاندان')),
              ]),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _load(),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                hintText: 'گەڕان بە ناوی نەخۆش یان ژمارەی مۆبایل',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  tooltip: 'گەڕان',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.arrow_forward_rounded),
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _recordCard(Map<String, dynamic> row) {
    final status = _text(row, 'status');
    final completed = status == 'completed';
    return Card(
      elevation: 0,
      color: completed ? const Color(0xFFE8F7E9) : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.person_outline_rounded, color: _blue),
            const SizedBox(width: 8),
            Expanded(child: Text(
              _text(row, 'patient_name').isEmpty ? 'نەخۆش' : _text(row, 'patient_name'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            )),
            Text(_status(status),
              style: TextStyle(fontWeight: FontWeight.w600,
                  color: completed ? Colors.green.shade700 : _blue)),
          ]),
          const SizedBox(height: 5),
          Text('بەروار: ${_text(row, 'appointment_date')}   '
              'کات: ${_text(row, 'appointment_time')}'),
          Text('تەمەن: ${_text(row, 'patient_age')}   '
              'مۆبایل: ${_text(row, 'patient_phone')}'),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          title: const Text('گەڕان لە مێژووی نۆرەکان'),
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(children: [
                _filterPanel(),
                const SizedBox(height: 6),
                Text('ژمارەی نۆرە پیشاندراوەکان: ${_results.length}'
                    '${_hasMore ? ' — زیاتر هەیە' : ''}'),
                const SizedBox(height: 6),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: SelectableText(_error!,
                      style: const TextStyle(color: Colors.red)),
                  ),
                Expanded(
                  child: _loading && _results.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : _results.isEmpty
                          ? const Center(child: Text('هیچ نۆرەیەک بۆ ئەم گەڕانە نەدۆزرایەوە.'))
                          : ListView.builder(
                              itemCount: _results.length + (_hasMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == _results.length) {
                                  return Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: OutlinedButton.icon(
                                      icon: _loading
                                          ? const SizedBox(width: 16, height: 16,
                                              child: CircularProgressIndicator(strokeWidth: 2))
                                          : const Icon(Icons.expand_more),
                                      label: const Text('بارکردنی نۆرەی زیاتر'),
                                      onPressed: _loading ? null : () => _load(more: true),
                                    ),
                                  );
                                }
                                return _recordCard(_results[index]);
                              },
                            ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
