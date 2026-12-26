#!/bin/bash
set -eu
cd "$(dirname "$0")"
exec "$HOME/Library/Application Support/GL340-InkDesk/v1/bin/python" -E -s -B -u first_install.py
