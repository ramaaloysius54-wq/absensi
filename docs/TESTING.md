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

Suite memeriksa registrasi dan undangan sekali pakai, rotasi sesi, penonaktifan, batas peran, lokasi, pengulangan check-in, ETag, akses bukti, izin, pengumuman, KPI, rekap, koreksi dan pembatalan transaksi payroll ketika perhitungan berbeda.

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
2. Buat akun HRD awal dan undangan kedua. Periksa undangan yang telah dipakai ditolak. Atur titik kantor. Buat dua karyawan uji dengan NIK berbeda di lingkungan pengujian.
3. Coba izin GPS ditolak, GPS kurang akurat, di luar radius dan di dalam radius. Uji kamera depan dan pembatalan kamera. Pastikan waktu di server sesuai shift dan hanya satu check-in tercatat.
4. Kirim bukti sakit JPEG dan PDF. HRD memeriksa pratinjau serta memberi keputusan. Segarkan data karyawan kedua dan pastikan bukti maupun KPI milik karyawan pertama tidak muncul.
5. Cek perubahan periode, pencarian, CSV, slip PDF dan menu berbagi dengan aplikasi Android lain. Cocokkan perhitungan dengan kebijakan penggajian perusahaan sebelum menyetujui slip.
6. Periksa restart pod, koneksi MySQL, masa berlaku sertifikat, ruang tersisa, dan uji pemulihan cadangan di lingkungan terpisah.

## Verifikasi APK Android 13

Untuk versi 2.0.1, APK universal menggunakan pustaka native terkompresi. Instalasi mengekstrak pustaka untuk arsitektur perangkat. Paket produksi tetap memakai ID `com.rhris.app`. GitHub Actions memeriksa checksum, isi ZIP, arsitektur ARM64, ARMv7 dan x86_64, alignment, serta tanda tangan v1, v2 dan v3 sebelum mengunggah artefak. Kunci debug otomatis tetap bersifat sementara. Untuk pembaruan berkelanjutan, siapkan [keystore tetap](SIGNING.md).

Workflow menggunakan emulator x86_64 Android 13 yang kosong di runner. Proses menginstal APK, membuka layar masuk, memeriksa teks Flutter dan memasang ulang file yang sama. Pengujian tidak membuat akun HRD atau mengirim data ke API. Verifikasi kamera dan lokasi masih memerlukan perangkat fisik.

Jika pertama kali memasang lewat HP, unduh seluruh file. Ekstrak ZIP dengan pengelola berkas, lalu buka APK di folder hasil ekstraksi. Jangan mengubah ekstensi ZIP menjadi APK. Bandingkan ukuran unduhan dengan ukuran yang tercantum atau periksa `SHA256SUMS` di artefak. Jika Android masih menolak paket, catat pesan lengkap dari pemasang dan ukuran APK. Untuk perangkat uji yang memang terhubung ke ADB, jalankan `adb install --no-streaming RHRIS-release.apk` di folder APK untuk melihat kode kegagalannya. Hindari menghapus aplikasi atau data sebelum memastikan penyebabnya.
