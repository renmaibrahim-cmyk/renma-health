import 'dart:math';

import 'package:flutter/foundation.dart';

import 'renma_language.dart';
import 'renma_receipt_printer_stub.dart'
    if (dart.library.js_interop) 'renma_receipt_printer_web.dart'
    as printer_impl;

/// Shared lightweight notifier so owner price updates in Warehouse or POS
/// stay immediately synchronized across screens.
class RenmaPricingSync {
  RenmaPricingSync._();

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static void notifyUpdated() {
    revision.value = revision.value + 1;
  }
}

enum RenmaThermalPaperWidth {
  mm80(80),
  mm58(58);

  const RenmaThermalPaperWidth(this.millimeters);
  final int millimeters;

  String get label => '${millimeters}mm';
}

@immutable
class RenmaReceiptLineItem {
  const RenmaReceiptLineItem({
    required this.name,
    required this.packageName,
    required this.quantity,
    required this.unitPriceMinor,
    required this.lineTotalMinor,
  });

  final String name;
  final String packageName;
  final int quantity;
  final int unitPriceMinor;
  final int lineTotalMinor;
}

@immutable
class RenmaThermalReceiptData {
  const RenmaThermalReceiptData({
    required this.pharmacyName,
    required this.cashierName,
    required this.receiptNumber,
    required this.dateTime,
    required this.currency,
    required this.items,
    required this.grossTotalMinor,
    required this.discountMinor,
    required this.netTotalMinor,
    required this.receivedMinor,
    required this.changeMinor,
    required this.lang,
    this.paperWidth = RenmaThermalPaperWidth.mm80,
    this.isPreview = false,
  });

  final String pharmacyName;
  final String cashierName;
  final String receiptNumber;
  final DateTime dateTime;
  final String currency;
  final List<RenmaReceiptLineItem> items;
  final int grossTotalMinor;
  final int discountMinor;
  final int netTotalMinor;
  final int receivedMinor;
  final int changeMinor;
  final RenmaAppLanguage lang;
  final RenmaThermalPaperWidth paperWidth;
  final bool isPreview;

  int get totalPackages =>
      items.fold<int>(0, (sum, item) => sum + max(0, item.quantity));
}

class RenmaReceiptPrinter {
  RenmaReceiptPrinter._();

  static String _tr(RenmaAppLanguage lang, String ku, String ar, String en) {
    switch (lang) {
      case RenmaAppLanguage.ku:
        return ku;
      case RenmaAppLanguage.ar:
        return ar;
      case RenmaAppLanguage.en:
        return en;
    }
  }

  static String _escapeHtml(String raw) {
    return raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }

  static String _formatNumber(int value) {
    final negative = value < 0;
    final digits = value.abs().toString();
    final chunks = <String>[];
    for (var i = digits.length; i > 0; i -= 3) {
      final start = max(0, i - 3);
      chunks.insert(0, digits.substring(start, i));
    }
    return '${negative ? '-' : ''}${chunks.join(',')}';
  }

