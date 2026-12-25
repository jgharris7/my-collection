#!/usr/bin/env bash
# Builds web/sqlite3.wasm for the web companion app.
#
# The sqlite3.wasm published with the sqlite3 package leaves out UTF-16, but
# SASKlithic and My Collection databases are UTF-16. This builds the same
# module with UTF-16 kept. Run it on a Mac after changing the sqlite3 version
# in pubspec.lock; the module must match the package version.
#
# Needs: brew install cmake llvm lld binaryen wasi-libc wasi-runtimes
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(grep -A4 '^  sqlite3:' pubspec.lock | sed -n 's/.*version: "\(.*\)"/\1/p')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export PATH="$HOME/flutter/bin:/opt/homebrew/opt/lld/bin:/opt/homebrew/bin:$PATH"
git clone -q --depth 1 -b "sqlite3-$version" \
  https://github.com/simolus3/sqlite3.dart.git "$work/sqlite3.dart"
build="$work/sqlite3.dart/sqlite3_wasm_build"
sed -i '' '/#define SQLITE_OMIT_UTF16/d' "$build/src/sqlite_cfg.h"
cmake -Dwasi_sysroot=/opt/homebrew/share/wasi-sysroot \
  -Dclang=/opt/homebrew/opt/llvm/bin/clang \
  -S "$build/src" -B "$build/.dart_tool/sqlite3_build"
cmake --build "$build/.dart_tool/sqlite3_build" -t output -j
cp "$build/out/sqlite3.wasm" web/sqlite3.wasm
echo "Built web/sqlite3.wasm for sqlite3 $version"
