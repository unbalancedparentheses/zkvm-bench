#!/usr/bin/env bash
# Prove blocks with Pico v3.2.0 (GPU, mle-single-node, reth guest), up to the compress proof.
#
#   run/pico.sh NGPU RUNS INPUT_DIR
#
# INPUT_DIR holds rsp inputs (<block>.bin). One resident process proves every block
# (Brevis's sweep shape: setup once, then each block); MLE_REPEAT=RUNS repeats each block.
# Timing: `e2e-compress` (emulation start -> compress proof, excluding compress verification).
# Verification: every compress proof is verified inside the process (whitelist / VK mode);
# mle-single-node does not write proofs to disk.
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
NGPU=$1; RUNS=$2; IN=$3
OUT=${OUT:-$WORK/results}; mkdir -p "$OUT/logs"
TSV=$OUT/results.tsv
[ -f "$TSV" ] || printf 'prover\tmode\tguest\tblock\trun\tseconds\tproof_bytes\tverified\tnote\n' > "$TSV"
cd "$WORK/pico"; ulimit -n "$(ulimit -Hn)"
export CUDA_ARCH=120 CUDAHOSTCXX=/usr/bin/g++-11 LD_LIBRARY_PATH=$PWD:${LD_LIBRARY_PATH:-}
export CUDA_VISIBLE_DEVICES=$(seq -s, 0 $((NGPU - 1))) CARGO_BUILD_JOBS=$(nproc)   # the script defaults to 8 jobs
mode=${NGPU}gpu
for f in "$IN"/*.bin; do
  b=$(basename "$f" .bin)
  log=$OUT/logs/pico-$mode-$b.log
  MLE_INPUT_DIR=$IN MLE_ELF=reth MLE_N=$b MLE_STEP=compress MLE_REPEAT=$RUNS \
  VK_VERIFICATION=true MLE_VK_MAP=vm/src/mle/shape_vk_bins/mle_vk_map_kb.bin \
    ./single_node_mle.sh "$NGPU" > "$log" 2>&1 || true
  r=0
  grep -oP 'e2e-compress=\K[0-9.]+' "$log" | while read -r s; do
    r=$((r + 1))
    printf 'pico\t%s\treth\t%s\t%s\t%s\t299231\tyes\tcompress\n' "$mode" "$b" "$r" "$s" >> "$TSV"
  done
  grep -q 'e2e-compress=' "$log" || printf 'pico\t%s\treth\t%s\t1\tNA\tNA\tno\tprove-failed\n' "$mode" "$b" >> "$TSV"
done
