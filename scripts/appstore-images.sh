#!/usr/bin/env bash
# App Store images (#400): screenshots in a phone on the AS-1 artboard, from appstore/appstore-images.json.
# Everything is in scripts/appstore_images.py (config, colors, checks) and appstore_images.swift (drawing); `--help`.
exec python3 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/appstore_images.py" "$@"
