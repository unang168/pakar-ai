# PAKAR — Portal Asisten Kerja & Analisis Realtime

**PAKAR** adalah aplikasi mobile AI kolaboratif berbasis Flutter untuk menggantikan bot Telegram per departemen dengan tampilan kaya (tabel interaktif + export Excel/CSV, preview PDF & Excel in-app, kartu grouping kiri-kanan, KPI card), Group Chat Departemen + `@agent`, serta Governance Private AI Chat (Request → Approval IT/BOD → Masa Aktif 24 Jam → Read-Only & Audit Log) melalui middleware Odoo 18 (`pakar_ai_hub`) yang terhubung ke Hermes Agent multi-profile.

---

## Unduh APK Android

Unduh versi terbaru di **[Halaman Releases PAKAR](https://github.com/unang168/pakar-ai/releases/latest)** lalu pilih file **`PAKAR-v1.2.2-arm64-v8a.apk`**.

### Cara Install di HP Android
1. Unduh file `PAKAR-v1.2.2-arm64-v8a.apk` dari halaman Releases.
2. Ketuk file APK hasil unduhan.
3. Jika muncul peringatan keamanan Android, aktifkan **Izinkan dari sumber ini (*Install unknown apps*)**.
4. Ketuk **Install** dan buka **PAKAR**.

---

## Panduan Konfigurasi & Integrasi
Lihat [HERMES_INTEGRATION.md](HERMES_INTEGRATION.md) untuk setup Docker Odoo 18 ⇄ Hermes, format `SOUL.md` Rich Content, webhook Cron, dan aktivasi Firebase FCM gratis (Spark Plan Rp 0).

---

## Build APK (via Docker `flutter-dev`)

```bash
docker exec -w /workspace/pakar_ai flutter-dev flutter pub get
docker exec -w /workspace/pakar_ai flutter-dev flutter analyze
docker exec -w /workspace/pakar_ai flutter-dev flutter test
docker exec -w /workspace/pakar_ai flutter-dev flutter build apk --release --split-per-abi --target-platform android-arm64
```
