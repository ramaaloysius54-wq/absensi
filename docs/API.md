# Kontrak API RHRIS v1

Proyek ini memuat klien HTTP dan repository demo. Implementasi server, database pusat, penyimpanan objek dan konfigurasi kantor produksi dikelola terpisah. Semua endpoint di bawah relatif terhadap `API_URL`.

```bash
flutter run --dart-define=API_URL=https://api.example.com/v1/
flutter build apk --release --dart-define=API_URL=https://api.example.com/v1/
```

Ganti host contoh dengan alamat server sebenarnya. Gunakan HTTPS tanpa pengalihan. Kosongkan API_URL untuk demo. Jika server tidak tersedia, mode API melaporkan kesalahan dan tidak beralih ke akun contoh.

## Transport dan identitas

Semua respons data memakai JSON UTF-8. Gunakan ID opak yang aman dalam satu segmen URL, waktu kejadian ISO 8601 UTC, tanggal kerja YYYY-MM-DD dalam Asia/Jakarta, periode YYYY-MM, nominal integer rupiah, jam shift dalam menit sejak 00.00 WIB. Akun yang valid memiliki role tepat `hrd` atau `employee`. ID sesi karyawan harus cocok dengan salah satu Employee.id.

| Metode dan jalur | Pengguna | Payload atau hasil |
| --- | --- | --- |
| POST auth/login | Publik | username berupa email atau NIK, password. Menghasilkan Session |
| POST auth/refresh | Pemegang refresh token | refresh. Rotasi dan hasil Session baru dengan id serta role yang sama |
| POST auth/logout | Sesi aktif | Bearer dan refresh. Cabut keluarga token, balas 204 |
| GET workspace | Kedua peran | Snapshot sesuai hak akses, HTTP 200 atau 304 bila ETag cocok |
| GET files/{id} | Pemilik bukti, HRD berwenang atau penerima pengumuman | image/jpeg atau application/pdf, tanpa redirect |
| POST employees/save | HRD | employee berisi Employee, password awal wajib saat membuat dan opsional saat mengubah |
| POST shifts/save | HRD | Objek Shift |
| POST shifts/assign | HRD | employee, shift, start, end |
| POST attendance/in dan attendance/out | Karyawan | latitude, longitude, accuracy dan shift beserta selfie JPEG |
| POST sick/request | Karyawan | start, end, reason beserta bukti JPEG atau PDF |
| POST sick/review | HRD | id, approve boolean, note wajib jika menolak |
| POST announcements/create | HRD | title, category, body, start, end dan lampiran opsional |
| POST announcements/read | Kedua peran | id. Tambahkan pemilik token ke daftar pembaca |
| POST payroll/publish | HRD | period, adjustments berupa peta ID pegawai ke bonus dan deduction |

Contoh Session setelah login atau refresh

```json
{"id":"e001","role":"employee","access":"<access-token>","refresh":"<refresh-token>"}
```

Semua operasi sesudah login memakai Authorization Bearer, kecuali refresh yang memakai token di body. Setiap request memakai X-Request-ID. Mutasi data memiliki Idempotency-Key yang dipertahankan saat replay 401. Simpan hasil berdasarkan tenant, subjek, endpoint dan kunci dengan TTL terbatas. Tolak pemakaian ulang kunci dengan isi berbeda. Gunakan HTTP 200, 201 atau 204 untuk mutasi sukses. Klien lalu menyegarkan data.

Dengan berkas, gunakan multipart/form-data. Bagian `payload` adalah JSON yang diubah menjadi string, sedangkan `file` berisi byte JPEG atau PDF. Tanpa berkas, gunakan body JSON langsung. Pada pembacaan, gunakan 401 untuk token kedaluwarsa, 403 untuk akses dilarang, 409 untuk konflik, 422 untuk kesalahan data, dan 429 beserta Retry-After untuk pembatasan. Jangan kirim stack trace atau informasi gaji di respons kesalahan.

## Snapshot

Definisi tipe lengkap, nama field dan tipe yang dibaca klien ada di [models.dart](../lib/shared/models/models.dart). Semua properti wajib ada. Gunakan string kosong untuk outAt, outFile, note dan referensi lampiran yang belum ada. Gunakan array kosong jika koleksi tidak berisi data. Contoh ini dapat dibaca oleh akun e001.

