# Napkin Runbook

## Curation Rules
- Re-prioritize on every read.
- Keep recurring, high-value notes only.
- Max 10 items per category.
- Each item includes date + "Do instead".

## Execution & Validation (Highest Priority)
1. **[2026-12-07] New `class_name` scripts are unknown to headless scripts until cached by the editor**
   Do instead: Run `"D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe" --headless --editor --quit --path <repo>` before running headless test scripts when adding new `class_name` declarations (`--import` alone may skip `global_script_class_cache.cfg`).
2. **[2026-11-11] Windows GUI Godot binary does not stream stdout to PowerShell directly**
   Do instead: Pass `--log-file <path>` or `--verbose 2>&1` to `D:\SteamLibrary\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe` and inspect the output.

## Shell & Command Reliability

## Domain Behavior Guardrails
1. **[2026-12-08] Godot 4 `Button.expand_icon = true` collapses icons to 0px on shrink-to-fit text buttons**
   Do instead: Leave `expand_icon = false` and set `theme_override_constants/icon_max_width` on text+icon Buttons so `get_minimum_size()` reserves icon width; reserve `expand_icon = true` for icon-only Buttons with explicit `custom_minimum_size`.
2. **[2026-11-11] `Tween.kill()` in Godot 4 does not emit `Tween.finished`**
   Do instead: Emit `_active_tween.finished.emit()` before `_active_tween.kill()` (and track a session ID on async UI actions) so coroutines awaiting `_active_tween.finished` never hang on Reset/Stop.
2. **[2026-11-11] `BoxMesh` in Godot 4 uses a 3x2 UV atlas across all 6 faces, not 0..1 per face**
   Do instead: Compute per-face edge borders in spatial shaders using local `VERTEX` and `NORMAL` (`0.5 - max(abs(face_uv.x), abs(face_uv.y))`) with `fwidth` anti-aliasing instead of `UV`.
2. **[2026-11-11] 2.5D grid coordinates vs 3D world coordinates**
   Do instead: Keep interactive blocks on `Z = 0`, background wall on `Z = -1`, and map `Vector2i(x, y)` 1:1 to `Vector3(x, y, z)` with `+Y` pointing up.

## User Directives
1. **[2026-11-11] Keep PoC visuals minimalist (Whitebox/Low-poly) and UI as a retractable floating window**
   Do instead: Use solid-colored bordered cubes, a simple directional Miner model, and a collapsible floating code panel with Run and Reset buttons.
2. **[2026-12-04] Always prefer native Godot 4.7 solutions using nodes, scenes, and Resources**
   Do instead: Opt for native Godot 4.7 features and architecture (built-in nodes, `.tscn` scenes, and custom `.tres` `Resource`s) whenever possible rather than code-only abstractions or reinventing engine functionality.
3. **[2026-12-04] Always program in English**
   Do instead: Write all code—identifiers, class/node/file names, comments, docstrings, and debug logs—in English (reserve Portuguese only for player-facing UI text where applicable).
