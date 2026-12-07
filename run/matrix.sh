#!/usr/bin/env bash
# Every prover x guest x GPU count over the fetched inputs, in priority order:
# 1 GPU (all provers), then 8 GPUs, then 2 GPUs. RUNS per block (run 1 = warm-up where a process is reused).
#   OUT=dir run/matrix.sh RUNS [PHASES]     PHASES: any of 1 8 2 (default "1 8 2")
# N/A combinations (no guest build): Lambda+reth, Pico+ethrex (see LOG.md).
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); . "$here/versions.env"
RUNS=$1; PHASES=${2:-1 8 2}
I=${INPUTS:-$WORK/inputs}
lam=$(ls "$I"/lambda/*.bin 2>/dev/null); zr=$(ls "$I"/zisk-reth/*.bin 2>/dev/null); ze=$(ls "$I"/zisk-ethrex/*.bin 2>/dev/null)
for p in $PHASES; do
  case $p in
    1) bash "$here/run/lambda.sh" 1gpu "$RUNS" $lam
       bash "$here/run/zisk.sh" 1gpu ethrex "$RUNS" $ze
       bash "$here/run/zisk.sh" 1gpu reth "$RUNS" $zr
       bash "$here/run/pico.sh" 1 "$RUNS" "$I/pico" ;;
    8) bash "$here/run/lambda.sh" 8gpu-1x8 "$RUNS" $lam
       bash "$here/run/lambda.sh" 8gpu-2x4 "$RUNS" $lam
       bash "$here/run/zisk.sh" 8gpu ethrex "$RUNS" $ze
       bash "$here/run/zisk.sh" 8gpu reth "$RUNS" $zr
       bash "$here/run/zisk.sh" 8gpu-mpi4 reth "$RUNS" $zr
       bash "$here/run/pico.sh" 8 "$RUNS" "$I/pico" ;;
    2) bash "$here/run/lambda.sh" 2gpu-split "$RUNS" $lam
       bash "$here/run/lambda.sh" 2gpu-cluster "$RUNS" $lam
       bash "$here/run/zisk.sh" 2gpu ethrex "$RUNS" $ze
       bash "$here/run/zisk.sh" 2gpu reth "$RUNS" $zr
       bash "$here/run/pico.sh" 2 "$RUNS" "$I/pico" ;;
  esac
done
