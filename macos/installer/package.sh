#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
codesign --verify --strict dist/Rayhoon.app
stage=$(mktemp -d "$PWD/.build/package.XXXXXX")
ditto dist/Rayhoon.app "$stage/Rayhoon.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname Rayhoon -srcfolder "$stage" -format UDZO -ov dist/Rayhoon-macOS-arm64.dmg
hdiutil verify dist/Rayhoon-macOS-arm64.dmg
