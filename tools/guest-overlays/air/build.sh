#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
prefix=${LLVM21_PREFIX:-$PWD/build/llvm21/usr}
dest=$PWD/runtime/opt/darling/libexec/darling/System/Library/Frameworks/SwiftUI.framework/Versions/A/Layers
mkdir -p build/layers "$dest"
clang++ -std=c++20 -O1 -Wall -Werror -isystem "$prefix/lib/llvm21/include" "$src/Layer.cpp" \
    -L"$prefix/lib" -l:libLLVM.so.21.1 -Wl,-rpath,"$prefix/lib" -o build/air-layer
python3 -I "$src/stitch.py" build/air-layer build/layers "$src/tint.ll" "$@"
install -m 644 build/layers/kernel-*.metallib "$dest"
install -m 644 build/layers/index.plist "$dest"
