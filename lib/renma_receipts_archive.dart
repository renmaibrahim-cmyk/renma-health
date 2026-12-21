import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'renma_language.dart';
import 'renma_receipt_printer.dart';
import 'renma_staff_activity.dart';

class RenmaReceiptsArchiveStore {
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  static final List<RenmaArchivePurchaseEntry> _livePurchases =
      <RenmaArchivePurchaseEntry>[];
  static final List<RenmaArchiveSaleEntry> _liveSales =
      <RenmaArchiveSaleEntry>[];

  static List<RenmaArchivePurchaseEntry> get livePurchases =>
      List<RenmaArchivePurchaseEntry>.unmodifiable(_livePurchases);

  static List<RenmaArchiveSaleEntry> get liveSales =>
      List<RenmaArchiveSaleEntry>.unmodifiable(_liveSales);

  static void recordPurchase(RenmaArchivePurchaseEntry entry) {
    final key = entry.invoiceNumber.trim().toLowerCase();
    _livePurchases.removeWhere(
      (e) => e.invoiceNumber.trim().toLowerCase() == key,
    );
    _livePurchases.insert(0, entry);
    revision.value++;
  }

  static void recordSale(RenmaArchiveSaleEntry entry) {
    final recKey = entry.receiptNumber.trim().toLowerCase();
    _liveSales.removeWhere(
      (e) =>
          (entry.saleId.isNotEmpty && e.saleId == entry.saleId) ||
          (recKey.isNotEmpty &&
              e.receiptNumber.trim().toLowerCase() == recKey),
    );
    _liveSales.insert(0, entry);
    revision.value++;
  }
}

class RenmaArchivePurchaseEntry {
  const RenmaArchivePurchaseEntry({
    required this.invoiceNumber,
    required this.pharmacyName,
    required this.companyName,
    required this.buyerName,
    required this.driverName,
    required this.totalMinor,
    required this.paidMinor,
    required this.currency,
    required this.createdAt,
    required this.itemsSummary,
    this.editedBy,
    this.editedAt,
  });

  final String invoiceNumber;
  final String pharmacyName;
  final String companyName;
  final String buyerName;
  final String driverName;
  final int totalMinor;
  final int paidMinor;
  final String currency;
  final DateTime createdAt;
  final List<String> itemsSummary;
  final String? editedBy;
  final DateTime? editedAt;

  int get dueMinor => max(0, totalMinor - paidMinor);

  RenmaArchivePurchaseEntry copyWith({
    String? invoiceNumber,
    String? pharmacyName,
    String? companyName,
    String? buyerName,
    String? driverName,
    int? totalMinor,
    int? paidMinor,
    String? currency,
    DateTime? createdAt,
    List<String>? itemsSummary,
    String? editedBy,
    DateTime? editedAt,
  }) =>
      RenmaArchivePurchaseEntry(
        invoiceNumber: invoiceNumber ?? this.invoiceNumber,
        pharmacyName: pharmacyName ?? this.pharmacyName,
        companyName: companyName ?? this.companyName,
        buyerName: buyerName ?? this.buyerName,
        driverName: driverName ?? this.driverName,
        totalMinor: totalMinor ?? this.totalMinor,
        paidMinor: paidMinor ?? this.paidMinor,
        currency: currency ?? this.currency,
        createdAt: createdAt ?? this.createdAt,
        itemsSummary: itemsSummary ?? this.itemsSummary,
        editedBy: editedBy ?? this.editedBy,
        editedAt: editedAt ?? this.editedAt,
      );
}

class RenmaArchiveSaleEntry {
  const RenmaArchiveSaleEntry({
    required this.saleId,
    required this.receiptNumber,
    required this.pharmacyName,
    required this.sellerName,
    required this.subtotalMinor,
    required this.discountMinor,
    required this.totalMinor,
    required this.paidMinor,
    required this.currency,
    required this.createdAt,
    required this.itemsSummary,
    this.editedBy,
    this.editedAt,
  });

  final String saleId;
  final String receiptNumber;
  final String pharmacyName;
  final String sellerName;
  final int subtotalMinor;
  final int discountMinor;
  final int totalMinor;
  final int paidMinor;
  final String currency;
  final DateTime createdAt;
  final List<String> itemsSummary;
  final String? editedBy;
  final DateTime? editedAt;

  RenmaArchiveSaleEntry copyWith({
    String? saleId,
    String? receiptNumber,
    String? pharmacyName,
    String? sellerName,
    int? subtotalMinor,
    int? discountMinor,
    int? totalMinor,
    int? paidMinor,
    String? currency,
    DateTime? createdAt,
    List<String>? itemsSummary,
    String? editedBy,
    DateTime? editedAt,
  }) =>
      RenmaArchiveSaleEntry(
        saleId: saleId ?? this.saleId,
        receiptNumber: receiptNumber ?? this.receiptNumber,
        pharmacyName: pharmacyName ?? this.pharmacyName,
        sellerName: sellerName ?? this.sellerName,
        subtotalMinor: subtotalMinor ?? this.subtotalMinor,
        discountMinor: discountMinor ?? this.discountMinor,
        totalMinor: totalMinor ?? this.totalMinor,
        paidMinor: paidMinor ?? this.paidMinor,
        currency: currency ?? this.currency,
        createdAt: createdAt ?? this.createdAt,
        itemsSummary: itemsSummary ?? this.itemsSummary,
        editedBy: editedBy ?? this.editedBy,
        editedAt: editedAt ?? this.editedAt,
      );
}

class RenmaReceiptsArchiveSection extends StatefulWidget {
  const RenmaReceiptsArchiveSection({
    super.key,
    required this.client,
    required this.pharmacyId,
    required this.lang,
    required this.currency,
    this.extraPurchases = const <RenmaArchivePurchaseEntry>[],
    this.extraSales = const <RenmaArchiveSaleEntry>[],
    this.refreshTick = 0,
  });

