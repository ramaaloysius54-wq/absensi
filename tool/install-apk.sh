#!/usr/bin/env bash
# Only a disposable GitHub-hosted runner and an empty, explicitly addressed AVD.
set -euo pipefail
apk=$(realpath "${1:?Expected an APK}")
api=${2:-33}
[[ "$api" =~ ^(2[4-9]|3[0-7])$ ]] || { echo 'Expected an API from 24 to 37'; exit 1; }
: "${ANDROID_HOME:?}" "${RUNNER_TEMP:?}"
export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
export ANDROID_AVD_HOME="$RUNNER_TEMP/rhris-avd"
mkdir -p "$ANDROID_AVD_HOME"
name="rhris_api$api"
# Android 17 introduced the explicit .0 suffix for the base SDK image.
platform=$api
gpu=swiftshader
ram=2048
tags=(google_apis default google_apis_playstore)
# Prefer the dedicated test images on Android 14/15 to avoid first-run
# launcher and account setup windows from the consumer system images.
if (( api == 34 || api == 35 )); then
  tags=(google_atd aosp_atd google_apis default google_apis_playstore)
  ram=3072
fi
if (( api >= 37 )); then
  platform="$api.0"
  gpu=software
  ram=3072
  # AVD metadata for decimal API levels requires modern command-line tools.
  cli=$(sdkmanager --version | awk -F. '/^[0-9]+/ {v=$1} END {print v}')
  if [[ ! "$cli" =~ ^[0-9]+$ ]] || (( cli < 22 )); then
    sdkmanager --install 'cmdline-tools;22.0' >"$RUNNER_TEMP/rhris-tools.log"
    export PATH="$ANDROID_HOME/cmdline-tools/22.0/bin:$PATH"
  fi
  sdkmanager --version
  tags=(google_atd aosp_atd google_apis default google_apis_playstore)
fi
image="system-images;android-$platform;google_apis;x86_64"
echo "Requesting $image"
if [[ ! -r /dev/kvm || ! -w /dev/kvm ]]; then
  sudo chgrp "$(id -gn)" /dev/kvm
  sudo chmod g+rw /dev/kvm
fi
# Prefer Google APIs. Some releases are distributed only with AOSP or Play.
# Only consider images matching the requested Android API and architecture.
if sdkmanager --list >"$RUNNER_TEMP/rhris-images"; then
  for tag in "${tags[@]}"; do
    for revision in "$platform" "$api" "$api.0"; do
      candidate="system-images;android-$revision;$tag;x86_64"
      if awk -v target="$candidate" '$1==target { found=1 } END {exit !found}' "$RUNNER_TEMP/rhris-images"; then
        image="$candidate"
        break 2
      fi
    done
  done
fi
echo "Using $image"
for attempt in 1 2 3; do
  if sdkmanager --install 'emulator' 'platform-tools' "$image" >"$RUNNER_TEMP/rhris-sdk.log"; then
    break
  fi
  tail -c 1200 "$RUNNER_TEMP/rhris-sdk.log"
  if [[ "$attempt" == 3 ]]; then
    echo "::error::SDK download failed for $image"
    exit 1
  fi
  sleep 6
done
profile=(--device pixel_4)
# Some automated test images have no device catalog. In that case avoid
# named profiles, then set the screen size directly in the generated AVD.
if [[ ! -f "$ANDROID_HOME/${image//;/\/}/devices.xml" ]] &&
   { (( api >= 37 )) || [[ "$image" == *'_atd;'* ]]; }; then
  profile=()
fi
avdmanager create avd -n "$name" -k "$image" --path "$ANDROID_AVD_HOME/$name.avd" "${profile[@]}" --force <<<no
if (( api >= 37 )); then
  # Size the fresh /data volume before first boot rather than using the small
  # default image. Keep the disposable device independent of the host phone.
  avd="$ANDROID_AVD_HOME/$name.avd/config.ini"
  grep -E "^target" "$ANDROID_AVD_HOME/$name.ini" || true
  sed -i -E '/^disk[.]dataPartition[.]size[[:space:]]*=/d' "$avd"
  printf '\ndisk.dataPartition.size=8G\n' >> "$avd"
