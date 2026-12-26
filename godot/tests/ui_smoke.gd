extends SceneTree
## Drives the real main scene for a whole day: opens each station's panel for every step (so every hands-on
## widget gets built), then does the step through main.act(), the way a click would. Catches script errors in
## the view. Run: godot --headless --script res://tests/ui_smoke.gd        (or one half: -- first, or -- busy)

var main: Node
var frames := 0
var steps_seen := {}
var stage := 0  # a first day, then a busy one with everything bought and everyone hired


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_dt: float) -> bool:
	frames += 1
	if not main.has_method("_new_game") or frames > 40000:
		print("UI smoke: main scene didn't load or never finished")
		quit(1)
		return true
	if frames == 2:
		main._new_game()
		main._clear_overlay()
		main.screen = "play"
		main.speed_i = 2
	if frames < 3:
		return false
	var s: Sim = main.sim
	var only: String = OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
	if main.screen == "report" and stage == 0 and only == "first":
		print("UI smoke: day 1 done, served %d, steps seen: %s" % [s.stats.served, steps_seen.keys()])
		quit(0)
		return true
	if (main.screen == "report" or only == "busy") and stage == 0:
		print("UI smoke: day 1 done, served %d" % s.stats.served)
		stage = 1
		main.game.day = 16
		main.game.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
		main.game.staff = {"finisher": 3, "desk": 2, "clerk": 2, "cashier": 3}
		main.game.independent = true
		main.game.owned = Cfg.SPACE.map(func(e): return e.id)
		for tab in ["staff", "machines", "space", "equipment", "skills"]:
			main.shop_tab = tab
			main._show_upgrades()
		main._start_day()
		main._clear_overlay()
		main.screen = "play"
		return false
	if main.screen == "report" or frames > 40000:
		print("UI smoke: day %d ended at frame %d, served %d, steps seen: %s" % [s.day, frames, s.stats.served, steps_seen.keys()])
		quit(0 if main.screen == "report" else 1)
		return true
	if s.time > s.close_at + 30 and not s.over:
		main.act({"type": "go_home"})
		return false
	if not main.dialogue.is_empty():
		main.advance_dialogue()
		return false
	if s.task != null:
		s.tick(1.0)
		return false
	var step := s.current_step()
	if not step.is_empty():
		steps_seen[step.type] = true
		main.open_panel(step.station)
		main.panel._rebuild()
		var req := s._req_for(step)
		if step.type == "respond":
			req.choice = "take"
		if step.type == "talk":
			main.open_dialogue()
			return false
		main.act(req)
		return false
	var sug := s.suggested()
	if not sug.is_empty() and World.STATIONS.has(sug.station):
		main.open_panel(sug.station)
		main.panel._rebuild()
		if not sug.action.is_empty():
			main.act(sug.action)
		return false
	main.close_panel()
	s.tick(2.0)
	return false
