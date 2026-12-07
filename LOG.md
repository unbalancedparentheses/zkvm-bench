# Log

## 2026-12-07

- Picked competitors: ZisK v1.4.0-alpha and Pico v3.2.0. Airbender dropped (rv32, 80/100-bit security).
- Lambda modes read from the `noepoch/whir` source: two-card split is the default with 2 visible GPUs
  (`LAMBDA_VM_TWO_CARD_SPLIT`/`_LEVELS=auto`, since 2026-11-25); cluster supports up to 8 TCP workers,
  tested up to 3, cut weights fitted on two-machine runs only. Cluster timing line:
  `CLUSTER PROVE RUN n PUBLISHED WALL <s>` (before the post-publish check).
- Final 8×5090 host candidate: Vast offer 64197089, 2× AMD EPYC 9755 (Zen 5), 1.1 TB RAM, PCIe 5 x16, $8.54/h.
- Free RPCs probed: none serve `debug_executionWitness`; flashbots and drpc serve `eth_getProof` on recent blocks.
- Rented smoke-test host: Vast offer 64481099 (1×5090, EPYC 7742, 252 GB), $0.92/h, image
  `nvidia/cuda:12.9.1-devel-ubuntu22.04`, to debug installs before renting the 8-GPU host.
- Inputs: no public provider serves `debug_executionWitness` (lambda_vm's converter README: Alchemy and Infura
  don't either). ethrex-replay builds the same `RpcExecutionWitness` from `eth_getProof` on a free RPC.
  `inputs/witness_shim.py` serves `debug_executionWitness` from those caches and forwards everything else, so
  ZisK's input-gen and Pico's rsp read the same witness bytes as Lambda's converter.
- Smoke host: Vast memlock is 64 KB and cannot be raised inside the container (`ulimit -l unlimited` refused).
  Real cost is $1.09/h with storage.
- Lambda built (`cli --features cuda` in 1m20s). Smoke run, PR reference block 25368371 (2.4 Mgas), 1×5090 on
  EPYC 7742: 8.209 s and 8.280 s (`Proving time`), proof 343 KB at `--compression 1`, both verified.
- The Zen 5 offer (64197089, EPYC 9755) was taken before we rented it; no Zen 5 8×5090 left on Vast.
  Rented instead **64626567 → instance 64631957**: 8×5090, AMD EPYC 9B14 (Genoa, Zen 4, 96c/192t), 756 GB,
  PCIe 5 x16 per GPU, Alberta CA, $7.47/h. All provers run on this one host.
- ZisK: zisk-eth-client needs `git submodule update --init` (third_party/ziskethone). `cargo-zisk prove` has
  `-u/--unlock-mapped-memory`, used because of the memlock cap.
- Pico: `generate_crates` failed with EMFILE at the default 1024 open files; raised to the hard limit.
- N/A combinations: Lambda+reth (lambda_vm has no reth guest); Pico+ethrex (brevis ethrex `feat/pico-guest`
  builds only through ere on Pico 3.1.x, incompatible with 3.2 keys and proofs).
- ZisK's committed ethrex sample inputs trap at step 3128 under the v0.14.0 `zec-ethrex` guest (stale samples);
  the reth samples run. Our inputs come from the same `input-gen` version, so they match.
- Inputs: flashbots' `eth_getProof` window is too short; drpc works but 403s Python's default User-Agent and
  rate-limits (429) at 12 parallel fetches. One block takes ~20 min (pre-execution + witness, latency-bound).
  Fetch is now rolling with 4 workers and a retrying shim.
- 8×5090 host (EPYC 9B14), PR block 25368371: Lambda 1 GPU 4.73 s / 4.23 s; 2-GPU split 4.45 s / 4.65 s
  (no gain on a 2.4 Mgas block). ZisK reth sample block 24626900 (16 Mgas, 221 txs) proved in ~8 s
  (EXECUTE 1.0 s + inner proofs 6.5 s + final 0.2 s) but failed to save: `-o` wants a file path. Fixed.
- Destroyed smoke host 64629526 (~1h20m, ~$1.5).
