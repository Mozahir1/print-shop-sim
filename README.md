# Print Shop Sim

A relaxed game about doing the hands-on jobs of a print and ship shop. Customers come in, and you do their orders
by hand: drag the cutter down a poster, slam the stapler, pull a jam out of the printer, press a T-shirt, snap a
passport photo, feed the shredder, roll up a banner, count out change. Turn your brain off and enjoy the silly,
satisfying actions. It's never hard: a little care gets a good result, and doing it really well earns a tip.

There's a light layer of structure and jokes around it: a manager who notices when things go wrong, an apathetic
main character, Do / Don't / Ignore choices, and an end-of-day report. That's flavor; the actions are the game.

**Status (2026-12-19):** being rebuilt in **Godot 4.8** (`godot/`) as a top-down 2D game: you walk around the shop
and step up to each station to do its part by hand. Mac and Windows first, mobile later. The Godot prototype plays
a full day loop and every request kind except coworkers (see `CLAUDE.md`). The earlier TypeScript + Phaser 3
prototype is in `legacy/` as the reference implementation and will be deleted later. No backend.

The design below was written against the TS prototype and its real numbers. In the Godot version, tuning lives in
`godot/sim/config.gd` and all text and step data in `godot/data/*.json` (the same files). Where the TS screen layout
is described (first person, tabs between stations), the Godot version is top-down instead.

---

## 1. Design pillars (the owner's, updated 2026-12-19)

- **The mechanics are the game.** Every job is a small physical action with good feedback, and new content means
  new actions. Not buttons to click, hold or drag.
- **Easy to do okay, a little care to do great.** Never hard. A bad result still finishes the job; perfect earns a
  tip. Difficulty knobs live in `godot/sim/config.gd` (`MINIGAMES`).
- **Low stress, never idle.** There's always one obvious thing to do, and rarely more than two or three. Days are
  short: 6 to 12 customers.
- **Story and characters are flavor.** The pillars below (choices, the MC, the manager) are light structure and
  jokes, not the focus.
- **Choices still exist.** Do / Don't / Ignore, everywhere. At the counter: take the order (standard, rush, or send
  them to self-serve), turn it away, or ignore them. On the work: do it properly, cut the corner (always faster), or
  leave it.
