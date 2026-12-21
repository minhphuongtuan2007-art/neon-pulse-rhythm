# Neon Pulse 4×4 — Agent Gameplay & MP3 Charting Guide

> [!NOTE]
> **Godot 4.8 Implementation Ready**: This folder now contains the playable Godot 4.8 project (`project.godot`, `scenes/main.tscn`, `scripts/*.gd`) plus the Python MP3 beatmap tools (`tools/generate_beatmap.py`, `tools/validate_beatmap.py`). Run `scenes/main.tscn` directly in Godot 4.8 to play the built-in synthwave demo or drop any `.mp3` onto the window.

Build a playable **neon futuristic 4-direction × 4-lane rhythm shooter** from any user-supplied `.mp3` file.

---

## 1. Mission, Inputs & Outputs

- **Inputs**: A source `.mp3` file (plus optional difficulty override: `easy` | `normal` | `hard`, or optional target engine).
- **Outputs**:
  1. A validated `beatmap.json` derived from the `.mp3` audio features.
  2. A playable game project wired to that `.mp3` + `beatmap.json` (plus in-browser drag-and-drop fallback if no static chart is bundled).
- **Default Stack**: HTML5 Canvas 2D + Web Audio API (single self-contained web app, zero build step required). Only switch engines if explicitly requested (see [Section 5](#5-optional-engine-mapping)).

---

## 2. Arena Geometry & Core Mechanics

![Arena Layout](./layout-reference.png)

A `+`-shaped neon arena with a central **Core Turret** ("middle block") surrounded by **4 directional arms** (`UP`, `RIGHT`, `DOWN`, `LEFT`), each containing **4 parallel lanes** (`1`–`4`) — **16 total lanes**.

```text
                    UP arm
                 [1] [2] [3] [4]
                  |   |   |   |
                  v   v   v   v
                 +--+--+--+--+
                 |  |  |  |  |  (Strike Zone ring)
    LEFT arm     +--+--+--+--+      RIGHT arm
[1] ------------>|           |<------------ [1]
[2] ------------>|  +-----+  |<------------ [2]
[3] ------------>|  |CORE |  |<------------ [3]
[4] ------------>|  +-----+  |<------------ [4]
                 +--+--+--+--+
                  |  |  |  |  (Strike Zone ring)
                 +--+--+--+--+
                  ^   ^   ^   ^
                  |   |   |   |
                 [1] [2] [3] [4]
                   DOWN arm
```

### Controls

| Action | Primary Keys | Alias / Notes |
| :--- | :--- | :--- |
| Rotate Core Turret (`UP` / `RIGHT` / `DOWN` / `LEFT`) | `Arrow` keys | `W` / `D` / `S` / `A` |
| Fire down Lane `1` / `2` / `3` / `4` (active arm) | `1` / `2` / `3` / `4` | Numpad `1`–`4` |
| Pause / Resume | `P` | `Esc` |
| Restart song | `R` | Resets score, HP, clock |
| Audio sync offset (`±5 ms`) | `[` / `]` | Persisted in `localStorage` |

Prevent browser scrolling on `Arrow` keys (`e.preventDefault()`) and ignore key auto-repeat (`if (e.repeat) return`).

### Lane Index Convention

Use fixed screen-space lane ordering so `1`–`4` stays predictable on every arm:

- **`UP` and `DOWN` arms**: Lane `1` = leftmost, Lane `4` = rightmost (matches keyboard `1-2-3-4`).
- **`LEFT` and `RIGHT` arms**: Lane `1` = topmost, Lane `4` = bottommost.
- Render glowing holographic `1 2 3 4` muzzle labels directly on the **active arm's** Strike Zone so lane assignment is always legible at a glance.

### Hitscan Rhythm-Shooting Rule `[ASSUMPTION]`

Firing triggers an **instant hitscan neon laser beam** down `(facingDir, lane)` that immediately destroys the **front-most visible note** on that lane (`songTime` within `[note.time - approachTime, note.time + 0.14]`) — players do **not** have to wait for the note to reach the Strike Zone box. Closer-to-beat shots earn higher grades, and the beam snaps directly to where the note explodes (80–120 ms bloom fade + geometric shatter burst).

### Timing Windows, Scoring & Core HP `[ASSUMPTION]`

| Judgement | `abs(songTime - note.time)` | Base Points | Effect |
| :--- | :--- | :--- | :--- |
| `PERFECT` | `≤ 90 ms` | `300` | Increments combo, micro screen shake (`2–4 px`) |
| `GREAT` | `≤ 220 ms` | `250` | Increments combo |
| `HIT` | Anywhere else visible on lane | `200` | Destroys note immediately, increments combo |
| `MISS` | Passes Strike Zone by `> 140 ms` | `0` | Resets combo, `-10 HP`, crimson flash |

- **Combo Multipliers**: `1×` (0–14), `2×` (15–34), `4×` (35–69), `8×` (70+).
- **Core Shield**: Starts at `100 HP`, `-10 HP` per missed note, `+2 HP` (capped at `100`) every 10-note streak. Reaching `0 HP` triggers Game Over.
- **Accuracy & Rank**: `accuracy = (perfect * 1.0 + great * 0.90 + hit * 0.85) / totalNotes * 100`.
  - `S`: `≥ 95%` | `A`: `≥ 88%` | `B`: `≥ 78%` | `C`: `≥ 65%` | `D`: `< 65%`.
- **Empty Shot Handling**: Firing when no visible unhit note is on `(facingDir, lane)` counts as a `MISS` (increments miss count, resets combo, `-10 HP`, miss SFX, and crimson flash).
- **Special Note Types**:
  - **Double Note (`"type": "double"`, shared `pairId`)**: Two linked notes across distinct lanes on the same arm connected by a glowing gold `2×` bar. Press the first lane to prime (`220 ms` sync window) and press the second lane (or hold both simultaneously) to shatter both for **double points** (`DOUBLE!`, `+2` combo).
  - **Long / Hold Note (`"type": "hold"`, `duration ≥ 0.25 s`)**: Press and **hold** the lane key to lock a continuous burning laser beam (`+25 × mult` per `0.14 s` tick) until the tail clears (`HOLD CLEAR!`, `+250 × mult`). Releasing or rotating away before `80%` completion breaks the hold (`MISS`, `-10 HP`, `BROKEN!`).

---

## 3. Neon & Futuristic Visual + Audio Direction

### Color Palette

| Role | Hex | Usage |
| :--- | :--- | :--- |
| Void Background | `#05060D` | Full canvas clear, subtle vignette |
| Synth Grid | `#0B1026` | Perspective/radial grid lines, bass-reactive |
| Active Arm Border | `#E8FFFF` | High-contrast frame + Strike Zone ring |
| Lane `1` (Sub-Bass) | `#00F0FF` | Cyan notes, beams, particles |
| Lane `2` (Mid) | `#FF2A85` | Magenta notes, beams, particles |
| Lane `3` (High-Mid) | `#FFD60A` | Volt Amber notes, beams, particles |
| Lane `4` (Treble/Air) | `#B026FF` | Hyper Violet notes, beams, particles |
| Damage / Miss | `#FF1744` | Core hit flash, miss ring, low-HP pulse |

### Readability Rules

- **Active vs. Inactive Arms**: Active arm renders at `100%` opacity with bright `#E8FFFF` Strike Zone glow and `1 2 3 4` muzzle labels. Inactive arms dim to `25–35%` opacity so focus locks immediately onto the current threat.
- **Direction Telegraph**: `1.5 beats` (clamped `500–1200 ms`) before notes switch to a new arm, render an animated pulsing chevron + edge bloom traveling inward along the upcoming arm so the player rotates ahead of the beat.
- **Note Clarity**: Render incoming notes as glowing geometric chevrons/bars aligned perpendicular to their lane, with a faint white core highlight and matching lane color halo.

### Juice & Audio Reactivity

- **Bass Pulse**: Connect an `AnalyserNode` (`fftSize: 256`) to the music bus; map low-bin RMS (`20–150 Hz`) to subtle grid brightness and Core outer ring scale (`1.00–1.08`).
- **Turret Motion**: Rotate the central Core Turret in `70 ms` ease-out increments on direction change, plus a brief `3–5 px` recoil kick opposite the firing lane.
- **Impact Feedback**: Hitscan beam (`80–120 ms` fade), 6–10 geometric shard particles in lane color, floating judgement text near the Strike Zone, and `2–4 px` damped screen shake on `PERFECT`.
- **SFX Mix**: Synthesize crisp laser chirp, crystalline shatter, and low miss buzz with Web Audio oscillators/noise. Keep SFX bus at `-10 dB` relative to the `.mp3` music bus so the track always dominates.

---

## 4. Agent Execution Pipeline

Follow these 5 steps in order. Do not advance past a step until its completion criterion passes.

### Step 1 — Select Stack & Decode MP3

Set up the project directory with two supported `.mp3` analysis paths:

- **Path A (Recommended — Offline Python)**: Use `librosa` + `numpy` to analyze the `.mp3` into a static `beatmap.json` for accurate tempo tracking, downbeats, and section segmentation.
- **Path B (Zero-Setup Fallback — In-Browser)**: Use `AudioContext.decodeAudioData()` + `OfflineAudioContext` FFT/onset detection so users can drag-and-drop any `.mp3` straight into the browser without Python.

**Completion criterion**: The chosen path decodes the target `.mp3` without errors and reports exact `duration` (seconds) and sample rate.

### Step 2 — Audio Feature Extraction from `.mp3`

Extract these signals from a mono mix (`22050 Hz` recommended for Path A):

1. **Tempo & Beat Grid**: Estimate global `bpm` and beat timestamps (`beats[]`), plus bar-level `downbeats[]`.
2. **Onset Envelope**: Compute spectral-flux onset strength, peak-pick candidate note events, and snap candidates within `30 ms` to the nearest `1/2` or `1/4` beat subdivision.
3. **4-Band Spectral Energy Mapping** (assigns lane `1`–`4` at each onset time):
   - Band 1 (`20–150 Hz`, kick/sub-bass) → Lane `1` (`#00F0FF`)
   - Band 2 (`150–800 Hz`, snare/low-mid) → Lane `2` (`#FF2A85`)
   - Band 3 (`800–3000 Hz`, lead/vocals/high-mid) → Lane `3` (`#FFD60A`)
   - Band 4 (`3000–12000 Hz`, hi-hats/air) → Lane `4` (`#B026FF`)
   - Normalize each band's energy relative to its rolling median before choosing the dominant lane so heavy bass tracks do not starve lanes `2`–`4`.
4. **Song Sections**: Compute rolling RMS energy over `2–4 s` windows and classify contiguous regions into `intro`, `verse`, `buildup`, `drop`, or `outro` to drive phrase density and direction changes.

**Completion criterion**: You have numeric `bpm`, `duration`, `beats[]`, `sections[]`, and raw onset candidates each carrying `{ time, strength, dominantLane }`.

### Step 3 — Generate & Validate `beatmap.json`

#### Schema & Minimal Example

```json
{
  "version": 1,
  "meta": {
    "title": "Neon Drive",
    "audioFile": "track.mp3",
    "difficulty": "normal",
    "bpm": 128,
    "duration": 184.5,
    "offsetSec": 0.0,
    "approachTime": 1.7
  },
  "sections": [
    { "start": 0.0, "end": 15.0, "label": "intro", "energy": 0.25 },
    { "start": 15.0, "end": 45.0, "label": "drop", "energy": 0.92 }
  ],
  "telegraphs": [
    { "time": 14.297, "toDir": "RIGHT", "duration": 0.703 }
  ],
  "notes": [
    { "id": 1, "time": 3.75, "dir": "UP", "lane": 1, "band": "bass" },
    { "id": 2, "time": 4.219, "dir": "UP", "lane": 2, "band": "mid" },
    { "id": 3, "time": 15.0, "dir": "RIGHT", "lane": 1, "band": "bass" }
  ]
}
```

Valid `dir` values: `"UP" | "RIGHT" | "DOWN" | "LEFT"`. Valid `lane` values: `1 | 2 | 3 | 4`. Sort `notes` and `telegraphs` strictly ascending by `time`.

#### 6 Hard Playability Invariants

Enforce every rule below when building the chart:

| # | Invariant | Easy | Normal | Hard |
| :--- | :--- | :--- | :--- | :--- |
| 1 | **No cross-direction simultaneous notes**: Notes with `|t2 - t1| < 50 ms` share the exact same `dir`. | Required | Required | Required |
| 2 | **Direction-switch cooldown**: Minimum gap between last note of old `dir` and first note of new `dir`. | `≥ max(1.5 beats, 750 ms)` | `≥ max(1.0 beat, 450 ms)` | `≥ max(0.5 beat, 250 ms)` |
| 3 | **Phrase grouping**: Keep notes on the same `dir` in readable musical phrases (switch on downbeats/section boundaries). | `6–12` notes | `4–10` notes | `4–8` notes |
| 4 | **Telegraph coverage**: Emit a `telegraphs[]` entry `1.5 beats` (clamped `500–1200 ms`) before **every** `dir` change. | Required | Required | Required |
| 5 | **Inter-note spacing & chords**: Minimum gap between sequential notes (non-chord). Allow max 2-note same-`dir` chords only during `drop` / high-energy sections (`Hard`, or sparse accents on `Normal`). | `≥ 320 ms` (no chords) | `≥ 180 ms` | `≥ 110 ms` |
| 6 | **Lead-in padding**: Every note satisfies `note.time ≥ approachTime` and `note.time ≤ duration - 0.5`. | Required | Required | Required |

Where `approachTime`: Easy = `2.2 s`, Normal = `1.7 s`, Hard = `1.35 s`.

#### Validator Script Spec

Write and run a validator script (Python or Node) that reads `beatmap.json` and exits non-zero on any violation:

```text
assert meta.bpm > 0 and meta.duration > meta.approachTime
assert notes sorted ascending by (time, lane)
for each note:
  assert note.dir in {UP, RIGHT, DOWN, LEFT}
  assert note.lane in {1, 2, 3, 4}
  assert meta.approachTime <= note.time <= meta.duration - 0.5
for each adjacent pair (prev, curr):
  dt = curr.time - prev.time
  if prev.dir != curr.dir:
    assert dt >= dirCooldownSec(difficulty, bpm)
    assert exists telegraph with toDir == curr.dir and curr.time - 1.25 <= t <= curr.time - 0.45
  elif dt < 0.05:
    assert chordCountAt(curr.time) <= 2 and curr.lane != prev.lane
  else:
    assert dt >= minGapSec(difficulty)
```

**Completion criterion**: Validator exits with code `0` and prints `0` invariant violations plus total note count, notes/sec, and direction-switch count.

### Step 4 — Implement Rhythm-Synced Gameplay Engine

1. **Master Audio Clock (Single Source of Truth)**:
   - Compute `songTime = audioCtx.currentTime - playbackStartTime + offsetSec` on every frame.
   - Never accumulate `requestAnimationFrame` `dt` for note positions or hit judgement.
   - On pause, capture `pausedAt = songTime` and suspend `audioCtx`; on resume, resume `audioCtx` and adjust `playbackStartTime = audioCtx.currentTime - pausedAt`.
2. **Note Travel Math**:
   - Render each note with `time` in `[songTime - 0.14, songTime + approachTime]`.
   - Compute normalized travel: `progress = 1 - (note.time - songTime) / approachTime` (`0.0` = arm outer edge, `1.0` = Strike Zone ring, `> 1.0` = approaching Core).
   - Interpolate pixel position linearly along `(dir, lane)` from outer edge to Strike Zone; keep lane thickness and Strike Zone distance identical across all 4 arms.
3. **Input & Hit Resolution**:
   - Listen to `keydown`; handle `Arrow`/`WASD` by setting `facingDir` and triggering rotation tween.
   - Handle `1–4` (and Numpad `1–4`) by selecting the closest unhit note matching `(note.dir === facingDir && note.lane === pressedLane)` with `abs(note.time - songTime) <= 0.14`.
   - Mark hit note resolved, emit hitscan laser beam ending at that note's current pixel coordinate, update score/combo/HP, and play SFX.
   - Sweep any unhit note with `songTime - note.time > 0.14` as `MISS`, reset combo, deduct `10 HP`, and trigger Core damage flash.
4. **Screens & Flow**:
   - **Title / Setup**: Title, MP3 drag-and-drop input (plus bundled track button if present), difficulty selector (`Easy` / `Normal` / `Hard`), short control keycap legend, `PLAY` button (unlocks `AudioContext`).
   - **Countdown**: `3 – 2 – 1` pulsing neon ring synced to beat before playback begins.
   - **Gameplay HUD**: Minimal peripheral layout — Score & Multiplier (top-left), Accuracy % & Progress bar (top-center), Core Shield HP bar + Sync Offset indicator (top-right), Pause icon.
   - **Results / Game Over**: Rank (`S/A/B/C/D`), final score, max combo, accuracy %, counts of `PERFECT / GREAT / GOOD / MISS`, `RETRY`, and `NEW MP3` buttons.

**Completion criterion**: The app runs cleanly from Title → Countdown → active play → Results/Game Over with audio synced to the visual Strike Zone.

### Step 5 — Verify & Playtest

Verify every item below before declaring done:

- [ ] `beatmap.json` validator passes with exit code `0`.
- [ ] `AudioContext` unlocks reliably on the first `PLAY` click; audio plays with zero distortion or clipping.
- [ ] Browser console shows `0` runtime errors or warnings.
- [ ] All 4 directions (`Arrow` + `WASD`) rotate the Core Turret smoothly and switch active arm lighting/muzzle labels.
- [ ] Keys `1–4` (and Numpad `1–4`) fire down the exact matching screen-space lane on all 4 arms.
- [ ] Direction telegraphs appear clearly before every arm switch.
- [ ] Notes visually cross the Strike Zone in sync with audible beats (drift `< 15 ms` over a full song).
- [ ] Pause/Resume preserves audio-visual sync, and `R` cleanly resets all state.
- [ ] Results screen displays accurate totals (`perfect + great + good + miss === totalNotes`).

**Completion criterion**: Every checklist item above is verified against the running build.

---

## 5. Optional Engine Mapping

Use this table only if the user explicitly requests a different engine than HTML5 Canvas + Web Audio API:

| Concept | Web (Default) | Godot 4 | Phaser 3 | Unity |
| :--- | :--- | :--- | :--- | :--- |
| Master Audio Clock | `audioCtx.currentTime - start + offset` | `AudioStreamPlayer.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()` | `sound.seek` / underlying Web Audio clock | `AudioSettings.dspTime - dspStartTime + offset` |
| Neon Glow | `shadowBlur` + additive `'lighter'` blend | `WorldEnvironment` (Glow/Bloom) + HDR `modulate` | `postFX.addGlow()` or additive sprites | URP Bloom + emissive materials |
| Bass Reactivity | `AnalyserNode.getByteFrequencyData()` | `AudioEffectSpectrumAnalyzerInstance` | Shared Web Audio `AnalyserNode` | `AudioSource.GetSpectrumData()` |
| Hitscan Beam | Canvas line + fade timer | `Line2D` + `Tween` | `Graphics` stroke + tween | `LineRenderer` + fade coroutine |
| Chart Storage | `fetch('./beatmap.json')` | `JSON.parse_string()` from `res://` | `this.load.json()` | `JsonUtility` / `Newtonsoft.Json` |
