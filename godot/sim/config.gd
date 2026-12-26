class_name Cfg
extends RefCounted
## Tuning numbers. Balance the game by editing this file.
## Money is integer cents. Time is ticks: about what a second and a bit of play takes, and the unit for everything
## below (work, patience, promises). A whole day, 9:00 AM to 5:00 PM on the wall clock, is DAY_LENGTH of them, so one
## tick shows as CLOCK_MINUTES minutes (Lines.clock, shown_minutes). To make days longer or shorter, change DAY_LENGTH.

const OPEN_HOUR := 9
const DAY_LENGTH := 150
const CLOCK_MINUTES := 480.0 / DAY_LENGTH


## Ticks as the minutes the player reads.
static func shown_minutes(ticks: float) -> int:
	return roundi(ticks * CLOCK_MINUTES)


## Ticks per real second: the speeds you can pick (1x, 2x, 4x), and how it bends by what's going on. At 1x a busy day
## is about two and a half minutes.
const CLOCK := {"speeds": [1.5, 3.0, 6.0], "deciding": 0.5, "talking": 0.0, "quiet": 4.0, "overtime": 0.7}
## Steps are quick once the hands-on part is done: their listed times are cut to this.
const WORK_PACE := 0.5

const CLOSING := {
	"linger_chance": 0.2, "on_time_grace": 10, "on_time_reward": 4, "overtime_heat_per_10": 2,
	"left_undone_heat": 3, "sent_home_after": 75, "due_buffer": 12, "overtime_line_every": 15,
}


const DIRECTOR := {
	"behind_buffer": 6, "first_arrival": [2, 4], "jitter": [0.6, 1.4], "interleave": 3,
	"quick": ["dropoff", "package_pickup", "order_pickup"], "truck_hold": 12, "gentle_days": 4,
}

# ---------- how the days get harder ----------

## How a day goes, by day: how many customers, how many things can be going on at once before nobody new walks in,
## how long people wait (times their usual), and what corporate expects you to sell. After the last row it keeps
## climbing by GROWTH a day, up to a limit. One pair of hands keeps up until about day 7.
const DAYS := [
	{"customers": 4, "at_once": 2, "patience": 1.6, "goal": 1000},
	{"customers": 5, "at_once": 2, "patience": 1.5, "goal": 2500},
	{"customers": 6, "at_once": 3, "patience": 1.4, "goal": 4000},
	{"customers": 7, "at_once": 3, "patience": 1.35, "goal": 6000},
	{"customers": 8, "at_once": 4, "patience": 1.3, "goal": 8000},
	{"customers": 9, "at_once": 5, "patience": 1.25, "goal": 9000},
	{"customers": 10, "at_once": 5, "patience": 1.2, "goal": 12000},
	{"customers": 11, "at_once": 6, "patience": 1.15, "goal": 14000},
	{"customers": 12, "at_once": 7, "patience": 1.15, "goal": 14000},
	{"customers": 12, "at_once": 7, "patience": 1.15, "goal": 16000},
	{"customers": 13, "at_once": 8, "patience": 1.1, "goal": 18000},
	{"customers": 14, "at_once": 9, "patience": 1.1, "goal": 21000},
]
const GROWTH := {"customers": 1.25, "at_once": 0.75, "patience": -0.015, "goal": 4500}
const LIMIT := {"customers": 32, "at_once": 20, "patience": 0.8, "goal": 95000}

## The day each kind of job starts coming in. (Anything not here comes from day 1.)
const STARTS := {
	"ship": 2, "passport_photos": 3, "large_job": 4, "shredding": 5, "poster": 6,
	"web_order": 6, "tshirt": 7, "business_cards": 9, "stickers": 10, "large_format": 11, "banner": 13, "business": 15, "booklets": 17,
}
const JOB_NAME := {
	"ship": "Shipping", "passport_photos": "Passport photos",
	"large_job": "Big copy jobs", "shredding": "Shredding", "poster": "Laminated posters", "web_order": "Web orders",
	"tshirt": "Custom T-shirts", "business_cards": "Business cards", "large_format": "Large prints",
	"banner": "Vinyl banners", "business": "Business clients", "stickers": "Stickers", "booklets": "Coil-bound booklets",
}
## The machine a job can't be done without: corporate sends you the customers either way.
const NEEDS := {
	"passport_photos": "camera", "shredding": "shredder", "tshirt": "heat_press", "business_cards": "card_machine",
	"large_format": "wide_printer", "banner": "wide_printer", "stickers": "sticker_cutter", "booklets": "coil_binder",
}


