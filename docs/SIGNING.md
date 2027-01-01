# Penandatanganan RHRIS

## Pasang kunci di GitHub

Buat satu keystore pada komputer tepercaya yang memiliki JDK. Gunakan alias yang konsisten. Jika aplikasi sudah punya kunci upload, gunakan kunci yang sudah ada.

```bash
umask 077
mkdir -p "$HOME/.rhris"
keytool -genkeypair -v -storetype JKS \
  -keystore "$HOME/.rhris/upload.jks" -alias rhris-upload \
  -keyalg RSA -keysize 3072 -validity 10000
keytool -list -keystore "$HOME/.rhris/upload.jks" -alias rhris-upload
```

Simpan backup terenkripsi dan password di penyimpanan terpisah. Buka **Settings → Secrets and variables → Actions → Secrets** di repo. Keempat nilai berikut dipakai [skrip signing](../tool/signing.py).

| GitHub Actions secret | Isi |
| --- | --- |
| KEYSTORE_BASE64 | Seluruh berkas upload.jks dikodekan Base64 satu baris |
| KEY_ALIAS | rhris-upload atau alias aktual |
| KEY_PASSWORD | Password kunci privat |
| STORE_PASSWORD | Password keystore |

Dari terminal yang terhubung ke akun GitHub pemilik repo, opsi berikut memasukkan Base64 langsung melalui stdin dan meminta nilai lain secara interaktif. Jangan tempel kunci atau password ke chat, issue, source maupun log.

```bash
repo=ramaaloysius54-wq/absensi
base64 < "$HOME/.rhris/upload.jks" | tr -d '\r\n' | gh secret set KEYSTORE_BASE64 --repo "$repo"
gh secret set KEY_ALIAS --repo "$repo"
gh secret set KEY_PASSWORD --repo "$repo"
gh secret set STORE_PASSWORD --repo "$repo"
```

Opsional, isi **Variables → API_URL** dengan base URL HTTPS termasuk prefix versi. Jika kosong dan akses VPS lengkap, runner otomatis menggunakan HTTPS di IP VPS dan sertifikat khusus aplikasi sesuai [panduan deploy](DEPLOY.md). Tanpa konfigurasi tersebut APK meminta server HTTPS tepercaya secara manual. Variabel ini masuk ke binary sehingga hanya boleh memuat alamat publik tanpa kredensial. Jangan menyimpan password, kunci backend atau token API tetap di APK.

## Cara kerja rilis

1. Runner menguji kode sebelum mendapatkan nilai signing pada langkah khusus. Kunci sementara ditulis ke RUNNER_TEMP dengan akses privat. File properti terpisah berada di android/key.properties.
2. Bila ada secret kosong, build memakai debug signing bawaan Android. Bila empat secret terisi namun tidak valid, proses gagal agar kesalahan tidak disamarkan.
3. Gradle memakai minifikasi dan penyusutan resource untuk release. APK universal dan checksum dikemas ke **RHRIS-Android**. Workflow menghapus salinan signing pada langkah always().
4. Kunci debug dari runner atau mesin lain bisa berbeda sehingga Android dapat menolak pembaruan. Gunakan kunci tetap sebelum distribusi. Menghapus aplikasi untuk memasang APK yang ditandatangani dengan kunci berbeda ikut menghapus sesi lokal.

## Build dengan keystore lokal

Buat android/key.properties hanya di komputer lokal menggunakan nilai sebenarnya. Gunakan jalur absolut ke berkas di luar proyek. Pastikan file terabaikan Git.

```properties
storeFile=/home/USER/.rhris/upload.jks
storePassword=ISI_SECARA_LOKAL
keyAlias=rhris-upload
keyPassword=ISI_SECARA_LOKAL
```

```bash
chmod 600 android/key.properties
git check-ignore android/key.properties
flutter pub get --enforce-lockfile
flutter build apk --release --no-pub
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --verbose --print-certs build/app/outputs/flutter-apk/app-release.apk
```

Cocokkan sidik jari sertifikat dengan hasil `keytool -list -v`. Untuk distribusi Play, tambah versionCode untuk setiap versi dan gunakan AAB dengan kunci upload yang sesuai.

Rujukan teknis tersedia di [Flutter Android](https://docs.flutter.dev/deployment/android) dan [GitHub Actions secrets](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-secrets).
