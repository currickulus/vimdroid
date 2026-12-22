#!/usr/bin/env bash
# Stage an arm64-v8a Neovim binary and runtime for a later vimdroid APK build.
set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "usage: $0 /path/to/nvim-android-prefix" >&2
  exit 1
fi

PREFIX="$1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JNI="$ROOT/android/app/src/main/jniLibs/arm64-v8a"
ASSETS="$ROOT/assets/nvim/runtime"

if [[ ! -x "$PREFIX/bin/nvim" && ! -f "$PREFIX/bin/nvim" ]]; then
  echo "nvim binary not found at $PREFIX/bin/nvim" >&2
  exit 1
fi

mkdir -p "$JNI" "$ASSETS"
cp "$PREFIX/bin/nvim" "$JNI/libnvim.so"
chmod +x "$JNI/libnvim.so"

if [[ -d "$PREFIX/share/nvim/runtime" ]]; then
  rm -rf "$ASSETS"
  mkdir -p "$ASSETS"
  cp -R "$PREFIX/share/nvim/runtime/." "$ASSETS/"
fi

echo "Staged libnvim.so and runtime assets."
echo "On first launch, extract libnvim.so to app storage as nvim/bin/nvim and chmod 755."