static func day_plan(day: int) -> Dictionary:
	if day <= DAYS.size():
		return DAYS[maxi(0, day - 1)]
	var past := day - DAYS.size()
	var out := {}
	for k in GROWTH:
		var v: float = DAYS[-1][k] + GROWTH[k] * past
		out[k] = maxf(v, LIMIT[k]) if GROWTH[k] < 0 else minf(v, LIMIT[k])
		if k != "patience":
			out[k] = int(out[k])
	return out


## The kinds of job that start on this very day.
static func new_jobs(day: int) -> Array:
	return STARTS.keys().filter(func(k): return STARTS[k] == day)


static func event_chance(day: int) -> float:
	return clampf((day - 2) * 0.17, 0.0, EVENTS.chance)


static func smudge_chance(day: int) -> float:
	return clampf((day - 3) * 0.02, 0.0, SMUDGE_CHANCE)


const MIX := {
	"quick_copies": 7, "large_job": 3, "poster": 2, "ship": 3, "dropoff": 2, "order_pickup": 0,
	"package_pickup": 2, "complaint": 0, "business": 0, "web_order": 2,
	"business_cards": 2, "large_format": 2,
	"banner": 1, "tshirt": 2, "passport_photos": 2, "shredding": 2, "stickers": 2, "booklets": 2,
}

# ---------- what makes one day different from the next ----------

## Special days: announced the evening before. mix multiplies how often a kind of job comes in; customers, patience and
## tips multiply the day's own. for_job: only once that job has started and you have its machine.
const SPECIALS := [
	{"id": "rain", "name": "Rainy day", "icon": "rain", "from": 4, "text": "Fewer people, and nobody's in a rush to go back outside.", "customers": 0.8, "patience": 1.35},
	{"id": "shipping", "name": "Shipping rush", "icon": "ground", "from": 4, "for_job": "ship", "text": "Everyone's mailing something. Boxes, boxes, boxes.", "mix": {"ship": 5.0, "dropoff": 3.0, "package_pickup": 2.0}},
	{"id": "school", "name": "School projects", "icon": "staple", "from": 5, "for_job": "large_job", "text": "They're all due tomorrow. Copies and posters all day.", "mix": {"quick_copies": 2.0, "large_job": 3.0, "poster": 4.0}},
	{"id": "travel", "name": "Travel season", "icon": "passport", "from": 5, "for_job": "passport_photos", "text": "Half the town needs a passport photo.", "mix": {"passport_photos": 8.0}},
	{"id": "cleaning", "name": "Spring cleaning", "icon": "shred", "from": 6, "for_job": "shredding", "text": "People found boxes in the attic. Feed the shredder.", "mix": {"shredding": 8.0}},
	{"id": "game", "name": "The big game", "icon": "transfer", "from": 8, "for_job": "tshirt", "text": "Everybody wants a team shirt.", "mix": {"tshirt": 6.0, "banner": 3.0, "stickers": 2.0}},
	{"id": "fair", "name": "Street fair", "icon": "star", "from": 6, "text": "A crowd outside, and they're in a good mood. Tips are doubled.", "customers": 1.2, "tips": 2.0},
	{"id": "market", "name": "Makers market", "icon": "sticker", "from": 11, "for_job": "stickers", "text": "Every stall wants stickers and cards.", "mix": {"stickers": 6.0, "business_cards": 4.0}},
]
const SPECIAL_CHANCE := {"usual": 0.6, "new_job": 0.3}

## Corporate looks out the window too: a quiet day has a smaller goal (a busy one doesn't have a bigger one).
static func goal_for(goal: int, sp: Dictionary) -> int:
	return roundi(goal * minf(1.0, sp.get("customers", 1.0)) / 500.0) * 500


## What people say about you (the average of your last reviews) brings people in, or keeps them away. customers and
## tips multiply the day's own. The first row you reach counts.
const WORD_OF_MOUTH := {"last": 15, "at_least": 5, "rows": [
	{"stars": 4.5, "customers": 1.15, "tips": 1.25, "text": "Everyone's talking about you. More customers, better tips."},
	{"stars": 4.0, "customers": 1.08, "tips": 1.1, "text": "People like this place. A few more customers."},
	{"stars": 3.0, "customers": 1.0, "tips": 1.0, "text": "People think it's fine."},
	{"stars": 0.0, "customers": 0.85, "tips": 0.9, "text": "Word's gotten around, and not in a good way. Fewer customers."},
]}

## Regulars (data/regulars.json): a heart for every good visit. At the last one they bring you something, and from
## then on they're a friend: patient, and they always tip.
const REGULARS := {"hearts": 5, "chance": 0.85, "second_from": 9, "second_chance": 0.6, "rest_days": 2, "patience": 1.25, "friend_patience": 1.6, "friend_tip": 500}

