class_name Cfg
extends RefCounted
## Tuning numbers, ported from client/src/sim/config.ts. Balance the game by editing this file.
## Time is game minutes (9:00 AM to 5:00 PM is 480). Money is integer cents.

const OPEN_HOUR := 9
const DAY_LENGTH := 480

## Game minutes per real second: the speeds you can pick (1x, 2x, 4x), and how it bends by what's going on.
const CLOCK := {"speeds": [1.5, 3.0, 6.0], "deciding": 0.35, "talking": 0.0, "quiet": 4.0, "overtime": 0.5}

const CLOSING := {
	"linger_chance": 0.2, "on_time_grace": 15, "on_time_reward": 6, "overtime_heat_per_10": 1,
	"left_undone_heat": 4, "sent_home_after": 240, "due_buffer": 30, "overtime_line_every": 30,
}

const DIRECTOR := {
	"floor": 1, "ceiling": 3, "behind_buffer": 10, "per_day": [6, 12], "work_budget": [110, 190],
	"first_arrival": [2, 5], "jitter": [0.6, 1.4], "interleave": 3,
	"quick": ["dropoff", "package_pickup", "order_pickup"],
	"multi_step": ["large_job", "poster", "ship"], "multi_step_per_day": 0.05, "multi_step_max": 1.0,
	"truck_hold": 30,
}

const MIX := {
	"quick_copies": 5, "large_job": 3, "poster": 2, "ship": 3, "dropoff": 2, "order_pickup": 0,
	"package_pickup": 2, "self_serve_help": 2, "complaint": 0, "business": 0, "web_order": 2,
	"business_cards": 2, "large_format": 2,
	"banner": 1, "tshirt": 2, "passport_photos": 2, "shredding": 2,
}

const WORK_COST := {
	"quick_copies": 10, "large_job": 22, "poster": 18, "ship": 14, "dropoff": 3, "order_pickup": 0,
	"package_pickup": 4, "self_serve_help": 5, "complaint": 0, "business": 30, "business_cards": 8,
	"large_format": 20, "web_order": 12, "banner": 24, "tshirt": 16, "passport_photos": 8, "shredding": 8,
}

const EASE_IN := {"event_chance": [0.0, 0.35, 0.5], "smudge": [0.0, 0.05, 0.08]}

const EVENTS := {
	"chance": 0.85, "window": [0.15, 0.7],
	"weights": {"printer_jam": 3, "copier_dies": 2, "card_reader_down": 2, "box_rips": 2, "wifi_drop": 2},
	"wifi_outage": 45, "reader_restart": 5, "router_restart": 4, "unhandled_heat": 8,
}

const RESPOND_MINUTES := {"take": 2, "rush": 2, "self_serve": 1, "turn_away": 1, "ignore": 1}

const MOOD := {"start": 1, "fed_up": -1, "late": -1, "turned_away": -1, "ignored": -1, "bad_work": -2}

const PAYS_CASH := 0.35
const ASK_AGAIN_PATIENCE := 3
const ANSWER_WITHIN := 8

const GIVE_UP := {
	"quick_copies": 25, "large_job": 35, "poster": 30, "ship": 25, "dropoff": 20, "order_pickup": 30,
	"package_pickup": 25, "self_serve_help": 25, "complaint": 25, "business_cards": 30, "large_format": 30,
	"business": 25, "banner": 30, "tshirt": 30, "passport_photos": 20, "shredding": 25,
}
const BUSY_PATIENCE := 0.5
const BUSY_PATIENCE_BUSINESS := 0.75
const PATIENCE_STAGES := {"annoyed": 0.4, "angry": 0.75}
const PATIENCE_RAMP := {"per_day": 0.01, "min": 0.8}

const LATEST_ASK := 20
const PICKUP_AFTER := [60, 180]
const STANDARD_LEAD := 60
const RUSH_BUFFER := 35

const TIMING := {
	"business_cards": {"wait": 0.0, "back": 0.6, "tomorrow": 0.4, "wait_in": [0, 0], "back_in": [90, 240]},
	"large_format": {"wait": 0.0, "back": 0.5, "tomorrow": 0.5, "wait_in": [0, 0], "back_in": [150, 300]},
	"quick_copies": {"wait": 1.0, "back": 0.0, "tomorrow": 0.0, "wait_in": [50, 90], "back_in": [0, 0]},
	"large_job": {"wait": 0.35, "back": 0.45, "tomorrow": 0.2, "wait_in": [45, 90], "back_in": [90, 240]},
	"poster": {"wait": 0.6, "back": 0.4, "tomorrow": 0.0, "wait_in": [30, 60], "back_in": [60, 180]},
	"business": {"wait": 0.0, "back": 0.4, "tomorrow": 0.6, "wait_in": [0, 0], "back_in": [240, 420]},
	"banner": {"wait": 0.0, "back": 0.6, "tomorrow": 0.4, "wait_in": [0, 0], "back_in": [120, 300]},
	"tshirt": {"wait": 0.3, "back": 0.5, "tomorrow": 0.2, "wait_in": [45, 80], "back_in": [90, 240]},
}

