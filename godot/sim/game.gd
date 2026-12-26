class_name Game
extends RefCounted
## A run of days. Only a few things carry over: the day number, manager heat, write-ups, things still to come
## back (flags), orders not picked up yet, packages on the shelf or still to go out. And what you've bought and who
## you've hired. Three strikes from corporate end it (fired).

const VERSION := 2

var base_seed := 0
var day := 1
var next_id := 1
var carried := {"customers": [], "jobs": [], "packages": []}
var told: Array = []  # what customers have said lately (Talk): so they don't say it again
var faces: Array = []  # people who've been in and might come back: {name, look, nature, story, again, work, day}
var heat := 0.0
var write_ups := 0  # strikes
var good_days := 0  # in a row: enough of them take a strike back
var flags: Array = []
var morning: Array = []
var causes := {"complaints": 0.0, "ignoring": 0.0, "lost_sales": 0.0, "overtime": 0.0}
var rewards := 0
var fired := false
var ending: Variant = null
var results: Array = []
# Progression: you own the shop.
var cash: int = Cfg.PROGRESSION.start_cash
var xp := 0
var level := 1
var skill_points := 0
var owned: Array = []  # equipment ids
var machines: Array = []  # machine ids (Cfg.MACHINE_SHOP)
var staff := {}  # who you've hired: {id: level}
var skills: Array = []  # skill ids
var look := Looks.default_look()  # how you look
var shop := Looks.default_shop()  # how the shop looks: its name, colors, and what's standing where
var styles_owned: Array = []  # shop colors you've bought, as "field:choice"
var decor_owned: Array = ["plant"]  # decorations you've bought (each can go in as many spots as you like)
var regulars := {}  # the people who keep coming back: {id: {hearts, seen (the last day they were in)}}
var streak := 0  # great jobs in a row
var special := ""  # what kind of day `day` is (Cfg.SPECIALS): picked the evening before, so it can be forecast
var independent := false  # you bought the shop from corporate
var records := {"sales": 0, "streak": 0, "stars": 0}  # best day's sales, longest streak, three-star days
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
		"machines": machines.duplicate(), "staff": staff.duplicate(),
		"special": special, "word": word_of_mouth(), "streak": streak, "wing": "wing" in owned, "regulars": regulars_today(), "independent": independent,
		"told": told, "faces": faces,
		"said_lately": reviews.slice(-12).map(func(r): return r.text),
	})


# ---------- what makes one day different from the next ----------

## What people are saying, from your latest reviews: {stars, customers, tips, text}, or {} until there are enough.
func word_of_mouth() -> Dictionary:
	var w: Dictionary = Cfg.WORD_OF_MOUTH
	if reviews.size() < w.at_least:
		return {}
	var stars := Sim.rating(reviews.slice(-w.last))
	for row in w.rows:
		if stars >= row.stars:
			return {"stars": stars, "customers": row.customers, "tips": row.tips, "text": row.text}
	return {}


func _pick_special() -> String:
	if Rng.keyed([day_seed(), "special"]) >= Cfg.SPECIAL_CHANCE["usual" if Cfg.new_jobs(day).is_empty() else "new_job"]:
		return ""
	var last := special
	var could := Cfg.SPECIALS.filter(func(x): return day >= x["from"] and x.id != last and (not x.has("for_job") or can_make(x.for_job)))
	return could[int(Rng.keyed([day_seed(), "which-special"]) * could.size())].id if not could.is_empty() else ""


## Has this kind of job started, and do you have what it takes?
func can_make(kind: String) -> bool:
	return day >= Cfg.STARTS.get(kind, 1) and (not Cfg.NEEDS.has(kind) or Cfg.NEEDS[kind] in machines)


## Which regulars come in today: ones you can help, who haven't been in for a couple of days and don't have an order
## with you already.
func regulars_today() -> Array:
	var waiting: Array = carried.customers.map(func(c): return c.get("regular", ""))
	var could := []
	for r in Lines.data("regulars").people:
		var seen: int = regulars.get(r.id, {}).get("seen", -99)
		if day >= r["from"] and can_make(r.kind) and not r.id in waiting and day - seen > Cfg.REGULARS.rest_days:
			# (the ones who've been away longest first, new faces mixed in)
			could.append([Rng.keyed([day_seed(), "regular", r.id]) + minf(day - seen, 6) * 0.1, r.id])
	could.sort_custom(func(a, b): return a[0] > b[0])
	var n := 1 if Rng.keyed([day_seed(), "regulars"]) < Cfg.REGULARS.chance else 0
	if day >= Cfg.REGULARS.second_from and Rng.keyed([day_seed(), "regulars-2"]) < Cfg.REGULARS.second_chance:
		n += 1
	return could.slice(0, n).map(func(x): return {"id": x[1], "hearts": regulars.get(x[1], {}).get("hearts", 0)})


