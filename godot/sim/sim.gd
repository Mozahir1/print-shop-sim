class_name Sim
extends RefCounted
## One day at the shop. Plain code: no nodes, no scene tree, so it runs headless in tests and bots.
##
## The only ways to act, for the player, the bots and the tests:
##   next_please()          call the next person in line up to the counter
##   can_start(req)         "" if you can, or a plain-English reason why not
##   start_task(req)        starts a step; its effect lands when its time has run
##   go_home()              after close
## req is a Dictionary: {type, customer_id?, job_id?, package_id?, message_id?, choice?, entry?, label?, box?,
## amount?, change?}. Hands-on values left out mean "done right" (the bots leave them out).
##
## Your employees (staff) use the same four, with hands of their own: _as() puts one of them in your place (workflow,
## set_aside and task are whoever's acting) for as long as it takes to do something. Nobody takes what someone else is
## on (on_it), and only so many fit at a station (room_at).
##
## Time is ticks since open (Cfg.DAY_LENGTH a day; Lines.clock shows them as a clock). Entities are Dictionaries so a day saves as plain JSON.

const STATIONS := ["counter", "computer", "printer", "finishing", "shipping", "shelf", "self_serve", "press", "shredder", "photo"]
const STATION_LABEL := {
	"counter": "Counter", "computer": "Computer", "printer": "Printer", "finishing": "Finishing",
	"shipping": "Shipping", "shelf": "Pickup shelf", "self_serve": "Self-serve", "press": "Heat press",
	"shredder": "Shredder", "photo": "Photo corner",
}
## One-step jobs that can be done in the middle of another job (it's set aside and you carry on after).
const CHORES := [
	"clear_jam", "load_paper", "fix_copier", "out_of_order_sign", "fix_card_reader", "restart_router",
	"hand_off", "let_truck_go", "bin", "usher_out",
]
## Steps that run by themselves once you're at the counter: nothing to click, just a couple of seconds.
const CHECKOUT := ["ring_up", "manual_ring_up", "hand_over"]
## What someone who's best at shipping is quicker at (most of it happens at the register, with the customer there).
const SHIPPING_STEPS := ["pack", "tape_shut", "tape", "weigh", "label", "bin", "hand_off", "scan_dropoff"]
const WORKFLOW_LABEL := {
	"counter": "Someone at the counter", "take_order": "Take an order", "inbox": "A web order",
	"collect_finish": "Collect and finish", "pickup": "Order pickup", "ship": "Ship a package",
	"dropoff": "Take a drop-off", "release_package": "Release a package", "self_serve": "Send to self-serve",
	"self_serve_help": "Self-serve help", "complaint": "Complaint", "chore": "A quick job",
	"passport": "Passport photos", "shredding": "Shredding",
}

var day_seed := 0
var day := 1
var time := 0.0
var close_at := float(Cfg.DAY_LENGTH)
var revenue := 0
var customers: Array = []
var jobs: Array = []
var packages: Array = []
var messages: Array = []
var held_messages: Array = []
var printer: Dictionary = {}
var machines: Dictionary = {}
var copier := {"status": "ok", "sign": false}
var truck: Dictionary = {}
var bad_luck: Variant = null
var box_rips := false
var events_on := true  # bad luck (tests turn it off to look at one thing)
var card_reader := "ok"
var reader_back_at := 0.0
var wifi := {"down": false, "back_at": 0.0, "restarting": false}
var choices: Array = []
var failures: Array = []
var workflow: Variant = null
var set_aside: Variant = null
var task: Variant = null
var thought: Variant = null
var last_thought_at := -999.0
var captions: Array = []
var log_lines: Array = []
var manager: Dictionary = {}
var director: Dictionary = {}
var stats: Dictionary = {}
var next_id := 1
var next_line_no := 1
var over := false
var went_home: Variant = null
var closed := false
var next_overtime_line := 0.0
var rng: Dictionary = {}
var events: Array = []
var listen := true
var reviews: Array = []  # today's store reviews: {name, stars, text, day, at, seen}
var told: Array = []  # what's been said lately (Talk), so nobody says it again too soon
var faces: Array = []  # people who've been in before and might be back
var met: Array = []  # who to remember from today
var said_lately: Array = []  # the last few reviews' words, so they don't repeat
var perks: Dictionary = {}  # what your equipment and skills do (Game.perks())
var steps: Dictionary = {}
var plan: Dictionary = {}  # how today goes (Cfg.day_plan)
var machines_owned: Variant = null  # machine ids you have, or null for all of them (tests)
var staff: Array = []  # who works here: {id, name, level, best, workflow, set_aside, task, waiting, done}
var you := {}  # your own workflow, set_aside and task, while someone else is acting
var here := ""  # the station you're busy at, so nobody takes your spot (the view keeps it up to date)
var dibs := {"key": "", "since": 0.0}  # what your arrow points at: yours for a bit before anyone else takes it
var waits := {}  # station -> ticks people spent waiting for a spot there
var special := {}  # what kind of day it is (Cfg.SPECIALS), or {} for an ordinary one
var word := {}  # what your reviews do for you (Game.word_of_mouth())
var streak := 0  # great jobs in a row (Cfg.STREAK)
var regulars: Array = []  # who's coming in today: {id, hearts}
var regular_visits: Array = []  # how it went with them: {id, good}
var independent := false  # you bought the shop: corporate's out of it
var acting := ""  # the staff id doing what's happening right now, or "" for you


static func create(seed_value: int, opts: Dictionary = {}) -> Sim:
	var s := Sim.new()
	s.setup(seed_value, opts)
	return s


func setup(seed_value: int, opts: Dictionary) -> void:
	day_seed = seed_value
	day = opts.get("day", 1)
	next_id = opts.get("next_id", 1)
	perks = opts.get("perks", {})
	special = Cfg.entry(Cfg.SPECIALS, opts.get("special", ""))
	word = opts.get("word", {})
	streak = opts.get("streak", 0)
	regulars = opts.get("regulars", []).duplicate(true)
	independent = opts.get("independent", false)
	machines_owned = opts.get("machines", null)
	var hired: Dictionary = opts.get("staff", {})
	plan = Cfg.plan_for(day, hired, special, word, independent, opts.get("wing", false))
	for d in Cfg.STAFF:
		if hired.has(d.id):
			staff.append({"id": d.id, "name": d.name, "level": int(hired[d.id]), "best": d.best, "workflow": null, "set_aside": null, "task": null, "waiting": "", "at": d.best, "done": 0})
	said_lately = opts.get("said_lately", []).duplicate()
	told = opts.get("told", []).duplicate()
	faces = opts.get("faces", []).duplicate(true)
	steps = Lines.data("workflows").steps
	for stream in ["director", "paper", "events", "shelf", "business", "smudge"]:
		rng[stream] = Rng.new(Rng.hash_keys([seed_value, stream]))
	printer = {"status": "idle", "queue": [], "current": -1, "warmup_left": 0.0, "sheets_today": 0.0, "paper_out_at": 1.0e12}
	if rng.paper.next() < Cfg.PRINTER.paper_out_chance:
		printer.paper_out_at = float(rng.paper.randint(Cfg.PRINTER.paper_out_sheets[0], Cfg.PRINTER.paper_out_sheets[1]))
	machines = {
		"cards": {"queue": [], "current": -1, "left": 0.0, "total": 0.0},
		"wide": {"queue": [], "current": -1, "left": 0.0, "total": 0.0},
	}
	for feed in ["printer", "cards", "wide"]:  # (the extra ones you bought take from the same pile)
		for i in perks.get("lane_" + feed, 0):
			machines["%s_%d" % [feed, i + 2]] = {"feed": feed, "current": -1, "left": 0.0, "total": 0.0}
	truck = {"arrives_at": roundf(close_at * Cfg.SHIPPING.truck_arrives), "leaves_at": 0.0, "status": "coming", "handed_off": false, "left_behind": 0}
	stats = {
		"served": 0, "left": 0, "happy": 0, "neutral": 0, "angry": 0, "self_served": 0, "self_serve_cents": 0,
		"turned_away": 0, "lost_sales": 0, "lost_sales_cents": 0, "balked": 0, "rush_orders": 0, "late_orders": 0,
		"refunds_cents": 0, "surveys": 0, "bad_surveys": 0, "business_won": 0, "business_lost": 0,
		"orders_taken": 0, "web_orders": 0, "sheets": 0, "shipments": 0, "dropoffs": 0, "package_pickups": 0,
		"jams": 0, "idle_minutes": 0.0, "tips": 0, "great_jobs": 0, "sloppy_jobs": 0, "passports": 0,
		"shredded_lb": 0, "no_machine": 0, "judged": 0, "best_streak": 0,
	}
	manager = {
		"heat": opts.get("heat", 0), "heat_by": {"complaints": 0, "ignoring": 0, "lost_sales": 0, "overtime": 0},
		"complaints": 0, "flags": opts.get("flags", []).duplicate(true), "scheduled": [], "visits_due": [],
		"morning": [],
	}
	# The day's bad luck (eases in over the first days).
	if rng.events.next() < Cfg.event_chance(day):
		var weights: Dictionary = Cfg.EVENTS.weights.duplicate()
		if perks.get("no_reader_down", false):
			weights.erase("card_reader_down")  # (the reliable card reader)
		var kind := Rng.weighted(rng.events.next(), weights)
		var w: Array = Cfg.EVENTS.window
		bad_luck = {"kind": kind, "at": roundf(close_at * (w[0] + rng.events.next() * (w[1] - w[0]))), "status": "pending", "fired_at": -1.0}
	# What carried over from yesterday.
	for c in opts.get("customers", []):
		customers.append(c.duplicate(true))
	for j in opts.get("jobs", []):
		jobs.append(j.duplicate(true))
	for p in opts.get("packages", []):
		packages.append(p.duplicate(true))
	director = _create_director()
	if day == 1:
		shelve(rng.shelf.randint(Cfg.SHIPPING.shelf_start[0], Cfg.SHIPPING.shelf_start[1]))
	for d in opts.get("morning", []):
		deliver(d)
	think("day_start")


# =====================================================================================================
# helpers
# =====================================================================================================

func emit(kind: String, data: Dictionary = {}) -> void:
	if listen:
		data["kind"] = kind
		data["time"] = time
		data["by"] = acting
		events.append(data)


func log_line(text: String) -> void:
	log_lines.append({"time": time, "text": Lines.tidy(text)})
	if log_lines.size() > 400:
		log_lines.pop_front()


func _find(list: Array, id: Variant) -> Variant:
	if id == null or id == -1:
		return null
	for x in list:
		if x.id == id:
			return x
	return null


func cust(id: Variant) -> Variant:
	return _find(customers, id)


func job(id: Variant) -> Variant:
	return _find(jobs, id)


func pkg(id: Variant) -> Variant:
	return _find(packages, id)


func msg(id: Variant) -> Variant:
	return _find(messages, id)


func new_id() -> int:
	next_id += 1
	return next_id - 1


static func is_print_kind(kind: String) -> bool:
	return kind in Cfg.PRINT_KINDS


func is_overdue(j: Dictionary) -> bool:
	return day > j.due_day or (day == j.due_day and time > j.due_at)


func step_def(type: String) -> Dictionary:
	return steps.get(type, {"station": "counter", "duration": 1, "hint": type, "doing": type})


func think(trigger: String, ctx: Dictionary = {}) -> void:
	if acting != "":
		return
	if trigger != "day_start" and time - last_thought_at < Cfg.THOUGHTS.cooldown:
		return
	var text := ""
	if trigger == "day_start":
		text = Lines.say(Lines.pool("mc"), "start_of_day", {}, day)
	else:
		text = Lines.say(Lines.pool("mc_thoughts"), trigger, ctx, int(time))
	if text == "..." or text == "":
		return
	thought = {"text": text, "at": time}
	last_thought_at = time
	emit("thought", {"text": text})


func mc_say(moment: String) -> void:
	var text := Lines.say(Lines.pool("mc"), moment, {}, day + int(time))
	captions.append({"time": time, "moment": moment, "text": text})
	emit("caption", {"text": text})


func customer_say(c: Dictionary, moment: String, ctx: Dictionary = {}, vars: Dictionary = {}) -> void:
	c.said = Lines.say(Lines.pool("customers"), moment, ctx, c.id, vars)
	c.said_at = time
	emit("said", {"customer_id": c.id, "text": c.said})


## What they say back to your answer, and what comes of it. The counter menu shows it: an answer never goes unexplained.
func reply(c: Dictionary, reaction: String, result: String, vars: Dictionary = {}) -> void:
	if reaction in ["accept_self_serve", "refuse_self_serve"]:
		voice_say(c, "yes" if reaction == "accept_self_serve" else "no", ["cheap", "handy"] if reaction == "accept_self_serve" else ["hands_off", "lost", "picky"])
	else:
		customer_say(c, "reaction", {"reaction": reaction}, vars)
	emit("reply", {"customer_id": c.id, "name": c.name, "text": c.said, "result": result, "no": reaction in ["refuse_self_serve", "balk_rush", "balk_fee", "too_late"]})


# =====================================================================================================
# customers
# =====================================================================================================

func roll_name(r: Rng) -> String:
	var names: Dictionary = Lines.data("names")
	return "%s %s" % [r.pick(names.first), r.pick(names.last)]


## No two people around today with the same name: the next last initial along instead.
func unique_name(name: String) -> String:
	var taken := {}
	for c in customers:
		if c.state != "gone":
			taken[c.name] = true
	for p in packages:
		if p.kind == "held" and (p.status == "held" or p.status == "found"):
			taken[p.to] = true
	if not taken.has(name):
		return name
	var parts := name.split(" ")
	var last: Array = Lines.data("names").last
	var i := maxi(0, last.find(parts[1]))
	for k in range(1, last.size()):
		var other := "%s %s" % [parts[0], last[(i + k) % last.size()]]
		if not taken.has(other):
			return other
	return name


func roll_spec(r: Rng, kind: String) -> Dictionary:
	var d: Dictionary = Cfg.PRINT_REQUESTS[kind]
	return {
		"item": d.item,
		"originals": r.randint(d.originals[0], d.originals[1]),
		"copies": r.randint(d.copies[0], d.copies[1]) * int(d.copies_step),
		"color": "color" if r.next() < d.color_chance else "bw",
		"media": Rng.weighted(r.next(), d.media),
		"duplex": r.next() < d.duplex_chance,
		"finishing": Rng.weighted(r.next(), d.finishing),
	}


func sheets_per_minute() -> float:
	return Cfg.PRINTER.sheets_per_minute * perks.get("printer_speed", 1.0)


func give_up_for(kind: String) -> float:
	return perks.get("patience", 1.0) * roundf(Cfg.GIVE_UP[kind] * plan.patience)


func new_customer(name: String, kind: String) -> Dictionary:
	var id := next_id
	var nature := Person.someone([day_seed, "nature", id])
	new_id()
	return {
		"id": id, "name": name, "kind": kind, "state": "away", "nature": nature, "look": Looks.someone([day_seed, "look", id]),
		"purse": Person.purse([day_seed, id], nature), "spec": null, "timing": "wait",
		"need_by": null, "refused_ss": false, "going_ss": false, "lingering": false, "could_ss": false,
		"ss_until": null, "help_at": null, "weight": 0, "service": "ground", "job_id": -1, "package_id": -1,
		"fetched": -1, "pays": "cash" if Rng.keyed([day_seed, "pays", id]) < Cfg.PAYS_CASH else "card",
		"arrived_at": time, "line_ticket": 0, "mood": Cfg.MOOD.start, "choices": 0, "ignored": 0,
		"give_up": give_up_for(kind) * Person.effect(nature, "patience"),
		"waited": 0.0, "stage": "fine", "answer_by": null, "about": null, "said": null, "said_at": null,
		"outcome": null, "left_at": null, "late_said": false,
	}


