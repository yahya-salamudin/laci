# laci

Aplikasi Flutter (`version: 1.0.0+1`, Dart SDK `^3.10.8`) dengan pola arsitektur feature-first dan backend Supabase.

**Dependensi utama** (`pubspec.yaml`): `supabase_flutter: ^2.18.5`, `path_provider: 2.1.5`, `share_plus: 10.1.4`, `cupertino_icons: ^1.0.8`. Dev: `flutter_test`, `flutter_lints: ^6.0.0`, `flutter_launcher_icons: ^0.14.4` (aset ikon: `assets/icon/logo.png`).

## 1. Peta Arsitektur `lib/`

Pola modul di `lib/features/<modul>/` dipisahkan per lapisan: `data/` (repository), `logic/` (kalkulasi), `models/` (model data), `screens/` (halaman), `widgets/` (komponen/sheet UI).

- `lib/main.dart` — Entry point aplikasi.
- `lib/core/` — Utilitas bersama (`formatters.dart`).
- `lib/features/auth/` — Autentikasi (`screens/auth_page.dart`).
- `lib/features/workspace/` — Workspace & log aktivitas (`data/workspace_repository.dart`, `models/workspace_models.dart`, `screens/workspace_home_page.dart`, `widgets/activity_log_view.dart`, `widgets/workspace_sheets.dart`).
- `lib/features/cash_tracker/` — Arus kas, dompet, & rekap kategori (`data/cash_repository.dart`, `logic/cash_calculator.dart`, `models/cash_models.dart`, `screens/cash_tracker_page.dart`, `widgets/add_transaction_sheet.dart`, `widgets/category_recap_card.dart`, `widgets/summary_section.dart`, `widgets/wallet_sheets.dart`).
- `lib/features/savings/` — Tabungan (`data/savings_repository.dart`, `logic/savings_calculator.dart`, `models/savings_models.dart`, `screens/savings_page.dart`, `widgets/savings_sheets.dart`).
- `lib/features/ai_assistant/` — Asisten AI (`data/ai_repository.dart`, `models/ai_models.dart`, `screens/ai_assistant_page.dart`, `widgets/ai_markdown.dart`, `widgets/ai_widgets.dart`).

## 2. Folder yang Wajib Diabaikan

Jangan dibaca, dipindai, atau diindeks kecuali diminta eksplisit oleh user (agar hemat token):

- `.dart_tool/`
- `build/`
- `.idea/`
- `ios/`
- `macos/`
- `linux/`
- `windows/`
- `web/`

## 3. Environment

- **OS**: Windows 11
- **JDK**: Temurin `jdk-21.0.13`
- **Backend**: Supabase (`supabase_flutter: ^2.18.5`)
- **Edge Function**: `ai-assistant` di Supabase — **belum punya folder lokal di repo ini** (jangan berasumsi kode servernya tersedia secara lokal).

## 4. Aturan Wajib

1. **Jangan hapus file secara permanen.**
2. **Jangan jalankan query/operasi database destruktif**: `DROP`, `TRUNCATE`, atau `DELETE`.
3. **Jangan ubah file di luar modul yang diminta** tanpa konfirmasi manual dari user terlebih dahulu.
