// RENMA HEALTH | Pharmacy Accounting Dashboard - Phase 1 (read-only UI)
// NEW FILE ONLY. It does not modify main.dart, login_screen.dart, doctor
// registration, doctor portal, owner dashboard, or any original project file.
//
// The parent MUST supply authorized pharmacy data. This file does not query
// Supabase, grant roles, write inventory, or process real payments.
// Financial example figures belong only in renma_pharmacy_preview.dart.
import 'package:flutter/material.dart';

enum RenmaPharmacyEntryType {
  sale,
  saleReturn,
  inventoryPurchase,
  operatingExpense,
}

enum RenmaPharmacyPaymentType { cash, bank, credit }

@immutable
class RenmaPharmacyLedgerEntry {
  const RenmaPharmacyLedgerEntry({
    required this.id,
    required this.title,
    required this.occurredAt,
    required this.type,
    required this.amountIqd,
    this.costOfGoodsIqd = 0,
    this.payment = RenmaPharmacyPaymentType.cash,
  }) : assert(amountIqd >= 0), assert(costOfGoodsIqd >= 0);

  final String id;
  final String title;
  final DateTime occurredAt;
  final RenmaPharmacyEntryType type;

  // Positive transaction amount in Iraqi dinars (integer, no rounding issues).
  final int amountIqd;

  // For a sale: cost of the items sold. For a return: cost of returned items.
  // Never substitute inventory purchase spending for cost of goods sold.
  final int costOfGoodsIqd;
  final RenmaPharmacyPaymentType payment;
}

@immutable
class RenmaPharmacyStockWarning {
  const RenmaPharmacyStockWarning({
    required this.medicineName,
    required this.message,
    this.isUrgent = false,
  });

  final String medicineName;
  final String message;
  final bool isUrgent;
}

@immutable
class RenmaPharmacyAccountingTotals {
  const RenmaPharmacyAccountingTotals({
    required this.grossSales,
    required this.salesReturns,
    required this.costOfGoodsSold,
    required this.inventoryPurchases,
    required this.operatingExpenses,
    required this.moneyReceived,
    required this.moneyPaid,
    required this.receivables,
    required this.payables,
    required this.transactionCount,
  });

  final int grossSales;
  final int salesReturns;
  final int costOfGoodsSold;
  final int inventoryPurchases;
  final int operatingExpenses;
  final int moneyReceived;
  final int moneyPaid;
  final int receivables;
  final int payables;
  final int transactionCount;

  int get netSales => grossSales - salesReturns;
  int get grossProfit => netSales - costOfGoodsSold;
  int get netProfit => grossProfit - operatingExpenses;
  int get moneyMovement => moneyReceived - moneyPaid;

  // This is a simplified operating summary, not full audited accounting.
  // Credit settlements, taxes, wages, depreciation, liabilities etc. will
  // require separate dedicated tables in later phases.
  static RenmaPharmacyAccountingTotals fromEntries(
    Iterable<RenmaPharmacyLedgerEntry> entries,
  ) {
    var grossSales = 0;
    var returns = 0;
    var cogs = 0;
    var purchases = 0;
    var expenses = 0;
    var received = 0;
    var paid = 0;
    var receivables = 0;
    var payables = 0;
    var count = 0;

    for (final entry in entries) {
      count++;
      final isCredit = entry.payment == RenmaPharmacyPaymentType.credit;
      switch (entry.type) {
        case RenmaPharmacyEntryType.sale:
          grossSales += entry.amountIqd;
          cogs += entry.costOfGoodsIqd;
          if (isCredit) {
            receivables += entry.amountIqd;
          } else {
            received += entry.amountIqd;
          }
        case RenmaPharmacyEntryType.saleReturn:
          returns += entry.amountIqd;
          cogs -= entry.costOfGoodsIqd;
          if (isCredit) {
            receivables -= entry.amountIqd;
          } else {
            paid += entry.amountIqd;
          }
        case RenmaPharmacyEntryType.inventoryPurchase:
          purchases += entry.amountIqd;
          if (isCredit) {
            payables += entry.amountIqd;
          } else {
            paid += entry.amountIqd;
          }
        case RenmaPharmacyEntryType.operatingExpense:
          expenses += entry.amountIqd;
          if (isCredit) {
            payables += entry.amountIqd;
          } else {
            paid += entry.amountIqd;
          }
      }
    }

    return RenmaPharmacyAccountingTotals(
      grossSales: grossSales,
      salesReturns: returns,
      costOfGoodsSold: cogs,
      inventoryPurchases: purchases,
      operatingExpenses: expenses,
      moneyReceived: received,
      moneyPaid: paid,
      receivables: receivables,
      payables: payables,
      transactionCount: count,
    );
  }
}

