import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';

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

class RenmaPharmacyLiveFinance extends StatefulWidget {
  const RenmaPharmacyLiveFinance({
    super.key,
    this.showHistory = false,
  });

  final bool showHistory;

  @override
  State<RenmaPharmacyLiveFinance> createState() =>
      _RenmaPharmacyLiveFinanceState();
}

class _RenmaPharmacyLiveFinanceState extends State<RenmaPharmacyLiveFinance> {
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFD63D4F);
  static const Color _gold = Color(0xFFB26A00);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF66758F);
  static const Color _border = Color(0xFFDDE6F2);

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _accessCodeController = TextEditingController();
  final TextEditingController _daysController =
      TextEditingController(text: '7');

  bool _loading = true;
  bool _actionBusy = false;
  String? _error;

  List<_ProfitContext> _contexts = const <_ProfitContext>[];
  _ProfitContext? _context;

  bool _isOwner = false;
  bool _canViewProfit = false;
  bool _delegated = false;
  String? _delegationId;
  String _delegatedStaffName = '';
  String _delegatedStaffRole = '';
  DateTime? _delegationActivatedAt;
  DateTime? _delegationExpiresAt;

  List<_StaffCandidate> _candidates = const <_StaffCandidate>[];
  String? _selectedStaffId;
  String _durationMode = 'always';

  int _revenueEffect = 0;
  int _expenseEffect = 0;
  int _netProfit = 0;
  int _salesTotal = 0;
  int _purchaseTotal = 0;
  int _cogs = 0;
  int _grossProfit = 0;

  List<Map<String, dynamic>> _sales = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _purchases = const <Map<String, dynamic>>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _accessCodeController.dispose();
    _daysController.dispose();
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

  List<Map<String, dynamic>> _list(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  int _int(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.round();
    return num.tryParse(value?.toString() ?? '')?.round() ?? 0;
  }

  bool _bool(dynamic value) => value == true;

  Future<void> _load({String? preferredPharmacyId}) async {
    if (!mounted) return;
    final lang = _readLang();

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final contextRaw = await _client.rpc('renma_pharmacy_profit_context_v1');
      final contextRows = _list(contextRaw);

      if (contextRows.isEmpty) {
        throw StateError(
          _tr(
            lang,
            'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
            'لم يتم العثور على صيدلية نشطة.',
            'No active pharmacy found.',
          ),
        );
      }

      final contexts = contextRows
          .map(_ProfitContext.fromMap)
          .where((item) => item.pharmacyId.isNotEmpty)
          .toList(growable: false);

      if (contexts.isEmpty) {
        throw StateError(
          _tr(
            lang,
            'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
            'لم يتم العثور على صيدلية نشطة.',
            'No active pharmacy found.',
          ),
        );
      }

      final preferred = preferredPharmacyId ?? _context?.pharmacyId ?? '';

      final selected = contexts.firstWhere(
        (item) => item.pharmacyId == preferred,
        orElse: () => contexts.first,
      );

      final statusRaw = await _client.rpc(
        'renma_pharmacy_profit_access_status_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': selected.pharmacyId,
        },
      );

      final statusRows = _list(statusRaw);
      if (statusRows.isEmpty) {
        throw StateError(
          _tr(
            lang,
            'دۆخی دەسەڵاتی قازانج نەدۆزرایەوە.',
            'لم يتم العثور على حالة صلاحية الأرباح.',
            'Profit access status not found.',
          ),
        );
      }

      final status = statusRows.first;
      final isOwner = _bool(status['is_owner']);
      final canView = _bool(status['can_view_profit']);
      final delegated = _bool(status['delegated']);

      List<_StaffCandidate> candidates = const <_StaffCandidate>[];

      if (isOwner) {
        final candidatesRaw = await _client.rpc(
          'renma_pharmacy_profit_delegate_candidates_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': selected.pharmacyId,
          },
        );

        candidates = _list(candidatesRaw)
            .map(_StaffCandidate.fromMap)
            .where((item) => item.staffId.isNotEmpty)
            .toList(growable: false);
      }

      var revenueEffect = 0;
      var expenseEffect = 0;
      var netProfit = 0;
      var salesTotal = 0;
      var purchaseTotal = 0;
      var cogs = 0;
      var grossProfit = 0;
      List<Map<String, dynamic>> sales = const <Map<String, dynamic>>[];
      List<Map<String, dynamic>> purchases = const <Map<String, dynamic>>[];

      if (canView) {
        final now = DateTime.now();
        final start = DateTime(now.year, now.month, 1);
        final fromDate = _date(start);
        final toDate = _date(now);

        final profitRaw = await _client.rpc(
          'renma_pharmacy_profit_loss_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': selected.pharmacyId,
            'p_from': fromDate,
            'p_to': toDate,
          },
        );

        final profitRows = _list(profitRaw);

        if (profitRows.isNotEmpty) {
          revenueEffect = _int(
            profitRows.first['period_total_revenue_effect_base_minor'],
          );
          expenseEffect = _int(
            profitRows.first['period_total_expense_effect_base_minor'],
          );
          netProfit = _int(
            profitRows.first['period_net_profit_base_minor'],
          );

          for (final row in profitRows) {
            if ((row['account_code'] ?? '').toString() == '5010') {
              cogs = _int(row['profit_effect_base_minor']).abs();
              break;
            }
          }
        }

        // Detailed purchase/sales history is shown only to the pharmacy owner.
        // Delegated staff receive profit results, not the owner's detailed
        // purchase history or cost records.
        if (isOwner) {
          final fromTimestamp = start.toUtc().toIso8601String();
          final toTimestamp = now.toUtc().toIso8601String();

          final results = await Future.wait<dynamic>(<Future<dynamic>>[
            _client.rpc(
              'renma_pharmacy_sales_history_v1',
              params: <String, dynamic>{
                'p_pharmacy_id': selected.pharmacyId,
                'p_from': fromTimestamp,
                'p_to': toTimestamp,
                'p_limit': 100,
                'p_offset': 0,
              },
            ),
            _client.rpc(
              'renma_pharmacy_purchases_history_v1',
              params: <String, dynamic>{
                'p_pharmacy_id': selected.pharmacyId,
                'p_supplier_id': null,
                'p_from': fromTimestamp,
                'p_to': toTimestamp,
                'p_limit': 100,
                'p_offset': 0,
              },
            ),
          ]);

          sales = _list(results[0]);
          purchases = _list(results[1]);

          salesTotal = sales.fold<int>(
            0,
            (sum, row) =>
                sum + _int(row['net_sales_after_returns_base_minor']),
          );

          purchaseTotal = purchases.fold<int>(
            0,
            (sum, row) =>
                sum +
                _int(row['net_inventory_cost_after_returns_base_minor']),
          );

          grossProfit = salesTotal - cogs;
        }
      }

      if (!mounted) return;

      final delegationId = status['delegation_id']?.toString().trim();

      setState(() {
        _contexts = contexts;
        _context = selected;

        _isOwner = isOwner;
        _canViewProfit = canView;
        _delegated = delegated;
        _delegationId =
            delegationId == null || delegationId.isEmpty ? null : delegationId;
        _delegatedStaffName = (status['delegated_staff_name'] ?? '').toString();
        _delegatedStaffRole = (status['delegated_staff_role'] ?? '').toString();
        _delegationActivatedAt = _parseDate(status['activated_at']);
        _delegationExpiresAt = _parseDate(status['expires_at']);

        _candidates = candidates;
        if (_selectedStaffId == null ||
            !candidates.any((item) => item.staffId == _selectedStaffId)) {
          _selectedStaffId =
              candidates.isEmpty ? null : candidates.first.staffId;
        }

        _revenueEffect = revenueEffect;
        _expenseEffect = expenseEffect;
        _netProfit = netProfit;
        _salesTotal = salesTotal;
        _purchaseTotal = purchaseTotal;
        _cogs = cogs;
        _grossProfit = grossProfit;
        _sales = sales;
        _purchases = purchases;

        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _loading = false;
        _error =
            '${_tr(currentLang, 'نەتوانرا بەشی قازانج بخوێندرێتەوە', 'تعذر تحميل قسم الأرباح', 'Could not load finance module')}: $error';
      });
    }
  }

  Future<void> _activateCode() async {
    final ctx = _context;
    if (ctx == null || _actionBusy) return;
    final lang = _readLang();

    final code = _accessCodeController.text.trim().toUpperCase();
    if (!RegExp(r'^[0-9A-F]{8}$').hasMatch(code)) {
      _showMessage(
        _tr(
          lang,
          'کۆدەکە دەبێت 8 پیت بێت؛ تەنها 0-9 و A-F.',
          'يجب أن يتكون الرمز من 8 خانات؛ فقط 0-9 و A-F.',
          'Code must be 8 characters using only 0-9 and A-F.',
        ),
        error: true,
      );
      return;
    }

    setState(() => _actionBusy = true);

    try {
      final raw = await _client.rpc(
        'renma_pharmacy_profit_delegate_activate_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': ctx.pharmacyId,
          'p_access_code': code,
        },
      );

      final rows = _list(raw);
      if (rows.isEmpty) {
        throw StateError(
          _tr(
            _readLang(),
            'وەڵامی دەسەڵات نەگەڕایەوە.',
            'لم يصل رد الصلاحية.',
            'No access response returned.',
          ),
        );
      }

      final row = rows.first;
      final granted = _bool(row['access_granted']);
      final status = (row['status'] ?? '').toString();
      final currentLang = _readLang();

      if (!granted) {
        _showMessage(_activationStatusText(status, currentLang), error: true);
        return;
      }

      _accessCodeController.clear();
      _showMessage(
        _tr(
          currentLang,
          'دەسەڵاتی بینینی قازانج چالاک کرا.',
          'تم تفعيل صلاحية عرض الأرباح.',
          'Profit viewing access activated.',
        ),
      );
      await _load(preferredPharmacyId: ctx.pharmacyId);
    } catch (error) {
      final currentLang = _readLang();
      _showMessage(
        '${_tr(currentLang, 'کۆدەکە چالاک نەکرا', 'تعذر تفعيل الرمز', 'Could not activate code')}: $error',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => _actionBusy = false);
      }
    }
  }

  Future<void> _createDelegation() async {
    final ctx = _context;
    final staffId = _selectedStaffId;
    final lang = _readLang();

    if (ctx == null || staffId == null || _actionBusy) return;

    int? validDays;
    if (_durationMode == 'temporary') {
      validDays = int.tryParse(_daysController.text.trim());
      if (validDays == null || validDays <= 0) {
        _showMessage(
          _tr(
            lang,
            'ژمارەی ڕۆژ بە ژمارەیەکی دروست بنووسە.',
            'أدخل عدد الأيام برقم صحيح.',
            'Enter a valid positive number of days.',
          ),
          error: true,
        );
        return;
      }
    }

    setState(() => _actionBusy = true);

    try {
      final raw = await _client.rpc(
        'renma_pharmacy_profit_delegate_create_v2',
        params: <String, dynamic>{
          'p_pharmacy_id': ctx.pharmacyId,
          'p_staff_id': staffId,
          'p_access_mode': _durationMode,
          'p_valid_days': validDays,
          'p_request_key': _uuidV4(),
        },
      );

      final rows = _list(raw);
      if (rows.isEmpty) {
        throw StateError(
          _tr(
            _readLang(),
            'کۆدی دەسەڵات دروست نەکرا.',
            'لم يتم إنشاء رمز الصلاحية.',
            'Access code was not created.',
          ),
        );
      }

      final row = rows.first;
      final code = (row['access_code'] ?? '').toString();
      final staffName = (row['staff_name'] ?? '').toString();
      final expiresAt = _parseDate(row['expires_at']);
      final mode = (row['access_mode'] ?? '').toString();

      if (!mounted) return;
      final currentLang = _readLang();

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Row(
              children: <Widget>[
                const Icon(Icons.key_rounded, color: _blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr(
                      currentLang,
                      'کۆدی دەسەڵات',
                      'رمز الصلاحية',
                      'Access Code',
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
                  Text(
                    '${_tr(currentLang, 'ستاف', 'الموظف', 'Staff')}: $staffName',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF2FF),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: const Color(0xFFCFE1FF),
                      ),
                    ),
                    child: SelectableText(
                      code,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: _blue,
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    mode == 'always'
                        ? _tr(
                            currentLang,
                            'ماوە: هەمیشە، تا خاوەن دەسەڵاتەکە ڕابگرێت.',
                            'المدة: دائم، حتى يقوم المالك بإيقاف الصلاحية.',
                            'Duration: Permanent, until revoked by the owner.',
                          )
                        : '${_tr(currentLang, 'بەسەرچوون', 'ينتهي في', 'Expires')}: ${_dateTimeText(expiresAt)}',
                    style: const TextStyle(
                      color: _muted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _tr(
                      currentLang,
                      'کۆدەکە تەنها ئەم جارە پیشان دەدرێت. بە ستافی دیاریکراو بیدە.',
                      'يُعرض هذا الرمز مرة واحدة فقط. أعطه للموظف المحدد.',
                      'This code is shown only once. Share it with the selected staff member.',
                    ),
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text(
                          _tr(
                            currentLang,
                            'کۆدەکە کۆپی کرا.',
                            'تم نسخ الرمز.',
                            'Code copied.',
                          ),
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.copy_rounded),
                label: Text(_tr(currentLang, 'کۆپی', 'نسخ', 'Copy')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: Text(_tr(currentLang, 'باشە', 'حسناً', 'OK')),
              ),
            ],
          );
        },
      );

      await _load(preferredPharmacyId: ctx.pharmacyId);
    } catch (error) {
      final currentLang = _readLang();
      _showMessage(
        '${_tr(currentLang, 'کۆدی دەسەڵات دروست نەکرا', 'تعذر إنشاء رمز الصلاحية', 'Could not create access code')}: $error',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => _actionBusy = false);
      }
    }
  }

  Future<void> _revokeDelegation() async {
    final ctx = _context;
    final delegationId = _delegationId;

    if (ctx == null || delegationId == null || _actionBusy) {
      return;
    }

    final lang = _readLang();
    final staffLabel = _delegatedStaffName.isEmpty
        ? _tr(lang, 'ئەم ستافە', 'هذا الموظف', 'this staff member')
        : _delegatedStaffName;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _tr(lang, 'ڕاگرتنی دەسەڵات', 'إيقاف الصلاحية', 'Revoke Access'),
        ),
        content: Text(
          _tr(
            lang,
            'دەسەڵاتی $staffLabel بۆ بینینی قازانج ڕابگیرێت؟',
            'هل تريد إيقاف صلاحية $staffLabel لعرض الأرباح؟',
            'Revoke profit viewing access for $staffLabel?',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr(lang, 'نەخێر', 'لا', 'No')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              _tr(lang, 'بەڵێ، ڕایبگرە', 'نعم، أوقفه', 'Yes, Revoke'),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _actionBusy = true);

    try {
      final changed = await _client.rpc(
        'renma_pharmacy_profit_delegate_revoke_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': ctx.pharmacyId,
          'p_delegation_id': delegationId,
        },
      );

      final currentLang = _readLang();
      if (changed != true) {
        throw StateError(
          _tr(
            currentLang,
            'دەسەڵات پێشتر ڕاگیراوە.',
            'تم إيقاف الصلاحية مسبقاً.',
            'Access was already revoked.',
          ),
        );
      }

      _showMessage(
        _tr(
          currentLang,
          'دەسەڵاتی ستاف ڕاگیرا.',
          'تم إيقاف صلاحية الموظف.',
          'Staff access revoked.',
        ),
      );
      await _load(preferredPharmacyId: ctx.pharmacyId);
    } catch (error) {
      final currentLang = _readLang();
      _showMessage(
        '${_tr(currentLang, 'دەسەڵات ڕانەگیرا', 'تعذر إيقاف الصلاحية', 'Could not revoke access')}: $error',
        error: true,
      );
    } finally {
      if (mounted) {
        setState(() => _actionBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _errorPage(lang);
    }

    return RefreshIndicator(
      onRefresh: () => _load(
        preferredPharmacyId: _context?.pharmacyId,
      ),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          _header(lang),
          const SizedBox(height: 14),
          if (_isOwner)
            _ownerDelegationCard(lang)
          else
            _staffAccessCard(lang),
          const SizedBox(height: 14),
          if (_canViewProfit) ...<Widget>[
            _profitSummary(lang),
            const SizedBox(height: 14),
            _simpleExplanation(lang),
            if (_isOwner && widget.showHistory) ...<Widget>[
              const SizedBox(height: 14),
              _historySection(lang),
            ],
            if (!_isOwner && widget.showHistory) ...<Widget>[
              const SizedBox(height: 14),
              _delegatedHistoryNotice(lang),
            ],
          ] else ...<Widget>[
            _lockedProfitCard(lang),
          ],
        ],
      ),
    );
  }

  Widget _header(RenmaAppLanguage lang) {
    final ctx = _context!;

    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (_contexts.length > 1)
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<String>(
              key: ValueKey<String>(ctx.pharmacyId),
              initialValue: ctx.pharmacyId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _tr(lang, 'دەرمانخانە', 'الصيدلية', 'Pharmacy'),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              items: _contexts
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item.pharmacyId,
                      child: Text(
                        item.pharmacyName,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _actionBusy
                  ? null
                  : (value) {
                      if (value != null) {
                        _load(preferredPharmacyId: value);
                      }
                    },
            ),
          ),
        _pill(
          _isOwner
              ? _tr(lang, 'خاوەنی دەرمانخانە', 'مالك الصيدلية', 'Pharmacy Owner')
              : _canViewProfit
                  ? _tr(lang, 'دەسەڵاتپێدراو', 'مفوض', 'Delegated')
                  : ctx.staffRole,
          _isOwner || _canViewProfit ? _green : _muted,
        ),
        IconButton(
          onPressed: _actionBusy
              ? null
              : () => _load(preferredPharmacyId: ctx.pharmacyId),
          icon: const Icon(Icons.refresh_rounded),
          tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final titleRow = Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                widget.showHistory
                    ? Icons.bar_chart_rounded
                    : Icons.account_balance_wallet_outlined,
                color: _blue,
                size: 30,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.showHistory
                          ? _tr(
                              lang,
                              'ئامار و قازانج',
                              'الإحصائيات والأرباح',
                              'Reports & Profit',
                            )
                          : _tr(
                              lang,
                              'حساب و قازانج',
                              'الحسابات والأرباح',
                              'Accounting & Profit',
                            ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${ctx.pharmacyName} • ${ctx.staffName}',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          );

          if (constraints.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                titleRow,
                const SizedBox(height: 10),
                controls,
              ],
            );
          }

          return Row(
            children: <Widget>[
              Expanded(child: titleRow),
              const SizedBox(width: 10),
              controls,
            ],
          );
        },
      ),
    );
  }

  Widget _ownerDelegationCard(RenmaAppLanguage lang) {
    final hasDelegation = _delegated && _delegationId != null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.admin_panel_settings_outlined, color: _blue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    lang,
                    'دەسەڵاتدان بە ستاف بۆ بینینی قازانج',
                    'تفويض الموظفين لعرض الأرباح',
                    'Delegate Profit Access to Staff',
                  ),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _tr(
              lang,
              'تەنها خاوەنی ئەم دەرمانخانەیە دەتوانێت ئەم دەسەڵاتە بدات یان ڕایبگرێت.',
              'مالك الصيدلية فقط يمكنه منح هذه الصلاحية أو إيقافها.',
              'Only the pharmacy owner can grant or revoke this access.',
            ),
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          if (hasDelegation) ...<Widget>[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF8EF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFC6EBD4)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.verified_user_outlined, color: _green),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          _delegatedStaffName.isEmpty
                              ? _tr(
                                  lang,
                                  'ستافی دەسەڵاتپێدراو',
                                  'الموظف المفوض',
                                  'Delegated Staff',
                                )
                              : _delegatedStaffName,
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          <String>[
                            if (_delegatedStaffRole.isNotEmpty)
                              _delegatedStaffRole,
                            _delegationActivatedAt == null
                                ? _tr(
                                    lang,
                                    'هێشتا کۆدەکە چالاک نەکراوە',
                                    'لم يتم تفعيل الرمز بعد',
                                    'Code not activated yet',
                                  )
                                : _tr(
                                    lang,
                                    'کۆدەکە چالاک کراوە',
                                    'تم تفعيل الرمز',
                                    'Code activated',
                                  ),
                            _delegationExpiresAt == null
                                ? _tr(
                                    lang,
                                    'ماوە: هەمیشە',
                                    'المدة: دائم',
                                    'Duration: Permanent',
                                  )
                                : '${_tr(lang, 'تا', 'حتى', 'Until')}: ${_dateTimeText(_delegationExpiresAt)}',
                          ].join(' • '),
                          style: const TextStyle(color: _muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _actionBusy ? null : _revokeDelegation,
                    style: OutlinedButton.styleFrom(foregroundColor: _red),
                    icon: const Icon(Icons.block_rounded, size: 18),
                    label: Text(_tr(lang, 'ڕاگرتن', 'إيقاف', 'Revoke')),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 10),
          if (_candidates.isEmpty)
            Text(
              _tr(
                lang,
                'هیچ ستافێکی چالاک نییە بۆ دەسەڵاتدان.',
                'لا يوجد موظفون نشطون للتفويض.',
                'No active staff available for delegation.',
              ),
              style: const TextStyle(color: _muted),
            )
          else ...<Widget>[
            DropdownButtonFormField<String>(
              key: ValueKey<String?>(_selectedStaffId),
              initialValue: _selectedStaffId,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: _tr(
                  lang,
                  'ستاف هەڵبژێرە',
                  'اختر موظفاً',
                  'Select Staff',
                ),
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.person_outline_rounded),
              ),
              items: _candidates
                  .map(
                    (item) => DropdownMenuItem<String>(
                      value: item.staffId,
                      child: Text(
                        '${item.fullName} — ${item.staffRole}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(growable: false),
              onChanged: _actionBusy
                  ? null
                  : (value) {
                      setState(() {
                        _selectedStaffId = value;
                      });
                    },
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 700;

                final mode = SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'always',
                      icon: const Icon(Icons.all_inclusive_rounded),
                      label: Text(_tr(lang, 'هەمیشە', 'دائم', 'Permanent')),
                    ),
                    ButtonSegment<String>(
                      value: 'temporary',
                      icon: const Icon(Icons.event_rounded),
                      label: Text(
                        _tr(lang, 'چەند ڕۆژ', 'لعدة أيام', 'Temporary'),
                      ),
                    ),
                  ],
                  selected: <String>{_durationMode},
                  onSelectionChanged: _actionBusy
                      ? null
                      : (value) {
                          setState(() {
                            _durationMode = value.first;
                          });
                        },
                );

                final days = AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _durationMode != 'temporary'
                      ? const SizedBox.shrink()
                      : SizedBox(
                          key: const ValueKey('days-field'),
                          width: wide ? 220 : double.infinity,
                          child: TextField(
                            controller: _daysController,
                            enabled: !_actionBusy,
                            keyboardType: TextInputType.number,
                            inputFormatters: <TextInputFormatter>[
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: InputDecoration(
                              labelText: _tr(
                                lang,
                                'ژمارەی ڕۆژ',
                                'عدد الأيام',
                                'Number of Days',
                              ),
                              hintText: _tr(
                                lang,
                                'بۆ نموونە: 30',
                                'مثال: 30',
                                'e.g. 30',
                              ),
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.schedule_rounded),
                            ),
                          ),
                        ),
                );

                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      mode,
                      if (_durationMode == 'temporary')
                        const SizedBox(height: 12),
                      days,
                    ],
                  );
                }

                return Row(
                  children: <Widget>[
                    Expanded(child: mode),
                    if (_durationMode == 'temporary')
                      const SizedBox(width: 12),
                    days,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _actionBusy ? null : _createDelegation,
              icon: _actionBusy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.key_rounded),
              label: Text(
                hasDelegation
                    ? _tr(
                        lang,
                        'کۆدی نوێ دروست بکە',
                        'إنشاء رمز جديد',
                        'Generate New Code',
                      )
                    : _tr(
                        lang,
                        'کۆد دروست بکە',
                        'إنشاء رمز',
                        'Generate Code',
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _staffAccessCard(RenmaAppLanguage lang) {
    if (_canViewProfit) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFFEAF8EF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFC6EBD4)),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.verified_user_rounded, color: _green, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _tr(
                      lang,
                      'دەسەڵاتی بینینی قازانج چالاکە',
                      'صلاحية عرض الأرباح مفعلة',
                      'Profit Viewing Access Active',
                    ),
                    style: const TextStyle(
                      color: _green,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _delegationExpiresAt == null
                        ? _tr(
                            lang,
                            'ماوە: هەمیشە، تا خاوەنی دەرمانخانە ڕایدەگرێت.',
                            'المدة: دائم، حتى يقوم مالك الصيدلية بإيقافها.',
                            'Duration: Permanent, until revoked by the owner.',
                          )
                        : '${_tr(lang, 'تا', 'حتى', 'Until')}: ${_dateTimeText(_delegationExpiresAt)}',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.lock_outline_rounded, color: _gold),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(lang, 'قازانج پارێزراوە', 'الأرباح محمية', 'Profit Protected'),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _tr(
              lang,
              'ئەگەر خاوەنی دەرمانخانە دەسەڵاتی پێداویت، کۆدی 8 پیت لێرە داخڵ بکە.',
              'إذا منحك مالك الصيدلية صلاحية، أدخل رمز التفعيل المكون من 8 خانات هنا.',
              'If the pharmacy owner granted you access, enter the 8-character code below.',
            ),
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _accessCodeController,
                  enabled: !_actionBusy,
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 8,
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9a-fA-F]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  decoration: InputDecoration(
                    counterText: '',
                    labelText: _tr(
                      lang,
                      'کۆدی دەسەڵات',
                      'رمز الصلاحية',
                      'Access Code',
                    ),
                    hintText: 'A1B2C3D4',
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.key_rounded),
                  ),
                  onSubmitted: (_) => _activateCode(),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _actionBusy ? null : _activateCode,
                child: _actionBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(_tr(lang, 'کردنەوە', 'فتح', 'Unlock')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _profitSummary(RenmaAppLanguage lang) {
    if (!_isOwner) {
      final cards = <Widget>[
        _moneyCard(
          icon: Icons.payments_outlined,
          title: _tr(lang, 'کۆی داهات', 'إجمالي الإيرادات', 'Total Revenue'),
          value: _revenueEffect,
          note: _tr(lang, 'داهاتی ئەم مانگە', 'إيرادات هذا الشهر', 'This month'),
          color: _blue,
        ),
        _moneyCard(
          icon: Icons.receipt_long_outlined,
          title: _tr(lang, 'کۆی خەرجی', 'إجمالي المصروفات', 'Total Expenses'),
          value: _expenseEffect.abs(),
          note: _tr(lang, 'خەرجی ئەم مانگە', 'مصروفات هذا الشهر', 'This month'),
          color: _gold,
        ),
        _moneyCard(
          icon: Icons.savings_outlined,
          title: _tr(lang, 'قازانجی خالص', 'صافي الربح', 'Net Profit'),
          value: _netProfit,
          note: _tr(
            lang,
            'داهات − هەموو خەرجییەکان',
            'الإيرادات − جميع المصروفات',
            'Revenue − all expenses',
          ),
          color: _netProfit >= 0 ? _green : _red,
        ),
      ];

      return _responsiveCards(cards, maxColumns: 3);
    }

    final cards = <Widget>[
      _moneyCard(
        icon: Icons.point_of_sale_rounded,
        title: _tr(lang, 'کۆی فرۆشتن', 'إجمالي المبيعات', 'Total Sales'),
        value: _salesTotal,
        note: _tr(
          lang,
          'دوای گەڕاندنەوەکان',
          'بعد المرتجعات',
          'After returns',
        ),
        color: _blue,
      ),
      _moneyCard(
        icon: Icons.local_shipping_outlined,
        title: _tr(lang, 'کۆی کڕین', 'إجمالي المشتريات', 'Total Purchases'),
        value: _purchaseTotal,
        note: _tr(
          lang,
          'دەرمانە هاتووەکان',
          'الأدوية الواردة',
          'Received stock',
        ),
        color: _gold,
      ),
      _moneyCard(
        icon: Icons.inventory_2_outlined,
        title: _tr(lang, 'تێچووی فرۆشراو', 'تكلفة المبيعات', 'Cost of Goods Sold'),
        value: _cogs,
        note: _tr(
          lang,
          'نرخی کڕینی ئەوەی فرۆشراوە',
          'سعر شراء الأصناف المباعة',
          'Purchase cost of sold items',
        ),
        color: _red,
      ),
      _moneyCard(
        icon: Icons.trending_up_rounded,
        title: _tr(lang, 'قازانجی فرۆشتن', 'إجمالي الربح', 'Gross Profit'),
        value: _grossProfit,
        note: _tr(
          lang,
          'فرۆشتن − تێچووی فرۆشراو',
          'المبيعات − تكلفة المبيعات',
          'Sales − COGS',
        ),
        color: _grossProfit >= 0 ? _green : _red,
      ),
      _moneyCard(
        icon: Icons.savings_outlined,
        title: _tr(lang, 'قازانجی خالص', 'صافي الربح', 'Net Profit'),
        value: _netProfit,
        note: _tr(
          lang,
          'دوای هەموو خەرجییەکان',
          'بعد جميع المصروفات',
          'After all expenses',
        ),
        color: _netProfit >= 0 ? _green : _red,
      ),
    ];

    return _responsiveCards(cards, maxColumns: 5);
  }

  Widget _responsiveCards(
    List<Widget> cards, {
    required int maxColumns,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        var columns = 1;

        if (width >= 1100) {
          columns = min(maxColumns, 5);
        } else if (width >= 720) {
          columns = min(maxColumns, 3);
        }

        final itemWidth = (width - ((columns - 1) * 10)) / columns;

        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: cards
              .map((card) => SizedBox(width: itemWidth, child: card))
              .toList(growable: false),
        );
      },
    );
  }

  Widget _moneyCard({
    required IconData icon,
    required String title,
    required int value,
    required String note,
    required Color color,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 150),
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
              _money(value),
              style: TextStyle(
                color: color,
                fontSize: 24,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            note,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _simpleExplanation(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF7FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCFE4FF)),
      ),
      child: Text(
        _isOwner
            ? _tr(
                lang,
                'بە زمانی سادە:\n'
                    '• کڕین = دەرمان دەچێتە کۆگا.\n'
                    '• فرۆشتن = کۆگا کەم دەبێت و پارەی فرۆشتن تۆمار دەبێت.\n'
                    '• قازانجی فرۆشتن = فرۆشتن − تێچووی دەرمانی فرۆشراو.\n'
                    '• قازانجی خالص = قازانج دوای هەموو خەرجییەکان.',
                'بشكل مبسط:\n'
                    '• المشتريات = دخول الأدوية إلى المخزون.\n'
                    '• المبيعات = نقص المخزون وتسجيل قيمة البيع.\n'
                    '• إجمالي الربح = المبيعات − تكلفة الأدوية المباعة.\n'
                    '• صافي الربح = الربح بعد جميع المصروفات.',
                'In simple terms:\n'
                    '• Purchases = medicines entering inventory.\n'
                    '• Sales = stock deducted and sales revenue recorded.\n'
                    '• Gross Profit = Sales − Cost of Goods Sold.\n'
                    '• Net Profit = Profit after all expenses.',
              )
            : _tr(
                lang,
                'تۆ بە دەسەڵاتی خاوەنی دەرمانخانە تەنها ئەنجامی قازانجی هەمان دەرمانخانە دەبینیت. مێژووی کڕین و وردەکاری نرخی کڕین لێرە پیشان نادرێت.',
                'أنت تعرض فقط نتائج أرباح هذه الصيدلية بتفويض من المالك. لا يتم عرض سجل المشتريات أو تفاصيل أسعار الشراء هنا.',
                'You are viewing profit results under owner delegation. Detailed purchase history and cost records are hidden.',
              ),
        style: const TextStyle(
          color: _ink,
          fontSize: 13,
          height: 1.7,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _lockedProfitCard(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration(),
      child: Column(
        children: <Widget>[
          const Icon(Icons.lock_outline_rounded, color: _gold, size: 46),
          const SizedBox(height: 12),
          Text(
            _tr(
              lang,
              'ئەنجامی قازانج داخراوە',
              'نتائج الأرباح مقفلة',
              'Profit Results Locked',
            ),
            style: const TextStyle(
              color: _ink,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _tr(
              lang,
              'تەنها خاوەنی هەمان دەرمانخانە قازانج دەبینێت. ستاف تەنها بە کۆدی دەسەڵات کە خاوەن پێی دەدات دەتوانێت ئەنجامی قازانج ببینێت.',
              'فقط مالك الصيدلية يمكنه رؤية الأرباح. يمكن للموظفين رؤية الأرباح فقط عبر رمز التفويض من المالك.',
              'Only the pharmacy owner can view profits. Staff require an owner-issued delegation code.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _delegatedHistoryNotice(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF2D7A5)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.info_outline_rounded, color: _gold),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _tr(
                lang,
                'دەسەڵاتی ستاف تەنها بۆ بینینی ئەنجامی قازانجە. مێژووی وردی کڕین و تێچوو تەنها لای خاوەنی دەرمانخانەیە.',
                'صلاحية الموظف مخصصة لعرض نتائج الأرباح فقط. سجل المشتريات والتكاليف متاح للمالك فقط.',
                'Staff delegation covers profit results only. Detailed purchase and cost history is restricted to the owner.',
              ),
              style: const TextStyle(
                color: _ink,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historySection(RenmaAppLanguage lang) {
    return Column(
      children: <Widget>[
        _historyCard(
          title: _tr(lang, 'دوایین فرۆشتنەکان', 'أحدث المبيعات', 'Recent Sales'),
          icon: Icons.point_of_sale_rounded,
          children: _sales.isEmpty
              ? <Widget>[
                  _EmptyLine(
                    _tr(
                      lang,
                      'هێشتا فرۆشتنێک نییە.',
                      'لا توجد مبيعات بعد.',
                      'No sales yet.',
                    ),
                  ),
                ]
              : _sales
                  .take(20)
                  .map((row) => _saleRow(row, lang))
                  .toList(growable: false),
        ),
        const SizedBox(height: 14),
        _historyCard(
          title: _tr(
            lang,
            'دوایین کڕینەکان',
            'أحدث المشتريات',
            'Recent Purchases',
          ),
          icon: Icons.local_shipping_outlined,
          children: _purchases.isEmpty
              ? <Widget>[
                  _EmptyLine(
                    _tr(
                      lang,
                      'هێشتا کڕینێک نییە.',
                      'لا توجد مشتريات بعد.',
                      'No purchases yet.',
                    ),
                  ),
                ]
              : _purchases
                  .take(20)
                  .map((row) => _purchaseRow(row, lang))
                  .toList(growable: false),
        ),
      ],
    );
  }

  Widget _historyCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: _cardDecoration(),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: <Widget>[
                Icon(icon, color: _blue),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...children,
        ],
      ),
    );
  }

  Widget _saleRow(Map<String, dynamic> row, RenmaAppLanguage lang) {
    final receipt = (row['receipt_number'] ?? '-').toString();
    final total = _int(row['net_sales_after_returns_base_minor']);
    final cash = _int(row['cash_paid_base_minor']);
    final credit = _int(row['credit_base_minor']);

    return _simpleRow(
      title: '${_tr(lang, 'پسوڵە', 'فاتورة', 'Receipt')} #$receipt',
      subtitle: _dateTimeText(row['created_at']),
      main: _money(total),
      detail:
          '${_tr(lang, 'کاش', 'نقد', 'Cash')}: ${_money(cash)}  •  ${_tr(lang, 'قەرز', 'آجل', 'Credit')}: ${_money(credit)}',
    );
  }

  Widget _purchaseRow(Map<String, dynamic> row, RenmaAppLanguage lang) {
    final supplier = (row['supplier_name'] ??
            _tr(lang, 'دابینکەر', 'مورد', 'Supplier'))
        .toString();
    final invoice = (row['supplier_invoice_number'] ?? '-').toString();
    final total = _int(row['net_inventory_cost_after_returns_base_minor']);
    final paid = _int(row['paid_base_minor']);
    final due = _int(row['due_base_minor']);

    return _simpleRow(
      title: supplier,
      subtitle:
          '${_tr(lang, 'پسوڵە', 'فاتورة', 'Invoice')}: $invoice • ${_dateTimeText(row['created_at'])}',
      main: _money(total),
      detail:
          '${_tr(lang, 'دراوە', 'مدفوع', 'Paid')}: ${_money(paid)}  •  ${_tr(lang, 'ماوە', 'متبقي', 'Due')}: ${_money(due)}',
    );
  }

  Widget _simpleRow({
    required String title,
    required String subtitle,
    required String main,
    required String detail,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFF0F3F8))),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                main,
                style: const TextStyle(
                  color: _blue,
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                style: const TextStyle(color: _muted, fontSize: 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _errorPage(RenmaAppLanguage lang) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 650),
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
                'نەتوانرا بەشی قازانج بخوێندرێتەوە',
                'تعذر تحميل قسم الأرباح',
                'Could not load finance module',
              ),
              textAlign: TextAlign.center,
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
              onPressed: () => _load(preferredPharmacyId: _context?.pharmacyId),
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

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _border),
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: Color(0x08000000),
          blurRadius: 14,
          offset: Offset(0, 4),
        ),
      ],
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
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

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? _red : _green,
      ),
    );
  }

  String _activationStatusText(String status, RenmaAppLanguage lang) {
    switch (status) {
      case 'INVALID_CODE_FORMAT':
        return _tr(
          lang,
          'شێوازی کۆدەکە دروست نییە.',
          'صيغة الرمز غير صحيحة.',
          'Invalid code format.',
        );
      case 'STAFF_NOT_AVAILABLE':
        return _tr(
          lang,
          'هەژماری ستاف چالاک نییە.',
          'حساب الموظف غير نشط.',
          'Staff account is not active.',
        );
      case 'NO_ACTIVE_DELEGATION':
        return _tr(
          lang,
          'خاوەن هیچ دەسەڵاتێکی چالاکی بۆ تۆ دروست نەکردووە.',
          'لم ينشئ المالك أي تفويض نشط لك.',
          'No active delegation exists for your account.',
        );
      case 'CODE_EXPIRED':
        return _tr(
          lang,
          'ماوەی کۆدەکە بەسەرچووە.',
          'انتهت صلاحية الرمز.',
          'Access code has expired.',
        );
      case 'CODE_LOCKED':
        return _tr(
          lang,
          'کۆدەکە بەهۆی هەوڵی زۆری هەڵە ڕاگیراوە.',
          'تم إيقاف الرمز بسبب كثرة المحاولات الخاطئة.',
          'Code locked due to too many failed attempts.',
        );
      case 'WRONG_CODE':
        return _tr(
          lang,
          'کۆدەکە هەڵەیە.',
          'الرمز غير صحيح.',
          'Incorrect access code.',
        );
      default:
        return status.isEmpty
            ? _tr(
                lang,
                'کۆدەکە چالاک نەکرا.',
                'تعذر تفعيل الرمز.',
                'Could not activate code.',
              )
            : status;
    }
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));

    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;

    final hex = bytes
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();

    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  String _date(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)}';
  }

  DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    final raw = value.toString().trim();
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  String _dateTimeText(dynamic value) {
    DateTime? parsed;

    if (value is DateTime) {
      parsed = value;
    } else if (value != null) {
      parsed = DateTime.tryParse(value.toString());
    }

    if (parsed == null) {
      return value?.toString() ?? '-';
    }

    final local = parsed.toLocal();

    String two(int number) => number.toString().padLeft(2, '0');

    return '${local.year}-'
        '${two(local.month)}-'
        '${two(local.day)} '
        '${two(local.hour)}:'
        '${two(local.minute)}';
  }

  String _money(num value) {
    final currency = _context?.currency ?? '';

    if (currency == 'IQD') {
      return '${_formatNumber(value)} IQD';
    }

    final major = value / 100;
    return '${major.toStringAsFixed(2)} $currency';
  }

  String _formatNumber(num value) {
    final negative = value < 0;
    final raw = value.abs().round().toString();
    final buffer = StringBuffer();

    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(raw[i]);
    }

    return '${negative ? '-' : ''}${buffer.toString()}';
  }
}

