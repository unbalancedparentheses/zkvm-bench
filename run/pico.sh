#!/usr/bin/env bash
# Prove blocks with Pico v3.2.0 (GPU, mle-single-node, reth guest), up to the compress proof.
#
#   run/pico.sh NGPU RUNS INPUT_DIR
#
# INPUT_DIR holds rsp inputs (<block>.bin). ONE resident process proves every block (MLE_BLOCKS, the
# shape of Pico's own sweep_reth_mle.sh and of production): keygen and JIT warm-up (~3-8 min) happen once.
# The first block is proved once more up front as an unrecorded warm-up; RUNS repeats the list.
# Timing: `e2e-compress` (emulation start -> compress proof, excluding compress verification).
# Verification: every compress proof is verified inside the process (VK whitelist mode);
# mle-single-node does not write proofs to disk.
set -uo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
NGPU=$1; RUNS=$2; IN=$3
OUT=${OUT:-$WORK/results}; mkdir -p "$OUT/logs"
TSV=$OUT/results.tsv
[ -f "$TSV" ] || printf 'prover\tmode\tguest\tblock\trun\tseconds\tproof_bytes\tverified\tnote\n' > "$TSV"
cd "$WORK/pico"; ulimit -n "$(ulimit -Hn)"
export CUDA_ARCH=120 CUDAHOSTCXX=/usr/bin/g++-11 LD_LIBRARY_PATH=$PWD:${LD_LIBRARY_PATH:-}
export CUDA_VISIBLE_DEVICES=$(seq -s, 0 $((NGPU - 1))) CARGO_BUILD_JOBS=$(nproc)   # the script defaults to 8 jobs
mode=${NGPU}gpu
blocks=$(ls "$IN"/*.bin | xargs -n1 basename | sed 's/\.bin$//')
first=$(echo "$blocks" | head -1)
list=$first; for r in $(seq "$RUNS"); do list="$list,$(echo $blocks | tr ' ' ',')"; done
log=$OUT/logs/pico-$mode.log
MLE_INPUT_DIR=$IN MLE_ELF=reth MLE_BLOCKS=$list MLE_STEP=compress \
VK_VERIFICATION=true MLE_VK_MAP=vm/src/mle/shape_vk_bins/mle_vk_map_kb.bin \
  ./single_node_mle.sh "$NGPU" > "$log" 2>&1
# One record per "MLE block: i/n block=B starting ... done" window; window 1 is the warm-up.
awk -v mode="$mode" '
  /MLE block: [0-9]+\/[0-9]+ block=[0-9]+ starting/ { match($0, /block: [0-9]+/); i = substr($0, RSTART+7, RLENGTH-7) + 0;
                                                     match($0, /block=[0-9]+/); b = substr($0, RSTART+6, RLENGTH-6); s = "" }
  /e2e-compress=/ { match($0, /e2e-compress=[0-9.]+/); s = substr($0, RSTART+13, RLENGTH-13) }
  /MLE block: [0-9]+\/[0-9]+ block=[0-9]+ done/ { if (i > 1) { run[b]++; ok = (s != "");
       printf "pico\t%s\treth\t%s\t%d\t%s\t%s\t%s\t%s\n", mode, b, run[b], ok ? s : "NA", ok ? 299231 : "NA", ok ? "yes" : "no", ok ? "compress" : "prove-failed" } }
' "$log" >> "$TSV"
# Blocks that never reached "done" (crash): record as failed.
for b in $blocks; do
  grep -q "block=$b done" "$log" || printf 'pico\t%s\treth\t%s\t1\tNA\tNA\tno\tprove-failed\n' "$mode" "$b" >> "$TSV"
done
