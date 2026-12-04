# Multi-Slot Save System Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans or subagent-driven-development. Steps use checkbox syntax.

**Goal:** Five independent campaign slots with reliable autosave/load, menu integration, and full gameplay restoration.

**Architecture:** A new `SaveManager` autoload owns `user://project_awake/profile.json`, five slot files, validation/migration, active-slot state, story/campaign APIs, and global profile stats. Existing gameplay nodes gain small `get_save_state()` / `restore_save_state()` methods; `Script/main.gd` composes snapshots and restores systems in dependency order. Navigation uses a new slot-selection scene between the main menu and the existing difficulty screen.

**Tech Stack:** Godot 4.7, GDScript, JSON, existing PressStart2P pixel UI.

**Spec:** User task specification (multi-slot save system, 2026-12-04).

## Global Constraints

- Exactly 5 slots; slot 1 writes never touch slots 2-5.
- Story/campaign data lives only inside a slot, never the global profile.
- New Game over an occupied slot must not write until the player starts the run.
- Game Over preserves campaign/story/statistics; dead runs are never resumed.
- Existing difficulty presets, adaptive director numbers, eye/breathing/typing balance must not change.
- Invalid saves are never silently replaced. Writes use temp + validation + backup.
- Loading always resumes in a neutral input state (no held breathing/drag input).

## File Structure

- Create `Script/SaveManager.gd`: storage, validation, migration, active slot, profile, campaign/story API.
- Create `Script/save_slot_select.gd`, `Scene/save_slot_select.tscn`: 5-slot list, load/new-game modes, overwrite confirmation.
- Create `Script/save_slot_card.gd`, `Scene/save_slot_card.tscn`: one reusable slot row.
- Create `assets/ui/New_Game_Button_{Normal,Hover,Pressed}.png` and `Load_Button_{Normal,Hover,Pressed}.png`: generated from PressStart2P with existing palette.
- Modify `project.godot`: register `SaveManager` autoload.
- Modify `Script/GameManager.gd`: pause autosave signal already covered by main; expose no duplicate slot state.
- Modify `Script/main_menu.gd`, `Scene/main_menu.tscn`: New Game / Load / Option / Quit.
- Modify `Script/difficulty_select.gd`: require pending slot, create the new campaign only on Start, back to slot selection.
- Modify `Script/main.gd`: snapshot composition, restore order, autosave triggers, run lifecycle.
- Modify `Script/HealthSystem.gd`, `Script/eye_mechanic.gd`, `breathing_system/breathing_system.gd`, `typing_system/typing_system.gd`, `typing_system/request_scheduler.gd`, `Script/DifficultyDirector.gd`: explicit save-state APIs.
- Create `tests/save_system_test.gd`; update `tests/difficulty_director_test.gd` menu flow expectations.

## Data Shape

- Profile: `profile_version`, best score/time, total runs/playtime/requests, achievements placeholder.
- Slot: `save_version`, `slot_id`, `slot_status`, `created_at`, `last_saved_at`, `campaign`, `run`, `statistics`.
- Campaign: base difficulty, story progress/flags/dialogue choices, unlocked content, completed events, checkpoint.
- Run: status, hp/oxygen/score/survival, adaptive state, gameplay state (score fraction, eyes, typing, scheduler).
- Statistics: total runs, best score/time, successful/failed requests.

## Task 1: SaveManager

- [ ] Add 5-slot path constants, default profile/slot builders, timestamp helpers.
- [ ] Add directory creation, JSON read/parse, strict required-field validation, safe defaults, version check and migration hook.
- [ ] Add atomic write: temp -> validate -> backup previous valid -> rename -> verify; preserve invalid originals as `.corrupt-*`.
- [ ] Add backup + temp recovery reads, per-slot error reporting, and no overwrite on invalid loads.
- [ ] Add active-slot APIs: create_new_game, prepare_load, prepare_retry, save_active_slot, finish_run, session lifecycle, start context.
- [ ] Add profile updates and campaign/story read/write APIs.
- [ ] Test: 5 slots, isolation, overwrite, game over, corrupt/missing/unsupported/backup/failed-write.

## Task 2: Menu + Slot Selection

- [ ] Replace Play with New Game; add Load; preserve Option/Quit and existing textures.
- [ ] Generate New Game/Load textures at matching size/colors; wire TextureButton states.
- [ ] Build slot-selection scene/card: exactly 5, empty/occupied/invalid states, metadata, load disabled for empty, new-game overwrite confirmation, cancel preserves save.
- [ ] Route New Game -> slots -> difficulty -> main; Load -> slots -> main without difficulty.
- [ ] Difficulty Start creates the campaign in the pending slot only then; Back returns to slots.
- [ ] Test UI routing and confirmation cancellation.

## Task 3: Gameplay Serialization

- [ ] Add `get_save_state`/`restore_save_state` for DifficultyDirector (all adaptive fields), eyes, typing request progress, scheduler timing, health, breathing.
- [ ] Add main snapshot/restore: base difficulty, adaptive state, HP, oxygen, score/fraction, survival, eye dryness/opening, active request, scheduler wait, safe input reset.
- [ ] Add autosave triggers: initial save, request checkpoint, pause, periodic configurable interval, menu exit, app close, game over.
- [ ] Add game-over slot finalization and retry-as-new-run in same campaign.
- [ ] Test full round trip and input safety.

## Task 4: Verification

- [ ] Run `godot --headless --path . --script res://tests/save_system_test.gd`.
- [ ] Run existing difficulty director and gameplay smoke tests.
- [ ] Inspect menu/slot UI in a real window and capture screenshots.
- [ ] Report created/modified files, flows, autosave triggers, serialization order, limitations.