## Great work in a row: each one adds to the next tip. Sloppy work or a walkout ends it. Good work keeps it.
const STREAK := {"per": 0.1, "most": 10}

## A star each for: making the goal, letting nobody down, and great work on this share of the hands-on jobs.
const DAY_STARS := {"great_share": 0.5, "xp": 10}

## Buying the shop from corporate: how you win. After that it's yours: no goals to answer for, no strikes.
const BUYOUT := 1200000


const EVENTS := {
	"chance": 0.85, "window": [0.15, 0.7],
	"weights": {"printer_jam": 3, "copier_dies": 2, "card_reader_down": 2, "box_rips": 2, "wifi_drop": 2},
	"wifi_outage": 20, "reader_restart": 5, "router_restart": 4, "unhandled_heat": 8,
}

const RESPOND_MINUTES := {"take": 2, "rush": 2, "self_serve": 1, "turn_away": 1, "ignore": 1}

const MOOD := {"start": 1, "fed_up": -1, "late": -1, "turned_away": -1, "ignored": -1, "bad_work": -2}

## Talking to people (Talk): how often someone you've met comes back, how often they remark on what's going on, and
## what saying the right thing is worth (they'll wait longer, and tip a bit more). There's no wrong thing to say.
const TALK := {"back": 0.3, "back_after_days": 2, "faces": 24, "aside": 0.4, "patience": 1.25, "tip": 1.25}

const PAYS_CASH := 0.35
const ASK_AGAIN_PATIENCE := 3
const ANSWER_WITHIN := 16

const GIVE_UP := {
	"quick_copies": 25, "large_job": 35, "poster": 30, "ship": 25, "dropoff": 20, "order_pickup": 30,
	"package_pickup": 25, "self_serve_help": 25, "complaint": 25, "business_cards": 30, "large_format": 30,
	"business": 25, "banner": 30, "tshirt": 30, "passport_photos": 20, "shredding": 25,
	"stickers": 30, "booklets": 30,
}
const BUSY_PATIENCE := 0.5
const BUSY_PATIENCE_BUSINESS := 0.75
const PATIENCE_STAGES := {"annoyed": 0.4, "angry": 0.75}

const LATEST_ASK := 15
const PICKUP_AFTER := [35, 80]
const STANDARD_LEAD := 35
const RUSH_BUFFER := 15

const TIMING := {
	"business_cards": {"wait": 0.0, "back": 0.6, "tomorrow": 0.4, "wait_in": [0, 0], "back_in": [50, 100]},
	"large_format": {"wait": 0.0, "back": 0.5, "tomorrow": 0.5, "wait_in": [0, 0], "back_in": [60, 110]},
	"quick_copies": {"wait": 1.0, "back": 0.0, "tomorrow": 0.0, "wait_in": [40, 70], "back_in": [0, 0]},
	"large_job": {"wait": 0.35, "back": 0.45, "tomorrow": 0.2, "wait_in": [40, 70], "back_in": [50, 100]},
	"poster": {"wait": 0.6, "back": 0.4, "tomorrow": 0.0, "wait_in": [36, 60], "back_in": [45, 90]},
	"business": {"wait": 0.0, "back": 0.4, "tomorrow": 0.6, "wait_in": [0, 0], "back_in": [80, 120]},
	"banner": {"wait": 0.0, "back": 0.6, "tomorrow": 0.4, "wait_in": [0, 0], "back_in": [60, 110]},
	"tshirt": {"wait": 0.3, "back": 0.5, "tomorrow": 0.2, "wait_in": [40, 70], "back_in": [50, 100]},
	"stickers": {"wait": 0.4, "back": 0.5, "tomorrow": 0.1, "wait_in": [40, 70], "back_in": [50, 100]},
	"booklets": {"wait": 0.2, "back": 0.6, "tomorrow": 0.2, "wait_in": [40, 70], "back_in": [50, 100]},
}


const REACTIONS := {
	"go_alone": 0.45, "accept_self_serve": {"wait": 1.0, "back": 0.6, "tomorrow": 0.6},
	"balk_instead": {"standard": 4, "self_serve": 3, "leave": 2}, "accept_later": 0.55,
}

const WORTH_MIN_CENTS := 400
const SMUDGE_CHANCE := 0.12

## How unhappy corporate is, 0 to 100. End a day at strike_at or over and it's a strike (two at double_at). The third
## strike and they pull your franchise: that's the end of the shop. Good days in a row take one back.
const HEAT := {
	"complaint": 4, "ignore": 3, "walkout": 7, "late": 4, "unfinished": 5, "lost_sale": 3, "lost_big_sale": 2,
	"big_sale_cents": 4000, "flag": 8, "no_machine": 5, "missed_goal": 35, "goal_beaten": 5,
	"overnight_cool": 0.6, "clean_day_cool": 8, "warn_at": 30,
	"strike_at": 60, "double_at": 95, "after_strike": 15, "strikes": 3, "good_days_clear": 3,
}


