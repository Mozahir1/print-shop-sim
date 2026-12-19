# Print Shop Sim: handoff brief for Claude

Read this, then `README.md` (the full game design with every number). This file is the project's memory between
sessions.

## Where things stand (2026-12-19)

- **A relaxed, mechanics-first game about doing the hands-on jobs of a print and ship shop**: turn your brain off
  and do silly, satisfying actions (drag the cutter down a poster, slam the stapler, press a shirt, feed the
  shredder). The owner works at one in real life, so the actions come from the real job. (Changed 2026-12-19: it
  used to be a story/satire game where characters carried it; see "Game direction".)
- **The game is now Godot 4.8 (GDScript), in `godot/`.** Target: Mac and Windows first, mobile later (touch already
  works: tap to walk, tap a station to use it). It's a **top-down 2D shop you walk around** (owner's call,
  2026-12-19), with each station's hands-on part in a panel when you step up to it.
- **The TS + Phaser prototype and the old server are in `legacy/`, due for deletion.** Until then the TS
  (`legacy/client/src/sim/`) is the reference: when the design doc is unclear, the TypeScript is the answer. Don't
  build on it or port the server. `legacy/README.md` says what's there.
- **No backend.** The game runs fully offline; saves are `user://save.json`.
- The separate `print-shop-sim-mobile` repo is a PWA copy of an older client; leave it alone unless asked.

### The Godot prototype (v1, 2026-12-19)

Built: the day loop and every request kind except coworkers. Counter choices (take, rush, self-serve, turn away,
ignore, "What was that?") with keyed reactions; workflows and the one-thing-at-a-time lock with chores set aside;
the printer (queue, jams, paper out, smudges), card machine, wide-format; finishing, bagging, the pickup shelf;
shipping (box, tape or tape shut, weigh, label form, ring up, bin) and the truck; drop-offs, package pickups,
self-serve and its help; complaints; web orders through the inbox; all five kinds of bad luck; patience, mood,
walkouts, lateness, heat, complaints, surveys, delayed flags; closing, going home, the report, write-ups, endings,
saves. Hands-on parts: the order form, pick the bag, the shipping label form, box picking, and the mini-games below.

**v2 (2026-12-19): mini-games and new orders.** Every physical step is a mini-game in `view/minigames/` (base
`mini_game.gd`): `DragSeq` (load paper, clear a jam, collect, bag + name label, weigh, scan, bin, pack the box),
`CutLine` (cutter, trimming a large print, tape gun, passport photo trimmer: stay on the line), `TimingBar`
(staple, laminate, grommets, whack the copier: tap in the green, gold is perfect), `HoldRelease` (heat press: let go
in the green or it peels or scorches; also the card reader and router resets), `RollUp` (too fast creases it),
`Shutter` (passport photo: face in the oval, eyes open, up to two retakes), `Shredder` (feed bundles, overheating
jams it and costs time). Ringing up is a `DragSeq` too: tap their card on the reader (or run it through the
imprinter when the reader's down), or drop their cash in the drawer and hand back the change the register shows.
**No math at the counter** (owner, 2026-12-19): the register works out totals and change, so nothing is typed and
the old "register off at close" penalty is gone. Results come back as `req.quality` (0..1), plus `jams`. The sim keeps each order's qualities and judges them at hand-over
(`Sim._judge`, tuning in `Cfg.QUALITY`): 0.9+ tips 15% (at least $1), under 0.45 is "sloppy_work". A tape job under
0.35 counts as taped shut (the box comes back damaged). New orders: **passport_photos** (photo corner, trim, ring
up), **banner** (vinyl on the wide-format: trim, grommets, roll), **tshirt** (heat transfer on the printer, then the
heat press), **shredding** (pay first, they leave, you shred it). New stations: heat press, shredder, photo corner.
The bots play with keyed hands (quality 0.55 to 1.0).

**v3 (2026-12-19): pixel art.** `ART_DIRECTION.md` (repo root) is the style guide: 2x pixel scale, 3/4 top-down,
1px plum outlines, light from the top left, a 34-color palette. Every sprite is a PNG in `godot/art/`, drawn in code
by `godot/tools/make_art.gd` (run it, then `--import`). Hand-drawn art replaces a file by name. `view/art.gd`
(`Art`) loads sprites (null when missing, so placeholders still work) and makes the pixel UI styles (panel frame,
tinted buttons, sticky notes). `world.gd` draws tiled floors and sprites back to front by where they touch the floor
(the counter hides your legs when you stand behind it), people with 4-direction walk cycles (16 customer looks
plus you), and machine status on the machines (a JAM bubble, lights, sheets feeding out, bags and boxes on the
shelf, boxes in the bin, the truck driving in). Mini-games render in a half-resolution `SubViewport` (chunky pixels)
with their words on a sharp `MiniGame.TextLayer` on top (`StationPanel._mount`). The computer's stand point moved
to the south side of the desk (you face the screen). Not done: a pixel font (needs a font file the owner picks;
the UI uses Godot's default font with dark outlines), sound.

**What's next (priorities):** more and better actions (new orders with new mechanics, more feel and feedback in the
ones there are: sound, particles, art), tuning each mini-game by playing it. Lower priority: the TS prototype's
story side that isn't ported (coworkers, more MC lines, customer traits, the dev drawer's spawn tools, the
human-pace bot). Bot balance is close to the TS numbers except turn_away isn't fired in 15 days (TS: about day 12).

