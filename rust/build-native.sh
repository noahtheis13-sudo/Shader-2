#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

cargo build --release --manifest-path rust/Cargo.toml

UNAME_S="$(uname -s)"
UNAME_M="$(uname -m)"

case "$UNAME_S" in
  Linux*)  OS="linux" ;;
  Darwin*) OS="macos" ;;
  MINGW*|MSYS*|CYGWIN*) OS="windows" ;;
  *) echo "Unsupported OS: $UNAME_S" >&2; exit 1 ;;
esac

case "$UNAME_M" in
  x86_64|amd64) ARCH="x64" ;;
  aarch64|arm64) ARCH="aarch64" ;;
  *) echo "Unsupported arch: $UNAME_M" >&2; exit 1 ;;
esac

RID="${OS}-${ARCH}"
case "$OS" in
  linux)   ART="rust/target/release/librustperf_native.so" ;;
  macos)   ART="rust/target/release/librustperf_native.dylib" ;;
  windows) ART="rust/target/release/rustperf_native.dll" ;;
esac

DEST="src/main/resources/natives/${RID}"
mkdir -p "$DEST"
cp "$ART" "$DEST/"
echo "Installed $ART -> $DEST/"