func spawn_customer(kind: String, opts: Dictionary = {}) -> Dictionary:
	var r: Rng = rng.director
	var p: Variant = null
	if kind == "package_pickup":
		var shelf := on_the_shelf()
		p = shelf[0] if not shelf.is_empty() else (shelve(1)[0] if not shelve_room_empty() else null)
		if p == null:
			kind = "dropoff"
	var name: String = opts.get("name", p.to if p != null else unique_name(roll_name(r)))
	var c := new_customer(name, kind)
	var back := {} if opts.has("name") or p != null else _someone_you_know(c)
	if not back.is_empty():
		c.name = back.name
		c["look"] = back.look
		be(c, Person.of(back))
	c.state = "line"
	c.line_ticket = next_line_no
	next_line_no += 1
	if is_print_kind(kind) or kind == "self_serve_help":
		c.spec = opts.get("spec", roll_spec(r, kind if is_print_kind(kind) else "quick_copies"))
	_give_story(c, back, opts.has("spec"))
	if is_print_kind(kind):
		var t: Dictionary = Cfg.TIMING[kind]
		var timing_roll := r.next()
		var in_roll := r.next()
		c.timing = opts.get("timing", Rng.weighted(timing_roll, {"wait": t.wait, "back": t.back, "tomorrow": t.tomorrow}))
		if c.timing != "tomorrow":
			var span: Array = t.wait_in if c.timing == "wait" else t.back_in
			c.need_by = minf(time + span[0] + floor(in_roll * (span[1] - span[0] + 1)), last_due_at())
			if c.need_by < time + Cfg.LATEST_ASK:
				c.timing = "tomorrow"
				c.need_by = null
	if kind == "complaint":
		c.about = opts.get("about", "damaged_box")
		c.mood = -1
	if kind == "shredding":
		c.weight = opts.get("weight", r.randint(Cfg.SHREDDING.weight_lb[0], Cfg.SHREDDING.weight_lb[1]))
	if kind == "ship":
		c.weight = opts.get("weight", r.randint(Cfg.SHIPPING.weight_lb[0], Cfg.SHIPPING.weight_lb[1]))
		c.service = opts.get("service", Rng.weighted(r.next(), Cfg.SHIPPING.service_weights))
	if p != null:
		c.package_id = p.id
		p.customer_id = c.id
		p.to = c.name
	customers.append(c)
	emit("customer_arrived", {"customer_id": c.id})
	return c


func shelve_room_empty() -> bool:
	return _shelf_count() >= Cfg.SHIPPING.shelf_max


func _shelf_count() -> int:
	var n := 0
	for p in packages:
		if p.kind == "held" and (p.status == "held" or p.status == "found"):
			n += 1
	return n


## Makes them this kind of person: how long they'll wait and what they'll pay follow.
func be(c: Dictionary, nature: Dictionary) -> void:
	c["nature"] = nature
	c["purse"] = Person.purse([day_seed, c.id], nature)
	c.give_up = give_up_for(c.kind) * Person.effect(nature, "patience")


## Sometimes it's someone who's been in before (Game.faces), on another errand.
func _someone_you_know(c: Dictionary) -> Dictionary:
	if faces.is_empty() or c.kind in ["dropoff", "self_serve_help", "business"] or Rng.keyed([day_seed, "back", c.id]) >= Cfg.TALK.back:
		return {}
	var here := {}
	for x in customers:
		here[x.name] = true
	var could := faces.filter(func(f): return day - f.day >= Cfg.TALK.back_after_days and not here.has(f.name))
	if could.is_empty():
		return {}
	var f: Dictionary = could[int(Rng.keyed([day_seed, "who-back", c.id]) * could.size())]
	faces.erase(f)
	return f


## Why they're here, made up on the spot (Talk). It names what they want printed, too: that's on the notes all day.
func _give_story(c: Dictionary, back: Dictionary = {}, own_spec := false) -> void:
	c["story"] = Talk.story([day_seed, "story", c.id], c.kind, Person.of(c), told, back)
	if not c.story.is_empty() and is_print_kind(c.kind) and not own_spec:
		c.spec.item = c.story.item


## What someone says at a moment (being kept waiting, saying yes, leaving), in their own way.
func voice_say(c: Dictionary, moment: String, because: Array = []) -> void:
	c.said = Talk.way([day_seed, moment, c.id], Talk.ways([day_seed, moment, c.id], Person.of(c), moment, because))
	c.said_at = time
	emit("said", {"customer_id": c.id, "text": c.said})


## Packages for pickup only come on the truck (and the few already on the shelf on day 1).
func shelve(n: int) -> Array:
	var room := maxi(0, Cfg.SHIPPING.shelf_max - _shelf_count())
	var out := []
	for i in mini(n, room):
		var p := {
			"id": new_id(), "customer_id": 0, "kind": "held", "to": unique_name(roll_name(rng.shelf)),
			"weight": rng.shelf.randint(1, 10), "service": null, "box": null, "price": 0, "charge": 0,
			"status": "held", "taped": false, "paid": true, "label": null,
		}
		packages.append(p)
		out.append(p)
	return out


func on_the_shelf() -> Array:
	var out := []
	for p in packages:
		if p.kind == "held" and p.status == "held":
			var owner: Variant = cust(p.customer_id)
			if owner == null or owner.state == "gone":
				out.append(p)
	return out


func return_customer(c: Dictionary) -> void:
	c.kind = "order_pickup"
	c.state = "line"
	c.arrived_at = time
	c.line_ticket = next_line_no
	next_line_no += 1
	reset_patience(c)
	emit("customer_arrived", {"customer_id": c.id})


func create_job(c: Dictionary, channel: String, rush: bool, due_day: int, due_at: float) -> Dictionary:
	var spec: Dictionary = c.spec
	var q := Orders.full_service(spec, rush)
	var j := {
		"id": new_id(), "customer_id": c.id, "kind": c.kind, "channel": channel, "spec": spec.duplicate(),
		"asked": spec.duplicate(), "sheets": Orders.total_sheets(spec), "price": q.total, "print_cents": q.print,
		"fee": q.fee, "rush_cents": q.rush, "rush": rush, "prepaid": channel == "web" or c.kind == "business",
		"status": "unread" if channel == "web" else "new", "sheets_printed": 0.0, "ordered_at": time,
		"due_day": due_day, "due_at": due_at, "late": false, "pickup_at": due_at, "attempt": 0,
		"smudged": false, "smudge": "none", "skipped": false, "closed_at": null,
		"machine": Orders.machine_for(spec), "quality": [],
	}
	jobs.append(j)
	c.job_id = j.id
	return j


func morning_time(key: int) -> float:
	var m: Array = Cfg.FLAGS.morning_at
	return m[0] + floor(Rng.keyed([day_seed, "morning", key]) * (m[1] - m[0] + 1))


func place_web_order() -> Dictionary:
	var r: Rng = rng.director
	var kind := "quick_copies" if r.next() < 0.5 else "large_job"
	var c := new_customer(unique_name(roll_name(r)), "order_pickup")
	c.spec = roll_spec(r, kind)
	c["story"] = Talk.story([day_seed, "story", c.id], kind, Person.of(c), told)
	c.spec.item = c.story.item
	c.timing = "back"
	customers.append(c)
	var today := maxf(time + Cfg.PICKUP_AFTER[0] + floor(r.next() * (Cfg.PICKUP_AFTER[1] - Cfg.PICKUP_AFTER[0] + 1)), estimate_ready_at(c.spec, false) + Cfg.RUSH_BUFFER)
	var tomorrow := today > last_due_at()
	var due_at := morning_due_at(c.spec, c.id) if tomorrow else today
	c.need_by = null if tomorrow else due_at
	var j := create_job(c, "web", false, day + 1 if tomorrow else day, due_at)
	var line := Lines.pick_line(Lines.pool("messages"), "web_order")
	var vars := {"job": j.id, "name": c.name, "specs": Orders.describe_quantity(c.spec) + ". " + Orders.describe_specs(c.spec), "due": ("tomorrow " if tomorrow else "") + Lines.clock(due_at), "price": Lines.money(j.price)}
	post_message("web_order", "Website", Lines.fill(line.get("subject", ""), vars), Lines.fill(line.text, vars) + " Their note: \"%s\"" % c.story.why, j.id)
	stats.web_orders += 1
	return j


func create_shipment(c: Dictionary) -> void:
	var q := Orders.ship_quote(c.weight, c.service)
	c.package_id = new_id()
	packages.append({
		"id": c.package_id, "customer_id": c.id, "kind": "ship", "to": c.name, "weight": c.weight, "service": c.service,
		"box": Orders.box_for(c.weight), "price": q.store, "charge": q.total, "status": "new", "taped": false,  # (what it costs is settled by the label)
		"paid": false, "label": null,
	})


func start_self_serve(c: Dictionary) -> void:
	c.state = "self_serve"
	c.going_ss = false
	c.ss_until = time + Orders.self_serve_minutes(c.spec)
	if Rng.keyed([day_seed, "ss-help", c.id]) < Cfg.SELF_SERVE.help_chance * Person.effect(Person.of(c), "stuck"):
		c.help_at = time + (c.ss_until - time) / 2.0
	stats.self_served += 1
	emit("self_serve", {"customer_id": c.id})


## What a customer says at the counter, one line at a time.
func request_lines(c: Dictionary) -> Array:
	var scene := scene_of(c)
	if scene in ["complaint", "copier_broken"]:
		return [Lines.say(Lines.pool("customers"), "request", {"request": c.kind, "about": c.about, "scene": scene}, c.id)]
	var lines := order_lines(c)
	var hello := hello_line(c)
	if hello != "":
		lines.push_front(hello)
	return lines


## The first thing they say: hello (or something about what's going on in here), and why they came.
func hello_line(c: Dictionary) -> String:
	if c.kind == "order_pickup" or scene_of(c) != "":
		return c.get("aside", "")
	if c.get("regular", "") != "":
		return _regular_line(c)
	var st: Dictionary = c.get("story", {})
	if st.is_empty():
		return ""
	var first: String = c.aside if c.get("aside", "") != "" and not st.back else st.hello
	return " ".join([first, st.why, st.tag].filter(func(x): return x != ""))


## What they need, without the rest: the part you have to get right.
func order_lines(c: Dictionary) -> Array:
	var scene := scene_of(c)
	var d: Dictionary = Lines.data("dialogue")
	var kind: String = "order_pickup" if scene == "missing_order" else c.kind
	var lines := Talk.sentences([_order_key(c), "order"], Person.of(c), _spoken(c, kind), c.get("story", {}).get("who", "my cousin"))
	var item: String = c.spec.item if c.spec != null else "order"
	var ways: Array = d.missing if scene == "missing_order" else (d.pickup if kind == "order_pickup" else d.ask.get(kind, [""]))
	var first := Talk.way([_order_key(c), "ask"], ways, {"item": item, "items": Talk.plural(item)})
	if first != "" and not lines.is_empty():
		lines[0] = first + " " + lines[0]
	elif first != "":
		lines.append(first)
	return lines


## (An order sounds the same however often you hear it, even the day after.)
func _order_key(c: Dictionary) -> String:
	return "order-%d-%s" % [c.id, c.name]


## What you could say back to them: [[kind, words], ...], or nothing (you did already, or they aren't here to talk).
func replies(c: Dictionary) -> Array:
	var st: Dictionary = c.get("story", {})
	if st.is_empty() or c.get("chat", "") != "" or c.kind == "order_pickup" or scene_of(c) != "" or not st.has("re_ask"):
		return []
	return Talk.REPLIES.map(func(r): return [r, st[r]])


## You say something back. The kind of thing they like makes them glad they came (Cfg.TALK); the rest is just talk.
func chat(c: Dictionary, what: String) -> String:
	if not replies(c).any(func(r): return r[0] == what):
		return ""
	c["chat"] = what
	if what == c.story.likes:
		c["warm"] = true
		c.waited = 0.0
		c.stage = "fine"
		c.give_up *= Cfg.TALK.patience
		emit("warmed", {"customer_id": c.id, "name": c.name})
	return c.story["re_" + what]


## They might say something about what's really going on in here.
func _notice(c: Dictionary) -> void:
	var st: Dictionary = c.get("story", {})
	var waited: bool = c.waited > c.give_up * Cfg.PATIENCE_STAGES.annoyed
	if st.is_empty() or c.has("aside") or scene_of(c) != "" or (not waited and Rng.keyed([day_seed, "aside", c.id]) >= Cfg.TALK.aside):
		return
	var all: Dictionary = Lines.data("stories").asides
	var could := []
	var t := Talk.new([day_seed, "aside-words", c.id], told)
	if waited:
		could = ["waited"]
	else:
		if all.has(special.get("id", "")):
			could.append(special.id)
		if time < close_at * 0.08:
			could.append("early")
		elif time > close_at * 0.88:
			could.append("late")
		if line().size() >= 3:
			could.append("busy")
		if printer.status == "jammed":
			could.append("jam")
		if not staff.is_empty():
			could.append("coworker")
			t.words["coworker"] = staff[c.id % staff.size()].name
		for i in range(customers.size() - 1, -1, -1):
			var x: Dictionary = customers[i]
			var had: Dictionary = x.get("story", {})
			if x.state == "gone" and x.outcome == "served" and not had.is_empty() and x.id != c.id and time - x.left_at < Cfg.DAY_LENGTH * 0.2:
				var seen: String = had.thing if had.get("thing", "") != "" else (Talk.plural(had.item) if had.item != "" else "")
				if seen != "":
					could.append("saw")
					t.words["seen"] = seen
					t.words["seen_name"] = x.name.get_slice(" ", 0)
					break
	if could.is_empty():
		return
	c["aside"] = Talk.neat(t.fill(t.pick(all[could[int(Rng.keyed([day_seed, "aside-kind", c.id]) * could.size())]])))


## A regular's news: their story moves along a visit at a time, and after that they just like it here.
func _regular_line(c: Dictionary) -> String:
	var r := regular(c.regular)
	return r.story[c.hearts] if c.hearts < r.story.size() else r.after[c.id % r.after.size()]


static func regular(id: String) -> Dictionary:
	return Cfg.entry(Lines.data("regulars").people, id)


## The details a customer gives for a kind of request, in their words: [[dialogue field, line]].
func _spoken(c: Dictionary, kind: String) -> Array:
	var d: Dictionary = Lines.data("dialogue")
	var spec: Dictionary = c.spec if c.spec != null else {}
	var ref := "package #%d" % c.package_id if kind == "package_pickup" else "order #%d" % c.job_id
	var vars := {
		"copies": spec.get("copies", 0), "item": spec.get("item", ""), "originals": spec.get("originals", 0),
		"needBy": Lines.clock(c.need_by) if c.need_by != null else "", "name": c.name, "ref": ref,
		"weight": c.weight,
	}
	var fields: Array = []
	if d.order.has(kind):
		fields = d.order[kind]
	elif is_print_kind(kind):
		fields = d.order.print
	var keys := {}
	for f in fields:
		keys[f] = _dialogue_key(c, f)
	return Talk.details([_order_key(c)], fields, keys, vars, Person.much(Person.of(c), "hurried") > 0.0)


## What the customer said about each row of the order form: {copies, color, duplex, media, finishing}, the same words
## they used at the counter (even if they've left, or come back asking where it is). A row they never mentioned isn't
## in it: the paper decides those (Orders.ONE_SIDED, Orders.FIXED_FINISHING). Web orders have none.
func order_words(j: Dictionary) -> Dictionary:
	var c: Variant = cust(j.customer_id)
	if c == null or c.spec == null or not is_print_kind(j.kind):
		return {}
	var out := {}
	for said in _spoken(c, j.kind):
		match said[0]:
			"quantity", "cards", "prints", "banners", "shirts", "sheets":
				out["copies"] = said[1]
			"color", "duplex", "media", "finishing":
				out[said[0]] = said[1]
	if not out.has("media"):
		# (what they asked for up front says it: "Can you put this on some T-shirts?")
		out["media"] = Talk.way([_order_key(c), "ask"], Lines.data("dialogue").ask[j.kind], {"item": c.spec.item, "items": Talk.plural(c.spec.item)})
	return out


func _dialogue_key(c: Dictionary, f: String) -> String:
	var spec: Dictionary = c.spec if c.spec != null else {}
	match f:
		"quantity", "prints", "banners", "shirts", "sheets":
			return "one" if spec.get("copies", 0) == 1 else "any"
		"pages":
			return "one" if spec.get("originals", 0) == 1 else "many"
		"color", "media", "finishing":
			return str(spec.get(f, ""))
		"duplex":
			return "true" if spec.get("duplex", false) else "false"
		"timing":
			return c.timing
		"service":
			return c.service
	return "any"


func scene_of(c: Dictionary) -> String:
	var j: Variant = job(c.job_id)
	if c.kind == "order_pickup" and j != null and j.status != "bagged":
		return "missing_order"
	if c.kind == "self_serve_help" and copier.status == "broken":
		return "copier_broken"
	if c.kind == "complaint":
		return "complaint"
	return ""


# =====================================================================================================
# mood and patience
# =====================================================================================================

static func mood_of(c: Dictionary) -> String:
	return "happy" if c.mood >= 1 else ("angry" if c.mood <= -1 else "neutral")


func stage_for(c: Dictionary) -> String:
	var f: float = c.waited / c.give_up
	if f >= 1.0:
		return "gone"
	if f >= Cfg.PATIENCE_STAGES.angry:
		return "angry"
	if f >= Cfg.PATIENCE_STAGES.annoyed:
		return "annoyed"
	return "fine"


func reset_patience(c: Dictionary) -> void:
	c.waited = 0.0
	c.stage = "fine"
	c.give_up = give_up_for(c.kind) * Person.effect(Person.of(c), "patience") * (Cfg.TALK.patience if c.get("warm", false) else 1.0)


func record_choice(type: String, what: String, customer_id: int = -1, action: String = "", auto := false) -> void:
	choices.append({"time": time, "type": type, "what": what, "customer_id": customer_id, "action": action, "auto": auto})


