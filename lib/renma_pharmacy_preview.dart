// RENMA HEALTH | Pharmacy accounting standalone DEMO
// Add BOTH new .dart files to lib/ and run:
//   flutter run -d chrome -t lib/renma_pharmacy_preview.dart
// No Supabase setup, no existing app changes, no real customer information.
import 'package:flutter/material.dart';
import 'renma_pharmacy_accounting_dashboard.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const RenmaPharmacyPreviewApp());
}

class RenmaPharmacyPreviewApp extends StatelessWidget {
  const RenmaPharmacyPreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    DateTime day(int daysAgo) => now.subtract(Duration(days: daysAgo));

    const s = RenmaPharmacyEntryType.sale;
    const r = RenmaPharmacyEntryType.saleReturn;
    const p = RenmaPharmacyEntryType.inventoryPurchase;
    const e = RenmaPharmacyEntryType.operatingExpense;
    const cash = RenmaPharmacyPaymentType.cash;
    const bank = RenmaPharmacyPaymentType.bank;
    const credit = RenmaPharmacyPaymentType.credit;

    final exampleEntries = <RenmaPharmacyLedgerEntry>[
      RenmaPharmacyLedgerEntry(id: 'demo-01', title: 'پسوڵەی فرۆشتن #1001',
        occurredAt: day(0), type: s, amountIqd: 78000,
        costOfGoodsIqd: 52000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-02', title: 'پسوڵەی فرۆشتن #1002',
        occurredAt: day(0), type: s, amountIqd: 45000,
        costOfGoodsIqd: 31000, payment: bank),
      RenmaPharmacyLedgerEntry(id: 'demo-03', title: 'فرۆشتن بە قەرز #1003',
        occurredAt: day(0), type: s, amountIqd: 36000,
        costOfGoodsIqd: 24000, payment: credit),
      RenmaPharmacyLedgerEntry(id: 'demo-04', title: 'کڕینی دەرمان لە دابینکەر',
        occurredAt: day(0), type: p, amountIqd: 230000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-05', title: 'کرێ و کارەبای دەرمانخانە',
        occurredAt: day(0), type: e, amountIqd: 14000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-06', title: 'گەڕاندنەوەی پاکەتێک',
        occurredAt: day(0), type: r, amountIqd: 6000,
        costOfGoodsIqd: 4000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-07', title: 'پسوڵەی فرۆشتن #0998',
        occurredAt: day(1), type: s, amountIqd: 94000,
        costOfGoodsIqd: 64000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-08', title: 'کڕینی دەرمان بە قەرز',
        occurredAt: day(2), type: p, amountIqd: 180000, payment: credit),
      RenmaPharmacyLedgerEntry(id: 'demo-09', title: 'پسوڵەی فرۆشتن #0992',
        occurredAt: day(4), type: s, amountIqd: 52000,
        costOfGoodsIqd: 32000, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-10', title: 'خەرجی گواستنەوە',
        occurredAt: day(4), type: e, amountIqd: 8500, payment: cash),
      RenmaPharmacyLedgerEntry(id: 'demo-11', title: 'پسوڵەی فرۆشتن #0940',
        occurredAt: day(19), type: s, amountIqd: 103000,
        costOfGoodsIqd: 70000, payment: bank),
    ];

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RENMA PHARMACY | DEMO',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF034167)),
      ),
      home: RenmaPharmacyAccountingDashboard(
        demoMode: true,
        pharmacyName: 'دەرمانخانەی نموونەیی ڕێنما',
        entries: exampleEntries,
        stockWarnings: const [
          RenmaPharmacyStockWarning(
            medicineName: 'Paracetamol 500 mg',
            message: 'تەنها ٤ پاکەت ماوە (نموونە)',
            isUrgent: true,
          ),
          RenmaPharmacyStockWarning(
            medicineName: 'Amoxicillin 250 mg',
            message: 'نزیکە بە بەسەرچوون (نموونە)',
          ),
        ],
      ),
    );
  }
}
