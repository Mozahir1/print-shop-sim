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
	# the random numbers never change, so a seed always gives the same day
	check(absf(Rng.new(1).next() - 0.6270739405881613) < 1e-12, "mulberry32 gives the numbers it should")
	check(Rng.keyed([1, "a", 2]) == Rng.keyed([1, "a", 2]), "keyed rolls are stable")
	# prices
	var spec := {"item": "flyer", "originals": 2, "copies": 10, "color": "bw", "media": "letter", "duplex": false, "finishing": "none"}
	check(Orders.price_cents(spec) == 300, "20 B&W letter sides is $3.00")
	check(Orders.full_service(spec, false).fee == 200, "small orders get the service fee")
	check(Orders.full_service(spec, true).rush == 200, "rush is at least $2")
	check(Orders.box_for(5) == "small" and Orders.box_for(6) == "medium" and Orders.box_for(21) == "large", "box sizes")
	check(Lines.money(123456) == "$1,234.56", "money format")
	check(Lines.clock(0) == "9:00 AM" and Lines.clock(Cfg.DAY_LENGTH) == "5:00 PM", "clock format")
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
	# shipping: all of it at the counter while they wait, then charge, then the bin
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
	check(order == ["pack", "tape", "weigh", "label", "ring_up", "bin"], "shipping order: pack, tape, weigh, label, ring up, bin (%s)" % [order])
	check(stations == ["counter", "counter", "counter", "counter", "counter", "shipping"], "all of it at the register but the bin (%s)" % [stations])
	check(sh.revenue == Orders.ship_quote(ship_c.weight, ship_c.service).store and Sim.mood_of(ship_c) == "happy", "the right service: the right price and they're happy")
	# the wrong service: they pay what it says, and they aren't happy
	for service in Orders.SERVICES:
		var ws := Sim.create(42, {})
		ws.director.enabled = false
		ws.listen = false
		var wc := ws.spawn_customer("ship", {"service": "two_day"})
		ws.next_please()
		ws.start_task({"type": "talk"})
		ws.start_task({"type": "respond", "choice": "take"})
		var steps := 0
		while ws.workflow != null and ws.current_step().type != "bin" and steps < 20:
			steps += 1
			var wr := ws._req_for(ws.current_step())
			if wr.type == "label":
				wr.service = service
			check(ws.start_task(wr) == "", "%s goes ahead" % wr.type)
			if wr.type in Sim.CHECKOUT:
				ws.tick(6)
			else:
				check(ws.task == null, "%s is done when your hands are" % wr.type)
		check(ws.revenue == Orders.ship_quote(wc.weight, service).store, "they pay for the service on the label (%s)" % service)
		check((Sim.mood_of(wc) == "angry") == (service != "two_day"), "and only the one they asked for is right (%s: %s)" % [service, Sim.mood_of(wc)])
	# self-serve: people with nothing against it take you up on it, and nearly all of them manage by themselves
	var said_yes := {"plain": [0, 0], "hands-off": [0, 0]}
	var stuck := [0, 0]
	for n in 200:
		var se := Sim.create(5000 + n, {})
		se.director.enabled = false
		se.listen = false
		se.events_on = false
		var sc := se.spawn_customer("quick_copies", {"timing": "wait"})
		var stubborn := n % 4 == 0
		se.be(sc, {"manner": "plain", "traits": {"hands_off": 0.95} if stubborn else {}})
		if Orders.self_serve_blocker(sc.spec) != "":
			continue
		se.next_please()
		se.start_task({"type": "talk"})
		se.start_task({"type": "respond", "choice": "self_serve"})
		var who: Array = said_yes["hands-off" if stubborn else "plain"]
		who[1] += 1
		if sc.state == "self_serve":
			who[0] += 1
			check(se.workflow == null, "you don't have to walk them over")
			se.tick(30)
			stuck[1] += 1
			if sc.state != "gone" or sc.outcome != "served":
				stuck[0] += 1
			elif sc.kind == "quick_copies":
				check(se.revenue == Orders.self_serve_price(sc.spec), "they paid at the copier")
	check(said_yes.plain[1] > 50 and said_yes.plain[0] == said_yes.plain[1], "ordinary people say yes to self-serve %s" % [said_yes])
	check(said_yes["hands-off"][1] > 10 and said_yes["hands-off"][0] == 0, "hands-off people never do")
	check(stuck[0] > 0 and stuck[0] < stuck[1] * 0.12, "hardly anyone gets stuck %s" % [stuck])
	# over some ordinary days, most of the people using the copier never need you
	var alone := 0
	var helped := 0
	for n in 12:
		var od := Sim.create(700 + n, {"day": 6})
		Bot.new("smart").play_day(od)
		alone += od.stats.self_served
		helped += od.customers.filter(func(c): return c.kind == "self_serve_help").size()
	check(alone >= 20 and helped * 5 <= alone, "over 12 days %d used the copier and %d needed help" % [alone, helped])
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
				elif w.has(f) and not spoken.to_lower().contains(w[f].to_lower()):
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
	# progression: cash and XP at the end of a day, buying, learning, and what the perks do
	var gp := Game.create(31)
	var had := gp.cash
	var day1 := gp.start_day()
	Bot.new("smart").play_day(day1)
	var res := gp.end_day(day1)
	check(had == Cfg.PROGRESSION.start_cash and gp.cash == had + day1.revenue and res.earned == day1.revenue, "what you sell is yours to spend")
	check(res.xp == day1.stats.served * Cfg.PROGRESSION.xp_served + day1.stats.great_jobs * Cfg.PROGRESSION.xp_great + res.stars * Cfg.DAY_STARS.xp, "experience from customers served")
	var printer_cost: int = Cfg.entry(Cfg.EQUIPMENT, "fast_printer").cost
	gp.cash = printer_cost + 100
	check(gp.buy("fast_printer") == "" and gp.cash == 100 and "fast_printer" in gp.owned, "buying equipment")
	check(gp.buy("fast_printer") != "" and gp.buy("photo_light") != "" and gp.cash == 100, "can't buy twice or without cash")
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
	var plain := Sim.create(1, {})
	plain.director.enabled = false
	plain.spawn_customer("ship")
	plain.next_please()
	plain.start_task({"type": "talk"})
	check(fast.task == null and plain.task == null, "talking doesn't make you wait")
	check(fast.perks.work_speed == 0.8, "quick hands: the clock runs slower while you work")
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
	# things we don't sell any more come back as money, and a paid box that was never packed is ready for the bin
	var old := gp.to_dict().duplicate(true)
	old.owned = ["packing_2", "bench_2", "register_2", "tools_2"]
	old.cash = 500
	old.carried = {"customers": [], "jobs": [], "packages": [{"id": 3, "customer_id": 1, "kind": "ship", "to": "Ann B.", "weight": 4, "service": "ground", "box": "small", "price": 500, "charge": 900, "status": "boxed", "taped": false, "paid": true, "label": null}]}
	var back := Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(old))))
	check(back.owned == ["tools_2"] and back.cash == 500 + 15000 + 25000 + 70000, "old packing spots are refunded")
	check(back.start_day().suggested().get("action", {}).get("type", "") == "bin", "and old boxes go in the bin")
	# the ignore bot gets fired
	var gi := Game.create(11)
	for d in 10:
		if gi.fired:
			break
		var sim := gi.start_day()
		Bot.new("ignore").play_day(sim)
		gi.end_day(sim)
	check(gi.fired, "ignoring everyone gets you fired (day %d)" % gi.day)
	_days()
	_machines()
	_staff()
	_strikes()
	_styles()
	_old_saves()


