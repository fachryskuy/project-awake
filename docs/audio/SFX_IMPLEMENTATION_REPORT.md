# PROJECT AWAKE — PHASE 2: SFX IMPLEMENTATION REPORT

**Date:** 2026-12-06  
**Godot Version:** 4.7.2.stable  
**Sound Design Direction:** Stylized Game Audio (CC0 Mixed Source: Kenney + Freesound)

---

## 1. Audio Architecture Summary

- **Audio Bus Layout (`default_bus_layout.tres`):**
  - `Master` (0.0 dB)
  - `Music` (0.0 dB -> `Master`) — Existing `MainMenuBGM.mp3` (`Scene/main_menu.tscn`) and `Ingame Music.mp3` (`Scene/main.tscn`) routed here without modifying their tracks or volumes.
  - `SFX` (0.0 dB -> `Master`) — All gameplay sound effects.
  - `UI` (-2.0 dB -> `Master`) — All menu and interface sound effects.
- **Centralized Autoload (`Script/AudioManager.gd`, registered in `project.godot`):**
  - Runs with `PROCESS_MODE_ALWAYS` so UI, Game Over, and Eating Screen audio continue cleanly when `get_tree().paused == true`.
  - Preloads all **34 mastered SFX files** mapped across **28 event keys**.
  - Uses a **16-player polyphony pool** plus **5 dedicated single-voice channels** (`breath`, `warning_oxygen`, `warning_hp`, `warning_eye`, `game_over`) to guarantee breathing sounds never overlap messily and Game Over never double-triggers.
  - Exposes `stop_gameplay_sfx()` for clean cleanup on pause, scene transition, Game Over, and Eating Screen entry/exit.
  - Exposes `set_bus_volume_linear()` / `get_bus_volume_linear()` for future Options menu volume sliders.

---

## 2. Audio Mixing Hierarchy & Cooldown Configuration

| Priority Tier | Events | Bus | Base Volume | Pitch Variation | Cooldown |
|---|---|---|---|---|---|
| 1. Critical Survival | `oxygen_depleted`, `oxygen_critical`, `damage_hit`, `critical_hp`, `breath_miss_gasp`, `game_over` | `SFX` | `-2.5` to `-3.5 dB` | None on warnings/Game Over; `0.94–1.04x` on `damage_hit` | `280–3500 ms` |
| 2. Key Interactions | `breath_inhale`, `breath_exhale`, `breath_heavy`, `type_request_success`, `type_request_fail`, `food_crumb_break`, `food_swallow` | `SFX` | `-5.5` to `-7.5 dB` | `0.94–1.06x` on organic breath/food; none on chimes | `200–650 ms` (`350 ms` on swallow) |
| 3. Normal Gameplay | `breath_hit_confirm`, `type_key`, `type_mistake`, `type_request_appear`, `food_pickup`, `food_chew` | `SFX` | `-7.0` to `-10.5 dB` | `0.91–1.11x` on chew/key/pickup | `35–250 ms` |
| 4. UI Feedback | `ui_new_game`, `ui_continue`, `ui_confirm`, `ui_click`, `ui_cancel`, `ui_hover` | `UI` | `-4.0` to `-6.0 dB` (`-14.0 dB` hover) | Minimal/none | `50–400 ms` |
| 5. Secondary / Subtle | `eye_blink`, `eye_dryness_critical` | `SFX` | `-10.0` to `-12.0 dB` | `1.06x` open / `0.92x` close on blink; none on dryness | `150 ms` / `2800 ms` |

---

## 3. Implemented Gameplay & UI Hooks

- **Breathing (`Script/main.gd`, `breathing_system/breathing_system.gd`):**
  - `BreathTargetSystem.target_hit` → `play_breath_hit(hp <= 35%)` (`breath_inhale` or `breath_heavy` + subtle `breath_hit_confirm`).
  - `BreathTargetSystem.target_missed` → `breath_miss_gasp` + `damage_hit`.
  - `BreathingSystem` (hold-to-inhale) → state-transition `breath_inhale`/`breath_heavy` on hold start, `breath_exhale` on release.
- **Oxygen (`breathing_system/breathing_system.gd`):**
  - Crossing `<= 25%` → `oxygen_critical`; recovering `>= 35%` → `oxygen_recovery`; reaching `0%` → `oxygen_depleted`.
- **Health (`Script/main.gd`):**
  - Burst damage on missed breath → `damage_hit` (continuous DOT ticks do NOT spam `damage_hit`).
  - Crossing `<= 25%` HP → `critical_hp` (state-transition guarded).
  - `GameManager.State.GAME_OVER` (non-victory) → stops gameplay SFX, stops `InGameMusic`, plays `game_over` once (`_game_over_sfx_played` guard).
- **Typing (`typing_system/typing_system.gd`, `Script/main.gd`):**
  - Correct keystroke → `type_key` (2-key variation + pitch jitter + 35 ms cooldown).
  - Wrong keystroke → `type_mistake`.
  - `dialogue_started` → `type_request_appear`; `dialogue_succeeded` → `type_request_success`; `dialogue_failed` → `type_request_fail`.
- **Eyes (`Script/main.gd`):**
  - `LeftEye` / `RightEye` `eye_open_state_changed` → `eye_blink` (NEVER on mouse motion).
  - Crossing `HealthSystem.is_eye_critical()` (`>= 80%` dryness) → `eye_dryness_critical`.
- **Eating (`eating_system/eating_food.gd`, `eating_world.gd`, `eating_screen.gd`):**
  - `EatingFood.start_drag()` → `food_pickup`.
  - `EatingFood.chew()` → `food_chew` (2 variations) while `hp > 0`, `food_crumb_break` when `hp <= 0`.
  - `EatingWorld._on_swallowed()` → `food_swallow` (350 ms cooldown prevents crumb-burst spam).
  - `EatingScreen` return/ESC → `ui_cancel` + `stop_gameplay_sfx()` on return.
- **UI & Menus (`Script/main_menu.gd`, `Script/difficulty_select.gd`, `Script/main.gd`):**
  - Consistent hover (`ui_hover`), click (`ui_click`), confirm (`ui_confirm`), cancel/back (`ui_cancel`), New Game (`ui_new_game`), and Continue (`ui_continue`).

---

## 4. Assets Not Implemented / Deferred Notes

- **CC-BY 4.0 Alternative Candidates (`Koops` `Apple_Crunch_18.wav`, `UncleSigmund` `breathing.wav`):** Not imported because their CC0 Preferred counterparts (`AKkingStudio`, `beerre`) were successfully downloaded, mastered, and imported with zero attribution burden.
- **Pre-existing Unrelated Test Issue (Out of Scope):** Existing `tests/gameplay_smoke_test.gd`, `tests/save_system_test.gd`, and `tests/difficulty_director_test.gd` reference previously deleted files (`typing_system/RequestScheduler.tscn` and `FoodRequests`). Per Phase 2 scope restrictions, those pre-existing test scripts were not modified.

---

## 5. Validation Results

- **Godot 4.7.2 Headless Reimport:** 34/34 new SFX assets imported cleanly with zero import errors.
- **Automated `tests/audio_sfx_test.gd`:** Verified bus layout, all 28 SFX event keys loading/playing, cooldown spam protection, `stop_gameplay_sfx()`, and `Music` bus routing on `main_menu.tscn` and `main.tscn`.
- **Manual Interactive Listening (Not Automated):** Headless Godot cannot evaluate perceptual loudness balance on human ears; a quick interactive playtest in the Godot editor is recommended to fine-tune relative dB offsets in `AudioManager.SFX_CONFIG` if desired.
