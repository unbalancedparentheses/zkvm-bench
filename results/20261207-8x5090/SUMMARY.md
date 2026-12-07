# Summary — 2026-12-07, 8×RTX 5090 (Vast 64631957, EPYC 9B14, 755 GB, PCIe 5 x16)

15 mainnet blocks (5–58 Mgas) with real `debug_executionWitness` witnesses; every prover proves the same
witness. Seconds = each prover's own proving timer (setup excluded), warm run where processes were reused;
every proof verified. Like-for-like on the 12 blocks all configurations proved (Pico's bundled reth guest
fails 3 blocks, see LOG.md):

| GPUs | prover / guest / mode | median s | mean s | max s |
|---|---|---|---|---|
| 1 | Lambda #1014 / ethrex | **8.55** | 11.56 | 19.84 |
| 1 | ZisK 1.4.0-alpha / ethrex | 9.00 | 12.20 | 23.25 |
| 1 | ZisK / reth | 9.10 | **11.50** | **19.75** |
| 1 | Pico 3.2.0 / reth (rsp) | 12.09 | 15.31 | 28.28 |
| 2 | Lambda / two-card split (in-process) | 7.69 | 9.91 | 16.23 |
| 2 | Lambda / 2-node localhost cluster | 8.06 | 10.17 | 16.49 |
| 2 | ZisK / ethrex | 5.26 | 6.98 | 12.50 |
| 2 | ZisK / reth | **5.31** | **6.67** | **11.24** |
| 2 | Pico / reth | 7.01 | 8.27 | 14.60 |
| 8 | Lambda / cluster 1 coord + 7×1 card | 9.92 | 11.06 | 14.95 |
| 8 | Lambda / cluster 2-card coord + 3×2 cards | 8.88 | 10.10 | 15.19 |
| 8 | ZisK / ethrex, one process | 3.50 | 4.14 | 6.78 |
| 8 | ZisK / reth, one process | 3.33 | 3.93 | 6.22 |
| 8 | ZisK / reth, mpirun -np 4 (2 GPUs/rank) | **2.68** | **3.35** | **5.43** |
| 8 | Pico / reth | 5.13 | 5.31 | 8.19 |

Proof sizes: Lambda 340–850 KB (compression 1, grows with the block; cluster archives larger), ZisK 413 KB
(VadcopFinal), Pico 299 KB (compress).

Takeaways:
- **1 GPU: Lambda ≈ ZisK**, both ahead of Pico by ~30 %. Lambda leads ZisK on the same ethrex guest
  (median 8.55 vs 9.00 s; 58 Mgas block 19.8 vs 23.3 s); ZisK's reth guest ties Lambda.
- **Lambda does not scale past 1 GPU on one machine.** Two-card split: −10 % median, −20 % on large blocks.
  8-GPU cluster: no better than 1 GPU on small blocks, ~25 % better on large ones. The workers finish the base
  in ~1.6 s; the coordinator's recursion levels on its own card(s) dominate.
- **ZisK scales ~1.7× at 2 GPUs and ~2.7–3.4× at 8**; with 4 MPI ranks every block is under 5.5 s.
- **Pico scales ~1.7× at 2 and ~2.4× at 8**, between the two.
- Lambda's cluster run 1 counts process start-up (~9 s incl. pinning a 32 GB host pool); the table uses run 2.
