# AFTERHOURS NYC: instructions for coding agents

A Godot 4.8 game in its own folder. The parent repository's AGENTS.md is about a different game
(TypeScript); do not change files outside this folder.

Read PROJECT_STATUS.md, CURRENT_TASK.md and docs/ARCHITECTURE.md first.

- Test: `tests/run_all.sh [filter]`. Screenshots: `tests/shots.sh OUT name...`; look at the result.
- `godot --headless --path . --import` after adding files or `class_name`s.
- Axes: +x east, +z south; a vehicle faces its local +z, so right is -x.
- Gameplay must run headless. Guard rendering with `Drive.visuals`.
- Do not hand-edit `data/world` or `assets`; change the generator in `tools/` and rebuild.
- A shader that writes `POSITION` must write it for every vertex.
- Ask the owner before spending money, publishing, signing, or deleting existing work.
- Never report an untested feature or estimated figure as verified. This container has no GPU.
- Update PROJECT_STATUS, KNOWN_ISSUES and CHANGELOG with the code.
