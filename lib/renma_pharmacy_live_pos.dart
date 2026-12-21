import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_receipt_printer.dart';
import 'renma_receipts_archive.dart';
import 'renma_staff_activity.dart';

enum _PosExpiryBucket {
  expired,
  days30,
  days60,
  days90,
  safe,
  unknown,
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

class RenmaPharmacyLivePos extends StatefulWidget {
  const RenmaPharmacyLivePos({
    super.key,
    this.refreshTick = 0,
    this.onSaleCompleted,
  });

  final int refreshTick;
  final VoidCallback? onSaleCompleted;

  @override
  State<RenmaPharmacyLivePos> createState() => _RenmaPharmacyLivePosState();
}

class _RenmaPharmacyLivePosState extends State<RenmaPharmacyLivePos> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _greenSoft = Color(0xFFE8F8EE);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _amber = Color(0xFFB57600);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);
  static const Color _danger = Color(0xFFE43D4F);

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();
  final TextEditingController _barcode = TextEditingController();
  final TextEditingController _customerName = TextEditingController();
  final TextEditingController _discount = TextEditingController(text: '0');
  final TextEditingController _received = TextEditingController();
  final TextEditingController _usdRateController =
      TextEditingController(text: '1500');
  final TextEditingController _foreignReceivedController =
      TextEditingController();
  String _selectedPayCurrency = 'IQD';
  final FocusNode _barcodeFocus = FocusNode();

  bool _loadingContext = true;
  bool _loadingCatalog = false;
  bool _submitting = false;
  bool _savingPrices = false;
  bool _saleSaved = false;
  bool _receivedEditedManually = false;
  bool _autoPrintOnEnter = true;
  bool _pricingTableMissing = false;
  RenmaThermalPaperWidth _paperWidth = RenmaThermalPaperWidth.mm80;

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _cartSectionKey = GlobalKey();
  final ValueNotifier<int> _cartDialogRevision = ValueNotifier<int>(0);
  bool _cartDialogOpen = false;
  double _ticketTopOffset = 0;
  RenmaThermalReceiptData? _lastReceiptData;
  String? _editingOldReceiptNumber;
  int _editingPriorPaidMinor = 0;
  String? _error;

  List<_PosContextRow> _contextRows = const <_PosContextRow>[];
  List<_PosCatalogRow> _catalog = const <_PosCatalogRow>[];
  List<_RecentSaleRow> _recentSales = const <_RecentSaleRow>[];
  bool _loadingRecentSales = false;
  Map<String, int> _savedPrices = const <String, int>{};
  Map<String, String> _saleSellerNames = const <String, String>{};
  Map<String, String> _saleEditorNames = const <String, String>{};
  Set<String> _blackedOutReceiptKeys = const <String>{};
  final List<_SaleLine> _cart = <_SaleLine>[];

  String? _pharmacyId;
  String? _paymentAccountId;

  @override
  void initState() {
    super.initState();
    RenmaPricingSync.revision.addListener(_onExternalPricesChanged);
    _scrollController.addListener(_onPosScroll);
    _loadContext();
  }

  @override
  void didUpdateWidget(covariant RenmaPharmacyLivePos oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshTick != oldWidget.refreshTick &&
        !_loadingContext &&
        !_loadingCatalog &&
        !_submitting &&
        _pharmacyId != null) {
      _loadCatalog(silent: true);
    }
  }

  @override
  void dispose() {
    RenmaPricingSync.revision.removeListener(_onExternalPricesChanged);
    _scrollController.removeListener(_onPosScroll);
    _scrollController.dispose();
    _cartDialogRevision.dispose();
    _search.dispose();
    _barcode.dispose();
    _customerName.dispose();
    _discount.dispose();
    _received.dispose();
    _usdRateController.dispose();
    _foreignReceivedController.dispose();
    _barcodeFocus.dispose();
    for (final line in _cart) {
      line.dispose();
    }
    super.dispose();
  }

  void _onExternalPricesChanged() {
    if (!mounted || _pharmacyId == null || _loadingContext) return;
    _loadSavedPrices(silent: true);
  }

  void _onPosScroll() {
    if (!mounted || !_scrollController.hasClients) return;
    final nextOffset = max(0.0, _scrollController.offset - 155.0);
    if ((nextOffset - _ticketTopOffset).abs() >= 2.0) {
      setState(() => _ticketTopOffset = nextOffset);
    }
  }

  void _notifyCartDialog() {
    if (_cartDialogOpen) {
      _cartDialogRevision.value++;
    }
  }

  void _scrollToCart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final cartCtx = _cartSectionKey.currentContext;
      if (cartCtx != null) {
        Scrollable.ensureVisible(
          cartCtx,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
          alignment: 0.08,
        );
      } else if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  Future<void> _openCartEditDialog() async {
    if (!mounted || _cartDialogOpen) return;
    _cartDialogOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) {
          return ValueListenableBuilder<int>(
            valueListenable: _cartDialogRevision,
            builder: (context, _, __) {
              final lang = _langOf(context);
              final today = _today;
              final previewTicket = _lastReceiptData ??
                  _buildTicketData(
                    lang: lang,
                    receiptNumber: _editingOldReceiptNumber ??
                        _tr(lang, 'پێشبینی', 'معاينة', 'PREVIEW'),
                    isPreview: _lastReceiptData == null,
                  );

              return Dialog(
                insetPadding: const EdgeInsets.all(16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: const BorderSide(
                    color: _navy,
                    width: 2.0,
                  ),
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 1180,
                    maxHeight: 760,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: const BoxDecoration(
                          color: _navy,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(18),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            const Icon(
                              Icons.shopping_cart_checkout_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _editingOldReceiptNumber != null
                                    ? _tr(
                                        lang,
                                        'دەستکاریکردنی سەبەتە و بلیت #$_editingOldReceiptNumber',
                                        'تعديل السلة والفاتورة #$_editingOldReceiptNumber',
                                        'Edit Cart & Ticket #$_editingOldReceiptNumber',
                                      )
                                    : _tr(
                                        lang,
                                        'سەبەتەی فرۆشتن و بلیتی زیندوو',
                                        'سلة المبيعات والفاتورة المباشرة',
                                        'Sale Cart & Live Ticket',
                                      ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: _tr(lang, 'داخستن', 'إغلاق', 'Close'),
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(14),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final wide = constraints.maxWidth >= 860;
                              final mainCol = Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  if (_editingOldReceiptNumber != null &&
                                      !_saleSaved) ...<Widget>[
                                    _editingReceiptBanner(lang),
                                    const SizedBox(height: 10),
                                  ],

                                  _currencySelectorBar(lang),
                                  const SizedBox(height: 10),
                                  _cartTable(lang, today),
                                  const SizedBox(height: 12),
                                  _inlineCheckoutAndLiveTicket(lang),
                                ],
                              );
                              final ticketCol = SizedBox(
                                width: wide ? 310 : double.infinity,
                                child: _liveTicketPreviewCard(
                                  lang,
                                  previewTicket,
                                  tall: false,
                                ),
                              );
                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    ticketCol,
                                    const SizedBox(width: 14),
                                    Expanded(child: mainCol),
                                  ],
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  mainCol,
                                  const SizedBox(height: 12),
                                  ticketCol,
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      _cartDialogOpen = false;
    }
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

  DateTime get _today {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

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

  void _recordSaleSellerName({
    String? saleId,
    String? receiptNumber,
    required String sellerName,
  }) {
    final cleanSeller = sellerName.trim();
    if (cleanSeller.isEmpty) return;
    final nextMap = Map<String, String>.from(_saleSellerNames);
    if (saleId != null && saleId.trim().isNotEmpty) {
      nextMap['id:${saleId.trim()}'] = cleanSeller;
    }
    if (receiptNumber != null && receiptNumber.trim().isNotEmpty) {
      nextMap['rec:${receiptNumber.trim().toLowerCase()}'] = cleanSeller;
    }
    if (!mounted) {
      _saleSellerNames = nextMap;
    } else {
      setState(() => _saleSellerNames = nextMap);
    }
  }

  String? _lookupRecordedSeller(_RecentSaleRow sale) {
    final fromRow = (sale.sellerName ?? '').trim();
    if (fromRow.isNotEmpty) return fromRow;
    final byId = _saleSellerNames['id:${sale.saleId.trim()}'];
    if (byId != null && byId.isNotEmpty) return byId;
    final byRec =
        _saleSellerNames['rec:${sale.receiptNumber.trim().toLowerCase()}'];
    if (byRec != null && byRec.isNotEmpty) return byRec;
    return null;
  }

  void _recordSaleEditor({
    String? saleId,
    String? receiptNumber,
    required String editorName,
  }) {
    final cleanEditor = editorName.trim();
    if (cleanEditor.isEmpty) return;
    final nextMap = Map<String, String>.from(_saleEditorNames);
    if (saleId != null && saleId.trim().isNotEmpty) {
      nextMap['id:${saleId.trim()}'] = cleanEditor;
    }
    if (receiptNumber != null && receiptNumber.trim().isNotEmpty) {
      nextMap['rec:${receiptNumber.trim().toLowerCase()}'] = cleanEditor;
    }
    if (!mounted) {
      _saleEditorNames = nextMap;
    } else {
      setState(() => _saleEditorNames = nextMap);
    }
  }

  String? _lookupRecordedEditor(_RecentSaleRow sale) {
    final byId = _saleEditorNames['id:${sale.saleId.trim()}'];
    if (byId != null && byId.isNotEmpty) return byId;
    final byRec =
        _saleEditorNames['rec:${sale.receiptNumber.trim().toLowerCase()}'];
    if (byRec != null && byRec.isNotEmpty) return byRec;
    return null;
  }

  void _markReceiptBlackedOut({String? saleId, String? receiptNumber}) {
    final nextSet = Set<String>.from(_blackedOutReceiptKeys);
    if (saleId != null && saleId.trim().isNotEmpty) {
      nextSet.add('id:${saleId.trim()}');
    }
    if (receiptNumber != null && receiptNumber.trim().isNotEmpty) {
      nextSet.add('rec:${receiptNumber.trim().toLowerCase()}');
    }
    if (!mounted) {
      _blackedOutReceiptKeys = nextSet;
    } else {
      setState(() => _blackedOutReceiptKeys = nextSet);
    }
  }

  bool _isReceiptBlackedOut(_RecentSaleRow sale) {
    final idKey = 'id:${sale.saleId.trim()}';
    final recKey = 'rec:${sale.receiptNumber.trim().toLowerCase()}';
    return _blackedOutReceiptKeys.contains(idKey) ||
        _blackedOutReceiptKeys.contains(recKey);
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

  String _formatTimeNow() {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)} '
        '${two(now.hour)}:${two(now.minute)}';
  }

  String get _currency => _activeContext?.baseCurrencyCode ?? 'IQD';
  String _money(int value) => '${_formatNumber(value)} $_currency';

  int _inCartQuantity(String packageId) {
    var total = 0;
    for (final line in _cart) {
      if (line.item.packageId == packageId) {
        total += max(0, line.quantity);
      }
    }
    return total;
  }

  int get _totalCartPackages =>
      _cart.fold<int>(0, (sum, line) => sum + max(0, line.quantity));

  Color _expiryColor(_PosExpiryBucket bucket) {
    switch (bucket) {
      case _PosExpiryBucket.expired:
        return _danger;
      case _PosExpiryBucket.days30:
        return _danger;
      case _PosExpiryBucket.days60:
        return _orange;
      case _PosExpiryBucket.days90:
        return _amber;
      case _PosExpiryBucket.safe:
        return _green;
      case _PosExpiryBucket.unknown:
        return _muted;
    }
  }

  Color _expirySurface(_PosExpiryBucket bucket) {
    switch (bucket) {
      case _PosExpiryBucket.expired:
        return const Color(0xFFFFEEF1);
      case _PosExpiryBucket.days30:
        return const Color(0xFFFFEFEF);
      case _PosExpiryBucket.days60:
        return const Color(0xFFFFF3E6);
      case _PosExpiryBucket.days90:
        return const Color(0xFFFFF8E1);
      case _PosExpiryBucket.safe:
        return _greenSoft;
      case _PosExpiryBucket.unknown:
        return const Color(0xFFF2F4F8);
    }
  }

  String? _expiryBadgeText(
    _PosCatalogRow item,
    DateTime today,
    RenmaAppLanguage lang,
  ) {
    final days = item.daysUntilExpiry(today);
    if (days == null) return null;
    if (days < 0) {
      return _tr(lang, 'بەسەرچوو', 'منتهي', 'Expired');
    }
    if (days == 0) {
      return _tr(lang, 'ئەمڕۆ بەسەردەچێت', 'ينتهي اليوم', 'Expires today');
    }
    if (days <= 90) {
      return _tr(lang, '$days ڕۆژ ماوە', 'متبقي $days يوم', '${days}d left');
    }
    return null;
  }

  List<_PosContextRow> get _pharmacies {
    final unique = <String, _PosContextRow>{};
    for (final row in _contextRows) {
      unique.putIfAbsent(row.pharmacyId, () => row);
    }
    return unique.values.toList(growable: false);
  }

  List<_PosContextRow> get _paymentAccounts => _contextRows
      .where(
        (row) => row.pharmacyId == _pharmacyId && row.paymentAccountId != null,
      )
      .toList(growable: false);

  _PosContextRow? get _activeContext {
    for (final row in _contextRows) {
      if (row.pharmacyId == _pharmacyId) return row;
    }
    return null;
  }

  int get _grossTotal =>
      _cart.fold<int>(0, (sum, line) => sum + line.lineTotalMinor);

  int get _discountMinor {
    final value = int.tryParse(_discount.text.trim()) ?? 0;
    return value.clamp(0, _grossTotal).toInt();
  }

  int get _netTotal => max(0, _grossTotal - _discountMinor);
  int get _receivedMinor => max(0, int.tryParse(_received.text.trim()) ?? 0);
  int get _changeMinor => max(0, _receivedMinor - _netTotal);

  int get _activeExchangeRate {
    if (_selectedPayCurrency == 'USD') {
      return max(1, int.tryParse(_usdRateController.text.trim()) ?? 1500);
    }
    return 1;
  }

  TextEditingController get _activeRateController => _usdRateController;

  double get _netTotalInSelectedCurrency {
    if (_selectedPayCurrency == 'IQD') return _netTotal.toDouble();
    return _netTotal / _activeExchangeRate;
  }

  double get _foreignReceivedAmount =>
      double.tryParse(_foreignReceivedController.text.trim()) ?? 0.0;

  int get _foreignReceivedAsIqd =>
      (_foreignReceivedAmount * _activeExchangeRate).round();

  String _formatForeign(double value) => value.toStringAsFixed(2);

  void _syncForeignToIqd() {
    if (_selectedPayCurrency == 'IQD') return;
    final raw = _foreignReceivedController.text.trim();
    if (raw.isEmpty) {
      _receivedEditedManually = false;
      _syncAutoReceived();
      return;
    }
    final amount = double.tryParse(raw);
    if (amount != null && amount >= 0) {
      final iqd = (amount * _activeExchangeRate).round();
      _receivedEditedManually = true;
      _received.text = '$iqd';
    }
  }

  void _syncAutoReceived() {
    if (_receivedEditedManually || _saleSaved) return;
    final target = _cart.isEmpty ? '' : _netTotal.toString();
    if (_received.text != target) {
      _received.text = target;
      _received.selection = TextSelection.collapsed(offset: target.length);
    }
  }

  Future<void> _loadContext() async {
    final lang = _readLang();

    if (_client.auth.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _loadingContext = false;
        _error = _tr(
          lang,
          'هەژمارەکەت چووەتە دەرەوە. دووبارە بچۆ ژوورەوە.',
          'تم تسجيل خروج حسابك. يرجى تسجيل الدخول مرة أخرى.',
          'Your account is signed out. Please log in again.',
        );
      });
      return;
    }

    setState(() {
      _loadingContext = true;
      _error = null;
    });

    try {
      final raw = await _client.rpc('renma_pharmacy_pos_context_v1');
      final rows = _mapRows(raw).map(_PosContextRow.fromMap).toList();
      if (!mounted) return;

      if (rows.isEmpty) {
        setState(() {
          _contextRows = const <_PosContextRow>[];
          _pharmacyId = null;
          _paymentAccountId = null;
          _catalog = const <_PosCatalogRow>[];
          _savedPrices = const <String, int>{};
          _loadingContext = false;
          _error = _tr(
            _readLang(),
            'هیچ دەرمانخانە/کارمەندێکی LIVE بۆ ئەم هەژمارە نەدۆزرایەوە.',
            'لم يتم العثور على صيدلية/موظف LIVE لهذا الحساب.',
            'No LIVE pharmacy or staff record found for this account.',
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
        _loadingContext = false;
      });
      await Future.wait<void>(<Future<void>>[
        _loadCatalog(),
        _loadRecentSales(silent: true),
      ]);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(() {
        _loadingContext = false;
        _error =
            '${_tr(currentLang, 'نەتوانرا POS ـی LIVE باربکرێت', 'تعذر تحميل نقطة البيع LIVE', 'Could not load LIVE POS')}: $error';
      });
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
      _catalog = const <_PosCatalogRow>[];
      _savedPrices = const <String, int>{};
      _error = null;
      _customerName.clear();
      _discount.text = '0';
      _received.clear();
      _receivedEditedManually = false;
      _saleSaved = false;
      _lastReceiptData = null;
      _editingOldReceiptNumber = null;
      _editingPriorPaidMinor = 0;
      _recentSales = const <_RecentSaleRow>[];
    });
    await Future.wait<void>(<Future<void>>[
      _loadCatalog(),
      _loadRecentSales(silent: true),
    ]);
  }

  Future<void> _loadSavedPrices({bool silent = true}) async {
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

      if (!mounted) return;
      setState(() {
        _savedPrices = map;
        _pricingTableMissing = false;
      });
    } catch (error) {
      if (!mounted) return;
      final msg = error.toString().toLowerCase();
      final missing = msg.contains('renma_pharmacy_package_prices') ||
          msg.contains('42p01') ||
          msg.contains('does not exist') ||
          msg.contains('could not find the table');
      if (missing) {
        setState(() => _pricingTableMissing = true);
      } else if (!silent) {
        _showMessage(error.toString());
      }
    }
  }

  Future<void> _loadCatalog({bool silent = false}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _loadingCatalog) return;

    if (!silent) {
      setState(() {
        _loadingCatalog = true;
        _error = null;
      });
    } else {
      _loadingCatalog = true;
    }

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _client.rpc(
          'renma_pharmacy_pos_catalog_v1',
          params: <String, dynamic>{
            'p_pharmacy_id': pharmacyId,
            'p_search': _search.text.trim(),
            'p_limit': 200,
            'p_offset': 0,
          },
        ),
        _fetchPricesSafe(pharmacyId),
      ]);

      final rows = _mapRows(results[0])
          .map(_PosCatalogRow.fromMap)
          .where((item) => item.availablePackages > 0)
          .toList();
      final priceResult = results[1] as _PriceFetchResult;
      if (!mounted) return;

      if (_cart.isNotEmpty) {
        final byPackage = <String, _PosCatalogRow>{
          for (final r in rows) r.packageId: r,
        };
        for (final line in _cart) {
          final updated = byPackage[line.item.packageId];
          if (updated != null) {
            line.item = updated;
          }
        }
      }

      setState(() {
        _catalog = rows;
        if (priceResult.prices != null) {
          _savedPrices = priceResult.prices!;
          _pricingTableMissing = false;
        } else if (priceResult.tableMissing) {
          _pricingTableMissing = true;
        }
        _loadingCatalog = false;
      });
    } catch (error) {
      if (!mounted) return;
      final lang = _readLang();
      setState(() {
        _loadingCatalog = false;
        if (!silent) {
          _error =
              '${_tr(lang, 'نەتوانرا لیستی دەرمانەکان بخوێندرێتەوە', 'تعذر تحميل قائمة الأدوية', 'Could not load medicines catalog')}: $error';
        }
      });
    }
  }

  Future<_PriceFetchResult> _fetchPricesSafe(String pharmacyId) async {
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
      return _PriceFetchResult(prices: map, tableMissing: false);
    } catch (error) {
      final msg = error.toString().toLowerCase();
      final missing = msg.contains('renma_pharmacy_package_prices') ||
          msg.contains('42p01') ||
          msg.contains('does not exist') ||
          msg.contains('could not find the table');
      return _PriceFetchResult(prices: null, tableMissing: missing);
    }
  }

  Future<bool> _saveSinglePackagePrice(String packageId, int newPrice) async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || !_isOwner) {
      _showMessage(
        _tr(
          lang,
          'تەنها خاوەنی دەرمانخانە دەسەڵاتی گۆڕینی نرخەکانی هەیە.',
          'فقط مالك الصيدلية لديه صلاحية تعديل الأسعار.',
          'Only the pharmacy owner has permission to change prices.',
        ),
      );
      return false;
    }

    setState(() => _savingPrices = true);
    try {
      final userId = _client.auth.currentUser?.id;
      await _client.from('renma_pharmacy_package_prices').upsert(
        <String, dynamic>{
          'pharmacy_id': pharmacyId,
          'package_id': packageId,
          'selling_price_minor': newPrice,
          if (userId != null) 'updated_by': userId,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'pharmacy_id,package_id',
      );

      if (!mounted) return true;
      final updated = Map<String, int>.from(_savedPrices);
      if (newPrice > 0) {
        updated[packageId] = newPrice;
      } else {
        updated.remove(packageId);
      }

      if (!_saleSaved) {
        for (final line in _cart) {
          if (line.item.packageId == packageId && newPrice > 0) {
            line.setPrice(newPrice);
          }
        }
        _syncAutoReceived();
      }

      setState(() {
        _savedPrices = updated;
        _pricingTableMissing = false;
      });
      RenmaPricingSync.notifyUpdated();
      String itemLabel = packageId;
      for (final row in _catalog) {
        if (row.packageId == packageId) {
          itemLabel = row.tradeName;
          break;
        }
      }
      await RenmaSellerSession.logActivity(
        client: _client,
        pharmacyId: pharmacyId,
        actorName: _activeSellerName,
        actorRole: _activeSellerRole,
        actionType: 'price_change',
        referenceNo: itemLabel,
        amountMinor: newPrice,
        itemsCount: 1,
        currencyCode: _currency,
        notes: '$itemLabel → ${_money(newPrice)}',
      );
      return true;
    } catch (error) {
      if (!mounted) return false;
      final msg = error.toString().toLowerCase();
      if (msg.contains('renma_pharmacy_package_prices') ||
          msg.contains('42p01') ||
          msg.contains('does not exist')) {
        setState(() => _pricingTableMissing = true);
        _showMessage(
          _tr(
            lang,
            'سەرەتا فایلی renma_pharmacy_pricing.sql لە Supabase ڕەن بکە بۆ خەزنکردنی نرخەکان.',
            'يرجى تشغيل ملف renma_pharmacy_pricing.sql في Supabase أولاً لحفظ الأسعار.',
            'Please run renma_pharmacy_pricing.sql in Supabase first to save prices.',
          ),
        );
      } else {
        _showMessage(
          '${_tr(lang, 'نرخ خەزن نەکرا', 'تعذر حفظ السعر', 'Could not save price')}: $error',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _savingPrices = false);
    }
  }

  Future<void> _openOwnerSinglePriceDialog(_PosCatalogRow item) async {
    final lang = _readLang();
    if (!_isOwner) {
      _showMessage(
        _tr(
          lang,
          'تەنها خاوەنی دەرمانخانە دەتوانێت نرخ زیاد یان کەم بکات.',
          'فقط مالك الصيدلية يمكنه زيادة أو تقليل الأسعار.',
          'Only the pharmacy owner can increase or decrease prices.',
        ),
      );
      return;
    }

    final currentPrice = _savedPrices[item.packageId] ?? 0;
    final newPrice = await showDialog<int>(
      context: context,
      builder: (dialogContext) => _OwnerPriceEditorDialog(
        lang: lang,
        tradeName: item.tradeName,
        packageName: item.packageName,
        currentPrice: currentPrice,
        currency: _currency,
      ),
    );

    if (newPrice == null || newPrice <= 0 || !mounted) return;
    final ok = await _saveSinglePackagePrice(item.packageId, newPrice);
    if (ok && mounted) {
      _showMessage(
        _tr(
          lang,
          'نرخی «${item.tradeName}» نوێکرایەوە بۆ ${_money(newPrice)}.',
          'تم تحديث سعر «${item.tradeName}» إلى ${_money(newPrice)}.',
          'Updated "${item.tradeName}" price to ${_money(newPrice)}.',
        ),
      );
    }
  }

  Future<void> _openOwnerBulkPricingDialog() async {
    final lang = _readLang();
    if (!_isOwner) {
      _showMessage(
        _tr(
          lang,
          'تەنها خاوەنی دەرمانخانە دەسەڵاتی گۆڕینی بەکۆمەڵی نرخەکانی هەیە.',
          'فقط مالك الصيدلية لديه صلاحية تعديل الأسعار جماعياً.',
          'Only the pharmacy owner can bulk-adjust prices.',
        ),
      );
      return;
    }

    final pricedItems = _catalog
        .where((item) => (_savedPrices[item.packageId] ?? 0) > 0)
        .toList(growable: false);

    if (pricedItems.isEmpty) {
      _showMessage(
        _tr(
          lang,
          'هێشتا هیچ دەرمانێک نرخی جێگیری بۆ دانەنراوە. سەرەتا نرخی دەرمانەکان لە خشتەکە دابنێ.',
          'لا توجد أدوية بأسعار محفوظة بعد. يرجى تحديد الأسعار من الجدول أولاً.',
          'No saved prices yet. Set individual medicine prices from the table first.',
        ),
      );
      return;
    }

    final result = await showDialog<_BulkPriceChange>(
      context: context,
      builder: (dialogContext) => _OwnerBulkPriceDialog(
        lang: lang,
        itemCount: pricedItems.length,
        currency: _currency,
      ),
    );

    if (result == null || !mounted) return;

    final pharmacyId = _pharmacyId;
    if (pharmacyId == null) return;

    setState(() => _savingPrices = true);
    try {
      final userId = _client.auth.currentUser?.id;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final payload = <Map<String, dynamic>>[];
      final updatedMap = Map<String, int>.from(_savedPrices);

      for (final item in pricedItems) {
        final oldPrice = _savedPrices[item.packageId] ?? 0;
        if (oldPrice <= 0) continue;
        final nextPrice = result.compute(oldPrice);
        updatedMap[item.packageId] = nextPrice;
        payload.add(<String, dynamic>{
          'pharmacy_id': pharmacyId,
          'package_id': item.packageId,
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
      if (!_saleSaved) {
        for (final line in _cart) {
          final fresh = updatedMap[line.item.packageId];
          if (fresh != null && fresh > 0) {
            line.setPrice(fresh);
          }
        }
        _syncAutoReceived();
      }
      setState(() {
        _savedPrices = updatedMap;
        _pricingTableMissing = false;
      });
      RenmaPricingSync.notifyUpdated();
      await RenmaSellerSession.logActivity(
        client: _client,
        pharmacyId: pharmacyId,
        actorName: _activeSellerName,
        actorRole: _activeSellerRole,
        actionType: 'price_change',
        referenceNo: 'BULK-${payload.length}',
        amountMinor: 0,
        itemsCount: payload.length,
        currencyCode: _currency,
        notes:
            '${result.isIncrease ? '+' : '-'}${result.amount}${result.isPercent ? '%' : ' $_currency'} (${payload.length} items)',
      );
      _showMessage(
        _tr(
          lang,
          'نرخی ${payload.length} دەرمان بە سەرکەوتوویی نوێکرایەوە.',
          'تم تحديث أسعار ${payload.length} دواء بنجاح.',
          'Successfully updated prices for ${payload.length} items.',
        ),
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        '${_tr(lang, 'نەتوانرا نرخەکان نوێ بکرێنەوە', 'تعذر تحديث الأسعار', 'Could not update prices')}: $error',
      );
    } finally {
      if (mounted) setState(() => _savingPrices = false);
    }
  }

  // ==========================================================================
  // RECENT SALES: VOID (FULL RETURN) & EDIT-IN-CART (ADD/REMOVE/CHANGE PRICE)
  // ==========================================================================

  Future<void> _loadRecentSales({bool silent = false}) async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _loadingRecentSales) return;
    if (!silent && mounted) {
      setState(() => _loadingRecentSales = true);
    } else {
      _loadingRecentSales = true;
    }
    try {
      final raw = await _client.rpc(
        'renma_pharmacy_recent_sales_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_limit': 25,
        },
      );
      final rows = raw is List
          ? raw
              .whereType<Map>()
              .map((r) => _RecentSaleRow.fromMap(Map<String, dynamic>.from(r)))
              .toList(growable: false)
          : const <_RecentSaleRow>[];
      final seededSellers = Map<String, String>.from(_saleSellerNames);
      for (final r in rows) {
        final existing = (r.sellerName ?? '').trim();
        if (existing.isNotEmpty) {
          if (r.saleId.trim().isNotEmpty) {
            seededSellers.putIfAbsent('id:${r.saleId.trim()}', () => existing);
          }
          if (r.receiptNumber.trim().isNotEmpty) {
            seededSellers.putIfAbsent(
              'rec:${r.receiptNumber.trim().toLowerCase()}',
              () => existing,
            );
          }
        }
      }
      try {
        final logsRaw = await _client
            .from('renma_pharmacy_staff_activity_logs')
            .select('reference_no, actor_name')
            .eq('pharmacy_id', pharmacyId)
            .eq('action_type', 'sale')
            .limit(80);
        for (final row in _mapRows(logsRaw)) {
          final refNo =
              (row['reference_no'] ?? '').toString().trim().toLowerCase();
          final actor = (row['actor_name'] ?? '').toString().trim();
          if (refNo.isNotEmpty && actor.isNotEmpty) {
            seededSellers.putIfAbsent('rec:$refNo', () => actor);
          }
        }
        final allLogsRaw = await _client
            .from('renma_pharmacy_staff_activity_logs')
            .select('reference_no, actor_name, action_type')
            .eq('pharmacy_id', pharmacyId)
            .inFilter('action_type', <String>['sale_edit', 'sale_return'])
            .limit(120);
        final seededEditors = Map<String, String>.from(_saleEditorNames);
        final seededBlackedOut = Set<String>.from(_blackedOutReceiptKeys);
        for (final row in _mapRows(allLogsRaw)) {
          final refNo =
              (row['reference_no'] ?? '').toString().trim().toLowerCase();
          final actor = (row['actor_name'] ?? '').toString().trim();
          final actType = (row['action_type'] ?? '').toString().trim();
          if (refNo.isNotEmpty && actor.isNotEmpty && actType == 'sale_edit') {
            seededEditors['rec:$refNo'] = actor;
          }
          if (refNo.isNotEmpty && actType == 'sale_return') {
            seededBlackedOut.add('rec:$refNo');
          }
        }
        _saleEditorNames = seededEditors;
        _blackedOutReceiptKeys = seededBlackedOut;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _saleSellerNames = seededSellers;
        _recentSales = rows;
        _loadingRecentSales = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingRecentSales = false);
    }
  }

  void _printRecentSale(_RecentSaleRow sale) {
    final lang = _readLang();
    final ctx = _activeContext;
    final items = sale.items.map((it) {
      final qty = max(1, it.packageCount);
      final unitPrice = (it.lineTotalBaseMinor / qty).round();
      return RenmaReceiptLineItem(
        name: it.tradeName,
        packageName: it.packageName,
        quantity: qty,
        unitPriceMinor: unitPrice,
        lineTotalMinor: it.lineTotalBaseMinor,
      );
    }).toList(growable: false);

    final ticket = RenmaThermalReceiptData(
      pharmacyName: ctx?.pharmacyName.isNotEmpty == true
          ? ctx!.pharmacyName
          : 'RENMA Pharmacy',
      cashierName: _lookupRecordedSeller(sale) ?? _activeSellerName,
      receiptNumber: sale.receiptNumber,
      dateTime: sale.createdAt ?? DateTime.now(),
      currency: _currency,
      items: items,
      grossTotalMinor: sale.subtotalBaseMinor,
      discountMinor: sale.discountBaseMinor,
      netTotalMinor: sale.totalBaseMinor,
      receivedMinor: sale.cashPaidBaseMinor,
      changeMinor: max(0, sale.cashPaidBaseMinor - sale.totalBaseMinor),
      lang: lang,
      paperWidth: _paperWidth,
      isPreview: false,
    );
    _printTicket(ticket);
  }

  Future<void> _openRecentSalesDialog() async {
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

    final action = await showDialog<_RecentSaleAction>(
      context: context,
      builder: (dialogContext) => _RecentSalesDialog(
        client: _client,
        pharmacyId: pharmacyId,
        currency: _currency,
        lang: lang,
        formatNumber: _formatNumber,
        onPrintSale: _printRecentSale,
      ),
    );

    if (action == null || !mounted) return;

    if (action.mode == _RecentSaleActionMode.voidOnly) {
      await _voidSale(
        action.sale,
        reason: action.reason ?? 'Customer return',
        loadIntoCart: false,
      );
    } else if (action.mode == _RecentSaleActionMode.editInCart) {
      await _voidSale(
        action.sale,
        reason: action.reason ?? 'Edited / Replaced in POS',
        loadIntoCart: true,
      );
    }
  }

  Future<void> _voidSale(
    _RecentSaleRow sale, {
    required String reason,
    required bool loadIntoCart,
  }) async {
    final lang = _readLang();
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _submitting) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      await _client.rpc(
        'renma_pharmacy_void_sale_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_sale_id': sale.saleId,
          'p_reason': reason,
          'p_request_key': _uuidV4(),
        },
      );

      final summaryNames = sale.items
          .take(4)
          .map((i) => '${i.tradeName} ×${i.packageCount}')
          .join('، ');
      final extra = sale.items.length > 4 ? ' (+${sale.items.length - 4})' : '';
      final totalPkgs =
          sale.items.fold<int>(0, (sum, i) => sum + i.packageCount);

      await RenmaSellerSession.logActivity(
        client: _client,
        pharmacyId: pharmacyId,
        actorName: _activeSellerName,
        actorRole: _activeSellerRole,
        actionType: loadIntoCart ? 'sale_edit' : 'sale_return',
        referenceNo: sale.receiptNumber,
        amountMinor: -sale.totalBaseMinor,
        discountMinor: 0,
        itemsCount: totalPkgs,
        currencyCode: _currency,
        notes: '${loadIntoCart ? 'Edit' : 'Return'}: $summaryNames$extra',
      );

      if (loadIntoCart) {
        _recordSaleEditor(
          saleId: sale.saleId,
          receiptNumber: sale.receiptNumber,
          editorName: _activeSellerName,
        );
      } else {
        _markReceiptBlackedOut(
          saleId: sale.saleId,
          receiptNumber: sale.receiptNumber,
        );
      }
      widget.onSaleCompleted?.call();

      // Clear search filter so restored items are present in _catalog
      if (loadIntoCart && _search.text.trim().isNotEmpty) {
        _search.clear();
      }
      await Future.wait<void>(<Future<void>>[
        _loadCatalog(silent: true),
        _loadRecentSales(silent: true),
      ]);

      if (!mounted) return;

      if (!loadIntoCart) {
        _showMessage(
          _tr(
            lang,
            'وەسڵی #${sale.receiptNumber} هەڵوەشێنرایەوە و دەرمانەکان گەڕانەوە کۆگا. پارەی گەڕاوە بۆ مشتەری: ${_money(sale.cashPaidBaseMinor)}.',
            'تم إلغاء الفاتورة #${sale.receiptNumber} وإرجاع الأدوية للمخزون. المبلغ المرتجع للعميل: ${_money(sale.cashPaidBaseMinor)}.',
            'Receipt #${sale.receiptNumber} voided and stock restored. Refund to customer: ${_money(sale.cashPaidBaseMinor)}.',
          ),
        );
        return;
      }

      // Load old sale items into cart so cashier/owner can add, reduce, remove, or change prices
      _clearCart();
      final byPackage = <String, _PosCatalogRow>{
        for (final row in _catalog) row.packageId: row,
      };

      final missingItems = <String>[];
      for (final oldItem in sale.items) {
        final catalogItem = byPackage[oldItem.packageId];
        if (catalogItem == null) {
          missingItems.add(oldItem.tradeName);
          continue;
        }
        final qty = max(1, oldItem.packageCount);
        final unitPrice = max(1, (oldItem.lineTotalBaseMinor / qty).round());
        final line = _SaleLine(
          item: catalogItem,
          quantity: min(qty, max(1, catalogItem.availablePackages)),
          unitPriceMinor: unitPrice,
          hasSavedPrice: (_savedPrices[catalogItem.packageId] ?? 0) > 0,
        );
        line.quantityController.addListener(_refreshTotals);
        line.priceController.addListener(_refreshTotals);
        _cart.add(line);
      }

      _discount.text = '${sale.discountBaseMinor}';
      _receivedEditedManually = false;
      setState(() {
        _saleSaved = false;
        _lastReceiptData = null;
        _editingOldReceiptNumber = sale.receiptNumber;
        _editingPriorPaidMinor = sale.cashPaidBaseMinor;
      });
      _syncAutoReceived();
      if (mounted) {
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openCartEditDialog();
        });
      }

      if (missingItems.isNotEmpty) {
        _showMessage(
          _tr(
            lang,
            'وەسڵی #${sale.receiptNumber} خرایە سەبەتە، بەڵام ئەم دەرمانانە لە کاتەلۆگ نەدۆزرانەوە: ${missingItems.join('، ')}',
            'تم تحميل الفاتورة #${sale.receiptNumber} إلى السلة، لكن لم يتم العثور على: ${missingItems.join('، ')}',
            'Loaded receipt #${sale.receiptNumber} to cart, but missing from catalog: ${missingItems.join(', ')}',
          ),
        );
      } else {
        _showMessage(
          _tr(
            lang,
            'وەسڵی #${sale.receiptNumber} هەڵوەشێنرایەوە و خرایە ناو سەبەتە — ئێستا دەتوانیت زیاد و کەم بکەیت یان نرخ بگۆڕیت.',
            'تم إلغاء الفاتورة #${sale.receiptNumber} وتحميلها للسلة — يمكنك الآن الإضافة أو الحذف أو تعديل الأسعار.',
            'Receipt #${sale.receiptNumber} voided & loaded into cart — you can now add, remove, or edit prices.',
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      _showMessage(
        '${_tr(lang, 'نەتوانرا وەسڵەکە هەڵبوەشێنرێتەوە', 'تعذر إلغاء الفاتورة', 'Could not void receipt')}: $error',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _onBarcodeFieldSubmitted(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) {
      if (_cart.isNotEmpty && !_saleSaved && !_submitting) {
        await _submitSale();
      } else if (_saleSaved && _lastReceiptData != null) {
        _printTicket(_lastReceiptData!);
      }
      return;
    }
    await _scanBarcode(code);
  }

  Future<void> _scanBarcode(String rawCode) async {
    final code = rawCode.trim();
    if (code.isEmpty) return;

    _PosCatalogRow? found;
    for (final item in _catalog) {
      if ((item.barcode ?? '').trim() == code) {
        found = item;
        break;
      }
    }

    if (found == null) {
      final lang = _readLang();
      _showMessage(
        _tr(
          lang,
          'بارکۆدی «$code» لە کۆگای فرۆشتندا نەدۆزرایەوە.',
          'لم يتم العثور على الباركود «$code» في مخزون البيع.',
          'Barcode "$code" was not found in available stock.',
        ),
      );
      return;
    }

    await _addToCart(found, fromBarcode: true);
    _barcode.clear();
    if (mounted) {
      FocusScope.of(context).requestFocus(_barcodeFocus);
    }
  }

  Future<void> _addToCart(
    _PosCatalogRow item, {
    bool fromBarcode = false,
  }) async {
    if (_submitting || _saleSaved) return;
    final lang = _readLang();
    final today = _today;

    if (item.bucket(today) == _PosExpiryBucket.expired) {
      _showMessage(
        _tr(
          lang,
          'فرۆشتن ڕەتکرایەوە: ئەم دەرمانە بەسەرچووە (${item.nextExpiryDate ?? ''}) و ناتوانرێت بفرۆشرێت.',
          'تم رفض البيع: هذا الدواء منتهي الصلاحية (${item.nextExpiryDate ?? ''}) ولا يمكن بيعه.',
          'Sale blocked: This medicine is expired (${item.nextExpiryDate ?? ''}) and cannot be sold.',
        ),
      );
      return;
    }

    if (item.availablePackages <= 0) {
      _showMessage(
        _tr(
          lang,
          'ئەم دەرمانە لە کۆگادا نەماوە (٠ پاکەت).',
          'هذا الدواء غير متوفر في المخزون (0 علبة).',
          'This medicine is out of stock (0 packages).',
        ),
      );
      return;
    }

    for (final existing in _cart) {
      if (existing.item.medicineId == item.medicineId &&
          existing.item.packageId != item.packageId) {
        _showMessage(
          _tr(
            lang,
            'بۆ پاراستنی FEFO، لە یەک فرۆشتندا تەنها یەک جۆری پاکەت بۆ هەر دەرمانێک هەڵبژێرە.',
            'للحفاظ على FEFO، اختر نوع علبة واحد فقط لكل دواء في نفس البيع.',
            'To protect FEFO, select only one package type per medicine in a single sale.',
          ),
        );
        return;
      }
    }

    for (final existing in _cart) {
      if (existing.item.packageId == item.packageId) {
        final next = existing.quantity + 1;
        if (next > item.availablePackages) {
          _showMessage(
            _tr(
              lang,
              'بڕی زیاتر لە کۆگای بەردەست نییە (لە کۆگا: ${item.availablePackages}).',
              'الكمية تتجاوز المخزون المتاح (المتوفر: ${item.availablePackages}).',
              'Quantity exceeds available stock (in stock: ${item.availablePackages}).',
            ),
          );
          return;
        }
        existing.setQuantity(next);
        _syncAutoReceived();
        if (mounted) setState(() {});
        return;
      }
    }

    final savedPrice = _savedPrices[item.packageId] ?? 0;
    int? chosenPrice;
    bool saveAsDefault = false;

    if (savedPrice > 0) {
      chosenPrice = savedPrice;
    } else {
      final daysLeft = item.daysUntilExpiry(today);
      final dialogResult = await showDialog<_PriceDialogResult>(
        context: context,
        builder: (dialogContext) => _SaleUnitPriceDialog(
          lang: lang,
          tradeName: item.tradeName,
          packageName: item.packageName,
          availablePackages: item.availablePackages,
          currency: _currency,
          fromBarcode: fromBarcode,
          isOwner: _isOwner,
          nextExpiryDate: item.nextExpiryDate,
          daysUntilExpiry: daysLeft,
        ),
      );

      if (dialogResult == null || dialogResult.price <= 0 || !mounted) return;
      chosenPrice = dialogResult.price;
      saveAsDefault = _isOwner && dialogResult.saveAsDefault;
    }

    if (saveAsDefault) {
      await _saveSinglePackagePrice(item.packageId, chosenPrice);
      if (!mounted) return;
    }

    final line = _SaleLine(
      item: item,
      quantity: 1,
      unitPriceMinor: chosenPrice,
      hasSavedPrice: savedPrice > 0 || saveAsDefault,
    );
    line.quantityController.addListener(_refreshTotals);
    line.priceController.addListener(_refreshTotals);

    setState(() => _cart.add(line));
    _syncAutoReceived();
    if (mounted) setState(() {});
  }

  void _refreshTotals() {
    _syncAutoReceived();
    if (mounted) {
      setState(() {});
      _notifyCartDialog();
    }
  }

  void _changeQuantity(_SaleLine line, int delta) {
    if (_submitting || _saleSaved) return;
    final next = line.quantity + delta;
    if (next < 1 || next > line.item.availablePackages) return;
    line.setQuantity(next);
    _syncAutoReceived();
    setState(() {});
    _notifyCartDialog();
  }

  void _removeLine(_SaleLine line) {
    if (_submitting || _saleSaved) return;
    setState(() => _cart.remove(line));
    line.dispose();
    _syncAutoReceived();
    if (mounted) {
      setState(() {});
      _notifyCartDialog();
    }
  }

  void _clearCart() {
    for (final line in _cart) {
      line.dispose();
    }
    _cart.clear();
  }

  void _startNewSale() {
    _clearCart();
    _search.clear();
    _barcode.clear();
    _customerName.clear();
    _discount.text = '0';
    _received.clear();
    _foreignReceivedController.clear();
    setState(() {
      _receivedEditedManually = false;
      _saleSaved = false;
      _lastReceiptData = null;
      _editingOldReceiptNumber = null;
      _editingPriorPaidMinor = 0;
      _error = null;
    });
    _notifyCartDialog();
    if (mounted) {
      FocusScope.of(context).requestFocus(_barcodeFocus);
    }
  }

  bool _validateCart(RenmaAppLanguage lang) {
    if (_cart.isEmpty) {
      _showMessage(
        _tr(lang, 'سەبەتەی فرۆشتن بەتاڵە.', 'سلة المبيعات فارغة.', 'Sale cart is empty.'),
      );
      return false;
    }
    final today = _today;
    for (final line in _cart) {
      if (line.item.bucket(today) == _PosExpiryBucket.expired) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: بەسەرچووە (${line.item.nextExpiryDate ?? ''}) و فرۆشتنی قەدەغەیە. تکایە لە سەبەتە لایببە.',
            '${line.item.tradeName}: منتهي الصلاحية (${line.item.nextExpiryDate ?? ''}) ويُمنع بيعه. يرجى إزالته من السلة.',
            '${line.item.tradeName}: expired (${line.item.nextExpiryDate ?? ''}) and cannot be sold. Please remove it from cart.',
          ),
        );
        return false;
      }
      if (line.quantity <= 0) {
        _showMessage(
          _tr(
            lang,
            'ژمارەی فرۆشتن دەبێت لە سفر زیاتر بێت.',
            'يجب أن تكون الكمية أكبر من صفر.',
            'Quantity must be greater than zero.',
          ),
        );
        return false;
      }
      if (line.quantity > line.item.availablePackages) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: بڕەکە لە کۆگای بەردەست (${line.item.availablePackages}) زیاترە.',
            '${line.item.tradeName}: الكمية أكبر من المخزون المتاح (${line.item.availablePackages}).',
            '${line.item.tradeName}: quantity exceeds available stock (${line.item.availablePackages}).',
          ),
        );
        return false;
      }
      if (line.unitPriceMinor <= 0) {
        _showMessage(
          _tr(
            lang,
            '${line.item.tradeName}: نرخی فرۆشتن بنووسە.',
            '${line.item.tradeName}: أدخل سعر البيع.',
            '${line.item.tradeName}: enter a sale price.',
          ),
        );
        return false;
      }
    }
    return true;
  }

  RenmaThermalReceiptData _buildTicketData({
    required RenmaAppLanguage lang,
    required String receiptNumber,
    required bool isPreview,
    int? overrideNetTotal,
    int? overrideReceived,
    int? overrideChange,
  }) {
    final ctx = _activeContext;
    final net = overrideNetTotal ?? _netTotal;
    final received =
        overrideReceived ?? (_receivedMinor > 0 ? _receivedMinor : net);
    final change = overrideChange ?? max(0, received - net);

    final customerText = _customerName.text.trim();
    final customerDisplay = customerText.isEmpty
        ? _tr(lang, 'کڕیاری گشتی', 'عميل عام', 'Walk-in')
        : customerText;
    final cashierWithCustomer =
        '$_activeSellerName • ${_tr(lang, 'کڕیار', 'العميل', 'Customer')}: $customerDisplay';

    return RenmaThermalReceiptData(
      pharmacyName: ctx?.pharmacyName.isNotEmpty == true
          ? ctx!.pharmacyName
          : 'RENMA Pharmacy',
      cashierName: cashierWithCustomer,
      receiptNumber: receiptNumber,
      dateTime: DateTime.now(),
      currency: _currency,
      items: _cart
          .map(
            (line) => RenmaReceiptLineItem(
              name: line.item.tradeName,
              packageName: line.item.packageName,
              quantity: line.quantity,
              unitPriceMinor: line.unitPriceMinor,
              lineTotalMinor: line.lineTotalMinor,
            ),
          )
          .toList(growable: false),
      grossTotalMinor: _grossTotal,
      discountMinor: _discountMinor,
      netTotalMinor: net,
      receivedMinor: received,
      changeMinor: change,
      lang: lang,
      paperWidth: _paperWidth,
      isPreview: isPreview,
    );
  }

  void _printTicket(RenmaThermalReceiptData ticket) {
    final lang = _readLang();
    final printableTicket = RenmaThermalReceiptData(
      pharmacyName: ticket.pharmacyName,
      cashierName: (_customerName.text.trim().isNotEmpty &&
              !ticket.cashierName.contains(_customerName.text.trim()))
          ? '${ticket.cashierName} • ${_tr(lang, 'کڕیار', 'العميل', 'Customer')}: ${_customerName.text.trim()}'
          : ticket.cashierName,
      receiptNumber: ticket.receiptNumber,
      dateTime: ticket.dateTime,
      currency: ticket.currency,
      items: ticket.items,
      grossTotalMinor: ticket.grossTotalMinor,
      discountMinor: ticket.discountMinor,
      netTotalMinor: ticket.netTotalMinor,
      receivedMinor: ticket.receivedMinor,
      changeMinor: ticket.changeMinor,
      lang: ticket.lang,
      paperWidth: _paperWidth,
      isPreview: false,
    );
    final ok = RenmaReceiptPrinter.printReceipt(printableTicket);
    if (!ok) {
      Clipboard.setData(
        ClipboardData(
          text: RenmaReceiptPrinter.buildPlainTextTicket(printableTicket),
        ),
      );
      _showMessage(
        _tr(
          lang,
          'چاپی ڕاستەوخۆی بلیت لەم ئامێرەدا بەردەست نییە — دەقی بلیتەکە کۆپی کرا.',
          'الطباعة المباشرة غير متاحة على هذا الجهاز — تم نسخ نص الفاتورة.',
          'Direct thermal printing is unavailable on this platform — ticket text copied.',
        ),
      );
    }
  }

  Future<void> _submitSale() async {
    final lang = _readLang();

    if (_saleSaved) {
      if (_lastReceiptData != null) {
        _printTicket(_lastReceiptData!);
      } else {
        _showMessage(
          _tr(
            lang,
            'ئەم فرۆشتنە پێشتر خەزن کراوە. بۆ مامەڵەی نوێ «فرۆشتنی نوێ» هەڵبژێرە.',
            'تم حفظ هذا البيع مسبقاً. اختر «بيع جديد» لعملية جديدة.',
            'This sale is already saved. Choose "New Sale" for a new transaction.',
          ),
        );
      }
      return;
    }
    if (_submitting || !_validateCart(lang)) return;

    final pharmacyId = _pharmacyId;
    final paymentAccountId = _paymentAccountId;
    if (pharmacyId == null) {
      _showMessage(
        _tr(
          lang,
          'دەرمانخانەی LIVE دیاری نەکراوە.',
          'لم يتم تحديد صيدلية LIVE.',
          'No LIVE pharmacy selected.',
        ),
      );
      return;
    }
    if (paymentAccountId == null) {
      _showMessage(
        _tr(
          lang,
          'هەژماری کاش/بانک دیاری نەکراوە.',
          'لم يتم تحديد حساب النقد/البنك.',
          'No cash/bank account selected.',
        ),
      );
      return;
    }
    if (_netTotal <= 0) {
      _showMessage(
        _tr(
          lang,
          'کۆی کۆتایی دەبێت لە سفر زیاتر بێت.',
          'يجب أن يكون الإجمالي النهائي أكبر من صفر.',
          'Net total must be greater than zero.',
        ),
      );
      return;
    }

    if (_received.text.trim().isEmpty) {
      _received.text = _netTotal.toString();
    }
    if (_receivedMinor < _netTotal) {
      _showMessage(
        _tr(
          lang,
          'پارەی وەرگیراو لە کۆی گشتی کەمترە.',
          'المبلغ المستلم أقل من الإجمالي الكلي.',
          'Received amount is less than grand total.',
        ),
      );
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final items = _cart
          .map(
            (line) => <String, dynamic>{
              'package_id': line.item.packageId,
              'package_count': line.quantity,
              'line_total_minor': line.lineTotalMinor,
            },
          )
          .toList(growable: false);

      final saleRaw = await _client.rpc(
        'renma_pharmacy_record_sale_v2',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_customer_id': null,
          'p_payment_account_id': paymentAccountId,
          'p_items': items,
          'p_discount_minor': _discountMinor,
          'p_cash_paid_minor': _netTotal,
          'p_request_key': _uuidV4(),
        },
      );

      final saleId = saleRaw?.toString().trim() ?? '';
      if (saleId.isEmpty) {
        throw StateError('Sale RPC returned an empty sale id.');
      }

      final receiptRaw = await _client.rpc(
        'renma_pharmacy_sale_receipt_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_sale_id': saleId,
        },
      );

      final receiptRows = _mapRows(receiptRaw);
      final receipt = receiptRows.isEmpty
          ? <String, dynamic>{'sale_id': saleId}
          : receiptRows.first;

      if (!mounted) return;
      final currentLang = _readLang();
      final receiptNumber = receipt['receipt_number']?.toString().trim();
      final finalNumber = (receiptNumber != null && receiptNumber.isNotEmpty)
          ? receiptNumber
          : saleId.substring(0, min(8, saleId.length)).toUpperCase();
      final totalFromServer = _asInt(receipt['total_base_minor']);
      final finalNet = totalFromServer > 0 ? totalFromServer : _netTotal;
      final received = _receivedMinor;
      final change = max(0, received - finalNet);

      final ticketData = _buildTicketData(
        lang: currentLang,
        receiptNumber: finalNumber,
        isPreview: false,
        overrideNetTotal: finalNet,
        overrideReceived: received,
        overrideChange: change,
      );

      _recordSaleSellerName(
        saleId: saleId,
        receiptNumber: finalNumber,
        sellerName: _activeSellerName,
      );
      RenmaReceiptsArchiveStore.recordSale(
        RenmaArchiveSaleEntry(
          saleId: saleId,
          receiptNumber: finalNumber,
          pharmacyName: _activeContext?.pharmacyName ?? 'RENMA Pharmacy',
          sellerName: _activeSellerName,
          subtotalMinor: _grossTotal,
          discountMinor: _discountMinor,
          totalMinor: finalNet,
          paidMinor: received,
          currency: _currency,
          createdAt: DateTime.now(),
          itemsSummary: _cart
              .map(
                (l) =>
                    '${l.item.tradeName} (${l.item.packageName}) × ${l.quantity} = ${_formatNumber(l.lineTotalMinor)} $_currency',
              )
              .toList(growable: false),
        ),
      );
      setState(() {
        _saleSaved = true;
        _lastReceiptData = ticketData;
      });
      _notifyCartDialog();

      final summaryNames = _cart
          .take(4)
          .map((l) => '${l.item.tradeName} ×${l.quantity}')
          .join('، ');
      final extraCount = _cart.length > 4 ? ' (+${_cart.length - 4})' : '';
      final editTag = _editingOldReceiptNumber != null
          ? ' [Edited #$_editingOldReceiptNumber]'
          : '';
      RenmaSellerSession.logActivity(
        client: _client,
        pharmacyId: pharmacyId,
        actorName: _activeSellerName,
        actorRole: _activeSellerRole,
        actionType: 'sale',
        referenceNo: finalNumber,
        amountMinor: finalNet,
        discountMinor: _discountMinor,
        itemsCount: _totalCartPackages,
        currencyCode: _currency,
        notes: '${_customerName.text.trim().isNotEmpty ? '${_customerName.text.trim()} • ' : ''}$summaryNames$extraCount$editTag',
      );

      widget.onSaleCompleted?.call();

      if (_autoPrintOnEnter) {
        _printTicket(ticketData);
      }

      _showMessage(
        _tr(
          currentLang,
          'خەزن کرا و چاپ کرا • بلیت #$finalNumber',
          'تم الحفظ والطباعة • فاتورة #$finalNumber',
          'Saved & printed • Ticket #$finalNumber',
        ),
      );
      Future.wait<void>(<Future<void>>[
        _loadCatalog(silent: true),
        _loadRecentSales(silent: true),
      ]);
    } catch (error) {
      if (!mounted) return;
      final currentLang = _readLang();
      setState(
        () => _error =
            '${_tr(currentLang, 'فرۆشتن تۆمار نەکرا', 'تعذر تسجيل البيع', 'Could not record sale')}: $error',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _showReceipt(
    Map<String, dynamic> receipt, {
    required RenmaThermalReceiptData ticketData,
    required RenmaAppLanguage lang,
  }) async {
    final currency =
        (receipt['base_currency_code'] ?? _activeContext?.baseCurrencyCode ?? _currency)
            .toString();
    final editDiff = _editingOldReceiptNumber != null
        ? ticketData.netTotalMinor - _editingPriorPaidMinor
        : null;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.receipt_long_rounded, color: _green),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _tr(
                  lang,
                  'بلیتی فرۆشتن — سەرکەوتوو بوو',
                  'فاتورة البيع — تمت بنجاح',
                  'Sales Ticket — Completed',
                ),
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
                _receiptRow(
                  _tr(lang, 'ژمارەی بلیت', 'رقم الفاتورة', 'Ticket No.'),
                  ticketData.receiptNumber,
                ),
                _receiptRow(
                  _tr(lang, 'فرۆشیار', 'البائع', 'Seller'),
                  _activeSellerName,
                ),
                _receiptRow(
                  _tr(lang, 'جۆری دەرمان / پاکەت', 'الأصناف / العلب', 'Types / Pkgs'),
                  '${ticketData.items.length} / ${ticketData.totalPackages}',
                ),
                const Divider(height: 16),
                ...ticketData.items.asMap().entries.map((entry) {
                  final i = entry.key + 1;
                  final item = entry.value;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            '$i. ${item.name} (${item.quantity} × ${_formatNumber(item.unitPriceMinor)})',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_formatNumber(item.lineTotalMinor)} $currency',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: _ink,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 16),
                if (ticketData.discountMinor > 0)
                  _receiptRow(
                    _tr(lang, 'داشکاندن', 'الخصم', 'Discount'),
                    '-${_formatNumber(ticketData.discountMinor)} $currency',
                  ),
                _receiptRow(
                  _tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'Grand Total'),
                  '${_formatNumber(ticketData.netTotalMinor)} $currency',
                  highlight: true,
                ),
                if (editDiff != null) ...<Widget>[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: editDiff >= 0
                          ? const Color(0xFFEAF2FF)
                          : const Color(0xFFFFF3E6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      editDiff > 0
                          ? _tr(
                              lang,
                              'جێگرەوەی وەسڵی #$_editingOldReceiptNumber (پێشتر دراوە: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nبڕی زیادە بۆ وەرگرتن لە مشتەری: +${_formatNumber(editDiff)} $currency',
                              'بديل الفاتورة #$_editingOldReceiptNumber (المدفوع سابقاً: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nالمبلغ الإضافي من العميل: +${_formatNumber(editDiff)} $currency',
                              'Replaces #$_editingOldReceiptNumber (Previously paid: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nCollect difference: +${_formatNumber(editDiff)} $currency',
                            )
                          : editDiff < 0
                              ? _tr(
                                  lang,
                                  'جێگرەوەی وەسڵی #$_editingOldReceiptNumber (پێشتر دراوە: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nپارەی گەڕاوە بۆ مشتەری: ${_formatNumber(editDiff.abs())} $currency',
                                  'بديل الفاتورة #$_editingOldReceiptNumber (المدفوع سابقاً: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nالمبلغ المرتجع للعميل: ${_formatNumber(editDiff.abs())} $currency',
                                  'Replaces #$_editingOldReceiptNumber (Previously paid: ${_formatNumber(_editingPriorPaidMinor)} $currency)\nRefund difference: ${_formatNumber(editDiff.abs())} $currency',
                                )
                              : _tr(
                                  lang,
                                  'جێگرەوەی وەسڵی #$_editingOldReceiptNumber — بڕی پارە هاوسەنگە (جیاوازی: 0).',
                                  'بديل الفاتورة #$_editingOldReceiptNumber — المبلغ متساوٍ (الفرق: 0).',
                                  'Replaces #$_editingOldReceiptNumber — exact same total (difference: 0).',
                                ),
                      style: TextStyle(
                        color: editDiff >= 0 ? _navy : _orange,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
                _receiptRow(
                  _tr(lang, 'پارەی وەرگیراو', 'المبلغ المستلم', 'Received'),
                  '${_formatNumber(ticketData.receivedMinor)} $currency',
                ),
                _receiptRow(
                  _tr(lang, 'پارەی گەڕاوە', 'الباقي للعميل', 'Change'),
                  '${_formatNumber(ticketData.changeMinor)} $currency',
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(
                ClipboardData(
                  text: RenmaReceiptPrinter.buildPlainTextTicket(ticketData),
                ),
              );
              _showMessage(
                _tr(lang, 'بلیتەکە کۆپی کرا.', 'تم نسخ الفاتورة.', 'Ticket copied.'),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: Text(_tr(lang, 'کۆپی', 'نسخ', 'Copy')),
          ),
          OutlinedButton.icon(
            onPressed: () => _printTicket(ticketData),
            icon: const Icon(Icons.print_rounded, size: 18),
            label: Text(
              _tr(
                lang,
                'چاپکردنی بلیت (${_paperWidth.label})',
                'طباعة الفاتورة (${_paperWidth.label})',
                'Print Ticket (${_paperWidth.label})',
              ),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _startNewSale();
            },
            icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
            label: Text(_tr(lang, 'فرۆشتنی نوێ', 'بيع جديد', 'New Sale')),
          ),
        ],
      ),
    );
  }

  static Widget _receiptRow(
    String label,
    String value, {
    bool highlight = false,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: highlight ? 15 : 13,
                  fontWeight: highlight ? FontWeight.w900 : FontWeight.w600,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: highlight ? 16 : 13,
                fontWeight: FontWeight.w900,
                color: highlight ? _blue : _ink,
              ),
            ),
          ],
        ),
      );

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final lang = _langOf(context);
    final today = _today;
    final activeContext = _activeContext;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.f9): () {
          if (_saleSaved && _lastReceiptData != null) {
            _printTicket(_lastReceiptData!);
          } else if (_cart.isNotEmpty && !_submitting) {
            _submitSale();
          }
        },
        const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
          if (_saleSaved && _lastReceiptData != null) {
            _printTicket(_lastReceiptData!);
          } else if (_cart.isNotEmpty && !_submitting) {
            _submitSale();
          }
        },
      },
      child: Focus(
        autofocus: false,
        child: SingleChildScrollView(
          controller: _scrollController,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _sectionHeader(lang, activeContext),
              const SizedBox(height: 10),
              _compactContextBar(
                lang: lang,
                activeContext: activeContext,
              ),
              const SizedBox(height: 10),
              if (_pricingTableMissing && _isOwner) ...<Widget>[
                _pricingSetupNotice(lang),
                const SizedBox(height: 10),
              ],
              if (_error != null) ...<Widget>[
                _errorBanner(_error!),
                const SizedBox(height: 10),
              ],
              if (_editingOldReceiptNumber != null && !_saleSaved) ...<Widget>[
                _editingReceiptBanner(lang),
                const SizedBox(height: 10),
              ],
              if (_saleSaved) ...<Widget>[
                _savedSaleBanner(lang),
                const SizedBox(height: 10),
              ],
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 980;
                  final showTicket = _editingOldReceiptNumber != null ||
                      _cart.isNotEmpty ||
                      _lastReceiptData != null;
                  if (!showTicket) {
                    return _workspace(lang, today, activeContext);
                  }
                  final previewTicket = _lastReceiptData ??
                      _buildTicketData(
                        lang: lang,
                        receiptNumber: _tr(lang, 'پێشبینی', 'معاينة', 'PREVIEW'),
                        isPreview: true,
                      );
                  final ticketCard = _liveTicketPreviewCard(
                    lang,
                    previewTicket,
                    tall: wide,
                  );
                  final ticketPanel = wide
                      ? SizedBox(
                          width: 310,
                          child: Padding(
                            padding: EdgeInsets.only(top: _ticketTopOffset),
                            child: ticketCard,
                          ),
                        )
                      : ticketCard;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        ticketPanel,
                        const SizedBox(width: 14),
                        Expanded(child: _workspace(lang, today, activeContext)),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      ticketPanel,
                      const SizedBox(height: 12),
                      _workspace(lang, today, activeContext),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _editingReceiptBanner(RenmaAppLanguage lang) {
    final diff = _netTotal - _editingPriorPaidMinor;
    final Color accent = diff > 0 ? _blue : (diff < 0 ? _orange : _green);
    final Color bg = diff > 0
        ? const Color(0xFFEAF2FF)
        : (diff < 0 ? const Color(0xFFFFF3E6) : _greenSoft);
    final String diffText = diff > 0
        ? _tr(
            lang,
            'بڕی زیادە بۆ وەرگرتن لە مشتەری: +${_money(diff)}',
            'المبلغ الإضافي للتحصيل من العميل: +${_money(diff)}',
            'Collect from customer: +${_money(diff)}',
          )
        : diff < 0
            ? _tr(
                lang,
                'بڕی گەڕاوە بۆ مشتەری: ${_money(diff.abs())}',
                'المبلغ المرتجع للعميل: ${_money(diff.abs())}',
                'Refund to customer: ${_money(diff.abs())}',
              )
            : _tr(
                lang,
                'هاوسەنگە (جیاوازی: 0)',
                'متساوي (الفرق: 0)',
                'Even (Difference: 0)',
              );

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: .38)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.edit_note_rounded, color: accent, size: 24),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _tr(
                        lang,
                        'دەستکاریکردنی وەسڵی #$_editingOldReceiptNumber • پێشتر دراوە: ${_money(_editingPriorPaidMinor)}',
                        'تعديل الفاتورة #$_editingOldReceiptNumber • المدفوع سابقاً: ${_money(_editingPriorPaidMinor)}',
                        'Editing Receipt #$_editingOldReceiptNumber • Previously Paid: ${_money(_editingPriorPaidMinor)}',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      diffText,
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w900,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          OutlinedButton.icon(
            onPressed: _submitting ? null : _startNewSale,
            icon: const Icon(Icons.close_rounded, size: 17),
            label: Text(
              _tr(lang, 'لابردنی ئاماژە', 'إخفاء التنبيه', 'Clear Notice'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pricingSetupNotice(RenmaAppLanguage lang) {
    return Container(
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
                'بۆ چالاککردنی خەزنکردنی هەمیشەیی نرخەکان و نرخی خۆکار، فایلی renma_pharmacy_pricing.sql جارێک لە Supabase SQL Editor ڕەن بکە.',
                'لتفعيل الحفظ الدائم للأسعار والتسعير التلقائي، شغّل ملف renma_pharmacy_pricing.sql مرة واحدة في Supabase SQL Editor.',
                'To enable persistent auto-pricing, run renma_pharmacy_pricing.sql once in Supabase SQL Editor.',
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
    );
  }

  Widget _savedSaleBanner(RenmaAppLanguage lang) {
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
                constraints: const BoxConstraints(maxWidth: 520),
                child: Text(
                  '${_tr(lang, 'فرۆشتن خەزن کراوە و لە کۆگا کەم کرایەوە', 'تم حفظ البيع وخصمه من المخزون', 'Sale saved & deducted from warehouse')}'
                  '${_lastReceiptData == null ? '' : ' • ${_tr(lang, 'بلیت', 'فاتورة', 'Ticket')} #${_lastReceiptData!.receiptNumber}'}\n'
                  '${_tr(lang, 'دەتوانیت دووبارە بلیتەکە چاپ بکەیت یان فرۆشتنی نوێ دەست پێ بکەیت.', 'يمكنك إعادة طباعة الفاتورة أو بدء بيع جديد.', 'You can reprint the ticket or start a new sale.')}',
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
              if (_lastReceiptData != null)
                OutlinedButton.icon(
                  onPressed: () => _printTicket(_lastReceiptData!),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: Text(
                    _tr(lang, 'چاپکردنەوەی بلیت', 'إعادة طباعة', 'Reprint Ticket'),
                  ),
                ),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _green),
                onPressed: _startNewSale,
                icon: const Icon(Icons.add_shopping_cart_rounded),
                label: Text(_tr(lang, 'فرۆشتنی نوێ', 'بيع جديد', 'New Sale')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(RenmaAppLanguage lang, _PosContextRow? contextRow) {
    return _card(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: <Widget>[
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.point_of_sale_rounded, color: _blue, size: 26),
              const SizedBox(width: 8),
              Text(
                _tr(
                  lang,
                  'فرۆشتن (POS) — نرخی خۆکار + بلیتی خێرا',
                  'المبيعات (POS) — تسعير تلقائي + طباعة فورية',
                  'Sales (POS) — Auto-Pricing + Instant Ticket',
                ),
                style: const TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _navy),
                onPressed: (_submitting || _pharmacyId == null)
                    ? null
                    : _openRecentSalesDialog,
                icon: const Icon(Icons.undo_rounded, size: 18),
                label: Text(
                  _tr(
                    lang,
                    'گەڕاندنەوەی وەسڵە کۆنەکان',
                    'إرجاع الفواتير السابقة',
                    'Return Old Receipts',
                  ),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _liveSaleSummaryStrip(RenmaAppLanguage lang) {
    final tiles = <Widget>[
      _summaryStatCard(
        icon: Icons.medication_outlined,
        color: _navy,
        bg: const Color(0xFFEFF4FF),
        label: _tr(lang, 'جۆری دەرمان / پاکەت', 'الأصناف / العلب', 'Types / Pkgs'),
        value:
            '${_cart.length} ${_tr(lang, 'جۆر', 'صنف', 'types')} • $_totalCartPackages ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
      ),
      _summaryStatCard(
        icon: Icons.calculate_outlined,
        color: _ink,
        bg: const Color(0xFFF6F8FC),
        label: _tr(lang, 'کۆی نرخەکان', 'المجموع الفرعي', 'Subtotal'),
        value: _money(_grossTotal),
      ),
      _summaryStatCard(
        icon: Icons.money_off_rounded,
        color: _orange,
        bg: const Color(0xFFFFF5EB),
        label: _tr(lang, 'داشکاندن', 'الخصم', 'Discount'),
        value: _discountMinor > 0 ? '-${_money(_discountMinor)}' : _money(0),
      ),
      _summaryStatCard(
        icon: Icons.receipt_long_rounded,
        color: Colors.white,
        bg: _navy,
        label: _tr(lang, 'کۆی گشتی بلیت', 'الإجمالي الكلي', 'Grand Total'),
        value: _money(_netTotal),
        dark: true,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 760
            ? 4
            : constraints.maxWidth >= 420
                ? 2
                : 1;
        const gap = 8.0;
        final w = (constraints.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: tiles
              .map((t) => SizedBox(width: w, child: t))
              .toList(growable: false),
        );
      },
    );
  }

  Widget _summaryStatCard({
    required IconData icon,
    required Color color,
    required Color bg,
    required String label,
    required String value,
    bool dark = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: dark ? _navy : _border,
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: dark ? const Color(0xFFD6E5FF) : _muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: dark ? Colors.white : color,
                      fontSize: dark ? 17 : 14.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactContextBar({
    required RenmaAppLanguage lang,
    required _PosContextRow? activeContext,
  }) {
    return _card(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: RenmaActiveSellerBanner(
        lang: lang,
        pharmacyId: _pharmacyId,
        accountStaffName: activeContext?.staffName ?? '—',
        accountStaffRole: activeContext?.staffRole ?? '',
        isOwner: _isOwner,
        labelKu: 'فرۆشیاری چالاک',
        labelAr: 'البائع النشط',
        labelEn: 'Active Seller',
        enabled: !_submitting && !_saleSaved,
      ),
    );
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
          onSelected: (_) {
            setState(() => _paperWidth = RenmaThermalPaperWidth.mm80);
            _notifyCartDialog();
          },
        ),
        const SizedBox(width: 5),
        ChoiceChip(
          visualDensity: VisualDensity.compact,
          label: const Text(
            '58mm',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
          ),
          selected: _paperWidth == RenmaThermalPaperWidth.mm58,
          onSelected: (_) {
            setState(() => _paperWidth = RenmaThermalPaperWidth.mm58);
            _notifyCartDialog();
          },
        ),
      ],
    );
  }

  Widget _inlineCheckoutAndLiveTicket(RenmaAppLanguage lang) {
    final previewTicket = _lastReceiptData ??
        _buildTicketData(
          lang: lang,
          receiptNumber: _tr(lang, 'پێشبینی', 'معاينة', 'PREVIEW'),
          isPreview: true,
        );

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      '${_tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')}: ',
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      _money(_netTotal),
                      style: const TextStyle(
                        color: _blue,
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 200,
                child: TextField(
                  controller: _customerName,
                  enabled: !_saleSaved && !_submitting,
                  textInputAction: TextInputAction.next,
                  onChanged: (_) {
                    setState(() {});
                    _notifyCartDialog();
                  },
                  decoration: _input(
                    _tr(lang, 'ناوی کڕیار', 'اسم العميل', 'Customer Name'),
                    Icons.person_outline_rounded,
                  ),
                ),
              ),
              SizedBox(
                width: 175,
                child: TextField(
                  controller: _discount,
                  enabled: !_saleSaved && !_submitting,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) {
                    _syncAutoReceived();
                    setState(() {});
                    _notifyCartDialog();
                  },
                  onSubmitted: (_) {
                    if (_cart.isNotEmpty && !_saleSaved && !_submitting) {
                      _submitSale();
                    }
                  },
                  decoration: _input(
                    '${_tr(lang, 'داشکاندن (بڕ)', 'الخصم (مبلغ)', 'Discount (Amount)')} ($_currency)',
                    Icons.money_off_rounded,
                  ),
                ),
              ),
                  SizedBox(
                    width: 195,
                    child: TextField(
                      controller: _received,
                      enabled: !_saleSaved && !_submitting,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      onChanged: (val) {
                        _receivedEditedManually = val.trim().isNotEmpty;
                        setState(() {});
                        _notifyCartDialog();
                      },
                      onSubmitted: (_) {
                        if (_cart.isNotEmpty && !_saleSaved && !_submitting) {
                          _submitSale();
                        }
                      },
                      decoration: _input(
                        '${_tr(lang, 'پارەی وەرگیراو', 'المستلم', 'Received')} ($_currency)',
                        Icons.payments_outlined,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _submitting ||
                            _cart.isEmpty ||
                            _paymentAccountId == null
                        ? null
                        : _submitSale,
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                    ),
                    icon: _submitting
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 19),
                    label: Text(
                      _tr(
                        lang,
                        'خەزنکردن (Enter / F9)',
                        'حفظ (Enter / F9)',
                        'Save (Enter / F9)',
                      ),
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
  }

  Widget _currencySelectorBar(RenmaAppLanguage lang) {
    final isForeign = _selectedPayCurrency != 'IQD';
    final rate = _activeExchangeRate;
    final netForeign = _netTotalInSelectedCurrency;
    final receivedIqd = _foreignReceivedAsIqd;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _navy.withValues(alpha: .35), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(
                    Icons.currency_exchange_rounded,
                    color: _navy,
                    size: 20,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _tr(lang, 'جۆری دراو:', 'نوع العملة:', 'Currency:'),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              ...<String>['IQD', 'USD'].map((curr) {
                final selected = _selectedPayCurrency == curr;
                final label = curr == 'IQD'
                    ? _tr(lang, 'دینار (IQD)', 'دينار (IQD)', 'IQD')
                    : _tr(lang, 'دۆلار (USD)', 'دولار (USD)', 'USD (\$)');
                return ChoiceChip(
                  label: Text(
                    label,
                    style: TextStyle(
                      color: selected ? Colors.white : _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                  selected: selected,
                  selectedColor: _navy,
                  backgroundColor: const Color(0xFFF0F4FA),
                  onSelected: _submitting
                      ? null
                      : (_) {
                          setState(() {
                            _selectedPayCurrency = curr;
                            if (curr == 'IQD') {
                              _foreignReceivedController.clear();
                              _receivedEditedManually = false;
                              _syncAutoReceived();
                            } else {
                              _syncForeignToIqd();
                            }
                          });
                          _notifyCartDialog();
                        },
                );
              }),
              if (isForeign) ...<Widget>[
                SizedBox(
                  width: 170,
                  child: TextField(
                    controller: _activeRateController,
                    enabled: !_saleSaved && !_submitting,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                    onChanged: (_) {
                      _syncForeignToIqd();
                      setState(() {});
                      _notifyCartDialog();
                    },
                    decoration: _input(
                      '1 $_selectedPayCurrency = IQD',
                      Icons.swap_horiz_rounded,
                    ),
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: TextField(
                    controller: _foreignReceivedController,
                    enabled: !_saleSaved && !_submitting,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                    onChanged: (_) {
                      _syncForeignToIqd();
                      setState(() {});
                      _notifyCartDialog();
                    },
                    decoration: _input(
                      '${_tr(lang, 'بڕی دراو', 'المبلغ المدفوع', 'Paid Amount')} ($_selectedPayCurrency)',
                      Icons.payments_outlined,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (isForeign) ...<Widget>[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _blue.withValues(alpha: .35)),
              ),
              child: Wrap(
                spacing: 14,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    '${_tr(lang, 'کۆی گشتی', 'الإجمالي', 'Total')}: '
                    '${_formatForeign(netForeign)} $_selectedPayCurrency = ${_money(_netTotal)}',
                    style: const TextStyle(
                      color: _navy,
                      fontWeight: FontWeight.w900,
                      fontSize: 13.5,
                    ),
                  ),
                  if (_foreignReceivedAmount > 0)
                    Text(
                      '${_tr(lang, 'وەرگیراو بە دینار', 'المستلم بالدينار', 'Received in IQD')}: '
                      '${_formatNumber(receivedIqd)} IQD (${_tr(lang, 'گەڕاوە', 'الباقي', 'Change')}: ${_formatNumber(max(0, receivedIqd - _netTotal))} IQD)',
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w900,
                        fontSize: 13.5,
                      ),
                    )
                  else
                    Text(
                      '${_tr(lang, 'نرخی گۆڕینەوە', 'سعر الصرف', 'Rate')}: 1 $_selectedPayCurrency = ${_formatNumber(rate)} IQD',
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _workspace(
    RenmaAppLanguage lang,
    DateTime today,
    _PosContextRow? activeContext,
  ) {
    return Column(
      children: <Widget>[
        Container(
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                            autofocus: true,
                            enabled: !_loadingContext && !_submitting,
                            textInputAction: TextInputAction.done,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                            onSubmitted: _onBarcodeFieldSubmitted,
                            decoration: _input(
                              _tr(
                                lang,
                                'بارکۆد بسکەنە — یان بە بەتاڵی Enter بکە بۆ تەواوکردن و چاپی بلیت',
                                'امسح الباركود — أو اضغط Enter وهو فارغ لإتمام وطباعة الفاتورة',
                                'Scan barcode — or press Enter when empty to complete & print ticket',
                              ),
                              Icons.qr_code_scanner_rounded,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: _navy,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                          ),
                          onPressed: () =>
                              _onBarcodeFieldSubmitted(_barcode.text),
                          icon: const Icon(Icons.add_shopping_cart_rounded),
                          label: Text(
                            _tr(lang, 'زیادکردن', 'إضافة', 'Add'),
                            style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _search,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                      onSubmitted: (_) => _loadCatalog(),
                      decoration: _input(
                        _tr(
                          lang,
                          'گەڕان بە ناو، ناوی زانستی، هێز یان بارکۆد',
                          'البحث بالاسم، الاسم العلمي، التركيز أو الباركود',
                          'Search by trade name, generic, strength, or barcode',
                        ),
                        Icons.search,
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: _loadingCatalog ? null : _loadCatalog,
                          icon: const Icon(Icons.refresh_rounded, color: _navy),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        _tr(
                          lang,
                          'خێرایی کاشێر: دەرمانە نرخدارەکان خۆکارانە دەچنە سەبەتە و بلیتەکە لە لای ڕاست/چەپ ڕاستەوخۆ دەبینرێت؛ بە یەک Enter یان F9 بلیتەکە لە پرێنتەری بلیت چاپ دەبێت.',
                          'سرعة الكاشير: الأدوية المسعّرة تُضاف تلقائياً وتظهر الفاتورة مباشرة؛ بضغطة Enter واحدة أو F9 تُطبع الفاتورة فوراً.',
                          'Fast cashier flow: Priced items auto-add to cart with live ticket preview; press Enter once (or F9) to complete & print.',
                        ),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _currencySelectorBar(lang),
              const SizedBox(height: 10),
              KeyedSubtree(
                key: _cartSectionKey,
                child: _cartTable(lang, today),
              ),
              if (_editingOldReceiptNumber != null &&
                  (_cart.isNotEmpty || _lastReceiptData != null)) ...<Widget>[
                const SizedBox(height: 10),
                _inlineCheckoutAndLiveTicket(lang),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _catalogTable(lang, today, activeContext),
      ],
    );
  }

  Widget _recentReceiptsSection(RenmaAppLanguage lang) {
    String fmtDate(DateTime? dt) {
      if (dt == null) return '—';
      String two(int n) => n.toString().padLeft(2, '0');
      return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
    }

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
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.receipt_long_rounded, color: _navy, size: 20),
                    const SizedBox(width: 8),
                    Text(
                      _tr(
                        lang,
                        'بلیتە فرۆشراوەکان — جیاکراوە بەپێی هەر مشتەرییەک',
                        'الفواتير المباعة — مفصولة لكل عميل',
                        'Sold Receipts — Grouped Per Customer',
                      ),
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    _paperSizeSelector(),
                    IconButton(
                      tooltip: _tr(lang, 'نوێکردنەوە', 'تحديث', 'Refresh'),
                      onPressed: _loadingRecentSales ? null : () => _loadRecentSales(),
                      icon: _loadingRecentSales
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded, size: 20),
                    ),
                    TextButton.icon(
                      onPressed: (_submitting || _pharmacyId == null)
                          ? null
                          : _openRecentSalesDialog,
                      icon: const Icon(Icons.open_in_new_rounded, size: 16),
                      label: Text(_tr(lang, 'هەمووی', 'الكل', 'View All')),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_recentSales.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'هێشتا هیچ بلیتێکی فرۆشتن تۆمار نەکراوە.',
                    'لا توجد فواتير مبيعات مسجلة بعد.',
                    'No sales receipts recorded yet.',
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
              itemCount: min(_recentSales.length, 12),
              separatorBuilder: (_, __) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Divider(
                  height: 2,
                  thickness: 2.2,
                  color: _navy.withValues(alpha: .22),
                ),
              ),
              itemBuilder: (_, idx) {
                final sale = _recentSales[idx];
                final isBlackedOut = _isReceiptBlackedOut(sale);
                final recordedSeller = _lookupRecordedSeller(sale);
                final recordedEditor = _lookupRecordedEditor(sale);
                final isEdited = recordedEditor != null && !isBlackedOut;
                final Color frameColor = isBlackedOut
                    ? _danger
                    : (isEdited ? _green : const Color(0xFFCBD9F0));
                final double frameWidth =
                    (isBlackedOut || isEdited) ? 2.4 : 1.2;
                final Color cardBg = isBlackedOut
                    ? const Color(0xFFFFF5F6)
                    : (isEdited
                        ? const Color(0xFFF4FBF7)
                        : const Color(0xFFF8FAFE));
                final totalPkgs = sale.items.fold<int>(
                  0,
                  (sum, it) => sum + it.packageCount,
                );
                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: frameColor,
                      width: frameWidth,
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
                                  color: isBlackedOut
                                      ? _danger
                                      : (isEdited ? _green : _navy),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_tr(lang, 'بلیت', 'فاتورة', 'Ticket')} #${sale.receiptNumber}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              Text(
                                '${sale.items.length} ${_tr(lang, 'جۆر', 'صنف', 'types')} • $totalPkgs ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                                style: const TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                fmtDate(sale.createdAt),
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 11.5,
                                ),
                              ),
                              if (recordedSeller != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF2FF),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: const Color(0xFFBFD7FF),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const Icon(
                                        Icons.badge_outlined,
                                        size: 13,
                                        color: _navy,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${_tr(lang, 'فرۆشیار', 'البائع', 'Seller')}: $recordedSeller',
                                        style: const TextStyle(
                                          color: _navy,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              if (recordedEditor != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: _greenSoft,
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: _green.withValues(alpha: .45),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const Icon(
                                        Icons.edit_rounded,
                                        size: 13,
                                        color: _green,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '${_tr(lang, 'دەستکاریکەر', 'المعدّل', 'Edited by')}: $recordedEditor',
                                        style: const TextStyle(
                                          color: _green,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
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
                                _money(sale.totalBaseMinor),
                                style: TextStyle(
                                  color: isBlackedOut ? _danger : _green,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 15,
                                ),
                              ),
                              FilledButton.tonalIcon(
                                onPressed: () => _printRecentSale(sale),
                                icon: const Icon(Icons.print_rounded,
                                    size: 16),
                                label: Text(
                                  _tr(lang, 'پرێنت', 'طباعة', 'Print'),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (true) ...<Widget>[
                                OutlinedButton.icon(
                                  onPressed: _submitting
                                      ? null
                                      : () => _voidSale(
                                            sale,
                                            reason: 'Edited in POS',
                                            loadIntoCart: true,
                                          ),
                                  icon: const Icon(Icons.edit_rounded,
                                      size: 15),
                                  label: Text(
                                    _tr(lang, 'دەستکاری', 'تعديل', 'Edit'),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: _tr(
                                    lang,
                                    'گەڕاندنەوەی تەواو (نامەوێ)',
                                    'إرجاع كامل (إلغاء)',
                                    'Full Return (Void)',
                                  ),
                                  onPressed: _submitting
                                      ? null
                                      : () => _voidSale(
                                            sale,
                                            reason: 'Customer return',
                                            loadIntoCart: false,
                                          ),
                                  icon: Icon(
                                    Icons.undo_rounded,
                                    color: isBlackedOut ? _danger : _danger,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      ...sale.items.asMap().entries.map((entry) {
                        final i = entry.key + 1;
                        final it = entry.value;
                        final unitPrice =
                            (it.lineTotalBaseMinor / max(1, it.packageCount))
                                .round();
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2.5),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                flex: 5,
                                child: Text(
                                  '$i. ${it.tradeName} (${it.packageName})',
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
                                  '${it.packageCount} × ${_formatNumber(unitPrice)}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: _muted,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  _money(it.lineTotalBaseMinor),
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
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _cartTable(RenmaAppLanguage lang, DateTime today) {
    final nearExpiryInCart = _cart.where((line) {
      final b = line.item.bucket(today);
      return b == _PosExpiryBucket.expired ||
          b == _PosExpiryBucket.days30 ||
          b == _PosExpiryBucket.days60 ||
          b == _PosExpiryBucket.days90;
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
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text(
                      '${_tr(lang, 'سەبەتەی فرۆشتن', 'سلة المبيعات', 'Sale Cart')} '
                      '(${_cart.length} ${_tr(lang, 'جۆر', 'صنف', 'types')} • $_totalCartPackages ${_tr(lang, 'پاکەت', 'علبة', 'pkg')})',
                      style: const TextStyle(
                        color: _ink,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF2FF),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFBFD7FF)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.badge_outlined,
                            size: 14,
                            color: _navy,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${_tr(lang, 'فرۆشیار', 'البائع', 'Seller')}: $_activeSellerName',
                            style: const TextStyle(
                              color: _navy,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (nearExpiryInCart.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E6),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: _orange.withValues(alpha: .35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.warning_amber_rounded,
                          size: 14,
                          color: _orange,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _tr(
                            lang,
                            'نزیک لە بەسەرچوون لە سەبەتە: ${nearExpiryInCart.length}',
                            'قريب الانتهاء في السلة: ${nearExpiryInCart.length}',
                            'Near expiry in cart: ${nearExpiryInCart.length}',
                          ),
                          style: const TextStyle(
                            color: _orange,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_cart.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'هێشتا هیچ دەرمانێک زیاد نەکراوە بۆ سەبەتە.',
                    'لم تتم إضافة أي أدوية إلى السلة بعد.',
                    'No medicines added to the cart yet.',
                  ),
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 12,
                horizontalMargin: 10,
                dataRowMinHeight: 54,
                dataRowMaxHeight: 68,
                columns: <DataColumn>[
                  DataColumn(
                    label: Text(
                      _tr(lang, 'جۆری دەرمان / پاکەت', 'الدواء / العلبة', 'Medicine / Package'),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'لە کۆگا دەمێنێتەوە', 'المتبقي بالمخزون', 'Left in Stock'),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'ژمارە (بڕ)', 'الكمية', 'Qty'),
                    ),
                  ),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'نرخی هەر دانەیەک', 'سعر الوحدة', 'Unit Price'),
                    ),
                  ),
                  DataColumn(
                    label: Text(_tr(lang, 'کۆی نرخ', 'الإجمالي', 'Line Total')),
                  ),
                  const DataColumn(label: Text('')),
                ],
                rows: _cart.map((line) {
                  final bucket = line.item.bucket(today);
                  final badge = _expiryBadgeText(line.item, today, lang);
                  final remainingAfter =
                      line.item.availablePackages - line.quantity;
                  final Color remColor;
                  final Color remSurface;
                  final String remLabel;
                  if (remainingAfter < 0) {
                    remColor = _danger;
                    remSurface = const Color(0xFFFFEEF1);
                    remLabel = _tr(
                      lang,
                      'لە کۆگا زیاترە! (${line.item.availablePackages})',
                      'أكثر من المتاح! (${line.item.availablePackages})',
                      'Exceeds stock! (${line.item.availablePackages})',
                    );
                  } else if (remainingAfter == 0) {
                    remColor = _danger;
                    remSurface = const Color(0xFFFFEEF1);
                    remLabel = _tr(
                      lang,
                      '٠ پاکەت (تەواو دەبێت)',
                      '0 علبة (سينفد)',
                      '0 pkg (Depleted)',
                    );
                  } else if (remainingAfter <= 5) {
                    remColor = _orange;
                    remSurface = const Color(0xFFFFF3E6);
                    remLabel = _tr(
                      lang,
                      '$remainingAfter پاکەت دەمێنێتەوە',
                      'متبقي $remainingAfter علبة',
                      '$remainingAfter pkg left',
                    );
                  } else {
                    remColor = _green;
                    remSurface = _greenSoft;
                    remLabel = _tr(
                      lang,
                      '$remainingAfter پاکەت دەمێنێتەوە',
                      'متبقي $remainingAfter علبة',
                      '$remainingAfter pkg left',
                    );
                  }

                  final priceEditable = _isOwner || !line.hasSavedPrice;

                  return DataRow(
                    cells: <DataCell>[
                      DataCell(
                        SizedBox(
                          width: 185,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      line.item.tradeName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                  if (badge != null) ...<Widget>[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _expirySurface(bucket),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        badge,
                                        style: TextStyle(
                                          color: _expiryColor(bucket),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                '${line.item.packageName} • ${_tr(lang, 'لە کۆگا', 'في المخزون', 'In stock')}: ${line.item.availablePackages}'
                                '${line.item.nextExpiryDate == null ? '' : ' • ${line.item.nextExpiryDate}'}',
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
                      DataCell(
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: remSurface,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            remLabel,
                            style: TextStyle(
                              color: remColor,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                      DataCell(
                        SizedBox(
                          width: 146,
                          child: Row(
                            children: <Widget>[
                              _qtyButton(
                                icon: Icons.remove,
                                onPressed: line.quantity > 1
                                    ? () => _changeQuantity(line, -1)
                                    : null,
                              ),
                              const SizedBox(width: 5),
                              SizedBox(
                                width: 62,
                                child: TextField(
                                  controller: line.quantityController,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              _qtyButton(
                                icon: Icons.add,
                                onPressed: line.quantity <
                                        line.item.availablePackages
                                    ? () => _changeQuantity(line, 1)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                      DataCell(
                        priceEditable
                            ? SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: line.priceController,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              )
                            : Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F6FB),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    const Icon(
                                      Icons.lock_outline_rounded,
                                      size: 13,
                                      color: _muted,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _money(line.unitPriceMinor),
                                      style: const TextStyle(
                                        color: _ink,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                      DataCell(
                        Text(
                          _money(line.lineTotalMinor),
                          style: const TextStyle(
                            color: _blue,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      DataCell(
                        IconButton(
                          onPressed: () => _removeLine(line),
                          icon: const Icon(Icons.delete_outline, color: _danger),
                        ),
                      ),
                    ],
                  );
                }).toList(growable: false),
              ),
            ),
        ],
      ),
    );
  }

  Widget _catalogTable(
    RenmaAppLanguage lang,
    DateTime today,
    _PosContextRow? activeContext,
  ) {
    final expiredCount = _catalog
        .where((item) => item.bucket(today) == _PosExpiryBucket.expired)
        .length;
    final expiringSoonCount = _catalog.where((item) {
      final b = item.bucket(today);
      return b == _PosExpiryBucket.days30 ||
          b == _PosExpiryBucket.days60 ||
          b == _PosExpiryBucket.days90;
    }).length;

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
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Text(
                  _tr(
                    lang,
                    'دەرمانەکانی کۆگا — ماوەی بەردەست و نرخ',
                    'أدوية المخزون — المتوفر والأسعار',
                    'Warehouse Medicines — Stock & Prices',
                  ),
                  style: const TextStyle(
                    color: _ink,
                    fontWeight: FontWeight.w900,
                    fontSize: 16,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (expiredCount > 0) ...<Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEEF1),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_tr(lang, 'بەسەرچوو (قەدەغە)', 'منتهي (محظور)', 'Expired (Blocked)')}: $expiredCount',
                          style: const TextStyle(
                            color: _danger,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    if (expiringSoonCount > 0) ...<Widget>[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E6),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_tr(lang, 'نزیک لە بەسەرچوون ≤90 ڕۆژ', 'قريب الانتهاء ≤90 يوم', 'FEFO ≤90d')}: $expiringSoonCount',
                          style: const TextStyle(
                            color: _orange,
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (_loadingCatalog)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (_loadingContext)
            const Padding(
              padding: EdgeInsets.all(30),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (activeContext == null)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'دەرمانخانەی LIVE دیاری نەکراوە.',
                    'لم يتم تحديد صيدلية LIVE.',
                    'No LIVE pharmacy selected.',
                  ),
                ),
              ),
            )
          else if (_catalog.isEmpty)
            Padding(
              padding: const EdgeInsets.all(28),
              child: Center(
                child: Text(
                  _tr(
                    lang,
                    'هیچ دەرمانێکی بەردەست لە کۆگادا نییە.',
                    'لا توجد أدوية متاحة في المخزون.',
                    'No available medicines in warehouse stock.',
                  ),
                  style: const TextStyle(color: _muted),
                ),
              ),
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columnSpacing: 12,
                horizontalMargin: 10,
                columns: <DataColumn>[
                  DataColumn(label: Text(_tr(lang, 'دەرمان', 'الدواء', 'Medicine'))),
                  DataColumn(label: Text(_tr(lang, 'پاکەت', 'العلبة', 'Package'))),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'نرخی فرۆشتن', 'سعر البيع', 'Sale Price'),
                    ),
                  ),
                  DataColumn(label: Text(_tr(lang, 'بارکۆد', 'الباركود', 'Barcode'))),
                  DataColumn(
                    label: Text(
                      _tr(lang, 'ماوە لە کۆگا', 'المتبقي بالمخزون', 'Warehouse Stock'),
                    ),
                  ),
                  DataColumn(
                    label: Text(_tr(lang, 'بەسەرچوون', 'الصلاحية', 'Expiry')),
                  ),
                  const DataColumn(label: Text('')),
                ],
                rows: _catalog.map((item) {
                  final bucket = item.bucket(today);
                  final isExpired = bucket == _PosExpiryBucket.expired;
                  final isOutOfStock = item.availablePackages <= 0;
                  final inCart = _inCartQuantity(item.packageId);
                  final liveRemaining = max(0, item.availablePackages - inCart);
                  final badge = _expiryBadgeText(item, today, lang);
                  final savedPrice = _savedPrices[item.packageId] ?? 0;
                  final subtitle = <String?>[item.genericName, item.strength]
                      .whereType<String>()
                      .where((e) => e.trim().isNotEmpty)
                      .join(' • ');

                  final Color? rowTint = isExpired
                      ? const Color(0xFFFFF5F6)
                      : (bucket == _PosExpiryBucket.days30
                          ? const Color(0xFFFFFAF2)
                          : null);

                  return DataRow(
                    color: rowTint == null
                        ? null
                        : WidgetStatePropertyAll<Color>(rowTint),
                    cells: <DataCell>[
                      DataCell(
                        SizedBox(
                          width: 165,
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
                        _isOwner
                            ? InkWell(
                                onTap: _savingPrices
                                    ? null
                                    : () => _openOwnerSinglePriceDialog(item),
                                borderRadius: BorderRadius.circular(999),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: savedPrice > 0
                                        ? const Color(0xFFEAF2FF)
                                        : const Color(0xFFFFF8E1),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: savedPrice > 0
                                          ? const Color(0xFFBFD7FF)
                                          : const Color(0xFFF4E1A1),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        savedPrice > 0
                                            ? _money(savedPrice)
                                            : _tr(
                                                lang,
                                                'دانانی نرخ',
                                                'تحديد السعر',
                                                'Set Price',
                                              ),
                                        style: TextStyle(
                                          color: savedPrice > 0 ? _navy : _amber,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.edit_rounded,
                                        size: 13,
                                        color: savedPrice > 0 ? _blue : _amber,
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : Text(
                                savedPrice > 0
                                    ? _money(savedPrice)
                                    : _tr(lang, 'دیاری نەکراوە', 'غير محدد', 'Unset'),
                                style: TextStyle(
                                  color: savedPrice > 0 ? _ink : _muted,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                      ),
                      DataCell(Text(item.barcode ?? '—')),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              inCart > 0
                                  ? '$liveRemaining / ${item.availablePackages}'
                                  : '${item.availablePackages}',
                              style: TextStyle(
                                color: liveRemaining <= 10 ? _danger : _ink,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            if (inCart > 0) ...<Widget>[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF2FF),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '-$inCart',
                                  style: const TextStyle(
                                    color: _blue,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              item.nextExpiryDate ?? '—',
                              style: TextStyle(
                                color: _expiryColor(bucket),
                                fontWeight: badge != null
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                              ),
                            ),
                            if (badge != null) ...<Widget>[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _expirySurface(bucket),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  badge,
                                  style: TextStyle(
                                    color: _expiryColor(bucket),
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      DataCell(
                        FilledButton.tonalIcon(
                          onPressed: (isExpired || isOutOfStock)
                              ? null
                              : () => _addToCart(item),
                          icon: Icon(
                            isExpired
                                ? Icons.block_rounded
                                : isOutOfStock
                                    ? Icons.inventory_2_outlined
                                    : Icons.add_shopping_cart_rounded,
                            size: 17,
                          ),
                          label: Text(
                            isExpired
                                ? _tr(
                                    lang,
                                    'بەسەرچوو (قەدەغە)',
                                    'منتهي (ممنوع)',
                                    'Expired',
                                  )
                                : isOutOfStock
                                    ? _tr(lang, 'تەواوبووە', 'نفد', 'Out of stock')
                                    : _tr(lang, 'زیادکردن', 'إضافة', 'Add'),
                          ),
                        ),
                      ),
                    ],
                  );
                }).toList(growable: false),
              ),
            ),
        ],
      ),
    );
  }

  Widget _quickCashChip(String label, int amount) {
    return ActionChip(
      visualDensity: VisualDensity.compact,
      label: Text(
        label,
        style: const TextStyle(
          color: _navy,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
      onPressed: _submitting
          ? null
          : () {
              setState(() {
                _receivedEditedManually = amount != _netTotal;
                _received.text = amount.toString();
              });
            },
    );
  }

  Widget _liveTicketPreviewCard(
    RenmaAppLanguage lang,
    RenmaThermalReceiptData ticket, {
    bool tall = false,
  }) {
    final customerText = _customerName.text.trim();
    return Container(
      constraints: null,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFDF7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E3A8A), width: 2.2),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x1F071F73),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.receipt_long_rounded, color: _navy, size: 20),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _saleSaved
                      ? _tr(lang, 'بلیتی فرۆشتن (تۆمارکراو)', 'فاتورة البيع (محفوظة)', 'Sales Ticket (Saved)')
                      : _tr(lang, 'پێشبینینی بلیتی فرۆشتن', 'معاينة فاتورة البيع', 'Live Sales Ticket Preview'),
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: _saleSaved ? _greenSoft : const Color(0xFFEAF2FF),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _paperWidth.label,
                  style: TextStyle(
                    color: _saleSaved ? _green : _navy,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 14, color: Color(0xFFCBD5E1)),
          Center(
            child: Column(
              children: <Widget>[
                Text(
                  ticket.pharmacyName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_tr(lang, 'بلیت', 'فاتورة', 'Ticket')}: #${ticket.receiptNumber}',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_tr(lang, 'مێژووی کڕین', 'تاريخ الشراء', 'Date')}: ${_formatTimeNow()}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_tr(lang, 'فرۆشیار', 'البائع', 'Seller')}: $_activeSellerName',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_tr(lang, 'ناوی کڕیار', 'اسم العميل', 'Customer')}: '
                  '${customerText.isEmpty ? _tr(lang, 'کڕیاری گشتی', 'عميل عام', 'Walk-in') : customerText}',
                  style: const TextStyle(
                    color: _navy,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 14, color: Color(0xFFCBD5E1)),
          if (ticket.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                _tr(
                  lang,
                  'لەگەڵ زیادکردنی هەر دەرمانێک، ناو، ژمارە، نرخی هەر دانەیەک و کۆی گشتی لێرەدا لەسەر بلیتەکە دەردەکەوێت.',
                  'عند إضافة أي دواء، سيظهر اسمه والكمية وسعر الوحدة والإجمالي هنا على الفاتورة مباشرة.',
                  'As you add medicines, item names, quantities, unit prices, and grand total appear live on this ticket.',
                ),
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted, fontSize: 11.5),
              ),
            )
          else ...<Widget>[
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
                  flex: 2,
                  child: Text(
                    _tr(lang, 'بڕ × نرخ', 'كمية×سعر', 'Qty×Price'),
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
            ...ticket.items.asMap().entries.map((entry) {
              final idx = entry.key + 1;
              final item = entry.value;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 5,
                      child: Text(
                        '$idx. ${item.name}',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '${item.quantity}×${_formatNumber(item.unitPriceMinor)}',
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
                        _formatNumber(item.lineTotalMinor),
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
            const Divider(height: 14, color: Color(0xFFCBD5E1)),
            _ticketMiniRow(
              _tr(lang, 'جۆری دەرمان / پاکەت', 'الأصناف / العلب', 'Types / Pkgs'),
              '${ticket.items.length} / ${ticket.totalPackages}',
            ),
            _ticketMiniRow(
              _tr(lang, 'کۆی پێش داشکاندن', 'قبل الخصم', 'Subtotal'),
              _money(ticket.grossTotalMinor),
            ),
            _ticketMiniRow(
              _tr(lang, 'داشکاندن', 'الخصم', 'Discount'),
              ticket.discountMinor > 0
                  ? '-${_money(ticket.discountMinor)}'
                  : _money(0),
              valueColor: ticket.discountMinor > 0 ? _orange : _muted,
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFEAF2FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'GRAND TOTAL'),
                      style: const TextStyle(
                        color: _navy,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Text(
                    _money(ticket.netTotalMinor),
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            if (_selectedPayCurrency != 'IQD') ...<Widget>[
              const SizedBox(height: 4),
              _ticketMiniRow(
                '${_tr(lang, 'بەرامبەر بە', 'يعادل بـ', 'Equivalent in')} $_selectedPayCurrency',
                '${_formatForeign(ticket.netTotalMinor / _activeExchangeRate)} $_selectedPayCurrency',
                valueColor: _blue,
              ),
            ],
            const SizedBox(height: 4),
            _ticketMiniRow(
              _tr(lang, 'پارەی وەرگیراو', 'المستلم', 'Received'),
              _money(ticket.receivedMinor),
            ),
            _ticketMiniRow(
              _tr(lang, 'پارەی گەڕاوە', 'الباقي', 'Change'),
              _money(ticket.changeMinor),
              valueColor: _green,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => _printTicket(ticket),
              style: FilledButton.styleFrom(
                backgroundColor: _navy,
                padding: const EdgeInsets.symmetric(vertical: 11),
              ),
              icon: const Icon(Icons.print_rounded, size: 18),
              label: Text(
                _tr(
                  lang,
                  'چاپکردن و خەزن کردن',
                  'طباعة وحفظ',
                  'Print & Save',
                ),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _ticketMiniRow(
    String label,
    String value, {
    Color? valueColor,
  }) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                color: valueColor ?? _ink,
                fontSize: 12,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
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
          fontSize: 13.5,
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
              onPressed: _loadingContext ? null : _loadContext,
              icon: const Icon(Icons.refresh, color: _danger),
            ),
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

  Widget _qtyButton({
    required IconData icon,
    required VoidCallback? onPressed,
  }) =>
      SizedBox(
        width: 34,
        height: 34,
        child: IconButton.filledTonal(
          padding: EdgeInsets.zero,
          onPressed: _submitting ? null : onPressed,
          icon: Icon(icon, size: 17),
        ),
      );
}

// ============================================================================
// DIALOG: RECENT SALES / VOID (RETURN) / EDIT IN CART
// ============================================================================

enum _RecentSaleActionMode { voidOnly, editInCart }

class _RecentSaleAction {
  const _RecentSaleAction({
    required this.mode,
    required this.sale,
    this.reason,
  });

  final _RecentSaleActionMode mode;
  final _RecentSaleRow sale;
  final String? reason;
}

class _RecentSaleItem {
  const _RecentSaleItem({
    required this.packageId,
    required this.tradeName,
    required this.packageName,
    required this.packageCount,
    required this.lineTotalBaseMinor,
  });

  factory _RecentSaleItem.fromMap(Map<String, dynamic> map) => _RecentSaleItem(
        packageId: (map['package_id'] ?? '').toString(),
        tradeName: (map['trade_name'] ?? '').toString(),
        packageName: (map['package_name'] ?? '').toString(),
        packageCount: _toInt(map['package_count']),
        lineTotalBaseMinor: _toInt(map['line_total_base_minor']),
      );

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  final String packageId;
  final String tradeName;
  final String packageName;
  final int packageCount;
  final int lineTotalBaseMinor;
}

class _RecentSaleRow {
  const _RecentSaleRow({
    required this.saleId,
    required this.receiptNumber,
    required this.createdAt,
    required this.subtotalBaseMinor,
    required this.discountBaseMinor,
    required this.totalBaseMinor,
    required this.cashPaidBaseMinor,
    required this.creditBaseMinor,
    required this.voidedAt,
    required this.voidReason,
    required this.items,
    this.sellerName,
  });

  factory _RecentSaleRow.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = rawItems is List
        ? rawItems
            .whereType<Map>()
            .map((e) => _RecentSaleItem.fromMap(Map<String, dynamic>.from(e)))
            .toList(growable: false)
        : const <_RecentSaleItem>[];
    final rawCreated = map['created_at']?.toString();
    final rawVoided = map['voided_at']?.toString();

    return _RecentSaleRow(
      saleId: (map['sale_id'] ?? '').toString(),
      receiptNumber: (map['receipt_number'] ?? '').toString(),
      createdAt: rawCreated != null ? DateTime.tryParse(rawCreated)?.toLocal() : null,
      subtotalBaseMinor: _toInt(map['subtotal_base_minor']),
      discountBaseMinor: _toInt(map['discount_base_minor']),
      totalBaseMinor: _toInt(map['total_base_minor']),
      cashPaidBaseMinor: _toInt(map['cash_paid_base_minor']),
      creditBaseMinor: _toInt(map['credit_base_minor']),
      voidedAt: rawVoided != null ? DateTime.tryParse(rawVoided)?.toLocal() : null,
      voidReason: map['void_reason']?.toString(),
      items: items,
      sellerName: (map['seller_name'] ??
              map['cashier_name'] ??
              map['staff_name'] ??
              map['actor_name'])
          ?.toString(),
    );
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  bool get isVoided => voidedAt != null;

  final String saleId;
  final String receiptNumber;
  final DateTime? createdAt;
  final int subtotalBaseMinor;
  final int discountBaseMinor;
  final int totalBaseMinor;
  final int cashPaidBaseMinor;
  final int creditBaseMinor;
  final DateTime? voidedAt;
  final String? voidReason;
  final List<_RecentSaleItem> items;
  final String? sellerName;
}

class _RecentSalesDialog extends StatefulWidget {
  const _RecentSalesDialog({
    required this.client,
    required this.pharmacyId,
    required this.currency,
    required this.lang,
    required this.formatNumber,
    required this.onPrintSale,
  });

  final SupabaseClient client;
  final String pharmacyId;
  final String currency;
  final RenmaAppLanguage lang;
  final String Function(int) formatNumber;
  final void Function(_RecentSaleRow sale) onPrintSale;

  @override
  State<_RecentSalesDialog> createState() => _RecentSalesDialogState();
}

class _RecentSalesDialogState extends State<_RecentSalesDialog> {
  final TextEditingController _search = TextEditingController();
  bool _loading = true;
  String? _error;
  String? _lastAutoTriggeredKey;
  List<_RecentSaleRow> _sales = const <_RecentSaleRow>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final raw = await widget.client.rpc(
        'renma_pharmacy_recent_sales_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': widget.pharmacyId,
          'p_limit': 40,
        },
      );
      final rows = raw is List
          ? raw
              .whereType<Map>()
              .map((r) => _RecentSaleRow.fromMap(Map<String, dynamic>.from(r)))
              .toList(growable: false)
          : const <_RecentSaleRow>[];
      if (!mounted) return;
      setState(() {
        _sales = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  String _fmtDate(DateTime? dt) {
    if (dt == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _confirmAction(
    _RecentSaleRow sale,
    _RecentSaleActionMode mode,
  ) async {
    final lang = widget.lang;
    final reasonController = TextEditingController(
      text: mode == _RecentSaleActionMode.editInCart
          ? _tr(lang, 'دەستکاریکردن لەسەر داوای مشتەری', 'تعديل بطلب العميل', 'Customer requested edit')
          : _tr(lang, 'گەڕاندنەوە لەسەر داوای مشتەری', 'إرجاع بطلب العميل', 'Customer return'),
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          mode == _RecentSaleActionMode.editInCart
              ? _tr(
                  lang,
                  'دەستکاریکردنی وەسڵی #${sale.receiptNumber}',
                  'تعديل الفاتورة #${sale.receiptNumber}',
                  'Edit Receipt #${sale.receiptNumber}',
                )
              : _tr(
                  lang,
                  'هەڵوەشاندنەوە و گەڕاندنەوەی #${sale.receiptNumber}',
                  'إلغاء وإرجاع الفاتورة #${sale.receiptNumber}',
                  'Void & Return #${sale.receiptNumber}',
                ),
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                mode == _RecentSaleActionMode.editInCart
                    ? _tr(
                        lang,
                        'وەسڵە کۆنەکە هەڵدەوەشێتەوە، دەرمانەکان دەگەڕێنەوە کۆگا و هەموویان دەخرێنە ناو سەبەتەی POS تا بتوانیت دەرمان زیاد یان کەم بکەیت یان نرخ بگۆڕیت.',
                        'سيتم إلغاء الفاتورة القديمة وإرجاع الأدوية للمخزون وتحميلها إلى سلة POS لإضافة أو حذف أدوية أو تعديل الأسعار.',
                        'The old receipt will be voided, stock restored, and all items loaded into the POS cart so you can add, remove, or edit prices.',
                      )
                    : _tr(
                        lang,
                        'هەموو دەرمانەکانی ئەم وەسڵە دەگەڕێنەوە ناو کۆگا و بڕی ${widget.formatNumber(sale.cashPaidBaseMinor)} ${widget.currency} لە سندوق کەم دەکرێتەوە بۆ گەڕاندنەوە بە مشتەری.',
                        'سيتم إرجاع جميع أدوية هذه الفاتورة للمخزون وخصم ${widget.formatNumber(sale.cashPaidBaseMinor)} ${widget.currency} من الصندوق لإرجاعها للعميل.',
                        'All items will be returned to stock and ${widget.formatNumber(sale.cashPaidBaseMinor)} ${widget.currency} reversed from cash to refund the customer.',
                      ),
                style: const TextStyle(fontSize: 13, height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                decoration: InputDecoration(
                  labelText: _tr(lang, 'هۆکار (ئارەزوومەندانە)', 'السبب (اختياري)', 'Reason (optional)'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr(lang, 'پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: mode == _RecentSaleActionMode.editInCart
                  ? const Color(0xFF1268E8)
                  : const Color(0xFFE43D4F),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: Icon(
              mode == _RecentSaleActionMode.editInCart
                  ? Icons.shopping_cart_checkout_rounded
                  : Icons.undo_rounded,
              size: 18,
            ),
            label: Text(
              mode == _RecentSaleActionMode.editInCart
                  ? _tr(lang, 'گواستنەوە بۆ سەبەتە', 'نقل إلى السلة', 'Load into Cart')
                  : _tr(lang, 'دڵنیام — هەڵیبوەشێنەرەوە', 'تأكيد الإلغاء والإرجاع', 'Confirm Void & Return'),
            ),
          ),
        ],
      ),
    );

    final reason = reasonController.text.trim();
    reasonController.dispose();

    if (confirmed == true && mounted) {
      Navigator.of(context).pop(
        _RecentSaleAction(
          mode: mode,
          sale: sale,
          reason: reason.isEmpty ? null : reason,
        ),
      );
    }
  }

  void _tryInstantReturnByQuery(String rawQuery) {
    if (_loading) return;
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return;

    // Match by exact receipt number (#12 or 12) or full three-part name (at least 3 words matching)
    final normalizedReceipt = q.startsWith('#') ? q.substring(1).trim() : q;
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    _RecentSaleRow? match;
    for (final s in _sales) {
      final recNo = s.receiptNumber.trim().toLowerCase();
      final itemsText = s.items
          .map((i) => '${i.tradeName} ${i.packageName}')
          .join(' ')
          .toLowerCase();
      final reasonText = (s.voidReason ?? '').toLowerCase();
      final haystack = '$recNo $itemsText $reasonText';

      final exactReceiptMatch =
          recNo == normalizedReceipt || '#$recNo' == q;
      final fullThreePartNameMatch =
          words.length >= 3 && words.every((w) => haystack.contains(w));

      if (exactReceiptMatch || fullThreePartNameMatch) {
        match = s;
        break;
      }
    }

    if (match != null) {
      final triggerKey = '${match.saleId}|$q';
      if (_lastAutoTriggeredKey == triggerKey) return;
      _lastAutoTriggeredKey = triggerKey;

      final lang = widget.lang;
      final reason = _tr(
        lang,
        'گەڕاندنەوەی ڕاستەوخۆ بە گەڕان: ${rawQuery.trim()}',
        'إرجاع مباشر بالبحث: ${rawQuery.trim()}',
        'Direct return by lookup: ${rawQuery.trim()}',
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pop(
          _RecentSaleAction(
            mode: _RecentSaleActionMode.voidOnly,
            sale: match!,
            reason: reason,
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final q = _search.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _sales
        : _sales.where((s) {
            final itemsText = s.items.map((i) => i.tradeName).join(' ');
            return '${s.receiptNumber} $itemsText ${s.voidReason ?? ''}'
                .toLowerCase()
                .contains(q);
          }).toList(growable: false);

    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.history_rounded, color: Color(0xFF071F73)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _tr(
                lang,
                'وەسڵە کۆنەکان — گەڕاندنەوە و دەستکاری',
                'الفواتير السابقة — إرجاع وتعديل',
                'Recent Sales — Return & Edit',
              ),
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
          ),
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 520,
        child: Column(
          children: <Widget>[
            TextField(
              controller: _search,
              autofocus: true,
              onChanged: (val) {
                setState(() {});
                _tryInstantReturnByQuery(val);
              },
              onSubmitted: _tryInstantReturnByQuery,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.undo_rounded),
                hintText: _tr(
                  lang,
                  'ژمارەی وەسڵ یان ناوی تەواوی سیانی بنووسە تا ڕاستەوخۆ بگەڕێتەوە...',
                  'اكتب رقم الفاتورة أو الاسم الثلاثي الكامل لترجع مباشرة...',
                  'Type receipt number or full three-part name to return directly...',
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: Color(0xFFE43D4F)),
                          ),
                        )
                      : filtered.isEmpty
                          ? Center(
                              child: Text(
                                _tr(
                                  lang,
                                  'هیچ وەسڵێکی فرۆشتن نەدۆزرایەوە.',
                                  'لم يتم العثور على فواتير.',
                                  'No sales receipts found.',
                                ),
                                style: const TextStyle(color: Color(0xFF61718E)),
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final sale = filtered[idx];
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: sale.isVoided
                                        ? const Color(0xFFFFF5F6)
                                        : const Color(0xFFF8FAFE),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: sale.isVoided
                                          ? const Color(0xFFFFC8D0)
                                          : const Color(0xFFDCE5F1),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: <Widget>[
                                      Wrap(
                                        alignment:
                                            WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: <Widget>[
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Text(
                                                '#${sale.receiptNumber}',
                                                style: const TextStyle(
                                                  color: Color(0xFF071F73),
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 14.5,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                _fmtDate(sale.createdAt),
                                                style: const TextStyle(
                                                  color: Color(0xFF61718E),
                                                  fontSize: 11.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              if (sale.isVoided)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFFEEF1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      999,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    _tr(
                                                      lang,
                                                      'هەڵوەشێنراوەتەوە',
                                                      'ملغاة / مرتجعة',
                                                      'VOIDED',
                                                    ),
                                                    style: const TextStyle(
                                                      color: Color(0xFFE43D4F),
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w900,
                                                    ),
                                                  ),
                                                ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '${widget.formatNumber(sale.totalBaseMinor)} ${widget.currency}',
                                                style: TextStyle(
                                                  color: sale.isVoided
                                                      ? const Color(0xFF61718E)
                                                      : const Color(0xFF079447),
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 14.5,
                                                  decoration: sale.isVoided
                                                      ? TextDecoration.lineThrough
                                                      : null,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ...sale.items.map(
                                        (it) => Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 1.5,
                                          ),
                                          child: Row(
                                            children: <Widget>[
                                              Expanded(
                                                child: Text(
                                                  '• ${it.tradeName} (${it.packageName}) × ${it.packageCount}',
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    color: Color(0xFF102A56),
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                '${widget.formatNumber(it.lineTotalBaseMinor)} ${widget.currency}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w700,
                                                  color: Color(0xFF61718E),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (sale.isVoided &&
                                          (sale.voidReason ?? '').isNotEmpty) ...<Widget>[
                                        const SizedBox(height: 4),
                                        Text(
                                          '${_tr(lang, 'هۆکار', 'السبب', 'Reason')}: ${sale.voidReason}',
                                          style: const TextStyle(
                                            color: Color(0xFFE43D4F),
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        alignment: WrapAlignment.end,
                                        children: <Widget>[
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                widget.onPrintSale(sale),
                                            icon: const Icon(
                                              Icons.print_rounded,
                                              size: 16,
                                            ),
                                            label: Text(
                                              _tr(
                                                lang,
                                                'چاپی بلیت',
                                                'طباعة الفاتورة',
                                                'Print Ticket',
                                              ),
                                            ),
                                          ),
                                          if (!sale.isVoided) ...<Widget>[
                                            OutlinedButton.icon(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor:
                                                    const Color(0xFFE43D4F),
                                              ),
                                              onPressed: () => _confirmAction(
                                                sale,
                                                _RecentSaleActionMode.voidOnly,
                                              ),
                                              icon: const Icon(
                                                Icons.undo_rounded,
                                                size: 16,
                                              ),
                                              label: Text(
                                                _tr(
                                                  lang,
                                                  'گەڕاندنەوەی تەواو (نامەوێ)',
                                                  'إرجاع كامل (إلغاء)',
                                                  'Full Return (Void)',
                                                ),
                                              ),
                                            ),
                                            FilledButton.tonalIcon(
                                              onPressed: () => _confirmAction(
                                                sale,
                                                _RecentSaleActionMode.editInCart,
                                              ),
                                              icon: const Icon(
                                                Icons.edit_rounded,
                                                size: 16,
                                              ),
                                              label: Text(
                                                _tr(
                                                  lang,
                                                  'دەستکاری لە سەبەتە (زیاد/کەم/نرخ)',
                                                  'تعديل في السلة (إضافة/حذف/سعر)',
                                                  'Edit in Cart (Add/Remove/Price)',
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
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
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_tr(lang, 'داخستن', 'إغلاق', 'Close')),
        ),
      ],
    );
  }
}

// ============================================================================
// DIALOGS: FIRST-TIME PRICE, OWNER SINGLE PRICE EDITOR, OWNER BULK PRICING
// ============================================================================

class _PriceFetchResult {
  const _PriceFetchResult({
    required this.prices,
    required this.tableMissing,
  });

  final Map<String, int>? prices;
  final bool tableMissing;
}

class _PriceDialogResult {
  const _PriceDialogResult({
    required this.price,
    required this.saveAsDefault,
  });

  final int price;
  final bool saveAsDefault;
}

class _SaleUnitPriceDialog extends StatefulWidget {
  const _SaleUnitPriceDialog({
    required this.lang,
    required this.tradeName,
    required this.packageName,
    required this.availablePackages,
    required this.currency,
    required this.fromBarcode,
    required this.isOwner,
    this.nextExpiryDate,
    this.daysUntilExpiry,
  });

  final RenmaAppLanguage lang;
  final String tradeName;
  final String packageName;
  final int availablePackages;
  final String currency;
  final bool fromBarcode;
  final bool isOwner;
  final String? nextExpiryDate;
  final int? daysUntilExpiry;

  @override
  State<_SaleUnitPriceDialog> createState() => _SaleUnitPriceDialogState();
}

class _SaleUnitPriceDialogState extends State<_SaleUnitPriceDialog> {
  final TextEditingController _price = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _saveAsDefault = true;

  @override
  void dispose() {
    _focusNode.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    final value = int.tryParse(_price.text.trim());
    if (value == null || value <= 0) return;
    Navigator.of(context).pop(
      _PriceDialogResult(
        price: value,
        saveAsDefault: widget.isOwner && _saveAsDefault,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final days = widget.daysUntilExpiry;
    final showExpiryWarning = days != null && days <= 90;
    final warningColor = (days != null && days <= 30)
        ? const Color(0xFFE43D4F)
        : const Color(0xFFD95F02);
    final afterAddingOne = max(0, widget.availablePackages - 1);

    return AlertDialog(
      title: Text(widget.tradeName),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F8FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDCE5F1)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${widget.packageName} • ${_tr(lang, 'لە کۆگا هەیە', 'متوفر في المخزون', 'In warehouse')}: '
                      '${widget.availablePackages} ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                      style: const TextStyle(
                        color: Color(0xFF102A56),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${_tr(lang, 'دوای فرۆشتنی ١ پاکەت لە کۆگا دەمێنێتەوە', 'سيتبقى في المخزون بعد بيع علبة واحدة', 'Remaining in warehouse after 1 pkg')}: '
                      '$afterAddingOne ${_tr(lang, 'پاکەت', 'علبة', 'pkg')}',
                      style: TextStyle(
                        color: afterAddingOne <= 5
                            ? const Color(0xFFD95F02)
                            : const Color(0xFF079447),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (showExpiryWarning) ...<Widget>[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: warningColor.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: warningColor.withValues(alpha: .35)),
                  ),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.warning_amber_rounded,
                        color: warningColor,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _tr(
                            lang,
                            'ئاگاداری FEFO: نزیکترین بەسەرچوون ${widget.nextExpiryDate ?? ''} ($days ڕۆژ ماوە)',
                            'تنبيه FEFO: أقرب انتهاء صلاحية ${widget.nextExpiryDate ?? ''} (متبقي $days يوم)',
                            'FEFO Alert: Nearest expiry ${widget.nextExpiryDate ?? ''} (${days}d left)',
                          ),
                          style: TextStyle(
                            color: warningColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),
              TextField(
                controller: _price,
                focusNode: _focusNode,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText:
                      '${_tr(lang, 'نرخی فرۆشتنی یەک پاکەت', 'سعر بيع العلبة الواحدة', 'Selling price per package')} (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              if (widget.isOwner) ...<Widget>[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _saveAsDefault,
                  onChanged: (v) => setState(() => _saveAsDefault = v ?? true),
                  title: Text(
                    _tr(
                      lang,
                      'خەزنکردن وەک نرخی جێگیر (بۆ فرۆشتنەکانی داهاتوو خۆکار بێت)',
                      'حفظ كسعر ثابت (ليظهر تلقائياً في المبيعات القادمة)',
                      'Save as fixed price (auto-fill in future sales)',
                    ),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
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
        FilledButton(
          onPressed: _submit,
          child: Text(
            _tr(lang, 'زیادکردن بۆ سەبەتە', 'إضافة إلى السلة', 'Add to Cart'),
          ),
        ),
      ],
    );
  }
}

class _OwnerPriceEditorDialog extends StatefulWidget {
  const _OwnerPriceEditorDialog({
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
  State<_OwnerPriceEditorDialog> createState() =>
      _OwnerPriceEditorDialogState();
}

class _OwnerPriceEditorDialogState extends State<_OwnerPriceEditorDialog> {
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
    final raw = (base * (1 + percent / 100)).round();
    final next = max(0, raw);
    _controller.text = '$next';
    _controller.selection =
        TextSelection.collapsed(offset: _controller.text.length);
  }

  String _fmt(int value) {
    final neg = value < 0;
    final s = value.abs().toString();
    final chunks = <String>[];
    for (var i = s.length; i > 0; i -= 3) {
      chunks.insert(0, s.substring(max(0, i - 3), i));
    }
    return '${neg ? '-' : ''}${chunks.join(',')}';
  }

  void _submit() {
    if (_value <= 0) return;
    Navigator.of(context).pop(_value);
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final diff = _value - widget.currentPrice;

    return AlertDialog(
      title: Row(
        children: <Widget>[
          const Icon(Icons.price_change_rounded, color: Color(0xFF071F73)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _tr(
                lang,
                'زیادکردن / کەمکردنەوەی نرخ (خاوەن)',
                'زيادة / تقليل السعر (المالك)',
                'Increase / Decrease Price (Owner)',
              ),
              style: const TextStyle(fontWeight: FontWeight.w900),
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
            children: <Widget>[
              Text(
                '${widget.tradeName} • ${widget.packageName}',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 15,
                  color: Color(0xFF102A56),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${_tr(lang, 'نرخی ئێستا', 'السعر الحالي', 'Current Price')}: '
                '${widget.currentPrice > 0 ? '${_fmt(widget.currentPrice)} ${widget.currency}' : _tr(lang, 'دیاری نەکراوە', 'غير محدد', 'Unset')}',
                style: const TextStyle(
                  color: Color(0xFF61718E),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText:
                      '${_tr(lang, 'نرخی فرۆشتنی نوێ', 'سعر البيع الجديد', 'New Selling Price')} (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
              ),
              if (widget.currentPrice > 0 && _value > 0 && diff != 0) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  '${diff > 0 ? '+' : ''}${_fmt(diff)} ${widget.currency}',
                  style: TextStyle(
                    color: diff > 0
                        ? const Color(0xFF079447)
                        : const Color(0xFFE43D4F),
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                _tr(lang, 'گۆڕینی خێرا بە بڕی پارە:', 'تعديل سريع بالمبلغ:', 'Quick Fixed Adjust:'),
                style: const TextStyle(
                  color: Color(0xFF61718E),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ActionChip(
                    label: const Text('-1,000', style: TextStyle(color: Color(0xFFE43D4F), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(-1000),
                  ),
                  ActionChip(
                    label: const Text('-500', style: TextStyle(color: Color(0xFFE43D4F), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustFixed(-500),
                  ),
                  ActionChip(
                    label: const Text('-250', style: TextStyle(color: Color(0xFFE43D4F), fontWeight: FontWeight.w800)),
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
                ],
              ),
              const SizedBox(height: 10),
              Text(
                _tr(lang, 'گۆڕینی خێرا بە ڕێژە (%):', 'تعديل سريع بالنسبة (%):', 'Quick Percent Adjust (%):'),
                style: const TextStyle(
                  color: Color(0xFF61718E),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  ActionChip(
                    label: const Text('-10%', style: TextStyle(color: Color(0xFFE43D4F), fontWeight: FontWeight.w800)),
                    onPressed: () => _adjustPercent(-10),
                  ),
                  ActionChip(
                    label: const Text('-5%', style: TextStyle(color: Color(0xFFE43D4F), fontWeight: FontWeight.w800)),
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

class _BulkPriceChange {
  const _BulkPriceChange({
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
    double raw;
    if (isPercent) {
      raw = oldPrice * (1 + sign * (amount / 100.0));
    } else {
      raw = oldPrice + (sign * amount);
    }
    var result = max(1, raw.round());
    if (roundTo250 && result >= 250) {
      result = max(250, ((result + 125) ~/ 250) * 250);
    }
    return result;
  }
}

class _OwnerBulkPriceDialog extends StatefulWidget {
  const _OwnerBulkPriceDialog({
    required this.lang,
    required this.itemCount,
    required this.currency,
  });

  final RenmaAppLanguage lang;
  final int itemCount;
  final String currency;

  @override
  State<_OwnerBulkPriceDialog> createState() => _OwnerBulkPriceDialogState();
}

class _OwnerBulkPriceDialogState extends State<_OwnerBulkPriceDialog> {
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
      _BulkPriceChange(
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
          'زیادکردن و کەمکردنەوەی بەکۆمەڵی نرخ',
          'تعديل الأسعار جماعياً',
          'Bulk Price Adjustment',
        ),
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                _tr(
                  lang,
                  'ئەم گۆڕانکارییە لەسەر ${widget.itemCount} دەرمانی نرخدار جێبەجێ دەکرێت:',
                  'سيتم تطبيق هذا التعديل على ${widget.itemCount} دواء مسعّر:',
                  'This change will apply to ${widget.itemCount} priced medicines:',
                ),
                style: const TextStyle(
                  color: Color(0xFF61718E),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: Text(_tr(lang, 'زیادکردن (+)', 'زيادة (+)', 'Increase (+)')),
                    selected: _isIncrease,
                    selectedColor: const Color(0xFFE8F8EE),
                    onSelected: (_) => setState(() => _isIncrease = true),
                  ),
                  ChoiceChip(
                    label: Text(_tr(lang, 'کەمکردنەوە (-)', 'تقليل (-)', 'Decrease (-)')),
                    selected: !_isIncrease,
                    selectedColor: const Color(0xFFFFEEF1),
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
                    label: Text(_tr(lang, 'بە ڕێژەی (%)', 'بالنسبة (%)', 'By Percent (%)')),
                    selected: _isPercent,
                    onSelected: (_) => setState(() => _isPercent = true),
                  ),
                  ChoiceChip(
                    label: Text(
                      '${_tr(lang, 'بە بڕی جێگیر', 'بمبلغ ثابت', 'Fixed Amount')} (${widget.currency})',
                    ),
                    selected: !_isPercent,
                    onSelected: (_) => setState(() => _isPercent = false),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: _isPercent
                      ? _tr(lang, 'ڕێژەی سەدی (%) — نموونە 5 یان 10', 'النسبة المئوية (%) — مثال 5 أو 10', 'Percentage (%) — e.g. 5 or 10')
                      : '${_tr(lang, 'بڕی پارە', 'المبلغ', 'Amount')} (${widget.currency})',
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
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
                      'خڕکردنەوەی نرخەکان بۆ نزیکترین ٢٥٠ دینار',
                      'تقريب الأسعار لأقرب 250 دينار',
                      'Round prices to nearest 250 IQD',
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

class _SaleLine {
  _SaleLine({
    required this.item,
    required int quantity,
    required int unitPriceMinor,
    this.hasSavedPrice = false,
  })  : quantityController = TextEditingController(text: '$quantity'),
        priceController = TextEditingController(text: '$unitPriceMinor');

  _PosCatalogRow item;
  final bool hasSavedPrice;
  final TextEditingController quantityController;
  final TextEditingController priceController;

  int get quantity => int.tryParse(quantityController.text.trim()) ?? 0;
  int get unitPriceMinor => int.tryParse(priceController.text.trim()) ?? 0;
  int get lineTotalMinor => quantity * unitPriceMinor;

  void setQuantity(int value) {
    quantityController.text = '$value';
    quantityController.selection = TextSelection.collapsed(
      offset: quantityController.text.length,
    );
  }

  void setPrice(int value) {
    priceController.text = '$value';
    priceController.selection = TextSelection.collapsed(
      offset: priceController.text.length,
    );
  }

  void dispose() {
    quantityController.dispose();
    priceController.dispose();
  }
}

class _PosContextRow {
  const _PosContextRow({
    required this.pharmacyId,
    required this.pharmacyName,
    required this.baseCurrencyCode,
    required this.staffId,
    required this.staffName,
    required this.staffRole,
    required this.paymentAccountId,
    required this.paymentAccountCode,
    required this.paymentAccountName,
  });

  factory _PosContextRow.fromMap(Map<String, dynamic> map) => _PosContextRow(
        pharmacyId: (map['pharmacy_id'] ?? '').toString(),
        pharmacyName: (map['pharmacy_name'] ?? '').toString(),
        baseCurrencyCode: (map['base_currency_code'] ?? '').toString(),
        staffId: (map['staff_id'] ?? '').toString(),
        staffName: (map['staff_name'] ?? '').toString(),
        staffRole: (map['staff_role'] ?? '').toString(),
        paymentAccountId: map['payment_account_id']?.toString(),
        paymentAccountCode: map['payment_account_code']?.toString(),
        paymentAccountName: map['payment_account_name']?.toString(),
      );

  final String pharmacyId;
  final String pharmacyName;
  final String baseCurrencyCode;
  final String staffId;
  final String staffName;
  final String staffRole;
  final String? paymentAccountId;
  final String? paymentAccountCode;
  final String? paymentAccountName;
}

class _PosCatalogRow {
  const _PosCatalogRow({
    required this.packageId,
    required this.medicineId,
    required this.tradeName,
    required this.genericName,
    required this.strength,
    required this.dosageForm,
    required this.prescriptionStatus,
    required this.packageName,
    required this.unitsPerPackage,
    required this.barcode,
    required this.availableUnits,
    required this.availablePackages,
    required this.nextExpiryDate,
    required this.expiryDate,
  });

  factory _PosCatalogRow.fromMap(Map<String, dynamic> map) {
    final rawExpiry = map['next_expiry_date']?.toString().trim();

    return _PosCatalogRow(
      packageId: (map['package_id'] ?? '').toString(),
      medicineId: (map['medicine_id'] ?? '').toString(),
      tradeName: (map['trade_name'] ?? '').toString(),
      genericName: map['generic_name']?.toString(),
      strength: map['strength']?.toString(),
      dosageForm: map['dosage_form']?.toString(),
      prescriptionStatus: map['prescription_status']?.toString(),
      packageName: (map['package_name'] ?? '').toString(),
      unitsPerPackage: _toInt(map['units_per_package']),
      barcode: map['barcode']?.toString(),
      availableUnits: _toInt(map['available_units']),
      availablePackages: _toInt(map['available_packages']),
      nextExpiryDate:
          (rawExpiry == null || rawExpiry.isEmpty) ? null : rawExpiry,
      expiryDate: _parseDateOnly(rawExpiry),
    );
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static DateTime? _parseDateOnly(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final normalized = raw.replaceAll('/', '-');
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;
    final local = parsed.isUtc ? parsed.toLocal() : parsed;
    return DateTime(local.year, local.month, local.day);
  }

  final String packageId;
  final String medicineId;
  final String tradeName;
  final String? genericName;
  final String? strength;
  final String? dosageForm;
  final String? prescriptionStatus;
  final String packageName;
  final int unitsPerPackage;
  final String? barcode;
  final int availableUnits;
  final int availablePackages;
  final String? nextExpiryDate;
  final DateTime? expiryDate;

  int? daysUntilExpiry(DateTime today) {
    final expiry = expiryDate;
    if (expiry == null) return null;
    return expiry.difference(today).inDays;
  }

  _PosExpiryBucket bucket(DateTime today) {
    final days = daysUntilExpiry(today);
    if (days == null) return _PosExpiryBucket.unknown;
    if (days < 0) return _PosExpiryBucket.expired;
    if (days <= 30) return _PosExpiryBucket.days30;
    if (days <= 60) return _PosExpiryBucket.days60;
    if (days <= 90) return _PosExpiryBucket.days90;
    return _PosExpiryBucket.safe;
  }
}
