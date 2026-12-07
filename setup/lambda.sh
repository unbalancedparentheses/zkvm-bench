#!/usr/bin/env bash
# Lambda VM: CUDA CLI and the ethrex guest ELF, at the pinned commit.
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
cd "$WORK"; ulimit -n "$(ulimit -Hn)"
[ -d lambda_vm ] || git clone "$LAMBDA_REPO" lambda_vm
cd lambda_vm && git fetch -q origin "$LAMBDA_REV" && git checkout -q "$LAMBDA_REV"
rustup toolchain install nightly-2026-02-01 --component rust-src --profile minimal
export SYSROOT_DIR=$HOME/.lambda-vm-sysroot
make prepare-sysroot SYSROOT_DIR="$SYSROOT_DIR"
cargo build --release -p cli --features cuda 2>&1 | tail -3
make executor/program_artifacts/rust/ethrex.elf SYSROOT_DIR="$SYSROOT_DIR" 2>&1 | tail -3
ls -la target/release/cli executor/program_artifacts/rust/ethrex.elf
sha256sum executor/program_artifacts/rust/ethrex.elf | tee "$WORK/lambda-ethrex-elf.sha256"
