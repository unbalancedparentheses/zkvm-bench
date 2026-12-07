#!/usr/bin/env bash
# Prove blocks with Lambda VM in one of its multi-GPU modes, verify every proof, append results.
#
#   run/lambda.sh MODE RUNS INPUT.bin...
#
# MODE (GPUs are the first N visible on the host):
#   1gpu            cli prove --time, one card
#   2gpu-split      cli prove --time, two cards in one process (the two-card split, default with 2 cards)
#   2gpu-cluster    coordinator (card 0) + 1 worker (card 1) over localhost TCP
#   8gpu-1x8        coordinator (card 0) + 7 workers with one card each
#   8gpu-2x4        coordinator (cards 0,1) + 3 workers with two cards each
# Env: COMPRESSION (default 1), WINDOWS (cluster cut rule: auto|staged, default auto), OUT (results dir).
#
# Timing: one-process modes use the CLI's `Proving time:` (levels driver clock, excludes file I/O);
# cluster modes use `CLUSTER PROVE RUN n PUBLISHED WALL` (before the coordinator's own check).
# Runs that fell back to a local proof are recorded as failures. Run 1 of each block is the warm-up.
set -euo pipefail
. "$(dirname "$0")/../versions.env"
MODE=$1; RUNS=$2; shift 2
L=$WORK/lambda_vm; CLI=$L/target/release/cli; ELF=$L/executor/program_artifacts/rust/ethrex.elf
COMPRESSION=${COMPRESSION:-1}; WINDOWS=${WINDOWS:-auto}
OUT=${OUT:-$WORK/results}; mkdir -p "$OUT/logs" "$OUT/proofs"
TSV=$OUT/results.tsv
[ -f "$TSV" ] || printf 'prover\tmode\tguest\tblock\trun\tseconds\tproof_bytes\tverified\tnote\n' > "$TSV"
gpus=$(nvidia-smi -L | wc -l)

token() { head -c32 /dev/urandom | od -An -tx1 | tr -d ' \n'; }

topology() {  # $1 = coordinator cards, rest = one card list per worker
  local f=$OUT/topology.$MODE; local port=48001
  shift
  { echo "coordinator 127.0.0.1:48000"
    for cards in "$@"; do echo "worker 127.0.0.1:$port $cards $(token)"; port=$((port+1)); done
    echo "windows $WINDOWS"
    echo "deadlines-ms 60000 600000 600000"
  } > "$f"
  echo "$f"
}

record() { printf '%s\n' "$*" | tr ' ' '\t' >> "$TSV"; }

prove_one_process() {  # $1 = visible cards, $2 = input
  local cards=$1 in=$2 b; b=$(basename "$in" .bin)
  local proof=$OUT/proofs/lambda-$MODE-$b.proof
  for r in $(seq 1 "$RUNS"); do
    local log=$OUT/logs/lambda-$MODE-$b-$r.log
    if CUDA_VISIBLE_DEVICES=$cards "$CLI" prove "$ELF" --input "$in" -o "$proof" \
         --compression "$COMPRESSION" --time > "$log" 2>&1; then
      local s; s=$(grep -oP 'Proving time: \K[0-9.]+' "$log")
      local v=no; "$CLI" verify "$proof" "$ELF" --compression "$COMPRESSION" >> "$log" 2>&1 && v=yes
      record lambda "$MODE" ethrex "$b" "$r" "$s" "$(stat -c%s "$proof")" "$v" "c$COMPRESSION"
    else
      record lambda "$MODE" ethrex "$b" "$r" NA NA no "prove-failed"
    fi
  done
}

prove_cluster() {  # $1 = coordinator cards, rest = worker card lists; then -- input
  local ccards=$1; shift; local workers=(); while [ "$1" != -- ]; do workers+=("$1"); shift; done; shift
  local in=$1 b; b=$(basename "$in" .bin)
  # Run 1's PUBLISHED WALL counts from process start (incl. ~6 s pinning a 32 GB host pool, CUDA init):
  # cluster processes stay up for at least 2 runs and the report takes the warm one.
  local RUNS=$(( RUNS < 2 ? 2 : RUNS ))
  local topo; topo=$(topology "$ccards" "${workers[@]}")
  local proof=$OUT/proofs/lambda-$MODE-$b.proof log=$OUT/logs/lambda-$MODE-$b.log
  local pids=() i=0
  for cards in "${workers[@]}"; do  # each worker re-executes itself with its own LAMBDA_VM_CARDS
    LAMBDA_VM_CARDS=$cards "$CLI" worker "$topo" $i --runs "$RUNS" > "$OUT/logs/lambda-$MODE-$b-w$i.log" 2>&1 &
    pids+=($!); i=$((i+1))
  done
  CUDA_VISIBLE_DEVICES=$ccards "$CLI" prove "$ELF" --input "$in" -o "$proof" --topology "$topo" \
    --runs "$RUNS" --compression "$COMPRESSION" > "$log" 2>&1 || true
  wait "${pids[@]}" 2>/dev/null || true
  for r in $(seq 1 "$RUNS"); do
    local s; s=$(grep -oP "CLUSTER PROVE RUN $r PUBLISHED WALL \K[0-9.]+" "$log" || true)
    if [ -n "$s" ]; then
      local v=no; grep -q "CLUSTER FILE CHECK $r ACCEPTED" "$log" && v=yes
      record lambda "$MODE" ethrex "$b" "$r" "$s" "$(stat -c%s "$proof")" "$v" "c$COMPRESSION-$WINDOWS"
    else
      record lambda "$MODE" ethrex "$b" "$r" NA NA no "$(grep -oE "CLUSTER PROVE RUN $r [A-Z ]+" "$log" | head -1 | tr ' ' _)"
    fi
  done
  # independent check of the last published file
  "$CLI" verify "$proof" "$ELF" --compression "$COMPRESSION" >> "$log" 2>&1 \
    && echo "verify ok $b" || echo "VERIFY FAILED $b"
}

for in in "$@"; do
  case $MODE in
    1gpu)         prove_one_process 0 "$in" ;;
    2gpu-split)   prove_one_process 0,1 "$in" ;;
    2gpu-cluster) prove_cluster 0 1 -- "$in" ;;
    8gpu-1x8)     [ "$gpus" -ge 8 ] && prove_cluster 0 1 2 3 4 5 6 7 -- "$in" ;;
    8gpu-2x4)     [ "$gpus" -ge 8 ] && prove_cluster 0,1 2,3 4,5 6,7 -- "$in" ;;
    *) echo "unknown mode $MODE" >&2; exit 2 ;;
  esac
done
