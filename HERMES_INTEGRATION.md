# PAKAR — Panduan Integrasi Odoo 18, Hermes Docker & Firebase FCM (Rp 0)

**PAKAR** (*Portal Asisten Kerja & Analisis Realtime*) terdiri dari:
1. **Middleware Odoo 18**: `Odoo18/custom-addons/pakar_ai_hub`
2. **Aplikasi Mobile Android (Flutter)**: `flutter/projects/pakar_ai`

---

## 1. Setup Docker Network Bersama (Odoo 18 ⇄ Hermes 1 Container)

Karena Odoo 18 dan Hermes berjalan di **1 server kantor menggunakan Docker**, hubungkan keduanya ke satu Docker bridge network internal sehingga **port Hermes (`8642`) tidak perlu dibuka ke internet publik**.

```yaml
# Contoh snippet docker-compose.yml di server kantor
networks:
  pakar_internal:
    driver: bridge

services:
  odoo18:
    image: odoo:18.0
    networks:
      - pakar_internal
    volumes:
      - ./custom-addons:/mnt/extra-addons
      # Opsional: mount read-only folder output Hermes agar file Excel/PDF bisa langsung jadi attachment PAKAR
      - ./hermes_outputs:/mnt/hermes_outputs:ro

  hermes:
    # Container Hermes Anda (1 container, 1 port, multi-profile per departemen)
    networks:
      - pakar_internal
    environment:
      - API_SERVER_ENABLED=true
      - API_SERVER_KEY=ganti-dengan-secret-key-kuat
    volumes:
      - ./hermes_outputs:/workspace/outputs
```

