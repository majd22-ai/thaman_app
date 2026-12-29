import 'dart:convert';
import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaman_app/services/product_service.dart';
import 'package:thaman_app/services/report_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('XLSX contains real numeric prices and history snapshots', () async {
    final s = ProductService();
    await s.updatePrice(
      id: 'p1',
      buy: 100.123,
      sell: 125.456,
      wholesale: 120.123,
    );
    final report = ReportService.capture(s);
    final book = Excel.decodeBytes(ReportService.excel(report));
    expect(
      book.tables['الأسعار']!.rows[1][2]!.value,
      const DoubleCellValue(100.123),
    );
    expect(book.tables['السجل']!.rows.length, 2);
  });
  test('PDF is generated locally with the bundled Arabic font', () async {
    final bytes = await ReportService.pdf(
      ReportService.capture(ProductService()),
    );
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    expect(latin1.decode(bytes), contains('/FontFile2'));
  });
  test(
    'report period excludes untouched products and out-of-period changes',
    () async {
      final s = ProductService();
      await s.updatePrice(id: 'p1', buy: 1, sell: 2);
      final report = ReportService.capture(
        s,
        from: DateTime(2020),
        to: DateTime(2020, 1, 2),
      );
      expect(report.products, isEmpty);
      expect(report.changes, isEmpty);
    },
  );
}
