extends SceneTree
## What makes days different and the game worth finishing: special days, word of mouth, regulars, streaks, the day's
## stars, buying the shop, the sticker and booklet jobs, and the menus around them.
## Run: godot --headless --script res://tests/extras_test.gd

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


func _all_machines() -> Array:
	return Cfg.MACHINE_SHOP.map(func(m): return m.id)


func _run() -> void:
	_special_days()
	_word()
	_regulars()
	_streak()
	_stars()
	_buyout()
	_new_jobs()
	_games()
	await _screens()
	Game.clear_save()
	print("\nextras: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _special_days() -> void:
	var seen := {}
	var repeats := 0
	var early := 0
	var without := 0
	for n in 40:
		var g := Game.create(900 + n * 13)
		var last := ""
		for d in range(1, 26):
			g.day = d
			if n % 2:
				g.machines = _all_machines()
			g.special = g._pick_special()
			if g.special != "":
				seen[g.special] = seen.get(g.special, 0) + 1
				repeats += 1 if g.special == last else 0
				var sp := Cfg.entry(Cfg.SPECIALS, g.special)
				early += 1 if d < sp["from"] else 0
				without += 1 if sp.has("for_job") and not g.can_make(sp.for_job) else 0
			last = g.special
	check(seen.size() == Cfg.SPECIALS.size(), "every kind of day comes up (%s)" % seen)
	check(repeats == 0 and early == 0 and without == 0, "never twice running, too early, or for a machine you don't have (%d, %d, %d)" % [repeats, early, without])
	var g := Game.create(3)
	g.day = 12
	g.machines = _all_machines()
	g.special = "travel"
	var s := g.start_day()
	Bot.new("smart").play_day(s)
	check(s.stats.passports + s.customers.filter(func(c): return c.kind == "passport_photos").size() >= 4, "travel season brings passport photos")
	g.special = "rain"
	check(g.start_day().plan.customers < Cfg.day_plan(12).customers and g.start_day().plan.patience > Cfg.day_plan(12).patience, "rain: fewer people, more patient")
	check(Cfg.day_plan(12).customers == 14, "a special day doesn't change the plan for good")
	for sp in Cfg.SPECIALS:
		check(Art.icon(sp.icon) != null, "%s has a picture" % sp.name)
		for k in sp.get("mix", {}):
			check(Cfg.MIX.has(k), "%s: %s is a kind of job" % [sp.name, k])
	var g2 := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(g.to_dict()))))
	check(g2.special == "rain", "the forecast is saved")


func _word() -> void:
	var g := Game.create(4)
	g.day = 10
	check(g.word_of_mouth().is_empty(), "no word of mouth without reviews")
	var plain: int = g.start_day().plan.customers
	for stars in [5, 1]:
		g.reviews = []
		for i in 6:
			g.reviews.append({"name": "A", "stars": stars, "text": "x", "day": 1, "at": 1.0, "seen": true})
		var now: int = g.start_day().plan.customers
		check(now > plain if stars == 5 else now < plain, "%d-star reviews change how many come (%d, usually %d)" % [stars, now, plain])


func _regulars() -> void:
	var people: Array = Lines.data("regulars").people
	for r in people:
		check(r.story.size() == Cfg.REGULARS.hearts and not r.after.is_empty(), "%s has a line for every visit" % r.name)
		check(r.gift == "" or not Looks.item(r.gift).is_empty(), "%s's present exists" % r.name)
		check(r["from"] > Cfg.STARTS.get(r.kind, 1), "%s comes after their kind of job has started" % r.name)
		check(Looks.fill_look(r.look) == r.look, "%s looks the way they should" % r.name)
	# a whole friendship
	var g := Game.create(21)
	g.day = 4
	g.decor_owned = ["plant"]
	for visit in 7:
		var s := Sim.create(50 + visit, {"day": 4, "regulars": [{"id": "hank", "hearts": g.regulars.get("hank", {}).get("hearts", 0)}]})
		s.director.enabled = false
		var c := s._regular_arrives(s.regulars[0])
		var lines := s.request_lines(c)
		var r := Sim.regular("hank")
		check(lines[0] == r.story[visit] if visit < 5 else lines[0] in r.after, "visit %d has its own news" % (visit + 1))
		var had := s.revenue
		s.leave(c, "served")
		check(s.regular_visits == [{"id": "hank", "good": true}], "a good visit counts")
		if visit >= 5:
			check(s.revenue == had + Cfg.REGULARS.friend_tip, "friends always tip")
		var gifts := g._regulars_went(s.regular_visits)
		check(gifts.size() == (1 if visit == 4 else 0), "a present at the last heart, once (visit %d)" % (visit + 1))
	check("big_plant" in g.decor_owned, "and it's yours")
	var bad := Sim.create(60, {"day": 4, "regulars": [{"id": "hank", "hearts": 2}]})
	bad.director.enabled = false
	bad.leave(bad._regular_arrives(bad.regulars[0]), "left")
	g.regulars = {"hank": {"hearts": 2, "seen": 1}}
	g._regulars_went(bad.regular_visits)
	check(g.regulars.hank.hearts == 2, "a bad visit doesn't earn a heart, or cost one")
	check(g.regulars_today().all(func(x): return x.id != "hank"), "nobody comes two days running")
	# over a run, most of them turn up
	var run := Game.create(77)
	for d in 20:
		run.machines = _all_machines()
		run.write_ups = 0
		var s := run.start_day()
		Bot.new("smart").play_day(s)
		run.end_day(s)
	check(run.regulars.size() >= 6, "in 20 days you meet most of them (%s)" % [run.regulars])


