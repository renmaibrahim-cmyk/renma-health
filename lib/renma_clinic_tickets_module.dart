// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

/// Shared Clinic Tickets (پلیت) & Expenses (خەرجی) module for both
/// Doctor and Secretary dashboards, synchronized via Supabase.
class RenmaClinicTicketsPanel extends StatefulWidget {
  const RenmaClinicTicketsPanel({
    super.key,
    required this.doctorId,
    required this.doctorName,
    this.doctorSpecialty = '',
    this.doctorCity = '',
    this.doctorAddress = '',
    required this.isDoctor,
    this.bookings = const [],
  });

  final String doctorId;
  final String doctorName;
  final String doctorSpecialty;
  final String doctorCity;
  final String doctorAddress;
  final bool isDoctor;
  final List<Map<String, dynamic>> bookings;

  @override
  State<RenmaClinicTicketsPanel> createState() =>
      _RenmaClinicTicketsPanelState();
}

class _RenmaClinicTicketsPanelState extends State<RenmaClinicTicketsPanel> {
  static const Color _renmaNavy = Color(0xFF071F73);
  static const Color _renmaNavyLight = Color(0xFF0E52D9);
  static const Color _renmaBorder = Color(0xFFDCE6F3);
  static const Color _renmaGreen = Color(0xFF079447);
  static const Color _renmaMintText = Color(0xFF4ADE80);
  static const Color _renmaInk = Color(0xFF111111);

  static const String _settingsTable = 'renma_clinic_ticket_settings';
  static const String _ticketsTable = 'renma_clinic_tickets';
  static const String _expensesTable = 'renma_clinic_expenses';

  final SupabaseClient _client = Supabase.instance.client;

  Timer? _syncTimer;
  bool _loading = true;
  bool _syncing = false;
  String? _loadError;

  // Sub-tab: 0 = Tickets (پلیتەکان), 1 = Expenses (خەرجییەکان)
  int _activeTab = 0;

  DateTime _selectedDate = DateTime.now();
  bool _showAllDates = false;
  String _statusFilter = 'all'; // all, paid, unpaid, partial

  int _defaultFee = 25000;
  bool _showDailyToSecretary = false;
  bool _showWeeklyToSecretary = false;
  bool _showMonthlyToSecretary = false;
  bool _showRemainingToSecretary = false;
  bool _showExpensesToSecretary = false;

  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _expenses = [];

