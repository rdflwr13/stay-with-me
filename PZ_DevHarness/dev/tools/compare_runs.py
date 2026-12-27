#!/usr/bin/env python3
"""Compare two trial console logs and their trial-trace decision sequences.

Dev tool only: read-only comparison of existing logs and trace files.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

DEV_DIR = Path(__file__).resolve().parent.parent
if str(DEV_DIR) not in sys.path:
    sys.path.insert(0, str(DEV_DIR))
import parse_bridge_log as pbl  # noqa: E402

ID_RE = re.compile(r"(body=|zombies=|;)\d+:")


def norm_stage(text: str | None) -> str | None:
    if text is None:
        return None
    return ID_RE.sub(r"\1#:", text)


def decision_seq(trace_events: list[dict]) -> list[list]:
    seq = []
    for e in trace_events:
        if e.get("event") != "melee.decision":
            continue
        seq.append([
            e.get("action"), e.get("reason"), round(float(e.get("d") or 0), 2),
            e.get("targetState"), e.get("closeN"), bool(e.get("pressing")),
            bool(e.get("defend")), bool(e.get("tooClose")), bool(e.get("underAttack")),
            e.get("anim"), bool(e.get("backwards")), e.get("how"),
        ])
    return seq


def load_log_info(log_path: Path, trace_path: Path | None) -> dict:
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
    trace_events = pbl.load_trace(trace_path) if trace_path and trace_path.is_file() else []
    return {
        "result": (parsed["result"] or {}).get("fields") if parsed.get("result") else {},
        "stage": parsed["stages"][-1]["raw"] if parsed.get("stages") else None,
        "checks": {c["name"]: c for c in parsed.get("checks") or []},
        "devchecks": {c["name"]: c for c in parsed.get("devchecks") or []},
        "trace_summary": pbl.summarize_trace(trace_events) if trace_events else None,
        "trace_seq": decision_seq(trace_events),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compare two trial runs (console logs and traces).")
    parser.add_argument("log_a", type=Path)
    parser.add_argument("log_b", type=Path)
    parser.add_argument("--trace-a", type=Path, default=None)
    parser.add_argument("--trace-b", type=Path, default=None)
    args = parser.parse_args(argv)

    a = load_log_info(args.log_a, args.trace_a)
    b = load_log_info(args.log_b, args.trace_b)

    print("RESULT fields:")
    keys = sorted(set(a["result"]) | set(b["result"]))
    for k in keys:
        va, vb = a["result"].get(k), b["result"].get(k)
        print(f"  {k}: {va!r} {'==' if va == vb else '!='} {vb!r}")

    same_stage = norm_stage(a["stage"]) == norm_stage(b["stage"])
    print(f"STAGE same (ignoring entity ids): {same_stage}")
    if not same_stage:
        print("  A:", a["stage"])
        print("  B:", b["stage"])

    print("CHECKS:")
    for name in sorted(set(a["checks"]) | set(b["checks"])):
        ca, cb = a["checks"].get(name), b["checks"].get(name)
        pa = ca["pass"] if ca else None
        pb = cb["pass"] if cb else None
        mark = "==" if pa == pb else "!="
        print(f"  {name}: {pa} {mark} {pb}  A={ca['detail'] if ca else None!r} B={cb['detail'] if cb else None!r}")

    print("DEVCHECKS:")
    dev_names = sorted(set(a.get("devchecks") or {}) | set(b.get("devchecks") or {}))
    if not dev_names:
        print("  (none)")
    for name in dev_names:
        ca, cb = (a.get("devchecks") or {}).get(name), (b.get("devchecks") or {}).get(name)
        pa = ca["pass"] if ca else None
        pb = cb["pass"] if cb else None
        mark = "==" if pa == pb else "!="
        print(f"  {name}: {pa} {mark} {pb}  A={ca['detail'] if ca else None!r} B={cb['detail'] if cb else None!r}")

    ta, tb = a.get("trace_summary") or {}, b.get("trace_summary") or {}
    end_a, end_b = ta.get("end") or {}, tb.get("end") or {}
    trace_keys = (
        "nav", "smooth", "face_writes", "face_max_per_tick", "face_max_streak",
        "max_events_per_tick", "multihit", "rng_calls", "dt_min", "dt_max", "ff_ticks",
    )
    if end_a or end_b:
        print("TRACE END METRICS:")
        for key in trace_keys:
            va, vb = end_a.get(key), end_b.get(key)
            mark = "==" if va == vb else "!="
            print(f"  {key}: {'==' if va == vb else '!='} {json.dumps(va, sort_keys=True) if isinstance(va, (dict, list)) else va!r} / "
                  f"{json.dumps(vb, sort_keys=True) if isinstance(vb, (dict, list)) else vb!r}")
    wa, wb = ta.get("world_summary"), tb.get("world_summary")
    if wa is not None or wb is not None:
        print("WORLD SUMMARY:")
        for key in ("samples", "collided", "first_collided_seconds", "first_blocked_foot_seconds",
                    "objects", "blocked_squares", "probe_blocked"):
            va = (wa or {}).get(key)
            vb = (wb or {}).get(key)
            mark = "==" if va == vb else "!="
            print(f"  {key}: {va!r} {mark} {vb!r}")

    da = (a["trace_summary"] or {}).get("decision_digest")
    db = (b["trace_summary"] or {}).get("decision_digest")
    print(f"decision digest: A={da} B={db} same={da == db and da is not None}")
    sa, sb = a["trace_seq"], b["trace_seq"]
    first_diff = None
    for i in range(max(len(sa), len(sb))):
        va = sa[i] if i < len(sa) else None
        vb = sb[i] if i < len(sb) else None
        if va != vb:
            first_diff = (i, va, vb)
            break
    if first_diff is None:
        print(f"decision sequences identical ({len(sa)} decisions)")
    else:
        i, va, vb = first_diff
        print(f"first decision diff at index {i}: A={json.dumps(va)} B={json.dumps(vb)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
