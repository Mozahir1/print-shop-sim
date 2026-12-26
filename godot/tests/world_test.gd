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
	# --- a new shop doesn't have every machine, and there's nothing in the way where they'd be
	check(not w.has_station("photo") and not w.has_station("press") and not w.has_station("shredder"), "a new shop has no photo corner, press or shredder")
	check(w.station_at(World.STATIONS.press.rect.get_center()) == "" and not w.solid_at(World.STATIONS.press.rect.get_center()), "an empty spot is only floor")
	main.game.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
	w.dress(main.game)
	check(w.has_station("photo") and w.solid_at(World.STATIONS.press.rect.get_center()), "until you buy them")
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
	check(not can_walk_into(World.CAMERA_AT, 28), "the camera's solid")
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
	var places := {"counter": World.TALK_SPOT, "second register": Vector2(246, World.TALK_SPOT.y), "photo": World.PHOTO_SPOT, "copier": Vector2(100, 402), "copier 2": Vector2(142, 402)}
	for i in World.CHAIRS:
		places["chair %d" % i] = World.chair_at(i) - Vector2(0, 6)
	for i in 3:
		places["standing by the chairs %d" % i] = Vector2(520 + 40 * i, 384)
	for i in 4:
		places["standing by the door %d" % i] = Vector2(212 + 34 * i, 384)
	for i in 12:
		places["line %d" % i] = World.line_spot(i)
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
	# --- click anywhere on a thing and you go to it, and it opens
	for id in World.MACHINE_AT:
		check(w.has_machine(id), "has the %s" % id)
	for k in World.PLACES:
		for p in w._sprites_at(k):
			var size := Art.size_of(p[0])
			var missed := 0
			for fx in [0.04, 0.3, 0.5, 0.7, 0.96]:
				for fy in [0.04, 0.3, 0.5, 0.7, 0.96]:
					if w.station_at(p[1] + Vector2(size.x * fx, size.y * (fy - 1.0))) != k and w.station_at(p[1] + Vector2(size.x * fx, size.y * (fy - 1.0))) != "counter":
						missed += 1
			check(missed == 0, "all of the %s is clickable (%d missed)" % [p[0], missed])
	check(w.station_at(Vector2(434, 141)) == "computer", "the top of the monitor is the computer")
	check(w.station_at(Vector2(434, 218)) == "computer", "and so is its name on the floor")
	check(w.station_at(Vector2(434, 234)) == "", "but not the floor where you stand")
	w.set_process(true)
	for k in World.STATIONS:
		for from in [Vector2(434, 142), Vector2(320, 400)]:
			w.player = from
			main.close_panel()
			var hit: Dictionary = w.hit_at(w._bounds(k).get_center())
			main.go_to(hit.station, hit.near)
			for i in 400:
				if main.panel_station != "":
					break
				w._process(1.0 / 20.0)
			check(main.panel_station == k and w.player.distance_to(World.STATIONS[k].stand) < 40, "clicking the %s goes there and opens it (%s, %s)" % [k, main.panel_station, w.player])
	main.close_panel()
	w.stop()
	w.set_process(false)
	# --- everyone can reach every spot, in the shop as it is and with the back room, without going through anything
	main.game.independent = true
	for owned in [["register_3", "computer_2", "tools_2", "printer_2"], Cfg.SPACE.map(func(e): return e.id)]:
		main.game.owned = owned.duplicate()
		w.dress(main.game)
		w.splace.clear()
		var all_spots := []
		for at in World.STATIONS:
			for sp in w.spots(at):
				check(not w.solid_at(sp.at), "room to stand at the %s %s" % [at, sp.id])
				all_spots.append(sp.at)
		for id in owned:
			if World.EXTRAS.has(id) and World.EXTRAS[id].has("art"):
				var e: Dictionary = World.EXTRAS[id]
				var hit: Dictionary = w.hit_at(e.at + Vector2(Art.size_of(e.art).x / 2.0, -Art.size_of(e.art).y / 2.0))
				check(hit.get("station", "") == e.station and (not e.has("stand") or w.spot_for(e.station, hit.near).id == id), "clicking the %s goes to it" % id)
		for a in all_spots:
			var lost := 0
			for b in all_spots:
				w.svis["cashier"] = a
				w.cpath.clear()
				for i in 500:
					var was: Vector2 = w.svis["cashier"]
					w._step_along(w.svis, "cashier", b, 5.0)
					if was == w.svis["cashier"]:
						break
				w.player = a
				w.walk_to(b)
				if w.svis["cashier"].distance_to(b) > 1 or (a != b and a.distance_to(b) > 12 and (w.path.is_empty() or w.path[-1] != b)):
					lost += 1
			check(lost == 0, "a way from %s to everywhere (%d)" % [a, lost])
		for reg in w.spots("counter").size():
			w.vis[1] = w.outside(1)
			w.cpath.clear()
			for i in 1500:
				w._walk_customer(1, w.talk_spot(reg), 4.0)
			check(w.vis[1].distance_to(w.talk_spot(reg)) < 1, "customers get to register %d" % reg)
	check(w.zoom == 1.0, "the view steps back for a bigger shop")
	w.player = World.EXTRAS.table_2.stand
	check(w.near_station() == "finishing" and w.spot_for("finishing").id == "table_2", "the back room's worktable is a finishing table")
	w.splace = {"clerk": {"key": "", "at": World.EXTRAS.table_2.stand, "face": 1, "busy": true}}
	check(w.spot_for("finishing").id != "table_2", "you go to one nobody's using")
	w.splace.clear()
	main.game.owned = []
	main.game.independent = false
	w.vis.clear()
	w.dress(main.game)
	w.svis.clear()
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
	check(not main.overlay.buttons.has("tab:shop") and main.overlay.buttons.has("name"), "a new shop only picks a look and a name")
	main.overlay.buttons.name.text = "Paper Cuts"
	main.overlay.buttons.name.text_changed.emit("Paper Cuts")
	check(main.game.shop.name == "Paper Cuts", "naming the shop")
	await press("done")
	check(main.screen == "day_start", "Done opens the shop")
	# (after a day's work you can change the rest)
	main.game.day = 2
	main.game.cash = 0
	main._show_customize()
	await frames(2)
	await press("tab:shop")
	await press("tile:check")
	check(w.shop.tile == "check" and main.game.shop.tile != "check", "trying a style shows it without buying it")
	check(main.overlay.buttons.has("buy") and main.overlay.buttons.buy.disabled, "can't buy what you can't afford")
	await press("tab:decor")
	check(w.shop.tile != "check", "moving on puts it back")
	await press("tab:shop")
	main.game.cash = 60000
	var spent := 0
	for b in ["floor:walnut", "tile:check", "counter:teal", "chairs:red", "rug:red", "wall:teal_d"]:
		await press(b)
		await press("buy")
		spent += Looks.STYLE_COST[b.get_slice(":", 0)]
	check(main.game.shop.floor == "walnut" and main.game.shop.wall == "teal_d" and main.game.cash == 60000 - spent, "buying the shop's colors")
	await press("floor:oak")
	await press("floor:walnut")
	check(main.game.shop.floor == "walnut" and main.game.cash == 60000 - spent, "what's yours stays yours")
	await shot("2_shop")
	await press("tab:decor")
	for id in Looks.SPOTS:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = true
		e.position = (Looks.SPOTS[id] - Vector2(0, 15)) * World.ZOOM + Vector2(0, World.TOP)
		main.overlay._gui_input(e)
		check(main.overlay.spot == id and e.position.x < Customize.SIDE_X, "clicking picks the %s spot" % id)
	main.game.cash = 60000
	main.overlay.spot = "window"
	await press("item:cat")
	check(w.shop.decor.get("window", "") == "cat" and not main.game.shop.decor.has("window"), "trying the cat")
	await press("buy")
	check(main.game.shop.decor.get("window", "") == "cat" and main.game.cash == 40000, "buying the cat puts it out")
	main.overlay.spot = "door_left"
	await press("item:cat")
	check(main.game.shop.decor.get("door_left", "") == "cat" and main.game.cash == 40000, "bought once, used anywhere")
	await press("item:")
	check(not main.game.shop.decor.has("door_left"), "and taken away again")
	await press("item:fish")
	await shot("3_decorate")
	await press("done")
	check(not main.game.shop.decor.has("door_left") and not w.shop.decor.has("door_left") and main.game.cash == 40000, "leaving without buying costs nothing")
	check(main.screen == "upgrades", "between days, Done goes back")
	# --- hiring and buying from the screen between days
	main.game.cash = 400000
	main._show_upgrades()
	await frames(2)
	for x in [["tab:staff", "finisher"], ["tab:machines", "camera"], ["tab:equipment", "comfy_shoes"]]:
		main.shop_buttons[x[0]].pressed.emit()
		await frames(2)
		main.shop_buttons[x[1]].pressed.emit()
		await frames(2)
	check(main.game.staff == {"finisher": 3} and main.game.machines == ["camera"] and main.game.owned == ["comfy_shoes"], "hire, buy a machine, buy equipment")
	check(w.has_station("photo") and Game.load_saved().staff == {"finisher": 3}, "the camera's in the shop, and it saves")
	main._start_day()
	main._clear_overlay()
	main.screen = "play"
	for k in ["quick_copies", "ship", "passport_photos"]:
		main.sim.spawn_customer(k, {"timing": "wait"} if Sim.is_print_kind(k) else {})
	var c: Dictionary = main.sim.spawn_customer("large_job", {"timing": "wait"})
	c.state = "waiting"
	main.speed_i = 0
	for i in 140:
		w._process(0.03)
	check(w.svis.has("finisher"), "whoever you hired is in the shop")
	await shot("4_open")
	# --- and it all saves
	main.game.save()
	var back := Game.load_saved()
	check(back.look == Looks.fill_look(main.game.look) and back.shop == main.game.shop and back.decor_owned == main.game.decor_owned, "looks save")
	var old: Dictionary = main.game.to_dict()
	for k in ["look", "shop", "decor_owned"]:
		old.erase(k)
	var older := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(old))))
	check(older.look == Looks.default_look() and older.shop.decor == Looks.default_shop().decor, "a save from before this still loads")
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
