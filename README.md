# zkvm-bench

Reproducible benchmark of three RISC-V (RV64) zkVMs proving fresh Ethereum
mainnet blocks on RTX 5090s, with 1, 2 and 8 GPUs:

| zkVM | Version | Guest(s) | Final proof |
|---|---|---|---|
| [Lambda VM](https://github.com/yetanotherco/lambda_vm) | PR #1014 (`noepoch/whir`), pinned commit in `versions.env` | ethrex | levels file, `--compression` 1–4 |
| [ZisK](https://github.com/0xPolygonHermez/zisk) | v1.4.0-alpha (zisk-eth-client v0.14.0) | ethrex, reth | `VadcopFinal` / `--minimal` |
| [Pico](https://github.com/brevis-network/pico) | v3.2.0 (+ brevis RSP `pico-rv64`) | reth (RSP) | `compress` |

Work in progress. The running log is [LOG.md](LOG.md).

## Method

- **One machine for everyone.** Every prover runs on the same rented host, one
  prover at a time. The 1- and 2-GPU configurations are subsets of the same
  8×5090 box (`CUDA_VISIBLE_DEVICES`), so CPU, RAM, driver and PCIe are equal.
- **Each prover in its own production mode**, through its own CLI, not a
  wrapper:
  - Lambda: 1 GPU `cli prove`; 2 GPUs the in-process two-card split (default)
    and a 2-node localhost cluster; 8 GPUs the TCP cluster (`cli worker` +
    `cli prove --topology`).
  - ZisK: `cargo-zisk prove --asm --gpu` (one process uses every visible GPU);
    8 GPUs also `mpirun -np 4` (2 GPUs per process), ZisK's own recommendation.
  - Pico: `single_node_mle.sh N`, `MLE_STEP=compress`.
- **Same blocks.** Fresh mainnet blocks spread over gas used. Each prover gets
  its inputs from the same RPC for the same block numbers.
- **What is timed:** from loaded input to the final proof, as each prover's own
  timer reports it. Setup, key loading and input fetching are excluded and
  logged separately. One untimed warm-up run first.
  - Lambda: `--time` (1 process) or `CLUSTER PROVE RUN n PUBLISHED WALL` (cluster).
  - ZisK: its proving time (input load → final proof).
  - Pico: `e2e-compress`.
- **Every proof is verified**; a failed verification is a failed run.
- **Reported:** median / p90 / max per configuration, share under 10 s and 12 s,
  scaling 1→2→8, proof size, security bits, cost per proof from the hourly price.

## Guest matrix

| | ethrex guest | reth guest |
|---|---|---|
| Lambda | native | N/A: lambda_vm has no reth guest (porting one is new work) |
| ZisK | zisk-eth-client `zec-ethrex` | zisk-eth-client `zec-reth` (their ethproofs default) |
| Pico | N/A: only through ere on Pico 3.1, whose keys/proofs are incompatible with 3.2 | brevis rsp `reth-elf` (native) |

No guest runs on all three. Shared guests: ethrex (Lambda, ZisK) and reth (ZisK, Pico).

## Inputs

Fresh mainnet blocks, fetched at the chain head. No free RPC serves `debug_executionWitness`, so
`ethrex-replay` builds the witness from `eth_getProof` (drpc) and `inputs/witness_shim.py` serves it as
`debug_executionWitness` to ZisK's `input-gen` and Pico's `rsp`: every prover proves the same witness.
Block numbers and input hashes are in each results directory (`inputs.sha256`); the input files are
published as a release asset of this repo, so the run can be repeated without an RPC.

## Reproduce

1. Rent a host. Filter used: `num_gpus=8 gpu_name=RTX_5090 cpu_ram>=512 verified=true`, newest CPU available
   (Zen 5 if listed; this run: EPYC 9B14 Genoa), image and digest in `versions.env`, 500 GB disk.
   `vast/rent.sh <offer-id>`. The Vast key is read from `~/.config/vastai/vast_api_key` (never committed).
2. Copy this repo to the host and run, as root:
   `VAST_INSTANCE=<id> VAST_OFFER=<offer> VAST_MACHINE=<machine> run/all.sh 12 2`
   - setup: about 25 min (ZisK's proving key and constant trees are the longest part);
   - inputs: about 20 min per block with up to 4 at once on the free RPC (rate-limited);
   - proving matrix: about 1–1.5 h for 12 blocks.
   - cost at $7.47/h: about $25–35.
3. Results land in `/work/results/<date>/`: `results.tsv` (every run), `results.md` (table and summary),
   `logs/` (raw logs of every run), `hw/` (nvidia-smi -q, topology, lscpu, RAM, Vast ids).
   Copy that directory into `results/` of this repo.

To prove the published inputs instead of fresh blocks, download the inputs release into `/work/inputs/`
before `run/all.sh`; it then skips fetching.
