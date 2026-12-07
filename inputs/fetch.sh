#!/usr/bin/env bash
# Fetch N fresh consecutive mainnet blocks and build every prover's input from one witness.
#   inputs/fetch.sh N            (on the rented host, after setup/*.sh)
# Each block must be fetched within ~25 min of being mined: the free RPC is not an archive node.
# Steps per block:
#   1. ethrex-replay block N: witness from eth_getProof, executes it natively (state root checked), writes the cache
#   2. Lambda input:  ethrex-block-converter cache -> lambda/<N>.bin
#   3. ZisK inputs:   input-gen (ethrex, reth) against the witness shim
#   4. Pico input:    rsp against the witness shim
set -euo pipefail
. "$(dirname "$0")/../versions.env"; . "$HOME/.cargo/env"
N=${1:-30}
D=$WORK/inputs; mkdir -p $D/{caches,lambda,zisk-ethrex,zisk-reth,pico,logs}
rpc() { curl -s -m 20 -X POST -H 'content-type: application/json' --data "$1" "$RPC_UPSTREAM"; }
head=$(rpc '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' | jq -r .result)
first=$(( head - 2 ))
echo "fetching $N blocks from $first down" | tee -a $D/logs/fetch.log
python3 -I "$(dirname "$0")/witness_shim.py" --caches $D/caches --upstream "$RPC_UPSTREAM" --port 18545 \
  2>>$D/logs/shim.log & SHIM=$!; trap 'kill $SHIM' EXIT
# All N fetches start at once: each is latency-bound (~6 calls/s, ~15-20 min for a full block) and must end
# before the upstream full node prunes the block's state (~128 blocks, ~25 min).
fetch_one() {
  b=$1; t0=$(date +%s)
  if REPLAY_RPC_RPS=${REPLAY_RPC_RPS:-20} $WORK/ethrex-replay/target/release/ethrex-replay block $b \
       --rpc-url http://127.0.0.1:18545 --cache-dir $D/caches --cache-level on --no-zkvm \
       > $D/logs/replay_$b.log 2>&1; then
    echo "$b witness $(( $(date +%s) - t0 ))s"
  else
    echo "$b replay FAILED after $(( $(date +%s) - t0 ))s: $(grep -v '^\s*$' $D/logs/replay_$b.log | tail -1)"
  fi
}
for i in $(seq 0 $((N - 1))); do fetch_one $(( first - i )) & done 2>&1 | tee -a $D/logs/fetch.log
wait
# Conversions read only the caches; done after the time-critical fetches.
for c in $D/caches/cache_mainnet_*.json; do
  b=$(basename $c .json); b=${b##*_}
  $WORK/lambda_vm/tooling/ethrex-block-converter/target/release/ethrex-block-converter "$c" $D/lambda/$b.bin \
    > $D/logs/convert_$b.log 2>&1 && echo "$b lambda ok" || echo "$b lambda FAILED"
  (cd $WORK/zisk-eth-client && for cl in ethrex reth; do
     ./target/release/input-gen -c $cl rpc -u http://127.0.0.1:18545 -b $b > $D/logs/zisk_${cl}_$b.log 2>&1 \
       && mv ${cl}-inputs/*_${b}_*.bin $D/zisk-$cl/ && echo "$b zisk-$cl ok" || echo "$b zisk-$cl FAILED"
   done)
  (cd $WORK/rsp && ./target/release/rsp --block-number $b --rpc-url http://127.0.0.1:18545 --cache-dir $D/pico \
     > $D/logs/pico_$b.log 2>&1 && echo "$b pico ok" || echo "$b pico FAILED")
done | tee -a $D/logs/fetch.log
