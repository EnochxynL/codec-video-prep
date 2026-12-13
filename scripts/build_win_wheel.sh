#!/usr/bin/env bash
# Build the Windows wheel: patched ffmpeg, then the wheel with the extension.
# Counterpart of scripts/build_manylinux_wheel.sh.
set -euo pipefail

export MSYSTEM=MINGW64
export PATH="/mingw64/bin:/usr/bin:/bin:$PATH"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PYTHON="${PYTHON:-python}"
OUT="${WHEELHOUSE:-$ROOT/wheelhouse_win}"

bash "$ROOT/scripts/build_win_ffmpeg.sh"

cd "$ROOT"
"$PYTHON" -m build --wheel --no-isolation --outdir "$OUT"

echo "=== wheels ==="
ls -1 "$OUT"/*.whl
