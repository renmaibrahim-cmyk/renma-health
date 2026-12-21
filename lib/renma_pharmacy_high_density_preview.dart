import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RenmaPharmacyLivePos extends StatefulWidget {
  const RenmaPharmacyLivePos({super.key});

  @override
  State<RenmaPharmacyLivePos> createState() => _RenmaPharmacyLivePosState();
}

class _RenmaPharmacyLivePosState extends State<RenmaPharmacyLivePos> {
  static const Color _emerald = Color(0xFF009D70);
  static const Color _ink = Color(0xFF25364D);
  static const Color _muted = Color(0xFF71809A);
  static const Color _border = Color(0xFFE2E8EF);
  static const Color _danger = Color(0xFFD93351);

  final SupabaseClient _client = Supabase.instance.client;
  final TextEditingController _search = TextEditingController();
  final TextEditingController _totalMinor = TextEditingController();

  bool _loadingContext = true;
  bool _loadingCatalog = false;
  bool _submitting = false;
  String? _error;

  List<_PosContextRow> _contextRows = const <_PosContextRow>[];
  List<_PosCatalogRow> _catalog = const <_PosCatalogRow>[];

  String? _pharmacyId;
  String? _paymentAccountId;
  String? _packageId;
  int _packageCount = 1;

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  @override
  void dispose() {
    _search.dispose();
    _totalMinor.dispose();
    super.dispose();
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

  List<_PosContextRow> get _pharmacies {
    final unique = <String, _PosContextRow>{};
    for (final row in _contextRows) {
      unique.putIfAbsent(row.pharmacyId, () => row);
    }
    return unique.values.toList(growable: false);
  }

  List<_PosContextRow> get _paymentAccounts => _contextRows
      .where((row) =>
          row.pharmacyId == _pharmacyId && row.paymentAccountId != null)
      .toList(growable: false);

  _PosContextRow? get _activeContext {
    for (final row in _contextRows) {
      if (row.pharmacyId == _pharmacyId) return row;
    }
    return null;
  }

  _PosCatalogRow? get _selectedPackage {
    for (final row in _catalog) {
      if (row.packageId == _packageId) return row;
    }
    return null;
  }

  Future<void> _loadContext() async {
    if (_client.auth.currentUser == null) {
      if (!mounted) return;
      setState(() {
        _loadingContext = false;
        _error = 'هەژمارەکەت چووەتە دەرەوە. دووبارە بچۆ ژوورەوە.';
      });
      return;
    }

    setState(() {
      _loadingContext = true;
      _error = null;
    });

    try {
      final raw = await _client.rpc('renma_pharmacy_pos_context_v1');
      final rows = _mapRows(raw)
          .map(_PosContextRow.fromMap)
          .toList(growable: false);

      if (!mounted) return;

      if (rows.isEmpty) {
        setState(() {
          _contextRows = const <_PosContextRow>[];
          _pharmacyId = null;
          _paymentAccountId = null;
          _catalog = const <_PosCatalogRow>[];
          _loadingContext = false;
          _error =
              'هیچ دەرمانخانە/کارمەندێکی LIVE بۆ ئەم هەژمارە نەدۆزرایەوە.';
        });
        return;
      }

      final firstPharmacyId = rows.first.pharmacyId;
      String? firstPaymentAccountId;
      for (final row in rows) {
        if (row.pharmacyId == firstPharmacyId &&
            row.paymentAccountId != null) {
          firstPaymentAccountId = row.paymentAccountId;
          break;
        }
      }

      setState(() {
        _contextRows = rows;
        _pharmacyId = firstPharmacyId;
        _paymentAccountId = firstPaymentAccountId;
        _loadingContext = false;
      });

      await _loadCatalog();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingContext = false;
        _error = 'نەتوانرا POS ـی LIVE باربکرێت: $error';
      });
    }
  }

  Future<void> _selectPharmacy(String? pharmacyId) async {
    if (pharmacyId == null || pharmacyId == _pharmacyId) return;

    final accounts = _contextRows
        .where((row) =>
            row.pharmacyId == pharmacyId && row.paymentAccountId != null)
        .toList(growable: false);

    setState(() {
      _pharmacyId = pharmacyId;
      _paymentAccountId =
          accounts.isEmpty ? null : accounts.first.paymentAccountId;
      _packageId = null;
      _packageCount = 1;
      _catalog = const <_PosCatalogRow>[];
      _totalMinor.clear();
      _error = null;
    });

    await _loadCatalog();
  }

  Future<void> _loadCatalog() async {
    final pharmacyId = _pharmacyId;
    if (pharmacyId == null || _loadingCatalog) return;

    setState(() {
      _loadingCatalog = true;
      _error = null;
    });

    try {
      final raw = await _client.rpc(
        'renma_pharmacy_pos_catalog_v1',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_search': _search.text.trim(),
          'p_limit': 100,
          'p_offset': 0,
        },
      );

      final rows = _mapRows(raw)
          .map(_PosCatalogRow.fromMap)
          .toList(growable: false);

      if (!mounted) return;

      final selectedStillExists =
          rows.any((row) => row.packageId == _packageId);

      setState(() {
        _catalog = rows;
        if (!selectedStillExists) {
          _packageId = null;
          _packageCount = 1;
          _totalMinor.clear();
        }
        _loadingCatalog = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingCatalog = false;
        _error = 'نەتوانرا لیستی دەرمانەکان بخوێندرێتەوە: $error';
      });
    }
  }

  Future<void> _submitSale() async {
    if (_submitting) return;

    final pharmacyId = _pharmacyId;
    final paymentAccountId = _paymentAccountId;
    final selected = _selectedPackage;
    final totalMinor = int.tryParse(_totalMinor.text.trim());

    if (pharmacyId == null) {
      _showMessage('دەرمانخانە دیاری نەکراوە.');
      return;
    }
    if (paymentAccountId == null) {
      _showMessage('هەژماری کاش/بانک دیاری نەکراوە.');
      return;
    }
    if (selected == null) {
      _showMessage('دەرمان/پاکەت هەڵبژێرە.');
      return;
    }
    if (_packageCount < 1 || _packageCount > selected.availablePackages) {
      _showMessage('بڕی فرۆشتن لە ستۆکی بەردەست زیاترە.');
      return;
    }
    if (totalMinor == null || totalMinor <= 0) {
      _showMessage('کۆی نرخی فرۆشتن بە ژمارەی دروست بنووسە.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final saleRaw = await _client.rpc(
        'renma_pharmacy_record_sale_v2',
        params: <String, dynamic>{
          'p_pharmacy_id': pharmacyId,
          'p_customer_id': null,
          'p_payment_account_id': paymentAccountId,
          'p_items': <Map<String, dynamic>>[
            <String, dynamic>{
              'package_id': selected.packageId,
              'package_count': _packageCount,
              'line_total_minor': totalMinor,
            },
          ],
          'p_discount_minor': 0,
          'p_cash_paid_minor': totalMinor,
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

      setState(() {
        _packageId = null;
        _packageCount = 1;
        _totalMinor.clear();
      });

      await _showReceipt(receipt);
      await _loadCatalog();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'فرۆشتن تۆمار نەکرا: $error';
      });
      _showMessage('فرۆشتن تۆمار نەکرا. هەڵەکە لە خوارەوە نیشان دراوە.');
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _showReceipt(Map<String, dynamic> receipt) async {
    final currency =
        (receipt['base_currency_code'] ?? _activeContext?.baseCurrencyCode ?? '')
            .toString();
    final receiptNumber = receipt['receipt_number']?.toString() ?? '—';
    final total = _asInt(receipt['total_base_minor']);
    final paid = _asInt(receipt['cash_paid_base_minor']);
    final credit = _asInt(receipt['credit_base_minor']);

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('فرۆشتن سەرکەوتوو بوو ✅'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text('ژمارەی پسوڵە: $receiptNumber'),
            const SizedBox(height: 8),
            Text('کۆی فرۆشتن: $total $currency'),
            Text('پارەدراو: $paid $currency'),
            Text('قەرز: $credit $currency'),
          ],
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('باشە'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  InputDecoration _input(String label, IconData icon) => InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _border),
        ),
      );

  Widget _statusBox(String text, {bool error = false}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: error ? const Color(0xFFFFEEF1) : const Color(0xFFE9F8F2),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: error ? const Color(0xFFFFC9D2) : const Color(0xFFBFE9D9),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: error ? _danger : _emerald,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_loadingContext) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_contextRows.isEmpty) {
      return _statusBox(
        _error ?? 'هیچ POS ـێکی LIVE بۆ ئەم هەژمارە نەدۆزرایەوە.',
        error: true,
      );
    }

    final pharmacies = _pharmacies;
    final accounts = _paymentAccounts;
    final selected = _selectedPackage;
    final activeContext = _activeContext;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: _border),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  const Icon(Icons.point_of_sale, color: _emerald),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'کاشێری خێرا — LIVE',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: _ink,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2F7EF),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'SUPABASE LIVE',
                      style: TextStyle(
                        color: _emerald,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '${activeContext?.pharmacyName ?? ''} • '
                '${activeContext?.staffName ?? ''} • '
                '${activeContext?.staffRole ?? ''}',
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
              const SizedBox(height: 14),
              if (pharmacies.length > 1) ...<Widget>[
                DropdownButtonFormField<String>(
                  key: ValueKey<String?>(_pharmacyId),
                  initialValue: _pharmacyId,
                  isExpanded: true,
                  decoration: _input('دەرمانخانە', Icons.local_pharmacy_outlined),
                  items: pharmacies
                      .map(
                        (row) => DropdownMenuItem<String>(
                          value: row.pharmacyId,
                          child: Text(row.pharmacyName),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: _submitting ? null : _selectPharmacy,
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _search,
                      enabled: !_submitting,
                      onSubmitted: (_) => _loadCatalog(),
                      decoration: _input(
                        'گەڕان بە ناو یان بارکۆد',
                        Icons.search,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      onPressed:
                          _loadingCatalog || _submitting ? null : _loadCatalog,
                      icon: _loadingCatalog
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.search),
                      label: const Text('گەڕان'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey<String?>(_packageId),
                initialValue: _packageId,
                isExpanded: true,
                decoration:
                    _input('دەرمان / پاکەت هەڵبژێرە', Icons.qr_code_scanner),
                items: _catalog
                    .map(
                      (row) => DropdownMenuItem<String>(
                        value: row.packageId,
                        child: Text(
                          '${row.tradeName} — ${row.packageName}'
                          '${row.barcode.isEmpty ? '' : ' • ${row.barcode}'}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _submitting
                    ? null
                    : (value) {
                        setState(() {
                          _packageId = value;
                          _packageCount = 1;
                          _totalMinor.clear();
                        });
                      },
              ),
              if (_catalog.isEmpty && !_loadingCatalog) ...<Widget>[
                const SizedBox(height: 10),
                const Text(
                  'هیچ پاکەتێکی فرۆشراوی بەردەست نەدۆزرایەوە.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
              ],
              if (selected != null) ...<Widget>[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    Chip(
                      label: Text(
                        'پاکەتی بەردەست: ${selected.availablePackages}',
                      ),
                    ),
                    Chip(
                      label: Text('دانە/پاکەت: ${selected.unitsPerPackage}'),
                    ),
                    if (selected.nextExpiryDate != null)
                      Chip(
                        label: Text(
                          'نزیکترین بەسەرچوون: ${selected.nextExpiryDate}',
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    const Text(
                      'بڕی پاکەت:',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    IconButton(
                      onPressed: !_submitting && _packageCount > 1
                          ? () => setState(() => _packageCount--)
                          : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      '$_packageCount',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    IconButton(
                      onPressed: !_submitting &&
                              _packageCount < selected.availablePackages
                          ? () => setState(() => _packageCount++)
                          : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _totalMinor,
                  enabled: !_submitting,
                  keyboardType: TextInputType.number,
                  decoration: _input(
                    'کۆی نرخ بە بچووکترین یەکەی ${activeContext?.baseCurrencyCode ?? 'دراو'}',
                    Icons.payments_outlined,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'ئەم وەشانە cash sale ـە: داشکاندن = 0، قەرز = 0. '
                  'FEFO و COGS لە سێرڤەر بە خۆکار جێبەجێ دەبن.',
                  style: TextStyle(color: _muted, fontSize: 11, height: 1.5),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: ValueKey<String?>(_paymentAccountId),
                initialValue: _paymentAccountId,
                isExpanded: true,
                decoration:
                    _input('هەژماری وەرگرتنی پارە', Icons.account_balance_wallet_outlined),
                items: accounts
                    .where((row) => row.paymentAccountId != null)
                    .map(
                      (row) => DropdownMenuItem<String>(
                        value: row.paymentAccountId!,
                        child: Text(
                          '${row.paymentAccountCode ?? ''} — '
                          '${row.paymentAccountName ?? ''}',
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: _submitting
                    ? null
                    : (value) => setState(() => _paymentAccountId = value),
              ),
              if (accounts.isEmpty) ...<Widget>[
                const SizedBox(height: 8),
                _statusBox(
                  'هیچ هەژماری کاش/بانکی base currency بۆ POS نەدۆزرایەوە.',
                  error: true,
                ),
              ],
              if (_error != null) ...<Widget>[
                const SizedBox(height: 12),
                _statusBox(_error!, error: true),
              ],
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _submitting ||
                        selected == null ||
                        _paymentAccountId == null
                    ? null
                    : _submitSale,
                style: FilledButton.styleFrom(
                  backgroundColor: _emerald,
                  padding: const EdgeInsets.all(15),
                ),
                icon: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.receipt_long_outlined),
                label: Text(
                  _submitting
                      ? 'تۆمارکردنی فرۆشتن...'
                      : 'فرۆشتن و دروستکردنی پسوڵە',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _statusBox(
          'LIVE: ئەم بەشە داتا لە Supabase دەخوێنێتەوە و فرۆشتن بە '
          'renma_pharmacy_record_sale_v2 تۆمار دەکات.',
        ),
      ],
    );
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
  });

  factory _PosCatalogRow.fromMap(Map<String, dynamic> map) => _PosCatalogRow(
        packageId: (map['package_id'] ?? '').toString(),
        medicineId: (map['medicine_id'] ?? '').toString(),
        tradeName: (map['trade_name'] ?? '').toString(),
        genericName: (map['generic_name'] ?? '').toString(),
        strength: (map['strength'] ?? '').toString(),
        dosageForm: (map['dosage_form'] ?? '').toString(),
        prescriptionStatus: (map['prescription_status'] ?? '').toString(),
        packageName: (map['package_name'] ?? '').toString(),
        unitsPerPackage: _parseInt(map['units_per_package']),
        barcode: (map['barcode'] ?? '').toString(),
        availableUnits: _parseInt(map['available_units']),
        availablePackages: _parseInt(map['available_packages']),
        nextExpiryDate: map['next_expiry_date']?.toString(),
      );

  static int _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  final String packageId;
  final String medicineId;
  final String tradeName;
  final String genericName;
  final String strength;
  final String dosageForm;
  final String prescriptionStatus;
  final String packageName;
  final int unitsPerPackage;
  final String barcode;
  final int availableUnits;
  final int availablePackages;
  final String? nextExpiryDate;
}
