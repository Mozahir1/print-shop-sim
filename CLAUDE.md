# Print Shop Sim: brief for Claude

A chill, mechanics-first pixel-art game about running a small print and ship shop, built in **Godot 4.8
(GDScript)** in `godot/`. Mac and Windows first, mobile later (touch already works). The owner works at a real print
shop, so the jobs come from the real job. Written 2026-12-19; anything older lives in `legacy/` (an earlier
TypeScript prototype and its docs, due for deletion: don't build on them, and don't treat their rules as current).

## What the game is (the owner's direction)

- **You own the shop.** Customers walk in; you walk the top-down shop and do their jobs by hand. Each day's profit
  buys better equipment; experience levels you up for skills. Corporate (it's a franchise) is the boss: three strikes
  and they pull your franchise. That's light structure, not the point.
- **The mechanics are the game.** Every job is a small, tactile, slightly silly action with good feedback (drag the
  cutter along the line, time the grommets, let go of the heat press in the green, feed the shredder). New content
  means new actions. Not "click, hold or drag" a button.
- **Turn your brain off.** Easy to do okay, a little care to do great; never hard. A bad result still finishes the
  job, perfect earns a tip. When something feels hard, make it easier (grommets were too hard once). Stapling is
  where the owner likes it. Difficulty knobs: `Cfg.MINIGAMES`.
- **Checkout isn't gameplay.** At the counter with their order it runs by itself in about 2 seconds
  (`Sim.CHECKOUT`, started by `main._auto_checkout()`): no clicking, no swiping cards, no cash, no typing totals.
  Mini-games are for making things, not for paperwork.
- **No math, no busywork.** Progression skills can remove friction
  (orders and labels that fill themselves in).
- **Pictures, not menus.** Choices are icon tiles (`Computer.tiles()`), never drop-downs.
- **Always one obvious thing to do.** The next station glows with an arrow and a few words.
- **One visit per area.** A job's steps in the same place happen back to back; no walking back and forth. Shipping
  is: talk and charge at the counter (they leave), then pack, tape, weigh, label and bin at the bench. Only go back
  to the counter when you have to hand something over (pickups, packages, passport photos).
- **Pixel art** per `ART_DIRECTION.md`: 2x pixels, 3/4 top-down, plum outlines, a 34-color palette.

## How it's built (`godot/`)

| Path | What |
|---|---|
| `sim/` | Plain GDScript, no nodes (runs headless): `config.gd` (`Cfg`: all tuning, prices, the equipment and skill catalogs), `sim.gd` (one day: customers, the flow director, counter choices, workflows and the task API, machines, the truck, bad luck, quality and tips, heat, notes), `game.gd` (days, carry-over, cash, XP, levels, buying, perks, saves to `user://save.json`), `orders.gd`, `lines.gd`, `rng.gd`, `bot.gd` |
| `data/*.json` | All text: tagged lines picked by situation (`Lines.pick_line`), plus `workflows.json` step definitions |
| `view/` | `main.gd` (controller, clock pacing, top bar, sticky-note rail, dialogue box, between-day screens incl. "Shop and skills"), `world.gd` (the shop in sprites, depth-sorted; walking on `AStarGrid2D`; people with walk cycles; machine status on the machines), `station_panel.gd` (each station's panel; `_game_for()` picks a step's mini-game, `_mount()` pixelates it), `art.gd` (sprites, pixel UI styles), `minigames/` |
| `art/`, `tools/` | Sprites drawn in code by `tools/make_art.gd`; hand-drawn PNGs replace them by name. `tools/contact_sheet.gd` puts them all on one image |
| `tests/` | `run_tests.gd` (sim + progression, `-- --batch N` balance), `minigames_test.gd`, `panel_test.gd`, `computer_test.gd` (presses the computer's real buttons), `title_test.gd` (the menu), `world_test.gd` (solid furniture, routes, customizing), `ui_smoke.gd` (a whole day through the real scene), `shots.gd` and `peek.gd` (screenshots; need a window) |

Key ideas:
- **One way to act:** `Sim.next_please()`, `can_start(req)`, `start_task(req)`, `go_home()`, for the player, bots
  and tests alike. The view only gathers what you did (a form, a picked bag, `quality` from a mini-game) into `req`.
- **Mini-games** (`view/minigames/`, base `MiniGame`): `DragSeq`, `CutLine`, `TimingBar`, `HoldRelease`, `RollUp`,
  `Shutter`, `Shredder`. Each returns `{quality: 0..1, ...}`. The sim averages an order's qualities at hand-over:
  0.9+ tips, under 0.45 is sloppy (`Sim._judge`, `Cfg.QUALITY`).
- **Progression:** `Game.perks()` merges what your equipment and skills do into one dictionary, passed to the sim
  (`sim.perks`: printer speed, work speed, patience, tips, no card-reader failures) and read by the view (mini-game
  zones, the cutter rail, auto-filled forms, walk speed). New upgrade = an entry in `Cfg.EQUIPMENT`/`SKILLS` plus
  reading its perk where it applies. Profit is 30% of sales (`Cfg.PROGRESSION`).
- **The computer** (`view/computer.gd`) is a desktop with four apps: Orders (the list, and the order form in icon
  tiles), Email (web orders are taken here), Web (your store reviews), Devices (card reader and router resets). Mid-order
  it opens on the app you need. `StationPanel.pc` keeps the open app and a half-filled form across rebuilds.
- **The order form never leaves you guessing.** The work is reading and tapping; the information is always there. Each
  row shows what the customer said about it, in their words (`Sim.order_words()`). Nothing starts picked, rows check
  off, and the button lists what's left. Paper comes first because it settles other rows (`Orders.ONE_SIDED`,
  `FIXED_FINISHING`): never ask for something the customer didn't mention. `run_tests.gd` checks every order kind for
  gaps, so a new kind has to say everything its form asks.
- **Making it yours:** `sim/looks.gd` lists every choice (your look, the shop's colors and name, decorations and the
  spots they go in) and fills in anything missing from old saves. `view/customize.gd` is the screen (a new shop starts
  there; between days it's on "Shop and skills"). `PersonArt` draws people at runtime; `World.dress(game)` puts the
  look on. Colors and clothes are free; decorations cost cash once and only change how things look.
- **Everything on the floor is solid**, for you and for customers (they walk `_route()`s on the same grid). New
  furniture goes through `World._solids()`; new spots need to leave a way past (`world_test.gd` fills every spot and
  checks all routes).
- **The title screen** (`view/title.gd`) draws its own street scene and holds the menu; `main._show_title()` makes it.
  `view/settings.gd` keeps what isn't part of a save (full screen).
- **Tests never touch the player's save:** anything run with `--script` uses a temporary file
  (`Game.save_path()`). Keep it that way: an earlier smoke test used to overwrite the real one.
- **Store reviews:** some customers leave one as they go (`Sim._maybe_review`, `Cfg.REVIEWS`, text in
  `data/reviews.json`); stars follow how the visit went. Past ones are in `Game.reviews`. They're only for reading so
  far: the rating doesn't change anything.
- **Deterministic:** seeded streams per system, keyed rolls for reactions. Money is integer cents everywhere
  (catalog prices too). Time is game minutes (9:00 AM to 5:00 PM is 480).

## Commands (from `godot/`, `G=/Applications/Godot.app/Contents/MacOS/Godot`)

- Play: `$G --path .` (or open `project.godot` in the editor, F5)
- Tests: `$G --headless --script res://tests/run_tests.gd`, then `minigames_test.gd`, `panel_test.gd`, `computer_test.gd`, `title_test.gd`,
  `world_test.gd`,
  `ui_smoke.gd` the same way
- Screenshots: `$G --path . --script res://tests/shots.gd` (to `playtest/godot-v3/`), `shots_computer.gd` (every
  computer screen, to `playtest/godot-v5/`);
  `$G --path . --script res://tests/peek.gd -- out.png [shop]`
- Art: `$G --headless --script res://tools/make_art.gd && $G --headless --import`
- After adding a `class_name` script, run `$G --headless --import` once.
- Export presets (macOS, Windows) are in `export_presets.cfg`; install the 4.8 export templates first.

## Gotchas hit so far

- A multi-line lambda can't be followed by more arguments in the same call: assign it to a local first.
- `:=` can't infer a type from a Dictionary value or untyped Array element: declare the type.
- The station panel rebuilds itself when the sim changes; a mini-game must survive until it reports back
  (`StationPanel._signature` holds still while `game.sent` is false). Calling `main.act()` directly skips that path,
  so `panel_test.gd` plays games through the real panel.
- A window that's covered doesn't redraw: call `RenderingServer.force_draw()` before saving a screenshot.
- The headless display is 64x64: tests that push real mouse events only mean something in a window.

## Working with the owner

- Don't commit; the owner commits. Keep summaries short.
- UI changes get screenshots (in `playtest/<version>/`).
- Player-facing text: plain and short, no em dashes, no real brand names.
- Not done yet: sound, a pixel font (needs a font file the owner picks), coworkers, mobile layout.