## The days get busier and jobs start one at a time.
func _days() -> void:
	var harder := true
	for d in range(1, 60):
		var a := Cfg.day_plan(d)
		var b := Cfg.day_plan(d + 1)
		if b.customers < a.customers or b.goal < a.goal or b.patience > a.patience:
			harder = false
	check(harder, "no day is easier than the one before")
	var kinds := {}
	for n in 12:
		var g := Game.create(300 + n)
		var s := g.start_day()
		Bot.new("smart").play_day(s)
		for c in s.customers:
			kinds[c.kind] = true
	check(not kinds.keys().any(func(k): return Cfg.STARTS.get(k, 1) > 1), "day one only has first-day jobs %s" % [kinds.keys()])
	for kind in ["passport_photos", "tshirt", "stickers", "booklets"]:
		var g := Game.create(5)
		g.day = Cfg.STARTS[kind]
		g.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
		var s := g.start_day()
		Bot.new("smart").play_day(s)
		check(s.customers.any(func(c): return c.kind == kind) or s.jobs.any(func(j): return j.kind == kind), "someone asks for %s the day it starts" % kind)


## Jobs that need a machine: without it they leave and corporate hears.
func _machines() -> void:
	for have in [false, true]:
		var s := Sim.create(12, {"day": 3, "machines": ["camera"] if have else []})
		s.director.enabled = false
		s.listen = false
		if not have:
			s._arrive("passport_photos")
			check(s.stats.no_machine == 1 and s.manager.heat >= Cfg.HEAT.no_machine and s.line().is_empty(), "without one they leave, and corporate hears")
			continue
		var c := s.spawn_customer("passport_photos")
		s.next_please()
		var guard := 0
		while c.state != "gone" and guard < 40:
			guard += 1
			var st := s.current_step()
			if not st.is_empty() and s.task == null:
				var rq := s._req_for(st)
				rq.choice = "take"
				s.start_task(rq)
			s.tick(1)
		check(s.stats.served == 1 and s.stats.no_machine == 0, "with a camera you can take passport photos")