## Game direction (the owner's, 2026-12-19; don't relitigate)

- **The mechanics are the game.** It's fun because the actions are fun: tactile, a bit silly, with good visual
  feedback (the strip falls off when you cut, the staple goes in crooked when you miss, the shirt scorches). Not
  "click, hold or drag" on a button. New content means new actions, and every action should feel like doing it.
- **Easy to do okay, a little care to do great.** It is never meant to be hard. Some effort gets a decent result;
  perfect is a bonus (a tip, a happy customer). A bad result still finishes the job. When a game feels hard, make it
  easier: grommets started too hard and were eased. All difficulty knobs are in `Cfg.MINIGAMES`. Stapling is
  where the owner likes it; leave it.
- **Turn your brain off.** Low stress, never idle: always one obvious thing to do, rarely more than two or three.
  The next thing glows and says what to do in a few words. No juggling, no memorizing.
- **Story, satire and characters are flavor, not the point.** The manager, heat and write-ups, Do / Don't / Ignore,
  delayed consequences, the MC's dry lines and customer quirks stay as light structure and jokes, but they shouldn't
  grow into the focus. Coworkers aren't a priority.
- **Human playability is the bar.** Bots finishing days proves balance, not that a person enjoys it.

## Tried and rejected (don't bring back)

- Realistic hidden-information management (too stressful).
- Attitude choices (proper / minimum / rude).
- A career mode with an economy.
- ~~An overhead walking store view~~: **brought back by the owner on 2026-12-19** for the Godot rebuild (top-down,
  walk between stations). What still holds: a station must not be just a panel of buttons; the hands-on part (type
  the form, key in the total, pick the bag, hold the tape gun) is the work.
- A hand slot / inventory (replaced by tap to pick up, tap to place, with what you hold shown in the top bar).
- A "walk-up" quick-copy mode (taking an order is always full service now; self-serve is the quick option).
- **Passing work to a coworker** (a customer, entering an order, or making it). Passing everything to Corinne had no
  downside, so it wasn't a real choice. Removed completely (2026-10-09).

## How the Godot project is laid out (`godot/`)

