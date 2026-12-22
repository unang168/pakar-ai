import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:pakar_ai/core/models/pakar_models.dart';
import 'package:pakar_ai/core/notifications/notification_service.dart';
import 'package:pakar_ai/core/storage/app_settings_store.dart';
import 'package:pakar_ai/features/rich_content/rich_content_parser.dart';
import 'package:pakar_ai/features/rich_content/rich_message_view.dart';
import 'package:pakar_ai/features/rich_content/table_exporter.dart';
import 'package:pakar_ai/features/settings/force_update_screen.dart';
import 'package:pakar_ai/features/settings/technical_settings_screen.dart';

void main() {
  group('RichContentParser', () {
    test('parses markdown, GFM table, ui-kv, ui-columns, ui-kpi, ui-alert', () {
      const sample = '''
## Ringkasan Finance Q4
Berikut performa bulan ini:

| Departemen | Target | Realisasi |
| :--- | :---: | ---: |
| Finance | 100 | 112 |
| Ops | 200 | 195 |

```ui-kv
{"title": "Detail Dokumen", "items": [{"label": "Status", "value": "Disetujui", "badge": "good"}, {"label": "PIC", "value": "Budi"}]}
```

```ui-columns
{"title": "Target vs Aktual", "left": {"title": "Target", "items": [{"label": "Omzet", "value": "Rp 1M"}]}, "right": {"title": "Aktual", "items": [{"label": "Omzet", "value": "Rp 1,2M"}]}}
```

```ui-kpi
[{"title": "Total Invoice", "value": "148", "delta": "+14%", "status": "good"}]
```

```ui-alert
{"level": "warning", "title": "Perhatian", "message": "Ada 3 invoice jatuh tempo besok."}
```

```pakar-file
{"path": "rekap.xlsx", "filename": "Rekap_Q4.xlsx"}
```
''';

      final segments = RichContentParser.parse(sample);
      expect(segments.whereType<MarkdownTextSegment>().length, 1);
      final tables = segments.whereType<TableSegment>().toList();
      expect(tables.length, 1);
      expect(tables.first.headers, ['Departemen', 'Target', 'Realisasi']);
      expect(tables.first.rows.length, 2);
      expect(tables.first.rows.first, ['Finance', '100', '112']);

      final kvs = segments.whereType<UiKvSegment>().toList();
      expect(kvs.length, 1);
      expect(kvs.first.title, 'Detail Dokumen');
      expect(kvs.first.items.length, 2);

      final cols = segments.whereType<UiColumnsSegment>().toList();
      expect(cols.length, 1);
      expect(cols.first.left.title, 'Target');
      expect(cols.first.right.title, 'Aktual');

      final kpis = segments.whereType<UiKpiSegment>().toList();
      expect(kpis.length, 1);
      expect(kpis.first.items.first.value, '148');

      final alerts = segments.whereType<UiAlertSegment>().toList();
      expect(alerts.length, 1);
      expect(alerts.first.level, 'warning');
    });

    test('parses Hermes dividerless pipe tables, ui-chart, and ui-gallery', () {
      const sample = '''
P-Task 2026 — total 2 Priority Task.

No. | Priority Task | Prioritas | Deadline/Target | Definisi Tuntas
1 | AI Agent per Department | H1 | Agustus–Oktober 2026 | Riset teknologi AI Agent
implementasi untuk MIS dan OPS
2 | Dashboard Monitoring | H2 | Oktober 2026 | Monitoring SO to Delivery

```ui-chart
{
  "sections": [
    {
      "title": "Kapasitas baterai",
      "subtitle": "Dalam kWh",
      "items": [
        {"label": "Chery Q", "value": 42.7, "display": "42.7 kWh"},
        {"label": "Omoda O4", "value": 67, "display": "67 kWh", "highlight": true}
      ]
    },
    {
      "title": "Tenaga motor listrik",
      "items": [
        {"label": "Chery Q", "value": 122, "display": "122 PS"},
        {"label": "Omoda O4", "value": 218, "display": "218 PS", "highlight": true}
      ]
    }
  ]
}
```

```ui-gallery
{
  "title": "Perbandingan desain",
  "items": [
    {"title": "Chery Q", "subtitle": "Compact, modern", "image_url": "https://example.com/1.jpg"},
    {"title": "Jaecoo J5", "subtitle": "Premium, elegan", "image_url": "https://example.com/2.jpg"},
    {"title": "Omoda O4", "subtitle": "Futuristik, sporty", "image_url": "https://example.com/3.jpg"},
    {"title": "Geely EX2", "subtitle": "Minimalis, urban", "image_url": "https://example.com/4.jpg"}
  ]
}
```

```pakar-cron
{"name": "Cek TDL", "cron_expr": "0 8 * * 1-5", "prompt": "Cek TDL pagi"}
```
''';

      final segments = RichContentParser.parse(sample);
      final tables = segments.whereType<TableSegment>().toList();
      expect(tables.length, 1);
      expect(tables.first.headers.length, 5);
      expect(tables.first.headers.first, 'No.');
      expect(tables.first.rows.length, 2);
      expect(tables.first.rows.first[1], 'AI Agent per Department');
      expect(
        tables.first.rows.first[4],
        contains('implementasi untuk MIS dan OPS'),
      );

      final charts = segments.whereType<UiChartSegment>().toList();
      expect(charts.length, 1);
      expect(charts.first.sections.length, 2);
      expect(charts.first.sections.first.title, 'Kapasitas baterai');
      expect(charts.first.sections.first.items.last.highlight, isTrue);

      final galleries = segments.whereType<UiGallerySegment>().toList();
      expect(galleries.length, 1);
      expect(galleries.first.items.length, 4);
      expect(galleries.first.items.first.title, 'Chery Q');

      // pakar-cron directives must be stripped from chat UI
      expect(
        segments
            .whereType<CodeBlockSegment>()
            .where((c) => c.language == 'pakar-cron'),
        isEmpty,
      );
    });
  });

  group('TableExporter', () {
    test('generates valid xlsx zip header and CSV output', () {
      const headers = ['Nama', 'Nilai'];
      const rows = [
        ['Budi, SE', '100'],
        ['Sinta', '200'],
      ];

      final xlsx = TableExporter.buildExcelBytes(headers: headers, rows: rows);
      expect(xlsx.length, greaterThan(100));
      // XLSX is a ZIP container starting with 'PK'
      expect(xlsx[0], 0x50);
      expect(xlsx[1], 0x4B);

      final csv = TableExporter.buildCsvString(headers: headers, rows: rows);
      expect(csv, 'Nama,Nilai\n"Budi, SE",100\nSinta,200');
    });
  });

  group('AppSettingsStore & Models', () {
    test('parses valid QR provisioning JSON and rejects invalid payload', () {
      final valid = AppSettingsStore.parseProvisioningPayload(
        '{"app":"pakar","version":1,"base_url":"https://pakar.kantor.id","timeout_seconds":60}',
      );
      expect(valid, isNotNull);
      expect(valid!['base_url'], 'https://pakar.kantor.id');

      final invalid = AppSettingsStore.parseProvisioningPayload('{"app":"other"}');
      expect(invalid, isNull);
    });

    test('PakarUser role permissions match governance matrix', () {
      final itUser = PakarUser.fromJson({
        'id': 1,
        'name': 'Dika IT',
        'login_identifier': 'dika@kantor.id',
        'role': 'it',
        'state': 'approved',
        'can_approve_registration': true,
        'can_approve_private': true,
        'can_auto_approve_private': true,
      });
      expect(itUser.isIt, isTrue);
      expect(itUser.canApproveRegistration, isTrue);
      expect(itUser.canApprovePrivate, isTrue);

      final bodUser = PakarUser.fromJson({
        'id': 2,
        'name': 'Hendra BOD',
        'login_identifier': 'hendra@kantor.id',
        'role': 'bod',
        'state': 'approved',
        'can_approve_registration': false,
        'can_approve_private': true,
        'can_auto_approve_private': true,
      });
      expect(bodUser.isBod, isTrue);
      expect(bodUser.canApproveRegistration, isFalse);
      expect(bodUser.canApprovePrivate, isTrue);

      final room = PakarRoom.fromJson({
        'id': 37,
        'name': 'Odoo (MIS)',
        'room_type': 'private_ai',
        'state': 'pending',
        'unread_count': 3,
        'last_sender_name': 'Pak Yosep',
        'has_pending_request': true,
        'pending_request_id': 9,
        'pending_request': {
          'id': 9,
          'request_type': 'new',
          'room_id': 37,
          'requester_id': 2,
          'requester_name': 'Yosep',
          'agent_id': 1,
          'agent_name': 'Agent MIS',
          'topic': 'Odoo',
          'reason': 'Analisis modul',
          'requested_hours': 24,
          'approved_hours': 24,
          'state': 'pending',
        },
      });
      expect(room.unreadCount, 3);
      expect(room.lastSenderName, 'Pak Yosep');
      expect(room.pendingRequest?.requestedHours, 24);
      expect(room.copyWith(unreadCount: 0).unreadCount, 0);
    });

    test('PakarNotificationService buffers cold-start tap until HomeShell attaches', () {
      final svc = PakarNotificationService();
      Map<String, dynamic>? received;

      // Simulate cold-start tap arriving before HomeShell registers handler
      svc.dispatchNotificationTap({
        'type': 'chat_message',
        'room_id': '42',
        'room_type': 'department_group',
      });
      expect(received, isNull);

      // HomeShell mounts and attaches handler -> buffered tap fires immediately
      svc.setOnNotificationTap((data) => received = data);
      expect(received, isNotNull);
      expect(received!['room_id'], '42');

      // Warm-start tap fires immediately as well
      svc.dispatchNotificationTap({
        'type': 'hermes_cron',
        'room_id': '99',
        'room_type': 'private_ai',
      });
      expect(received!['room_id'], '99');
    });
  });

  group('Widgets', () {
    testWidgets('RichMessageView renders table, ui-kv, ui-columns, ui-kpi', (
      tester,
    ) async {
      const md = '''
| Item | Qty |
| --- | --- |
| Laptop | 5 |

```ui-kv
{"title": "Ringkasan Aset", "items": [{"label": "Lokasi", "value": "Jakarta"}]}
```

```ui-kpi
[{"title": "Total", "value": "5", "delta": "+2", "status": "good"}]
```

```ui-chart
{"title": "Perbandingan Harga", "subtitle": "Dalam juta", "items": [{"label": "Unit A", "value": 269.9, "display": "269,9 juta"}, {"label": "Unit B", "value": 359.9, "display": "359,9 juta", "highlight": true}]}
```

```ui-gallery
{"title": "Katalog 2x2", "items": [{"title": "Card 1", "subtitle": "Ringkas"}, {"title": "Card 2", "subtitle": "Elegan"}]}
```
''';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RichMessageView(markdown: md),
            ),
          ),
        ),
      );
      expect(find.text('Tabel • 1 baris'), findsOneWidget);
      expect(find.text('Ringkasan Aset'), findsOneWidget);
      expect(find.text('Jakarta'), findsOneWidget);
      expect(find.text('Laptop'), findsOneWidget);
      expect(find.text('Perbandingan Harga'), findsOneWidget);
      expect(find.text('359,9 juta'), findsOneWidget);
      expect(find.text('Katalog 2x2'), findsOneWidget);
      expect(find.text('Card 1'), findsOneWidget);
    });

    testWidgets('TechnicalSettingsScreen starts locked behind IT passcode gate', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: TechnicalSettingsScreen()),
        ),
      );
      expect(find.text('Area Khusus Tim IT'), findsOneWidget);
      expect(find.text('Buka Settingan Teknis'), findsOneWidget);
    });

    testWidgets('ForceUpdateScreen blocks app with version comparison & download CTA', (
      tester,
    ) async {
      final latest = AppReleaseInfo.fromJson({
        'version_name': '2.0.0',
        'version_code': 20,
        'download_url': 'https://github.com/unang168/pakar-ai/releases/latest',
        'changelog': 'Pembaruan wajib keamanan & fitur baru.',
        'is_mandatory': true,
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(home: ForceUpdateScreen(latest: latest)),
        ),
      );
      expect(find.text('UPDATE WAJIB TERSEDIA'), findsOneWidget);
      expect(find.text('Upgrade PAKAR ke v2.0.0'), findsOneWidget);
      expect(find.text('Unduh & Upgrade ke v2.0.0'), findsOneWidget);
      expect(find.text('Pembaruan wajib keamanan & fitur baru.'), findsOneWidget);
    });

    testWidgets('UiGitlabMrCard shows merge CTA only for Manager MIS', (
      tester,
    ) async {
      const md = '''
```ui-gitlab-mr
{"iid": 502, "title": "[IMP] Printout Batch Payment Request", "author": "frontment-stramm", "source_branch": "HEMA-280", "target_branch": "development", "risk_level": "tinggi", "files_changed": 5, "modules": ["hmj_printout_batch_payment"], "web_url": "https://gitlab.com/itba.stramm/odoo18hema/-/merge_requests/502"}
```
''';
      final parsed = RichContentParser.parse(md);
      final mrSeg = parsed.whereType<UiGitlabMrSegment>().single;
      expect(mrSeg.iid, 502);
      expect(mrSeg.isHighRisk, isTrue);

      // Manager MIS sees Approve & Merge button
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: UiGitlabMrCard(
                segment: mrSeg,
                roomId: 34,
                canApproveOverride: true,
              ),
            ),
          ),
        ),
      );
      expect(find.text('MR !502'), findsOneWidget);
      expect(find.text('Setujui Merge (Risiko Tinggi)'), findsOneWidget);

      // Non-Manager (Staff/SPV) sees read-only lock notice, NO merge button
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: UiGitlabMrCard(
                segment: mrSeg,
                roomId: 34,
                canApproveOverride: false,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Setujui Merge (Risiko Tinggi)'), findsNothing);
      expect(
        find.textContaining('khusus Manager MIS'),
        findsOneWidget,
      );
    });
  });
}
