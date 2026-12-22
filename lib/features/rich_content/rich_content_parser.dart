import 'dart:convert';

sealed class RichSegment {
  const RichSegment();
}

class MarkdownTextSegment extends RichSegment {
  const MarkdownTextSegment(this.text);
  final String text;
}

class CodeBlockSegment extends RichSegment {
  const CodeBlockSegment({required this.language, required this.code});
  final String language;
  final String code;
}

class TableSegment extends RichSegment {
  const TableSegment({required this.headers, required this.rows});
  final List<String> headers;
  final List<List<String>> rows;
}

class KvItem {
  const KvItem({
    required this.label,
    required this.value,
    this.badge,
    this.highlight = false,
  });

  final String label;
  final String value;
  final String? badge;
  final bool highlight;
}

class UiKvSegment extends RichSegment {
  const UiKvSegment({this.title = '', required this.items});
  final String title;
  final List<KvItem> items;
}

class UiColumnData {
  const UiColumnData({required this.title, required this.items});
  final String title;
  final List<KvItem> items;
}

class UiColumnsSegment extends RichSegment {
  const UiColumnsSegment({
    this.title = '',
    required this.left,
    required this.right,
  });
  final String title;
  final UiColumnData left;
  final UiColumnData right;
}

class KpiItem {
  const KpiItem({
    required this.title,
    required this.value,
    this.delta,
    this.status = 'neutral',
    this.subtitle,
  });

  final String title;
  final String value;
  final String? delta;
  final String status;
  final String? subtitle;
}

class UiKpiSegment extends RichSegment {
  const UiKpiSegment({this.title = '', required this.items});
  final String title;
  final List<KpiItem> items;
}

class UiAlertSegment extends RichSegment {
  const UiAlertSegment({
    this.level = 'info',
    this.title = '',
    required this.message,
  });
  final String level;
  final String title;
  final String message;
}

class ChartBarItem {
  const ChartBarItem({
    required this.label,
    required this.value,
    required this.display,
    this.highlight = false,
    this.colorHex,
  });

  final String label;
  final double value;
  final String display;
  final bool highlight;
  final String? colorHex;
}

class ChartSection {
  const ChartSection({
    this.title = '',
    this.subtitle = '',
    required this.items,
    this.maxValue,
  });

  final String title;
  final String subtitle;
  final List<ChartBarItem> items;
  final double? maxValue;
}

class UiChartSegment extends RichSegment {
  const UiChartSegment({required this.sections});
  final List<ChartSection> sections;
}

class GalleryCardItem {
  const GalleryCardItem({
    required this.title,
    this.subtitle = '',
    this.imageUrl = '',
    this.badge = '',
  });

  final String title;
  final String subtitle;
  final String imageUrl;
  final String badge;
}

class UiGallerySegment extends RichSegment {
  const UiGallerySegment({this.title = '', required this.items});
  final String title;
  final List<GalleryCardItem> items;
}

class UiGitlabMrSegment extends RichSegment {
  const UiGitlabMrSegment({
    required this.iid,
    required this.title,
    this.author = '-',
    this.sourceBranch = '-',
    this.targetBranch = 'development',
    this.riskLevel = 'info',
    this.filesChanged = 0,
    this.modules = const [],
    this.webUrl = '',
    this.actionLabel = 'Notifikasi MR GitLab',
    this.findingsCount = 0,
  });

  final int iid;
  final String title;
  final String author;
  final String sourceBranch;
  final String targetBranch;
  final String riskLevel; // info | rendah | sedang | tinggi
  final int filesChanged;
  final List<String> modules;
  final String webUrl;
  final String actionLabel;
  final int findingsCount;

  bool get isHighRisk {
    final r = riskLevel.toLowerCase();
    return r == 'tinggi' || r == 'high';
  }
}

class RichContentParser {
  static final RegExp _fencedRegex = RegExp(
    r'```([A-Za-z0-9_\-]*)\s*\n([\s\S]*?)```',
    multiLine: true,
  );

