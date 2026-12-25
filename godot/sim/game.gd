class_name Game
extends RefCounted
## A run of days. Only a few things carry over: the day number, manager heat, write-ups, things still to come
## back (flags), orders not picked up yet, packages on the shelf or still to go out. (Port of game.ts.)
## Coworkers aren't in the Godot prototype yet.

const VERSION := 1

var base_seed := 0
var day := 1
var next_id := 1
var carried := {"customers": [], "jobs": [], "packages": []}
var heat := 0.0
var write_ups := 0
var flags: Array = []
var morning: Array = []
var causes := {"complaints": 0.0, "ignoring": 0.0, "lost_sales": 0.0, "overtime": 0.0}
var rewards := 0
var fired := false
var ending: Variant = null
var results: Array = []
# Progression: you own the shop.
var cash := 0
var xp := 0
var level := 1
var skill_points := 0
var owned: Array = []  # equipment ids
var skills: Array = []  # skill ids
var look := Looks.default_look()  # how you look
var shop := Looks.default_shop()  # how the shop looks: its name, colors, and what's standing where
var decor_owned: Array = ["plant"]  # decorations you've bought (each can go in as many spots as you like)
var reviews: Array = []  # store reviews from past days, oldest first (today's are in Sim.reviews)


static func create(seed_value: int) -> Game:
	var g := Game.new()
	g.base_seed = seed_value
	return g


func day_seed() -> int:
	return (base_seed + day) & 0xFFFFFFFF


func start_day() -> Sim:
	return Sim.create(day_seed(), {
		"day": day, "next_id": next_id, "customers": carried.customers, "jobs": carried.jobs,
		"packages": carried.packages, "heat": heat, "flags": flags, "morning": morning, "perks": perks(),
		"said_lately": reviews.slice(-12).map(func(r): return r.text),
	})


# ---------- progression ----------

## Everything your equipment and skills do, merged: {perk: value}. Read by the sim and the view.
func perks() -> Dictionary:
	var out := {}
	for e in Cfg.EQUIPMENT:
		if e.id in owned:
			out.merge(e.perk, true)
	for k in Cfg.SKILLS:
		if k.id in skills:
			out.merge(k.perk, true)
	return out


func xp_to_next() -> int:
	return Cfg.PROGRESSION.xp_per_level * level


func can_buy(id: String) -> String:
	for e in Cfg.EQUIPMENT:
		if e.id == id:
			if id in owned:
				return "You have it."
			if cash < e.cost:
				return "Not enough cash."
			return ""
	return "No such thing."


func buy(id: String) -> String:
	var why := can_buy(id)
	if why != "":
		return why
	for e in Cfg.EQUIPMENT:
		if e.id == id:
			cash -= e.cost
			owned.append(id)
	return ""


## Puts a decoration in a spot, buying it first if it's not yours yet. "" clears the spot. Returns why not, or "".
func decorate(spot: String, id: String) -> String:
	if not Looks.SPOTS.has(spot):
		return "Pick a spot first."
	if id == "":
		shop.decor.erase(spot)
		return ""
	var it := Looks.item(id)
	if it.is_empty():
		return "No such thing."
	if not id in decor_owned:
		if cash < it.cost:
			return "Not enough cash."
		cash -= it.cost
		decor_owned.append(id)
	shop.decor[spot] = id
	return ""


func can_learn(id: String) -> String:
	if id in skills:
		return "Learned."
	if skill_points <= 0:
		return "No skill points. Level up first."
	return ""


func learn(id: String) -> String:
	var why := can_learn(id)
	if why != "":
		return why
	skill_points -= 1
	skills.append(id)
	return ""


## The day's take: profit into cash, experience into levels. Returns {profit, xp, levels}.
func _earn(s: Sim) -> Dictionary:
	var profit := roundi(s.revenue * Cfg.PROGRESSION.profit_share)
	cash += profit
	var gained: int = s.stats.served * Cfg.PROGRESSION.xp_served + s.stats.great_jobs * Cfg.PROGRESSION.xp_great
	xp += gained
	var levels := 0
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		levels += 1
	return {"profit": profit, "xp": gained, "levels": levels}


