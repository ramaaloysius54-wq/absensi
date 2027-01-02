# Pengujian RHRIS

## Android

Gunakan Flutter 3.38.9 dan JDK 17.

```bash
flutter pub get --enforce-lockfile
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub --dart-define=CAPTURE=true test/screens_test.dart -r expanded
```

Pengujian memeriksa guard, waktu WIB dan lembur lintas hari, pembaruan token serentak, logout, validasi alamat server, ekspor CSV, PDF serta widget di layar sempit. Mode CAPTURE menulis tangkapan layar Flutter ke folder lokal `screenshots`. Semua fixture karyawan ada di bawah `test`. APK memakai API dan tidak menyertakan menu simulasi.

## API

Gunakan instance MySQL 8.4 sementara yang hanya mendengarkan loopback. Pengujian harus mendapat database `hris` kosong dengan akun khusus tes. Pengujian membuat tabel dan transaksi. Jangan gunakan instance perusahaan. Cara termudah menjalankan seluruh pengujian adalah [workflow backend](../.github/workflows/backend-production.yml) yang menyediakan MySQL sementara. Pada mesin pengembangan dengan data MySQL uji terpisah, muat `MYSQL_USER` dan `MYSQL_PASSWORD` melalui pengelola rahasia dan gunakan kunci publik tepercaya milik server uji.

```bash
cd backend
npm ci
export MYSQL_HOST=127.0.0.1
export MYSQL_SERVER_PUBLIC_KEY="$(openssl pkey -pubin -in /path/to/test-mysql/public_key.pem -pubout)"
npm test
```

Suite memeriksa pendaftaran HRD, pendaftaran awal serentak, login pendaftar pertama dari versi sebelumnya, penolakan, status menunggu dan pembatasan akses, rotasi sesi, penonaktifan, batas peran, lokasi, pengulangan check-in, ETag, akses bukti, izin, pengumuman, KPI, rekap, koreksi dan pembatalan transaksi payroll ketika perhitungan berbeda.

## Deployment

```bash
python3 -m pip install PyYAML==6.0.3
python3 deploy/test_render.py
bash -n deploy/remote.sh
bash -n deploy/upload.sh
actionlint .github/workflows/*.yml
```

Workflow memeriksa sertifikat dengan IP SAN dari CA uji dan menjalankan container non-root pada filesystem read-only dan memeriksa respons readiness dengan MySQL. Verifikasi VPS memerlukan job **Deploy API to VPS** berstatus sukses serta pemeriksaan eksternal melalui HTTPS. Status *skipped* berarti tidak ada deployment dari run tersebut.

## Pemeriksaan di Android fisik sebelum dipakai tim

1. Pasang APK yang ditandatangani dengan keystore perusahaan. Uji login dengan server HTTPS. Tutup dan buka aplikasi lalu keluar. Periksa tombol kembali tidak membuka data lama.
2. Daftarkan HRD pertama dengan empat kolom. Pastikan dasbor langsung tampil. Ajukan akun HRD kedua dan verifikasi bahwa akun tersebut baru bisa masuk setelah disetujui melalui profil HRD aktif. Atur titik kantor. Buat dua karyawan uji dengan NIK berbeda di lingkungan pengujian.
3. Coba izin GPS ditolak, GPS kurang akurat, di luar radius dan di dalam radius. Uji kamera depan dan pembatalan kamera. Pastikan waktu di server sesuai shift dan hanya satu check-in tercatat.
4. Kirim bukti sakit JPEG dan PDF. HRD memeriksa pratinjau serta memberi keputusan. Segarkan data karyawan kedua dan pastikan bukti maupun KPI milik karyawan pertama tidak muncul.
5. Cek perubahan periode, pencarian, CSV, slip PDF dan menu berbagi dengan aplikasi Android lain. Cocokkan perhitungan dengan kebijakan penggajian perusahaan sebelum menyetujui slip.
6. Periksa restart pod, koneksi MySQL, masa berlaku sertifikat, ruang tersisa, dan uji pemulihan cadangan di lingkungan terpisah.

## Kompatibilitas APK Android

Paket universal `com.rhris.app` membutuhkan Android 7.0 (API 24) atau lebih baru dan prosesor ARMv7, ARM64 atau x86_64. Pustaka native dikompresi dalam APK. Sistem mengekstrak pustaka yang sesuai ketika memasang. Flutter serta plugin kamera dalam proyek ini menetapkan API 24 sebagai batas bawah. Jangan menurunkan angka itu di manifest tanpa mengganti dependensi dan menguji hasilnya.

