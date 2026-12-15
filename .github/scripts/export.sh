#!/usr/bin/env bash
# Only tagged Android jobs can receive release material from ci.yml.
set -euo pipefail
key=""
cleanup() {
  if [[ -n "$key" ]]; then rm -f -- "$key"; fi
}
trap cleanup EXIT
if [[ "$PLATFORM" == Android && "$GITHUB_EVENT_NAME" == push && "$GITHUB_REF_TYPE" == tag ]]; then
  if [[ -n "${STORE_B64:-}${STORE_ALIAS:-}${STORE_PASSWORD:-}${SIGNER_SHA256:-}" ]]; then
    : "${STORE_B64:?Missing ANDROID_KEYSTORE_BASE64}"
    : "${STORE_ALIAS:?Missing ANDROID_KEY_ALIAS}"
    : "${STORE_PASSWORD:?Missing ANDROID_KEY_PASSWORD}"
    umask 077
    key=$(mktemp "$RUNNER_TEMP/slimmy-XXXXXXXX.keystore")
    printf '%s' "$STORE_B64" | base64 --decode > "$key"
    export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$key"
    export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$STORE_ALIAS"
    export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$STORE_PASSWORD"
  else
    echo "::warning::Android signing secrets are absent. Only an android-debug.apk test package will be created."
  fi
fi
unset STORE_B64 STORE_PASSWORD STORE_ALIAS
python3 tools/project.py export "$PLATFORM"
if [[ "$PLATFORM" == Android ]]; then
  signer=$(find "$ANDROID_HOME/build-tools" -name apksigner | sort -V | tail -1)
  apk=build/android/SlimmyDrift.apk
  "$signer" verify --print-certs "$apk" > "$RUNNER_TEMP/slimmy-signer.txt"
  fingerprint=$(sed -n 's/^Signer #1 certificate SHA-256 digest: //p' "$RUNNER_TEMP/slimmy-signer.txt")
  [[ "$fingerprint" =~ ^[[:xdigit:]]{64}$ ]]
  if [[ -n "$key" ]]; then
    expected=$(keytool -exportcert -keystore "$key" -alias "$GODOT_ANDROID_KEYSTORE_RELEASE_USER" \
      -storepass:env GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD | sha256sum | cut -d' ' -f1)
    [[ "$expected" == "$fingerprint" && -s build/android/release.sha256 ]]
    if [[ -n "${SIGNER_SHA256:-}" && "${SIGNER_SHA256,,}" != "$fingerprint" ]]; then
      echo "::error::The APK signer changed. Check ANDROID_SIGNER_SHA256 and the release keystore."
      exit 1
    fi
  fi
fi
echo "folder=${PLATFORM,,}" >> "$GITHUB_OUTPUT"
