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
- **Fresh blocks are not possible with free RPCs.** Witnesses rebuilt from `eth_getProof` lack the trie nodes a
  block needs for deletions: Lambda (`NodeNotFoundOnBranchNode`), ZisK reth (zeth-mpt panic) and ZisK ethrex
  guests all reject them, and rsp's host check finds a state-root mismatch. ethrex-replay only passes because it
  executes with live RPC access. Fresh blocks need `debug_executionWitness` from a reth/ethrex node (own node or
  paid provider). drpc's public endpoint also hit its global rate limit.
- **Inputs used instead:** the 15 mainnet blocks whose real `debug_executionWitness` witnesses ship in
  zisk-eth-client v0.14.0 (`bin/guests/stateless-validator-reth/inputs`), blocks 24626900–26235168,
  5–58 Mgas, 60–641 txs. `inputs/zisk_reth_witness.py` extracts each witness; the shim serves it, and
  ethrex-replay (→ Lambda converter), ZisK input-gen (ethrex) and rsp (Pico) build their inputs from it.
  ZisK reth uses the original sample file. All 15 × 4 inputs built and execute (checked 58.9 Mgas block 24628611
  on Lambda and ZisK ethrex). Hashes: `inputs.sha256`; block list: `blocks.tsv`.
- Pico's `single_node_mle.sh` builds with `CARGO_BUILD_JOBS=8` by default; set to all cores.
- Matrix started 20:20 UTC on the 8×5090 host, 1 run per block per configuration, every proof verified.
  First row: Lambda 1 GPU, block 24626900 (16 Mgas): 8.03 s, verified.
- 20:30 UTC: ZisK prints `Proof generated in X s`; run/zisk.sh grepped `proving time`, and under `set -euo pipefail`
  the failed grep ended the script after one block without writing a row. Fixed; restarted the queue as
  ZisK 1 GPU (ethrex, reth) → Pico 1 GPU → matrix phases 8, 2. ZisK per block ≈ 25 s wall
  (prove + verify + process start) once its ROM files exist (one-time ROM setup ≈ 2 min per ELF).
- 20:58 UTC: Pico one-process-per-block spent ~7.5 min per block outside the timed window (keygen 166 s +
  CUDA JIT warm-up); first block 24626900: e2e-compress 10.39 s. Switched run/pico.sh to one resident process
  per GPU configuration (`MLE_BLOCKS=...`), the shape of Pico's own `sweep_reth_mle.sh`, which its authors
  call the only one whose per-block e2e means production. A warm-up block is proved first and not recorded.
  The per-process attempt's log is kept under `logs/pico-per-process-attempt/`.
  Note: Lambda and ZisK run one process per block; their reported timers also exclude setup
  (Lambda `Proving time`, ZisK `Proof generated in`).
- 20:59–21:23 UTC lost: `pkill -f "^tmux new -d -s calib"` meant for a stale client matched the tmux *server*
  (it keeps the first client's command line), which killed the matrix session. Restarted from the same point
  (Pico 1 GPU resident, then phases 8, 2). Lesson: stop sessions with `tmux kill-session`, never by pattern.
- Pico 1 GPU (resident): 12/15 verified. Blocks 26235156/26235159/26235168 fail: the guest exits with code 1
  (`snapshot pipeline failed: AbnormalTermination { reason: Exit, exit_code: 1 }`) though rsp's host
  execution of the same input passes. Pico's bundled `perf/bench_data/rv64/reth-elf` (last changed
  2026-11-23, v3.2.0) likely predates a chain-config change those blocks need. Fix to try after the matrix
  (compiling now would perturb the timed runs): build the guest from rsp `pico-rv64` at PICO_RSP_REV,
  regenerate the AOT crates, rerun those 3 blocks.
- 21:31 UTC: Lambda 8-GPU 1×8 cluster, cold single runs: 24.2 s (16 Mgas) and 25.7 s (49 Mgas), slower than
  1 GPU. Cause: run 1's `PUBLISHED WALL` counts from process start; the coordinator's own timeline shows
  ~9 s before `attempt-start` (pinning a 32 GB host pool alone: 6.3 s) and PUBLISHED at t=16.3 s for the
  49 Mgas block (1 GPU: 19.1 s). In it, the 8 workers finish the base in ~1.6 s; the rest is the coordinator's
  recursion levels on its single card. Cluster modes now run every block twice in the same processes and
  record the warm run (cold attempt logs in `logs/lambda-8gpu-cold-attempt/`). Restarted phases 8, 2.
- 23:05 UTC: matrix done (270 rows). Summary: `results/20261207-8x5090/SUMMARY.md`.
- Pico's 3 failing blocks with a guest rebuilt from rsp `pico-rv64` (sha256 21541f74…, `setup/pico_guest.sh`):
  same failure (guest panics, `panic=abort` → exit 1; Pico does not surface the message), and the 12 other
  blocks within ±3 % of the bundled guest (`results/20261207-pico-rsp-guest/`). So not the ELF version.
  rsp's native host executor accepts the same inputs. Open: a debug guest build to see the panic.
- 23:22 UTC: destroyed 64631957. Inputs published as release `inputs-20261207` (sha256 in
  `results/20261207-8x5090/inputs-zs.tgz.sha256`). Vast credit 1020 → 985.93: the whole project cost ≈ $34.
