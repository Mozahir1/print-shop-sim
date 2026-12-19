class_name Bot
extends RefCounted
## Plays a day through the same task API as the player, a decision every game minute. (Port of bot.ts, smaller.)
## Styles: smart (self-serves simple jobs, rushes when it helps, turns away the impossible, does things properly),
## do_everything (says yes to everything), turn_away (says no and cuts corners), ignore.

const QUALITY_STEPS := ["finish", "trim", "roll", "grommets", "press", "tape", "take_photo", "cut_photos"]

var style := "smart"


func _init(s: String = "smart") -> void:
	style = s


## Plays a whole day: open to going home.
func play_day(s: Sim) -> void:
	s.listen = false
	var guard := 0
	while not s.over and guard < 2000:
		act(s)
		s.tick(1.0)
		guard += 1
	if not s.over:
		s.go_home(true)


func act(s: Sim) -> void:
	for i in 6:
		if s.task != null or s.over:
			return
		if not _one(s):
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
		if undone.is_empty() or s.time > s.close_at + 120 or style == "ignore":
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
	var q := s.quote_for(c)
	if s.scene_of(c) == "missing_order":
		return "rush"
	if not Sim.is_print_kind(c.kind):
		return "take"
	if q.self_serve_cents != null and not c.refused_ss:
		return "self_serve"
	if not q.doable:
		return "turn_away"
	if q.rush != null and c.need_by != null and q.standard_ready_at > c.need_by:
		return "rush"
	return "take"
