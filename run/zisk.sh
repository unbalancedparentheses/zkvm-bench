#!/usr/bin/env bash
# Prove blocks with ZisK v1.4.0-alpha, verify every proof, append results.
#
#   run/zisk.sh MODE GUEST RUNS INPUT.bin...
#
# GUEST: ethrex | reth (zisk-eth-client v0.14.0 guests zec-ethrex / zec-reth)
# MODE:
#   1gpu        cargo-zisk prove --asm --gpu, one card visible
#   2gpu        same, two cards visible (one process uses every visible card)
#   8gpu        same, eight cards visible, one process
#   8gpu-mpi4   mpirun -np 4, two cards per rank (ZisK's own recommended layout for 8 cards)
# Env: ZISK_PROOF (final|minimal, default final = VadcopFinal), OUT.
# -u (--unlock-mapped-memory): Vast containers cap memlock at 64 KB and ZisK otherwise needs it unlimited.
# Timing: ZisK's own proving time (input load -> final proof; excludes key load and ROM setup).
set -euo pipefail
. "$(dirname "$0")/../versions.env"
MODE=$1; GUEST=$2; RUNS=$3; shift 3
export PATH="$HOME/.zisk/bin:$PATH"
ELF=$(find "$WORK/zisk-eth-client" -path "*riscv64ima-zisk-zkvm-elf/release/zec-$GUEST" -type f | head -1)
OUT=${OUT:-$WORK/results}; mkdir -p "$OUT/logs" "$OUT/proofs"
TSV=$OUT/results.tsv
[ -f "$TSV" ] || printf 'prover\tmode\tguest\tblock\trun\tseconds\tproof_bytes\tverified\tnote\n' > "$TSV"
extra=(); [ "${ZISK_PROOF:-final}" = minimal ] && extra+=(--minimal)
record() { printf '%s\n' "$*" | tr ' ' '\t' >> "$TSV"; }

case $MODE in
  1gpu) cards=0 ;; 2gpu) cards=0,1 ;; 8gpu|8gpu-mpi4) cards=0,1,2,3,4,5,6,7 ;;
  *) echo "unknown mode $MODE" >&2; exit 2 ;;
esac

for in in "$@"; do
  b=$(basename "$in" .bin); b=$(echo "$b" | grep -oP '^[a-z]+_\K[0-9]+' || echo "$b")
  for r in $(seq 1 "$RUNS"); do
    dir=$OUT/proofs/zisk-$MODE-$GUEST-$b; rm -rf "$dir"; mkdir -p "$dir"
    log=$OUT/logs/zisk-$MODE-$GUEST-$b-$r.log
    cmd=(cargo-zisk prove -e "$ELF" -i "$in" --asm --gpu -u "${extra[@]}" -o "$dir")
    if [ "$MODE" = 8gpu-mpi4 ]; then
      t=$(( $(nproc) / 4 ))
      cmd=(mpirun --allow-run-as-root --bind-to none -np 4 -x OMP_NUM_THREADS=$t -x RAYON_NUM_THREADS=$t
           -x ZISK_RANDOM_SEED=42 "${cmd[@]}")
    fi
    if CUDA_VISIBLE_DEVICES=$cards "${cmd[@]}" > "$log" 2>&1; then
      s=$(grep -oiP 'proving time[^0-9]*\K[0-9.]+' "$log" | tail -1)
      p=$(find "$dir" -name '*.bin' -newer "$in" -printf '%s %p\n' | sort -n | tail -1 | cut -d' ' -f2)
      v=no; [ -n "$p" ] && cargo-zisk verify -p "$p" >> "$log" 2>&1 && v=yes
      record zisk "$MODE" "$GUEST" "$b" "$r" "${s:-NA}" "$( [ -n "$p" ] && stat -c%s "$p" || echo NA)" "$v" "${ZISK_PROOF:-final}"
    else
      record zisk "$MODE" "$GUEST" "$b" "$r" NA NA no prove-failed
    fi
  done
done
