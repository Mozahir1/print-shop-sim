extends SceneTree
## Opens the shop with a few customers in it and saves one screenshot. Run (not headless):
##   godot --path . --script res://tests/peek.gd -- /path/to/out.png [shop]   (shop: the shop and skills screen)
var main: Node
var frames := 0
var out := ""
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/peek.png"
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
func _process(_dt: float) -> bool:
	frames += 1
	if frames == 3 and OS.get_cmdline_user_args().has("shop"):
		main._new_game()
		main.game.cash = 92000
		main.game.level = 3
		main.game.xp = 70
		main.game.skill_points = 1
		main.game.owned = ["comfy_shoes", "electric_stapler"]
		main.game.skills = ["order_entry"]
		main.game.day = 4
		main._show_upgrades()
		return false
	if frames == 3 and OS.get_cmdline_user_args().has("checkout"):
		main._new_game()
		main._clear_overlay()
		main.screen = "play"
		var cs: Sim = main.sim
		cs.director.enabled = false
		cs.spawn_customer("ship")
		cs.next_please()
		cs.start_task({"type": "talk"})
		cs.tick(1.1)
		cs.start_task({"type": "respond", "choice": "take"})
		cs.tick(3)
		return false
	if frames == 100 and OS.get_cmdline_user_args().has("checkout"):
		main.open_panel("counter")
	if frames == 3:
		main._new_game()
		main._clear_overlay()
		main.screen = "play"
		var s: Sim = main.sim
		s.director.enabled = false
		for k in ["quick_copies", "ship", "passport_photos", "large_job"]:
			s.spawn_customer(k, {"timing": "wait"} if Sim.is_print_kind(k) else {})
		s.printer.status = "jammed"
		s.truck.status = "waiting"
		main.world.player = Vector2(300, 250)
		main.world.walk_to_station("printer")
	if frames == 140:
		root.get_viewport().get_texture().get_image().save_png(out)
		quit()
	return false
