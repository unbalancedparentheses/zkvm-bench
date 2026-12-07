#!/usr/bin/env bash
# Rent a Vast offer: vast/rent.sh <offer-id> [label]
# Search offers first, e.g. the final host:
#   uvx vastai search offers 'num_gpus=8 gpu_name=RTX_5090 cpu_ram>=512 verified=true' -o dph_total
set -euo pipefail
uvx vastai create instance "$1" --image nvidia/cuda:12.9.1-devel-ubuntu22.04 \
  --disk 400 --ssh --direct --label "${2:-zkvm-bench}"