```json
{
  "office":{"latitude":-6.175392,"longitude":106.827153,"radius":150.0},
  "employees":[{
    "id":"e001","name":"Raka Pratama","nik":"EMP001","email":"pegawai001@rhris.test",
    "phone":"080000000001","department":"Teknologi","title":"Mobile Developer",
    "shift":"am","joined":"2025-01-01","active":true,"salary":5600000,"allowance":650000,
    "overtimeRate":35000,"lateFine":20000,"absentFine":150000,"bpjs":100000,"tax":50000
  }],
  "shifts":[{"id":"am","name":"Pagi","start":480,"end":960,"grace":10}],
  "roster":[],"attendance":[],"sick":[],"notices":[],"slips":[]
}
```

Karyawan menerima hanya profil, jadwal pribadi, presensi, izin dan slip miliknya. Saring pengumuman berdasarkan masa berlaku dan tampilkan hanya ID pembaca sendiri. Untuk HRD, batasi akses menurut badan usaha dan lingkup kewenangannya. Sertakan referensi shift yang digunakan semua profil. Pastikan histori per bulan yang disediakan lengkap. Klien memakai tanggal terkecil di histori sebagai batas awal pratinjau. Kirim slip terbit sebagai snapshot tetap.

## Kontrol wajib pada implementasi server

- Verifikasi sesi, status akun, peran, tenant serta hak atas setiap objek dan unduhan. Abaikan identitas karyawan yang dikirim sebagai pengganti subjek sesi. Gunakan hash password adaptif dari library terawat, token akses berumur pendek, rotasi refresh sekali pakai dan revokasi sesi. Batasi percobaan login per akun dan IP dengan respons seragam.
- Terapkan daftar field yang diizinkan, batas panjang, jenis data, validasi rentang dan FK. Batasi ukuran sebelum menerima upload. Verifikasi tipe dari isi. Re-encode foto, pindai lampiran, batasi halaman dan resolusi PDF. Jangan menerima URL eksternal sebagai referensi bukti.
- Ambil timestamp dari jam server tersinkronisasi. Tentukan hari kerja dan shift di server, cek koordinat terhadap radius kantor tersimpan, akurasi, status izin dan urutan check-in/out. Kunci transaksi per karyawan dan tanggal kerja. Terapkan unique constraint untuk presensi ganda. Abaikan timestamp, hasil hitung, jarak dan flag simulasi dari klien. Koordinat ponsel sendiri tidak membuktikan keberadaan fisik.
- Saat publikasi, periksa seluruh hari dan shift lintas tanggal sudah berakhir, tolak izin tertunda atau sesi terbuka, lalu hitung ulang dari master historis di server. Hanya bonus dan koreksi yang masuk dari HRD. Gunakan transaksi atomik serta keunikan per karyawan dan periode. Audit keputusan dan koreksi tanpa menyimpan token, foto atau isi keluhan di log.
- Batasi laju baca, unggah dan mutasi per identitas. Atur kuota per tenant. Simpan foto dan PDF di object storage privat dengan ID acak, enkripsi saat disimpan dan masa retensi sesuai kebijakan organisasi. Simpan metadata saja di database. Bersihkan unggahan gagal dan objek tanpa referensi. Jangan menghapus bukti yang masih wajib disimpan.
- Untuk mengendalikan bandwidth, dukung gzip, ETag privat per pengguna dan If-None-Match pada snapshot. Saat 304, kirim body kosong. Gunakan indeks gabungan tenant, employee, date atau period. Pisahkan lampiran dari snapshot. Versi klien ini memuat satu snapshot metadata dan melakukan pagination tampilan secara lokal. Untuk data besar, rencanakan perubahan kontrak serta klien ke agregasi server dan pagination berbasis cursor sebelum memperluas penggunaan.

Rujukan tersedia di [OWASP REST Security](https://cheatsheetseries.owasp.org/cheatsheets/REST_Security_Cheat_Sheet.html), [Android Photo Picker](https://developer.android.com/training/data-storage/shared/photopicker) dan [Geolocator](https://pub.dev/packages/geolocator).