- **The MC is apathetic and never changes.** Choices change actions, not attitude. Manners are never graded.
- **Consequences are visible moments.** Hidden manager heat, write-ups (3 = fired), delayed consequences that come
  back days later, and every failure shown when it happens (the customer comes back, an email, a report line).
  A clean day still only earns a hollow reward from corporate (that's the joke); the real reward is the tips.
- **You're never lost.** What to do next always glows and says so in a few words.

---

## 2. The shop and the screen

(This section describes the TS prototype. The Godot version is a top-down pixel-art shop you walk around; see
`ART_DIRECTION.md` for how it looks.)

First person, behind the counter. A 2D scene at 1280x720 (pixel art drawn at 2x, so each station is 500x266 art
pixels) that scales to fit. Seven stations, each its own view; tabs along the bottom switch between them, and the
view slides to the station of the step you're on by itself:

| Station | What's there |
|---|---|
| Counter | The customer across from you, the line behind them, the register + card reader, the coworker's register on the left |
| Computer | Four apps: Orders (the order form + every open order), Email, Devices, Shipping (+ a Schedule app) |
| Printer | The production printer, its tray and paper, the output stack, the card machine (business cards) |
| Finishing | Stapler, cutter, laminator, the wide-format printer, bags and name labels, the cart to the shelf |
| Shipping | Boxes (S/M/L), packing paper, tape gun, scale, label printer, the outbound bin |
| Pickup shelf | Bagged orders and packages waiting for pickup (6 package slots) |
| Self-serve | The self-serve copier customers use themselves |

Screen regions, fixed so nothing ever overlaps: top bar (clock, manager's mood, speed, "Working with", what you're
doing and what's next, what you're holding), the stage (the station), a right rail (sticky notes, coworker request
card, MC thought), and the bottom bar (station tabs). One modal at a time (the dialogue box, a form, the keypad).

**Guidance:** the next thing to touch glows with a bouncing arrow and a short label ("Put it in the tray"). While
you're holding something, where it goes glows and everything else fades. The top bar says "Helping Dana: Take an
order, step 3 of 4" and what's next; if that's at another station, its tab glows. Tap the wrong thing and a few words
appear right there: what it is and what to do instead. A bell rings and the Counter tab pulses when someone walks in
while you're elsewhere.

---

## 3. A day

- Open 9:00 AM to 5:00 PM: 480 game minutes. At 1x about 1.5 game minutes pass per real second (a day is about 5
  real minutes). Speeds 1x / 2x / 4x.
- **The clock is honest but helpful:** it runs at 0.35x while a step waits on you or someone in line waits to be
  called, **stops** while a customer is talking to you, and runs 4x when nothing's going on. After close it runs at
  half speed (the MC is bored).
- **The flow director** brings in 6 to 12 new customers a day, budgeted by **work, not headcount**: each request
  costs about so many minutes of your time (below), and each day has a work budget of 110 to 190 minutes, so heavy
  days bring fewer people. It spaces them evenly with jitter, holds everyone back while 3 things already need you,
  makes quick requests (drop-off, pickups) 3x likelier while something's printing, and holds arrivals 30 minutes
  before the truck. Later days lean toward multi-step requests (+5% weight a day).
- **Nobody new walks in while you're about to be late:** if one of your orders due today needs more work than the
  time left before it's due (plus 10 minutes), walk-ins are held until it's bagged. Turning someone away while that's
  true costs nothing.
- **Bad luck** about once a day (none on day 1, 35% on day 2, 50% on day 3, then 85%).
- **The truck** comes at about 4:15 PM.
- **Closing (5 PM):** the door locks. Most people in line head out; 20% chance one stays anyway ("I'm not leaving").
  Anyone waiting on an order goes home and comes back for it in the morning. You can show anyone out. The day ends
  when you press Go home. On time (within 15 minutes of close) with nothing undone is rewarded; staying late annoys
  the manager (and the MC says "I want to go home" every 30 minutes); going home with work undone is penalized. At
  9 PM the manager locks up and sends you home.
- **End-of-day report:** served, revenue, every failure by name ("Order #112 was never finished. Dana left without
  it."), a tone line from the manager, a coworker section in corporate voice ("Team collaboration"), and the
  manager's verdict: nothing, a warning, or a write-up.
- **Between days** only this carries over: the day number, manager heat and write-ups, flags still coming back,
  orders not picked up, packages on the shelf, packages that didn't go out, coworker relationships, the schedule
  history, and Jules's story progress. The game saves between days (Continue on the start screen).
- **Ease-in:** day 1 has no bad luck and no smudged prints; days 2 and 3 have less.

---

## 4. Customers and what they want

| Request | What they want | Workflow | Your time (min) | Gives up after (min) |
|---|---|---|---|---|
| quick_copies | a few copies (1-6 pages x 2-15), mostly B&W letter | take_order or self-serve | 10 | 25 |
| large_job | handouts (2-6 pages x 15-40), some cardstock/tabloid, staple or cut | take_order | 22 | 35 |
| poster | 1-4 tabloid color posters, laminated | take_order | 18 | 30 |
| business | brochures (4-12 pages x 100-400), on their own schedule, big money | take_order | 30 | 25 |
| business_cards | 250 to 1,000 cards, made on the card machine | take_order | 8 | 30 |
| large_format | 1-3 24x36 prints on the wide-format printer, trimmed and rolled by hand | take_order | 20 | 30 |
| ship | a box shipped: ground, 2-day, or overnight, 1 to 30 lb | ship | 14 | 25 |
| dropoff | a prepaid package to scan and bin | dropoff | 3 | 20 |
| order_pickup | their finished order | pickup | 0 | 30 |
| package_pickup | a package from the shelf (only ones the truck delivered) | release_package | 4 | 25 |
| self_serve_help | the self-serve copier is acting up | self_serve_help | 5 | 25 |
| complaint | back because of something you did | complaint | 0 | 25 |
| web_order | arrives in Email, can't be turned away, they come by 1-3 hours later | inbox + take_order | 12 | - |

Arrival weights: quick_copies 5, order_pickup 5 (only if someone has an order to come back for), large_job 3,
ship 3, poster 2, dropoff 2, package_pickup 2, self_serve_help 2, web_order 2, business_cards 2, large_format 2.
Business clients come on their own schedule: 0, 1, or 2 a day (weights 2/6/2), between 8% and 80% of the day.

**When they want it.** Print customers either wait in the store, come back later, or are fine with tomorrow,
by request (e.g. a large job: 35% wait 45-90 min, 45% come back in 1.5-4 hours, 20% tomorrow; quick copies always
wait 50-90 min; business clients never wait). Nothing is ever promised later than 30 minutes before close: a job that
can't make it today is promised for tomorrow morning ("ready tomorrow morning, by 10:26 AM").

**Names.** Random first name + last initial. If a name's already in use today (or on a package on the shelf), the
initial moves to the next letter. Orders have numbers. Bags and packages are tagged "Dana R. #12", and people coming
back say both ("It's under Dana R. It's order #12.").

**Traits** (35% of customers): frantic (3), confused (2), cheapskate (2), chatty (3). They change a dialogue line, a
tag in the dialogue header, patience (frantic 0.9x, chatty 1.15x), extra minutes to answer them (confused, chatty
+1), and fee balking (cheapskate 2x). Full customer personalities aren't built yet.

**How they pay:** 35% cash, the rest card. The register works out the total and the change (no math): you tap
their card on the reader, or put their cash in the drawer and hand back the change it shows.

---

## 5. The counter

"Next, please" calls the next person up. They say what they want in a textbox, one line at a time (the clock stops):
the item and how many, pages, color, sides, paper, finishing, and when they need it (or the shipping service, or the
name an order's under). Tap to hurry them. **"What was that?"** has them say it all again, costing a moment and 3
minutes of their patience.

Under the textbox, **the quote:** the full-service price with fees itemized, the self-serve price if it's an option,
when it could be ready (from what's already in the machine queues, and which machine), and how much of **your** time
it takes. A rush is offered when they need it sooner than standard turnaround.

**Choices:** Do (Take, Rush, or Self-serve), Don't (Turn away), Ignore. You have 8 minutes to answer before it counts
as ignoring them. The first time you turn someone away, walk away from a job, or go home with work left, it asks you
to confirm.

**Reactions** (keyed rolls per customer, so your choice never shifts anyone else's outcomes):
- 20% of people eligible for self-serve go straight to it and never come to the counter.
- Offered self-serve: 65% accept, the rest want full service.
- Small-order service fee: 25% balk. Rush fee: 30% balk. A balker instead takes standard time (rush only), does it
  themselves, or leaves (weights 4 / 3 / 2).
- If the promised time misses theirs: 55% take the later time, the rest leave.
- **Self-serve is an option** for plain paper, no back-counter finishing, and they're staying. It costs you a minute
  (walk them over) and earns less. 20% come back for help partway (one tap fixes the copier).

**Lost sales:** turning away a job you could have done in time and that's worth at least $4 is a lost sale (heat).
Turning away something impossible or not worth it costs nothing.

---

## 6. Doing the work

### Workflows

Every multi-step job is a **workflow**: a list of steps, each with a station, a duration in game minutes, what you're
holding, a hint, and its hands-on parts. All of it is data (`godot/data/workflows.json`).

| Workflow | Steps |
|---|---|
| take_order | talk, respond, enter_order (the order form), send_job |
| collect_finish | collect (pick up the stack), trim + roll (large format only), reprint (if smudged), finish, bag |
| pickup | talk, respond, fetch_bag (find it on the shelf), ring_up |
| ring_up | fetch_bag, ring_up |
| ship | talk, respond, pack (pick a box that fits, item in, tap in packing paper), tape, weigh, label (form), ring_up, bin |
| dropoff | talk, respond, scan_dropoff, bin |
| release_package | talk, respond, find_package, hand_over |
| self_serve | talk, respond, escort |
| self_serve_help | talk, respond, fix_copier, help_self_serve |
| missing_order | talk, respond, enter_order, send_job (rush it while they wait, or apologize and refund) |
| complaint | talk, respond, make_good (file a claim, reprint free, or apologize), enter_order, send_job |
| inbox | open_message (a web order opens the form filled in) |
| one-step chores | clear_jam (5), load_paper (3), fix_copier (8), fix_card_reader, restart_router, hand_off (truck, 3), bin, usher_out, help_coworker (2), fix_mistake (3) |

Step durations are short and fixed (talk 1, enter_order 2, ring_up 2, pack 4, label 2, trim 4, roll 3, ...).
Finishing scales with the job: staple 1 + 0.05/copy, cut 3 + 1 per 150 sheets, laminate 2 + 1.5/sheet. Answering a
print customer takes 2 minutes to take/rush, 1 for anything else.

**The Don'ts (cutting corners), always faster:** skip finishing (they notice), tape the box shut without packing
paper (it comes back damaged in 1 to 2 days), hand over smudged copies (they come back), put an out of order sign on
the copier, let the truck leave without your packages.

### Hands-on interaction ("building blocks")

Each step's hands-on part is one of a few interaction types, declared in the step data:
- **drag / tap to pick up, tap to place:** tap the ream, tap the tray (or drag). What you hold follows the pointer and
  shows in the top bar; tap it there (or Escape) to put it back.
- **hold:** keep a tool over something (tape gun across the flaps, the cutter, laminator). Letting go pauses; it
  never fails.
- **tap:** tap N things (jammed sheets, each set to staple, packing paper).
- **pick:** choose by looking (the box that fits, the bag with their name on it).
- **number:** the scale weight on the shipping label. (Typing totals and counting change were removed: the
  register does that.)
- **form:** real typing/selecting on the order form (copies, color, sides, paper dropdown of six, finishing) and the
  shipping label (weight, service).
- **wait:** sent to a machine; it runs while you're free.

**Mistakes only come from what you enter,** and they come back later where you can see them: an order entered wrong
is made wrong ("This isn't what I asked for", and they don't pay); the wrong bag gets handed back ("This isn't
mine"); a wrong shipping label sends the package back
(and the customer a day or two later).

### One thing at a time

You can only do one thing at a time. While you're with a customer, or on a job, nothing unrelated can start ("You
can't do that, you're boxing a package."). Two exceptions:
1. **Waits never hold you.** A job printing, or the card reader (5 min) or router (4 min) restarting after you reset
   it, runs by itself while your hands are free.
2. **Quick chores.** A job (taking down an order, collecting and finishing, a web order) can be put down for a quick
   chore (the truck, a jam, an empty tray, a reset, binning a box), and you go back to it where you left off. Never
   for a second job, and never while a customer is standing there.

Walking away from a workflow counts as ignoring it. Nobody steps up to the counter mid-workflow: they wait in a
visible line ("2 waiting"). Once a job's printing on its own you're free, and the next person steps up.

---

## 7. Orders, notes, the shelf, and lateness

**Sticky notes** replace a to-do list. Taking an order makes the MC write one, from what **you entered** (not what
they asked for): "#12 Resume x25, B&W, cardstock, staple, due 2:00 PM. Dana R." Each says the next step ("Send to
printer", "Printing. You can leave it.", "Collect", "Staple", "Bag and shelve", "Ring up"). Ranking:
1. Bagged and the customer is here: "They're here for it. Ring them up now"
2. Not bagged yet (needs you)
3. Bagged, customer away: "Ready. Ring up when they come back"
4. Done: crossed off, fades after 10 minutes

More than fit: "+N more" pages through them. Tap a note to unfold it: every detail and a checklist of every step
with where it's done (the clock waits).

**Late means they waited.** An order is late only when its customer is here for it (waiting or at the counter), past
the promised time, and it isn't ready. Bagged before they reach the counter is on time, even if they queued behind
others. Someone waiting in the store **comes up to the counter by themselves** as soon as their order's bagged (next
in line, behind whoever you're talking with). Someone who walks out leaving a bagged order is "left without order
#X", not "never ready". An order due today not finished at close is unfinished.

**Where's my order?** Someone whose order isn't ready comes to the counter: rush it now while they wait, or apologize
and refund.

---

## 8. Machines

| Machine | Where | How it runs |
|---|---|---|
| Production printer | Printer | 1 min warmup per job, 30 sheets/min. One queue; rushes print first; yours go first when due sooner than the coworker's. Can jam, run out of paper (35% of days, after 40-400 sheets), or smudge a run (12%, eased in). |
| Card machine | Printer | 3 min warmup, 50 cards/min, prints and cuts by itself. Collect the box, bag it. |
| Wide-format printer | Finishing | 4 min warmup, 12 min per 24x36 print (the longest wait in the shop). Then by hand: cut it off the roll, hold to trim, roll it into a tube, bag. |
| Self-serve copier | Self-serve | Customers run it. Can die (bad luck): fix it (8 min) or put up an out of order sign. |

The order form's Paper choice routes the job (letter, legal, tabloid, cardstock = printer; business card = card
machine; large format = wide format). The quote says which machine and how long.

---

## 9. Shipping and the truck

- Box sizes: small up to 5 lb, medium up to 20, large over that. Pick one it fits in.
- Postage = base + per lb (rounded up): ground $11 + $0.90/lb, 2-day $24 + $2.20/lb, overnight $42 + $3.80/lb.
  Service weights 6/3/1. The store keeps 10% of postage plus the packing fee (S $6, M $10, L $16). Shipping pays
  little; packing is where it earns.
- **The truck** comes at about 4:15 PM, takes the outbound bin, and drops off 1 to 3 packages for pickup (as many as
  fit on the 6-slot shelf). Pickup packages only ever come on the truck; day 1 starts with 3 or 4 already on the
  shelf (your first day isn't the shop's). Unclaimed packages stay on the shelf tomorrow.
- The driver waits 20 minutes once you're free, and waits while you're with a customer (up to 45 minutes all told).
  You only miss it by leaving it. Nobody new walks in while the truck's here, and it ranks first in "Next:".
  Packages left in the bin are a complaint the next day.

---

## 10. Bad luck

About one a day, never two at once, between 15% and 70% of the way through the day. Each is obvious and takes a
task or two to fix, work around, or ignore. Still broken at close = heat.

| Event | Weight | Fix |
|---|---|---|
| Printer jam | 3 | Clear it (tap the jammed sheets) |
| Self-serve copier dies | 2 | Fix it, or tape up an out of order sign (whoever needed it is upset) |
| Card reader down | 2 | Reset it on the computer (hold), back in 5 min; or ring up by hand (slower) |
| Box rips | 2 | The next box you pack rips: pack it again |
| Wi-Fi drops | 2 | Restart the router (hold), back in 4 min; or wait 45 min for it to come back |

On a Brody day, his mishap **replaces** the day's bad luck instead of adding one.

---

## 11. Patience and mood

- **Patience:** anyone nobody's helping gets annoyed ("Hello?") at 40% of their give-up time, angry ("Is anyone
  working here?") at 75%, and leaves ("I'll go somewhere else.") at 100% (20 to 35 minutes by request, table above).
  While they can see you're busy it wears at half speed (business clients 0.75). Waiting for an order only counts once
  it's overdue. Give-up times shrink 1% a day, to a floor of 80%. Line walkouts animate, and the message says how long
  they waited.
- **Mood** is a running score from what happens to them, never your tone: starts at +1 (happy); -1 for getting angry
  waiting, a late order, being turned away, each ignore; -2 for bad work (smudged copies, a taped box, an out of order
  sign). Neutral at 0, angry at -1 or less.
- **Complaints** by mood when they leave: happy never, neutral 2%, angry 85%. Half arrive the same day (30-90 min
  later), the rest the next morning.
- **Surveys** are rare (3%): turning away someone who could have used self-serve is what ends up in one.

---

## 12. The manager: heat, write-ups, endings

**Heat** is a hidden 0 to 100 meter, never shown as a number (only through emails, the report's tone, the manager's
mood in the top bar: calm / annoyed / unhappy, and the verdict).

| Adds heat | | Takes it off | |
|---|---|---|---|
| A complaint arrives | 4 | Leave on time with nothing undone | 6 |
| Each ignore | 2 | Overnight | 60% of it cools |
| A walkout | 6 | A day with no complaints | 10 more |
| A late order | 4 | A strong sales day ($500+) | 3 |
| Unfinished at close | 6 | A write-up | 25 (clears the air) |
| Lost sale (+1 if $40+) | 2 | A good survey | 2 |
| A delayed consequence comes back | 8 | | |
| A business client walks out | 10 | | |
| Bad luck still broken at close | 8 | | |
| Each thing left undone when you go home | 4 | | |
| Each 10 min of overtime past the grace | 1 | | |
| Sales under $250 target, per $25 short | 1 | | |
| A bad survey | 6 | | |
| A coworker's mistake you left unfixed (40% blamed on you) | 3 | | |

At close: warning at 30, write-up at 70. **Three write-ups and you're fired**, with an ending by the biggest cause:
too many complaints, too much ignoring, too many lost sales, or overtime ("Nobody needs a print shop open until
nine."). A clean day earns a hollow reward the next morning ("Enjoy a pizza party on us. Coupon attached (expired).").

**Delayed consequences (flags):** a taped-shut box comes back damaged 1 to 2 days later; smudged copies come back
(half the same day, 1-2.5 hours later; the rest the next morning); packages left in the bin; a wrong label. Visits
due on a later day come 15 to 90 minutes after open.

---

## 13. Coworkers

One coworker is on shift with you each day, by a schedule you can't change: weighted random, weight (1 + days since
you last worked with them)^2, never the same one more than 2 days running. The Schedule app shows today and the next
two days. A day-start card: "Today you're working with Corinne" plus their opening line.

**What a coworker does:** they're an autonomous agent with their own register on the left of the counter. They take
their own customers (quick copies, large jobs, posters, business cards, large format, shipping, drop-offs, package
pickups; never self-serve help, complaints, or web orders) and run them start to finish through the same step times,
multiplied by their station speed, at most 3 at once. The director adds customers by the coworker's capacity and
gives that share to them, so your own load stays the same. They share the printer queue and the finishing table:
"In use: Brody, about 3 min", and your steps there wait. They never take a station you're mid-step at. They walk
between stations (you see them there), take breaks (evenly spaced, +/- 20 min, only once their line is clear; nobody
waits at their register on break), and go home after close. Their customers and jobs are off your notes, your line,
and your penalties.

**Their line:** people waiting at their register wear patience at the busy rate (full rate while Brody's missing).
At "angry" they come over to your line (reset to annoyed): "Done waiting for Brody. Came over to your line."

**Requests** come up in the corner as Do / Don't / Ignore and auto-ignore after 10 minutes. Outcomes are data: time
cost, relationship change, a later consequence. A hidden **relationship** meter per coworker (persisted) nudges how
often they come to you.

**They talk the whole time:** speech bubbles over them and lines in the log; lines cycle without repeats.

| | Corinne (A) | Brody (B) | Jules (C) |
|---|---|---|---|
| Who | Neurotic corporate believer. Competent; cares far too much. Reads every email from corporate, twice. | The owner's son, which is why he can't be fired. Slow, needs help, never in trouble. | The talker. Fine at the job; exhausting to be near. Knows everyone in town. |
| Capacity (share of customers) | 0.6 | 0.3 | 0.45 |
| Speed (x step time) | 0.9 at printer/finishing | 1.3 to 1.5 everywhere | 1.25 at the counter, about 1 elsewhere |
| Breaks | 1 x 15 min | 2 x 15 min | 1 x 20 min |
| Hooks | **Upsell nag** ("Did you offer them lamination?" Do = small extra revenue, small annoyance). **Double-checks** your order form and catches mistakes before they print (loudly). **Re-sorts the pickup shelf** (bags move). **Clears jams** before you notice. Metrics talk, hyper-precise about time. | **Mishap** = the day's bad luck. **Needs help** ("How do I do labels again?"): ignore him and he does it wrong; a Fix it item shows up on the computer (3 min); unfixed at close is a failure, 40% blamed on you. **Goes missing** 10 to 20 min: customers wait at his empty register, get angry, come over. **Never in trouble:** the manager's memo praises him. | **Chats up** customers in your line (costs them 2 min of patience). **Wants a response:** ignore and they keep going, louder, for 45 min. A **story** across days (3 parts a day, progress saved). Gossips about Corinne and Brody. |
| Report rating | "Exceeds expectations (self-assessed, with a chart)" | "Exceeds expectations (as always)" | "Meets expectations (verbally)" |

Target: a Brody day is about 20% more work for you than a Corinne day, not double.

---

## 14. The MC

Apathetic and dry, always. Short **thought bubbles** in the corner (one every 25 minutes at most, up for 12),
triggered by: day start (by coworker: "Corinne is here. Somebody's going to say synergy."), a coworker request,
Brody missing, a customer's trait, bad luck, a failure, a hollow reward. Plus a monologue line now and then at
moments (closing, overtime). The MC never cares whether you upsell.

---

## 15. Prices (cents in data, dollars here)

| | B&W | Color |
|---|---|---|
| Per printed side, letter / legal / tabloid | $0.15 / $0.18 / $0.30 | $0.59 / $0.69 / $1.18 |
| Self-serve per side, letter / legal / tabloid | $0.10 / $0.12 / $0.20 | $0.45 / $0.52 / $0.90 |
| Business cards per 250 | $15 | $25 (+$8 double-sided) |
| Large format 24x36, each | $25 | $45 |

Cardstock +$0.20/sheet. Cutting $1.50 per 250 sheets, laminating $2/sheet, stapling free. Full service adds a $2
service fee when the printing is under $10, and a rush adds 25% (at least $2). Standard turnaround is 60 minutes (or
later if the queue says so); a rush is promised 35 minutes after the earliest it could possibly be done. Daily sales
target $250; a strong day is $500.

---

## 16. Controls (prototype)

| | |
|---|---|
| Next, please | call the next customer up; tap the textbox to hurry them |
| Tabs | move between stations (it follows the step you're on) |
| Enter / X / I | hear the rest, or Do / Don't / Ignore. Enter in a form fills it in |
| G | go home (after 5 PM) |
| Space | pause |
| 1 to 3 | 1x, 2x, 4x speed |
| Escape | put down what you're holding |
| Backtick | dev drawer (true state, spawn any customer or bad luck, skip ahead, bot autoplay) |
| N (dev) | skip to the next thing that needs you |

---

## 17. Balance (what the numbers above produce)

**Bots** (`npm run batch -- --days 20 --style all`), reacting every game minute: smart, careless, and do_everything
survive 20 days; turn_away is fired around day 12 (lost sales add up slowly), random around day 6, ignore on day 3.
About 11 customers are served a day; the shop is quiet about 60% of the open day.

**At a person's pace** (`--pace human`): the same decisions, but every step takes the real seconds a first-time
player needs (2 to 4 per click, forms typed out, a pause to find the station, the odd wrong tap). This is what
patience, promises, and day length are tuned against. Latest (smart, 60 games): days with anyone walking out 0% /
5% / 5% on days 1 to 3; late orders about 0.2 a day; about 10 to 11 served a day. Targets: under 10% walkout days,
at most 0.2 late a day.

Bot styles: **smart** (self-serves simple jobs, rushes only when safe, turns away the impossible, works due-soonest
first, does everything properly), **do_everything** (says yes to everything, first come first served),
**careless** (smart, but a quarter of hands-on entries wrong), **turn_away** (says no, cuts corners), **ignore**,
**random**.

---

## 17b. Mini-games and the new orders (Godot v2)

| Step | Mini-game | What good looks like |
|---|---|---|
| Cut, trim a large print, trim passport photos | Drag the cutter along the dashed line | Stay on the line |
| Tape a box | Drag the tape gun along the seam | Stay on the line (under 35% and the box comes back damaged) |
| Staple, laminate, set grommets, whack the copier | A marker sweeps a bar; tap or press Space | Green is good, gold is perfect, just outside the green is "Close" (partial credit; not for stapling) |
| Heat press | Hold to heat, let go | In the green. Too soon peels, too long scorches |
| Roll a large print | Drag the roll across it | Slowly, or it creases |
| Passport photo | They sway and blink; snap the shutter | Face in the oval, eyes open (two retakes) |
| Shredding | Drag bundles into the slot | Pace it: an overheated motor jams, which costs minutes |
| Ring up | Tap their card on the reader, or cash into the drawer and the change back | Not graded; the register does the math |
| Load paper, clear a jam, collect, bag, weigh, scan, bin, pack | Drag things where they go | Not graded |

An order's quality is the average of its graded steps. At hand-over, 90% or better earns a 15% tip (at least $1)
and a happier customer; under 45% is sloppy work (an unhappier customer, a line in the report, maybe a complaint).

| New request | Price | Steps |
|---|---|---|
| Passport photos | $16.99 | Photo corner (shutter), trim the photos, ring up |
| Vinyl banner (3x6 ft, 1-2) | $45 B&W / $65 color each | Order form, wide-format, trim, grommets, roll, bag |
| Custom T-shirts (1-6) | $18 / $25 each | Order form (heat transfer), printer, heat press, bag |
| Shredding (4-20 lb) | $1.50 a lb | Ring up, they leave, shred it (about 4 lb a minute, +3 min a jam) |

## 18. Not built yet (ideas)

- The manager as an on-screen character
- Full customer personalities and regulars
- Sound, and a pixel font (the art is in: see `ART_DIRECTION.md`)
- Phone layout (the mobile spec's phases 2+; a PWA copy exists in the separate `print-shop-sim-mobile` repo)

---

## Art

Pixel art, 2x scale, 3/4 top-down, a 34-color palette. The full style guide and sprite list are in
`ART_DIRECTION.md`. Every sprite is generated by `godot/tools/make_art.gd` and can be replaced by a hand-drawn PNG
with the same name.

## Running it

Install Godot 4.8 (`brew install --cask godot` on a Mac, or from godotengine.org), then from `godot/`:

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path .
```

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --script res://tests/run_tests.gd -- --batch 20
```

Or open `godot/project.godot` in the Godot editor and press F5. Controls: click or tap to walk, click a station to
use it (or stand at it and press E), Space to pause, 1 to 3 for speed, Esc to step back, G to go home after 5 PM,
backtick for the dev readout.
