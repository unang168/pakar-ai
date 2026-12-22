import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/pakar_models.dart';
import '../../core/providers/app_providers.dart';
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
    this.roomId,
    this.onGitlabMrActionResult,
  });

  final String markdown;
  final List<PakarAttachment> attachments;
  final bool isUserBubble;
  final int? roomId;
  final void Function(
    PakarMessage userMsg,
    PakarMessage? agentMsg,
    PakarRoom room,
  )? onGitlabMrActionResult;

  @override
  Widget build(BuildContext context) {
    final segments = RichContentParser.parse(markdown);
    final imageAttachments = attachments.where((a) => a.isImage).toList();
    final fileAttachments = attachments.where((a) => !a.isImage).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < segments.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _buildSegment(context, segments[i]),
        ],
        if (imageAttachments.length >= 2) ...[
          if (segments.isNotEmpty) const SizedBox(height: 14),
          _AttachmentImageGrid(images: imageAttachments),
        ] else if (imageAttachments.length == 1) ...[
          if (segments.isNotEmpty) const SizedBox(height: 12),
          _AttachmentCard(attachment: imageAttachments.first),
        ],
        if (fileAttachments.isNotEmpty) ...[
          if (segments.isNotEmpty || imageAttachments.isNotEmpty)
            const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final att in fileAttachments) _AttachmentCard(attachment: att),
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
      UiChartSegment s => UiChartCard(segment: s),
      UiGallerySegment s => UiGalleryGrid(segment: s),
      UiGitlabMrSegment s => UiGitlabMrCard(
          segment: s,
          roomId: roomId,
          onActionCompleted: onGitlabMrActionResult,
        ),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseColor = isUserBubble
        ? (isDark ? Colors.white : PakarColors.lightTextPrimary)
        : Theme.of(context).colorScheme.onSurface;
    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: baseColor,
          fontSize: isUserBubble ? 14.8 : 15.2,
          height: 1.56,
        );

    final widgets = <Widget>[];
    for (final raw in lines) {
      final line = raw.trimRight();
      if (line.trim().isEmpty) {
        widgets.add(const SizedBox(height: 8));
        continue;
      }

      if (line.startsWith('### ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: SelectableText(
              line.substring(4),
              style: baseStyle?.copyWith(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        );
      } else if (line.startsWith('## ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: SelectableText(
              line.substring(3),
              style: baseStyle?.copyWith(
                fontSize: 18.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                height: 1.3,
              ),
            ),
          ),
        );
      } else if (line.startsWith('# ')) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 6),
            child: SelectableText(
              line.substring(2),
              style: baseStyle?.copyWith(
                fontSize: 20.5,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
                height: 1.25,
              ),
            ),
          ),
        );
      } else if (line.startsWith('> ')) {
        widgets.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              border: const Border(
                left: BorderSide(color: PakarColors.accent, width: 3),
              ),
              color: PakarColors.accent.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(10),
                bottomRight: Radius.circular(10),
              ),
            ),
            child: SelectableText.rich(
              _parseInline(line.substring(2), baseStyle, isDark),
            ),
          ),
        );
      } else if (RegExp(r'^\s*[-*•]\s+').hasMatch(line)) {
        final content = line.replaceFirst(RegExp(r'^\s*[-*•]\s+'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '•  ',
                  style: baseStyle?.copyWith(fontWeight: FontWeight.w700),
                ),
                Expanded(
                  child: SelectableText.rich(
                    _parseInline(content, baseStyle, isDark),
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (RegExp(r'^\s*\d+\.\s+').hasMatch(line)) {
        final match = RegExp(r'^(\s*\d+\.)\s+(.*)$').firstMatch(line)!;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 2, top: 3, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${match.group(1)!.trim()} ',
                  style: baseStyle?.copyWith(fontWeight: FontWeight.w700),
                ),
                Expanded(
                  child: SelectableText.rich(
                    _parseInline(match.group(2)!, baseStyle, isDark),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: SelectableText.rich(_parseInline(line, baseStyle, isDark)),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  TextSpan _parseInline(String input, TextStyle? base, bool isDark) {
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
              fontSize: (base.fontSize ?? 14.5) - 1.2,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : Colors.black.withValues(alpha: 0.06),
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
              color: PakarColors.chartBlue,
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
        color: const Color(0xFF111217),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PakarColors.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: const BoxDecoration(
              color: Color(0xFF1A1C24),
              borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  language.isEmpty ? 'code' : language,
                  style: const TextStyle(
                    color: PakarColors.darkTextSecondary,
                    fontSize: 11.5,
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
                      Icon(
                        Icons.copy_rounded,
                        size: 13,
                        color: PakarColors.darkTextSecondary,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Salin',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: PakarColors.darkTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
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

/// ChatGPT-style clean borderless table with smooth 2-way scroll (horizontal + vertical)
/// plus subtle Copy, Export Excel (.xlsx), and Full-Screen buttons.
class InteractiveTableCard extends StatelessWidget {
  const InteractiveTableCard({
    super.key,
    required this.headers,
    required this.rows,
  });

  final List<String> headers;
  final List<List<String>> rows;

  bool _isNumericCol(int colIdx) {
    if (rows.isEmpty) return false;
    var numericCount = 0;
    for (final r in rows) {
      if (colIdx >= r.length) continue;
      final v = r[colIdx].trim();
      if (v.isEmpty || v == '-' || v == '—') continue;
      if (RegExp(r'^(Rp\s*)?[\d.,]+(\s*(jt|juta|M|%|km|kWh|PS|Nm|mm|m))?$', caseSensitive: false)
          .hasMatch(v)) {
        numericCount++;
      }
    }
    return numericCount >= (rows.length / 2).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hairline = isDark
        ? Colors.white.withValues(alpha: 0.11)
        : Colors.black.withValues(alpha: 0.09);
    final numericCols = [
      for (var c = 0; c < headers.length; c++) _isNumericCol(c),
    ];

    final tableWidget = DataTable(
      columnSpacing: 22,
      horizontalMargin: 4,
      headingRowHeight: 42,
      dataRowMinHeight: 42,
      dataRowMaxHeight: 74,
      dividerThickness: 0.65,
      border: TableBorder(
        horizontalInside: BorderSide(color: hairline, width: 0.7),
        bottom: BorderSide(color: hairline, width: 0.7),
      ),
      columns: [
        for (var c = 0; c < headers.length; c++)
          DataColumn(
            numeric: numericCols[c],
            label: Text(
              headers[c],
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
                color: isDark
                    ? PakarColors.darkTextPrimary
                    : PakarColors.lightTextPrimary,
              ),
            ),
          ),
      ],
      rows: [
        for (final r in rows)
          DataRow(
            cells: [
              for (var c = 0; c < headers.length; c++)
                DataCell(
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 220),
                    child: Text(
                      c < r.length ? r[c] : '',
                      textAlign:
                          numericCols[c] ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontWeight: c == 0 ? FontWeight.w500 : FontWeight.w400,
                        color: isDark
                            ? PakarColors.darkTextPrimary.withValues(alpha: 0.92)
                            : PakarColors.lightTextPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Tabel • ${rows.length} baris',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? PakarColors.darkTextSecondary
                    : PakarColors.lightTextSecondary,
              ),
            ),
            const Spacer(),
            _TableMiniAction(
              icon: Icons.copy_rounded,
              tooltip: 'Salin Tabel',
              onTap: () {
                Clipboard.setData(
                  ClipboardData(
                    text: TableExporter.buildTsvString(
                      headers: headers,
                      rows: rows,
                    ),
                  ),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Tabel disalin (siap tempel ke Excel/Sheets).'),
                  ),
                );
              },
            ),
            _TableMiniAction(
              icon: Icons.grid_on_rounded,
              color: PakarColors.emerald,
              tooltip: 'Export Excel (.xlsx)',
              onTap: () =>
                  TableExporter.shareExcel(headers: headers, rows: rows),
            ),
            _TableMiniAction(
              icon: Icons.open_in_full_rounded,
              tooltip: 'Layar Penuh',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        _FullScreenTablePage(headers: headers, rows: rows),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 2),
        // 2-way scrollable container (horizontal + vertical when tall)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: Scrollbar(
            thumbVisibility: rows.length > 7,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: tableWidget,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TableMiniAction extends StatelessWidget {
  const _TableMiniAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(),
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(
        icon,
        size: 16,
        color: color ??
            (Theme.of(context).brightness == Brightness.dark
                ? PakarColors.darkTextSecondary
                : PakarColors.lightTextSecondary),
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
            onPressed: () =>
                TableExporter.shareExcel(headers: headers, rows: rows),
            icon: const Icon(Icons.grid_on_rounded, color: PakarColors.emerald),
          ),
          IconButton(
            tooltip: 'Export CSV',
            onPressed: () =>
                TableExporter.shareCsv(headers: headers, rows: rows),
            icon: const Icon(Icons.description_outlined),
          ),
        ],
      ),
      body: Scrollbar(
        child: SingleChildScrollView(
          scrollDirection: Axis.vertical,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            child: DataTable(
              headingRowColor: WidgetStatePropertyAll(
                PakarColors.accent.withValues(alpha: 0.14),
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

/// ChatGPT-style Horizontal Bar Comparison Chart Card (`ui-chart`)
class UiChartCard extends StatelessWidget {
  const UiChartCard({super.key, required this.segment});

  final UiChartSegment segment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkSurface : PakarColors.lightSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? PakarColors.darkBorder : PakarColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var sIdx = 0; sIdx < segment.sections.length; sIdx++) ...[
            if (sIdx > 0) ...[
              const SizedBox(height: 18),
              Divider(
                height: 1,
                color: isDark ? PakarColors.darkBorder : PakarColors.lightBorder,
              ),
              const SizedBox(height: 18),
            ],
            _buildSection(context, segment.sections[sIdx], isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildSection(BuildContext context, ChartSection sec, bool isDark) {
    final maxVal = sec.maxValue ??
        sec.items.fold<double>(
          0.0,
          (m, item) => item.value > m ? item.value : m,
        );
    final safeMax = maxVal <= 0 ? 1.0 : maxVal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (sec.title.isNotEmpty)
          Text(
            sec.title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        if (sec.subtitle.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            sec.subtitle,
            style: TextStyle(
              fontSize: 12.5,
              color: isDark
                  ? PakarColors.darkTextSecondary
                  : PakarColors.lightTextSecondary,
            ),
          ),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < sec.items.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _buildBarRow(sec.items[i], safeMax, isDark),
        ],
      ],
    );
  }

  Widget _buildBarRow(ChartBarItem item, double maxVal, bool isDark) {
    final ratio = (item.value / maxVal).clamp(0.04, 1.0);
    final barColor = item.highlight
        ? PakarColors.chartGreen
        : PakarColors.chartBlue;
    final trackColor = isDark
        ? const Color(0xFF25252E)
        : const Color(0xFFE5E9F0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark
                      ? PakarColors.darkTextPrimary.withValues(alpha: 0.82)
                      : PakarColors.lightTextPrimary.withValues(alpha: 0.85),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              item.display,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        LayoutBuilder(
          builder: (ctx, constraints) {
            return Container(
              height: 14,
              decoration: BoxDecoration(
                color: trackColor,
                borderRadius: BorderRadius.circular(7),
              ),
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                width: constraints.maxWidth * ratio,
                height: 14,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// ChatGPT-style 2x2 Image & Visual Card Grid (`ui-gallery` / `ui-cards`)
class UiGalleryGrid extends StatelessWidget {
  const UiGalleryGrid({super.key, required this.segment});

  final UiGallerySegment segment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (segment.title.isNotEmpty) ...[
          Text(
            segment.title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
        ],
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: segment.items.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 14,
            childAspectRatio: 0.86,
          ),
          itemBuilder: (ctx, idx) {
            final item = segment.items[idx];
            return InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: item.imageUrl.isNotEmpty
                  ? () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _NetworkImageLightbox(
                            title: item.title,
                            imageUrl: item.imageUrl,
                          ),
                        ),
                      );
                    }
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 10,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (item.imageUrl.isNotEmpty)
                            Image.network(
                              item.imageUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _GalleryPlaceholder(index: idx),
                            )
                          else
                            _GalleryPlaceholder(index: idx),
                          if (item.badge.isNotEmpty)
                            Positioned(
                              right: 6,
                              top: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.badge,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.2,
                        height: 1.3,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _GalleryPlaceholder extends StatelessWidget {
  const _GalleryPlaceholder({required this.index});
  final int index;

  @override
  Widget build(BuildContext context) {
    const palettes = [
      [Color(0xFF1E3A5F), Color(0xFF0E7490)],
      [Color(0xFF14532D), Color(0xFF0D9488)],
      [Color(0xFF312E81), Color(0xFF4F46E5)],
      [Color(0xFF3F3F46), Color(0xFF18181B)],
    ];
    final colors = palettes[index % palettes.length];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: const Center(
        child: Icon(Icons.insights_rounded, color: Colors.white54, size: 30),
      ),
    );
  }
}

class _NetworkImageLightbox extends StatelessWidget {
  const _NetworkImageLightbox({required this.title, required this.imageUrl});
  final String title;
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.5,
          child: Image.network(imageUrl),
        ),
      ),
    );
  }
}

/// Auto 2x2 rounded card grid when 2+ image attachments are returned on a message
class _AttachmentImageGrid extends ConsumerWidget {
  const _AttachmentImageGrid({required this.images});
  final List<PakarAttachment> images;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: images.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 12,
        childAspectRatio: 1.05,
      ),
      itemBuilder: (ctx, idx) {
        final att = images[idx];
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FilePreviewScreen(attachment: att),
              ),
            );
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: FutureBuilder<Uint8List>(
                    future:
                        ref.read(apiClientProvider).downloadAttachmentBytes(att),
                    builder: (_, snap) {
                      if (snap.hasData) {
                        return Image.memory(
                          snap.data!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                        );
                      }
                      return Container(
                        color: PakarColors.darkCard,
                        child: const Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                att.filename,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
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
        color: isDark ? PakarColors.darkSurface : PakarColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? PakarColors.darkBorder : PakarColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (segment.title.isNotEmpty) ...[
            Text(
              segment.title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
            ),
            const Divider(height: 16),
          ],
          for (var i = 0; i < segment.items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 14,
                color: Theme.of(context).dividerColor.withValues(alpha: 0.55),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Text(
                    segment.items[i].label,
                    style: TextStyle(
                      fontSize: 13,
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
                              fontSize: 13.5,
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkSurface : PakarColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? PakarColors.darkBorder : PakarColors.lightBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (segment.title.isNotEmpty) ...[
            Text(
              segment.title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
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
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (col.title.isNotEmpty) ...[
            Text(
              col.title,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: PakarColors.chartBlue,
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
                        fontSize: 11.5,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                  Text(
                    item.value,
                    style: const TextStyle(
                      fontSize: 13,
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
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in segment.items)
              Container(
                constraints: const BoxConstraints(minWidth: 140, maxWidth: 210),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark ? PakarColors.darkSurface : Colors.white,
                  borderRadius: BorderRadius.circular(16),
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
                        fontSize: 12,
                        color: isDark
                            ? PakarColors.darkTextSecondary
                            : PakarColors.lightTextSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.value,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (item.delta != null && item.delta!.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              _statusColor(item.status).withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          item.delta!,
                          style: TextStyle(
                            fontSize: 11.5,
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
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 19),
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
                      fontSize: 13.5,
                      color: color,
                    ),
                  ),
                Text(
                  segment.message,
                  style: const TextStyle(fontSize: 13.5, height: 1.4),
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
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FilePreviewScreen(attachment: attachment),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(width: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 210),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.filename,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    '$label${attachment.fileSize > 0 ? " • ${_formatSize(attachment.fileSize)}" : ""} • Preview & Unduh',
                    style: TextStyle(fontSize: 11, color: color),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.download_for_offline_outlined, color: color, size: 18),
          ],
        ),
      ),
    );
  }
}

/// Interactive GitLab Merge Request card rendered inside Grup QA Implementor.
/// Displays Approve & Merge / Post Comment actions exclusively for Manager MIS.
class UiGitlabMrCard extends ConsumerStatefulWidget {
  const UiGitlabMrCard({
    super.key,
    required this.segment,
    this.roomId,
    this.onActionCompleted,
    this.canApproveOverride,
  });

  final UiGitlabMrSegment segment;
  final int? roomId;
  final void Function(
    PakarMessage userMsg,
    PakarMessage? agentMsg,
    PakarRoom room,
  )? onActionCompleted;
  final bool? canApproveOverride;

  @override
  ConsumerState<UiGitlabMrCard> createState() => _UiGitlabMrCardState();
}

class _UiGitlabMrCardState extends ConsumerState<UiGitlabMrCard> {
  bool _submitting = false;

  Future<void> _openGitlabUrl() async {
    final uri = Uri.tryParse(widget.segment.webUrl.trim());
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _confirmAndRunAction(String action) async {
    final roomId = widget.roomId;
    if (roomId == null || _submitting) return;
    final seg = widget.segment;

    var acceptHighRisk = false;
    var whenPipelineSucceeds = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final canConfirm =
                action != 'merge' || !seg.isHighRisk || acceptHighRisk;
            return AlertDialog(
              title: Text(
                action == 'merge'
                    ? 'Setujui & Merge MR !${seg.iid}?'
                    : 'Post Komentar QA ke MR !${seg.iid}?',
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    seg.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Branch: ${seg.sourceBranch} → ${seg.targetBranch}\nAuthor: ${seg.author}',
                    style: const TextStyle(fontSize: 12.5),
                  ),
                  if (action == 'merge' && seg.isHighRisk) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PakarColors.rose.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: PakarColors.rose.withValues(alpha: 0.4),
                        ),
                      ),
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: acceptHighRisk,
                        onChanged: (v) =>
                            setDialogState(() => acceptHighRisk = v == true),
                        title: const Text(
                          'MR ini berisiko TINGGI. Saya (Manager MIS) tetap menyetujui merge.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PakarColors.rose,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (action == 'merge') ...[
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Merge saat pipeline sukses',
                        style: TextStyle(fontSize: 12.5),
                      ),
                      value: whenPipelineSucceeds,
                      onChanged: (v) =>
                          setDialogState(() => whenPipelineSucceeds = v),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Batal'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: action == 'merge'
                        ? (seg.isHighRisk
                            ? PakarColors.amber
                            : PakarColors.emerald)
                        : PakarColors.accent,
                    foregroundColor: action == 'merge' && seg.isHighRisk
                        ? Colors.black
                        : Colors.white,
                  ),
                  onPressed: canConfirm ? () => Navigator.pop(ctx, true) : null,
                  child: Text(
                    action == 'merge' ? 'Setujui & Merge' : 'Post Komentar',
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() => _submitting = true);
    try {
      final res = await ref.read(apiClientProvider).executeGitlabMrAction(
            roomId: roomId,
            mrIid: seg.iid,
            action: action,
            acceptHighRisk: acceptHighRisk,
            whenPipelineSucceeds: whenPipelineSucceeds,
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      widget.onActionCompleted?.call(res.message, res.agentMessage, res.room);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            action == 'merge'
                ? 'Persetujuan merge MR !${seg.iid} dikirim ke QA Implementor.'
                : 'Permintaan post komentar MR !${seg.iid} dikirim.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final seg = widget.segment;
    final user = ref.watch(authProvider).user;
    final canApprove =
        widget.canApproveOverride ?? (user?.canApproveGitlabMerge ?? false);

    final (Color riskColor, String riskText) = switch (seg.riskLevel.toLowerCase()) {
      'tinggi' || 'high' => (PakarColors.rose, 'RISIKO TINGGI'),
      'sedang' || 'medium' => (PakarColors.amber, 'RISIKO SEDANG'),
      'rendah' || 'low' => (PakarColors.emerald, 'RISIKO RENDAH'),
      _ => (PakarColors.chartBlue, 'INFO'),
    };
    final subtle = isDark
        ? PakarColors.darkTextSecondary
        : PakarColors.lightTextSecondary;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? PakarColors.darkSurface : PakarColors.lightSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: riskColor.withValues(alpha: isDark ? 0.35 : 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: PakarColors.violet.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'MR !${seg.iid}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: PakarColors.violet,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  riskText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: riskColor,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const Spacer(),
              if (seg.webUrl.isNotEmpty)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: _openGitlabUrl,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 14,
                          color: PakarColors.chartBlue,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'GitLab',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PakarColors.chartBlue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            seg.title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _MrMetaChip(
                icon: Icons.merge_type_rounded,
                text: '${seg.sourceBranch} → ${seg.targetBranch}',
                color: PakarColors.chartBlue,
              ),
              _MrMetaChip(
                icon: Icons.person_outline_rounded,
                text: seg.author,
                color: subtle,
              ),
              if (seg.filesChanged > 0)
                _MrMetaChip(
                  icon: Icons.description_outlined,
                  text: '${seg.filesChanged} file',
                  color: subtle,
                ),
              for (final mod in seg.modules.take(4))
                _MrMetaChip(
                  icon: Icons.extension_outlined,
                  text: mod,
                  color: PakarColors.emerald,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: Theme.of(context).dividerColor),
          const SizedBox(height: 10),
          if (canApprove && widget.roomId != null)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed:
                        _submitting ? null : () => _confirmAndRunAction('comment'),
                    icon: const Icon(Icons.comment_outlined, size: 16),
                    label: const Text('Komentar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: seg.isHighRisk
                          ? PakarColors.amber
                          : PakarColors.emerald,
                      foregroundColor:
                          seg.isHighRisk ? Colors.black : Colors.white,
                    ),
                    onPressed:
                        _submitting ? null : () => _confirmAndRunAction('merge'),
                    icon: _submitting
                        ? const SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline_rounded, size: 17),
                    label: Text(
                      seg.isHighRisk
                          ? 'Setujui Merge (Risiko Tinggi)'
                          : 'Setujui & Merge',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(Icons.lock_outline_rounded, size: 14, color: subtle),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Persetujuan merge MR GitLab khusus Manager MIS (Management Information System).',
                    style: TextStyle(fontSize: 11.5, color: subtle),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _MrMetaChip extends StatelessWidget {
  const _MrMetaChip({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
