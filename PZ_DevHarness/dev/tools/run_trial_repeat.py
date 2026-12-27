#!/usr/bin/env python3
"""Run the 1v3 deterministic trial N times and summarize staging, checks, and digests.

Dev tool only: it invokes the existing harness trial and reads its console log and optional
trial trace. It never changes mod or harness behavior; an optional trial-scenario.txt config
file is written to the dev mod's mod_storage to select seed/crit/spot ablations.
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

DEV_DIR = Path(__file__).resolve().parent.parent
HARNESS_ROOT = DEV_DIR.parent
if str(DEV_DIR) not in sys.path:
    sys.path.insert(0, str(DEV_DIR))
import parse_bridge_log as pbl  # noqa: E402

DEFAULT_CONSOLE = pbl.DEFAULT_LOG
DEFAULT_TRACE = pbl.DEFAULT_TRACE
DEFAULT_SCENARIO = pbl.DEFAULT_TRACE.parent / "trial-scenario.txt"
GIT_BASH = r"C:\Program Files\Git\bin\bash.exe"


def find_bash() -> str:
    if Path(GIT_BASH).is_file():
        return GIT_BASH
    found = shutil.which("bash")
    if found:
        return found
    return "bash"


def write_scenario(path: Path, values: dict[str, str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    lines = [f"{k}={v}" for k, v in values.items()]
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def parse_kv(text: str | None) -> dict[str, str]:
    out: dict[str, str] = {}
    if not text:
        return out
    for part in text.split(","):
        if "=" in part:
            k, v = part.split("=", 1)
            k, v = k.strip(), v.strip()
            if k:
                out[k] = v
    return out


def parse_log(log_path: Path, trace_path: Path) -> dict:
    records = pbl.read_records(log_path)
    tag = pbl.detect_tag(records)
    events = []
    for rec in records:
        category, match = pbl.classify(rec, tag)
        if category is not None:
            events.append({
                "line": rec["line"], "frame": rec["frame"], "category": category,
                "text": rec["msg"], "data": pbl.match_dict(match),
            })
    parsed = pbl.build_parsed(events)
    summary = pbl.summarize(events, parsed)
    trace_summary = pbl.summarize_trace(pbl.load_trace(trace_path)) if trace_path.is_file() else None
    result = parsed.get("result") or {}
    return {
        "tag": tag,
        "result_fields": result.get("fields") or {},
        "stage_raw": parsed["stages"][-1]["raw"] if parsed.get("stages") else None,
        "checks": parsed.get("checks") or [],
        "devchecks": parsed.get("devchecks") or [],
        "summary": {
            "shove_starts": summary["shove_starts"],
            "shove_hits": summary["shove_hits"],
            "shove_targets_max": summary["shove_targets_max"],
            "swing_starts": summary["swing_starts"],
            "swing_back": summary["swing_back"],
            "swing_forward": summary["swing_forward"],
            "melee_hits": summary["melee_hits"],
            "target_switches": summary["target_switches"],
            "retreat_move_phases": summary["retreat_move_phases"],
            "flee_events": summary["flee_events"],
        },
        "trace": trace_summary,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run the deterministic 1v3 trial repeatedly and summarize.")
    parser.add_argument("--runs", type=int, default=2, help="number of runs (default 2)")
    parser.add_argument("--seeds", default=None, help="comma-separated seeds for trial-scenario.txt")
    parser.add_argument("--scenario", default=None, help="comma-separated scenario keys, e.g. crit=always,spots=front")
    parser.add_argument("--console", type=Path, default=DEFAULT_CONSOLE)
    parser.add_argument("--trace", type=Path, default=DEFAULT_TRACE)
    parser.add_argument("--scenario-file", type=Path, default=DEFAULT_SCENARIO)
    parser.add_argument("--bash", default=None, help=f"bash executable (default: Git Bash at {GIT_BASH}, else PATH)")
    parser.add_argument("--keep-config", action="store_true", help="keep trial-scenario.txt after the runs")
    parser.add_argument("--dry-run", action="store_true", help="print planned commands/config without running")
    parser.add_argument("--out", type=Path, default=None, help="write JSON results to this path")
    args = parser.parse_args(argv)

    common = parse_kv(args.scenario)
    seeds = [s.strip() for s in args.seeds.split(",") if s.strip()] if args.seeds else [None]
    runs_plan = []
    for i in range(args.runs):
        seed = seeds[i % len(seeds)]
        cfg = dict(common)
        if seed is not None:
            cfg["seed"] = seed
        runs_plan.append(cfg)

    cmd = ["dev/run-debug-client.sh", "--trial"]
    bash_exe = args.bash or find_bash()
    if args.dry_run:
        print("command:", bash_exe, " ".join(cmd), "cwd:", HARNESS_ROOT)
        for i, cfg in enumerate(runs_plan, 1):
            print(f"run {i}: scenario={cfg if cfg else '(defaults)'}")
        print("scenario_file:", args.scenario_file)
        return 0

    wrote_config = any(cfg for cfg in runs_plan)
    results = []
    try:
        for i, cfg in enumerate(runs_plan, 1):
            if wrote_config:
                write_scenario(args.scenario_file, cfg)
            elif args.scenario_file.exists():
                args.scenario_file.unlink()
            before_console = args.console.stat().st_mtime_ns if args.console.is_file() else 0
            before_trace = args.trace.stat().st_mtime_ns if args.trace.is_file() else 0
            proc = subprocess.run([bash_exe] + cmd, cwd=HARNESS_ROOT, capture_output=True, text=True, timeout=900)
            after_console = args.console.stat().st_mtime_ns if args.console.is_file() else 0
            after_trace = args.trace.stat().st_mtime_ns if args.trace.is_file() else 0
            fresh = after_console != before_console or after_trace != before_trace
            data = parse_log(args.console, args.trace) if args.console.is_file() else {"error": "console log missing"}
            data["run"] = i
            data["config"] = cfg
            data["returncode"] = proc.returncode
            data["fresh_output"] = fresh
            results.append(data)
            rf = data.get("result_fields") or {}
            tr = data.get("trace") or {}
            checks = data.get("checks") or []
            failed_checks = [c["name"] for c in checks if not c["pass"]]
            devchecks = data.get("devchecks") or []
            failed_devchecks = [c["name"] for c in devchecks if not c["pass"]]
            ws = (tr or {}).get("world_summary") or {}
            print(f"run {i}: rc={proc.returncode} fresh={fresh} reason={rf.get('reason')} "
                  f"zombies_alive={rf.get('zombies_alive')} first_hit={rf.get('first_hit')} "
                  f"kills={rf.get('kills_by_companion')} digest={tr.get('decision_digest')} "
                  f"checks_failed={','.join(failed_checks) or 'none'} "
                  f"devchecks_failed={','.join(failed_devchecks) or 'none'}")
            if ws:
                print(f"  world: samples={ws.get('samples')} collided={ws.get('collided')} "
                      f"first_collided={ws.get('first_collided_seconds')} "
                      f"objects={ws.get('objects')} probe_blocked={ws.get('probe_blocked')}")
            print(f"  stage: {data.get('stage_raw')}")
            if proc.returncode != 0 or not fresh:
                tail = (proc.stderr or proc.stdout or "").strip().splitlines()[-6:]
                for line in tail:
                    print(f"  harness: {line}")
    finally:
        if wrote_config and not args.keep_config and args.scenario_file.exists():
            args.scenario_file.unlink()

    if args.out:
        args.out.write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf-8")

    counts: dict[str, int] = {}
    dev_counts: dict[str, int] = {}
    for r in results:
        for c in r.get("checks") or []:
            if c["pass"]:
                counts[c["name"]] = counts.get(c["name"], 0) + 1
        for c in r.get("devchecks") or []:
            if c["pass"]:
                dev_counts[c["name"]] = dev_counts.get(c["name"], 0) + 1
    print(f"\nruns={len(results)}")
    if counts:
        print("check pass counts: " + ", ".join(f"{k}={v}/{len(results)}" for k, v in sorted(counts.items())))
    if dev_counts:
        print("devcheck pass counts: " + ", ".join(f"{k}={v}/{len(results)}" for k, v in sorted(dev_counts.items())))
    digests = [r.get("trace", {}).get("decision_digest") if r.get("trace") else None for r in results]
    print("decision digests: " + ", ".join(str(d) for d in digests))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
