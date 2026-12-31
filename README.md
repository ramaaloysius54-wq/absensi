# RHRIS

[![Build Android](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml/badge.svg)](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml)

Aplikasi Android untuk jadwal kerja, presensi, pengajuan sakit, pengumuman dan penggajian. Versi bawaan menjalankan **demo lokal** dengan data fiktif. Karyawan dan HRD dapat bergantian masuk di satu perangkat. Sinkronisasi antarperangkat memerlukan API HTTPS yang mengikuti [kontrak backend](docs/API.md).

<p>
<img src="docs/screens/login.png" width="30%" alt="Masuk ke RHRIS">
<img src="docs/screens/employee.png" width="30%" alt="Beranda karyawan">
<img src="docs/screens/hrd.png" width="30%" alt="Beranda HRD">
</p>

## Coba di Android

1. Buka [GitHub Actions](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml), pilih run yang sukses dan unduh artefak **RHRIS-Android**. GitHub dapat meminta Anda masuk.
2. Ekstrak ZIP. Cocokkan checksum dengan SHA256SUMS dan pasang **RHRIS-release.apk** pada Android 7.0 atau lebih baru. Instal dari lokasi yang Anda percayai.
3. Di halaman login, ketuk **Karyawan** atau **HRD** untuk mengisi akun contoh lalu pilih **Masuk**. Jangan masukkan data pegawai asli, foto sensitif, atau berkas medis asli ke demo.

| Peran | NIK | Email | Password demo |
| --- | --- | --- | --- |
| HRD | HR001 | hrd@rhris.test | DemoRhris!26 |
| Karyawan | EMP001 | pegawai001@rhris.test | DemoRhris!26 |

**Uji dua peran.** Masuk sebagai karyawan dan ajukan izin untuk tanggal kerja berikutnya dengan lampiran contoh. Buka Profil → Keluar. Masuk sebagai HRD, tinjau bukti, lalu setujui atau tolak dengan catatan. Masuk lagi sebagai karyawan untuk melihat hasil. Hapus data aplikasi melalui pengaturan Android hanya bila ingin menghapus seluruh data demo.

## Jalankan dari source

Gunakan Flutter **3.38.9**, Dart **3.10.8**, JDK **17**, SDK Android 36, build-tools 35/36 dan NDK 28.2.13676358. Versi paket dikunci dalam `pubspec.lock`.

```bash
git clone https://github.com/ramaaloysius54-wq/absensi.git
cd absensi
flutter doctor -v
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter run --no-pub
```

Untuk APK lokal, jalankan `flutter build apk --release --no-pub`. Ambil hasil dari `build/app/outputs/flutter-apk/app-release.apk`. Cek [skenario pengujian](docs/TESTING.md) sebelum membagikan build.

## 1. Identitas, ikon, dan izin Android

**Nama launcher** RHRIS · **applicationId** `com.rhris.app`. Huruf R navy berpadu dengan tanda centang teal untuk mewakili check-in. Ruang transparan antara keduanya menjaga bentuk tetap jelas dalam ukuran kecil. Warna acuan navy #0F172A, teal #0D9488, putih #FFFFFF dan latar layar #F5F7F9. Antarmuka memakai Manrope Regular dan Bold dengan [lisensi OFL](assets/fonts/OFL.txt).

- [Logo PNG](assets/images/logo.png) berukuran 1024 × 1024 di atas putih. [Foreground](assets/images/logo_foreground.png) memakai kanvas transparan 1024 × 1024 dengan ruang aman untuk berbagai bentuk ikon Android.
- [Skrip aset](tool/icons.dart) mengambil sumber transparan dari [master.png](tool/master.png). Jalankan dari root proyek setelah mengubah sumber. Konfigurasi ikon adaptif serta splash Android 12 ada di [pubspec.yaml](pubspec.yaml).

