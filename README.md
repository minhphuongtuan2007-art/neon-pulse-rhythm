# Neon Pulse 4×4

A neon futuristic rhythm game built in **Godot 4.8** featuring two distinct gameplay modes, an **osu!-inspired 5-screen UI**, persistent local leaderboards, rebindable controls, and Python MP3-to-beatmap charting tools.

Ships ready to play with **Neon Drive**, a built-in 45s procedural 128 BPM synthwave track (no external audio required).

## Download Playable Build (Windows x64)
- **Direct Download:** [NeonPulse4x4-Windows-x64.zip](https://github.com/minhphuongtuan2007-art/neon-pulse-rhythm/raw/main/releases/NeonPulse4x4-Windows-x64.zip) (v1.9.3, self-contained Godot 4.8 release build, no installation required)
- **How to run:**
  1. Extract `NeonPulse4x4-Windows-x64.zip`.
  2. Run `NeonPulse4x4/NeonPulse4x4.exe` — it **automatically creates a Desktop shortcut** (`Neon Pulse 4x4`) on first launch. You can also run `NeonPulse4x4/Create-Desktop-Shortcut.bat` (or click **CREATE DESKTOP SHORTCUT** in Settings) anytime to create or recreate it.
  3. *(Optional)* Drop custom `.mp3` files (and sibling `.beatmap.json` charts) into `NeonPulse4x4/songs/` next to the `.exe` — they will auto-appear in Song Select.
- **Two-Hand Tip:** Aim with **Arrow Keys** (right hand) and shoot with **1–4** (left hand), or try the `WASD+JKL;` / `ARR+ZXCV` presets in **Settings**.

## Gamemodes

### 1. 4×4 Shooter
- Notes approach along **4 arms × 4 lanes** toward the center turret.
- Aim the turret (`W/A/S/D` or rebindable direction keys) and fire (`1/2/3/4` or rebindable lane keys).
- **Shoot-anywhere:** You do not have to wait for notes to enter a box — any visible note on the aimed lane can be destroyed immediately.
- **Miss-on-empty:** Firing on an empty lane counts as a **MISS**.
- **Note types:**
  - **Tap** — Single shot on the matching lane.
  - **Double (`2×`)** — Two simultaneous shots within the sync window.
  - **Hold (Long)** — Hold the lane key across the glowing ribbon to burn through the note.

### 2. Dual Shield
- An alternate color-matching defense mode inspired by two-shield rhythm arenas.
- **Blue Shield** (`WASD` by default) blocks only **Blue** notes.
- **Red Shield** (`Arrow Keys` by default) blocks only **Red** notes.
- Includes automatic shield swap when needed and separate rebindable key groups so Shooter and Dual Shield bindings never conflict.

## UI & Features
- **osu!-inspired 5-screen UI suite:** Main Menu with beat-pulsing emblem, Song Select Carousel with top-5 local leaderboards & expandable difficulty cards, Gameplay HUD with radial progress ring & live key overlay, Pause menu, and Ranking Results screen.
- **Slide-out Settings Drawer:** Rebindable keys (with built-in presets such as `arrows_zxcv` and `wasd_jkl`), Music/SFX volume sliders, audio offset tuning, Reduced Motion toggle, and **Assist & Difficulty** controls.
- **Floating Neon Background Lyrics (v1.9.3):** Synced lyric lines gently drift and glow behind the arena in 4 open quadrants + a soft bass-reactive upper whisper (never covering notes). Automatically loads sibling `.lrc` files (drag-and-drop supported!), inline `lyrics` arrays inside `.beatmap.json`, embedded MP3 **ID3v2 `SYLT` / `USLT`** tags (full UTF-8/Vietnamese support), and built-in synced lyrics for *Neon Drive*. Toggle anytime in **Settings → Floating Background Lyrics**.
- **Instant Launch & Desktop Shortcut (v1.9.0):** Disabled the default Godot boot splash screen so the game opens straight into its neon `#05060D` background. Launching `NeonPulse4x4.exe` automatically creates a **Neon Pulse 4×4** shortcut (with custom icon `NeonPulse4x4.ico`) on your Windows Desktop once on first run — plus a `Create-Desktop-Shortcut.bat` helper in the zip and a **CREATE DESKTOP SHORTCUT** button in Settings to recreate it anytime.
- **Native Windows File Picker (v1.8.0):** Clicking **`LOAD .MP3`** opens the standard Windows File Explorer dialog (starting in your `Music` folder) with multi-file `.mp3` selection enabled.
- **Pause-Only Retry & Reliable Local Records (v1.7.0):** Retry (button and `R` hotkey) is restricted strictly to the **Pause** screen so you cannot accidentally restart mid-song or from Results. Local records (`user://scores.json`) now normalize MP3 track keys by filename, save every run with score > 0 (including failed runs with rank `F`), refresh immediately on difficulty change, and show a `★ NEW RECORD!` or `✓ RECORD SAVED` badge on Results.
- **Persistent Saved Song Library (v1.6.0):** Every `.mp3` you load or drag-and-drop (plus any sibling `.beatmap.json` files) is automatically copied into `user://songs/` so it **stays in Song Select across restarts**, remembers your custom BPM override, and can be deleted cleanly anytime with the `✕` button.
- **Instant Song Preview (v1.5.0):** Clicking a track in Song Select (or loading/dropping a custom `.mp3`) immediately plays a looping chorus/drop preview with smooth fade-in/out and live beat-synced menu pulsing.
- **HDR Bright Notes & Clean Core (v1.4.0):** Boosted neon HDR note glow across Shooter (tap/double/hold) and Dual Shield bars, kept the center shoot block clear of flames (streak fire stays on screen edges, bottom glow, embers, and HUD badges), added a dedicated **Note Vol** slider in Settings, and added focus-out auto-pause with a **3–2–1 countdown** on Continue/Resume.
- **Neon Fire Streak VFX (v1.3.0):** Multi-tier combo flames along the bottom/side edges, note shatters, and combo HUD as your streak climbs (**10+** `ON FIRE` gold, **25+** `BLAZING` flame orange with rising ambient embers, **50+** `OVERDRIVE` pink/cyan plasma) — works in both 4×4 Shooter and Dual Shield, with Reduced Motion support.
- **Built-in Audio-Synced MP3 Charting (v1.2.0):** Drop any `.mp3` into the game (or `songs/` folder) and `AudioAnalyzer` automatically decodes it in pure GDScript to detect BPM, beat phase, energy sections, onsets, sustained holds, and 4-band frequency lanes — no Python or `ffmpeg` required!
- **Melodic Rhythm Lock (*Neon Drive*):** Demo synthwave audio and beatmap are locked 1:1 to section downbeats (`DROP 1 @ 18.75s`, `DROP 2 @ 30.0s`), audible lead melody hooks, drop crashes (`2×` doubles on Normal/Hard), and sustained pad holds.
- **Accessibility & Difficulty Balance (v1.1.0):**
  - Defaults to **Easy** (slower approach speed `2.8s`, wider spacing, tap + hold notes only — no `2×` doubles on Easy).
  - Difficulty-scaled miss HP drain (`-4 HP` Easy, `-6 HP` Normal, `-8 HP` Hard) with faster healing (`+3 HP` every 5 hits).
  - **`100ms` post-hit grace window** so accidental double-taps right after hitting a note do not count as misses.
  - Wider timing windows for **Dual Shield** (`130ms` late-block grace, no simultaneous two-direction bars on Easy), **Double notes** (`320ms` sync window), and **Hold notes** (`65%` completion threshold).
  - **Song Select & Settings Mods:** **No-Fail** (never game over), **No Empty Miss / Relax** (forgive empty shots), and **Speed (`0.75× / 1.0× / 1.25×`)**.
  - **Visual Readability:** Bound lane key badges drawn directly on approaching notes and brighter 3-wave telegraphs showing direction + aim key.
- **Persistent storage:** Settings save to `user://settings.cfg` and local top-5 personal bests save to `user://scores.json`.
- **Automatic MP3 discovery:** Drop `.mp3` files into `songs/` to have them appear automatically in Song Select.

## Requirements
- **Godot 4.8+** (`Forward Plus` renderer, `1280×720` base viewport with `canvas_items` / `expand` scaling)
- *(Optional, for charting custom songs)* **Python 3.10+** with `numpy`, plus `ffmpeg` (or `librosa`) for MP3 decoding

## Quick Start
1. Clone or download this repository.
2. Open `project.godot` in **Godot 4.8**.
3. Press **F5** to launch **Neon Pulse 4×4** and play **Neon Drive**.

## Charting Custom MP3s
See [AGENT_GAMEPLAY_GUIDE.md](AGENT_GAMEPLAY_GUIDE.md) and [songs/README.md](songs/README.md) for full details.

```bash
# Generate easy, normal, and hard beatmaps for a custom MP3
python tools/generate_beatmap.py songs/my_track.mp3 --all

# Validate a beatmap against all playability invariants (tap / double / hold)
python tools/validate_beatmap.py songs/my_track_normal.beatmap.json

# Generate a demo chart without an audio file
python tools/generate_beatmap.py --demo-out beatmaps/demo_normal.beatmap.json --difficulty normal
```

## Project Layout
- `scenes/main.tscn` — Entry scene
- `scripts/` — Core game loop, arena renderer, beatmap loader/adapter, synthwave audio engine, osu!-inspired HUD, theme, widgets, and score store
- `beatmaps/` — Built-in validated demo chart (`demo_normal.beatmap.json`)
- `songs/` — Drop-in folder for custom `.mp3` tracks and sibling `.beatmap.json` charts
- `tools/` — `generate_beatmap.py` and `validate_beatmap.py`
- `design/ux/` — UI and interaction specifications (`osu-ui.md`, `interaction-patterns.md`)
- `tests/` — Headless smoke and multi-resolution UI layout audit tests

## Running Automated Tests
```powershell
$godot = "path\to\Godot_v4.8-stable_win64_console.exe"
& $godot --headless --path . --script res://tests/test_smoke.gd
& $godot --headless --path . --script res://tests/test_ui_layout.gd
```