## People nobody's helping use up patience: in line, at the counter, and waiting for an order once it's overdue
## (at half speed while you're busy: they can see it).
func run_patience(dt: float) -> void:
	var helping: Array = []
	for p in everyone():
		if p.workflow != null:
			helping.append(p.workflow.get("customer_id", -1))
	var busy := task != null or not helping.is_empty()
	for c in customers:
		if c.state != "line" and c.state != "talking" and c.state != "waiting":
			continue
		if c.id in helping or c.lingering:
			continue
		var j: Variant = job(c.job_id)
		if c.state == "waiting" and j != null and j.status != "bagged" and not is_overdue(j):
			continue
		var rate := 1.0
		if busy:
			rate = Cfg.BUSY_PATIENCE_BUSINESS if c.kind == "business" else Cfg.BUSY_PATIENCE
		wear(c, dt * rate)


func wear(c: Dictionary, minutes: float) -> void:
	c.waited += minutes
	var stage := stage_for(c)
	if stage == c.stage:
		return
	c.stage = stage
	emit("mood_changed", {"customer_id": c.id, "stage": stage})
	if stage == "annoyed":
		voice_say(c, "annoyed")
	elif stage == "angry":
		c.mood += Cfg.MOOD.fed_up
		voice_say(c, "angry")
		log_line("%s is getting angry." % c.name)
	elif stage == "gone":
		walk_out(c)


func walk_out(c: Dictionary) -> void:
	c.mood = mini(c.mood, -1)
	streak = 0
	var in_line: Dictionary = {}
	if c.state == "line":
		in_line = {"where": "line", "minutes": maxi(1, Cfg.shown_minutes(time - c.arrived_at))}
	var j: Variant = job(c.job_id)
	var open: bool = j != null and not (j.status in ["picked_up", "canceled", "bagged"])
	if workflow != null and workflow.get("customer_id", -1) == c.id:
		workflow = null
	leave(c, "left")
	if c.kind == "business" and j == null:
		lost_business(c, Orders.full_service(c.spec, false).total)
		return
	var vars := {"name": c.name}
	if j != null and (open or j.status == "bagged"):
		vars["job"] = j.id
	else:
		vars.merge(in_line)
	record_failure("never_ready" if open else "walked_out", vars, c.id)


## A customer leaves for good. Their mood right now is how the visit went.
func leave(c: Dictionary, outcome: String) -> void:
	c.state = "gone"
	c.outcome = outcome
	c.left_at = time
	c.answer_by = null
	if outcome == "left":
		voice_say(c, "leaving")
	elif outcome == "served":
		_say_bye(c)
	if outcome == "served":
		stats.served += 1
	if outcome == "left":
		stats.left += 1
	if outcome == "balked":
		stats.balked += 1
	stats[mood_of(c)] += 1
	var j: Variant = job(c.job_id)
	if outcome == "left" and j != null and j.status != "picked_up":
		printer.queue.erase(j.id)
	on_leave(c, outcome == "left")
	if c.get("regular", "") != "" and outcome in ["served", "left", "turned_away"]:
		_regular_left(c, outcome == "served" and mood_of(c) != "angry")
	_maybe_review(c)
	emit("customer_left", {"customer_id": c.id, "mood": mood_of(c), "outcome": outcome})


## The last thing they say: about the thing they came in for, or just in their own way.
func _say_bye(c: Dictionary) -> void:
	var bye: String = c.get("story", {}).get("bye", "")
	var mood := mood_of(c)
	voice_say(c, {"happy": "thanks", "neutral": "meh", "angry": "mad"}[mood])
	if mood == "happy" and bye != "" and Rng.keyed([day_seed, "bye", c.id]) < 0.6:
		c.said = bye
	if mood != "angry" and c.get("regular", "") == "" and c.get("story", {}).get("again", "") != "":
		met.append({
			"name": c.name, "look": c.get("look", c.id), "nature": Person.of(c), "story": c.story.id,
			"again": c.story.again, "work": c.get("work", ""), "day": day,
		})


func _regular_left(c: Dictionary, good: bool) -> void:
	regular_visits.append({"id": c.regular, "good": good})
	if not good:
		return
	if c.hearts >= Cfg.REGULARS.hearts:
		var tip := _tip(Cfg.REGULARS.friend_tip)
		log_line("%s left you %s, like always." % [c.name, Lines.money(tip)])
		emit("judged", {"good": true, "text": "Tip! %s" % Lines.money(tip), "tip": tip})
	else:
		emit("heart", {"customer_id": c.id, "name": c.name})


# =====================================================================================================
# quotes and timing
# =====================================================================================================

func print_minutes(spec: Dictionary) -> float:
	match Orders.machine_for(spec):
		"cards":
			return Cfg.MACHINES.cards.warmup + spec.copies / Cfg.MACHINES.cards.per_minute
		"wide":
			return Cfg.MACHINES.wide.warmup + spec.copies * Cfg.MACHINES.wide.minutes_each
	return Cfg.PRINTER.warmup + Orders.total_sheets(spec) / sheets_per_minute()


func _remaining(j: Dictionary) -> float:
	if j.machine == "printer" and printer.current == j.id:
		return (j.sheets - j.sheets_printed) / sheets_per_minute()
	for name in machines:
		if machines[name].current == j.id:
			return machines[name].left
	return print_minutes(j.spec)


func dur(type: String) -> float:
	return float(step_def(type).get("duration", 1))


## Your time on an order from entering it to bagging it.
func handling_minutes(spec: Dictionary) -> float:
	var take := dur("trim") + dur("roll") if Orders.machine_for(spec) == "wide" else dur("collect")
	return dur("enter_order") + dur("send_job") + take + Orders.finish_minutes(spec) + dur("bag")


func minutes_to_ready(j: Dictionary) -> float:
	var wide: bool = j.machine == "wide"
	var take := dur("trim") + dur("roll") if wide else dur("collect")
	var finish := (0.0 if wide and j.spec.finishing != "grommets" else float(Orders.finish_minutes(j.spec))) + dur("bag")
	match j.status:
		"unread", "new":
			return handling_minutes(j.spec) + print_minutes(j.spec)
		"entered":
			return dur("send_job") + print_minutes(j.spec) + take + finish
		"queued":
			return print_minutes(j.spec) + take + finish
		"printing":
			return _remaining(j) + take + finish
		"printed":
			return take + finish
		"collected":
			return (dur("roll") if wide else 0.0) + finish
		"finished":
			return dur("bag")
	return 0.0


## An order coming due that isn't ready: while you're this behind, nobody new walks in.
func behind_on() -> Variant:
	for j in jobs:
		if j.due_day != day or j.status in ["bagged", "picked_up", "canceled"]:
			continue
		var owner: Variant = cust(j.customer_id)
		if owner == null or owner.state == "gone":
			continue
		if time + minutes_to_ready(j) + Cfg.DIRECTOR.behind_buffer >= j.due_at:
			return j
	return null


func _backlog(rush: bool, machine: String) -> float:
	var minutes := 0.0
	for j in jobs:
		if j.machine != machine:
			continue
		if j.status == "printing":
			minutes += _remaining(j)
		elif j.status == "queued" and (not rush or j.rush):
			minutes += print_minutes(j.spec)
	return minutes / (1.0 + perks.get("lane_" + machine, 0))


func last_due_at() -> float:
	return close_at - Cfg.CLOSING.due_buffer


func morning_due_at(spec: Dictionary, key: int) -> float:
	return minf(last_due_at(), maxf(morning_time(key), roundf(print_minutes(spec) + handling_minutes(spec) + Cfg.RUSH_BUFFER)))


func estimate_ready_at(spec: Dictionary, rush: bool) -> float:
	return roundf(time + _backlog(rush, Orders.machine_for(spec)) + print_minutes(spec) + handling_minutes(spec))


## What you know when someone reaches the counter.
func quote_for(c: Dictionary) -> Dictionary:
	var q := {
		"standard": null, "rush": null, "self_serve_cents": null, "self_serve_blocker": "", "timing": null,
		"need_by": null, "standard_ready_at": time, "rush_ready_at": time, "tomorrow": false, "morning_at": 0.0,
		"your_minutes": 0, "print_minutes": 0, "ship": null, "doable": true, "worth": false, "value_cents": 0,
		"behind": behind_on(),
	}
	if is_print_kind(c.kind) and c.spec != null:
		var spec: Dictionary = c.spec
		q.timing = c.timing
		q.need_by = c.need_by
		q.standard = Orders.full_service(spec, false)
		q.print_minutes = roundi(print_minutes(spec))
		q.your_minutes = roundi(Cfg.RESPOND_MINUTES.take + handling_minutes(spec) + dur("ring_up"))
		q.standard_ready_at = maxf(estimate_ready_at(spec, false), time + Cfg.STANDARD_LEAD)
		q.rush_ready_at = estimate_ready_at(spec, true) + Cfg.RUSH_BUFFER
		q.tomorrow = c.timing == "tomorrow" or q.standard_ready_at > last_due_at()
		q.morning_at = morning_due_at(spec, c.id)
		if c.need_by != null and c.need_by < q.standard_ready_at and q.rush_ready_at < q.standard_ready_at and q.rush_ready_at <= last_due_at():
			q.rush = Orders.full_service(spec, true)
		var blocker := Orders.self_serve_blocker(spec)
		if blocker == "" and c.refused_ss:
			blocker = "They want full service."
		if blocker == "" and copier.status != "ok":
			blocker = "The self-serve copier is broken."
		q.self_serve_blocker = blocker
		if blocker == "":
			q.self_serve_cents = Orders.self_serve_price(spec)
		q.doable = c.need_by == null or minf(q.standard_ready_at, q.rush_ready_at) <= c.need_by
		q.value_cents = q.standard.total
		q.worth = q.value_cents >= Cfg.WORTH_MIN_CENTS
	elif c.kind == "ship":
		q.ship = Orders.ship_quote(c.weight, c.service)
		q.value_cents = q.ship.store
		q.worth = q.value_cents >= Cfg.WORTH_MIN_CENTS
	elif c.kind == "passport_photos":
		q.value_cents = Cfg.PASSPORT_CENTS
		q.worth = true
	elif c.kind == "shredding":
		q.value_cents = c.weight * Cfg.SHRED_PER_LB
		q.worth = q.value_cents >= Cfg.WORTH_MIN_CENTS
	elif c.kind == "order_pickup":
		var j: Variant = job(c.job_id)
		q.value_cents = j.price if j != null and not j.prepaid else 0
		q.worth = q.value_cents >= Cfg.WORTH_MIN_CENTS
	return q


# =====================================================================================================
# the manager: heat, complaints, failures, messages
# =====================================================================================================

func add_heat(amount: float, cause: String) -> void:
	if independent:
		return  # (nobody to answer to)
	manager.heat = clampf(manager.heat + amount, 0, 100)
	manager.heat_by[cause] += amount


static func manager_mood(heat: float) -> String:
	if heat >= Cfg.HEAT.strike_at:
		return "furious"
	if heat >= Cfg.HEAT.warn_at:
		return "annoyed"
	return "calm"


const SENDER := {"complaint": "", "packages_left": "", "survey": "Customer survey", "warning": "Corporate", "write_up": "Corporate", "fired": "Corporate", "reward": "Corporate"}


static func draft(pool_kind: String, vars: Dictionary, at: float, heat: float, cause: String, index := 0, tags: Dictionary = {}) -> Dictionary:
	var line := Lines.pick_line(Lines.pool("messages"), pool_kind, tags, index)
	var kind := "complaint" if pool_kind == "packages_left" else pool_kind
	var from: String = SENDER.get(pool_kind, "")
	if from == "":
		from = str(vars.get("name", "A customer"))
	return {"kind": kind, "from": from, "subject": Lines.fill(line.get("subject", ""), vars), "body": Lines.fill(line.text, vars), "at": at, "heat": heat, "cause": cause}


func deliver(d: Dictionary) -> void:
	post_message(d.kind, d.from, d.subject, d.body)
	if d.heat:
		add_heat(d.heat, d.cause)
	if d.kind == "reward":
		mc_say("hollow_reward")
	elif d.kind == "warning":
		mc_say("warning")
	elif d.kind == "write_up":
		mc_say("write_up")


func post_message(kind: String, from: String, subject: String, body: String, job_id := -1) -> void:
	var m := {"id": new_id(), "kind": kind, "from": from, "at": time, "subject": subject, "body": body, "job_id": job_id, "read": false}
	if wifi.down and kind == "web_order":
		held_messages.append(m)
		return
	messages.append(m)
	emit("message", {"message_id": m.id, "subject": subject})


const NOTE_KINDS := ["walked_out", "missing_order", "never_ready", "packages_left", "copier_broken", "lost_sale", "lost_business", "wrong_order"]


func record_failure(kind: String, vars: Dictionary, customer_id := -1, job_id := -1) -> void:
	var ctx := {"kind": kind, "job": "yes" if vars.has("job") else null, "where": vars.get("where")}
	var text := Lines.say(Lines.pool("failures"), "failure", ctx, 0, vars)
	failures.append({"time": time, "kind": kind, "text": text, "customer_id": customer_id, "job_id": job_id})
	log_line(text)
	emit("failure", {"text": text, "failure": kind})
	think("failure")
	if kind in NOTE_KINDS and not independent:
		var n := 0
		for f in failures:
			if f.kind == kind:
				n += 1
		if n == 1:
			var note := Lines.pick_line(Lines.pool("failures"), "manager_note", {"kind": kind})
			post_message("note", "Corporate", note.get("subject", ""), Lines.fill(note.text, vars))


func on_ignore() -> void:
	add_heat(Cfg.HEAT.ignore, "ignoring")


func on_turn_away(q: Dictionary) -> void:
	stats.turned_away += 1
	if not q.doable or not q.worth or q.behind != null or time >= close_at:
		return
	stats.lost_sales += 1
	stats.lost_sales_cents += q.value_cents
	add_heat(Cfg.HEAT.lost_sale + (Cfg.HEAT.lost_big_sale if q.value_cents >= Cfg.HEAT.big_sale_cents else 0), "lost_sales")


func lost_business(c: Dictionary, value: int) -> void:
	stats.business_lost += 1
	add_heat(Cfg.BUSINESS.lost_heat, "lost_sales")
	record_failure("lost_business", {"name": c.name, "money": Lines.money(value)}, c.id)


func on_late(j: Dictionary) -> void:
	if j.late:
		return
	j.late = true
	stats.late_orders += 1
	add_heat(Cfg.HEAT.late, "complaints")


func on_unfinished(j: Dictionary) -> void:
	j.late = true
	stats.late_orders += 1
	add_heat(Cfg.HEAT.unfinished, "complaints")


func _between(roll: float, span: Array) -> float:
	return span[0] + floor(roll * (span[1] - span[0] + 1))


func on_leave(c: Dictionary, walked_out: bool) -> void:
	_maybe_survey(c, walked_out)
	var mood := mood_of(c)
	var cause := "ignoring" if c.ignored > 0 else "complaints"
	if walked_out:
		add_heat(Cfg.HEAT.walkout, cause)
	if Rng.keyed([day_seed, "complaint", c.id, day]) >= Cfg.COMPLAINT_CHANCE[mood]:
		return
	manager.complaints += 1
	var at := time + _between(Rng.keyed([day_seed, "complaint-delay", c.id]), Cfg.COMPLAINT_DELAY)
	var about := _complaint_about(c)
	var tags := {"about": about.key, "job": "yes" if about.has("job") else null}
	var m := draft("complaint", {"name": c.name, "job": about.get("job", "")}, at, Cfg.HEAT.complaint, cause, 0, tags)
	if Rng.keyed([day_seed, "complaint-when", c.id, day]) < Cfg.COMPLAINT_SAME_DAY and at < close_at:
		manager.scheduled.append(m)
	else:
		m.at = 0
		manager.morning.append(m)


func _maybe_survey(c: Dictionary, walked_out: bool) -> void:
	if Rng.keyed([day_seed, "survey", c.id, day]) >= Cfg.SURVEY.chance:
		return
	var mood := mood_of(c)
	var j: Variant = job(c.job_id)
	var reason: Variant = null
	if c.could_ss:
		reason = "could_self_serve"
	elif walked_out:
		reason = "walked_out"
	elif j != null and j.fee > 0:
		reason = "full_service"
	var result: Variant = null
	if c.could_ss or walked_out or mood == "angry":
		result = "bad"
	elif mood == "happy" and c.outcome == "served":
		result = "good"
	if result == null:
		return
	var line := Lines.pick_line(Lines.pool("messages"), "survey", {"result": result, "reason": reason})
	stats.surveys += 1
	if result == "bad":
		stats.bad_surveys += 1
	deliver({"kind": "survey", "from": "Customer survey", "subject": Lines.fill(line.get("subject", ""), {"name": c.name}), "body": line.text, "at": time, "heat": Cfg.SURVEY.bad_heat if result == "bad" else Cfg.SURVEY.good_heat, "cause": "complaints"})