```bash
dart run tool/icons.dart
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

[Manifest Android](android/app/src/main/AndroidManifest.xml) menyertakan INTERNET, CAMERA, ACCESS_COARSE_LOCATION, dan ACCESS_FINE_LOCATION. Lokasi digunakan ketika pegawai memeriksa posisi saat presensi. Pemilihan foto, PDF dan lokasi penyimpanan slip menggunakan pemilih sistem. Aplikasi tidak meminta izin menyapu galeri, mengelola semua berkas, atau melacak lokasi latar belakang.

## 2. Data dan keamanan

[Model](lib/shared/models/models.dart) menggunakan nilai rupiah bulat, tanggal kerja di WIB, dan timestamp ISO UTC. [Repository](lib/shared/data/repository.dart) menjadi batas antara UI dan dua sumber data.

| Mode | Sumber | Perilaku |
| --- | --- | --- |
| Tanpa API_URL | [MockRepository](lib/shared/mock_data/mock_repository.dart) | Data dan bukti tersimpan dalam berkas terenkripsi di sandbox aplikasi. Tidak ada VPS atau basis data eksternal. |
| Dengan API_URL | [ApiRepository](lib/shared/data/api_repository.dart) | Login, pembacaan data, unggah bukti dan pencabutan sesi melalui Dio. Akun contoh dan simulasi lokasi tidak tersedia. |

[Interceptor](lib/core/network/security.dart) menambahkan Bearer dan request ID, menggabungkan refresh bersamaan, membatasi replay 401 satu kali serta pengulangan GET transien dua kali. Respons 403 mengakhiri sesi. Session dan kunci demo disimpan melalui flutter_secure_storage. Catatan demo dipertahankan saat berganti akun. Unggahan tidak dimasukkan ke snapshot JSON.

**Optimasi.** Daftar panjang dibangun bertahap. Pencarian karyawan memiliki jeda 320 ms. Riwayat dan daftar karyawan ditambah 25 baris sekali muat. HRD menyegarkan dashboard setiap 60 detik saat halaman aktif, API mendukung validasi ETag. Bukti dibaca saat dibuka. Selfie dan bukti foto dikompresi di isolate, sisi maksimum 1280 px dan batas 600 KiB. PDF maksimal 2 MiB dengan pratinjau delapan halaman pertama. Kuota lampiran demo per instalasi 64 MiB.

## 3. Login, logout dan dashboard

[Riverpod](lib/features/auth/controller.dart) mengelola sesi serta data. [go_router](lib/core/router/router.dart) menjaga akses halaman HRD dan karyawan. Ketuk avatar atau menu **Lainnya** untuk keluar. Konfirmasi akan membersihkan penyimpanan sesi, cache gambar, salinan sementara slip yang dibagikan, dan riwayat navigasi. PDF yang sengaja disimpan pengguna tetap ada.

- [HRD](lib/features/dashboard_hrd/dashboard.dart) melihat jumlah karyawan aktif, kehadiran, keterlambatan, sakit dan shift terjadwal, meninjau izin, serta melihat aktivitas terbaru. Sentuh batang grafik atau bagian diagram donat untuk melihat angka. Ubah rentang tren dan kelompok payroll.
- [Karyawan](lib/features/dashboard_karyawan/dashboard.dart) melihat jam WIB, shift, status presensi, ringkasan bulan berjalan, slip, dan pengumuman. Tombol presensi berubah mengikuti status.

## 4. Operasional

<p>
<img src="docs/screens/shift.png" width="30%" alt="Jadwal mingguan">
<img src="docs/screens/payroll.png" width="30%" alt="Draf payroll">
<img src="docs/screens/slip.png" width="30%" alt="Slip terbit">
</p>

- [Shift](lib/features/shift) mencakup master, toleransi dan penugasan harian, tujuh hari mulai tanggal acuan, atau satu bulan kalender. Pola dasar berlaku Senin–Jumat. Penugasan eksplisit juga menjadikan akhir pekan sebagai hari kerja. Tanda (+1) berarti selesai keesokan hari.
- [Presensi](lib/features/attendance) memakai GPS dan kamera dengan preferensi lensa depan. Demo memakai pusat contoh di Jakarta dengan radius 150 m. Gunakan **Simulasi di kantor** jika sedang berada di luar radius. Selfie tetap diperlukan, jadi gunakan objek contoh yang tidak sensitif. Saat pertama dibuat, akun EMP001 dijadwalkan sesuai jam pada hari itu. Untuk hari berikutnya ubah penugasan lewat HRD bila perlu.
- [Izin sakit](lib/features/sick_leave) memerlukan tanggal, keterangan dan bukti. Status mencakup menunggu, disetujui dan ditolak. Penolakan memerlukan alasan. Hindari unggahan sensitif pada demo.
- [Karyawan](lib/features/employees) mendukung tambah, penyuntingan, perubahan shift default dan penonaktifan. HRD dapat mengisi atau mengganti password awal minimal 10 karakter. Biarkan kosong saat mengedit untuk mempertahankan password yang ada.
- [Pengumuman](lib/features/announcements) mendukung tanggal berlaku, kategori, isi dan lampiran. Tanda belum dibaca disimpan per akun.

## 5. Payroll dan slip PDF

Masuk sebagai HRD → **Payroll**. Pilih bulan dan tahun. Ketuk nama untuk rincian dan koreksi. Draf bersifat sementara sampai difinalisasi. Pada data awal, bulan sebelumnya sudah diterbitkan. Gunakan dua bulan sebelum bulan berjalan untuk mencoba penerbitan. Periode berjalan hanya untuk pratinjau. Pengajuan yang belum diputuskan dan presensi yang masih terbuka harus diselesaikan terlebih dahulu.

[Perhitungan](lib/features/payroll/calculator.dart) memakai asumsi demo berikut.

- Gaji bruto = gaji pokok bulanan + tunjangan tetap + pembulatan (total menit lembur × tarif per jam ÷ 60) + bonus.
- Potongan = nominal BPJS dan pajak bulanan + jumlah terlambat × tarif + hari alpha × tarif + koreksi lain.
- Gaji bersih = bruto dikurangi potongan. Nilai negatif ditolak saat finalisasi. BPJS dan pajak adalah angka masukan HRD. Belum ada kalkulasi tarif peraturan, prorata, kalender libur nasional atau transfer bank.
- Keterlambatan dihitung dalam menit penuh dari awal shift jika melewati toleransi. Pulang cepat dicatat tanpa potongan tambahan. Lembur dihitung dari akhir shift. Izin disetujui pada hari kerja menghapus alpha. Shift lintas malam tercatat pada tanggal mulai.
- Slip terbit menyimpan angka final. Buka **Lainnya → Slip gaji** untuk mengunduh atau membagikan [PDF](lib/features/payroll/document.dart). Periksa penerima sebelum membagikan.

## 6. Build dan signing

[Workflow Android](.github/workflows/build-android.yml) berjalan saat push ke main dan release, kecuali perubahan dokumentasi saja. Jalankan manual melalui **Actions → Build RHRIS Android → Run workflow**. Centang appbundle untuk menambahkan AAB. Artefak disimpan tujuh hari. Tidak ada tahap deploy ke VPS.

[Ikuti panduan keystore](docs/SIGNING.md) untuk menyiapkan KEYSTORE_BASE64, KEY_ALIAS, KEY_PASSWORD dan STORE_PASSWORD. Jika belum lengkap, artefak release ditandatangani dengan kunci debug dan hanya sesuai untuk pengujian. Jangan memakai build demo untuk data perusahaan sungguhan.