### Proses pengujian

1. [Build RHRIS Android](../.github/workflows/build-android.yml) memeriksa checksum, isi ZIP, manifest, kode versi, tanda tangan dan keselarasan APK. Skrip [check-native.py](../tool/check-native.py) mencocokkan arsitektur ELF setiap pustaka dengan direktorinya. Untuk pustaka 64-bit, tiap segmen LOAD harus memiliki alignment setidaknya 16 KiB.
2. [verify-apk.sh](../tool/verify-apk.sh) memulai satu pemeriksaan tanda tangan dari API 23 agar pemeriksa JAR v1 ikut berjalan. Pemeriksaan v2 dan v3 serta verifikasi tiap API 24 hingga 37 dilakukan juga. Angka 23 hanya untuk verifikasi tanda tangan. Batas instalasi APK tetap API 24.
3. Setelah artefak diunggah, [RHRIS Android compatibility](../.github/workflows/android-compatibility.yml) mengambil file yang sama dan mencatat SHA-256. Setiap job emulator x86_64 membandingkan checksum, mengecek versi OS aktual, menjalankan instalasi bersih, membuka MainActivity, menunggu teks halaman masuk Flutter dan memasang ulang APK yang sama.
   Jika UI Automator belum membaca teks Flutter, pengujian memeriksa jendela aktif dan membaca judul serta teks formulir dari layar emulator menggunakan Tesseract. Gambar hanya diproses di memori runner. Jika kedua pemeriksaan belum berhasil dan proses aplikasi masih hidup, pengujian mencoba satu kali lagi dengan membuka ulang aplikasi tanpa menghapus data. Aplikasi yang berhenti sendiri, teks masuk yang tetap hilang, atau kegagalan pemasangan akan menggagalkan job.
4. Tunggu hasil semua job sebelum mendistribusikan artefak. Gagal mengunduh system image atau boot emulator berarti perangkat uji belum siap. Lihat langkah instalasi dan kode kegagalan Android untuk membedakannya dari penolakan APK.

| Versi Android | API |
| --- | --- |
| 7.0 dan 7.1 | 24, 25 |
| 8.0 dan 8.1 | 26, 27 |
| 9, 10, 11 | 28, 29, 30 |
| 12 dan 12L | 31, 32 |
| 13, 14, 15, 16, 17 | 33, 34, 35, 36, 37 |

Pengujian ini berhenti di layar masuk. Uji kamera, lokasi, koneksi ke server, penyimpanan aman, pembaruan dari versi lain dan perilaku ROM produsen harus dilakukan terpisah. Tanda tangan debug dari runner bisa berbeda antar-build. Gunakan [keystore tetap](SIGNING.md) untuk pembaruan berkelanjutan.

### Menguji ulang APK

Untuk menguji artefak yang sudah ada, pilih **Actions → RHRIS Android compatibility → Run workflow**. Masukkan ID run dari URL build Android di cabang yang dipilih atau kosongkan untuk build sukses terbaru. Artefak GitHub tersedia selama tujuh hari. Jika kedaluwarsa, jalankan **Build RHRIS Android**. Push yang terbatas pada workflow dan skrip pemeriksaan Android akan menguji ulang APK. Jalankan build manual setelah mengubah konfigurasi packaging atau signing.

Di Linux dengan Android SDK Build Tools, binutils dan Python 3, ekstrak artefak ke folder `dist` di root repositori. Sesuaikan angka dengan versionCode APK yang diuji.

```bash
APK_BUILD_NUMBER=9 bash tool/verify-apk.sh dist/RHRIS-release.apk
```

### Jika pemasangan ditolak

Jika pertama kali memasang lewat HP, unduh seluruh file. Ekstrak ZIP dengan pengelola berkas, lalu buka APK di folder hasil ekstraksi. Jangan mengubah ekstensi ZIP menjadi APK. Bandingkan ukuran unduhan dengan ukuran yang tercantum atau periksa `SHA256SUMS` di artefak. Jika Android masih menolak paket, catat pesan lengkap dari pemasang dan ukuran APK. Untuk perangkat uji yang memang terhubung ke ADB, jalankan `adb install --no-streaming RHRIS-release.apk` di folder APK untuk melihat kode kegagalannya. Hindari menghapus aplikasi atau data sebelum memastikan penyebabnya.
