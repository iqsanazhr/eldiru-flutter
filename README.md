<div align="center">

  <img src="assets/images/icon128.png" alt="EldiruKu AI Logo" width="96" height="96"/>

  # 🎓 EldiruKu AI — Flutter Mobile Client (Android & iOS)

  **Aplikasi mobile standalone (Android & iOS, 100% tanpa PC) untuk portal Eldiru Moodle Unsoed — menggabungkan Native SSO Login + Auto Re-Login, Dashboard Akademik (`/eldiru-academic-engine`), Chat Gemini 1:1 dengan On-Device Eldiru Skill Bridge, Web Eldiru Fullscreen, dan Mode Simple Multi-Halaman (`⚡`).**

</div>

---

## ✨ Fitur Utama

1. **Login SSO Kori Unsoed Native + Auto Cookie Re-Login:**
   - Login langsung lewat layar native (*CAS handshake* ke `kori.unsoed.ac.id`) sebelum masuk ke beranda.
   - Otomatis login ulang secara senyap di latar belakang saat cookie `MoodleSession` kedaluwarsa.
2. **Dashboard Akademik Native (`/eldiru-academic-engine`):**
   - Memindai seluruh mata kuliah aktif, silabus pertemuan 1–16, tugas, dan kuis (*Semua*, *Berlangsung*, *Tenggat H-3*, *Selesai* termasuk kuis selesai dengan nilai disembunyikan).
   - **Absolute Safety Guards:** memblokir total pemilihan/perubahan/keluar kelompok (`choicegroup` / `groupselect`) dan mengunci tugas yang berstatus `Submitted`.
3. **1:1 Native Google Gemini Chat + On-Device Eldiru Skill Bridge:**
   - Tampilan chat 1:1 Google Gemini Mobile lengkap dengan Markdown (heading, bullet *hanging indent*, inline code, blok kode, tautan Eldiru dapat diklik langsung ke tab **Web Eldiru**) dan riwayat chat persisten.
   - Didukung mesin latar belakang **Gemini Web** (`gemini.google.com/app`, tanpa API key & tanpa PC), **Antigravity Remote** (`antigravity.google.com/remote`), atau **Gemini API Key**.
4. **Web Eldiru + Mode Simple Multi-Halaman (`⚡`):**
   - Berbagi cookie `MoodleSession` yang sama dengan mode **Fullscreen** bersih (proses AI berjalan di latar belakang).
   - Tombol Petir (`⚡`) muncul khusus di halaman kuis: mendukung **Mode Multi-Halaman** (pindai semua soal di semua halaman & isi otomatis seluruh nomor dengan *Quiz No-Submit Guard* — berhenti aman sebelum *Finish attempt*) dan otomatis menyimpan riwayat jawabannya ke **Gemini Chat**.
   - Pengaturan **+ Konteks Materi Course**: unggah file lokal HP atau ambil langsung PDF/PPTX/DOCX dari mata kuliah Eldiru.
5. **Rilis Android (`.apk`) & iOS Unsigned (`.ipa`):**
   - Android Release APK: `flutter build apk --release`
   - iOS Unsigned IPA (siap tanda tangan ulang di Impactor / Sideloadly / AltStore): dibangun otomatis lewat [`.github/workflows/ios-build.yml`](.github/workflows/ios-build.yml) di `macos-15`.

---

## ⚡ Quick Start

```bash
# 1. Pasang dependensi & jalankan analisis + pengujian
flutter pub get
flutter analyze
flutter test

# 2. Jalankan di perangkat Android / Emulator
flutter run

# 3. Build Android Release APK
flutter build apk --release
```