func _complaint_about(c: Dictionary) -> Dictionary:
	var j: Variant = job(c.job_id)
	if j != null and not Orders.wrong_fields(j.asked, j.spec).is_empty():
		return {"key": "wrong_order", "job": j.id}
	if j != null and j.late:
		return {"key": "late", "job": j.id}
	if j != null and j.smudge == "accepted":
		return {"key": "smudged", "job": j.id}
	if j != null and j.skipped:
		return {"key": "unfinished", "job": j.id}
	var key := "general"
	if c.outcome == "left":
		key = "walked_out"
	elif c.outcome == "turned_away":
		key = "turned_away"
	elif c.ignored > 0:
		key = "ignored"
	return {"key": key, "job": j.id} if j != null else {"key": key}


## 1 to 5, from how their visit went: great work is a 5, an angry customer a 1 or 2.
func review_stars(c: Dictionary) -> int:
	var coin := Rng.keyed([day_seed, "review-stars", c.id])
	var work: String = c.get("work", "")
	if c.outcome == "turned_away" or c.outcome == "left":
		return 1 if coin < 0.6 else 2  # (they came for nothing)
	match mood_of(c):
		"angry":
			return 1 if coin < 0.6 else 2
		"neutral":
			return 2 if work == "sloppy" else 3
	if work == "great":
		return 5
	return 5 if coin < 0.5 else 4


## Some customers write a store review on the way out (a keyed roll, so it never shifts anything else).
func _maybe_review(c: Dictionary) -> void:
	if c.outcome == "closed" or c.outcome == "balked":
		return
	if c.state == "gone" and c.ss_until != null and c.choices == 0:
		return  # (used the copier and left: you never met)
	if Rng.keyed([day_seed, "review", c.id]) >= Cfg.REVIEWS.chance:
		return
	var stars := review_stars(c)
	var j: Variant = job(c.job_id)
	var tags := {"stars": "good" if stars >= 4 else ("ok" if stars == 3 else "bad")}
	if stars >= 4:
		tags["request"] = j.kind if j != null else c.kind
	elif stars <= 2:
		var about: String = _complaint_about(c).key
		tags["about"] = "sloppy" if about == "general" and c.get("work", "") == "sloppy" else about
	# Nobody writes what someone else just wrote: try another line for their order, then a general one.
	var text := ""
	for i in 8:
		var t := tags if i < 3 else {"stars": tags.stars}
		text = Lines.say(Lines.pool("reviews"), "review", t, c.id + i)
		if not text in said_lately:
			break
	var own: String = c.get("story", {}).get("review", {}).get(tags.stars, "")
	if own != "" and j != null and Rng.keyed([day_seed, "own-review", c.id]) < 0.6:
		text = own
	said_lately.append(text)
	if said_lately.size() > 12:
		said_lately.pop_front()
	reviews.append({"name": c.name, "stars": stars, "text": text, "day": day, "at": time, "seen": false})
	emit("review", {"stars": stars})


## The average of some reviews, or 0 when there are none.
static func rating(list: Array) -> float:
	var total := 0.0
	for r in list:
		total += r.stars
	return total / list.size() if not list.is_empty() else 0.0


func _add_flag(kind: String, due_day: int, due_at: float, name: String) -> void:
	manager.flags.append({"kind": kind, "due_day": due_day, "due_at": due_at, "name": name})


func on_smudged_handed_over(c: Dictionary) -> void:
	var at := time + _between(Rng.keyed([day_seed, "smudge-delay", c.id]), Cfg.FLAGS.smudge_delay)
	if Rng.keyed([day_seed, "smudge-back", c.id]) < Cfg.FLAGS.smudge_same_day and at < close_at:
		_add_flag("smudged_return", day, at, c.name)
	else:
		_add_flag("smudged_return", day + 1, morning_time(c.id), c.name)


func run_consequences() -> void:
	var still := []
	for d in manager.scheduled:
		if d.at <= time:
			deliver(d)
		else:
			still.append(d)
	manager.scheduled = still
	var keep := []
	var due := []
	for f in manager.flags:
		if f.due_day <= day and f.due_at <= time:
			due.append(f)
		else:
			keep.append(f)
	if due.is_empty():
		return
	manager.flags = keep
	for f in due:
		_fire_flag(f)


func _fire_flag(f: Dictionary) -> void:
	match f.kind:
		"packages_left":
			deliver(draft("packages_left", {"name": f.name}, time, Cfg.HEAT.flag, "ignoring"))
		"damaged_box", "smudged_return", "wrong_label":
			add_heat(Cfg.HEAT.flag, "complaints")
			manager.visits_due.append({"name": f.name, "about": f.kind})
			record_failure("damaged_package" if f.kind == "damaged_box" else f.kind, {"name": f.name})
			var what: String = {"damaged_box": "a damaged box", "smudged_return": "smudged copies", "wrong_label": "a package that came back"}[f.kind]
			log_line("%s is coming back about %s." % [f.name, what])


# =====================================================================================================
# the flow director
# =====================================================================================================

func _create_director() -> Dictionary:
	var b: Rng = rng.business
	var count := int(Rng.weighted(b.next(), Cfg.BUSINESS.per_day))
	if day < Cfg.STARTS.business:
		count = 0
	elif day == Cfg.STARTS.business:
		count = maxi(1, count)
	var at := []
	for i in count:
		at.append(roundf(close_at * (Cfg.BUSINESS.window[0] + b.next() * (Cfg.BUSINESS.window[1] - Cfg.BUSINESS.window[0]))))
	at.sort()
	var r: Rng = rng.director
	return {
		"enabled": true, "next_at": float(r.randint(Cfg.DIRECTOR.first_arrival[0], Cfg.DIRECTOR.first_arrival[1])),
		"arrivals": 0, "business_at": at, "fresh": Cfg.new_jobs(day).filter(func(k): return k in Cfg.MIX and Cfg.MIX[k] > 0),
		"regular_at": 1 if day > 2 else 2,
	}


## Someone who didn't take up any of your time doesn't count: someone else comes instead.
func refund_arrival(_c: Dictionary) -> void:
	director.arrivals = maxi(0, director.arrivals - 1)


func _day_is_full() -> bool:
	return director.arrivals + director.business_at.size() >= plan.customers


## Spreads whoever's still to come over what's left of the day.
func _next_gap() -> float:
	var d := director
	var left: int = plan.customers - d.arrivals - d.business_at.size()
	var span: float = close_at - Cfg.DIRECTOR.truck_hold - time
	var j: Array = Cfg.DIRECTOR.jitter
	return maxf(2, span / maxi(1, left) * (j[0] + rng.director.next() * (j[1] - j[0])))


func ready_to_return() -> Array:
	var out := []
	for c in customers:
		if c.state != "away" or c.job_id == -1:
			continue
		var j: Variant = job(c.job_id)
		if j == null or j.status in ["picked_up", "canceled"] or j.due_day > day:
			continue
		if j.status == "bagged" or time >= j.pickup_at:
			out.append(c)
	return out


func run_director() -> void:
	var d := director
	var open := time < close_at
	var active := active_count()
	var t := truck
	var early: bool = time >= t.arrives_at - Cfg.DIRECTOR.truck_hold and active < 1
	if t.status == "coming" and (early or (time >= t.arrives_at and (active < plan.at_once or time > close_at))):
		t.status = "waiting"
		t.arrives_at = time
		t.leaves_at = time + Cfg.SHIPPING.truck_waits
		var got := shelve(rng.shelf.randint(Cfg.SHIPPING.deliveries[0], Cfg.SHIPPING.deliveries[1]))
		if not got.is_empty():
			log_line("The driver dropped off %s for pickup." % Lines.plural(got.size(), "package"))
		log_line("The carrier truck is here.")
		emit("truck_arrived")
		return
	var gentle: bool = day <= Cfg.DIRECTOR.gentle_days  # (the first days wait for you: later ones don't)
	var truck_due: bool = gentle and ((t.status == "coming" and time >= t.arrives_at - Cfg.DIRECTOR.truck_hold) or t.status == "waiting")
	if not d.enabled or not open:
		return
	if not d.business_at.is_empty() and time >= d.business_at[0] and active < plan.at_once:
		d.business_at.pop_front()
		var c := spawn_customer("business")
		d.arrivals += 1
		log_line("%s, a business client, came in." % c.name)
		return
	for c in ready_to_return():
		var j: Dictionary = job(c.job_id)
		if time >= j.pickup_at and (active < plan.at_once or j.status != "bagged"):
			return_customer(c)
			log_line("%s came back for their order." % c.name)
			return
	if time < d.next_at or truck_due:
		return
	if active >= plan.at_once or (gentle and behind_on() != null):
		return
	if not manager.visits_due.is_empty():
		var v: Dictionary = manager.visits_due.pop_front()
		var c := spawn_customer("complaint", {"name": v.name, "about": v.about})
		log_line("%s came back, unhappy." % c.name)
	elif not _day_is_full() and not regulars.is_empty() and d.arrivals >= d.regular_at:
		_regular_arrives(regulars.pop_front())
		d.arrivals += 1
		d.regular_at = d.arrivals + maxi(2, plan.customers / 3)
	elif not _day_is_full():
		var what := _pick_arrival()
		if _arrive(what):
			d.arrivals += 1
	else:
		return
	d.next_at = time + _next_gap()


func _pick_arrival() -> String:
	# The first day of a new kind of job always has one, early.
	if not director.fresh.is_empty() and director.arrivals >= 1:
		return director.fresh.pop_front()
	var weights: Dictionary = {}
	for k in Cfg.MIX:
		if day >= Cfg.STARTS.get(k, 1):
			weights[k] = float(Cfg.MIX[k]) * float(special.get("mix", {}).get(k, 1.0))
	weights.package_pickup = weights.package_pickup * minf(on_the_shelf().size(), 3) / 2.0
	if printer.status == "printing":
		for k in Cfg.DIRECTOR.quick:
			if weights.has(k):
				weights[k] *= Cfg.DIRECTOR.interleave
	return Rng.weighted(rng.director.next(), weights)


func _regular_arrives(who: Dictionary) -> Dictionary:
	var r := regular(who.id)
	var c := spawn_customer(r.kind, {"name": r.name})
	c["regular"] = r.id
	c["hearts"] = int(who.hearts)
	be(c, Person.plain())
	c["story"] = {}  # (they have their own)
	if c.spec != null:
		c.spec.item = r.get("item", Cfg.PRINT_REQUESTS[r.kind].item)
	c.give_up = give_up_for(r.kind) * (Cfg.REGULARS.friend_patience if who.hearts >= Cfg.REGULARS.hearts else Cfg.REGULARS.patience)
	log_line("%s is back." % r.name if who.hearts > 0 else "%s came in." % r.name)
	return c


func has_machine_for(kind: String) -> bool:
	return machines_owned == null or not Cfg.NEEDS.has(kind) or Cfg.NEEDS[kind] in machines_owned


func _arrive(what: String) -> bool:
	if not has_machine_for(what):
		_no_machine(what)
		return true
	if what == "web_order":
		var j := place_web_order()
		log_line("Web order #%d came in." % j.id)
		return true
	var c := spawn_customer(what)
	log_line("%s came in." % c.name)
	return not _go_straight_to_self_serve(c)


## They wanted something you can't make, so they leave. Corporate hears about it.
func _no_machine(kind: String) -> void:
	stats.no_machine += 1
	add_heat(Cfg.HEAT.no_machine, "lost_sales")
	var need := Cfg.entry(Cfg.MACHINE_SHOP, Cfg.NEEDS[kind])
	record_failure("no_machine", {"name": roll_name(rng.director), "what": Cfg.JOB_NAME[kind].to_lower().replace("t-shirts", "T-shirts"), "machine": need.name.to_lower()})


func _go_straight_to_self_serve(c: Dictionary) -> bool:
	if not is_print_kind(c.kind) or c.timing != "wait" or Orders.self_serve_blocker(c.spec) != "":
		return false
	if Rng.keyed([day_seed, "go-alone", c.id]) >= Cfg.REACTIONS.go_alone * Person.effect(Person.of(c), "alone"):
		return false
	if copier.status == "ok":
		customer_say(c, "reaction", {"reaction": "go_alone"})
		start_self_serve(c)
		return true
	if copier.sign:
		c.mood += Cfg.MOOD.bad_work
		leave(c, "balked")
		log_line("%s saw the out of order sign and left." % c.name)
		return true
	c.kind = "self_serve_help"
	return false


# =====================================================================================================
# machines, bad luck, the truck
# =====================================================================================================

func smudge_chance() -> float:
	return Cfg.smudge_chance(day)


func queue_job(j: Dictionary) -> void:
	j.status = "queued"
	var q: Array = printer.queue if j.machine == "printer" else machines[j.machine].queue
	q.append(j.id)
	q.sort_custom(func(a, b):
		var ja: Dictionary = job(a)
		var jb: Dictionary = job(b)
		if ja.rush != jb.rush:
			return ja.rush
		return ja.due_day * 10000 + ja.due_at < jb.due_day * 10000 + jb.due_at)


func run_printer(dt: float) -> void:
	var p := printer
	if p.status == "jammed" or p.status == "tray_empty":
		return
	if p.current == -1:
		if p.queue.is_empty():
			p.status = "idle"
			return
		p.current = p.queue.pop_front()
		job(p.current).status = "printing"
		p.warmup_left = Cfg.PRINTER.warmup
		p.status = "printing"
	var j: Variant = job(p.current)
	if j == null:
		p.current = -1
		return
	var left := dt
	if p.warmup_left > 0:
		var w := minf(left, p.warmup_left)
		p.warmup_left -= w
		left -= w
	if left <= 0:
		return
	var n := minf(left * sheets_per_minute(), j.sheets - j.sheets_printed)
	if p.sheets_today + n >= p.paper_out_at:
		n = maxf(0, p.paper_out_at - p.sheets_today)
		j.sheets_printed += n
		p.sheets_today += n
		p.status = "tray_empty"
		p.paper_out_at = 1.0e12
		log_line("The printer's out of paper.")
		emit("paper_out")
		return
	j.sheets_printed += n
	p.sheets_today += n
	stats.sheets += n
	if j.sheets_printed >= j.sheets - 0.001:
		j.sheets_printed = float(j.sheets)
		j.status = "printed"
		if rng.smudge.next() < smudge_chance():
			j.smudged = true
		p.current = -1
		emit("job_printed", {"job_id": j.id})


func run_machines(dt: float) -> void:
	for name in machines:
		var m: Dictionary = machines[name]
		if m.current == -1:
			var feed: String = m.get("feed", name)
			var queue: Array = printer.queue if feed == "printer" else machines[feed].queue
			if queue.is_empty() or (feed == "printer" and printer.current == -1 and printer.status == "idle"):
				continue
			m.current = queue.pop_front()
			var nj: Dictionary = job(m.current)
			nj.status = "printing"
			m.total = print_minutes(nj.spec)
			m.left = m.total
		m.left -= dt
		var j: Dictionary = job(m.current)
		j.sheets_printed = j.sheets * clampf(1.0 - m.left / m.total, 0.0, 1.0)
		if m.left <= 0:
			j.status = "printed"
			m.current = -1
			if m.get("feed", "") == "printer":
				stats.sheets += j.sheets
			emit("job_printed", {"job_id": j.id})


func run_events() -> void:
	if not events_on or bad_luck == null or bad_luck.status != "pending" or time < bad_luck.at:
		return
	if bad_luck.kind == "printer_jam" and printer.status != "printing":
		return
	bad_luck.status = "active"
	bad_luck.fired_at = time
	match bad_luck.kind:
		"printer_jam":
			printer.status = "jammed"
			stats.jams += 1
		"copier_dies":
			copier.status = "broken"
		"card_reader_down":
			card_reader = "down"
		"box_rips":
			box_rips = true
		"wifi_drop":
			wifi.down = true
			wifi.back_at = time + Cfg.EVENTS.wifi_outage
	var line := Lines.pick_line(Lines.pool("events"), "event", {"event": bad_luck.kind})
	log_line(line.text)
	emit("bad_luck", {"text": line.text, "subject": line.get("subject", "")})
	think("event")


func _fix_event(kind: String, status := "fixed") -> void:
	if bad_luck != null and bad_luck.kind == kind and bad_luck.status == "active":
		bad_luck.status = status


func run_restarts() -> void:
	if card_reader == "restarting" and time >= reader_back_at:
		card_reader = "ok"
		_fix_event("card_reader_down")
		log_line("The card reader's back.")
	if wifi.down and time >= wifi.back_at:
		wifi.down = false
		var was_restart: bool = wifi.restarting
		wifi.restarting = false
		_fix_event("wifi_drop", "fixed" if was_restart else "ignored")
		for m in held_messages:
			messages.append(m)
			emit("message", {"message_id": m.id, "subject": m.subject})
		held_messages.clear()
		log_line("The Wi-Fi's back.")


