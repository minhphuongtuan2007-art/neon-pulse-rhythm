#!/usr/bin/env python3
"""Convert an .mp3 or .wav audio file into validated Neon Pulse 4x4 .beatmap.json chart(s)."""

from __future__ import annotations

import argparse
import json
import math
import os
import random
import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from validate_beatmap import validate_beatmap

DIRS = ["UP", "RIGHT", "DOWN", "LEFT"]
BAND_NAMES = ["bass", "mid", "high-mid", "treble"]
DIFF_CFG = {
    "easy": {
        "approach_time": 2.8,
        "min_gap": 0.48,
        "cd_beats": 2.0,
        "cd_min": 1.0,
        "phrase_min": 8,
        "phrase_max": 14,
        "allow_chords": False,
        "chord_prob": 0.0,
        "subdiv_prob": 0.0,
        "onset_std_mult": 0.90,
    },
    "normal": {
        "approach_time": 2.15,
        "min_gap": 0.24,
        "cd_beats": 1.25,
        "cd_min": 0.60,
        "phrase_min": 6,
        "phrase_max": 12,
        "allow_chords": True,
        "chord_prob": 0.08,
        "subdiv_prob": 0.22,
        "onset_std_mult": 0.62,
    },
    "hard": {
        "approach_time": 1.55,
        "min_gap": 0.13,
        "cd_beats": 0.75,
        "cd_min": 0.35,
        "phrase_min": 5,
        "phrase_max": 9,
        "allow_chords": True,
        "chord_prob": 0.18,
        "subdiv_prob": 0.50,
        "onset_std_mult": 0.38,
    },
}


def find_ffmpeg(explicit: str | None = None) -> str | None:
    if explicit and Path(explicit).is_file():
        return explicit
    on_path = shutil.which("ffmpeg")
    if on_path:
        return on_path
    home = Path.home()
    local_app = Path(os.environ.get("LOCALAPPDATA", ""))
    candidates = [
        home / ".spotdl" / "ffmpeg.exe",
        local_app / "Microsoft" / "WinGet" / "Links" / "ffmpeg.exe",
        Path(r"C:\ffmpeg\bin\ffmpeg.exe"),
        Path("/usr/local/bin/ffmpeg"),
        Path("/usr/bin/ffmpeg"),
    ]
    for cand in candidates:
        if cand.is_file():
            return str(cand)
    return None


def read_mp3_metadata(path: Path) -> dict:
    """Read optional title, BPM, and duration hints using mutagen if installed."""
    meta = {"title": path.stem, "bpm": None, "duration": None}
    try:
        from mutagen import File as MutagenFile  # type: ignore

        mf = MutagenFile(str(path), easy=True)
        if mf is not None:
            if mf.info is not None and getattr(mf.info, "length", None):
                meta["duration"] = float(mf.info.length)
            tags = mf.tags or {}
            if "title" in tags and tags["title"]:
                meta["title"] = str(tags["title"][0]).strip() or path.stem
            if "bpm" in tags and tags["bpm"]:
                try:
                    val = float(str(tags["bpm"][0]).strip())
                    if 40.0 <= val <= 260.0:
                        meta["bpm"] = val
                except ValueError:
                    pass
    except Exception:
        pass
    return meta


def decode_wav_stdlib(path: Path, target_sr: int = 22050) -> tuple[np.ndarray, int]:
    with wave.open(str(path), "rb") as wf:
        ch = wf.getnchannels()
        sw = wf.getsampwidth()
        sr = wf.getframerate()
        raw = wf.readframes(wf.getnframes())
    if sw == 2:
        data = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 1:
        data = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    elif sw == 4:
        data = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
    else:
        raise ValueError(f"Unsupported WAV sample width: {sw}")
    if ch > 1:
        data = data.reshape(-1, ch).mean(axis=1)
    if sr != target_sr and len(data) > 1:
        ratio = float(target_sr) / float(sr)
        new_len = max(1, int(round(len(data) * ratio)))
        x_old = np.linspace(0.0, 1.0, len(data), endpoint=False)
        x_new = np.linspace(0.0, 1.0, new_len, endpoint=False)
        data = np.interp(x_new, x_old, data).astype(np.float32)
        sr = target_sr
    return data, sr


