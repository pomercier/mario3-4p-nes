#!/usr/bin/env bash
set -euo pipefail
ORIG="${1:-Super Mario Bros. 3 (USA) (Rev 1).nes}"
OUT="${2:-Super Mario Bros. 3 - 4 Players.nes}"
python3 build.py "$ORIG" "$OUT" --symbols
sha256sum "$OUT"
