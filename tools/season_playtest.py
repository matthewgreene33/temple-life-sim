#!/usr/bin/env python3
"""Run many whole Seasons with tools/season_playtest.gd and sum up what went wrong.

    python3 tools/season_playtest.py --godot /path/to/godot --seeds 1-24 --out /tmp/seasons
    python3 tools/season_playtest.py --godot ... --seeds 7,423701 --jobs 2 -- --stir --play

The half-way save/load check plays the Season a second time, so only the first four seeds get it;
add --save-checks -1 after changing anything a save has to replay.

Arguments after `--` go to every Season. Each seed leaves <out>/<seed>.json, .log and .txt (the
feed); <out>/summary.md sums them up. Exits 1 if any Season broke.
"""
import argparse
import concurrent.futures
import json
import os
import re
import subprocess
import sys
from collections import Counter, defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ENGINE_ERROR = re.compile(r"SCRIPT ERROR|^ERROR:|Parse Error|Failed to load script")


def seeds_of(text):
    out = []
    for part in text.split(","):
        a, _, b = part.partition("-")
        out += range(int(a), int(b or a) + 1)
    return out


def run(seed, args, extra, check_save=True):
    base = os.path.join(args.out, str(seed))
    if os.path.exists(base + ".json"):
        os.remove(base + ".json")
    cmd = [args.godot, "--headless", "--path", ROOT, "-s", "res://tools/season_playtest.gd", "--",
           f"--seed={seed}", f"--out={base}.json", f"--feed={base}.txt"] + extra
    if not check_save:
        cmd.append("--no-save")
    with open(base + ".log", "w") as log:
        try:
            code = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, timeout=args.timeout).returncode
        except subprocess.TimeoutExpired:
            code = "timeout"
    errors = Counter()
    with open(base + ".log", errors="replace") as log:
        lines = log.read().splitlines()
    for i, line in enumerate(lines):
        if ENGINE_ERROR.search(line):
            where = lines[i + 1].strip() if i + 1 < len(lines) else ""
            errors[f"{line.strip()} | {where}"] += 1
    report = None
    if os.path.exists(base + ".json"):
        with open(base + ".json") as f:
            report = json.load(f)
    print(f"seed {seed}: exit {code}, {sum(errors.values())} engine errors", flush=True)
    return seed, code, errors, report


def summarise(results):
    out, broken = [], False
    reports = [(s, r) for s, _, _, r in results if r]
    out.append(f"# {len(results)} Seasons\n")
    for seed, code, errors, report in results:
        if code != 0 or report is None:
            out.append(f"- seed {seed}: did not finish (exit {code})")
            broken = True
    errs, where = Counter(), defaultdict(set)
    for seed, _, errors, _ in results:
        for k, n in errors.items():
            errs[k] += n
            where[k].add(seed)
    out.append("\n## Engine errors")
    out += [f"- {n}x (seeds {sorted(where[k])}): {k}" for k, n in errs.most_common()] or ["- none"]
    out.append("\n## Broken invariants")
    rows = [f"- seed {s}: {p['kind']} x{p['count']}, first day {p['day']} {p['time']}: {p['detail']}"
            for s, r in reports for p in r["problems"]]
    out += rows or ["- none"]
    broken = broken or bool(errs) or bool(rows)
    out.append("\n## Save and load half way")
    for s, r in reports:
        save = r.get("save")
        if save and not (save.get("loads_same") and save.get("carries_on_same", True)):
            out.append(f"- seed {s}: DIFFERS {json.dumps(save)}")
            broken = True
    loads = sorted(r["save"]["load_ms"] / 1000 for _, r in reports if r.get("save"))
    if loads:
        out.append(f"- {len(loads)} reloads checked; loading took {loads[0]:.0f} to {loads[-1]:.0f} s "
                   f"(median {loads[len(loads) // 2]:.0f} s)")
    out.append("\n## Speed")
    days = [d for _, r in reports for d in r["days"]]
    if days:
        ms = sorted(d["ms"] / 1000 for d in days)
        out.append(f"- seconds of computing per game day: median {ms[len(ms) // 2]:.0f}, worst {ms[-1]:.0f}")
    for s, r in reports:
        if r["slow"]:
            worst = max(r["slow"], key=lambda x: x["ms"])
            out.append(f"- seed {s}: {len(r['slow'])}{'+' if len(r['slow']) == 40 else ''} minutes over 250 ms, "
                       f"worst {worst['ms']:.0f} ms on day {worst['day']} {worst['time']}")
    out.append("\n## Endings")
    out += [f"- {k}: {n}" for k, n in Counter(r["ending"].get("title", "did not end") for _, r in reports).most_common()]
    out.append("\n## Fires")
    for s, r in reports:
        for f in r["fires"]:
            out.append(f"- seed {s}: day {f['day']} {f['time']} {f['room']}, {f['minutes']} min, "
                       f"{f['peak']} tiles, {'out' if f['out'] else 'STILL BURNING'}, "
                       f"fought by {', '.join(f['fighters']) or 'NOBODY'}")
    out.append("\n## Thick smoke")
    rooms = Counter()
    for s, r in reports:
        for room, v in r["smoke"].items():
            rooms[(room, "during a fire" if v["burning"] else "no fire, " + "/".join(v["lit_sources"]) )] += 1
    out += [f"- {room} ({why}): {n} Seasons" for (room, why), n in rooms.most_common()]
    out.append("\n## Most repeated lines (most times in one Season)")
    top = {}
    for s, r in reports:
        for x in r["repeats"]:
            row = top.setdefault(x["key"], [0, 0, x["like"], s])
            row[1] += 1
            if x["n"] > row[0]:
                row[0], row[2], row[3] = x["n"], x["like"], s
    out += [f"- {n}x in seed {s} (8+ times in {m} Seasons): {like}"
            for n, m, like, s in sorted(top.values(), reverse=True)[:30]]
    return "\n".join(out) + "\n", broken


def main():
    argv, extra = sys.argv[1:], []
    if "--" in argv:
        argv, extra = argv[:argv.index("--")], argv[argv.index("--") + 1:]
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    ap.add_argument("--seeds", default="1-12")
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--out", default="season_playtest_out")
    ap.add_argument("--save-checks", type=int, default=4,
                    help="check save/load on this many of the seeds (it doubles a Season's time); -1 for all")
    ap.add_argument("--timeout", type=int, default=3600, help="seconds per Season")
    args = ap.parse_args(argv)
    args.out = os.path.abspath(args.out)
    os.makedirs(args.out, exist_ok=True)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        seeds = seeds_of(args.seeds)
        checked = set(seeds if args.save_checks < 0 else seeds[:args.save_checks])
        results = list(pool.map(lambda s: run(s, args, extra, s in checked), seeds))
    text, broken = summarise(results)
    with open(os.path.join(args.out, "summary.md"), "w") as f:
        f.write(text)
    print(text)
    return 1 if broken else 0


if __name__ == "__main__":
    sys.exit(main())