def decode_with_ffmpeg(path: Path, ffmpeg_bin: str, sr: int = 22050) -> tuple[np.ndarray, int]:
    cmd = [ffmpeg_bin, "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"]
    proc = subprocess.run(cmd, capture_output=True, check=True)
    audio = np.frombuffer(proc.stdout, dtype=np.float32).copy()
    return audio, sr


def analyze_audio_numpy(
    audio: np.ndarray,
    sr: int,
    bpm_override: float | None = None,
) -> dict:
    """4-band STFT spectral-flux analysis with BPM autocorrelation & phase alignment."""
    duration = float(len(audio)) / float(sr)
    n_fft = 1024
    hop = 512
    frame_sec = float(hop) / float(sr)
    if len(audio) < n_fft:
        raise ValueError("Audio file too short to analyze")

    window = np.hanning(n_fft).astype(np.float32)
    num_frames = 1 + (len(audio) - n_fft) // hop
    frames = np.lib.stride_tricks.as_strided(
        audio,
        shape=(num_frames, n_fft),
        strides=(audio.strides[0] * hop, audio.strides[0]),
    ).copy()
    spec = np.abs(np.fft.rfft(frames * window, axis=1))
    freqs = np.fft.rfftfreq(n_fft, d=1.0 / sr)

    band_masks = [
        (freqs >= 20) & (freqs < 150),
        (freqs >= 150) & (freqs < 800),
        (freqs >= 800) & (freqs < 3000),
        (freqs >= 3000) & (freqs <= 12000),
    ]
    band_energies = np.stack([spec[:, m].mean(axis=1) for m in band_masks], axis=1)
    medians = np.maximum(np.median(band_energies, axis=0), 1e-6)
    norm_bands = band_energies / medians

    # Onset strength = positive log-scaled spectral flux
    log_spec = np.log1p(spec * 10.0)
    diff = np.diff(log_spec, axis=0, prepend=log_spec[:1])
    flux = np.maximum(diff, 0.0).mean(axis=1)
    flux_norm = flux / max(float(np.max(flux)), 1e-6)

    # Estimate BPM via autocorrelation if not overridden
    if bpm_override is not None:
        bpm = float(bpm_override)
    else:
        centered = flux_norm - flux_norm.mean()
        ac = np.correlate(centered, centered, mode="full")[len(centered) - 1 :]
        min_lag = max(1, int(round((60.0 / 180.0) / frame_sec)))
        max_lag = min(len(ac) - 1, int(round((60.0 / 75.0) / frame_sec)))
        if max_lag <= min_lag:
            bpm = 128.0
        else:
            # Slight preference toward typical dance/pop range (110–145 BPM)
            lags = np.arange(min_lag, max_lag + 1)
            bpms = 60.0 / (lags * frame_sec)
            prior = np.exp(-0.5 * ((np.log2(bpms / 125.0)) / 0.45) ** 2)
            scored = ac[min_lag : max_lag + 1] * prior
            lag = int(lags[int(np.argmax(scored))])
            bpm = round(60.0 / (lag * frame_sec), 2)

    bpm = max(60.0, min(220.0, bpm))
    beat_sec = 60.0 / bpm
    beat_frames = max(1.0, beat_sec / frame_sec)

    # Optimal beat-phase alignment maximizing flux along beat positions
    best_phase_f = 0.0
    best_score = -1.0
    steps = max(1, int(round(beat_frames)))
    for ph in range(steps):
        idxs = np.round(np.arange(ph, len(flux_norm), beat_frames)).astype(int)
        idxs = idxs[idxs < len(flux_norm)]
        if len(idxs) > 0:
            sc = float(np.sum(flux_norm[idxs]))
            if sc > best_score:
                best_score = sc
                best_phase_f = float(ph)
    phase_sec = best_phase_f * frame_sec

    # Rolling RMS sections (~3s chunks)
    rms = np.sqrt(np.mean(frames**2, axis=1))
    rms_norm = rms / max(float(np.max(rms)), 1e-6)
    chunk_frames = max(1, int(round(3.0 / frame_sec)))
    sections = []
    for start_f in range(0, len(rms_norm), chunk_frames):
        end_f = min(len(rms_norm), start_f + chunk_frames)
        e = float(np.mean(rms_norm[start_f:end_f]))
        s_t = round(start_f * frame_sec, 2)
        e_t = round(min(duration, end_f * frame_sec), 2)
        if s_t < 0.1 * duration:
            lbl = "intro"
        elif s_t > 0.9 * duration:
            lbl = "outro"
        elif e >= 0.72:
            lbl = "drop"
        elif e >= 0.50:
            lbl = "buildup"
        else:
            lbl = "verse"
        sections.append({"start": s_t, "end": e_t, "label": lbl, "energy": round(e, 3)})

    return {
        "bpm": bpm,
        "duration": round(duration, 3),
        "phase_sec": round(phase_sec, 4),
        "frame_sec": frame_sec,
        "flux_norm": flux_norm,
        "norm_bands": norm_bands,
        "sections": sections,
    }


