#!/usr/bin/env bash
# Only a disposable GitHub-hosted runner and an empty, explicitly addressed AVD.
set -euo pipefail
apk=$(realpath "${1:?Expected an APK}")
: "${ANDROID_HOME:?}" "${RUNNER_TEMP:?}"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
export ANDROID_AVD_HOME="$RUNNER_TEMP/rhris-avd"
mkdir -p "$ANDROID_AVD_HOME"
image='system-images;android-33;google_apis;x86_64'
if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
  sudo chgrp "$(id -gn)" /dev/kvm
  sudo chmod g+rw /dev/kvm
fi
sdkmanager --install 'emulator' 'platform-tools' "$image" >"$RUNNER_TEMP/rhris-sdk.log" || {
  tail -20 "$RUNNER_TEMP/rhris-sdk.log"
  exit 1
}
echo no | avdmanager create avd -n rhris_api33 -k "$image" --device pixel_4 --force
adb start-server
emulator -avd rhris_api33 -port 5554 -no-window -no-snapshot -no-audio -no-boot-anim \
  -gpu swiftshader -camera-back none -camera-front none -cores 2 -memory 2048 \
  >"$RUNNER_TEMP/rhris-emulator.log" 2>&1 &
pid=$!
device=(adb -s emulator-5554)
cleanup() {
  if (( $? != 0 )); then
    tail -40 "$RUNNER_TEMP/rhris-emulator.log"
    timeout 8 "${device[@]}" logcat -b crash -d -t 30 || true
  fi
  timeout 8 "${device[@]}" emu kill >/dev/null 2>&1 || true
}
trap cleanup EXIT
for _ in $(seq 1 120); do
  kill -0 "$pid" || exit 1
  boot=$(timeout 5 "${device[@]}" shell getprop sys.boot_completed 2>/dev/null || true)
  [[ "$boot" == 1 ]] && break
  sleep 2
done
[[ "$boot" == 1 ]]
[[ $("${device[@]}" shell getprop ro.build.version.sdk) == 33 ]]
"${device[@]}" shell input keyevent 82
package=com.rhris.app
if "${device[@]}" shell pm list packages "$package" | grep -Fxq "package:$package"; then
  echo 'Expected an emulator without RHRIS installed.'
  exit 1
fi
echo "Installing $(sha256sum "$apk" | cut -d ' ' -f1) on Android 13"
"${device[@]}" install --no-streaming "$apk"
"${device[@]}" shell pm path "$package" | grep -F '/base.apk'
"${device[@]}" shell am start -W -n "$package/.MainActivity" | tee "$RUNNER_TEMP/rhris-launch.log"
grep -q 'Status: ok' "$RUNNER_TEMP/rhris-launch.log"
# Wait for Flutter to paint the login screen, beyond the native splash.
for _ in $(seq 1 12); do
  sleep 2
  "${device[@]}" shell pidof "$package" >/dev/null
  timeout 12 "${device[@]}" shell uiautomator dump /sdcard/rhris.xml >/dev/null || continue
  ui=$("${device[@]}" exec-out cat /sdcard/rhris.xml)
  if grep -Eq 'Selamat datang|Daftar sebagai HRD|Masuk untuk mengakses' <<<"$ui"; then
    echo 'Android 13 fresh install and Flutter login screen verified.'
    "${device[@]}" install -r --no-streaming "$apk"
    (cd "$(dirname "$apk")" && sha256sum -c SHA256SUMS)
    echo 'Android 13 · Clean installation, login screen and reinstallation passed.' >> "$GITHUB_STEP_SUMMARY"
    exit 0
  fi
done
echo '::error::The login screen did not appear in the Android 13 accessibility tree.'
exit 1