## Hearts for the regulars who came in. The last heart brings a present: something for the shop, or money if you have
## one already. Returns the presents.
func _regulars_went(visits: Array) -> Array:
	var gifts := []
	for v in visits:
		var known: Dictionary = regulars.get(v.id, {"hearts": 0, "seen": 0})
		known.seen = day
		regulars[v.id] = known
		if not v.good or known.hearts >= Cfg.REGULARS.hearts:
			continue
		known.hearts += 1
		if known.hearts < Cfg.REGULARS.hearts:
			continue
		var r := Sim.regular(v.id)
		var gift: String = r.get("gift", "")
		var cents := 0
		if gift == "" or gift in decor_owned:
			cents = 10000
			cash += cents
		else:
			decor_owned.append(gift)
		gifts.append({"id": v.id, "name": r.name, "text": r.thanks, "decor": gift if cents == 0 else "", "cents": cents})
	return gifts


# ---------- progression ----------

func can_buy_shop() -> String:
	if independent:
		return "It's yours."
	return "" if cash >= Cfg.BUYOUT else "Not enough cash."


## Buys the franchise out: you win. Corporate, its goals and its strikes are gone, and you can keep going.
func buy_shop() -> String:
	var why := can_buy_shop()
	if why != "":
		return why
	cash -= Cfg.BUYOUT
	independent = true
	heat = 0.0
	write_ups = 0
	good_days = 0
	morning = morning.filter(func(m): return not m.kind in ["write_up", "warning", "reward"])
	return ""



## Everything your equipment and skills do, merged: {perk: value}. Read by the sim and the view.
func perks() -> Dictionary:
	var out := {}
	for e in Cfg.EQUIPMENT:
		if e.id in owned:
			out.merge(e.perk, true)
	for e in Cfg.SPACE:
		if e.id in owned:
			for k in ["room", "lane"]:  # (how many more of these you have)
				if e.has(k):
					out[k + "_" + e[k]] = out.get(k + "_" + e[k], 0) + 1
	for k in Cfg.SKILLS:
		if k.id in skills:
			out.merge(k.perk, true)
	return out


func xp_to_next() -> int:
	return Cfg.PROGRESSION.xp_per_level * level


## Pays for something, if you can. Returns why not, or "".
func _pay(cents: int) -> String:
	if cash < cents:
		return "Not enough cash."
	cash -= cents
	return ""


## Buying a machine or a piece of equipment.
## How many more people work here than there are spots for: two fit in the shop you start with, and each extra spot makes
## room for one more. At 0 nobody's in the way; the higher it is, the more you wait on each other.
func crowding() -> int:
	var spots := Cfg.SPACE.filter(func(e): return e.id in owned and e.get("room", "") in ["counter", "computer", "finishing", "printer"]).size()
	return maxi(0, staff.size() + 1 - 2 - spots)


## Where people waited on each other the most yesterday, or "".
func slow_spot() -> String:
	return results[-1].get("slow", "") if not results.is_empty() else ""


func can_buy(id: String) -> String:
	var it := Cfg.entry(Cfg.EQUIPMENT + Cfg.MACHINE_SHOP + Cfg.SPACE, id)
	if it.is_empty():
		return "No such thing."
	if id == "wing" and not independent:
		return "It's corporate's building. Buy the shop first."
	if it.get("own", false) and not "wing" in owned:
		return "No room for it. Expand the shop first."
	if id in owned or id in machines:
		return "You have it."
	return "" if cash >= it.cost else "Not enough cash."


func buy(id: String) -> String:
	var why := can_buy(id)
	if why != "":
		return why
	var machine := Cfg.entry(Cfg.MACHINE_SHOP, id)
	cash -= Cfg.entry(Cfg.EQUIPMENT + Cfg.MACHINE_SHOP + Cfg.SPACE, id).cost
	(machines if not machine.is_empty() else owned).append(id)
	return ""


## What hiring someone costs, or their next round of training. -1 when there's no more to teach them.
func staff_cost(id: String) -> int:
	var level: int = staff.get(id, 0)
	if level == 0:
		return Cfg.entry(Cfg.STAFF, id).cost
	return Cfg.STAFF_LEVELS[level].train if level < Cfg.STAFF_LEVELS.size() else -1