def pick_onsets_for_difficulty(
    analysis: dict,
    difficulty: str,
    density: float = 1.0,
) -> list[dict]:
    """Peak-pick flux onsets tuned to difficulty and density, with anti-repetition lane choice."""
    cfg = DIFF_CFG.get(difficulty, DIFF_CFG["normal"])
    flux_norm: np.ndarray = analysis["flux_norm"]
    norm_bands: np.ndarray = analysis["norm_bands"]
    frame_sec: float = float(analysis["frame_sec"])

    safe_density = max(0.5, min(1.5, float(density)))
    std_mult = float(cfg["onset_std_mult"]) / safe_density
    thresh = float(np.median(flux_norm) + np.std(flux_norm) * std_mult)
    win_frames = 2 if difficulty == "hard" else 3

    onsets: list[dict] = []
    last_lane = -1
    repeat_count = 0
    for i in range(win_frames, len(flux_norm) - win_frames):
        v = float(flux_norm[i])
        if v < thresh:
            continue
        if v != float(np.max(flux_norm[i - win_frames : i + win_frames + 1])):
            continue
        scores = norm_bands[i].copy()
        if last_lane >= 0 and repeat_count >= 1:
            scores[last_lane] *= 0.72
        lane_idx = int(np.argmax(scores))
        if lane_idx == last_lane:
            repeat_count += 1
        else:
            last_lane = lane_idx
            repeat_count = 0
        onsets.append({"time": round(i * frame_sec, 3), "strength": v, "lane": lane_idx + 1})
    return onsets