func run_truck() -> void:
	var t := truck
	if t.status != "waiting":
		return
	var with_customer: bool = customers.any(func(c): return c.state == "talking")
	if time < t.leaves_at:
		return
	if with_customer and time < t.arrives_at + Cfg.SHIPPING.truck_waits_max:
		return
	var binned := _binned()
	t.status = "gone"
	if binned.is_empty():
		t.handed_off = true
		log_line("The truck left.")
	else:
		t.left_behind = binned.size()
		record_failure("packages_left", {"count": Lines.plural(binned.size(), "package")})
		record_choice("ignore", "truck")
		log_line("The truck left without the outbound bin.")
	emit("truck_left")


func _binned() -> Array:
	var out := []
	for p in packages:
		if p.status == "binned":
			out.append(p)
	return out


func run_self_serve() -> void:
	for c in customers:
		if c.state != "self_serve":
			continue
		if copier.status == "broken":
			c.kind = "self_serve_help"
			c.state = "line"
			c.line_ticket = next_line_no
			next_line_no += 1
			reset_patience(c)
			customer_say(c, "request", {"request": "self_serve_help", "scene": "copier_broken"})
			continue
		if c.help_at != null and time >= c.help_at:
			c.help_at = null
			c.kind = "self_serve_help"
			c.state = "line"
			c.line_ticket = next_line_no
			next_line_no += 1
			reset_patience(c)
			continue
		if time >= c.ss_until:
			var cents := Orders.self_serve_price(c.spec)
			revenue += cents
			stats.self_serve_cents += cents
			emit("paid", {"cents": cents, "at": "self_serve"})
			leave(c, "served")


## Late means the customer waited: here for it, past the promised time, and it isn't ready.
func check_late() -> void:
	for c in customers:
		if not (c.state in ["line", "talking", "waiting"]):
			continue
		var j: Variant = job(c.job_id)
		if j == null or j.late or j.status in ["bagged", "picked_up", "canceled"]:
			continue
		if j.due_day == day and time > j.due_at:
			on_late(j)
			c.mood += Cfg.MOOD.late
			record_failure("late_order", {"name": c.name, "job": j.id}, c.id, j.id)


## A finished order pulls its waiting customer to the counter (front of the line).
func come_up() -> void:
	for c in customers:
		if c.state != "waiting":
			continue
		var j: Variant = job(c.job_id)
		if j == null or j.status != "bagged":
			continue
		var front := next_line_no
		for o in customers:
			if o.state == "line":
				front = mini(front, o.line_ticket)
		c.kind = "order_pickup"
		c.state = "line"
		c.line_ticket = front - 1
		reset_patience(c)
		log_line("%s saw their order's ready and came up." % c.name)
		emit("customer_arrived", {"customer_id": c.id, "ready": true})


func run_answer_timeouts() -> void:
	if task != null:
		return
	for c in customers:
		if c.state == "talking" and c.get("with", "") == "" and c.answer_by != null and time > c.answer_by:
			_answer(c, "ignore", true)


# =====================================================================================================
# the clock
# =====================================================================================================

func tick(dt: float) -> void:
	if over:
		return
	var left := dt
	while left > 0.0001:
		var step := minf(left, 0.5)
		left -= step
		_tick(step)
		if over:
			return


func _tick(dt: float) -> void:
	var was := time
	time += dt
	run_director()
	run_events()
	run_employee(dt)
	run_staff(dt)
	run_patience(dt)
	run_answer_timeouts()
	run_consequences()
	run_printer(dt)
	run_machines(dt)
	run_self_serve()
	run_truck()
	run_restarts()
	check_late()
	come_up()
	if time < close_at and active_count() == 0:
		stats.idle_minutes += dt
	if was < close_at and time >= close_at:
		_close_store()
	if closed and time >= next_overtime_line:
		next_overtime_line = time + Cfg.CLOSING.overtime_line_every
		mc_say("overtime")
	if time >= close_at + Cfg.CLOSING.sent_home_after:
		go_home(true)


func _close_store() -> void:
	closed = true
	next_overtime_line = close_at + Cfg.CLOSING.overtime_line_every
	var lingered := false
	for c in customers:
		if c.state == "line":
			var j: Variant = job(c.job_id)
			if j != null and not (j.status in ["picked_up", "canceled"]):
				if j.status != "bagged":
					c.state = "away"
				continue
			if not lingered and Rng.keyed([day_seed, "linger", c.id]) < Cfg.CLOSING.linger_chance:
				c.lingering = true
				lingered = true
				customer_say(c, "linger")
			else:
				customer_say(c, "closed")
				leave(c, "closed")
		elif c.state == "self_serve":
			var cents := Orders.self_serve_price(c.spec)
			revenue += cents
			stats.self_serve_cents += cents
			leave(c, "served")
		elif c.state == "waiting":
			var j: Variant = job(c.job_id)
			if j != null and j.status != "bagged":
				c.state = "away"
	for j in jobs:
		if j.due_day == day and not (j.status in ["bagged", "picked_up", "canceled"]):
			var owner: Variant = cust(j.customer_id)
			if owner != null and owner.state != "gone":
				on_unfinished(j)
				record_failure("never_ready", {"name": owner.name, "job": j.id}, owner.id, j.id)
	if bad_luck != null and bad_luck.status == "active" and bad_luck.kind in ["printer_jam", "copier_dies", "card_reader_down"]:
		var thing: String = {"printer_jam": "printer", "copier_dies": "self-serve copier", "card_reader_down": "card reader"}[bad_luck.kind]
		if not (bad_luck.kind == "copier_dies" and copier.sign):
			add_heat(Cfg.EVENTS.unhandled_heat, "ignoring")
			record_failure("left_broken", {"thing": thing})
	mc_say("closing")
	log_line("It's 5:00. The door's locked.")
	emit("closed")


## What would be left behind if you went home now.
func left_undone() -> Array:
	var out := []
	if workflow != null:
		out.append(workflow_label())
	for c in customers:
		if c.state == "line" or c.state == "talking":
			out.append("%s is still here" % c.name)
	for j in jobs:
		if j.status in ["new", "unread", "entered", "printed", "collected", "finished"]:
			var owner: Variant = cust(j.customer_id)
			if owner != null and owner.state != "gone":
				out.append("Order #%d isn't done" % j.id)
	for p in packages:
		if p.status in ["labeled", "scanned"] and p.paid:
			out.append("Package #%d isn't in the bin" % p.id)
		if p.kind == "shred" and p.status == "paid":
			out.append("%s's shredding isn't done" % p.to)
	return out


func go_home(sent_home := false) -> String:
	if over:
		return "The day's over."
	if time < close_at and not sent_home:
		return "It's not 5:00 yet."
	_staff_wrap_up()
	var undone := left_undone()
	var overtime := maxf(0, time - close_at)
	var on_time := overtime <= Cfg.CLOSING.on_time_grace and undone.is_empty()
	if on_time:
		add_heat(-Cfg.CLOSING.on_time_reward, "overtime")
		mc_say("on_time")
	add_heat(Cfg.CLOSING.left_undone_heat * undone.size(), "complaints")
	if not undone.is_empty():
		record_failure("left_work", {"count": Lines.plural(undone.size(), "thing")})
	var extra := maxf(0, overtime - Cfg.CLOSING.on_time_grace)
	add_heat(floor(extra / 10.0) * Cfg.CLOSING.overtime_heat_per_10, "overtime")
	# Corporate's sales goal: the further short, the worse.
	if revenue < plan.goal:
		add_heat(ceilf(Cfg.HEAT.missed_goal * (1.0 - float(revenue) / plan.goal)), "lost_sales")
	elif revenue >= plan.goal * 1.5:
		add_heat(-Cfg.HEAT.goal_beaten, "lost_sales")
	if sent_home:
		mc_say("sent_home")
	for c in customers:
		if c.state == "line" or c.state == "talking":
			var j: Variant = job(c.job_id)
			if j != null and not (j.status in ["picked_up", "canceled"]):
				c.state = "away"
			else:
				leave(c, "closed")
	workflow = null
	set_aside = null
	task = null
	went_home = {"at": time, "on_time": on_time, "overtime": overtime, "left_undone": undone, "sent_home": sent_home}
	over = true
	emit("day_over")
	return ""


# =====================================================================================================
# what needs you
# =====================================================================================================

func line() -> Array:
	var out := []
	for c in customers:
		if c.state == "line":
			out.append(c)
	out.sort_custom(func(a, b): return a.line_ticket < b.line_ticket)
	return out


## The customer you have at the counter (or whoever's acting has).
func talking() -> Variant:
	for c in customers:
		if c.state == "talking" and c.get("with", "") == acting:
			return c
	return null


func active_count() -> int:
	var n := 0
	for c in customers:
		if (c.state == "line" or c.state == "talking") and not c.lingering:
			n += 1
	for j in jobs:
		if j.status in ["new", "unread", "entered", "printed", "collected", "finished"]:
			var owner: Variant = cust(j.customer_id)
			if owner != null and owner.state != "gone":
				n += 1
	if printer.status == "jammed" or printer.status == "tray_empty":
		n += 1
	if copier.status == "broken" and not copier.sign:
		n += 1
	if card_reader == "down":
		n += 1
	if truck.status == "waiting" and not _binned().is_empty():
		n += 1
	for p in packages:
		if p.status in ["labeled", "scanned"] and p.paid:
			n += 1
		if p.kind == "shred" and p.status == "paid":
			n += 1
	return n


# =====================================================================================================
# workflows and steps
# =====================================================================================================

func workflow_label() -> String:
	if workflow == null:
		return ""
	var label: String = WORKFLOW_LABEL.get(workflow.kind, workflow.kind)
	if workflow.kind == "chore":
		label = step_def(workflow.type).get("doing", "a quick job").capitalize()
	return label


## Who you're helping right now (for the top bar), or "".
func helping_name() -> String:
	if workflow == null:
		return ""
	var c: Variant = cust(workflow.get("customer_id", -1))
	if c != null:
		return c.name
	var j: Variant = job(workflow.get("job_id", -1))
	if j != null:
		return "order #%d" % j.id
	return ""


## Can the current job be put down, for a quick chore or for someone else to pick up? Never with a customer standing there.
func can_set_aside() -> bool:
	if workflow == null or workflow.kind == "chore":
		return false
	var c: Variant = cust(workflow.get("customer_id", -1))
	return c == null or c.state != "talking"


func _step(type: String, extra: Dictionary = {}) -> Dictionary:
	var d := step_def(type)
	var s := {"type": type, "station": d.station, "hint": d.get("hint", type), "doing": d.get("doing", ""), "alts": []}
	s.merge(extra, true)
	return s


## The next step of the job you're on, or {} when it's done.
func current_step() -> Dictionary:
	if workflow == null:
		return {}
	var w: Dictionary = workflow
	var c: Variant = cust(w.get("customer_id", -1))
	var j: Variant = job(w.get("job_id", -1))
	var p: Variant = pkg(w.get("package_id", -1))
	match w.kind:
		"chore":
			return {} if w.done.has(w.type) else _step(w.type, {"target": w.get("target", -1)})
		"counter":
			if c == null:
				return {}
			return _step("respond") if w.done.has("talk") else _step("talk")
		"take_order", "inbox":
			if j == null:
				return {}
			match j.status:
				"unread":
					return _step("open_message")
				"new":
					return _step("enter_order")
				"entered":
					return _step("send_job", {"hint": "Send it to %s" % Orders.MACHINE_LABEL[j.machine]})
			return {}
		"collect_finish":
			if j == null:
				return {}
			if j.status == "printed":
				if j.machine == "wide":
					return _step("trim")
				return _step("collect", {"hint": "Collect order #%d" % j.id})
			if j.status == "collected":
				if j.smudge == "found":
					return _step("reprint", {"alts": ["use_anyway"], "hint": "It's smudged. Reprint or use anyway"})
				if j.machine == "wide":
					if j.spec.finishing == "grommets" and not j.get("grommeted", false):
						return _step("grommets")
					return _step("roll") if not w.done.has("roll") else _step("bag")
				if j.spec.finishing == "press":
					return _step("press", {"hint": "Press %s" % Lines.plural(j.spec.copies, "shirt")})
				if j.spec.finishing != "none":
					return _step("finish", {"alts": ["skip_finish"], "hint": Orders.FINISHING_HINT.get(j.spec.finishing, Orders.FINISHING_LABEL[j.spec.finishing])})
				return _step("bag")
			if j.status == "finished":
				return _step("bag")
			return {}
		"pickup":
			if c == null or j == null or c.state == "gone" or j.status == "picked_up":
				return {}
			if c.fetched == -1:
				return _step("fetch_bag", {"hint": "Get %s #%d off the shelf" % [c.name, j.id]})
			if j.prepaid:
				return _step("hand_over")
			return _ring_up_step()
		"ship":
			if p == null:
				return {}
			var next := _ship_next(p)
			if next == "" or (not p.paid and (c == null or c.state == "gone")):
				return {}
			if next == "ring_up":
				return _ring_up_step()
			return _step(next, {"alts": ["tape_shut"]} if next == "pack" else {})
		"dropoff":
			if p == null:
				return {}
			if p.status == "new":
				return _step("scan_dropoff")
			if p.status == "scanned":
				return _step("bin")
			return {}
		"release_package":
			if p == null or c == null or c.state == "gone" or p.status == "picked_up":
				return {}
			if c.fetched == -1:
				return _step("find_package", {"hint": "Find %s's package" % c.name})
			return _step("hand_over")
		"self_serve_help":
			if w.done.has("help_self_serve") or w.done.has("out_of_order_sign"):
				return {}
			if copier.status == "broken":
				return _step("fix_copier", {"alts": ["out_of_order_sign"]})
			return _step("help_self_serve")
		"complaint":
			return {} if w.done.has("make_good") else _step("make_good", {"hint": "Make it right"})
		"passport":
			if c == null or c.state == "gone":
				return {}
			if not w.done.has("take_photo"):
				return _step("take_photo")
			if not w.done.has("cut_photos"):
				return _step("cut_photos")
			return _ring_up_step()
		"shredding":
			if p == null:
				return {}
			if p.status == "new":
				return _ring_up_step()
			if p.status == "paid":
				return _step("shred", {"hint": "Shred %s's box (%d lb)" % [p.to, p.weight]})
			return {}
	return {}


## The next step for a package you're shipping, or "" when it's in the bin. All of it's at the register, with the
## customer there; only the bin is at the bench.
static func _ship_next(p: Dictionary) -> String:
	if p.kind != "ship":
		return ""
	if p.status == "labeled":
		return "bin" if p.paid else "ring_up"
	return {"new": "pack", "boxed": "tape", "packed": "weigh", "weighed": "label"}.get(p.status, "")


func _ring_up_step() -> Dictionary:
	var c: Variant = cust(workflow.get("customer_id", -1))
	if c != null and c.pays == "card" and card_reader == "down":
		return _step("manual_ring_up", {"alts": ["fix_card_reader"], "hint": "The card reader's down. Check them out by hand"})
	if c != null and c.pays == "card" and card_reader == "restarting":
		return _step("manual_ring_up", {"hint": "The reader's restarting. Check them out by hand"})
	return _step("ring_up")


## What the customer at the counter owes on this workflow (cents).
func amount_due() -> int:
	if workflow == null:
		return 0
	var j: Variant = job(workflow.get("job_id", -1))
	if workflow.kind == "pickup" and j != null:
		return 0 if j.prepaid else j.price
	if workflow.kind == "passport":
		return Cfg.PASSPORT_CENTS
	var p: Variant = pkg(workflow.get("package_id", -1))
	if p != null:
		return p.charge
	return 0


## Where to go next and what to do there: the one obvious thing. {station, text, action} or {}.
## action: a req for start_task, {"type": "next_please"}, or {} (just a pointer).
func suggested() -> Dictionary:
	if over:
		return {}
	if task != null:
		return {"station": task.station, "text": task.doing.capitalize(), "action": {}}
	var s := current_step()
	if not s.is_empty():
		return {"station": s.station, "text": s.hint, "action": _req_for(s)}
	if workflow == null and set_aside != null:
		return {}
	var todo := _todo()
	for t in todo:
		if can_start(t.action) == "":
			return t
	if not todo.is_empty():  # (all of it needs a spot someone's using)
		var st: String = todo[0].station
		return {"station": st, "text": "Wait. %s" % full_at(st), "action": {}}
	if closed:
		for m in staff:
			if m.workflow != null or m.task != null:
				return {"station": "door", "text": "%s is finishing up" % m.name, "action": {}}
		return {"station": "door", "text": "Go home", "action": {"type": "go_home"}}
	return {}