const REACTIONS := {
	"go_alone": 0.2, "accept_self_serve": 0.65, "service_fee_balk": 0.25, "rush_balk": 0.3,
	"balk_instead": {"standard": 4, "self_serve": 3, "leave": 2}, "accept_later": 0.55,
}

const WORTH_MIN_CENTS := 400
const SMUDGE_CHANCE := 0.12

const HEAT := {
	"complaint": 4, "ignore": 2, "walkout": 6, "late": 4, "unfinished": 6, "lost_sale": 2, "lost_big_sale": 1,
	"big_sale_cents": 4000, "flag": 8, "overnight_cool": 0.6, "clean_day_cool": 10, "warn_at": 30,
	"write_up_at": 70, "write_up_relief": 25, "write_ups_to_fire": 3,
}

const COMPLAINT_CHANCE := {"happy": 0.0, "neutral": 0.02, "angry": 0.85}
const COMPLAINT_SAME_DAY := 0.5
const COMPLAINT_DELAY := [30, 90]

const FLAGS := {"damaged_box_days": [1, 2], "smudge_same_day": 0.5, "smudge_delay": [60, 150], "morning_at": [15, 90]}

const FINISH := {
	"staple": {"base": 1.0, "per_copy": 0.05, "per_sheet": 0.0},
	"cut": {"base": 3.0, "per_copy": 0.0, "per_sheet": 1.0 / 150.0},
	"laminate": {"base": 2.0, "per_copy": 0.0, "per_sheet": 1.5},
	"grommets": {"base": 2.0, "per_copy": 2.0, "per_sheet": 0.0},
	"press": {"base": 1.0, "per_copy": 1.5, "per_sheet": 0.0},
}

const BUSINESS := {"per_day": {"0": 2, "1": 6, "2": 2}, "window": [0.08, 0.8], "lost_heat": 10}
const SURVEY := {"chance": 0.03, "bad_heat": 6, "good_heat": -2}
const SALES := {"target_cents": 25000, "shortfall_heat_per_25": 1, "strong_day_cents": 50000, "strong_day_cool": 3}

const THOUGHTS := {"cooldown": 25, "shown_for": 12}

const TRAITS := {
	"chance": 0.35,
	"weights": {"frantic": 3, "confused": 2, "cheapskate": 2, "chatty": 3},
	"patience": {"frantic": 0.9, "confused": 1.0, "cheapskate": 1.0, "chatty": 1.15},
	"extra_talk": {"frantic": 0, "confused": 1, "cheapskate": 0, "chatty": 1},
	"fee_balk": 2.0,
}

const MACHINES := {"cards": {"warmup": 3.0, "per_minute": 50.0}, "wide": {"warmup": 4.0, "minutes_each": 12.0}}
const PRINTER := {"warmup": 1.0, "sheets_per_minute": 30.0, "paper_out_chance": 0.35, "paper_out_sheets": [40, 400]}

const SHIPPING := {
	"truck_arrives": 0.78, "truck_waits": 20, "truck_waits_max": 45, "shelf_start": [3, 4], "deliveries": [1, 3],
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
	"business": {"item": "brochure", "originals": [4, 12], "copies": [100, 400], "copies_step": 1, "color_chance": 0.85, "media": {"letter": 3, "cardstock": 3, "tabloid": 2}, "duplex_chance": 0.6, "finishing": {"cut": 3, "staple": 3}},
	"quick_copies": {"item": "document", "originals": [1, 6], "copies": [2, 15], "copies_step": 1, "color_chance": 0.2, "media": {"letter": 9, "legal": 1}, "duplex_chance": 0.3, "finishing": {"none": 7, "staple": 3}},
	"large_job": {"item": "handout", "originals": [2, 6], "copies": [15, 40], "copies_step": 1, "color_chance": 0.3, "media": {"letter": 6, "cardstock": 2, "tabloid": 2}, "duplex_chance": 0.5, "finishing": {"none": 3, "staple": 4, "cut": 3}},
	"banner": {"item": "banner", "originals": [1, 1], "copies": [1, 2], "copies_step": 1, "color_chance": 0.95, "media": {"banner": 1}, "duplex_chance": 0.0, "finishing": {"grommets": 1}},
	"tshirt": {"item": "T-shirt", "originals": [1, 1], "copies": [1, 6], "copies_step": 1, "color_chance": 0.8, "media": {"transfer": 1}, "duplex_chance": 0.0, "finishing": {"press": 1}},
	"poster": {"item": "poster", "originals": [1, 1], "copies": [1, 4], "copies_step": 1, "color_chance": 0.9, "media": {"tabloid": 1}, "duplex_chance": 0.0, "finishing": {"laminate": 1}},
}

