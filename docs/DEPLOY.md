# Deploy RHRIS ke satu VPS

[Actions backend](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/backend-production.yml) menguji API dengan MySQL 8.4 sementara, membangun image Linux amd64 dan memeriksa container non-root. Job kedua mengirim image terkompresi melalui SSH ke containerd di satu node Kubernetes. Aplikasi berjalan di namespace `rhris`. MySQL tetap memakai instalasi milik Anda. Tidak ada pod MySQL kedua.

[Actions Android](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/build-android.yml) menjalankan analisis, pengujian Flutter dan build APK. APK yang telah dibangun tidak berubah saat konfigurasi GitHub diperbarui. Jalankan ulang kedua workflow setelah melengkapi pengaturan.

## 1. Pilih alamat API

**Tanpa domain**, biarkan `API_URL` kosong. Isi `VPS_HOST` dengan IPv4 VPS tanpa skema atau port. Endpoint menggunakan pola `https://<IPv4>:30443/v1`. Pastikan port TCP 30443 tersedia untuk aplikasi dan pemeriksaan dari runner. Firewall tetap dikelola pemilik VPS. Tidak ada perubahan pada Ingress situs lain, port 80, 443, atau akses publik MySQL.

- Dalam mode ini, alamat server dan CA publik RHRIS masuk ke APK. Perlakukan alamat tersebut sebagai informasi publik. Private key tidak ikut diunduh oleh runner. Aplikasi memeriksa rantai sertifikat dan IP server lewat konteks TLS khusus RHRIS.
- [Skrip TLS](../deploy/tls.sh) dijalankan di VPS lewat SSH yang telah memverifikasi host. CA disimpan di `/var/lib/rhris/tls` dengan akses root. Sertifikat IP diperbarui saat workflow berjalan bila masa berlaku tersisa di bawah 30 hari atau IP berubah. Masa berlaku sertifikat IP satu tahun dan CA lima tahun. **Tidak ada penjadwal perpanjangan**. Jalankan workflow backend pada 30 hari terakhir sebelum sertifikat IP berakhir. Cek masa berlaku melalui perintah di bawah. Pergantian CA atau IP mengharuskan build ulang APK. Cadangkan CA serta kunci secara terenkripsi dan batasi akses root.
- Sertifikat IP dipasang pada pod lewat Secret `rhris-ip-tls`. API melayani HTTPS langsung di port container 8080. Service NodePort memetakan 30443. Browser biasa tidak otomatis mempercayai CA privat. Jangan mematikan verifikasi sertifikat.
- Bila pengaturan SSH belum lengkap, workflow Android menghasilkan APK untuk server HTTPS tepercaya yang dapat diisi manual. APK ini belum memiliki CA privat VPS. Setelah konfigurasi lengkap, pakai APK baru yang sudah memuat CA.

**Dengan domain**, isi *Actions Variables* `API_URL` dengan alamat seperti `https://hr.example.org/v1`. Arahkan DNS ke VPS dan siapkan Secret TLS `rhris-tls` di namespace `rhris` atau masukkan `CLUSTER_ISSUER` milik cert-manager yang sudah terpasang. Mode ini menggunakan Service ClusterIP dan Ingress Traefik untuk `/v1`. Pod melayani HTTP internal. Hanya percayai satu proxy di depan API. Jika berpindah dari domain ke IP, arsipkan dan lepaskan Ingress lama RHRIS yang sudah tidak dipakai setelah memastikan tidak ada pemakai aktif. Workflow tidak menghapus Ingress atau sertifikat secara otomatis.

## 2. Siapkan MySQL

Gunakan MySQL 8.4 dan akun khusus dengan hak terbatas pada `hris`. Siapkan akun khusus aplikasi. Jika database belum ada, API dapat membuat `hris` saat startup dengan izin CREATE pada `hris.*`. Jika belum, administrator MySQL dapat menyiapkannya melalui konsol tepercaya. Contoh untuk socket lokal berikut memakai password acak yang dihasilkan MySQL. Simpan hasilnya di penyimpanan rahasia. Sesuaikan nama sebelum menjalankan. Jangan mengubah akun MySQL aplikasi lain.

