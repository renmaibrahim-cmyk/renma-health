import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

enum _CreditFilter {
  all,
  withBalance,
  overdue,
  settled,
}

String _tr(RenmaAppLanguage lang, String ku, String ar, String en) {
  switch (lang) {
    case RenmaAppLanguage.ku:
      return ku;
    case RenmaAppLanguage.ar:
      return ar;
    case RenmaAppLanguage.en:
      return en;
  }
}

class RenmaPharmacyLiveCredit extends StatefulWidget {
  const RenmaPharmacyLiveCredit({
    super.key,
    this.initialPharmacyId,
  });

  final String? initialPharmacyId;

  @override
  State<RenmaPharmacyLiveCredit> createState() =>
      _RenmaPharmacyLiveCreditState();
}

class _RenmaPharmacyLiveCreditState extends State<RenmaPharmacyLiveCredit> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _purple = Color(0xFF7C3AED);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _red = Color(0xFFD92D20);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF66758F);
  static const Color _border = Color(0xFFDDE6F2);

  static const String _customersTable = 'renma_pharmacy_credit_customers';
  static const String _entriesTable = 'renma_pharmacy_credit_entries';

  static const String _setupSql = r'''
-- ============================================================================
-- RENMA PHARMACY — CREDIT / DEBT SALES (فرۆشتنی قەرز)
-- Run in Supabase -> SQL Editor -> New Query -> Run
-- Safe to run on both fresh databases and databases where v1 was already run.
-- ============================================================================

-- 1. Helper function to verify the logged-in user belongs to the pharmacy
--    Uses existing RENMA context RPCs without assuming internal table names.
create or replace function public.renma_credit_has_pharmacy_access(p_pharmacy_id text)
returns boolean
language plpgsql
security invoker
as $$
declare
  v_has boolean := false;
begin
  if auth.uid() is null or coalesce(trim(p_pharmacy_id), '') = '' then
    return false;
  end if;

  -- Check via renma_pharmacy_pos_context_v1
  begin
    select exists (
      select 1
      from public.renma_pharmacy_pos_context_v1() c
      where c.pharmacy_id::text = p_pharmacy_id
    ) into v_has;
    if v_has then
      return true;
    end if;
  exception when others then
    v_has := false;
  end;

  -- Fallback via renma_pharmacy_profit_context_v1
  begin
    select exists (
      select 1
      from public.renma_pharmacy_profit_context_v1() c
      where c.pharmacy_id::text = p_pharmacy_id
    ) into v_has;
    return coalesce(v_has, false);
  exception when others then
    return false;
  end;
end;
$$;

grant execute on function public.renma_credit_has_pharmacy_access(text) to authenticated;

-- 2. Credit customers / accounts table
create table if not exists public.renma_pharmacy_credit_customers (
  id uuid primary key default gen_random_uuid(),
  pharmacy_id text not null,
  full_name text not null,
  phone text,
  customer_type text not null default 'customer'
    check (customer_type in ('customer', 'clinic', 'company', 'insurance')),
  credit_limit_minor bigint not null default 0 check (credit_limit_minor >= 0),
  due_date date,
  notes text,
  is_active boolean not null default true,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_renma_credit_customers_pharmacy
  on public.renma_pharmacy_credit_customers (pharmacy_id, full_name);

-- 3. Credit ledger entries (debts & repayments + staff accountability)
create table if not exists public.renma_pharmacy_credit_entries (
  id uuid primary key default gen_random_uuid(),
  pharmacy_id text not null,
  customer_id uuid not null references public.renma_pharmacy_credit_customers(id) on delete cascade,
  entry_type text not null check (entry_type in ('debt', 'payment')),
  amount_minor bigint not null check (amount_minor > 0),
  payment_method text,
  items_summary text,
  staff_name text,
  staff_phone text,
  credit_reason text,
  notes text,
  due_date date,
  created_by uuid default auth.uid(),
  created_at timestamptz not null default now()
);

-- Safe migration if renma_pharmacy_credit_entries was already created earlier
alter table public.renma_pharmacy_credit_entries
  add column if not exists staff_name text;
alter table public.renma_pharmacy_credit_entries
  add column if not exists staff_phone text;
alter table public.renma_pharmacy_credit_entries
  add column if not exists credit_reason text;

create index if not exists idx_renma_credit_entries_pharmacy_date
  on public.renma_pharmacy_credit_entries (pharmacy_id, created_at desc);

create index if not exists idx_renma_credit_entries_customer_date
  on public.renma_pharmacy_credit_entries (customer_id, created_at desc);

-- 4. Enable Row Level Security (RLS)
alter table public.renma_pharmacy_credit_customers enable row level security;
alter table public.renma_pharmacy_credit_entries enable row level security;

drop policy if exists renma_credit_customers_access on public.renma_pharmacy_credit_customers;
create policy renma_credit_customers_access
  on public.renma_pharmacy_credit_customers
  for all
  to authenticated
  using (public.renma_credit_has_pharmacy_access(pharmacy_id))
  with check (public.renma_credit_has_pharmacy_access(pharmacy_id));

drop policy if exists renma_credit_entries_access on public.renma_pharmacy_credit_entries;
create policy renma_credit_entries_access
  on public.renma_pharmacy_credit_entries
  for all
  to authenticated
  using (public.renma_credit_has_pharmacy_access(pharmacy_id))
  with check (public.renma_credit_has_pharmacy_access(pharmacy_id));

grant select, insert, update, delete on public.renma_pharmacy_credit_customers to authenticated;
grant select, insert, update, delete on public.renma_pharmacy_credit_entries to authenticated;
''';

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();

  bool _loading = true;
  bool _hasLoadedOnce = false;
  bool _refreshing = false;
  bool _saving = false;
  bool _needsSchemaSetup = false;
  String? _error;

  String? _pharmacyId;
  String _pharmacyName = '';
  String _currency = 'IQD';
  String _staffRole = '';
  String _currentStaffName = '';
  String _currentStaffPhone = '';

  List<_CreditCustomer> _customers = const <_CreditCustomer>[];
  List<_CreditEntry> _entries = const <_CreditEntry>[];
  List<Map<String, dynamic>> _catalog = const <Map<String, dynamic>>[];
  List<String> _staffNames = const <String>[];
  _CreditFilter _filter = _CreditFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  RenmaAppLanguage _langOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<RenmaLanguageScope>()
            ?.notifier
            ?.language ??
        RenmaAppLanguage.ku;
  }

  RenmaAppLanguage _readLang() {
    if (!mounted) return RenmaAppLanguage.ku;
    final element =
        context.getElementForInheritedWidgetOfExactType<RenmaLanguageScope>();
    final scope = element?.widget as RenmaLanguageScope?;
    return scope?.notifier?.language ?? RenmaAppLanguage.ku;
  }

  List<Map<String, dynamic>> _rows(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
  }

  int _parseAmountToMinor(String raw) {
    final cleaned = raw.replaceAll(',', '').replaceAll(' ', '').trim();
    if (cleaned.isEmpty) return 0;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || parsed <= 0) return 0;
    if (_currency == 'IQD') return parsed.round();
    return (parsed * 100).round();
  }

  String _minorToInput(int minor) {
    if (minor <= 0) return '';
    if (_currency == 'IQD') return minor.toString();
    return (minor / 100).toStringAsFixed(2);
  }

  String _money(num minor) {
    if (_currency == 'IQD') {
      return '${_formatNumber(minor)} IQD';
    }
    return '${(minor / 100).toStringAsFixed(2)} $_currency';
  }

  String _formatNumber(num value) {
    final negative = value < 0;
    final raw = value.abs().round().toString();
    final out = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        out.write(',');
      }
      out.write(raw[i]);
    }
    return '${negative ? '-' : ''}${out.toString()}';
  }

  String _dateOnly(DateTime date) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  String _dateTimeText(DateTime? value) {
    if (value == null) return '—';
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  DateTime? _parseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final dateOnly = DateTime(parsed.year, parsed.month, parsed.day);
    return _dateOnly(dateOnly) == trimmed ? dateOnly : null;
  }

  bool _isMissingSchemaError(Object error) {
    if (error is PostgrestException) {
      final code = (error.code ?? '').toUpperCase();
      final msg = error.message.toLowerCase();
      if (code == '42P01' ||
          code == 'PGRST205' ||
          code == '42703' ||
          code == 'PGRST204') {
        return true;
      }
      if (msg.contains('does not exist') ||
          msg.contains('could not find the table') ||
          msg.contains('could not find the') ||
          msg.contains('schema cache')) {
        return true;
      }
    }
    final lower = error.toString().toLowerCase();
    return lower.contains('42p01') ||
        lower.contains('pgrst205') ||
        lower.contains('42703') ||
        lower.contains('pgrst204') ||
        lower.contains('does not exist') ||
        lower.contains('could not find the table');
  }

  Future<dynamic> _safeRpc(
    String fn, {
    Map<String, dynamic>? params,
  }) async {
    try {
      return await _client.rpc(fn, params: params);
    } catch (_) {
      return null;
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!mounted) return;
    final lang = _readLang();
    final showFullSpinner = !silent || !_hasLoadedOnce;

    setState(() {
      if (showFullSpinner) {
        _loading = true;
        _error = null;
      } else {
        _refreshing = true;
      }
    });

    try {
      var pharmacyId = (_pharmacyId ?? widget.initialPharmacyId ?? '').trim();
      var pharmacyName = _pharmacyName;
      var currency = _currency;
      var staffRole = _staffRole;
      var currentStaffName = _currentStaffName;
      var currentStaffPhone = _currentStaffPhone;

      if (pharmacyId.isEmpty || pharmacyName.isEmpty || currentStaffName.isEmpty) {
        var contexts = _rows(await _safeRpc('renma_pharmacy_pos_context_v1'));
        if (contexts.isEmpty) {
          contexts = _rows(await _safeRpc('renma_pharmacy_profit_context_v1'));
        }
        if (contexts.isEmpty && pharmacyId.isEmpty) {
          throw StateError(
            _tr(
              lang,
              'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
              'لم يتم العثور على صيدلية نشطة.',
              'No active pharmacy found.',
            ),
          );
        }
        if (contexts.isNotEmpty) {
          final first = contexts.first;
          if (pharmacyId.isEmpty) {
            pharmacyId = (first['pharmacy_id'] ?? '').toString().trim();
          }
          if (pharmacyName.isEmpty) {
            pharmacyName = (first['pharmacy_name'] ?? '').toString().trim();
          }
          final ctxCurrency =
              (first['base_currency_code'] ?? '').toString().trim();
          if (ctxCurrency.isNotEmpty) currency = ctxCurrency;
          final ctxRole = (first['staff_role'] ?? '').toString().trim();
          if (ctxRole.isNotEmpty) staffRole = ctxRole;
          final ctxStaff = (first['staff_name'] ?? '').toString().trim();
          if (ctxStaff.isNotEmpty) currentStaffName = ctxStaff;
        }
      }

      if (pharmacyId.isEmpty) {
        throw StateError('pharmacy_id is empty.');
      }

      final authUser = _client.auth.currentUser;
      final meta = authUser?.userMetadata;
      if (currentStaffName.isEmpty) {
        currentStaffName =
            (meta?['full_name'] ?? meta?['fullName'] ?? '').toString().trim();
      }
      if (currentStaffPhone.isEmpty) {
        currentStaffPhone =
            (meta?['phone'] ?? authUser?.phone ?? '').toString().trim();
      }

      Future<dynamic> loadDoctorInfo() async {
        if (authUser == null) return null;
        try {
          return await _client
              .from('doctors')
              .select('name, phone')
              .eq('profile_id', authUser.id)
              .maybeSingle();
        } catch (_) {
          return null;
        }
      }

      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _client
            .from(_customersTable)
            .select()
            .eq('pharmacy_id', pharmacyId)
            .order('created_at', ascending: false),
        _client
            .from(_entriesTable)
            .select()
            .eq('pharmacy_id', pharmacyId)
            .order('created_at', ascending: false),
        _safeRpc(
          'renma_pharmacy_pos_catalog_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_search': null,
            'p_limit': 150,
            'p_offset': 0,
          },
        ),
        loadDoctorInfo(),
        _safeRpc(
          'renma_pharmacy_profit_delegate_candidates_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        ),
      ]);

      final rawCustomers = _rows(results[0]);
      final rawEntries = _rows(results[1]);
      final catalog = _rows(results[2]);

      if (results[3] is Map) {
        final doc = Map<String, dynamic>.from(results[3] as Map);
        final docName = (doc['name'] ?? '').toString().trim();
        final docPhone = (doc['phone'] ?? '').toString().trim();
        if (currentStaffName.isEmpty && docName.isNotEmpty) {
          currentStaffName = docName;
        }
        if (currentStaffPhone.isEmpty && docPhone.isNotEmpty) {
          currentStaffPhone = docPhone;
        }
      }

      final staffNameSet = <String>{};
      if (currentStaffName.isNotEmpty) {
        staffNameSet.add(currentStaffName);
      }
      for (final row in _rows(results[4])) {
        final n = (row['full_name'] ?? '').toString().trim();
        if (n.isNotEmpty) staffNameSet.add(n);
      }

      final entries = rawEntries
          .map(_CreditEntry.fromMap)
          .where((e) => e.id.isNotEmpty)
          .toList(growable: false);

      final debtByCustomer = <String, int>{};
      final paidByCustomer = <String, int>{};
      final latestDueByCustomer = <String, DateTime>{};
      final latestActivityByCustomer = <String, DateTime>{};
      final latestDebtEntryByCustomer = <String, _CreditEntry>{};

      for (final entry in entries) {
        if (entry.isDebt) {
          debtByCustomer[entry.customerId] =
              (debtByCustomer[entry.customerId] ?? 0) + entry.amountMinor;
          if (entry.dueDate != null) {
            final existing = latestDueByCustomer[entry.customerId];
            if (existing == null || entry.dueDate!.isBefore(existing)) {
              latestDueByCustomer[entry.customerId] = entry.dueDate!;
            }
          }
          // entries are ordered desc by created_at, so first debt seen is latest
          latestDebtEntryByCustomer.putIfAbsent(entry.customerId, () => entry);
        } else {
          paidByCustomer[entry.customerId] =
              (paidByCustomer[entry.customerId] ?? 0) + entry.amountMinor;
        }
        if (entry.createdAt != null) {
          final prev = latestActivityByCustomer[entry.customerId];
          if (prev == null || entry.createdAt!.isAfter(prev)) {
            latestActivityByCustomer[entry.customerId] = entry.createdAt!;
          }
        }
      }

      final customers = rawCustomers.map((row) {
        final id = (row['id'] ?? '').toString().trim();
        final totalDebt = debtByCustomer[id] ?? 0;
        final totalPaid = paidByCustomer[id] ?? 0;
        final customerDue = _parseStrictDate(
          (row['due_date'] ?? '').toString(),
        );
        final effectiveDue = customerDue ?? latestDueByCustomer[id];
        final latestDebt = latestDebtEntryByCustomer[id];
        return _CreditCustomer(
          id: id,
          fullName: (row['full_name'] ?? '').toString().trim(),
          phone: (row['phone'] ?? '').toString().trim(),
          customerType:
              (row['customer_type'] ?? 'customer').toString().trim(),
          creditLimitMinor: _asInt(row['credit_limit_minor']),
          dueDate: effectiveDue,
          notes: (row['notes'] ?? '').toString().trim(),
          totalDebtMinor: totalDebt,
          totalPaidMinor: totalPaid,
          lastActivityAt: latestActivityByCustomer[id],
          latestDebtStaffName: latestDebt?.staffName ?? '',
          latestDebtStaffPhone: latestDebt?.staffPhone ?? '',
          latestDebtReason: latestDebt?.creditReason ?? '',
        );
      }).toList();

      customers.sort((a, b) {
        if (a.isOverdue != b.isOverdue) return a.isOverdue ? -1 : 1;
        if (a.balanceMinor != b.balanceMinor) {
          return b.balanceMinor.compareTo(a.balanceMinor);
        }
        return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
      });

      if (!mounted) return;
      setState(() {
        _pharmacyId = pharmacyId;
        _pharmacyName = pharmacyName;
        _currency = currency;
        _staffRole = staffRole;
        _currentStaffName = currentStaffName;
        _currentStaffPhone = currentStaffPhone;
        _staffNames = staffNameSet.toList(growable: false);
        _customers = customers;
        _entries = entries;
        _catalog = catalog;
        _needsSchemaSetup = false;
        _hasLoadedOnce = true;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      if (_isMissingSchemaError(error)) {
        setState(() {
          _needsSchemaSetup = true;
          _loading = false;
          _refreshing = false;
          _error = null;
        });
        return;
      }
      setState(() {
        _loading = false;
        _refreshing = false;
        _error =
            '${_tr(currentLang, 'نەتوانرا داتای فرۆشتنی قەرز باربکرێت', 'تعذر تحميل بيانات المبيعات الآجلة', 'Could not load credit sales')}: $error';
      });
    }
  }

  bool get _canDeleteEntry {
    final role = _staffRole.toLowerCase();
    return role == 'owner' || role == 'manager' || role.isEmpty;
  }

  int get _totalOutstandingMinor => _customers.fold<int>(
        0,
        (sum, c) => sum + (c.balanceMinor > 0 ? c.balanceMinor : 0),
      );

  int get _collectedThisMonthMinor {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    return _entries.fold<int>(0, (sum, entry) {
      if (entry.isDebt || entry.createdAt == null) return sum;
      if (entry.createdAt!.toLocal().isBefore(monthStart)) return sum;
      return sum + entry.amountMinor;
    });
  }

  int get _activeDebtorsCount =>
      _customers.where((c) => c.balanceMinor > 0).length;

  int get _overdueCount => _customers.where((c) => c.isOverdue).length;

  List<_CreditCustomer> get _visibleCustomers {
    final q = _search.text.trim().toLowerCase();
    return _customers.where((c) {
      if (q.isNotEmpty) {
        final hay =
            '${c.fullName} ${c.phone} ${c.notes} ${c.customerType} ${c.latestDebtStaffName} ${c.latestDebtStaffPhone} ${c.latestDebtReason}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      switch (_filter) {
        case _CreditFilter.all:
          return true;
        case _CreditFilter.withBalance:
          return c.balanceMinor > 0;
        case _CreditFilter.overdue:
          return c.isOverdue;
        case _CreditFilter.settled:
          return c.balanceMinor <= 0;
      }
    }).toList(growable: false);
  }

  String _customerTypeLabel(String type, RenmaAppLanguage lang) {
    switch (type.toLowerCase()) {
      case 'clinic':
        return _tr(lang, 'نۆرینگە / پزیشک', 'عيادة / طبيب', 'Clinic / Doctor');
      case 'company':
        return _tr(lang, 'کۆمپانیا', 'شركة', 'Company');
      case 'insurance':
        return _tr(lang, 'بیمە', 'تأمين', 'Insurance');
      default:
        return _tr(lang, 'کڕیار', 'عميل', 'Customer');
    }
  }

  Color _customerTypeColor(String type) {
    switch (type.toLowerCase()) {
      case 'clinic':
        return _purple;
      case 'company':
        return _navy;
      case 'insurance':
        return _green;
      default:
        return _blue;
    }
  }

  String _paymentMethodLabel(String? method, RenmaAppLanguage lang) {
    switch ((method ?? '').toLowerCase()) {
      case 'fib':
        return 'FIB';
      case 'fastpay':
        return 'FastPay';
      case 'bank':
        return _tr(lang, 'بانک / حەواڵە', 'تحويل بنكي', 'Bank Transfer');
      case 'cash':
      default:
        return _tr(lang, 'کاش', 'نقداً', 'Cash');
    }
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _disposeLater(Iterable<TextEditingController> controllers) {
    final list = List<TextEditingController>.of(controllers);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      for (final c in list) {
        c.dispose();
      }
    });
  }

  Future<void> _openCustomerDialog({_CreditCustomer? existing}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _saving) return;
    final lang = _readLang();

    final nameCtrl = TextEditingController(text: existing?.fullName ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final limitCtrl = TextEditingController(
      text: existing != null && existing.creditLimitMinor > 0
          ? _minorToInput(existing.creditLimitMinor)
          : '',
    );
    final dueCtrl = TextEditingController(
      text: existing?.dueDate != null ? _dateOnly(existing!.dueDate!) : '',
    );
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var customerType = existing?.customerType ?? 'customer';

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Row(
            children: <Widget>[
              Icon(
                existing == null
                    ? Icons.person_add_alt_1_rounded
                    : Icons.edit_outlined,
                color: _navy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  existing == null
                      ? _tr(
                          lang,
                          'زیادکردنی هەژماری قەرزدار',
                          'إضافة حساب عميل آجل',
                          'Add Credit Account',
                        )
                      : _tr(
                          lang,
                          'دەستکاری زانیاری قەرزدار',
                          'تعديل بيانات العميل',
                          'Edit Credit Account',
                        ),
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  TextField(
                    controller: nameCtrl,
                    decoration: InputDecoration(
                      labelText: _tr(
                        lang,
                        'ناوی کڕیار / نۆرینگە / کۆمپانیا *',
                        'اسم العميل / العيادة / الشركة *',
                        'Customer / Clinic / Company Name *',
                      ),
                      prefixIcon: const Icon(Icons.person_outline_rounded),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: _tr(
                        lang,
                        'ژمارە تەلەفۆن',
                        'رقم الهاتف',
                        'Phone Number',
                      ),
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _tr(lang, 'جۆری هەژمار', 'نوع الحساب', 'Account Type'),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <String>[
                      'customer',
                      'clinic',
                      'company',
                      'insurance',
                    ].map((type) {
                      final selected = customerType == type;
                      return ChoiceChip(
                        label: Text(
                          _customerTypeLabel(type, lang),
                          style: TextStyle(
                            color: selected ? Colors.white : _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        selected: selected,
                        selectedColor: _customerTypeColor(type),
                        showCheckmark: false,
                        onSelected: (_) => setLocal(() => customerType = type),
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          controller: limitCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText:
                                '${_tr(lang, 'سنووری قەرز', 'حد الدين', 'Credit Limit')} ($_currency)',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: dueCtrl,
                          keyboardType: TextInputType.datetime,
                          decoration: InputDecoration(
                            labelText: _tr(
                              lang,
                              'کاتی دانەوە (YYYY-MM-DD)',
                              'تاريخ الاستحقاق',
                              'Due Date',
                            ),
                            border: const OutlineInputBorder(),
                            suffixIcon: IconButton(
                              onPressed: () async {
                                final now = DateTime.now();
                                final today =
                                    DateTime(now.year, now.month, now.day);
                                final initial =
                                    _parseStrictDate(dueCtrl.text) ??
                                        today.add(const Duration(days: 30));
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: initial,
                                  firstDate:
                                      today.subtract(const Duration(days: 365)),
                                  lastDate:
                                      today.add(const Duration(days: 365 * 3)),
                                );
                                if (picked != null && context.mounted) {
                                  setLocal(
                                    () => dueCtrl.text = _dateOnly(picked),
                                  );
                                }
                              },
                              icon: const Icon(
                                Icons.calendar_today_rounded,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: _tr(lang, 'تێبینی', 'ملاحظات', 'Notes'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) {
                  _showMessage(
                    _tr(
                      lang,
                      'تکایە ناوی قەرزدار بنووسە.',
                      'يرجى إدخال اسم العميل.',
                      'Please enter customer name.',
                    ),
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              icon: const Icon(Icons.save_outlined, size: 18),
              label: Text(_tr(lang, 'خەزنکردن', 'حفظ', 'Save')),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) {
      _disposeLater(<TextEditingController>[
        nameCtrl,
        phoneCtrl,
        limitCtrl,
        dueCtrl,
        notesCtrl,
      ]);
      return;
    }

    try {
      setState(() {
        _saving = true;
        _error = null;
      });

      final parsedDue = dueCtrl.text.trim().isEmpty
          ? null
          : _parseStrictDate(dueCtrl.text.trim());
      final payload = <String, dynamic>{
        'pharmacy_id': pharmacyId,
        'full_name': nameCtrl.text.trim(),
        'phone': phoneCtrl.text.trim().isEmpty ? null : phoneCtrl.text.trim(),
        'customer_type': customerType,
        'credit_limit_minor': _parseAmountToMinor(limitCtrl.text),
        'due_date': parsedDue == null ? null : _dateOnly(parsedDue),
        'notes': notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };

      if (existing == null) {
        await _client.from(_customersTable).insert(payload);
      } else {
        await _client
            .from(_customersTable)
            .update(payload)
            .eq('id', existing.id)
            .eq('pharmacy_id', pharmacyId);
      }

      if (!mounted) return;
      final savedLang = _readLang();
      setState(() => _saving = false);
      _showMessage(
        existing == null
            ? _tr(
                savedLang,
                'هەژماری قەرزدار زیاد کرا.',
                'تمت إضافة حساب العميل بنجاح.',
                'Credit account added.',
              )
            : _tr(
                savedLang,
                'زانیاری قەرزدار نوێ کرایەوە.',
                'تم تحديث بيانات العميل.',
                'Credit account updated.',
              ),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _saving = false;
        _error =
            '${_tr(currentLang, 'هەژماری قەرزدار خەزن نەکرا', 'تعذر حفظ حساب العميل', 'Could not save account')}: $error';
      });
    } finally {
      _disposeLater(<TextEditingController>[
        nameCtrl,
        phoneCtrl,
        limitCtrl,
        dueCtrl,
        notesCtrl,
      ]);
    }
  }

  Future<void> _openAddDebtDialog({_CreditCustomer? preselected}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _saving) return;
    final lang = _readLang();

    String? selectedCustomerId = preselected?.id ??
        (_customers.isNotEmpty ? _customers.first.id : null);
    var createNewCustomer = _customers.isEmpty;

    final newNameCtrl = TextEditingController();
    final newPhoneCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final downPaymentCtrl = TextEditingController();
    final staffNameCtrl = TextEditingController(text: _currentStaffName);
    final staffPhoneCtrl = TextEditingController(text: _currentStaffPhone);
    final reasonCtrl = TextEditingController();
    final itemsCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final dueCtrl = TextEditingController(
      text: preselected?.dueDate != null
          ? _dateOnly(preselected!.dueDate!)
          : _dateOnly(DateTime.now().add(const Duration(days: 30))),
    );
    final medSearchCtrl = TextEditingController();

    final quickReasons = <String>[
      _tr(lang, 'کڕیاری هەمیشەیی', 'عميل دائم', 'Regular customer'),
      _tr(lang, 'نەخۆشی درێژخایەن', 'مرض مزمن', 'Chronic medication'),
      _tr(lang, 'دۆخی بەپەلە', 'حالة طارئة', 'Emergency case'),
      _tr(lang, 'نۆرینگە / پزیشک', 'عيادة / طبيب', 'Clinic / Doctor'),
      _tr(lang, 'کەمی پارەی کاش', 'نقص سيولة نقدية', 'Short on cash'),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) {
          _CreditCustomer? currentCustomer;
          if (!createNewCustomer && selectedCustomerId != null) {
            for (final c in _customers) {
              if (c.id == selectedCustomerId) {
                currentCustomer = c;
                break;
              }
            }
          }

          final totalMinor = _parseAmountToMinor(amountCtrl.text);
          final downMinor = _parseAmountToMinor(downPaymentCtrl.text);
          final netAddedMinor = totalMinor - downMinor;
          final exceedsLimit = currentCustomer != null &&
              currentCustomer.creditLimitMinor > 0 &&
              (currentCustomer.balanceMinor + netAddedMinor) >
                  currentCustomer.creditLimitMinor;

          final medQuery = medSearchCtrl.text.trim().toLowerCase();
          final matchingMeds = medQuery.isEmpty
              ? _catalog.take(6).toList(growable: false)
              : _catalog
                  .where((row) {
                    final name =
                        (row['trade_name'] ?? '').toString().toLowerCase();
                    return name.contains(medQuery);
                  })
                  .take(6)
                  .toList(growable: false);

          return AlertDialog(
            title: Row(
              children: <Widget>[
                const Icon(Icons.add_shopping_cart_rounded, color: _red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr(
                      lang,
                      'تۆمارکردنی فرۆشتنی قەرز',
                      'تسجيل بيع آجل (دين)',
                      'Record Credit Sale (Debt)',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_customers.isNotEmpty) ...<Widget>[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          ChoiceChip(
                            label: Text(
                              _tr(
                                lang,
                                'قەرزداری تۆمارکراو',
                                'عميل مسجل',
                                'Existing Account',
                              ),
                              style: TextStyle(
                                color: !createNewCustomer ? Colors.white : _ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            selected: !createNewCustomer,
                            selectedColor: _navy,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setLocal(() => createNewCustomer = false),
                          ),
                          ChoiceChip(
                            label: Text(
                              _tr(
                                lang,
                                '+ قەرزداری نوێ',
                                '+ عميل جديد',
                                '+ New Account',
                              ),
                              style: TextStyle(
                                color: createNewCustomer ? Colors.white : _ink,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            selected: createNewCustomer,
                            selectedColor: _blue,
                            showCheckmark: false,
                            onSelected: (_) =>
                                setLocal(() => createNewCustomer = true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (!createNewCustomer && _customers.isNotEmpty) ...<Widget>[
                      Text(
                        _tr(
                          lang,
                          'هەڵبژاردنی قەرزدار',
                          'اختر العميل',
                          'Select Account',
                        ),
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _customers.take(12).map((c) {
                          final selected = c.id == selectedCustomerId;
                          return ChoiceChip(
                            label: Text(
                              '${c.fullName}${c.balanceMinor > 0 ? ' (${_money(c.balanceMinor)})' : ''}',
                              style: TextStyle(
                                color: selected ? Colors.white : _ink,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            selected: selected,
                            selectedColor: _navy,
                            showCheckmark: false,
                            onSelected: (_) => setLocal(() {
                              selectedCustomerId = c.id;
                              if (c.dueDate != null) {
                                dueCtrl.text = _dateOnly(c.dueDate!);
                              }
                            }),
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 12),
                    ] else ...<Widget>[
                      TextField(
                        controller: newNameCtrl,
                        decoration: InputDecoration(
                          labelText: _tr(
                            lang,
                            'ناوی قەرزداری نوێ *',
                            'اسم العميل الجديد *',
                            'New Customer Name *',
                          ),
                          prefixIcon: const Icon(Icons.person_add_outlined),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: newPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: InputDecoration(
                          labelText: _tr(
                            lang,
                            'ژمارە تەلەفۆن (ئارەزوومەندانە)',
                            'رقم الهاتف (اختياري)',
                            'Phone Number (optional)',
                          ),
                          prefixIcon: const Icon(Icons.phone_outlined),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: amountCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setLocal(() {}),
                            decoration: InputDecoration(
                              labelText:
                                  '${_tr(lang, 'کۆی بڕی قەرز *', 'مبلغ الدين *', 'Debt Amount *')} ($_currency)',
                              prefixIcon: const Icon(
                                Icons.payments_outlined,
                                color: _red,
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: downPaymentCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            onChanged: (_) => setLocal(() {}),
                            decoration: InputDecoration(
                              labelText:
                                  '${_tr(lang, 'پێشەکی (ئەگەر داویەتی)', 'الدفعة المقدمة', 'Down Payment')} ($_currency)',
                              prefixIcon: const Icon(
                                Icons.check_circle_outline_rounded,
                                color: _green,
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (exceedsLimit) ...<Widget>[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: _orange.withValues(alpha: .4),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.warning_amber_rounded,
                              color: _orange,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${_tr(lang, 'ئاگاداری: کۆی قەرز لە سنووری دیاریکراو تێدەپەڕێت', 'تنبيه: سيتجاوز الرصيد حد الدين المسموح', 'Warning: Balance will exceed credit limit')} (${_money(currentCustomer.creditLimitMinor)})',
                                style: const TextStyle(
                                  color: _orange,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (_catalog.isNotEmpty) ...<Widget>[
                      TextField(
                        controller: medSearchCtrl,
                        onChanged: (_) => setLocal(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.medication_outlined),
                          labelText: _tr(
                            lang,
                            'هەڵبژاردنی خێرای دەرمان لە کۆگا (ئارەزوومەندانە)',
                            'إضافة سريعة للأدوية من المخزون (اختياري)',
                            'Quick-add medicine from stock (optional)',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: matchingMeds.map((row) {
                          final trade =
                              (row['trade_name'] ?? '').toString().trim();
                          return ActionChip(
                            label: Text(
                              '+ $trade',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () {
                              final current = itemsCtrl.text.trim();
                              itemsCtrl.text =
                                  current.isEmpty ? trade : '$current، $trade';
                              setLocal(() {});
                            },
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F8FF),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCFE0FA)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              const Icon(
                                Icons.verified_user_outlined,
                                size: 18,
                                color: _navy,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _tr(
                                  lang,
                                  'زانیاری کارمەندی قەرزدەر و هۆکاری پێدان',
                                  'بيانات الموظف المانح وسبب الدين',
                                  'Issuing Staff & Reason for Credit',
                                ),
                                style: const TextStyle(
                                  color: _navy,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                          if (_staffNames.length > 1) ...<Widget>[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _staffNames.take(8).map((name) {
                                final isCurrent =
                                    staffNameCtrl.text.trim() == name;
                                return ChoiceChip(
                                  label: Text(
                                    name,
                                    style: TextStyle(
                                      color: isCurrent ? Colors.white : _ink,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  selected: isCurrent,
                                  selectedColor: _blue,
                                  showCheckmark: false,
                                  onSelected: (_) => setLocal(() {
                                    staffNameCtrl.text = name;
                                  }),
                                );
                              }).toList(growable: false),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: TextField(
                                  controller: staffNameCtrl,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white,
                                    labelText: _tr(
                                      lang,
                                      'ناوی کارمەندی قەرزدەر *',
                                      'اسم الموظف المانح *',
                                      'Issuing Staff Name *',
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.badge_outlined,
                                      size: 19,
                                    ),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextField(
                                  controller: staffPhoneCtrl,
                                  keyboardType: TextInputType.phone,
                                  decoration: InputDecoration(
                                    isDense: true,
                                    filled: true,
                                    fillColor: Colors.white,
                                    labelText: _tr(
                                      lang,
                                      'ژمارە تەلەفۆنی کارمەند *',
                                      'هاتف الموظف *',
                                      'Staff Phone Number *',
                                    ),
                                    prefixIcon: const Icon(
                                      Icons.phone_in_talk_outlined,
                                      size: 19,
                                    ),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: reasonCtrl,
                            onChanged: (_) => setLocal(() {}),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: Colors.white,
                              labelText: _tr(
                                lang,
                                'هۆکاری پێدانی قەرز *',
                                'سبب منح الدين *',
                                'Reason for Giving Credit *',
                              ),
                              prefixIcon: const Icon(
                                Icons.help_outline_rounded,
                                size: 19,
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: quickReasons.map((reason) {
                              final selected =
                                  reasonCtrl.text.trim() == reason;
                              return ChoiceChip(
                                label: Text(
                                  reason,
                                  style: TextStyle(
                                    color: selected ? Colors.white : _ink,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                selected: selected,
                                selectedColor: _navy,
                                backgroundColor: Colors.white,
                                showCheckmark: false,
                                onSelected: (_) => setLocal(() {
                                  reasonCtrl.text = reason;
                                }),
                              );
                            }).toList(growable: false),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: itemsCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: _tr(
                          lang,
                          'ناوی دەرمانەکان / وردەکاری',
                          'الأدوية / التفاصيل',
                          'Medicines / Items Summary',
                        ),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: dueCtrl,
                            keyboardType: TextInputType.datetime,
                            decoration: InputDecoration(
                              labelText: _tr(
                                lang,
                                'بەرواری دانەوە (YYYY-MM-DD)',
                                'تاريخ الاستحقاق',
                                'Due Date',
                              ),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                onPressed: () async {
                                  final now = DateTime.now();
                                  final today =
                                      DateTime(now.year, now.month, now.day);
                                  final initial =
                                      _parseStrictDate(dueCtrl.text) ??
                                          today.add(const Duration(days: 30));
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: initial,
                                    firstDate: today,
                                    lastDate:
                                        today.add(const Duration(days: 365 * 3)),
                                  );
                                  if (picked != null && context.mounted) {
                                    setLocal(
                                      () => dueCtrl.text = _dateOnly(picked),
                                    );
                                  }
                                },
                                icon: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 18,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: notesCtrl,
                            decoration: InputDecoration(
                              labelText: _tr(
                                lang,
                                'تێبینی',
                                'ملاحظة',
                                'Note',
                              ),
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: () {
                  if (createNewCustomer && newNameCtrl.text.trim().isEmpty) {
                    _showMessage(
                      _tr(
                        lang,
                        'تکایە ناوی قەرزدار بنووسە.',
                        'يرجى إدخال اسم العميل.',
                        'Please enter customer name.',
                      ),
                    );
                    return;
                  }
                  if (!createNewCustomer && selectedCustomerId == null) {
                    _showMessage(
                      _tr(
                        lang,
                        'تکایە قەرزدارێک هەڵبژێرە.',
                        'يرجى اختيار عميل.',
                        'Please select a customer.',
                      ),
                    );
                    return;
                  }
                  if (_parseAmountToMinor(amountCtrl.text) <= 0) {
                    _showMessage(
                      _tr(
                        lang,
                        'بڕی قەرز دەبێت لە سفر زیاتر بێت.',
                        'يجب أن يكون مبلغ الدين أكبر من صفر.',
                        'Debt amount must be greater than zero.',
                      ),
                    );
                    return;
                  }
                  if (_parseAmountToMinor(downPaymentCtrl.text) >
                      _parseAmountToMinor(amountCtrl.text)) {
                    _showMessage(
                      _tr(
                        lang,
                        'پێشەکی ناتوانێت لە کۆی قەرز زیاتر بێت.',
                        'لا يمكن أن تكون الدفعة المقدمة أكبر من المبلغ الإجمالي.',
                        'Down payment cannot exceed total debt.',
                      ),
                    );
                    return;
                  }
                  if (staffNameCtrl.text.trim().isEmpty) {
                    _showMessage(
                      _tr(
                        lang,
                        'تکایە ناوی کارمەندی قەرزدەر بنووسە.',
                        'يرجى إدخال اسم الموظف المانح للدين.',
                        'Please enter the issuing staff member name.',
                      ),
                    );
                    return;
                  }
                  if (staffPhoneCtrl.text.trim().isEmpty) {
                    _showMessage(
                      _tr(
                        lang,
                        'تکایە ژمارە تەلەفۆنی کارمەندی قەرزدەر بنووسە.',
                        'يرجى إدخال رقم هاتف الموظف.',
                        'Please enter the issuing staff phone number.',
                      ),
                    );
                    return;
                  }
                  if (reasonCtrl.text.trim().isEmpty) {
                    _showMessage(
                      _tr(
                        lang,
                        'تکایە هۆکاری پێدانی قەرزەکە بنووسە یان هەڵبژێرە.',
                        'يرجى كتابة أو اختيار سبب منح الدين.',
                        'Please enter or select the reason for giving credit.',
                      ),
                    );
                    return;
                  }
                  Navigator.of(dialogContext).pop(true);
                },
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_tr(lang, 'تۆمارکردنی قەرز', 'تسجيل الدين', 'Save Debt')),
              ),
            ],
          );
        },
      ),
    );

    if (ok != true || !mounted) {
      _disposeLater(<TextEditingController>[
        newNameCtrl,
        newPhoneCtrl,
        amountCtrl,
        downPaymentCtrl,
        staffNameCtrl,
        staffPhoneCtrl,
        reasonCtrl,
        itemsCtrl,
        notesCtrl,
        dueCtrl,
        medSearchCtrl,
      ]);
      return;
    }

    try {
      setState(() {
        _saving = true;
        _error = null;
      });

      String customerId;
      final parsedDue = dueCtrl.text.trim().isEmpty
          ? null
          : _parseStrictDate(dueCtrl.text.trim());

      if (createNewCustomer) {
        final inserted = await _client
            .from(_customersTable)
            .insert(<String, dynamic>{
              'pharmacy_id': pharmacyId,
              'full_name': newNameCtrl.text.trim(),
              'phone': newPhoneCtrl.text.trim().isEmpty
                  ? null
                  : newPhoneCtrl.text.trim(),
              'customer_type': 'customer',
              'due_date': parsedDue == null ? null : _dateOnly(parsedDue),
            })
            .select('id')
            .single();
        customerId = (inserted['id'] ?? '').toString().trim();
      } else {
        customerId = selectedCustomerId!;
      }

      final debtMinor = _parseAmountToMinor(amountCtrl.text);
      final downMinor = _parseAmountToMinor(downPaymentCtrl.text);

      final issuerName = staffNameCtrl.text.trim();
      final issuerPhone = staffPhoneCtrl.text.trim();
      final creditReason = reasonCtrl.text.trim();

      final entriesToInsert = <Map<String, dynamic>>[
        <String, dynamic>{
          'pharmacy_id': pharmacyId,
          'customer_id': customerId,
          'entry_type': 'debt',
          'amount_minor': debtMinor,
          'items_summary': itemsCtrl.text.trim().isEmpty
              ? null
              : itemsCtrl.text.trim(),
          'staff_name': issuerName.isEmpty ? null : issuerName,
          'staff_phone': issuerPhone.isEmpty ? null : issuerPhone,
          'credit_reason': creditReason.isEmpty ? null : creditReason,
          'notes': notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
          'due_date': parsedDue == null ? null : _dateOnly(parsedDue),
        },
      ];

      if (downMinor > 0) {
        entriesToInsert.add(<String, dynamic>{
          'pharmacy_id': pharmacyId,
          'customer_id': customerId,
          'entry_type': 'payment',
          'amount_minor': downMinor,
          'payment_method': 'cash',
          'staff_name': issuerName.isEmpty ? null : issuerName,
          'staff_phone': issuerPhone.isEmpty ? null : issuerPhone,
          'notes': _tr(
            lang,
            'پێشەکی لە کاتی کڕیندا',
            'دفعة مقدمة عند الشراء',
            'Down payment at sale',
          ),
        });
      }

      await _client.from(_entriesTable).insert(entriesToInsert);
      if (issuerPhone.isNotEmpty) {
        _currentStaffPhone = issuerPhone;
      }

      if (parsedDue != null) {
        await _client
            .from(_customersTable)
            .update(<String, dynamic>{
              'due_date': _dateOnly(parsedDue),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', customerId)
            .eq('pharmacy_id', pharmacyId);
      }

      if (!mounted) return;
      final savedLang = _readLang();
      setState(() => _saving = false);
      _showMessage(
        _tr(
          savedLang,
          'فرۆشتنی قەرز بە سەرکەوتوویی تۆمار کرا.',
          'تم تسجيل البيع الآجل بنجاح.',
          'Credit sale recorded successfully.',
        ),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      if (_isMissingSchemaError(error)) {
        setState(() {
          _saving = false;
          _needsSchemaSetup = true;
          _error = null;
        });
      } else {
        setState(() {
          _saving = false;
          _error =
              '${_tr(currentLang, 'تۆمارکردنی قەرز سەرکەوتوو نەبوو', 'تعذر تسجيل الدين', 'Failed to save debt')}: $error';
        });
      }
    } finally {
      _disposeLater(<TextEditingController>[
        newNameCtrl,
        newPhoneCtrl,
        amountCtrl,
        downPaymentCtrl,
        staffNameCtrl,
        staffPhoneCtrl,
        reasonCtrl,
        itemsCtrl,
        notesCtrl,
        dueCtrl,
        medSearchCtrl,
      ]);
    }
  }

  Future<void> _openPaymentDialog(_CreditCustomer customer) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _saving) return;
    final lang = _readLang();

    final amountCtrl = TextEditingController(
      text: customer.balanceMinor > 0
          ? _minorToInput(customer.balanceMinor)
          : '',
    );
    final notesCtrl = TextEditingController();
    var paymentMethod = 'cash';

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Row(
            children: <Widget>[
              const Icon(Icons.payments_rounded, color: _green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_tr(lang, 'وەرگرتنەوەی قەرز', 'تحصيل دفعة دين', 'Collect Payment')} — ${customer.fullName}',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF4F4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFFD4D4)),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            _tr(
                              lang,
                              'قەرزی ماوە:',
                              'الرصيد المتبقي:',
                              'Remaining Balance:',
                            ),
                            style: const TextStyle(
                              color: _ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          _money(customer.balanceMinor),
                          style: const TextStyle(
                            color: _red,
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText:
                          '${_tr(lang, 'بڕی پارەی وەرگیراو *', 'المبلغ المستلم *', 'Amount Received *')} ($_currency)',
                      prefixIcon: const Icon(
                        Icons.attach_money_rounded,
                        color: _green,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (customer.balanceMinor > 0) ...<Widget>[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: <Widget>[
                        ActionChip(
                          label: Text(
                            _tr(
                              lang,
                              'پاکتاوکردنی تەواو',
                              'تسوية كاملة',
                              'Full Settlement',
                            ),
                            style: const TextStyle(
                              color: _green,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          onPressed: () => setLocal(() {
                            amountCtrl.text =
                                _minorToInput(customer.balanceMinor);
                          }),
                        ),
                        if (customer.balanceMinor >= 2)
                          ActionChip(
                            label: Text(
                              _tr(lang, 'نیوەی قەرز', 'نصف الدين', '50%'),
                              style: const TextStyle(
                                color: _blue,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            onPressed: () => setLocal(() {
                              amountCtrl.text = _minorToInput(
                                (customer.balanceMinor / 2).round(),
                              );
                            }),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    _tr(lang, 'شێوازی پارەدان', 'طريقة الدفع', 'Payment Method'),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <String>[
                      'cash',
                      'fib',
                      'fastpay',
                      'bank',
                    ].map((m) {
                      final selected = paymentMethod == m;
                      return ChoiceChip(
                        label: Text(
                          _paymentMethodLabel(m, lang),
                          style: TextStyle(
                            color: selected ? Colors.white : _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        selected: selected,
                        selectedColor: _green,
                        showCheckmark: false,
                        onSelected: (_) => setLocal(() => paymentMethod = m),
                      );
                    }).toList(growable: false),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(
                      labelText: _tr(lang, 'تێبینی', 'ملاحظات', 'Note'),
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _green),
              onPressed: () {
                if (_parseAmountToMinor(amountCtrl.text) <= 0) {
                  _showMessage(
                    _tr(
                      lang,
                      'بڕی پارەی وەرگیراو دەبێت لە سفر زیاتر بێت.',
                      'يجب أن يكون المبلغ المستلم أكبر من صفر.',
                      'Payment amount must be greater than zero.',
                    ),
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(true);
              },
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(_tr(lang, 'وەرگرتنەوە', 'تأكيد التحصيل', 'Confirm Payment')),
            ),
          ],
        ),
      ),
    );

    if (ok != true || !mounted) {
      _disposeLater(<TextEditingController>[amountCtrl, notesCtrl]);
      return;
    }

    try {
      setState(() {
        _saving = true;
        _error = null;
      });

      final amountMinor = _parseAmountToMinor(amountCtrl.text);
      await _client.from(_entriesTable).insert(<String, dynamic>{
        'pharmacy_id': pharmacyId,
        'customer_id': customer.id,
        'entry_type': 'payment',
        'amount_minor': amountMinor,
        'payment_method': paymentMethod,
        'staff_name': _currentStaffName.isEmpty ? null : _currentStaffName,
        'staff_phone': _currentStaffPhone.isEmpty ? null : _currentStaffPhone,
        'notes': notesCtrl.text.trim().isEmpty ? null : notesCtrl.text.trim(),
      });

      if (!mounted) return;
      final savedLang = _readLang();
      setState(() => _saving = false);
      _showMessage(
        _tr(
          savedLang,
          'وەرگرتنەوەی قەرز تۆمار کرا.',
          'تم تسجيل استلام الدفعة بنجاح.',
          'Payment recorded successfully.',
        ),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _saving = false;
        _error =
            '${_tr(currentLang, 'تۆمارکردنی وەرگرتنەوە سەرکەوتوو نەبوو', 'تعذر تسجيل الدفعة', 'Could not record payment')}: $error';
      });
    } finally {
      _disposeLater(<TextEditingController>[amountCtrl, notesCtrl]);
    }
  }

  Future<void> _deleteEntry(_CreditEntry entry) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || !_canDeleteEntry || _saving) return;
    final lang = _readLang();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _tr(lang, 'سڕینەوەی تۆمار', 'حذف القيد', 'Delete Entry'),
        ),
        content: Text(
          _tr(
            lang,
            'دڵنیایت لە سڕینەوەی ئەم تۆمارە؟ باڵانسی قەرزدارەکە خۆکارانە دووبارە هەژمار دەکرێتەوە.',
            'هل أنت متأكد من حذف هذا القيد؟ سيتم إعادة حساب رصيد العميل تلقائياً.',
            'Are you sure you want to delete this entry? The customer balance will recalculate automatically.',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_tr(lang, 'سڕینەوە', 'حذف', 'Delete')),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    try {
      setState(() => _saving = true);
      await _client
          .from(_entriesTable)
          .delete()
          .eq('id', entry.id)
          .eq('pharmacy_id', pharmacyId);
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(
        _tr(lang, 'تۆمارەکە سڕدرایەوە.', 'تم حذف القيد.', 'Entry deleted.'),
      );
      await _load(silent: true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            '${_tr(lang, 'سڕینەوە سەرکەوتوو نەبوو', 'تعذر الحذف', 'Delete failed')}: $error';
      });
    }
  }

  void _openLedgerSheet(_CreditCustomer customer) {
    final lang = _readLang();
    final customerEntries = _entries
        .where((e) => e.customerId == customer.id)
        .toList(growable: false);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (sheetContext) => Directionality(
        textDirection: lang.textDirection,
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (context, scrollController) => Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.receipt_long_rounded, color: _navy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            customer.fullName,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            '${_tr(lang, 'قەرزی ماوە', 'المتبقي', 'Remaining')}: ${_money(customer.balanceMinor)}',
                            style: TextStyle(
                              color: customer.balanceMinor > 0 ? _red : _green,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _openPaymentDialog(customer);
                      },
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: Text(
                        _tr(lang, 'وەرگرتنەوە', 'تحصيل', 'Collect'),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: customerEntries.isEmpty
                    ? Center(
                        child: Text(
                          _tr(
                            lang,
                            'هیچ جووڵەیەک بۆ ئەم هەژمارە تۆمار نەکراوە.',
                            'لا توجد حركات مسجلة لهذا الحساب.',
                            'No transactions recorded for this account yet.',
                          ),
                          style: const TextStyle(color: _muted),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: customerEntries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final entry = customerEntries[index];
                          final color = entry.isDebt ? _red : _green;
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8FAFD),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _border),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                CircleAvatar(
                                  radius: 19,
                                  backgroundColor: color.withValues(alpha: .12),
                                  child: Icon(
                                    entry.isDebt
                                        ? Icons.arrow_upward_rounded
                                        : Icons.arrow_downward_rounded,
                                    color: color,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          Text(
                                            entry.isDebt
                                                ? _tr(
                                                    lang,
                                                    'قەرزی نوێ',
                                                    'دين جديد',
                                                    'New Debt',
                                                  )
                                                : '${_tr(lang, 'وەرگرتنەوە', 'تسديد', 'Payment')} (${_paymentMethodLabel(entry.paymentMethod, lang)})',
                                            style: const TextStyle(
                                              color: _ink,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                          const Spacer(),
                                          Text(
                                            '${entry.isDebt ? '+' : '-'}${_money(entry.amountMinor)}',
                                            style: TextStyle(
                                              color: color,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        _dateTimeText(entry.createdAt),
                                        style: const TextStyle(
                                          color: _muted,
                                          fontSize: 11,
                                        ),
                                      ),
                                      if (entry.staffName.isNotEmpty ||
                                          entry.staffPhone.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: <Widget>[
                                            if (entry.staffName.isNotEmpty)
                                              _pill(
                                                '${entry.isDebt ? _tr(lang, 'کارمەندی قەرزدەر', 'الموظف المانح', 'Issued by') : _tr(lang, 'وەرگر', 'المستلم', 'Collected by')}: ${entry.staffName}',
                                                _navy,
                                              ),
                                            if (entry.staffPhone.isNotEmpty)
                                              InkWell(
                                                onTap: () {
                                                  Clipboard.setData(
                                                    ClipboardData(
                                                      text: entry.staffPhone,
                                                    ),
                                                  );
                                                  _showMessage(
                                                    _tr(
                                                      lang,
                                                      'ژمارە تەلەفۆنی کارمەند کۆپی کرا.',
                                                      'تم نسخ رقم هاتف الموظف.',
                                                      'Staff phone copied.',
                                                    ),
                                                  );
                                                },
                                                child: _pill(
                                                  '☎ ${entry.staffPhone}',
                                                  _blue,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                      if (entry.creditReason.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 5),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF8E8),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: const Color(0xFFF5DFAA),
                                            ),
                                          ),
                                          child: Text(
                                            '${_tr(lang, 'هۆکاری پێدان', 'سبب المنح', 'Reason')}: ${entry.creditReason}',
                                            style: const TextStyle(
                                              color: Color(0xFF7A4F00),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (entry.itemsSummary.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 5),
                                        Text(
                                          entry.itemsSummary,
                                          style: const TextStyle(
                                            color: _ink,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                      if (entry.notes.isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 3),
                                        Text(
                                          entry.notes,
                                          style: const TextStyle(
                                            color: _muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (_canDeleteEntry)
                                  IconButton(
                                    onPressed: () {
                                      Navigator.of(sheetContext).pop();
                                      _deleteEntry(entry);
                                    },
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      color: _muted,
                                      size: 20,
                                    ),
                                    tooltip: _tr(
                                      lang,
                                      'سڕینەوە',
                                      'حذف',
                                      'Delete',
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openReminderDialog(_CreditCustomer customer) async {
    final lang = _readLang();
    final pharmacy = _pharmacyName.isNotEmpty
        ? _pharmacyName
        : _tr(lang, 'دەرمانخانەی ڕێنما', 'صيدلية رينما', 'RENMA Pharmacy');
    final dueLine = customer.dueDate != null
        ? _tr(
            lang,
            '\nبەرواری دانەوە: ${_dateOnly(customer.dueDate!)}',
            '\nتاريخ الاستحقاق: ${_dateOnly(customer.dueDate!)}',
            '\nDue Date: ${_dateOnly(customer.dueDate!)}',
          )
        : '';

    final defaultMsg = _tr(
      lang,
      'سڵاو بەڕێز ${customer.fullName}،\nئەمە بیرخستنەوەیەکی دۆستانەیە لە $pharmacy دەربارەی قەرزی ماوەت کە بڕەکەی (${_money(customer.balanceMinor)})ـە.$dueLine\nسوپاس بۆ هاوکاریتان و هیوای تەندروستیتان بۆ دەخوازین.',
      'مرحباً ${customer.fullName}،\nتذكير ودي من $pharmacy بخصوص الرصيد المتبقي البالغ (${_money(customer.balanceMinor)}).$dueLine\nشكراً لتعاونكم ونتمنى لكم دوام الصحة.',
      'Hello ${customer.fullName},\nThis is a friendly reminder from $pharmacy regarding your remaining balance of ${_money(customer.balanceMinor)}.$dueLine\nThank you for your cooperation.',
    );

    final msgCtrl = TextEditingController(text: defaultMsg);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.chat_outlined, color: _green),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _tr(
                  lang,
                  'نامەی بیرخستنەوە (WhatsApp)',
                  'رسالة تذكير (واتساب)',
                  'Payment Reminder Message',
                ),
                style: const TextStyle(
                  color: _ink,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (customer.phone.isNotEmpty) ...<Widget>[
                Text(
                  '${_tr(lang, 'ژمارە تەلەفۆنی کڕیار', 'هاتف العميل', 'Customer Phone')}: ${customer.phone}',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                controller: msgCtrl,
                maxLines: 5,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_tr(lang, 'داخستن', 'إغلاق', 'Close')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: msgCtrl.text.trim()));
              Navigator.of(dialogContext).pop();
              _showMessage(
                _tr(
                  lang,
                  'نامەی بیرخستنەوە کۆپی کرا — ئامادەیە بۆ ناردن لە WhatsApp.',
                  'تم نسخ رسالة التذكير — جاهزة للإرسال عبر واتساب.',
                  'Reminder message copied — ready to paste in WhatsApp.',
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: Text(
              _tr(
                lang,
                'کۆپیکردنی نامە',
                'نسخ الرسالة',
                'Copy Message',
              ),
            ),
          ),
        ],
      ),
    );

    _disposeLater(<TextEditingController>[msgCtrl]);
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_needsSchemaSetup) {
      return _schemaSetupView(lang);
    }

    if (_error != null && _customers.isEmpty) {
      return _errorPage(lang);
    }

    final visible = _visibleCustomers;

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          _header(lang),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 12),
            _errorBanner(),
          ],
          const SizedBox(height: 14),
          _metricsGrid(lang),
          const SizedBox(height: 14),
          _controlsCard(lang),
          const SizedBox(height: 14),
          _customersList(lang, visible),
        ],
      ),
    );
  }

  Widget _header(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.credit_score_rounded, color: _navy, size: 30),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _tr(
                      lang,
                      'فرۆشتنی قەرز',
                      'المبيعات الآجلة (الديون)',
                      'Credit / Debt Sales',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  if (_pharmacyName.isNotEmpty)
                    Text(
                      _pharmacyName,
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                ],
              ),
              const SizedBox(width: 10),
              _pill('LIVE', _green),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: _saving ? null : () => _openAddDebtDialog(),
                icon: const Icon(Icons.add_rounded, size: 19),
                label: Text(
                  _tr(
                    lang,
                    'تۆمارکردنی قەرزی نوێ',
                    'تسجيل دين جديد',
                    'New Credit Sale',
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _saving ? null : () => _openCustomerDialog(),
                icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                label: Text(
                  _tr(
                    lang,
                    'زیادکردنی قەرزدار',
                    'إضافة عميل',
                    'Add Customer',
                  ),
                ),
              ),
              IconButton(
                onPressed:
                    _saving || _refreshing ? null : () => _load(silent: true),
                tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
                icon: _refreshing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _metricsGrid(RenmaAppLanguage lang) {
    final cards = <Widget>[
      _metricCard(
        icon: Icons.account_balance_wallet_outlined,
        color: _red,
        title: _tr(
          lang,
          'کۆی قەرزی ماوە',
          'إجمالي الديون المتبقية',
          'Total Outstanding',
        ),
        value: _money(_totalOutstandingMinor),
        note: _tr(
          lang,
          'کۆی پارەی لای قەرزداران',
          'المبلغ المستحق لدى العملاء',
          'Receivable balance',
        ),
      ),
      _metricCard(
        icon: Icons.savings_outlined,
        color: _green,
        title: _tr(
          lang,
          'وەرگیراوی ئەم مانگە',
          'المحصّل هذا الشهر',
          'Collected This Month',
        ),
        value: _money(_collectedThisMonthMinor),
        note: _tr(
          lang,
          'پارەی گەڕاوە بۆ سندوق',
          'دفعات مستلمة هذا الشهر',
          'Payments received',
        ),
      ),
      _metricCard(
        icon: Icons.groups_outlined,
        color: _blue,
        title: _tr(
          lang,
          'قەرزدارە چالاکەکان',
          'العملاء المدينون',
          'Active Debtors',
        ),
        value: '$_activeDebtorsCount',
        note: '${_customers.length} ${_tr(lang, 'کۆی هەژمارەکان', 'إجمالي الحسابات', 'total accounts')}',
      ),
      _metricCard(
        icon: Icons.event_busy_rounded,
        color: _overdueCount > 0 ? _orange : _green,
        title: _tr(
          lang,
          'قەرزە دواکەوتووەکان',
          'الديون المتأخرة',
          'Overdue Accounts',
        ),
        value: '$_overdueCount',
        note: _overdueCount > 0
            ? _tr(
                lang,
                'کاتی دانەوەیان تێپەڕیوە',
                'تجاوزت موعد السداد',
                'Past due date',
              )
            : _tr(
                lang,
                'هیچ دواکەوتوویەک نییە',
                'لا توجد متأخرات',
                'All on schedule',
              ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 980
            ? 4
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        const gap = 10.0;
        final width = (constraints.maxWidth - (gap * (columns - 1))) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((card) => SizedBox(width: width, child: card))
              .toList(growable: false),
        );
      },
    );
  }

  Widget _controlsCard(RenmaAppLanguage lang) {
    final settledCount = _customers.length - _activeDebtorsCount;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              labelText: _tr(
                lang,
                'گەڕان بە ناوی کڕیار، تەلەفۆن، ناوی کارمەندی قەرزدەر یان هۆکار',
                'البحث باسم العميل، الهاتف، الموظف المانح أو السبب',
                'Search by customer, phone, issuing staff, or reason',
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: _search.clear,
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              _filterChip(
                label:
                    '${_tr(lang, 'هەموو', 'الكل', 'All')} (${_customers.length})',
                selected: _filter == _CreditFilter.all,
                onTap: () => setState(() => _filter = _CreditFilter.all),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'قەرزدارەکان', 'عليهم رصيد', 'With Balance')} ($_activeDebtorsCount)',
                selected: _filter == _CreditFilter.withBalance,
                activeColor: _red,
                onTap: () =>
                    setState(() => _filter = _CreditFilter.withBalance),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'دواکەوتوو', 'متأخر', 'Overdue')} ($_overdueCount)',
                selected: _filter == _CreditFilter.overdue,
                activeColor: _orange,
                onTap: () => setState(() => _filter = _CreditFilter.overdue),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'پاکتاوکراو', 'مسدّد', 'Settled')} ($settledCount)',
                selected: _filter == _CreditFilter.settled,
                activeColor: _green,
                onTap: () => setState(() => _filter = _CreditFilter.settled),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _customersList(RenmaAppLanguage lang, List<_CreditCustomer> rows) {
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                const Icon(Icons.menu_book_outlined, color: _blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr(
                      lang,
                      'دەفتەری قەرزداران',
                      'دفتر الحسابات الآجلة',
                      'Credit Accounts Ledger',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F8FD),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _border),
                  ),
                  child: Text(
                    '${rows.length} / ${_customers.length}',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                children: <Widget>[
                  const Icon(
                    Icons.credit_score_outlined,
                    size: 46,
                    color: Color(0xFF9FB0CA),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _customers.isEmpty
                        ? _tr(
                            lang,
                            'هێشتا هیچ فرۆشتنێکی قەرز تۆمار نەکراوە. لە دوگمەی «تۆمارکردنی قەرزی نوێ» دەست پێ بکە.',
                            'لا توجد مبيعات آجلة مسجلة بعد. ابدأ من زر «تسجيل دين جديد».',
                            'No credit sales recorded yet. Click "New Credit Sale" to start.',
                          )
                        : _tr(
                            lang,
                            'هیچ قەرزدارێک بەم گەڕان یان فلتەرە نەدۆزرایەوە.',
                            'لا يوجد عملاء مطابقون لهذا البحث أو الفلتر.',
                            'No accounts match your search or filter.',
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted, fontSize: 14),
                  ),
                ],
              ),
            )
          else
            ...rows.map((customer) => _customerTile(customer, lang)),
        ],
      ),
    );
  }

  Widget _customerTile(_CreditCustomer c, RenmaAppLanguage lang) {
    final typeColor = _customerTypeColor(c.customerType);
    final hasDebt = c.balanceMinor > 0;
    final hasLimit = c.creditLimitMinor > 0;
    final limitRatio =
        hasLimit ? (c.balanceMinor / c.creditLimitMinor).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFF0F3F8))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              CircleAvatar(
                radius: 24,
                backgroundColor: typeColor.withValues(alpha: .12),
                child: Text(
                  c.fullName.isEmpty
                      ? 'C'
                      : c.fullName.characters.first.toUpperCase(),
                  style: TextStyle(
                    color: typeColor,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          c.fullName,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        _pill(_customerTypeLabel(c.customerType, lang), typeColor),
                        if (c.isOverdue)
                          _pill(
                            _tr(lang, 'دواکەوتوو !', 'متأخر !', 'Overdue !'),
                            _red,
                          )
                        else if (!hasDebt)
                          _pill(
                            _tr(lang, 'پاکتاوکراو ✓', 'مسدّد ✓', 'Settled ✓'),
                            _green,
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: <Widget>[
                        if (c.phone.isNotEmpty)
                          InkWell(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: c.phone));
                              _showMessage(
                                _tr(
                                  lang,
                                  'ژمارە تەلەفۆن کۆپی کرا.',
                                  'تم نسخ رقم الهاتف.',
                                  'Phone copied.',
                                ),
                              );
                            },
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.phone_outlined,
                                  size: 14,
                                  color: _muted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  c.phone,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (c.dueDate != null)
                          Text(
                            '${_tr(lang, 'کاتی دانەوە', 'موعد السداد', 'Due')}: ${_dateOnly(c.dueDate!)}',
                            style: TextStyle(
                              color: c.isOverdue ? _red : _muted,
                              fontSize: 12,
                              fontWeight: c.isOverdue
                                  ? FontWeight.w900
                                  : FontWeight.w600,
                            ),
                          ),
                        Text(
                          '${_tr(lang, 'کۆی قەرز', 'إجمالي الدين', 'Total')}: ${_money(c.totalDebtMinor)} • ${_tr(lang, 'دراوەتەوە', 'المدفوع', 'Paid')}: ${_money(c.totalPaidMinor)}',
                          style: const TextStyle(color: _muted, fontSize: 12),
                        ),
                      ],
                    ),
                    if (hasLimit && hasDebt) ...<Widget>[
                      const SizedBox(height: 8),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: limitRatio,
                                minHeight: 6,
                                backgroundColor: const Color(0xFFE9EFF8),
                                color: limitRatio >= 0.9
                                    ? _red
                                    : limitRatio >= 0.7
                                        ? _orange
                                        : _blue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${_tr(lang, 'سنوور', 'الحد', 'Limit')}: ${_money(c.creditLimitMinor)}',
                            style: const TextStyle(
                              color: _muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (c.latestDebtStaffName.isNotEmpty ||
                        c.latestDebtStaffPhone.isNotEmpty ||
                        c.latestDebtReason.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4F8FF),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFD6E5FA)),
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            if (c.latestDebtStaffName.isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  const Icon(
                                    Icons.badge_outlined,
                                    size: 14,
                                    color: _navy,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${_tr(lang, 'کارمەندی قەرزدەر', 'الموظف', 'Staff')}: ${c.latestDebtStaffName}',
                                    style: const TextStyle(
                                      color: _navy,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            if (c.latestDebtStaffPhone.isNotEmpty)
                              InkWell(
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: c.latestDebtStaffPhone),
                                  );
                                  _showMessage(
                                    _tr(
                                      lang,
                                      'ژمارە تەلەفۆنی کارمەند کۆپی کرا.',
                                      'تم نسخ رقم هاتف الموظف.',
                                      'Staff phone copied.',
                                    ),
                                  );
                                },
                                child: Text(
                                  '☎ ${c.latestDebtStaffPhone}',
                                  style: const TextStyle(
                                    color: _blue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            if (c.latestDebtReason.isNotEmpty)
                              Text(
                                '${_tr(lang, 'هۆکار', 'السبب', 'Reason')}: ${c.latestDebtReason}',
                                style: const TextStyle(
                                  color: Color(0xFF7A4F00),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    _tr(lang, 'قەرزی ماوە', 'المتبقي', 'Balance'),
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                  Text(
                    _money(c.balanceMinor),
                    style: TextStyle(
                      color: hasDebt ? _red : _green,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (hasDebt)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _saving ? null : () => _openPaymentDialog(c),
                  icon: const Icon(Icons.payments_outlined, size: 17),
                  label: Text(
                    _tr(lang, 'وەرگرتنەوەی قەرز', 'تحصيل دفعة', 'Collect'),
                  ),
                ),
              OutlinedButton.icon(
                onPressed:
                    _saving ? null : () => _openAddDebtDialog(preselected: c),
                icon: const Icon(Icons.add_rounded, size: 17),
                label: Text(
                  _tr(lang, 'زیادکردنی قەرز', 'إضافة دين', 'Add Debt'),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _openLedgerSheet(c),
                icon: const Icon(Icons.history_rounded, size: 17),
                label: Text(
                  _tr(lang, 'وردەکاری و مێژوو', 'السجل والتفاصيل', 'Ledger'),
                ),
              ),
              if (hasDebt)
                OutlinedButton.icon(
                  onPressed: () => _openReminderDialog(c),
                  icon: const Icon(
                    Icons.chat_outlined,
                    size: 17,
                    color: _green,
                  ),
                  label: Text(
                    _tr(lang, 'نامەی بیرخستنەوە', 'رسالة تذكير', 'Reminder'),
                    style: const TextStyle(color: _green),
                  ),
                ),
              IconButton(
                onPressed: _saving ? null : () => _openCustomerDialog(existing: c),
                tooltip: _tr(lang, 'دەستکاری', 'تعديل', 'Edit'),
                icon: const Icon(Icons.edit_outlined, size: 20, color: _navy),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _schemaSetupView(RenmaAppLanguage lang) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 680),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(26),
        decoration: _cardDecoration(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Icon(Icons.storage_rounded, size: 48, color: _blue),
            const SizedBox(height: 12),
            Text(
              _tr(
                lang,
                'چالاککردنی یەکجارەیی خشتەکانی «فرۆشتنی قەرز» لە Supabase',
                'تفعيل جداول «المبيعات الآجلة» لمرة واحدة في Supabase',
                'One-Time Supabase Setup for Credit Sales',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _tr(
                lang,
                'شاشەی فرۆشتنی قەرز ئامادەیە، تەنها پێویستە یەک جار کۆدی SQL لە Supabase -> SQL Editor ڕەن بکەیت تا خشتەکانی قەرزداران دروست بن:',
                'شاشة المبيعات الآجلة جاهزة، فقط قم بتشغيل كود SQL مرة واحدة في Supabase -> SQL Editor لإنشاء جداول الديون:',
                'The Credit Sales screen is ready. Run the SQL script once in Supabase -> SQL Editor to create the credit tables:',
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, height: 1.6),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: <Widget>[
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _navy),
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: _setupSql));
                    _showMessage(
                      _tr(
                        lang,
                        'کۆدی SQL کۆپی کرا! لە Supabase -> SQL Editor دایبنێ و Run بکە.',
                        'تم نسخ كود SQL! الصقه في Supabase -> SQL Editor واضغط Run.',
                        'SQL copied! Paste it in Supabase -> SQL Editor and click Run.',
                      ),
                    );
                  },
                  icon: const Icon(Icons.copy_rounded),
                  label: Text(
                    _tr(
                      lang,
                      'کۆپیکردنی کۆدی SQL',
                      'نسخ كود SQL',
                      'Copy SQL Script',
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(
                    _tr(
                      lang,
                      'ڕەنم کرد — نوێکردنەوە',
                      'تم التشغيل — تحديث',
                      'Done — Reload',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricCard({
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    required String note,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 130),
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: color, size: 25),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 23,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color activeColor = _blue,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : _ink,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
      selected: selected,
      selectedColor: activeColor,
      backgroundColor: const Color(0xFFF5F8FD),
      side: BorderSide(color: selected ? activeColor : _border),
      showCheckmark: false,
      onSelected: (_) => onTap(),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
    );
  }

  Widget _errorBanner() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFCCD3)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.error_outline, color: _red),
          const SizedBox(width: 8),
          Expanded(child: Text(_error!, style: const TextStyle(color: _red))),
        ],
      ),
    );
  }

  Widget _errorPage(RenmaAppLanguage lang) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        decoration: _cardDecoration(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline_rounded, size: 44, color: _red),
            const SizedBox(height: 12),
            Text(
              _tr(
                lang,
                'بەشی فرۆشتنی قەرز نەکرایەوە',
                'تعذر فتح قسم المبيعات الآجلة',
                'Credit sales unavailable',
              ),
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, height: 1.5),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(
                _tr(lang, 'دووبارە هەوڵ بدە', 'حاول مرة أخرى', 'Retry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CreditCustomer {
  const _CreditCustomer({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.customerType,
    required this.creditLimitMinor,
    required this.dueDate,
    required this.notes,
    required this.totalDebtMinor,
    required this.totalPaidMinor,
    required this.lastActivityAt,
    this.latestDebtStaffName = '',
    this.latestDebtStaffPhone = '',
    this.latestDebtReason = '',
  });

  final String id;
  final String fullName;
  final String phone;
  final String customerType;
  final int creditLimitMinor;
  final DateTime? dueDate;
  final String notes;
  final int totalDebtMinor;
  final int totalPaidMinor;
  final DateTime? lastActivityAt;
  final String latestDebtStaffName;
  final String latestDebtStaffPhone;
  final String latestDebtReason;

  int get balanceMinor => totalDebtMinor - totalPaidMinor;

  bool get isOverdue {
    if (balanceMinor <= 0 || dueDate == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return dueDate!.isBefore(today);
  }
}

class _CreditEntry {
  const _CreditEntry({
    required this.id,
    required this.customerId,
    required this.entryType,
    required this.amountMinor,
    required this.paymentMethod,
    required this.itemsSummary,
    required this.staffName,
    required this.staffPhone,
    required this.creditReason,
    required this.notes,
    required this.dueDate,
    required this.createdAt,
  });

  factory _CreditEntry.fromMap(Map<String, dynamic> map) {
    final amountRaw = map['amount_minor'];
    final amount = amountRaw is int
        ? amountRaw
        : amountRaw is num
            ? amountRaw.round()
            : int.tryParse(amountRaw?.toString() ?? '') ?? 0;

    DateTime? parsedDue;
    final dueStr = (map['due_date'] ?? '').toString().trim();
    if (dueStr.isNotEmpty) {
      final d = DateTime.tryParse(dueStr);
      if (d != null) parsedDue = DateTime(d.year, d.month, d.day);
    }

    return _CreditEntry(
      id: (map['id'] ?? '').toString().trim(),
      customerId: (map['customer_id'] ?? '').toString().trim(),
      entryType: (map['entry_type'] ?? 'debt').toString().trim().toLowerCase(),
      amountMinor: amount,
      paymentMethod: map['payment_method']?.toString().trim(),
      itemsSummary: (map['items_summary'] ?? '').toString().trim(),
      staffName: (map['staff_name'] ?? '').toString().trim(),
      staffPhone: (map['staff_phone'] ?? '').toString().trim(),
      creditReason: (map['credit_reason'] ?? '').toString().trim(),
      notes: (map['notes'] ?? '').toString().trim(),
      dueDate: parsedDue,
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()),
    );
  }

  final String id;
  final String customerId;
  final String entryType;
  final int amountMinor;
  final String? paymentMethod;
  final String itemsSummary;
  final String staffName;
  final String staffPhone;
  final String creditReason;
  final String notes;
  final DateTime? dueDate;
  final DateTime? createdAt;

  bool get isDebt => entryType == 'debt';
}
