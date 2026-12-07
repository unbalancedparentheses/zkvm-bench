# zkvm-bench

Reproducible benchmark of three RISC-V (RV64) zkVMs proving Ethereum
mainnet blocks on RTX 5090s, with 1, 2 and 8 GPUs:

| zkVM | Version | Guest(s) | Final proof |
|---|---|---|---|
| [Lambda VM](https://github.com/yetanotherco/lambda_vm) | PR #1014 (`noepoch/whir`), pinned commit in `versions.env` | ethrex | levels file, `--compression` 1–4 |
| [ZisK](https://github.com/0xPolygonHermez/zisk) | v1.4.0-alpha (zisk-eth-client v0.14.0) | ethrex, reth | `VadcopFinal` / `--minimal` |
| [Pico](https://github.com/brevis-network/pico) | v3.2.0 (+ brevis RSP `pico-rv64`) | reth (RSP) | `compress` |

Work in progress. The running log is [LOG.md](LOG.md).

## Results (2026-12-07)

Median seconds over 12 common mainnet blocks (5–58 Mgas), all proofs verified. Full table, per-block
results and caveats: [results/20261207-8x5090/SUMMARY.md](results/20261207-8x5090/SUMMARY.md).

| | 1 GPU | 2 GPUs | 8 GPUs |
|---|---|---|---|
| Lambda #1014 (ethrex) | **8.55** | 7.69 (split) | 8.88 (cluster 2×4) |
| ZisK 1.4.0-alpha (ethrex) | 9.00 | 5.26 | 3.50 |
| ZisK (reth) | 9.10 | **5.31** | **2.68** (mpi ×4) |
| Pico 3.2.0 (reth) | 12.09 | 7.01 | 5.13 |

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
- **Same blocks, same witness.** 15 mainnet blocks (5–58 Mgas), every prover's input built from the
  same real `debug_executionWitness` witness (see Inputs).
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

Fresh blocks were the plan, but they need `debug_executionWitness`, which no free RPC serves. Witnesses
rebuilt from `eth_getProof` (ethrex-replay's fallback) lack the trie nodes that deletions need: Lambda,
both ZisK guests and rsp all reject them (details in LOG.md). So the run uses the 15 mainnet blocks whose
real witnesses ship with zisk-eth-client v0.14.0 (blocks 24626900–26235168, `blocks.tsv`):

- `inputs/zisk_reth_witness.py` extracts each witness from ZisK's reth input file;
- `inputs/witness_shim.py` serves it as `debug_executionWitness`, forwarding other calls to free RPCs;
- ethrex-replay + lambda_vm's converter (Lambda), ZisK `input-gen -c ethrex`, and brevis rsp (Pico) build
  their inputs from it; ZisK reth uses the original file. `inputs/from_zisk_samples.sh` does all of it.

Input hashes are in each results directory (`inputs.sha256`). For fresh blocks or live mode, point the shim
at a node that serves `debug_executionWitness` (own reth/ethrex node or a paid provider).

## Reproduce

1. Rent a host. Filter used: `num_gpus=8 gpu_name=RTX_5090 cpu_ram>=512 verified=true`, newest CPU available
   (Zen 5 if listed; this run: EPYC 9B14 Genoa), image and digest in `versions.env`, 500 GB disk.
   `vast/rent.sh <offer-id>`. The Vast key is read from `~/.config/vastai/vast_api_key` (never committed).
2. Copy this repo to the host and run, as root:
   `VAST_INSTANCE=<id> VAST_OFFER=<offer> VAST_MACHINE=<machine> run/all.sh 12 2`
   - setup: about 25 min (ZisK's proving key and constant trees are the longest part);
   - inputs: `inputs/from_zisk_samples.sh`, a few minutes (then `INPUTS=/work/inputs-zs run/matrix.sh 1 "1 8 2"`);
   - proving matrix: about 1–1.5 h for 12 blocks.
   - cost at $7.47/h: about $25–35.
3. Results land in `/work/results/<date>/`: `results.tsv` (every run), `results.md` (table and summary),
   `logs/` (raw logs of every run), `hw/` (nvidia-smi -q, topology, lscpu, RAM, Vast ids).
   Copy that directory into `results/` of this repo.

To prove the published inputs: download release `inputs-20261207`, extract to `/work/inputs-zs`, run the
setup scripts, then `OUT=/work/results/<date> INPUTS=/work/inputs-zs run/matrix.sh 1 "1 8 2"` and
`run/report.py`. The 2026-12-07 run took ~3 h on the 8×5090 host including setup; the project cost ~$34.
