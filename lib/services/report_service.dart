import 'package:excel/excel.dart' as x;
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../core/utils/formatters.dart';
import '../models/product.dart';
import '../models/session_models.dart';
import 'product_service.dart';

class ReportSnapshot {
  final String store, currency, period;
  final List<Product> products;
  final List<PriceChange> changes;
  const ReportSnapshot({
    required this.store,
    required this.currency,
    required this.period,
    required this.products,
    required this.changes,
  });
}

/// Generates genuine PDF/XLSX bytes locally; never fetches fonts or data.
class ReportService {
  static ReportSnapshot capture(
    ProductService s, {
    String query = '',
    DateTime? from,
    DateTime? to,
  }) => ReportSnapshot(
    store: s.settings.storeName,
    currency: s.settings.currency,
    period: from == null && to == null
        ? 'كل الفترات'
        : '${from == null ? 'البداية' : dateTimeLabel(from).split('  ').first} — ${to == null ? 'الآن' : dateTimeLabel(to).split('  ').first}',
    products: List.unmodifiable(
      s
          .findProducts(query)
          .where(
            (p) =>
                from == null && to == null ||
                p.updatedAt != null && inDateRange(p.updatedAt!, from, to),
          ),
    ),
    changes: s.filterHistory(query: query, from: from, to: to),
  );

  static Uint8List excel(ReportSnapshot r) {
    final book = x.Excel.createExcel();
    book.rename('Sheet1', 'الأسعار');
    final prices = book['الأسعار'];
    prices.appendRow(
      [
        'المنتج',
        'الوحدة',
        'الشراء',
        'التجزئة',
        'الجملة',
        'ربح وحدة التجزئة',
        'هامش البيع %',
        'العملة',
        'آخر تحديث',
      ].map(x.TextCellValue.new).toList(),
    );
    for (final p in r.products) {
      prices.appendRow([
        x.TextCellValue(p.name),
        x.TextCellValue(p.unit),
        x.DoubleCellValue(p.buy),
        x.DoubleCellValue(p.sell),
        x.DoubleCellValue(p.wholesale),
        x.DoubleCellValue(p.profit),
        p.sell == 0
            ? x.TextCellValue('غير معرّف')
            : x.DoubleCellValue(p.profitMargin),
        x.TextCellValue(r.currency),
        x.TextCellValue(
          p.updatedAt == null ? 'لم يُحدّث' : dateTimeLabel(p.updatedAt!),
        ),
      ]);
    }
    final history = book['السجل'];
    history.appendRow(
      [
        'المنتج وقت التغيير',
        'طريقة الشراء',
        'الكمية المشتراة',
        'إجمالي الشراء',
        'تكلفة الوحدة القديمة',
        'تكلفة الوحدة الجديدة',
        'نسبة/مبلغ الربح',
        'الشراء القديم',
        'الشراء الجديد',
        'التجزئة القديمة',
        'التجزئة الجديدة',
        'الجملة القديمة',
        'الجملة الجديدة',
        'المستخدم',
        'التاريخ',
        'العملة',
        'الوحدة القديمة',
        'الوحدة الجديدة',
      ].map(x.TextCellValue.new).toList(),
    );
    for (final h in r.changes) {
      history.appendRow([
        x.TextCellValue(h.after.name),
        x.TextCellValue(h.purchaseMethod?.label ?? '—'),
        h.purchasedQty == null
            ? x.TextCellValue('—')
            : x.DoubleCellValue(h.purchasedQty!),
        h.totalPurchaseAmount == null
            ? x.TextCellValue('—')
            : x.DoubleCellValue(h.totalPurchaseAmount!),
        x.DoubleCellValue(h.before.unitCost),
        x.DoubleCellValue(h.after.unitCost),
        h.profitPercent == null
            ? x.TextCellValue('—')
            : x.DoubleCellValue(h.profitPercent!),
        x.DoubleCellValue(h.before.buy),
        x.DoubleCellValue(h.after.buy),
        x.DoubleCellValue(h.before.sell),
        x.DoubleCellValue(h.after.sell),
        x.DoubleCellValue(h.before.wholesale),
        x.DoubleCellValue(h.after.wholesale),
        x.TextCellValue(h.userName),
        x.TextCellValue(dateTimeLabel(h.at)),
        x.TextCellValue(h.currency),
        x.TextCellValue(h.before.unit),
        x.TextCellValue(h.after.unit),
      ]);
    }
    for (final sheet in [prices, history]) {
      for (var row = 1; row < sheet.maxRows; row++) {
        for (var col = 0; col < sheet.maxColumns; col++) {
          final cell = sheet.cell(
            x.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
          );
          if (cell.value is x.DoubleCellValue) {
            cell.cellStyle = x.CellStyle(
              numberFormat: x.NumFormat.custom(formatCode: '0.000'),
            );
          }
        }
      }
      for (var col = 0; col < sheet.maxColumns; col++) {
        sheet.setColumnWidth(col, col == 0 ? 28 : 22);
      }
    }
    book['عن التقرير'].appendRow([
      x.TextCellValue(r.store),
      x.TextCellValue(r.period),
      x.TextCellValue(
        'أرباح نظرية لكل وحدة، ليست مبيعات أو أرباحاً محققة. الفترة حسب آخر تحديث للمنتج ووقت التغيير للسجل.',
      ),
    ]);
    final encoded = book.encode();
    if (encoded == null) {
      throw StateError('تعذر ترميز ملف Excel');
    }
    return Uint8List.fromList(encoded);
  }