| Path | What |
|---|---|
| `sim/` | Plain GDScript (`RefCounted`, no nodes): `config.gd` (all tuning, `Cfg`), `rng.gd` (mulberry32 + keyed rolls, bit-identical to the TS), `lines.gd` (tagged lines from `data/*.json`), `orders.gd` (prices, quotes, words), `sim.gd` (one day: customers, director, patience, quotes, heat, machines, truck, bad luck, workflows, the task API, notes), `game.gd` (days, carry-over, report, saves), `bot.gd` |
| `data/` | The TS `data/*.json`, copied as-is |
| `view/` | `main.gd` (controller: clock pacing, top bar, sticky notes rail, toasts, dialogue box, day screens, input), `world.gd` (the top-down shop in sprites, depth-sorted; walking on an `AStarGrid2D`, customers, machine status, the truck, floating tip text, the glow + arrow), `art.gd` (sprite loading, pixel UI styles), `station_panel.gd` (each station's panel; `_game_for()` picks the mini-game for a step, `_mount()` pixelates it), `minigames/` (one script per mini-game) |
| `art/`, `tools/` | Generated sprites; `make_art.gd` (draws them), `contact_sheet.gd` (all sprites on one enlarged image, for checking) |
| `tests/` | `run_tests.gd` (sim tests + `--batch N` balance run), `minigames_test.gd` (plays each mini-game well and badly), `panel_test.gd`, `ui_smoke.gd` (drives a whole day through the real scene), `shots.gd` (screenshots to `playtest/godot-v3/`), `peek.gd` (one screenshot of the shop); the last two need a window |

Entities are Dictionaries so a day saves as plain JSON. The only ways to act are `Sim.next_please()`,
`can_start(req)`, `start_task(req)` and `go_home()`, for the player, the bots and the tests alike; the view only
gathers the hands-on values (form entry, typed total, picked bag) and passes them in the req.

## How the TS prototype was built (what the rebuild kept)

These held up well and the Godot version keeps them:

1. **Sim separate from view.** `legacy/client/src/sim/` had no DOM and no engine calls. It runs in the browser and headless
   in Node (tests, bots, batch balancing). In a rebuild, write the sim as plain code (e.g. a plain C# library or plain
   GDScript classes with no scene nodes) so it can be unit tested and run headless thousands of days at a time.
   Plain C# works in both Unity and Godot (.NET), which keeps the engine choice open.
2. **Deterministic.** Each day's seed = game seed + day number. Each system draws from its own RNG stream
   (arrivals, paper, bad luck, packages, coworkers...). **Choices never consume randomness:** a customer's reactions
   use `keyedRoll(seed, "what", customerId, ...)`, a hash, so your choice never shifts anything else and the same
   inputs always give the same day.
3. **Time is game minutes.** `tick(sim, dt)` advances the sim; the view decides how many game minutes pass per real
   second (`sim/clock.ts`: slower while you're deciding, stopped while a customer talks, fast when idle).
4. **One task system for everyone.** `canStart()` (with a plain-English reason why not), `startTask()`, `stopTask()`,
   `previewTask()` in `sim/sim.ts` are the only way to act, for the player, the bots, and tests. The view owns the
   hands-on part of a step and, when it's done, starts the step's task with what you did (form values, the bag you
   picked, the total you typed). With `handsOn` off (bots, tests), steps run by themselves at their time cost.
5. **Workflows are data.** `data/workflows.json`: each step has a station, duration, held item, pose, hint, the
   "doing" text, an interaction block (tap / drag / hold / pick / number / form / wait), and hands-on `parts` with the
   words for the arrow (`say`, `put`). Workflows are lists of steps. The lock (one thing at a time), quick chores, and
   set-aside/carry-on are in `sim/workflow.ts`.
6. **The flow director budgets work, not headcount** (`sim/director.ts`), and holds arrivals while you're full, the
   truck is due, or an order of yours is about to be late (`behindOn` in `quote.ts`).
7. **Content is data.** All text is tagged lines in JSON (`moment`, `request`, `mood`, `cause`, `coworker`, `trait`);
   a line fits when its tags match and the most specific wins (`sim/lines.ts`). Coworkers, their hooks, requests and
   outcomes, MC thoughts, endings, messages and failures are all JSON. **The `legacy/client/src/data/*.json` files were
   copied into `godot/data/` as-is.** Money is integer cents. Tuning is all in `sim/config.ts`.
8. **Sim to view events** go through a bus (`sim/bus.ts`: customer_arrived, sheet_printed, jam, payment_done,
   failure...). Nothing in the sim listens, so bots never notice.
9. **Hidden meters.** Manager heat is never a number on screen; only emails, tone, the manager's mood word, and the
   verdict. Dev mode shows the truth.
10. **Fixed screen regions** (`view/layout.ts`): top bar, stage, right rail, bottom tabs, the coworker zone, the
    dialogue dock. A test and a runtime audit check nothing overlaps. Bring the same discipline to the engine's UI.
11. **Art drops in.** Every sprite is in `assets/manifest.json` (size, anchor, layer, frames, purpose). A missing file
    draws a placeholder (category color + icon + name), so the game is fully playable with no art.
    `legacy/client/ART_CHECKLIST.md` was the sprite list for the old station views; `ART_DIRECTION.md` replaces it.

## Where each rule lives in the TS reference (legacy/client/src/sim)

| File | What |
|---|---|
| `sim.ts` | `tick()` order (director, events, employee, patience, answer timeouts, consequences, printer, machines, coworker, self-serve, truck, restarts, overtime); closing; every task's effect; ringing up; the printer and other machines; the truck; `checkLate`; `comeUp` (a bagged order brings its waiting customer to the counter) |
| `workflow.ts` | workflows, `currentStep()`, the lock, `CHORES`, `canPutDown` |
| `director.ts` | arrivals, work budget, spacing, holds, the coworker's share (`crewShare`, `crewTakesNew`) |
| `customers.ts` | spawning, requests, web orders, `uniqueName`, the package shelf (`shelve`, `deliverPackages`) |
| `dialogue.ts`, `lines.ts` | what customers say line by line (`data/dialogue.json`), tagged line picking |
| `quote.ts` | prices, fees, self-serve eligibility, ready-time estimates per machine, promises inside open hours, `minutesToReady`, `behindOn` |
| `orders.ts` | sheets, prices, `machineFor(spec)` |
| `mood.ts` | Do / Don't / Ignore outcomes, mood, patience, walkouts |
| `consequences.ts` | heat, complaints, surveys, delayed flags, lost sales, hollow rewards |
| `events.ts` | the day's bad luck |
| `coworker.ts`, `schedule.ts` | the coworker agent, hooks, requests, relationship, speech; the schedule |
| `notes.ts` | sticky notes: text from what you entered, next step, ranking, fading |
| `todo.ts` | "active" things, what each station offers, `suggested()` (what "Next:" points at) |
| `thoughts.ts`, `mc.ts` | MC thought bubbles and monologue |
| `messages.ts` | every email through `postMessage()` |
| `failures.ts` | failures by name, manager notes, the manager's mood |
| `game.ts`, `summary.ts` | a run of days, what carries over, the verdict, endings, saves, the report |
| `bot.ts`, `humanbot.ts` | bot playstyles; the human-pace bot (real seconds per click) |
| `dev.ts` | dev mode actions (spawn, trigger, skip to next thing) |

The tests (`*.test.ts`, 21 files) are the best behavior spec to port: e.g. `choices.test.ts` (counter choices,
lateness, ready orders, walk-in holds), `workflow.test.ts` and `hands.test.ts` (the lock, chores, hands-on mistakes),
`coworker.test.ts`, `personality.test.ts`, `crewline.test.ts` (coworkers), `shelf.test.ts`, `pickups.test.ts`,
`products.test.ts`, `consequences.test.ts`, `day.test.ts`, `humanbot.test.ts` (human-pace thresholds).

View side (`legacy/client/src/view`, `legacy/client/src/ui`) is Phaser + DOM-specific and won't port, but shows the intended
feel: `station.ts` (pick up / place / hold / tap / pick components, glow + arrow), `scenes.ts` (the seven stations),
`hud.ts` (top bar, notes, tabs, modals), `run.ts` (the controller), `ui/view.ts` (dialogue box, forms, keypad),
`ui/computer.ts` (the four computer apps).

## Lessons learned (bugs the rebuild should be born without)

- **Late means the customer waited**, not the clock. Bagged before they reach the counter is on time even if they
  queued. A walkout with a bagged order is "left without order #X", not "never ready".
- **A finished order must pull its customer to you.** Someone waiting in the store comes up to the counter when their
  order's bagged, and its note jumps to the top. Before this, players missed ready orders and they went late.
- **Don't send new walk-ins while the player is about to be late**, and never punish turning one away then.
- **Promises stay inside open hours** (nothing due later than 30 min before close; otherwise tomorrow morning), and
  everyone with an open order gets a pickup (at close they go home and come back).
- **Waits must not hold the player** (printing, restarts), but two real jobs at once, or a job while a customer stands
  there, must stay blocked.
- **Same names happen.** Add a next-letter last initial and show order numbers on notes, bags, and packages.
- **Notes must page**, or the third one is unreachable. Done notes fade (10 min).
- **Nobody waits at a coworker's register while they're on break**; a missing coworker is different: their customers
  wait, get angry, and come over to your line.
- **Packages for pickup only exist if the truck brought them** (plus day-1 stock), and they carry over.
- **Every option must have a downside** or it isn't a choice (see passing, above).
- **Readable at a glance:** the first prototype UI was tiny, blurry, overlapping, and unclear about what to do next.
  Big text, big targets, fixed regions, and one modal at a time fixed it.
- **The clock pacing matters as much as the tuning:** slow while deciding, stopped while a customer talks, fast when
  idle, slower after close.

## Suggested rebuild order

1. The sim core, headless: clock, director, customers, counter choices, the task system and workflows from
   `workflows.json`, the printer, notes, patience, heat. Port the matching tests and a bot; check the batch numbers
   against README section 17.
2. One playable station loop in the engine: the counter + computer + printer + finishing for a print order, with the
   glow/arrow guidance and the hands-on parts.
3. The rest of the stations (shipping, shelf, self-serve), bad luck, the truck, closing, the report, saves, endings.
4. Coworkers (agent, shared machines, the coworker's register, hooks, requests), MC thoughts, traits.
5. The human-pace bot and balance; then art and sound from `ART_CHECKLIST.md`.

## Working with the owner

- Don't commit; the owner commits.
- When asked to "implement" a spec, do **every** phase, not just the first. Summarize after each phase.
- The owner has limited usage: prefer reusing and porting over reinventing; keep summaries short.
- Every UI change needs screenshots of it working (they've been kept in `playtest/<version>/`).
- Player-facing text: plain, short, **no em dashes**. No real brand names or logos.
- Coworkers: Corinne (A), Brody (B, he/him, the owner's son, which is why he can't be fired), Jules (C). Use
  they/them for anyone else whose pronouns aren't given.

## Commands (from godot/; `G=/Applications/Godot.app/Contents/MacOS/Godot`, installed with `brew install --cask godot`)

- Play: `$G --path .` (or open `godot/project.godot` in the editor and press F5)
- Tests: `$G --headless --script res://tests/run_tests.gd` · batch: add `-- --batch 20`
- Mini-game test: `$G --headless --script res://tests/minigames_test.gd`
- Panel test (mini-games played through the real panel, frame by frame): `$G --headless --script res://tests/panel_test.gd`.
  Needed because the panel rebuilds itself when the sim changes: a mini-game must survive until it reports back
  (`StationPanel._signature` holds still while `game.sent` is false). Calling `main.act()` directly skips this.
- UI smoke test: `$G --headless --script res://tests/ui_smoke.gd`
- Screenshots: `$G --path . --script res://tests/shots.gd` (writes `playtest/godot-v3/`)
- Art: `$G --headless --script res://tools/make_art.gd && $G --headless --import` (regenerates `art/`);
  check it with `$G --headless --script res://tools/contact_sheet.gd -- /path/to/sheet.png`
- The headless display is 64x64, so tests that push real mouse events only mean something in a window
  (`panel_test.gd` skips that check when headless).
- After adding a `class_name` script, run `$G --headless --import` once so headless runs can see it.
- Export: presets for macOS and Windows are in `export_presets.cfg` (writes to `builds/`); install the 4.8 export
  templates from the editor first (Editor > Manage Export Templates).
- GDScript gotcha hit here: a multi-line lambda can't be followed by more arguments in the same call. Assign it to
  a local first (`var cb := func(): ...`), then pass `cb`.

## History (short)

- Before v8: a "realistic sim" version (git tag `realistic-sim`), too stressful, replaced.
- v8 (2026-10-05): readable 1280x720 layout, tap to pick up / place, glow + arrow guidance, the visible line,
  clock pacing, the human-pace bot.
- v8.1 (2026-10-06): promises inside open hours, the four computer apps, real emails.
- Multitasking + packages (2026-10-06): waits don't hold you, quick chores, packages only from the truck.
- Products (2026-10-07): business cards (card machine), large format (wide-format printer, trim and roll).
- v9 (2026-10-08): coworkers (schedule, agent, shared machines, the coworker's register on screen), personalities and
  hooks, MC thoughts, customer traits.
- v9.1 (2026-10-09): names for Corinne and Jules, fair lateness, the coworker's line and breaks, paged notes, unique
  names + order numbers, ready orders come to you, walk-in holds; passing work tried and removed.
- 2026-12: direction changed to a pure game in an engine; backend dropped; docs rewritten as this handoff.
- 2026-12-19: Godot 4.8 prototype (top-down, walkable shop) in `godot/`; TS client, server and old specs moved to
  `legacy/` to be deleted later. Screenshots in `playtest/godot-v1/`.
- 2026-12-19 (v2): skill-based mini-games for every physical step, quality, tips and sloppy work; new orders
  (passport photos, banners, T-shirts, shredding) and stations. Screenshots in `playtest/godot-v2/`.
- 2026-12-19 (v3): pixel art direction (`ART_DIRECTION.md`), generated sprites, animated people, pixel UI and
  pixelated mini-games. Screenshots in `playtest/godot-v3/`.
- 2026-12-19: direction changed to mechanics-first ("turn your brain off and do silly actions"); story and
  characters became flavor. Timing games eased (grommets were too hard); difficulty moved to `Cfg.MINIGAMES`.
