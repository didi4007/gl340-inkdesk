#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ $(uname -m) != arm64 || $(sw_vers -productVersion | cut -d. -f1) -lt 14 ]]; then
  echo '需要 Apple 芯片 Mac 和 macOS 14 或更高版本'; exit 1
fi
home="$HOME/Library/Application Support/GL340-InkDesk"
venv="$home/v1"
mkdir -p "$home"
echo '准备独立的 Python 运行环境。此步骤不访问价签。'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
if ! "$venv/bin/python" -I -c 'import esptool, serial;assert esptool.__version__=="5.3.0" and serial.__version__=="3.5"' 2>/dev/null; then
  curl -fLS --proto '=https' --proto-redir '=https' --retry 2 --max-time 180 -o "$tmp/uv.tgz" https://github.com/astral-sh/uv/releases/download/0.11.16/uv-aarch64-apple-darwin.tar.gz
  (cd "$tmp"; echo '2b25be1af546be330b340b0a76b99f989daa6d92678fdffb87438e661e9d88fb  uv.tgz' | shasum -a 256 -c -; tar -xzf uv.tgz)
  uv="$tmp/uv-aarch64-apple-darwin/uv"
  export UV_PYTHON_INSTALL_DIR="$home/python"
  "$uv" --no-config venv --managed-python --python 3.12 --allow-existing "$venv"
  "$uv" --no-config pip install --python "$venv/bin/python" --require-hashes -r requirements.txt --default-index https://pypi.org/simple
fi
"$venv/bin/python" -I -c 'import esptool,serial;assert esptool.__version__=="5.3.0" and serial.__version__=="3.5";print("环境就绪")'
if [[ ${1:-} != --setup-only ]]; then open "./墨水屏工作台.app"; fi