  static Future<Uint8List> pdf(ReportSnapshot r) async {
    final data = await rootBundle.load('assets/fonts/Cairo.ttf');
    final font = pw.Font.ttf(data);
    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    final gold = PdfColor.fromHex('#F49F1C'),
        deep = PdfColor.fromHex('#052627');
    pw.Widget table(List<String> headers, List<List<String>> rows) =>
        pw.TableHelper.fromTextArray(
          headers: headers,
          data: rows,
          tableDirection: pw.TextDirection.rtl,
          headerDirection: pw.TextDirection.rtl,
          headerDecoration: pw.BoxDecoration(color: gold),
          headerStyle: pw.TextStyle(font: font, fontSize: 9, color: deep),
          cellStyle: pw.TextStyle(font: font, fontSize: 8),
          cellPadding: const pw.EdgeInsets.all(5),
          cellAlignment: pw.Alignment.centerRight,
        );
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        textDirection: pw.TextDirection.rtl,
        maxPages: 1000,
        footer: (context) => pw.Text(
          '${context.pageNumber} / ${context.pagesCount}',
          textDirection: pw.TextDirection.ltr,
        ),
        build: (_) => [
          pw.Text(
            'ثَمَن | تقرير الأسعار والأرباح',
            style: pw.TextStyle(fontSize: 22, font: font),
          ),
          pw.Text('${r.store} · ${r.period} · ${r.currency}'),
          pw.SizedBox(height: 8),
          pw.Text(
            'الأرباح نظرية لكل وحدة، وليست أرباحاً محققة. الفترة حسب آخر تحديث للمنتج ووقت تغيير الأسعار.',
          ),
          pw.SizedBox(height: 18),
          pw.Text('الأسعار الحالية'),
          pw.SizedBox(height: 8),
          if (r.products.isEmpty)
            pw.Text('لا توجد منتجات مطابقة')
          else
            table(
              [
                'المنتج',
                'الوحدة',
                'الشراء',
                'التجزئة',
                'الجملة',
                'ربح التجزئة',
                'هامش البيع %',
              ],
              r.products
                  .map(
                    (p) => [
                      p.name,
                      p.unit,
                      formatMoney(p.buy),
                      formatMoney(p.sell),
                      formatMoney(p.wholesale),
                      formatMoney(p.profit),
                      p.sell == 0 ? '—' : p.profitMargin.toStringAsFixed(3),
                    ],
                  )
                  .toList(),
            ),
          pw.SizedBox(height: 18),
          pw.Text('سجل التغييرات'),
          pw.SizedBox(height: 8),
          if (r.changes.isEmpty)
            pw.Text('لا توجد تغييرات مطابقة')
          else
            table(
              [
                'المنتج',
                'شراء قديم / جديد',
                'تجزئة قديم / جديد',
                'جملة قديم / جديد',
                'المستخدم',
                'التاريخ',
                'العملة',
              ],
              r.changes
                  .map(
                    (h) => [
                      h.after.name,
                      '${formatMoney(h.before.buy)} / ${formatMoney(h.after.buy)}',
                      '${formatMoney(h.before.sell)} / ${formatMoney(h.after.sell)}',
                      '${formatMoney(h.before.wholesale)} / ${formatMoney(h.after.wholesale)}',
                      h.userName,
                      dateTimeLabel(h.at),
                      h.currency,
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );
    return doc.save();
  }
}
