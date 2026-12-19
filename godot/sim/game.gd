class_name Game
extends RefCounted
## A run of days. Only a few things carry over: the day number, manager heat, write-ups, things still to come
## back (flags), orders not picked up yet, packages on the shelf or still to go out. (Port of game.ts.)
## Coworkers aren't in the Godot prototype yet.

const VERSION := 1
const SAVE_PATH := "user://save.json"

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


static func create(seed_value: int) -> Game:
	var g := Game.new()
	g.base_seed = seed_value
	return g


func day_seed() -> int:
	return (base_seed + day) & 0xFFFFFFFF


func start_day() -> Sim:
	return Sim.create(day_seed(), {
		"day": day, "next_id": next_id, "customers": carried.customers, "jobs": carried.jobs,
		"packages": carried.packages, "heat": heat, "flags": flags, "morning": morning,
	})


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
		if p.status in ["labeled", "scanned", "binned"] or (p.kind == "shred" and p.status == "paid"):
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
		"none": "No word from the manager.", "warning": "The manager left you a warning.",
		"write_up": "You've been written up.", "fired": "You're fired.",
	}[result.outcome]
	var wh: Dictionary = s.went_home if s.went_home != null else {}
	var home := ""
	if wh.get("sent_home", false):
		home = "The manager locked up and sent you home at 9:00 PM."
	elif wh.get("on_time", false):
		home = "Went home on time."
	elif wh.get("overtime", 0) > 0:
		home = "Went home %d minutes late." % roundi(wh.overtime)
	return {
		"day": s.day, "served": s.stats.served, "revenue": Lines.money(s.revenue), "left": s.stats.left,
		"late": s.stats.late_orders, "turned_away": s.stats.turned_away, "failures": failures,
		"tone": tone, "verdict": verdict, "home": home, "drawer_off": s.drawer_off,
		"undone": wh.get("left_undone", []), "clean": result.clean,
	}


# ---------- saves ----------

func to_dict() -> Dictionary:
	return {
		"version": VERSION, "base_seed": base_seed, "day": day, "next_id": next_id, "carried": carried,
		"heat": heat, "write_ups": write_ups, "flags": flags, "morning": morning, "causes": causes,
		"rewards": rewards, "fired": fired, "ending": ending, "results": results,
	}


static func from_dict(d: Dictionary) -> Game:
	if d.get("version", 0) != VERSION:
		return null
	var g := Game.new()
	for k in ["base_seed", "day", "next_id", "carried", "heat", "write_ups", "flags", "morning", "causes", "rewards", "fired", "ending", "results"]:
		if d.has(k):
			g.set(k, d[k])
	return g


func save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_dict()))


static func load_saved() -> Game:
	if not FileAccess.file_exists(SAVE_PATH):
		return null
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		return null
	return from_dict(Lines.ints(parsed))


static func clear_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
