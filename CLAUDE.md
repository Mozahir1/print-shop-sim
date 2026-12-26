# Print Shop Sim: brief for Claude

A chill, mechanics-first pixel-art game about running a small print and ship shop, built in **Godot 4.8
(GDScript)** in `godot/`. Mac and Windows first, mobile later (touch already works). The owner works at a real print
shop, so the jobs come from the real job. (An earlier TypeScript prototype is only in the git history;
its rules aren't current.)

## What the game is (the owner's direction)

- **You own the shop.** Customers walk in; you walk the top-down shop and do their jobs by hand. What you sell buys
  machines, equipment, employees and decorations; experience levels you up for skills. Corporate (it's a franchise) is
  the boss: miss sales goals or let people down and you get strikes. Three and you really lose the shop.
- **It starts easy and gets busier.** Days are short (about 1.5 to 3 minutes). Kinds of jobs start one at a time and
  some need a machine you have to buy. Difficulty comes from volume, never from harder mini-games: someone who never
  buys anything should lose the shop in about two weeks, someone who keeps up should last (`tests/balance.gd`).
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
- **Pixel art** per `ART_DIRECTION.md`: 3/4 top-down, plum outlines, a 34-color palette.

## How it's built (`godot/`)

| Path | What |
|---|---|
| `sim/` | Plain GDScript, no nodes (runs headless): `config.gd` (`Cfg`: all tuning, prices, the day plan, the machine, equipment, staff and skill catalogs), `sim.gd` (one day: customers, the flow director, counter choices, workflows and the task API, machines, the truck, bad luck, quality and tips, heat, notes), `game.gd` (days, carry-over, cash, XP, levels, buying, perks, saves to `user://save.json`), `orders.gd`, `lines.gd`, `rng.gd`, `bot.gd` |
| `data/*.json` | All text: tagged lines picked by situation (`Lines.pick_line`), plus `workflows.json` step definitions |
| `view/` | `main.gd` (controller, clock pacing, top bar, sticky-note rail, dialogue box, between-day screens incl. "Buy and hire"), `world.gd` (the shop in sprites, depth-sorted; walking on `AStarGrid2D`; people with walk cycles; machine status on the machines), `station_panel.gd` (each station's panel; `_game_for()` picks a step's mini-game, `_mount()` pixelates it), `corporate_meter.gd` (heat and strikes in the top bar), `art.gd` (sprites, pixel UI styles), `minigames/` |
| `art/`, `tools/` | Sprites drawn in code by `tools/make_art.gd`; hand-drawn PNGs replace them by name. `tools/contact_sheet.gd` puts them all on one image |
| `tests/` | `run_tests.gd` (sim + progression, `-- --batch N` balance), `minigames_test.gd`, `panel_test.gd`, `computer_test.gd` (presses the computer's real buttons), `title_test.gd` (the menu), `world_test.gd` (solid furniture, routes, customizing), `extras_test.gd` (special days, regulars, streaks, stars, the buyout, sounds, pause), `ui_smoke.gd` (a first day and a busy one through the real scene), `balance.gd` (the difficulty curve, `-- [days] [seeds]`), `shots.gd` and `peek.gd` (screenshots; need a window) |

Key ideas:
- **One way to act:** `Sim.next_please()`, `can_start(req)`, `start_task(req)`, `go_home()`, for the player, bots
  and tests alike. The view only gathers what you did (a form, a picked bag, `quality` from a mini-game) into `req`.
- **Mini-games** (`view/minigames/`, base `MiniGame`): `DragSeq`, `CutLine`, `TimingBar`, `HoldRelease`, `RollUp`,
  `Shutter`, `Shredder`, `Peel` (stickers), `WindCoil` (booklets). Each returns `{quality: 0..1, ...}`. The sim averages an order's qualities at hand-over:
  0.9+ tips, under 0.45 is sloppy (`Sim._judge`, `Cfg.QUALITY`).
- **Progression:** `Game.perks()` merges what your equipment and skills do into one dictionary, passed to the sim
  (`sim.perks`: printer speed, work speed, patience, tips, no card-reader failures) and read by the view (mini-game
  zones, the cutter rail, auto-filled forms, walk speed). New upgrade = an entry in `Cfg.EQUIPMENT`/`SKILLS` plus
  reading its perk where it applies. All sales are yours.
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
  there; between days it's on "Buy and hire"). `PersonArt` draws people at runtime; `World.dress(game)` puts the
  look on. Your own look is free. The shop's colors and decorations cost cash once (`Looks.STYLE_COST`,
  `DECOR`) and only change how things look: tapping one tries it on, "Buy it" keeps it. A new shop starts plain.
- **The shop fits one screen, zoomed:** `World` draws in shop units at `ZOOM` 1.5, so 3 screen pixels per art pixel.
  Words go through `World._text()` (sharp at any zoom); mouse positions need `get_local_mouse_position()`. Machines you
  don't own are a taped outline: not drawn, not solid, no station (`MACHINE_AT`, `has_station()`).
- **Everything on the floor is solid**, for you and for customers (they walk `_route()`s on the same grid). New
  furniture goes through `World._solids()`; new spots need to leave a way past (`world_test.gd` fills every spot and
  checks all routes).
- **The title screen** (`view/title.gd`) draws its own street scene and holds the menu; `main._show_title()` makes it.
  `view/settings.gd` keeps what isn't part of a save (full screen).
- **Tests never touch the player's save:** anything run with `--script` uses a temporary file
  (`Game.save_path()`). Keep it that way: an earlier smoke test used to overwrite the real one.
- **Store reviews:** some customers leave one as they go (`Sim._maybe_review`, `Cfg.REVIEWS`, text in
  `data/reviews.json`); stars follow how the visit went. Past ones are in `Game.reviews`. The last
  15 are your word of mouth (`Game.word_of_mouth()`, `Cfg.WORD_OF_MOUTH`): a good rating brings more people and better
  tips, a bad one keeps some away.
- **No two days the same:** `Cfg.SPECIALS` (rain, travel season, the big game...) change who comes, how many and how
  patient they are. `Game._pick_special()` picks tomorrow's when a day ends, so the report can say it; never for a job
  you can't do yet. On a quiet day corporate's goal is smaller (`Cfg.goal_for()`).
- **Regulars** (`data/regulars.json`, `Cfg.REGULARS`): nine people with their own look, usual job and story. A good visit
  is a heart; five hearts make a friend (more patient, always tips) who brings a present. A bad visit costs nothing.
- **Streaks and stars:** great jobs in a row make tips bigger (`Cfg.STREAK`); sloppy work or a walkout ends it, just good
  keeps it. A day earns up to three stars (`Sim.day_stars()`), each worth a little XP.
- **The goal of the game:** buy the shop from corporate (`Cfg.BUYOUT`, `Game.buy_shop()`). That's the ending; after it
  `independent` turns off heat, strikes and corporate's mail, and you can keep playing. The bot gets there around day 30.
- **Sound:** made in code by `tools/make_sounds.gd` into `sounds/`; `Sfx.play(name)` and `Sfx.music()` (`view/sfx.gd`).
  Replace a WAV by name to change one. Silent in tests; `Sfx.heard` lists what would have played.
- **Cards over the shop** (day start, report, pause menu, both endings) are in `view/between.gd`; `main.gd` decides when.
  Esc or Menu pauses everything, and so does switching to another window. Quitting there restarts the day.
- **Deterministic:** seeded streams per system, keyed rolls for reactions. Money is integer cents everywhere
  (catalog prices too).
- **Time is ticks:** a day is `Cfg.DAY_LENGTH` (150) ticks, shown as 9 AM to 5 PM. Anything the player reads in minutes
  goes through `Cfg.shown_minutes()` or `Lines.clock()`.
- **The day plan** (`Cfg.DAYS`, then `GROWTH` up to `LIMIT`): customers, how many at once, patience and corporate's
  sales goal. `Cfg.STARTS` is the day each job begins, `Cfg.NEEDS` the machine it takes (`Cfg.MACHINE_SHOP`). Without
  the machine they leave and corporate hears. After changing any of it, run `balance.gd`.
- **Employees** (`Cfg.STAFF`, `Sim.run_staff()`): hired once, trained twice, no wages. Each covers some task types and
  picks up that work by itself; `can_start()` says who's on something. Events they cause carry `by`. The view walks
  them around (`World._move_staff()`).
- **Corporate** (`Cfg.HEAT`): heat 0 to 100 through the day. 60 at closing is a strike, 95 is two, three good days in a
  row clear one, three strikes end the game and delete the save (`Game.end_day()`).
- **Old saves** load through `Game._from_v1()`. Bump `Game.VERSION` and add a step like it when a save's shape changes.

## Commands (from `godot/`, `G=/Applications/Godot.app/Contents/MacOS/Godot`)

- Play: `$G --path .` (or open `project.godot` in the editor, F5)
- Tests: `$G --headless --script res://tests/run_tests.gd`, then `minigames_test.gd`, `panel_test.gd`, `computer_test.gd`, `title_test.gd`,
  `world_test.gd`, `extras_test.gd`,
  `ui_smoke.gd` the same way
- Screenshots: `$G --path . --script res://tests/shots.gd` (jobs), `shots_days.gd` (hiring, buying, a busy day, losing), `shots_computer.gd` (every
  computer screen, all to `playtest/godot-v9/`);
  `$G --path . --script res://tests/peek.gd -- out.png [shop]`
- Sounds: `$G --headless --script res://tools/make_sounds.gd && $G --headless --import`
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
- Not done yet: a pixel font (needs a font file the owner picks), mobile layout.
