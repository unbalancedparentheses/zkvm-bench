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

## Reproduce

```sh
# Vast.ai key: ~/.config/vastai/vast_api_key (never committed)
vast/rent.sh <offer-id>          # rent the host
vast/ssh.sh <instance-id>        # get in
setup/base.sh                    # on the host: toolchains
setup/lambda.sh; setup/zisk.sh; setup/pico.sh
```

Details per step are in each script's header.
