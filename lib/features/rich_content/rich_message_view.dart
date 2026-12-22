import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/models/pakar_models.dart';
import '../../core/theme/pakar_theme.dart';
import 'file_preview_screen.dart';
import 'rich_content_parser.dart';
import 'table_exporter.dart';

class RichMessageView extends StatelessWidget {
  const RichMessageView({
    super.key,
    required this.markdown,
    this.attachments = const [],
    this.isUserBubble = false,
  });

  final String markdown;
  final List<PakarAttachment> attachments;
  final bool isUserBubble;

  @override
  Widget build(BuildContext context) {
    final segments = RichContentParser.parse(markdown);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _buildSegment(context, segments[i]),
        ],
        if (attachments.isNotEmpty) ...[
          if (segments.isNotEmpty) const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final att in attachments) _AttachmentCard(attachment: att),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSegment(BuildContext context, RichSegment segment) {
    return switch (segment) {
      MarkdownTextSegment s => _MarkdownProse(
          text: s.text,
          isUserBubble: isUserBubble,
        ),
      CodeBlockSegment s => _CodeBlockCard(language: s.language, code: s.code),
      TableSegment s => InteractiveTableCard(headers: s.headers, rows: s.rows),
      UiKvSegment s => UiKvCard(segment: s),
      UiColumnsSegment s => UiColumnsCard(segment: s),
      UiKpiSegment s => UiKpiGrid(segment: s),
      UiAlertSegment s => UiAlertBanner(segment: s),
    };
  }
}

class _MarkdownProse extends StatelessWidget {
  const _MarkdownProse({required this.text, required this.isUserBubble});

  final String text;
  final bool isUserBubble;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final baseColor = isUserBubble
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    final baseStyle = Theme.of(context)
        .textTheme
        .bodyMedium
        ?.copyWith(color: baseColor, height: 1.48);