## Everything there is to do that nobody's on, most pressing first: [{station, text, action}].
func _todo() -> Array:
	var out := []
	var add := func(station: String, text: String, action: Dictionary) -> void:
		if on_it(action.type, _about(action)) == "":
			out.append({"station": station, "text": text, "action": action})
	if truck.status == "waiting" and not _binned().is_empty():
		add.call("shipping", "The truck's here. Hand off the bin", {"type": "hand_off"})
	var c: Variant = talking()
	if c != null:
		add.call("counter", "Talk to %s" % c.name, {"type": "talk", "customer_id": c.id})
	var ln := line()
	var picking_up: bool = not ln.is_empty() and ln[0].kind == "order_pickup" and job(ln[0].job_id) != null and job(ln[0].job_id).status == "bagged"
	if picking_up:
		add.call("counter", "%s is here for their order" % ln[0].name, {"type": "next_please"})
	if printer.status == "jammed":
		add.call("printer", "Clear the jam", {"type": "clear_jam"})
	if printer.status == "tray_empty":
		add.call("printer", "Load paper", {"type": "load_paper"})
	var mine := _my_jobs()
	mine.sort_custom(func(a, b): return _due_key(a) < _due_key(b))
	for j in mine:
		if j.status in ["finished", "collected"]:
			var next := _finish_next(j)
			add.call(step_def(next).station, "Finish order #%d" % j.id, {"type": next, "job_id": j.id})
	for j in mine:
		if j.status == "printed":
			add.call("finishing" if j.machine == "wide" else "printer", "Collect order #%d" % j.id, {"type": "trim" if j.machine == "wide" else "collect", "job_id": j.id})
	for j in mine:
		if j.status == "new" or j.status == "entered":
			add.call("computer", "Finish order #%d" % j.id, {"type": "enter_order" if j.status == "new" else "send_job", "job_id": j.id})
	for m in messages:
		if m.kind == "web_order" and not m.read:
			add.call("computer", "Open the web order", {"type": "open_message", "message_id": m.id})
	if not ln.is_empty() and not picking_up:
		if closed:
			add.call("counter", "Show %s out" % ln[0].name, {"type": "usher_out", "customer_id": ln[0].id})
		else:
			add.call("counter", "Next, please", {"type": "next_please"})
	for p in packages:
		if p.status in ["labeled", "scanned"] and p.paid:
			add.call("shipping", "Put package #%d in the bin" % p.id, {"type": "bin", "package_id": p.id})
	for p in packages:
		if p.kind == "shred" and p.status == "paid":
			add.call("shredder", "Shred %s's box" % p.to, {"type": "shred", "package_id": p.id})
	if copier.status == "broken" and not copier.sign:
		add.call("self_serve", "Fix the self-serve copier", {"type": "fix_copier"})
	if card_reader == "down":
		add.call("computer", "Reset the card reader", {"type": "fix_card_reader"})
	if wifi.down and not wifi.restarting:
		add.call("computer", "Restart the router", {"type": "restart_router"})
	return out


## Which order, package or person something's about, or -1.
func _about(req: Dictionary) -> int:
	for k in ["job_id", "package_id"]:
		if req.has(k):
			return int(req[k])
	if req.has("message_id"):
		var m: Variant = msg(req.message_id)
		return m.job_id if m != null else -1
	return int(req.get("customer_id", -1)) if req.type == "usher_out" else -1


func _due_key(j: Dictionary) -> float:
	return j.due_day * 10000 + j.due_at


func _my_jobs() -> Array:
	var out := []
	for j in jobs:
		var owner: Variant = cust(j.customer_id)
		if owner != null and owner.state != "gone" and j.status != "canceled":
			out.append(j)
	return out


func _req_for(s: Dictionary) -> Dictionary:
	var req := {"type": s.type}
	if workflow != null:
		for k in ["customer_id", "job_id", "package_id", "message_id"]:
			if workflow.has(k):
				req[k] = workflow[k]
	return req


## Everything you could do at a station right now, for the station panel: [{label, req, dont?, why?}].
## why is set (and the button shown greyed) when it can't be done now.
func offers(station: String) -> Array:
	var out := []
	var s := current_step()
	if not s.is_empty() and s.station == station:
		out.append({"label": s.hint, "req": _req_for(s), "step": true})
		for alt in s.alts:
			var r := _req_for(s)
			r.type = alt
			out.append({"label": step_def(alt).get("hint", alt), "req": r, "step": true, "dont": alt in ["skip_finish", "use_anyway", "tape_shut", "out_of_order_sign"]})
	match station:
		"counter":
			var ln := line()
			if not ln.is_empty() and talking() == null:
				if closed:
					out.append({"label": "Show %s out" % ln[0].name, "req": {"type": "usher_out", "customer_id": ln[0].id}})
				else:
					out.append({"label": "Next, please (%d waiting)" % ln.size(), "req": {"type": "next_please"}})
		"computer":
			for j in _my_jobs():
				if (j.status == "new" or j.status == "entered") and (workflow == null or workflow.get("job_id", -1) != j.id):
					out.append({"label": "Order #%d: %s" % [j.id, "enter it" if j.status == "new" else "send it"], "req": {"type": "enter_order" if j.status == "new" else "send_job", "job_id": j.id}})
			for m in messages:
				if m.kind == "web_order" and not m.read:
					out.append({"label": "Open: %s" % m.subject, "req": {"type": "open_message", "message_id": m.id}})
			if card_reader == "down":
				out.append({"label": "Reset the card reader", "req": {"type": "fix_card_reader"}})
			if wifi.down and not wifi.restarting:
				out.append({"label": "Restart the router", "req": {"type": "restart_router"}})
		"printer":
			if printer.status == "jammed":
				out.append({"label": "Clear the jam", "req": {"type": "clear_jam"}})
			if printer.status == "tray_empty":
				out.append({"label": "Load paper", "req": {"type": "load_paper"}})
			for j in _my_jobs():
				if j.status == "printed" and j.machine != "wide" and (workflow == null or workflow.get("job_id", -1) != j.id):
					out.append({"label": "Collect order #%d" % j.id, "req": {"type": "collect", "job_id": j.id}})
		"finishing", "press":
			for j in _my_jobs():
				if j.status in ["finished", "collected"] and step_def(_finish_next(j)).station == station and (workflow == null or workflow.get("job_id", -1) != j.id):
					out.append({"label": "Finish order #%d" % j.id, "req": {"type": _finish_next(j), "job_id": j.id}})
				if station == "press":
					continue
				if j.status == "printed" and j.machine == "wide" and (workflow == null or workflow.get("job_id", -1) != j.id):
					out.append({"label": "Cut order #%d off the roll" % j.id, "req": {"type": "trim", "job_id": j.id}})
		"shipping":
			if truck.status == "waiting":
				if not _binned().is_empty():
					out.append({"label": "Hand the bin to the driver (%d)" % _binned().size(), "req": {"type": "hand_off"}})
					out.append({"label": "Let the truck go", "req": {"type": "let_truck_go"}, "dont": true})
			for p in packages:
				if p.status in ["labeled", "scanned"] and p.paid and (workflow == null or workflow.get("package_id", -1) != p.id):
					out.append({"label": "Put package #%d in the bin" % p.id, "req": {"type": "bin", "package_id": p.id}})
		"shredder":
			for p in packages:
				if p.kind == "shred" and p.status == "paid" and (workflow == null or workflow.get("package_id", -1) != p.id):
					out.append({"label": "Shred %s's box (%d lb)" % [p.to, p.weight], "req": {"type": "shred", "package_id": p.id}})
		"self_serve":
			if copier.status == "broken" and (workflow == null or workflow.kind != "self_serve_help"):
				out.append({"label": "Fix the copier", "req": {"type": "fix_copier"}})
				if not copier.sign:
					out.append({"label": "Put up an out of order sign", "req": {"type": "out_of_order_sign"}, "dont": true})
	for o in out:
		var why := can_start(o.req)
		if why != "":
			o["why"] = why
	return out


func _doing_text() -> String:
	if task != null:
		return task.doing
	var s := current_step()
	if not s.is_empty() and s.doing != "":
		return s.doing
	return workflow_label().to_lower()


## "" if you can, or why not.
func can_start(req: Dictionary) -> String:
	var why := _allowed(req)
	return why if why != "" or req.type in ["go_home", "ask_again"] else _no_spot(req)


## Is there a spot for whoever's acting at the station this needs? "" or who's in the way.
func _no_spot(req: Dictionary) -> String:
	var st := station_for(req)
	if st == "counter":
		var c: Variant = talking()
		if req.type == "usher_out" or (c != null and c.get("reg", -1) != -1):
			return ""
		return "" if free_register() != -1 else full_at("counter")
	return "" if using(st).size() < room_at(st) else full_at(st)


## Is every spot at this station taken by someone else?
func no_room(station: String) -> bool:
	return free_register() == -1 and talking() == null if station == "counter" else using(station).size() >= room_at(station)


## How far along the next person to be done at a station is, 0 to 1.
func progress_at(station: String) -> float:
	var best := 0.0
	for m in staff:
		if m.task != null and m.task.station == station:
			best = maxf(best, m.task.elapsed / m.task.duration)
	return best


func station_for(req: Dictionary) -> String:
	if req.type == "next_please":
		return "counter"
	if req.type == "collect" or req.type == "trim":
		var j: Variant = job(req.get("job_id", -1))
		if j != null and j.machine == "wide":
			return "finishing"
	return step_def(req.type).station


func room_at(station: String) -> int:
	return Cfg.ROOM.get(station, 9) + perks.get("room_" + station, 0)


## Who else is at a station (names; you're "You"). Your spot counts while you're there or on your way to it.
func using(station: String) -> Array:
	var out := []
	for p in everyone():
		if p.id == acting:
			continue
		if p.id == "" and (here == station or _your_station == station):
			out.append("You")
		elif p.id != "" and p.task != null and p.task.station == station:
			out.append(p.name)
	return out


## The register nobody's at (0 is the main one), or -1. While you're standing at the counter, one is yours.
func free_register() -> int:
	var taken := []
	for c in customers:
		if c.state == "talking" and c.get("reg", -1) != -1:
			taken.append(c.reg)
	var free := range(room_at("counter")).filter(func(i): return not i in taken)
	if acting != "":
		if "counter" in [here, _your_station] and not customers.any(func(c): return c.state == "talking" and c.get("with", "") == "" and c.get("reg", -1) != -1):
			free.pop_front()
		return free[-1] if not free.is_empty() else -1  # (they leave the main one to you)
	return free[0] if not free.is_empty() else -1


## "Corinne is on the computer."
func full_at(station: String) -> String:
	var who := using(station)
	if station == "counter":
		who = customers.filter(func(c): return c.state == "talking" and c.get("with", "") != acting and c.get("reg", -1) != -1).map(func(c): return _name_of(c.get("with", "")))
	var place: String = {"computer": "on the computer", "counter": "at the register", "printer": "at the printer", "finishing": "at the finishing table", "shipping": "at the shipping bench", "press": "on the heat press", "shredder": "on the shredder", "photo": "in the photo corner"}.get(station, "there")
	if who.is_empty():
		return "Someone's %s." % place
	return "%s %s %s." % [" and ".join(who), "is" if who.size() == 1 and who[0] != "You" else "are", place]


func _name_of(id: String) -> String:
	for m in staff:
		if m.id == id:
			return m.name
	return "You"


func _allowed(req: Dictionary) -> String:
	var type: String = req.type
	if over:
		return "The day's over."
	if task != null:
		return "You're busy %s." % task.doing
	if type == "next_please":
		if talking() != null:
			return "Someone's already at the counter."
		if line().is_empty():
			return "Nobody's waiting."
		if workflow != null and not _can_switch():
			return "You can't call someone up, you're %s." % _doing_text()
		return ""
	if type == "go_home":
		return "" if closed else "It's not 5:00 yet."
	var about := _about(req)
	var who := on_it(type, about) if about != -1 or type in CHORES else ""
	if who != "":
		return "%s is on it." % who
	if type == "ask_again":
		return "" if current_step().get("type", "") == "respond" else "Nobody to ask."
	if type in CHORES and not _is_current_step(type):
		var why := _chore_blocker(req)
		if why != "":
			return why
		if workflow != null and not can_set_aside():
			return "You can't do that, you're %s." % _doing_text()
		if set_aside != null:
			return "Finish the quick job you're on first."
		return ""
	if workflow != null:
		if _is_current_step(type) and _matches_workflow(req):
			return ""
		if not _can_switch():
			return "You can't do that, you're %s." % _doing_text()
	# Starting something new.
	match type:
		"talk":
			return "" if talking() != null else "Nobody's at the counter."
		"collect", "trim":
			var j: Variant = job(req.get("job_id", -1))
			if j == null or j.status != "printed":
				return "Nothing to collect."
			return ""
		"enter_order", "send_job":
			var j: Variant = job(req.get("job_id", -1))
			if j == null or not (j.status in ["new", "entered"]):
				return "That order's already in."
			if type == "send_job" and j.status != "entered":
				return "Enter it first."
			return ""
		"finish", "skip_finish", "press", "grommets", "roll", "bag", "reprint", "use_anyway":
			var j: Variant = job(req.get("job_id", -1))
			if j == null or not (j.status in ["collected", "finished"]):
				return "That's not ready for this."
			var next := _finish_next(j)
			return "" if next == type or {"finish": "skip_finish", "reprint": "use_anyway"}.get(next, "") == type else "That's not next for this order."
		"open_message":
			var m: Variant = msg(req.get("message_id", -1))
			return "" if m != null else "No such message."
		"shred":
			var p: Variant = pkg(req.get("package_id", -1))
			return "" if p != null and p.kind == "shred" and p.status == "paid" else "Nothing to shred."
	return "That isn't something to do right now."


## With people to pick up after you, you can leave an order for whoever's free and start on something else.
func _can_switch() -> bool:
	return not staff.is_empty() and set_aside == null and can_set_aside()


func _is_current_step(type: String) -> bool:
	var s := current_step()
	return not s.is_empty() and (s.type == type or type in s.alts)


func _matches_workflow(req: Dictionary) -> bool:
	for k in ["customer_id", "job_id", "package_id"]:
		if req.has(k) and workflow.has(k) and req[k] != workflow[k]:
			return false
	return true


func _chore_blocker(req: Dictionary) -> String:
	match req.type:
		"clear_jam":
			return "" if printer.status == "jammed" else "The printer isn't jammed."
		"load_paper":
			return "" if printer.status == "tray_empty" else "The tray's full."
		"fix_copier":
			return "" if copier.status == "broken" else "The copier's fine."
		"out_of_order_sign":
			return "" if copier.status == "broken" and not copier.sign else "No need for a sign."
		"fix_card_reader":
			return "" if card_reader == "down" else "The card reader's fine."
		"restart_router":
			return "" if wifi.down and not wifi.restarting else "The Wi-Fi's fine."
		"hand_off":
			return "" if truck.status == "waiting" and not _binned().is_empty() else "Nothing for the driver."
		"let_truck_go":
			return "" if truck.status == "waiting" else "The truck isn't here."
		"bin":
			var p: Variant = pkg(req.get("package_id", -1))
			return "" if p != null and p.status in ["labeled", "scanned"] and p.paid else "That's not ready for the bin."
		"usher_out":
			var c: Variant = cust(req.get("customer_id", -1))
			return "" if closed and c != null and c.state == "line" else "You can't show anyone out before close."
	return ""


## Calls the next person in line up to the counter.
func next_please() -> String:
	var why := can_start({"type": "next_please"})
	if why != "":
		return why
	var c: Dictionary = line()[0]
	c["reg"] = free_register()
	c["with"] = acting
	_notice(c)
	c.state = "talking"
	workflow = {"kind": "counter", "customer_id": c.id, "done": [], "started_at": time}
	emit("called_up", {"customer_id": c.id})
	return ""


## How long a step takes (game minutes).
func duration_for(req: Dictionary) -> float:
	var type: String = req.type
	var c: Variant = cust(req.get("customer_id", -1))
	match type:
		"respond":
			var m: float = Cfg.RESPOND_MINUTES.get(req.get("choice", "take"), 1)
			if c != null and not is_print_kind(c.kind):
				m = 1
			if c != null:
				for t in Person.of(c).traits:
					var talk_: Array = Cfg.TRAITS[t].get("talk", [0.0, 0.0])
					m += roundf(lerpf(talk_[0], talk_[1], Person.much(Person.of(c), t)))
			return m
		"finish", "grommets", "press":
			var j: Variant = job(req.get("job_id", -1))
			return float(Orders.finish_minutes(j.spec)) if j != null else 1.0
		"shred":
			var p: Variant = pkg(req.get("package_id", -1))
			var lb: float = p.weight if p != null else 8.0
			return roundf(lb / Cfg.SHREDDING.lb_per_minute) + int(req.get("jams", 0)) * Cfg.SHREDDING.jam_minutes
	return dur(type)


