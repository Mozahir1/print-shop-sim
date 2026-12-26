extends SceneTree
## Plays whole runs with a bot whose hands are as slow as a person's, to check the difficulty curve: someone who never
## buys anything should lose the shop, someone who keeps up should last. Prints a table by day.
## Run: godot --headless --script res://tests/balance.gd -- [days] [seeds]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var days := int(args[0]) if args.size() > 0 else 25
	var seeds := int(args[1]) if args.size() > 1 else 6
	for buys in [false, true]:
		print("\n%s" % ("BUYS upgrades and hires" if buys else "NEVER buys anything"))
		print("day   n  served  sales    goal   cash   heat  strikes  left  late  no-machine  overtime  came  staff  real time")
		var rows := {}
		var ends := []
		for i in seeds:
			var g := Game.create(500 + i * 37)
			while g.day <= days and not g.fired:
				if buys:
					Bot.shop_for(g)
				var s := g.start_day()
				var b := Bot.new("smart")
				b.human = true
				b.play_day(s)
				var heat: float = s.manager.heat
				var d := s.day
				g.end_day(s)
				if not rows.has(d):
					rows[d] = []
				rows[d].append([s.stats.served, s.revenue / 100.0, s.plan.goal / 100.0, g.cash / 100.0, heat, g.write_ups, s.stats.left, s.stats.late_orders, s.stats.no_machine, s.went_home.overtime, s.director.arrivals, g.staff.values().reduce(func(a, b): return a + b, 0), b.seconds])
			ends.append("lost on day %d" % g.day if g.fired else "still open")
		for d in rows:
			var n: int = rows[d].size()
			var avg := []
			for k in rows[d][0].size():
				var t := 0.0
				for r in rows[d]:
					t += r[k]
				avg.append(t / n)
			print("%3d  %2d  %5.1f  %6.0f  %6.0f  %5.0f  %5.0f  %5.1f  %5.1f  %4.1f  %10.1f  %8.0f  %4.1f  %5.1f  %5.0f s" % ([d, n] + avg))
		print(ends)
	quit()
