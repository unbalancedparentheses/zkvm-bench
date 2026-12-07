#!/usr/bin/env bash
# Rebuild Pico's reth guest from brevis rsp `pico-rv64` at PICO_RSP_REV (the same tree that writes the
# inputs) and install it as perf/bench_data/rv64/reth-elf, then regenerate the AOT crates for it.
# Pico v3.2.0's bundled reth-elf (2026-11-23) exits 1 on mainnet blocks 26235156/159/168; see LOG.md.
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
ulimit -n "$(ulimit -Hn)"
cd "$WORK/pico"
command -v cargo-pico >/dev/null || cargo +nightly-2026-09-27 install --path sdk/cli --locked 2>&1 | tail -2
rustup toolchain list | grep -q '^pico' || cargo pico install 2>&1 | tail -3
(cd "$WORK/rsp/bin/client" && ./build-guest.sh 2>&1 | tail -4)
E=perf/bench_data/rv64/reth-elf
[ -f $E.v3.2.0-bundled ] || cp $E $E.v3.2.0-bundled
cp "$WORK/rsp/bin/client/elf/riscv64im-pico-zkvm-elf" $E
sha256sum $E $E.v3.2.0-bundled | tee "$WORK/pico-reth-elf.sha256"
cargo run -r -p pico-aot-codegen --bin generate_crates -- $E 2>&1 | tail -2