def build_chart(
    title: str,
    audio_file: str,
    bpm: float,
    duration: float,
    difficulty: str,
    onsets: list[dict] | None = None,
    sections: list[dict] | None = None,
    phase_sec: float = 0.0,
    offset_sec: float = 0.0,
    seed: int = 2026,
) -> dict:
    diff = difficulty.lower()
    cfg = DIFF_CFG.get(diff, DIFF_CFG["normal"])
    safe_bpm = max(60.0, min(220.0, float(bpm)))
    beat_sec = 60.0 / safe_bpm
    approach_time = float(cfg["approach_time"])
    min_gap = float(cfg["min_gap"])
    cooldown_sec = max(float(cfg["cd_beats"]) * beat_sec, float(cfg["cd_min"]))
    lead_sec = max(0.5, min(1.2, 1.5 * beat_sec))
    phrase_min = int(cfg["phrase_min"])
    phrase_max = int(cfg["phrase_max"])
    allow_chords = bool(cfg["allow_chords"])
    chord_prob = float(cfg["chord_prob"])
    end_limit = max(approach_time + 0.5, duration - 0.55)

    if not sections:
        sections = [
            {"start": 0.0, "end": round(duration * 0.15, 2), "label": "intro", "energy": 0.35},
            {"start": round(duration * 0.15, 2), "end": round(duration * 0.42, 2), "label": "verse", "energy": 0.62},
            {"start": round(duration * 0.42, 2), "end": round(duration * 0.72, 2), "label": "drop", "energy": 0.96},
            {"start": round(duration * 0.72, 2), "end": round(duration * 0.88, 2), "label": "buildup", "energy": 0.74},
            {"start": round(duration * 0.88, 2), "end": round(duration, 2), "label": "outro", "energy": 0.32},
        ]

    def section_energy(t_val: float) -> float:
        for s in sections:
            if float(s["start"]) <= t_val < float(s["end"]):
                return float(s["energy"])
        return 0.5

    energies = [float(s["energy"]) for s in sections]
    energy_sorted = sorted(energies)
    double_thresh = energy_sorted[int(len(energy_sorted) * 0.55)] if energy_sorted else 0.5

    rng = random.Random(seed + hash(diff) % 997)
    candidates: list[dict] = []
    if onsets:
        # Snap onsets within 30ms to nearest phase-aligned 1/4 beat subdivision
        grid = beat_sec * 0.25
        for o in onsets:
            raw_t = float(o["time"]) + offset_sec
            snapped = phase_sec + round((raw_t - phase_sec) / grid) * grid
            t_use = snapped if abs(snapped - raw_t) <= 0.03 else raw_t
            if approach_time <= t_use <= end_limit:
                candidates.append({"time": round(t_use, 3), "lane": int(o["lane"])})
    else:
        t = phase_sec
        while t < approach_time:
            t += beat_sec
        while t <= end_limit:
            candidates.append({"time": round(t, 3), "lane": rng.randint(1, 4)})
            e = section_energy(t)
            if e >= 0.6 and rng.random() < float(cfg["subdiv_prob"]):
                t_half = t + beat_sec * 0.5
                if t_half <= end_limit:
                    candidates.append({"time": round(t_half, 3), "lane": rng.randint(1, 4)})
            t += beat_sec

    candidates.sort(key=lambda c: c["time"])

    notes: list[dict] = []
    telegraphs: list[dict] = []
    dir_idx = 0
    current_dir = DIRS[dir_idx]
    phrase_count = 0
    phrase_target = rng.randint(phrase_min, phrase_max)
    last_end_time = -10.0
    next_pair_id = 1
    pending_switch = False

    double_prob = 0.14 if diff == "easy" else (0.18 if diff == "normal" else 0.24)
    hold_prob = 0.24 if diff == "easy" else (0.18 if diff == "normal" else 0.14)

    for ci, cand in enumerate(candidates):
        t = float(cand["time"])
        lane = max(1, min(4, int(cand["lane"])))
        if t < approach_time or t > end_limit:
            continue

        if phrase_count >= phrase_target:
            pending_switch = True

        if pending_switch:
            if t - last_end_time < cooldown_sec:
                continue
            dir_idx = (dir_idx + rng.randint(1, 3)) % 4
            current_dir = DIRS[dir_idx]
            tele_t = max(0.0, t - lead_sec)
            telegraphs.append({"time": round(tele_t, 3), "toDir": current_dir, "duration": round(lead_sec, 3)})
            phrase_count = 0
            phrase_target = rng.randint(phrase_min, phrase_max)
            pending_switch = False
        elif last_end_time > -1.0 and (t - last_end_time) < min_gap:
            continue

        # Look ahead for next candidate to safely place long (hold) notes without overlap
        next_cand_t = end_limit + 1.0
        for nxt in candidates[ci + 1 :]:
            nt = float(nxt["time"])
            if nt > t + 0.08:
                next_cand_t = nt
                break

        sec_e = section_energy(t)
        gap_ahead = next_cand_t - t
        make_hold = (
            phrase_count >= 1
            and t + beat_sec * 1.15 <= end_limit
            and (gap_ahead >= max(0.55, beat_sec * 0.95) or (phrase_count % 5 == 2 and rng.random() < hold_prob * 2.2))
            and rng.random() < (hold_prob * 1.5)
        )
        make_double = (
            not make_hold
            and sec_e >= double_thresh
            and phrase_count + 1 < phrase_target
            and rng.random() < max(double_prob, chord_prob if allow_chords else 0.0)
        )

        if make_hold:
            max_dur = min(1.25, end_limit - t)
            if max_dur >= 0.40:
                h_dur = round(max(0.40, min(max_dur, beat_sec * 1.25)), 3)
                notes.append(
                    {
                        "id": len(notes) + 1,
                        "time": round(t, 3),
                        "dir": current_dir,
                        "lane": lane,
                        "band": BAND_NAMES[lane - 1],
                        "type": "hold",
                        "duration": h_dur,
                    }
                )
                phrase_count += 1
                last_end_time = t + h_dur
                continue

        if make_double:
            lane2 = ((lane + rng.randint(0, 2)) % 4) + 1
            pid = next_pair_id
            next_pair_id += 1
            notes.append(
                {
                    "id": len(notes) + 1,
                    "time": round(t, 3),
                    "dir": current_dir,
                    "lane": lane,
                    "band": BAND_NAMES[lane - 1],
                    "type": "double",
                    "duration": 0.0,
                    "pairId": pid,
                }
            )
            notes.append(
                {
                    "id": len(notes) + 1,
                    "time": round(t, 3),
                    "dir": current_dir,
                    "lane": lane2,
                    "band": BAND_NAMES[lane2 - 1],
                    "type": "double",
                    "duration": 0.0,
                    "pairId": pid,
                }
            )
            phrase_count += 2
            last_end_time = t
        else:
            notes.append(
                {
                    "id": len(notes) + 1,
                    "time": round(t, 3),
                    "dir": current_dir,
                    "lane": lane,
                    "band": BAND_NAMES[lane - 1],
                    "type": "tap",
                    "duration": 0.0,
                }
            )
            phrase_count += 1
            last_end_time = t

    return {
        "version": 1,
        "meta": {
            "title": title,
            "audioFile": audio_file,
            "difficulty": diff,
            "bpm": safe_bpm,
            "duration": round(duration, 3),
            "offsetSec": round(offset_sec, 3),
            "approachTime": approach_time,
        },
        "sections": sections,
        "telegraphs": telegraphs,
        "notes": notes,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert .mp3/.wav to validated Neon Pulse 4x4 beatmap.json")
    parser.add_argument("input", nargs="?", help="Path to source .mp3 or .wav file")
    parser.add_argument("--difficulty", choices=["easy", "normal", "hard"], default="normal")
    parser.add_argument("--all", action="store_true", help="Generate easy, normal, and hard charts in one pass")
    parser.add_argument("--bpm", type=float, default=None, help="Override BPM (e.g. fix half/double-time)")
    parser.add_argument("--offset", type=float, default=0.0, help="Audio sync offset in seconds")
    parser.add_argument("--density", type=float, default=1.0, help="Onset sensitivity scale (0.5..1.5)")
    parser.add_argument("--duration", type=float, default=45.0, help="Duration for --demo-out")
    parser.add_argument("--out", help="Output path (single difficulty only)")
    parser.add_argument("--ffmpeg", help="Explicit path to ffmpeg executable")
    parser.add_argument("--demo-out", help="Generate a validated demo beatmap JSON without an audio file")
    args = parser.parse_args()

    if args.demo_out:
        out_path = Path(args.demo_out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        chart = build_chart(
            title="Neon Drive (Demo)",
            audio_file="procedural://neon_drive_128bpm",
            bpm=args.bpm or 128.0,
            duration=args.duration,
            difficulty=args.difficulty,
            offset_sec=args.offset,
        )
        errors, stats = validate_beatmap(chart)
        if errors:
            print(f"ERROR: demo chart failed validation ({len(errors)} violation(s)):")
            for e in errors[:20]:
                print(f"  - {e}")
            return 1
        out_path.write_text(json.dumps(chart, indent=2), encoding="utf-8")
        print(f"WROTE {out_path} | {stats}")
        return 0

    if not args.input:
        parser.error("Provide an input .mp3/.wav file or use --demo-out")
    in_path = Path(args.input)
    if not in_path.exists():
        print(f"ERROR: input not found: {in_path}")
        return 2

    meta = read_mp3_metadata(in_path)
    title = str(meta["title"])
    bpm_hint = args.bpm if args.bpm is not None else meta["bpm"]
    duration = float(meta["duration"]) if meta["duration"] else args.duration
    analysis: dict | None = None

    # Decoder chain: librosa -> ffmpeg -> stdlib wav -> BPM grid fallback
    decoded_by = "bpm-grid-fallback"
    y: np.ndarray | None = None
    sr = 22050
    try:
        import librosa  # type: ignore

        y, sr = librosa.load(str(in_path), sr=22050, mono=True)
        decoded_by = "librosa + numpy"
        if bpm_hint is None:
            tempo, _ = librosa.beat.beat_track(y=y, sr=sr)
            bpm_hint = float(np.atleast_1d(tempo)[0])
    except Exception:
        ffmpeg_bin = find_ffmpeg(args.ffmpeg)
        if ffmpeg_bin:
            try:
                y, sr = decode_with_ffmpeg(in_path, ffmpeg_bin, sr=22050)
                decoded_by = f"ffmpeg + numpy ({Path(ffmpeg_bin).name})"
            except Exception as exc:
                print(f"WARN: ffmpeg decode failed ({exc})")
        if y is None and in_path.suffix.lower() == ".wav":
            try:
                y, sr = decode_wav_stdlib(in_path, target_sr=22050)
                decoded_by = "stdlib wave + numpy"
            except Exception as exc:
                print(f"WARN: WAV decode failed ({exc})")

    if y is not None and len(y) >= 1024:
        analysis = analyze_audio_numpy(y, sr, bpm_override=bpm_hint)
        bpm = float(analysis["bpm"])
        duration = float(analysis["duration"])
        print(
            f"ANALYZED ({decoded_by}): title={title!r} bpm={bpm:.2f} "
            f"duration={duration:.2f}s phase={analysis['phase_sec']:.3f}s"
        )
    else:
        bpm = float(bpm_hint or 128.0)
        print(f"WARN: audio decoding unavailable; using {decoded_by} (bpm={bpm:.2f}, duration={duration:.2f}s)")

    diffs = ["easy", "normal", "hard"] if args.all else [args.difficulty]
    exit_code = 0
    for diff in diffs:
        out_path = (
            Path(args.out)
            if (args.out and not args.all)
            else in_path.with_name(f"{in_path.stem}_{diff}.beatmap.json")
        )
        out_path.parent.mkdir(parents=True, exist_ok=True)
        onsets = pick_onsets_for_difficulty(analysis, diff, density=args.density) if analysis else None
        sections = analysis["sections"] if analysis else None
        phase_sec = float(analysis["phase_sec"]) if analysis else 0.0

        chart = build_chart(
            title=title,
            audio_file=in_path.name,
            bpm=bpm,
            duration=duration,
            difficulty=diff,
            onsets=onsets,
            sections=sections,
            phase_sec=phase_sec,
            offset_sec=args.offset,
        )
        errors, stats = validate_beatmap(chart)
        if errors:
            print(f"ERROR: [{diff}] failed validation ({len(errors)} violation(s)):")
            for e in errors[:20]:
                print(f"  - {e}")
            exit_code = 1
            continue
        out_path.write_text(json.dumps(chart, indent=2), encoding="utf-8")
        print(f"WROTE {out_path} | {stats}")

    return exit_code


if __name__ == "__main__":
    raise SystemExit(main())
