extends SceneTree
## Pictures of people talking: what they say, what you can say back, and what they think of it.
## Run in a window: godot --path . --script res://tests/shots_talk.gd

const DIR := "res://../playtest/godot-v13/"
var main: Node


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()


func shoot(name: String) -> void:
	for i in 12:
		await process_frame
	RenderingServer.force_draw()
	root.get_texture().get_image().save_png(ProjectSettings.globalize_path(DIR + name + ".png"))


func _run() -> void:
	main._new_game()
	main.game.day = 9
	main.game.base_seed = 4242
	main.game.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
	main.game.faces = [{"name": "Olga P.", "look": Looks.someone(["olga"]), "nature": {"manner": "cheerful", "traits": {"chatty": 0.9, "cheap": 0.4}}, "story": "event", "again": "The bake sale went great. A goose took over the stage.", "work": "", "day": 3}]
	main._start_day()
	main._clear_overlay()
	main.screen = "play"
	var s: Sim = main.sim
	s.director.enabled = false
	s.customers.clear()
	var n := 0
	for kind in ["poster", "ship", "large_job", "quick_copies"]:
		var c := s.spawn_customer(kind, {"timing": "wait"} if Sim.is_print_kind(kind) else {})
		s.start_task({"type": "next_please"})
		main.open_dialogue()
		n += 1
		await shoot("%d_a_hello" % n)
		main.say_back(c.story.likes if n != 2 else Talk.REPLIES[(Talk.REPLIES.find(c.story.likes) + 1) % 3])
		await shoot("%d_b_answer" % n)
		while not main.dialogue.is_empty():
			main.advance_dialogue()
		s.tick(1.0)
		await shoot("%d_c_counter" % n)
		main.act({"type": "respond", "choice": "take", "customer_id": c.id})
		s.tick(3.0)
		if n == 1:
			main.open_panel("computer")
			await shoot("1_d_order")
		main.close_panel()
		s.workflow = null
		s.set_aside = null
		s.task = null
		c.state = "waiting"
	quit()
