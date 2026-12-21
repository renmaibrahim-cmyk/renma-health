import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DoctorStatisticsScreen extends StatefulWidget {
  final String doctorName;
  final String doctorSpecialty;

  const DoctorStatisticsScreen({
    super.key,
    required this.doctorName,
    required this.doctorSpecialty,
  });

  @override
  State<DoctorStatisticsScreen> createState() =>
      _DoctorStatisticsScreenState();
}

class _DoctorStatisticsScreenState extends State<DoctorStatisticsScreen> {
  static const Color doctorMedicalBlue = Color(0xFF0077B6);
  static const Color doctorDarkBlue = Color(0xFF023E8A);

  bool _isLoading = true;
  String? _errorText;

  // 0 = all time, 1 = year, 2 = month
  int _mode = 0;
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  List<int> _availableYears = [];
  Map<String, dynamic> _stats = {};

  static const List<String> _monthNames = [
    'کانوونی دووەم',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەمموز',
    'ئاب',
    'ئەیلوول',
    'تشرینی یەکەم',
    'تشرینی دووەم',
    'کانوونی یەکەم',
  ];

  @override
  void initState() {
    super.initState();
    _loadStatistics();
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '0').toString()) ?? 0;
  }

  Future<void> _loadStatistics() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorText = null;
      });
    }

    try {
      final params = <String, dynamic>{
        'p_year': _mode == 0 ? null : _selectedYear,
        'p_month': _mode == 2 ? _selectedMonth : null,
      };

      final response = await Supabase.instance.client.rpc(
        'get_my_doctor_statistics',
        params: params,
      );

      final data = response is Map
          ? Map<String, dynamic>.from(response)
          : <String, dynamic>{};

      final yearsRaw = data['available_years'];
      final years = yearsRaw is List
          ? yearsRaw
              .map((e) => int.tryParse(e.toString()))
              .whereType<int>()
              .toList()
          : <int>[];

      years.sort((a, b) => b.compareTo(a));

      if (years.isNotEmpty && !years.contains(_selectedYear)) {
        _selectedYear = years.first;
      }

      if (!mounted) return;
      setState(() {
        _stats = data;
        _availableYears = years;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('ERROR LOADING DOCTOR STATISTICS: $e');
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorText = e.toString();
      });
    }
  }

  String get _periodTitle {
    if (_mode == 0) return 'کۆی گشتی ـ هەموو ساڵ و مانگەکان';
    if (_mode == 1) return 'ئاماری ساڵی $_selectedYear';
    return 'ئاماری ${_monthNames[_selectedMonth - 1]} ـ $_selectedYear';
  }

  List<Map<String, dynamic>> get _series {
    final raw = _stats['series'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String _seriesLabel(int bucket) {
    if (_mode == 0) return bucket.toString();
    if (_mode == 1) {
      if (bucket >= 1 && bucket <= 12) {
        return _monthNames[bucket - 1];
      }
      return bucket.toString();
    }
    return '$bucket';
  }

  Widget _modeButton({
    required int index,
    required IconData icon,
    required String title,
  }) {
    final selected = _mode == index;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: () async {
          if (_mode == index) return;
          setState(() => _mode = index);
          await _loadStatistics();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: selected ? doctorMedicalBlue : Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected
                  ? doctorMedicalBlue
                  : const Color(0xFFD2E2EC),
              width: selected ? 2 : 1.3,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                color: selected ? Colors.white : doctorMedicalBlue,
                size: 30,
              ),
              const SizedBox(height: 7),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected ? Colors.white : doctorDarkBlue,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCard({
    required IconData icon,
    required String title,
    required int value,
    required Color color,
    String? subtitle,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Container(
          constraints: const BoxConstraints(
            minWidth: 220,
            minHeight: 165,
          ),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: color.withValues(alpha: 0.24),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.045),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 33,
                ),
              ),
              const SizedBox(height: 13),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$value',
                style: TextStyle(
                  color: color,
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              if (subtitle != null && subtitle.trim().isNotEmpty) ...[
                const SizedBox(height: 7),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: Colors.black54,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildStatisticsGrid() {
    final cards = <Widget>[
      _statCard(
        icon: Icons.groups_rounded,
        title: 'کۆی نەخۆشەکان',
        value: _asInt(_stats['total_patients']),
        color: const Color(0xFF1565C0),
        subtitle: 'ژمارەی نەخۆشی جیاواز',
      ),
      _statCard(
        icon: Icons.person_add_alt_1_rounded,
        title: 'نەخۆشی نوێ',
        value: _asInt(_stats['new_patients']),
        color: const Color(0xFF00897B),
        subtitle: 'یەکەم تۆماری نەخۆش لەم ماوەیە',
      ),
      _statCard(
        icon: Icons.replay_circle_filled_rounded,
        title: 'Follow-up / دووبارە',
        value: _asInt(_stats['followup_records']),
        color: const Color(0xFF5E35B1),
        subtitle: 'تۆمارەکانی دوای یەکەم سەردان',
      ),
      _statCard(
        icon: Icons.pending_actions_rounded,
        title: 'لەژێر چارەسەر',
        value: _asInt(_stats['ongoing_patients']),
        color: const Color(0xFFEF6C00),
        subtitle: 'دۆخی ongoing',
      ),
      _statCard(
        icon: Icons.check_circle_rounded,
        title: 'چارەسەر تەواوبوو',
        value: _asInt(_stats['completed_patients']),
        color: const Color(0xFF2E7D32),
        subtitle: 'دۆخی completed',
      ),
      _statCard(
        icon: Icons.medication_rounded,
        title: 'تۆماری دەرمان',
        value: _asInt(_stats['prescription_records']),
        color: const Color(0xFFC2185B),
        subtitle: 'تۆمارەکانی کە دەرمانیان هەیە',
      ),
      _statCard(
        icon: Icons.folder_copy_rounded,
        title: 'پشکنین / فایل',
        value: _asInt(_stats['file_records']),
        color: const Color(0xFF0288D1),
        subtitle: 'تۆماری وابەستە بە فایل',
      ),
      _statCard(
        icon: Icons.description_rounded,
        title: 'کۆی تۆمارە پزیشکییەکان',
        value: _asInt(_stats['total_records']),
        color: const Color(0xFF455A64),
        subtitle: 'هەموو تۆمارەکانی ئەم ماوەیە',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1100
            ? 4
            : width >= 760
                ? 3
                : width >= 520
                    ? 2
                    : 1;

        const spacing = 12.0;
        final itemWidth =
            (width - (spacing * (columns - 1))) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map(
                (card) => SizedBox(
                  width: itemWidth,
                  child: card,
                ),
              )
              .toList(),
        );
      },
    );
  }

  Widget _buildActivityChart() {
    final series = _series;

    if (series.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFFD6E5EF)),
        ),
        child: const Column(
          children: [
            Icon(
              Icons.bar_chart_rounded,
              size: 46,
              color: Colors.grey,
            ),
            SizedBox(height: 10),
            Text(
              'هیچ داتایەک بۆ چارت لەم ماوەیەدا نییە',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.black54,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      );
    }

    int maxValue = 1;
    for (final item in series) {
      final value = _asInt(item['records']);
      if (value > maxValue) maxValue = value;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFD6E5EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.bar_chart_rounded,
                color: doctorMedicalBlue,
                size: 30,
              ),
              SizedBox(width: 8),
              Text(
                'چارتی چالاکی',
                style: TextStyle(
                  color: doctorDarkBlue,
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            _mode == 0
                ? 'ژمارەی تۆمارەکان بەپێی ساڵ'
                : _mode == 1
                    ? 'ژمارەی تۆمارەکان بەپێی مانگ'
                    : 'ژمارەی تۆمارەکان بەپێی ڕۆژ',
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 245,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: series.map((item) {
                  final bucket = _asInt(item['bucket']);
                  final value = _asInt(item['records']);
                  final patients = _asInt(item['patients']);
                  final barHeight = 20.0 + (170.0 * value / maxValue);

                  return Container(
                    width: _mode == 1 ? 95 : 64,
                    margin: const EdgeInsets.only(left: 8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '$value',
                          style: const TextStyle(
                            color: doctorDarkBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Tooltip(
                          message:
                              '$value تۆمار • $patients نەخۆش',
                          child: Container(
                            height: barHeight,
                            width: 34,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.bottomCenter,
                                end: Alignment.topCenter,
                                colors: [
                                  doctorDarkBlue,
                                  doctorMedicalBlue,
                                ],
                              ),
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          _seriesLabel(bucket),
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterSelectors() {
    if (_mode == 0) return const SizedBox.shrink();

    final years = _availableYears.isEmpty
        ? <int>[DateTime.now().year]
        : _availableYears;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFFD6E5EF),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              value: years.contains(_selectedYear)
                  ? _selectedYear
                  : years.first,
              decoration: const InputDecoration(
                labelText: 'ساڵ',
                prefixIcon: Icon(
                  Icons.calendar_today_rounded,
                  color: doctorMedicalBlue,
                ),
                border: OutlineInputBorder(),
              ),
              items: years
                  .map(
                    (year) => DropdownMenuItem(
                      value: year,
                      child: Text(
                        '$year',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null) return;
                setState(() => _selectedYear = value);
                await _loadStatistics();
              },
            ),
          ),
          if (_mode == 2) ...[
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _selectedMonth,
                decoration: const InputDecoration(
                  labelText: 'مانگ',
                  prefixIcon: Icon(
                    Icons.calendar_month_rounded,
                    color: doctorMedicalBlue,
                  ),
                  border: OutlineInputBorder(),
                ),
                items: List.generate(
                  12,
                  (index) => DropdownMenuItem(
                    value: index + 1,
                    child: Text(
                      _monthNames[index],
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                onChanged: (value) async {
                  if (value == null) return;
                  setState(() => _selectedMonth = value);
                  await _loadStatistics();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FB),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: doctorDarkBlue,
          elevation: 0.5,
          title: const Text(
            'ئاماری پزیشک',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _loadStatistics,
              icon: const Icon(
                Icons.refresh_rounded,
                color: doctorMedicalBlue,
                size: 29,
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadStatistics,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [doctorDarkBlue, doctorMedicalBlue],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: Colors.white24,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.analytics_rounded,
                        color: Colors.white,
                        size: 42,
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.doctorName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            'پسپۆڕی: ${widget.doctorSpecialty}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _periodTitle,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  _modeButton(
                    index: 0,
                    icon: Icons.all_inclusive_rounded,
                    title: 'کۆی گشتی',
                  ),
                  const SizedBox(width: 9),
                  _modeButton(
                    index: 1,
                    icon: Icons.calendar_today_rounded,
                    title: 'ساڵ',
                  ),
                  const SizedBox(width: 9),
                  _modeButton(
                    index: 2,
                    icon: Icons.calendar_month_rounded,
                    title: 'مانگ',
                  ),
                ],
              ),

              _filterSelectors(),
              const SizedBox(height: 18),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 70),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_errorText != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Colors.red,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'کێشەیەک لە خوێندنەوەی ئامار هەیە',
                        style: TextStyle(
                          color: doctorDarkBlue,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _errorText!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                )
              else ...[
                Row(
                  children: [
                    const Icon(
                      Icons.grid_view_rounded,
                      color: doctorMedicalBlue,
                      size: 29,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _periodTitle,
                      style: const TextStyle(
                        color: doctorDarkBlue,
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildStatisticsGrid(),
                const SizedBox(height: 18),
                _buildActivityChart(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}