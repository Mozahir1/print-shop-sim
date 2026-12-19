# Legacy (due for deletion)

The TypeScript + Phaser prototype and the dropped Spring Boot server, kept only as a reference while the Godot
rebuild (`../godot/`) catches up. Nothing here is built or run any more. Delete this folder once the Godot version
covers everything listed under "Not ported yet" in `../CLAUDE.md`.

- `client/`: the TS prototype. `client/src/sim/` was the reference for `godot/sim/`; `client/src/data/*.json` were
  copied as-is to `godot/data/`. `client/ART_CHECKLIST.md` is the old (first-person station view) art list.
- `server/`, `docker-compose.yml`: the abandoned backend.
- `SIM_SPEC.md`, `MOBILE_SPEC.md`: finished specs from the TS era.
