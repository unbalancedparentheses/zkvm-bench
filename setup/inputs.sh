#!/usr/bin/env bash
# Tools that make block inputs: ethrex-replay (witness from eth_getProof) and lambda_vm's
# ethrex-block-converter (cache -> Lambda ProgramInput). ZisK's input-gen and Pico's rsp are
# built by their own setup scripts.
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
cd "$WORK"; ulimit -n "$(ulimit -Hn)"
[ -d ethrex-replay ] || git clone https://github.com/lambdaclass/ethrex-replay
(cd ethrex-replay && git checkout -q "$ETHREX_REPLAY_REV" && cargo build --release --locked 2>&1 | tail -2)
(cd lambda_vm/tooling/ethrex-block-converter && cargo build --release 2>&1 | tail -2)
