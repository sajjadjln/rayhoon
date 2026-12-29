#!/bin/bash
set -eu
cd "$(dirname "$0")"
if [ -f ../phase1/.tools/cargo/bin/cargo ]; then
 cd ../phase1
 source env.sh
 cd ../macos
fi
export MACOSX_DEPLOYMENT_TARGET=14.0
cargo build --manifest-path ../core/Cargo.toml --release --locked
bundle="dist/Rayhoon.app/Contents"
mkdir -p .build "$bundle/MacOS" "$bundle/Resources"
cp installer/Info.plist "$bundle/"
clang -O3 -c Sources/Metrics.c -o .build/Metrics.o
swiftc -O -whole-module-optimization -Xlinker -dead_strip -module-cache-path .build/modules -import-objc-header Sources/Bridge.h .build/Metrics.o -framework IOKit Sources/*.swift tests/*.swift ../core/target/release/librayhoon_core.a -o "$bundle/MacOS/Rayhoon"
swiftc -module-cache-path .build/modules installer/Icon.swift -o .build/icon
.build/icon
iconutil -c icns .build/Rayhoon.iconset -o "$bundle/Resources/Rayhoon.icns"
codesign --force --sign - "dist/Rayhoon.app"
codesign --verify --strict "dist/Rayhoon.app"
