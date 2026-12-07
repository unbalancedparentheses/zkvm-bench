#!/usr/bin/env bash
# On the rented host, as root (Vast containers run as root).
# Toolchains shared by all three provers. Image: nvidia/cuda:12.9.1-devel-ubuntu22.04.
set -euo pipefail
. "$(dirname "$0")/../versions.env"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y --no-install-recommends \
  build-essential cmake git curl wget jq unzip xz-utils pkg-config libssl-dev ca-certificates gnupg \
  m4 libgmp-dev libmpfr-dev libmpc-dev libomp-dev nlohmann-json3-dev libsodium-dev libgrpc++-dev \
  libprotobuf-dev libopenmpi-dev openmpi-bin nasm libsecp256k1-dev libclang-dev \
  google-perftools libgoogle-perftools-dev numactl apache2-utils g++-11 python3 python3-pip time htop tmux

# LLVM (Lambda's guest needs clang/lld 21 with RISC-V)
if ! command -v clang-$LLVM_VERSION >/dev/null; then
  wget -qO /etc/apt/trusted.gpg.d/apt.llvm.org.asc https://apt.llvm.org/llvm-snapshot.gpg.key
  echo "deb http://apt.llvm.org/jammy/ llvm-toolchain-jammy-$LLVM_VERSION main" > /etc/apt/sources.list.d/llvm.list
  apt-get update -y && apt-get install -y clang-$LLVM_VERSION lld-$LLVM_VERSION llvm-$LLVM_VERSION
fi
for t in clang clang++ lld ld.lld llvm-ar llvm-ranlib; do ln -sf "$(command -v $t-$LLVM_VERSION)" /usr/local/bin/$t; done

# protoc 21.12 (Pico: Ubuntu's protobuf-compiler lacks the includes it needs)
if ! protoc --version 2>/dev/null | grep -q 3.21.12; then
  cd /tmp && wget -q https://github.com/protocolbuffers/protobuf/releases/download/v21.12/protoc-21.12-linux-x86_64.zip
  unzip -o -q protoc-21.12-linux-x86_64.zip -d /usr/local && rm protoc-21.12-linux-x86_64.zip
fi

# Rust
command -v rustup >/dev/null || curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain none
. "$HOME/.cargo/env"

mkdir -p "$WORK"
# Facts about this host, for the log
{
  echo "== host"; hostname; date -u
  nvidia-smi --query-gpu=index,name,driver_version,memory.total,pcie.link.gen.max,pcie.link.width.max --format=csv
  nvidia-smi topo -m || true
  lscpu | grep -E "Model name|Socket|Core|Thread|NUMA node"
  free -g | head -2
  echo "memlock: $(ulimit -l)"
  nvcc --version | tail -1
} | tee "$WORK/host.txt"