  @override
  void initState() {
    super.initState();
    _loadAll();
    _syncTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && !_syncing) {
        _loadAll(silent: true);
      }
    });
  }

  @override
  void didUpdateWidget(covariant RenmaClinicTicketsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.doctorId != widget.doctorId) {
      _loadAll();
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  String _tr(String ku, String ar, String en) {
    final lang = RenmaLanguageScope.read(context).language;
    switch (lang) {
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
      case RenmaAppLanguage.ku:
        return ku;
    }
  }

  String _dayNameKu(DateTime date) {
    switch (date.weekday) {
      case DateTime.saturday:
        return 'شەممە';
      case DateTime.sunday:
        return 'یەکشەممە';
      case DateTime.monday:
        return 'دووشەممە';
      case DateTime.tuesday:
        return 'سێشەممە';
      case DateTime.wednesday:
        return 'چوارشەممە';
      case DateTime.thursday:
        return 'پێنجشەممە';
      case DateTime.friday:
        return 'هەینی';
      default:
        return '';
    }
  }

  String _displayDay(String kuDay) {
    final lang = RenmaLanguageScope.read(context).language;
    if (lang == RenmaAppLanguage.ku) return kuDay;
    const ar = <String, String>{
      'شەممە': 'السبت',
      'یەکشەممە': 'الأحد',
      'دووشەممە': 'الاثنين',
      'سێشەممە': 'الثلاثاء',
      'چوارشەممە': 'الأربعاء',
      'پێنجشەممە': 'الخميس',
      'هەینی': 'الجمعة',
    };
    const en = <String, String>{
      'شەممە': 'Saturday',
      'یەکشەممە': 'Sunday',
      'دووشەممە': 'Monday',
      'سێشەممە': 'Tuesday',
      'چوارشەممە': 'Wednesday',
      'پێنجشەممە': 'Thursday',
      'هەینی': 'Friday',
    };
    return lang == RenmaAppLanguage.ar ? (ar[kuDay] ?? kuDay) : (en[kuDay] ?? kuDay);
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  DateTime _startOfKurdistanWeek(DateTime date) {
    final norm = DateTime(date.year, date.month, date.day);
    final daysSinceSaturday = (norm.weekday % 7 == 6)
        ? 0
        : (norm.weekday == 7 ? 1 : norm.weekday + 1);
    return norm.subtract(Duration(days: daysSinceSaturday));
  }

  int _parseInt(String raw) {
    var s = raw.trim();
    const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
    const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
    for (int i = 0; i < 10; i++) {
      s = s.replaceAll(arabicDigits[i], '$i').replaceAll(persianDigits[i], '$i');
    }
    s = s.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(s) ?? 0;
  }

  int _asInt(dynamic v) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse((v ?? '').toString()) ?? 0;
  }

  String _formatIqd(int amount) {
    final neg = amount < 0;
    final digits = amount.abs().toString();
    final buf = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final rev = digits.length - i;
      if (i > 0 && rev % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return '${neg ? '-' : ''}${buf.toString()} ${_tr('د.ع', 'د.ع', 'IQD')}';
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'paid':
        return _tr('دراوە', 'مدفوع', 'Paid');
      case 'unpaid':
        return _tr('نەدراوە', 'غير مدفوع', 'Unpaid');
      case 'partial':
        return _tr('ماوە بیدات', 'متبقي', 'Remaining');
      default:
        return status;
    }
  }

  String _roleLabel(String role) {
    if (role == 'secretary') {
      return _tr('سکرتێر', 'السكرتير', 'Secretary');
    }
    return _tr('دکتۆر', 'الطبيب', 'Doctor');
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (widget.doctorId.trim().isEmpty) return;
    if (_syncing) return;
    _syncing = true;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final settingsRow = await _client
          .from(_settingsTable)
          .select()
          .eq('doctor_id', widget.doctorId)
          .maybeSingle();

      final ticketRows = await _client
          .from(_ticketsTable)
          .select()
          .eq('doctor_id', widget.doctorId)
          .order('ticket_date', ascending: false)
          .order('created_at', ascending: false);

      final expenseRows = await _client
          .from(_expensesTable)
          .select()
          .eq('doctor_id', widget.doctorId)
          .order('expense_date', ascending: false)
          .order('created_at', ascending: false);

      if (!mounted) return;
      setState(() {
        if (settingsRow != null) {
          _defaultFee = _asInt(settingsRow['default_fee']);
          _showDailyToSecretary = settingsRow['show_daily_to_secretary'] == true;
          _showWeeklyToSecretary = settingsRow['show_weekly_to_secretary'] == true;
          _showMonthlyToSecretary = settingsRow['show_monthly_to_secretary'] == true;
          _showRemainingToSecretary = settingsRow['show_remaining_to_secretary'] == true;
          _showExpensesToSecretary = settingsRow['show_expenses_to_secretary'] == true;
        }
        _tickets = List<Map<String, dynamic>>.from(ticketRows);
        _expenses = List<Map<String, dynamic>>.from(expenseRows);
        _loadError = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e.toString();
      });
    } finally {
      _syncing = false;
    }
  }

  Future<void> _saveSettings() async {
    if (!widget.isDoctor) return;
    try {
      await _client.from(_settingsTable).upsert({
        'doctor_id': widget.doctorId,
        'default_fee': _defaultFee,
        'show_daily_to_secretary': _showDailyToSecretary,
        'show_weekly_to_secretary': _showWeeklyToSecretary,
        'show_monthly_to_secretary': _showMonthlyToSecretary,
        'show_remaining_to_secretary': _showRemainingToSecretary,
        'show_expenses_to_secretary': _showExpensesToSecretary,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'doctor_id');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          '${_tr('کێشە لە خەزنکردنی مۆڵەتەکان', 'تعذر حفظ الصلاحيات', 'Failed to save settings')}: $e',
        ),
        backgroundColor: Colors.redAccent,
      ));
    }
  }

  void _togglePermission(String field, bool value) {
    if (!widget.isDoctor) return;
    setState(() {
      switch (field) {
        case 'daily':
          _showDailyToSecretary = value;
          break;
        case 'weekly':
          _showWeeklyToSecretary = value;
          break;
        case 'monthly':
          _showMonthlyToSecretary = value;
          break;
        case 'remaining':
          _showRemainingToSecretary = value;
          break;
        case 'expenses':
          _showExpensesToSecretary = value;
          break;
      }
    });
    _saveSettings();
  }

  void _printTicket(Map<String, dynamic> ticket) {
    if (!kIsWeb) return;
    final numLabel = (ticket['ticket_number'] ?? '').toString();
    final patient = (ticket['patient_name'] ?? '').toString();
    final phone = (ticket['patient_phone'] ?? '').toString();
    final date = (ticket['ticket_date'] ?? '').toString();
    final dayName = _displayDay((ticket['day_name'] ?? '').toString());
    final fee = _asInt(ticket['fee']);
    final paid = _asInt(ticket['paid_amount']);
    final remaining = _asInt(ticket['remaining_amount']);
    final status = _statusLabel((ticket['status'] ?? 'paid').toString());
    final note = (ticket['note'] ?? '').toString().trim();

    String esc(String v) => v
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');

    final isRtl =
        RenmaLanguageScope.read(context).textDirection == TextDirection.rtl;

    final htmlDoc = '''
<!DOCTYPE html>
<html dir="${isRtl ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8" />
<title>Renma Health Ticket #$numLabel</title>
<style>
  body { font-family: 'Noto Sans Arabic', Tahoma, Arial, sans-serif; margin: 0; padding: 18px; background: #fff; color: #111; }
  .ticket { max-width: 360px; margin: 0 auto; border: 2px solid #071F73; border-radius: 16px; padding: 18px; }
  .header { text-align: center; border-bottom: 1.5px dashed #071F73; padding-bottom: 12px; margin-bottom: 12px; }
  .brand { font-size: 13px; font-weight: 800; color: #0E52D9; }
  .doc { font-size: 20px; font-weight: 900; color: #071F73; margin: 4px 0; }
  .spec { font-size: 13px; font-weight: 700; color: #079447; }
  .num { display: inline-block; margin-top: 8px; padding: 4px 14px; border-radius: 999px; background: #071F73; color: #fff; font-weight: 900; font-size: 15px; }
  .row { display: flex; justify-content: space-between; padding: 6px 0; border-bottom: 1px solid #eef2f8; font-size: 14px; }
  .label { color: #475569; font-weight: 700; }
  .val { font-weight: 900; color: #111; }
  .rem { color: #dc2626; }
  .paid { color: #079447; }
  .footer { text-align: center; margin-top: 14px; font-size: 12px; color: #64748b; }
</style>
</head>
<body onload="window.print();">
  <div class="ticket">
    <div class="header">
      <div class="brand">RENMA HEALTH</div>
      <div class="doc">${esc(widget.doctorName)}</div>
      ${widget.doctorSpecialty.isNotEmpty ? '<div class="spec">${esc(widget.doctorSpecialty)}</div>' : ''}
      <div class="num">${esc(_tr('پلیتی ژمارە', 'تذكرة رقم', 'Ticket #'))} #$numLabel</div>
    </div>
    <div class="row"><span class="label">${esc(_tr('نەخۆش', 'المريض', 'Patient'))}</span><span class="val">${esc(patient)}</span></div>
    ${phone.isNotEmpty ? '<div class="row"><span class="label">${esc(_tr('مۆبایل', 'الهاتف', 'Phone'))}</span><span class="val">${esc(phone)}</span></div>' : ''}
    <div class="row"><span class="label">${esc(_tr('بەروار و ڕۆژ', 'التاريخ واليوم', 'Date & Day'))}</span><span class="val">${esc(dayName)} • ${esc(date)}</span></div>
    <div class="row"><span class="label">${esc(_tr('نرخی پشکنین', 'سعر الكشفية', 'Exam fee'))}</span><span class="val">${esc(_formatIqd(fee))}</span></div>
    <div class="row"><span class="label">${esc(_tr('بڕی دراو', 'المدفوع', 'Paid'))}</span><span class="val paid">${esc(_formatIqd(paid))}</span></div>
    <div class="row"><span class="label">${esc(_tr('بڕی ماوە', 'المتبقي', 'Remaining'))}</span><span class="val ${remaining > 0 ? 'rem' : ''}">${esc(_formatIqd(remaining))}</span></div>
    <div class="row"><span class="label">${esc(_tr('دۆخی پارەدان', 'حالة الدفع', 'Status'))}</span><span class="val">${esc(status)}</span></div>
    ${note.isNotEmpty ? '<div class="row"><span class="label">${esc(_tr('تێبینی', 'ملاحظة', 'Note'))}</span><span class="val">${esc(note)}</span></div>' : ''}
    <div class="footer">${esc(widget.doctorCity)}${widget.doctorAddress.isNotEmpty ? ' • ${esc(widget.doctorAddress)}' : ''}</div>
  </div>
</body>
</html>
''';
    final blob = html.Blob([htmlDoc], 'text/html');
    final url = html.Url.createObjectUrlFromBlob(blob);
    html.window.open(url, '_blank');
  }

  Future<void> _showDefaultFeeDialog() async {
    if (!widget.isDoctor) return;
    final ctrl = TextEditingController(text: '$_defaultFee');
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: RenmaLanguageScope.read(context).textDirection,
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                const Icon(Icons.payments_rounded, color: _renmaNavy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('نرخی پشکنینی بنەڕەتی', 'سعر الكشفية الافتراضي', 'Default examination fee'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                      color: _renmaNavy,
                    ),
                  ),
                ),
              ],
            ),
            content: TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              decoration: InputDecoration(
                labelText: _tr('نرخ بە دینار (د.ع)', 'السعر بالدينار (د.ع)', 'Fee (IQD)'),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _renmaNavy),
                onPressed: () async {
                  setState(() => _defaultFee = _parseInt(ctrl.text));
                  Navigator.pop(ctx);
                  await _saveSettings();
                },
                child: Text(_tr('پاشەکەوتکردن', 'حفظ', 'Save')),
              ),
            ],
          ),
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _showAddOrEditTicketDialog({
    Map<String, dynamic>? existingTicket,
  }) async {
    final bool isEdit = existingTicket != null;
    final DateTime initialDate = isEdit
        ? (DateTime.tryParse((existingTicket['ticket_date'] ?? '').toString()) ??
            _selectedDate)
        : _selectedDate;
    DateTime chosenDate =
        DateTime(initialDate.year, initialDate.month, initialDate.day);

    final nameCtrl = TextEditingController(
      text: isEdit ? (existingTicket['patient_name'] ?? '').toString() : '',
    );
    final phoneCtrl = TextEditingController(
      text: isEdit ? (existingTicket['patient_phone'] ?? '').toString() : '',
    );
    final int initFee =
        isEdit ? _asInt(existingTicket['fee']) : _defaultFee;
    final feeCtrl = TextEditingController(text: '$initFee');

    String paymentStatus =
        isEdit ? (existingTicket['status'] ?? 'paid').toString() : 'paid';
    final int initPaid =
        isEdit ? _asInt(existingTicket['paid_amount']) : initFee;
    final paidCtrl = TextEditingController(text: '$initPaid');
    final noteCtrl = TextEditingController(
      text: isEdit ? (existingTicket['note'] ?? '').toString() : '',
    );
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) {
            final int feeVal = _parseInt(feeCtrl.text);
            int paidVal;
            if (paymentStatus == 'paid') {
              paidVal = feeVal;
            } else if (paymentStatus == 'unpaid') {
              paidVal = 0;
            } else {
              paidVal = _parseInt(paidCtrl.text);
              if (paidVal > feeVal) paidVal = feeVal;
            }
            final int remainingVal = math.max(0, feeVal - paidVal);

            return Directionality(
              textDirection: RenmaLanguageScope.read(context).textDirection,
              child: AlertDialog(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
                title: Row(
                  children: [
                    const Icon(Icons.confirmation_number_rounded,
                        color: _renmaNavy, size: 26),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        isEdit
                            ? _tr('دەستکاری پلیت', 'تعديل التذكرة', 'Edit ticket')
                            : _tr('دروستکردنی پلیتی نوێ', 'إنشاء تذكرة جديدة', 'New clinic ticket'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 18,
                          color: _renmaNavy,
                        ),
                      ),
                    ),
                  ],
                ),
                content: SizedBox(
                  width: 480,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!isEdit && widget.bookings.isNotEmpty) ...[
                          DropdownButtonFormField<String>(
                            value: null,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: _tr(
                                'هەڵبژاردنی نەخۆش لە لیستی نۆرەکان (ئارەزوومەندانە)',
                                'اختر مريضاً من المواعيد (اختياري)',
                                'Pick from booked patients (optional)',
                              ),
                              prefixIcon: const Icon(Icons.people_outline_rounded,
                                  color: _renmaNavy),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              isDense: true,
                            ),
                            items: widget.bookings.take(35).map((b) {
                              final bid = (b['id'] ?? '').toString();
                              final bName = (b['patient_name'] ??
                                      b['patientName'] ??
                                      '')
                                  .toString();
                              final bDate =
                                  (b['appointment_date'] ?? '').toString();
                              return DropdownMenuItem<String>(
                                value: bid,
                                child: Text(
                                  '$bName${bDate.isNotEmpty ? ' • $bDate' : ''}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: saving
                                ? null
                                : (val) {
                                    if (val == null) return;
                                    final found = widget.bookings
                                        .where((b) =>
                                            (b['id'] ?? '').toString() == val)
                                        .toList();
                                    if (found.isNotEmpty) {
                                      final b = found.first;
                                      setDialogState(() {
                                        nameCtrl.text = (b['patient_name'] ??
                                                b['patientName'] ??
                                                '')
                                            .toString();
                                        phoneCtrl.text = (b['patient_phone'] ??
                                                b['patientPhone'] ??
                                                '')
                                            .toString();
                                      });
                                    }
                                  },
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextField(
                          controller: nameCtrl,
                          enabled: !saving,
                          decoration: InputDecoration(
                            labelText: _tr('ناوی نەخۆش', 'اسم المريض', 'Patient name'),
                            prefixIcon: const Icon(Icons.person_outline_rounded,
                                color: _renmaNavy),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: phoneCtrl,
                          enabled: !saving,
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: _tr('ژمارەی مۆبایل (ئارەزوومەندانە)',
                                'رقم الهاتف (اختياري)', 'Phone (optional)'),
                            prefixIcon: const Icon(Icons.phone_outlined,
                                color: _renmaNavy),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: saving
                              ? null
                              : () async {
                                  final picked = await showDatePicker(
                                    context: dialogCtx,
                                    initialDate: chosenDate,
                                    firstDate: DateTime(2024),
                                    lastDate: DateTime(2032),
                                  );
                                  if (picked != null) {
                                    setDialogState(() => chosenDate = picked);
                                  }
                                },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 13),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF6F9FE),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                  color: _renmaNavy.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.calendar_month_rounded,
                                    color: _renmaNavy),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    '${_tr('بەروار و ڕۆژ', 'التاريخ واليوم', 'Date & Day')}: ${_displayDay(_dayNameKu(chosenDate))} • ${_dateKey(chosenDate)}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14.5,
                                      color: _renmaNavy,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.edit_calendar_rounded,
                                    color: _renmaNavyLight, size: 20),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: feeCtrl,
                          enabled: !saving,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setDialogState(() {}),
                          decoration: InputDecoration(
                            labelText: _tr('نرخی پشکنین (د.ع)',
                                'سعر الكشفية (د.ع)', 'Examination fee (IQD)'),
                            prefixIcon: const Icon(Icons.payments_outlined,
                                color: _renmaNavy),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _tr('دۆخی پارەدان:', 'حالة الدفع:', 'Payment status:'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 14.5,
                            color: _renmaNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              selected: paymentStatus == 'paid',
                              selectedColor: _renmaGreen,
                              label: Text(
                                _tr('دراوە ✓', 'مدفوع ✓', 'Paid ✓'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: paymentStatus == 'paid'
                                      ? Colors.white
                                      : _renmaInk,
                                ),
                              ),
                              onSelected: saving
                                  ? null
                                  : (_) => setDialogState(() {
                                        paymentStatus = 'paid';
                                        paidCtrl.text = '$feeVal';
                                      }),
                            ),
                            ChoiceChip(
                              selected: paymentStatus == 'unpaid',
                              selectedColor: const Color(0xFFDC2626),
                              label: Text(
                                _tr('نەدراوە', 'غير مدفوع', 'Unpaid'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: paymentStatus == 'unpaid'
                                      ? Colors.white
                                      : _renmaInk,
                                ),
                              ),
                              onSelected: saving
                                  ? null
                                  : (_) => setDialogState(() {
                                        paymentStatus = 'unpaid';
                                        paidCtrl.text = '0';
                                      }),
                            ),
                            ChoiceChip(
                              selected: paymentStatus == 'partial',
                              selectedColor: const Color(0xFFD97706),
                              label: Text(
                                _tr('بەشێکی دراوە (ماوە)', 'دفع جزئي (متبقي)',
                                    'Partial (Remaining)'),
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: paymentStatus == 'partial'
                                      ? Colors.white
                                      : _renmaInk,
                                ),
                              ),
                              onSelected: saving
                                  ? null
                                  : (_) => setDialogState(() {
                                        paymentStatus = 'partial';
                                        if (_parseInt(paidCtrl.text) >= feeVal) {
                                          paidCtrl.text = '${feeVal ~/ 2}';
                                        }
                                      }),
                            ),
                          ],
                        ),
                        if (paymentStatus == 'partial') ...[
                          const SizedBox(height: 12),
                          TextField(
                            controller: paidCtrl,
                            enabled: !saving,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setDialogState(() {}),
                            decoration: InputDecoration(
                              labelText: _tr('بڕی پارەی دراو (د.ع)',
                                  'المبلغ المدفوع (د.ع)', 'Amount paid (IQD)'),
                              prefixIcon: const Icon(
                                  Icons.account_balance_wallet_outlined,
                                  color: _renmaGreen),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5FB),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: _renmaNavy.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_tr('پارەی دراو', 'المدفوع', 'Paid'),
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                          fontWeight: FontWeight.w700)),
                                  Text(_formatIqd(paidVal),
                                      style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w900,
                                          color: _renmaGreen)),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                      _tr('ئەوەی ماوە بیدات', 'المتبقي للدفع',
                                          'Remaining'),
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: Colors.black54,
                                          fontWeight: FontWeight.w700)),
                                  Text(
                                    _formatIqd(remainingVal),
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w900,
                                      color: remainingVal > 0
                                          ? const Color(0xFFDC2626)
                                          : _renmaNavy,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: noteCtrl,
                          enabled: !saving,
                          decoration: InputDecoration(
                            labelText: _tr('تێبینی (ئارەزوومەندانە)',
                                'ملاحظة (اختياري)', 'Note (optional)'),
                            prefixIcon: const Icon(Icons.note_outlined,
                                color: _renmaNavy),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                    child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _renmaNavy),
                    icon: saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.check_rounded),
                    label: Text(
                      isEdit
                          ? _tr('نوێکردنەوە', 'تحديث', 'Update')
                          : _tr('تۆمارکردنی پلیت', 'حفظ التذكرة', 'Save ticket'),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    onPressed: saving
                        ? null
                        : () async {
                            final patientName = nameCtrl.text.trim();
                            if (patientName.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(_tr('تکایە ناوی نەخۆش بنووسە.',
                                      'يرجى إدخال اسم المريض.',
                                      'Please enter patient name.')),
                                  backgroundColor: Colors.orange,
                                ),
                              );
                              return;
                            }
                            final dKey = _dateKey(chosenDate);
                            final dKu = _dayNameKu(chosenDate);
                            String finalStatus = paymentStatus;
                            int finalPaid = paidVal;
                            int finalRem = remainingVal;
                            if (finalStatus == 'partial') {
                              if (finalPaid <= 0) {
                                finalStatus = 'unpaid';
                                finalPaid = 0;
                                finalRem = feeVal;
                              } else if (finalPaid >= feeVal) {
                                finalStatus = 'paid';
                                finalPaid = feeVal;
                                finalRem = 0;
                              }
                            }

                            setDialogState(() => saving = true);
                            try {
                              if (isEdit) {
                                await _client
                                    .from(_ticketsTable)
                                    .update({
                                      'patient_name': patientName,
                                      'patient_phone': phoneCtrl.text.trim(),
                                      'ticket_date': dKey,
                                      'day_name': dKu,
                                      'fee': feeVal,
                                      'paid_amount': finalPaid,
                                      'remaining_amount': finalRem,
                                      'status': finalStatus,
                                      'note': noteCtrl.text.trim(),
                                    })
                                    .eq('id', existingTicket['id'].toString());
                              } else {
                                final sameDayCount = _tickets
                                    .where((t) =>
                                        (t['ticket_date'] ?? '').toString() ==
                                        dKey)
                                    .length;
                                await _client.from(_ticketsTable).insert({
                                  'doctor_id': widget.doctorId,
                                  'ticket_number': sameDayCount + 1,
                                  'patient_name': patientName,
                                  'patient_phone': phoneCtrl.text.trim(),
                                  'ticket_date': dKey,
                                  'day_name': dKu,
                                  'fee': feeVal,
                                  'paid_amount': finalPaid,
                                  'remaining_amount': finalRem,
                                  'status': finalStatus,
                                  'note': noteCtrl.text.trim(),
                                  'created_by_role':
                                      widget.isDoctor ? 'doctor' : 'secretary',
                                });
                              }
                              if (mounted) {
                                setState(() => _selectedDate = chosenDate);
                              }
                              await _loadAll(silent: true);
                              if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(isEdit
                                      ? _tr('پلیتەکە نوێکرایەوە ✓',
                                          'تم تحديث التذكرة ✓', 'Ticket updated ✓')
                                      : _tr('پلیتەکە بە سەرکەوتوویی تۆمارکرا ✓',
                                          'تم حفظ التذكرة بنجاح ✓',
                                          'Ticket saved ✓')),
                                  backgroundColor: _renmaGreen,
                                ),
                              );
                            } catch (e) {
                              if (dialogCtx.mounted) {
                                setDialogState(() => saving = false);
                              }
                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                        '${_tr('خەزنکردن سەرکەوتوو نەبوو', 'فشل الحفظ', 'Save failed')}: $e'),
                                    backgroundColor: Colors.redAccent,
                                  ),
                                );
                              }
                            }
                          },
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      nameCtrl.dispose();
      phoneCtrl.dispose();
      feeCtrl.dispose();
      paidCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  Future<void> _showAddOrEditExpenseDialog({
    Map<String, dynamic>? existingExpense,
  }) async {
    final bool isEdit = existingExpense != null;
    final DateTime initialDate = isEdit
        ? (DateTime.tryParse(
                (existingExpense['expense_date'] ?? '').toString()) ??
            _selectedDate)
        : _selectedDate;
    DateTime chosenDate =
        DateTime(initialDate.year, initialDate.month, initialDate.day);

    final amountCtrl = TextEditingController(
      text: isEdit ? '${_asInt(existingExpense['amount'])}' : '',
    );
    final noteCtrl = TextEditingController(
      text: isEdit ? (existingExpense['note'] ?? '').toString() : '',
    );
    bool saving = false;

    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: RenmaLanguageScope.read(context).textDirection,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Row(
                children: [
                  const Icon(Icons.money_off_csred_rounded,
                      color: Color(0xFFB91C1C), size: 26),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEdit
                          ? _tr('دەستکاری خەرجی', 'تعديل المصروف', 'Edit expense')
                          : _tr('تۆمارکردنی خەرجی نوێ', 'تسجيل مصروف جديد',
                              'Add new expense'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: saving
                            ? null
                            : () async {
                                final picked = await showDatePicker(
                                  context: dialogCtx,
                                  initialDate: chosenDate,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2032),
                                );
                                if (picked != null) {
                                  setDialogState(() => chosenDate = picked);
                                }
                              },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 13),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: const Color(0xFFB91C1C)
                                    .withValues(alpha: 0.4)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_month_rounded,
                                  color: Color(0xFFB91C1C)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${_tr('بەروار و ڕۆژ', 'التاريخ واليوم', 'Date & Day')}: ${_displayDay(_dayNameKu(chosenDate))} • ${_dateKey(chosenDate)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14.5,
                                    color: Color(0xFFB91C1C),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: amountCtrl,
                        enabled: !saving,
                        keyboardType: TextInputType.number,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: _tr('بڕی خەرجی (د.ع)',
                              'مبلغ المصروف (د.ع)', 'Expense amount (IQD)'),
                          prefixIcon: const Icon(Icons.payments_outlined,
                              color: Color(0xFFB91C1C)),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: noteCtrl,
                        enabled: !saving,
                        maxLines: 3,
                        decoration: InputDecoration(
                          labelText: _tr(
                            'تێبینی: خەرجییەکە چییە؟',
                            'ملاحظة: ما هو سبب المصروف؟',
                            'Note: What is this expense for?',
                          ),
                          hintText: _tr(
                            'بۆ نموونە: کرێی کارەبا، کڕینی کەلوپەلی نۆرینگە، ئاو و چا...',
                            'مثال: فاتورة كهرباء، مستلزمات العيادة، ضيافة...',
                            'Example: Electricity, clinic supplies, refreshments...',
                          ),
                          prefixIcon: const Icon(Icons.edit_note_rounded,
                              color: Color(0xFFB91C1C)),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.pop(dialogCtx),
                  child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB91C1C)),
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded),
                  label: Text(
                    isEdit
                        ? _tr('نوێکردنەوە', 'تحديث', 'Update')
                        : _tr('تۆمارکردنی خەرجی', 'حفظ المصروف', 'Save expense'),
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  onPressed: saving
                      ? null
                      : () async {
                          final amount = _parseInt(amountCtrl.text);
                          final note = noteCtrl.text.trim();
                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_tr('تکایە بڕی خەرجی بنووسە.',
                                    'يرجى إدخال مبلغ المصروف.',
                                    'Please enter expense amount.')),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }
                          if (note.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_tr(
                                    'تکایە لە تێبینی بنووسە خەرجییەکە چییە.',
                                    'يرجى كتابة سبب المصروف في الملاحظة.',
                                    'Please write what this expense is for.')),
                                backgroundColor: Colors.orange,
                              ),
                            );
                            return;
                          }
                          setDialogState(() => saving = true);
                          try {
                            final dKey = _dateKey(chosenDate);
                            final dKu = _dayNameKu(chosenDate);
                            if (isEdit) {
                              await _client
                                  .from(_expensesTable)
                                  .update({
                                    'expense_date': dKey,
                                    'day_name': dKu,
                                    'amount': amount,
                                    'note': note,
                                  })
                                  .eq('id', existingExpense['id'].toString());
                            } else {
                              await _client.from(_expensesTable).insert({
                                'doctor_id': widget.doctorId,
                                'expense_date': dKey,
                                'day_name': dKu,
                                'amount': amount,
                                'note': note,
                                'created_by_role':
                                    widget.isDoctor ? 'doctor' : 'secretary',
                              });
                            }
                            if (mounted) {
                              setState(() => _selectedDate = chosenDate);
                            }
                            await _loadAll(silent: true);
                            if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(_tr(
                                    'خەرجییەکە تۆمارکرا و لە داهات کەمکرایەوە ✓',
                                    'تم تسجيل المصروف وخصمه من الإيرادات ✓',
                                    'Expense saved and deducted from revenue ✓')),
                                backgroundColor: _renmaGreen,
                              ),
                            );
                          } catch (e) {
                            if (dialogCtx.mounted) {
                              setDialogState(() => saving = false);
                            }
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      '${_tr('خەزنکردنی خەرجی سەرکەوتوو نەبوو', 'فشل حفظ المصروف', 'Failed to save expense')}: $e'),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            }
                          }
                        },
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      amountCtrl.dispose();
      noteCtrl.dispose();
    }
  }

  Widget _buildStatCard({
    required IconData icon,
    required String title,
    required String value,
    String? subtitle,
    Color valueColor = Colors.white,
    List<Color> gradientColors = const [_renmaNavyLight, _renmaNavy],
    bool? secretaryVisibleValue,
    ValueChanged<bool>? onToggleSecretaryVisible,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradientColors,
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.25),
              width: 1.3,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x28071F73),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: Colors.white, size: 26),
                  if (widget.isDoctor &&
                      secretaryVisibleValue != null &&
                      onToggleSecretaryVisible != null)
                    Tooltip(
                      message: _tr(
                        'دەرکەوتن لای سکرتێر',
                        'إظهار للسكرتير',
                        'Show to secretary',
                      ),
                      child: InkWell(
                        onTap: () =>
                            onToggleSecretaryVisible(!secretaryVisibleValue),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: secretaryVisibleValue
                                  ? _renmaMintText
                                  : Colors.white70,
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: Checkbox(
                                  value: secretaryVisibleValue,
                                  onChanged: (v) =>
                                      onToggleSecretaryVisible(v ?? false),
                                  activeColor: _renmaGreen,
                                  checkColor: Colors.white,
                                  side: const BorderSide(
                                      color: Colors.white, width: 1.6),
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _tr('سکرتێر', 'سكرتير', 'Sec'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  fontFamilyFallback: ['Noto Sans Arabic', 'Tahoma', 'Arial'],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedDateKey = _dateKey(_selectedDate);
    final selectedDayLabel = _displayDay(_dayNameKu(_selectedDate));
    final weekStart = _startOfKurdistanWeek(_selectedDate);
    final weekEnd = weekStart.add(const Duration(days: 6));
    final monthPrefix = selectedDateKey.substring(0, 7);

    int dailyTicketPaid = 0;
    int dailyTicketCount = 0;
    int dailyRemaining = 0;
    int weeklyTicketPaid = 0;
    int weeklyTicketCount = 0;
    int monthlyTicketPaid = 0;
    int monthlyTicketCount = 0;
    int allRemaining = 0;
    int allUnpaidCount = 0;

    int dailyExpensesTotal = 0;
    int weeklyExpensesTotal = 0;
    int monthlyExpensesTotal = 0;

    final Map<String, Map<String, dynamic>> dailyBreakdown = {};

    for (final t in _tickets) {
      final dStr = (t['ticket_date'] ?? '').toString();
      final dObj = DateTime.tryParse(dStr);
      final fee = _asInt(t['fee']);
      final paid = _asInt(t['paid_amount']);
      final rem = _asInt(t['remaining_amount']);

      if (rem > 0) {
        allRemaining += rem;
        allUnpaidCount++;
      }
      if (dStr == selectedDateKey) {
        dailyTicketPaid += paid;
        dailyRemaining += rem;
        dailyTicketCount++;
      }
      if (dObj != null) {
        final norm = DateTime(dObj.year, dObj.month, dObj.day);
        if (!norm.isBefore(weekStart) && !norm.isAfter(weekEnd)) {
          weeklyTicketPaid += paid;
          weeklyTicketCount++;
        }
      }
      if (dStr.startsWith(monthPrefix)) {
        monthlyTicketPaid += paid;
        monthlyTicketCount++;
      }
      if (dStr.isNotEmpty) {
        final entry = dailyBreakdown.putIfAbsent(
          dStr,
          () => {
            'date': dStr,
            'dayName': (t['day_name'] ?? '').toString(),
            'count': 0,
            'paid': 0,
            'expenses': 0,
            'remaining': 0,
          },
        );
        entry['count'] = (entry['count'] as int) + 1;
        entry['paid'] = (entry['paid'] as int) + paid;
        entry['remaining'] = (entry['remaining'] as int) + rem;
      }
    }

    for (final e in _expenses) {
      final dStr = (e['expense_date'] ?? '').toString();
      final dObj = DateTime.tryParse(dStr);
      final amt = _asInt(e['amount']);

      if (dStr == selectedDateKey) {
        dailyExpensesTotal += amt;
      }
      if (dObj != null) {
        final norm = DateTime(dObj.year, dObj.month, dObj.day);
        if (!norm.isBefore(weekStart) && !norm.isAfter(weekEnd)) {
          weeklyExpensesTotal += amt;
        }
      }
      if (dStr.startsWith(monthPrefix)) {
        monthlyExpensesTotal += amt;
      }
      if (dStr.isNotEmpty) {
        final entry = dailyBreakdown.putIfAbsent(
          dStr,
          () => {
            'date': dStr,
            'dayName': (e['day_name'] ?? '').toString(),
            'count': 0,
            'paid': 0,
            'expenses': 0,
            'remaining': 0,
          },
        );
        entry['expenses'] = (entry['expenses'] as int) + amt;
      }
    }

    final int dailyNet = dailyTicketPaid - dailyExpensesTotal;
    final int weeklyNet = weeklyTicketPaid - weeklyExpensesTotal;
    final int monthlyNet = monthlyTicketPaid - monthlyExpensesTotal;

    final sortedBreakdown = dailyBreakdown.values.toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));

    final filteredTickets = _tickets.where((t) {
      if (!_showAllDates && (t['ticket_date'] ?? '').toString() != selectedDateKey) {
        return false;
      }
      if (_statusFilter != 'all' &&
          (t['status'] ?? '').toString() != _statusFilter) {
        return false;
      }
      return true;
    }).toList();

    final filteredExpenses = _expenses.where((e) {
      if (!_showAllDates &&
          (e['expense_date'] ?? '').toString() != selectedDateKey) {
        return false;
      }
      return true;
    }).toList();

    final List<Widget> visibleCards = [];
    if (widget.isDoctor || _showDailyToSecretary) {
      visibleCards.add(_buildStatCard(
        icon: Icons.today_rounded,
        title: _tr('پوختەی ڕۆژانە ($selectedDayLabel)',
            'صافي اليوم ($selectedDayLabel)', 'Daily Net ($selectedDayLabel)'),
        value: _formatIqd(dailyNet),
        subtitle:
            '${_tr('پلیت', 'تذاكر', 'Tickets')}: ${_formatIqd(dailyTicketPaid)}  |  ${_tr('خەرجی', 'مصروف', 'Exp')}: ${_formatIqd(dailyExpensesTotal)}',
        valueColor: _renmaMintText,
        secretaryVisibleValue: _showDailyToSecretary,
        onToggleSecretaryVisible: (v) => _togglePermission('daily', v),
      ));
    }
    if (widget.isDoctor || _showWeeklyToSecretary) {
      visibleCards.add(_buildStatCard(
        icon: Icons.date_range_rounded,
        title: _tr('پوختەی هەفتانە ($weeklyTicketCount پلیت)',
            'صافي الأسبوع ($weeklyTicketCount)', 'Weekly Net ($weeklyTicketCount)'),
        value: _formatIqd(weeklyNet),
        subtitle:
            '${_tr('پلیت', 'تذاكر', 'Tickets')}: ${_formatIqd(weeklyTicketPaid)}  |  ${_tr('خەرجی', 'مصروف', 'Exp')}: ${_formatIqd(weeklyExpensesTotal)}',
        secretaryVisibleValue: _showWeeklyToSecretary,
        onToggleSecretaryVisible: (v) => _togglePermission('weekly', v),
      ));
    }
    if (widget.isDoctor || _showMonthlyToSecretary) {
      visibleCards.add(_buildStatCard(
        icon: Icons.calendar_month_rounded,
        title: _tr('پوختەی مانگانە ($monthlyTicketCount پلیت)',
            'صافي الشهر ($monthlyTicketCount)', 'Monthly Net ($monthlyTicketCount)'),
        value: _formatIqd(monthlyNet),
        subtitle:
            '${_tr('پلیت', 'تذاكر', 'Tickets')}: ${_formatIqd(monthlyTicketPaid)}  |  ${_tr('خەرجی', 'مصروف', 'Exp')}: ${_formatIqd(monthlyExpensesTotal)}',
        secretaryVisibleValue: _showMonthlyToSecretary,
        onToggleSecretaryVisible: (v) => _togglePermission('monthly', v),
      ));
    }
    if (widget.isDoctor || _showRemainingToSecretary) {
      visibleCards.add(_buildStatCard(
        icon: Icons.pending_actions_rounded,
        title: _tr('کۆی پارەی ماوە ($allUnpaidCount)',
            'إجمالي المتبقي ($allUnpaidCount)', 'Remaining ($allUnpaidCount)'),
        value: _formatIqd(allRemaining),
        valueColor:
            allRemaining > 0 ? const Color(0xFFFDE047) : _renmaMintText,
        secretaryVisibleValue: _showRemainingToSecretary,
        onToggleSecretaryVisible: (v) => _togglePermission('remaining', v),
        onTap: () => setState(() {
          _activeTab = 0;
          _showAllDates = true;
          _statusFilter = _statusFilter == 'partial' ? 'unpaid' : 'partial';
        }),
      ));
    }
    if (widget.isDoctor || _showExpensesToSecretary) {
      visibleCards.add(_buildStatCard(
        icon: Icons.money_off_csred_rounded,
        title: _tr('کۆی خەرجی ڕۆژانە', 'مصروفات اليوم', 'Daily Expenses'),
        value: _formatIqd(dailyExpensesTotal),
        subtitle:
            '${_tr('مانگانە', 'الشهري', 'Monthly')}: ${_formatIqd(monthlyExpensesTotal)}',
        gradientColors: const [Color(0xFFB91C1C), Color(0xFF7F1D1D)],
        valueColor: const Color(0xFFFECACA),
        secretaryVisibleValue: _showExpensesToSecretary,
        onToggleSecretaryVisible: (v) => _togglePermission('expenses', v),
        onTap: () => setState(() => _activeTab = 1),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. Header Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _renmaNavy, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A071F73),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.confirmation_number_rounded,
                      color: _renmaNavy, size: 26),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('بەشی پلیت و خەرجی نۆرینگە',
                            'قسم التذاكر والمصروفات', 'Clinic Tickets & Expenses'),
                        style: const TextStyle(
                          color: _renmaNavy,
                          fontSize: 18.5,
                          fontWeight: FontWeight.w900,
                          fontFamilyFallback: [
                            'Noto Sans Arabic',
                            'Tahoma',
                            'Arial',
                          ],
                        ),
                      ),
                      if (widget.isDoctor)
                        Text(
                          _tr(
                            'سەحی چوارگۆشەی هەر خانەیەک لێ بدەیت ئۆتۆماتیکی لای سکرتێر دەردەکەوێت',
                            'فعّل مربع أي بطاقة لتظهر تلقائياً لدى السكرتير',
                            'Check any card square to automatically show it to the secretary',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.isDoctor)
                    OutlinedButton.icon(
                      onPressed: _showDefaultFeeDialog,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: Text(
                        '${_tr('نرخی پشکنین', 'سعر الكشفية', 'Exam fee')}: ${_formatIqd(_defaultFee)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 13.5),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _renmaNavy,
                        side: const BorderSide(color: _renmaNavy, width: 1.4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 11),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13)),
                      ),
                    ),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditTicketDialog(),
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(
                      _tr('پلیتی نوێ', 'تذكرة جديدة', 'New ticket'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _renmaGreen,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 11),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditExpenseDialog(),
                    icon: const Icon(Icons.money_off_csred_rounded, size: 19),
                    label: Text(
                      _tr('خەرجی نوێ', 'مصروف جديد', 'New expense'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w900, fontSize: 14),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB91C1C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 11),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13)),
                    ),
                  ),
                  IconButton(
                    tooltip: _tr('نوێکردنەوە', 'تحديث', 'Refresh'),
                    onPressed: () => _loadAll(),
                    icon: const Icon(Icons.refresh_rounded, color: _renmaNavy),
                  ),
                ],
              ),
            ],
          ),
        ),

        if (_loadError != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.redAccent),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr(
                    'تکایە سەرەتا فایلی SQLـی پلیت و خەرجی (renma_clinic_tickets_setup.sql) لە Supabase جێبەجێ بکە.',
                    'يرجى تشغيل ملف SQL الخاص بالتذاكر والمصروفات في Supabase أولاً.',
                    'Please run renma_clinic_tickets_setup.sql in Supabase first.',
                  ),
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, color: Color(0xFFB91C1C)),
                ),
                const SizedBox(height: 4),
                SelectableText(_loadError!,
                    style:
                        const TextStyle(fontSize: 12, color: Colors.black87)),
              ],
            ),
          ),
        ],

        if (_loading) ...[
          const SizedBox(height: 24),
          const Center(child: CircularProgressIndicator()),
        ] else ...[
          // 2. Revenue & Expense KPI Cards
          if (visibleCards.isNotEmpty) ...[
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 1080
                    ? visibleCards.length.clamp(1, 5)
                    : (constraints.maxWidth >= 680 ? 2 : 1);
                final spacing = 10.0;
                final cardWidth =
                    (constraints.maxWidth - (spacing * (cols - 1))) / cols;
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: visibleCards
                      .map((c) => SizedBox(width: cardWidth, child: c))
                      .toList(),
                );
              },
            ),
          ],

          const SizedBox(height: 16),

          // 3. Sub-tabs (پلیتەکان | خەرجییەکان) + Date & Status Filter
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: _renmaNavy, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    // Sub-tabs
                    Wrap(
                      spacing: 8,
                      children: [
                        ChoiceChip(
                          selected: _activeTab == 0,
                          selectedColor: _renmaNavy,
                          avatar: Icon(
                            Icons.confirmation_number_rounded,
                            size: 18,
                            color: _activeTab == 0 ? Colors.white : _renmaNavy,
                          ),
                          label: Text(
                            '${_tr('پلیتەکان', 'التذاكر', 'Tickets')} (${filteredTickets.length})',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              color:
                                  _activeTab == 0 ? Colors.white : _renmaNavy,
                            ),
                          ),
                          onSelected: (_) => setState(() => _activeTab = 0),
                        ),
                        ChoiceChip(
                          selected: _activeTab == 1,
                          selectedColor: const Color(0xFFB91C1C),
                          avatar: Icon(
                            Icons.money_off_csred_rounded,
                            size: 18,
                            color: _activeTab == 1
                                ? Colors.white
                                : const Color(0xFFB91C1C),
                          ),
                          label: Text(
                            '${_tr('بەشی خەرجی', 'قسم المصروفات', 'Expenses')} (${filteredExpenses.length})',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                              color: _activeTab == 1
                                  ? Colors.white
                                  : const Color(0xFFB91C1C),
                            ),
                          ),
                          onSelected: (_) => setState(() => _activeTab = 1),
                        ),
                      ],
                    ),
                    // Date picker
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: _tr('ڕۆژی پێشوو', 'اليوم السابق', 'Prev day'),
                          onPressed: () => setState(() {
                            _showAllDates = false;
                            _selectedDate =
                                _selectedDate.subtract(const Duration(days: 1));
                          }),
                          icon: const Icon(Icons.chevron_right_rounded,
                              color: _renmaNavy),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _selectedDate,
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2032),
                            );
                            if (picked != null) {
                              setState(() {
                                _showAllDates = false;
                                _selectedDate = picked;
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today_rounded,
                              size: 16),
                          label: Text(
                            '$selectedDayLabel • $selectedDateKey',
                            style: const TextStyle(
                                fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _renmaNavy,
                            side:
                                const BorderSide(color: _renmaNavy, width: 1.3),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        IconButton(
                          tooltip: _tr('ڕۆژی دواتر', 'اليوم التالي', 'Next day'),
                          onPressed: () => setState(() {
                            _showAllDates = false;
                            _selectedDate =
                                _selectedDate.add(const Duration(days: 1));
                          }),
                          icon: const Icon(Icons.chevron_left_rounded,
                              color: _renmaNavy),
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _showAllDates = false;
                            _selectedDate = DateTime.now();
                          }),
                          child: Text(_tr('ئەمڕۆ', 'اليوم', 'Today'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: _renmaNavyLight)),
                        ),
                        ChoiceChip(
                          selected: _showAllDates,
                          selectedColor: _renmaNavy,
                          label: Text(
                            _tr('هەموو', 'الكل', 'All'),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _showAllDates ? Colors.white : _renmaNavy,
                            ),
                          ),
                          onSelected: (v) => setState(() => _showAllDates = v),
                        ),
                      ],
                    ),
                  ],
                ),
                if (_activeTab == 0) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final st in const ['all', 'paid', 'unpaid', 'partial'])
                        ChoiceChip(
                          selected: _statusFilter == st,
                          selectedColor: st == 'paid'
                              ? _renmaGreen
                              : st == 'unpaid'
                                  ? const Color(0xFFDC2626)
                                  : st == 'partial'
                                      ? const Color(0xFFD97706)
                                      : _renmaNavy,
                          label: Text(
                            st == 'all'
                                ? _tr('هەموو دۆخەکان', 'الكل', 'All statuses')
                                : _statusLabel(st),
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: _statusFilter == st
                                  ? Colors.white
                                  : _renmaInk,
                            ),
                          ),
                          onSelected: (_) => setState(() => _statusFilter = st),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 4. Main Content List (Tickets OR Expenses)
          if (_activeTab == 0)
            _buildTicketsListCard(
              filteredTickets,
              selectedDayLabel,
              selectedDateKey,
            )
          else
            _buildExpensesListCard(
              filteredExpenses,
              selectedDayLabel,
              selectedDateKey,
            ),

          // 5. Daily breakdown by Date & Day (visible to doctor, or secretary if daily enabled)
          if (sortedBreakdown.isNotEmpty &&
              (widget.isDoctor || _showDailyToSecretary)) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _renmaNavy, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.summarize_rounded,
                          color: _renmaNavy, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        _tr('پوختەی ڕۆژانە بە بەروار و ڕۆژ (دوای خەرجی)',
                            'الملخص اليومي حسب التاريخ واليوم (بعد المصروف)',
                            'Daily summary by date & day (net after expenses)'),
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: _renmaInk,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1, color: _renmaBorder),
                  const SizedBox(height: 6),
                  ...sortedBreakdown.take(15).map((row) {
                    final dStr = row['date'] as String;
                    final dDay = _displayDay((row['dayName'] ?? '').toString());
                    final cnt = row['count'] as int;
                    final paidSum = row['paid'] as int;
                    final expSum = row['expenses'] as int;
                    final netSum = paidSum - expSum;
                    final remSum = row['remaining'] as int;
                    return InkWell(
                      onTap: () {
                        final dt = DateTime.tryParse(dStr);
                        if (dt != null) {
                          setState(() {
                            _selectedDate = dt;
                            _showAllDates = false;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        decoration: const BoxDecoration(
                          border:
                              Border(bottom: BorderSide(color: _renmaBorder)),
                        ),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          spacing: 12,
                          runSpacing: 6,
                          children: [
                            Text(
                              '$dDay • $dStr ($cnt ${_tr('پلیت', 'تذكرة', 'tickets')})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 14,
                                color: _renmaNavy,
                              ),
                            ),
                            Wrap(
                              spacing: 14,
                              runSpacing: 4,
                              children: [
                                Text(
                                  '${_tr('پلیت', 'تذاكر', 'Tickets')}: ${_formatIqd(paidSum)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: _renmaNavy),
                                ),
                                if (expSum > 0)
                                  Text(
                                    '${_tr('خەرجی', 'مصروف', 'Exp')}: -${_formatIqd(expSum)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: Color(0xFFB91C1C)),
                                  ),
                                Text(
                                  '${_tr('پوختە', 'الصافي', 'Net')}: ${_formatIqd(netSum)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                      color: _renmaGreen),
                                ),
                                if (remSum > 0)
                                  Text(
                                    '${_tr('ماوە', 'المتبقي', 'Rem')}: ${_formatIqd(remSum)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: Color(0xFFD97706)),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildTicketsListCard(
    List<Map<String, dynamic>> filteredTickets,
    String selectedDayLabel,
    String selectedDateKey,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _renmaNavy, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.receipt_long_rounded,
                      color: _renmaNavy, size: 24),
                  const SizedBox(width: 8),
                  Text(
                    _showAllDates
                        ? _tr('لیستی هەموو پلیتەکان', 'قائمة جميع التذاكر',
                            'All tickets')
                        : _tr('پلیتەکانی $selectedDayLabel ($selectedDateKey)',
                            'تذاكر $selectedDayLabel ($selectedDateKey)',
                            'Tickets for $selectedDayLabel ($selectedDateKey)'),
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      color: _renmaInk,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: _renmaNavy,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${filteredTickets.length} ${_tr('پلیت', 'تذكرة', 'tickets')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _renmaBorder),
          const SizedBox(height: 12),
          if (filteredTickets.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _renmaBorder, width: 1.4),
              ),
              child: Column(
                children: [
                  const Icon(Icons.confirmation_number_outlined,
                      size: 44, color: _renmaNavy),
                  const SizedBox(height: 10),
                  Text(
                    _tr('هیچ پلیتێک بۆ ئەم هەڵبژاردنە نییە.',
                        'لا توجد تذاكر لهذا الاختيار.',
                        'No tickets for this selection.'),
                    style: const TextStyle(
                      color: _renmaNavy,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditTicketDialog(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(_tr('دروستکردنی پلیتی نوێ', 'إنشاء تذكرة جديدة',
                        'Create new ticket')),
                    style: FilledButton.styleFrom(backgroundColor: _renmaGreen),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredTickets.length,
              itemBuilder: (context, index) {
                final ticket = filteredTickets[index];
                final status = (ticket['status'] ?? 'paid').toString();
                final fee = _asInt(ticket['fee']);
                final paid = _asInt(ticket['paid_amount']);
                final rem = _asInt(ticket['remaining_amount']);
                final creatorRole =
                    (ticket['created_by_role'] ?? 'doctor').toString();

                final Color statusColor = status == 'paid'
                    ? _renmaGreen
                    : status == 'unpaid'
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFD97706);

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: status == 'paid'
                        ? const Color(0xFFF3FBF6)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: statusColor, width: 1.5),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: statusColor,
                                child: Text(
                                  '#${ticket['ticket_number'] ?? index + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    (ticket['patient_name'] ?? '').toString(),
                                    style: const TextStyle(
                                      fontSize: 17.5,
                                      fontWeight: FontWeight.w900,
                                      color: _renmaInk,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${_displayDay((ticket['day_name'] ?? '').toString())} • ${ticket['ticket_date'] ?? ''} • ${_roleLabel(creatorRole)}${(ticket['patient_phone'] ?? '').toString().isNotEmpty ? ' • ${ticket['patient_phone']}' : ''}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.black54,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                  color: statusColor.withValues(alpha: 0.45)),
                            ),
                            child: Text(
                              _statusLabel(status),
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w900,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: _renmaBorder),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 16,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Wrap(
                            spacing: 16,
                            runSpacing: 6,
                            children: [
                              Text(
                                '${_tr('نرخ', 'السعر', 'Fee')}: ${_formatIqd(fee)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: _renmaNavy),
                              ),
                              Text(
                                '${_tr('دراو', 'المدفوع', 'Paid')}: ${_formatIqd(paid)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 14,
                                    color: _renmaGreen),
                              ),
                              if (rem > 0)
                                Text(
                                  '${_tr('ماوە', 'المتبقي', 'Remaining')}: ${_formatIqd(rem)}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 14,
                                      color: Color(0xFFDC2626)),
                                ),
                            ],
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (rem > 0)
                                FilledButton.icon(
                                  onPressed: () async {
                                    await _client
                                        .from(_ticketsTable)
                                        .update({
                                          'paid_amount': fee,
                                          'remaining_amount': 0,
                                          'status': 'paid',
                                        })
                                        .eq('id', ticket['id'].toString());
                                    await _loadAll(silent: true);
                                  },
                                  icon: const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 17),
                                  label: Text(
                                      _tr('تەواوکردنی پارەدان', 'إتمام الدفع',
                                          'Mark paid'),
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 13)),
                                  style: FilledButton.styleFrom(
                                      backgroundColor: _renmaGreen),
                                ),
                              OutlinedButton.icon(
                                onPressed: () => _printTicket(ticket),
                                icon: const Icon(Icons.print_rounded, size: 17),
                                label: Text(_tr('پرێنت', 'طباعة', 'Print'),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13)),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _renmaNavy,
                                  side: const BorderSide(
                                      color: _renmaNavy, width: 1.3),
                                ),
                              ),
                              IconButton(
                                tooltip: _tr('دەستکاری', 'تعديل', 'Edit'),
                                onPressed: () => _showAddOrEditTicketDialog(
                                    existingTicket: ticket),
                                icon: const Icon(Icons.edit_outlined,
                                    color: _renmaNavy),
                              ),
                              IconButton(
                                tooltip: _tr('سڕینەوە', 'حذف', 'Delete'),
                                onPressed: () async {
                                  await _client
                                      .from(_ticketsTable)
                                      .delete()
                                      .eq('id', ticket['id'].toString());
                                  await _loadAll(silent: true);
                                },
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildExpensesListCard(
    List<Map<String, dynamic>> filteredExpenses,
    String selectedDayLabel,
    String selectedDateKey,
  ) {
    final int sumShown = filteredExpenses.fold<int>(
        0, (acc, item) => acc + _asInt(item['amount']));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFB91C1C), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.money_off_csred_rounded,
                      color: Color(0xFFB91C1C), size: 24),
                  const SizedBox(width: 8),
                  Text(
                    _showAllDates
                        ? _tr('لیستی هەموو خەرجییەکان', 'قائمة جميع المصروفات',
                            'All expenses')
                        : _tr('خەرجییەکانی $selectedDayLabel ($selectedDateKey)',
                            'مصروفات $selectedDayLabel ($selectedDateKey)',
                            'Expenses for $selectedDayLabel ($selectedDateKey)'),
                    style: const TextStyle(
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                      color: _renmaInk,
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFB91C1C),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_tr('کۆی خەرجی', 'الإجمالي', 'Total')}: ${_formatIqd(sumShown)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _renmaBorder),
          const SizedBox(height: 12),
          if (filteredExpenses.isEmpty)
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                    color: const Color(0xFFB91C1C).withValues(alpha: 0.25),
                    width: 1.4),
              ),
              child: Column(
                children: [
                  const Icon(Icons.money_off_csred_outlined,
                      size: 44, color: Color(0xFFB91C1C)),
                  const SizedBox(height: 10),
                  Text(
                    _tr('هیچ خەرجییەک بۆ ئەم هەڵبژاردنە تۆمار نەکراوە.',
                        'لا توجد مصروفات مسجلة لهذا الاختيار.',
                        'No expenses recorded for this selection.'),
                    style: const TextStyle(
                      color: Color(0xFFB91C1C),
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _showAddOrEditExpenseDialog(),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(_tr('تۆمارکردنی خەرجی نوێ', 'تسجيل مصروف جديد',
                        'Add new expense')),
                    style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFB91C1C)),
                  ),
                ],
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredExpenses.length,
              itemBuilder: (context, index) {
                final exp = filteredExpenses[index];
                final amount = _asInt(exp['amount']);
                final note = (exp['note'] ?? '').toString();
                final dStr = (exp['expense_date'] ?? '').toString();
                final dDay = _displayDay((exp['day_name'] ?? '').toString());
                final role = (exp['created_by_role'] ?? 'doctor').toString();

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFAFA),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: const Color(0xFFB91C1C).withValues(alpha: 0.45),
                        width: 1.4),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const CircleAvatar(
                        radius: 21,
                        backgroundColor: Color(0xFFB91C1C),
                        child: Icon(Icons.remove_circle_outline_rounded,
                            color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              note,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: _renmaInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$dDay • $dStr • ${_tr('تۆمارکراوە لەلایەن', 'بواسطة', 'By')}: ${_roleLabel(role)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '-${_formatIqd(amount)}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFB91C1C),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _tr('دەستکاری', 'تعديل', 'Edit'),
                                onPressed: () => _showAddOrEditExpenseDialog(
                                    existingExpense: exp),
                                icon: const Icon(Icons.edit_outlined,
                                    size: 19, color: _renmaNavy),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: _tr('سڕینەوە', 'حذف', 'Delete'),
                                onPressed: () async {
                                  await _client
                                      .from(_expensesTable)
                                      .delete()
                                      .eq('id', exp['id'].toString());
                                  await _loadAll(silent: true);
                                },
                                icon: const Icon(Icons.delete_outline_rounded,
                                    size: 19, color: Colors.redAccent),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
