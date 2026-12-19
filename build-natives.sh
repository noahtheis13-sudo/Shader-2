#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"

DEST=bridge/src/main/resources/natives
mkdir -p "$DEST/linux-x64" "$DEST/windows-x64" "$DEST/macos-x64" "$DEST/macos-aarch64"

cargo build --release
cp target/release/librustperf.so "$DEST/linux-x64/"
echo "linux-x64: librustperf.so"

if command -v cargo-xwin >/dev/null 2>&1; then
  cargo xwin build --release --target x86_64-pc-windows-msvc
  cp target/x86_64-pc-windows-msvc/release/rustperf.dll "$DEST/windows-x64/"
  echo "windows-x64: rustperf.dll"
else
  echo "cargo-xwin not found, skipping windows dll (install: cargo install cargo-xwin)"
fi

UNAME_S="$(uname -s)"
if [ "$UNAME_S" = "Darwin" ]; then
  rustup target add x86_64-apple-darwin aarch64-apple-darwin
  cargo build --release --target x86_64-apple-darwin
  cp target/x86_64-apple-darwin/release/librustperf.dylib "$DEST/macos-x64/"
  cargo build --release --target aarch64-apple-darwin
  cp target/aarch64-apple-darwin/release/librustperf.dylib "$DEST/macos-aarch64/"
  echo "macos-x64 + macos-aarch64: librustperf.dylib"
fi
