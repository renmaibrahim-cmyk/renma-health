import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DoctorPatientArchiveScreen extends StatefulWidget {
  final String doctorName;
  final String doctorSpecialty;

  const DoctorPatientArchiveScreen({
    super.key,
    required this.doctorName,
    required this.doctorSpecialty,
  });

  @override
  State<DoctorPatientArchiveScreen> createState() =>
      _DoctorPatientArchiveScreenState();
}

class _DoctorPatientArchiveScreenState
    extends State<DoctorPatientArchiveScreen> {
  static const Color doctorMedicalBlue = Color(0xFF0077B6);
  static const Color doctorDarkBlue = Color(0xFF023E8A);

  final TextEditingController _searchController = TextEditingController();

  List<Map<String, dynamic>> _archivePatients = [];
  bool _isLoading = true;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _loadArchive();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadArchive() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorText = null;
      });
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_my_patient_archive',
      );

      final rows = response is List
          ? response
              .map<Map<String, dynamic>>(
                (item) => Map<String, dynamic>.from(item as Map),
              )
              .toList()
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _archivePatients = rows;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('ERROR LOADING DOCTOR PATIENT ARCHIVE: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = e.toString();
      });
    }
  }

  String _formatDate(dynamic raw) {
    final value = (raw ?? '').toString().trim();
    if (value.isEmpty) return '—';

    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      return value.length >= 10 ? value.substring(0, 10) : value;
    }

    return '${parsed.year}-'
        '${parsed.month.toString().padLeft(2, '0')}-'
        '${parsed.day.toString().padLeft(2, '0')}';
  }

  List<Map<String, dynamic>> get _filteredPatients {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _archivePatients;

    return _archivePatients.where((row) {
      final name = (row['patient_name'] ?? '').toString().toLowerCase();
      final phone = (row['patient_phone'] ?? '').toString().toLowerCase();
      return name.contains(query) || phone.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final patients = _filteredPatients;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF7F9FC),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: doctorDarkBlue,
          elevation: 0.5,
          title: const Text(
            'ئەرشیفی نەخۆشەکان',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _loadArchive,
              icon: const Icon(
                Icons.refresh_rounded,
                color: doctorMedicalBlue,
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadArchive,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [doctorDarkBlue, doctorMedicalBlue],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.doctorName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'پسپۆڕی: ${widget.doctorSpecialty}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'لێرە تەنها مێژووی کاری خۆت لەگەڵ نەخۆشەکان پیشان دەدرێت؛ '
                      'ئەرشیفەکە بە نۆرەکانی appointments وابەستە نییە.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'گەڕان بە ناوی نەخۆش یان ژمارەی مۆبایل...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: doctorMedicalBlue,
                  ),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          onPressed: _searchController.clear,
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.grey.shade300,
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.grey.shade300,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_errorText != null)
                _ArchiveMessageCard(
                  icon: Icons.error_outline_rounded,
                  title: 'کێشەیەک لە خوێندنەوەی ئەرشیف هەیە',
                  subtitle: _errorText!,
                  color: Colors.red,
                )
              else if (patients.isEmpty)
                const _ArchiveMessageCard(
                  icon: Icons.folder_off_rounded,
                  title: 'هیچ نەخۆشێک لە ئەرشیفدا نییە',
                  subtitle:
                      'کاتێک کاری پزیشکی بۆ نەخۆش خەزن بکرێت، لێرە دەردەکەوێت.',
                  color: Colors.grey,
                )
              else ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'نەخۆشەکان',
                      style: TextStyle(
                        color: doctorDarkBlue,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF5FB),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${patients.length} نەخۆش',
                        style: const TextStyle(
                          color: doctorMedicalBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ...patients.map((patient) {
                  final phone =
                      (patient['patient_phone'] ?? '').toString().trim();
                  final rawName =
                      (patient['patient_name'] ?? '').toString().trim();
                  final patientName =
                      rawName.isEmpty || rawName == 'نەخۆش'
                          ? 'نەخۆش'
                          : rawName;
                  final recordCount =
                      (patient['record_count'] ?? 0).toString();
                  final lastActivity =
                      _formatDate(patient['last_activity']);
                  final lastVisit =
                      _formatDate(patient['last_visit_date']);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFD6E5EF),
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                _DoctorPatientArchiveDetailScreen(
                              patientName: patientName,
                              patientPhone: phone,
                              doctorName: widget.doctorName,
                              doctorSpecialty:
                                  widget.doctorSpecialty,
                            ),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            const CircleAvatar(
                              radius: 24,
                              backgroundColor: Color(0xFFEAF5FB),
                              child: Icon(
                                Icons.person_rounded,
                                color: doctorMedicalBlue,
                                size: 26,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    patientName,
                                    style: const TextStyle(
                                      color: doctorDarkBlue,
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    phone,
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 12,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 5,
                                    children: [
                                      _ArchiveChip(
                                        icon: Icons.description_rounded,
                                        text: '$recordCount تۆمار',
                                      ),
                                      _ArchiveChip(
                                        icon: Icons.history_rounded,
                                        text:
                                            'دوایین کار: $lastActivity',
                                      ),
                                      if (lastVisit != '—')
                                        _ArchiveChip(
                                          icon:
                                              Icons.calendar_month_rounded,
                                          text:
                                              'دوایین سەردان: $lastVisit',
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const Icon(
                              Icons.chevron_left_rounded,
                              color: doctorMedicalBlue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _DoctorPatientArchiveDetailScreen extends StatefulWidget {
  final String patientName;
  final String patientPhone;
  final String doctorName;
  final String doctorSpecialty;

  const _DoctorPatientArchiveDetailScreen({
    required this.patientName,
    required this.patientPhone,
    required this.doctorName,
    required this.doctorSpecialty,
  });

  @override
  State<_DoctorPatientArchiveDetailScreen> createState() =>
      _DoctorPatientArchiveDetailScreenState();
}

class _DoctorPatientArchiveDetailScreenState
    extends State<_DoctorPatientArchiveDetailScreen> {
  static const Color doctorMedicalBlue = Color(0xFF0077B6);
  static const Color doctorDarkBlue = Color(0xFF023E8A);

  bool _isLoading = true;
  String? _errorText;
  List<Map<String, dynamic>> _history = [];
  int _selectedArchiveTab = 0;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorText = null;
      });
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_my_patient_archive_history',
        params: {'p_phone': widget.patientPhone},
      );

      final rows = response is List
          ? response
              .map<Map<String, dynamic>>(
                (item) => Map<String, dynamic>.from(item as Map),
              )
              .toList()
          : <Map<String, dynamic>>[];

      if (!mounted) return;
      setState(() {
        _history = rows;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('ERROR LOADING PATIENT ARCHIVE HISTORY: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = e.toString();
      });
    }
  }

  String _text(dynamic value) => (value ?? '').toString().trim();

  String _dateFor(Map<String, dynamic> item) {
    final visitDate = _text(item['visit_date']);
    if (visitDate.isNotEmpty) return _dateOnly(visitDate);

    final updatedAt = _text(item['updated_at']);
    if (updatedAt.isNotEmpty) return _dateOnly(updatedAt);

    return _dateOnly(_text(item['created_at']));
  }

  String _dateOnly(String value) {
    if (value.isEmpty) return '—';
    final parsed = DateTime.tryParse(value);
    if (parsed != null) {
      return '${parsed.year}-'
          '${parsed.month.toString().padLeft(2, '0')}-'
          '${parsed.day.toString().padLeft(2, '0')}';
    }
    return value.length >= 10 ? value.substring(0, 10) : value;
  }

  String _sourceLabel(String sourceType) {
    switch (sourceType) {
      case 'manual':
        return 'تۆماری پزیشکی سەربەخۆ ـ بێ فایل';
      case 'appointment':
        return 'سەردان / نۆرە';
      case 'patient_record':
        return 'وابەستە بە پشکنین / فایل';
      default:
        return 'تۆماری پزیشکی';
    }
  }

  IconData _sourceIcon(String sourceType) {
    switch (sourceType) {
      case 'manual':
        return Icons.edit_note_rounded;
      case 'appointment':
        return Icons.event_note_rounded;
      case 'patient_record':
        return Icons.folder_copy_rounded;
      default:
        return Icons.medical_information_rounded;
    }
  }

  Color _sourceColor(String sourceType) {
    switch (sourceType) {
      case 'manual':
        return const Color(0xFF7B1FA2);
      case 'appointment':
        return const Color(0xFF2E7D32);
      case 'patient_record':
        return const Color(0xFF1565C0);
      default:
        return doctorMedicalBlue;
    }
  }

  String _latestNonEmpty(String key) {
    for (final item in _history) {
      final value = _text(item[key]);
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  List<Map<String, dynamic>> get _visibleHistory {
    if (_selectedArchiveTab == 0) return _history;

    if (_selectedArchiveTab == 1) {
      return _history.where((item) {
        return _text(item['diagnosis']).isNotEmpty ||
            _text(item['treatment']).isNotEmpty ||
            _text(item['treatment_status']).isNotEmpty ||
            _text(item['current_session']).isNotEmpty ||
            _text(item['total_sessions']).isNotEmpty ||
            _text(item['next_appointment']).isNotEmpty;
      }).toList();
    }

    if (_selectedArchiveTab == 2) {
      return _history.where((item) {
        return _text(item['medications']).isNotEmpty ||
            _text(item['doctor_notes']).isNotEmpty;
      }).toList();
    }

    return _history.where((item) {
      return _text(item['source_type']) == 'patient_record';
    }).toList();
  }

  Widget _buildSummaryCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        constraints: const BoxConstraints(minHeight: 125),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: color.withValues(alpha: 0.25),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: color,
                size: 30,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.black54,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              value,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w900,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildArchiveTab({
    required int index,
    required IconData icon,
    required String title,
  }) {
    final selected = _selectedArchiveTab == index;

    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedArchiveTab = index),
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 13,
          ),
          decoration: BoxDecoration(
            color: selected ? doctorMedicalBlue : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? doctorMedicalBlue
                  : const Color(0xFFD6E5EF),
              width: selected ? 2 : 1.2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : doctorMedicalBlue,
                size: 27,
              ),
              const SizedBox(height: 6),
              Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  color: selected ? Colors.white : doctorDarkBlue,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final treatmentStatus = _latestNonEmpty('treatment_status');
    final currentSession = _latestNonEmpty('current_session');
    final totalSessions = _latestNonEmpty('total_sessions');
    final nextAppointment = _latestNonEmpty('next_appointment');

    final statusText = treatmentStatus == 'completed'
        ? 'تەواوبووە'
        : treatmentStatus.isEmpty
            ? 'دیاری نەکراوە'
            : 'بەردەوامە';

    final sessionText =
        currentSession.isNotEmpty && totalSessions.isNotEmpty
            ? '$currentSession / $totalSessions'
            : '—';

    final nextAppointmentText = nextAppointment.isEmpty
        ? '—'
        : _dateOnly(nextAppointment);

    final visibleHistory = _visibleHistory;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FB),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: doctorDarkBlue,
          elevation: 0.5,
          title: Text(
            widget.patientName,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _loadHistory,
              icon: const Icon(
                Icons.refresh_rounded,
                color: doctorMedicalBlue,
                size: 28,
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadHistory,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [doctorDarkBlue, doctorMedicalBlue],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: const BoxDecoration(
                        color: Colors.white24,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.patientName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              const Icon(
                                Icons.phone_rounded,
                                color: Colors.white70,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                widget.patientPhone,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Row(
                            children: [
                              const Icon(
                                Icons.medical_services_rounded,
                                color: Colors.white70,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${widget.doctorName} ـ ${widget.doctorSpecialty}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (!_isLoading && _errorText == null && _history.isNotEmpty) ...[
                Row(
                  children: [
                    _buildSummaryCard(
                      icon: treatmentStatus == 'completed'
                          ? Icons.check_circle_rounded
                          : Icons.healing_rounded,
                      title: 'دۆخی چارەسەر',
                      value: statusText,
                      color: treatmentStatus == 'completed'
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFFEF6C00),
                    ),
                    const SizedBox(width: 10),
                    _buildSummaryCard(
                      icon: Icons.format_list_numbered_rounded,
                      title: 'جەلەسە',
                      value: sessionText,
                      color: const Color(0xFF6A1B9A),
                    ),
                    const SizedBox(width: 10),
                    _buildSummaryCard(
                      icon: Icons.event_available_rounded,
                      title: 'موعیدی داهاتوو',
                      value: nextAppointmentText,
                      color: const Color(0xFF00838F),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Row(
                  children: [
                    Icon(
                      Icons.dashboard_customize_rounded,
                      color: doctorMedicalBlue,
                      size: 26,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'بەشەکانی ئەرشیف',
                      style: TextStyle(
                        color: doctorDarkBlue,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _buildArchiveTab(
                      index: 0,
                      icon: Icons.history_rounded,
                      title: 'هەموو مێژوو',
                    ),
                    const SizedBox(width: 8),
                    _buildArchiveTab(
                      index: 1,
                      icon: Icons.medical_information_rounded,
                      title: 'تەشخیص و چارەسەر',
                    ),
                    const SizedBox(width: 8),
                    _buildArchiveTab(
                      index: 2,
                      icon: Icons.medication_rounded,
                      title: 'دەرمان و تێبینی',
                    ),
                    const SizedBox(width: 8),
                    _buildArchiveTab(
                      index: 3,
                      icon: Icons.folder_copy_rounded,
                      title: 'پشکنین و فایل',
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 60),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_errorText != null)
                _ArchiveMessageCard(
                  icon: Icons.error_outline_rounded,
                  title: 'کێشەیەک لە خوێندنەوەی مێژوو هەیە',
                  subtitle: _errorText!,
                  color: Colors.red,
                )
              else if (_history.isEmpty)
                const _ArchiveMessageCard(
                  icon: Icons.history_toggle_off_rounded,
                  title: 'هیچ تۆمارێکی پزیشکی نەدۆزرایەوە',
                  subtitle: 'هێشتا کاری پزیشکی بۆ ئەم نەخۆشە نییە.',
                  color: Colors.grey,
                )
              else if (visibleHistory.isEmpty)
                const _ArchiveMessageCard(
                  icon: Icons.inbox_rounded,
                  title: 'هیچ تۆمارێک لەم بەشەدا نییە',
                  subtitle: 'بەشێکی تر هەڵبژێرە بۆ بینینی تۆمارەکان.',
                  color: doctorMedicalBlue,
                )
              else ...[
                Row(
                  children: [
                    const Icon(
                      Icons.timeline_rounded,
                      color: doctorMedicalBlue,
                      size: 28,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _selectedArchiveTab == 0
                          ? 'هەموو مێژووی کاری پزیشک'
                          : _selectedArchiveTab == 1
                              ? 'تەشخیص و پلانی چارەسەر'
                              : _selectedArchiveTab == 2
                                  ? 'دەرمان و تێبینی'
                                  : 'پشکنین و فایل',
                      style: const TextStyle(
                        color: doctorDarkBlue,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...visibleHistory.map((item) {
                  final sourceType = _text(item['source_type']);
                  final sourceColor = _sourceColor(sourceType);
                  final diagnosis = _text(item['diagnosis']);
                  final treatment = _text(item['treatment']);
                  final medications = _text(item['medications']);
                  final notes = _text(item['doctor_notes']);
                  final status = _text(item['treatment_status']);
                  final currentSession =
                      _text(item['current_session']);
                  final totalSessions =
                      _text(item['total_sessions']);
                  final nextAppointment =
                      _text(item['next_appointment']);
                  final visitTime = _text(item['visit_time']);
                  final visitLocation =
                      _text(item['visit_location']);

                  return Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: sourceColor.withValues(alpha: 0.24),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.035),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: sourceColor.withValues(alpha: 0.11),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                _sourceIcon(sourceType),
                                color: sourceColor,
                                size: 27,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                _sourceLabel(sourceType),
                                style: TextStyle(
                                  color: sourceColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F4F8),
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_month_rounded,
                                    color: Colors.black54,
                                    size: 17,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _dateFor(item),
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (visitTime.isNotEmpty ||
                            visitLocation.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 6,
                            children: [
                              if (visitTime.isNotEmpty)
                                _ArchiveChip(
                                  icon: Icons.schedule_rounded,
                                  text: 'کات: $visitTime',
                                ),
                              if (visitLocation.isNotEmpty)
                                _ArchiveChip(
                                  icon: Icons.location_on_rounded,
                                  text: 'شوێن: $visitLocation',
                                ),
                            ],
                          ),
                        ],
                        if (_selectedArchiveTab == 3) ...[
                          const SizedBox(height: 10),
                          _ArchiveField(
                            title: 'پشکنین / فایل',
                            value:
                                'ئەم تۆمارە بە پشکنین یان فایلێکی نەخۆشەوە بەستراوە.\n'
                                'بەروار: ${_dateFor(item)}',
                            icon: Icons.folder_copy_rounded,
                          ),
                        ],
                        if ((_selectedArchiveTab == 0 ||
                                _selectedArchiveTab == 1) &&
                            diagnosis.isNotEmpty)
                          _ArchiveField(
                            title: 'تەشخیص',
                            value: diagnosis,
                            icon: Icons.biotech_rounded,
                          ),
                        if ((_selectedArchiveTab == 0 ||
                                _selectedArchiveTab == 1) &&
                            treatment.isNotEmpty)
                          _ArchiveField(
                            title: 'پلانی چارەسەر',
                            value: treatment,
                            icon: Icons.healing_rounded,
                          ),
                        if ((_selectedArchiveTab == 0 ||
                                _selectedArchiveTab == 2) &&
                            medications.isNotEmpty)
                          _ArchiveField(
                            title: 'دەرمانەکان',
                            value: medications,
                            icon: Icons.medication_rounded,
                          ),
                        if ((_selectedArchiveTab == 0 ||
                                _selectedArchiveTab == 2) &&
                            notes.isNotEmpty)
                          _ArchiveField(
                            title: 'تێبینی و ڕێنمایی پزیشک',
                            value: notes,
                            icon: Icons.note_alt_rounded,
                          ),
                        if ((_selectedArchiveTab == 0 ||
                                _selectedArchiveTab == 1) &&
                            (status.isNotEmpty ||
                                currentSession.isNotEmpty ||
                                totalSessions.isNotEmpty ||
                                nextAppointment.isNotEmpty)) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (status.isNotEmpty)
                                _ArchiveChip(
                                  icon: status == 'completed'
                                      ? Icons.check_circle_rounded
                                      : Icons.sync_rounded,
                                  text: status == 'completed'
                                      ? 'چارەسەر تەواوبووە'
                                      : 'چارەسەر بەردەوامە',
                                ),
                              if (currentSession.isNotEmpty &&
                                  totalSessions.isNotEmpty)
                                _ArchiveChip(
                                  icon: Icons.format_list_numbered_rounded,
                                  text:
                                      'جەلەسە $currentSession / $totalSessions',
                                ),
                              if (nextAppointment.isNotEmpty)
                                _ArchiveChip(
                                  icon: Icons.event_available_rounded,
                                  text:
                                      'موعیدی داهاتوو: ${_dateOnly(nextAppointment)}',
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ArchiveField extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _ArchiveField({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF7FAFC),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon,
              size: 25,
              color: const Color(0xFF0077B6),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Color(0xFF023E8A),
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    value,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArchiveChip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _ArchiveChip({
    required this.icon,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FB),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 17,
            color: const Color(0xFF0077B6),
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              color: Color(0xFF023E8A),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ArchiveMessageCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;

  const _ArchiveMessageCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade300,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: color),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFF023E8A),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
