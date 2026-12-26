extends SceneTree
## Screenshots of the shop computer's screens, to ../playtest/godot-v12/. Needs a window:
##   godot --path . --script res://tests/shots_computer.gd
var main: Node
var dir := ""

func _initialize() -> void:
	dir = ProjectSettings.globalize_path("res://").path_join("../playtest/godot-v12")
	DirAccess.make_dir_recursive_absolute(dir)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()

func shot(name: String) -> void:
	for i in 6:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))

func app(name: String) -> void:
	main.panel.computer.open_app(name)

func _run() -> void:
	for i in 3:
		await process_frame
	main._new_game()
	main._clear_overlay()
	main.game.day = 6
	for d in 3:  # a few days of reviews
		var rs: Sim = Sim.create(500 + d, {"day": 3 + d})
		Bot.new("smart" if d != 1 else "turn_away").play_day(rs)
		main.game.reviews.append_array(rs.reviews)
	main._start_day()
	main._clear_overlay()
	main.screen = "play"
	main.paused = true
	var s: Sim = main.sim
	s.director.enabled = false
	s.place_web_order()
	s.post_message("note", "Corporate", "New initiative", "Starting today we are a customer-first organization. Nothing else is changing.")
	main.open_panel("computer")
	await shot("01_desktop")
	app("email")
	await shot("02_email")
	app("web")
	await shot("03_web")
	s.card_reader = "down"
	s.wifi.down = true
	app("devices")
	await shot("04_devices")
	s.wifi.down = false
	s.card_reader = "ok"
	take(s, "tshirt")
	await process_frame
	await process_frame
	main.panel.computer.buttons["media:transfer"].pressed.emit()
	await shot("05_tshirt_order")
	for t in ["enter_order", "send_job"]:
		s.start_task(s._req_for(s.current_step()))
		s.tick(4)
	take(s, "large_job")
	await shot("05_order_form")
	main.panel.computer.buttons["media:" + s.job(s.workflow.job_id).asked.media].pressed.emit()
	await process_frame
	await process_frame
	main.panel.computer.buttons["copies:+10"].pressed.emit()
	main.panel.computer.buttons["color:" + s.job(s.workflow.job_id).asked.color].button_pressed = true
	main.panel.computer._set_field("color", s.job(s.workflow.job_id).asked.color)
	await shot("05_order_form_half")
	main.panel.pc.draft.merge(s.job(s.workflow.job_id).asked, true)
	main.panel._rebuild()
	main.panel.computer.buttons["enter"].pressed.emit()
	s.tick(5)
	await shot("06_send")
	main.panel.computer.buttons["send"].pressed.emit()
	s.tick(3)
	await shot("07_orders")
	s.spawn_customer("ship")
	s.next_please()
	s.start_task({"type": "talk"})
	s.tick(1.1)
	s.start_task({"type": "respond", "choice": "take"})
	for i in 40:
		s.tick(1)
		if s.current_step().get("type", "") == "label":
			break
		if s.task == null:
			s.start_task(s._req_for(s.current_step()))
	main.close_panel()
	await process_frame
	main.open_panel("counter")
	await shot("08_label")
	main.close_panel()
	s.workflow = null  # (a customer who won't use the copier)
	for other in s.customers:
		if other.state == "talking":
			other.state = "gone"
	var no := s.spawn_customer("quick_copies", {"timing": "wait", "spec": {"item": "handout", "copies": 10, "originals": 1, "media": "letter", "color": "bw", "duplex": false, "finishing": "none"}})
	s.be(no, {"manner": "dry", "traits": {"hands_off": 0.95}})
	s.next_please()
	s.start_task({"type": "talk"})
	main.open_panel("counter")
	s.start_task({"type": "respond", "choice": "self_serve"})
	main._drain_events()
	await shot("10_refused")
	main.close_panel()
	main.world.set_process(false)  # (what the mouse is over)
	main.world.player = Vector2(320, 232)
	main.world.hover = main.world.hit_at(Vector2(434, 150))
	main.world.queue_redraw()
	await shot("09_hover")
	quit()


func take(s: Sim, kind: String) -> void:
	for i in 20:
		s.spawn_customer(kind, {"timing": "wait"})
		s.next_please()
		s.start_task({"type": "talk"})
		s.tick(1.1)
		s.start_task({"type": "respond", "choice": "take"})
		s.tick(4)
		if s.current_step().get("type", "") == "enter_order":
			return