func start_task(req: Dictionary) -> String:
	if req.type == "next_please":
		return next_please()
	if req.type == "go_home":
		return go_home()
	var why := can_start(req)
	if why != "":
		return why
	if workflow == null or not _is_current_step(req.type) or not _matches_workflow(req):
		_open_workflow_for(req)
	# Fill in ids from the workflow.
	if workflow != null:
		for k in ["customer_id", "job_id", "package_id", "message_id"]:
			if workflow.has(k) and not req.has(k):
				req[k] = workflow[k]
	var d := step_def(req.type)
	task = req.duplicate(true)
	task.station = station_for(req)
	task.doing = d.get("doing", req.type)
	# What you do by hand is done when your hands are: no waiting after. Only checkout runs by itself.
	task.duration = duration_for(req) * Cfg.WORK_PACE if req.type in CHECKOUT else 0.0
	task.elapsed = 0.0
	if acting != "":
		var m: Dictionary = staff.filter(func(x): return x.id == acting)[0]
		task.duration = (duration_for(req) * Cfg.WORK_PACE + Cfg.HANDS.get(req.type, Cfg.HANDS.other)) * Cfg.STAFF_LEVELS[m.level - 1].pace * perks.get("staff_speed", 1.0)
		if m.best == task.station or (m.best == "shipping" and req.type in SHIPPING_STEPS):
			task.duration *= Cfg.STAFF_BEST
		if m.at != task.station:
			task.duration += Cfg.STAFF_WALK
		m.at = task.station
	# Photos happen away from the register: someone else can use it until they come back to pay.
	var with: Variant = cust(req.get("customer_id", -1))
	if with != null and with.state == "talking":
		if req.type == "take_photo":
			with["reg"] = -1
		elif task.station == "counter" and with.get("reg", -1) == -1:
			with["reg"] = free_register()
	if acting == "":
		dibs.since = time
	emit("task_started", {"type": req.type})
	if task.duration <= 0:
		_complete()
	return ""


## A chore (or a new job) wraps its own workflow; a chore sets the current job aside.
func _open_workflow_for(req: Dictionary) -> void:
	var type: String = req.type
	if type in CHORES:
		if workflow != null:
			set_aside = workflow
		workflow = {"kind": "chore", "type": type, "done": [], "started_at": time}
		for k in ["customer_id", "package_id"]:
			if req.has(k):
				workflow[k] = req[k]
		return
	match type:
		"talk":
			workflow = {"kind": "counter", "customer_id": talking().id, "done": [], "started_at": time}
		"collect", "trim", "finish", "skip_finish", "press", "grommets", "roll", "bag", "reprint", "use_anyway":
			var j: Dictionary = job(req.job_id)
			workflow = {"kind": "collect_finish", "job_id": j.id, "customer_id": j.customer_id, "done": [], "started_at": time}
		"enter_order", "send_job":
			var j: Dictionary = job(req.job_id)
			workflow = {"kind": "take_order", "job_id": j.id, "customer_id": j.customer_id, "done": [], "started_at": time}
		"shred":
			workflow = {"kind": "shredding", "package_id": req.package_id, "done": [], "started_at": time}
		"open_message":
			var m: Dictionary = msg(req.message_id)
			if m.kind == "web_order" and job(m.job_id) != null and job(m.job_id).status == "unread":
				workflow = {"kind": "inbox", "job_id": m.job_id, "message_id": m.id, "done": [], "started_at": time}
			else:
				m.read = true


func run_employee(dt: float) -> void:
	if task == null:
		return
	task.elapsed += dt
	if task.elapsed >= task.duration:
		_complete()


# =====================================================================================================
# your employees: they do what you do, the way you do it, with their own hands
# =====================================================================================================

var _your_station := ""  # where your current step is


## You and everyone who works here: {id, name, workflow, set_aside, task}. You're "".
func everyone() -> Array:
	var out := [{"id": "", "name": "You", "workflow": workflow, "set_aside": set_aside, "task": task} if acting == "" else you]
	for m in staff:
		out.append(m if m.id != acting else {"id": m.id, "name": m.name, "workflow": workflow, "set_aside": set_aside, "task": task})
	return out


## Does something as one of your people.
func _as(m: Dictionary, what: Callable) -> void:
	you = {"id": "", "name": "You", "workflow": workflow, "set_aside": set_aside, "task": task}
	workflow = m.workflow
	set_aside = m.set_aside
	task = m.task
	acting = m.id
	what.call()
	acting = ""
	m.workflow = workflow
	m.set_aside = set_aside
	m.task = task
	workflow = you.workflow
	set_aside = you.set_aside
	task = you.task


## The name of whoever else is on this order, package or person (or this quick job, with an id of -1), or "".
func on_it(type: String, id: int) -> String:
	for p in everyone():
		if p.id == acting:
			continue
		for w in [p.workflow, p.set_aside]:
			if w == null:
				continue
			if id != -1 and (w.get("job_id", -1) == id or w.get("package_id", -1) == id or w.get("customer_id", -1) == id):
				return p.name
			if id == -1 and w.kind == "chore" and w.type == type:
				return p.name
	return ""


func run_staff(dt: float) -> void:
	if staff.is_empty():
		return
	# What you're about to do is yours for a bit, from the last thing you did (or from when something finally comes up):
	# the spot you're heading for, and what your arrow points at.
	var step := current_step()
	var sug := suggested() if task == null and step.is_empty() else {}
	var st: String = task.station if task != null else step.get("station", sug.get("station", ""))
	if not step.is_empty() and task == null and _no_spot(_req_for(step)) != "":
		waits[st] = waits.get(st, 0.0) + dt
	if task != null or st == "":
		dibs.since = time
	dibs.key = _key(sug.action) if not sug.is_empty() and not sug.action.is_empty() else ""
	_your_station = st if task != null or time - dibs.since < Cfg.DIBS else ""
	for m in staff:
		if not over:
			_as(m, func(): _staff_turn(m, dt))


func _key(action: Dictionary) -> String:
	return "%s/%d" % [action.type, _about(action)]


func _staff_turn(m: Dictionary, dt: float) -> void:
	m.waiting = ""
	run_employee(dt)
	for i in 4:  # (a few steps can end at once)
		if task != null or over:
			return
		if workflow != null:
			var step := current_step()
			if step.is_empty():
				_end_workflow()
				continue
			if start_task(_staff_req(m, step)) == "":
				continue
			if can_set_aside():
				workflow = null  # (no spot: leave it for whoever gets there first)
				continue
			_wait_at(m, step.station, dt)
			return
		var next: Variant = _staff_pick(m, dt)
		if next == null or start_task(next) != "":
			return


func _wait_at(m: Dictionary, station: String, dt: float) -> void:
	m.waiting = station
	waits[station] = waits.get(station, 0.0) + dt


## What to take next: the most pressing thing with a spot free, leaning toward what they're best at.
func _staff_pick(m: Dictionary, dt: float) -> Variant:
	var todo := _todo()
	var best: Variant = null
	var best_at := INF
	var full := ""
	for i in todo.size():
		var t: Dictionary = todo[i]
		if _key(t.action) == dibs.key and time - dibs.since < Cfg.DIBS:
			continue
		if _no_spot(t.action) != "":
			full = t.station if full == "" else full
			continue
		var at := i - (4.0 if t.station == m.best else 0.0)
		if at < best_at and _allowed(t.action) == "":
			best = t.action
			best_at = at
	if best == null and full != "":
		_wait_at(m, full, dt)
	return best


## How they do a step: the sensible answer, and hands as good as their level.
func _staff_req(m: Dictionary, step: Dictionary) -> Dictionary:
	var req := _req_for(step)
	if step.type == "respond":
		req.choice = sensible_choice(cust(req.customer_id))
	elif step.type in ["finish", "trim", "roll", "grommets", "press", "tape", "take_photo", "cut_photos"]:
		var q: Array = Cfg.STAFF_LEVELS[m.level - 1].quality
		req.quality = q[0] + Rng.keyed([day_seed, "staff", m.id, step.type, req.get("job_id", req.get("package_id", req.get("customer_id", 0)))]) * (q[1] - q[0])
	return req


## What someone who knows the job would say to this customer.
func sensible_choice(c: Dictionary) -> String:
	if scene_of(c) == "missing_order":
		return "rush"
	if not is_print_kind(c.kind):
		return "take"
	var q := quote_for(c)
	# (little jobs with a fee on them, and ones you couldn't make in time: the rest are worth doing)
	if q.self_serve_cents != null and Person.effect(Person.of(c), "self_serve") > 0.4 and (q.standard.fee > 0 or not q.doable):
		return "self_serve"
	if not q.doable:
		return "turn_away"
	if q.rush != null and c.need_by != null and q.standard_ready_at > c.need_by:
		return "rush"
	return "take"


## Where people waited on each other the most today: {station, minutes, fix: the Cfg.SPACE entry that helps, or {}}.
func bottleneck(owned: Array) -> Dictionary:
	var worst := ""
	for st in waits:
		if worst == "" or waits[st] > waits[worst]:
			worst = st
	if worst == "" or waits[worst] < 12.0:
		return {}
	var fix := {}
	for e in Cfg.SPACE:
		if e.get("room", "") == worst and not e.id in owned:
			fix = e
			break
	return {"station": worst, "minutes": Cfg.shown_minutes(waits[worst]), "fix": fix}


## The next step for an order that's off the machine.
func _finish_next(j: Dictionary) -> String:
	var wide: bool = j.machine == "wide"
	match j.status:
		"printed":
			return "trim" if wide else "collect"
		"finished":
			return "bag"
	if j.smudge == "found":
		return "reprint"
	if wide:
		return "grommets" if j.spec.finishing == "grommets" and not j.get("grommeted", false) else "roll"
	if j.spec.finishing == "press":
		return "press"
	return "finish" if j.spec.finishing != "none" else "bag"


## Locking up: whatever they have in their hands gets finished.
func _staff_wrap_up() -> void:
	for m in staff:
		if m.task != null:
			_as(m, _complete)


func _complete() -> void:
	var t: Dictionary = task
	task = null
	if workflow != null:
		workflow.done.append(t.type)
	var j: Variant = job(t.get("job_id", -1))
	if j != null and j.status == "canceled":  # (they gave up on it while someone was working on it)
		workflow = null
		return
	_apply(t)
	if acting != "":
		staff.filter(func(x): return x.id == acting)[0].done += 1
	emit("task_done", {"type": t.type})
	if workflow == null:
		return
	var next := current_step()
	if next.get("type", "") == "take_photo":  # (off to the photo corner: someone else can use the register)
		var c: Variant = cust(workflow.get("customer_id", -1))
		if c != null:
			c["reg"] = -1
	if next.is_empty():
		_end_workflow()
	elif acting == "" and set_aside == null and can_set_aside() and _no_spot(_req_for(next)) != "":
		# Someone's in your spot. Leave it for whoever gets there first, and carry on with something else.
		emit("put_down", {"text": full_at(next.station)})
		workflow = null


func _end_workflow() -> void:
	workflow = set_aside
	set_aside = null
	if workflow != null and current_step().is_empty():
		workflow = null


# =====================================================================================================
# what each step does
# =====================================================================================================

func _apply(t: Dictionary) -> void:
	var c: Variant = cust(t.get("customer_id", -1))
	var j: Variant = job(t.get("job_id", -1))
	var p: Variant = pkg(t.get("package_id", -1))
	match t.type:
		"talk":
			if c != null:
				c.answer_by = time + Cfg.ANSWER_WITHIN
		"ask_again":
			if c != null:
				wear(c, Cfg.ASK_AGAIN_PATIENCE)
		"respond":
			if c != null and c.state == "talking":
				_answer(c, t.get("choice", "take"), false)
		"enter_order":
			if j != null:
				var entry: Dictionary = t.get("entry", {})
				for f in Orders.ENTRY_FIELDS:
					if entry.has(f):
						j.spec[f] = entry[f]
				j.sheets = Orders.total_sheets(j.spec)
				j.machine = Orders.machine_for(j.spec)
				j.status = "entered"
		"send_job":
			if j != null:
				queue_job(j)
				log_line("Order #%d sent to %s." % [j.id, Orders.MACHINE_LABEL[j.machine]])
		"open_message":
			var m: Variant = msg(t.get("message_id", -1))
			if m != null:
				m.read = true
			if j != null and j.status == "unread":
				j.status = "new"
		"collect":
			if j != null:
				j.status = "collected"
				if j.smudged:
					j.smudge = "found"
		"trim":
			if j != null:
				j.status = "collected"
				_add_quality(j, t)
		"roll":
			if j != null:
				j.status = "finished"
				_add_quality(j, t)
		"grommets":
			if j != null:
				j["grommeted"] = true
				_add_quality(j, t)
		"press":
			if j != null:
				j.status = "finished"
				_add_quality(j, t)
				record_choice("do", "finish", j.customer_id)
		"take_photo", "cut_photos":
			if workflow != null and t.has("quality"):
				var qs: Array = workflow.get("q", [])
				qs.append(clampf(float(t.quality), 0, 1))
				workflow["q"] = qs
		"shred":
			if p != null:
				p.status = "shredded"
				stats.shredded_lb += p.weight
				log_line("Shredded %s's box." % p.to)
		"reprint":
			if j != null:
				_run_again(j)
				workflow = null
		"use_anyway":
			if j != null:
				j.smudge = "accepted"
				record_choice("dont", "smudge", j.customer_id)
		"finish":
			if j != null:
				j.status = "finished"
				_add_quality(j, t)
				record_choice("do", "finish", j.customer_id)
		"skip_finish":
			if j != null:
				j.status = "finished"
				j.skipped = true
				record_choice("dont", "finish", j.customer_id)
		"bag":
			if j != null:
				j.status = "bagged"
				log_line("Order #%d is bagged and on the shelf." % j.id)
				emit("bagged", {"job_id": j.id})
		"fetch_bag":
			if c != null:
				c.fetched = t.get("fetch", c.job_id)
		"find_package":
			if c != null:
				c.fetched = t.get("fetch", c.package_id)
				var got: Variant = pkg(c.fetched)
				if got != null:
					got.status = "found"
		"ring_up", "manual_ring_up":
			_ring_up(t, c, j, p)
		"hand_over":
			_hand_over(c, j, p)
		"make_good":
			if c != null:
				c.mood = 0
				record_choice("do", "counter", c.id)
				leave(c, "served")
		"help_self_serve":
			if c != null:
				c.state = "self_serve"
				if c.ss_until == null or c.ss_until < time:
					c.ss_until = time + Orders.self_serve_minutes(c.spec)
		"fix_copier":
			copier.status = "ok"
			copier.sign = false
			_fix_event("copier_dies")
		"out_of_order_sign":
			copier.sign = true
			_fix_event("copier_dies", "worked_around")
			record_choice("dont", "copier")
			if c != null and c.state == "talking":
				c.mood += Cfg.MOOD.bad_work
				record_failure("copier_broken", {"name": c.name}, c.id)
				leave(c, "balked")
		"clear_jam":
			printer.status = "printing" if printer.current != -1 else "idle"
			_fix_event("printer_jam")
		"load_paper":
			printer.status = "printing" if printer.current != -1 else "idle"
		"fix_card_reader":
			card_reader = "restarting"
			reader_back_at = time + Cfg.EVENTS.reader_restart
		"restart_router":
			wifi.restarting = true
			wifi.back_at = minf(wifi.back_at, time + Cfg.EVENTS.router_restart)
		"pack":
			if p != null:
				if box_rips:
					box_rips = false
					_fix_event("box_rips")
					log_line("The box ripped. Pack it again.")
					emit("box_ripped")
				else:
					p.box = t.get("box", p.box)
					p.status = "boxed"
		"tape_shut":
			if p != null:
				p.taped = true
				p.box = t.get("box", p.box)
				p.status = "packed"
				record_choice("dont", "pack", p.customer_id)
		"tape":
			if p != null:
				p.status = "packed"
				if t.has("quality"):
					p["q"] = clampf(float(t.quality), 0, 1)
					if p.q < Cfg.QUALITY.tape_fail_below:
						p.taped = true
						emit("judged", {"good": false, "text": "That tape won't hold"})
		"weigh":
			if p != null:
				p.status = "weighed"
		"label":
			if p != null:
				# The service you pick is what they pay for, right or not.
				p.label = {"weight": p.weight, "service": t.get("service", p.service)}
				var cost := Orders.ship_quote(p.weight, p.label.service)
				p.price = cost.store
				p.charge = cost.total
				p.status = "labeled"
		"scan_dropoff":
			if p != null:
				p.status = "scanned"
				p.paid = true
				stats.dropoffs += 1
				_package_fee()
			if c != null:
				leave(c, "served")
		"bin":
			if p != null:
				p.status = "binned"
		"hand_off":
			_hand_off()
		"let_truck_go":
			var binned := _binned()
			truck.status = "gone"
			truck.left_behind = binned.size()
			record_choice("dont", "truck")
			if not binned.is_empty():
				record_failure("packages_left", {"count": Lines.plural(binned.size(), "package")})
		"usher_out":
			if c != null:
				customer_say(c, "ushered")
				leave(c, "closed")