const COMPLAINT_CHANCE := {"happy": 0.0, "neutral": 0.02, "angry": 0.85}
const COMPLAINT_SAME_DAY := 0.5
const COMPLAINT_DELAY := [15, 40]

const FLAGS := {"damaged_box_days": [1, 2], "smudge_same_day": 0.5, "smudge_delay": [30, 60], "morning_at": [8, 45]}

const FINISH := {
	"staple": {"base": 1.0, "per_copy": 0.05, "per_sheet": 0.0},
	"cut": {"base": 3.0, "per_copy": 0.0, "per_sheet": 1.0 / 150.0},
	"laminate": {"base": 2.0, "per_copy": 0.0, "per_sheet": 1.5},
	"grommets": {"base": 2.0, "per_copy": 2.0, "per_sheet": 0.0},
	"press": {"base": 1.0, "per_copy": 1.5, "per_sheet": 0.0},
	"weed": {"base": 1.0, "per_copy": 0.4, "per_sheet": 0.0},
	"coil": {"base": 1.0, "per_copy": 0.6, "per_sheet": 0.0},
}

const BUSINESS := {"per_day": {"0": 2, "1": 6, "2": 2}, "window": [0.08, 0.7], "lost_heat": 10}

const SURVEY := {"chance": 0.03, "bad_heat": 6, "good_heat": -2}


const THOUGHTS := {"cooldown": 15, "shown_for": 8}

## Who people are (Person). Everyone has a manner of speaking and up to three traits, each with a strength from 0 to 1.
## `purse` is how freely ordinary people spend on extras: the most extra they'll pay is purse * (extra_cents + the
## price * extra_share).
const NATURE := {
	"how_many": {"0": 35, "1": 40, "2": 20, "3": 5},
	"weights": {"cheap": 3, "hurried": 3, "chatty": 3, "lost": 2, "patient": 2, "picky": 2, "generous": 1.5, "handy": 1.5, "hands_off": 1},
	"clash": [["cheap", "generous"], ["hurried", "patient"], ["hurried", "chatty"], ["handy", "hands_off"], ["handy", "lost"], ["patient", "picky"]],
	"purse": [0.1, 1.5], "extra_cents": 400, "extra_share": 0.25,
}

## What each trait does, from its mildest to its strongest. `words` is what the player sees: a little, plainly, a lot.
## Everything multiplies what's usual: patience, purse (extras they'll pay), tips, self_serve (say yes when you send them),
## alone (walk straight to the copier), stuck (need help there), later (accept a later time), care (how good the work
## has to be: more is fussier). `talk` is minutes at the counter.
const TRAITS := {
	"cheap": {"words": ["careful with money", "cheap", "a total cheapskate"], "purse": [0.65, 0.12], "tips": [0.85, 0.35], "alone": [1.1, 1.6]},
	"generous": {"words": ["kind", "generous", "a big tipper"], "purse": [1.6, 4.0], "tips": [1.2, 2.0], "care": [0.98, 0.92]},
	"hurried": {"words": ["a little rushed", "in a hurry", "frantic"], "patience": [0.98, 0.72], "later": [0.9, 0.3], "purse": [1.0, 1.4]},
	"patient": {"words": ["easygoing", "patient", "in no hurry at all"], "patience": [1.1, 1.6], "later": [1.15, 1.8], "care": [0.97, 0.88]},
	"chatty": {"words": ["friendly", "chatty", "never stops talking"], "patience": [1.02, 1.25], "talk": [0.0, 2.0]},
	"lost": {"words": ["a bit unsure", "confused", "completely lost"], "talk": [0.0, 2.0], "self_serve": [0.85, 0.25], "alone": [0.7, 0.1], "stuck": [2.0, 7.0]},
	"picky": {"words": ["particular", "picky", "a perfectionist"], "care": [1.01, 1.06], "tips": [1.1, 1.6], "self_serve": [0.95, 0.7]},
	"handy": {"words": ["good with machines", "handy", "a copier expert"], "alone": [1.3, 2.2], "stuck": [0.5, 0.0]},
	"hands_off": {"words": ["not a machine person", "hands-off", "won't touch a machine"], "self_serve": [0.6, -0.15], "alone": [0.3, 0.0], "stuck": [2.0, 5.0]},
}

const MACHINES := {"cards": {"warmup": 3.0, "per_minute": 100.0}, "wide": {"warmup": 3.0, "minutes_each": 6.0}}

