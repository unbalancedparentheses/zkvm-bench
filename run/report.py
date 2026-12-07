#!/usr/bin/env python3
"""results.tsv -> results.md: per block, the best warm run of every prover/guest/mode, and a summary.

    run/report.py RESULTS_DIR [INPUTS_DIR]
"""
import csv, json, statistics, sys
from collections import defaultdict
from pathlib import Path

out = Path(sys.argv[1]); inputs = Path(sys.argv[2] if len(sys.argv) > 2 else "/work/inputs")
rows = list(csv.DictReader(open(out / "results.tsv"), delimiter="\t"))
gas = {}
for c in (inputs / "caches").glob("cache_mainnet_*.json"):
    try:
        b = json.loads(c.read_text())["blocks"][0]["header"]
        gas[c.stem.split("_")[-1]] = int(str(b.get("gas_used", 0)), 0) if isinstance(b.get("gas_used"), str) else b.get("gas_used")
    except Exception:
        pass
GPUS = lambda m: m.split("gpu")[0]
best = defaultdict(lambda: None)  # (block, prover, guest, mode) -> (seconds, verified)
fails = defaultdict(int)
for r in rows:
    k = (r["block"], r["prover"], r["guest"], r["mode"])
    if r["seconds"] == "NA" or r["verified"] != "yes":
        fails[k] += 1
        continue
    s = float(r["seconds"])
    # warm run: skip run 1 when later runs exist
    if best[k] is None or (r["run"] != "1" and (best[k][2] == "1" or s < best[k][0])) or (best[k][2] == "1" and r["run"] == "1" and s < best[k][0]):
        best[k] = (s, r["proof_bytes"], r["run"])
cols = sorted({(p, g, m) for (_, p, g, m) in list(best) + list(fails)}, key=lambda x: (int(GPUS(x[2])), x[0], x[1], x[2]))
blocks = sorted({k[0] for k in list(best) + list(fails)})
md = ["# Results", "", f"Source: `{out.name}/results.tsv` (every run, raw logs in `logs/`, hardware in `hw/`).",
      "Cell: seconds of the warm run, verified. `FAIL`: no verified proof. Blank: not run.", ""]
md.append("| block | gas | " + " | ".join(f"{p} {g} {m}" for p, g, m in cols) + " |")
md.append("|---|---|" + "---|" * len(cols))
for b in blocks:
    cells = []
    for p, g, m in cols:
        v = best[(b, p, g, m)]
        cells.append(f"{v[0]:.2f}" if v else ("FAIL" if fails[(b, p, g, m)] else ""))
    md.append(f"| {b} | {gas.get(b, '')} | " + " | ".join(cells) + " |")
md += ["", "## Summary", "", "| prover | guest | mode | blocks ok | failed | median s | p90 s | max s | <10 s | <12 s | proof KB |", "|---|---|---|---|---|---|---|---|---|---|---|"]
for p, g, m in cols:
    xs = sorted(best[(b, p, g, m)][0] for b in blocks if best[(b, p, g, m)])
    sizes = [int(best[(b, p, g, m)][1]) for b in blocks if best[(b, p, g, m)] and best[(b, p, g, m)][1].isdigit()]
    nf = sum(1 for b in blocks if not best[(b, p, g, m)] and fails[(b, p, g, m)])
    if not xs:
        md.append(f"| {p} | {g} | {m} | 0 | {nf} | | | | | | |"); continue
    p90 = xs[min(len(xs) - 1, int(round(0.9 * (len(xs) - 1))))]
    md.append(f"| {p} | {g} | {m} | {len(xs)} | {nf} | {statistics.median(xs):.2f} | {p90:.2f} | {xs[-1]:.2f} | "
              f"{sum(x < 10 for x in xs)}/{len(xs)} | {sum(x < 12 for x in xs)}/{len(xs)} | "
              f"{(statistics.median(sizes) / 1000):.0f} |" if sizes else "|")
(out / "results.md").write_text("\n".join(md) + "\n")
print("\n".join(md))
