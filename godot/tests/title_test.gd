extends SceneTree
## Presses the title screen's menu, with and without a saved shop. (Tests have their own save file: Game.save_path().)
## Run: godot --headless --script res://tests/title_test.gd
## In a window it also saves screenshots: godot --path . --script res://tests/title_test.gd -- /folder/

var main: Node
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
		await frames(2)
		RenderingServer.force_draw()
		root.get_texture().get_image().save_png(shots.path_join(name + ".png"))


func title() -> Title:
	return main.overlay as Title


func press(name: String) -> void:
	if title() == null or not title().buttons.has(name):
		check(false, "there's a %s button" % name)
		return
	title().buttons[name].pressed.emit()
	await frames(2)


func _run() -> void:
	check(Game.save_path() != "user://save.json", "tests can't touch the player's save")
	Game.clear_save()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	check(title() != null and not title().buttons.has("continue"), "no save: no Continue")
	check(title().size.x >= 1280 and title().size.y >= 720, "it fills the window (%s)" % title().size)
	title().t = 0.55
	await shot("1_logo_printing")
	title().t = 3.0
	title().truck_x = 330.0
	await frames(3)
	check(title().truck_x > 330.0, "the truck drives by")
	check(title().papers.filter(func(p): return p.x > 0 and p.x < 1280).size() >= 3, "paper's blowing about")
	await shot("2_first_time")
	await press("how")
	await shot("3_how_to_play")
	await press("back")
	check(title().buttons.has("new"), "Back goes back to the menu")
	await press("new")
	check(main.screen == "customize" and main.game.day == 1, "New shop starts with making it yours")
	main.overlay.buttons.done.pressed.emit()
	await frames(2)
	check(main.screen == "day_start", "and Done opens day 1")
	# With a shop to go back to.
	var g := Game.create(5)
	g.day = 6
	g.level = 3
	g.cash = 48250
	g.reviews = [{"name": "Dana R.", "stars": 5, "text": "Great.", "day": 5, "at": 0, "seen": true}, {"name": "Tom S.", "stars": 4, "text": "Good.", "day": 5, "at": 0, "seen": true}]
	g.save()
	main._show_title()
	await frames(2)
	check(title().buttons.has("continue") and title().buttons.continue.text.contains("6"), "a save shows Continue, with its day")
	title().t = 3.0
	await frames(1)
	await shot("4_continue")
	await press("new")
	check(main.screen == "title" and title().buttons.has("yes"), "New shop asks first when you have one")
	await shot("5_start_over")
	await press("back")
	await press("continue")
	check(main.screen == "day_start" and main.game.day == 6 and main.game.cash == 48250, "Continue picks up where you left off")
	main._show_title()
	await frames(2)
	await press("new")
	await press("yes")
	check(main.game.day == 1 and Game.load_saved().day == 6, "starting over doesn't touch the save until a day's done")
	# Let the street run a while: people come, go in, and leave.
	main._show_title()
	await frames(1)
	var crowd := 0
	for i in 1200:
		title()._process(0.1)
		crowd = maxi(crowd, title().people.size())
	check(crowd > 0 and crowd <= 12, "the street stays lively, not packed (%d at most)" % crowd)
	Game.clear_save()
	print("\ntitle: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
