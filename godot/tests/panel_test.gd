extends SceneTree
## Plays mini-games through the real station panel, frame by frame, and checks that finishing one moves the job
## on (instead of the panel rebuilding it from scratch). Run: godot --headless --script res://tests/panel_test.gd
## (Run it with --path . instead of --headless to also check real mouse drags through the pixel viewport.)

var main: Node
var failed := 0
var passed := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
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


## Waits (in real frames) for the step to move on from `type`. Returns whether it did.
func moved_on(s: Sim, type: String) -> bool:
	for i in 600:
		await process_frame
		if s.task != null:
			s.tick(1.0)
		if s.current_step().get("type", "") != type:
			return true
	return false


func _run() -> void:
	await frames(2)
	main._new_game()
	main._clear_overlay()
	main.screen = "play"
	var s: Sim = main.sim
	s.director.enabled = false
	s.spawn_customer("passport_photos")
	s.next_please()
	s.start_task({"type": "talk"})
	s.tick(1.1)
	s.start_task({"type": "respond", "choice": "take"})
	s.tick(2)
	check(s.current_step().get("type", "") == "take_photo", "passport: on to the photo")
	# Take the photo and keep it, through the panel.
	main.open_panel("photo")
	await frames(3)
	var g: MiniGame = main.panel.game
	check(g is Shutter, "the photo corner shows the shutter")
	g.shot = null
	g.t = 0.5
	g.on_press(Vector2.ZERO)
	await frames(3)
	check(main.panel.game == g, "the panel keeps the same game after a shot")
	g.on_press(g.keep_btn.get_center())
	check(await moved_on(s, "take_photo"), "keeping the photo moves on (no endless retakes)")
	# Each kind of game, through the panel: finish it and the job moves on.
	for step_type in ["cut_photos"]:
		main.open_panel(s.current_step().station)
		await frames(3)
		var g2: MiniGame = main.panel.game
		check(g2 != null, "%s has a game" % step_type)
		if g2 != null:
			g2.complete(1.0)
			# Walk away the moment it says "Done": it's done, with nothing left to wait for.
			main.close_panel()
			check(s.task == null and s.current_step().get("type", "") != step_type, "%s is done as soon as it says so" % step_type)
	# Checkout runs by itself: step up to the counter and touch nothing.
	check(s.current_step().get("type", "") == "ring_up", "next is checkout")
	var before: int = s.revenue
	main.speed_i = 0
	main.close_panel()
	main.open_panel("counter")
	check(s.task != null and s.task.type == "ring_up", "checkout starts by itself")
	await frames(2)
	check(main.panel.game == null, "checkout has nothing to do by hand")
	var started := Time.get_ticks_msec()
	while s.workflow != null and Time.get_ticks_msec() - started < 10000:
		await process_frame
	var took := (Time.get_ticks_msec() - started) / 1000.0
	check(took > 0.5 and took < 4.0, "checkout takes a couple of seconds at 1x (%.1f)" % took)
	print("checkout took %.1f s at 1x" % took)
	check(s.revenue > before, "and they paid")
	check(not main.panel.visible, "the panel closes when nobody's next")
	check(s.workflow == null, "passport customer done")
	# A chore from a station's own button: clear a jam.
	s.printer.status = "jammed"
	main.close_panel()
	main.open_panel("printer")
	await frames(2)
	main.panel._start_or_play({"type": "clear_jam"})
	await frames(3)
	var g3: MiniGame = main.panel.game
	check(g3 is DragSeq, "clearing a jam from the printer's button plays the game")
	if g3 != null and DisplayServer.get_name() != "headless":
		# Real mouse events, through the half-resolution viewport: drag the first sheet to the bin. (Only in a
		# window: the headless display is 64x64, so screen positions don't map.)
		var box: Control = g3.get_viewport().get_parent()
		var it: Dictionary = g3.items[0]
		var from: Vector2 = box.global_position + it.pos
		var to: Vector2 = box.global_position + it.to.get_center()
		_mouse(from, true)
		await frames(2)
		for k in 6:
			_motion(from.lerp(to, (k + 1) / 6.0))
			await frames(1)
		_mouse(to, false)
		await frames(3)
		check(g3.current == 1, "a real mouse drag moves a sheet (through the pixel viewport)")
	if g3 != null:
		g3.complete(1.0)
		for i in 200:
			await process_frame
			if s.task != null:
				s.tick(10.0)
			if s.printer.status != "jammed":
				break
	check(s.printer.status != "jammed", "the jam gets cleared")
	# --- whatever they say back to you, the counter menu says it (a refusal once changed nothing you could see)
	main.close_panel()
	s.time = 10.0
	for refuses in [true, false]:
		var sc := s.spawn_customer("quick_copies", {"timing": "wait", "spec": {"item": "handout", "copies": 10, "originals": 1, "media": "letter", "color": "bw", "duplex": false, "finishing": "none"}})
		s.be(sc, {"manner": "plain", "traits": {"hands_off": 0.95} if refuses else {}})
		s.next_please()
		s.start_task({"type": "talk"})
		main.open_panel("counter")
		await frames(3)
		var send := button("Self-serve")
		check(send != null and not send.disabled, "self-serve is offered")
		if send == null:
			continue
		send.pressed.emit()
		await frames(4)
		check(shows(sc.said) and shows("won't use the copier" if refuses else "using the copier"), "the menu shows what they said (%s)" % sc.said)
		if refuses:
			check(button("Self-serve") != null and button("Self-serve").disabled and shows("They said no"), "and doesn't offer it again")
			check(button("Take it") != null, "the job's still there to take")
			s.start_task({"type": "respond", "choice": "turn_away"})
			await frames(3)
			check(shows(sc.said) and shows("They left."), "turning them away shows it too")
		else:
			check(sc.state == "self_serve", "and they go do it")
		main.close_panel()
		await frames(2)
		check(main.panel.reply.is_empty(), "it's gone once you move on")
	# --- someone's in your spot: you see who, you wait or do something else, and then it's yours
	main.close_panel()
	main.game.staff = {"cashier": 2}
	main._start_day()
	main._clear_overlay()
	main.screen = "play"
	s = main.sim
	s.director.enabled = false
	main.set_process(false)
	var them: Dictionary = s.staff[0]
	s.packages.append({"id": 900, "customer_id": -1, "kind": "shred", "status": "paid", "to": "Ann", "from": "Ann", "paid": true, "weight": 4})
	them.workflow = {"kind": "chore", "type": "clear_jam", "customer_id": -1, "done": [], "started_at": 0.0}
	them.task = {"type": "shred", "station": "shredder", "elapsed": 2.0, "duration": 8.0, "doing": "shredding"}
	main.open_panel("shredder")
	main.panel._rebuild()
	check(main.panel.theirs != null and s._no_spot({"type": "shred", "package_id": 900}) == "Jules is on the shredder.", "the panel says who's in your spot")
	them.task = null
	them.workflow = null
	check(main.panel._signature(s) != main.panel.sig, "and it's yours when they're done")
	main.panel._rebuild()
	check(main.panel.theirs == null, "so the job comes up")
	main.set_process(true)
	print("\npanel: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## A button in the open panel that starts with these words, or null.
func button(words: String) -> Button:
	for b in main.panel.find_children("*", "Button", true, false):
		if b.text.begins_with(words) and not b.is_queued_for_deletion():
			return b
	return null


func shows(words: String) -> bool:
	for kind in ["Label", "Button"]:
		for l in main.panel.find_children("*", kind, true, false):
			if words in l.text and not l.is_queued_for_deletion():
				return true
	return false


func _mouse(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e)


func _motion(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)