    final widgets = <Widget>[];
    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      if (line.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: SelectableText(
              line.substring(4),
              style: baseStyle?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 3),
            child: SelectableText(
              line.substring(3),
              style: baseStyle?.copyWith(fontSize: 16.5, fontWeight: FontWeight.w800),
            ),
          ),
        );
      } else if (line.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: SelectableText(
              line.substring(2),
              style: baseStyle?.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
        );
      } else if (line.startsWith('> ')) {
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              border: const Border(
                left: BorderSide(color: PakarColors.accent, width: 3),
              ),
              color: PakarColors.accent.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
            ),
            child: SelectableText.rich(
              _parseInline(line.substring(2), baseStyle),
            ),
          ),
        );
      } else if (RegExp(r'^\s*[-*•]\s+').hasMatch(line)) {
        final content = line.replaceFirst(RegExp(r'^\s*[-*•]\s+'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: baseStyle?.copyWith(fontWeight: FontWeight.w700)),
                Expanded(
                  child: SelectableText.rich(_parseInline(content, baseStyle)),
                ),
              ],
            ),
          ),
        );
      } else if (RegExp(r'^\s*\d+\.\s+').hasMatch(line)) {
        final match = RegExp(r'^(\s*\d+\.)\s+(.*)$').firstMatch(line)!;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${match.group(1)!.trim()} ',
                  style: baseStyle?.copyWith(fontWeight: FontWeight.w700),
                ),
                Expanded(
                  child: SelectableText.rich(
                    _parseInline(match.group(2)!, baseStyle),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: SelectableText.rich(_parseInline(line, baseStyle)),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  TextSpan _parseInline(String input, TextStyle? base) {
    final tokenRegex = RegExp(
      r'(\*\*[^*]+\*\*|`[^`]+`|\*[^*]+\*|_[^_]+_|@[A-Za-z0-9_.\-]+)',
    );
    final spans = <InlineSpan>[];
    var pos = 0;

    for (final m in tokenRegex.allMatches(input)) {
      if (m.start > pos) {
        spans.add(TextSpan(text: input.substring(pos, m.start), style: base));
      }
      final tok = m.group(0)!;
      if (tok.startsWith('**') && tok.endsWith('**')) {
        spans.add(
          TextSpan(
            text: tok.substring(2, tok.length - 2),
            style: base?.copyWith(fontWeight: FontWeight.w700),
          ),
        );
      } else if (tok.startsWith('`') && tok.endsWith('`')) {
        spans.add(
          TextSpan(
            text: tok.substring(1, tok.length - 1),
            style: base?.copyWith(
              fontFamily: 'monospace',
              fontSize: (base.fontSize ?? 14) - 1,
              backgroundColor: Colors.black26,
            ),
          ),
        );
      } else if ((tok.startsWith('*') && tok.endsWith('*')) ||
          (tok.startsWith('_') && tok.endsWith('_'))) {
        spans.add(
          TextSpan(
            text: tok.substring(1, tok.length - 1),
            style: base?.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (tok.startsWith('@')) {
        spans.add(
          TextSpan(
            text: tok,
            style: base?.copyWith(
              color: isUserBubble ? Colors.amberAccent : PakarColors.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      }
      pos = m.end;
    }

    if (pos < input.length) {
      spans.add(TextSpan(text: input.substring(pos), style: base));
    }
    return TextSpan(children: spans);
  }
}

class _CodeBlockCard extends StatelessWidget {
  const _CodeBlockCard({required this.language, required this.code});

  final String language;
  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF101116),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PakarColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1C24),
              borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  language.isEmpty ? 'code' : language,
                  style: const TextStyle(
                    color: PakarColors.darkTextSecondary,
                    fontSize: 11,
                    fontFamily: 'monospace',
                  ),
                ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Kode disalin ke clipboard.'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.copy_rounded, size: 13, color: PakarColors.darkTextSecondary),
                      SizedBox(width: 4),
                      Text(
                        'Salin',
                        style: TextStyle(fontSize: 11, color: PakarColors.darkTextSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                color: Color(0xFFE5E7EB),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class InteractiveTableCard extends StatelessWidget {
  const InteractiveTableCard({
    super.key,
    required this.headers,
    required this.rows,
  });

  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkBg : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isDark ? PakarColors.darkCard : PakarColors.lightCard,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              children: [
                const Icon(Icons.table_chart_outlined, size: 15, color: PakarColors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Tabel (${rows.length} baris × ${headers.length} kolom)',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Salin Tabel',
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(
                        text: TableExporter.buildTsvString(
                          headers: headers,
                          rows: rows,
                        ),
                      ),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tabel disalin (siap tempel ke Excel/Sheets).')),
                    );
                  },
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Export ke Excel (.xlsx)',
                  icon: const Icon(Icons.grid_on_rounded, size: 16, color: PakarColors.emerald),
                  onPressed: () => TableExporter.shareExcel(
                    headers: headers,
                    rows: rows,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Layar Penuh',
                  icon: const Icon(Icons.open_in_full_rounded, size: 16),
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _FullScreenTablePage(
                          headers: headers,
                          rows: rows,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 18,
              horizontalMargin: 12,
              headingRowHeight: 38,
              dataRowMinHeight: 34,
              dataRowMaxHeight: 54,
              headingRowColor: WidgetStatePropertyAll(
                PakarColors.accent.withValues(alpha: 0.1),
              ),
              columns: [
                for (final h in headers)
                  DataColumn(
                    label: Text(
                      h,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    cells: [
                      for (var i = 0; i < headers.length; i++)
                        DataCell(
                          Text(
                            i < r.length ? r[i] : '',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FullScreenTablePage extends StatelessWidget {
  const _FullScreenTablePage({required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Tabel (${rows.length} baris)'),
        actions: [
          IconButton(
            tooltip: 'Export Excel (.xlsx)',
            onPressed: () => TableExporter.shareExcel(headers: headers, rows: rows),
            icon: const Icon(Icons.grid_on_rounded, color: PakarColors.emerald),
          ),
          IconButton(
            tooltip: 'Export CSV',
            onPressed: () => TableExporter.shareCsv(headers: headers, rows: rows),
            icon: const Icon(Icons.description_outlined),
          ),
        ],
      ),
      body: Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: DataTable(
              border: TableBorder.all(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(8),
              ),
              headingRowColor: WidgetStatePropertyAll(
                PakarColors.accent.withValues(alpha: 0.14),
              ),
              columns: [
                for (final h in headers)
                  DataColumn(
                    label: Text(h, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
              ],
              rows: [
                for (final r in rows)
                  DataRow(
                    cells: [
                      for (var i = 0; i < headers.length; i++)
                        DataCell(SelectableText(i < r.length ? r[i] : '')),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Grouping Kiri-Kanan (Key-Value Card)
class UiKvCard extends StatelessWidget {
  const UiKvCard({super.key, required this.segment});

  final UiKvSegment segment;

  Color _badgeColor(String? badge) {
    return switch (badge?.toLowerCase()) {
      'good' || 'success' || 'ok' => PakarColors.emerald,
      'warn' || 'warning' => PakarColors.amber,
      'bad' || 'error' || 'danger' => PakarColors.rose,
      _ => PakarColors.accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkBg : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (segment.title.isNotEmpty) ...[
            Text(
              segment.title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const Divider(height: 16),
          ],
          for (var i = 0; i < segment.items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 14,
                color: Theme.of(context).dividerColor.withValues(alpha: 0.6),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    segment.items[i].label,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark
                          ? PakarColors.darkTextSecondary
                          : PakarColors.lightTextSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 6,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: segment.items[i].badge != null
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _badgeColor(segment.items[i].badge)
                                  .withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              segment.items[i].value,
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: _badgeColor(segment.items[i].badge),
                              ),
                            ),
                          )
                        : SelectableText(
                            segment.items[i].value,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: segment.items[i].highlight
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: segment.items[i].highlight
                                  ? PakarColors.accent
                                  : null,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Layout 2 Kolom Kiri-Kanan (Perbandingan)
class UiColumnsCard extends StatelessWidget {
  const UiColumnsCard({super.key, required this.segment});

  final UiColumnsSegment segment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkBg : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (segment.title.isNotEmpty) ...[
            Text(
              segment.title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 10),
          ],
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _ColumnBox(col: segment.left)),
                const SizedBox(width: 8),
                Expanded(child: _ColumnBox(col: segment.right)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ColumnBox extends StatelessWidget {
  const _ColumnBox({required this.col});
  final UiColumnData col;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkCard : PakarColors.lightCard,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (col.title.isNotEmpty) ...[
            Text(
              col.title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: PakarColors.accent,
              ),
            ),
            const SizedBox(height: 6),
          ],
          for (final item in col.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.label.isNotEmpty)
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                  Text(
                    item.value,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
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

/// Grid Kartu Metrik KPI
class UiKpiGrid extends StatelessWidget {
  const UiKpiGrid({super.key, required this.segment});
  final UiKpiSegment segment;

  Color _statusColor(String status) {
    return switch (status) {
      'good' || 'success' => PakarColors.emerald,
      'warn' || 'warning' => PakarColors.amber,
      'bad' || 'error' || 'danger' => PakarColors.rose,
      _ => PakarColors.accent,
    };
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (segment.title.isNotEmpty) ...[
          Text(
            segment.title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in segment.items)
              Container(
                constraints: const BoxConstraints(minWidth: 130, maxWidth: 200),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? PakarColors.darkBg : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: _statusColor(item.status).withValues(alpha: 0.35),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.value,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (item.delta != null && item.delta!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor(item.status).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.delta!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _statusColor(item.status),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class UiAlertBanner extends StatelessWidget {
  const UiAlertBanner({super.key, required this.segment});
  final UiAlertSegment segment;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (segment.level) {
      'success' => (PakarColors.emerald, Icons.check_circle_outline),
      'warning' || 'warn' => (PakarColors.amber, Icons.warning_amber_rounded),
      'error' || 'danger' => (PakarColors.rose, Icons.error_outline),
      _ => (PakarColors.accent, Icons.info_outline),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (segment.title.isNotEmpty)
                  Text(
                    segment.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: color,
                    ),
                  ),
                Text(
                  segment.message,
                  style: const TextStyle(fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentCard extends StatelessWidget {
  const _AttachmentCard({required this.attachment});
  final PakarAttachment attachment;

  String _formatSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon, String label) = attachment.isPdf
        ? (PakarColors.rose, Icons.picture_as_pdf_rounded, 'PDF')
        : attachment.isExcel
            ? (PakarColors.emerald, Icons.table_view_rounded, 'EXCEL')
            : attachment.isCsv
                ? (Colors.teal, Icons.grid_on_rounded, 'CSV')
                : attachment.isImage
                    ? (PakarColors.violet, Icons.image_outlined, 'GAMBAR')
                    : (PakarColors.accent, Icons.attach_file_rounded, 'FILE');

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FilePreviewScreen(attachment: attachment),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                  Text(
                    '$label${attachment.fileSize > 0 ? " • ${_formatSize(attachment.fileSize)}" : ""} • Ketuk Preview',
                    style: TextStyle(fontSize: 10.5, color: color),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