func can_hire(id: String) -> String:
	var cost := staff_cost(id)
	if cost < 0:
		return "Fully trained."
	if Cfg.entry(Cfg.STAFF, id).get("own", false) and not "wing" in owned:
		return "There's no room for more people. Expand the shop first."
	return "" if cash >= cost else "Not enough cash."


## Hires someone, or trains them if they already work here.
func hire(id: String) -> String:
	var why := can_hire(id)
	if why != "":
		return why
	cash -= staff_cost(id)
	staff[id] = staff[id] + 1 if staff.has(id) else Cfg.entry(Cfg.STAFF, id).level
	return ""


## The shop's colors: what you started with is free, the rest you buy once.
func style_cost(field: String, choice: String) -> int:
	if Looks.default_shop()[field] == choice or "%s:%s" % [field, choice] in styles_owned:
		return 0
	return Looks.STYLE_COST[field]


func set_style(field: String, choice: String) -> String:
	var cost := style_cost(field, choice)
	var why := _pay(cost)
	if why != "":
		return why
	if cost > 0:
		styles_owned.append("%s:%s" % [field, choice])
	shop[field] = choice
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
		var why := _pay(it.cost)
		if why != "":
			return why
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


## The day's take: sales into cash, experience into levels. Returns {earned, xp, levels}.
func _earn(s: Sim) -> Dictionary:
	cash += s.revenue
	var gained: int = s.stats.served * Cfg.PROGRESSION.xp_served + s.stats.great_jobs * Cfg.PROGRESSION.xp_great
	var stars: int = s.day_stars().filter(func(x): return x[0]).size()
	gained += stars * Cfg.DAY_STARS.xp
	xp += gained
	var levels := 0
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		levels += 1
	return {"earned": s.revenue, "xp": gained, "levels": levels, "stars": stars}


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
	var met: bool = s.revenue >= s.plan.goal
	var outcome := "none"
	var cleared := false
	if h >= Cfg.HEAT.strike_at:
		write_ups += 2 if h >= Cfg.HEAT.double_at else 1
		h = Cfg.HEAT.after_strike
		good_days = 0
		outcome = "fired" if write_ups >= Cfg.HEAT.strikes else "write_up"
	elif h >= Cfg.HEAT.warn_at:
		outcome = "warning"
		good_days = 0
	elif met:
		good_days += 1
		if good_days >= Cfg.HEAT.good_days_clear and write_ups > 0:
			write_ups -= 1
			good_days = 0
			cleared = true
	else:
		good_days = 0
	var why := _top(m.heat_by)
	var reason := Lines.say(Lines.pool("messages"), "reason", {"cause": why})
	if outcome == "write_up":
		next_morning.append(Sim.draft("write_up", {"reason": reason, "count": write_ups}, 0, 0, "complaints"))
	elif outcome == "warning":
		next_morning.append(Sim.draft("warning", {"reason": reason}, 0, 0, "complaints"))
	var clean: bool = m.complaints == 0
	if clean and not independent:
		h -= Cfg.HEAT.clean_day_cool
		next_morning.append(Sim.draft("reward", {}, 0, 0, "complaints", rewards))
		rewards += 1
	for k in m.heat_by:
		causes[k] += m.heat_by[k]
	heat = maxf(0, roundf(h * (1.0 - Cfg.HEAT.overnight_cool)))
	morning = next_morning
	flags = next_flags
	var result := {"day": s.day, "outcome": outcome, "clean": clean, "goal": s.plan.goal, "met": met, "cleared": cleared}
	result.merge(_earn(s))
	result["served"] = s.stats.served
	result["gifts"] = _regulars_went(s.regular_visits)
	result["record"] = s.revenue > records.sales and s.day > 1
	records.sales = maxi(records.sales, s.revenue)
	records.streak = maxi(records.streak, s.stats.best_streak)
	records.stars += 1 if result.stars == 3 else 0
	streak = s.streak
	told = s.told.duplicate()
	for f in s.met:  # (people you'll see again)
		faces = faces.filter(func(x): return x.name != f.name)
		faces.append(f)
	faces = faces.slice(-Cfg.TALK.faces)
	reviews.append_array(s.reviews.duplicate(true))
	reviews = reviews.slice(maxi(0, reviews.size() - Cfg.REVIEWS.keep))
	result["slow"] = s.bottleneck(owned).get("station", "")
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
		if (p.status in ["labeled", "scanned", "binned"] and p.paid) or (p.kind == "shred" and p.status == "paid"):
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
		special = _pick_special()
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
		"write_up": "Corporate gave you a strike.", "fired": "Corporate pulled your franchise.",
	}[result.outcome]
	var wh: Dictionary = s.went_home if s.went_home != null else {}
	var home := ""
	if wh.get("sent_home", false):
		home = "You locked up at 9:00 PM. Even owners go home."
	elif wh.get("on_time", false):
		home = "Went home on time."
	elif wh.get("overtime", 0) > 0:
		home = "Went home %d minutes late." % Cfg.shown_minutes(wh.overtime)
	return {
		"day": s.day, "served": s.stats.served, "revenue": Lines.money(s.revenue), "left": s.stats.left,
		"late": s.stats.late_orders, "turned_away": s.stats.turned_away, "failures": failures,
		"tone": tone, "verdict": verdict, "home": home,
		"undone": wh.get("left_undone", []), "clean": result.clean,
		"reviews": s.reviews.size(), "stars": Sim.rating(s.reviews),
		"goal": Lines.money(result.goal), "met": result.met, "cleared": result.cleared, "no_machine": s.stats.no_machine,
		"earned": result.get("earned", 0), "xp": result.get("xp", 0), "levels": result.get("levels", 0),
	}


