extends SceneTree
## Screenshots of a new shop, a busy one with people working in it, and every screen between days. Needs a window:
##   godot --path . --script res://tests/shots_days.gd        (saves to playtest/godot-v8/)

var main: Node
var out := ProjectSettings.globalize_path("res://").path_join("../playtest/godot-v8")


func _initialize() -> void:
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	await frames(3)
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))


## Opens the shop and lets the bot run it for a while.
func play(until: float, human := true) -> void:
	main._start_day()
	await frames(2)
	main._clear_overlay()
	main.screen = "play"
	var b := Bot.new("smart")
	b.human = human
	while main.sim.time < until:
		b.act(main.sim)
		main.sim.tick(0.5)
		var sug: Dictionary = main.sim.suggested()
		if not sug.is_empty() and World.STATIONS.has(sug.station):
			main.world.player = World.STATIONS[sug.station].stand
		for i in 6:
			main.world._process(0.05)
		main.sim.events.clear()


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(3)
	main.new_shop()
	main.game = Game.create(4242)
	await frames(3)
	await shot("1_new_shop")
	main._start_day()
	await shot("2_day_one")
	await play(26)
	await shot("3_day_one_open")
	main.game.cash = 41250
	main.game.day = 10
	main.game.machines = ["camera", "shredder", "heat_press", "card_machine"]
	main.game.staff = {"finisher": 1, "desk": 1}
	main.game.owned = ["comfy_shoes", "electric_stapler"]
	main.game.skill_points = 1
	main.game.level = 4
	main.game.write_ups = 1
	for tab in ["staff", "machines", "equipment", "skills"]:
		main.shop_tab = tab
		main._show_upgrades()
		await shot("4_buy_%s" % tab)
	main._show_customize()
	await frames(2)
	main.overlay.buttons["tab:shop"].pressed.emit()
	await frames(2)
	main.overlay.buttons["tile:check"].pressed.emit()
	await shot("5_style_for_sale")
	main.overlay.buttons["tab:decor"].pressed.emit()
	await frames(2)
	main.overlay.spot = "by_counter"
	main.overlay.buttons["item:gumball"].pressed.emit()
	await shot("6_decorate")
	main.game.staff = {"finisher": 2, "desk": 2, "clerk": 1, "cashier": 1}
	main.game.machines.append("wide_printer")
	main.game.day = 16
	main.game.shop.tile = "check"
	main.game.shop.counter = "teal"
	main.game.shop.decor = {"corner": "plant", "by_counter": "gumball", "door_right": "vending", "door_left": "cat"}
	await play(70)
	await shot("7_busy")
	main.world.truck_x = 440.0
	main.sim.truck.status = "waiting"
	await shot("7b_truck")
	main.sim.manager.heat = 64
	main.sim.time = 151
	main.sim._close_store()
	main.sim.go_home()
	main._end_day()
	await shot("8_report")
	main.game.write_ups = 2
	main.game.fired = false
	main._start_day()
	main.sim.manager.heat = 80
	main.sim.closed = true
	main.sim.time = 151
	main.sim.go_home()
	main._end_day()
	main._show_ending()
	await shot("9_lost")
	Game.clear_save()
	quit()
