import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RenmaHealthStatisticsScreen extends StatefulWidget {
  const RenmaHealthStatisticsScreen({super.key});

  @override
  State<RenmaHealthStatisticsScreen> createState() =>
      _RenmaHealthStatisticsScreenState();
}

class _RenmaHealthStatisticsScreenState
    extends State<RenmaHealthStatisticsScreen> {
  static const Color _darkBlue = Color(0xFF023E8A);
  static const Color _blue = Color(0xFF0077B6);
  static const Color _teal = Color(0xFF00897B);

  // Clear Kurdish/Arabic fallback fonts without adding a new package.
  static const List<String> _clearFontFallback = <String>[
    'Noto Sans Arabic',
    'Tahoma',
    'Arial',
  ];

  TextStyle _clearText({
    required double size,
    Color? color,
    FontWeight weight = FontWeight.w700,
    double? height,
  }) {
    return TextStyle(
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
      fontFamilyFallback: _clearFontFallback,
    );
  }

  bool _loading = true;
  String? _error;
  Map<String, dynamic> _stats = {};

  // 0 = all, 1 = year, 2 = month
  int _mode = 0;
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  List<int> _years = [];

  static const _months = [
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
    _load();
  }

  int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '0').toString()) ?? 0;
  }

  List<Map<String, dynamic>> _list(String key) {
    final value = _stats[key];
    if (value is! List) return [];
    return value
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_renma_global_health_statistics',
        params: {
          'p_year': _mode == 0 ? null : _year,
          'p_month': _mode == 2 ? _month : null,
        },
      );

      final data = response is Map
          ? Map<String, dynamic>.from(response)
          : <String, dynamic>{};

      final rawYears = data['available_years'];
      final years = rawYears is List
          ? rawYears
              .map((e) => int.tryParse(e.toString()))
              .whereType<int>()
              .toList()
          : <int>[];
      years.sort((a, b) => b.compareTo(a));

      if (years.isNotEmpty && !years.contains(_year)) {
        _year = years.first;
      }

      if (!mounted) return;
      setState(() {
        _stats = data;
        _years = years;
        _loading = false;
      });
    } catch (e) {
      debugPrint('ERROR LOADING RENMA HEALTH STATISTICS: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  String get _periodTitle {
    if (_mode == 0) return 'کۆی گشتی ـ هەموو ساڵ و مانگەکان';
    if (_mode == 1) return 'ئاماری ساڵی $_year';
    return 'ئاماری ${_months[_month - 1]} ـ $_year';
  }

  IconData _categoryIcon(String category) {
    if (category.contains('مێشک') || category.contains('دەمار')) {
      return Icons.psychology_rounded;
    }
    if (category.contains('دڵ') || category.contains('خوێن')) {
      return Icons.favorite_rounded;
    }
    if (category.contains('ئێسک') ||
        category.contains('جومگە') ||
        category.contains('شکان')) {
      return Icons.accessibility_new_rounded;
    }
    if (category.contains('شەکرە') || category.contains('هۆرمۆن')) {
      return Icons.water_drop_rounded;
    }
    if (category.contains('سی') || category.contains('هەناسە')) {
      return Icons.air_rounded;
    }
    if (category.contains('گورچیلە')) {
      return Icons.filter_alt_rounded;
    }
    if (category.contains('گوارش')) {
      return Icons.restaurant_rounded;
    }
    if (category.contains('ددان')) {
      return Icons.medical_services_rounded;
    }
    if (category.contains('چاو')) {
      return Icons.visibility_rounded;
    }
    if (category.contains('شێرپەنجە')) {
      return Icons.health_and_safety_rounded;
    }
    return Icons.local_hospital_rounded;
  }

  Color _categoryColor(String category) {
    if (category.contains('دڵ')) return const Color(0xFFC62828);
    if (category.contains('مێشک')) return const Color(0xFF5E35B1);
    if (category.contains('شەکرە')) return const Color(0xFFE65100);
    if (category.contains('ئێسک')) return const Color(0xFF546E7A);
    if (category.contains('سی')) return const Color(0xFF00838F);
    return _blue;
  }

  Widget _modeButton(
    int mode,
    String title,
    IconData icon,
  ) {
    final selected = _mode == mode;
    return Expanded(
      child: InkWell(
        onTap: () async {
          if (_mode == mode) return;
          setState(() => _mode = mode);
          await _load();
        },
        borderRadius: BorderRadius.circular(15),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? _blue : Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: selected ? _blue : const Color(0xFFD4E3EC),
              width: 1.5,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                size: 28,
                color: selected ? Colors.white : _blue,
              ),
              const SizedBox(height: 5),
              Text(
                title,
                style: TextStyle(
                  color: selected ? Colors.white : _darkBlue,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numberCard({
    required String title,
    required int value,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Container(
      constraints: const BoxConstraints(
        minWidth: 210,
        minHeight: 155,
      ),
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: 0.22),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.11),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 31),
          ),
          const SizedBox(height: 11),
          Text(
            title,
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 30,
              height: 1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _numbersGrid() {
    final cards = [
      _numberCard(
        title: 'کۆی نەخۆشەکان',
        value: _int(_stats['total_registered_patients']),
        icon: Icons.groups_rounded,
        color: const Color(0xFF1565C0),
        subtitle: 'هەموو account ـە تۆمارکراوەکانی نەخۆش لە RENMA',
      ),
      _numberCard(
        title: 'کۆی کەیسی نەخۆشی',
        value: _int(_stats['total_disease_cases']),
        icon: Icons.medical_information_rounded,
        color: _teal,
        subtitle: 'هەر نەخۆش + هەر جۆر نەخۆشی یەک کەیسە',
      ),
      _numberCard(
        title: 'نەخۆشی درێژخایەن',
        value: _int(_stats['chronic_patients']),
        icon: Icons.all_inclusive_rounded,
        color: const Color(0xFFEF6C00),
        subtitle: 'ژمارەی نەخۆشی جیاواز بە نەخۆشی درێژخایەن',
      ),
      _numberCard(
        title: 'کۆی تۆمارەکان',
        value: _int(_stats['total_records']),
        icon: Icons.description_rounded,
        color: const Color(0xFF455A64),
        subtitle: 'کۆی تۆمارە پزیشکییەکان لەم ماوەیە',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 1000
            ? 4
            : width >= 650
                ? 2
                : 1;
        const gap = 12.0;
        final itemWidth =
            (width - (gap * (cols - 1))) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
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

  Widget _categorySection() {
    final categories = _list('categories');

    if (categories.isEmpty) {
      return _emptyCard(
        'هێشتا ئاماری جۆرەکانی نەخۆشی نییە',
        Icons.category_rounded,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 1050
            ? 4
            : width >= 720
                ? 3
                : width >= 500
                    ? 2
                    : 1;
        const gap = 10.0;
        final itemWidth =
            (width - (gap * (cols - 1))) / cols;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: categories.map((item) {
            final category =
                (item['category'] ?? 'دیارینەکراو').toString();
            final color = _categoryColor(category);

            return Container(
              width: itemWidth,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(
                  color: color.withValues(alpha: 0.20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      _categoryIcon(category),
                      color: color,
                      size: 29,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category,
                          style: const TextStyle(
                            color: _darkBlue,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_int(item['patients'])} نەخۆش',
                          style: TextStyle(
                            color: color,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${_int(item['cases'])} کەیس',
                          style: const TextStyle(
                            color: Colors.black54,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _diseaseList({
    required String keyName,
    required String emptyText,
  }) {
    final diseases = _list(keyName);
    if (diseases.isEmpty) {
      return _emptyCard(
        emptyText,
        Icons.monitor_heart_rounded,
      );
    }

    return Column(
      children: List.generate(diseases.length, (index) {
        final item = diseases[index];
        final disease = (item['disease'] ?? '').toString();
        final category = (item['category'] ?? '').toString();
        final chronic = item['is_chronic'] == true ||
            keyName == 'chronic_diseases';

        return Container(
          margin: const EdgeInsets.only(bottom: 9),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: chronic
                  ? const Color(0xFFFFD6A5)
                  : const Color(0xFFD8E6EF),
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: chronic
                    ? const Color(0xFFFFF3E0)
                    : const Color(0xFFEAF5FB),
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: chronic
                        ? const Color(0xFFEF6C00)
                        : _blue,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      disease,
                      style: const TextStyle(
                        color: _darkBlue,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    if (category.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        category,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${_int(item['patients'])} نەخۆش',
                    style: const TextStyle(
                      color: _teal,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  Text(
                    '${_int(item['cases'])} کەیس',
                    style: const TextStyle(
                      color: Colors.black54,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _emptyCard(String text, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFD8E6EF)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: Colors.grey),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.black54,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filters() {
    if (_mode == 0) return const SizedBox.shrink();

    final years =
        _years.isEmpty ? <int>[DateTime.now().year] : _years;

    return Container(
      margin: const EdgeInsets.only(top: 11),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: const Color(0xFFD8E6EF)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              value: years.contains(_year) ? _year : years.first,
              decoration: const InputDecoration(
                labelText: 'ساڵ',
                prefixIcon: Icon(
                  Icons.calendar_today_rounded,
                  color: _blue,
                ),
                border: OutlineInputBorder(),
              ),
              items: years
                  .map(
                    (y) => DropdownMenuItem(
                      value: y,
                      child: Text(
                        '$y',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) async {
                if (value == null) return;
                setState(() => _year = value);
                await _load();
              },
            ),
          ),
          if (_mode == 2) ...[
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<int>(
                value: _month,
                decoration: const InputDecoration(
                  labelText: 'مانگ',
                  prefixIcon: Icon(
                    Icons.calendar_month_rounded,
                    color: _blue,
                  ),
                  border: OutlineInputBorder(),
                ),
                items: List.generate(
                  12,
                  (i) => DropdownMenuItem(
                    value: i + 1,
                    child: Text(
                      _months[i],
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                onChanged: (value) async {
                  if (value == null) return;
                  setState(() => _month = value);
                  await _load();
                },
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _title(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: _blue, size: 28),
          const SizedBox(width: 8),
          Text(
            title,
            style: const TextStyle(
              color: _darkBlue,
              fontSize: 19,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = Theme.of(context);
    final clearTextTheme = baseTheme.textTheme.copyWith(
      bodyLarge: baseTheme.textTheme.bodyLarge?.copyWith(
        fontFamilyFallback: _clearFontFallback,
        fontWeight: FontWeight.w600,
      ),
      bodyMedium: baseTheme.textTheme.bodyMedium?.copyWith(
        fontFamilyFallback: _clearFontFallback,
        fontWeight: FontWeight.w600,
      ),
      bodySmall: baseTheme.textTheme.bodySmall?.copyWith(
        fontFamilyFallback: _clearFontFallback,
        fontWeight: FontWeight.w600,
      ),
      titleLarge: baseTheme.textTheme.titleLarge?.copyWith(
        fontFamilyFallback: _clearFontFallback,
        fontWeight: FontWeight.w900,
      ),
      titleMedium: baseTheme.textTheme.titleMedium?.copyWith(
        fontFamilyFallback: _clearFontFallback,
        fontWeight: FontWeight.w800,
      ),
    );

    return Theme(
      data: baseTheme.copyWith(textTheme: clearTextTheme),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FB),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _darkBlue,
          elevation: 0.5,
          title: const Text(
            'ئاماری تەندروستی RENMA',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          actions: [
            IconButton(
              onPressed: _load,
              tooltip: 'نوێکردنەوە',
              icon: const Icon(
                Icons.refresh_rounded,
                color: _blue,
                size: 28,
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF023E8A),
                      Color(0xFF0077B6),
                      Color(0xFF00A896),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 112,
                      height: 112,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white24,
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.public_rounded,
                        color: Colors.white,
                        size: 76,
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'RENMA Health Statistics',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            _periodTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 9),
                          const Text(
                            'ئاماری کۆکراوەی نەخۆشییەکان کە لە ناو سیستەمی RENMA HEALTH تۆمارکراون.',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                              height: 1.45,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  _modeButton(
                    0,
                    'کۆی گشتی',
                    Icons.all_inclusive_rounded,
                  ),
                  const SizedBox(width: 8),
                  _modeButton(
                    1,
                    'ساڵ',
                    Icons.calendar_today_rounded,
                  ),
                  const SizedBox(width: 8),
                  _modeButton(
                    2,
                    'مانگ',
                    Icons.calendar_month_rounded,
                  ),
                ],
              ),
              _filters(),
              const SizedBox(height: 17),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 70),
                  child: Center(
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_error != null)
                _emptyCard(
                  'کێشە لە خوێندنەوەی ئامار:\n$_error',
                  Icons.error_outline_rounded,
                )
              else ...[
                _title(
                  'پوختەی گشتی',
                  Icons.dashboard_rounded,
                ),
                _numbersGrid(),
                const SizedBox(height: 20),

                _title(
                  'ئامار بەپێی بەشی نەخۆشی',
                  Icons.category_rounded,
                ),
                _categorySection(),
                const SizedBox(height: 20),

                _title(
                  'زۆرترین نەخۆشییە تۆمارکراوەکان',
                  Icons.leaderboard_rounded,
                ),
                _diseaseList(
                  keyName: 'top_diseases',
                  emptyText:
                      'هێشتا نەخۆشییەکی تۆمارکراو بۆ ئەم ماوەیە نییە',
                ),
                const SizedBox(height: 20),

                _title(
                  'نەخۆشییە درێژخایەنەکان',
                  Icons.all_inclusive_rounded,
                ),
                _diseaseList(
                  keyName: 'chronic_diseases',
                  emptyText:
                      'هێشتا نەخۆشی درێژخایەن لەم ماوەیەدا نەدۆزرایەوە',
                ),
                const SizedBox(height: 16),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAF5FB),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.privacy_tip_rounded,
                        color: _darkBlue,
                        size: 25,
                      ),
                      SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          'ئەم بەشە تەنها ئاماری کۆکراوە پیشان دەدات. '
                          'هیچ ناو، ژمارەی مۆبایل، فایل، تێبینی پزیشک یان زانیاری تاکەکەسی نەخۆش پیشان نادرێت. '
                          'ئەم ژمارانە تەنها هی داتای تۆمارکراوی RENMA HEALTH ـن، نە ئاماری گشتی دانیشتوانی جیهان.',
                          style: TextStyle(
                            color: _darkBlue,
                            fontSize: 12.5,
                            height: 1.5,
                            fontWeight: FontWeight.w700,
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
      ),
    );
  }
}
