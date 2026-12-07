# Results

Source: `results.tsv` (every run, raw logs in `logs/`, hardware in `hw/`). Run in progress: 1 GPU done for Lambda and ZisK; Pico, 8 GPUs and 2 GPUs pending.
Cell: seconds of the warm run, verified. `FAIL`: no verified proof. Blank: not run.

| block | gas / txs | lambda ethrex 1gpu | zisk ethrex 1gpu | zisk reth 1gpu |
|---|---|---|---|---|
| 24626900 | 16M / 221 tx | 8.03 | 7.84 | 8.02 |
| 24628590 | 49M / 478 tx | 19.09 | 18.72 | 17.27 |
| 24628595 | 54M / 641 tx | 18.67 | 19.86 | 18.43 |
| 24628607 | 7M / 66 tx | 6.15 | 6.58 | 6.30 |
| 24628608 | 12M / 146 tx | 6.78 | 7.18 | 7.05 |
| 24628611 | 58M / 627 tx | 19.84 | 23.25 | 19.75 |
| 24647140 | 7M / 60 tx | 5.93 | 6.62 | 6.24 |
| 24697070 | 17M / 270 tx | 8.76 | 8.69 | 8.92 |
| 24697073 | 22M / 308 tx | 8.34 | 9.32 | 9.29 |
| 25229951 | 57M / 420 tx | 17.16 | 17.66 | 16.84 |
| 25229955 | 39M / 305 tx | 13.73 | 14.12 | 13.64 |
| 25229957 | 9M / 107 tx | 6.24 | 6.61 | 6.28 |
| 26235156 | 5M / 91 tx | 5.17 | 5.09 | 5.04 |
| 26235159 | 57M / 532 tx | 19.53 | 21.64 | 19.52 |
| 26235168 | 29M / 260 tx | 12.90 | 12.70 | 11.90 |

## Summary

| prover | guest | mode | blocks ok | failed | median s | p90 s | max s | <10 s | <12 s | proof KB |
|---|---|---|---|---|---|---|---|---|---|---|
| lambda | ethrex | 1gpu | 15 | 0 | 8.76 | 19.53 | 19.84 | 8/15 | 8/15 | 422 |
| zisk | ethrex | 1gpu | 15 | 0 | 9.32 | 21.64 | 23.25 | 8/15 | 8/15 | 413 |
| zisk | reth | 1gpu | 15 | 0 | 9.29 | 19.52 | 19.75 | 8/15 | 9/15 | 413 |
