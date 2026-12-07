#!/usr/bin/env bash
# Hardware snapshot for a results directory: run/hwsnap.sh DIR
set -uo pipefail
d=$1/hw; mkdir -p "$d"
nvidia-smi -q > "$d/nvidia-smi-q.txt" 2>&1
nvidia-smi --query-gpu=index,name,driver_version,clocks.max.sm,clocks.max.mem,power.limit,pcie.link.gen.current,pcie.link.gen.max,pcie.link.width.current,pcie.link.width.max --format=csv > "$d/gpus.csv" 2>&1
nvidia-smi topo -m > "$d/topo.txt" 2>&1
lscpu > "$d/lscpu.txt"; free -g > "$d/free.txt"; uname -a > "$d/uname.txt"
nvcc --version > "$d/nvcc.txt" 2>&1
{ echo "vast_instance=${VAST_INSTANCE:-unknown}"; echo "vast_offer=${VAST_OFFER:-unknown}"; echo "vast_machine=${VAST_MACHINE:-unknown}"; date -u; } > "$d/vast.txt"
