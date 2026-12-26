extends SceneTree
## The made-up customers (sim/talk.gd): nothing half-filled, hardly anything said twice, the order always clear, and
## talking back works, in the real dialogue box too. Run: godot --headless --script res://tests/talk_test.gd
## `-- hear` prints a day's worth of people instead, to read.

var failed := 0
var passed := 0
var main: Node


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name)


func _initialize() -> void:
	if "hear" in OS.get_cmdline_user_args():
		_hear()
		quit()
		return
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_run.call_deferred()


const KINDS := ["quick_copies", "large_job", "poster", "business_cards", "large_format", "business", "banner", "tshirt", "stickers", "booklets", "ship", "dropoff", "package_pickup", "passport_photos", "shredding", "self_serve_help"]


## Everything a customer could say, with where it's from.
func _all_said(s: Sim, c: Dictionary) -> Array:
	var out: Array = s.request_lines(c)
	for k in ["hello", "why", "tag", "ask", "joke", "quick", "re_ask", "re_joke", "re_quick", "bye", "again", "item"]:
		out.append(c.story[k])
	out.append_array(c.story.review.values())
	return out.filter(func(x): return x != "")


func _wrong_with(text: String) -> String:
	if text.contains("{") or text.contains("}"):
		return "a gap"
	if text.contains("\u2014") or text.contains("  ") or (text.contains("..") and not text.contains("...")):
		return "punctuation"
	if text.contains("something else") and not text.contains("town's something else"):
		return "ran out of words"
	return ""


