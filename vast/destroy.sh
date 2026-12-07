#!/usr/bin/env bash
# Stop paying: vast/destroy.sh <instance-id>
set -euo pipefail
echo y | uvx vastai destroy instance "$1"
