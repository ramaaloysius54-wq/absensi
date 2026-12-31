# Verifikasi RHRIS

## Pemeriksaan otomatis

Jalankan dari root dengan Flutter 3.38.9.

```bash
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test tool/icons.dart
flutter analyze --no-pub
flutter test --no-pub -r expanded
flutter test --no-pub --dart-define=CAPTURE=true test/screens_test.dart
flutter build apk --release --no-pub
```

Perintah CAPTURE menghasilkan PNG di direktori screenshots dari widget Flutter dengan data fiktif. Gambar README berasal dari render ini. Angka berubah sesuai WIB ketika fixture dibuat.

| Berkas | Cakupan |
| --- | --- |
| [domain_test.dart](../test/domain_test.dart) | Role, data pribadi, akun baru, penonaktifan, tanggal lintas bulan, jam kerja, lembur, geofence, selfie wajib, izin dan tinjauan, penjadwalan, pengumuman, payroll dan byte PDF |
| [network_test.dart](../test/network_test.dart) | Enam 401 bersamaan, ID stabil, 403, batas retry, lintas origin dan larangan mengulang POST transien |
| [screens_test.dart](../test/screens_test.dart) | Login dua peran, pergantian rute utama, grafik, slip, konfirmasi logout dan penghapusan sesi. Lebar 320 piksel logis saat tes dan 393 saat capture |

## Uji di perangkat sebelum distribusi

Pemeriksaan berikut perlu Android nyata beserta izin, aplikasi kamera, penyedia dokumen dan backend yang hendak dipakai. Hasil tes otomatis tidak mencakup sensor fisik atau respons server produksi.

1. Pasang APK dan cek ikon, splash, nama aplikasi serta package. Masuk sebagai karyawan, hentikan aplikasi, lalu buka lagi untuk memeriksa pemulihan sesi. Keluar dan pastikan tombol Kembali tidak membuka slip.
2. Tolak izin lokasi, matikan GPS, aktifkan kembali dan uji posisi di dalam maupun di luar radius. Pilih kamera depan, batalkan pengambilan, ulangi dan submit. Uji rotasi, kondisi cahaya rendah dan batas jam shift. Beberapa aplikasi kamera Android dapat mengabaikan preferensi lensa depan.
3. Di mode demo gunakan tombol simulasi bila jauh dari lokasi contoh. Pastikan tombol tersebut tidak tersedia di build API. Uji dua presensi bersamaan terhadap server uji dan periksa hanya satu pencatatan disetujui.
4. Buat pegawai, coba login melalui NIK, ubah shift dan periksa jadwal. Nonaktifkan lalu pastikan login ditolak. Tinjau izin dengan gambar dan PDF, periksa zoom serta penolakan tanpa catatan.
5. Terbitkan pengumuman beserta lampiran dan periksa periode berlaku serta status baca pada akun lain. Cek juga perubahan tanggal pada tengah malam WIB.
6. Bandingkan rincian draf dengan sumber presensi, koreksi bonus dan potongan, finalisasi bulan tertutup sekali saja, lalu simpan dan bagikan slip ke tujuan uji. Pastikan data numerik pada PDF sesuai halaman slip.
7. Uji API di staging dengan dua akun dari tenant berbeda. Pastikan akses antarpemilik ditolak, waktu server diutamakan, sesi kedaluwarsa dipulihkan, cache dibersihkan saat logout dan server menghasilkan 304 untuk data yang belum berubah.
8. Verifikasi sertifikat APK dan checksum sebelum distribusi. Jangan salin data medis atau gaji asli ke fixture, tangkapan layar, issue maupun log.