func _run() -> void:
	# --- every story, for every kind of job it can be, in every voice
	var bad := []
	var long := []
	var v: Dictionary = Lines.data("voices").manners.duplicate()
	v.merge(Lines.data("voices").traits)
	for id in v:
		for moment in ["hello", "first", "more", "yes", "no", "thanks", "meh", "mad", "annoyed", "angry", "leaving"]:
			if v[id].get(moment, []).is_empty():
				bad.append("%s has nothing for %s" % [id, moment])
	for st in Lines.data("stories").stories:
		for kind in st.items:
			for i in v.size():
				var how: String = v.keys()[i]
				var nature := {"manner": "shy", "traits": {how: [0.1, 0.5, 0.9][i % 3]}} if Cfg.TRAITS.has(how) else {"manner": how, "traits": {}}
				var made := Talk.story(["all", st.id, kind, i], kind, nature, Lines.data("stories").stories.filter(func(x): return x.id != st.id).map(func(x): return str(x.id).hash()))
				if made.id != st.id:
					bad.append("%s never comes up for %s" % [st.id, kind])
				for k in made:
					if made[k] is String and _wrong_with(made[k]) != "":
						bad.append("%s/%s: %s: %s" % [st.id, k, _wrong_with(made[k]), made[k]])
				if made.item.length() > 34:
					long.append(made.item)
	check(bad.is_empty(), "every story fills in, in every voice %s" % [bad.slice(0, 4)])
	check(long.is_empty(), "what they want printed fits on a note %s" % [long.slice(0, 4)])
	for k in KINDS:
		check(Lines.data("stories").stories.filter(func(x): return x.items.has(k)).size() >= 6, "%s has plenty of kinds of story" % k)
	var said: Dictionary = Lines.data("dialogue").say
	check((said.color.bw + said.color.color).all(func(x): return x.length() <= 22), "what they say about color fits beside its tiles")
	# --- three weeks of people: hardly anyone opens the same way
	var told := []
	var faces := []
	var opened := {}
	var orders := {}
	var asked := 0
	var again := 0
	var known := 0
	var people := 0
	var gaps := []
	for day in 20:
		var s := Sim.create(1000 + day * 7, {"day": day + 8, "told": told, "faces": faces, "special": ["rain", "", "fair", "game"][day % 4]})
		for i in 25:
			s.time = [2.0, 60.0, 140.0][i % 3]
			var c := s.spawn_customer(KINDS[(i * 7 + day) % KINDS.size()])
			s._notice(c)
			var first := s.hello_line(c)
			again += int(opened.has(first))
			opened[first] = true
			known += int(c.story.back)
			people += 1
			if Sim.is_print_kind(c.kind):
				orders[" ".join(s.order_lines(c))] = true
				asked += 1
			for t in _all_said(s, c):
				if _wrong_with(t) != "":
					gaps.append(t)
			if s.request_lines(c).any(func(t): return t.length() > 260):
				gaps.append("too long: %s" % [s.request_lines(c)])
			if c.nature.traits.has("hurried") and " ".join(s.request_lines(c)).contains("No rush"):
				gaps.append("frantic, but no rush")
			c.mood = 1
			s.leave(c, "served")
		told = s.told
		faces.append_array(s.met)
		faces = faces.slice(-Cfg.TALK.faces)
	check(gaps.is_empty(), "nothing comes out wrong %s" % [gaps.slice(0, 4)])
	check(again <= people / 100, "%d of %d people opened with something already said" % [again, people])
	check(orders.size() > asked * 0.97, "no two orders are said the same (%d of %d)" % [orders.size(), asked])
	check(known > people * 0.05 and known < people * 0.4, "%d of %d had been in before" % [known, people])
	# --- the same day tells the same stories
	var a := Sim.create(5, {"day": 9}).spawn_customer("poster")
	check(a.story == Sim.create(5, {"day": 9}).spawn_customer("poster").story, "same day, same story")
	# --- saying something back
	var liked := 0
	var plain := 0
	for n in 30:
		var s := Sim.create(300 + n, {"day": 9})
		var c := s.spawn_customer("large_job", {"timing": "wait"})
		c.waited = 5.0
		var patience: float = c.give_up
		var what: String = Talk.REPLIES[n % 3]
		var answer := s.chat(c, what)
		check(answer != "" and s.chat(c, "ask") == "" and s.replies(c).is_empty(), "they answer, and once is enough")
		if what == c.story.likes:
			liked += 1
			check(c.warm and c.give_up > patience and c.waited == 0.0, "the right thing makes them patient")
		else:
			plain += 1
			check(not c.get("warm", false) and c.give_up == patience and c.waited == 5.0, "the wrong thing costs nothing")
	check(liked > 0 and plain > 0, "both happen")
	_natures()
	# --- people come back, across days and a saved game, and know what happened
	var g := Game.create(12)
	var seen := 0
	for d in 14:
		g.machines = Cfg.MACHINE_SHOP.map(func(m): return m.id)
		g.heat = 0
		g.write_ups = 0
		var s := g.start_day()
		Bot.new("smart").play_day(s)
		seen += s.customers.filter(func(c): return c.get("story", {}).get("back", false)).size()
		g.end_day(s)
		g = Game.from_dict(Lines.ints(JSON.parse_string(JSON.stringify(g.to_dict()))))
	check(g.faces.size() == Cfg.TALK.faces and not g.told.is_empty(), "people are remembered (%d)" % g.faces.size())
	check(seen >= 4, "over two weeks %d people came back" % seen)
	# --- in the real dialogue box
	for i in 2:
		await process_frame
	main._new_game()
	main._clear_overlay()
	main.screen = "play"
	var ms: Sim = main.sim
	ms.director.enabled = false
	ms.customers.clear()
	var mc := ms.spawn_customer("large_job", {"timing": "wait"})
	main.act({"type": "next_please"})
	check(main.dlg_says.get_child_count() == 3, "three things you could say")
	var which: int = Talk.REPLIES.find(mc.story.likes)
	main.dlg_says.get_child(which).pressed.emit()
	check(main.dlg_text.text == mc.story["re_" + mc.story.likes] and main.dlg_name.text.contains("liked"), "you hear what they say back")
	check(not main.dlg_says.visible and mc.warm, "and that's that")
	var steps := 0
	while not main.dialogue.is_empty() and steps < 9:
		main.advance_dialogue()
		steps += 1
	check(ms.current_step().get("type", "") in ["talk", "respond"], "then you're on to the order")
	print("talk: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


## Traits come in strengths: alike, but never the same.
func _natures() -> void:
	var limits := {"cheap": [], "generous": [], "": []}
	var count := {}
	var none := 0
	var looks := {}
	for n in 3000:
		var nature := Person.someone(["natures", n])
		looks[Looks.someone(["looks", n]).hash()] = true
		none += int(nature.traits.is_empty())
		for t in nature.traits:
			count[t] = count.get(t, 0) + 1
			if nature.traits[t] <= 0.0 or nature.traits[t] > 1.0:
				check(false, "a strength is from 0 to 1")
		for pair in Cfg.NATURE.clash:
			if nature.traits.has(pair[0]) and nature.traits.has(pair[1]):
				check(false, "nobody is both %s and %s" % pair)
		var most := Person.most_extra(Person.purse(["natures", n], nature), 600)
		for kind in ["cheap", "generous"]:
			if nature.traits.has(kind):
				limits[kind].append(most)
		if nature.traits.is_empty():
			limits[""].append(most)
	check(none > 800 and none < 1300, "about a third have nothing special about them (%d)" % none)
	check(count.size() == Cfg.TRAITS.size() and count.values().min() > 80, "every trait turns up %s" % count)
	check(looks.size() > 2800, "hardly anyone looks alike (%d looks in 3000)" % looks.size())
	var refuse := {}
	for kind in limits:
		refuse[kind] = limits[kind].filter(func(x): return x < Cfg.FULL_SERVICE.service_fee_cents).size() / float(limits[kind].size())
	var kinds := {}
	for x in limits.cheap:
		kinds[x] = true
	check(kinds.size() > limits.cheap.size() * 0.4, "cheap people don't all stop at the same price (%d prices)" % kinds.size())
	check(refuse.cheap > 0.5 and refuse.cheap > refuse[""] * 2.0 and refuse.generous < 0.05, "but they're all put off easily %s" % refuse)
	print("won't pay the $2 fee: %s; cheap limits %d to %d cents" % [refuse, limits.cheap.min(), limits.cheap.max()])
	# stronger is stronger
	for t in Cfg.TRAITS:
		check(Cfg.TRAITS[t].words.size() == 3 and Lines.data("voices").hints[t].size() == 3, "%s has a word and a line for each strength" % t)
	var mild := {"manner": "plain", "traits": {"cheap": 0.1}}
	var strong := {"manner": "plain", "traits": {"cheap": 0.95}}
	check(Person.purse(["x"], strong) < Person.purse(["x"], mild) and Person.words(mild) != Person.words(strong), "more of a trait does more")
	check(Person.of({"trait": "cheapskate", "voice": "cheapskate"}).traits.has("cheap") and Person.of({"trait": null, "voice": "shy"}).manner == "shy", "people from older saves carry over")
	# the same offer, to a cheap person and a generous one
	for who in [["cheap", 0.95], ["generous", 0.8]]:
		var took := 0
		var asked := 0
		for n in 30:
			var s := Sim.create(900 + n, {"day": 9})
			s.director.enabled = false
			s.listen = false
			var c := s.spawn_customer("quick_copies", {"timing": "back"})
			s.be(c, {"manner": "plain", "traits": {who[0]: who[1]}})
			if s.quote_for(c).standard.fee == 0:
				continue
			asked += 1
			s.next_please()
			s.start_task({"type": "talk"})
			s.start_task({"type": "respond", "choice": "take"})
			took += int(c.job_id != -1)
		check(asked > 10 and (took == 0 if who[0] == "cheap" else took == asked), "%s people: %d of %d paid the fee" % [who[0], took, asked])


func _hear() -> void:
	var s := Sim.create(randi(), {"day": 14})
	for k in KINDS:
		s.time = 60.0
		var c := s.spawn_customer(k)
		s._notice(c)
		print("\n%s (%s; talks %s; %s) pays up to %s extra" % [c.name, k, c.nature.manner, Person.words(c.nature), Lines.money(Person.most_extra(c.purse, 600))])
		for t in s.request_lines(c):
			print("   ", t)
		for r in s.replies(c):
			print("      %s %s  ->  %s" % ["*" if r[0] == c.story.likes else " ", r[1], c.story["re_" + r[0]]])
		c.mood = 1
		s.leave(c, "served")
		print("   bye: ", c.story.bye)
