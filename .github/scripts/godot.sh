#!/usr/bin/env bash
# Always verify the archive before executing the editor or using templates.
set -euo pipefail
release=https://github.com/godotengine/godot/releases/download/4.7.2-stable
cd "$RUNNER_TEMP"
case "$1" in
  editor)
    curl --fail --location --retry 3 -o editor.zip "$release/Godot_v4.7.2-stable_linux.x86_64.zip"
    echo "cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4  editor.zip" | sha256sum --check
    unzip -q editor.zip
    chmod +x Godot_v4.7.2-stable_linux.x86_64
    echo "GODOT_BIN=$PWD/Godot_v4.7.2-stable_linux.x86_64" >> "$GITHUB_ENV"
    ;;
  templates)
    curl --fail --location --retry 3 -o templates.tpz "$release/Godot_v4.7.2-stable_export_templates.tpz"
    echo "f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011  templates.tpz" | sha256sum --check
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
