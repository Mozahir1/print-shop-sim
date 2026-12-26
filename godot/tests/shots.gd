extends SceneTree
## Plays a scripted day in a real window and saves screenshots to ../playtest/godot-v12/: the shop, a customer
## talking, and each hands-on mini-game caught mid-action. Run (not headless): godot --path . --script res://tests/shots.gd

const KINDS := ["passport_photos", "stickers", "booklets", "tshirt", "banner", "shredding", "ship", "large_job", "poster", "quick_copies"]

var main: Node
var frames := 0
var done := {}
var pending := ""
var pending_at := 0
var hold_until := 0
var out_dir := ""
var next_kind := 0
var tipped := false


func _initialize() -> void:
	out_dir = ProjectSettings.globalize_path("res://").path_join("../playtest/godot-v12")
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func shoot(name: String, wait := 6) -> void:
	pending = name
	pending_at = frames + wait


func _process(_dt: float) -> bool:
	frames += 1
	if frames > 40000:
		quit(1)
		return true
	if pending != "":
		if frames >= pending_at:
			root.get_viewport().get_texture().get_image().save_png(out_dir.path_join(pending + ".png"))
			print("shot ", pending)
			done[pending] = true
			pending = ""
			if done.has("99_report"):
				quit(0)
				return true
		return false
	if frames == 5:
		main._new_game()
		main.game.day = 4
		main.game.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
		main._start_day()
		main.sim.director.enabled = false
		main.sim.machines_owned = null
		return false
	if frames == 12:
		main._clear_overlay()
		main.screen = "play"
		main.speed_i = 2
	if frames < 13 or frames < hold_until:
		return false
	var s: Sim = main.sim
	for e in s.events:
		if e.kind == "judged" and e.good and not tipped:
			tipped = true
			main.close_panel()
			hold_until = frames + 20
			shoot("08_tip", 18)
	if pending != "":
		return false
	if main.screen == "report":
		shoot("99_report", 150)
		return false
	if s.time > s.close_at + 20 and not s.over:
		main.act({"type": "go_home"})
		return false
	# Bring in tonight's cast, one at a time.
	if s.workflow == null and s.line().is_empty() and s.talking() == null and next_kind < KINDS.size() and s.time < s.close_at - 20:
		var opts := {"timing": "wait"} if KINDS[next_kind] in ["tshirt", "stickers", "booklets", "large_job", "poster", "quick_copies"] else {}
		var c := s.spawn_customer(KINDS[next_kind], opts)
		c.pays = "cash" if next_kind % 2 == 1 else "card"
		next_kind += 1
		hold_until = frames + 50
		if next_kind == 2:
			main.close_panel()
			shoot("01_floor", 45)
		return false
	if not main.dialogue.is_empty():
		if not done.has("02_dialogue"):
			shoot("02_dialogue")
			return false
		main.advance_dialogue()
		return false
	if s.task != null:
		s.tick(0.5)
		return false
	var step := s.current_step()
	if not step.is_empty():
		var req := s._req_for(step)
		if step.type == "talk":
			main.open_dialogue()
			return false
		var name: String = "10_" + step.type
		if step.type == "finish":
			var j: Variant = s.job(req.get("job_id", -1))
			var c: Variant = s.cust(req.get("customer_id", -1))
			name += "_" + (j.spec.finishing if j != null and step.type == "finish" else (c.pays if c != null else ""))
		if not done.has(name) and step.type != "send_job":
			main.world.player = World.STATIONS[step.station].stand
			main.open_panel(step.station)
			main.panel._rebuild()
			done[name] = true
			_pose.call_deferred()
			shoot(name, 12)
			return false
		if step.type == "respond":
			req.choice = "take"
		req.quality = 1.0
		if step.type == "pack":
			req.box = "large"
		main.close_panel()
		main.act(req)
		hold_until = frames + 2
		return false
	var sug := s.suggested()
	if not sug.is_empty() and World.STATIONS.has(sug.station) and not sug.action.is_empty():
		main.close_panel()
		main.act(sug.action)
		hold_until = frames + 2
		return false
	main.close_panel()
	s.tick(1.0)
	return false


## Catch each game mid-action so the shot shows what it's like.
func _pose() -> void:
	var g: MiniGame = main.panel.game
	if g == null:
		return
	if g is CutLine:
		g.on_press(g.tool)
		var x: float = g.x0
		while x < lerpf(g.x0, g.x1, 0.55):
			x += 12
			g.on_drag(Vector2(x, g.line_y + sin(x / 40.0) * 6.0), Vector2.ZERO)
	elif g is TimingBar:
		g.pos = g.center
		g.on_press(Vector2.ZERO)
		g.pos = 0.2
	elif g is HoldRelease:
		g.on_press(Vector2.ZERO)
		g.heat = 0.55
	elif g is Peel:
		g.on_press(Peel.SHEET.position + Vector2(20, 20))
		for x in 30:
			g.on_drag(Peel.SHEET.position + Vector2(20 + x * 9, 30 + (x % 3) * 45), Vector2(9, 30))
		g.mouse = Vector2(330, 130)
	elif g is WindCoil:
		g.on_press(WindCoil.HUB + Vector2(60, 0))
		for i in 60:
			g.on_drag(WindCoil.HUB + Vector2.from_angle(i * 0.3) * 60.0, Vector2.ZERO)
			g.tick(0.03)
	elif g is RollUp:
		g.roll_x = 330.0
	elif g is Shredder:
		g.fed = 2
		g.heat = 0.6
		g.feeding = 0.2
	elif g is DragSeq:
		var it: Dictionary = g.items[0]
		it.pos = it.at.lerp(it.to.get_center(), 0.6)
		g.holding = true
