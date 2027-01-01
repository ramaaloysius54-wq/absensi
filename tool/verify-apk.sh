#!/usr/bin/env bash
# Validate the exact signed APK that will be delivered, without modifying it.
set -euo pipefail
apk=${1:?Expected an APK}
if [[ -n "${ANDROID_HOME:-}" ]]; then
  tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' | sort -V | tail -1)
  export PATH="$tools:$PATH"
fi
(cd "$(dirname "$apk")" && sha256sum --check SHA256SUMS)
unzip -tq "$apk"
zipalign -c -P 16 4 "$apk"
badging=$(aapt dump badging "$apk")
grep -F "package: name='com.rhris.app' versionCode='${GITHUB_RUN_NUMBER:?}'" <<<"$badging"
grep -F "launchable-activity: name='com.rhris.app.MainActivity'" <<<"$badging"
grep -F "sdkVersion:'24'" <<<"$badging"
grep '^native-code:' <<<"$badging"
for architecture in arm64-v8a armeabi-v7a x86_64; do
  grep -Fq "'$architecture'" <<<"$badging"
done
if grep -qE '^package: .* split=|^application-(testOnly|debuggable)' <<<"$badging"; then
  echo "::error::Expected a standalone release APK"
  exit 1
fi
LC_ALL=C
export LC_ALL
# Starting verification at 24 skips JAR signing and reports v1=false even
# for an APK with a valid v1 signature. Exercise the pre-v2 verifier as well.
# This only widens the verification range. The APK minimum remains API 24.
result=$(apksigner verify --min-sdk-version 23 --verbose --print-certs "$apk")
grep -E '^(Verified using v[123] scheme|Signer #1 certificate SHA-256 digest:)' <<<"$result"
for scheme in 1 2 3; do
  grep -Eq "^Verified using v$scheme scheme .*: true$" <<<"$result" || {
    echo "::error::APK signature v$scheme could not be verified"
    exit 1
  }
done
apksigner verify --min-sdk-version 33 --max-sdk-version 33 "$apk"
echo "Verified package, alignment and signatures. $(stat -c %s "$apk") bytes."
