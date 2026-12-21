# Custom Songs

Drop any `.mp3` file into this folder and Neon Pulse 4x4 will auto-discover it in Song Select.

To pair a song with hand-validated charts, generate sibling `.beatmap.json` files named `<song>_easy.beatmap.json`, `<song>_normal.beatmap.json`, and `<song>_hard.beatmap.json`:

```bash
python tools/generate_beatmap.py songs/my_track.mp3 --all
```

To generate a single difficulty or tweak BPM/offset:

```bash
python tools/generate_beatmap.py songs/my_track.mp3 --difficulty normal --bpm 128 --offset 0.0
```

Validate any chart against all playability invariants:

```bash
python tools/validate_beatmap.py songs/my_track_normal.beatmap.json
```

> Note: User-added `.mp3` tracks are intentionally excluded from this repository. The game ships with the procedural built-in track **Neon Drive (128 BPM)**.