func _run_again(j: Dictionary) -> void:
	j.smudged = false
	j.smudge = "none"
	j.attempt += 1
	j.sheets_printed = 0.0
	queue_job(j)
	record_choice("do", "smudge", j.customer_id)


func _ring_up(t: Dictionary, c: Variant, j: Variant, p: Variant) -> void:
	if c == null:
		return
	if workflow.kind == "pickup":
		_hand_over(c, j, null)
	elif workflow.kind == "passport":
		revenue += Cfg.PASSPORT_CENTS
		emit("paid", {"cents": Cfg.PASSPORT_CENTS})
		stats.passports += 1
		_judge(c, _avg(workflow.get("q", [])), Cfg.PASSPORT_CENTS)
		leave(c, "served")
	elif p != null:
		p.paid = true
		revenue += p.price
		emit("paid", {"cents": p.charge})
		if p.kind == "shred":
			p.status = "paid"
		else:
			stats.shipments += 1
			if p.label != null and p.label.service != p.service:  # (they pay, but it isn't what they asked for)
				customer_say(c, "wrong_service")
				c.mood += Cfg.MOOD.bad_work
				record_failure("wrong_service", {"name": c.name, "asked": Orders.SERVICE_LABEL[p.service].to_lower(), "sent": Orders.SERVICE_LABEL[p.label.service].to_lower()}, c.id)
		leave(c, "served")


func _hand_over(c: Variant, j: Variant, p: Variant) -> void:
	if c == null:
		return
	if workflow.kind == "release_package":
		if c.fetched != c.package_id:
			customer_say(c, "wrong_bag")
			record_failure("wrong_bag", {"name": c.name, "job": c.package_id}, c.id)
			var wrong: Variant = pkg(c.fetched)
			if wrong != null:
				wrong.status = "held"
			c.fetched = -1
			return
		_give_package(c)
		return
	if j == null:
		return
	if c.fetched != j.id:
		customer_say(c, "wrong_bag")
		record_failure("wrong_bag", {"name": c.name, "job": j.id}, c.id, j.id)
		c.fetched = -1
		return
	_give_order(c, j)


## The carrier pays you a little for every package you take in or hand out.
func _package_fee() -> void:
	revenue += Cfg.PACKAGE_FEE
	emit("paid", {"cents": Cfg.PACKAGE_FEE})


func _give_package(c: Dictionary) -> void:
	pkg(c.package_id).status = "picked_up"
	stats.package_pickups += 1
	_package_fee()
	leave(c, "served")


func _give_order(c: Dictionary, j: Dictionary) -> void:
	j.status = "picked_up"
	j.closed_at = time
	var wrong_fields := Orders.wrong_fields(j.asked, j.spec)
	if not wrong_fields.is_empty():
		customer_say(c, "wrong_order")
		c.mood += Cfg.MOOD.bad_work
		record_failure("wrong_order", {"name": c.name, "job": j.id, "what": ", ".join(wrong_fields)}, c.id, j.id)
		if j.prepaid:
			stats.refunds_cents += j.price
		leave(c, "served")
		return
	revenue += j.price
	if not j.prepaid:
		emit("paid", {"cents": j.price})
	if j.kind == "business":
		stats.business_won += 1
	_judge(c, job_quality(j), j.price, j.id)
	if j.smudge == "accepted":
		c.mood += Cfg.MOOD.bad_work
		on_smudged_handed_over(c)
	if j.skipped:
		c.mood += Cfg.MOOD.bad_work
		customer_say(c, "not_finished", {"finishing": j.spec.finishing})
	leave(c, "served")


static func _avg(qs: Array) -> float:
	if qs.is_empty():
		return -1.0
	var total := 0.0
	for q in qs:
		total += q
	return total / qs.size()


func _add_quality(j: Dictionary, t: Dictionary) -> void:
	if not t.has("quality"):
		return
	var qs: Array = j.get("quality", [])
	qs.append(clampf(float(t.quality), 0, 1))
	j["quality"] = qs


## How well the hands-on work on an order went (0..1), or -1 if nobody measured it.
func job_quality(j: Dictionary) -> float:
	return _avg(j.get("quality", []))


## The customer sees the work: great work gets a tip, sloppy work gets a sour face (and maybe a complaint).
func _judge(c: Dictionary, q: float, price: int, job_id := -1) -> void:
	if q < 0:
		return
	stats.judged += 1
	var nature := Person.of(c)
	var care := Person.effect(nature, "care")  # (picky people look closer)
	if q < Cfg.QUALITY.sloppy_below * care:
		c["work"] = "sloppy"
		streak = 0
		c.mood += Cfg.QUALITY.sloppy_mood
		stats.sloppy_jobs += 1
		customer_say(c, "sloppy")
		var vars := {"name": c.name}
		if job_id != -1:
			vars["job"] = job_id
		record_failure("sloppy_work", vars, c.id, job_id)
		emit("judged", {"good": false, "text": "Sloppy work"})
	elif q >= minf(0.96, perks.get("tip_at", Cfg.QUALITY.tip_at) * care):
		var tip := maxi(Cfg.QUALITY.tip_min, roundi(price * perks.get("tip_rate", Cfg.QUALITY.tip_rate)))
		tip = roundi(tip * Person.effect(nature, "tips"))
		if c.get("warm", false):
			tip = roundi(tip * Cfg.TALK.tip)
		tip = _tip(roundi(tip * (1.0 + Cfg.STREAK.per * mini(streak, Cfg.STREAK.most))))
		streak += 1
		stats.best_streak = maxi(stats.best_streak, streak)
		stats.great_jobs += 1
		c["work"] = "great"
		c.mood += Cfg.QUALITY.great_mood
		customer_say(c, "impressed")
		log_line("%s tipped %s." % [c.name, Lines.money(tip)])
		emit("judged", {"good": true, "text": "Tip! %s" % Lines.money(tip), "tip": tip})


## A tip, bigger on a good day and when people speak well of you. Returns what it came to.
func _tip(cents: int) -> int:
	var tip := roundi(cents * special.get("tips", 1.0) * word.get("tips", 1.0))
	revenue += tip
	stats.tips += tip
	return tip


## How many stars the day gets, and what for: [[got it, words], ...].
func day_stars() -> Array:
	var hands: int = stats.judged
	return [
		[revenue >= plan.goal, "Made the sales goal"],
		[stats.served > 0 and stats.left == 0 and stats.late_orders == 0 and stats.no_machine == 0, "Let nobody down"],
		[stats.great_jobs > 0 and stats.great_jobs >= hands * Cfg.DAY_STARS.great_share, "Great work"],
	]


func _hand_off() -> void:
	for p in _binned():
		p.status = "shipped"
		var owner: String = p.get("to", "A customer")
		if p.taped:
			var days := _between(Rng.keyed([day_seed, "box-days", p.id]), Cfg.FLAGS.damaged_box_days)
			_add_flag("damaged_box", day + int(days), morning_time(p.id), owner)
	truck.handed_off = true
	truck.status = "gone"
	record_choice("do", "truck")
	log_line("Handed the bin to the driver.")
	emit("truck_left")


func _new_dropoff(c: Dictionary) -> Dictionary:
	return {"id": c.package_id, "customer_id": c.id, "kind": "dropoff", "to": c.name, "weight": 3, "service": "ground", "box": null, "price": 0, "charge": 0, "status": "new", "taped": false, "paid": false, "label": null}


## Your answer to the customer at the counter. Do leads into the workflow for what they need.
func _answer(c: Dictionary, action: String, auto: bool) -> void:
	var q := quote_for(c)
	var scene := scene_of(c)
	var type := "dont" if action == "turn_away" else ("ignore" if action == "ignore" else "do")
	record_choice(type, "counter", c.id, action, auto)
	c.choices += 1
	c.answer_by = null
	if action == "ignore":
		c.ignored += 1
		c.mood += Cfg.MOOD.ignored
		on_ignore()
		c.state = "line"
		workflow = null
		log_line("Ignored %s." % c.name)
		return
	if action == "turn_away":
		if scene == "missing_order":
			var j: Dictionary = job(c.job_id)
			j.status = "canceled"
			printer.queue.erase(j.id)
			if j.prepaid:
				stats.refunds_cents += j.price
			c.mood += Cfg.MOOD.turned_away
			record_failure("missing_order", {"name": c.name, "job": j.id}, c.id, j.id)
			workflow = null
			leave(c, "turned_away")
			return
		on_turn_away(q)
		c.mood += Cfg.MOOD.turned_away
		if is_print_kind(c.kind) and q.self_serve_cents != null:
			c.could_ss = true
		reply(c, "turned_away", "They left.")
		refund_arrival(c)
		workflow = null
		leave(c, "turned_away")
		return
	match c.kind:
		"ship":
			create_shipment(c)
			workflow = {"kind": "ship", "customer_id": c.id, "package_id": c.package_id, "done": [], "started_at": time}
		"dropoff":
			c.package_id = new_id()
			packages.append(_new_dropoff(c))
			workflow = {"kind": "dropoff", "customer_id": c.id, "package_id": c.package_id, "done": [], "started_at": time}
		"package_pickup":
			workflow = {"kind": "release_package", "customer_id": c.id, "package_id": c.package_id, "done": [], "started_at": time}
		"self_serve_help":
			workflow = {"kind": "self_serve_help", "customer_id": c.id, "done": [], "started_at": time}
		"complaint":
			workflow = {"kind": "complaint", "customer_id": c.id, "done": [], "started_at": time}
		"passport_photos":
			workflow = {"kind": "passport", "customer_id": c.id, "done": [], "started_at": time, "q": []}
		"shredding":
			c.package_id = new_id()
			var cents: int = c.weight * Cfg.SHRED_PER_LB
			packages.append({"id": c.package_id, "customer_id": c.id, "kind": "shred", "to": c.name, "weight": c.weight, "service": null, "box": null, "price": cents, "charge": cents, "status": "new", "taped": false, "paid": false, "label": null})
			workflow = {"kind": "shredding", "customer_id": c.id, "package_id": c.package_id, "done": [], "started_at": time}
		"order_pickup":
			var j: Variant = job(c.job_id)
			if j == null or j.status == "canceled":
				workflow = null
				leave(c, "served")
				return
			if j.status == "bagged":
				workflow = {"kind": "pickup", "customer_id": c.id, "job_id": j.id, "done": [], "started_at": time}
			else:
				# Where's my order? Rush it now while they wait.
				if not j.late:
					record_failure("missing_order", {"name": c.name, "job": j.id}, c.id, j.id)
				j.rush = true
				if j.status == "queued":
					printer.queue.erase(j.id)
					machines.cards.queue.erase(j.id)
					machines.wide.queue.erase(j.id)
					queue_job(j)
				c.state = "waiting"
				j.due_at = time + minutes_to_ready(j)
				j.due_day = day
				reset_patience(c)
				if j.status in ["new", "entered", "unread"] and on_it("", j.id) == "":
					if j.status == "unread":
						j.status = "new"
					workflow = {"kind": "take_order", "customer_id": c.id, "job_id": j.id, "done": [], "started_at": time}
				else:
					workflow = null
		_:
			if is_print_kind(c.kind):
				_take_print(c, q, action)


## (Someone saved before people had one gets the usual.)
func purse_of(c: Dictionary) -> float:
	return float(c.purse) if c.has("purse") else Person.purse([day_seed, c.id], Person.of(c))


func _take_print(c: Dictionary, q: Dictionary, action: String) -> void:
	if action == "self_serve":
		var will: float = Cfg.REACTIONS.accept_self_serve[c.timing] * Person.effect(Person.of(c), "self_serve")
		if Rng.keyed([day_seed, "accept-ss", c.id]) < will:
			reply(c, "accept_self_serve", "They're using the copier.")
			refund_arrival(c)
			workflow = null
			start_self_serve(c)  # (they walk over and get on with it)
		else:
			reply(c, "refuse_self_serve", "They won't use the copier. What now?")
			c.refused_ss = true
			c.answer_by = time + Cfg.ANSWER_WITHIN
			workflow = {"kind": "counter", "customer_id": c.id, "done": ["talk"], "started_at": time}
		return
	var rush := action == "rush" and q.rush != null
	var nature := Person.of(c)
	# Everyone has a most they'll pay on top of the price. A bit over it and they'll look for another way; far over and
	# they're more likely to just go.
	var fee_quote: Dictionary = q.rush if rush else q.standard
	var extra: int = fee_quote.fee + fee_quote.rush
	var most := Person.most_extra(purse_of(c), fee_quote.print)
	if extra > most:
		var far := clampf(float(extra) / maxi(most, 1) - 1.0, 0.3, 2.0)
		var options := {"standard": Cfg.REACTIONS.balk_instead.standard if rush and q.standard.fee <= most else 0, "self_serve": Cfg.REACTIONS.balk_instead.self_serve if q.self_serve_cents != null and Person.effect(nature, "self_serve") > 0.2 else 0, "leave": Cfg.REACTIONS.balk_instead.leave * far}
		var why := "balk_rush" if rush else "balk_fee"
		var vars := {"extra": Lines.money(extra)}
		var instead := Rng.weighted(Rng.keyed([day_seed, "balk-instead", c.id, c.choices]), options)
		if instead == "standard":
			reply(c, why, "No rush, then. They'll take it at the normal price.", vars)
			rush = false
		elif instead == "self_serve":
			reply(c, why, "They're using the copier instead.", vars)
			start_self_serve(c)
			refund_arrival(c)
			workflow = null
			return
		else:
			reply(c, why, "They left.", vars)
			refund_arrival(c)
			workflow = null
			leave(c, "balked")
			return
	var tomorrow: bool = q.tomorrow and not rush
	var due_at: float = q.morning_at if tomorrow else (q.rush_ready_at if rush else q.standard_ready_at)
	var due_day := day + 1 if tomorrow else day
	# Their time: if the promise misses when they need it, some take the later time, the rest leave.
	if c.need_by != null and (tomorrow or due_at > c.need_by):
		if Rng.keyed([day_seed, "accept-later", c.id, c.choices]) < Cfg.REACTIONS.accept_later * Person.effect(nature, "later"):
			reply(c, "accept_later", "It'll be later than they wanted, but they'll take it.")
		else:
			reply(c, "too_late", "They left.")
			refund_arrival(c)
			workflow = null
			leave(c, "balked")
			return
	var j := create_job(c, "counter", rush, due_day, due_at)
	stats.orders_taken += 1
	if rush:
		stats.rush_orders += 1
	if c.timing == "wait" and not tomorrow and c.kind != "business":
		c.state = "waiting"
	else:
		c.state = "away"
		j.pickup_at = due_at
	reset_patience(c)
	workflow = {"kind": "take_order", "customer_id": c.id, "job_id": j.id, "done": [], "started_at": time}
	log_line("Took order #%d for %s, due %s%s." % [j.id, c.name, "tomorrow " if tomorrow else "", Lines.clock(due_at)])


# =====================================================================================================
# sticky notes
# =====================================================================================================

## Your orders as sticky notes, most urgent first: [{job_id, text, next, rank, done}]
func notes() -> Array:
	var out := []
	for j in jobs:
		var c: Variant = cust(j.customer_id)
		if c == null or j.status == "canceled":
			continue
		if j.status == "picked_up" and (j.closed_at == null or time - j.closed_at > 10):
			continue
		if c.state == "gone" and j.status != "picked_up":
			continue
		var due := ("tomorrow " if j.due_day > day else "") + Lines.clock(j.due_at)
		var text := "#%d %s, due %s. %s" % [j.id, Orders.short_spec(j.spec), due, c.name]
		var here: bool = c.state in ["line", "talking", "waiting"]
		var next := ""
		var rank := 2
		match j.status:
			"unread":
				next = "Open the web order"
			"new":
				next = "Enter it on the computer"
			"entered":
				next = "Send to %s" % Orders.MACHINE_LABEL[j.machine]
			"queued", "printing":
				next = "Printing. You can leave it."
			"printed":
				next = "Collect" if j.machine != "wide" else "Cut it off the roll"
			"collected":
				next = Orders.FINISHING_HINT.get(j.spec.finishing, Orders.FINISHING_LABEL[j.spec.finishing]) if j.spec.finishing != "none" and j.machine != "wide" else ("Roll it up" if j.machine == "wide" else "Bag and shelve")
			"finished":
				next = "Bag and shelve"
			"bagged":
				if here:
					next = "They're here for it. Ring them up now"
					rank = 1
				else:
					next = "Ready. Ring up when they come back"
					rank = 3
			"picked_up":
				next = "Done"
				rank = 4
		var who := on_it("", j.id)
		if who != "" and rank == 2:
			next = "%s has it" % who
		out.append({"job_id": j.id, "who": who, "text": text, "next": next, "rank": rank, "done": j.status == "picked_up", "late": j.late, "due": _due_key(j)})
	out.sort_custom(func(a, b): return a.rank < b.rank if a.rank != b.rank else a.due < b.due)
	return out
