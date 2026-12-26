class_name Bot
extends RefCounted
## Plays a day through the same task API as the player, a decision every game minute.
## Styles: smart (self-serves simple jobs, rushes when it helps, turns away the impossible, does things properly),
## do_everything (says yes to everything), turn_away (says no and cuts corners), ignore.

const QUALITY_STEPS := ["finish", "trim", "roll", "grommets", "press", "tape", "take_photo", "cut_photos"]

## How long a step takes a person's hands, in real seconds (walking there and the hands-on part), when human is on.
## Without it the bot plays like someone with no hands: only good for checking the rules.
const SECONDS := {
	"talk": 0.5, "respond": 2.5, "enter_order": 8.0, "send_job": 1.0, "open_message": 2.0, "collect": 3.5, "trim": 7.0,
	"finish": 6.0, "roll": 5.0, "grommets": 7.0, "press": 7.0, "bag": 4.0, "fetch_bag": 2.5, "find_package": 2.5,
	"pack": 7.0, "tape": 4.0, "weigh": 2.5, "label": 5.0, "bin": 2.5, "scan_dropoff": 3.0, "take_photo": 6.0,
	"cut_photos": 6.0, "shred": 8.0, "clear_jam": 6.0, "load_paper": 3.5, "fix_copier": 5.0, "help_self_serve": 3.0,
	"next_please": 2.0,
}
var human := false
var busy_until := 0.0
var seconds := 0.0  # about how long the day would take a person, at 1x
var style := "smart"
var idle := 0.0  # ticks of the open day with nothing for you to do


func _init(s: String = "smart") -> void:
	style = s


## Plays a whole day: open to going home.
func play_day(s: Sim) -> void:
	s.listen = false
	var guard := 0
	while not s.over and guard < 4000:
		act(s)
		var pace: float = 1.0 if s.task != null else (Cfg.CLOCK.quiet if s.workflow == null and s.active_count() == 0 and s.time >= busy_until else Cfg.CLOCK.deciding)
		seconds += 0.5 / (Cfg.CLOCK.speeds[0] * pace)
		if s.task == null and s.time >= busy_until and s.time < s.close_at:
			idle += 0.5
		s.tick(0.5)
		guard += 1
	if not s.over:
		s.go_home(true)


func act(s: Sim) -> void:
	if human and s.time < busy_until:
		return
	s.here = ""
	for i in 6:
		if s.task != null or s.over:
			return
		var next := s.suggested()
		var doing: String = next.action.get("type", "") if next.has("action") else ""
		if not _one(s):
			return
		if human:
			var secs: float = SECONDS.get(doing, 2.5)
			if doing == "enter_order" and s.perks.get("auto_order", false):
				secs = 2.0
			if doing == "label" and s.perks.get("auto_label", false):
				secs = 2.0
			secs *= s.perks.get("work_speed", 1.0)
			secs -= 0.4 if s.perks.has("walk_speed") else 0.0
			s.here = next.get("station", "")
			busy_until = s.time + secs * Cfg.CLOCK.speeds[0] * Cfg.CLOCK.deciding + (s.task.duration if s.task != null else 0.0)
			return


func _one(s: Sim) -> bool:
	var step := s.current_step()
	if not step.is_empty():
		var req := s._req_for(step)
		if step.type == "respond":
			req.choice = _choose(s, s.cust(req.customer_id))
		elif step.type == "reprint" and style == "turn_away":
			req.type = "use_anyway"
		elif step.type == "finish" and style == "turn_away":
			req.type = "skip_finish"
		elif step.type == "pack" and style == "turn_away":
			req.type = "tape_shut"
		if step.type in QUALITY_STEPS:
			# How a person's hands do: keyed, so the same day plays the same way.
			var span: Array = Cfg.QUALITY.bot
			req.quality = span[0] + Rng.keyed([s.day_seed, "hands", step.type, s.time]) * (span[1] - span[0])
		if step.type == "shred":
			req.jams = 1 if Rng.keyed([s.day_seed, "jam", s.time]) < 0.3 else 0
		return s.start_task(req) == ""
	if s.time >= s.close_at and s.line().is_empty() and s.talking() == null:
		var undone := s.left_undone()
		if undone.is_empty() or s.time > s.close_at + 40 or style == "ignore":
			s.go_home()
			return false
	if style == "ignore":
		if s.talking() == null and not s.line().is_empty():
			return s.next_please() == ""
		return false
	var sug := s.suggested()
	if sug.is_empty() or sug.action.is_empty():
		return false
	var a: Dictionary = sug.action.duplicate()
	if a.type == "go_home":
		s.go_home()
		return false
	if a.type == "next_please":
		return s.next_please() == ""
	return s.start_task(a) == ""


func _choose(s: Sim, c: Dictionary) -> String:
	match style:
		"ignore":
			return "ignore"
		"turn_away":
			return "turn_away"
		"do_everything":
			return "take"
	return s.sensible_choice(c)


## Spends the evening's money the way a sensible player would: the machine for tomorrow's new job, then people, then
## equipment. Used to check the difficulty curve.
static func shop_for(g: Game) -> void:
	while g.skill_points > 0:
		var todo := Cfg.SKILLS.filter(func(k): return not k.id in g.skills)
		if todo.is_empty():
			break
		g.learn(todo[0].id)
	for ahead in [0, 1]:
		for kind in Cfg.new_jobs(g.day + ahead):
			if Cfg.NEEDS.has(kind):
				g.buy(Cfg.NEEDS[kind])
	var need_first: bool = g.staff.size() * 4 + 6 < g.day  # (too much to do already: people before machines)
	for kind in Cfg.NEEDS:
		if need_first:
			break
		if Cfg.STARTS[kind] <= g.day + 1 and not Cfg.NEEDS[kind] in g.machines:
			return  # (saving up)
	# Then hands, and a spot for them to use, in the order they help.
	for want in ["cashier", "clerk", "tools_2", "cashier", "computer_2", "clerk", "register_3", "desk", "printer_2", "cashier", "clerk", "desk", "finisher"]:
		var staff: bool = not Cfg.entry(Cfg.STAFF, want).is_empty()
		if staff and g.staff.has(want) and g.staff_cost(want) >= 0 and _trained(g, want):
			continue
		if not staff and want in g.owned:
			continue
		if staff and g.staff_cost(want) < 0:
			continue
		if (g.hire(want) if staff else g.buy(want)) != "":
			return
	for e in Cfg.EQUIPMENT:
		g.buy(e.id)
	g.buy_shop()
	if g.independent:
		for e in [{"id": "wing"}] + Cfg.SPACE:
			g.buy(e.id)
		for m in Cfg.STAFF:
			g.hire(m.id)


## Trained as far as this day calls for.
static func _trained(g: Game, id: String) -> bool:
	return g.staff[id] >= clampi(1 + g.staff.size() - 1, 1, 3) or g.staff[id] >= 4
