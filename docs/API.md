# API RHRIS 2

Server di [backend](../backend) menggunakan Node.js 24, Fastify, Zod dan MySQL 8.4. Semua rute aplikasi memakai awalan `/v1`. Akses dari Android wajib melalui HTTPS tanpa redirect. [Panduan produksi](DEPLOY.md) menjelaskan pengaturan VPS, TLS, dan GitHub Actions.

## Memulai

Siapkan akun aplikasi MySQL dengan hak terbatas pada `hris` sesuai [panduan](DEPLOY.md). Gunakan variabel lingkungan yang diberikan melalui pengelola rahasia. Jangan menyimpan kredensial ke Git. Untuk pengembangan di sistem Linux yang memiliki MySQL lokal, jalankan dari terminal privat.

```bash
cd backend
npm ci
export MYSQL_HOST=localhost MYSQL_SOCKET=/run/mysqld/mysqld.sock MYSQL_USER=rhris_app
read -rsp "Password MySQL: " MYSQL_PASSWORD && echo
export MYSQL_PASSWORD
npm start
```

Container mendengarkan port 8080. Dalam mode IP, API melayani HTTPS sendiri melalui NodePort 30443. Bila memakai domain, letakkan API di jaringan privat di belakang satu reverse proxy tepercaya. Rute internal `GET /healthz` memeriksa proses dan `GET /readyz` memeriksa koneksi database. Rute `GET /v1/readyz` menyediakan pemeriksaan eksternal yang hanya mengembalikan status. Startup membuat database `hris` bila belum ada dan pengguna memiliki izin, kemudian membuat tabel `rh_*` secara idempoten dan menyiapkan shift Pagi, Siang, Malam dengan toleransi 10 menit bila tabel shift kosong.

## Kontrak

Pendaftaran HRD pertama di instalasi kosong menghasilkan HTTP 201 dengan sesi aktif. Pembuatan akun, penandaan instalasi dan penerbitan sesi terjadi dalam satu transaksi dengan kunci baris `rh_state`. Jika masih ada permohonan dari versi terdahulu, hanya pemilik permohonan terlama yang belum kedaluwarsa bisa menyelesaikan aktivasi awal dengan password yang benar melalui login atau pengiriman ulang data yang sesuai (HTTP 200).

Pendaftaran tambahan dan login pemohon yang masih menunggu menghasilkan HTTP 202 `{status: "pending", id, first: false}` tanpa sesi. HRD aktif memverifikasi identitas dan menyetujui atau menolak di aplikasi. Permohonan berlaku 7 hari, maksimal 100 permohonan tertunda.

Login akun aktif dan refresh mengembalikan `{id, role, access, refresh}`. Gunakan header `Authorization: Bearer <access>` pada permintaan terautentikasi. Token disimpan di server dalam bentuk ringkasan SHA-256. Masa berlaku akses 15 menit, masa berlaku refresh 14 hari. Setelah refresh berhasil, gunakan pasangan baru. Perubahan password dan nonaktivasi mencabut semua sesi karyawan tersebut.

| Metode dan rute | Akses | Isi atau hasil |
| --- | --- | --- |
| POST /auth/register-hrd | Publik, akses terkontrol | name, nik, email, password. Peran ditentukan server |
| POST /auth/login | Publik | username berupa email atau NIK, password |
| POST /auth/refresh | Pemilik sesi | refresh |
| POST /auth/logout | Pemilik sesi | refresh, hasil 204 |
| GET /hrd/requests | HRD | Daftar pendaftaran yang menunggu persetujuan |
| POST /hrd/requests/review | HRD | id, approve (boolean). Persetujuan mengaktifkan akun, penolakan menghapus permohonan |
| GET /workspace | Sesi aktif | name, office, employees, shifts, roster, attendance, sick, notices, slips, kpis |
| GET /reports?month=YYYY-MM | Sesi aktif | Rekap rows dan kpis sesuai peran |
| GET /files/:key | Pemilik, HRD, atau pembaca pengumuman aktif | JPEG atau PDF |
| POST /office/save | HRD | latitude, longitude, radius dalam meter dari 25 sampai 2.000 |
| POST /employees/save | HRD | employee sesuai model Flutter dan password wajib bagi akun baru |
| POST /shifts/save | HRD | id, name, start, end, grace. Semua waktu dalam menit |
| POST /shifts/assign | HRD | employee, shift, start, end. Rentang inklusif maksimal 31 hari |
| POST /attendance/in atau /attendance/out | Karyawan | latitude, longitude, accuracy, shift, selfie JPEG wajib |
| POST /sick/request | Karyawan | start, end, reason, bukti wajib |
| POST /sick/review | HRD | id, approve, note. Alasan wajib saat ditolak |
| POST /announcements/create | HRD | title, category, body, start, end, lampiran opsional |
| POST /announcements/read | Sesi aktif | id |
| POST /kpi/save | HRD | employee, period, target, quality, team, note |
| POST /payroll/publish | HRD | period, adjustments berindeks ID karyawan berisi bonus, deduction, expectedNet |

