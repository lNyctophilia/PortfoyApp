import 'dart:convert';
import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/portfolio.dart';
import '../utils/formatters.dart';

enum ExportFormat {
  excel('Excel (.xlsx)', 'xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  pdf('PDF (.pdf)', 'pdf', 'application/pdf'),
  markdown('Markdown (.md)', 'md', 'text/markdown;charset=utf-8');

  final String label;
  final String extension;
  final String mimeType;
  const ExportFormat(this.label, this.extension, this.mimeType);
}

class PortfolioExportService {
  /// Yalnızca Canlı (Normal) ve Borç portföylerini dışa aktarır (Model hariç).
  static List<Portfolio> filterExportablePortfolios(List<Portfolio> portfolios) {
    return portfolios.where((p) => !p.isModel).toList();
  }

  static Future<Uint8List> generateExportBytes({
    required List<Portfolio> portfolios,
    required ExportFormat format,
    bool deductWithholdingTax = false,
  }) async {
    final targetPortfolios = filterExportablePortfolios(portfolios);
    switch (format) {
      case ExportFormat.excel:
        return generateExcel(
          targetPortfolios,
          deductWithholdingTax: deductWithholdingTax,
        );
      case ExportFormat.pdf:
        return generatePdf(
          targetPortfolios,
          deductWithholdingTax: deductWithholdingTax,
        );
      case ExportFormat.markdown:
        final md = generateMarkdown(
          targetPortfolios,
          deductWithholdingTax: deductWithholdingTax,
        );
        return Uint8List.fromList(utf8.encode(md));
    }
  }

  static String generateMarkdown(
    List<Portfolio> portfolios, {
    bool deductWithholdingTax = false,
  }) {
    final targetPortfolios = filterExportablePortfolios(portfolios);
    final buffer = StringBuffer();
    buffer.writeln('# Portföy ve Varlık Özeti');
    buffer.writeln();

    if (targetPortfolios.isEmpty) {
      buffer.writeln('_Dışa aktarılacak canlı veya borç portföyü bulunamadı._');
      return buffer.toString();
    }

    for (final p in targetPortfolios) {
      final typeLabel = p.isDebt ? 'Borç Portföyü' : 'Canlı Portföy';
      final totalVal = p.isDebt
          ? -p.totalDebt
          : (deductWithholdingTax ? p.netTotalValue : p.totalValue);

      buffer.writeln('## ${p.name} ($typeLabel)');
      buffer.writeln();
      buffer.writeln('**Toplam Tutar:** ${Formatters.currency(totalVal)}');
      buffer.writeln();

      if (p.assets.isEmpty) {
        buffer.writeln('_Bu portföyde varlık bulunmuyor._');
        buffer.writeln();
        continue;
      }

      buffer.writeln('| Sembol | Varlık Adı | Kategori | Adet | Birim Fiyat | Toplam Değer |');
      buffer.writeln('| --- | --- | --- | ---: | ---: | ---: |');

      for (final a in p.assets) {
        final unitPrice = (!p.isDebt && deductWithholdingTax)
            ? a.netCurrentPrice
            : a.currentPrice;
        final assetTotal = p.isDebt
            ? -a.currentValue
            : (deductWithholdingTax ? a.netCurrentValue : a.currentValue);
        final safeName = a.name.replaceAll('|', '/');
        final safeSymbol = a.symbol.replaceAll('|', '/');
        buffer.writeln(
          '| $safeSymbol | $safeName | ${a.category.displayName} | '
          '${Formatters.formatNumber(a.quantity)} | '
          '${Formatters.formatCurrencyPrice(unitPrice)} | '
          '${Formatters.currency(assetTotal)} |',
        );
      }
      buffer.writeln();
    }

    return buffer.toString();
  }

  static Uint8List generateExcel(
    List<Portfolio> portfolios, {
    bool deductWithholdingTax = false,
  }) {
    final targetPortfolios = filterExportablePortfolios(portfolios);
    final excel = xl.Excel.createExcel();
    const defaultSheet = 'Sheet1';
    final sheet = excel['Portföy Özeti'];
    if (excel.sheets.containsKey(defaultSheet)) {
      excel.delete(defaultSheet);
    }

    final headerStyle = xl.CellStyle(
      bold: true,
      horizontalAlign: xl.HorizontalAlign.Left,
    );

    final headers = [
      'Portföy',
      'Tür',
      'Sembol',
      'Varlık Adı',
      'Kategori',
      'Adet',
      'Birim Fiyat (TL)',
      'Toplam Tutar (TL)',
    ];

    sheet.appendRow(headers.map((h) => xl.TextCellValue(h)).toList());
    for (int col = 0; col < headers.length; col++) {
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0))
          .cellStyle = headerStyle;
    }

