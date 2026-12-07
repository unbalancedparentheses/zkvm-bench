#!/usr/bin/env bash
# ZisK v1.4.0-alpha with its proving key, and zisk-eth-client (ethrex + reth guests, input-gen).
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
# ZisK needs unlimited locked memory.
ulimit -l unlimited || echo "WARNING: cannot raise memlock (now $(ulimit -l)); ZisK may fail"
cd "$WORK"; ulimit -n "$(ulimit -Hn)"
export PATH="$HOME/.zisk/bin:$PATH"
if ! cargo-zisk --version 2>/dev/null | grep -q "$ZISK_VERSION"; then
  curl -sSf https://raw.githubusercontent.com/0xPolygonHermez/zisk/main/ziskup/install.sh -o ziskup.sh
  bash ziskup.sh --version "$ZISK_VERSION" --provingkey 2>&1 | tail -20
fi
cargo-zisk --version
[ -d zisk-eth-client ] || git clone https://github.com/0xPolygonHermez/zisk-eth-client
cd zisk-eth-client && git checkout -q "$ZISK_ETH_CLIENT_REV" && git submodule update --init --recursive
cargo build --release --bin input-gen 2>&1 | tail -3
for g in stateless-validator-reth stateless-validator-ethrex; do
  (cd bin/guests/$g && cargo-zisk build --release 2>&1 | tail -3)
done
find . -path '*riscv64ima-zisk-zkvm-elf/release/zec-*' -type f -perm -u+x | xargs sha256sum | tee "$WORK/zisk-elfs.sha256"