# ---------- saves ----------

func to_dict() -> Dictionary:
	return {
		"version": VERSION, "base_seed": base_seed, "day": day, "next_id": next_id, "carried": carried,
		"heat": heat, "write_ups": write_ups, "flags": flags, "morning": morning, "causes": causes,
		"rewards": rewards, "fired": fired, "ending": ending, "results": results,
		"cash": cash, "xp": xp, "level": level, "skill_points": skill_points, "owned": owned, "skills": skills,
		"machines": machines, "staff": staff, "styles_owned": styles_owned, "good_days": good_days,
		"reviews": reviews, "look": look, "shop": shop, "decor_owned": decor_owned,
		"regulars": regulars, "streak": streak, "special": special, "independent": independent, "records": records,
		"told": told, "faces": faces,
	}


static func from_dict(d: Dictionary) -> Game:
	if d.get("version", 0) == 1:
		d = _from_v1(d)
	if d.get("version", 0) != VERSION:
		return null
	var g := Game.new()
	for k in ["base_seed", "day", "next_id", "carried", "heat", "write_ups", "flags", "morning", "causes", "rewards", "fired", "ending", "results", "cash", "xp", "level", "skill_points", "owned", "skills", "reviews", "look", "shop", "decor_owned", "machines", "staff", "styles_owned", "good_days", "regulars", "streak", "special", "independent", "records", "told", "faces"]:
		if d.get(k) == null and k != "ending":
			continue  # (keeps what a new game has)
		if d.has(k):
			g.set(k, d[k])
	for id in g.staff:  # (people hired before everyone could do everything)
		g.staff[id] = maxi(int(g.staff[id]), Cfg.entry(Cfg.STAFF, id).level)
	for id in Cfg.NO_LONGER_SOLD:
		if id in g.owned:
			g.owned.erase(id)
			g.cash += Cfg.NO_LONGER_SOLD[id]
	for p in g.carried.get("packages", []):  # (from when they paid first and you packed after)
		if p.kind == "ship" and p.get("paid", false) and p.status in ["new", "boxed", "packed", "weighed"]:
			p.status = "labeled"
			p.label = {"weight": p.weight, "service": p.service}
	g.look = Looks.fill_look(g.look)
	g.shop = Looks.fill_shop(g.shop)
	return g


## Saves from before days were shorter, machines were bought and strikes were easy to get: times shrink to fit, you
## keep the machines (and colors) you were already using, and the old strikes are forgotten.
static func _from_v1(old: Dictionary) -> Dictionary:
	var d: Dictionary = old.duplicate(true)
	d.version = VERSION
	var k: float = 1.0 / Cfg.CLOCK_MINUTES
	for j in d.get("carried", {}).get("jobs", []):
		for f in ["due_at", "pickup_at", "ordered_at"]:
			if j.get(f) != null:
				j[f] = floorf(j[f] * k)
	for f in d.get("flags", []):
		f.due_at = floorf(f.due_at * k)
	d["machines"] = Cfg.MACHINE_SHOP.map(func(m): return m.id).filter(func(id): return Cfg.NEEDS.keys().any(func(kind): return Cfg.NEEDS[kind] == id and Cfg.STARTS[kind] < d.day))
	d.cash = maxi(int(d.get("cash", 0)), Cfg.PROGRESSION.start_cash)
	d.write_ups = 0
	if d.get("shop") != null:
		d["styles_owned"] = Looks.STYLE_COST.keys().filter(func(x): return d.shop.has(x)).map(func(x): return "%s:%s" % [x, d.shop[x]])
	return d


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