## Runs a shop with nobody at the counter but the people you hired. Checks every tick that no station's over full and
## nobody's on the same thing.
func _run_alone(s: Sim, ticks: int) -> bool:
	var fine := true
	for i in ticks:
		s.tick(0.5)
		var at := {}
		var on := {}
		for m in s.staff:
			if m.task != null:
				at[m.task.station] = at.get(m.task.station, 0) + 1
			for w in [m.workflow, m.set_aside]:
				if w == null:
					continue
				for k in ["job_id", "package_id"]:
					if w.get(k, -1) != -1:
						var key := "%s%d" % [k, w[k]]
						fine = fine and not on.has(key)
						on[key] = true
		for st in at:
			if st != "counter":
				fine = fine and at[st] <= s.room_at(st)
		var regs := s.customers.filter(func(c): return c.state == "talking" and c.get("reg", -1) != -1).map(func(c): return c.reg)
		for r in regs:
			fine = fine and regs.count(r) == 1 and r < s.room_at("counter")
	return fine


## Everyone you hire can do everything you do, start to finish, and they share the shop's stations with you.
func _staff() -> void:
	var g := Game.create(8)
	g.cash = 100000000
	var spent := 0
	for m in Cfg.STAFF:
		if m.get("own", false):
			check(g.hire(m.id) != "", "%s needs the back room" % m.name)
	g.buy("wing")
	check(not "wing" in g.owned, "you can't expand corporate's building")
	check(g.buy("printer_3") != "", "or fit a third printer in it")
	g.buy_shop()
	check(g.buy("wing") == "" and g.buy("printer_3") == "", "your own shop can grow")
	g.cash = 100000000
	for m in Cfg.STAFF:
		check(g.staff_cost(m.id) == m.cost and g.hire(m.id) == "" and g.staff[m.id] == m.level, "hire %s, a level %d" % [m.name, m.level])
		spent += m.cost
		for lv in range(m.level, Cfg.STAFF_LEVELS.size()):
			spent += Cfg.STAFF_LEVELS[lv].train
			g.hire(m.id)
		check(g.staff[m.id] == Cfg.STAFF_LEVELS.size() and g.hire(m.id) != "", "%s can't be trained forever" % m.name)
	check(g.cash == 100000000 - spent, "hiring costs what it says")
	# Anyone can do any job, alone, from hello to goodbye.
	for m in Cfg.STAFF:
		var worst := ""
		for kind in Cfg.JOB_NAME:
			var s := Sim.create(70, {"staff": {m.id: 2}, "machines": Cfg.MACHINE_SHOP.map(func(x): return x.id)})
			s.director.enabled = false
			s.here = ""
			if kind == "web_order":
				continue
			var c := s.spawn_customer(kind)
			_run_alone(s, 500)
			var stuck := s.jobs.any(func(j): return j.status in ["new", "entered", "printed", "collected", "finished"]) or s.packages.any(func(p): return p.status in ["accepted", "paid", "packed", "taped", "weighed", "labeled"])
			if c.state in ["line", "talking"] or stuck:
				worst = kind
		check(worst == "", "%s can do every kind of job alone %s" % [m.name, worst])
	# A whole busy day with a full house, and you standing around.
	var all := {}
	for m in Cfg.STAFF:
		all[m.id] = 3
	var served := []
	for second in [false, true]:
		var perks := {"room_counter": 1, "room_computer": 1, "room_finishing": 1, "lane_printer": 1} if second else {}
		var s := Sim.create(71, {"day": 20, "staff": all, "perks": perks, "machines": Cfg.MACHINE_SHOP.map(func(x): return x.id)})
		check(_run_alone(s, 300), "a full house shares the stations%s" % (" and the second ones" if second else ""))
		check(s.stats.served >= 8, "without you (%d served)" % s.stats.served)
		served.append(s.stats.served)
		if not second:
			check(not s.bottleneck([]).is_empty(), "they get in each other's way")
	check(served[1] > served[0], "second ones help (%d, up from %d)" % [served[1], served[0]])
	# The first hire always helps. After that, more people sharing the same things get in each other's way, more each time,
	# and extra spots fix it.
	var crew := ["cashier", "clerk", "desk", "finisher"]
	var by_size := []  # [ticks waited, customers served, heat] for 0 to 4 hires with nothing extra
	for n in 6:
		var sum := [0.0, 0.0, 0.0]
		for i in 6:
			var cg := Game.create(3000 + i * 17)
			cg.day = 13
			cg.machines = Cfg.MACHINE_SHOP.map(func(x): return x.id)
			for k in mini(n, 4):
				cg.staff[crew[k]] = Cfg.entry(Cfg.STAFF, crew[k]).level
			if n == 5:  # (the same four, with the extra spots)
				cg.owned = Cfg.SPACE.filter(func(e): return not e.get("own", false) and e.id != "wing").map(func(e): return e.id)
			check(cg.crowding() == [0, 0, 1, 2, 3, 0][n], "crowding with %d hires" % n)
			var cs := cg.start_day()
			var cb := Bot.new("smart")
			cb.human = true
			cb.play_day(cs)
			sum[0] += cs.waits.values().reduce(func(a, b): return a + b, 0.0) / 6.0
			sum[1] += cs.stats.served / 6.0
			sum[2] += cs.manager.heat / 6.0
		by_size.append(sum)
	check(by_size[1][0] < 8 and by_size[1][1] > by_size[0][1] * 1.3 and by_size[1][2] < by_size[0][2], "one hire helps, and is hardly ever in the way %s" % [by_size])
	check(by_size[2][0] > by_size[1][0] and by_size[3][0] > by_size[2][0] * 1.5 and by_size[4][0] > by_size[3][0] * 1.3, "each one after that means more waiting")
	check(by_size[5][0] < by_size[4][0] * 0.5 and by_size[5][1] > by_size[4][1], "and extra spots fix it")
	# Two printers take two orders at once.
	var two := Sim.create(72, {"perks": {"lane_printer": 1}})
	two.director.enabled = false
	for i in 2:
		var c := two.spawn_customer("quick_copies", {"timing": "wait"})
		var j := two.create_job(c, "counter", false, two.day, 100.0)
		two.queue_job(j)
	var both := false
	for i in 40:
		two.tick(0.25)
		both = both or (two.printer.current != -1 and two.machines.printer_2.current != -1)
	check(both, "two printers print two orders at once")
	for i in 120:
		two.tick(0.5)
	check(two.jobs.all(func(j): return j.status == "printed"), "and finish them both")
	# You come first: the spot you're at is yours, and so is what your arrow points at.
	var s2 := Sim.create(73, {"staff": {"cashier": 4}})
	s2.director.enabled = false
	s2.spawn_customer("dropoff")
	s2.here = "counter"
	for i in 10:
		s2.tick(0.5)
	check(s2.line().size() == 1 and s2.next_please() == "", "nobody takes the register you're standing at")
	s2.here = ""
	var s3 := Sim.create(73, {"staff": {"cashier": 4}})
	s3.director.enabled = false
	s3.spawn_customer("dropoff")
	s3.tick(1.0)
	check(s3.line().size() == 1, "you get first pick")
	for i in 60:
		s3.tick(0.5)
	check(s3.line().is_empty() and s3.stats.served == 1, "but it doesn't wait for you all day")
	var one := func(level: int) -> int:
		var st := Sim.create(61, {"staff": {"cashier": level}})
		st.director.enabled = false
		for i in 12:
			st.spawn_customer("dropoff")
		for i in 22:
			st.tick(1)
		return st.staff[0].done
	check(one.call(4) > one.call(1), "training makes them faster (%d vs %d)" % [one.call(4), one.call(1)])
	# More people, more customers, up to what the place can take.
	var few := Cfg.plan_for(20, {}, {}, {})
	var more := Cfg.plan_for(20, {"cashier": 1, "clerk": 3}, {}, {})
	check(more.customers > few.customers and more.goal > few.goal, "people bring more customers, and more is expected")
	check(Cfg.plan_for(60, all, {}, {}).customers <= Cfg.MOST.corporate, "corporate caps it at what fits")
	check(Cfg.plan_for(60, all, {}, {}, true, true).customers > Cfg.MOST.corporate, "a bigger shop of your own takes more")