Semua POST mulai baris `/office/save` pada tabel di atas memerlukan `Idempotency-Key` berupa UUID unik. Pakai kembali ID hanya untuk mengulangi aksi yang sama selama 24 jam. Mutasi sukses berstatus 204. Semua kolom dikirim sebagai JSON kecuali bila ada lampiran. Untuk multipart, kirim `payload` berupa string JSON beserta satu `file`. Tanggal memakai YYYY-MM-DD. Server memakai waktu WIB untuk penentuan hari kerja dan menyimpan waktu kejadian dalam UTC. Lihat [skema aksi](../backend/src/actions.js), [model](../lib/shared/models/models.dart) dan [tes integrasi](../backend/test/api.test.js).

Nilai KPI adalah bilangan bulat 0–100. HRD dapat mengganti penilaian untuk pasangan karyawan dan periode yang sama. Catatan dan penilai terakhir terlihat oleh karyawan terkait. Kolom `expectedNet` digunakan untuk membandingkan hasil server dengan draf sebelum finalisasi. Server tidak menerima total gaji dari APK sebagai sumber perhitungan.

## Pembatasan dan biaya sumber daya

- API memeriksa otorisasi dan cakupan data di tiap rute. Data karyawan biasa dibatasi menurut ID sesi. Mode IP memakai alamat klien langsung. Mode domain memercayai satu reverse proxy dan memerlukan pembatasan akses langsung menuju pod. Batas umum 180 permintaan per menit, untuk login, registrasi, dan peninjauan HRD masing-masing 10 per menit per alamat.
- Password minimal 10 karakter. Penyimpanan memakai scrypt dengan salt acak dan maksimum dua derivasi aktif. Pembacaan API memakai pool maksimum lima koneksi. Transaksi penulisan diserialkan melalui satu baris revisi, sesuai target satu pod dan tim kecil. Pantau latensi sebelum menambah replika.
- `If-None-Match` mendukung respons 304 pada workspace yang belum berubah. Riwayat presensi cepat dimuat dari awal dua bulan lalu, jadwal sampai 62 hari mendatang, slip selama 12 bulan, maksimal 100 pengumuman terbaru. Rekap bulan lama memakai endpoint terpisah. Data lama di MySQL tidak otomatis dihapus.
- Berkas disimpan dalam tabel `rh_files` di luar respons dashboard. Foto dikodekan ulang di server, sisi terpanjang selfie 800 piksel dan bukti 1.440 piksel. Verifikasi format PDF dasar tidak menggantikan pemeriksaan malware. Wajib batasi akses dan gunakan kebijakan penyimpanan bukti yang disetujui organisasi.
- Batas akumulasi isi lampiran 2.048 MiB per instalasi secara bawaan. Setelah penuh permintaan lampiran baru ditolak dengan 507. Ini bukan batas total ukuran database, indeks, log MySQL, atau cadangan. Tinjau kapasitas sebelum penuh. Tidak ada penghapusan otomatis bukti medis atau data payroll. Sesi, permohonan HRD dan kunci idempotensi kedaluwarsa dibersihkan per jam dalam kelompok hingga 2.000 baris per tabel.
- Server memvalidasi akurasi GPS maksimal 50 m, koordinat dan radius kantor. Jam, status serta durasi dihitung oleh server. Pengecekan lokasi tiruan pada Android dan radius server tidak menjamin keaslian GPS atau identitas pada foto. Tidak ada pengenalan wajah.
- Kesalahan terstruktur menggunakan `{"message":"..."}` dengan status 401, 403, 404, 409, 413, 422, 429, 503 atau 507. Jangan menyertakan password, data kesehatan atau token dalam log.
