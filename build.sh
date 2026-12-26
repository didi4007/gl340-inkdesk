#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
shasum -a 256 -c FIRMWARE.sha256
dest='dist/GL340-InkDesk'
app="$dest/墨水屏工作台.app"
res="$app/Contents/Resources"
if [[ -e "$dest" ]]; then echo '请先移走旧的 dist/GL340-InkDesk'; exit 1; fi
mkdir -p "$app/Contents/MacOS" "$res" "$dest/receiver"
cp Info.plist "$app/Contents/"
cp InkDesk.icns feed.py send.py gl340_bridge.bin "$res/"
cp setup.command requirements.txt first-install.command first_install.py gl340_install.bin send.py cat.png example.png README.md DEVELOPMENT.md NOTICE.md ESP-IDF-LICENSE "$dest/"
cp receiver/{LICENSE,receiver.bin} "$dest/receiver/"
cp -R skills "$dest/"
compile() {
  swiftc -module-cache-path "${SWIFT_MODULECACHE_PATH:-$PWD/dist/modules}" -target arm64-apple-macosx14.0 -O -file-prefix-map "$PWD"=. "$@"
}
compile Encode.swift -o "$res/encode"
compile Paper.swift -o "$res/paper"
compile -parse-as-library Desk.swift -o "$app/Contents/MacOS/InkDesk"
for f in "$res/encode" "$res/paper" "$app"; do codesign --force -s - "$f"; done
codesign --verify --strict --deep "$app"