  static final RegExp _tableDividerRegex = RegExp(
    r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)+\|?\s*$',
  );

  static List<RichSegment> parse(String markdown) {
    if (markdown.trim().isEmpty) return const [];
    final segments = <RichSegment>[];
    var cursor = 0;

    for (final match in _fencedRegex.allMatches(markdown)) {
      if (match.start > cursor) {
        _extractTextAndTables(markdown.substring(cursor, match.start), segments);
      }
      final lang = (match.group(1) ?? '').trim().toLowerCase();
      final body = (match.group(2) ?? '').trim();

      if (lang == 'ui-kv') {
        segments.add(_parseKv(body));
      } else if (lang == 'ui-columns') {
        segments.add(_parseColumns(body));
      } else if (lang == 'ui-kpi') {
        segments.add(_parseKpi(body));
      } else if (lang == 'ui-alert') {
        segments.add(_parseAlert(body));
      } else if (lang == 'ui-chart') {
        final chart = _parseChart(body);
        if (chart != null) segments.add(chart);
      } else if (lang == 'ui-gallery' || lang == 'ui-cards') {
        final gallery = _parseGallery(body);
        if (gallery != null) segments.add(gallery);
      } else if (lang == 'ui-gitlab-mr') {
        final mr = _parseGitlabMr(body);
        if (mr != null) segments.add(mr);
      } else if (lang != 'pakar-file' && lang != 'pakar-cron') {
        segments.add(CodeBlockSegment(language: lang, code: body));
      }
      cursor = match.end;
    }

    if (cursor < markdown.length) {
      _extractTextAndTables(markdown.substring(cursor), segments);
    }

    return segments;
  }

  static void _extractTextAndTables(String chunk, List<RichSegment> out) {
    final lines = chunk.split('\n');
    final textBuffer = <String>[];
    var i = 0;

    void flushText() {
      final joined = textBuffer.join('\n').trim();
      if (joined.isNotEmpty) {
        out.add(MarkdownTextSegment(joined));
      }
      textBuffer.clear();
    }

    while (i < lines.length) {
      // Case 1: Standard GFM Markdown table with | --- | --- | divider
      if (i + 1 < lines.length &&
          lines[i].contains('|') &&
          _tableDividerRegex.hasMatch(lines[i + 1])) {
        flushText();
        final headers = _splitTableRow(lines[i]);
        i += 2;
        final rows = <List<String>>[];
        while (i < lines.length &&
            lines[i].trim().isNotEmpty &&
            lines[i].contains('|')) {
          rows.add(_normalizeRow(_splitTableRow(lines[i]), headers.length));
          i++;
        }
        if (headers.isNotEmpty) {
          out.add(TableSegment(headers: headers, rows: rows));
        }
        continue;
      }

      // Case 2: Dividerless pipe table emitted by Hermes (e.g. "No. | Task | Deadline\n1 | ... | ...")
      final dividerless = _tryParseDividerlessPipeTable(lines, i);
      if (dividerless != null) {
        flushText();
        out.add(dividerless.segment);
        i = dividerless.nextIndex;
        continue;
      }

      textBuffer.add(lines[i]);
      i++;
    }
    flushText();
  }

  /// Detects Hermes-style pipe tables without a `|---|---|` separator row
  /// (including wrapped continuation lines inside the last cell).
  static ({TableSegment segment, int nextIndex})? _tryParseDividerlessPipeTable(
    List<String> lines,
    int startIdx,
  ) {
    final firstLine = lines[startIdx].trim();
    if (!_looksLikePipeRow(firstLine)) return null;

    final headerCells = _splitTableRow(firstLine);
    if (headerCells.length < 2) return null;

    final rows = <List<String>>[];
    var idx = startIdx + 1;
    var pipeRowsSeen = 0;

    while (idx < lines.length) {
      final raw = lines[idx].trim();
      if (raw.isEmpty) break;
      if (_looksLikePipeRow(raw)) {
        final cells = _splitTableRow(raw);
        // Column count must stay close to header count to avoid false positives
        if (cells.length >= 2 && (cells.length - headerCells.length).abs() <= 1) {
          rows.add(_normalizeRow(cells, headerCells.length));
          pipeRowsSeen++;
          idx++;
          continue;
        }
        break;
      }
      // Continuation line of a wrapped pipe row (not a heading/bullet/blank)
      if (rows.isNotEmpty &&
          !raw.startsWith('#') &&
          !raw.startsWith('- ') &&
          !raw.startsWith('* ') &&
          !raw.startsWith('•') &&
          !raw.endsWith(':')) {
        final lastRow = rows.last;
        lastRow[lastRow.length - 1] = '${lastRow.last} $raw'.trim();
        idx++;
        continue;
      }
      break;
    }

    // Require at least 2 data rows so single prose sentences with '|' never turn into a table
    if (pipeRowsSeen < 2) return null;
    return (
      segment: TableSegment(headers: headerCells, rows: rows),
      nextIndex: idx,
    );
  }

  static bool _looksLikePipeRow(String line) {
    if (line.isEmpty || !line.contains('|')) return false;
    final pipeCount = '|'.allMatches(line).length;
    return pipeCount >= 2;
  }

  static List<String> _normalizeRow(List<String> cells, int width) {
    final copy = List<String>.from(cells);
    if (copy.length > width) {
      final mergedTail = copy.sublist(width - 1).join(' | ');
      return [...copy.sublist(0, width - 1), mergedTail];
    }
    while (copy.length < width) {
      copy.add('');
    }
    return copy;
  }

  static List<String> _splitTableRow(String line) {
    var trimmed = line.trim();
    if (trimmed.startsWith('|')) trimmed = trimmed.substring(1);
    if (trimmed.endsWith('|')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.split('|').map((c) => c.trim()).toList();
  }

  static List<KvItem> _parseKvItems(dynamic rawList) {
    if (rawList is! List) return const [];
    final items = <KvItem>[];
    for (final entry in rawList) {
      if (entry is Map) {
        items.add(
          KvItem(
            label: (entry['label'] ?? entry['key'] ?? '').toString(),
            value: (entry['value'] ?? '').toString(),
            badge: entry['badge']?.toString(),
            highlight: entry['highlight'] == true,
          ),
        );
      }
    }
    return items;
  }

  static UiKvSegment _parseKv(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['items'] is List) {
          return UiKvSegment(
            title: (decoded['title'] ?? '').toString(),
            items: _parseKvItems(decoded['items']),
          );
        }
        return UiKvSegment(
          items: decoded.entries
              .map((e) => KvItem(label: e.key, value: e.value.toString()))
              .toList(),
        );
      }
      if (decoded is List) {
        return UiKvSegment(items: _parseKvItems(decoded));
      }
    } catch (_) {}

    final fallback = <KvItem>[];
    for (final line in body.split('\n')) {
      final t = line.trim();
      if (t.isEmpty) continue;
      final idx = t.indexOf(':');
      if (idx > 0) {
        fallback.add(
          KvItem(
            label: t.substring(0, idx).trim(),
            value: t.substring(idx + 1).trim(),
          ),
        );
      } else {
        fallback.add(KvItem(label: '', value: t));
      }
    }
    return UiKvSegment(items: fallback);
  }

  static UiColumnsSegment _parseColumns(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final leftRaw = decoded['left'];
        final rightRaw = decoded['right'];
        if (leftRaw is Map && rightRaw is Map) {
          return UiColumnsSegment(
            title: (decoded['title'] ?? '').toString(),
            left: UiColumnData(
              title: (leftRaw['title'] ?? 'Kiri').toString(),
              items: _parseKvItems(leftRaw['items']),
            ),
            right: UiColumnData(
              title: (rightRaw['title'] ?? 'Kanan').toString(),
              items: _parseKvItems(rightRaw['items']),
            ),
          );
        }
        if (decoded['columns'] is List &&
            (decoded['columns'] as List).length >= 2) {
          final cols = decoded['columns'] as List;
          final c0 = cols[0] as Map;
          final c1 = cols[1] as Map;
          return UiColumnsSegment(
            title: (decoded['title'] ?? '').toString(),
            left: UiColumnData(
              title: (c0['title'] ?? 'Kolom 1').toString(),
              items: _parseKvItems(c0['items']),
            ),
            right: UiColumnData(
              title: (c1['title'] ?? 'Kolom 2').toString(),
              items: _parseKvItems(c1['items']),
            ),
          );
        }
      }
    } catch (_) {}
    return UiColumnsSegment(
      left: UiColumnData(title: 'Info', items: [KvItem(label: '', value: body)]),
      right: const UiColumnData(title: '', items: []),
    );
  }

  static UiKpiSegment _parseKpi(String body) {
    try {
      final decoded = jsonDecode(body);
      var title = '';
      List<dynamic> rawItems = const [];
      if (decoded is List) {
        rawItems = decoded;
      } else if (decoded is Map<String, dynamic>) {
        title = (decoded['title'] ?? '').toString();
        rawItems =
            decoded['items'] is List ? decoded['items'] as List : [decoded];
      }
      final items = rawItems.whereType<Map>().map((m) {
        return KpiItem(
          title: (m['title'] ?? m['label'] ?? '').toString(),
          value: (m['value'] ?? '-').toString(),
          delta: m['delta']?.toString(),
          status: (m['status'] ?? 'neutral').toString().toLowerCase(),
          subtitle: m['subtitle']?.toString(),
        );
      }).toList();
      return UiKpiSegment(title: title, items: items);
    } catch (_) {
      return UiKpiSegment(items: [KpiItem(title: 'KPI', value: body)]);
    }
  }

  static UiAlertSegment _parseAlert(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return UiAlertSegment(
          level: (decoded['level'] ?? decoded['type'] ?? 'info')
              .toString()
              .toLowerCase(),
          title: (decoded['title'] ?? '').toString(),
          message: (decoded['message'] ?? decoded['text'] ?? '').toString(),
        );
      }
    } catch (_) {}
    return UiAlertSegment(message: body);
  }

  static List<ChartBarItem> _parseChartItems(dynamic rawList) {
    if (rawList is! List) return const [];
    final out = <ChartBarItem>[];
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final numVal = entry['value'] is num
          ? (entry['value'] as num).toDouble()
          : (double.tryParse(
                  (entry['value'] ?? '0').toString().replaceAll(',', '.'),
                ) ??
                0.0);
      final display = (entry['display'] ?? entry['formatted'] ?? entry['value'] ?? '')
          .toString();
      out.add(
        ChartBarItem(
          label: (entry['label'] ?? entry['name'] ?? '').toString(),
          value: numVal,
          display: display,
          highlight: entry['highlight'] == true,
          colorHex: entry['color']?.toString(),
        ),
      );
    }
    return out;
  }

  static UiChartSegment? _parseChart(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        if (decoded['sections'] is List) {
          final secs = <ChartSection>[];
          for (final s in decoded['sections'] as List) {
            if (s is! Map) continue;
            final items = _parseChartItems(s['items'] ?? s['data']);
            if (items.isEmpty) continue;
            secs.add(
              ChartSection(
                title: (s['title'] ?? '').toString(),
                subtitle: (s['subtitle'] ?? s['unit'] ?? '').toString(),
                items: items,
                maxValue: (s['max'] as num?)?.toDouble(),
              ),
            );
          }
          if (secs.isNotEmpty) return UiChartSegment(sections: secs);
        }
        final items = _parseChartItems(decoded['items'] ?? decoded['data']);
        if (items.isNotEmpty) {
          return UiChartSegment(
            sections: [
              ChartSection(
                title: (decoded['title'] ?? '').toString(),
                subtitle: (decoded['subtitle'] ?? decoded['unit'] ?? '').toString(),
                items: items,
                maxValue: (decoded['max'] as num?)?.toDouble(),
              ),
            ],
          );
        }
      } else if (decoded is List) {
        final items = _parseChartItems(decoded);
        if (items.isNotEmpty) {
          return UiChartSegment(sections: [ChartSection(items: items)]);
        }
      }
    } catch (_) {}
    return null;
  }

  static UiGallerySegment? _parseGallery(String body) {
    try {
      final decoded = jsonDecode(body);
      var title = '';
      List<dynamic> rawItems = const [];
      if (decoded is List) {
        rawItems = decoded;
      } else if (decoded is Map<String, dynamic>) {
        title = (decoded['title'] ?? '').toString();
        rawItems = decoded['items'] is List
            ? decoded['items'] as List
            : (decoded['cards'] is List ? decoded['cards'] as List : const []);
      }
      final items = rawItems.whereType<Map>().map((m) {
        return GalleryCardItem(
          title: (m['title'] ?? m['name'] ?? '').toString(),
          subtitle: (m['subtitle'] ?? m['description'] ?? m['caption'] ?? '')
              .toString(),
          imageUrl: (m['image_url'] ?? m['image'] ?? m['url'] ?? '').toString(),
          badge: (m['badge'] ?? '').toString(),
        );
      }).toList();
      if (items.isNotEmpty) {
        return UiGallerySegment(title: title, items: items);
      }
    } catch (_) {}
    return null;
  }

  static UiGitlabMrSegment? _parseGitlabMr(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) return null;
      final iid = (decoded['iid'] as num?)?.toInt() ??
          int.tryParse((decoded['iid'] ?? '').toString()) ??
          0;
      if (iid <= 0) return null;
      final rawMods = decoded['modules'];
      final mods = rawMods is List
          ? rawMods.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : <String>[];
      return UiGitlabMrSegment(
        iid: iid,
        title: (decoded['title'] ?? 'MR !$iid').toString(),
        author: (decoded['author'] ?? '-').toString(),
        sourceBranch: (decoded['source_branch'] ?? '-').toString(),
        targetBranch: (decoded['target_branch'] ?? 'development').toString(),
        riskLevel: (decoded['risk_level'] ?? 'info').toString(),
        filesChanged: (decoded['files_changed'] as num?)?.toInt() ?? 0,
        modules: mods,
        webUrl: (decoded['web_url'] ?? '').toString(),
        actionLabel:
            (decoded['action_label'] ?? 'Notifikasi MR GitLab').toString(),
        findingsCount: (decoded['findings_count'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {}
    return null;
  }
}