  static String _formatDateTime(DateTime dt) {
    final local = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static String buildThermalHtml(RenmaThermalReceiptData data) {
    final lang = data.lang;
    final isRtl = lang != RenmaAppLanguage.en;
    final widthMm = data.paperWidth.millimeters;
    final fontSize = widthMm <= 58 ? 10 : 11.5;
    final titleSize = widthMm <= 58 ? 13 : 15;
    final cur = _escapeHtml(data.currency);

    String money(int value) => '${_formatNumber(value)} $cur';

    final rowsHtml = StringBuffer();
    for (var i = 0; i < data.items.length; i++) {
      final item = data.items[i];
      final pkgSuffix = item.packageName.trim().isEmpty
          ? ''
          : ' <span class="pkg">(${_escapeHtml(item.packageName)})</span>';
      rowsHtml.writeln('''
        <tr>
          <td class="item-name">${i + 1}. ${_escapeHtml(item.name)}$pkgSuffix</td>
          <td class="num">${_formatNumber(item.quantity)}</td>
          <td class="num">${_formatNumber(item.unitPriceMinor)}</td>
          <td class="num bold">${_formatNumber(item.lineTotalMinor)}</td>
        </tr>
      ''');
    }

    final titleLabel = data.isPreview
        ? _tr(lang, 'پێشبینینی بلیتی فرۆشتن', 'معاينة فاتورة البيع', 'Sale Ticket Preview')
        : _tr(lang, 'بلیتی فرۆشتن', 'فاتورة بيع', 'Sales Receipt');

    final previewBadge = data.isPreview
        ? '<div class="preview-tag">${_escapeHtml(_tr(lang, 'پێشبینی — هێشتا تۆمار نەکراوە', 'معاينة — غير مسجلة بعد', 'PREVIEW — NOT SAVED'))}</div>'
        : '';

    final discountRow = data.discountMinor > 0
        ? '''
        <div class="sum-row">
          <span>${_escapeHtml(_tr(lang, 'داشکاندن', 'الخصم', 'Discount'))}</span>
          <span>-${money(data.discountMinor)}</span>
        </div>
        '''
        : '';

    return '''<!DOCTYPE html>
<html lang="${lang.name}" dir="${isRtl ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8" />
<title>${_escapeHtml(titleLabel)}</title>
<style>
  @page {
    size: ${widthMm}mm auto;
    margin: 0;
  }
  * {
    box-sizing: border-box;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }
  html, body {
    margin: 0;
    padding: 0;
    background: #fff;
    color: #000;
    width: ${widthMm}mm;
    font-family: 'Segoe UI', Tahoma, Arial, sans-serif;
    font-size: ${fontSize}px;
    line-height: 1.4;
  }
  .ticket {
    width: 100%;
    padding: 3mm 3mm 6mm 3mm;
  }
  .center { text-align: center; }
  .pharmacy-name {
    font-size: ${titleSize}px;
    font-weight: 900;
    margin-bottom: 2px;
  }
  .sub-title {
    font-size: ${fontSize - 0.5}px;
    font-weight: 700;
  }
  .preview-tag {
    margin-top: 4px;
    padding: 2px 6px;
    border: 1px dashed #000;
    font-weight: 900;
    font-size: ${fontSize - 1}px;
    display: inline-block;
  }
  .sep {
    border-top: 1px dashed #000;
    margin: 6px 0;
  }
  .meta-row, .sum-row {
    display: flex;
    justify-content: space-between;
    gap: 6px;
    margin: 2px 0;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    margin-top: 4px;
  }
  th {
    border-bottom: 1px solid #000;
    padding: 3px 2px;
    font-weight: 900;
    font-size: ${fontSize - 1}px;
    text-align: ${isRtl ? 'right' : 'left'};
  }
  th.num, td.num {
    text-align: center;
    white-space: nowrap;
  }
  td {
    padding: 4px 2px;
    border-bottom: 1px dotted #888;
    vertical-align: top;
    font-size: ${fontSize - 0.5}px;
  }
  td.item-name {
    font-weight: 700;
    word-break: break-word;
  }
  .pkg {
    font-weight: 400;
    font-size: ${fontSize - 1.5}px;
  }
  .bold { font-weight: 900; }
  .grand {
    margin-top: 6px;
    padding: 5px 4px;
    border-top: 1.5px solid #000;
    border-bottom: 1.5px solid #000;
    font-size: ${fontSize + 2.5}px;
    font-weight: 900;
    display: flex;
    justify-content: space-between;
    gap: 6px;
  }
  .footer {
    margin-top: 8px;
    text-align: center;
    font-size: ${fontSize - 1}px;
    font-weight: 700;
  }
</style>
</head>
<body>
  <div class="ticket">
    <div class="center">
      <div class="pharmacy-name">${_escapeHtml(data.pharmacyName)}</div>
      <div class="sub-title">${_escapeHtml(titleLabel)}</div>
      $previewBadge
    </div>
    <div class="sep"></div>
    <div class="meta-row">
      <span>${_escapeHtml(_tr(lang, 'ژمارەی بلیت', 'رقم الفاتورة', 'Ticket #'))}:</span>
      <span class="bold">${_escapeHtml(data.receiptNumber)}</span>
    </div>
    <div class="meta-row">
      <span>${_escapeHtml(_tr(lang, 'بەروار و کات', 'التاريخ والوقت', 'Date/Time'))}:</span>
      <span>${_escapeHtml(_formatDateTime(data.dateTime))}</span>
    </div>
    <div class="meta-row">
      <span>${_escapeHtml(_tr(lang, 'کاشێر', 'الكاشير', 'Cashier'))}:</span>
      <span>${_escapeHtml(data.cashierName)}</span>
    </div>
    <div class="meta-row">
      <span>${_escapeHtml(_tr(lang, 'جۆر / ژمارەی پاکەت', 'الأصناف / العلب', 'Types / Pkgs'))}:</span>
      <span class="bold">${_formatNumber(data.items.length)} / ${_formatNumber(data.totalPackages)}</span>
    </div>
    <div class="sep"></div>
    <table>
      <thead>
        <tr>
          <th>${_escapeHtml(_tr(lang, 'دەرمان', 'الدواء', 'Item'))}</th>
          <th class="num">${_escapeHtml(_tr(lang, 'بڕ', 'الكمية', 'Qty'))}</th>
          <th class="num">${_escapeHtml(_tr(lang, 'نرخ', 'السعر', 'Price'))}</th>
          <th class="num">${_escapeHtml(_tr(lang, 'کۆ', 'المجموع', 'Total'))}</th>
        </tr>
      </thead>
      <tbody>
        ${rowsHtml.toString()}
      </tbody>
    </table>
    <div class="sep"></div>
    <div class="sum-row">
      <span>${_escapeHtml(_tr(lang, 'کۆی پێش داشکاندن', 'المجموع الفرعي', 'Subtotal'))}</span>
      <span>${money(data.grossTotalMinor)}</span>
    </div>
    $discountRow
    <div class="grand">
      <span>${_escapeHtml(_tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'GRAND TOTAL'))}</span>
      <span>${money(data.netTotalMinor)}</span>
    </div>
    <div class="sum-row" style="margin-top:5px;">
      <span>${_escapeHtml(_tr(lang, 'پارەی وەرگیراو', 'المستلم', 'Received'))}</span>
      <span class="bold">${money(data.receivedMinor)}</span>
    </div>
    <div class="sum-row">
      <span>${_escapeHtml(_tr(lang, 'پارەی گەڕاوە', 'الباقي', 'Change'))}</span>
      <span class="bold">${money(data.changeMinor)}</span>
    </div>
    <div class="sep"></div>
    <div class="footer">
      ${_escapeHtml(_tr(lang, 'سوپاس بۆ سەردانتان • بە هیوای سەلامەتی', 'شكراً لزيارتكم • نتمنى لكم السلامة', 'Thank you for visiting • Stay healthy'))}
      <div style="font-size:${fontSize - 2}px; margin-top:2px;">RENMA Health Pharmacy</div>
    </div>
  </div>
</body>
</html>''';
  }

  static String buildPlainTextTicket(RenmaThermalReceiptData data) {
    final lang = data.lang;
    final cur = data.currency;
    String money(int value) => '${_formatNumber(value)} $cur';

    final buf = StringBuffer()
      ..writeln(data.pharmacyName)
      ..writeln(
        '${_tr(lang, 'ژمارەی بلیت', 'رقم الفاتورة', 'Ticket #')}: ${data.receiptNumber}',
      )
      ..writeln(_formatDateTime(data.dateTime))
      ..writeln(
        '${_tr(lang, 'کاشێر', 'الكاشير', 'Cashier')}: ${data.cashierName}',
      )
      ..writeln('------------------------------');

    for (var i = 0; i < data.items.length; i++) {
      final item = data.items[i];
      buf.writeln(
        '${i + 1}. ${item.name} (${item.packageName}) '
        '— ${item.quantity} × ${_formatNumber(item.unitPriceMinor)} = ${money(item.lineTotalMinor)}',
      );
    }

    buf.writeln('------------------------------');
    if (data.discountMinor > 0) {
      buf.writeln(
        '${_tr(lang, 'کۆی پێش داشکاندن', 'المجموع الفرعي', 'Subtotal')}: ${money(data.grossTotalMinor)}',
      );
      buf.writeln(
        '${_tr(lang, 'داشکاندن', 'الخصم', 'Discount')}: -${money(data.discountMinor)}',
      );
    }
    buf
      ..writeln(
        '${_tr(lang, 'کۆی گشتی', 'الإجمالي الكلي', 'GRAND TOTAL')}: ${money(data.netTotalMinor)}',
      )
      ..writeln(
        '${_tr(lang, 'پارەی وەرگیراو', 'المستلم', 'Received')}: ${money(data.receivedMinor)}',
      )
      ..writeln(
        '${_tr(lang, 'پارەی گەڕاوە', 'الباقي', 'Change')}: ${money(data.changeMinor)}',
      );
    return buf.toString();
  }

  /// Sends formatted thermal ticket HTML directly to the thermal receipt printer
  /// via hidden print iframe on Flutter Web. Returns true if triggered.
  static bool printReceipt(RenmaThermalReceiptData data) {
    final html = buildThermalHtml(data);
    return printer_impl.printThermalReceiptHtml(html);
  }
}
