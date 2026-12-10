#!/usr/bin/env bash
# Writes appstore/appstore.store, the data scripts/screenshots.sh shows by default (#400): four golfers, 25 finished
# rounds and a match in progress (AppStoreStoreBuilder). Photos come from appstore/avatars/ (see its README).
# The store and the photos are gitignored (real photos, public repository): each Mac writes its own.
#
#   scripts/make-appstore-store.sh            # rebuild appstore/appstore.store
#   scripts/make-appstore-store.sh --help
#
# It runs the AppStoreStoreWriter unit test on a simulator with APPSTORE_STORE_OUT / APPSTORE_AVATARS set, then folds
# the store's write-ahead log into the file so the store is one file (plus .appstore_SUPPORT when there are photos).
# Log: build/make-appstore-store.log. Exit codes: 0 written, 1 the test or the build failed.
set -euo pipefail
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0; fi
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/appstore/appstore.store"
AVATARS="$ROOT/appstore/avatars"
LOG="$ROOT/build/make-appstore-store.log"
mkdir -p "$ROOT/build"
SIM="$(python3 "$ROOT/scripts/simulator.py")"
echo "== Writing $OUT (log: build/make-appstore-store.log)"
if ! TEST_RUNNER_APPSTORE_STORE_OUT="$OUT" TEST_RUNNER_APPSTORE_AVATARS="$AVATARS" \
    xcodebuild test -project "$ROOT/MaynardGolf.xcodeproj" -scheme MaynardGolf -destination "id=$SIM" \
    -derivedDataPath "$ROOT/build/DerivedData" -parallel-testing-enabled NO \
    -only-testing:MaynardGolfTests/AppStoreStoreWriter > "$LOG" 2>&1; then
  grep -E "error:|✘" "$LOG" | head -10 || true
  echo "✘ the store wasn't written; see $LOG" >&2
  exit 1
fi
if [[ ! -f "$OUT" ]]; then echo "✘ the test passed but wrote no $OUT (was it skipped?); see $LOG" >&2; exit 1; fi
# One self-contained file: fold the WAL in and switch off WAL mode (the app turns it back on when it opens a copy).
sqlite3 "$OUT" "PRAGMA wal_checkpoint(TRUNCATE); PRAGMA journal_mode=DELETE;" > /dev/null
rm -f "$OUT-wal" "$OUT-shm"
grep -oE "APPSTORE [A-Za-z]+: .*" "$LOG" | sed 's/^APPSTORE /   /' | sort -u
PHOTOS=$(find "$ROOT/appstore/.appstore_SUPPORT" -type f 2>/dev/null | wc -l | tr -d ' ')
echo "✔ $(du -h "$OUT" | cut -f1 | tr -d ' ') appstore/appstore.store, $PHOTOS photo file(s) in appstore/.appstore_SUPPORT"