func _streak() -> void:
	var s := Sim.create(5, {"day": 5, "streak": 4})
	s.director.enabled = false
	var c := s.spawn_customer("passport_photos")
	s.be(c, Person.plain())
	s._judge(c, 1.0, 2000)
	check(s.streak == 5 and s.stats.tips == 420, "a streak makes the tip bigger (%d)" % s.stats.tips)
	s._judge(c, 0.7, 2000)
	check(s.streak == 5, "good work keeps it")
	s._judge(c, 0.1, 2000)
	check(s.streak == 0, "sloppy work ends it")


func _stars() -> void:
	var s := Sim.create(5, {"day": 1})
	check(s.day_stars().filter(func(x): return x[0]).is_empty(), "doing nothing earns no stars")
	s.revenue = s.plan.goal
	s.stats.served = 4
	s.stats.judged = 2
	s.stats.great_jobs = 1
	check(s.day_stars().all(func(x): return x[0]), "a good day earns three")


func _buyout() -> void:
	var g := Game.create(9)
	g.day = 20
	g.write_ups = 2
	g.heat = 50
	check(g.buy_shop() != "", "not without the money")
	g.cash = Cfg.BUYOUT + 500
	check(g.buy_shop() == "" and g.cash == 500 and g.independent and g.write_ups == 0, "you can buy the shop")
	check(g.buy_shop() != "", "once")
	for d in 3:
		var s := g.start_day()
		Bot.new("ignore").play_day(s)
		check(s.manager.heat == 0, "corporate doesn't care anymore")
		var r := g.end_day(s)
		check(r.outcome == "none" and not g.fired, "no more strikes")
	check(g.morning.all(func(m): return not m.kind in ["write_up", "warning", "reward"]), "and no more mail from them")
	check(Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(g.to_dict())))).independent, "it stays yours")


## The two newest jobs, start to finish.
func _new_jobs() -> void:
	for kind in ["stickers", "booklets"]:
		var done := false
		for n in 10:  # (some people change their mind)
			var s := Sim.create(40 + n, {"day": 18})
			s.director.enabled = false
			var c := s.spawn_customer(kind, {"timing": "wait"})
			s.be(c, Person.plain())
			var b := Bot.new("smart")
			for i in 160:
				b.act(s)
				s.tick(0.5)
			if s.stats.served == 1 and s.revenue > 0:
				done = true
				check(Orders.price_cents(c.spec) >= 1000, "%s are worth doing (%s)" % [kind, Lines.money(Orders.price_cents(c.spec))])
				break
		check(done, "%s get made and paid for" % kind)


func _game(g: MiniGame) -> MiniGame:
	root.add_child(g)
	g.set_process(false)
	return g


