import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

class TableExporter {
  static Uint8List buildExcelBytes({
    required List<String> headers,
    required List<List<String>> rows,
    String sheetName = 'PAKAR_Data',
  }) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    final safeName = sheetName.length > 30 ? sheetName.substring(0, 30) : sheetName;
    if (defaultSheet != null && defaultSheet != safeName) {
      excel.rename(defaultSheet, safeName);
    }
    final sheet = excel[safeName];

    sheet.appendRow(headers.map((h) => TextCellValue(h)).toList());
    for (var col = 0; col < headers.length; col++) {
      final cell = sheet.cell(
        CellIndex.indexByColumnRow(columnIndex: col, rowIndex: 0),
      );
      cell.cellStyle = CellStyle(bold: true);
    }

    for (final row in rows) {
      sheet.appendRow(row.map((c) => TextCellValue(c)).toList());
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  static String buildCsvString({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    String escape(String value) {
      final needsQuote =
          value.contains(',') || value.contains('"') || value.contains('\n');
      final escaped = value.replaceAll('"', '""');
      return needsQuote ? '"$escaped"' : escaped;
    }

    final lines = <String>[
      headers.map(escape).join(','),
      for (final row in rows) row.map(escape).join(','),
    ];
    return lines.join('\n');
  }

  static String buildTsvString({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    final lines = <String>[
      headers.join('\t'),
      for (final row in rows) row.join('\t'),
    ];
    return lines.join('\n');
  }

  static Future<void> shareExcel({
    required List<String> headers,
    required List<List<String>> rows,
    String filePrefix = 'PAKAR_Tabel',
  }) async {
    final bytes = buildExcelBytes(headers: headers, rows: rows);
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final path = p.join(dir.path, '${filePrefix}_$ts.xlsx');
    final file = File(path);
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        text: 'Export tabel dari PAKAR',
      ),
    );
  }

  static Future<void> shareCsv({
    required List<String> headers,
    required List<List<String>> rows,
    String filePrefix = 'PAKAR_Tabel',
  }) async {
    final csv = buildCsvString(headers: headers, rows: rows);
    final dir = await getTemporaryDirectory();
    final ts = DateTime.now().millisecondsSinceEpoch;
    final path = p.join(dir.path, '${filePrefix}_$ts.csv');
    final file = File(path);
    await file.writeAsString(csv, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        text: 'Export CSV dari PAKAR',
      ),
    );
  }
}