```sql
CREATE DATABASE IF NOT EXISTS hris CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS 'rhris_app'@'localhost' IDENTIFIED BY RANDOM PASSWORD;
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, REFERENCES ON hris.* TO 'rhris_app'@'localhost';
```

- Jika MySQL ada di VPS yang sama, mode bawaan memasang direktori socket `/run/mysqld` secara hanya baca. Periksa `sudo mysql -Nse 'SELECT @@socket'` di VPS. Bila berbeda, atur variabel `MYSQL_SOCKET` ke lokasi aktual dalam `/run/mysqld` atau `/var/run/mysqld`. Pastikan pengguna container UID 1000 dapat menjangkau socket. Hindari memberi izin global pada direktori data MySQL.
- Untuk koneksi TCP, kosongkan `MYSQL_SOCKET` dan isi secret `MYSQL_CA` dengan CA PEM MySQL. Atur `MYSQL_HOST` ke hostname yang sesuai dengan sertifikat dan dapat dicapai dari pod. Jika tidak diisi, host memakai `VPS_HOST`. Port `MYSQL_PORT` bawaan 3306. Batasi akses database ke sumber yang memang diizinkan. Jangan membuka port MySQL ke internet.
- Dukungan `MYSQL_SERVER_PUBLIC_KEY` ditujukan untuk autentikasi MySQL pada jaringan internal terkontrol. Kunci publik ini tidak mengenkripsi semua trafik SQL. Untuk akses jaringan produksi gunakan `MYSQL_CA` dan TLS yang memverifikasi nama server.
- Skema baru otomatis dibuat dari [schema.sql](../backend/src/schema.sql). Tidak ada operasi DROP, reset akun, atau impor data uji di server produksi. Buat cadangan sebelum perubahan skema dan uji pemulihannya secara terpisah.

## 3. Masukkan konfigurasi ke repo yang benar

