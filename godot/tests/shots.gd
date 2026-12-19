extends SceneTree
## Plays a day in a real window and saves screenshots of the key screens to ../playtest/godot-v1/.
## Run (not headless): godot --path . --script res://tests/shots.gd

const WANT := ["respond", "enter_order", "finish", "ring_up", "pack", "label", "fetch_bag", "collect"]

var main: Node
var frames := 0
var done := {}
var pending := ""
var pending_at := 0
var hold_until := 0
var out_dir := ""


func _initialize() -> void:
	out_dir = ProjectSettings.globalize_path("res://").path_join("../playtest/godot-v1")
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func shoot(name: String, wait := 6) -> void:
	pending = name
	pending_at = frames + wait


func _process(_dt: float) -> bool:
	frames += 1
	if frames > 30000:
		quit(1)
		return true
	if pending != "":
		if frames >= pending_at:
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(out_dir.path_join(pending + ".png"))
			print("shot ", pending)
			done[pending] = true
			pending = ""
			if done.has("99_report"):
				quit(0)
				return true
		return false
	if frames == 5:
		shoot("01_title")
		return false
	if frames == 15:
		main._new_game()
		shoot("02_day_start")
		return false
	if frames == 25:
		main._clear_overlay()
		main.screen = "play"
		main.speed_i = 2
	if frames < 26:
		return false
	if frames < hold_until:
		return false
	var s: Sim = main.sim
	if main.screen == "report":
		main.paused = true
		shoot("99_report", 10)
		return false
	if s.time > s.close_at + 20 and not s.over:
		main.act({"type": "go_home"})
		return false
	if not main.dialogue.is_empty():
		if not done.has("04_dialogue"):
			shoot("04_dialogue")
			return false
		main.advance_dialogue()
		return false
	if not done.has("03_floor") and s.line().size() >= 2 and s.task == null:
		main.close_panel()
		main.paused = true
		hold_until = frames + 120
		done["03_floor_wait"] = true
		shoot("03_floor", 120)
		return false
	main.paused = false
	if s.task != null:
		s.tick(0.5)
		return false
	var step := s.current_step()
	if not step.is_empty():
		var req := s._req_for(step)
		if step.type == "talk":
			main.open_dialogue()
			return false
		if step.type in WANT and not done.has("step_" + step.type):
			main.world.player = World.STATIONS[step.station].stand
			main.open_panel(step.station)
			main.panel._rebuild()
			done["step_" + step.type] = true
			shoot("05_" + step.type, 8)
			return false
		if step.type == "respond":
			req.choice = "take"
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
