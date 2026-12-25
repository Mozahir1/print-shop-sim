extends SceneTree
## Walks into everything in the shop to check it's solid, checks nobody gets walled in, and presses the customization
## screen's buttons. Run: godot --headless --script res://tests/world_test.gd
## In a window it also saves screenshots: godot --path . --script res://tests/world_test.gd -- /folder/

var main: Node
var w: World
var failed := 0
var passed := 0
var shots := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	shots = args[0] if not args.is_empty() and DisplayServer.get_name() != "headless" else ""
	_run.call_deferred()


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func shot(name: String) -> void:
	if shots != "":
		await frames(3)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func press(name: String) -> void:
	if not main.overlay is Customize or not main.overlay.buttons.has(name):
		check(false, "there's a %s button" % name)
		return
	main.overlay.buttons[name].pressed.emit()
	await frames(2)


## Walks at a thing from every side, holding the key down. Returns true if you ever end up standing in it.
func can_walk_into(base: Vector2, wide: float) -> bool:
	var body := Rect2(base.x - wide / 2.0, base.y - 14, wide, 12)
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		for off in [-wide / 3.0, 0.0, wide / 3.0]:
			var side: Vector2 = dir.orthogonal() * off
			var from: Vector2 = base - Vector2(0, World.FEET + 7) - dir * 70 + side
			if w.solid_at(from):
				continue
			w.player = from
			for i in 40:
				w.move(dir, 1.0 / 60.0)
				if body.has_point(w.player + Vector2(0, World.FEET)):
					return true
	return false