> **Catatan Reverse Proxy (Public IP)**: Ekspos **hanya Odoo 18** lewat HTTPS (Nginx/Caddy + Let's Encrypt) pada domain/IP publik Anda (mis. `https://pakar.kantoranda.com`). Jangan ekspos port `8642` Hermes ke publik.

---

## 2. Aktivasi Modul Odoo 18 (`pakar_ai_hub`)

1. Restart container Odoo 18 lalu masuk ke menu **Apps → Update Apps List → Install `PAKAR AI Hub`**.
2. Buka **PAKAR AI Hub → Konfigurasi → Pengaturan Global & QR IT**:
   * **Hermes Base URL**: `http://hermes:8642` (atau `http://host.docker.internal:<port>`)
   * **Hermes API Key**: isi sesuai `API_SERVER_KEY` di container Hermes
   * **Mode Routing Profile**: pilih `HTTP Header (X-Hermes-Profile / hermes_profile)` (atau `JSON Body` / `Field Model` sesuai versi Hermes Anda) → klik **Test Koneksi Hermes**
   * **URL Publik Server Odoo**: mis. `https://pakar.kantoranda.com` (otomatis menghasilkan **QR Provisioning** & payload JSON untuk tim IT!)
   * **Password Setting Teknis IT**: ubah dari default awal **`PAKAR-IT-2026`** ke password rahasia khusus Tim IT!
3. Buka **PAKAR AI Hub → Konfigurasi → Agent Departemen (Hermes)**:
   * Buat 1 record untuk tiap departemen (pilih `hr.department`, isi `Hermes Profile Name`, isi `@mention_handle` mis. `finance_ai`, daftar skill, dan *Prompt Starters*).
   * Sistem otomatis membuat **Group Chat Departemen** untuk tiap agent.
4. Buat akun IT pertama (atau registrasi dari APK PAKAR lalu buka **PAKAR AI Hub → Approvals → Registrasi User Baru (IT)** di Odoo Web, tautkan ke `hr.employee`, pilih role `IT Admin`, lalu klik **Setujui Registrasi**).

---

## 3. Snippet `SOUL.md` Hermes untuk Rich Content PAKAR

Tambahkan blok panduan berikut ke `SOUL.md` pada setiap profile departemen di Hermes agar agent menghasilkan tabel, grouping kiri-kanan, kartu KPI, dan lampiran Excel/PDF yang tampil optimal di PAKAR:

````markdown
## Format Output Aplikasi PAKAR
- Gunakan tabel Markdown GFM untuk data tabular (user PAKAR bisa scroll horizontal & export langsung ke `.xlsx`/`.csv`).
- Untuk ringkasan atribut kiri-kanan (Key-Value Card), gunakan blok `ui-kv`:
```ui-kv
{"title": "Ringkasan Dokumen", "items": [{"label": "Nomor", "value": "INV-2026-001"}, {"label": "Status", "value": "Lunas", "badge": "good"}]}
```
- Untuk perbandingan 2 kolom kiri-kanan, gunakan blok `ui-columns`:
```ui-columns
{"title": "Target vs Realisasi", "left": {"title": "Target", "items": [{"label": "Penjualan", "value": "Rp 1,0M"}]}, "right": {"title": "Realisasi", "items": [{"label": "Penjualan", "value": "Rp 1,18M"}]}}
```
- Untuk metrik KPI utama, gunakan blok `ui-kpi`:
```ui-kpi
[{"title": "Total Tiket", "value": "42", "delta": "-15%", "status": "good"}]
```
- Untuk file Excel/PDF yang Anda simpan di folder shared output (`/workspace/outputs`), sertakan:
```pakar-file
{"path": "laporan_bulanan.xlsx", "filename": "Laporan_Bulanan.xlsx"}
```
````

---

## 4. Webhook Cron Proaktif (Pengganti Notifikasi Terjadwal Bot Telegram)

Jika Hermes memiliki cron job yang dulu mengirim laporan otomatis ke Telegram, arahkan output cron tersebut via `curl` ke endpoint Odoo PAKAR:

```bash
curl -X POST "http://odoo18:8069/api/pakar/v1/webhook/hermes-notify" \
  -H "Content-Type: application/json" \
  -H "X-Pakar-Webhook-Secret: <WEBHOOK_SECRET_DI_ODOO>" \
  -d '{
    "profile_name": "finance",
    "title": "Laporan Harian Kas & Invoice",
    "body_markdown": "## Rekap Harian\n| Akun | Saldo |\n| --- | ---: |\n| Kas BCA | Rp 450.000.000 |"
  }'
```

Pesan otomatis masuk ke **Group Chat Departemen** tersebut dan langsung memicu **Push Notification** ke seluruh anggota (Staff, GM, BOD, IT).

---

## 5. Setup Firebase FCM Gratis (Spark Plan Rp 0 — Tanpa Kartu Kredit)

PAKAR sudah memiliki **Push Notification 2 Lapis**:
* **Lapis 1 (Aktif Otomatis)**: Realtime sync + Local Notification langsung jalan tanpa Firebase.
* **Lapis 2 (Firebase FCM — Rp 0 Unlimited)**: Aktifkan dalam ±5 menit agar notifikasi tetap masuk saat aplikasi ditutup total:

1. Buka [Firebase Console](https://console.firebase.google.com/) menggunakan akun Gmail/Google biasa (tetap di paket gratis **Spark Plan**, tidak perlu kartu kredit).
2. Klik **Add project** → beri nama `pakar-ai`.
3. **Untuk Flutter APK**:
   * Klik ikon **Android** → masukkan package name **`id.pakar.ai`**.
   * Download file **`google-services.json`** lalu salin ke:
     `flutter/projects/pakar_ai/android/app/google-services.json`
   * Build ulang APK (script Gradle `android/app/build.gradle.kts` otomatis mengaktifkan plugin Google Services begitu file tersebut terdeteksi!).
4. **Untuk Odoo 18 Middleware**:
   * Di Firebase Console buka **Project Settings → Service Accounts → Generate new private key**.
   * Salin seluruh isi file JSON tersebut, lalu tempel ke Odoo: **PAKAR AI Hub → Pengaturan Global → Aktifkan Firebase FCM → Firebase Service Account JSON** → Save → klik **Test Push ke Perangkat IT**.

---

## 6. Cara Build APK PAKAR (via Docker `flutter-dev`)

```bash
docker exec -w /workspace/pakar_ai flutter-dev flutter pub get
docker exec -w /workspace/pakar_ai flutter-dev flutter analyze
docker exec -w /workspace/pakar_ai flutter-dev flutter test
docker exec -w /workspace/pakar_ai flutter-dev flutter build apk --release --split-per-abi --target-platform android-arm64
```

Hasil APK siap install berada di:
`flutter/projects/pakar_ai/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`
