extends SceneTree
## Screenshots of a new shop, a busy one with people working in it, and every screen between days. Needs a window:
##   godot --path . --script res://tests/shots_days.gd        (or one part: -- 1, -- 2 or -- 3; saves to playtest/godot-v12/)

var main: Node
var out := ProjectSettings.globalize_path("res://").path_join("../playtest/godot-v12")


func _initialize() -> void:
	_run.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


var part := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else ""
var want := true  # is this part of the run taking pictures?


func shot(name: String) -> void:
	if not want:
		return
	await frames(3)
	if main.overlay != null and not main.get_tree().paused:
		await create_timer(1.8).timeout  # (cards fade in, and the report counts up)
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
	want = part in ["", "1"]
	await shot("1_new_shop")
	main._start_day()
	await shot("2_day_one")
	main.open_shop()
	main.pause_menu()
	await shot("2b_paused")
	main.unpause()
	await play(26)
	await shot("3_day_one_open")
	main.game.cash = 41250
	main.game.day = 10
	main.game.machines = ["camera", "shredder", "heat_press", "card_machine"]
	main.game.staff = {"cashier": 1, "clerk": 2}
	main.game.owned = ["comfy_shoes", "electric_stapler"]
	main.game.skill_points = 1
	main.game.level = 4
	main.game.write_ups = 1
	main.game.special = "game"
	main.game.regulars = {"sal": {"hearts": 5, "seen": 9}, "hank": {"hearts": 3, "seen": 8}, "odette": {"hearts": 2, "seen": 7}, "dorsey": {"hearts": 1, "seen": 6}, "finch": {"hearts": 0, "seen": 5}}
	for tab in ["staff", "machines", "space", "equipment", "skills", "regulars"]:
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
	if part == "1":
		return _done()
	want = part in ["", "2"]
	main.game.staff = {"desk": 2, "clerk": 1, "cashier": 2}
	main.game.owned += ["register_3", "computer_2"]
	main.game.machines.append("wide_printer")
	main.game.day = 16
	main.game.special = "rain"
	main.game.regulars.hank.hearts = 4
	main.game.write_ups = 0
	for i in 8:
		main.game.reviews.append({"name": "Mei R.", "stars": 5 if i % 3 else 4, "text": "Easy parking, straight cuts.", "day": 9, "at": 1.0, "seen": true})
	main._start_day()
	await shot("6b_special_day")
	main.game.shop.tile = "check"
	main.game.shop.counter = "teal"
	main.game.shop.decor = {"corner": "plant", "by_counter": "gumball", "door_right": "vending", "door_left": "cat"}
	await play(70)
	await shot("7_busy")
	main.world.truck_x = 440.0
	main.sim.truck.status = "waiting"
	await shot("7b_truck")
	# Someone's on the computer, and you need it.
	main.sim.task = null
	main.sim.workflow = null
	main.sim.here = ""
	for m in main.sim.staff:
		m.task = null
		m.workflow = null
	var them: Dictionary = main.sim.staff[2]
	them.task = {"type": "enter_order", "station": "computer", "elapsed": 4.0, "duration": 9.0, "doing": "entering an order", "job_id": -1}
	main.sim.perks.erase("room_computer")
	main.paused = true
	main.open_panel("computer")
	await shot("7c_computer_taken")
	main.close_panel()
	main.paused = false
	main.sim.perks["room_computer"] = 1
	main.sim.manager.heat = 64
	main.sim.waits = {"finishing": 31.0}
	main.sim.regular_visits.append({"id": "hank", "good": true})
	main.sim.time = 151
	main.sim._close_store()
	main.sim.go_home()
	main._end_day()
	await shot("8_report")
	if part == "2":
		return _done()
	want = part in ["", "3"]
	# Your own shop, expanded, with everyone in it.
	main.game.independent = true
	main.game.write_ups = 0
	main.game.special = ""
	main.game.day = 40
	main.game.cash = 812300
	main.game.staff = {"cashier": 4, "clerk": 3, "desk": 3, "finisher": 4, "printer": 2, "press": 3}
	main.game.owned += Cfg.SPACE.map(func(e): return e.id).filter(func(id): return not id in main.game.owned)
	main.shop_tab = "space"
	main._show_upgrades()
	await shot("8b_expand")
	await play(60)
	await shot("8c_your_own_shop")
	await play(100)
	await shot("8d_your_own_shop_busy")
	main.game.independent = false
	main.game.owned = []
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
	main.game = Game.create(4242)
	main.game.day = 29
	main.game.shop.name = "Paper Moon"
	main.game.results = [{"earned": 1840000, "served": 412}]
	main.game.regulars = {"sal": {"hearts": 5, "seen": 9}, "hank": {"hearts": 5, "seen": 8}, "pilar": {"hearts": 3, "seen": 7}}
	main.game.cash = Cfg.BUYOUT
	main.game.buy_shop()
	main._show_won()
	await frames(60)
	await shot("10_won")
	_done()


func _done() -> void:
	Game.clear_save()
	quit()
