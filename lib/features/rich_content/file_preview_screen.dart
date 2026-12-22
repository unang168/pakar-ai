import 'dart:io';
import 'dart:typed_data';

import 'package:excel/excel.dart' as xl;
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
import '../../core/theme/pakar_theme.dart';

class FilePreviewScreen extends ConsumerStatefulWidget {
  const FilePreviewScreen({super.key, required this.attachment});

  final PakarAttachment attachment;

  @override
  ConsumerState<FilePreviewScreen> createState() => _FilePreviewScreenState();
}

class _FilePreviewScreenState extends ConsumerState<FilePreviewScreen> {
  bool _loading = true;
  String? _error;
  Uint8List? _bytes;
  File? _cachedFile;

  // Excel / CSV sheets: sheetName -> rows
  Map<String, List<List<String>>> _sheets = const {};
  // Rendered PDF pages (PNG bytes)
  List<Uint8List> _pdfPageImages = const [];

  @override
  void initState() {
    super.initState();
    _loadFile();
  }

  Future<void> _loadFile() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final dir = await getTemporaryDirectory();
      final cacheDir = Directory(p.join(dir.path, 'pakar_cache'));
      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
      }
      final safeName = widget.attachment.filename
          .replaceAll(RegExp(r'[^A-Za-z0-9._\-]'), '_');
      final file = File(p.join(cacheDir.path, '${widget.attachment.id}_$safeName'));

      Uint8List data;
      if (await file.exists()) {
        data = await file.readAsBytes();
      } else {
        data = await ref
            .read(apiClientProvider)
            .downloadAttachmentBytes(widget.attachment);
        await file.writeAsBytes(data, flush: true);
      }

      Map<String, List<List<String>>> sheets = const {};
      List<Uint8List> pdfPages = const [];

      if (widget.attachment.isExcel) {
        sheets = _decodeExcel(data);
      } else if (widget.attachment.isCsv) {
        sheets = {'CSV': _decodeCsv(String.fromCharCodes(data))};
      } else if (widget.attachment.isPdf) {
        final pages = <Uint8List>[];
        await for (final page in Printing.raster(data, dpi: 150)) {
          pages.add(await page.toPng());
        }
        pdfPages = pages;
      }

      if (!mounted) return;
      setState(() {
        _bytes = data;
        _cachedFile = file;
        _sheets = sheets;
        _pdfPageImages = pdfPages;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Gagal memuat preview file: $e';
        _loading = false;
      });
    }
  }

  Map<String, List<List<String>>> _decodeExcel(Uint8List bytes) {
    final workbook = xl.Excel.decodeBytes(bytes);
    final result = <String, List<List<String>>>{};
    for (final entry in workbook.tables.entries) {
      final rows = <List<String>>[];
      for (final row in entry.value.rows) {
        rows.add(
          row.map((cell) => cell?.value?.toString() ?? '').toList(),
        );
      }
      result[entry.key] = rows;
    }
    return result;
  }

  List<List<String>> _decodeCsv(String raw) {
    final rows = <List<String>>[];
    for (final line in raw.split(RegExp(r'\r?\n'))) {
      if (line.trim().isEmpty) continue;
      rows.add(line.split(',').map((e) => e.trim().replaceAll('"', '')).toList());
    }
    return rows;
  }

  Future<void> _downloadToDevice() async {
    final data = _bytes;
    if (data == null) return;
    try {
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Simpan ${widget.attachment.filename}',
        fileName: widget.attachment.filename,
        bytes: data,
      );
      if (!mounted) return;
      if (savedUri != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('File disimpan: ${widget.attachment.filename}'),
          ),
        );
      }
    } catch (_) {
      await _shareFile();
    }
  }

  Future<void> _shareFile() async {
    if (_cachedFile == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(_cachedFile!.path, mimeType: widget.attachment.mimetype)],
        text: widget.attachment.filename,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.attachment.filename,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_bytes != null)
            IconButton(
              tooltip: 'Unduh / Simpan ke HP',
              onPressed: _downloadToDevice,
              icon: const Icon(Icons.download_rounded),
            ),
          if (_cachedFile != null)
            IconButton(
              tooltip: 'Bagikan',
              onPressed: _shareFile,
              icon: const Icon(Icons.share_outlined),
            ),
        ],
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Memuat preview dokumen...'),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: PakarColors.rose, size: 42),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loadFile,
                child: const Text('Coba Lagi'),
              ),
            ],
          ),
        ),
      );
    }

    if (widget.attachment.isImage && _bytes != null) {
      return Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.memory(_bytes!),
        ),
      );
    }

    if (widget.attachment.isPdf && _pdfPageImages.isNotEmpty) {
      return ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _pdfPageImages.length,
        itemBuilder: (context, index) {
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Text(
                    'Halaman ${index + 1} / ${_pdfPageImages.length}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                InteractiveViewer(
                  minScale: 1.0,
                  maxScale: 4.0,
                  child: Container(
                    color: Colors.white,
                    child: Image.memory(_pdfPageImages[index], fit: BoxFit.contain),
                  ),
                ),
              ],
            ),
          );
        },
      );
    }

    if ((widget.attachment.isExcel || widget.attachment.isCsv) &&
        _sheets.isNotEmpty) {
      final sheetNames = _sheets.keys.toList();
      return DefaultTabController(
        length: sheetNames.length,
        child: Column(
          children: [
            if (sheetNames.length > 1)
              TabBar(
                isScrollable: true,
                tabs: [for (final s in sheetNames) Tab(text: s)],
              ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final name in sheetNames)
                    _ExcelSheetGrid(rows: _sheets[name] ?? const []),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.insert_drive_file_outlined, size: 54),
            const SizedBox(height: 12),
            Text(
              widget.attachment.filename,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Format ${widget.attachment.mimetype} siap dibagikan atau dibuka di aplikasi eksternal.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _shareFile,
              icon: const Icon(Icons.share_outlined),
              label: const Text('Buka / Bagikan File'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExcelSheetGrid extends StatelessWidget {
  const _ExcelSheetGrid({required this.rows});

  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Center(child: Text('Sheet kosong.'));
    }
    final maxCols = rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    if (maxCols == 0) {
      return const Center(child: Text('Sheet kosong.'));
    }
    final headers = List<String>.generate(
      maxCols,
      (i) => i < rows.first.length && rows.first[i].isNotEmpty
          ? rows.first[i]
          : 'Kolom ${i + 1}',
    );
    final dataRows = rows.length > 1 ? rows.sublist(1) : const <List<String>>[];

    return Scrollbar(
      child: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(12),
          child: DataTable(
            headingRowColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
            ),
            border: TableBorder.all(
              color: Theme.of(context).dividerColor,
              borderRadius: BorderRadius.circular(8),
            ),
            columns: [
              for (final h in headers)
                DataColumn(
                  label: Text(
                    h,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
            ],
            rows: [
              for (final r in dataRows.take(500))
                DataRow(
                  cells: [
                    for (var i = 0; i < maxCols; i++)
                      DataCell(
                        SelectableText(i < r.length ? r[i] : ''),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
