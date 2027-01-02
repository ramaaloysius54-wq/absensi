# RHRIS

[![Build Android](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml/badge.svg)](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml)

[![API dan Kubernetes](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/backend-production.yml/badge.svg)](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/backend-production.yml)

**RHRIS 2** menghubungkan aplikasi Android Flutter dengan API Fastify dan MySQL 8.4. Sesi, presensi, izin, jadwal, pengumuman, KPI dan payroll disimpan melalui server. Aplikasi memerlukan jaringan dan alamat HTTPS. Akun serta catatan uji hanya ada di folder `test`.

<p>
<img src="docs/screens/login.png" width="30%" alt="Masuk ke RHRIS">
<img src="docs/screens/employee.png" width="30%" alt="Beranda karyawan">
<img src="docs/screens/hrd.png" width="30%" alt="Beranda HRD">
</p>

<p>
<img src="docs/screens/register.png" width="30%" alt="Registrasi HRD">
<img src="docs/screens/reports.png" width="30%" alt="Rekap bulanan">
<img src="docs/screens/kpi.png" width="30%" alt="Penilaian karyawan">
</p>

Tangkapan layar dibuat oleh pengujian widget dengan data fiktif. Instalasi awal memiliki tiga shift tanpa akun karyawan.

APK universal memerlukan Android 7.0 (API 24) ke atas pada ARMv7, ARM64 atau x86_64. [Pengujian kompatibilitas](docs/TESTING.md#kompatibilitas-apk-android) menggunakan emulator API 24–37 dengan APK yang sama. Periksa [hasil GitHub Actions](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/android-compatibility.yml) sebelum distribusi.

## Langkah pertama

1. Ikuti [panduan deploy](docs/DEPLOY.md) untuk menjalankan [API](docs/API.md) dengan database MySQL `hris`. Tanpa domain, kosongkan `API_URL` dan jalankan workflow backend lalu Android. Kedua workflow menggunakan alamat IP yang sama dan sertifikat khusus RHRIS. Pastikan `GET /v1/readyz` berhasil lewat HTTPS.
2. Unduh artefak **RHRIS-Android** dari [Actions](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml). Pasang `RHRIS-release.apk`. Jika konfigurasi VPS belum lengkap, APK meminta server HTTPS manual dan belum memiliki sertifikat VPS. Lengkapi konfigurasi dan jalankan ulang build sebelum memakai mode IP.
3. Ketuk **Daftar sebagai HRD**, isi nama, NIK, email kerja dan password (10–128 karakter). Ketuk **Daftar HRD sekarang**. Permohonan berlaku tujuh hari.
   - Untuk akun pertama, ketuk **Salin ID**. Pemilik repo membuka [Aktifkan HRD pertama](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/activate-hrd.yml), memilih **Run workflow** pada `main`, lalu menempelkan ID pendaftaran miliknya di `request_id`. Setelah berhasil, masuk dengan email atau NIK dan password. Masuk saat masih menunggu akan menampilkan ID kembali.
   - Jika HRD sudah aktif, HRD tersebut memeriksa identitas dan memilih **Setujui** atau **Tolak** di **Profil → Pendaftaran HRD**.
4. HRD membuka **Profil → Lokasi kantor**, menentukan titik dan radius, lalu **Tambah staf** untuk menerbitkan akun karyawan. Hanya HRD yang dapat mengatur komponen gaji, menilai, dan melihat keseluruhan data tim.
5. Karyawan masuk dengan NIK atau email. Gunakan GPS dan kamera depan untuk mencatat kehadiran. Jam server menjadi acuan dengan kalender WIB. Keluar melalui profil untuk menghapus sesi lokal dan meminta pencabutan sesi server.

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

## 2. Data dan akses

[API Node.js](backend/src) menggunakan koneksi MySQL terbatas, kueri terparameterisasi dan transaksi. [Klien Dio](lib/core/network/security.dart) menangani pembaruan sesi serentak, request ID dan percobaan ulang GET. Token disimpan di penyimpanan aman Android. Waktu akses 15 menit, pembaruan bergilir berlaku 14 hari. Foto dan PDF hanya dibaca ketika diminta.

## 3. Antarmuka

Flutter 3.38.9, Material 3, Riverpod, go_router dan fl_chart. Panel utama menampilkan presensi hari ini. Kartu rekap dan KPI berlaku untuk bulan berjalan. Ketuk untuk memilih bulan lain. HRD dapat mencari nama, NIK, atau departemen dan mengunduh CSV hasil filter. Karyawan hanya menerima datanya sendiri.

## 4. Operasional

- Jadwal default berlaku Senin–Jumat sejak tanggal masuk. Penugasan eksplisit 1–31 hari juga dapat mengaktifkan akhir pekan. Shift lintas tengah malam memakai tanggal mulai. Check-in tersedia maksimal dua jam sebelum shift sampai sebelum jam selesai.
- Rekap meliputi hadir, jumlah dan menit terlambat, sakit disetujui, alpha setelah shift selesai, pulang cepat, lembur, serta check-out terbuka.
- Nilai KPI 0–100 diberikan HRD per karyawan per bulan. Skor dibulatkan dari target 40%, kualitas kerja 35%, dan kerja sama 25%. Nilai yang belum diisi dikecualikan dari rata-rata. Perubahan tampil saat data karyawan dimuat ulang.
- Foto JPEG maksimal 600 KiB, PDF maksimal 2 MiB. Pengajuan sakit menyertakan bukti. Pengumuman dapat diberi lampiran, kategori dan rentang berlaku.

## 5. Payroll

Draf memakai gaji pokok bulanan, tunjangan, tarif lembur prorata menit dan bonus. Potongan dihitung dari tarif per kejadian terlambat, hari alpha, BPJS, pajak dan koreksi. BPJS dan pajak adalah nominal masukan HRD. Kebijakan perusahaan, hari libur, prorata dan ketentuan pajak perlu dikonfirmasi sebelum pembayaran. KPI terpisah dari gaji.

Draf tersedia untuk bulan berjalan dan dua bulan sebelumnya, slip terbit ditampilkan selama 12 bulan. Tinjau presensi dan izin terlebih dahulu. Server menghitung ulang total, menolak selisih, memeriksa periode telah selesai dan mengunci slip terbit dalam satu transaksi. PDF dapat disimpan atau dibagikan lewat Android.

## 6. Pengembangan

Lihat [pengujian](docs/TESTING.md) dan [penandatanganan Android](docs/SIGNING.md). Tanpa empat secret penandatanganan, APK release memakai kunci debug untuk uji internal. Gunakan keystore tetap sebelum distribusi.