func _run() -> void:
	Game.clear_save()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	w = main.world
	main._new_game()
	main._clear_overlay()
	main.screen = "play"
	main.sim.director.enabled = false
	w.set_process(false)
	# --- everything on the floor is solid, wherever it's put
	for id in Looks.DECOR.map(func(d): return d.id):
		for spot in Looks.SPOTS:
			main.game.shop.decor = {spot: id}
			w.dress(main.game)
			if can_walk_into(Looks.SPOTS[spot], Looks.item(id).w):
				check(false, "walked through the %s at %s" % [id, spot])
	check(true, "decorations are solid")
	for i in World.CHAIRS:
		check(not can_walk_into(World.chair_at(i), 28), "chair %d is solid" % i)
	check(not can_walk_into(Vector2(844, 522), 28), "the camera's solid")
	# --- with every spot full of the biggest thing, you can still get everywhere, and so can they
	for spot in Looks.SPOTS:
		main.game.shop.decor[spot] = "fish"
	w.dress(main.game)
	for a in World.STATIONS:
		w.player = World.STATIONS[a].stand
		check(not w.solid_at(w.player), "room to stand at the %s" % a)
		for b in World.STATIONS:
			w.walk_to_station(b)
			if a != b and (w.path.is_empty() or w.path[-1] != World.STATIONS[b].stand):
				check(false, "no way from the %s to the %s" % [a, b])
	var places := {"counter": World.TALK_SPOT, "photo": World.PHOTO_SPOT, "copier": Vector2(895, 682), "copier 2": Vector2(845, 682), "a chair": Vector2(50, 668), "the last chair": Vector2(234, 668)}
	for i in 8:
		places["line %d" % i] = Vector2(340 + 74 * (i / 4), 530 + 54 * (i % 4))
	for name in places:
		w.vis[1] = World.DOOR
		w.cpath.clear()
		var through := false
		for leg in [places[name], World.DOOR]:
			for i in 1500:
				w._walk_customer(1, leg, 4.0)
				var feet: Vector2 = w.vis[1] + Vector2(0, World.FEET)
				for thing in w._solids():
					if Rect2(thing[0].x - thing[1] / 2.0, thing[0].y - 14, thing[1], 12).has_point(feet):
						through = true
				if w.vis[1].distance_to(leg) < 1:
					break
			check(w.vis[1].distance_to(leg) < 1, "customers get to %s and back" % name)
		check(not through, "without walking through anything (%s)" % name)
	w.vis.clear()
	w.set_process(true)
	# --- making it yours
	main.new_shop()
	await frames(3)
	check(main.screen == "customize" and main.sim == null, "a new shop starts with your looks")
	await press("shirt:purple")
	await press("style:3")
	await press("extra:glasses")
	await press("apron:green_d")
	check(main.game.look.shirt == "purple" and main.game.look.style == 3 and main.game.look.extra == "glasses", "picking a look sets it")
	await shot("1_you")
	await press("tab:shop")
	main.overlay.buttons.name.text = "Paper Cuts"
	main.overlay.buttons.name.text_changed.emit("Paper Cuts")
	for b in ["floor:walnut", "tile:check", "counter:teal", "chairs:red", "rug:red", "wall:teal_d"]:
		await press(b)
	check(main.game.shop.floor == "walnut" and main.game.shop.name == "Paper Cuts", "and the shop's")
	await shot("2_shop")
	await press("tab:decor")
	for id in Looks.SPOTS:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = Looks.SPOTS[id] - Vector2(0, 15)
		main.overlay._gui_input(e)
		check(main.overlay.spot == id and Looks.SPOTS[id].x < Customize.SIDE_X, "clicking picks the %s spot" % id)
	main.overlay.spot = "left_mid"
	await press("item:cat")
	check(not main.game.shop.decor.has("left_mid") and main.game.cash == 0, "can't buy what you can't afford")
	main.game.cash = 60000
	await press("item:cat")
	check(main.game.shop.decor.get("left_mid", "") == "cat" and main.game.cash == 40000, "buying the cat puts it out")
	for pair in [["counter_mid", "cat"], ["counter_left", "gumball"], ["front_mid", "vending"], ["left_top", "lamp"], ["counter_right", ""], ["left_mid", "fish"], ["counter_mid", "table"], ["back", "cat"]]:
		main.overlay.spot = pair[0]
		await press("item:" + pair[1])
	check(main.game.shop.decor.back == "cat" and main.game.cash == 40000 - 9000 - 25000 - 4500, "bought once, used anywhere; the rest is refused (%d)" % main.game.cash)
	check(main.overlay.note == "" or main.overlay.note == "Not enough cash.", "and it says why")
	main.game.cash = 90000
	for pair in [["left_mid", "fish"], ["counter_mid", "table"], ["front_left", "big_plant"], ["front_right", "cooler"]]:
		main.overlay.spot = pair[0]
		await press("item:" + pair[1])
	await shot("3_decorate")
	await press("done")
	check(main.screen == "day_start", "Done opens the shop")
	main._clear_overlay()
	main.screen = "play"
	for k in ["quick_copies", "ship", "passport_photos"]:
		main.sim.spawn_customer(k, {"timing": "wait"} if Sim.is_print_kind(k) else {})
	var c: Dictionary = main.sim.spawn_customer("large_job", {"timing": "wait"})
	c.state = "waiting"
	main.speed_i = 0
	for i in 140:
		w._process(0.03)
	await shot("4_open")
	# --- and it all saves
	main.game.save()
	var back := Game.load_saved()
	check(back.look == Looks.fill_look(main.game.look) and back.shop == main.game.shop and back.decor_owned == main.game.decor_owned, "looks save")
	var old: Dictionary = main.game.to_dict()
	for k in ["look", "shop", "decor_owned"]:
		old.erase(k)
	var older := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(old))))
	check(older.look == Looks.default_look() and older.shop.decor.size() == 2, "a save from before this still loads")
	main._show_upgrades()
	await frames(2)
	main._show_customize()
	await frames(2)
	await press("surprise")
	await press("done")
	check(main.screen == "upgrades", "between days, Done goes back")
	main.game.day = 4
	main._start_day()
	await frames(2)
	main._show_customize(true)
	await frames(2)
	await press("hair:teal")
	await press("done")
	check(main.screen == "day_start" and main.sim.day == 4 and Game.load_saved().look.hair == "teal", "from the day card, it saves and goes back to the day")
	Game.clear_save()
	print("\nworld: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
