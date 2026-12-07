#!/usr/bin/env bash
# Fetch N fresh mainnet blocks and build every prover's input from one witness per block.
#   inputs/fetch.sh N [WORKERS]      (on the rented host, after setup/*.sh)
# Rolling: at most WORKERS fetches at once (free RPC rate limit), each new one takes the chain head at its start,
# so every block is fetched while the upstream full node still has its state (~128 blocks, ~25 min).
# Per block:
#   1. ethrex-replay block B (through the shim, which makes it fall back to eth_getProof on the free RPC);
#      it also executes the block natively and checks the state root
#   2. Lambda input:  ethrex-block-converter cache -> lambda/B.bin
#   3. ZisK inputs:   input-gen -c ethrex|reth against the shim (same witness)
#   4. Pico input:    rsp --features execution-witness against the shim (same witness)
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); . "$here/versions.env"; . "$HOME/.cargo/env"
N=${1:-12}; WORKERS=${2:-4}
D=$WORK/inputs; mkdir -p $D/{caches,lambda,zisk-ethrex,zisk-reth,pico,logs}
SHIM=http://127.0.0.1:18545
rpc() { curl -s -m 20 -X POST -H 'content-type: application/json' -A curl/8.5.0 --data "$1" "${RPC_UPSTREAM%%,*}"; }
if ! curl -s -m 2 -X POST -H 'content-type: application/json' --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' $SHIM | grep -q result; then
  nohup python3 -I "$here/inputs/witness_shim.py" --caches $D/caches --upstream "$RPC_UPSTREAM" --port 18545 \
    >/dev/null 2>>$D/logs/shim.log &
  sleep 2
fi

convert_one() {
  b=$1; c=$D/caches/cache_mainnet_$b.json
  $WORK/lambda_vm/tooling/ethrex-block-converter/target/release/ethrex-block-converter "$c" $D/lambda/$b.bin \
    > $D/logs/convert_$b.log 2>&1 && echo "$b lambda ok" || echo "$b lambda FAILED"
  for cl in ethrex reth; do
    (cd $WORK/zisk-eth-client && mkdir -p tmp-$cl-$b && cd tmp-$cl-$b && \
     ../target/release/input-gen -c $cl rpc -u $SHIM -b $b > $D/logs/zisk_${cl}_$b.log 2>&1 && \
     mv ${cl}-inputs/*_${b}_*.bin $D/zisk-$cl/$b.bin && cd .. && rm -rf tmp-$cl-$b) \
      && echo "$b zisk-$cl ok" || echo "$b zisk-$cl FAILED"
  done
  # Pico: the shared witness first; if rsp's host check refuses it (eth_getProof witnesses can lack the trie
  # nodes a deletion needs), rsp's own eth_getProof mode, which resolves those nodes itself.
  if (cd $WORK/rsp && ./target/release/rsp --block-number $b --rpc-url $SHIM --cache-dir $D/rsp-cache \
       > $D/logs/pico_$b.log 2>&1 && cp $D/rsp-cache/input/1/$b.bin $D/pico/$b.bin); then
    echo "$b pico ok (shared witness)"
  elif (cd $WORK/rsp && ./target-proofs/release/rsp --block-number $b --rpc-url $SHIM --cache-dir $D/rsp-cache-proofs \
       > $D/logs/pico_proofs_$b.log 2>&1 && cp $D/rsp-cache-proofs/input/1/$b.bin $D/pico/$b.bin); then
    echo "$b pico ok (rsp eth_getProof witness)"
  else
    echo "$b pico FAILED"
  fi
}

fetch_one() {
  b=$1; t0=$(date +%s)
  if REPLAY_RPC_RPS=${REPLAY_RPC_RPS:-20} $WORK/ethrex-replay/target/release/ethrex-replay block $b \
       --rpc-url $SHIM --cache-dir $D/caches --cache-level on --no-zkvm > $D/logs/replay_$b.log 2>&1 \
     && [ -f $D/caches/cache_mainnet_$b.json ]; then
    echo "$b witness $(( $(date +%s) - t0 ))s"
    convert_one $b
  else
    echo "$b replay FAILED after $(( $(date +%s) - t0 ))s: $(grep -v '^\s*$' $D/logs/replay_$b.log | grep -v Location | tail -1 | cut -c1-200)"
  fi
}

launched=0; last=0
while [ $launched -lt $N ]; do
  while [ "$(jobs -rp | wc -l)" -ge "$WORKERS" ]; do sleep 5; done
  h=$(rpc '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' | jq -r '.result // empty' 2>/dev/null)
  [ -z "$h" ] && { sleep 5; continue; }   # rate-limited: retry
  head=$(( h ))
  b=$(( head - 5 ))   # 5 behind the head: no reorgs
  [ $b -le $last ] && { sleep 6; continue; }
  last=$b; launched=$((launched + 1))
  echo "launch $launched/$N block $b (head $head)"
  fetch_one $b &
done 2>&1 | tee -a $D/logs/fetch.log
wait
