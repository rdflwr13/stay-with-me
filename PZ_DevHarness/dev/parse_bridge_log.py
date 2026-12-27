#!/usr/bin/env python3
"""Parse a PZ_DevHarness Bridge console.txt log into a compact report.

Reads only the supplied log file. Evidence is limited to lines already printed
by the unmodified trial/harness and existing mod logging.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import sys
from collections import Counter
from pathlib import Path

DEFAULT_LOG = Path(r"C:\Users\Michael\AppData\Local\Temp\PzHarnessBridge-client\console.txt")
DEFAULT_TRACE = Path(r"C:\Users\Michael\AppData\Local\Temp\PzHarnessBridge-client\mod_storage\staywithmedevharness\trial-trace.txt")

LINE_RE = re.compile(
    r"^(?P<level>LOG|WARN|ERROR|SEVERE|INFO)\s*:\s*(?P<source>.*?)\s+f:(?P<frame>\d+)>\s?(?P<msg>.*)$"
)
TAG_RE = re.compile(r"\b(BRIDGE_[A-Z0-9_]+)\s+(?:RESULT|DIAG|SAMPLE|SPEEDS)\b")

RESULT_RE = re.compile(
    r"^(?P<tag>BRIDGE_[A-Z0-9_]+) RESULT "
    r"arena=(?P<arena>\S+) spawned=(?P<spawned>\d+) zombies_alive=(?P<zombies_alive>\d+) "
    r"companion_alive=(?P<companion_alive>\S+) reason=(?P<reason>.*?) "
    r"seconds=(?P<seconds>[0-9.]+) targeting_her_max=(?P<targeting_her_max>\d+) "
    r"kills_by_companion=(?P<kills_by_companion>\d+) spawned_dead=(?P<spawned_dead>\d+) "
    r"weapon=(?P<weapon>\S+) combat=(?P<combat>.*?) call=(?P<call>.*?) "
    r"bridge_pos=(?P<bridge_pos>\S+) bridge_at_spot=(?P<bridge_at_spot>\S+) "
    r"first_hit=(?P<first_hit>\S+)$"
)

DIAG_RE = re.compile(
    r"^(?P<tag>BRIDGE_[A-Z0-9_]+) DIAG "
    r"body_health=(?P<body_health>.*?) body_state=(?P<body_state>.*?) "
    r"hands=(?P<hands>.*?) fight=(?P<fight>.*?) "
    r"fight_target=(?P<fight_target>.*?) fight_fatigue=(?P<fight_fatigue>.*?) "
    r"fight_combat=(?P<fight_combat>.*?) kills=(?P<kills>\S+)$"
)

SAMPLE_RE = re.compile(
    r"^(?P<tag>BRIDGE_[A-Z0-9_]+) SAMPLE t=(?P<t>\d+)s companion=(?P<companion>\S+) "
    r"zombies_alive=(?P<zombies_alive>\d+) targeting_her=(?P<targeting_her>\d+) "
    r"kills=(?P<kills>.*?) fight=(?P<fight>.*?) fight_target=(?P<fight_target>.*?) "
    r"body_state=(?P<body_state>.*?) hands=(?P<hands>.*?) body_health=(?P<body_health>\S+)$"
)

SPEEDS_RE = re.compile(r"^(?P<tag>BRIDGE_[A-Z0-9_]+) SPEEDS (?P<speeds>.+)$")
STAGE_RE = re.compile(r"^(?P<tag>BRIDGE_[A-Z0-9_]+) STAGE (?P<body>.*)$")
CHECK_RE = re.compile(
    r"^(?P<tag>BRIDGE_[A-Z0-9_]+) CHECK name=(?P<name>\S+) pass=(?P<pass>\S+) detail=(?P<detail>.*)$"
)
DEVCHECK_RE = re.compile(
    r"^(?P<tag>BRIDGE_[A-Z0-9_]+) DEVCHECK name=(?P<name>\S+) pass=(?P<pass>\S+) detail=(?P<detail>.*)$"
)

SHOVE_START_RE = re.compile(
    r"shove start len=(?P<len>\d+) anim=(?P<anim>\S+) gap=(?P<gap>[0-9.]+)"
)
SHOVE_HIT_RE = re.compile(
    r"shove: (?P<targets>\d+) target\(s\) crit=(?P<crit>\S+) \((?P<chance>[0-9.]+)%\) streak=(?P<streak>\d+)"
)
SWING_START_RE = re.compile(
    r"swing start (?P<anim>\S+) kind=(?P<kind>\S+) back=(?P<back>\S+) gap=(?P<gap>[0-9.]+) "
    r"len=(?P<len>\d+) since=(?P<since>[0-9.]+)s range=(?P<range>[0-9.]+)"
)
SWING_END_RE = re.compile(
    r"swing end (?P<anim>\S+) dx=(?P<dx>-?[0-9.]+) dy=(?P<dy>-?[0-9.]+) "
    r"dist=(?P<dist>[0-9.]+) bump=(?P<bump>\S*) hit=(?P<hit>\S+)"
)
HIT_RE = re.compile(
    r"hit (?P<weapon>\S+) dmg=(?P<dmg>[0-9.]+)(?P<critmark> CRIT)? "
    r"hp=(?P<hp_before>[0-9.]+)->(?P<hp_after>[0-9.]+) .*?"
    r"crit=(?P<crit_chance>[0-9.]+)% crowd=(?P<crowd>\d+) .*?reaction=(?P<reaction>\S+)"
)
TARGET_SWITCH_RE = re.compile(r"target switched: d=(?P<d>[0-9.]+) \(dred (?P<dred_from>[0-9.]+) -> (?P<dred_to>[0-9.]+)\)")
TARGET_PICK_RE = re.compile(
    r"target picked: hp=(?P<hp>[0-9.]+) d=(?P<d>[0-9.]+) dred=(?P<dred>[0-9.]+) state=(?P<state>\S+)"
)
DAMAGE_ROLL_RE = re.compile(
    r"damage roll: kind=(?P<kind>\S+) part=(?P<part>\S+) damage=(?P<damage>[0-9.]+) "
    r"blocked=(?P<blocked>\S+) noHit=(?P<no_hit>\S+) hitReaction=(?P<hit_reaction>\S+) "
    r"dotSide=(?P<dot_side>\S+) attacking=(?P<attacking>\d+)"
)
DEFENSE_ROLL_RE = re.compile(
    r"defense roll: (?P<result>success|fail) chance=(?P<chance>-?\d+) roll=(?P<roll>\d+) "
    r"fitness=(?P<fitness>\d+) strength=(?P<strength>\d+) weaponEff=(?P<weapon_eff>\d+) "
    r"exhaustionTier=(?P<exhaustion_tier>\d+) surrounding=(?P<surrounding>\d+).*?"
    r"successes=(?P<successes>\d+) failures=(?P<failures>\d+)"
)

SPAM_PATTERNS = [
    r"route\.opening\.select",
    r"route\.opening\.candidates",
    r"route\.opening\.cand",
    r"route\.opening\.state",
    r"route\.opening",
    r"move\.cross",
    r"move\.climb",
    r"move\.door",
    r"unstick nudge",
    r"path start",
    r"path result",
    r"BridgeMove\.obstacle",
    r"BridgeRoute\.stuck",
    r"retreat_request",
    r"shove_request",
    r"target switched",
    r"\[BridgeMelee\] phase ",
    r"swing end",
]
EXTRA_CADENCE_PATTERNS = [
    r"swing gap",
]


def read_records(path: Path) -> list[dict]:
    records: list[dict] = []
    text = path.read_text(encoding="utf-8", errors="replace")
    for line_no, line in enumerate(text.splitlines(), 1):
        m = LINE_RE.match(line)
        if m is not None:
            records.append(
                {
                    "line": line_no,
                    "frame": int(m.group("frame")),
                    "level": m.group("level").strip(),
                    "source": m.group("source").strip(),
                    "msg": m.group("msg"),
                }
            )
        else:
            records.append(
                {
                    "line": line_no,
                    "frame": None,
                    "level": None,
                    "source": None,
                    "msg": line,
                }
            )
    return records


def detect_tag(records: list[dict]) -> str:
    for kind in ("RESULT", "DIAG", "SAMPLE", "SPEEDS"):
        rx = re.compile(rf"\b(BRIDGE_[A-Z0-9_]+)\s+{kind}\b")
        for rec in records:
            m = rx.search(rec["msg"])
            if m is not None:
                return m.group(1)
    return "BRIDGE_1V3"


def classify(record: dict, tag: str) -> tuple[str | None, re.Match | None]:
    msg = record["msg"]
    if msg.startswith(tag + " RESULT "):
        return "result", RESULT_RE.match(msg)
    if msg.startswith(tag + " DIAG "):
        return "diag", DIAG_RE.match(msg)
    if msg.startswith(tag + " SAMPLE "):
        return "sample", SAMPLE_RE.match(msg)
    if msg.startswith(tag + " SPEEDS "):
        return "speeds", SPEEDS_RE.match(msg)
    if msg.startswith(tag + " STAGE "):
        return "stage", STAGE_RE.match(msg)
    if msg.startswith(tag + " CHECK "):
        return "check", CHECK_RE.match(msg)
    if msg.startswith(tag + " DEVCHECK "):
        return "devcheck", DEVCHECK_RE.match(msg)
    if msg.startswith("[BridgeMelee] "):
        rest = msg[len("[BridgeMelee] "):]
        if rest.startswith("shove start "):
            return "shove_start", SHOVE_START_RE.search(rest)
        if rest.startswith("shove:"):
            return "shove_hit", SHOVE_HIT_RE.search(rest)
        if rest.startswith("swing start "):
            return "swing_start", SWING_START_RE.search(rest)
        if rest.startswith("swing end "):
            return "swing_end", SWING_END_RE.search(rest)
        if rest.startswith("swing gap "):
            return "swing_gap", None
        if rest.startswith("hit moment:"):
            return "hit_moment", None
        if rest.startswith("phase "):
            return "phase", None
        if rest.startswith("target picked:"):
            return "target_pick", TARGET_PICK_RE.search(rest)
        if rest.startswith("target switched:"):
            return "target_switch", TARGET_SWITCH_RE.search(rest)
        if rest.startswith("target unbanned:"):
            return "target_unban", None
        if rest.startswith("approach"):
            return "approach", None
        if rest.startswith("flee"):
            return "flee", None
        if rest.startswith("attack near states"):
            return "attack_near", None
        if rest.startswith("reset") or rest.startswith("suspend"):
            return "lifecycle", None
        if rest.startswith("weapon "):
            return "weapon", None
        if rest.startswith("aim stance"):
            return "aim", None
        return "melee_other", None
    if msg.startswith("[BridgeFight] "):
        rest = msg[len("[BridgeFight] "):]
        if rest.startswith("hit "):
            return "hit", HIT_RE.search(rest)
        if rest.lower().startswith("shove"):
            return "shove_fight", None
        if rest.startswith("weapon "):
            return "weapon", None
        if rest.startswith("aim stance"):
            return "aim", None
        if rest.startswith("flee step"):
            return "flee", None
        if rest.startswith("footwork"):
            return "footwork", None
        return "fight_other", None
    if msg.startswith("[SWM Zombie Target] "):
        rest = msg[len("[SWM Zombie Target] "):]
        if rest.startswith("damage roll:"):
            return "damage_roll", DAMAGE_ROLL_RE.search(rest)
        if rest.startswith("defense roll:"):
            return "defense_roll", DEFENSE_ROLL_RE.search(rest)
        return None, None
    if msg.startswith("[Bridge] ") and "hand changed" in msg:
        return "hand_change", None
    if "BridgeTrial DONE" in msg:
        return "harness", None
    if msg.strip() in ("PASS", "FAIL"):
        return "harness", None
    return None, None


def match_dict(m: re.Match | None) -> dict | None:
    if m is None:
        return None
    return m.groupdict()


def spam_report(records: list[dict]) -> list[dict]:
    rows: list[dict] = []
    for pattern in SPAM_PATTERNS + EXTRA_CADENCE_PATTERNS:
        rx = re.compile(pattern, re.IGNORECASE)
        matched = [r for r in records if rx.search(r["msg"])]
        frame_counts = Counter(r["frame"] for r in matched if r["frame"] is not None)
        if frame_counts:
            peak_frame, peak = frame_counts.most_common(1)[0]
        else:
            peak_frame, peak = None, 0
        rows.append(
            {
                "pattern": pattern,
                "count": len(matched),
                "peak_per_frame": peak,
                "peak_frame": peak_frame,
                "extra": pattern in EXTRA_CADENCE_PATTERNS,
            }
        )
    return rows


def summarize(events: list[dict], parsed: dict) -> dict:
    category_counts = Counter(e["category"] for e in events)
    shove_starts = [e for e in events if e["category"] == "shove_start"]
    shove_hits = [e for e in events if e["category"] == "shove_hit"]
    swing_starts = [e for e in events if e["category"] == "swing_start"]
    swing_ends = [e for e in events if e["category"] == "swing_end"]
    hits = [e for e in events if e["category"] == "hit"]
    target_picks = [e for e in events if e["category"] == "target_pick"]
    target_switches = [e for e in events if e["category"] == "target_switch"]
    phases = [e for e in events if e["category"] == "phase"]
    flee_events = [e for e in events if e["category"] == "flee"]
    damage_rolls = [e for e in events if e["category"] == "damage_roll"]
    defense_rolls = [e for e in events if e["category"] == "defense_roll"]

    shove_start_details = []
    for e in shove_starts:
        d = e["data"]
        if d is not None:
            shove_start_details.append({k: v for k, v in d.items()})
    shove_hit_details = []
    total_shove_targets = 0
    max_shove_targets = 0
    shove_crit_count = 0
    for e in shove_hits:
        d = e["data"]
        if d is not None:
            targets = int(d["targets"])
            total_shove_targets += targets
            max_shove_targets = max(max_shove_targets, targets)
            if d["crit"] == "true":
                shove_crit_count += 1
            shove_hit_details.append({k: v for k, v in d.items()})

    swing_start_details = []
    back_swings = 0
    forward_swings = 0
    for e in swing_starts:
        d = e["data"]
        if d is not None:
            if d["back"] == "true":
                back_swings += 1
            else:
                forward_swings += 1
            swing_start_details.append({k: v for k, v in d.items()})

    swing_end_details = []
    total_dx = 0.0
    total_dy = 0.0
    for e in swing_ends:
        d = e["data"]
        if d is not None:
            total_dx += float(d["dx"])
            total_dy += float(d["dy"])
            swing_end_details.append({k: v for k, v in d.items()})

    hit_details = []
    hit_crit_count = 0
    hit_damage_sum = 0.0
    for e in hits:
        d = e["data"]
        if d is not None:
            hit_damage_sum += float(d["dmg"])
            if d.get("critmark"):
                hit_crit_count += 1
            hit_details.append({k: v for k, v in d.items()})

    phase_counts = Counter()
    retreat_move_phases = 0
    for e in phases:
        rest = e["text"][len("[BridgeMelee] phase "):] if e["text"].startswith("[BridgeMelee] phase ") else e["text"]
        parts = rest.split(None, 1)
        phase_name = parts[0] if parts else rest
        phase_counts[phase_name] += 1
        if phase_name == "retreat_move":
            retreat_move_phases += 1

    return {
        "category_counts": dict(sorted(category_counts.items())),
        "shove_starts": len(shove_starts),
        "shove_start_details": shove_start_details,
        "shove_hits": len(shove_hits),
        "shove_targets_total": total_shove_targets,
        "shove_targets_max": max_shove_targets,
        "shove_crits": shove_crit_count,
        "shove_hit_details": shove_hit_details,
        "swing_starts": len(swing_starts),
        "swing_back": back_swings,
        "swing_forward": forward_swings,
        "swing_start_details": swing_start_details,
        "swing_ends": len(swing_ends),
        "swing_end_total_dx": round(total_dx, 3),
        "swing_end_total_dy": round(total_dy, 3),
        "swing_end_details": swing_end_details,
        "melee_hits": len(hits),
        "melee_hit_crits": hit_crit_count,
        "melee_hit_damage_sum": round(hit_damage_sum, 2),
        "hit_details": hit_details,
        "target_picks": len(target_picks),
        "target_switches": len(target_switches),
        "target_switch_details": [e["data"] for e in target_switches if e["data"] is not None],
        "phase_counts": dict(sorted(phase_counts.items())),
        "retreat_move_phases": retreat_move_phases,
        "flee_events": len(flee_events),
        "damage_rolls": len(damage_rolls),
        "defense_rolls": len(defense_rolls),
        "damage_roll_details": [e["data"] for e in damage_rolls if e["data"] is not None],
        "defense_roll_details": [e["data"] for e in defense_rolls if e["data"] is not None],
    }


def format_event(e: dict) -> str:
    frame = f"f:{e['frame']}" if e["frame"] is not None else "f:?"
    return f"[line {e['line']} {frame}] [{e['category']}] {e['text']}"


def build_parsed(events: list[dict]) -> dict:
    parsed = {
        "result": None,
        "diag": None,
        "speeds": None,
        "samples": [],
        "stages": [],
        "checks": [],
        "devchecks": [],
    }
    for e in events:
        if e["category"] == "result" and parsed["result"] is None:
            parsed["result"] = {"raw": e["text"], "fields": e["data"], "line": e["line"], "frame": e["frame"]}
        elif e["category"] == "diag" and parsed["diag"] is None:
            parsed["diag"] = {"raw": e["text"], "fields": e["data"], "line": e["line"], "frame": e["frame"]}
        elif e["category"] == "speeds" and parsed["speeds"] is None:
            parsed["speeds"] = {"raw": e["text"], "fields": e["data"], "line": e["line"], "frame": e["frame"]}
        elif e["category"] == "sample":
            parsed["samples"].append({"raw": e["text"], "fields": e["data"], "line": e["line"], "frame": e["frame"]})
        elif e["category"] == "stage":
            parsed["stages"].append({"raw": e["text"], "line": e["line"], "frame": e["frame"]})
        elif e["category"] == "check":
            d = e["data"] or {}
            parsed["checks"].append({
                "name": d.get("name"),
                "pass": d.get("pass") == "true",
                "detail": d.get("detail"),
                "line": e["line"],
                "frame": e["frame"],
            })
        elif e["category"] == "devcheck":
            d = e["data"] or {}
            parsed["devchecks"].append({
                "name": d.get("name"),
                "pass": d.get("pass") == "true",
                "detail": d.get("detail"),
                "line": e["line"],
                "frame": e["frame"],
            })
    return parsed


def load_trace(path: Path) -> list[dict]:
    events: list[dict] = []
    if not path.is_file():
        return events
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = line.strip()
        if not line:
            continue
        try:
            events.append(json.loads(line))
        except Exception:
            continue
    return events


def summarize_trace(events: list[dict]) -> dict:
    counts = Counter(str(e.get("event")) for e in events)
    decisions = [e for e in events if e.get("event") == "melee.decision"]
    action_counts = Counter(str(e.get("action")) for e in decisions)
    reason_counts = Counter(str(e.get("reason")) for e in decisions if e.get("action") == "retreat_request")
    seq = []
    flips = 0
    last_action = None
    last_time = None
    retreat_streak = 0
    max_retreat_streak = 0
    target_switches = 0
    last_target = None
    for e in decisions:
        act = e.get("action")
        seq.append([
            act, e.get("reason"), round(float(e.get("d") or 0), 2),
            e.get("targetState"), e.get("closeN"), bool(e.get("pressing")),
            bool(e.get("defend")), bool(e.get("tooClose")), bool(e.get("underAttack")),
            e.get("anim"), bool(e.get("backwards")), e.get("how"),
        ])
        if e.get("target") is not None:
            if last_target is not None and last_target != e.get("target"):
                target_switches += 1
            last_target = e.get("target")
        t = e.get("time")
        if t is not None:
            if last_action == "retreat" and act in ("attack_request", "attack") \
                    and last_time is not None and float(t) - float(last_time) <= 12:
                flips += 1
            if act != "approach":
                last_action = act
                last_time = t
        if act == "retreat":
            retreat_streak += 1
            max_retreat_streak = max(max_retreat_streak, retreat_streak)
        elif act in ("attack", "idle", "approach"):
            retreat_streak = 0
    digest = hashlib.sha1(json.dumps(seq, separators=(",", ":")).encode()).hexdigest()[:16]
    ticks = [e for e in events if e.get("event") == "trial.tick"]
    max_jump = 0.0
    prev = None
    for e in ticks:
        c = e.get("companion") or {}
        x, y = c.get("x"), c.get("y")
        if isinstance(x, (int, float)) and isinstance(y, (int, float)):
            if prev is not None:
                max_jump = max(max_jump, math.hypot(x - prev[0], y - prev[1]))
            prev = (x, y)
    stages = [e for e in events if e.get("event") == "trial.stage"]
    first_hit = next((e for e in events if e.get("event") == "trial.first_hit"), None)
    ends = [e for e in events if e.get("event") == "trial.end"]
    world_pairs = [(e, e.get("world")) for e in ticks if isinstance(e.get("world"), dict)]
    world_events = [w for _, w in world_pairs]
    world_summary = None
    if world_events:
        obj_counts = Counter()
        blocked_from = Counter()
        probe_blocked = Counter()
        collided = 0
        first_collided_seconds = None
        first_blocked_foot_seconds = None
        for te, w in world_pairs:
            sec = te.get("seconds")
            if w.get("collided") or w.get("collidedFrame"):
                collided += 1
                if first_collided_seconds is None and sec is not None:
                    first_collided_seconds = round(float(sec), 2)
            for d, probe in (w.get("probes") or {}).items():
                if isinstance(probe, str):
                    line, _, foot = probe.partition("/")
                    if line != "111":
                        probe_blocked["line:" + d] += 1
                    if foot != "111":
                        probe_blocked["foot:" + d] += 1
                        if first_blocked_foot_seconds is None and sec is not None:
                            first_blocked_foot_seconds = round(float(sec), 2)
            for row in w.get("nearby") or []:
                if not isinstance(row, dict):
                    continue
                if not row.get("free"):
                    blocked_from[f"{row.get('x')},{row.get('y')}"] += 1
                for o in str(row.get("objs") or "").split("|"):
                    if o:
                        obj_counts[o] += 1
        world_summary = {
            "samples": len(world_events),
            "collided": collided,
            "first_collided_seconds": first_collided_seconds,
            "first_blocked_foot_seconds": first_blocked_foot_seconds,
            "objects": dict(obj_counts.most_common(8)),
            "blocked_squares": dict(blocked_from.most_common(8)),
            "probe_blocked": dict(probe_blocked.most_common(8)),
            "last": world_events[-1],
        }
    nav_block_reasons = Counter(
        str(e.get("reason")) for e in events if e.get("event") == "melee.nav_block"
    )
    return {
        "event_counts": dict(sorted(counts.items())),
        "decisions": len(decisions),
        "decision_actions": dict(sorted(action_counts.items())),
        "retreat_reasons": dict(sorted(reason_counts.items())),
        "decision_digest": digest,
        "attack_retreat_flips": flips,
        "max_retreat_streak": max_retreat_streak,
        "target_switches": target_switches,
        "shove_starts": counts.get("melee.shove_start", 0),
        "shove_results": counts.get("melee.shove_result", 0),
        "swing_begins": counts.get("melee.swing_begin", 0),
        "swing_ends": counts.get("melee.swing_end", 0),
        "hit_results": len([e for e in events if e.get("event") == "melee.hit_result" and e.get("result") == "hit"]),
        "tick_trace_events": len(ticks),
        "max_tick_step": round(max_jump, 3),
        "zombie_state_transitions": counts.get("trial.zstate", 0),
        "body_state_transitions": counts.get("trial.bstate", 0),
        "stage_body": stages[0].get("stage_body") if stages else None,
        "stage_zombies": stages[0].get("stage_zombies") if stages else None,
        "stage_scenario": stages[0].get("scenario") if stages else None,
        "first_hit_seconds": first_hit.get("seconds") if first_hit else None,
        "nav_block_reasons": dict(sorted(nav_block_reasons.items())),
        "world_summary": world_summary,
        "end": ends[0] if ends else None,
    }


def first_hit_context(events: list[dict], parsed: dict) -> dict:
    result = parsed.get("result")
    fields = result["fields"] if result is not None and result.get("fields") else None
    first_hit = fields.get("first_hit") if fields else None
    context: dict = {"first_hit": first_hit, "present": first_hit not in (None, "none")}

    result_index = None
    for i, e in enumerate(events):
        if e["category"] == "result":
            result_index = i
            break
    before = events if result_index is None else events[:result_index]
    combat_before = [
        e
        for e in before
        if e["category"] not in ("sample", "result", "diag", "speeds", "harness", "swing_gap", "stage", "check")
    ]

    context["last_sample"] = next((e for e in reversed(before) if e["category"] == "sample"), None)
    context["last_phase"] = next((e for e in reversed(combat_before) if e["category"] == "phase"), None)
    context["last_swing_start"] = next((e for e in reversed(combat_before) if e["category"] == "swing_start"), None)
    context["last_shove_start"] = next((e for e in reversed(combat_before) if e["category"] == "shove_start"), None)
    context["last_swing_end"] = next((e for e in reversed(combat_before) if e["category"] == "swing_end"), None)
    context["last_attack_near"] = next((e for e in reversed(combat_before) if e["category"] == "attack_near"), None)
    context["zombie_attack_events"] = [
        e for e in combat_before if e["category"] in ("damage_roll", "defense_roll")
    ][-6:]
    context["recent_events"] = combat_before[-15:]
    return context


def event_for_json(e: dict) -> dict:
    return {
        "line": e["line"],
        "frame": e["frame"],
        "category": e["category"],
        "text": e["text"],
        "data": e["data"],
    }


def print_text_report(path: Path, tag: str, records: list[dict], events: list[dict], parsed: dict, summary: dict, spam: list[dict], context: dict, include_timeline: bool, trace_summary: dict | None = None) -> None:
    result = parsed.get("result")
    diag = parsed.get("diag")
    print(f"Log: {path}")
    print(f"Trial tag: {tag}")
    harness_lines = [e for e in events if e["category"] == "harness"]
    if harness_lines:
        print("Harness markers: " + " | ".join(e["text"] for e in harness_lines))

    print("\nRESULT")
    if result is None:
        print("  (no tagged RESULT line found)")
    else:
        print(f"  raw: {result['raw']}")
        fields = result.get("fields") or {}
        for key in (
            "arena", "spawned", "zombies_alive", "companion_alive", "reason", "seconds",
            "targeting_her_max", "kills_by_companion", "spawned_dead", "weapon", "combat",
            "call", "bridge_pos", "bridge_at_spot", "first_hit",
        ):
            if key in fields:
                print(f"  {key}={fields[key]}")

    print("\nDIAG")
    if diag is None:
        print("  (no tagged DIAG line found)")
    else:
        print(f"  raw: {diag['raw']}")
        fields = diag.get("fields") or {}
        for key, value in fields.items():
            if key != "tag":
                print(f"  {key}={value}")

    print("\nSTAGE")
    if parsed.get("stages"):
        for s in parsed["stages"]:
            print(f"  raw: {s['raw']}")
    else:
        print("  (none)")

    print("\nCHECKS")
    if parsed.get("checks"):
        checks = parsed["checks"]
        for c in checks:
            print(f"  {'PASS' if c['pass'] else 'FAIL'} {c['name']}  {c['detail']}")
        passed = sum(1 for c in checks if c["pass"])
        print(f"  checks: {passed}/{len(checks)} pass")
    else:
        print("  (none)")

    if parsed.get("devchecks"):
        print("\nDEVCHECKS")
        checks = parsed["devchecks"]
        for c in checks:
            print(f"  {'PASS' if c['pass'] else 'FAIL'} {c['name']}  {c['detail']}")
        passed = sum(1 for c in checks if c["pass"])
        print(f"  devchecks: {passed}/{len(checks)} pass")

    print(f"\nSAMPLES ({len(parsed['samples'])})")
    for s in parsed["samples"]:
        fields = s.get("fields") or {}
        if fields:
            print(
                f"  t={fields.get('t')}s alive={fields.get('zombies_alive')} "
                f"targeting_her={fields.get('targeting_her')} kills={fields.get('kills')} "
                f"fight={fields.get('fight')} fight_target={fields.get('fight_target')} "
                f"body_state={fields.get('body_state')} hands={fields.get('hands')} "
                f"body_health={fields.get('body_health')}"
            )
        else:
            print(f"  raw: {s['raw']}")

    print("\nCOMBAT SUMMARY")
    print(
        f"  shove starts={summary['shove_starts']}  shove hits={summary['shove_hits']}  "
        f"shove targets total={summary['shove_targets_total']} max={summary['shove_targets_max']} "
        f"crits={summary['shove_crits']}"
    )
    for d in summary["shove_start_details"]:
        print(f"    shove start anim={d.get('anim')} gap={d.get('gap')} len={d.get('len')}")
    for d in summary["shove_hit_details"]:
        print(f"    shove hit targets={d.get('targets')} crit={d.get('crit')} chance={d.get('chance')}% streak={d.get('streak')}")
    print(
        f"  melee swings={summary['swing_starts']}  back={summary['swing_back']}  "
        f"forward={summary['swing_forward']}  swing ends={summary['swing_ends']}"
    )
    for d in summary["swing_start_details"]:
        print(
            f"    swing start anim={d.get('anim')} back={d.get('back')} "
            f"gap={d.get('gap')} len={d.get('len')} range={d.get('range')}"
        )
    print(
        f"  melee hits={summary['melee_hits']}  crits={summary['melee_hit_crits']}  "
        f"damage_sum={summary['melee_hit_damage_sum']}  swing_end_dx_total={summary['swing_end_total_dx']} "
        f"swing_end_dy_total={summary['swing_end_total_dy']}"
    )
    for d in summary["hit_details"]:
        print(
            f"    hit {d.get('weapon')} dmg={d.get('dmg')}{' CRIT' if d.get('critmark') else ''} "
            f"hp={d.get('hp_before')}->{d.get('hp_after')} reaction={d.get('reaction')} crowd={d.get('crowd')}"
        )
    print(
        f"  target picks={summary['target_picks']}  target switches={summary['target_switches']}  "
        f"retreat_move phases={summary['retreat_move_phases']}  flee events={summary['flee_events']}"
    )
    if summary["phase_counts"]:
        print("  phases: " + ", ".join(f"{k}={v}" for k, v in summary["phase_counts"].items()))
    print(
        f"  zombie attack logs: damage_rolls={summary['damage_rolls']}  "
        f"defense_rolls={summary['defense_rolls']}"
    )
    for d in summary["damage_roll_details"][-5:]:
        print(
            f"    damage roll kind={d.get('kind')} part={d.get('part')} damage={d.get('damage')} "
            f"blocked={d.get('blocked')} hitReaction={d.get('hit_reaction')} dotSide={d.get('dot_side')} "
            f"attacking={d.get('attacking')}"
        )
    for d in summary["defense_roll_details"][-5:]:
        print(
            f"    defense roll result={d.get('result')} chance={d.get('chance')} roll={d.get('roll')} "
            f"surrounding={d.get('surrounding')} successes={d.get('successes')} failures={d.get('failures')}"
        )

    print("\nFIRST HIT CONTEXT")
    if not context["present"]:
        print(f"  first_hit={context['first_hit']}")
    else:
        print(f"  first_hit={context['first_hit']}s")
        for label in ("last_sample", "last_phase", "last_swing_start", "last_shove_start", "last_swing_end", "last_attack_near"):
            e = context.get(label)
            if e is not None:
                print(f"  {label}: {format_event(e)}")
        if context["zombie_attack_events"]:
            print("  zombie attack evidence before RESULT:")
            for e in context["zombie_attack_events"]:
                print(f"    {format_event(e)}")
        if context["recent_events"]:
            print("  recent combat events before RESULT:")
            for e in context["recent_events"]:
                print(f"    {format_event(e)}")

    print("\nLOG-SPAM / CADENCE")
    print(f"  {'pattern':<28} {'count':>6} {'peak/frame':>10} {'peak_frame':>11}")
    for row in spam:
        extra = "  [extra]" if row["extra"] else ""
        print(
            f"  {row['pattern']:<28} {row['count']:>6} {row['peak_per_frame']:>10} "
            f"{str(row['peak_frame']):>11}{extra}"
        )

    if trace_summary is not None:
        print("\nTRACE SUMMARY")
        for key in (
            "decisions", "decision_actions", "retreat_reasons", "decision_digest",
            "attack_retreat_flips", "max_retreat_streak", "target_switches",
            "shove_starts", "shove_results", "swing_begins", "swing_ends", "hit_results",
            "tick_trace_events", "max_tick_step", "zombie_state_transitions",
            "body_state_transitions", "stage_scenario", "first_hit_seconds",
        ):
            if key in trace_summary:
                print(f"  {key}={trace_summary[key]}")
        if trace_summary.get("event_counts"):
            print("  event_counts=" + ", ".join(f"{k}:{v}" for k, v in trace_summary["event_counts"].items()))
        ws = trace_summary.get("world_summary")
        if isinstance(ws, dict):
            print("  world_samples=%d collided=%d first_collided=%s first_blocked_foot=%s" % (
                ws.get("samples", 0), ws.get("collided", 0),
                ws.get("first_collided_seconds"), ws.get("first_blocked_foot_seconds")))
            if trace_summary.get("nav_block_reasons"):
                print("  nav_block_reasons=" + ", ".join(
                    f"{k}:{v}" for k, v in trace_summary["nav_block_reasons"].items()))
            if ws.get("objects"):
                print("  world_objects=" + ", ".join(f"{k}:{v}" for k, v in ws["objects"].items()))
            if ws.get("blocked_squares"):
                print("  world_blocked=" + ", ".join(f"{k}:{v}" for k, v in ws["blocked_squares"].items()))
            if ws.get("probe_blocked"):
                print("  world_probe_blocked=" + ", ".join(f"{k}:{v}" for k, v in ws["probe_blocked"].items()))
            last = ws.get("last") or {}
            if last:
                print("  world_last=body(%.2f,%.2f) collided=%s facing=%s sq_free=%s enclosure=%s bump=%s move=%s" % (
                    last.get("bodyX") or 0, last.get("bodyY") or 0,
                    last.get("collided"), last.get("facing"), last.get("squareFree"),
                    last.get("enclosure"), last.get("bump"), last.get("move")))
        end = trace_summary.get("end") or {}
        if end:
            nav = end.get("nav") or {}
            smooth = end.get("smooth") or {}
            if nav or smooth:
                print("  end_nav=" + json.dumps(nav, sort_keys=True))
                print("  end_smooth=" + json.dumps(smooth, sort_keys=True))

    if include_timeline:
        timeline = [
            e for e in events if e["category"] not in ("result", "diag", "speeds", "sample", "harness", "swing_gap")
        ]
        print(f"\nTIMELINE ({len(timeline)} events; swing gaps omitted from timeline, counted above)")
        for e in timeline:
            print(f"  {format_event(e)}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Parse a PZ_DevHarness Bridge console.txt log.")
    parser.add_argument("log", nargs="?", type=Path, default=DEFAULT_LOG, help=f"log file to parse (default: {DEFAULT_LOG})")
    parser.add_argument("--tag", help="trial tag (auto-detected from RESULT/SAMPLE if omitted)")
    parser.add_argument("--json", action="store_true", help="emit JSON instead of text")
    parser.add_argument("--no-timeline", action="store_true", help="omit the chronological event timeline")
    parser.add_argument("--trace", nargs="?", const=str(DEFAULT_TRACE), default=None,
                        help=f"include trial-trace summary from JSON lines (default: {DEFAULT_TRACE})")
    args = parser.parse_args(argv)

    path: Path = args.log
    if not path.is_file():
        print(f"error: log file not found: {path}", file=sys.stderr)
        return 2

    records = read_records(path)
    tag = args.tag or detect_tag(records)
    events: list[dict] = []
    for rec in records:
        category, match = classify(rec, tag)
        if category is None:
            continue
        events.append(
            {
                "line": rec["line"],
                "frame": rec["frame"],
                "category": category,
                "text": rec["msg"],
                "data": match_dict(match),
            }
        )

    parsed = build_parsed(events)
    summary = summarize(events, parsed)
    spam = spam_report(records)
    context = first_hit_context(events, parsed)
    trace_summary = None
    if args.trace is not None:
        trace_path = Path(args.trace)
        if trace_path.is_file():
            trace_summary = summarize_trace(load_trace(trace_path))
            trace_summary["path"] = str(trace_path)
        else:
            print(f"warning: trace file not found: {trace_path}", file=sys.stderr)

    if args.json:
        payload = {
            "log": str(path),
            "tag": tag,
            "parsed": parsed,
            "summary": summary,
            "first_hit_context": {
                k: (
                    [event_for_json(e) for e in v]
                    if isinstance(v, list)
                    else event_for_json(v) if isinstance(v, dict) and "category" in v else v
                )
                for k, v in context.items()
            },
            "spam": spam,
            "harness": [event_for_json(e) for e in events if e["category"] == "harness"],
            "trace": trace_summary,
            "timeline": [
                event_for_json(e)
                for e in events
                if e["category"] not in ("result", "diag", "speeds", "sample", "harness", "swing_gap")
            ],
        }
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 0

    print_text_report(
        path=path,
        tag=tag,
        records=records,
        events=events,
        parsed=parsed,
        summary=summary,
        spam=spam,
        context=context,
        include_timeline=not args.no_timeline,
        trace_summary=trace_summary,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
