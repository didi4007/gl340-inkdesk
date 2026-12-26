#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
py="${INK_PYTHON:-$HOME/Library/Application Support/GL340-InkDesk/v1/bin/python}"
target=dist/GL340-InkDesk
app="$target/墨水屏工作台.app"
res="$app/Contents/Resources"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
shasum -a 256 -c FIRMWARE.sha256
codesign --verify --deep --strict "$app"
for file in send.py feed.py gl340_bridge.bin; do cmp "$file" "$res/$file"; done
for file in first_install.py gl340_install.bin requirements.txt send.py first-install.command setup.command; do cmp "$file" "$target/$file"; done
"$py" -B -m unittest test_public
"$py" -B check.py
cc test.c -o "$tmp/wire"
cc install/test.c -o "$tmp/install"
"$tmp/wire"
"$tmp/install" > "$tmp/mock.log"
grep '^CASE .* PASS' "$tmp/mock.log"
PYTHONPATH="$res" "$py" -B -P test_encoder.py
"$py" -B test_render.py example.json "$PWD/cat.png"