class _ProfitContext {
  const _ProfitContext({
    required this.pharmacyId,
    required this.pharmacyName,
    required this.currency,
    required this.staffId,
    required this.staffName,
    required this.staffRole,
  });

  factory _ProfitContext.fromMap(Map<String, dynamic> map) {
    return _ProfitContext(
      pharmacyId: (map['pharmacy_id'] ?? '').toString(),
      pharmacyName: (map['pharmacy_name'] ?? '').toString(),
      currency: (map['base_currency_code'] ?? '').toString(),
      staffId: (map['staff_id'] ?? '').toString(),
      staffName: (map['staff_name'] ?? '').toString(),
      staffRole: (map['staff_role'] ?? '').toString(),
    );
  }

  final String pharmacyId;
  final String pharmacyName;
  final String currency;
  final String staffId;
  final String staffName;
  final String staffRole;
}

class _StaffCandidate {
  const _StaffCandidate({
    required this.staffId,
    required this.fullName,
    required this.staffRole,
  });

  factory _StaffCandidate.fromMap(Map<String, dynamic> map) {
    return _StaffCandidate(
      staffId: (map['staff_id'] ?? '').toString(),
      fullName: (map['full_name'] ?? '').toString(),
      staffRole: (map['staff_role'] ?? '').toString(),
    );
  }

  final String staffId;
  final String fullName;
  final String staffRole;
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFF66758F)),
      ),
    );
  }
}