Buka **[Settings → Secrets and variables → Actions](https://github.com/ramaaloysius54-wq/absensi/settings/secrets/actions)** pada repo `absensi`, lalu gunakan **Repository secrets**. Job saat ini membaca nilai tingkat repository, atau secret organisasi yang diberi akses ke repo ini. Secret yang hanya berada di sebuah Environment tidak dibaca oleh job tersebut.

| Secret | Isi |
| --- | --- |
| VPS_HOST | IPv4 tujuan SSH, juga alamat API bila tanpa domain |
| VPS_USERNAME | Nama akun SSH. Alias VPS_USER juga didukung |
| VPS_PASSWORD | Password SSH akun tersebut, port 22 |
| SSH_KNOWN_HOST | Baris known_hosts atau kunci publik SSH host yang diverifikasi dari konsol VPS. Alias SSH_KNOWN_HOSTS dan VPS_KNOWN_HOSTS juga didukung |
| MYSQL_USER | Akun khusus untuk database hris |
| MYSQL_PASSWORD | Password akun aplikasi MySQL |

Nama pengguna dan kunci host boleh diatur di [Actions Variables](https://github.com/ramaaloysius54-wq/absensi/settings/variables/actions) sebagai `VPS_USERNAME` dan `SSH_KNOWN_HOSTS`. Selalu simpan password sebagai secret. Variabel opsional `FILE_QUOTA_MB` mengatur batas seluruh isi lampiran. Bawaan 2048 MiB. Lihat [signing](SIGNING.md) untuk empat secret Android.

Di **konsol VPS tepercaya**, ganti `IP_VPS` dengan alamat yang sama dengan `VPS_HOST`. Salin satu baris keluaran ke `SSH_KNOWN_HOST`. File yang dipakai berakhiran `.pub`. Jangan menyalin private key. Gunakan akun SSH yang bisa menjalankan skrip deployment sebagai root atau dengan `sudo -n`. Node harus memiliki kubectl dan ctr dalam namespace containerd `k8s.io` atau utilitas k3s, serta openssl, flock, gzip, dan tar.

```bash
awk '{print "IP_VPS", $1, $2}' /etc/ssh/ssh_host_ed25519_key.pub
```

## 4. Jalankan dan periksa

1. Di **Actions → RHRIS API · MySQL & Kubernetes**, pilih **Run workflow** pada `main`. Perubahan kode backend, k8s, deploy atau workflow itu di `main` dan `release` juga memicu build.
2. Baca ringkasan dan status **Deploy API to VPS**. *Skipped* berarti pod belum diterapkan oleh run itu. Bila deployment sukses, periksa hasil pemeriksaan HTTPS. Readiness memeriksa tabel di MySQL.
3. Di **Actions → Build RHRIS Android**, jalankan **Run workflow** pada `main`. Pastikan di mode IP ringkasan menyebut sertifikat publik VPS. Unduh **RHRIS-Android**, periksa SHA256SUMS dan pasang `RHRIS-release.apk`.
4. Pemilik repo mendaftarkan akun di aplikasi lewat **Daftar sebagai HRD** lalu mengetuk **Salin ID** di dialog **Menunggu persetujuan**. Jika dialog tertutup, masuk dengan kredensial yang sama untuk membukanya kembali.
5. Di [Aktifkan HRD pertama](https://github.com/ramaaloysius54-wq/absensi/actions/workflows/activate-hrd.yml), pemilik repo memilih **Run workflow** dengan branch `main`. Tempel hanya ID permohonan sendiri pada `request_id` dan jalankan. Jangan masukkan password. Workflow memakai koneksi SSH deployment yang sudah ada untuk memanggil `node src/activate-first.js` di pod API. Server memeriksa bahwa belum ada HRD dalam transaksi MySQL. Jika sudah pernah diaktifkan, lewati langkah ini.
6. Setelah aktivasi, masuk di aplikasi dan atur **Profil → Lokasi kantor**. Untuk permohonan berikutnya, HRD aktif memverifikasi identitas lalu memilih **Setujui** atau **Tolak** di **Profil → Pendaftaran HRD**. Permohonan yang ditolak atau kedaluwarsa setelah 7 hari bisa diajukan kembali.

Periksa dari VPS yang menggunakan mode IP. Ganti `IP_VPS` sebelum menjalankan.

```bash
kubectl -n rhris get deployment,pods,service
kubectl -n rhris rollout status deployment/rhris-api --timeout=180s
sudo openssl x509 -in /var/lib/rhris/tls/tls.crt -noout -dates
sudo openssl x509 -in /var/lib/rhris/tls/ca.crt -noout -dates
sudo curl --fail --cacert /var/lib/rhris/tls/ca.crt https://IP_VPS:30443/v1/readyz
```

## 5. Penggunaan sumber daya dan pemulihan

Satu pod dengan batas 1 CPU dan 384 MiB memori, maksimum lima koneksi database serta volume sementara terbatas. Saat pergantian versi dua pod dapat berjalan sementara. Skrip menghentikan deployment bila node mengalami DiskPressure atau ruang `/var/lib` tidak lebih dari 2 GiB. Image hanya diimpor pada node tunggal. Sesudah rollout berhasil, pembersihan dibatasi ke tag SHA milik `localhost/rhris-api` dan mempertahankan versi saat ini serta sebelumnya. Skrip tidak menjalankan prune global.

Jika rollout baru gagal, periksa `kubectl -n rhris describe deployment rhris-api` serta log pod terkait tanpa membagikan rahasia. Perbaiki konfigurasi atau gunakan `kubectl -n rhris rollout undo deployment/rhris-api` bila ada revisi sebelumnya yang kompatibel. Rollback deployment tidak mengembalikan nilai Secret atau data MySQL. Perubahan alamat, sertifikat atau password perlu dikembalikan terpisah bila diperlukan.