  final SupabaseClient client;
  final String? pharmacyId;
  final RenmaAppLanguage lang;
  final String currency;
  final List<RenmaArchivePurchaseEntry> extraPurchases;
  final List<RenmaArchiveSaleEntry> extraSales;
  final int refreshTick;

  @override
  State<RenmaReceiptsArchiveSection> createState() =>
      _RenmaReceiptsArchiveSectionState();
}

class _RenmaReceiptsArchiveSectionState
    extends State<RenmaReceiptsArchiveSection> {
  static const Color _navy = Color(0xFF071F73);
  static const Color _blue = Color(0xFF1268E8);
  static const Color _green = Color(0xFF079447);
  static const Color _greenSoft = Color(0xFFE8F8EE);
  static const Color _blueSoft = Color(0xFFEAF2FF);
  static const Color _orange = Color(0xFFD95F02);
  static const Color _ink = Color(0xFF102A56);
  static const Color _muted = Color(0xFF61718E);
  static const Color _border = Color(0xFFDCE5F1);

  final TextEditingController _searchCtrl = TextEditingController();
  bool _loading = false;
  bool _newestFirst = true;
  List<RenmaArchivePurchaseEntry> _purchases =
      const <RenmaArchivePurchaseEntry>[];
  List<RenmaArchiveSaleEntry> _sales = const <RenmaArchiveSaleEntry>[];
  String? _selectedExactReceiptText;
  String? _selectedExactReceiptTitle;

  @override
  void initState() {
    super.initState();
    RenmaReceiptsArchiveStore.revision.addListener(_onLiveStoreUpdated);
    _loadArchive();
  }

  @override
  void didUpdateWidget(covariant RenmaReceiptsArchiveSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pharmacyId != oldWidget.pharmacyId ||
        widget.refreshTick != oldWidget.refreshTick ||
        widget.extraPurchases.length != oldWidget.extraPurchases.length ||
        widget.extraSales.length != oldWidget.extraSales.length) {
      _loadArchive();
    }
  }

  @override
  void dispose() {
    RenmaReceiptsArchiveStore.revision.removeListener(_onLiveStoreUpdated);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onLiveStoreUpdated() {
    if (!mounted) return;
    setState(() {});
    _loadArchive(silent: true);
  }

  String _tr(String ku, String ar, String en) {
    switch (widget.lang) {
      case RenmaAppLanguage.ku:
        return ku;
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
    }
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

  String _fmtNum(int value) {
    final neg = value < 0;
    final digits = value.abs().toString();
    final parts = <String>[];
    for (var i = digits.length; i > 0; i -= 3) {
      parts.insert(0, digits.substring(max(0, i - 3), i));
    }
    return '${neg ? '-' : ''}${parts.join(',')}';
  }

  String _fmtDateOnly(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}';
  }

  String _fmtDateTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  String _resolveEditorName() {
    final active = RenmaSellerSession.resolveActiveName(
      pharmacyId: widget.pharmacyId,
      fallbackName: '',
    ).trim();
    if (active.isNotEmpty) return active;
    final email = widget.client.auth.currentUser?.email ?? '';
    if (email.contains('@')) return email.split('@').first;
    return _tr('بەکارهێنەر', 'مستخدم', 'Editor');
  }

  String _buildExactPurchaseCopyText(RenmaArchivePurchaseEntry p) {
    final buf = StringBuffer();
    buf.writeln('====================================');
    buf.writeln(_tr('پلیتی کڕین', 'فاتورة شراء', 'PURCHASE RECEIPT'));
    if (p.pharmacyName.isNotEmpty) buf.writeln(p.pharmacyName);
    buf.writeln(
        '${_tr('ژمارەی پسوڵە', 'رقم الفاتورة', 'Invoice')}: #${p.invoiceNumber}');
    buf.writeln(_fmtDateTime(p.createdAt));
    if (p.buyerName.isNotEmpty) {
      buf.writeln(
          '${_tr('ناوی کڕیار', 'اسم المشتري', 'Buyer')}: ${p.buyerName}');
    }
    if (p.driverName.isNotEmpty) {
      buf.writeln(
          '${_tr('ناوی شۆفێر', 'اسم السائق', 'Driver')}: ${p.driverName}');
    }
    if (p.companyName.isNotEmpty) {
      buf.writeln(
          '${_tr('کۆمپانیا', 'الشركة', 'Company')}: ${p.companyName}');
    }
    buf.writeln('------------------------------------');
    for (final line in p.itemsSummary) {
      buf.writeln(line);
    }
    buf.writeln('------------------------------------');
    buf.writeln(
        '${_tr('کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')}: ${_fmtNum(p.totalMinor)} ${p.currency}');
    buf.writeln(
        '${_tr('پارەی دراو', 'المدفوع', 'Paid')}: ${_fmtNum(p.paidMinor)} ${p.currency}');
    buf.writeln(
        '${_tr('قەرزی ماوە', 'المتبقي', 'Due')}: ${_fmtNum(p.dueMinor)} ${p.currency}');
    if (p.editedBy != null && p.editedBy!.trim().isNotEmpty) {
      buf.writeln(
          '${_tr('دەستکاریکراو لەلایەن', 'تم التعديل بواسطة', 'Edited by')}: ${p.editedBy}');
    }
    buf.writeln('====================================');
    return buf.toString().trim();
  }

  String _buildExactSaleCopyText(RenmaArchiveSaleEntry s) {
    final buf = StringBuffer();
    buf.writeln('====================================');
    buf.writeln(_tr('بلیتی فرۆشتن', 'فاتورة بيع', 'SALES RECEIPT'));
    if (s.pharmacyName.isNotEmpty) buf.writeln(s.pharmacyName);
    buf.writeln(
        '${_tr('ژمارەی بلیت', 'رقم الفاتورة', 'Receipt')}: #${s.receiptNumber}');
    buf.writeln(_fmtDateTime(s.createdAt));
    if (s.sellerName.isNotEmpty) {
      buf.writeln(
          '${_tr('فرۆشیار', 'البائع', 'Seller')}: ${s.sellerName}');
    }
    buf.writeln('------------------------------------');
    for (final line in s.itemsSummary) {
      buf.writeln(line);
    }
    buf.writeln('------------------------------------');
    if (s.discountMinor > 0) {
      buf.writeln(
          '${_tr('داشکاندن', 'الخصم', 'Discount')}: -${_fmtNum(s.discountMinor)} ${s.currency}');
    }
    buf.writeln(
        '${_tr('کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')}: ${_fmtNum(s.totalMinor)} ${s.currency}');
    buf.writeln(
        '${_tr('پارەی وەرگیراو', 'المستلم', 'Received')}: ${_fmtNum(s.paidMinor)} ${s.currency}');
    buf.writeln(
        '${_tr('پارەی گەڕاوە', 'الباقي', 'Change')}: ${_fmtNum(max(0, s.paidMinor - s.totalMinor))} ${s.currency}');
    if (s.editedBy != null && s.editedBy!.trim().isNotEmpty) {
      buf.writeln(
          '${_tr('دەستکاریکراو لەلایەن', 'تم التعديل بواسطة', 'Edited by')}: ${s.editedBy}');
    }
    buf.writeln('====================================');
    return buf.toString().trim();
  }

  Future<dynamic> _safeQuery(Future<dynamic> Function() fn) async {
    try {
      return await fn();
    } catch (_) {
      return const <dynamic>[];
    }
  }

  Future<void> _loadArchive({bool silent = false}) async {
    final pid = widget.pharmacyId;
    if (pid == null || pid.isEmpty) return;
    if (!silent && !_loading && mounted) setState(() => _loading = true);

    try {
      final results = await Future.wait<dynamic>(<Future<dynamic>>[
        _safeQuery(
          () => widget.client
              .from('renma_pharmacy_purchases')
              .select(
                'id, invoice_number, supplier_id, total_base_minor, paid_base_minor, created_at',
              )
              .eq('pharmacy_id', pid)
              .order('created_at', ascending: false)
              .limit(500),
        ),
        _safeQuery(
          () => widget.client.rpc(
            'renma_pharmacy_recent_sales_v1',
            params: <String, dynamic>{
              'p_pharmacy_id': pid,
              'p_limit': 500,
            },
          ),
        ),
        _safeQuery(
          () => widget.client
              .from('renma_pharmacy_suppliers')
              .select('id, name')
              .eq('pharmacy_id', pid),
        ),
        _safeQuery(
          () => widget.client
              .from('renma_pharmacy_staff_activity_logs')
              .select('reference_no, actor_name, action_type, notes, created_at')
              .eq('pharmacy_id', pid)
              .inFilter('action_type', <String>[
                'purchase',
                'purchase_edit',
                'sale',
                'sale_edit',
              ])
              .order('created_at', ascending: false)
              .limit(400),
        ),
      ]);

      final pRows = _mapRows(results[0]);
      final sRows = _mapRows(results[1]);
      final supRows = _mapRows(results[2]);
      final logRows = _mapRows(results[3]);

      final supplierNameById = <String, String>{};
      for (final s in supRows) {
        final sid = (s['id'] ?? '').toString().trim();
        final sname = (s['name'] ?? '').toString().trim();
        if (sid.isNotEmpty && sname.isNotEmpty) {
          supplierNameById[sid] = sname;
        }
      }

      final purchaseMetaByInv = <String, Map<String, String>>{};
      final purchaseEditorByInv = <String, String>{};
      final saleSellerByRec = <String, String>{};
      final saleEditorByRec = <String, String>{};

      for (final log in logRows) {
        final ref = (log['reference_no'] ?? '').toString().trim().toLowerCase();
        final actor = (log['actor_name'] ?? '').toString().trim();
        final actionType = (log['action_type'] ?? '').toString().trim();
        final notes = (log['notes'] ?? '').toString();
        if (ref.isEmpty) continue;

        if (actionType == 'purchase_edit' && actor.isNotEmpty) {
          purchaseEditorByInv.putIfAbsent(ref, () => actor);
        } else if (actionType == 'sale_edit' && actor.isNotEmpty) {
          saleEditorByRec.putIfAbsent(ref, () => actor);
        } else if (actionType == 'sale' && actor.isNotEmpty) {
          saleSellerByRec.putIfAbsent(ref, () => actor);
        } else if (actionType == 'purchase') {
          final parsed = <String, String>{};
          for (final part in notes.split('•')) {
            final p = part.trim();
            if (p.startsWith('Buyer:')) {
              parsed['buyer'] = p.substring(6).trim();
            } else if (p.startsWith('Driver:')) {
              parsed['driver'] = p.substring(7).trim();
            } else if (p.startsWith('Company:')) {
              parsed['company'] = p.substring(8).trim();
            }
          }
          if (parsed.isNotEmpty) {
            purchaseMetaByInv.putIfAbsent(ref, () => parsed);
          }
        }
      }

      // Fetch purchase items for loaded purchases
      final purchaseIds = pRows
          .map((r) => (r['id'] ?? '').toString().trim())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);
      final itemsByPurchaseId = <String, List<String>>{};
      if (purchaseIds.isNotEmpty) {
        final itemResults = await Future.wait<dynamic>(<Future<dynamic>>[
          _safeQuery(
            () => widget.client
                .from('renma_pharmacy_purchase_items')
                .select('purchase_id, package_id, package_count, line_total_minor')
                .eq('pharmacy_id', pid)
                .inFilter('purchase_id', purchaseIds.take(150).toList()),
          ),
          _safeQuery(
            () => widget.client
                .from('renma_pharmacy_medicine_packages')
                .select('id, medicine_id, package_name')
                .eq('pharmacy_id', pid),
          ),
          _safeQuery(
            () => widget.client
                .from('renma_pharmacy_medicines')
                .select('id, trade_name')
                .eq('pharmacy_id', pid),
          ),
        ]);

        final medNameById = <String, String>{};
        for (final m in _mapRows(itemResults[2])) {
          medNameById[(m['id'] ?? '').toString()] =
              (m['trade_name'] ?? '').toString();
        }
        final pkgLabelById = <String, String>{};
        for (final pkg in _mapRows(itemResults[1])) {
          final medName = medNameById[(pkg['medicine_id'] ?? '').toString()] ?? '';
          final pkgName = (pkg['package_name'] ?? '').toString();
          pkgLabelById[(pkg['id'] ?? '').toString()] =
              medName.isNotEmpty ? '$medName ($pkgName)' : pkgName;
        }
        for (final row in _mapRows(itemResults[0])) {
          final pId = (row['purchase_id'] ?? '').toString();
          final pkgId = (row['package_id'] ?? '').toString();
          final qty = max(1, _asInt(row['package_count']));
          final total = _asInt(row['line_total_minor']);
          final unit = (total / qty).round();
          final label = pkgLabelById[pkgId] ?? pkgId;
          itemsByPurchaseId.putIfAbsent(pId, () => <String>[]).add(
              '$label  ($qty × ${_fmtNum(unit)}) = ${_fmtNum(total)} ${widget.currency}');
        }
      }

      final loadedPurchases = pRows.map((row) {
        final pId = (row['id'] ?? '').toString().trim();
        final inv = (row['invoice_number'] ?? '').toString().trim();
        final invKey = inv.toLowerCase();
        final supId = (row['supplier_id'] ?? '').toString().trim();
        final meta = purchaseMetaByInv[invKey] ?? const <String, String>{};
        final company = (meta['company'] ?? '').isNotEmpty
            ? meta['company']!
            : (supplierNameById[supId] ?? '');
        final total = _asInt(row['total_base_minor']);
        final paid = _asInt(row['paid_base_minor']);
        final dt =
            DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal() ??
                DateTime.now();
        return RenmaArchivePurchaseEntry(
          invoiceNumber: inv,
          pharmacyName: 'RENMA Pharmacy',
          companyName: company,
          buyerName: meta['buyer'] ?? '',
          driverName: meta['driver'] ?? '',
          totalMinor: total,
          paidMinor: paid,
          currency: widget.currency,
          createdAt: dt,
          itemsSummary: itemsByPurchaseId[pId] ?? const <String>[],
          editedBy: purchaseEditorByInv[invKey],
        );
      }).toList(growable: false);

      final loadedSales = sRows.map((row) {
        final recNo = (row['receipt_number'] ?? '').toString().trim();
        final recKey = recNo.toLowerCase();
        final rawItems = row['items'];
        final summary = <String>[];
        if (rawItems is List) {
          for (final it in rawItems.whereType<Map>()) {
            final name = (it['trade_name'] ?? '').toString();
            final qty = max(1, _asInt(it['package_count']));
            final lineTotal = _asInt(it['line_total_base_minor']);
            summary.add(
                '$name  ($qty × ${_fmtNum((lineTotal / qty).round())}) = ${_fmtNum(lineTotal)} ${widget.currency}');
          }
        }
        final dt =
            DateTime.tryParse((row['created_at'] ?? '').toString())?.toLocal() ??
                DateTime.now();
        final sellerRaw =
            (row['seller_name'] ?? row['cashier_name'] ?? '').toString().trim();
        return RenmaArchiveSaleEntry(
          saleId: (row['sale_id'] ?? '').toString(),
          receiptNumber: recNo,
          pharmacyName: 'RENMA Pharmacy',
          sellerName: sellerRaw.isNotEmpty
              ? sellerRaw
              : (saleSellerByRec[recKey] ?? ''),
          subtotalMinor: _asInt(row['subtotal_base_minor']),
          discountMinor: _asInt(row['discount_base_minor']),
          totalMinor: _asInt(row['total_base_minor']),
          paidMinor: _asInt(row['cash_paid_base_minor']),
          currency: widget.currency,
          createdAt: dt,
          itemsSummary: summary,
          editedBy: saleEditorByRec[recKey],
        );
      }).toList(growable: false);

      if (!mounted) return;
      setState(() {
        _purchases = loadedPurchases;
        _sales = loadedSales;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<RenmaArchivePurchaseEntry> _mergedPurchases() {
    final map = <String, RenmaArchivePurchaseEntry>{};
    for (final dbP in _purchases) {
      map[dbP.invoiceNumber.trim().toLowerCase()] = dbP;
    }
    for (final exP in widget.extraPurchases) {
      final key = exP.invoiceNumber.trim().toLowerCase();
      final existing = map[key];
      map[key] = exP.copyWith(
        editedBy: exP.editedBy ?? existing?.editedBy,
        editedAt: exP.editedAt ?? existing?.editedAt,
      );
    }
    for (final liveP in RenmaReceiptsArchiveStore.livePurchases) {
      final key = liveP.invoiceNumber.trim().toLowerCase();
      final existing = map[key];
      map[key] = liveP.copyWith(
        editedBy: liveP.editedBy ?? existing?.editedBy,
        editedAt: liveP.editedAt ?? existing?.editedAt,
      );
    }
    final list = map.values.toList();
    list.sort(
      (a, b) => _newestFirst
          ? b.createdAt.compareTo(a.createdAt)
          : a.createdAt.compareTo(b.createdAt),
    );
    return list;
  }

  List<RenmaArchiveSaleEntry> _mergedSales() {
    final map = <String, RenmaArchiveSaleEntry>{};
    for (final dbS in _sales) {
      final k = dbS.receiptNumber.trim().toLowerCase().isNotEmpty
          ? dbS.receiptNumber.trim().toLowerCase()
          : dbS.saleId;
      map[k] = dbS;
    }
    for (final exS in widget.extraSales) {
      final k = exS.receiptNumber.trim().toLowerCase().isNotEmpty
          ? exS.receiptNumber.trim().toLowerCase()
          : exS.saleId;
      final existing = map[k];
      map[k] = exS.copyWith(
        editedBy: exS.editedBy ?? existing?.editedBy,
        editedAt: exS.editedAt ?? existing?.editedAt,
      );
    }
    for (final liveS in RenmaReceiptsArchiveStore.liveSales) {
      final k = liveS.receiptNumber.trim().toLowerCase().isNotEmpty
          ? liveS.receiptNumber.trim().toLowerCase()
          : liveS.saleId;
      final existing = map[k];
      map[k] = liveS.copyWith(
        editedBy: liveS.editedBy ?? existing?.editedBy,
        editedAt: liveS.editedAt ?? existing?.editedAt,
      );
    }
    final list = map.values.toList();
    list.sort(
      (a, b) => _newestFirst
          ? b.createdAt.compareTo(a.createdAt)
          : a.createdAt.compareTo(b.createdAt),
    );
    return list;
  }

  void _printArchivePurchase(RenmaArchivePurchaseEntry p) {
    final partyParts = <String>[
      if (p.buyerName.isNotEmpty)
        '${_tr('کڕیار', 'المشتري', 'Buyer')}: ${p.buyerName}',
      if (p.driverName.isNotEmpty)
        '${_tr('شۆفێر', 'السائق', 'Driver')}: ${p.driverName}',
      if (p.companyName.isNotEmpty)
        '${_tr('کۆمپانیا', 'الشركة', 'Company')}: ${p.companyName}',
    ];
    final ticket = RenmaThermalReceiptData(
      pharmacyName: p.pharmacyName.isEmpty ? 'RENMA Pharmacy' : p.pharmacyName,
      cashierName: partyParts.isEmpty
          ? _tr('پلیتی کڕین', 'فاتورة شراء', 'Purchase Receipt')
          : partyParts.join(' • '),
      receiptNumber: p.invoiceNumber,
      dateTime: p.createdAt,
      currency: p.currency,
      items: p.itemsSummary.isEmpty
          ? <RenmaReceiptLineItem>[
              RenmaReceiptLineItem(
                name: _tr('کڕینی دەرمان', 'شراء أدوية', 'Medicine Purchase'),
                packageName: '',
                quantity: 1,
                unitPriceMinor: p.totalMinor,
                lineTotalMinor: p.totalMinor,
              ),
            ]
          : p.itemsSummary
              .map(
                (line) => RenmaReceiptLineItem(
                  name: line,
                  packageName: '',
                  quantity: 1,
                  unitPriceMinor: 0,
                  lineTotalMinor: 0,
                ),
              )
              .toList(growable: false),
      grossTotalMinor: p.totalMinor,
      discountMinor: 0,
      netTotalMinor: p.totalMinor,
      receivedMinor: p.paidMinor,
      changeMinor: p.dueMinor,
      lang: widget.lang,
      paperWidth: RenmaThermalPaperWidth.mm80,
      isPreview: false,
    );
    final ok = RenmaReceiptPrinter.printReceipt(ticket);
    if (!ok) {
      _selectAndCopy(
        '${_tr('کڕین', 'شراء', 'Purchase')} #${p.invoiceNumber}',
        _buildExactPurchaseCopyText(p),
      );
    }
  }

  void _printArchiveSale(RenmaArchiveSaleEntry s) {
    final ticket = RenmaThermalReceiptData(
      pharmacyName: s.pharmacyName.isEmpty ? 'RENMA Pharmacy' : s.pharmacyName,
      cashierName: s.sellerName.isEmpty
          ? _tr('بلیتی فرۆشتن', 'فاتورة بيع', 'Sales Receipt')
          : s.sellerName,
      receiptNumber: s.receiptNumber,
      dateTime: s.createdAt,
      currency: s.currency,
      items: s.itemsSummary.isEmpty
          ? <RenmaReceiptLineItem>[
              RenmaReceiptLineItem(
                name: _tr('فرۆشتن', 'مبيعات', 'Sale'),
                packageName: '',
                quantity: 1,
                unitPriceMinor: s.totalMinor,
                lineTotalMinor: s.totalMinor,
              ),
            ]
          : s.itemsSummary
              .map(
                (line) => RenmaReceiptLineItem(
                  name: line,
                  packageName: '',
                  quantity: 1,
                  unitPriceMinor: 0,
                  lineTotalMinor: 0,
                ),
              )
              .toList(growable: false),
      grossTotalMinor: s.subtotalMinor > 0 ? s.subtotalMinor : s.totalMinor,
      discountMinor: s.discountMinor,
      netTotalMinor: s.totalMinor,
      receivedMinor: s.paidMinor,
      changeMinor: max(0, s.paidMinor - s.totalMinor),
      lang: widget.lang,
      paperWidth: RenmaThermalPaperWidth.mm80,
      isPreview: false,
    );
    final ok = RenmaReceiptPrinter.printReceipt(ticket);
    if (!ok) {
      _selectAndCopy(
        '${_tr('فرۆشتن', 'بيع', 'Sale')} #${s.receiptNumber}',
        _buildExactSaleCopyText(s),
      );
    }
  }

  Future<void> _openEditPurchaseDialog(RenmaArchivePurchaseEntry p) async {
    final invCtrl = TextEditingController(text: p.invoiceNumber);
    final totalCtrl = TextEditingController(text: '${p.totalMinor}');
    final paidCtrl = TextEditingController(text: '${p.paidMinor}');
    final companyCtrl = TextEditingController(text: p.companyName);
    final editorName = _resolveEditorName();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.edit_rounded, color: _blue),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_tr('دەستکاری وەسڵی کڕین', 'تعديل فاتورة الشراء', 'Edit Purchase Receipt')} #${p.invoiceNumber}',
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
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: _blueSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.person_rounded, size: 16, color: _blue),
                      const SizedBox(width: 6),
                      Text(
                        '${_tr('دەستکاریکەر', 'المعدّل', 'Editor')}: $editorName',
                        style: const TextStyle(
                          color: _navy,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: invCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('ژمارەی پسوڵە', 'رقم الفاتورة', 'Invoice No.'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: companyCtrl,
                  decoration: InputDecoration(
                    labelText: _tr(
                      'کۆمپانیا / دابینکەر',
                      'الشركة / المورد',
                      'Company / Supplier',
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: totalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        '${_tr('کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')} (${p.currency})',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: paidCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        '${_tr('پارەی دراو', 'المدفوع', 'Paid Amount')} (${p.currency})',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _blue),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.save_rounded, size: 17),
            label: Text(_tr('خەزنکردن', 'حفظ', 'Save')),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    final nextInv =
        invCtrl.text.trim().isEmpty ? p.invoiceNumber : invCtrl.text.trim();
    final nextTotal =
        max(0, int.tryParse(totalCtrl.text.trim()) ?? p.totalMinor);
    final nextPaid = max(0, int.tryParse(paidCtrl.text.trim()) ?? p.paidMinor);
    final nextComp = companyCtrl.text.trim();
    final now = DateTime.now();

    final updated = p.copyWith(
      invoiceNumber: nextInv,
      companyName: nextComp,
      totalMinor: nextTotal,
      paidMinor: nextPaid,
      editedBy: editorName,
      editedAt: now,
    );

    RenmaReceiptsArchiveStore.recordPurchase(updated);
    setState(() {
      _purchases = _purchases
          .map((item) => item.invoiceNumber == p.invoiceNumber ? updated : item)
          .toList(growable: false);
    });

    if (widget.pharmacyId != null && widget.pharmacyId!.isNotEmpty) {
      try {
        await widget.client
            .from('renma_pharmacy_purchases')
            .update(<String, dynamic>{
              'invoice_number': nextInv,
              'total_base_minor': nextTotal,
              'paid_base_minor': nextPaid,
            })
            .eq('pharmacy_id', widget.pharmacyId!)
            .eq('invoice_number', p.invoiceNumber);
      } catch (_) {}

      await RenmaSellerSession.logActivity(
        client: widget.client,
        pharmacyId: widget.pharmacyId!,
        actorName: editorName,
        actorRole: 'editor',
        actionType: 'purchase_edit',
        referenceNo: nextInv,
        amountMinor: nextTotal,
        itemsCount: 1,
        currencyCode: p.currency,
        notes: 'Edited purchase #$nextInv • Paid: $nextPaid by $editorName',
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _tr(
            'وەسڵی کڕین #$nextInv لەلایەن «$editorName» دەستکاری کرا و حساب نوێکرایەوە.',
            'تم تعديل فاتورة الشراء #$nextInv بواسطة «$editorName» وتحديث الحساب.',
            'Purchase receipt #$nextInv edited by "$editorName" and account updated.',
          ),
        ),
      ),
    );
  }

  Future<void> _openEditSaleDialog(RenmaArchiveSaleEntry s) async {
    final recCtrl = TextEditingController(text: s.receiptNumber);
    final totalCtrl = TextEditingController(text: '${s.totalMinor}');
    final paidCtrl = TextEditingController(text: '${s.paidMinor}');
    final editorName = _resolveEditorName();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: <Widget>[
            const Icon(Icons.edit_rounded, color: _green),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${_tr('دەستکاری وەسڵی فرۆشتن', 'تعديل فاتورة البيع', 'Edit Sales Receipt')} #${s.receiptNumber}',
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
              children: <Widget>[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: _greenSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.person_rounded, size: 16, color: _green),
                      const SizedBox(width: 6),
                      Text(
                        '${_tr('دەستکاریکەر', 'المعدّل', 'Editor')}: $editorName',
                        style: const TextStyle(
                          color: _green,
                          fontWeight: FontWeight.w800,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: recCtrl,
                  decoration: InputDecoration(
                    labelText: _tr('ژمارەی بلیت', 'رقم الفاتورة', 'Receipt No.'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: totalCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        '${_tr('کۆی گشتی', 'الإجمالي الكلي', 'Grand Total')} (${s.currency})',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: paidCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        '${_tr('پارەی وەرگیراو', 'المستلم', 'Paid / Received')} (${s.currency})',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_tr('پاشگەزبوونەوە', 'إلغاء', 'Cancel')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _green),
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.save_rounded, size: 17),
            label: Text(_tr('خەزنکردن', 'حفظ', 'Save')),
          ),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    final nextRec =
        recCtrl.text.trim().isEmpty ? s.receiptNumber : recCtrl.text.trim();
    final nextTotal =
        max(0, int.tryParse(totalCtrl.text.trim()) ?? s.totalMinor);
    final nextPaid = max(0, int.tryParse(paidCtrl.text.trim()) ?? s.paidMinor);
    final now = DateTime.now();

    final updated = s.copyWith(
      receiptNumber: nextRec,
      totalMinor: nextTotal,
      paidMinor: nextPaid,
      editedBy: editorName,
      editedAt: now,
    );

    RenmaReceiptsArchiveStore.recordSale(updated);
    setState(() {
      _sales = _sales
          .map((item) => item.saleId == s.saleId ? updated : item)
          .toList(growable: false);
    });

    if (widget.pharmacyId != null && widget.pharmacyId!.isNotEmpty) {
      if (s.saleId.isNotEmpty) {
        try {
          await widget.client
              .from('renma_pharmacy_sales')
              .update(<String, dynamic>{
                'receipt_number': nextRec,
                'total_base_minor': nextTotal,
                'cash_paid_base_minor': nextPaid,
              })
              .eq('id', s.saleId)
              .eq('pharmacy_id', widget.pharmacyId!);
        } catch (_) {}
      }

      await RenmaSellerSession.logActivity(
        client: widget.client,
        pharmacyId: widget.pharmacyId!,
        actorName: editorName,
        actorRole: 'editor',
        actionType: 'sale_edit',
        referenceNo: nextRec,
        amountMinor: nextTotal,
        itemsCount: 1,
        currencyCode: s.currency,
        notes: 'Edited sale #$nextRec • Paid: $nextPaid by $editorName',
      );
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _tr(
            'وەسڵی فرۆشتن #$nextRec لەلایەن «$editorName» دەستکاری کرا و حساب نوێکرایەوە.',
            'تم تعديل فاتورة البيع #$nextRec بواسطة «$editorName» وتحديث الحساب.',
            'Sales receipt #$nextRec edited by "$editorName" and account updated.',
          ),
        ),
      ),
    );
  }

  void _selectAndCopy(String title, String exactText) {
    setState(() {
      _selectedExactReceiptTitle = title;
      _selectedExactReceiptText = exactText;
    });
    Clipboard.setData(ClipboardData(text: exactText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _tr(
            'وەسڵەکە وەک خۆی کۆپی کرا: $title',
            'تم نسخ الفاتورة كما هي: $title',
            'Receipt copied as-is: $title',
          ),
        ),
      ),
    );
  }

  Widget _dateGroupChip(String dateStr, Color accent, Color bg) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: Row(
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: accent.withValues(alpha: .35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.calendar_today_rounded, size: 12, color: accent),
                const SizedBox(width: 5),
                Text(
                  dateStr,
                  style: TextStyle(
                    color: accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Divider(
              height: 1,
              color: accent.withValues(alpha: .25),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDateGroupedPurchases(
    List<RenmaArchivePurchaseEntry> list,
  ) {
    final widgets = <Widget>[];
    String? lastDate;
    for (final p in list) {
      final d = _fmtDateOnly(p.createdAt);
      if (d != lastDate) {
        lastDate = d;
        widgets.add(_dateGroupChip(d, _blue, _blueSoft));
      }
      final exactText = _buildExactPurchaseCopyText(p);
      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFE),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '#${p.invoiceNumber} • ${_fmtNum(p.totalMinor)} ${p.currency}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${_tr('دراو', 'مدفوع', 'Paid')}: ${_fmtNum(p.paidMinor)} • ${_tr('قەرز', 'قرض', 'Due')}: ${_fmtNum(p.dueMinor)} • ${_fmtDateTime(p.createdAt)}',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                  if (p.companyName.isNotEmpty || p.buyerName.isNotEmpty)
                    Text(
                      <String>[
                        if (p.companyName.isNotEmpty)
                          '${_tr('کۆمپانیا', 'الشركة', 'Company')}: ${p.companyName}',
                        if (p.buyerName.isNotEmpty)
                          '${_tr('کڕیار', 'المشتري', 'Buyer')}: ${p.buyerName}',
                      ].join(' • '),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (p.editedBy != null && p.editedBy!.trim().isNotEmpty)
                    Text(
                      '${_tr('دەستکاریکراو لەلایەن', 'تم التعديل بواسطة', 'Edited by')}: ${p.editedBy}',
                      style: const TextStyle(
                        color: _orange,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: _tr('پرێنت', 'طباعة', 'Print'),
                    onPressed: () => _printArchivePurchase(p),
                    icon: const Icon(Icons.print_rounded, size: 18, color: _navy),
                  ),
                  IconButton(
                    tooltip:
                        _tr('دەستکاری وەسڵ', 'تعديل الفاتورة', 'Edit Receipt'),
                    onPressed: () => _openEditPurchaseDialog(p),
                    icon: const Icon(Icons.edit_rounded, size: 18, color: _blue),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _selectAndCopy(
                      '${_tr('کڕین', 'شراء', 'Purchase')} #${p.invoiceNumber}',
                      exactText,
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: Text(
                      _tr('کۆپی', 'نسخ', 'Copy'),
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
        ),
      );
    }
    return widgets;
  }

  List<Widget> _buildDateGroupedSales(List<RenmaArchiveSaleEntry> list) {
    final widgets = <Widget>[];
    String? lastDate;
    for (final s in list) {
      final d = _fmtDateOnly(s.createdAt);
      if (d != lastDate) {
        lastDate = d;
        widgets.add(_dateGroupChip(d, _green, _greenSoft));
      }
      final exactText = _buildExactSaleCopyText(s);
      widgets.add(
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFE),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _border),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '#${s.receiptNumber} • ${_fmtNum(s.totalMinor)} ${s.currency}',
                    style: const TextStyle(
                      color: _ink,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '${_fmtDateTime(s.createdAt)}${s.sellerName.isNotEmpty ? ' • ${s.sellerName}' : ''}',
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                  if (s.editedBy != null && s.editedBy!.trim().isNotEmpty)
                    Text(
                      '${_tr('دەستکاریکراو لەلایەن', 'تم التعديل بواسطة', 'Edited by')}: ${s.editedBy}',
                      style: const TextStyle(
                        color: _green,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    tooltip: _tr('پرێنت', 'طباعة', 'Print'),
                    onPressed: () => _printArchiveSale(s),
                    icon: const Icon(Icons.print_rounded, size: 18, color: _navy),
                  ),
                  IconButton(
                    tooltip:
                        _tr('دەستکاری وەسڵ', 'تعديل الفاتورة', 'Edit Receipt'),
                    onPressed: () => _openEditSaleDialog(s),
                    icon: const Icon(Icons.edit_rounded, size: 18, color: _green),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => _selectAndCopy(
                      '${_tr('فرۆشتن', 'بيع', 'Sale')} #${s.receiptNumber}',
                      exactText,
                    ),
                    icon: const Icon(Icons.copy_rounded, size: 15),
                    label: Text(
                      _tr('کۆپی', 'نسخ', 'Copy'),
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
        ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim().toLowerCase();

    final allPurchases = _mergedPurchases().where((p) {
      if (query.isEmpty) return true;
      return '${p.invoiceNumber} ${p.companyName} ${p.buyerName} ${p.driverName} ${p.editedBy ?? ''} ${_fmtDateOnly(p.createdAt)}'
          .toLowerCase()
          .contains(query);
    }).toList(growable: false);

    final allSales = _mergedSales().where((s) {
      if (query.isEmpty) return true;
      return '${s.receiptNumber} ${s.sellerName} ${s.editedBy ?? ''} ${_fmtDateOnly(s.createdAt)} ${s.itemsSummary.join(' ')}'
          .toLowerCase()
          .contains(query);
    }).toList(growable: false);

    final purchaseBox = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _blue, width: 2.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _blueSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _blue.withValues(alpha: .4)),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.local_shipping_rounded, color: _blue, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('ئەرشیفی کڕین', 'أرشيف الشراء', 'Purchase Archive'),
                    style: const TextStyle(
                      color: _blue,
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                Text(
                  '${allPurchases.length}',
                  style: const TextStyle(
                    color: _blue,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (allPurchases.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  _tr(
                    'هیچ وەسڵێکی کڕین نەدۆزرایەوە.',
                    'لا توجد فواتير شراء.',
                    'No purchase receipts.',
                  ),
                  style: const TextStyle(color: _muted, fontSize: 12.5),
                ),
              ),
            )
          else
            ..._buildDateGroupedPurchases(allPurchases),
        ],
      ),
    );

    final salesBox = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _green, width: 2.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _greenSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _green.withValues(alpha: .4)),
            ),
            child: Row(
              children: <Widget>[
                const Icon(Icons.point_of_sale_rounded, color: _green, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _tr('ئەرشیفی فرۆشتن', 'أرشيف المبيعات', 'Sales Archive'),
                    style: const TextStyle(
                      color: _green,
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                Text(
                  '${allSales.length}',
                  style: const TextStyle(
                    color: _green,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (allSales.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  _tr(
                    'هیچ وەسڵێکی فرۆشتن نەدۆزرایەوە.',
                    'لا توجد فواتير بيع.',
                    'No sales receipts.',
                  ),
                  style: const TextStyle(color: _muted, fontSize: 12.5),
                ),
              ),
            )
          else
            ..._buildDateGroupedSales(allSales),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _navy, width: 2.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: <Widget>[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Icon(Icons.archive_rounded, color: _navy, size: 22),
                  const SizedBox(width: 8),
                  Text(
                    _tr('ئەرشیف', 'الأرشيف', 'Archive'),
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: 280,
                    child: TextField(
                      controller: _searchCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        isDense: true,
                        prefixIcon: const Icon(Icons.search_rounded, size: 19),
                        hintText: _tr(
                          'ژمارەی وەسڵ یان مێژوو لێدە...',
                          'أدخل رقم الفاتورة أو التاريخ...',
                          'Search receipt no. or date...',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                      ),
                    ),
                  ),
                  ActionChip(
                    avatar: Icon(
                      _newestFirst
                          ? Icons.arrow_downward_rounded
                          : Icons.arrow_upward_rounded,
                      size: 16,
                      color: _navy,
                    ),
                    label: Text(
                      _newestFirst
                          ? _tr('بەپێی مێژوو: نوێترین', 'التاريخ: الأحدث', 'Date: Newest')
                          : _tr('بەپێی مێژوو: کۆنترین', 'التاريخ: الأقدم', 'Date: Oldest'),
                      style: const TextStyle(
                        color: _navy,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                    onPressed: () =>
                        setState(() => _newestFirst = !_newestFirst),
                  ),
                  IconButton(
                    onPressed: _loading ? null : _loadArchive,
                    icon: _loading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, color: _navy),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 700) {
                return IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(child: purchaseBox),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: VerticalDivider(
                          width: 2,
                          thickness: 2.2,
                          color: _navy.withValues(alpha: .35),
                        ),
                      ),
                      Expanded(child: salesBox),
                    ],
                  ),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  purchaseBox,
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Divider(
                      height: 2,
                      thickness: 2.2,
                      color: _navy.withValues(alpha: .35),
                    ),
                  ),
                  salesBox,
                ],
              );
            },
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFDF7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _navy, width: 2.0),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const Icon(
                      Icons.content_copy_rounded,
                      color: _navy,
                      size: 19,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _selectedExactReceiptTitle == null
                            ? _tr(
                                'کۆپی وەسڵ وەک خۆی',
                                'نسخ الفاتورة كما هي',
                                'Exact Receipt Copy Frame',
                              )
                            : '${_tr('کۆپی وەسڵ وەک خۆی', 'نسخ الفاتورة كما هي', 'Exact Receipt Copy Frame')} • $_selectedExactReceiptTitle',
                        style: const TextStyle(
                          color: _ink,
                          fontWeight: FontWeight.w900,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    if (_selectedExactReceiptText != null)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _navy),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: _selectedExactReceiptText!),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _tr('کۆپی کرا.', 'تم النسخ.', 'Copied.'),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(
                          _tr('کۆپیکردنی وەسڵ', 'نسخ الفاتورة', 'Copy Receipt'),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SelectableText(
                  _selectedExactReceiptText ??
                      _tr(
                        'لەسەر «کۆپی» لای هەر وەسڵێک لە ئەرشیفی کڕین یان ئەرشیفی فرۆشتن کلیک بکە تا وەک خۆی لێرەدا ببینرێت و کۆپی بکرێت.',
                        'اضغط على «نسخ» بجانب أي فاتورة في أرشيف الشراء أو المبيعات لتظهر هنا كما هي ويتم نسخها.',
                        'Click "Copy" on any receipt in Purchase Archive or Sales Archive to view and copy it here as-is.',
                      ),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
