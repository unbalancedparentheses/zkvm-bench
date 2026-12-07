#!/usr/bin/env bash
# Inputs for every prover from the real witnesses shipped in zisk-eth-client v0.14.0
# (bin/guests/stateless-validator-reth/inputs: 15 mainnet blocks, witnesses from debug_executionWitness).
# Fresh blocks need debug_executionWitness, which no free RPC serves; witnesses rebuilt from eth_getProof
# lack the trie nodes deletions need, and every guest (Lambda, ZisK reth/ethrex, rsp) rejects them.
#   inputs/from_zisk_samples.sh   -> $WORK/inputs-zs/{lambda,zisk-ethrex,zisk-reth,pico}/<block>.bin
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); . "$here/versions.env"; . "$HOME/.cargo/env"
P=$WORK/inputs-zs; mkdir -p $P/{witness,caches,lambda,zisk-ethrex,zisk-reth,pico,logs}
S=$WORK/zisk-eth-client/bin/guests/stateless-validator-reth/inputs
for f in $S/*.bin; do
  b=$(basename $f | cut -d_ -f2)
  python3 -I "$here/inputs/zisk_reth_witness.py" $f | python3 -I -c 'import sys,json; print(json.dumps({"witness": json.load(sys.stdin)}))' > $P/witness/w_$b.json
  cp $f $P/zisk-reth/$b.bin
done
SHIM=http://127.0.0.1:18548
nohup python3 -I "$here/inputs/witness_shim.py" --caches $P/witness --upstream "$RPC_UPSTREAM" --port 18548 >/dev/null 2>>$P/logs/shim.log &
sleep 2
one() {
  b=$1
  $WORK/ethrex-replay/target/release/ethrex-replay block $b --rpc-url $SHIM --cache-dir $P/caches --cache-level on --no-zkvm \
    > $P/logs/replay_$b.log 2>&1 && echo "$b replay ok" || echo "$b replay FAILED"
  $WORK/lambda_vm/tooling/ethrex-block-converter/target/release/ethrex-block-converter $P/caches/cache_mainnet_$b.json $P/lambda/$b.bin \
    > $P/logs/convert_$b.log 2>&1 && echo "$b lambda ok" || echo "$b lambda FAILED"
  (cd $WORK/zisk-eth-client && rm -rf tmp-$b && mkdir tmp-$b && cd tmp-$b && ../target/release/input-gen -c ethrex rpc -u $SHIM -b $b \
    > $P/logs/zisk_ethrex_$b.log 2>&1 && mv ethrex-inputs/*_${b}_*.bin $P/zisk-ethrex/$b.bin && cd .. && rm -rf tmp-$b) \
    && echo "$b zisk-ethrex ok" || echo "$b zisk-ethrex FAILED"
  (cd $WORK/rsp && ./target/release/rsp --block-number $b --rpc-url $SHIM --cache-dir $P/rsp-cache > $P/logs/pico_$b.log 2>&1 \
    && cp $P/rsp-cache/input/1/$b.bin $P/pico/$b.bin) && echo "$b pico ok" || echo "$b pico FAILED"
}
for f in $P/zisk-reth/*.bin; do one $(basename $f .bin) & done | tee $P/logs/build.log
wait
sha256sum $P/{lambda,zisk-ethrex,zisk-reth,pico}/*.bin > $P/inputs.sha256
