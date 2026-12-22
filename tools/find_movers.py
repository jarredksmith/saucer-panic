#!/usr/bin/env python3
"""Plays every table, in every special mode, and lists the parts that stand still at first and
move later (assets/movers.json). Run it again after changing a table's toys:
    python3 tools/find_movers.py /path/to/Godot"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = sys.argv[1]
RULES = [None, None, "oklahoma", "lastresort", "deadair", "badmedicine", "slingshot", "founding", "cushions"]
OUT = os.path.join(ROOT, "assets", "movers.json")
found = json.load(open(OUT)) if os.path.exists(OUT) and "--keep" in sys.argv else {}
if not found:
    json.dump({}, open(OUT, "w"))

def run(job):
    t, ok, secs = job
    a = [G, "--headless", "--path", ROOT, "--audio-driver", "Dummy", "--", "--table=%d" % t, "--sim=%d" % secs, "--movers"]
    if ok: a.append("--ok=" + ok)
    out = subprocess.run(a, capture_output=True, text=True).stdout
    m = re.search(r"^MOVERS (\S+) (.*)$", out, re.M)
    return (m.group(1), [x for x in m.group(2).split(",") if x]) if m else (None, [str(job)])

jobs = []
for t, r in enumerate(RULES):
    jobs.append((t, None, 2400))
    if r:
        src = open(os.path.join(ROOT, "scripts", "rules_%s.gd" % r)).read()
        jobs += [(t, k, 400) for k in sorted(set(re.findall(r'what == "([a-z0-9]+)"', src)))]
    if r == "slingshot":
        jobs += [(t, "w%d" % i, 250) for i in range(1, 11)]
with ThreadPoolExecutor(2) as ex:
    for tid, keys in ex.map(run, jobs):
        if tid is None: print("FAILED", keys); continue
        found.setdefault(tid, []); found[tid] = sorted(set(found[tid]) | set(keys))
json.dump(found, open(OUT, "w"), indent=1)
print({k: len(v) for k, v in found.items()})