## Strikes: a bad day is one, an awful day is two, good days take one back, three and it's over.
func _strikes() -> void:
	var day := func(g: Game, heat: float, sales: int) -> Dictionary:
		var s := g.start_day()
		s.manager.heat = heat
		s.revenue = sales
		return g.end_day(s)
	var g := Game.create(3)
	check(day.call(g, 40.0, 0).outcome == "warning" and g.write_ups == 0, "annoyed is only a warning")
	check(day.call(g, 70.0, 0).outcome == "write_up" and g.write_ups == 1 and g.heat < Cfg.HEAT.warn_at, "furious is a strike, and then they calm down")
	for i in 3:
		day.call(g, 0.0, 1000000)
	check(g.write_ups == 0 and g.results[-1].cleared, "three good days clear a strike")
	check(day.call(g, 99.0, 0).outcome == "write_up" and g.write_ups == 2, "an awful day is two strikes")
	check(day.call(g, 70.0, 0).outcome == "fired" and g.fired and not g.ending.is_empty(), "three strikes and you lose the shop")
	var s := Game.create(4).start_day()
	s.director.enabled = false
	s.time = Cfg.DAY_LENGTH + 1.0
	s._close_store()
	var before: float = s.manager.heat
	s.go_home()
	check(s.manager.heat >= before + Cfg.HEAT.missed_goal, "missing your sales goal makes corporate angry")