    for (final p in targetPortfolios) {
      final typeLabel = p.isDebt ? 'Borç' : 'Canlı';
      for (final a in p.assets) {
        final unitPrice = (!p.isDebt && deductWithholdingTax)
            ? a.netCurrentPrice
            : a.currentPrice;
        final assetTotal = p.isDebt
            ? -a.currentValue
            : (deductWithholdingTax ? a.netCurrentValue : a.currentValue);

        sheet.appendRow([
          xl.TextCellValue(p.name),
          xl.TextCellValue(typeLabel),
          xl.TextCellValue(a.symbol),
          xl.TextCellValue(a.name),
          xl.TextCellValue(a.category.displayName),
          xl.DoubleCellValue(double.parse(a.quantity.toStringAsFixed(4))),
          xl.DoubleCellValue(double.parse(unitPrice.toStringAsFixed(4))),
          xl.DoubleCellValue(double.parse(assetTotal.toStringAsFixed(2))),
        ]);
      }
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const <int>[]);
  }

  static Future<Uint8List> generatePdf(
    List<Portfolio> portfolios, {
    bool deductWithholdingTax = false,
  }) async {
    final targetPortfolios = filterExportablePortfolios(portfolios);

    pw.Font? regularFont;
    pw.Font? boldFont;
    try {
      final regData = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
      final boldData = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
      regularFont = pw.Font.ttf(regData);
      boldFont = pw.Font.ttf(boldData);
    } catch (_) {
      // Fallback: test ortamında asset yoksa varsayılan font
    }

    final theme = (regularFont != null && boldFont != null)
        ? pw.ThemeData.withFont(base: regularFont, bold: boldFont)
        : pw.ThemeData.base();

    final pdf = pw.Document(theme: theme);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          final widgets = <pw.Widget>[
            pw.Text(
              'Portföy ve Varlık Özeti',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 12),
          ];

          if (targetPortfolios.isEmpty) {
            widgets.add(
              pw.Text('Dışa aktarılacak canlı veya borç portföyü bulunamadı.'),
            );
            return widgets;
          }

          for (final p in targetPortfolios) {
            final typeLabel = p.isDebt ? 'Borç Portföyü' : 'Canlı Portföy';
            final totalVal = p.isDebt
                ? -p.totalDebt
                : (deductWithholdingTax ? p.netTotalValue : p.totalValue);

            widgets.add(
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 10, bottom: 6),
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey200,
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      '${p.name} ($typeLabel)',
                      style: pw.TextStyle(
                        fontSize: 12,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      'Toplam: ${Formatters.currency(totalVal)}',
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            );

            if (p.assets.isEmpty) {
              widgets.add(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 8),
                  child: pw.Text(
                    'Bu portföyde varlık bulunmuyor.',
                    style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
                  ),
                ),
              );
              continue;
            }

            final rows = p.assets.map((a) {
              final unitPrice = (!p.isDebt && deductWithholdingTax)
                  ? a.netCurrentPrice
                  : a.currentPrice;
              final assetTotal = p.isDebt
                  ? -a.currentValue
                  : (deductWithholdingTax ? a.netCurrentValue : a.currentValue);
              return [
                a.symbol,
                a.name,
                a.category.displayName,
                Formatters.formatNumber(a.quantity),
                Formatters.formatCurrencyPrice(unitPrice),
                Formatters.currency(assetTotal),
              ];
            }).toList();

            widgets.add(
              pw.TableHelper.fromTextArray(
                headers: const [
                  'Sembol',
                  'Varlık Adı',
                  'Kategori',
                  'Adet',
                  'Birim Fiyat',
                  'Toplam Tutar',
                ],
                data: rows,
                headerStyle: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey300,
                ),
                cellAlignment: pw.Alignment.centerLeft,
                cellAlignments: {
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                  5: pw.Alignment.centerRight,
                },
                border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              ),
            );
            widgets.add(pw.SizedBox(height: 10));
          }

          return widgets;
        },
      ),
    );

    return pdf.save();
  }
}
