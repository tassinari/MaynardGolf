#!/usr/bin/env bash
# App Store screenshots (#400): `scripts/screenshots.sh --types homeScreen,hole4,scoreEntry`.
# Everything is in scripts/screenshots.py; `--help` lists the options and screenshot types.
exec python3 "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/screenshots.py" "$@"
