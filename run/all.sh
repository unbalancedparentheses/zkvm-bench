#!/usr/bin/env bash
# From a fresh Vast host (image in versions.env) to the results table:
#   VAST_INSTANCE=.. VAST_OFFER=.. VAST_MACHINE=.. run/all.sh [BLOCKS] [RUNS]
# 1. setup (toolchains, the three provers, input tools)
# 2. inputs: fetch BLOCKS fresh mainnet blocks (default 12), or reuse $WORK/inputs if present
#    (to prove the published inputs instead: download the inputs release into $WORK/inputs)
# 3. every prover x guest x GPU count, RUNS runs each (default 2; run 1 is warm-up)
# 4. results/<date>/results.tsv, results.md, logs/, hw/
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); . "$here/versions.env"
BLOCKS=${1:-12}; RUNS=${2:-2}
for s in base lambda zisk pico inputs; do bash "$here/setup/$s.sh"; done
[ -d "$WORK/inputs/lambda" ] && ls "$WORK/inputs/lambda"/*.bin >/dev/null 2>&1 || bash "$here/inputs/fetch.sh" "$BLOCKS"
export OUT=$WORK/results/$(date -u +%Y%m%d-%H%M); mkdir -p "$OUT"
bash "$here/run/hwsnap.sh" "$OUT"
sha256sum "$WORK"/inputs/{lambda,zisk-ethrex,zisk-reth,pico}/* > "$OUT/inputs.sha256" 2>/dev/null || true
bash "$here/run/matrix.sh" "$RUNS"
python3 -I "$here/run/fill_zisk_times.py" "$OUT"
python3 -I "$here/run/report.py" "$OUT"