const PRINTER := {"warmup": 1.0, "sheets_per_minute": 30.0, "paper_out_chance": 0.35, "paper_out_sheets": [40, 400]}

const SHIPPING := {
	"truck_arrives": 0.78, "truck_waits": 18, "truck_waits_max": 35, "shelf_start": [3, 4], "deliveries": [2, 4],
	"shelf_max": 6, "weight_lb": [1, 30], "service_weights": {"ground": 6, "two_day": 3, "overnight": 1},
	"box_max_lb": {"small": 5, "medium": 20},
}
const SHIP_RATE := {
	"ground": {"base": 1100, "per_lb": 90}, "two_day": {"base": 2400, "per_lb": 220},
	"overnight": {"base": 4200, "per_lb": 380},
}
const POSTAGE_CUT := 0.1
const PACKING_FEE := {"small": 600, "medium": 1000, "large": 1600}

const PRINT_REQUESTS := {
	"business_cards": {"item": "business cards", "originals": [1, 1], "copies": [1, 4], "copies_step": 250, "color_chance": 0.85, "media": {"business_card": 1}, "duplex_chance": 0.5, "finishing": {"none": 1}},
	"large_format": {"item": "large print", "originals": [1, 1], "copies": [1, 3], "copies_step": 1, "color_chance": 0.9, "media": {"large_format": 1}, "duplex_chance": 0.0, "finishing": {"none": 1}},
	"business": {"item": "brochure", "originals": [2, 6], "copies": [60, 160], "copies_step": 1, "color_chance": 0.85, "media": {"letter": 3, "cardstock": 3, "tabloid": 2}, "duplex_chance": 0.6, "finishing": {"cut": 3, "staple": 3}},
	"quick_copies": {"item": "document", "originals": [1, 6], "copies": [2, 15], "copies_step": 1, "color_chance": 0.2, "media": {"letter": 9, "legal": 1}, "duplex_chance": 0.3, "finishing": {"none": 7, "staple": 3}},
	"large_job": {"item": "handout", "originals": [2, 6], "copies": [15, 40], "copies_step": 1, "color_chance": 0.3, "media": {"letter": 6, "cardstock": 2, "tabloid": 2}, "duplex_chance": 0.5, "finishing": {"none": 3, "staple": 4, "cut": 3}},
	"banner": {"item": "banner", "originals": [1, 1], "copies": [1, 2], "copies_step": 1, "color_chance": 0.95, "media": {"banner": 1}, "duplex_chance": 0.0, "finishing": {"grommets": 1}},
	"tshirt": {"item": "T-shirt", "originals": [1, 1], "copies": [1, 6], "copies_step": 1, "color_chance": 0.8, "media": {"transfer": 1}, "duplex_chance": 0.0, "finishing": {"press": 1}},
	"stickers": {"item": "sticker sheet", "originals": [1, 1], "copies": [2, 8], "copies_step": 1, "color_chance": 0.95, "media": {"sticker": 1}, "duplex_chance": 0.0, "finishing": {"weed": 1}},
	"booklets": {"item": "booklet", "originals": [8, 20], "copies": [2, 6], "copies_step": 1, "color_chance": 0.4, "media": {"letter": 1}, "duplex_chance": 0.6, "finishing": {"coil": 1}},
	"poster": {"item": "poster", "originals": [1, 1], "copies": [1, 4], "copies_step": 1, "color_chance": 0.9, "media": {"tabloid": 1}, "duplex_chance": 0.0, "finishing": {"laminate": 1}},
}

const FULL_SERVICE := {"service_fee_cents": 200, "service_fee_under_cents": 1000, "rush_rate": 0.25, "rush_min_cents": 200}
const SELF_SERVE := {"help_chance": 0.06, "setup_minutes": 5.0, "sides_per_minute": 20.0, "max_minutes": 20.0}
const SELF_SERVE_PER_SIDE := {"bw": {"letter": 10, "legal": 12, "tabloid": 20}, "color": {"letter": 45, "legal": 52, "tabloid": 90}}
const PRICE_PER_SIDE := {"bw": {"letter": 15, "legal": 18, "tabloid": 30}, "color": {"letter": 59, "legal": 69, "tabloid": 118}}
const CARDSTOCK_UPCHARGE := 20
const BUSINESS_CARDS := {"per_250": {"bw": 1500, "color": 2500}, "double_sided_per_250": 800, "box_of": 250}
const LARGE_FORMAT_EACH := {"bw": 2500, "color": 4500}
const BANNER_EACH := {"bw": 4500, "color": 6500}  # a 3x6 ft vinyl banner, grommets included
const TSHIRT_EACH := {"bw": 1800, "color": 2500}  # shirt, transfer and pressing
const STICKER_EACH := {"bw": 600, "color": 900}  # a sheet, cut and peeled
const PASSPORT_CENTS := 1699  # two photos
const SHRED_PER_LB := 150
const PACKAGE_FEE := 300  # what the carrier pays you for each drop-off or pickup
const SHREDDING := {"weight_lb": [4, 20], "lb_per_minute": 4.0, "jam_minutes": 3.0}