func _games() -> void:
	for lifts in [0, 3]:
		var p: Peel = _game(Peel.new({"seed": 2}))
		p.on_press(Peel.SHEET.position)
		var stop := 0
		var y := Peel.SHEET.position.y
		while y <= Peel.SHEET.end.y + 20 and not p.is_over():
			p.on_drag(Vector2(Peel.SHEET.end.x, y), Vector2(Peel.SHEET.size.x, 0))
			if stop < lifts:
				p.on_release(Vector2.ZERO)
				stop += 1
			y += 30.0
		check(p.is_over(), "rubbing it all over peels it")
		check(absf(p.final.quality - (1.0 - lifts * Cfg.MINIGAMES.peel.per_lift)) < 0.01, "in one go is perfect, letting go costs a little (%.2f)" % p.final.get("quality", -1))
		p.free()
	for pace in ["easy", "wild"]:
		var w: WindCoil = _game(WindCoil.new({"books": 2}))
		var turns := 1.8 if pace == "easy" else 5.5
		w.on_press(WindCoil.HUB + Vector2(60, 0))
		var a := 0.0
		for i in 4000:
			if w.is_over():
				break
			a += turns * TAU / 60.0
			w.on_drag(WindCoil.HUB + Vector2.from_angle(a) * 60.0, Vector2.ZERO)
			w.tick(1.0 / 60.0)
		check(w.is_over(), "the coil goes on (%s)" % pace)
		check(w.final.quality >= 0.9 if pace == "easy" else w.final.quality < 0.8, "%s winding comes out %.2f" % [pace, w.final.get("quality", -1)])
		w.free()
	for backwards in [false, true]:
		var w: WindCoil = _game(WindCoil.new({"books": 1}))
		w.on_press(WindCoil.HUB + Vector2(60, 0))
		for i in 30:
			w.on_drag(WindCoil.HUB + Vector2.from_angle(i * (-0.15 if backwards else 0.15)) * 60.0, Vector2.ZERO)
			w.tick(1.0 / 60.0)
		check(w.wound > 0.05, "either way round works")
		w.free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _screens() -> void:
	await _frames(2)
	for name in ["click", "step", "door", "paid", "tip", "perfect", "good", "bad", "staple", "thunk", "page", "cut", "peel", "steam", "shred", "camera", "whack", "warn", "truck", "mail", "level", "star", "heart", "strike", "closing", "win", "music_day", "music_title"]:
		check(ResourceLoader.exists("res://sounds/%s.wav" % name), "there's a sound for %s" % name)
	main._new_game()
	check(main.cards.buttons.has("open"), "a day starts with its card")
	main.cards.buttons.open.pressed.emit()
	await _frames(2)
	check(main.screen == "play" and "door" in Sfx.heard, "and opens with a bell")
	# the pause menu
	for open in [true, false]:
		for down in [true, false]:
			var esc := InputEventKey.new()
			esc.keycode = KEY_ESCAPE
			esc.pressed = down
			root.push_input(esc)
		await _frames(2)
		check((main.pause_overlay != null) == open and paused == open, "Esc %s the menu" % ("opens" if open else "closes"))
	main.pause_menu()
	check(paused and main.pause_overlay != null, "the menu stops everything")
	var was: float = main.sim.time
	await _frames(5)
	check(main.sim.time == was, "even the clock")
	var loud := Settings.music
	main.cards.buttons["music-"].pressed.emit()
	check(Settings.music == loud - 1, "the volume buttons work")
	main.cards.buttons["music+"].pressed.emit()
	main.cards.buttons.resume.pressed.emit()
	await _frames(2)
	check(not paused and main.pause_overlay == null, "and it goes on")
	main.pause_menu()
	main.cards.buttons.title.pressed.emit()
	await _frames(2)
	check(not paused and main.screen == "title", "you can quit in the middle of a day")
	# a busy report, with everything on it
	main._new_game()
	main.game.day = 9
	main.game.machines = _all_machines()
	main.game.regulars = {"hank": {"hearts": 4, "seen": 1}}
	main._start_day()
	main.sim.regular_visits = [{"id": "hank", "good": true}]
	Bot.new("smart").play_day(main.sim)
	main.sim.over = true
	main._end_day()
	await _frames(3)
	check(main.screen == "report" and main.cards.buttons.has("next"), "the report builds")
	for tab in main.SHOP_TABS:
		main.shop_tab = tab[0]
		main._show_upgrades()
	check(main.shop_buttons.buyout.disabled, "you can't buy the shop yet")
	main.game.cash = Cfg.BUYOUT
	main._show_upgrades()
	main.shop_buttons.buyout.pressed.emit()
	await _frames(3)
	check(main.screen == "won" and main.game.independent, "buying the shop is the ending")
	main.cards.buttons.on.pressed.emit()
	check(main.screen == "upgrades", "and you can keep going")
