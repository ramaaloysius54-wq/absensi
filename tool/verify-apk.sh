#!/usr/bin/env bash
# Read-only checks on the same APK used by the installation matrix.
set -euo pipefail
export LC_ALL=C
apk=${1:?Expected an APK}
number=${APK_BUILD_NUMBER:-${GITHUB_RUN_NUMBER:-}}
if [[ -n "${ANDROID_HOME:-}" ]]; then
  tools=$(find "$ANDROID_HOME/build-tools" -mindepth 1 -maxdepth 1 -type d -name '[0-9]*' | sort -V | tail -1)
  export PATH="$tools:$PATH"
fi
fail() { echo "::error::$*" >&2; exit 1; }
[[ "$number" =~ ^[0-9]+$ ]] || fail "Set APK_BUILD_NUMBER to the source Android build number"
(cd "$(dirname "$apk")" && sha256sum --check SHA256SUMS)
unzip -tq "$apk"
zipalign -c -P 16 4 "$apk" || fail "Unaligned ZIP entries"
badging=$(aapt dump badging "$apk")
expect_line() {
  grep -F "$1" <<<"$badging" || fail "Missing APK metadata: $1"
}
expect_line "package: name='com.rhris.app' versionCode='$number'"
expect_line "launchable-activity: name='com.rhris.app.MainActivity'"
expect_line "sdkVersion:'24'"
if grep -qE '^package: .* split=|^application-(testOnly|debuggable)|^maxSdkVersion:' <<<"$badging"; then
  fail "Expected a standalone release APK with no maximum SDK"
fi
grep '^native-code:' <<<"$badging" || fail 'Missing Android native libraries'
python3 "$(dirname "$0")/check-native.py" "$apk"
# API 24+ skips JAR verification. Starting at 23 exercises v1 as well.
# This changes the verifier range only, not the minimum installation API.
if ! result=$(apksigner verify --min-sdk-version 23 --verbose --print-certs "$apk" 2>&1); then
  echo "$result" >&2
  fail 'Signature verification failed'
fi
grep -E "^(Verified using v[123] scheme|Signer #1 certificate SHA-256 digest:)" <<<"$result" || true
for scheme in 1 2 3; do
  grep -Eq "^Verified using v$scheme scheme .*: true$" <<<"$result" ||
    fail "APK signature v$scheme could not be verified"
done
for api in {24..37}; do
  apksigner verify --min-sdk-version "$api" --max-sdk-version "$api" "$apk" ||
    fail "Signature rejected for API $api"
  echo "Signature OK for API $api"
done
echo "Verified package, alignment and signatures. $(stat -c %s "$apk") bytes."
