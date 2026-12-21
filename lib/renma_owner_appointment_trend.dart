// RENMA HEALTH | Owner Dashboard | Phase 2 appointment-date trend.
// ADDITIVE component. Only aggregate data returned by server-protected RPC.
// No service_role key. No patient names, phone numbers or record details.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'renma_language.dart';

class RenmaOwnerAppointmentTrend extends StatefulWidget {
  const RenmaOwnerAppointmentTrend({super.key});

  @override
  State<RenmaOwnerAppointmentTrend> createState() =>
      _RenmaOwnerAppointmentTrendState();
}

class _AppointmentDay {
  const _AppointmentDay({
    required this.date,
    required this.total,
    required this.pending,
    required this.completed,
  });

  final DateTime date;
  final int total;
  final int pending;
  final int completed;
}

class _RenmaOwnerAppointmentTrendState extends State<RenmaOwnerAppointmentTrend> {
  static const Color _navy = Color(0xFF034167);
  static const Color _border = Color(0xFFE2E9EF);
  late Future<List<_AppointmentDay>> _future;
  int _selectedDays = 7;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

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

  int _int(dynamic value) {
    final parsed = value is num ? value.toInt() : int.tryParse('$value');
    return math.max(0, parsed ?? 0);
  }

  Future<List<_AppointmentDay>> _load() async {
    if (Supabase.instance.client.auth.currentUser == null) {
      throw const FormatException('Not authenticated');
    }
    final response = await Supabase.instance.client
        .rpc('renma_owner_appointment_trend_v1');
    if (response is! Map || response['points'] is! List) {
      throw const FormatException('Unexpected owner trend response');
    }
    final days = <_AppointmentDay>[];
    for (final entry in (response['points'] as List)) {
      if (entry is! Map) continue;
      final date = DateTime.tryParse((entry['date'] ?? '').toString());
      if (date == null) continue;
      days.add(_AppointmentDay(
        date: date,
        total: _int(entry['total']),
        pending: _int(entry['pending']),
        completed: _int(entry['completed']),
      ));
    }
    if (days.length != 30) {
      throw const FormatException('Incomplete appointment trend');
    }
    return days;
  }

  void _refresh() => setState(() => _future = _load());

  Widget _stat(String title, int amount, Color color) => Container(
        constraints: const BoxConstraints(minWidth: 96),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F8FB),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$amount', style: TextStyle(
            color: color, fontSize: 20, fontWeight: FontWeight.w900,
          )),
          const SizedBox(height: 3),
          Text(title, style: const TextStyle(
            fontSize: 11, color: Color(0xFF536579),
            fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
          )),
        ]),
      );

  Widget _bar(_AppointmentDay point, int maxValue, double itemWidth) {
    final height = point.total == 0
        ? 2.0
        : math.max(7.0, (point.total / maxValue) * 112.0);
    final label = '${point.date.day}/${point.date.month}';
    final other = math.max(0, point.total - point.pending - point.completed);
    return Tooltip(
      message: '$label — ${_tr('کۆی نۆرەکان', 'كل المواعيد', 'Total')}: ${point.total}; '
          '${_tr('چاوەڕوان', 'قيد الانتظار', 'Pending')}: ${point.pending}; '
          '${_tr('تەواوبوو', 'مكتمل', 'Completed')}: ${point.completed}; '
          '${_tr('دۆخی تر', 'حالات أخرى', 'Other')}: $other',
      child: SizedBox(
        width: itemWidth,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 22,
            child: Text('${point.total}',
              style: const TextStyle(fontSize: 11, color: _navy,
                fontWeight: FontWeight.w700)),
          ),
          SizedBox(
            height: 118,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                width: 21,
                height: height,
                decoration: BoxDecoration(
                  color: point.total == 0 ? const Color(0xFFD8E2EA) : _navy,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(label, style: const TextStyle(
            fontSize: 10, color: Color(0xFF637488))),
        ]),
      ),
    );
  }

  Widget _chart(List<_AppointmentDay> records) {
    final selected = records.length <= _selectedDays
        ? records
        : records.sublist(records.length - _selectedDays);
    final total = selected.fold<int>(0, (sum, value) => sum + value.total);
    final pending = selected.fold<int>(0, (sum, value) => sum + value.pending);
    final completed = selected.fold<int>(0, (sum, value) => sum + value.completed);
    final maximum = selected.fold<int>(1, (maxValue, value) =>
        math.max(maxValue, value.total));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        _stat(_tr('کۆی نۆرەکان', 'كل المواعيد', 'Total'), total, _navy),
        _stat(_tr('چاوەڕوان', 'قيد الانتظار', 'Pending'), pending,
          const Color(0xFFBF7C13)),
        _stat(_tr('تەواوبوو', 'مكتمل', 'Completed'), completed,
          const Color(0xFF14775C)),
      ]),
      const SizedBox(height: 18),
      LayoutBuilder(builder: (context, constraints) {
        // Seven days fit phone screens. Thirty days scroll horizontally.
        final itemWidth = _selectedDays == 7
            ? math.max(34.0, constraints.maxWidth / 7)
            : 42.0;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final point in selected) _bar(point, maximum, itemWidth),
            ],
          ),
        );
      }),
      const SizedBox(height: 12),
      Text(_tr(
        'ئەم هێڵکارە بەپێی بەرواری نۆرەکانە، نەک بەرواری دروستکردنی داواکاری. ڕۆژە بێ نۆرەکانیش پیشان دەدرێن.',
        'الرسم حسب تاريخ الموعد، وليس تاريخ إنشاء الحجز. الأيام الخالية معروضة أيضاً.',
        'Chart is by appointment date, not by booking creation date. Zero-appointment days are included.',
      ), style: const TextStyle(
        fontSize: 11, color: Color(0xFF66778A), height: 1.5,
        fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
      )),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    // The containing owner dashboard already follows the language direction.
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Expanded(
            child: Icon(Icons.bar_chart_rounded, color: _navy, size: 23),
          ),
          ChoiceChip(
            label: Text(_tr('٧ ڕۆژ', '٧ أيام', '7 days')),
            selected: _selectedDays == 7,
            onSelected: (_) => setState(() => _selectedDays = 7),
            selectedColor: const Color(0xFFDDEEF7),
          ),
          const SizedBox(width: 6),
          ChoiceChip(
            label: Text(_tr('٣٠ ڕۆژ', '٣٠ يوماً', '30 days')),
            selected: _selectedDays == 30,
            onSelected: (_) => setState(() => _selectedDays = 30),
            selectedColor: const Color(0xFFDDEEF7),
          ),
          IconButton(
            tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
            onPressed: _refresh,
            icon: const Icon(Icons.refresh, color: _navy),
          ),
        ]),
        const SizedBox(height: 10),
        FutureBuilder<List<_AppointmentDay>>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(22),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError) {
              return Column(children: [
                Text(_tr(
                  'ئەم ئامارە هێشتا بەردەست نییە. SQL ـی قۆناغی دووەم بپشکنە.',
                  'هذه الإحصائية غير متاحة. تحقق من SQL للمرحلة الثانية.',
                  'Trend is unavailable. Check the Phase 2 SQL setup.',
                ), style: const TextStyle(fontSize: 12, color: Color(0xFF9F4E36))),
                TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text(_tr('هەوڵدانەوە', 'إعادة المحاولة', 'Retry')),
                ),
              ]);
            }
            return _chart(snapshot.data ?? const <_AppointmentDay>[]);
          },
        ),
      ]),
    );
  }
}