## Call once the day is over. The manager reacts, then whatever carries over is kept.
## Returns {day, outcome: none|warning|write_up|fired, clean}.
func end_day(s: Sim) -> Dictionary:
	var m := s.manager
	var next_morning: Array = m.morning.duplicate(true)
	for d in m.scheduled:
		var copy: Dictionary = d.duplicate(true)
		copy.at = 0
		next_morning.append(copy)
	var next_flags: Array = m.flags.duplicate(true)
	if s.truck.left_behind > 0 or (not s.truck.handed_off and not s._binned().is_empty()):
		next_flags.append({"kind": "packages_left", "due_day": s.day + 1, "due_at": 0, "name": "A customer"})
	var h: float = m.heat
	var outcome := "none"
	if h >= Cfg.HEAT.write_up_at:
		write_ups += 1
		h -= Cfg.HEAT.write_up_relief
		outcome = "fired" if write_ups >= Cfg.HEAT.write_ups_to_fire else "write_up"
	elif h >= Cfg.HEAT.warn_at:
		outcome = "warning"
	var why := _top(m.heat_by)
	var reason := Lines.say(Lines.pool("messages"), "reason", {"cause": why})
	if outcome == "write_up":
		next_morning.append(Sim.draft("write_up", {"reason": reason, "count": write_ups}, 0, 0, "complaints"))
	elif outcome == "warning":
		next_morning.append(Sim.draft("warning", {"reason": reason}, 0, 0, "complaints"))
	var clean: bool = m.complaints == 0
	if clean:
		h -= Cfg.HEAT.clean_day_cool
		next_morning.append(Sim.draft("reward", {}, 0, 0, "complaints", rewards))
		rewards += 1
	for k in m.heat_by:
		causes[k] += m.heat_by[k]
	heat = maxf(0, roundf(h * (1.0 - Cfg.HEAT.overnight_cool)))
	morning = next_morning
	flags = next_flags
	var result := {"day": s.day, "outcome": outcome, "clean": clean}
	result.merge(_earn(s))
	reviews.append_array(s.reviews.duplicate(true))
	reviews = reviews.slice(maxi(0, reviews.size() - Cfg.REVIEWS.keep))
	results.append(result)
	if outcome == "fired":
		fired = true
		var cause := _top(causes)
		ending = {
			"cause": cause,
			"text": Lines.say(Lines.pool("endings"), "ending", {"cause": cause}),
			"message": Lines.say(Lines.pool("messages"), "fired", {}, 0, {"reason": Lines.say(Lines.pool("messages"), "reason", {"cause": cause})}),
			"mc": Lines.say(Lines.pool("mc"), "fired", {}, day),
		}
	# Orders not picked up go home with their customers; nothing stays in the printer overnight.
	var keep_jobs := []
	for j in s.jobs:
		if j.status in ["picked_up", "canceled"]:
			continue
		var owner: Variant = s.cust(j.customer_id)
		if owner == null or owner.state != "away":
			continue
		var cj: Dictionary = j.duplicate(true)
		if cj.status == "queued" or cj.status == "printing":
			cj.status = "entered"
			cj.sheets_printed = 0.0
		if cj.status == "unread":
			cj.status = "new"  # (its email doesn't carry over: tomorrow it's in Orders, ready to enter)
		if cj.due_day <= s.day:
			cj.due_day = s.day + 1
		var span: Array = Cfg.FLAGS.morning_at
		cj.pickup_at = span[0] + floor(Rng.keyed([s.day_seed, "carried", cj.id]) * (span[1] - span[0] + 1))
		cj.due_at = maxf(cj.due_at, cj.pickup_at) if cj.due_day > s.day else cj.due_at
		keep_jobs.append(cj)
	var keep_customers := []
	for c in s.customers:
		for j in keep_jobs:
			if j.customer_id == c.id:
				var cc: Dictionary = c.duplicate(true)
				cc.state = "away"
				keep_customers.append(cc)
				break
	var keep_packages := []
	for p in s.packages:
		if p.status in ["labeled", "scanned", "binned"] or (p.kind == "shred" and p.status == "paid") or (p.kind == "ship" and p.paid):
			keep_packages.append(p.duplicate(true))
		elif p.kind == "held" and (p.status == "held" or p.status == "found"):
			var cp: Dictionary = p.duplicate(true)
			cp.status = "held"
			cp.customer_id = 0
			keep_packages.append(cp)
	carried = {"customers": keep_customers, "jobs": keep_jobs, "packages": keep_packages}
	next_id = s.next_id
	if not fired:
		day += 1
	return result


