extends SceneTree
## Uses the shop computer through its real buttons: the order form's tiles, email, the web page, the resets.
## Run: godot --headless --script res://tests/computer_test.gd   (in a window, with --path ., it also clicks for real)

var main: Node
var s: Sim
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


func press(name: String) -> void:
	var pc: Computer = main.panel.computer
	if pc == null or not pc.buttons.has(name):
		check(false, "there's a button called %s (have %s)" % [name, pc.buttons.keys() if pc != null else []])
		return
	pc.buttons[name].pressed.emit()
	await frames(3)


func finish_task() -> void:
	for i in 60:
		if s.task == null:
			break
		s.tick(1.0)
		await process_frame
	await frames(3)


func _right_edge(c: Control) -> float:
	var edge := c.get_global_rect().end.x
	for k in c.get_children():
		if k is Control and k.visible:
			edge = maxf(edge, _right_edge(k))
	return edge


func _run() -> void:
	await frames(2)
	main._new_game()
	main._clear_overlay()
	main.screen = "play"
	s = main.sim
	s.director.enabled = false
	s.machines_owned = ["heat_press", "wide_printer"]
	# --- the form fits its window, whatever they ask for and with every machine
	s.machines_owned = Cfg.MACHINE_SHOP.map(func(m): return m.id)
	for kind in Cfg.PRINT_KINDS:
		for n in 6:
			var who: Dictionary = s.spawn_customer(kind, {"timing": "wait"})
			s.be(who, Person.plain())
			s.next_please()
			s.start_task({"type": "talk"})
			s.tick(1.1)
			s.start_task({"type": "respond", "choice": "take"})
			s.tick(4)
			if s.current_step().get("type", "") != "enter_order":
				s.close_at = 150
				continue
			main.open_panel("computer")
			await frames(2)
			for stage in ["empty", "paper"]:
				if stage == "paper":
					await press("media:" + s.job(who.job_id).asked.media)
				var wide := _right_edge(main.panel.computer)
				check(wide <= main.panel.computer.get_global_rect().end.x + 1.0, "%s, %s: the form fits (%d past %d)" % [kind, stage, wide, main.panel.computer.get_global_rect().end.x])
			main.close_panel()
			main._new_game()
			main._clear_overlay()
			main.screen = "play"
			s = main.sim
			s.director.enabled = false
			s.machines_owned = Cfg.MACHINE_SHOP.map(func(m): return m.id)
	main._new_game()
	main._clear_overlay()
	main.screen = "play"
	s = main.sim
	s.director.enabled = false
	s.machines_owned = ["heat_press", "wide_printer"]
	# --- a counter order, on the tiles
	var c: Dictionary = {}
	for i in 20:  # (until one doesn't balk or need another day)
		c = s.spawn_customer("tshirt", {"timing": "wait"})
		s.next_please()
		s.start_task({"type": "talk"})
		s.tick(1.1)
		s.start_task({"type": "respond", "choice": "take"})
		s.tick(4)
		if s.current_step().get("type", "") == "enter_order":
			break
	var j: Dictionary = s.job(c.job_id)
	main.open_panel("computer")
	await frames(3)
	check(main.panel.pc.app == "orders", "mid-order, the computer opens on Orders")
	check(main.panel.computer.buttons.enter.disabled and Computer.missing(main.panel.pc.draft).size() == 5, "nothing's picked to start with")
	await press("media:transfer")
	check(main.panel.pc.draft.finishing == "press", "picking T-shirt picks the heat press too")
	check(not main.panel.computer.buttons.has("duplex:true"), "and doesn't ask about sides")
	await press("color:" + c.spec.color)
	var field: LineEdit = main.panel.computer.buttons.copies
	field.text = str(c.spec.copies)
	field.text_changed.emit(field.text)
	var same: Computer = main.panel.computer
	s.place_web_order()
	await frames(4)
	check(main.panel.computer == same and main.panel.pc.draft.copies == c.spec.copies, "an email arriving doesn't reset the form")
	main.close_panel()
	await frames(2)
	main.open_panel("computer")
	await frames(3)
	check(main.panel.pc.draft.media == "transfer" and main.panel.pc.draft.copies == c.spec.copies, "walking away keeps the form")
	check(not main.panel.computer.buttons.enter.disabled, "everything picked: it can be entered")
	await press("enter")
	check(s.task == null and s.current_step().get("type", "") == "send_job", "Enter enters it, with no wait after")
	await finish_task()
	check(Orders.wrong_fields(j.asked, j.spec).is_empty(), "the tiles entered what they asked for (%s)" % [Orders.wrong_fields(j.asked, j.spec)])
	await press("send")
	await finish_task()
	check(j.status in ["queued", "printing", "printed"], "and it goes to the printer")
	# --- the copies buttons
	# --- a web order, from Email
	await press("x")
	check(main.panel.pc.app == "", "x closes the window")
	await press("app:email")
	var mail: Dictionary = s.msg(main.panel.pc.mail)
	check(mail.kind == "web_order", "Email opens on the web order")
	await press("take")
	await finish_task()
	check(main.panel.pc.app == "orders", "taking it opens the order form")
	var w: Dictionary = s.job(mail.job_id)
	await press("enter")
	await finish_task()
	check(Orders.wrong_fields(w.asked, w.spec).is_empty(), "the web order was filled in already")
	await press("send")
	await finish_task()
	check(s.workflow == null, "web order sent")
	# --- a paper order: the plus buttons, and changing your mind about the paper
	for i in 20:
		c = s.spawn_customer("large_job", {"timing": "wait"})
		s.next_please()
		s.start_task({"type": "talk"})
		s.tick(1.1)
		s.start_task({"type": "respond", "choice": "take"})
		s.tick(4)
		if s.current_step().get("type", "") == "enter_order":
			break
	await frames(3)
	await press("media:banner")
	await press("media:" + c.spec.media)
	check(main.panel.pc.draft.duplex == null and main.panel.pc.draft.finishing == null, "changing off a banner asks for sides and finishing again")
	for k in c.spec.copies / 10:
		await press("copies:+10")
	for k in c.spec.copies % 10:
		await press("copies:+1")
	check(main.panel.pc.draft.copies == c.spec.copies, "the plus buttons add up (%s)" % main.panel.pc.draft.copies)
	await press("color:" + c.spec.color)
	check(main.panel.computer.buttons.enter.text == "Still to pick: sides, finishing", "the button says what's left (%s)" % main.panel.computer.buttons.enter.text)
	await press("duplex:%s" % c.spec.duplex)
	await press("finishing:" + c.spec.finishing)
	await press("enter")
	await finish_task()
	var pj: Dictionary = s.job(c.job_id)
	check(Orders.wrong_fields(pj.asked, pj.spec).is_empty(), "the paper order went in right")
	await press("send")
	await finish_task()
	# --- resets, in Devices
	s.card_reader = "down"
	await press("app:devices")
	await press("fix_reader")
	check(main.panel.game is HoldRelease, "resetting the reader is hands-on")
	main.panel.game.complete(1.0)
	for i in 400:
		await process_frame
		if s.task != null or s.card_reader != "down":
			break
	await finish_task()
	check(s.card_reader != "down", "and it restarts")
	# --- the panel shrinks back for the next station
	main.close_panel()
	await frames(1)
	main.open_panel("counter")
	check(main.panel.size.x < 700, "other panels go back to their own size (%d wide)" % main.panel.size.x)
	main.open_panel("computer")
	await frames(3)
	# --- the web page
	await press("app:web")
	s.reviews.append({"name": "Dana R.", "stars": 5, "text": "Great.", "day": 1, "at": 0, "seen": false})
	await frames(4)
	check(s.reviews[-1].seen, "the review page shows new reviews")
	s.wifi.down = true
	s.wifi.back_at = s.time + 1000
	await frames(4)
	check(main.panel.computer != null, "no internet, no crash")
	if DisplayServer.get_name() != "headless":
		s.wifi.down = false
		await frames(3)
		var b: Button = main.panel.computer.buttons["app:email"]
		var at := b.get_global_rect().get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			e.global_position = at
			root.push_input(e)
			await frames(2)
		await frames(2)
		check(main.panel.pc.app == "email", "a real click opens an app")
	print("\ncomputer: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
