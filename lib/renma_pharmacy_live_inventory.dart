import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_medication_radar_module.dart';
import 'renma_receipt_printer.dart';

enum _ExpiryBucket {
  expired,
  days30,
  days60,
  days90,
  safe,
  unknown,
}

enum _InventoryFilter {
  all,
  expired,
  days30,
  days60,
  days90,
  lowStock,
}

enum _InventorySort {
  fefo,
  lowStock,
  name,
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

class RenmaPharmacyLiveInventory extends StatefulWidget {
  const RenmaPharmacyLiveInventory({
    super.key,
    this.initialPharmacyId,
    this.initialPharmacyName,
    this.refreshTick = 0,
  });

  final String? initialPharmacyId;
  final String? initialPharmacyName;
  final int refreshTick;

  @override
  State<RenmaPharmacyLiveInventory> createState() =>
      _RenmaPharmacyLiveInventoryState();
}

class _RenmaPharmacyLiveInventoryState
    extends State<RenmaPharmacyLiveInventory> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _red = Color(0xFFD92D20);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _amber = Color(0xFFB57600);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF66758F);
  static const Color _border = Color(0xFFDDE6F2);

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();

  bool _loading = true;
  bool _hasLoadedOnce = false;
  bool _refreshing = false;
  bool _savingPrices = false;
  bool _pricingTableMissing = false;
  String? _error;
  String? _pharmacyId;
  String _pharmacyName = '';
  String _staffRole = '';
  String _currency = 'IQD';
  List<_InventoryRow> _rows = const <_InventoryRow>[];
  Map<String, int> _savedPrices = const <String, int>{};

  _InventoryFilter _filter = _InventoryFilter.all;
  _InventorySort _sort = _InventorySort.fefo;

  @override
  void initState() {
    super.initState();
    RenmaPricingSync.revision.addListener(_onExternalPricesChanged);
    _load();
    _search.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant RenmaPharmacyLiveInventory oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick &&
        _hasLoadedOnce &&
        !_loading &&
        !_refreshing) {
      _load(silent: true);
    }
  }

  @override
  void dispose() {
    RenmaPricingSync.revision.removeListener(_onExternalPricesChanged);
    _search.dispose();
    super.dispose();
  }

  void _onExternalPricesChanged() {
    if (!mounted || (_pharmacyId ?? '').isEmpty || _loading) return;
    _reloadPricesOnly();
  }

  bool get _isOwner {
    final role = _staffRole.trim().toLowerCase();
    return role == 'owner' || role == 'pharmacy_owner' || role == 'admin';
  }

  String _money(int value) => '${_formatNumber(value)} $_currency';

  void _syncToMedicationRadar() {
    final pid = (_pharmacyId ?? '').trim();
    if (pid.isEmpty || _rows.isEmpty) return;
    final today = _today;
    final items = _rows
        .map((r) => RenmaRadarInventoryItem(
              packageId: r.packageId,
              tradeName: r.tradeName,
              genericName: r.genericName,
              strength: r.strength,
              packageName: r.packageName,
              availablePackages: r.availablePackages,
              sellingPriceMinor: _savedPrices[r.packageId] ?? 0,
              nextExpiryDate: r.nextExpiryDate,
              isExpired: r.bucket(today) == _ExpiryBucket.expired,
            ))
        .toList(growable: false);
    unawaited(RenmaMedicationRadarSync.syncInventory(
      pharmacyId: pid,
      pharmacyName: _pharmacyName,
      currency: _currency,
      items: items,
    ));
  }

  RenmaAppLanguage _currentLanguage(BuildContext context) {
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

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  List<Map<String, dynamic>> _list(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList(growable: false);
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  Future<dynamic> _safeContextRpc() async {
    try {
      return await _client.rpc('renma_pharmacy_pos_context_v1');
    } catch (_) {
      return null;
    }
  }

  Future<_InvPriceResult> _fetchPricesSafe(String pharmacyId) async {
    try {
      final raw = await _client
          .from('renma_pharmacy_package_prices')
          .select('package_id, selling_price_minor')
          .eq('pharmacy_id', pharmacyId);
      final map = <String, int>{};
      for (final row in _list(raw)) {
        final pkgId = (row['package_id'] ?? '').toString().trim();
        final price = _asInt(row['selling_price_minor']);
        if (pkgId.isNotEmpty && price > 0) {
          map[pkgId] = price;
        }
      }
      return _InvPriceResult(prices: map, tableMissing: false);
    } catch (error) {
      final msg = error.toString().toLowerCase();
      final missing = msg.contains('renma_pharmacy_package_prices') ||
          msg.contains('42p01') ||
          msg.contains('does not exist') ||
          msg.contains('could not find the table');
      return _InvPriceResult(prices: null, tableMissing: missing);
    }
  }

  Future<void> _reloadPricesOnly() async {
    final pid = (_pharmacyId ?? '').trim();
    if (pid.isEmpty) return;
    final res = await _fetchPricesSafe(pid);
    if (!mounted) return;
    if (res.prices != null) {
      setState(() {
        _savedPrices = res.prices!;
        _pricingTableMissing = false;
      });
      _syncToMedicationRadar();
    } else if (res.tableMissing) {
      setState(() => _pricingTableMissing = true);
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
      var pharmacyName = _pharmacyName.isNotEmpty
          ? _pharmacyName
          : (widget.initialPharmacyName ?? '').trim();
      var staffRole = _staffRole;
      var currency = _currency;

      if (pharmacyId.isEmpty || staffRole.isEmpty) {
        final contextRaw = await _safeContextRpc();
        final contextRows = _list(contextRaw);
        if (contextRows.isNotEmpty) {
          final match = pharmacyId.isEmpty
              ? contextRows.first
              : contextRows.firstWhere(
                  (r) => (r['pharmacy_id'] ?? '').toString().trim() == pharmacyId,
                  orElse: () => contextRows.first,
                );
          if (pharmacyId.isEmpty) {
            pharmacyId = (match['pharmacy_id'] ?? '').toString().trim();
          }
          if (pharmacyName.isEmpty) {
            pharmacyName = (match['pharmacy_name'] ?? '').toString().trim();
          }
          final role = (match['staff_role'] ?? '').toString().trim();
          if (role.isNotEmpty) staffRole = role;
          final cur = (match['base_currency_code'] ?? '').toString().trim();
          if (cur.isNotEmpty) currency = cur;
        }
      }

      if (pharmacyId.isEmpty) {
        throw StateError(
          _tr(
            lang,
            'هیچ دەرمانخانەیەکی چالاک نەدۆزرایەوە.',
            'لم يتم العثور على صيدلية نشطة.',
            'No active pharmacy found.',
          ),
        );
      }

      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _client.rpc(
          'renma_pharmacy_pos_catalog_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_search': null,
            'p_limit': 200,
            'p_offset': 0,
          },
        ),
        _fetchPricesSafe(pharmacyId),
      ]);

      final rows = _list(results[0])
          .map(_InventoryRow.fromMap)
          .toList(growable: false);
      final priceRes = results[1] as _InvPriceResult;

      if (!mounted) return;
      setState(() {
        _pharmacyId = pharmacyId;
        _pharmacyName = pharmacyName;
        _staffRole = staffRole;
        _currency = currency;
        _rows = rows;
        if (priceRes.prices != null) {
          _savedPrices = priceRes.prices!;
          _pricingTableMissing = false;
        } else if (priceRes.tableMissing) {
          _pricingTableMissing = true;
        }
        _hasLoadedOnce = true;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
      _syncToMedicationRadar();
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _loading = false;
        _refreshing = false;
        if (!_hasLoadedOnce) {
          _error =
              '${_tr(currentLang, 'نەتوانرا کۆگا بخوێندرێتەوە', 'تعذر تحميل المخزون', 'Could not load warehouse inventory')}: $error';
        }
      });
    }
  }

  Future<void> _editSinglePrice(_InventoryRow row) async {
    final lang = _readLang();
    if (!_isOwner) {
      _showSnack(
        _tr(
          lang,
          'تەنها خاوەنی دەرمانخانە دەسەڵاتی گۆڕینی نرخەکانی هەیە.',
          'فقط مالك الصيدلية لديه صلاحية تعديل الأسعار.',
          'Only the pharmacy owner has permission to change prices.',
        ),
      );
      return;
    }
    if (row.packageId.isEmpty) return;

    final current = _savedPrices[row.packageId] ?? 0;
    final nextPrice = await showDialog<int>(
      context: context,
      builder: (dialogContext) => _InvOwnerPriceDialog(
        lang: lang,
        tradeName: row.tradeName,
        packageName: row.packageName,
        currentPrice: current,
        currency: _currency,
      ),
    );

    if (nextPrice == null || nextPrice <= 0 || !mounted) return;
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    setState(() => _savingPrices = true);
    try {
      final userId = _client.auth.currentUser?.id;
      await _client.from('renma_pharmacy_package_prices').upsert(
        <String, dynamic>{
          'pharmacy_id': pharmacyId,
          'package_id': row.packageId,
          'selling_price_minor': nextPrice,
          if (userId != null) 'updated_by': userId,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'pharmacy_id,package_id',
      );
      if (!mounted) return;
      final updated = Map<String, int>.from(_savedPrices);
      updated[row.packageId] = nextPrice;
      setState(() {
        _savedPrices = updated;
        _pricingTableMissing = false;
      });
      RenmaPricingSync.notifyUpdated();
      _syncToMedicationRadar();
      _showSnack(
        _tr(
          lang,
          'نرخی «${row.tradeName}» نوێکرایەوە بۆ ${_money(nextPrice)} و لە POS چالاک بوو.',
          'تم تحديث سعر «${row.tradeName}» إلى ${_money(nextPrice)} وتفعيله في POS.',
          'Updated "${row.tradeName}" to ${_money(nextPrice)} and synced to POS.',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final msg = error.toString().toLowerCase();
      if (msg.contains('renma_pharmacy_package_prices') ||
          msg.contains('42p01') ||
          msg.contains('does not exist')) {
        setState(() => _pricingTableMissing = true);
        _showSnack(
          _tr(
            lang,
            'سەرەتا فایلی renma_pharmacy_pricing.sql لە Supabase ڕەن بکە.',
            'يرجى تشغيل ملف renma_pharmacy_pricing.sql في Supabase أولاً.',
            'Run renma_pharmacy_pricing.sql in Supabase first.',
          ),
        );
      } else {
        _showSnack('${_tr(lang, 'نرخ خەزن نەکرا', 'تعذر حفظ السعر', 'Save failed')}: $error');
      }
    } finally {
      if (mounted) setState(() => _savingPrices = false);
    }
  }

  Future<void> _openBulkPricingDialog(List<_InventoryRow> visibleRows) async {
    final lang = _readLang();
    if (!_isOwner) return;

    final targets = visibleRows
        .where((r) => r.packageId.isNotEmpty && (_savedPrices[r.packageId] ?? 0) > 0)
        .toList(growable: false);

    if (targets.isEmpty) {
      _showSnack(
        _tr(
          lang,
          'هیچ دەرمانێکی نرخدار لەم لیستەدا نییە. سەرەتا نرخ لەسەر دەرمانەکان دابنێ.',
          'لا توجد أدوية مسعّرة في هذه القائمة. حدد الأسعار أولاً.',
          'No priced medicines in current list. Set prices first.',
        ),
      );
      return;
    }

    final req = await showDialog<_InvBulkPriceReq>(
      context: context,
      builder: (dialogContext) => _InvOwnerBulkPriceDialog(
        lang: lang,
        itemCount: targets.length,
        currency: _currency,
      ),
    );
    if (req == null || !mounted) return;
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    setState(() => _savingPrices = true);
    try {
      final userId = _client.auth.currentUser?.id;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final payload = <Map<String, dynamic>>[];
      final updated = Map<String, int>.from(_savedPrices);

      for (final r in targets) {
        final oldPrice = _savedPrices[r.packageId] ?? 0;
        if (oldPrice <= 0) continue;
        final nextPrice = req.compute(oldPrice);
        updated[r.packageId] = nextPrice;
        payload.add(<String, dynamic>{
          'pharmacy_id': pharmacyId,
          'package_id': r.packageId,
          'selling_price_minor': nextPrice,
          if (userId != null) 'updated_by': userId,
          'updated_at': nowIso,
        });
      }

      if (payload.isEmpty) return;
      await _client
          .from('renma_pharmacy_package_prices')
          .upsert(payload, onConflict: 'pharmacy_id,package_id');

      if (!mounted) return;
      setState(() {
        _savedPrices = updated;
        _pricingTableMissing = false;
      });
      RenmaPricingSync.notifyUpdated();
      _syncToMedicationRadar();
      _showSnack(
        _tr(
          lang,
          'نرخی ${payload.length} دەرمان نوێکرایەوە و لە POSـیش چالاک بوو.',
          'تم تحديث أسعار ${payload.length} دواء وتفعيلها في POS.',
          'Updated ${payload.length} prices and synced to POS.',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showSnack(
        '${_tr(lang, 'گۆڕینی نرخ سەرکەوتوو نەبوو', 'تعذر تعديل الأسعار', 'Bulk update failed')}: $error',
      );
    } finally {
      if (mounted) setState(() => _savingPrices = false);
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  int get _totalPackages =>
      _rows.fold<int>(0, (sum, row) => sum + row.availablePackages);

  int get _totalUnits =>
      _rows.fold<int>(0, (sum, row) => sum + row.availableUnits);

  int _countBucket(_ExpiryBucket bucket, DateTime today) {
    return _rows.where((row) => row.bucket(today) == bucket).length;
  }

  List<_InventoryRow> _expiringSoonQueue(DateTime today) {
    final items = _rows.where((row) {
      final b = row.bucket(today);
      return b == _ExpiryBucket.expired ||
          b == _ExpiryBucket.days30 ||
          b == _ExpiryBucket.days60 ||
          b == _ExpiryBucket.days90;
    }).toList();

    items.sort((a, b) => _compareFefo(a, b, today));
    return items;
  }

  int _compareFefo(_InventoryRow a, _InventoryRow b, DateTime today) {
    final da = a.daysUntilExpiry(today);
    final db = b.daysUntilExpiry(today);
    if (da == null && db == null) {
      return a.tradeName.toLowerCase().compareTo(b.tradeName.toLowerCase());
    }
    if (da == null) return 1;
    if (db == null) return -1;
    final cmp = da.compareTo(db);
    if (cmp != 0) return cmp;
    return a.tradeName.toLowerCase().compareTo(b.tradeName.toLowerCase());
  }

  List<_InventoryRow> _visibleRows(DateTime today) {
    final q = _search.text.trim().toLowerCase();

    final filtered = _rows.where((row) {
      if (q.isNotEmpty) {
        final matchesText = row.tradeName.toLowerCase().contains(q) ||
            row.genericName.toLowerCase().contains(q) ||
            row.strength.toLowerCase().contains(q) ||
            row.packageName.toLowerCase().contains(q) ||
            row.barcode.toLowerCase().contains(q);
        if (!matchesText) return false;
      }

      final b = row.bucket(today);
      switch (_filter) {
        case _InventoryFilter.all:
          return true;
        case _InventoryFilter.expired:
          return b == _ExpiryBucket.expired;
        case _InventoryFilter.days30:
          return b == _ExpiryBucket.days30;
        case _InventoryFilter.days60:
          return b == _ExpiryBucket.days60;
        case _InventoryFilter.days90:
          return b == _ExpiryBucket.days90;
        case _InventoryFilter.lowStock:
          return row.isLowStock;
      }
    }).toList();

    switch (_sort) {
      case _InventorySort.fefo:
        filtered.sort((a, b) => _compareFefo(a, b, today));
        break;
      case _InventorySort.lowStock:
        filtered.sort((a, b) {
          final cmp = a.availablePackages.compareTo(b.availablePackages);
          if (cmp != 0) return cmp;
          return _compareFefo(a, b, today);
        });
        break;
      case _InventorySort.name:
        filtered.sort(
          (a, b) =>
              a.tradeName.toLowerCase().compareTo(b.tradeName.toLowerCase()),
        );
        break;
    }

    return filtered;
  }

  void _toggleFilter(_InventoryFilter target) {
    setState(() {
      _filter = _filter == target ? _InventoryFilter.all : target;
    });
  }

  String _filterTitle(_InventoryFilter filter, RenmaAppLanguage lang) {
    switch (filter) {
      case _InventoryFilter.all:
        return _tr(lang, 'هەموو کۆگا', 'كامل المخزون', 'All Stock');
      case _InventoryFilter.expired:
        return _tr(lang, 'دەرمانە بەسەرچووەکان', 'الأدوية المنتهية', 'Expired Medicines');
      case _InventoryFilter.days30:
        return _tr(lang, 'کەمتر لە ٣٠ ڕۆژ', 'أقل من 30 يوم', '0–30 Days');
      case _InventoryFilter.days60:
        return _tr(lang, '٣١ تا ٦٠ ڕۆژ', '31 إلى 60 يوم', '31–60 Days');
      case _InventoryFilter.days90:
        return _tr(lang, '٦١ تا ٩٠ ڕۆژ', '61 إلى 90 يوم', '61–90 Days');
      case _InventoryFilter.lowStock:
        return _tr(lang, 'ستۆکی کەم (≤10)', 'مخزون منخفض (≤10)', 'Low Stock (≤10)');
    }
  }

  void _copyFilteredReport(
    List<_InventoryRow> visible,
    DateTime today,
    RenmaAppLanguage lang,
  ) {
    if (visible.isEmpty) return;
    final headerTitle = _pharmacyName.isEmpty
        ? _tr(lang, 'ڕاپۆرتی کۆگا', 'تقرير المخزون', 'Warehouse Report')
        : '${_tr(lang, 'ڕاپۆرتی کۆگا', 'تقرير المخزون', 'Warehouse Report')} — $_pharmacyName';
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final dateStr = '${now.year}-${two(now.month)}-${two(now.day)}';

    final buf = StringBuffer()
      ..writeln(headerTitle)
      ..writeln('${_filterTitle(_filter, lang)} • $dateStr')
      ..writeln('──────────────────');

    for (var i = 0; i < visible.length; i++) {
      final r = visible[i];
      final exp = r.nextExpiryDate.isEmpty ? '—' : r.nextExpiryDate;
      final status = _expiryStatusLabel(r, today, lang);
      final price = _savedPrices[r.packageId] ?? 0;
      final pricePart = price > 0 ? ' | ${_money(price)}' : '';
      buf.writeln(
        '${i + 1}. ${r.tradeName} — ${_formatNumber(r.availablePackages)} ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}$pricePart | $exp ($status)',
      );
    }

    Clipboard.setData(ClipboardData(text: buf.toString()));
    if (!mounted) return;
    _showSnack(
      _tr(
        lang,
        'لیستی کۆگا کۆپی کرا (${visible.length} جۆر) — ئامادەیە بۆ ناردن یان چاپ.',
        'تم نسخ قائمة المخزون (${visible.length} صنف) — جاهزة للإرسال أو الطباعة.',
        'Warehouse list copied (${visible.length} items).',
      ),
    );
  }

  Color _bucketColor(_ExpiryBucket bucket) {
    switch (bucket) {
      case _ExpiryBucket.expired:
        return _red;
      case _ExpiryBucket.days30:
        return _red;
      case _ExpiryBucket.days60:
        return _orange;
      case _ExpiryBucket.days90:
        return _amber;
      case _ExpiryBucket.safe:
        return _green;
      case _ExpiryBucket.unknown:
        return _muted;
    }
  }

  Color _bucketSurface(_ExpiryBucket bucket) {
    switch (bucket) {
      case _ExpiryBucket.expired:
        return const Color(0xFFFEECEB);
      case _ExpiryBucket.days30:
        return const Color(0xFFFFEFEF);
      case _ExpiryBucket.days60:
        return const Color(0xFFFFF3E6);
      case _ExpiryBucket.days90:
        return const Color(0xFFFFF8E1);
      case _ExpiryBucket.safe:
        return const Color(0xFFEAF8EF);
      case _ExpiryBucket.unknown:
        return const Color(0xFFF2F4F8);
    }
  }

  String _expiryStatusLabel(
    _InventoryRow row,
    DateTime today,
    RenmaAppLanguage lang,
  ) {
    final days = row.daysUntilExpiry(today);
    if (days == null) {
      return _tr(
        lang,
        'بەروار دیاری نەکراوە',
        'التاريخ غير محدد',
        'No expiry date',
      );
    }
    if (days < 0) {
      final ago = days.abs();
      return _tr(
        lang,
        'بەسەرچوو ($ago ڕۆژ لەمەوبەر)',
        'منتهي الصلاحية (منذ $ago يوم)',
        'Expired (${ago}d ago)',
      );
    }
    if (days == 0) {
      return _tr(lang, 'ئەمڕۆ بەسەردەچێت', 'ينتهي اليوم', 'Expires today');
    }
    return _tr(
      lang,
      '$days ڕۆژ ماوە',
      'متبقي $days يوم',
      '${days}d left',
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = _currentLanguage(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return _messagePage(
        lang: lang,
        icon: Icons.error_outline_rounded,
        title: _tr(
          lang,
          'کۆگا نەکرایەوە',
          'تعذر فتح المخزون',
          'Inventory unavailable',
        ),
        message: _error!,
      );
    }

    final today = _today;
    final expiringQueue = _expiringSoonQueue(today);
    final visible = _visibleRows(today);

    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(18),
        children: <Widget>[
          _header(lang, visible),
          if (_pricingTableMissing && _isOwner) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFF4E1A1)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.price_change_outlined, color: _amber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _tr(
                        lang,
                        'بۆ خەزنکردنی هەمیشەیی نرخەکان لە کۆگا و POS، فایلی renma_pharmacy_pricing.sql جارێک لە Supabase ڕەن بکە.',
                        'لحفظ الأسعار بشكل دائم في المخزون و POS، شغّل renma_pharmacy_pricing.sql مرة واحدة في Supabase.',
                        'Run renma_pharmacy_pricing.sql once in Supabase to persist prices across Warehouse & POS.',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          _metricsGrid(lang, expiringQueue.length),
          const SizedBox(height: 14),
          _expiryAlertsPanel(lang, today, expiringQueue),
          const SizedBox(height: 14),
          _controlsCard(lang, today),
          const SizedBox(height: 14),
          _stockList(lang, today, visible),
          const SizedBox(height: 14),
          _infoBox(lang),
        ],
      ),
    );
  }

  Widget _header(RenmaAppLanguage lang, List<_InventoryRow> visible) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.warehouse_outlined, color: _blue, size: 30),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _tr(
                      lang,
                      'کۆگا و نرخەکان',
                      'المخزون والأسعار',
                      'Warehouse & Pricing',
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
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if ((_pharmacyId ?? '').isNotEmpty)
                FilledButton.icon(
                  onPressed: () =>
                      RenmaMedicationRadarSync.showPharmacyLocationDialog(
                    context,
                    pharmacyId: _pharmacyId!,
                    pharmacyName: _pharmacyName,
                    currency: _currency,
                    onSaved: _syncToMedicationRadar,
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.radar_rounded, size: 18),
                  label: Text(
                    _tr(
                      lang,
                      'ڕاداری دەرمان و GPS',
                      'رادار الأدوية و GPS',
                      'Radar & GPS',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              if (_isOwner)
                FilledButton.tonalIcon(
                  onPressed: _savingPrices
                      ? null
                      : () => _openBulkPricingDialog(visible),
                  icon: _savingPrices
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.price_change_rounded, size: 18),
                  label: Text(
                    _tr(
                      lang,
                      'زیاد و کەمکردنی نرخ (خاوەن)',
                      'زيادة/تقليل الأسعار (المالك)',
                      'Adjust Prices (Owner)',
                    ),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'FEFO • LIVE',
                  style: TextStyle(
                    color: _navy,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                onPressed: _refreshing ? null : () => _load(silent: true),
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

  Widget _metricsGrid(RenmaAppLanguage lang, int expiringCount) {
    final alertColor = expiringCount > 0 ? _red : _green;

    final cards = <Widget>[
      _metric(
        icon: Icons.medication_outlined,
        iconColor: _blue,
        title: _tr(lang, 'جۆری دەرمان', 'أنواع الأدوية', 'Medicine Types'),
        value: _formatNumber(_rows.length),
        note: _tr(
          lang,
          'جۆری بەردەست بۆ فرۆشتن',
          'صنف متاح للبيع',
          'Available items',
        ),
      ),
      _metric(
        icon: Icons.inventory_2_outlined,
        iconColor: _green,
        title: _tr(lang, 'کۆی پاکەتی ماوە', 'إجمالي العلب', 'Available Packages'),
        value: _formatNumber(_totalPackages),
        note: _tr(
          lang,
          'پاکەتی ئامادە بۆ فرۆشتن',
          'علبة جاهزة للبيع',
          'Ready for sale',
        ),
      ),
      _metric(
        icon: Icons.category_outlined,
        iconColor: _navy,
        title: _tr(lang, 'کۆی دانەی ماوە', 'إجمالي الوحدات', 'Available Units'),
        value: _formatNumber(_totalUnits),
        note: _tr(
          lang,
          'کۆی دانە لە ناو کۆگا',
          'إجمالي الوحدات بالمخزون',
          'Total units in stock',
        ),
      ),
      _metric(
        icon: expiringCount > 0
            ? Icons.warning_amber_rounded
            : Icons.verified_outlined,
        iconColor: alertColor,
        valueColor: alertColor,
        title: _tr(
          lang,
          'ئاگاداری بەسەرچوون (≤90 ڕۆژ)',
          'تنبيهات الصلاحية (≤90 يوم)',
          'Expiry Alerts (≤90d)',
        ),
        value: _formatNumber(expiringCount),
        note: expiringCount > 0
            ? _tr(
                lang,
                'پێویستیان بە پێداچوونەوەی FEFO هەیە',
                'تحتاج متابعة FEFO',
                'Requires FEFO priority',
              )
            : _tr(
                lang,
                'هەموو بەروارەکان سەلامەتن',
                'جميع التواريخ سليمة',
                'All dates look safe',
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

  Widget _expiryAlertsPanel(
    RenmaAppLanguage lang,
    DateTime today,
    List<_InventoryRow> expiringQueue,
  ) {
    final expiredCount = _countBucket(_ExpiryBucket.expired, today);
    final days30Count = _countBucket(_ExpiryBucket.days30, today);
    final days60Count = _countBucket(_ExpiryBucket.days60, today);
    final days90Count = _countBucket(_ExpiryBucket.days90, today);
    final urgentTotal = expiredCount + days30Count;

    final topUrgent = expiringQueue.take(5).toList(growable: false);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: urgentTotal > 0 ? const Color(0xFFF5C2C0) : _border,
          width: urgentTotal > 0 ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: urgentTotal > 0
                        ? const Color(0xFFFEECEB)
                        : const Color(0xFFEAF8EF),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    urgentTotal > 0
                        ? Icons.event_busy_rounded
                        : Icons.event_available_rounded,
                    color: urgentTotal > 0 ? _red : _green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _tr(
                          lang,
                          'ئاگاداری بەسەرچوونی دەرمان (FEFO)',
                          'تنبيهات انتهاء الصلاحية (FEFO)',
                          'Expiry Alerts (FEFO)',
                        ),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _tr(
                          lang,
                          'نزیکترین بەرواری بەسەرچوون لەپێشەوەیە — کلیک لە هەر بەشێک بکە بۆ فلتەرکردن',
                          'الأقرب للانتهاء أولاً — اضغط على أي فئة للتصفية',
                          'First-Expired, First-Out — tap any tier to filter',
                        ),
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                if (_filter != _InventoryFilter.all)
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _filter = _InventoryFilter.all),
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                    label: Text(
                      _tr(lang, 'لابردنی فلتەر', 'إزالة الفلتر', 'Clear filter'),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: _border),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 820
                        ? 4
                        : constraints.maxWidth >= 460
                            ? 2
                            : 1;
                    const gap = 10.0;
                    final width =
                        (constraints.maxWidth - (gap * (columns - 1))) /
                            columns;

                    final tiles = <Widget>[
                      _expiryBucketCard(
                        title: _tr(lang, 'بەسەرچوو (قەدەغە)', 'منتهي (ممنوع)', 'Expired (Blocked)'),
                        count: expiredCount,
                        color: _red,
                        surface: const Color(0xFFFEECEB),
                        selected: _filter == _InventoryFilter.expired,
                        onTap: () => _toggleFilter(_InventoryFilter.expired),
                      ),
                      _expiryBucketCard(
                        title: _tr(
                          lang,
                          'کەمتر لە ٣٠ ڕۆژ',
                          'أقل من 30 يوم',
                          '0–30 Days',
                        ),
                        count: days30Count,
                        color: _red,
                        surface: const Color(0xFFFFEFEF),
                        selected: _filter == _InventoryFilter.days30,
                        onTap: () => _toggleFilter(_InventoryFilter.days30),
                      ),
                      _expiryBucketCard(
                        title: _tr(
                          lang,
                          '٣١ تا ٦٠ ڕۆژ',
                          '31 إلى 60 يوم',
                          '31–60 Days',
                        ),
                        count: days60Count,
                        color: _orange,
                        surface: const Color(0xFFFFF3E6),
                        selected: _filter == _InventoryFilter.days60,
                        onTap: () => _toggleFilter(_InventoryFilter.days60),
                      ),
                      _expiryBucketCard(
                        title: _tr(
                          lang,
                          '٦١ تا ٩٠ ڕۆژ',
                          '61 إلى 90 يوم',
                          '61–90 Days',
                        ),
                        count: days90Count,
                        color: _amber,
                        surface: const Color(0xFFFFF8E1),
                        selected: _filter == _InventoryFilter.days90,
                        onTap: () => _toggleFilter(_InventoryFilter.days90),
                      ),
                    ];

                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: tiles
                          .map((tile) => SizedBox(width: width, child: tile))
                          .toList(growable: false),
                    );
                  },
                ),
                const SizedBox(height: 12),
                if (topUrgent.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF8EF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.check_circle_outline_rounded,
                          color: _green,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _tr(
                              lang,
                              'هیچ دەرمانێک لە ٩٠ ڕۆژی داهاتوودا بەسەرناچێت.',
                              'لا توجد أدوية تنتهي صلاحيتها خلال الـ 90 يوماً القادمة.',
                              'No medicines expiring within the next 90 days.',
                            ),
                            style: const TextStyle(
                              color: _green,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else ...<Widget>[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _tr(
                        lang,
                        'لیستی لەپێشینەی FEFO (نزیکترین بەسەرچوونەکان)',
                        'أولوية الصرف FEFO (الأقرب للانتهاء)',
                        'FEFO Priority Queue (Soonest Expiring)',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  ...topUrgent.map((row) {
                    final bucket = row.bucket(today);
                    final color = _bucketColor(bucket);
                    final surface = _bucketSurface(bucket);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 7),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: bucket == _ExpiryBucket.expired
                            ? const Color(0xFFFFF5F6)
                            : const Color(0xFFFBFCFF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: bucket == _ExpiryBucket.expired
                              ? const Color(0xFFF5C2C0)
                              : const Color(0xFFE7EDF6),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  row.tradeName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '${row.nextExpiryDate} • ${_formatNumber(row.availablePackages)} ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _expiryStatusLabel(row, today, lang),
                              style: TextStyle(
                                color: color,
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _expiryBucketCard({
    required String title,
    required int count,
    required Color color,
    required Color surface,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: .22),
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _formatNumber(count),
                  style: TextStyle(
                    color: color,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controlsCard(RenmaAppLanguage lang, DateTime today) {
    final expiredCount = _countBucket(_ExpiryBucket.expired, today);
    final days30Count = _countBucket(_ExpiryBucket.days30, today);
    final days60Count = _countBucket(_ExpiryBucket.days60, today);
    final days90Count = _countBucket(_ExpiryBucket.days90, today);
    final lowStockCount = _rows.where((row) => row.isLowStock).length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              labelText: _tr(
                lang,
                'گەڕان بە ناو، ناوی زانستی، هێز یان بارکۆد',
                'البحث بالاسم، الاسم العلمي، التركيز أو الباركود',
                'Search by name, generic, strength, or barcode',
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
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _filterChip(
                label:
                    '${_tr(lang, 'هەموو', 'الكل', 'All')} (${_rows.length})',
                selected: _filter == _InventoryFilter.all,
                onTap: () => setState(() => _filter = _InventoryFilter.all),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'بەسەرچوو', 'منتهي', 'Expired')} ($expiredCount)',
                selected: _filter == _InventoryFilter.expired,
                activeColor: _red,
                onTap: () => _toggleFilter(_InventoryFilter.expired),
              ),
              _filterChip(
                label:
                    '${_tr(lang, '≤٣٠ ڕۆژ', '≤30 يوم', '≤30d')} ($days30Count)',
                selected: _filter == _InventoryFilter.days30,
                activeColor: _red,
                onTap: () => _toggleFilter(_InventoryFilter.days30),
              ),
              _filterChip(
                label:
                    '${_tr(lang, '٣١–٦٠ ڕۆژ', '31–60 يوم', '31–60d')} ($days60Count)',
                selected: _filter == _InventoryFilter.days60,
                activeColor: _orange,
                onTap: () => _toggleFilter(_InventoryFilter.days60),
              ),
              _filterChip(
                label:
                    '${_tr(lang, '٦١–٩٠ ڕۆژ', '61–90 يوم', '61–90d')} ($days90Count)',
                selected: _filter == _InventoryFilter.days90,
                activeColor: _amber,
                onTap: () => _toggleFilter(_InventoryFilter.days90),
              ),
              _filterChip(
                label:
                    '${_tr(lang, 'ستۆکی کەم ≤10', 'مخزون منخفض ≤10', 'Low Stock ≤10')} ($lowStockCount)',
                selected: _filter == _InventoryFilter.lowStock,
                activeColor: _navy,
                onTap: () => _toggleFilter(_InventoryFilter.lowStock),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              const Icon(Icons.sort_rounded, size: 18, color: _muted),
              const SizedBox(width: 6),
              Text(
                _tr(lang, 'ڕیزکردن:', 'الترتيب:', 'Sort:'),
                style: const TextStyle(
                  color: _muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    _sortButton(
                      label: _tr(
                        lang,
                        'بەسەرچوون (FEFO)',
                        'الصلاحية (FEFO)',
                        'Expiry (FEFO)',
                      ),
                      selected: _sort == _InventorySort.fefo,
                      onTap: () => setState(() => _sort = _InventorySort.fefo),
                    ),
                    _sortButton(
                      label: _tr(
                        lang,
                        'کەمترین ستۆک',
                        'الأقل مخزوناً',
                        'Lowest Stock',
                      ),
                      selected: _sort == _InventorySort.lowStock,
                      onTap: () =>
                          setState(() => _sort = _InventorySort.lowStock),
                    ),
                    _sortButton(
                      label: _tr(lang, 'بەپێی ناو', 'حسب الاسم', 'Name A–Z'),
                      selected: _sort == _InventorySort.name,
                      onTap: () => setState(() => _sort = _InventorySort.name),
                    ),
                  ],
                ),
              ),
            ],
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

  Widget _sortButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? _navy : const Color(0xFFF5F8FD),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: selected ? _navy : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : _ink,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  Widget _stockList(
    RenmaAppLanguage lang,
    DateTime today,
    List<_InventoryRow> rows,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.list_alt_rounded, color: _blue),
                    const SizedBox(width: 8),
                    Text(
                      _tr(
                        lang,
                        'دەرمانەکانی ناو کۆگا',
                        'الأدوية في المخزون',
                        'Warehouse Medicines',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (rows.isNotEmpty) ...<Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _copyFilteredReport(rows, today, lang),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(
                          _tr(
                            lang,
                            'کۆپیکردنی لیست',
                            'نسخ القائمة',
                            'Copy List',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F8FD),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _border),
                      ),
                      child: Text(
                        '${rows.length} / ${_rows.length}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Text(
                _tr(
                  lang,
                  'هیچ دەرمانێکی بەردەست بەم فلتەرە نەدۆزرایەوە.',
                  'لم يتم العثور على أدوية مطابقة لهذا الفلتر.',
                  'No medicines match the current filter.',
                ),
                style: const TextStyle(color: _muted, fontSize: 14),
              ),
            )
          else
            ...rows.map((row) => _stockTile(row, lang, today)),
        ],
      ),
    );
  }

  Widget _priceWidget(_InventoryRow row, RenmaAppLanguage lang, {bool alignStart = false}) {
    final price = _savedPrices[row.packageId] ?? 0;

    return Column(
      crossAxisAlignment:
          alignStart ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          _tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Sale Price'),
          style: const TextStyle(color: _muted, fontSize: 10),
        ),
        const SizedBox(height: 3),
        if (_isOwner && row.packageId.isNotEmpty)
          InkWell(
            onTap: _savingPrices ? null : () => _editSinglePrice(row),
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: price > 0
                    ? const Color(0xFFEAF2FF)
                    : const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: price > 0
                      ? const Color(0xFFBFD7FF)
                      : const Color(0xFFF4E1A1),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    price > 0
                        ? _money(price)
                        : _tr(lang, 'دانانی نرخ', 'تحديد السعر', 'Set Price'),
                    style: TextStyle(
                      color: price > 0 ? _navy : _amber,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.edit_rounded,
                    size: 13,
                    color: price > 0 ? _blue : _amber,
                  ),
                ],
              ),
            ),
          )
        else
          Text(
            price > 0
                ? _money(price)
                : _tr(lang, 'دیاری نەکراوە', 'غير محدد', 'Unset'),
            style: TextStyle(
              color: price > 0 ? _ink : _muted,
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
            ),
          ),
      ],
    );
  }

  Widget _stockTile(
    _InventoryRow row,
    RenmaAppLanguage lang,
    DateTime today,
  ) {
    final bucket = row.bucket(today);
    final expiryColor = _bucketColor(bucket);
    final expirySurface = _bucketSurface(bucket);
    final expiryText = row.nextExpiryDate.isEmpty
        ? _tr(lang, 'دیاری نەکراوە', 'غير محدد', 'Not set')
        : row.nextExpiryDate;
    final statusText = _expiryStatusLabel(row, today, lang);
    final details = <String>[
      row.genericName,
      row.strength,
      row.packageName,
    ].where((value) => value.isNotEmpty).join(' • ');

    final isExpired = bucket == _ExpiryBucket.expired;
    final isUrgent = isExpired || bucket == _ExpiryBucket.days30;
    final isOutOfStock = row.availablePackages <= 0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: isExpired ? const Color(0xFFFFF5F6) : Colors.transparent,
        border: const Border(
          top: BorderSide(color: Color(0xFFF0F3F8)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 740;

          final identity = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: isUrgent ? expirySurface : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  isExpired
                      ? Icons.block_rounded
                      : isUrgent
                          ? Icons.warning_amber_rounded
                          : Icons.medication_outlined,
                  color: isUrgent ? expiryColor : _blue,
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
                          row.tradeName,
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (isExpired)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEECEB),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: _red.withValues(alpha: .35),
                              ),
                            ),
                            child: Text(
                              _tr(
                                lang,
                                'فرۆشتن قەدەغەیە',
                                'البيع ممنوع',
                                'Sale Blocked',
                              ),
                              style: const TextStyle(
                                color: _red,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        if (isOutOfStock)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFEFEF),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _tr(lang, 'تەواوبووە', 'نفد المخزون', 'Out of stock'),
                              style: const TextStyle(
                                color: _red,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          )
                        else if (row.isLowStock)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3E6),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              _tr(lang, 'ستۆک کەمە', 'مخزون منخفض', 'Low stock'),
                              style: const TextStyle(
                                color: _orange,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (details.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        details,
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                    if (row.barcode.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        '${_tr(lang, 'بارکۆد', 'الباركود', 'Barcode')}: ${row.barcode}',
                        style: const TextStyle(color: _muted, fontSize: 10),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );

          final expiryColumn = Column(
            crossAxisAlignment:
                compact ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            children: <Widget>[
              Text(
                _tr(
                  lang,
                  'نزیکترین بەسەرچوون',
                  'أقرب انتهاء',
                  'Nearest Expiry',
                ),
                style: const TextStyle(color: _muted, fontSize: 10),
              ),
              const SizedBox(height: 3),
              Text(
                expiryText,
                style: TextStyle(
                  color: expiryColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: expirySurface,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: expiryColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                identity,
                const SizedBox(height: 10),
                Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  children: <Widget>[
                    _priceWidget(row, lang, alignStart: true),
                    _smallValue(
                      _tr(lang, 'پاکەتی ماوە', 'العلب', 'Packages'),
                      _formatNumber(row.availablePackages),
                      row.isLowStock ? _red : _green,
                      alignStart: true,
                    ),
                    _smallValue(
                      _tr(lang, 'دانەی ماوە', 'الوحدات', 'Units'),
                      _formatNumber(row.availableUnits),
                      _blue,
                      alignStart: true,
                    ),
                    expiryColumn,
                  ],
                ),
              ],
            );
          }

          return Row(
            children: <Widget>[
              Expanded(flex: 4, child: identity),
              Expanded(flex: 2, child: _priceWidget(row, lang)),
              Expanded(
                flex: 2,
                child: _smallValue(
                  _tr(lang, 'پاکەتی ماوە', 'العلب المتبقية', 'Packages'),
                  _formatNumber(row.availablePackages),
                  row.isLowStock ? _red : _green,
                ),
              ),
              Expanded(
                flex: 2,
                child: _smallValue(
                  _tr(lang, 'دانەی ماوە', 'الوحدات المتبقية', 'Units'),
                  _formatNumber(row.availableUnits),
                  _blue,
                ),
              ),
              Expanded(flex: 3, child: expiryColumn),
            ],
          );
        },
      ),
    );
  }

  Widget _metric({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String value,
    required String note,
    Color valueColor = _ink,
  }) {
    return Container(
      constraints: const BoxConstraints(minHeight: 132),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(icon, color: iconColor, size: 25),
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
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 25,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            note,
            style: const TextStyle(color: _muted, fontSize: 10),
          ),
        ],
      ),
    );
  }

  Widget _smallValue(
    String title,
    String value,
    Color color, {
    bool alignStart = false,
  }) {
    return Column(
      crossAxisAlignment:
          alignStart ? CrossAxisAlignment.start : CrossAxisAlignment.end,
      children: <Widget>[
        Text(
          title,
          style: const TextStyle(color: _muted, fontSize: 10),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          textAlign: alignStart ? TextAlign.start : TextAlign.end,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }

  Widget _infoBox(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF7FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCFE4FF)),
      ),
      child: Text(
        _tr(
          lang,
          'تێبینی: کاتێک کڕین تۆمار دەکەیت، کۆگا خۆکار زیاد دەبێت. '
              'کاتێک فرۆشتن تۆمار دەکەیت، کۆگا خۆکار کەم دەبێت و ڕاداری دەرمانیش ئۆتۆماتیکی نوێ دەبێتەوە. '
              'تەنها خاوەنی دەرمانخانە دەتوانێت نرخی فرۆشتن دابنێت، زیادی بکات یان کەمی بکات.',
          'ملاحظة: عند تسجيل المشتريات يزداد المخزون تلقائياً، وعند تسجيل المبيعات ينقص تلقائياً ويتحدث رادار الأدوية. '
              'فقط مالك الصيدلية يمكنه تحديد أو تعديل أسعار البيع.',
          'Note: Purchases increase stock and sales deduct stock automatically, syncing live to Medication Radar. '
              'Only the pharmacy owner can set or adjust selling prices.',
        ),
        style: const TextStyle(
          color: _ink,
          fontSize: 13,
          height: 1.6,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _messagePage({
    required RenmaAppLanguage lang,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 620),
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 44, color: _blue),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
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

  String _formatNumber(num value) {
    final negative = value < 0;
    final raw = value.abs().round().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 == 0) buffer.write(',');
      buffer.write(raw[i]);
    }
    return '${negative ? '-' : ''}${buffer.toString()}';
  }
}

class _InvPriceResult {
  const _InvPriceResult({
    required this.prices,
    required this.tableMissing,
  });

  final Map<String, int>? prices;
  final bool tableMissing;
}

class _InvOwnerPriceDialog extends StatefulWidget {
  const _InvOwnerPriceDialog({
    required this.lang,
    required this.tradeName,
    required this.packageName,
    required this.currentPrice,
    required this.currency,
  });

  final RenmaAppLanguage lang;
  final String tradeName;
  final String packageName;
  final int currentPrice;
  final String currency;

  @override
  State<_InvOwnerPriceDialog> createState() => _InvOwnerPriceDialogState();
}

class _InvOwnerPriceDialogState extends State<_InvOwnerPriceDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.currentPrice > 0 ? '${widget.currentPrice}' : '',
    );
    _controller.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int get _value => max(0, int.tryParse(_controller.text.trim()) ?? 0);

  void _adjustFixed(int delta) {
    final base = _value > 0 ? _value : widget.currentPrice;
    final next = max(0, base + delta);
    _controller.text = '$next';
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
  }

  void _adjustPercent(double percent) {
    final base = _value > 0 ? _value : widget.currentPrice;
    if (base <= 0) return;
    final next = max(0, (base * (1 + percent / 100)).round());
    _controller.text = '$next';
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
  }

  void _submit() {
    if (_value <= 0) return;
    Navigator.of(context).pop(_value);
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    return AlertDialog(
      title: Text(
        _tr(
          lang,
          'زیادکردن / کەمکردنەوەی نرخ (خاوەن)',
          'زيادة / تقليل السعر (المالك)',
          'Increase / Decrease Price (Owner)',
        ),
      ),
      content: SizedBox(
        width: 470,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                '${widget.tradeName} • ${widget.packageName}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: Color(0xFF102A56),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText:
                      '${_tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Selling Price')} (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ActionChip(
                    label: const Text('-1,000', style: TextStyle(color: Color(0xFFD92D20), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(-1000),
                  ),
                  ActionChip(
                    label: const Text('-500', style: TextStyle(color: Color(0xFFD92D20), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(-500),
                  ),
                  ActionChip(
                    label: const Text('-250', style: TextStyle(color: Color(0xFFD92D20), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(-250),
                  ),
                  ActionChip(
                    label: const Text('+250', style: TextStyle(color: Color(0xFF079447), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(250),
                  ),
                  ActionChip(
                    label: const Text('+500', style: TextStyle(color: Color(0xFF079447), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(500),
                  ),
                  ActionChip(
                    label: const Text('+1,000', style: TextStyle(color: Color(0xFF079447), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(1000),
                  ),
                  ActionChip(
                    label: const Text('-10%', style: TextStyle(color: Color(0xFFD92D20), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustPercent(-10),
                  ),
                  ActionChip(
                    label: const Text('-5%', style: TextStyle(color: Color(0xFFD92D20), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustPercent(-5),
                  ),
                  ActionChip(
                    label: const Text('+5%', style: TextStyle(color: Color(0xFF079447), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustPercent(5),
                  ),
                  ActionChip(
                    label: const Text('+10%', style: TextStyle(color: Color(0xFF079447), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustPercent(10),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
        ),
        FilledButton.icon(
          onPressed: _value > 0 ? _submit : null,
          icon: const Icon(Icons.save_rounded, size: 18),
          label: Text(_tr(lang, 'خەزنکردنی نرخ', 'حفظ السعر', 'Save Price')),
        ),
      ],
    );
  }
}

class _InvBulkPriceReq {
  const _InvBulkPriceReq({
    required this.isIncrease,
    required this.isPercent,
    required this.amount,
    required this.roundTo250,
  });

  final bool isIncrease;
  final bool isPercent;
  final double amount;
  final bool roundTo250;

  int compute(int oldPrice) {
    final sign = isIncrease ? 1.0 : -1.0;
    final raw = isPercent
        ? oldPrice * (1 + sign * (amount / 100.0))
        : oldPrice + (sign * amount);
    var result = max(1, raw.round());
    if (roundTo250 && result >= 250) {
      result = max(250, ((result + 125) ~/ 250) * 250);
    }
    return result;
  }
}

class _InvOwnerBulkPriceDialog extends StatefulWidget {
  const _InvOwnerBulkPriceDialog({
    required this.lang,
    required this.itemCount,
    required this.currency,
  });

  final RenmaAppLanguage lang;
  final int itemCount;
  final String currency;

  @override
  State<_InvOwnerBulkPriceDialog> createState() =>
      _InvOwnerBulkPriceDialogState();
}

class _InvOwnerBulkPriceDialogState extends State<_InvOwnerBulkPriceDialog> {
  final TextEditingController _amount = TextEditingController(text: '5');
  bool _isIncrease = true;
  bool _isPercent = true;
  bool _roundTo250 = true;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _submit() {
    final val = double.tryParse(_amount.text.trim());
    if (val == null || val <= 0) return;
    Navigator.of(context).pop(
      _InvBulkPriceReq(
        isIncrease: _isIncrease,
        isPercent: _isPercent,
        amount: val,
        roundTo250: _roundTo250 && widget.currency == 'IQD',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    return AlertDialog(
      title: Text(
        _tr(
          lang,
          'زیاد و کەمکردنی بەکۆمەڵی نرخ',
          'تعديل الأسعار جماعياً',
          'Bulk Price Adjustment',
        ),
      ),
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _tr(
                  lang,
                  'لەسەر ${widget.itemCount} دەرمانی نرخدار لەم لیستەدا جێبەجێ دەکرێت:',
                  'سيُطبّق على ${widget.itemCount} دواء مسعّر في هذه القائمة:',
                  'Applies to ${widget.itemCount} priced items in this list:',
                ),
                style: const TextStyle(color: Color(0xFF66758F), fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(_tr(lang, 'زیادکردن (+)', 'زيادة (+)', 'Increase (+)')),
                    selected: _isIncrease,
                    selectedColor: const Color(0xFFEAF8EF),
                    onSelected: (_) => setState(() => _isIncrease = true),
                  ),
                  ChoiceChip(
                    label: Text(_tr(lang, 'کەمکردنەوە (-)', 'تقليل (-)', 'Decrease (-)')),
                    selected: !_isIncrease,
                    selectedColor: const Color(0xFFFEECEB),
                    onSelected: (_) => setState(() => _isIncrease = false),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(_tr(lang, 'بە ڕێژەی (%)', 'بالنسبة (%)', 'Percent (%)')),
                    selected: _isPercent,
                    onSelected: (_) => setState(() => _isPercent = true),
                  ),
                  ChoiceChip(
                    label: Text('${_tr(lang, 'بە بڕی پارە', 'بمبلغ ثابت', 'Fixed')} (${widget.currency})'),
                    selected: !_isPercent,
                    onSelected: (_) => setState(() => _isPercent = false),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: _isPercent
                      ? _tr(lang, 'ڕێژەی سەدی (%)', 'النسبة المئوية (%)', 'Percentage (%)')
                      : '${_tr(lang, 'بڕی پارە', 'المبلغ', 'Amount')} (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (widget.currency == 'IQD') ...<Widget>[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _roundTo250,
                  onChanged: (v) => setState(() => _roundTo250 = v ?? true),
                  title: Text(
                    _tr(
                      lang,
                      'خڕکردنەوە بۆ نزیکترین ٢٥٠ دینار',
                      'تقريب لأقرب 250 دينار',
                      'Round to nearest 250 IQD',
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.check_rounded, size: 18),
          label: Text(_tr(lang, 'جێبەجێکردن', 'تطبيق', 'Apply')),
        ),
      ],
    );
  }
}

class _InventoryRow {
  const _InventoryRow({
    required this.packageId,
    required this.tradeName,
    required this.genericName,
    required this.strength,
    required this.packageName,
    required this.barcode,
    required this.availableUnits,
    required this.availablePackages,
    required this.nextExpiryDate,
    required this.expiryDate,
  });

  factory _InventoryRow.fromMap(Map<String, dynamic> map) {
    int intValue(dynamic value) {
      if (value is int) return value;
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    final rawExpiry = (map['next_expiry_date'] ?? '').toString().trim();

    return _InventoryRow(
      packageId: (map['package_id'] ?? '').toString().trim(),
      tradeName: (map['trade_name'] ?? '').toString(),
      genericName: (map['generic_name'] ?? '').toString(),
      strength: (map['strength'] ?? '').toString(),
      packageName: (map['package_name'] ?? '').toString(),
      barcode: (map['barcode'] ?? '').toString(),
      availableUnits: intValue(map['available_units']),
      availablePackages: intValue(map['available_packages']),
      nextExpiryDate: rawExpiry,
      expiryDate: _parseDateOnly(rawExpiry),
    );
  }

  static DateTime? _parseDateOnly(String raw) {
    if (raw.isEmpty) return null;
    final normalized = raw.replaceAll('/', '-');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return DateTime(local.year, local.month, local.day);
  }

  final String packageId;
  final String tradeName;
  final String genericName;
  final String strength;
  final String packageName;
  final String barcode;
  final int availableUnits;
  final int availablePackages;
  final String nextExpiryDate;
  final DateTime? expiryDate;

  bool get isLowStock => availablePackages <= 10;

  int? daysUntilExpiry(DateTime today) {
    final expiry = expiryDate;
    if (expiry == null) return null;
    return expiry.difference(today).inDays;
  }

  _ExpiryBucket bucket(DateTime today) {
    final days = daysUntilExpiry(today);
    if (days == null) return _ExpiryBucket.unknown;
    if (days < 0) return _ExpiryBucket.expired;
    if (days <= 30) return _ExpiryBucket.days30;
    if (days <= 60) return _ExpiryBucket.days60;
    if (days <= 90) return _ExpiryBucket.days90;
    return _ExpiryBucket.safe;
  }
}
