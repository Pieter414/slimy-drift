#!/usr/bin/env bash
# Always verify the archive before executing the editor or using templates.
set -euo pipefail
release=https://github.com/godotengine/godot/releases/download/4.7.2-stable
cd "$RUNNER_TEMP"

# curl's ordinary retries exclude mid-download connection resets. Download
# into a regular file so curl can discard a partial attempt before retrying.
download() {
  local file="$1" asset="$2" checksum="$3"
  curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
    --connect-timeout 20 --speed-limit 1024 --speed-time 45 \
    --output "$file" "$release/$asset"
  echo "$checksum  $file" | sha256sum --check
}

case "$1" in
  editor)
    download editor.zip Godot_v4.7.2-stable_linux.x86_64.zip \
      cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4
    unzip -q editor.zip
    chmod +x Godot_v4.7.2-stable_linux.x86_64
    echo "GODOT_BIN=$PWD/Godot_v4.7.2-stable_linux.x86_64" >> "$GITHUB_ENV"
    ;;
  templates)
    download templates.tpz Godot_v4.7.2-stable_export_templates.tpz \
      f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
    # Download once, then give each parallel worker only its own files.
    unpack() {
      local name="$1"
      shift
      mkdir -p "exports/$name"
      unzip -qj templates.tpz templates/version.txt "$@" -d "exports/$name"
    }
    unpack Web 'templates/web_nothreads_*.zip'
    if [[ "$GITHUB_EVENT_NAME" != pull_request ]]; then
      unpack Windows 'templates/windows_release_x86_64*.exe'
      unpack Linux templates/linux_release.x86_64
      unpack macOS templates/macos.zip
      unpack Android 'templates/android_*.apk'
    fi
    ;;
  *) exit 2 ;;
esac
