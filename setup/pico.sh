#!/usr/bin/env bash
# Pico v3.2.0 GPU prover (distributed-vm mle-single-node) for the committed reth ELF,
# and brevis RSP (pico-rv64) to build inputs.
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
export CUDA_ARCH=120 CUDAHOSTCXX=/usr/bin/g++-11
ulimit -n "$(ulimit -Hn)"   # generate_crates opens many files
ln -sf /usr/lib/x86_64-linux-gnu/libtcmalloc.so.4 /usr/lib/x86_64-linux-gnu/libtcmalloc.so
cd "$WORK"
[ -d pico ] || git clone -b "$PICO_REV" https://github.com/brevis-network/pico
cd pico
cargo run -r -p pico-aot-codegen --bin generate_crates -- perf/bench_data/rv64/reth-elf 2>&1 | tail -3
cargo build --release --bin mle-single-node --features "bigint-rug tcmalloc mmap-memory aot-emulator cuda" 2>&1 | tail -3
sha256sum perf/bench_data/rv64/reth-elf | tee "$WORK/pico-reth-elf.sha256"
cd "$WORK"
[ -d rsp ] || git clone -b "$PICO_RSP_BRANCH" https://github.com/brevis-network/rsp
(cd rsp && git checkout -q "$PICO_RSP_REV" && cargo build --release --bin rsp --features execution-witness 2>&1 | tail -3 \
  && cargo build --release --bin rsp --target-dir target-proofs 2>&1 | tail -3)   # eth_getProof mode, fallback
