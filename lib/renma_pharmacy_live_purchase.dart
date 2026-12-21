import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_receipt_printer.dart';
import 'renma_receipts_archive.dart';
import 'renma_staff_activity.dart';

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


class RenmaPricingSync {
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static void notifyUpdated() => revision.value++;
}

class RenmaPharmacyLivePurchase extends StatefulWidget {
  const RenmaPharmacyLivePurchase({
    super.key,
    this.refreshTick = 0,
    this.onPurchaseCompleted,
    this.onOpenInventory,
  });

  final int refreshTick;
  final VoidCallback? onPurchaseCompleted;
  final VoidCallback? onOpenInventory;

  @override
  State<RenmaPharmacyLivePurchase> createState() =>
      _RenmaPharmacyLivePurchaseState();
}

class _RenmaPharmacyLivePurchaseState
    extends State<RenmaPharmacyLivePurchase> {
  static const Color _blue = Color(0xFF1268E8);
  static const Color _navy = Color(0xFF071F73);
  static const Color _green = Color(0xFF079447);
  static const Color _greenSoft = Color(0xFFE8F8EE);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);
  static const Color _danger = Color(0xFFE43D4F);

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();
  final TextEditingController _barcode = TextEditingController();
  final TextEditingController _invoice = TextEditingController();
  final TextEditingController _purchasePriceCtrl = TextEditingController(text: '0');
  final TextEditingController _purchasePriceUsdCtrl = TextEditingController(text: '0');
  final TextEditingController _usdRateCtrl = TextEditingController(text: '1500');
  final TextEditingController _paid = TextEditingController(text: '0');
  final TextEditingController _paidUsdCtrl = TextEditingController(text: '0');
  final TextEditingController _dueCtrl = TextEditingController(text: '0');
  final TextEditingController _grandTotalCtrl = TextEditingController(text: '0');
  String _purchaseCurrency = 'IQD';
  final TextEditingController _buyerName = TextEditingController();
  final TextEditingController _driverName = TextEditingController();
  final TextEditingController _companyName = TextEditingController();
  final TextEditingController _companySeller = TextEditingController();
  final TextEditingController _companyPhone = TextEditingController();
  final TextEditingController _companyLocation = TextEditingController();
  final TextEditingController _receiptSearch = TextEditingController();
  final FocusNode _barcodeFocus = FocusNode();

  bool _loading = true;
  bool _loadingCatalog = false;
  bool _submitting = false;
  bool _purchaseSaved = false;
  bool _loadingReceipts = false;
  RenmaThermalPaperWidth _paperWidth = RenmaThermalPaperWidth.mm80;
  bool _syncingMoneyFields = false;
  int? _manualTotalOverride;
  String? _lastPurchaseId;
  String? _editingReceiptInvoice;
  String? _error;
  List<_SavedPurchaseReceipt> _savedReceipts = const <_SavedPurchaseReceipt>[];

  List<_PurchaseContextRow> _contextRows = const <_PurchaseContextRow>[];
  List<_PurchaseCatalogRow> _catalog = const <_PurchaseCatalogRow>[];
  List<_SupplierRow> _suppliers = const <_SupplierRow>[];
  Map<String, int> _savedSalePrices = const <String, int>{};
  Map<String, int> _savedBuyPrices = const <String, int>{};
  final List<_PurchaseLine> _cart = <_PurchaseLine>[];

  String? _pharmacyId;
  String? _paymentAccountId;
  String? _supplierId;

  @override
  void initState() {
    super.initState();
    RenmaPricingSync.revision.addListener(_onExternalPricesChanged);
    _resetInvoiceNumber();
    _loadAll();
  }

  @override
  void didUpdateWidget(covariant RenmaPharmacyLivePurchase oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick &&
        !_loading &&
        !_loadingCatalog &&
        !_submitting &&
        _pharmacyId != null) {
      _loadCatalog(silent: true);
    }
  }

  @override
  void dispose() {
    RenmaPricingSync.revision.removeListener(_onExternalPricesChanged);
    _search.dispose();
    _barcode.dispose();
    _invoice.dispose();
    _purchasePriceCtrl.dispose();
    _purchasePriceUsdCtrl.dispose();
    _usdRateCtrl.dispose();
    _paid.dispose();
    _paidUsdCtrl.dispose();
    _dueCtrl.dispose();
    _grandTotalCtrl.dispose();
    _buyerName.dispose();
    _driverName.dispose();
    _companyName.dispose();
    _companySeller.dispose();
    _companyPhone.dispose();
    _companyLocation.dispose();
    _receiptSearch.dispose();
    _barcodeFocus.dispose();
    for (final line in _cart) {
      line.dispose();
    }
    super.dispose();
  }

  void _onExternalPricesChanged() {
    if (!mounted || _pharmacyId == null || _loading) return;
    _loadSavedSalePrices(silent: true);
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

  DateTime get _todayOnly {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _resetInvoiceNumber() {
    _invoice.text = 'RENMA-${DateTime.now().millisecondsSinceEpoch}';
  }

  List<Map<String, dynamic>> _mapRows(dynamic raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _uuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  void _disposeDialogControllersLater(
    Iterable<TextEditingController> controllers,
  ) {
    final values = List<TextEditingController>.of(controllers);
    Future<void>.delayed(const Duration(milliseconds: 500), () {
      for (final controller in values) {
        controller.dispose();
      }
    });
  }

  String _formatNumber(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final chunks = <String>[];
    for (var i = digits.length; i > 0; i -= 3) {
      final start = max(0, i - 3);
      chunks.insert(0, digits.substring(start, i));
    }
    return '${negative ? '-' : ''}${chunks.join(',')}';
  }

  String _formatDecimal(double value) {
    final negative = value < 0;
    final absVal = value.abs();
    final whole = absVal.floor();
    final frac = ((absVal - whole) * 10).round();
    final adjWhole = frac == 10 ? whole + 1 : whole;
    final adjFrac = frac == 10 ? 0 : frac;
    final wholeStr = _formatNumber(adjWhole);
    if (adjFrac == 0) return '${negative ? '-' : ''}$wholeStr';
    return '${negative ? '-' : ''}$wholeStr.$adjFrac';
  }

  String _formatDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _formatDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} '
        '${two(dt.hour)}:${two(dt.minute)}';
  }

  DateTime? _parseStrictDate(String raw) {
    final trimmed = raw.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) return null;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed == null) return null;
    final dateOnly = DateTime(parsed.year, parsed.month, parsed.day);
    return _formatDate(dateOnly) == trimmed ? dateOnly : null;
  }

  _PurchaseContextRow? get _activeContext {
    for (final row in _contextRows) {
      if (row.pharmacyId == _pharmacyId) return row;
    }
    return null;
  }

  List<_PurchaseContextRow> get _pharmacies {
    final unique = <String, _PurchaseContextRow>{};
    for (final row in _contextRows) {
      unique.putIfAbsent(row.pharmacyId, () => row);
    }
    return unique.values.toList(growable: false);
  }

  List<_PurchaseContextRow> get _paymentAccounts => _contextRows
      .where(
        (row) => row.pharmacyId == _pharmacyId && row.paymentAccountId != null,
      )
      .toList(growable: false);

  String get _currency => _activeContext?.baseCurrencyCode ?? 'IQD';

  bool get _isOwner {
    final role = (_activeContext?.staffRole ?? '').trim().toLowerCase();
    return role == 'owner' || role == 'pharmacy_owner' || role == 'admin';
  }

  String get _activeSellerName => RenmaSellerSession.resolveActiveName(
        pharmacyId: _pharmacyId,
        fallbackName: _activeContext?.staffName ?? '—',
      );

  String get _activeSellerRole => RenmaSellerSession.resolveActiveRole(
        pharmacyId: _pharmacyId,
        fallbackRole: _activeContext?.staffRole ?? '',
      );
  String _money(int value) => '${_formatNumber(value)} $_currency';

  int get _cartSumMinor =>
      _cart.fold<int>(0, (sum, line) => sum + line.lineTotalMinor);
  int get _totalMinor => _manualTotalOverride ?? _cartSumMinor;
  int get _paidMinor => max(0, int.tryParse(_paid.text.trim()) ?? 0);
  int get _dueMinor => max(0, _totalMinor - _paidMinor);

  int get _usdRate => max(1, int.tryParse(_usdRateCtrl.text.trim()) ?? 1500);
  double _iqdToUsd(int iqd) => iqd / _usdRate;
  int _usdToIqd(double usd) => max(0, (usd * _usdRate).round());

  String _formatUsd(double value) {
    if (value.abs() < 0.005) return '0';
    final rounded = (value * 100).round() / 100.0;
    if (rounded == rounded.roundToDouble()) {
      return rounded.toInt().toString();
    }
    return rounded.toStringAsFixed(2);
  }

  void _syncMoneyControllers({
    bool skipPurchasePrice = false,
    bool skipPurchasePriceUsd = false,
    bool skipPaid = false,
    bool skipPaidUsd = false,
    bool skipDue = false,
    bool skipGrandTotal = false,
  }) {
    if (_syncingMoneyFields) return;
    _syncingMoneyFields = true;
    try {
      final total = _totalMinor;
      final paid = _paidMinor;
      final due = max(0, total - paid);
      final totalUsdText = _formatUsd(_iqdToUsd(total));
      final paidUsdText = _formatUsd(_iqdToUsd(paid));

      if (!skipPurchasePrice && _purchasePriceCtrl.text != '$total') {
        _purchasePriceCtrl.text = '$total';
      }
      if (!skipPurchasePriceUsd && _purchasePriceUsdCtrl.text != totalUsdText) {
        _purchasePriceUsdCtrl.text = totalUsdText;
      }
      if (!skipGrandTotal && _grandTotalCtrl.text != '$total') {
        _grandTotalCtrl.text = '$total';
      }
      if (!skipPaid && _paid.text != '$paid') {
        _paid.text = '$paid';
      }
      if (!skipPaidUsd && _paidUsdCtrl.text != paidUsdText) {
        _paidUsdCtrl.text = paidUsdText;
      }
      if (!skipDue && _dueCtrl.text != '$due') {
        _dueCtrl.text = '$due';
      }
    } finally {
      _syncingMoneyFields = false;
    }
  }

  void _onPurchasePriceChanged(String val) {
    if (_syncingMoneyFields) return;
    final parsed = max(0, int.tryParse(val.trim()) ?? 0);
    _manualTotalOverride = parsed;
    if (_cart.length == 1 && _cart.first.quantity > 0) {
      final perPkg = (parsed / _cart.first.quantity).round();
      _syncingMoneyFields = true;
      _cart.first.costController.text = '$perPkg';
      _syncingMoneyFields = false;
    }
    _syncMoneyControllers(skipPurchasePrice: true);
    setState(() {});
  }

  void _onPurchasePriceUsdChanged(String val) {
    if (_syncingMoneyFields) return;
    final parsedUsd = double.tryParse(val.trim().replaceAll(',', '.')) ?? 0.0;
    final iqd = _usdToIqd(max(0.0, parsedUsd));
    _manualTotalOverride = iqd;
    if (_cart.length == 1 && _cart.first.quantity > 0) {
      final perPkg = (iqd / _cart.first.quantity).round();
      _syncingMoneyFields = true;
      _cart.first.costController.text = '$perPkg';
      _syncingMoneyFields = false;
    }
    _syncMoneyControllers(skipPurchasePriceUsd: true);
    setState(() {});
  }

  void _onUsdRateChanged(String val) {
    if (_syncingMoneyFields) return;
    if (_purchaseCurrency == 'USD') {
      final usdTotal =
          double.tryParse(_purchasePriceUsdCtrl.text.trim().replaceAll(',', '.')) ??
              0.0;
      final usdPaid =
          double.tryParse(_paidUsdCtrl.text.trim().replaceAll(',', '.')) ?? 0.0;
      final newTotalIqd = _usdToIqd(max(0.0, usdTotal));
      final newPaidIqd = _usdToIqd(max(0.0, usdPaid));
      _manualTotalOverride = newTotalIqd;
      _syncingMoneyFields = true;
      _paid.text = '$newPaidIqd';
      if (_cart.length == 1 && _cart.first.quantity > 0) {
        final perPkg = (newTotalIqd / _cart.first.quantity).round();
        _cart.first.costController.text = '$perPkg';
      }
      _syncingMoneyFields = false;
      _syncMoneyControllers(
        skipPurchasePriceUsd: true,
        skipPaidUsd: true,
      );
    } else {
      _syncMoneyControllers();
    }
    setState(() {});
  }

  void _onGrandTotalChanged(String val) {
    if (_syncingMoneyFields) return;
    final parsed = max(0, int.tryParse(val.trim()) ?? 0);
    _manualTotalOverride = parsed;
    _syncMoneyControllers(skipGrandTotal: true);
    setState(() {});
  }

  void _onPaidChanged(String val) {
    if (_syncingMoneyFields) return;
    _syncMoneyControllers(skipPaid: true);
    setState(() {});
  }

  void _onPaidUsdChanged(String val) {
    if (_syncingMoneyFields) return;
    final parsedUsd = double.tryParse(val.trim().replaceAll(',', '.')) ?? 0.0;
    final iqd = _usdToIqd(max(0.0, parsedUsd));
    _syncingMoneyFields = true;
    _paid.text = '$iqd';
    _syncingMoneyFields = false;
    _syncMoneyControllers(skipPaidUsd: true);
    setState(() {});
  }

  void _onDueChanged(String val) {
    if (_syncingMoneyFields) return;
    final due = max(0, int.tryParse(val.trim()) ?? 0);
    final newPaid = max(0, _totalMinor - due);
    _syncingMoneyFields = true;
    _paid.text = '$newPaid';
    _syncingMoneyFields = false;
    _syncMoneyControllers(skipDue: true, skipPaid: true);
    setState(() {});
  }

  Future<void> _loadAll() async {
    final lang = _readLang();

    if (_client.auth.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _tr(
          lang,
          'هەژمارەکەت چووەتە دەرەوە.',
          'تم تسجيل خروج حسابك.',
          'Your account is signed out.',
        );
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final raw = await _client.rpc('renma_pharmacy_pos_context_v1');
      final rows = _mapRows(raw).map(_PurchaseContextRow.fromMap).toList();
      if (!mounted) return;

      if (rows.isEmpty) {
        setState(() {
          _loading = false;
          _contextRows = const <_PurchaseContextRow>[];
          _error = _tr(
            _readLang(),
            'هیچ دەرمانخانەی LIVE بۆ ئەم هەژمارە نەدۆزرایەوە.',
            'لم يتم العثور على صيدلية LIVE لهذا الحساب.',
            'No LIVE pharmacy found for this account.',
          );
        });
        return;
      }

      final pharmacyId = rows.first.pharmacyId;
      String? accountId;
      for (final row in rows) {
        if (row.pharmacyId == pharmacyId && row.paymentAccountId != null) {
          accountId = row.paymentAccountId;
          break;
        }
      }

      setState(() {
        _contextRows = rows;
        _pharmacyId = pharmacyId;
        _paymentAccountId = accountId;
      });

      await Future.wait(<Future<void>>[
        _loadCatalog(),
        _loadSuppliers(),
        _loadSavedSalePrices(silent: true),
        _loadSavedReceipts(silent: true),
      ]);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(
        () => _error =
            '${_tr(currentLang, 'نەتوانرا بەشی کڕین باربکرێت', 'تعذر تحميل قسم المشتريات', 'Could not load purchases module')}: $error',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadSavedSalePrices({bool silent = true}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;
    try {
      final raw = await _client
          .from('renma_pharmacy_package_prices')
          .select('package_id, selling_price_minor')
          .eq('pharmacy_id', pharmacyId);
      final map = <String, int>{};
      for (final row in _mapRows(raw)) {
        final pkgId = (row['package_id'] ?? '').toString().trim();
        final price = _asInt(row['selling_price_minor']);
        if (pkgId.isNotEmpty && price > 0) {
          map[pkgId] = price;
        }
      }
      final buyMap = Map<String, int>.from(_savedBuyPrices);
      try {
        final buyRaw = await _client
            .from('renma_pharmacy_purchase_items')
            .select('package_id, package_count, line_total_minor')
            .eq('pharmacy_id', pharmacyId)
            .order('created_at', ascending: false)
            .limit(300);
        for (final row in _mapRows(buyRaw)) {
          final pkgId = (row['package_id'] ?? '').toString().trim();
          final cnt = max(1, _asInt(row['package_count']));
          final total = _asInt(row['line_total_minor']);
          if (pkgId.isNotEmpty && total > 0) {
            buyMap.putIfAbsent(pkgId, () => (total / cnt).round());
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _savedSalePrices = map;
        _savedBuyPrices = buyMap;
      });
    } catch (_) {}
  }

  Future<void> _saveSalePriceForLine(_PurchaseLine line, int newSalePrice) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || newSalePrice <= 0) return;
    final nextMap = Map<String, int>.from(_savedSalePrices);
    nextMap[line.item.packageId] = newSalePrice;
    if (mounted) {
      setState(() => _savedSalePrices = nextMap);
    }
    try {
      final userId = _client.auth.currentUser?.id;
      await _client.from('renma_pharmacy_package_prices').upsert(
        <String, dynamic>{
          'pharmacy_id': pharmacyId,
          'package_id': line.item.packageId,
          'selling_price_minor': newSalePrice,
          if (userId != null) 'updated_by': userId,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'pharmacy_id,package_id',
      );
      RenmaPricingSync.notifyUpdated();
    } catch (_) {}
  }


  String _supplierNameById(String? id) {
    if (id == null || id.isEmpty) return '';
    for (final s in _suppliers) {
      if (s.id == id) return s.name;
    }
    return '';
  }

  void _syncSupplierFields(_SupplierRow? supplier) {
    if (supplier == null) return;
    _companyName.text = supplier.name;
    if ((supplier.contactName ?? '').trim().isNotEmpty) {
      _companySeller.text = supplier.contactName!.trim();
    }
    if ((supplier.phone ?? '').trim().isNotEmpty) {
      _companyPhone.text = supplier.phone!.trim();
    }
    if ((supplier.address ?? '').trim().isNotEmpty) {
      _companyLocation.text = supplier.address!.trim();
    }
  }

  Future<void> _loadSavedReceipts({bool silent = false}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _loadingReceipts) return;
    if (!silent && mounted) {
      setState(() => _loadingReceipts = true);
    } else {
      _loadingReceipts = true;
    }

    try {
      final purchasesRaw = await _client
          .from('renma_pharmacy_purchases')
          .select(
            'id, invoice_number, supplier_id, total_base_minor, paid_base_minor, created_at',
          )
          .eq('pharmacy_id', pharmacyId)
          .order('created_at', ascending: false)
          .limit(60);

      final purchaseRows = _mapRows(purchasesRaw);
      final purchaseIds = purchaseRows
          .map((r) => (r['id'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);

      final itemsByPurchase = <String, List<_SavedPurchaseReceiptItem>>{};
      if (purchaseIds.isNotEmpty) {
        try {
          final itemsRaw = await _client
              .from('renma_pharmacy_purchase_items')
              .select(
                'purchase_id, package_id, batch_number, expiry_date, package_count, line_total_minor',
              )
              .eq('pharmacy_id', pharmacyId)
              .inFilter('purchase_id', purchaseIds);

          final pkgById = <String, _PurchaseCatalogRow>{
            for (final c in _catalog) c.packageId: c,
          };

          for (final row in _mapRows(itemsRaw)) {
            final pid = (row['purchase_id'] ?? '').toString();
            final pkgId = (row['package_id'] ?? '').toString();
            final qty = max(1, _asInt(row['package_count']));
            final total = _asInt(row['line_total_minor']);
            final unitCost = (total / qty).round();
            final cat = pkgById[pkgId];
            itemsByPurchase.putIfAbsent(pid, () => <_SavedPurchaseReceiptItem>[]).add(
              _SavedPurchaseReceiptItem(
                packageId: pkgId,
                tradeName: cat?.tradeName ?? pkgId,
                packageName: cat?.packageName ?? '',
                quantity: qty,
                unitCostMinor: unitCost,
                lineTotalMinor: total,
                batchNumber: (row['batch_number'] ?? '').toString(),
                expiryDate: (row['expiry_date'] ?? '').toString(),
              ),
            );
          }
        } catch (_) {}
      }

      // Extract buyer & driver names from staff activity logs notes if available
      final metaByInvoice = <String, Map<String, String>>{};
      try {
        final logsRaw = await _client
            .from('renma_pharmacy_staff_activity_logs')
            .select('reference_no, notes')
            .eq('pharmacy_id', pharmacyId)
            .eq('action_type', 'purchase')
            .limit(100);
        for (final row in _mapRows(logsRaw)) {
          final ref = (row['reference_no'] ?? '').toString().trim();
          final notes = (row['notes'] ?? '').toString();
          if (ref.isEmpty) continue;
          final parsed = <String, String>{};
          for (final part in notes.split('•')) {
            final p = part.trim();
            if (p.startsWith('Buyer:')) {
              parsed['buyer'] = p.substring(6).trim();
            } else if (p.startsWith('Driver:')) {
              parsed['driver'] = p.substring(7).trim();
            } else if (p.startsWith('Company:')) {
              parsed['company'] = p.substring(8).trim();
            } else if (p.startsWith('CompSeller:')) {
              parsed['compSeller'] = p.substring(11).trim();
            } else if (p.startsWith('Phone:')) {
              parsed['phone'] = p.substring(6).trim();
            } else if (p.startsWith('Loc:')) {
              parsed['loc'] = p.substring(4).trim();
            }
          }
          if (parsed.isNotEmpty) {
            metaByInvoice.putIfAbsent(ref.toLowerCase(), () => parsed);
          }
        }
      } catch (_) {}

      final loaded = <_SavedPurchaseReceipt>[];
      for (final row in purchaseRows) {
        final pid = (row['id'] ?? '').toString();
        final inv = (row['invoice_number'] ?? '').toString().trim();
        final supId = row['supplier_id']?.toString();
        final meta = metaByInvoice[inv.toLowerCase()] ?? const <String, String>{};
        final company = meta['company'] ?? _supplierNameById(supId);
        final items = itemsByPurchase[pid] ?? const <_SavedPurchaseReceiptItem>[];
        final total = _asInt(row['total_base_minor']);
        final paid = _asInt(row['paid_base_minor']);
        final createdAt =
            DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal() ??
                DateTime.now();

        loaded.add(
          _SavedPurchaseReceipt(
            purchaseId: pid,
            invoiceNumber: inv,
            pharmacyName: _activeContext?.pharmacyName ?? '',
            supplierId: supId,
            companyName: company,
            companySeller: meta['compSeller'] ?? '',
            companyPhone: meta['phone'] ?? '',
            companyLocation: meta['loc'] ?? '',
            buyerName: meta['buyer'] ?? '',
            driverName: meta['driver'] ?? '',
            totalMinor: total,
            paidMinor: paid,
            createdAt: createdAt,
            items: items,
          ),
        );
      }

      // Preserve any locally-recorded receipts not yet returned from server
      final seenInvoices = loaded.map((e) => e.invoiceNumber.toLowerCase()).toSet();
      for (final existing in _savedReceipts) {
        if (!seenInvoices.contains(existing.invoiceNumber.toLowerCase())) {
          loaded.insert(0, existing);
        }
      }

      if (!mounted) return;
      setState(() {
        _savedReceipts = loaded;
        _loadingReceipts = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingReceipts = false);
    }
  }

  void _loadReceiptForEdit(_SavedPurchaseReceipt receipt) {
    final lang = _readLang();
    _clearCart();

    final pkgById = <String, _PurchaseCatalogRow>{
      for (final c in _catalog) c.packageId: c,
    };

    for (final it in receipt.items) {
      final cat = pkgById[it.packageId] ??
          _PurchaseCatalogRow(
            packageId: it.packageId,
            medicineId: '',
            tradeName: it.tradeName,
            genericName: null,
            strength: null,
            packageName: it.packageName,
            unitsPerPackage: 1,
            barcode: null,
          );
      final line = _PurchaseLine(
        item: cat,
        initialBuyPrice: it.unitCostMinor,
        initialSalePrice: _savedSalePrices[cat.packageId] ?? 0,
      );
      line.setQuantity(it.quantity);
      if (it.batchNumber.isNotEmpty) {
        line.batchController.text = it.batchNumber;
      }
      if (it.expiryDate.isNotEmpty) {
        line.expiryController.text = it.expiryDate;
      }
      line.quantityController.addListener(_refreshTotals);
      line.costController.addListener(_refreshTotals);
      line.salePriceController.addListener(_refreshTotals);
      line.batchController.addListener(_refreshTotals);
      line.expiryController.addListener(_refreshTotals);
      _cart.add(line);
    }

    _invoice.text = receipt.invoiceNumber;
    _buyerName.text = receipt.buyerName;
    _driverName.text = receipt.driverName;
    _companyName.text = receipt.companyName;
    _companySeller.text = receipt.companySeller;
    _companyPhone.text = receipt.companyPhone;
    _companyLocation.text = receipt.companyLocation;
    _manualTotalOverride = receipt.totalMinor;
    _paid.text = '${receipt.paidMinor}';
    _syncMoneyControllers(skipPaid: true);

    setState(() {
      if (receipt.supplierId != null &&
          _suppliers.any((s) => s.id == receipt.supplierId)) {
        _supplierId = receipt.supplierId;
      }
      _purchaseSaved = false;
      _lastPurchaseId = null;
      _editingReceiptInvoice = receipt.invoiceNumber;
      _error = null;
    });

    _showMessage(
      _tr(
        lang,
        'وەسڵی #${receipt.invoiceNumber} هێنرایە سەر شاشە بۆ دەستکاریکردن.',
        'تم تحميل الفاتورة #${receipt.invoiceNumber} للتعديل.',
        'Loaded receipt #${receipt.invoiceNumber} for editing.',
      ),
    );
  }

  Future<void> _showSavedReceiptDetails(_SavedPurchaseReceipt receipt) async {
    final lang = _readLang();
    final due = max(0, receipt.totalMinor - receipt.paidMinor);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.receipt_long_rounded, color: _navy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_tr(lang, 'پلیتی کڕین', 'فاتورة شراء', 'Purchase Ticket')} #${receipt.invoiceNumber}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Column(
                    children: <Widget>[
                      Text(
                        receipt.pharmacyName.isEmpty
                            ? (_activeContext?.pharmacyName ?? 'RENMA Pharmacy')
                            : receipt.pharmacyName,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_tr(lang, 'ژمارەی پسوڵە', 'رقم الفاتورة', 'Invoice')}: #${receipt.invoiceNumber}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _formatDateTime(receipt.createdAt),
                        style: const TextStyle(color: _muted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 16),
                if (receipt.buyerName.isNotEmpty)
                  _summaryLine(
                    _tr(lang, 'ناوی کڕیار', 'اسم المشتري', 'Buyer Name'),
                    receipt.buyerName,
                  ),
                if (receipt.driverName.isNotEmpty)
                  _summaryLine(
                    _tr(lang, 'ناوی شۆفێری گواستنەوە', 'اسم سائق النقل', 'Delivery Driver'),
                    receipt.driverName,
                  ),
                if (receipt.companyName.isNotEmpty)
                  _summaryLine(
                    _tr(lang, 'کۆمپانیای کڕین', 'شركة الشراء', 'Company'),
                    receipt.companyName,
                  ),
                const Divider(height: 16),
                ...receipt.items.asMap().entries.map((entry) {
                  final i = entry.key + 1;
                  final it = entry.value;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          flex: 5,
                          child: Text(
                            '$i. ${it.tradeName}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            '${it.quantity}×${_formatNumber(it.unitCostMinor)}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            _money(it.lineTotalMinor),
                            textAlign: TextAlign.end,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: _blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 16),
                _summaryLine(
                  _tr(lang, 'کۆی گشتی پارە', 'إجمالي المبلغ', 'Total Amount'),
                  _money(receipt.totalMinor),
                  emphasized: true,
                ),
                const SizedBox(height: 4),
                _summaryLine(
                  _tr(lang, 'پارەی دراو', 'المبلغ المدفوع', 'Paid Amount'),
                  _money(receipt.paidMinor),
                  valueColor: _green,
                ),
                const SizedBox(height: 4),
                _summaryLine(
                  _tr(lang, 'پارەی ماوە بە قەرز', 'المتبقي بالآجل', 'Remaining Credit'),
                  _money(due),
                  valueColor: due > 0 ? _orange : _green,
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(_tr(lang, 'داخستن', 'إغلاق', 'Close')),
          ),
          OutlinedButton.icon(
            onPressed: () => _printSavedPurchaseReceipt(receipt),
            icon: const Icon(Icons.print_rounded, size: 17),
            label: Text(
              '${_tr(lang, 'پرێنت', 'طباعة', 'Print')} (${_paperWidth.label})',
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _navy),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _loadReceiptForEdit(receipt);
            },
            icon: const Icon(Icons.edit_rounded, size: 17),
            label: Text(_tr(lang, 'دەستکاری وەسڵ', 'تعديل الفاتورة', 'Edit Receipt')),
          ),
        ],
      ),
    );
  }

  Future<dynamic> _safeStockCatalog(String pharmacyId) async {
    try {
      return await _client.rpc(
        'renma_pharmacy_pos_catalog_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_search': null,
          'p_limit': 200,
          'p_offset': 0,
        },
      );
    } catch (_) {
      return const <dynamic>[];
    }
  }

  Future<void> _loadCatalog({bool silent = false}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _loadingCatalog) return;
    _loadingCatalog = true;

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _client
            .from('renma_pharmacy_medicine_packages')
            .select('id,medicine_id,package_name,units_per_package,barcode')
            .eq('pharmacy_id', pharmacyId)
            .eq('is_active', true)
            .order('package_name'),
        _client
            .from('renma_pharmacy_medicines')
            .select('id,trade_name,generic_name,strength,dosage_form')
            .eq('pharmacy_id', pharmacyId)
            .eq('is_active', true)
            .order('trade_name'),
        _safeStockCatalog(pharmacyId),
      ]);

      final packageRaw = results[0];
      final medicineRaw = results[1];
      final stockRaw = results[2];

      final stockByPackage = <String, int>{};
      for (final row in _mapRows(stockRaw)) {
        final pkgId = (row['package_id'] ?? '').toString().trim();
        if (pkgId.isNotEmpty) {
          stockByPackage[pkgId] = _asInt(row['available_packages']);
        }
      }

      final medicines = <String, Map<String, dynamic>>{};
      for (final row in _mapRows(medicineRaw)) {
        medicines[(row['id'] ?? '').toString()] = row;
      }

      final rows = <_PurchaseCatalogRow>[];
      for (final package in _mapRows(packageRaw)) {
        final medicineId = (package['medicine_id'] ?? '').toString();
        final medicine = medicines[medicineId];
        if (medicine == null) continue;
        final pkgId = (package['id'] ?? '').toString();
        rows.add(
          _PurchaseCatalogRow.fromMaps(
            package,
            medicine,
            availablePackages: stockByPackage[pkgId] ?? 0,
          ),
        );
      }

      if (!mounted) return;
      if (_cart.isNotEmpty) {
        final byPkg = <String, _PurchaseCatalogRow>{
          for (final r in rows) r.packageId: r,
        };
        for (final line in _cart) {
          final fresh = byPkg[line.item.packageId];
          if (fresh != null) {
            line.item = fresh;
          }
        }
      }
      setState(() => _catalog = rows);
    } catch (error) {
      if (!mounted) return;
      if (!silent) {
        final lang = _readLang();
        setState(
          () => _error =
              '${_tr(lang, 'نەتوانرا کاتەلۆگی کڕین بخوێندرێتەوە', 'تعذر تحميل كتالوج المشتريات', 'Could not load purchase catalog')}: $error',
        );
      }
    } finally {
      _loadingCatalog = false;
    }
  }

  Future<void> _loadSuppliers() async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    try {
      List<_SupplierRow> rows;
      try {
        final raw = await _client
            .from('renma_pharmacy_suppliers')
            .select('id,name,contact_name,phone,address')
            .eq('pharmacy_id', pharmacyId)
            .order('name');
        rows = _mapRows(raw).map(_SupplierRow.fromMap).toList();
      } catch (_) {
        final raw = await _client.rpc(
          'renma_pharmacy_supplier_balances_v1',
          params: <String, dynamic>{'p_pharmacy_id': pharmacyId},
        );
        rows = _mapRows(raw)
            .map(
              (row) => _SupplierRow(
                id: (row['supplier_id'] ?? '').toString(),
                name: (row['supplier_name'] ?? '').toString(),
              ),
            )
            .where((row) => row.id.isNotEmpty)
            .toList();
      }
      if (!mounted) return;
      setState(() {
        _suppliers = rows;
        if (_supplierId == null && rows.isNotEmpty) {
          _supplierId = rows.first.id;
          _syncSupplierFields(rows.first);
        }
      });
    } catch (error) {
      if (!mounted) return;
      final lang = _readLang();
      setState(
        () => _error =
            '${_tr(lang, 'نەتوانرا لیستی دابینکەر بخوێندرێتەوە', 'تعذر تحميل قائمة الموردين', 'Could not load suppliers list')}: $error',
      );
    }
  }

  Future<void> _selectPharmacy(String? pharmacyId) async {
    if (pharmacyId == null || pharmacyId == _pharmacyId) return;
    final accounts = _contextRows
        .where(
          (row) => row.pharmacyId == pharmacyId && row.paymentAccountId != null,
        )
        .toList();

    _clearCart();
    setState(() {
      _pharmacyId = pharmacyId;
      _paymentAccountId =
          accounts.isEmpty ? null : accounts.first.paymentAccountId;
      _supplierId = null;
      _catalog = const <_PurchaseCatalogRow>[];
      _suppliers = const <_SupplierRow>[];
      _savedSalePrices = const <String, int>{};
      _savedBuyPrices = const <String, int>{};
      _savedReceipts = const <_SavedPurchaseReceipt>[];
      _editingReceiptInvoice = null;
      _manualTotalOverride = null;
      _buyerName.clear();
      _driverName.clear();
      _companyName.clear();
      _companySeller.clear();
      _companyPhone.clear();
      _companyLocation.clear();
      _purchasePriceCtrl.text = '0';
      _purchasePriceUsdCtrl.text = '0';
      _paid.text = '0';
      _paidUsdCtrl.text = '0';
      _dueCtrl.text = '0';
      _grandTotalCtrl.text = '0';
      _error = null;
      _resetInvoiceNumber();
    });

    await Future.wait(<Future<void>>[
      _loadCatalog(),
      _loadSuppliers(),
      _loadSavedSalePrices(silent: true),
      _loadSavedReceipts(silent: true),
    ]);
  }

  List<_PurchaseCatalogRow> get _visibleCatalog {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return _catalog;
    return _catalog.where((item) {
      return '${item.tradeName} ${item.genericName ?? ''} ${item.strength ?? ''} '
              '${item.packageName} ${item.barcode ?? ''}'
          .toLowerCase()
          .contains(q);
    }).toList(growable: false);
  }

  Future<void> _scanBarcode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    _PurchaseCatalogRow? found;
    for (final item in _catalog) {
      if ((item.barcode ?? '').trim() == code) {
        found = item;
        break;
      }
    }

    if (found == null) {
      final lang = _readLang();
      final create = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tr(lang, 'بارکۆدی نوێ', 'باركود جديد', 'New Barcode')),
          content: Text(
            _tr(
              lang,
              'بارکۆدی «$code» لە RENMA تۆمار نەکراوە. '
                  'دەتەوێت دەرمان/پاکەتێکی نوێ دروست بکەیت؟ '
                  'بارکۆدەکە خۆکار پێش‌پڕ دەکرێت.',
              'الباركود «$code» غير مسجل في RENMA. '
                  'هل تريد إنشاء دواء/علبة جديدة؟ '
                  'سيتم تعبئة الباركود تلقائياً.',
              'Barcode "$code" is not registered in RENMA. '
                  'Would you like to create a new medicine/package? '
                  'The barcode will be pre-filled automatically.',
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr(lang, 'نەخێر', 'لا', 'No')),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              icon: const Icon(Icons.medication_outlined),
              label: Text(
                _tr(lang, 'دەرمانی نوێ', 'دواء جديد', 'New Medicine'),
              ),
            ),
          ],
        ),
      );

      if (create == true && mounted) {
        await _createMedicinePackage();
      }
      return;
    }

    _addLine(found);
    _barcode.clear();
    if (mounted) FocusScope.of(context).requestFocus(_barcodeFocus);
  }

  void _addLine(_PurchaseCatalogRow item) {
    final lang = _readLang();
    if (_purchaseSaved) {
      _showMessage(
        _tr(
          lang,
          'ئەم کڕینە خەزن کراوە. یەکەم «کڕینی نوێ» بکە.',
          'تم حفظ هذه المشتريات. اضغط «شراء جديد» أولاً.',
          'This purchase is saved. Start a "New Purchase" first.',
        ),
      );
      return;
    }
    for (final line in _cart) {
      if (line.item.packageId == item.packageId) {
        line.setQuantity(line.quantity + 1);
        setState(() {});
        return;
      }
    }

    final initialSale = _savedSalePrices[item.packageId] ?? 0;
    final initialBuy = _savedBuyPrices[item.packageId] ?? 0;
    final line = _PurchaseLine(
      item: item,
      initialBuyPrice: initialBuy,
      initialSalePrice: initialSale,
    );
    line.quantityController.addListener(_refreshTotals);
    line.costController.addListener(_refreshTotals);
    line.salePriceController.addListener(_refreshTotals);
    line.batchController.addListener(_refreshTotals);
    line.expiryController.addListener(_refreshTotals);
    _manualTotalOverride = null;
    setState(() => _cart.add(line));
    _syncMoneyControllers();
  }

  Future<void> _pickExpiryDate(_PurchaseLine line) async {
    if (_submitting || _purchaseSaved) return;
    final today = _todayOnly;
    final tomorrow = today.add(const Duration(days: 1));
    final maxDate = DateTime(today.year + 15, 12, 31);
    final parsed = _parseStrictDate(line.expiryDate);
    final initial = (parsed != null &&
            !parsed.isBefore(tomorrow) &&
            !parsed.isAfter(maxDate))
        ? parsed
        : DateTime(today.year + 1, today.month, today.day);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: tomorrow,
      lastDate: maxDate,
    );
    if (picked == null || !mounted) return;
    line.expiryController.text = _formatDate(picked);
    setState(() {});
  }

  void _refreshTotals() {
    if (_syncingMoneyFields) return;
    _manualTotalOverride = null;
    _syncMoneyControllers();
    if (mounted) setState(() {});
  }

  void _removeLine(_PurchaseLine line) {
    setState(() => _cart.remove(line));
    line.dispose();
    _manualTotalOverride = null;
    _syncMoneyControllers();
  }

  void _clearCart() {
    for (final line in _cart) {
      line.dispose();
    }
    _cart.clear();
  }

  void _startNewPurchase() {
    _clearCart();
    _search.clear();
    _barcode.clear();
    _manualTotalOverride = null;
    _buyerName.clear();
    _driverName.clear();
    _companyName.clear();
    _companySeller.clear();
    _companyPhone.clear();
    _companyLocation.clear();
    _purchasePriceCtrl.text = '0';
    _purchasePriceUsdCtrl.text = '0';
    _paid.text = '0';
    _paidUsdCtrl.text = '0';
    _dueCtrl.text = '0';
    _grandTotalCtrl.text = '0';
    _resetInvoiceNumber();
    setState(() {
      _purchaseSaved = false;
      _lastPurchaseId = null;
      _editingReceiptInvoice = null;
      _error = null;
    });
    if (mounted) {
      FocusScope.of(context).requestFocus(_barcodeFocus);
    }
  }

  Future<void> _createMedicinePackage() async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) {
      _showMessage(
        _tr(
          lang,
          'دەرمانخانە دیاری نەکراوە.',
          'لم يتم تحديد الصيدلية.',
          'No pharmacy selected.',
        ),
      );
      return;
    }

    final tradeName = TextEditingController();
    final genericName = TextEditingController();
    final strength = TextEditingController();
    final dosageForm = TextEditingController(text: 'tablet');
    final baseUnit = TextEditingController(text: 'tablet');
    final prescriptionStatus = TextEditingController(text: 'unknown');
    final packageName = TextEditingController(text: 'box');
    final unitsPerPackage = TextEditingController(text: '1');
    final barcode = TextEditingController(text: _barcode.text.trim());

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _tr(
            lang,
            'دەرمانی نوێ / پاکەتی نوێ',
            'دواء جديد / علبة جديدة',
            'New Medicine / Package',
          ),
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: tradeName,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: _tr(
                      lang,
                      'ناوی بازرگانی *',
                      'الاسم التجاري *',
                      'Trade Name *',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: genericName,
                  decoration: InputDecoration(
                    labelText: _tr(
                      lang,
                      'ناوی زانستی',
                      'الاسم العلمي',
                      'Generic Name',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: strength,
                  decoration: InputDecoration(
                    labelText: _tr(
                      lang,
                      'هێز / Strength — نموونە 500 mg',
                      'التركيز / Strength — مثال 500 mg',
                      'Strength — e.g. 500 mg',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: dosageForm,
                        decoration: InputDecoration(
                          labelText: _tr(
                            lang,
                            'شێوەی دەرمان (Dosage form)',
                            'الشكل الصيدلاني',
                            'Dosage Form',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: baseUnit,
                        decoration: InputDecoration(
                          labelText: _tr(
                            lang,
                            'یەکەی بنەڕەتی (Base unit)',
                            'الوحدة الأساسية',
                            'Base Unit',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: packageName,
                  decoration: InputDecoration(
                    labelText: _tr(
                      lang,
                      'ناوی پاکەت *',
                      'اسم العلبة *',
                      'Package Name *',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: unitsPerPackage,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _tr(
                            lang,
                            'ژمارەی دانە لە پاکەت *',
                            'عدد الوحدات بالعلبة *',
                            'Units per Package *',
                          ),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: barcode,
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'بارکۆد', 'الباركود', 'Barcode'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: prescriptionStatus,
                  decoration: InputDecoration(
                    labelText: _tr(
                      lang,
                      'دۆخی ڕەچەتە (Prescription status)',
                      'حالة الوصفة الطبية',
                      'Prescription Status',
                    ),
                    helperText: _tr(
                      lang,
                      'دەتوانیت وەک unknown بهێڵیتەوە ئەگەر نەزانراو بێت.',
                      'يمكنك تركه unknown إذا لم يكن محدداً.',
                      'You can leave it as unknown if unspecified.',
                    ),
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
              final units = int.tryParse(unitsPerPackage.text.trim());
              if (tradeName.text.trim().isEmpty ||
                  packageName.text.trim().isEmpty ||
                  dosageForm.text.trim().isEmpty ||
                  baseUnit.text.trim().isEmpty ||
                  prescriptionStatus.text.trim().isEmpty ||
                  units == null ||
                  units <= 0) {
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            icon: const Icon(Icons.medication_outlined),
            label: Text(_tr(lang, 'دروستکردن', 'إنشاء', 'Create')),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) {
      _disposeDialogControllersLater(<TextEditingController>[
        tradeName,
        genericName,
        strength,
        dosageForm,
        baseUnit,
        prescriptionStatus,
        packageName,
        unitsPerPackage,
        barcode,
      ]);
      return;
    }

    try {
      setState(() => _loading = true);

      final raw = await _client.rpc(
        'renma_pharmacy_create_medicine_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_trade_name': tradeName.text.trim(),
          'p_generic_name':
              genericName.text.trim().isEmpty ? null : genericName.text.trim(),
          'p_strength':
              strength.text.trim().isEmpty ? null : strength.text.trim(),
          'p_dosage_form': dosageForm.text.trim(),
          'p_base_unit': baseUnit.text.trim(),
          'p_prescription_status': prescriptionStatus.text.trim(),
          'p_package_name': packageName.text.trim(),
          'p_units_per_package': int.parse(unitsPerPackage.text.trim()),
          'p_barcode': barcode.text.trim().isEmpty ? null : barcode.text.trim(),
          'p_request_key': _uuidV4(),
        },
      );

      final medicineId = raw?.toString().trim() ?? '';
      if (medicineId.isEmpty) {
        throw StateError('Medicine RPC returned an empty id.');
      }

      await _loadCatalog();

      _PurchaseCatalogRow? created;
      for (final item in _catalog) {
        if (item.medicineId == medicineId) {
          if (barcode.text.trim().isEmpty ||
              (item.barcode ?? '').trim() == barcode.text.trim()) {
            created = item;
            break;
          }
        }
      }

      if (!mounted) return;
      final currentLang = _readLang();

      _barcode.clear();

      if (created != null) {
        _addLine(created);
        _showMessage(
          _tr(
            currentLang,
            'دەرمان و پاکەت دروست کرا و زیادکرا بۆ لیستی داخڵکردن.',
            'تم إنشاء الدواء والعلبة وإضافتهما إلى قائمة الإدخال.',
            'Medicine and package created and added to purchase list.',
          ),
        );
      } else {
        _showMessage(
          _tr(
            currentLang,
            'دەرمان دروست کرا. کاتەلۆگ نوێکرایەوە؛ دەرمانەکە هەڵبژێرە.',
            'تم إنشاء الدواء وتحديث الكتالوج؛ يرجى اختياره.',
            'Medicine created and catalog refreshed; please select it.',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'دەرمانی نوێ دروست نەکرا', 'تعذر إنشاء الدواء الجديد', 'Could not create new medicine')}: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
      _disposeDialogControllersLater(<TextEditingController>[
        tradeName,
        genericName,
        strength,
        dosageForm,
        baseUnit,
        prescriptionStatus,
        packageName,
        unitsPerPackage,
        barcode,
      ]);
    }
  }

  Future<void> _createSupplier() async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    final name = TextEditingController();
    final contact = TextEditingController();
    final phone = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          _tr(lang, 'دابینکەری نوێ', 'مورد جديد', 'New Supplier'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: _tr(
                  lang,
                  'ناوی دابینکەر',
                  'اسم المورد',
                  'Supplier Name',
                ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: contact,
              decoration: InputDecoration(
                labelText: _tr(
                  lang,
                  'ناوی کەسی پەیوەندی (ئارەزوومەندانە)',
                  'اسم جهة الاتصال (اختياري)',
                  'Contact Person (optional)',
                ),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              decoration: InputDecoration(
                labelText: _tr(
                  lang,
                  'تەلەفۆن (ئارەزوومەندانە)',
                  'الهاتف (اختياري)',
                  'Phone (optional)',
                ),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(_tr(lang, 'دروستکردن', 'إنشاء', 'Create')),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) {
      _disposeDialogControllersLater(<TextEditingController>[
        name,
        contact,
        phone,
      ]);
      return;
    }

    try {
      final raw = await _client.rpc(
        'renma_pharmacy_create_supplier_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_name': name.text.trim(),
          'p_contact_name':
              contact.text.trim().isEmpty ? null : contact.text.trim(),
          'p_phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
          'p_email': null,
          'p_address': null,
          'p_notes': null,
          'p_request_key': _uuidV4(),
        },
      );
      final id = raw?.toString().trim();
      await _loadSuppliers();
      if (id != null && id.isNotEmpty && mounted) {
        setState(() => _supplierId = id);
      }
    } catch (error) {
      if (mounted) {
        final currentLang = _readLang();
        setState(
          () => _error =
              '${_tr(currentLang, 'دابینکەر دروست نەکرا', 'تعذر إنشاء المورد', 'Could not create supplier')}: $error',
        );
      }
    } finally {
      _disposeDialogControllersLater(<TextEditingController>[
        name,
        contact,
        phone,
      ]);
    }
  }

  bool _validate(RenmaAppLanguage lang) {
    if (_pharmacyId == null) {
      _showMessage(
        _tr(
          lang,
          'دەرمانخانە دیاری نەکراوە.',
          'لم يتم تحديد الصيدلية.',
          'No pharmacy selected.',
        ),
      );
      return false;
    }
    if (_supplierId == null) {
      _showMessage(
        _tr(
          lang,
          'دابینکەر هەڵبژێرە یان دابینکەری نوێ دروست بکە.',
          'اختر مورداً أو أنشئ مورداً جديداً.',
          'Select a supplier or create a new one.',
        ),
      );
      return false;
    }
    if (_invoice.text.trim().isEmpty || _invoice.text.trim().length > 128) {
      _showMessage(
        _tr(
          lang,
          'ژمارەی پسوڵە (Invoice) بنووسە (1 تا 128 پیت).',
          'أدخل رقم الفاتورة (1 إلى 128 حرفاً).',
          'Enter an invoice number (1 to 128 characters).',
        ),
      );
      return false;
    }
    if (_cart.isEmpty) {
      _showMessage(
        _tr(
          lang,
          'لیستی داخڵکردن بەتاڵە.',
          'قائمة الإدخال فارغة.',
          'Purchase list is empty.',
        ),
      );
      return false;
    }
    if (_paidMinor > _totalMinor) {
      _showMessage(
        _tr(
          lang,
          'پارەی دراو ناتوانێت لە کۆی پسوڵە زیاتر بێت.',
          'لا يمكن أن يتجاوز المبلغ المدفوع إجمالي الفاتورة.',
          'Paid amount cannot exceed invoice total.',
        ),
      );
      return false;
    }
    if (_paidMinor > 0 && _paymentAccountId == null) {
      _showMessage(
        _tr(
          lang,
          'بۆ پارەدان هەژماری کاش/بانک هەڵبژێرە.',
          'اختر حساب النقد/البنك للدفع.',
          'Select a cash/bank account for payment.',
        ),
      );
      return false;
    }

    final todayOnly = _todayOnly;
    for (final line in _cart) {
      if (line.quantity <= 0) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: بڕ (quantity) دروست نییە.',
            '${line.item.tradeName}: الكمية غير صحيحة.',
            '${line.item.tradeName}: invalid quantity.',
          ),
        );
        return false;
      }
      if (line.unitCostMinor <= 0) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: نرخی کڕین بنووسە.',
            '${line.item.tradeName}: أدخل سعر الشراء.',
            '${line.item.tradeName}: enter purchase cost.',
          ),
        );
        return false;
      }
      if (line.batchNumber.isEmpty) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: ژمارەی باچ (Batch) بنووسە.',
            '${line.item.tradeName}: أدخل رقم التشغيلة (Batch).',
            '${line.item.tradeName}: enter batch number.',
          ),
        );
        return false;
      }
      final expiry = _parseStrictDate(line.expiryDate);
      if (expiry == null || !expiry.isAfter(todayOnly)) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: بەرواری بەسەرچوون دروست بنووسە (داهاتوو، YYYY-MM-DD).',
            '${line.item.tradeName}: أدخل تاريخ صلاحية مستقبلي صحيح (YYYY-MM-DD).',
            '${line.item.tradeName}: enter a valid future expiry date (YYYY-MM-DD).',
          ),
        );
        return false;
      }
    }
    return true;
  }


  Future<void> _saveCurrentEdits() async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final supId = _supplierId;
      final compName = _companyName.text.trim();
      final compSeller = _companySeller.text.trim();
      final compPhone = _companyPhone.text.trim();
      final compLoc = _companyLocation.text.trim();

      if (supId != null && supId.isNotEmpty) {
        try {
          await _client
              .from('renma_pharmacy_suppliers')
              .update(<String, dynamic>{
                if (compName.isNotEmpty) 'name': compName,
                'contact_name': compSeller.isEmpty ? null : compSeller,
                'phone': compPhone.isEmpty ? null : compPhone,
                'address': compLoc.isEmpty ? null : compLoc,
              })
              .eq('id', supId)
              .eq('pharmacy_id', pharmacyId);
          await _loadSuppliers();
        } catch (_) {}
      }

      final targetPurchaseId = _lastPurchaseId ??
          _savedReceipts
              .where((r) =>
                  r.invoiceNumber.toLowerCase() ==
                  (_editingReceiptInvoice ?? _invoice.text.trim())
                      .toLowerCase())
              .map((r) => r.purchaseId)
              .firstOrNull;

      final invoiceNo = _invoice.text.trim();
      final buyerText = _buyerName.text.trim();
      final driverText = _driverName.text.trim();
      final total = _totalMinor;
      final paid = _paidMinor;

      if (targetPurchaseId != null && targetPurchaseId.isNotEmpty) {
        try {
          await _client
              .from('renma_pharmacy_purchases')
              .update(<String, dynamic>{
                if (invoiceNo.isNotEmpty) 'invoice_number': invoiceNo,
                if (supId != null && supId.isNotEmpty) 'supplier_id': supId,
                'total_base_minor': total,
                'paid_base_minor': paid,
              })
              .eq('id', targetPurchaseId)
              .eq('pharmacy_id', pharmacyId);
        } catch (_) {}
      }

      final updatedReceipt = _SavedPurchaseReceipt(
        purchaseId: targetPurchaseId ?? '',
        invoiceNumber: invoiceNo,
        pharmacyName: _activeContext?.pharmacyName ?? '',
        supplierId: supId,
        companyName: compName,
        companySeller: compSeller,
        companyPhone: compPhone,
        companyLocation: compLoc,
        buyerName: buyerText,
        driverName: driverText,
        totalMinor: total,
        paidMinor: paid,
        createdAt: DateTime.now(),
        items: _cart
            .map(
              (l) => _SavedPurchaseReceiptItem(
                packageId: l.item.packageId,
                tradeName: l.item.tradeName,
                packageName: l.item.packageName,
                quantity: l.quantity,
                unitCostMinor: l.unitCostMinor,
                lineTotalMinor: l.lineTotalMinor,
                batchNumber: l.batchNumber,
                expiryDate: l.expiryDate,
              ),
            )
            .toList(growable: false),
      );

      final updatedList = <_SavedPurchaseReceipt>[
        updatedReceipt,
        ..._savedReceipts.where(
          (r) =>
              r.invoiceNumber.toLowerCase() != invoiceNo.toLowerCase() &&
              (_editingReceiptInvoice == null ||
                  r.invoiceNumber.toLowerCase() !=
                      _editingReceiptInvoice!.toLowerCase()),
        ),
      ];

      RenmaReceiptsArchiveStore.recordPurchase(
        RenmaArchivePurchaseEntry(
          invoiceNumber: updatedReceipt.invoiceNumber,
          pharmacyName: updatedReceipt.pharmacyName,
          companyName: updatedReceipt.companyName,
          buyerName: updatedReceipt.buyerName,
          driverName: updatedReceipt.driverName,
          totalMinor: updatedReceipt.totalMinor,
          paidMinor: updatedReceipt.paidMinor,
          currency: _currency,
          createdAt: updatedReceipt.createdAt,
          editedBy: _activeSellerName,
          editedAt: DateTime.now(),
          itemsSummary: updatedReceipt.items
              .map(
                (it) =>
                    '${it.tradeName} (${it.quantity} × ${_formatNumber(it.unitCostMinor)}) = ${_money(it.lineTotalMinor)}',
              )
              .toList(growable: false),
        ),
      );

      if (!mounted) return;
      setState(() {
        _savedReceipts = updatedList;
        _editingReceiptInvoice = null;
      });

      _showMessage(
        _tr(
          lang,
          'هەموو دەستکارییەکان بە سەرکەوتوویی خەزن کران.',
          'تم حفظ جميع التعديلات بنجاح.',
          'All edits saved successfully.',
        ),
      );
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_tr(lang, 'دەستکاری خەزن نەکرا', 'تعذر حفظ التعديلات', 'Could not save edits')}: $error',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitPurchase() async {
    final lang = _readLang();

    if (_purchaseSaved) {
      _showMessage(
        _tr(
          lang,
          'ئەم کڕینە خەزن کراوە. بۆ مامەڵەی نوێ «کڕینی نوێ» هەڵبژێرە.',
          'تم حفظ هذه المشتريات. اختر «شراء جديد» لعملية جديدة.',
          'This purchase is saved. Choose "New Purchase" for a new entry.',
        ),
      );
      return;
    }
    if (_submitting || !_validate(lang)) return;

    final pharmacyId = _pharmacyId!;
    final supplierId = _supplierId!;
    final paid = _paidMinor;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final items = _cart
          .map(
            (line) => <String, dynamic>{
              'package_id': line.item.packageId,
              'batch_number': line.batchNumber,
              'expiry_date': line.expiryDate,
              'package_count': line.quantity,
              'line_total_minor': line.lineTotalMinor,
            },
          )
          .toList(growable: false);

      final raw = await _client.rpc(
        'renma_pharmacy_record_purchase_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_supplier_id': supplierId,
          'p_invoice_number': _invoice.text.trim(),
          'p_items': items,
          'p_paid_minor': paid,
          'p_payment_account_id': paid > 0 ? _paymentAccountId : null,
          'p_request_key': _uuidV4(),
        },
      );

      final purchaseId = raw?.toString().trim() ?? '';
      if (purchaseId.isEmpty) {
        throw StateError('Purchase RPC returned an empty purchase id.');
      }

      final nextBuyPrices = Map<String, int>.from(_savedBuyPrices);
      for (final line in _cart) {
        if (line.unitCostMinor > 0) {
          nextBuyPrices[line.item.packageId] = line.unitCostMinor;
        }
        if (line.unitSalePriceMinor > 0) {
          await _saveSalePriceForLine(line, line.unitSalePriceMinor);
        }
      }
      _savedBuyPrices = nextBuyPrices;

      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _purchaseSaved = true;
        _lastPurchaseId = purchaseId;
      });

      final supplierName = _companyName.text.trim().isNotEmpty
          ? _companyName.text.trim()
          : _supplierNameById(supplierId);
      final buyerText = _buyerName.text.trim();
      final driverText = _driverName.text.trim();
      final compSellerText = _companySeller.text.trim();
      final compPhoneText = _companyPhone.text.trim();
      final compLocText = _companyLocation.text.trim();
      final invoiceNo = _invoice.text.trim();

      final savedReceipt = _SavedPurchaseReceipt(
        purchaseId: purchaseId,
        invoiceNumber: invoiceNo,
        pharmacyName: _activeContext?.pharmacyName ?? '',
        supplierId: supplierId,
        companyName: supplierName,
        companySeller: compSellerText,
        companyPhone: compPhoneText,
        companyLocation: compLocText,
        buyerName: buyerText,
        driverName: driverText,
        totalMinor: _totalMinor,
        paidMinor: paid,
        createdAt: DateTime.now(),
        items: _cart
            .map(
              (l) => _SavedPurchaseReceiptItem(
                packageId: l.item.packageId,
                tradeName: l.item.tradeName,
                packageName: l.item.packageName,
                quantity: l.quantity,
                unitCostMinor: l.unitCostMinor,
                lineTotalMinor: l.lineTotalMinor,
                batchNumber: l.batchNumber,
                expiryDate: l.expiryDate,
              ),
            )
            .toList(growable: false),
      );

      final updatedArchive = <_SavedPurchaseReceipt>[
        savedReceipt,
        ..._savedReceipts.where(
          (r) => r.invoiceNumber.toLowerCase() != invoiceNo.toLowerCase(),
        ),
      ];
      RenmaReceiptsArchiveStore.recordPurchase(
        RenmaArchivePurchaseEntry(
          invoiceNumber: savedReceipt.invoiceNumber,
          pharmacyName: savedReceipt.pharmacyName,
          companyName: savedReceipt.companyName,
          buyerName: savedReceipt.buyerName,
          driverName: savedReceipt.driverName,
          totalMinor: savedReceipt.totalMinor,
          paidMinor: savedReceipt.paidMinor,
          currency: _currency,
          createdAt: savedReceipt.createdAt,
          itemsSummary: savedReceipt.items
              .map(
                (it) =>
                    '${it.tradeName} (${it.quantity} × ${_formatNumber(it.unitCostMinor)}) = ${_money(it.lineTotalMinor)}',
              )
              .toList(growable: false),
        ),
      );
      setState(() {
        _savedReceipts = updatedArchive;
        _editingReceiptInvoice = null;
      });

      final totalPkgs = _cart.fold<int>(0, (sum, l) => sum + max(0, l.quantity));
      final itemPreview = _cart
          .take(3)
          .map((l) => '${l.item.tradeName} ×${l.quantity}')
          .join('، ');
      final extra = _cart.length > 3 ? ' (+${_cart.length - 3})' : '';
      final noteParts = <String>[
        if (buyerText.isNotEmpty) 'Buyer: $buyerText',
        if (driverText.isNotEmpty) 'Driver: $driverText',
        if (supplierName.isNotEmpty) 'Company: $supplierName',
        if (compSellerText.isNotEmpty) 'CompSeller: $compSellerText',
        if (compPhoneText.isNotEmpty) 'Phone: $compPhoneText',
        if (compLocText.isNotEmpty) 'Loc: $compLocText',
        if (itemPreview.isNotEmpty) '$itemPreview$extra',
        '${_tr(currentLang, 'دراوە', 'مدفوع', 'Paid')}: ${_money(paid)}',
      ].join(' • ');

      await RenmaSellerSession.logActivity(
        client: _client,
        pharmacyId: pharmacyId,
        actorName: buyerText.isNotEmpty ? buyerText : _activeSellerName,
        actorRole: _activeSellerRole,
        actionType: 'purchase',
        referenceNo: invoiceNo,
        amountMinor: _totalMinor,
        discountMinor: 0,
        itemsCount: totalPkgs,
        currencyCode: _currency,
        notes: noteParts,
      );

      // Sync Warehouse (کۆگا), POS, and Dashboard Overview immediately
      widget.onPurchaseCompleted?.call();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Row(
            children: <Widget>[
              const Icon(Icons.check_circle, color: _green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr(
                    currentLang,
                    'کڕین تۆمار کرا و خرایە ناو کۆگا',
                    'تم تسجيل الشراء وإضافته إلى المخزون',
                    'Purchase Saved & Added to Warehouse',
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SelectableText('Purchase ID: $purchaseId'),
              const SizedBox(height: 6),
              Text(
                _tr(
                  currentLang,
                  'هەموو دەرمانەکان ڕاستەوخۆ چوونە ناو بەشی کۆگا و ئامادەن بۆ فرۆشتن لە POS.',
                  'تمت إضافة جميع الأدوية مباشرةً إلى المخزون وهي جاهزة للبيع في POS.',
                  'All received medicines are now live in Warehouse and ready in POS.',
                ),
                style: const TextStyle(color: _muted, fontSize: 12.5),
              ),
            ],
          ),
          actions: <Widget>[
            if (widget.onOpenInventory != null)
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  widget.onOpenInventory?.call();
                },
                icon: const Icon(Icons.warehouse_outlined, size: 17),
                label: Text(_tr(currentLang, 'بینینی کۆگا', 'عرض المخزون', 'Open Warehouse')),
              ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(_tr(currentLang, 'باشە', 'حسناً', 'OK')),
            ),
          ],
        ),
      );
      await _loadCatalog(silent: true);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(
        () => _error =
            '${_tr(currentLang, 'کڕین/داخڵکردن تۆمار نەکرا', 'تعذر تسجيل الشراء/الإدخال', 'Could not record purchase')}: $error',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }


  RenmaThermalReceiptData _buildCurrentPurchaseTicketData(
    RenmaAppLanguage lang,
  ) {
    final pharmacyTitle = _activeContext?.pharmacyName.isNotEmpty == true
        ? _activeContext!.pharmacyName
        : 'RENMA Pharmacy';
    final invNo = _invoice.text.trim().isEmpty ? '—' : _invoice.text.trim();
    final buyer = _buyerName.text.trim();
    final driver = _driverName.text.trim();
    final company = _companyName.text.trim().isNotEmpty
        ? _companyName.text.trim()
        : _supplierNameById(_supplierId);

    final partyParts = <String>[
      if (buyer.isNotEmpty)
        '${_tr(lang, 'کڕیار', 'المشتري', 'Buyer')}: $buyer',
      if (driver.isNotEmpty)
        '${_tr(lang, 'شۆفێر', 'السائق', 'Driver')}: $driver',
      if (company.isNotEmpty)
        '${_tr(lang, 'کۆمپانیا', 'الشركة', 'Company')}: $company',
    ];
    final partySummary = partyParts.isEmpty
        ? _tr(lang, 'پلیتی کڕین', 'فاتورة شراء', 'Purchase Ticket')
        : partyParts.join(' • ');

    final lineItems = _cart
        .map(
          (line) => RenmaReceiptLineItem(
            name: line.item.tradeName,
            packageName: line.item.packageName,
            quantity: max(1, line.quantity),
            unitPriceMinor: line.unitCostMinor,
            lineTotalMinor: line.lineTotalMinor,
          ),
        )
        .toList(growable: false);

    return RenmaThermalReceiptData(
      pharmacyName: pharmacyTitle,
      cashierName: partySummary,
      receiptNumber: invNo,
      dateTime: DateTime.now(),
      currency: _currency,
      items: lineItems,
      grossTotalMinor: _totalMinor,
      discountMinor: 0,
      netTotalMinor: _totalMinor,
      receivedMinor: _paidMinor,
      changeMinor: _dueMinor,
      lang: lang,
      paperWidth: _paperWidth,
      isPreview: false,
    );
  }

  void _printPurchaseTicket(RenmaThermalReceiptData ticket) {
    final lang = _readLang();
    final ok = RenmaReceiptPrinter.printReceipt(ticket);
    if (!ok) {
      Clipboard.setData(
        ClipboardData(
          text: RenmaReceiptPrinter.buildPlainTextTicket(ticket),
        ),
      );
      _showMessage(
        _tr(
          lang,
          'چاپی ڕاستەوخۆی بلیت لەم ئامێرەدا بەردەست نییە — دەقی پلیتی کڕین کۆپی کرا.',
          'الطباعة المباشرة غير متاحة على هذا الجهاز — تم نسخ نص فاتورة الشراء.',
          'Direct thermal printing is unavailable on this platform — purchase ticket copied.',
        ),
      );
    }
  }

  void _printSavedPurchaseReceipt(_SavedPurchaseReceipt receipt) {
    final lang = _readLang();
    final due = max(0, receipt.totalMinor - receipt.paidMinor);
    final partyParts = <String>[
      if (receipt.buyerName.isNotEmpty)
        '${_tr(lang, 'کڕیار', 'المشتري', 'Buyer')}: ${receipt.buyerName}',
      if (receipt.driverName.isNotEmpty)
        '${_tr(lang, 'شۆفێر', 'السائق', 'Driver')}: ${receipt.driverName}',
      if (receipt.companyName.isNotEmpty)
        '${_tr(lang, 'کۆمپانیا', 'الشركة', 'Company')}: ${receipt.companyName}',
    ];
    final ticket = RenmaThermalReceiptData(
      pharmacyName: receipt.pharmacyName.isEmpty
          ? (_activeContext?.pharmacyName ?? 'RENMA Pharmacy')
          : receipt.pharmacyName,
      cashierName: partyParts.isEmpty
          ? _tr(lang, 'پلیتی کڕین', 'فاتورة شراء', 'Purchase Ticket')
          : partyParts.join(' • '),
      receiptNumber: receipt.invoiceNumber,
      dateTime: receipt.createdAt,
      currency: _currency,
      items: receipt.items
          .map(
            (it) => RenmaReceiptLineItem(
              name: it.tradeName,
              packageName: it.packageName,
              quantity: max(1, it.quantity),
              unitPriceMinor: it.unitCostMinor,
              lineTotalMinor: it.lineTotalMinor,
            ),
          )
          .toList(growable: false),
      grossTotalMinor: receipt.totalMinor,
      discountMinor: 0,
      netTotalMinor: receipt.totalMinor,
      receivedMinor: receipt.paidMinor,
      changeMinor: due,
      lang: lang,
      paperWidth: _paperWidth,
      isPreview: false,
    );
    _printPurchaseTicket(ticket);
  }

  Widget _paperSizeSelector() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          label: const Text(
            '80mm',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
          ),
          selected: _paperWidth == RenmaThermalPaperWidth.mm80,
          onSelected: (_) =>
              setState(() => _paperWidth = RenmaThermalPaperWidth.mm80),
        ),
        const SizedBox(width: 6),
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          label: const Text(
            '58mm',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
          ),
          selected: _paperWidth == RenmaThermalPaperWidth.mm58,
          onSelected: (_) =>
              setState(() => _paperWidth = RenmaThermalPaperWidth.mm58),
        ),
      ],
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);
    final activeContext = _activeContext;
    final visible = _visibleCatalog;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _card(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 10,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.local_shipping_outlined, color: _blue),
                    const SizedBox(width: 8),
                    Text(
                      _tr(
                        lang,
                        'کڕین و داخڵکردن — بارکۆد + ژمارەی دەستی',
                        'المشتريات والإدخال — باركود + كمية يدوية',
                        'Purchases & Receiving — Barcode + Manual Qty',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: _greenSoft,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'LIVE PURCHASE',
                    style:
                        TextStyle(color: _green, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...<Widget>[
            _errorBanner(_error!),
            const SizedBox(height: 12),
          ],
          if (_purchaseSaved) ...<Widget>[
            _savedPurchaseBanner(lang),
            const SizedBox(height: 12),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 1100;
              final form = _purchaseForm(lang, activeContext);
              final work = _purchaseWorkspace(lang, visible);
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(width: 330, child: form),
                    const SizedBox(width: 14),
                    Expanded(child: work),
                  ],
                );
              }
              return Column(
                children: <Widget>[
                  work,
                  const SizedBox(height: 14),
                  form,
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _savedPurchaseBanner(RenmaAppLanguage lang) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _greenSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _green.withValues(alpha: .28)),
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
              const Icon(Icons.check_circle_rounded, color: _green),
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(
                  '${_tr(lang, 'کڕین خەزن کراوە و خرایە ناو کۆگا', 'تم حفظ الشراء وإضافته للمخزون', 'Purchase saved & added to warehouse')}'
                  '${_lastPurchaseId == null ? '' : ' • ID: $_lastPurchaseId'}\n'
                  '${_tr(lang, 'زانیارییەکان لەسەر شاشە دەمێنن تا خۆت کڕینی نوێ دەست پێ بکەیت.', 'تبقى التفاصيل على الشاشة حتى تبدأ شراءً جديداً.', 'Details stay on screen until you start a new purchase.')}',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w800,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              if (widget.onOpenInventory != null)
                OutlinedButton.icon(
                  onPressed: widget.onOpenInventory,
                  icon: const Icon(Icons.warehouse_outlined, size: 18),
                  label: Text(_tr(lang, 'بینینی کۆگا', 'عرض المخزون', 'Open Warehouse')),
                ),
              FilledButton.icon(
                onPressed: _startNewPurchase,
                icon: const Icon(Icons.add_rounded),
                label: Text(_tr(lang, 'کڕینی نوێ', 'شراء جديد', 'New Purchase')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _purchaseWorkspace(
    RenmaAppLanguage lang,
    List<_PurchaseCatalogRow> visible,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F7FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy, width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1C071F73),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: <Widget>[
          _card(
          child: Column(
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _barcode,
                      focusNode: _barcodeFocus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _scanBarcode,
                      decoration: _input(
                        _tr(
                          lang,
                          'بارکۆد بسکەنە یان بنووسە و Enter بکە',
                          'امسح الباركود أو اكتبه واضغط Enter',
                          'Scan or enter barcode and press Enter',
                        ),
                        Icons.qr_code_scanner_rounded,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: () => _scanBarcode(_barcode.text),
                    icon: const Icon(Icons.add_box_outlined),
                    label: Text(_tr(lang, 'زیادکردن', 'إضافة', 'Add')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  onPressed: _submitting ? null : _createMedicinePackage,
                  icon: const Icon(Icons.medication_outlined),
                  label: Text(
                    _tr(lang, 'دەرمانی نوێ', 'دواء جديد', 'New Medicine'),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: _input(
                  _tr(
                    lang,
                    'گەڕان بە ناو یان بارکۆد',
                    'البحث بالاسم أو الباركود',
                    'Search by name or barcode',
                  ),
                  Icons.search,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  _tr(
                    lang,
                    'نموونە: یەک دانە بارکۆد بسکەنە، پاشان ژمارەکە بە دەست بنووسە؛ دوای خەزنکردن هەموو دەرمانەکان ڕاستەوخۆ دەچنە ناو کۆگا.',
                    'مثال: امسح باركود قطعة واحدة ثم اكتب الكمية يدوياً؛ بعد الحفظ تُضاف جميع الأدوية مباشرةً إلى المخزون.',
                    'Tip: Scan one barcode, then enter quantity; upon saving, all items go directly into Warehouse stock.',
                  ),
                  style: const TextStyle(color: _muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _purchaseCart(lang),
        const SizedBox(height: 12),
        _catalogTable(lang, visible),
      ],
    ),
    );
  }

  Widget _purchaseCart(RenmaAppLanguage lang) {
    final todayOnly = _todayOnly;

    return _card(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.inventory_2_outlined, color: _navy, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${_tr(lang, 'لیستی داخڵکردن بۆ کۆگا', 'قائمة الإدخال للمخزون', 'Warehouse Receiving List')} (${_cart.length} ${_tr(lang, 'جۆر', 'صنف', 'items')})',
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18),
          if (_cart.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'هێشتا هیچ دەرمانێک زیاد نەکراوە.',
                    'لم تتم إضافة أي أدوية بعد.',
                    'No medicines added yet.',
                  ),
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            Column(
              children: _cart.map((line) {
                final currentStock = line.item.availablePackages;
                final pkgQty = max(0, line.quantity);
                final afterStock = currentStock + pkgQty;
                final unitsPerPkg = max(1, line.item.unitsPerPackage);
                final totalUnits = pkgQty * unitsPerPkg;

                final unitCost = line.unitCostMinor;
                final unitSale = line.unitSalePriceMinor;
                final hasBothPrices = unitCost > 0 && unitSale > 0;
                final unitProfit = unitSale - unitCost;
                final totalProfit = unitProfit * pkgQty;
                final marginPct = unitCost > 0
                    ? ((unitProfit / unitCost) * 100.0)
                    : 0.0;

                final perUnitCost =
                    unitCost > 0 ? (unitCost / unitsPerPkg) : 0.0;
                final perUnitSale =
                    unitSale > 0 ? (unitSale / unitsPerPkg) : 0.0;
                final perUnitProfit =
                    hasBothPrices ? (unitProfit / unitsPerPkg) : 0.0;

                final parsedExp = _parseStrictDate(line.expiryDate);
                final isExpInvalid =
                    parsedExp == null || !parsedExp.isAfter(todayOnly);
                final daysLeft = parsedExp?.difference(todayOnly).inDays;
                final isShortExp =
                    !isExpInvalid && daysLeft != null && daysLeft <= 90;

                final profitColor = !hasBothPrices
                    ? _muted
                    : (unitProfit > 0
                        ? _green
                        : (unitProfit < 0 ? _danger : _ink));
                final profitBg = !hasBothPrices
                    ? const Color(0xFFF4F7FC)
                    : (unitProfit > 0
                        ? _greenSoft
                        : (unitProfit < 0
                            ? const Color(0xFFFFEEF1)
                            : const Color(0xFFFFF8E1)));

                return Container(
                  key: ValueKey<String>('purchase-card-${line.item.packageId}'),
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFBFD),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFC7D5EC), width: 1.3),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      // Top row: Medicine name, package info, stock after receiving, delete button
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(
                                line.item.tradeName,
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14.5,
                                ),
                              ),
                              Text(
                                '${line.item.packageName} • $unitsPerPkg ${_tr(lang, 'دانە/پاکەت', 'وحدة/علبة', 'units/pkg')}'
                                '${line.item.barcode == null || line.item.barcode!.trim().isEmpty ? '' : ' • ${line.item.barcode}'}',
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _greenSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_tr(lang, 'دوای داخڵکردن', 'بعد الإدخال', 'After')}: $currentStock → $afterStock ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                                  style: const TextStyle(
                                    color: _green,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          IconButton(
                            onPressed: () => _removeLine(line),
                            tooltip: _tr(lang, 'سڕینەوە', 'حذف', 'Remove'),
                            icon: const Icon(
                              Icons.delete_outline,
                              color: _danger,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Row 1: Quantity, Batch, Expiry, Line Cost Total
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          _labeledInputBox(
                            label: _tr(
                              lang,
                              'ژمارەی پاکەت',
                              'عدد العلب',
                              'Packages',
                            ),
                            width: 115,
                            child: _smallField(line.quantityController, 115),
                          ),
                          _labeledInputBox(
                            label: _tr(
                              lang,
                              'باچ (Batch)',
                              'التشغيلة (Batch)',
                              'Batch',
                            ),
                            width: 145,
                            child: _smallField(
                              line.batchController,
                              145,
                              numeric: false,
                            ),
                          ),
                          _labeledInputBox(
                            label: _tr(
                              lang,
                              'بەسەرچوون (YYYY-MM-DD)',
                              'الصلاحية (YYYY-MM-DD)',
                              'Expiry (YYYY-MM-DD)',
                            ),
                            width: 170,
                            child: _expiryField(line, lang, todayOnly),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEAF2FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  _tr(
                                    lang,
                                    'کۆی نرخی کڕین',
                                    'إجمالي الشراء',
                                    'Purchase Total',
                                  ),
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _money(line.lineTotalMinor),
                                  style: const TextStyle(
                                    color: _blue,
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Row 2: Buy Price & Sell Price side by side + Profit right beside them
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _border),
                        ),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            _labeledInputBox(
                              label:
                                  '${_tr(lang, 'نرخی کڕین', 'سعر الشراء', 'Buy Price')} ($_currency)',
                              width: 135,
                              child: _smallField(line.costController, 135),
                            ),
                            _labeledInputBox(
                              label:
                                  '${_tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Sell Price')} ($_currency)',
                              width: 135,
                              child: _smallField(line.salePriceController, 135),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: profitBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: profitColor.withValues(alpha: .35),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    _tr(
                                      lang,
                                      'قازانج (١ پاکەت / کۆی پاکەت)',
                                      'الربح (للعلبة / الإجمالي)',
                                      'Profit (1 Pkg / Total)',
                                    ),
                                    style: TextStyle(
                                      color: profitColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    hasBothPrices
                                        ? '${unitProfit >= 0 ? '+' : ''}${_formatNumber(unitProfit)} $_currency  •  '
                                            '${_tr(lang, 'کۆ', 'المجموع', 'Total')}: ${totalProfit >= 0 ? '+' : ''}${_formatNumber(totalProfit)} $_currency '
                                            '(${marginPct >= 0 ? '+' : ''}${marginPct.toStringAsFixed(1)}%)'
                                        : _tr(
                                            lang,
                                            'نرخی کڕین و فرۆشتن بنووسە',
                                            'أدخل سعري الشراء والبيع',
                                            'Enter buy & sell prices',
                                          ),
                                    style: TextStyle(
                                      color: profitColor,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (unitsPerPkg > 1) ...<Widget>[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          children: <Widget>[
                            Text(
                              '${_tr(lang, 'کۆی دانە', 'إجمالي الوحدات', 'Total Units')}: $totalUnits',
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${_tr(lang, 'نرخی کڕینی ١ دانە', 'شراء الوحدة', 'Buy / Unit')}: '
                              '${unitCost > 0 ? '${_formatDecimal(perUnitCost)} $_currency' : '—'}',
                              style: const TextStyle(
                                color: _muted,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${_tr(lang, 'نرخی فرۆشتنی ١ دانە', 'بيع الوحدة', 'Sell / Unit')}: '
                              '${unitSale > 0 ? '${_formatDecimal(perUnitSale)} $_currency' : '—'}',
                              style: const TextStyle(
                                color: _navy,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${_tr(lang, 'قازانجی ١ دانە', 'ربح الوحدة', 'Profit / Unit')}: '
                              '${hasBothPrices ? '${perUnitProfit >= 0 ? '+' : ''}${_formatDecimal(perUnitProfit)} $_currency' : '—'}',
                              style: TextStyle(
                                color: profitColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (isShortExp) ...<Widget>[
                        const SizedBox(height: 6),
                        Text(
                          _tr(
                            lang,
                            'ئاگاداری FEFO: بەرواری بەسەرچوون نزیکە ($daysLeft ڕۆژ ماوە).',
                            'تنبيه FEFO: تاريخ الصلاحية قريب (متبقي $daysLeft يوم).',
                            'FEFO Alert: Short expiry ($daysLeft days left).',
                          ),
                          style: const TextStyle(
                            color: _orange,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }).toList(growable: false),
            ),
        ],
      ),
    );
  }


  Widget _expiryField(
    _PurchaseLine line,
    RenmaAppLanguage lang,
    DateTime todayOnly,
  ) {
    final parsed = _parseStrictDate(line.expiryDate);
    final isInvalid = parsed == null || !parsed.isAfter(todayOnly);
    final daysLeft = parsed?.difference(todayOnly).inDays;
    final isShortExpiry = !isInvalid && daysLeft != null && daysLeft <= 90;

    final borderColor = isInvalid ? _danger : (isShortExpiry ? _orange : _border);

    return SizedBox(
      key: ValueKey<TextEditingController>(line.expiryController),
      width: 164,
      child: TextField(
        key: ValueKey<int>(identityHashCode(line.expiryController)),
        controller: line.expiryController,
        keyboardType: TextInputType.datetime,
        textInputAction: TextInputAction.next,
        textAlign: TextAlign.center,
        enableSuggestions: false,
        autocorrect: false,
        onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
        style: TextStyle(
          color: isInvalid ? _danger : (isShortExpiry ? _orange : _ink),
          fontWeight: (isInvalid || isShortExpiry)
              ? FontWeight.w800
              : FontWeight.w600,
          fontSize: 13,
        ),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 8,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderSide: BorderSide(color: borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(
              color: borderColor,
              width: (isInvalid || isShortExpiry) ? 1.5 : 1,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: BorderSide(
              color: isInvalid ? _danger : (isShortExpiry ? _orange : _blue),
              width: 1.6,
            ),
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 32,
            minHeight: 32,
          ),
          suffixIcon: IconButton(
            padding: EdgeInsets.zero,
            onPressed: () => _pickExpiryDate(line),
            icon: Icon(
              isInvalid
                  ? Icons.error_outline_rounded
                  : (isShortExpiry
                      ? Icons.warning_amber_rounded
                      : Icons.calendar_today_rounded),
              size: 16,
              color: isInvalid ? _danger : (isShortExpiry ? _orange : _blue),
            ),
          ),
        ),
      ),
    );
  }

  Widget _labeledInputBox({
    required String label,
    required double width,
    required Widget child,
  }) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _ink,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }

  Future<void> _openEditMedicineDialog(_PurchaseCatalogRow item) async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    final tradeCtrl = TextEditingController(text: item.tradeName);
    final genericCtrl = TextEditingController(text: item.genericName ?? '');
    final strengthCtrl = TextEditingController(text: item.strength ?? '');
    final pkgCtrl = TextEditingController(text: item.packageName);
    final unitsCtrl = TextEditingController(text: '${max(1, item.unitsPerPackage)}');
    final barcodeCtrl = TextEditingController(text: item.barcode ?? '');
    final buyCtrl = TextEditingController(
      text: '${_savedBuyPrices[item.packageId] ?? 0}',
    );
    final sellCtrl = TextEditingController(
      text: '${_savedSalePrices[item.packageId] ?? 0}',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.edit_note_rounded, color: _navy),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _tr(
                  lang,
                  'دەستکاریکردنی زانیاری دەرمان و فرۆشتن',
                  'تعديل بيانات الدواء والبيع',
                  'Edit Medicine & Sales Info',
                ),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: tradeCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: _tr(lang, 'ناوی بازرگانی *', 'الاسم التجاري *', 'Trade Name *'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: genericCtrl,
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'ناوی زانستی', 'الاسم العلمي', 'Generic Name'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: strengthCtrl,
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'هێز (Strength)', 'التركيز', 'Strength'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: pkgCtrl,
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'ناوی پاکەت *', 'اسم العلبة *', 'Package Name *'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: unitsCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'دانە لە پاکەت *', 'الوحدات بالعلبة *', 'Units / Pkg *'),
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: barcodeCtrl,
                  decoration: InputDecoration(
                    labelText: _tr(lang, 'بارکۆد', 'الباركود', 'Barcode'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: buyCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '${_tr(lang, 'نرخی کڕین', 'سعر الشراء', 'Buy Price')} ($_currency)',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: sellCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: '${_tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Sell Price')} ($_currency)',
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
              final u = int.tryParse(unitsCtrl.text.trim());
              if (tradeCtrl.text.trim().isEmpty ||
                  pkgCtrl.text.trim().isEmpty ||
                  u == null ||
                  u <= 0) {
                return;
              }
              Navigator.of(dialogContext).pop(true);
            },
            icon: const Icon(Icons.save_rounded, size: 18),
            label: Text(_tr(lang, 'خەزنکردنی گۆڕانکاری', 'حفظ التعديلات', 'Save Changes')),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) {
      _disposeDialogControllersLater(<TextEditingController>[
        tradeCtrl,
        genericCtrl,
        strengthCtrl,
        pkgCtrl,
        unitsCtrl,
        barcodeCtrl,
        buyCtrl,
        sellCtrl,
      ]);
      return;
    }

    try {
      final newTrade = tradeCtrl.text.trim();
      final newGeneric = genericCtrl.text.trim();
      final newStrength = strengthCtrl.text.trim();
      final newPkg = pkgCtrl.text.trim();
      final newUnits = max(1, int.tryParse(unitsCtrl.text.trim()) ?? 1);
      final newBarcode = barcodeCtrl.text.trim();
      final newBuy = max(0, int.tryParse(buyCtrl.text.trim()) ?? 0);
      final newSell = max(0, int.tryParse(sellCtrl.text.trim()) ?? 0);

      var dbSyncWarning = false;
      try {
        await _client
            .from('renma_pharmacy_medicines')
            .update(<String, dynamic>{
              'trade_name': newTrade,
              'generic_name': newGeneric.isEmpty ? null : newGeneric,
              'strength': newStrength.isEmpty ? null : newStrength,
            })
            .eq('id', item.medicineId)
            .eq('pharmacy_id', pharmacyId);
      } catch (_) {
        dbSyncWarning = true;
      }

      try {
        await _client
            .from('renma_pharmacy_medicine_packages')
            .update(<String, dynamic>{
              'package_name': newPkg,
              'units_per_package': newUnits,
              'barcode': newBarcode.isEmpty ? null : newBarcode,
            })
            .eq('id', item.packageId)
            .eq('pharmacy_id', pharmacyId);
      } catch (_) {
        dbSyncWarning = true;
      }

      if (newSell > 0) {
        try {
          final userId = _client.auth.currentUser?.id;
          await _client.from('renma_pharmacy_package_prices').upsert(
            <String, dynamic>{
              'pharmacy_id': pharmacyId,
              'package_id': item.packageId,
              'selling_price_minor': newSell,
              if (userId != null) 'updated_by': userId,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
            onConflict: 'pharmacy_id,package_id',
          );
          RenmaPricingSync.notifyUpdated();
        } catch (_) {
          dbSyncWarning = true;
        }
      }

      if (!mounted) return;
      final nextBuyMap = Map<String, int>.from(_savedBuyPrices);
      if (newBuy > 0) {
        nextBuyMap[item.packageId] = newBuy;
      }
      final nextSaleMap = Map<String, int>.from(_savedSalePrices);
      if (newSell > 0) {
        nextSaleMap[item.packageId] = newSell;
      }

      final updatedCatalogRow = _PurchaseCatalogRow(
        packageId: item.packageId,
        medicineId: item.medicineId,
        tradeName: newTrade,
        genericName: newGeneric.isEmpty ? null : newGeneric,
        strength: newStrength.isEmpty ? null : newStrength,
        packageName: newPkg,
        unitsPerPackage: newUnits,
        barcode: newBarcode.isEmpty ? null : newBarcode,
        availablePackages: item.availablePackages,
      );

      final nextCatalog = _catalog
          .map((row) =>
              row.packageId == item.packageId ? updatedCatalogRow : row)
          .toList(growable: false);

      for (final line in _cart) {
        if (line.item.packageId == item.packageId) {
          line.item = updatedCatalogRow;
          if (newBuy > 0) line.costController.text = '$newBuy';
          if (newSell > 0) line.salePriceController.text = '$newSell';
        }
      }

      setState(() {
        _catalog = nextCatalog;
        _savedBuyPrices = nextBuyMap;
        _savedSalePrices = nextSaleMap;
      });

      if (!dbSyncWarning) {
        await _loadCatalog(silent: true);
      }
      if (mounted) {
        _showMessage(
          _tr(
            lang,
            'زانیارییەکانی «$newTrade» بە سەرکەوتوویی نوێکرانەوە.',
            'تم تحديث بيانات «$newTrade» بنجاح.',
            'Updated "$newTrade" successfully.',
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          '${_tr(lang, 'نەتوانرا زانیارییەکان نوێ بکرێنەوە', 'تعذر تحديث البيانات', 'Could not update info')}: $error',
        );
      }
    } finally {
      _disposeDialogControllersLater(<TextEditingController>[
        tradeCtrl,
        genericCtrl,
        strengthCtrl,
        pkgCtrl,
        unitsCtrl,
        barcodeCtrl,
        buyCtrl,
        sellCtrl,
      ]);
    }
  }

  Widget _catalogTable(
    RenmaAppLanguage lang,
    List<_PurchaseCatalogRow> visible,
  ) {
    return _card(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _tr(
                      lang,
                      'زانیاری دەرمان',
                      'بيانات الدواء',
                      'Medicine Info',
                    ),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _loadingCatalog ? null : () => _loadCatalog(),
                  tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
                  icon: const Icon(Icons.refresh_rounded, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'هیچ پاکەتێکی چالاک نەدۆزرایەوە.',
                    'لم يتم العثور على علب نشطة.',
                    'No active packages found.',
                  ),
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            LayoutBuilder(
              builder: (context, tableConstraints) => SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: tableConstraints.maxWidth),
                  child: DataTable(
                    columnSpacing: 14,
                    horizontalMargin: 12,
                    columns: <DataColumn>[
                  DataColumn(
                    label: Text(_tr(lang, 'دەرمان', 'الدواء', 'Medicine')),
                  ),
                  DataColumn(
                    label: Text(_tr(lang, 'پاکەت', 'العلبة', 'Package')),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'لە کۆگا هەیە', 'المتوفر بالمخزون', 'In Stock'),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'نرخی کڕین', 'سعر الشراء', 'Buy Price'),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Sell Price'),
                    ),
                  ),
                  DataColumn(
                    label: Text(_tr(lang, 'بارکۆد', 'الباركود', 'Barcode')),
                  ),
                  const DataColumn(label: Text('')),
                ],
                rows: visible.map((item) {
                  final subtitle = <String?>[item.genericName, item.strength]
                      .whereType<String>()
                      .where((e) => e.trim().isNotEmpty)
                      .join(' • ');
                  final stock = item.availablePackages;
                  final stockColor = stock <= 0
                      ? _danger
                      : (stock <= 10 ? _orange : _green);
                  final stockSurface = stock <= 0
                      ? const Color(0xFFFFEEF1)
                      : (stock <= 10 ? const Color(0xFFFFF3E6) : _greenSoft);

                  return DataRow(
                    cells: <DataCell>[
                      DataCell(
                        SizedBox(
                          width: 175,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                item.tradeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (subtitle.isNotEmpty)
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      DataCell(Text(item.packageName)),
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: stockSurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$stock ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                            style: TextStyle(
                              color: stockColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          (_savedBuyPrices[item.packageId] ?? 0) > 0
                              ? _money(_savedBuyPrices[item.packageId]!)
                              : '—',
                          style: const TextStyle(
                            color: _ink,
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          (_savedSalePrices[item.packageId] ?? 0) > 0
                              ? _money(_savedSalePrices[item.packageId]!)
                              : '—',
                          style: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      DataCell(Text(item.barcode ?? '—')),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            FilledButton.tonalIcon(
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () => _openEditMedicineDialog(item),
                              icon: const Icon(Icons.edit_rounded, size: 16),
                              label: Text(
                                _tr(lang, 'دەستکاری', 'تعديل', 'Edit'),
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 4),
                            IconButton(
                              tooltip: _tr(
                                lang,
                                'زیادکردن بۆ لیستی داخڵکردن',
                                'إضافة لقائمة الإدخال',
                                'Add to Receiving List',
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _addLine(item),
                              icon: const Icon(
                                Icons.add_box_outlined,
                                size: 19,
                                color: _blue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(growable: false),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }


  Widget _savedReceiptsSection(RenmaAppLanguage lang) {
    final q = _receiptSearch.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _savedReceipts
        : _savedReceipts.where((r) {
            final hay =
                '${r.invoiceNumber} ${r.buyerName} ${r.driverName} ${r.companyName} ${r.items.map((i) => i.tradeName).join(' ')}'
                    .toLowerCase();
            return hay.contains(q);
          }).toList(growable: false);

    return _card(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.inventory_rounded, color: _navy, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      '${_tr(lang, 'ئەرشیفی وەسڵەکانی کڕین', 'أرشيف فواتير الشراء', 'Saved Purchase Receipts')} (${_savedReceipts.length})',
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      width: 240,
                      child: TextField(
                        controller: _receiptSearch,
                        onChanged: (_) => setState(() {}),
                        decoration: _input(
                          _tr(
                            lang,
                            'گەڕان بە ژمارەی وەسڵ...',
                            'ابحث برقم الفاتورة...',
                            'Search by receipt no...',
                          ),
                          Icons.search,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
                      onPressed: _loadingReceipts
                          ? null
                          : () => _loadSavedReceipts(),
                      icon: _loadingReceipts
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  q.isEmpty
                      ? _tr(
                          lang,
                          'هێشتا هیچ وەسڵێکی کڕین خەزن نەکراوە.',
                          'لا توجد فواتير شراء محفوظة بعد.',
                          'No saved purchase receipts yet.',
                        )
                      : _tr(
                          lang,
                          'هیچ وەسڵێک بەم ژمارەیە نەدۆزرایەوە.',
                          'لم يتم العثور على فاتورة بهذا الرقم.',
                          'No receipt found matching this number.',
                        ),
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: min(filtered.length, 20),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, idx) {
                final rec = filtered[idx];
                final due = max(0, rec.totalMinor - rec.paidMinor);
                final isEditingThis = _editingReceiptInvoice != null &&
                    _editingReceiptInvoice!.toLowerCase() ==
                        rec.invoiceNumber.toLowerCase();

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isEditingThis
                        ? const Color(0xFFF4FBF7)
                        : const Color(0xFFF8FAFE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isEditingThis ? _green : const Color(0xFFCBD9F0),
                      width: isEditingThis ? 2.0 : 1.2,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: _navy,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '#${rec.invoiceNumber}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                _formatDateTime(rec.createdAt),
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (rec.companyName.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${_tr(lang, 'کۆمپانیا', 'الشركة', 'Company')}: ${rec.companyName}',
                                    style: const TextStyle(
                                      color: _navy,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              if (rec.buyerName.isNotEmpty)
                                Text(
                                  '${_tr(lang, 'کڕیار', 'المشتري', 'Buyer')}: ${rec.buyerName}',
                                  style: const TextStyle(
                                    color: _ink,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              if (rec.driverName.isNotEmpty)
                                Text(
                                  '${_tr(lang, 'شۆفێر', 'السائق', 'Driver')}: ${rec.driverName}',
                                  style: const TextStyle(
                                    color: _muted,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                            ],
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text(
                                _money(rec.totalMinor),
                                style: const TextStyle(
                                  color: _blue,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                              if (due > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF3E6),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${_tr(lang, 'قەرز', 'آجل', 'Due')}: ${_money(due)}',
                                    style: const TextStyle(
                                      color: _orange,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              FilledButton.tonalIcon(
                                onPressed: () => _printSavedPurchaseReceipt(rec),
                                icon: const Icon(Icons.print_rounded, size: 16),
                                label: Text(
                                  _tr(lang, 'پرێنت', 'طباعة', 'Print'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _showSavedReceiptDetails(rec),
                                icon: const Icon(
                                  Icons.visibility_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  _tr(lang, 'بینینی وەسڵ', 'عرض', 'View'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: _submitting
                                    ? null
                                    : () => _loadReceiptForEdit(rec),
                                icon: const Icon(Icons.edit_rounded, size: 16),
                                label: Text(
                                  _tr(lang, 'دەستکاری', 'تعديل', 'Edit'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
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

  Widget _purchaseForm(
    RenmaAppLanguage lang,
    _PurchaseContextRow? activeContext,
  ) {
    final pharmacies = _pharmacies;
    final accounts = _paymentAccounts;
    final pharmacyTitle = activeContext?.pharmacyName.isNotEmpty == true
        ? activeContext!.pharmacyName
        : 'RENMA Pharmacy';
    final totalPkgs = _cart.fold<int>(0, (sum, l) => sum + max(0, l.quantity));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy, width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1C071F73),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // Ticket Header: "پلیتی کڕین"
          Row(
            children: <Widget>[
              const Icon(Icons.receipt_long_rounded, color: _navy, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _tr(lang, 'پلیتی کڕین', 'فاتورة الشراء', 'Purchase Ticket'),
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _purchaseSaved
                      ? _greenSoft
                      : (_editingReceiptInvoice != null
                          ? const Color(0xFFFFF3E6)
                          : const Color(0xFFEAF2FF)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _purchaseSaved
                      ? _tr(lang, 'تۆمارکراو', 'محفوظة', 'Saved')
                      : (_editingReceiptInvoice != null
                          ? _tr(lang, 'دەستکاری', 'تعديل', 'Editing')
                          : _tr(lang, 'نوێ', 'جديد', 'New')),
                  style: TextStyle(
                    color: _purchaseSaved
                        ? _green
                        : (_editingReceiptInvoice != null ? _orange : _navy),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 14, color: Color(0xFFCBD5E1)),

          // Top Centered Pharmacy Name + Invoice Number + Date
          Center(
            child: Column(
              children: <Widget>[
                Text(
                  pharmacyTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_tr(lang, 'ژمارەی پسوڵە', 'رقم الفاتورة', 'Invoice')}: #${_invoice.text.trim()}',
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _formatDateTime(DateTime.now()),
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          if (pharmacies.length > 1) ...<Widget>[
            _selectBox(
              label: _tr(lang, 'دەرمانخانە', 'الصيدلية', 'Pharmacy'),
              icon: Icons.storefront_outlined,
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: pharmacies.any((p) => p.pharmacyId == _pharmacyId)
                      ? _pharmacyId
                      : null,
                  items: pharmacies
                      .map(
                        (row) => DropdownMenuItem<String>(
                          value: row.pharmacyId,
                          child: Text(
                            row.pharmacyName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _submitting ? null : _selectPharmacy,
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // Invoice Number
          TextField(
            controller: _invoice,
            onChanged: (_) => setState(() {}),
            decoration: _input(
              _tr(lang, 'ژمارەی پسوڵە (Invoice)', 'رقم الفاتورة', 'Invoice Number'),
              Icons.receipt_long_outlined,
            ),
          ),
          const SizedBox(height: 8),

          // Independent Buyer Name
          TextField(
            controller: _buyerName,
            onChanged: (_) => setState(() {}),
            decoration: _input(
              _tr(lang, 'ناوی کڕیار', 'اسم المشتري', 'Buyer Name'),
              Icons.person_outline_rounded,
            ),
          ),
          const SizedBox(height: 8),

          // Delivery Driver Name
          TextField(
            controller: _driverName,
            onChanged: (_) => setState(() {}),
            decoration: _input(
              _tr(
                lang,
                'ناوی شۆفێری گواستنەوە',
                'اسم سائق النقل',
                'Delivery Driver Name',
              ),
              Icons.local_shipping_outlined,
            ),
          ),
          const SizedBox(height: 10),

          // Clear Bordered Box: "لە کوێ کڕاوە"
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F8FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _navy, width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(
                      Icons.store_mall_directory_outlined,
                      color: _navy,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _tr(lang, 'لە کوێ کڕاوە', 'مصدر الشراء', 'Purchased From'),
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Company selector + Add new company
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: const Color(0xFF9EB4D8),
                            width: 1.3,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.business_outlined,
                              color: _navy,
                              size: 18,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_tr(lang, 'کۆمپانیا', 'الشركة', 'Company')}: ',
                              style: const TextStyle(
                                color: _ink,
                                fontWeight: FontWeight.w800,
                                fontSize: 12.5,
                              ),
                            ),
                            Expanded(
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  isExpanded: true,
                                  isDense: true,
                                  value: _suppliers.any((s) => s.id == _supplierId)
                                      ? _supplierId
                                      : null,
                                  items: _suppliers
                                      .map(
                                        (s) => DropdownMenuItem<String>(
                                          value: s.id,
                                          child: Text(
                                            s.name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: _submitting
                                      ? null
                                      : (value) {
                                          setState(() {
                                            _supplierId = value;
                                            for (final s in _suppliers) {
                                              if (s.id == value) {
                                                _syncSupplierFields(s);
                                                break;
                                              }
                                            }
                                          });
                                        },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filledTonal(
                      tooltip: _tr(
                        lang,
                        'زیادکردنی کۆمپانیای نوێ',
                        'إضافة شركة جديدة',
                        'Add New Company',
                      ),
                      onPressed: _submitting ? null : _createSupplier,
                      icon: const Icon(Icons.add_business_outlined, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Company Name & Company Seller side by side
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _companyName,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                        decoration: _input(
                          _tr(lang, 'ناوی کۆمپانیا', 'اسم الشركة', 'Company Name'),
                          Icons.apartment_rounded,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _companySeller,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                        decoration: _input(
                          _tr(lang, 'فرۆشیاری کۆمپانیا', 'مندوب الشركة', 'Company Seller'),
                          Icons.badge_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Phone & Company Location side by side
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _companyPhone,
                        keyboardType: TextInputType.phone,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                        decoration: _input(
                          _tr(lang, 'ژمارەی تەلەفۆن', 'رقم الهاتف', 'Phone Number'),
                          Icons.phone_outlined,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _companyLocation,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _ink,
                        ),
                        decoration: _input(
                          _tr(lang, 'شوێنی کۆمپانیا', 'موقع الشركة', 'Company Location'),
                          Icons.location_on_outlined,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Items list (shown only when cart has items — no placeholder hint text)
          if (_cart.isNotEmpty) ...<Widget>[
            const Divider(height: 18, color: Color(0xFFCBD5E1)),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 5,
                  child: Text(
                    _tr(lang, 'دەرمان', 'الدواء', 'Medicine'),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    _tr(lang, 'ژمارە × کڕین', 'الكمية × الشراء', 'Qty × Buy'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    _tr(lang, 'کۆ', 'المجموع', 'Total'),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ..._cart.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final line = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 5,
                      child: Text(
                        '$idx. ${line.item.tradeName}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        '${line.quantity}×${_formatNumber(line.unitCostMinor)}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: _muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        _formatNumber(line.lineTotalMinor),
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],

          const SizedBox(height: 12),

          // Box 1: نرخی کڕین بە دینار و دۆلار (Editable IQD & USD Purchase Price)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F7FF),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: _blue, width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.shopping_bag_outlined,
                          color: _blue,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${_tr(lang, 'نرخی کڕین', 'سعر الشراء', 'Purchase Price')}'
                          '${totalPkgs > 0 ? ' ($totalPkgs)' : ''}',
                          style: const TextStyle(
                            color: _blue,
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          selectedColor: _navy,
                          backgroundColor: Colors.white,
                          label: Text(
                            _tr(lang, 'دینار', 'دينار', 'IQD'),
                            style: TextStyle(
                              color: _purchaseCurrency == 'IQD'
                                  ? Colors.white
                                  : _ink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          selected: _purchaseCurrency == 'IQD',
                          onSelected: _submitting
                              ? null
                              : (_) => setState(() => _purchaseCurrency = 'IQD'),
                        ),
                        const SizedBox(width: 5),
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          selectedColor: _green,
                          backgroundColor: Colors.white,
                          label: Text(
                            _tr(lang, 'دۆلار (\$)', 'دولار (\$)', 'USD (\$)'),
                            style: TextStyle(
                              color: _purchaseCurrency == 'USD'
                                  ? Colors.white
                                  : _ink,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          selected: _purchaseCurrency == 'USD',
                          onSelected: _submitting
                              ? null
                              : (_) {
                                  _syncMoneyControllers();
                                  setState(() => _purchaseCurrency = 'USD');
                                },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Exchange rate row (1 USD = IQD)
                Row(
                  children: <Widget>[
                    const Icon(
                      Icons.currency_exchange_rounded,
                      color: _navy,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '1 USD =',
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        controller: _usdRateCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: _onUsdRateChanged,
                        style: const TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          suffixText: 'IQD',
                          suffixStyle: const TextStyle(
                            color: _muted,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(
                              color: Color(0xFF9EB4D8),
                              width: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Side-by-side editable IQD and USD purchase prices
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _purchasePriceCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: _onPurchasePriceChanged,
                        style: const TextStyle(
                          color: _blue,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'بە دینار', 'بالدينار', 'IQD'),
                          labelStyle: const TextStyle(
                            color: _blue,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          prefixText: 'IQD ',
                          prefixStyle: const TextStyle(
                            color: _blue,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(
                              color: _purchaseCurrency == 'IQD'
                                  ? _blue
                                  : _blue.withValues(alpha: .45),
                              width: _purchaseCurrency == 'IQD' ? 2.0 : 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(
                              color: _blue,
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _purchasePriceUsdCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: _onPurchasePriceUsdChanged,
                        style: const TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'بە دۆلار', 'بالدولار', 'USD'),
                          labelStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          prefixText: '\$ ',
                          prefixStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(
                              color: _purchaseCurrency == 'USD'
                                  ? _green
                                  : _green.withValues(alpha: .45),
                              width: _purchaseCurrency == 'USD' ? 2.0 : 1.2,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(
                              color: _green,
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Box 2: پارەی دراو (Editable Paid Amount — clear bordered box)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF4FBF7),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: _green, width: 1.6),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.payments_outlined, color: _green, size: 18),
                    const SizedBox(width: 6),
                    Text(
                      '${_tr(lang, 'پارەی دراو', 'المبلغ المدفوع', 'Paid Amount')} ($_currency)',
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _paid,
                        keyboardType: TextInputType.number,
                        onChanged: _onPaidChanged,
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'دینار', 'دينار', 'IQD'),
                          labelStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          prefixText: 'IQD ',
                          prefixStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w900,
                            fontSize: 12,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(
                              color: _green.withValues(alpha: .6),
                              width: 1.3,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(
                              color: _green,
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _paidUsdCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: _onPaidUsdChanged,
                        style: const TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          labelText: _tr(lang, 'دۆلار', 'دولار', 'USD'),
                          labelStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w800,
                            fontSize: 11.5,
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          isDense: true,
                          prefixText: '\$ ',
                          prefixStyle: const TextStyle(
                            color: _green,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(
                              color: _green.withValues(alpha: .6),
                              width: 1.3,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: const BorderSide(
                              color: _green,
                              width: 2.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_totalMinor > 0) ...<Widget>[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: <Widget>[
                      ActionChip(
                        label: Text(
                          _tr(lang, 'پارەدانی تەواو', 'دفع كامل', 'Pay Full'),
                          style: const TextStyle(
                            color: _green,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: _submitting
                            ? null
                            : () {
                                _paid.text = '$_totalMinor';
                                _syncMoneyControllers(skipPaid: true);
                                setState(() {});
                              },
                      ),
                      ActionChip(
                        label: Text(
                          _tr(lang, 'قەرز (٠)', 'آجل (0)', 'Credit (0)'),
                          style: const TextStyle(
                            color: _blue,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        onPressed: _submitting
                            ? null
                            : () {
                                _paid.text = '0';
                                _syncMoneyControllers(skipPaid: true);
                                setState(() {});
                              },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                _selectBox(
                  label: _tr(lang, 'هەژماری پارەدان', 'حساب الدفع', 'Payment Account'),
                  icon: Icons.account_balance_wallet_outlined,
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: accounts
                              .any((a) => a.paymentAccountId == _paymentAccountId)
                          ? _paymentAccountId
                          : null,
                      items: accounts
                          .map(
                            (row) => DropdownMenuItem<String>(
                              value: row.paymentAccountId,
                              child: Text(
                                '${row.paymentAccountCode ?? ''} ${row.paymentAccountName ?? ''}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _submitting
                          ? null
                          : (value) => setState(() => _paymentAccountId = value),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Box 3: قەرزی ماوە (Editable Remaining Credit — clear bordered box)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _dueMinor > 0 ? const Color(0xFFFFF5EB) : _greenSoft,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: _dueMinor > 0 ? _orange : _green,
                width: 1.6,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.account_balance_outlined,
                      color: _dueMinor > 0 ? _orange : _green,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${_tr(lang, 'قەرزی ماوە', 'الدين المتبقي', 'Remaining Credit')} ($_currency)',
                        style: TextStyle(
                          color: _dueMinor > 0 ? _orange : _green,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    Text(
                      '\$${_formatUsd(_iqdToUsd(_dueMinor))}',
                      style: TextStyle(
                        color: _dueMinor > 0 ? _orange : _green,
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _dueCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: _onDueChanged,
                  style: TextStyle(
                    color: _dueMinor > 0 ? _orange : _green,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    prefixText: '$_currency ',
                    prefixStyle: TextStyle(
                      color: _dueMinor > 0 ? _orange : _green,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: (_dueMinor > 0 ? _orange : _green)
                            .withValues(alpha: .6),
                        width: 1.3,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: _dueMinor > 0 ? _orange : _green,
                        width: 2.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Box 4: کۆی گشتی (Editable Grand Total — at the bottom, clear bordered box)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF2FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _navy, width: 2.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(Icons.calculate_outlined, color: _navy, size: 19),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${_tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')} ($_currency)',
                        style: const TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.w900,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    Text(
                      '\$${_formatUsd(_iqdToUsd(_totalMinor))}',
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _grandTotalCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: _onGrandTotalChanged,
                  style: const TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    prefixText: '$_currency ',
                    prefixStyle: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: _navy.withValues(alpha: .6),
                        width: 1.4,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: const BorderSide(color: _navy, width: 2.0),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Save Purchase Ticket / Save Edits Button
          if (!_purchaseSaved)
            FilledButton.icon(
              onPressed: _submitting || _cart.isEmpty ? null : _submitPurchase,
              style: FilledButton.styleFrom(
                backgroundColor: _green,
                minimumSize: const Size.fromHeight(50),
              ),
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.save_rounded),
              label: Text(
                _submitting
                    ? _tr(lang, 'تۆمارکردن...', 'جاري التسجيل...', 'Saving...')
                    : (_editingReceiptInvoice != null
                        ? _tr(
                            lang,
                            'خەزنکردنی دەستکاری وەسڵ',
                            'حفظ تعديل الفاتورة',
                            'Save Edited Receipt',
                          )
                        : _tr(
                            lang,
                            'تۆمارکردن و خەزنکردنی پلیتی کڕین',
                            'تسجيل وحفظ فاتورة الشراء',
                            'Save Purchase Ticket',
                          )),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          if (_purchaseSaved || _editingReceiptInvoice != null) ...<Widget>[
            if (!_purchaseSaved) const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _submitting ? null : _saveCurrentEdits,
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                minimumSize: const Size.fromHeight(48),
              ),
              icon: const Icon(Icons.edit_note_rounded, size: 20),
              label: Text(
                _tr(
                  lang,
                  'خەزنکردنی دەستکارییەکانی ئەم زانیاریانە',
                  'حفظ تعديلات هذه البيانات',
                  'Save Edits to These Details',
                ),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F7FF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _navy.withValues(alpha: .35), width: 1.4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(Icons.print_rounded, color: _navy, size: 18),
                        const SizedBox(width: 6),
                        Text(
                          _tr(lang, 'پرێنتەر', 'الطابعة', 'Printer'),
                          style: const TextStyle(
                            color: _navy,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                    _paperSizeSelector(),
                  ],
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _cart.isEmpty
                      ? null
                      : () => _printPurchaseTicket(
                            _buildCurrentPurchaseTicketData(lang),
                          ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _navy,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  icon: const Icon(Icons.print_rounded, size: 20),
                  label: Text(
                    '${_tr(lang, 'پرێنتکردنی پلیتی کڕین', 'طباعة فاتورة الشراء', 'Print Purchase Ticket')} (${_paperWidth.label})',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _smallField(
    TextEditingController controller,
    double width, {
    bool numeric = true,
  }) =>
      SizedBox(
        key: ValueKey<TextEditingController>(controller),
        width: width,
        child: TextField(
          key: ValueKey<int>(identityHashCode(controller)),
          controller: controller,
          keyboardType: numeric ? TextInputType.number : TextInputType.text,
          textInputAction: TextInputAction.next,
          textAlign: TextAlign.center,
          enableSuggestions: !numeric,
          autocorrect: !numeric,
          onTapOutside: (_) => FocusManager.instance.primaryFocus?.unfocus(),
          decoration: const InputDecoration(
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
      );

  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x0A0B2C68),
              blurRadius: 14,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: child,
      );

  InputDecoration _input(String label, IconData icon) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          color: _ink,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
        prefixIcon: Icon(icon, color: _navy),
        filled: true,
        fillColor: Colors.white,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFF9EB4D8), width: 1.4),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _navy, width: 2.0),
        ),
      );

  Widget _selectBox({
    required String label,
    required IconData icon,
    required Widget child,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            Icon(icon, color: _blue),
            const SizedBox(width: 8),
            Text('$label: ', style: const TextStyle(color: _muted)),
            Expanded(child: child),
          ],
        ),
      );

  Widget _summaryLine(
    String label,
    String value, {
    bool emphasized = false,
    Color? valueColor,
  }) =>
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: _ink,
                fontSize: emphasized ? 16 : 13,
                fontWeight: emphasized ? FontWeight.w900 : FontWeight.w700,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? (emphasized ? _blue : _ink),
              fontSize: emphasized ? 22 : 14,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      );

  Widget _errorBanner(String message) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFEEF1),
          border: Border.all(color: const Color(0xFFFFC8D0)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: <Widget>[
            const Icon(Icons.error_outline, color: _danger),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message, style: const TextStyle(color: _danger)),
            ),
            IconButton(
              onPressed: _loading ? null : _loadAll,
              icon: const Icon(Icons.refresh, color: _danger),
            ),
          ],
        ),
      );
}

class _PurchaseLine {
  _PurchaseLine({
    required this.item,
    int initialBuyPrice = 0,
    int initialSalePrice = 0,
  })  : quantityController = TextEditingController(text: '1'),
        costController = TextEditingController(
          text: initialBuyPrice > 0 ? '$initialBuyPrice' : '0',
        ),
        salePriceController = TextEditingController(
          text: initialSalePrice > 0 ? '$initialSalePrice' : '0',
        ),
        batchController = TextEditingController(),
        expiryController = TextEditingController(
          text: _defaultExpiry(),
        );

  _PurchaseCatalogRow item;
  final TextEditingController quantityController;
  final TextEditingController costController;
  final TextEditingController salePriceController;
  final TextEditingController batchController;
  final TextEditingController expiryController;

  int get quantity => int.tryParse(quantityController.text.trim()) ?? 0;
  int get unitCostMinor => int.tryParse(costController.text.trim()) ?? 0;
  int get unitSalePriceMinor => int.tryParse(salePriceController.text.trim()) ?? 0;
  int get lineTotalMinor => quantity * unitCostMinor;
  String get batchNumber => batchController.text.trim();
  String get expiryDate => expiryController.text.trim();

  void setQuantity(int value) {
    quantityController.text = '$value';
    quantityController.selection = TextSelection.collapsed(
      offset: quantityController.text.length,
    );
  }

  static String _defaultExpiry() {
    final now = DateTime.now();
    final d = DateTime(now.year + 1, now.month, now.day);
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  void dispose() {
    quantityController.dispose();
    costController.dispose();
    salePriceController.dispose();
    batchController.dispose();
    expiryController.dispose();
  }
}

class _PurchaseContextRow {
  const _PurchaseContextRow({
    required this.pharmacyId,
    required this.pharmacyName,
    required this.baseCurrencyCode,
    required this.staffName,
    required this.staffRole,
    required this.paymentAccountId,
    required this.paymentAccountCode,
    required this.paymentAccountName,
  });

  factory _PurchaseContextRow.fromMap(Map<String, dynamic> map) =>
      _PurchaseContextRow(
        pharmacyId: (map['pharmacy_id'] ?? '').toString(),
        pharmacyName: (map['pharmacy_name'] ?? '').toString(),
        baseCurrencyCode: (map['base_currency_code'] ?? '').toString(),
        staffName: (map['staff_name'] ?? '').toString(),
        staffRole: (map['staff_role'] ?? '').toString(),
        paymentAccountId: map['payment_account_id']?.toString(),
        paymentAccountCode: map['payment_account_code']?.toString(),
        paymentAccountName: map['payment_account_name']?.toString(),
      );

  final String pharmacyId;
  final String pharmacyName;
  final String baseCurrencyCode;
  final String staffName;
  final String staffRole;
  final String? paymentAccountId;
  final String? paymentAccountCode;
  final String? paymentAccountName;
}

class _PurchaseCatalogRow {
  const _PurchaseCatalogRow({
    required this.packageId,
    required this.medicineId,
    required this.tradeName,
    required this.genericName,
    required this.strength,
    required this.packageName,
    required this.unitsPerPackage,
    required this.barcode,
    this.availablePackages = 0,
  });

  factory _PurchaseCatalogRow.fromMaps(
    Map<String, dynamic> package,
    Map<String, dynamic> medicine, {
    int availablePackages = 0,
  }) =>
      _PurchaseCatalogRow(
        packageId: (package['id'] ?? '').toString(),
        medicineId: (package['medicine_id'] ?? '').toString(),
        tradeName: (medicine['trade_name'] ?? '').toString(),
        genericName: medicine['generic_name']?.toString(),
        strength: medicine['strength']?.toString(),
        packageName: (package['package_name'] ?? '').toString(),
        unitsPerPackage: _toInt(package['units_per_package']),
        barcode: package['barcode']?.toString(),
        availablePackages: availablePackages,
      );

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  final String packageId;
  final String medicineId;
  final String tradeName;
  final String? genericName;
  final String? strength;
  final String packageName;
  final int unitsPerPackage;
  final String? barcode;
  final int availablePackages;
}

class _SupplierRow {
  const _SupplierRow({
    required this.id,
    required this.name,
    this.contactName,
    this.phone,
    this.address,
  });

  factory _SupplierRow.fromMap(Map<String, dynamic> map) => _SupplierRow(
        id: (map['id'] ?? '').toString(),
        name: (map['name'] ?? '').toString(),
        contactName: map['contact_name']?.toString(),
        phone: map['phone']?.toString(),
        address: map['address']?.toString(),
      );

  final String id;
  final String name;
  final String? contactName;
  final String? phone;
  final String? address;
}


class _SavedPurchaseReceiptItem {
  const _SavedPurchaseReceiptItem({
    required this.packageId,
    required this.tradeName,
    required this.packageName,
    required this.quantity,
    required this.unitCostMinor,
    required this.lineTotalMinor,
    required this.batchNumber,
    required this.expiryDate,
  });

  final String packageId;
  final String tradeName;
  final String packageName;
  final int quantity;
  final int unitCostMinor;
  final int lineTotalMinor;
  final String batchNumber;
  final String expiryDate;
}

class _SavedPurchaseReceipt {
  const _SavedPurchaseReceipt({
    required this.purchaseId,
    required this.invoiceNumber,
    required this.pharmacyName,
    required this.supplierId,
    required this.companyName,
    this.companySeller = '',
    this.companyPhone = '',
    this.companyLocation = '',
    required this.buyerName,
    required this.driverName,
    required this.totalMinor,
    required this.paidMinor,
    required this.createdAt,
    required this.items,
  });

  final String purchaseId;
  final String invoiceNumber;
  final String pharmacyName;
  final String? supplierId;
  final String companyName;
  final String companySeller;
  final String companyPhone;
  final String companyLocation;
  final String buyerName;
  final String driverName;
  final int totalMinor;
  final int paidMinor;
  final DateTime createdAt;
  final List<_SavedPurchaseReceiptItem> items;
}
