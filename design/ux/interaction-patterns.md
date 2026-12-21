# Neon Pulse 4×4 — UI Interaction Pattern Library

New osu!-inspired reusable UI patterns introduced during `/team-ui` implementation.

| Pattern Name | Implementation | Used In | Rules & Accessibility |
| :--- | :--- | :--- | :--- |
| `BeatPulsingEmblem` | `OsuWidgets.BeatEmblemButton` | Main Menu, Song Select (`PLAY`) | Circular custom `_draw()` concentric rings + orbital ticks pulsing with `bass_energy`. Scales ring radius internally so bounding rect never overflows. Respects `reduced_motion`. |
| `ExpandableCarouselCard` | `NeonHUD` (`_rebuild_carousel`) | Song Select | `MarginContainer` wrapper inside `ScrollContainer`. Active card swaps `margin_left` (`26 → 4`) and reveals nested `EASY`/`NORMAL`/`HARD` difficulty tabs strictly inside scroll bounds. |
| `RadialProgressRing` | `OsuWidgets.RadialProgressRing` | Gameplay HUD | `44×44` custom `_draw()` clockwise arc (`-PI/2` start). Redraws only when delta `>= 0.002`. |
| `LiveKeyOverlay` | `OsuWidgets.LiveKeyOverlay` | Gameplay HUD | Right-edge real-time press visualizer with run hit counts. Supports `4×4 SHOOTER` (`K1–K4` tiles) and `DUAL SHIELD` (`BLUE [B]` / `RED [R]` 4-way arrow badges). |
| `SlideOutFocusTrapDrawer` | `NeonHUD` (`push_screen` / `pop_screen`) | Settings Drawer | Left-anchored `480px` full-height scrollable drawer. Disables focus & mouse recursively on underlying screen; restores exact `prev_focus` on close. |
| `InlineKeyRebindRow` | `NeonHUD` (`_start_listening` / `_input`) | Settings Drawer | Single-click capture button; `Esc` cancels active capture before closing drawer; duplicate keys auto-swap within the same mode domain. |
| `GlyphPairedJudgementCard` | `NeonHUD` (`_build_results_panel`) | Results Screen | Pairs unique geometric glyph (`★` / `◆` / `●` / `✕`), text label, semantic color, and tabular count so state is never conveyed by color alone. |
