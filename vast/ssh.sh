#!/usr/bin/env bash
# Print or open an SSH session to a Vast instance: vast/ssh.sh <instance-id> [cmd...]
# The API key is read by the vastai CLI from ~/.config/vastai/vast_api_key.
set -euo pipefail
id=$1; shift
url=$(uvx vastai ssh-url "$id")
hostport=${url#ssh://}; user=${hostport%@*}; hp=${hostport#*@}; host=${hp%:*}; port=${hp##*:}
exec ssh -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 -p "$port" "$user@$host" "$@"
