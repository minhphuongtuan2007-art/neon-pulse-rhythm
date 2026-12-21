#!/usr/bin/env python3
"""Validate a Neon Pulse 4x4 beatmap.json against all playability invariants (tap/double/hold)."""

from __future__ import annotations

import json
import sys
from pathlib import Path

VALID_DIRS = {"UP", "RIGHT", "DOWN", "LEFT"}
VALID_TYPES = {"tap", "double", "hold"}
DIFFICULTY_CFG = {
    "easy": {"min_gap": 0.48, "cd_beats": 2.0, "cd_min": 1.0},
    "normal": {"min_gap": 0.24, "cd_beats": 1.25, "cd_min": 0.60},
    "hard": {"min_gap": 0.13, "cd_beats": 0.75, "cd_min": 0.35},
}


def validate_beatmap(data: dict) -> tuple[list[str], dict]:
    errors: list[str] = []
    meta = data.get("meta")
    if not isinstance(meta, dict):
        return ["meta must be an object"], {}

    bpm = float(meta.get("bpm", 0.0))
    duration = float(meta.get("duration", 0.0))
    approach_time = float(meta.get("approachTime", 0.0))
    diff = str(meta.get("difficulty", "normal")).lower()
    cfg = DIFFICULTY_CFG.get(diff, DIFFICULTY_CFG["normal"])
    min_gap = float(cfg["min_gap"])
    cooldown_sec = max(float(cfg["cd_beats"]) * (60.0 / max(bpm, 40.0)), float(cfg["cd_min"]))

    if bpm <= 0:
        errors.append("meta.bpm must be > 0")
    if duration <= approach_time:
        errors.append(f"meta.duration ({duration}) must be > meta.approachTime ({approach_time})")

    notes = data.get("notes")
    telegraphs = data.get("telegraphs", [])
    if not isinstance(notes, list) or len(notes) == 0:
        errors.append("notes must be a non-empty array")
        return errors, {}

    if not isinstance(telegraphs, list):
        errors.append("telegraphs must be an array")
        telegraphs = []

    dir_switches = 0
    hold_count = 0
    pair_map: dict[int, list[dict]] = {}

    for i, note in enumerate(notes):
        t = float(note.get("time", -1.0))
        d = str(note.get("dir", ""))
        lane = int(note.get("lane", 0))
        n_type = str(note.get("type", "tap")).lower()
        n_dur = float(note.get("duration", 0.0))

        if d not in VALID_DIRS:
            errors.append(f"note[{i}] invalid dir: {d!r}")
        if lane not in (1, 2, 3, 4):
            errors.append(f"note[{i}] invalid lane: {lane}")
        if n_type not in VALID_TYPES:
            errors.append(f"note[{i}] invalid type: {n_type!r}")
        if t < approach_time - 0.001 or t > duration - 0.5 + 0.001:
            errors.append(
                f"Invariant 6 violated: note[{i}] time {t:.3f}s outside [{approach_time:.3f}, {duration - 0.5:.3f}]"
            )

        if n_type == "hold":
            hold_count += 1
            if n_dur < 0.25:
                errors.append(f"Hold note[{i}] duration {n_dur:.3f}s < 0.25s")
            if t + n_dur > duration - 0.5 + 0.001:
                errors.append(f"Hold note[{i}] tail {t + n_dur:.3f}s > {duration - 0.5:.3f}s")
        elif n_type == "double":
            pid = int(note.get("pairId", 0))
            if pid <= 0:
                errors.append(f"Double note[{i}] missing positive pairId")
            else:
                pair_map.setdefault(pid, []).append(note)

        if i > 0:
            prev = notes[i - 1]
            pt = float(prev.get("time", 0.0))
            p_type = str(prev.get("type", "tap")).lower()
            p_dur = float(prev.get("duration", 0.0)) if p_type == "hold" else 0.0
            prev_end = pt + p_dur
            pd = str(prev.get("dir", ""))
            plane = int(prev.get("lane", 0))
            dt = t - pt
            dt_after_end = t - prev_end
            if dt < -0.0001:
                errors.append(f"Notes out of ascending time order at index {i}: {t:.3f} < {pt:.3f}")
            elif pd != d:
                dir_switches += 1
                if dt < 0.05:
                    errors.append(f"Invariant 1 violated: cross-dir simultaneous notes at {t:.3f}s ({pd} vs {d})")
                elif dt_after_end < cooldown_sec - 0.005:
                    errors.append(
                        f"Invariant 2 violated: dir switch {pd}->{d} gap {dt_after_end:.3f}s < cooldown {cooldown_sec:.3f}s"
                    )
                has_tele = any(
                    str(tg.get("toDir", "")) == d and (t - 1.60) <= float(tg.get("time", -99.0)) <= (t - 0.45)
                    for tg in telegraphs
                )
                if not has_tele:
                    errors.append(f"Invariant 4 violated: missing telegraph for {d} before {t:.3f}s")
            elif dt < 0.05:
                if lane == plane:
                    errors.append(f"Duplicate simultaneous note at {t:.3f}s dir={d} lane={lane}")
                chord_size = sum(1 for other in notes if abs(float(other.get("time", -99.0)) - t) < 0.05)
                if chord_size > 2:
                    errors.append(f"Invariant 5 violated: chord size {chord_size} > 2 at {t:.3f}s")
            else:
                if p_dur > 0.0 and dt_after_end < min_gap - 0.005:
                    errors.append(f"Hold note[{i - 1}] overlaps next note (tail gap {dt_after_end:.3f}s < {min_gap:.3f}s)")
                elif dt < min_gap - 0.005:
                    errors.append(f"Invariant 5 violated: inter-note gap {dt:.3f}s < {min_gap:.3f}s at {t:.3f}s")

    for pid, members in pair_map.items():
        if len(members) != 2:
            errors.append(f"Double pairId {pid} has {len(members)} notes (expected 2)")
        else:
            a, b = members
            if str(a.get("dir")) != str(b.get("dir")):
                errors.append(f"Double pairId {pid} spans different directions")
            if abs(float(a.get("time", 0.0)) - float(b.get("time", 0.0))) > 0.005:
                errors.append(f"Double pairId {pid} timestamps do not match")
            if int(a.get("lane", 0)) == int(b.get("lane", 0)):
                errors.append(f"Double pairId {pid} shares the same lane")

    stats = {
        "difficulty": diff,
        "bpm": bpm,
        "duration": duration,
        "notes": len(notes),
        "doubles": len(pair_map),
        "holds": hold_count,
        "notes_per_sec": round(len(notes) / max(duration, 1.0), 2),
        "dir_switches": dir_switches,
        "telegraphs": len(telegraphs),
    }
    return errors, stats


def main() -> int:
    if len(sys.argv) < 2:
        print("Usage: python validate_beatmap.py <path/to/beatmap.json>")
        return 2
    path = Path(sys.argv[1])
    if not path.exists():
        print(f"ERROR: file not found: {path}")
        return 2
    data = json.loads(path.read_text(encoding="utf-8"))
    errors, stats = validate_beatmap(data)
    if errors:
        print(f"FAIL: {len(errors)} invariant violation(s) in {path}:")
        for err in errors[:30]:
            print(f"  - {err}")
        return 1
    print(f"PASS: 0 violations in {path} | {stats}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
