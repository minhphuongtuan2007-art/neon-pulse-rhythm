# Neon Pulse 4×4 — osu!-Inspired UI Suite (UX Spec)

> **Target Engine:** Godot 4.8 (`1280×720` base, `stretch/mode = canvas_items`, `stretch/aspect = expand`, HDR 2D)
> **Audit Viewports:** `1280×720` (16:9), `1600×720` (20:9), `1280×960` (4:3)
> **Assumed Accessibility Tier:** **Standard** *(declared explicitly; `design/accessibility-requirements.md` is absent)*
> **Pattern Library:** [interaction-patterns.md](./interaction-patterns.md)

## 1. Screen Flow & Stack

```text
Main Menu ──► Song Select Carousel ──► Gameplay HUD ──► Results Ranking
    │                  │                    │                  │
    ├── Load .MP3      ├── Load .MP3        └── Pause Overlay ─┴──► Song Select / Retry
    └── Settings Drawer (Modal Focus Trap, restores exact previous focus on close)
```

- **Mutually Exclusive Base Screens:** Main Menu, Song Select, Gameplay HUD, Results.
- **Modal Overlays:** Pause Overlay (`focus_behavior_recursive` traps underlying screen), Settings Drawer (`480px` left-anchored scrollable drawer, focus trapped, `Esc` cancels key capture first before closing).

## 2. Palette Tokens (osu! × Neon Futuristic)

| Token | Hex | Usage |
| :--- | :--- | :--- |
| `bg_void` | `#0A0D1A` | Screen backdrop / outer canvas |
| `bg_surface` | `#11162B` | Cards, drawer body, banners |
| `bg_elevated` | `#1A2140` | Hover state, active tabs, stat wells |
| `accent_pink` | `#FF66AA` | osu! signature accent, active carousel card, PLAY emblem, HARD diff |
| `accent_cyan` | `#00F0FF` | Shooter mode, PERFECT judgement, healthy HP, focus ring |
| `accent_amber` | `#FFD60A` | Combo multiplier, NEW RECORD, HIT judgement, SS rank |
| `accent_violet` | `#B026FF` | Settings accent, B rank |
| `accent_emerald` | `#00F5A0` | EASY diff, GREAT judgement, STAGE CLEAR |
| `accent_danger` | `#FF2E63` | Dual Shield Red bar, MISS, LOW HP (`<=25%`), STAGE FAILED |
| `text_primary` | `#F5F7FF` | Titles, score, combo, CTAs (`16.4:1` vs `#11162B`) |
| `text_secondary` | `#A7B4D6` | Metadata, subtitles (`8.5:1`) |

## 3. Five Screens

1. **Main Menu:** `44px` top ticker (`Now Playing` + live clock/FPS + Mute/Settings), central `260×260` beat-pulsing circular **NEON PULSE Emblem** docked beside angled neon pill stack (`PLAY` [initial focus], `LOAD .MP3`, `SETTINGS`, `QUIT`), bottom hint bar.
2. **Song Select Carousel:** Left column (`44%`) holds Beatmap Info Banner (`4×4 SHOOTER` / `DUAL SHIELD` mode toggle, BPM `-`/`+`/`TAP`, `LEN`/`NOTES`/`NPS`/`STARS ★`) + **Local Personal Bests** (`user://scores.json`, top 5). Right column (`56%`) holds scrollable expandable track cards (selected card pops left inside scroll bounds and reveals `★ EASY` / `★★ NORMAL` / `★★★ HARD`). Footer `64px` bar (`BACK`, `MODE`, `LOAD .MP3`, `SETTINGS`) + bottom-right circular `▶ PLAY` emblem.
3. **Gameplay HUD:** Zero central arena occlusion. Top-left HP bar (`%` + `⚠ LOW!` badge at `<=25%`), Top-right zero-padded Score + Accuracy + Rank + `44×44` **Radial Progress Ring** + fading Sync Offset toast, Bottom-left bold `42x` Combo + multiplier pop, Right-center **Live Key Overlay** (`K1–K4` hit counters in Shooter; `BLUE [B]` / `RED [R]` 4-way indicators in Dual Shield).
4. **Slide-Out Settings Drawer:** Left-anchored `480px` scrollable modal drawer containing Music/SFX sliders, Sync Offset (`-5` / slider / `+5`), **Reduced Motion** toggle, Mode Keybind tabs (`4×4 SHOOTER` / `DUAL SHIELD`), presets, all rebind rows, Reset Defaults, and Done.
5. **Pause & Results Ranking:** Centered Pause card (`CONTINUE`, `RETRY`, `SETTINGS`, `SONG SELECT`). Results screen with top outcome banner (`✓ STAGE CLEAR` / `✕ STAGE FAILED`), left Score + `★ NEW RECORD!` + 2×2 glyph-paired judgement cards (`★ 300 PERFECT`, `◆ 250 GREAT`, `● 200 HIT`, `✕ MISS`) + Max Combo (`FC` badge) & Accuracy, right `260×260` circular Rank Emblem (`SS`/`S`/`A`/`B`/`C`/`D`/`F`), bottom `SONG SELECT` / `RETRY` bar.

## 4. Data Contracts

- `GameController` signals: `score_changed(score, combo, mult, accuracy, rank)`, `hp_changed(hp, max_hp)`, `offset_changed(offset_ms)`, `progress_changed(elapsed, total)`.
- `user://scores.json`: `{ "<track_id>|<mode>|<diff>": [ { "score": int, "accuracy": float, "max_combo": int, "rank": String, "timestamp": int } ] }` (top 5 sorted desc by `score`, tie-break `accuracy`).
