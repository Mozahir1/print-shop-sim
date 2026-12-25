extends SceneTree
## Headless tests and a balance batch. Run from godot/:
##   godot --headless --script res://tests/run_tests.gd
##   godot --headless --script res://tests/run_tests.gd -- --batch 20     (days per style)

var failed := 0
var passed := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var batch_days := 0
	var i := args.find("--batch")
	if i >= 0 and i + 1 < args.size():
		batch_days = int(args[i + 1])
	run_tests()
	if batch_days > 0:
		run_batch(batch_days)
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name)


func run_tests() -> void:
	# rng matches the TS prototype's mulberry32: createRng(1)() === 0.6270739405881613
	check(absf(Rng.new(1).next() - 0.6270739405881613) < 1e-12, "mulberry32 matches the prototype")
	check(Rng.keyed([1, "a", 2]) == Rng.keyed([1, "a", 2]), "keyed rolls are stable")
	# prices
	var spec := {"item": "flyer", "originals": 2, "copies": 10, "color": "bw", "media": "letter", "duplex": false, "finishing": "none"}
	check(Orders.price_cents(spec) == 300, "20 B&W letter sides is $3.00")
	check(Orders.full_service(spec, false).fee == 200, "small orders get the service fee")
	check(Orders.full_service(spec, true).rush == 200, "rush is at least $2")
	check(Orders.box_for(5) == "small" and Orders.box_for(6) == "medium" and Orders.box_for(21) == "large", "box sizes")
	check(Lines.money(123456) == "$1,234.56", "money format")
	check(Lines.clock(0) == "9:00 AM" and Lines.clock(480) == "5:00 PM", "clock format")
	# a day is deterministic
	var a := _play(42, "smart")
	var b := _play(42, "smart")
	check(a.revenue == b.revenue and a.stats.served == b.stats.served, "same seed, same day")
	check(a.over, "smart bot finishes the day")
	check(a.stats.served >= 4, "smart bot serves people (%d)" % a.stats.served)
	# counter flow by hand
	var s := Sim.create(7, {})
	s.director.enabled = false
	s.listen = false
	var c := s.spawn_customer("quick_copies", {"timing": "wait", "spec": spec})
	check(s.next_please() == "", "call someone up")
	check(s.current_step().type == "talk", "first you hear them out")
	check(s.can_start({"type": "clear_jam"}) != "", "can't start a chore with someone at the counter")
	s.start_task({"type": "talk"})
	s.tick(1.1)
	check(s.current_step().type == "respond", "then answer")
	s.start_task({"type": "respond", "choice": "take"})
	s.tick(5)
	if c.state != "gone":
		check(s.current_step().type == "enter_order", "taking it leads to the order form")
		var wrong := spec.duplicate()
		wrong.copies = 11
		s.start_task({"type": "enter_order", "entry": wrong})
		s.tick(3)
		check(s.job(c.job_id).spec.copies == 11, "what you enter is what gets made")
		s.start_task({"type": "send_job"})
		s.tick(2)
		check(s.workflow == null, "sent: your hands are free")
	# ignoring someone costs heat
	var s2 := Sim.create(9, {})
	s2.director.enabled = false
	s2.listen = false
	s2.spawn_customer("ship")
	s2.next_please()
	s2.start_task({"type": "talk"})
	s2.tick(1.1)
	var before: float = s2.manager.heat
	s2.start_task({"type": "respond", "choice": "ignore"})
	s2.tick(2)
	check(s2.manager.heat > before, "ignoring adds heat")
	# great hands-on work gets a tip; sloppy work gets a sour face
	for q in [1.0, 0.1]:
		var sp := Sim.create(21, {})
		sp.director.enabled = false
		sp.listen = false
		var pc := sp.spawn_customer("passport_photos")
		pc.pays = "card"
		sp.next_please()
		var guard := 0
		while sp.workflow != null and guard < 50:
			guard += 1
			var st := sp.current_step()
			if st.is_empty():
				break
			var rq := sp._req_for(st)
			rq.choice = "take"
			rq.quality = q
			sp.start_task(rq)
			sp.tick(3)
		if q == 1.0:
			check(sp.stats.tips > 0 and sp.revenue > Cfg.PASSPORT_CENTS, "perfect passport photos earn a tip")
		else:
			check(sp.stats.sloppy_jobs == 1 and sp.stats.tips == 0, "sloppy passport photos earn a sour face")
	# shredding: pay, they leave, then it's yours to shred
	var ss := Sim.create(23, {})
	ss.director.enabled = false
	ss.listen = false
	var shc := ss.spawn_customer("shredding")
	ss.next_please()
	ss.start_task({"type": "talk"})
	ss.tick(1.1)
	ss.start_task({"type": "respond", "choice": "take"})
	ss.tick(2)
	ss.start_task(ss._req_for(ss.current_step()))
	ss.tick(3)
	check(shc.state == "gone" and ss.current_step().get("type", "") == "shred", "shredding: paid, then shred it")
	var before_shred: float = ss.time
	ss.start_task({"type": "shred", "jams": 2})
	ss.tick(30)
	check(ss.pkg(shc.package_id).status == "shredded", "shredded")
	# new print kinds route to the right machines
	check(Orders.machine_for({"media": "banner"}) == "wide" and Orders.machine_for({"media": "transfer"}) == "printer", "banners on the wide-format, transfers on the printer")
	# shipping: charge at the counter, then everything at the bench in one visit
	var sh := Sim.create(41, {})
	sh.director.enabled = false
	sh.listen = false
	var ship_c := sh.spawn_customer("ship")
	sh.next_please()
	sh.start_task({"type": "talk"})
	sh.tick(1.1)
	sh.start_task({"type": "respond", "choice": "take"})
	sh.tick(2)
	var order: Array = []
	var stations: Array = []
	var guard2 := 0
	while sh.workflow != null and guard2 < 20:
		guard2 += 1
		var st := sh.current_step()
		if st.is_empty():
			break
		order.append(st.type)
		stations.append(st.station)
		sh.start_task(sh._req_for(st))
		sh.tick(6)
	check(order == ["ring_up", "pack", "tape", "weigh", "label", "bin"], "shipping order: ring up, then pack, tape, weigh, label, bin (%s)" % [order])
	check(stations.slice(1).all(func(x): return x == "shipping"), "after ringing up, every step is at the shipping bench")
	check(ship_c.state == "gone" and sh.pkg(ship_c.package_id).status == "binned", "they leave after paying; the box ends up in the bin")
	# every order gives you everything the form asks for: what they said, or the paper settles it
	var gaps := []
	for kind in Cfg.PRINT_KINDS:
		for n in 25:
			var os := Sim.create(900 + n, {})
			os.listen = false
			var oc := os.spawn_customer(kind)
			var oj := os.create_job(oc, "counter", false, 1, 300.0)
			var spoken := " ".join(os.request_lines(oc))
			var w := os.order_words(oj)
			for f in Orders.ENTRY_FIELDS:
				var settled: bool = (f == "duplex" and oc.spec.media in Orders.ONE_SIDED and not oc.spec.duplex) or (f == "finishing" and Orders.FIXED_FINISHING.get(oc.spec.media, "") == oc.spec.finishing)
				if not w.has(f) and not settled:
					gaps.append("%s: %s" % [kind, f])
				elif w.has(f) and not spoken.contains(w[f]):
					gaps.append("%s: %s isn't what they said" % [kind, f])
			if oc.spec.copies > 1 and not w.copies.contains(str(oc.spec.copies)):
				gaps.append("%s: no number in \"%s\"" % [kind, w.copies])
			oc.kind = "order_pickup"  # (they come back for it before it's entered)
			if os.order_words(oj) != w:
				gaps.append("%s: the words are lost when they come back" % kind)
	check(gaps.is_empty(), "no order is missing information %s" % [gaps.slice(0, 5)])
	# store reviews: they add up over days, and the stars follow the visit
	var gr := Game.create(77)
	for d in 4:
		var rs := gr.start_day()
		Bot.new("smart").play_day(rs)
		gr.end_day(rs)
	check(gr.reviews.size() >= 5 and gr.reviews.size() <= Cfg.REVIEWS.keep, "customers leave reviews (%d in 4 days)" % gr.reviews.size())
	check(Sim.rating(gr.reviews) >= 3.5, "good work gets a good rating (%.1f)" % Sim.rating(gr.reviews))
	check(gr.reviews.all(func(r): return r.text != "..." and r.text != "" and r.stars >= 1 and r.stars <= 5), "every review says something")
	var gb := Game.create(77)
	for d in 2:
		var rs := gb.start_day()
		Bot.new("ignore").play_day(rs)
		gb.end_day(rs)
	var texts := gr.reviews.map(func(r): return r.text)
	var repeats := 0
	for i in range(1, texts.size()):
		if texts[i] in texts.slice(maxi(0, i - 5), i):
			repeats += 1
	check(repeats == 0, "reviews don't repeat each other (%d did)" % repeats)
	check(Sim.rating(gb.reviews) < 2.5, "ignoring people gets a bad rating (%.1f)" % Sim.rating(gb.reviews))
	check(Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(gr.to_dict())))).reviews.size() == gr.reviews.size(), "reviews save")
	# progression: profit and XP at the end of a day, buying, learning, and what the perks do
	var gp := Game.create(31)
	var day1 := gp.start_day()
	Bot.new("smart").play_day(day1)
	var res := gp.end_day(day1)
	check(gp.cash == roundi(day1.revenue * Cfg.PROGRESSION.profit_share) and res.profit == gp.cash, "profit goes into cash")
	check(gp.xp + (gp.level - 1) * 0 >= 0 and res.xp == day1.stats.served * Cfg.PROGRESSION.xp_served + day1.stats.great_jobs * Cfg.PROGRESSION.xp_great, "experience from customers served")
	gp.cash = 100000
	check(gp.buy("fast_printer") == "" and gp.cash == 20000 and "fast_printer" in gp.owned, "buying equipment ($800 printer)")
	check(gp.buy("fast_printer") != "" and gp.buy("photo_light") != "", "can't buy twice or without cash")
	gp.skill_points = 0
	check(gp.learn("order_entry") != "", "learning needs a skill point")
	gp.skill_points = 1
	check(gp.learn("quick_hands") == "" and gp.skill_points == 0, "learning a skill")
	var fast := gp.start_day()
	check(absf(fast.sheets_per_minute() - Cfg.PRINTER.sheets_per_minute * 1.7) < 0.01, "the faster printer is faster")
	fast.director.enabled = false
	fast.spawn_customer("ship")
	fast.next_please()
	fast.start_task({"type": "talk"})
	check(absf(fast.task.duration - 0.8) < 0.01, "quick hands: steps take 80% of the time")
	var g_save := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(gp.to_dict()))))
	check(g_save.owned == gp.owned and g_save.skills == gp.skills and g_save.cash == gp.cash, "progress saves")
	# a run of days carries over
	var g := Game.create(5)
	for d in 3:
		var sim := g.start_day()
		Bot.new("smart").play_day(sim)
		g.end_day(sim)
	check(g.day == 4, "three days played")
	var g2 := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(g.to_dict()))))
	check(g2 != null and g2.day == 4, "saves round-trip")
	# the ignore bot gets fired
	var gi := Game.create(11)
	for d in 10:
		if gi.fired:
			break
		var sim := gi.start_day()
		Bot.new("ignore").play_day(sim)
		gi.end_day(sim)
	check(gi.fired, "ignoring everyone gets you fired (day %d)" % gi.day)


func _play(seed_value: int, style: String) -> Sim:
	var s := Sim.create(seed_value, {})
	Bot.new(style).play_day(s)
	return s


func run_batch(days: int) -> void:
	print("\nBatch: %d days per style, 3 games each" % days)
	for style in ["smart", "do_everything", "turn_away", "ignore"]:
		var served := 0.0
		var revenue := 0.0
		var late := 0.0
		var walkouts := 0.0
		var played := 0
		var fired_on := []
		for game_i in 3:
			var g := Game.create(1000 + game_i)
			for d in days:
				if g.fired:
					break
				var s := g.start_day()
				Bot.new(style).play_day(s)
				g.end_day(s)
				served += s.stats.served
				revenue += s.revenue
				late += s.stats.late_orders
				walkouts += s.stats.left
				played += 1
			fired_on.append(g.day if g.fired else -1)
		print("  %-14s served/day %.1f  revenue/day %s  late/day %.2f  walkouts/day %.2f  fired on day %s" % [style, served / played, Lines.money(int(revenue / played)), late / played, walkouts / played, fired_on])