static func _top(by: Dictionary) -> String:
	var best := "complaints"
	for k in by:
		if by[k] > by[best]:
			best = k
	return best


## The end-of-day report: plain lines for the screen.
static func report(s: Sim, result: Dictionary) -> Dictionary:
	var failures: Array = []
	for f in s.failures:
		failures.append(f.text)
	var tone := Lines.say(Lines.pool("messages"), "tone", {"outcome": result.outcome}, s.day)
	var verdict: String = {
		"none": "No word from corporate.", "warning": "Corporate left you a warning.",
		"write_up": "Corporate issued a strike against your shop.", "fired": "Corporate pulled your franchise.",
	}[result.outcome]
	var wh: Dictionary = s.went_home if s.went_home != null else {}
	var home := ""
	if wh.get("sent_home", false):
		home = "You locked up at 9:00 PM. Even owners go home."
	elif wh.get("on_time", false):
		home = "Went home on time."
	elif wh.get("overtime", 0) > 0:
		home = "Went home %d minutes late." % roundi(wh.overtime)
	return {
		"day": s.day, "served": s.stats.served, "revenue": Lines.money(s.revenue), "left": s.stats.left,
		"late": s.stats.late_orders, "turned_away": s.stats.turned_away, "failures": failures,
		"tone": tone, "verdict": verdict, "home": home,
		"undone": wh.get("left_undone", []), "clean": result.clean,
		"reviews": s.reviews.size(), "stars": Sim.rating(s.reviews),
		"profit": result.get("profit", 0), "xp": result.get("xp", 0), "levels": result.get("levels", 0),
	}


# ---------- saves ----------

func to_dict() -> Dictionary:
	return {
		"version": VERSION, "base_seed": base_seed, "day": day, "next_id": next_id, "carried": carried,
		"heat": heat, "write_ups": write_ups, "flags": flags, "morning": morning, "causes": causes,
		"rewards": rewards, "fired": fired, "ending": ending, "results": results,
		"cash": cash, "xp": xp, "level": level, "skill_points": skill_points, "owned": owned, "skills": skills,
		"reviews": reviews, "look": look, "shop": shop, "decor_owned": decor_owned,
	}


static func from_dict(d: Dictionary) -> Game:
	if d.get("version", 0) != VERSION:
		return null
	var g := Game.new()
	for k in ["base_seed", "day", "next_id", "carried", "heat", "write_ups", "flags", "morning", "causes", "rewards", "fired", "ending", "results", "cash", "xp", "level", "skill_points", "owned", "skills", "reviews", "look", "shop", "decor_owned"]:
		if d.has(k):
			g.set(k, d[k])
	g.look = Looks.fill_look(g.look)
	g.shop = Looks.fill_shop(g.shop)
	return g


## Tests, bots and screenshot scripts (anything run with --script) keep their own files, so they can never touch the
## player's save.
static func is_test_run() -> bool:
	var loop := Engine.get_main_loop()
	return loop != null and loop.get_script() != null


static func save_path() -> String:
	if is_test_run():
		return OS.get_temp_dir().path_join("print_shop_test_%d.json" % OS.get_process_id())  # (one each: tests run side by side)
	return "user://save.json"


func save() -> void:
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict()))


static func load_saved() -> Game:
	if not FileAccess.file_exists(save_path()):
		return null
	var f := FileAccess.open(save_path(), FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		return null
	return from_dict(Lines.ints(parsed))


static func clear_save() -> void:
	if FileAccess.file_exists(save_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path()))