## How forgiving each mini-game is. The point is the fun of doing it, not the challenge: a little care gets a good
## result, perfect is a bonus. zone: share of the timing bar that's green (gold is the middle third). speed: sweeps a
## second (it speeds up by ramp per hit). tolerance: px off the line before a cut counts as wobbly.
const MINIGAMES := {
	"staple": {"zone": 0.22, "speed": 0.9, "ramp": 0.12, "near_miss": false},  # (the owner likes it as it is)
	"laminate": {"zone": 0.26, "speed": 0.85},
	"grommet": {"zone": 0.28, "speed": 0.75},
	"whack": {"zone": 0.32, "speed": 0.75},
	"timing_ramp": 0.04,
	"cut_tolerance": 26.0,
	"photo_cut_tolerance": 22.0,
	"tape_tolerance": 26.0,
	"coil": {"turns": 5.0, "too_fast": 3.4},  # (turns of the crank per booklet, and turns a second before it kinks)
	"peel": {"brush": 34.0, "per_lift": 0.06},  # (how wide you rub, and what letting go in the middle costs)
}

## How well hands-on work went (0..1, from the mini-games). Skill never blocks a job: it decides how it turns out.
## Great work gets a tip and a happy customer; sloppy work gets an unhappy one (and maybe a complaint).
const QUALITY := {
	"tip_at": 0.9, "tip_rate": 0.15, "tip_min": 100, "sloppy_below": 0.45, "sloppy_mood": -1, "great_mood": 1,
	"photo_bad_below": 0.5, "tape_fail_below": 0.35, "bot": [0.55, 1.0],
}
const FINISHING_PRICE := {"staple": 0, "cut_per_250_sheets": 150, "laminate_sheet": 200, "coil_copy": 700}

const PRINT_KINDS := ["quick_copies", "large_job", "poster", "business", "business_cards", "large_format", "banner", "tshirt", "stickers", "booklets"]


## Store reviews: how many customers bother to write one. The stars come from how their visit went (Sim._maybe_review).
const REVIEWS := {"chance": 0.45, "keep": 60}

# ---------- progression: you own the shop ----------

## What you start with, and how experience works. The day's sales are yours to spend.
const PROGRESSION := {
	"start_cash": 10000,
	"xp_served": 10,  # per customer served
	"xp_great": 5,  # extra per great job (a tip)
	"xp_per_level": 60,  # the next level takes this times your level
}

## Machines: each one is a job you can't do without it (NEEDS). They stand in the shop once you've bought them.
const MACHINE_SHOP := [
	{"id": "camera", "name": "Camera and backdrop", "cost": 6000, "text": "Passport photos."},
	{"id": "shredder", "name": "Shredder", "cost": 9000, "text": "Shredding, by the box."},
	{"id": "heat_press", "name": "Heat press", "cost": 18000, "text": "Custom T-shirts."},
	{"id": "card_machine", "name": "Card machine", "cost": 25000, "text": "Business cards."},
	{"id": "sticker_cutter", "name": "Sticker cutter", "cost": 14000, "text": "Stickers. Peeling them is the best part."},
	{"id": "wide_printer", "name": "Wide-format printer", "cost": 35000, "text": "Large prints and vinyl banners."},
	{"id": "coil_binder", "name": "Coil binder", "cost": 20000, "text": "Coil-bound booklets."},
]

## Equipment you can buy between days. Each turns on a perk (see Game.perks() and where each perk is read).
const EQUIPMENT := [
	{"id": "comfy_shoes", "name": "Comfy shoes", "cost": 5000, "text": "Walk 30% faster.", "perk": {"walk_speed": 1.3}},
	{"id": "electric_stapler", "name": "Electric stapler", "cost": 6000, "text": "A much bigger sweet spot when stapling.", "perk": {"staple_zone": 1.6}},
	{"id": "card_reader", "name": "Reliable card reader", "cost": 8000, "text": "The card reader never goes down.", "perk": {"no_reader_down": true}},
	{"id": "cutter_rail", "name": "Straight-edge cutter", "cost": 10000, "text": "A rail pulls your cuts onto the line.", "perk": {"cut_assist": 0.6}},
	{"id": "photo_light", "name": "Photo light", "cost": 12000, "text": "People hold still and stop blinking.", "perk": {"photo_steady": true}},
	{"id": "big_shredder", "name": "Shredder upgrade", "cost": 15000, "text": "Runs cool. Jams are rare.", "perk": {"shred_heat": 0.5}},
	{"id": "press_timer", "name": "Press timer", "cost": 18000, "text": "Wider green zone, and it heats more steadily.", "perk": {"press_zone": 1.6}},
	{"id": "fast_printer", "name": "Faster printer", "cost": 25000, "text": "Prints 70% faster.", "perk": {"printer_speed": 1.7}},
]