const FULL_SERVICE := {"service_fee_cents": 200, "service_fee_under_cents": 1000, "rush_rate": 0.25, "rush_min_cents": 200}
const SELF_SERVE := {"help_chance": 0.2, "setup_minutes": 5.0, "sides_per_minute": 20.0, "max_minutes": 30.0}
const SELF_SERVE_PER_SIDE := {"bw": {"letter": 10, "legal": 12, "tabloid": 20}, "color": {"letter": 45, "legal": 52, "tabloid": 90}}
const PRICE_PER_SIDE := {"bw": {"letter": 15, "legal": 18, "tabloid": 30}, "color": {"letter": 59, "legal": 69, "tabloid": 118}}
const CARDSTOCK_UPCHARGE := 20
const BUSINESS_CARDS := {"per_250": {"bw": 1500, "color": 2500}, "double_sided_per_250": 800, "box_of": 250}
const LARGE_FORMAT_EACH := {"bw": 2500, "color": 4500}
const BANNER_EACH := {"bw": 4500, "color": 6500}  # a 3x6 ft vinyl banner, grommets included
const TSHIRT_EACH := {"bw": 1800, "color": 2500}  # shirt, transfer and pressing
const PASSPORT_CENTS := 1699  # two photos
const SHRED_PER_LB := 150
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
}

## How well hands-on work went (0..1, from the mini-games). Skill never blocks a job: it decides how it turns out.
## Great work gets a tip and a happy customer; sloppy work gets an unhappy one (and maybe a complaint).
const QUALITY := {
	"tip_at": 0.9, "tip_rate": 0.15, "tip_min": 100, "sloppy_below": 0.45, "sloppy_mood": -1, "great_mood": 1,
	"photo_bad_below": 0.5, "tape_fail_below": 0.35, "bot": [0.55, 1.0],
}
const FINISHING_PRICE := {"staple": 0, "cut_per_250_sheets": 150, "laminate_sheet": 200}

const PRINT_KINDS := ["quick_copies", "large_job", "poster", "business", "business_cards", "large_format", "banner", "tshirt"]


## Store reviews: how many customers bother to write one. The stars come from how their visit went (Sim._maybe_review).
const REVIEWS := {"chance": 0.45, "keep": 60}

# ---------- progression: you own the shop ----------

## What you keep of a day's sales after rent, paper and payroll, and how experience works.
const PROGRESSION := {
	"profit_share": 0.3,  # of the day's sales goes in your pocket
	"xp_served": 10,  # per customer served
	"xp_great": 5,  # extra per great job (a tip)
	"xp_per_level": 60,  # the next level takes this times your level
}

## Equipment you can buy between days (costs in cents, like all money). Each turns on a perk (see Game.perks() and where each perk is read).
const EQUIPMENT := [
	{"id": "fast_printer", "name": "Faster printer", "cost": 80000, "text": "Prints 70% faster.", "perk": {"printer_speed": 1.7}},
	{"id": "cutter_rail", "name": "Straight-edge cutter", "cost": 35000, "text": "A rail pulls your cuts onto the line.", "perk": {"cut_assist": 0.6}},
	{"id": "electric_stapler", "name": "Electric stapler", "cost": 30000, "text": "A much bigger sweet spot when stapling.", "perk": {"staple_zone": 1.6}},
	{"id": "press_timer", "name": "Heat press with a timer", "cost": 45000, "text": "Wider green zone, and it heats more steadily.", "perk": {"press_zone": 1.6}},
	{"id": "big_shredder", "name": "Heavy-duty shredder", "cost": 50000, "text": "Runs cool. Jams are rare.", "perk": {"shred_heat": 0.5}},
	{"id": "photo_light", "name": "Photo light", "cost": 40000, "text": "People hold still and stop blinking.", "perk": {"photo_steady": true}},
	{"id": "card_reader", "name": "Reliable card reader", "cost": 25000, "text": "The card reader never goes down.", "perk": {"no_reader_down": true}},
	{"id": "comfy_shoes", "name": "Comfy shoes", "cost": 15000, "text": "Walk 30% faster.", "perk": {"walk_speed": 1.3}},
]

## Skills: one point a level.
const SKILLS := [
	{"id": "order_entry", "name": "Order entry", "text": "Orders fill themselves in correctly on the computer.", "perk": {"auto_order": true}},
	{"id": "label_pro", "name": "Label pro", "text": "Shipping labels fill themselves in.", "perk": {"auto_label": true}},
	{"id": "quick_hands", "name": "Quick hands", "text": "Every job takes 20% less time.", "perk": {"work_speed": 0.8}},
	{"id": "people_person", "name": "People person", "text": "Customers wait 25% longer before they get annoyed.", "perk": {"patience": 1.25}},
	{"id": "perfectionist", "name": "Perfectionist", "text": "Tips start at 80% quality instead of 90%, and they're bigger.", "perk": {"tip_at": 0.8, "tip_rate": 0.2}},
	{"id": "steady_hands", "name": "Steady hands", "text": "Every timing bar's green zone is 30% wider.", "perk": {"timing_zone": 1.3}},
]