fi
if (( ${#profile[@]} == 0 )); then
  avd="$ANDROID_AVD_HOME/$name.avd/config.ini"
  sed -i -E '/^hw[.]lcd[.](width|height|density)[[:space:]]*=/d' "$avd"
  printf 'hw.lcd.width=1080\nhw.lcd.height=2280\nhw.lcd.density=440\n' >> "$avd"
fi
adb start-server
emulator -avd "$name" -port 5554 -no-window -no-snapshot -no-audio -no-boot-anim \
  -gpu "$gpu" -camera-back none -camera-front none -cores 2 -memory "$ram" \
  >"$RUNNER_TEMP/rhris-emulator.log" 2>&1 &
pid=$!
device=(adb -s emulator-5554)
cleanup() {
  if (( $? != 0 )); then
    grep -E 'ERROR|WARNING|FATAL|PANIC' "$RUNNER_TEMP/rhris-emulator.log" | tail -24 || true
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
[[ "$boot" == 1 ]] || { echo "::error::API $api did not boot"; exit 1; }
actual=$("${device[@]}" shell getprop ro.build.version.sdk)
release=$("${device[@]}" shell getprop ro.build.version.release)
[[ "$actual" == "$api" ]] || { echo "::error::Expected API $api, got $actual"; exit 1; }
echo "Booted Android $release (API $actual)"
if (( api >= 37 )); then
  "${device[@]}" shell df -k /data
fi
# The new AVD can still be finishing System UI setup at sys.boot_completed.
# These settings apply only to the disposable emulator selected above.
prepare_display() {
  "${device[@]}" shell input keyevent KEYCODE_WAKEUP
  if (( api >= 26 )); then
    "${device[@]}" shell wm dismiss-keyguard >/dev/null 2>&1 || true
  fi
  "${device[@]}" shell input keyevent 82
}
prepare_display
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do
  "${device[@]}" shell settings put global "$scale" 0
done
package=com.rhris.app
if "${device[@]}" shell pm list packages "$package" | grep -Fxq "package:$package"; then
  echo 'Expected an emulator without RHRIS installed.'
  exit 1
fi
echo "Installing $(sha256sum "$apk" | cut -d ' ' -f1) on Android $release (API $actual)"
"${device[@]}" install --no-streaming "$apk"
"${device[@]}" shell pm path "$package" | grep -F '/base.apk'
launch_app() {
  "${device[@]}" shell am start -W -n "$package/.MainActivity" | tee "$RUNNER_TEMP/rhris-launch.log"
  grep -q 'Status: ok' "$RUNNER_TEMP/rhris-launch.log"
}
# UIAutomator can omit Flutter's virtual nodes. Check the actual screen
# in that case, only on this fresh emulator. No screenshot or OCR text
# leaves the runner, and the foreground app must be RHRIS.
ocr_tried=0
login_visible() {
  local focus words
  focus=$(timeout 8 "${device[@]}" shell dumpsys window | grep 'mCurrentFocus=' || true)
  if [[ "$focus" != *"$package/"* ]]; then
    echo 'The emulator has not focused RHRIS yet.'
    return 1
  fi
  if ! command -v tesseract >/dev/null; then
    if (( ocr_tried )); then return 1; fi
    ocr_tried=1
    timeout 60 sudo apt-get update -qq || return 1
    timeout 90 sudo apt-get install -y --no-install-recommends tesseract-ocr tesseract-ocr-eng || return 1
  fi
  words=$(timeout 10 "${device[@]}" exec-out screencap -p |
    timeout 18 tesseract stdin stdout -l eng --psm 6 2>/dev/null) || return 1
  grep -Eiq 'Selamat[[:space:]]+datang' <<<"$words" || return 1
  grep -Eiq 'Email atau NIK|Daftar sebagai HRD|Masuk untuk mengakses' <<<"$words" || return 1
  echo "Login heading and form confirmed on the displayed Android $release screen."
}
login_nodes() {
  local xml="/sdcard/rhris-$pass-$attempt.xml" ui
  timeout 12 "${device[@]}" shell uiautomator dump "$xml" >/dev/null || return 1
  ui=$(timeout 6 "${device[@]}" exec-out cat "$xml") || return 1
  grep -Fq "package=\"$package\"" <<<"$ui" &&
    grep -Eq 'Selamat datang|Daftar sebagai HRD|Masuk untuk mengakses' <<<"$ui"
}
# Startup status alone is not evidence of a Flutter frame. The first use of
# UIAutomator on a new AVD can attach before Flutter exposes its semantics.
# Retry one cold start only for a live process with no readable login text.
launch_app
for pass in 1 2; do
  if (( pass == 2 )); then
    "${device[@]}" shell pidof "$package" >/dev/null || { echo '::error::RHRIS exited before retry'; exit 1; }
    echo "No readable login yet on API $api. Relaunching once without clearing app data."
    "${device[@]}" shell am force-stop "$package"
    prepare_display
    launch_app
  fi
  for attempt in {1..12}; do
    sleep 2
    "${device[@]}" shell pidof "$package" >/dev/null || { echo "::error::RHRIS stopped on API $api"; exit 1; }
    if (( attempt == 5 )); then
      prepare_display
      launch_app
    fi
    if login_nodes || { (( attempt == 3 || attempt == 10 )) && login_visible; }; then
      echo "Android $release API $api fresh install and Flutter login screen verified."
      "${device[@]}" install -r --no-streaming "$apk"
      (cd "$(dirname "$apk")" && sha256sum -c SHA256SUMS)
      echo "Android $release · API $api · Clean installation, login screen and reinstallation passed." >> "$GITHUB_STEP_SUMMARY"
      exit 0
    fi
    if (( attempt == 1 || attempt == 12 )); then
      echo "Waiting for Flutter login on API $api (launch $pass, attempt $attempt)"
      timeout 6 "${device[@]}" shell dumpsys window | grep -E 'mCurrentFocus=|mFocusedApp=' || true
    fi
  done
done
echo '::error::The login screen could not be verified through UIAutomator or the displayed screen.'
exit 1