## More of what you have, for when people are waiting on each other: each adds a spot at a station (room), and a second
## printer, card machine or wide printer runs its own orders too (lane). own: only fits once you've bought the shop and
## knocked through the wall (the "wing" itself only needs the shop to be yours). Where they stand is World.EXTRAS.
const SPACE := [
	{"id": "computer_2", "name": "Second computer", "room": "computer", "cost": 30000, "text": "Two people can enter orders at once."},
	{"id": "tools_2", "name": "Second set of tools", "room": "finishing", "cost": 30000, "text": "Two people can work at the finishing table."},
	{"id": "printer_2", "name": "Second printer", "room": "printer", "lane": "printer", "cost": 50000, "text": "Two orders print at once, even when one jams."},
	{"id": "register_3", "name": "Third register", "room": "counter", "cost": 40000, "text": "Three people can help customers at once."},
	{"id": "wing", "name": "Expand the shop", "cost": 400000, "text": "Knock through the wall: a whole back room, for more machines and more people."},
	{"id": "register_4", "name": "Fourth register", "room": "counter", "cost": 90000, "own": true, "text": "The whole length of the counter, open."},
	{"id": "computer_3", "name": "Third computer", "room": "computer", "cost": 70000, "own": true, "text": "Its own desk, in the back room."},
	{"id": "table_2", "name": "Second worktable", "room": "finishing", "cost": 90000, "own": true, "text": "A whole second finishing table."},
	{"id": "printer_3", "name": "Third printer", "room": "printer", "lane": "printer", "cost": 120000, "own": true, "text": "Another full-size printer."},
	{"id": "press_2", "name": "Second heat press", "room": "press", "cost": 60000, "own": true, "text": "Two people can press shirts at once."},
	{"id": "shredder_2", "name": "Second shredder", "room": "shredder", "cost": 40000, "own": true, "text": "Twice the shredding."},
	{"id": "wide_2", "name": "Second wide printer", "lane": "wide", "cost": 90000, "own": true, "text": "Two banners print at once."},
	{"id": "cards_2", "name": "Second card machine", "lane": "cards", "cost": 60000, "own": true, "text": "Two boxes of cards at once."},
]
## Things the shop used to sell (every shop has two registers now): what you paid comes back.
const NO_LONGER_SOLD := {"register_2": 15000, "packing_2": 25000, "bench_2": 70000}
## How many people fit at each station before you buy more. Two registers, so your first hire always helps; after that
## it's more people sharing the same things, until it catches up with you.
const ROOM := {"counter": 2, "computer": 1, "finishing": 1, "shipping": 2, "press": 1, "shredder": 1, "photo": 1, "printer": 2, "shelf": 3, "self_serve": 2}