func _styles() -> void:
	var g := Game.create(2)
	var now: String = g.shop.floor
	g.cash = 0
	check(g.set_style("floor", "walnut") != "" and g.shop.floor == now, "a new floor isn't free")
	g.cash = Looks.STYLE_COST.floor
	check(g.set_style("floor", "walnut") == "" and g.cash == 0 and g.shop.floor == "walnut", "you buy it")
	check(g.set_style("floor", now) == "" and g.set_style("floor", "walnut") == "" and g.cash == 0, "and then it's yours to switch to")


## A save from before days were shorter.
func _old_saves() -> void:
	var g := Game.create(5)
	for i in 3:
		var s := g.start_day()
		Bot.new("smart").play_day(s)
		g.end_day(s)
	var d: Dictionary = Lines.ints(JSON.parse_string(JSON.stringify(g.to_dict())))
	var hired: Dictionary = d.duplicate(true)
	hired.staff = {"finisher": 1, "cashier": 3}
	check(Game.from_dict(hired).staff == {"finisher": 3, "cashier": 3}, "people hired before keep their job, at least at the level they'd start at now")
	for k in ["machines", "staff", "styles_owned", "good_days"]:
		d.erase(k)
	d.merge({"version": 1, "cash": 0, "write_ups": 2, "day": 8}, true)
	d.shop.floor = "walnut"
	d.shop.decor = {"left_mid": "plant", "back": "cat"}
	var back := Game.from_dict(d)
	check(back != null and back.day == 8 and back.cash == Cfg.PROGRESSION.start_cash and back.write_ups == 0, "an old save loads")
	check("camera" in back.machines and "heat_press" in back.machines and not "wide_printer" in back.machines, "with the machines you'd been using %s" % [back.machines])
	check(back.style_cost("floor", "walnut") == 0 and back.shop.floor == "walnut", "and your floor")
	check(back.shop.decor == {"corner": "plant"}, "and what still fits (%s)" % [back.shop.decor])
	var s := back.start_day()
	Bot.new("smart").play_day(s)
	check(s.over, "and it plays")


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
