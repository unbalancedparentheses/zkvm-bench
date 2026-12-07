#!/usr/bin/env python3
"""Fill NA ZisK times in results.tsv from the run logs ('Proof generated in X s').
Needed only for rows written before run/zisk.sh parsed that line.   run/fill_zisk_times.py OUT"""
import re, sys
from pathlib import Path
out = Path(sys.argv[1]); tsv = out / "results.tsv"
rows = [l.split("\t") for l in tsv.read_text().splitlines()]
for r in rows[1:]:
    if r[0] == "zisk" and r[5] == "NA" and r[8] != "prove-failed":
        log = out / "logs" / f"zisk-{r[1]}-{r[2]}-{r[3]}-{r[4]}.log"
        m = re.findall(r"Proof generated in ([0-9.]+)s", log.read_text(errors="replace")) if log.exists() else []
        if m:
            r[5] = m[-1]
tsv.write_text("\n".join("\t".join(r) for r in rows) + "\n")