class RenmaPharmacyAccountingDashboard extends StatefulWidget {
  const RenmaPharmacyAccountingDashboard({
    super.key,
    required this.entries,
    this.stockWarnings = const [],
    this.pharmacyName = 'دەرمانخانەی ڕێنما',
    this.demoMode = false,
  });

  // Later these records will be supplied by a separate, RLS-secured service.
  final List<RenmaPharmacyLedgerEntry> entries;
  final List<RenmaPharmacyStockWarning> stockWarnings;
  final String pharmacyName;
  final bool demoMode;

  @override
  State<RenmaPharmacyAccountingDashboard> createState() =>
      _RenmaPharmacyAccountingDashboardState();
}

class _RenmaPharmacyAccountingDashboardState
    extends State<RenmaPharmacyAccountingDashboard> {
  static const _blue = Color(0xFF034167);
  static const _bg = Color(0xFFF5F8FB);
  static const _muted = Color(0xFF607588);
  static const _border = Color(0xFFE1E8EF);
  int _selectedPeriod = 1; // 0 = today, 1 = last 7, 2 = last 30 days

  static String _amount(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return '${negative ? '−' : ''}$grouped د.ع';
  }

  static String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  List<RenmaPharmacyLedgerEntry> _visibleEntries() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final days = _selectedPeriod == 0 ? 1 : (_selectedPeriod == 1 ? 7 : 30);
    final start = today.subtract(Duration(days: days - 1));
    final end = today.add(const Duration(days: 1));
    return widget.entries
        .where((e) => !e.occurredAt.isBefore(start) && e.occurredAt.isBefore(end))
        .toList()
      ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
  }

  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
        padding: padding ?? const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: _border),
        ),
        child: child,
      );

  Widget _stat({
    required String title,
    required int value,
    required IconData icon,
    required Color color,
    String? note,
  }) => _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 9),
              Expanded(child: Text(title, style: const TextStyle(
                color: _muted, fontSize: 13, fontWeight: FontWeight.w700,
              ))),
            ]),
            const SizedBox(height: 17),
            FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: Text(_amount(value), style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w900, color: color,
              )),
            ),
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(note, style: const TextStyle(color: _muted, fontSize: 11)),
            ],
          ],
        ),
      );

  Widget _sectionTitle(String text, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 12),
        child: Row(children: [
          Icon(icon, color: _blue, size: 22),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: const TextStyle(
            fontSize: 18, fontWeight: FontWeight.w900, color: _blue,
          ))),
        ]),
      );

  String _entryTypeLabel(RenmaPharmacyEntryType type) {
    switch (type) {
      case RenmaPharmacyEntryType.sale:
        return 'فرۆشتن';
      case RenmaPharmacyEntryType.saleReturn:
        return 'گەڕاندنەوەی فرۆشتن';
      case RenmaPharmacyEntryType.inventoryPurchase:
        return 'کڕینی دەرمان بۆ کۆگا';
      case RenmaPharmacyEntryType.operatingExpense:
        return 'خەرجی کارگێڕی';
    }
  }

  String _paymentLabel(RenmaPharmacyPaymentType type) {
    switch (type) {
      case RenmaPharmacyPaymentType.cash:
        return 'نەقد';
      case RenmaPharmacyPaymentType.bank:
        return 'بانک / کارت';
      case RenmaPharmacyPaymentType.credit:
        return 'قەرز';
    }
  }

  Color _entryColor(RenmaPharmacyEntryType type) {
    switch (type) {
      case RenmaPharmacyEntryType.sale:
        return const Color(0xFF14775C);
      case RenmaPharmacyEntryType.saleReturn:
        return const Color(0xFFA35D12);
      case RenmaPharmacyEntryType.inventoryPurchase:
        return const Color(0xFF1665A5);
      case RenmaPharmacyEntryType.operatingExpense:
        return const Color(0xFFAF4040);
    }
  }

  Widget _entryRow(RenmaPharmacyLedgerEntry entry) {
    final color = _entryColor(entry.type);
    final negative = entry.type != RenmaPharmacyEntryType.sale;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Container(
          height: 40,
          width: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(
            entry.type == RenmaPharmacyEntryType.sale
                ? Icons.receipt_long_rounded
                : entry.type == RenmaPharmacyEntryType.inventoryPurchase
                    ? Icons.inventory_2_outlined
                    : entry.type == RenmaPharmacyEntryType.saleReturn
                        ? Icons.keyboard_return_rounded
                        : Icons.payments_outlined,
            color: color, size: 21,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 4),
            Text('${_entryTypeLabel(entry.type)} · ${_paymentLabel(entry.payment)} · ${_date(entry.occurredAt)}',
              style: const TextStyle(color: _muted, fontSize: 10)),
          ],
        )),
        const SizedBox(width: 8),
        Text('${negative ? '−' : '+'}${_amount(entry.amountIqd)}',
          textDirection: TextDirection.ltr,
          style: TextStyle(fontWeight: FontWeight.w900, color: color, fontSize: 12)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleEntries();
    final totals = RenmaPharmacyAccountingTotals.fromEntries(visible);
    final titles = ['ئەمڕۆ', '٧ ڕۆژی ڕابردوو', '٣٠ ڕۆژی ڕابردوو'];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          title: const Text('RENMA PHARMACY', style: TextStyle(
            fontSize: 18, fontWeight: FontWeight.w900,
          )),
          actions: [
            if (widget.demoMode)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Center(child: Text('DEMO', style: TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 12,
                ))),
              ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: LayoutBuilder(builder: (context, constraints) {
              final width = constraints.maxWidth - 32;
              final columns = width >= 900 ? 3 : width >= 530 ? 2 : 1;
              final cardWidth = (width - (columns - 1) * 12) / columns;
              return SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(widget.pharmacyName, style: const TextStyle(
                      fontSize: 25, fontWeight: FontWeight.w900, color: _blue,
                    )),
                    const SizedBox(height: 5),
                    Text('داشبۆردی حسابداری و فرۆشتنی دەرمانخانە',
                      style: const TextStyle(color: _muted, fontSize: 13)),
                    if (widget.demoMode) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF6E5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFEAD39C)),
                        ),
                        child: const Text(
                          'ئەمە تەنها نموونەی تاقیکردنەوەیە. هیچ داتایەکی ڕاستەقینە لە Supabase ناخوێنێتەوە و هیچ فرۆشتنێک پاشەکەوت ناکات.',
                          style: TextStyle(color: Color(0xFF7F580C), fontSize: 12,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Wrap(spacing: 8, runSpacing: 8, children: List.generate(3, (index) {
                      final selected = _selectedPeriod == index;
                      return ChoiceChip(
                        label: Text(titles[index]),
                        selected: selected,
                        selectedColor: _blue.withValues(alpha: 0.13),
                        labelStyle: TextStyle(
                          color: selected ? _blue : _muted,
                          fontWeight: FontWeight.w800,
                        ),
                        onSelected: (_) => setState(() => _selectedPeriod = index),
                      );
                    })),
                    _sectionTitle('پوختەی حسابداری', Icons.account_balance_wallet_outlined),
                    Wrap(spacing: 12, runSpacing: 12, children: [
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'فرۆشتنی پاک (دوای گەڕاندنەوە)',
                        value: totals.netSales,
                        color: const Color(0xFF14775C),
                        icon: Icons.shopping_cart_checkout_rounded,
                      )),
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'کۆستی دەرمانی فرۆشراو',
                        value: totals.costOfGoodsSold,
                        color: const Color(0xFF1665A5),
                        icon: Icons.inventory_2_outlined,
                      )),
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'قازانجی سەرەتایی',
                        value: totals.grossProfit,
                        color: const Color(0xFF14775C),
                        icon: Icons.trending_up_rounded,
                      )),
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'خەرجی کارگێڕی',
                        value: totals.operatingExpenses,
                        color: const Color(0xFFA35D12),
                        icon: Icons.payments_outlined,
                      )),
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'قازانجی پاکی خەمڵێنراو',
                        value: totals.netProfit,
                        color: totals.netProfit >= 0
                            ? const Color(0xFF14775C) : const Color(0xFFB73F3F),
                        icon: Icons.account_balance_rounded,
                        note: 'پێش باج و تێچووی دیکەی تۆمارنەکراو',
                      )),
                      SizedBox(width: cardWidth, child: _stat(
                        title: 'فرۆشتنی قەرز (پارەی نەهاتوو)',
                        value: totals.receivables,
                        color: const Color(0xFF8A5EAC),
                        icon: Icons.request_quote_outlined,
                      )),
                    ]),
                    _sectionTitle('جووڵەی پارە و کڕین', Icons.swap_horiz_rounded),
                    _card(child: Column(children: [
                      _summaryLine('کڕینی نوێ بۆ کۆگا', _amount(totals.inventoryPurchases)),
                      const Divider(height: 20),
                      _summaryLine('پارەی وەرگیراو (نەقد / بانک)', _amount(totals.moneyReceived)),
                      const Divider(height: 20),
                      _summaryLine('پارەی دەرچوو (نەقد / بانک)', _amount(totals.moneyPaid)),
                      const Divider(height: 20),
                      _summaryLine('جیاوازی پارەی هاتوو و دەرچوو', _amount(totals.moneyMovement), strong: true),
                      const Divider(height: 20),
                      _summaryLine('قەرزی کڕین و خەرجی نەدراو', _amount(totals.payables)),
                    ])),
                    const SizedBox(height: 9),
                    const Text('تێبینی: جووڵەی پارە جیاوازە لە قازانج. ئەم پوختەیە حسابی تەواوی سندووق یان باج نییە.',
                      style: TextStyle(fontSize: 11, color: _muted)),
                    _sectionTitle('دوایین جووڵە حسابییەکان (${totals.transactionCount})',
                      Icons.receipt_long_rounded),
                    _card(child: visible.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: Text('هیچ تۆمارێک بۆ ئەم ماوەیە نییە.')),
                        )
                      : Column(children: [
                          for (var i = 0; i < visible.length && i < 12; i++) ...[
                            _entryRow(visible[i]),
                            if (i < visible.length - 1 && i < 11)
                              const Divider(height: 1),
                          ],
                        ])),
                    _sectionTitle('ئاگادارکردنەوەی کۆگا', Icons.warning_amber_rounded),
                    _card(child: widget.stockWarnings.isEmpty
                      ? const Text('هیچ ئاگادارکردنەوەیەکی کۆگا نییە.',
                          style: TextStyle(color: _muted))
                      : Column(children: [
                          for (var i = 0; i < widget.stockWarnings.length; i++) ...[
                            Row(children: [
                              Icon(Icons.error_outline_rounded,
                                color: widget.stockWarnings[i].isUrgent
                                  ? const Color(0xFFBF4F37)
                                  : const Color(0xFFA35D12)),
                              const SizedBox(width: 10),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(widget.stockWarnings[i].medicineName,
                                    style: const TextStyle(fontWeight: FontWeight.w800)),
                                  Text(widget.stockWarnings[i].message,
                                    style: const TextStyle(color: _muted, fontSize: 12)),
                                ],
                              )),
                            ]),
                            if (i != widget.stockWarnings.length - 1)
                              const Divider(height: 20),
                          ],
                        ])),
                    const SizedBox(height: 30),
                    const Text('RENMA HEALTH · Pharmacy Accounting · Phase 1',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, fontSize: 10)),
                  ],
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _summaryLine(String label, String value, {bool strong = false}) =>
      Row(children: [
        Expanded(child: Text(label,
          style: TextStyle(fontSize: 13,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w500))),
        const SizedBox(width: 8),
        Flexible(child: Text(value,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.end,
          style: TextStyle(
            color: strong ? _blue : const Color(0xFF293C4C),
            fontWeight: FontWeight.w800, fontSize: 13,
          ))),
      ]);
}
     