## People you can hire. They do everything you do, start to finish, beside you: they take the next thing nobody's on.
## Pay once. level is how good they are when they start (STAFF_LEVELS); best is the station they're quicker at and
## drift toward. own: they need the back room. (Sim.run_staff does the working.)
const STAFF := [
	{"id": "cashier", "name": "Jules", "best": "counter", "level": 1, "cost": 20000, "about": "Knows everyone in town.",
		"look": {"skin": "skin2", "hair": "ink", "style": 2, "extra": "none"}},
	{"id": "clerk", "name": "Brody", "best": "shipping", "level": 1, "cost": 45000, "about": "Moves slowly. Never drops a box.",
		"look": {"skin": "skin0", "hair": "orange", "style": 0, "extra": "cap"}},
	{"id": "desk", "name": "Corinne", "best": "computer", "level": 2, "cost": 130000, "about": "Reads every email twice.",
		"look": {"skin": "skin4", "hair": "grey", "style": 3, "extra": "glasses"}},
	{"id": "finisher", "name": "Walt", "best": "finishing", "level": 3, "cost": 260000, "about": "Folds napkins into perfect thirds.",
		"look": {"skin": "skin3", "hair": "grey", "style": 5, "extra": "beard"}},
	{"id": "printer", "name": "Nadia", "best": "printer", "level": 2, "cost": 200000, "own": true, "about": "Can hear a paper jam coming.",
		"look": {"skin": "skin1", "hair": "wood_d", "style": 1, "extra": "none"}},
	{"id": "press", "name": "Theo", "best": "press", "level": 3, "cost": 350000, "own": true, "about": "Irons everything. Even socks.",
		"look": {"skin": "skin4", "hair": "ink", "style": 0, "extra": "glasses"}},
]
## What each level is like. pace: times how long your hands would take. quality: how their work turns out. train: what
## it costs to get someone up to this level. customers, at_once, goal: a shop with more hands gets sent more people, and
## more is expected of it (all of these are for the person, not on top of the level before).
const STAFF_LEVELS := [
	{"name": "Trainee", "pace": 1.4, "quality": [0.5, 0.8], "about": "Slow, and it shows.", "train": 0, "customers": 4, "at_once": 2, "goal": 5000},
	{"name": "Associate", "pace": 1.15, "quality": [0.6, 0.92], "about": "Steady hands.", "train": 40000, "customers": 5, "at_once": 2, "goal": 7000},
	{"name": "Senior", "pace": 1.0, "quality": [0.75, 1.0], "about": "As good as you.", "train": 90000, "customers": 7, "at_once": 3, "goal": 10000},
	{"name": "Expert", "pace": 0.8, "quality": [0.88, 1.0], "about": "Fast, and nearly perfect.", "train": 180000, "customers": 9, "at_once": 4, "goal": 14000},
]
## Quicker at their best station. And whatever your arrow points at is yours for a while before anyone else takes it.
const STAFF_BEST := 0.75
## Ticks to walk over to another station.
const STAFF_WALK := 0.5
const DIBS := 9.0
## About how many ticks a step takes someone's hands, on top of its own time. Anything not here is "other".
const HANDS := {
	"talk": 1.0, "respond": 1.5, "enter_order": 5.0, "send_job": 0.5, "collect": 2.0, "trim": 5.0, "finish": 4.5, "roll": 3.5,
	"grommets": 5.0, "press": 5.0, "bag": 2.0, "pack": 4.0, "tape": 3.0, "weigh": 1.5, "label": 3.5, "take_photo": 4.5,
	"cut_photos": 4.5, "shred": 6.0, "clear_jam": 4.5, "fix_copier": 4.0, "other": 2.0,
}
## The most people corporate sends one shop in a day, whoever works there: what the original room can take. Your own
## shop goes by what you make of it, and a bigger one gets noticed.
const MOST := {"corporate": 46, "own": 56, "wing": 90}
const WING := {"customers": 8, "at_once": 4}


## How a day goes for this shop: the day's plan, the people who work there, the kind of day, and what people say.
static func plan_for(day: int, hired: Dictionary, sp: Dictionary, word: Dictionary, independent := false, wing := false) -> Dictionary:
	var plan := day_plan(day).duplicate()
	for id in hired:
		var lv: Dictionary = STAFF_LEVELS[int(hired[id]) - 1]
		for k in ["customers", "at_once", "goal"]:
			plan[k] += lv[k]
	if wing:
		plan.customers += WING.customers
		plan.at_once += WING.at_once
	var most: int = MOST.wing if wing else (MOST.own if independent else MOST.corporate)
	plan["full"] = plan.customers >= most  # (as many as the place can take)
	plan.customers = mini(plan.customers, most)
	plan.customers = maxi(3, roundi(plan.customers * sp.get("customers", 1.0) * word.get("customers", 1.0)))
	plan.patience *= sp.get("patience", 1.0)
	plan.goal = goal_for(plan.goal, sp)
	return plan


## Skills: one point a level.
const SKILLS := [
	{"id": "order_entry", "name": "Order entry", "text": "Orders fill themselves in correctly on the computer.", "perk": {"auto_order": true}},
	{"id": "label_pro", "name": "Label pro", "text": "The right shipping service picks itself.", "perk": {"auto_label": true}},
	{"id": "quick_hands", "name": "Quick hands", "text": "The clock runs 20% slower while you're working.", "perk": {"work_speed": 0.8}},
	{"id": "people_person", "name": "People person", "text": "Customers wait 25% longer before they get annoyed.", "perk": {"patience": 1.25}},
	{"id": "perfectionist", "name": "Perfectionist", "text": "Tips start at 80% quality instead of 90%, and they're bigger.", "perk": {"tip_at": 0.8, "tip_rate": 0.2}},
	{"id": "steady_hands", "name": "Steady hands", "text": "Every timing bar's green zone is 30% wider.", "perk": {"timing_zone": 1.3}},
	{"id": "good_boss", "name": "Good boss", "text": "Everyone who works for you is 25% faster.", "perk": {"staff_speed": 0.75}},
]


static func entry(list: Array, id: String) -> Dictionary:
	for x in list:
		if x.id == id:
			return x
	return {}
