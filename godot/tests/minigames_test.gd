extends SceneTree
## Plays every mini-game through its input hooks, well and badly, and checks each one finishes with a sensible
## grade. Run: godot --headless --script res://tests/minigames_test.gd

var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, name: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name)


func _finish(g: MiniGame) -> Dictionary:
	var got := [null]
	g.finished.connect(func(r): got[0] = r)
	for i in 6:
		g._process(0.3)
	return got[0] if got[0] != null else {}


func _add(g: MiniGame) -> MiniGame:
	root.add_child(g)
	return g


func _run() -> void:
	# Drag: every item to its spot.
	var d := _add(DragSeq.new({"items": [
		{"look": "ream", "at": Vector2(100, 150), "size": Vector2(100, 60), "to": Rect2(350, 150, 180, 70)},
		{"look": "label", "at": Vector2(100, 80), "size": Vector2(100, 30), "to": Rect2(350, 150, 180, 70)}]}))
	for it in d.items:
		d.on_press(it.pos)
		d.on_drag(it.to.get_center(), Vector2.ZERO)
		d.on_release(it.to.get_center())
	var r := _finish(d)
	check(r.get("quality", -1) == 1.0 and not d.skill, "drag sequence finishes")
	# Cutting: straight and wobbly.
	for wobble in [0.0, 40.0]:
		var c := _add(CutLine.new({"mode": "cut", "cuts": 2}))
		for n in 2:
			c.on_press(c.tool)
			var x: float = c.x0
			while x <= c.x1 and not c.is_over() and c.index == n:
				x += 16
				c.on_drag(Vector2(x, c.line_y + wobble), Vector2.ZERO)
		r = _finish(c)
		if wobble == 0.0:
			check(r.get("quality", 0) >= 0.9, "a straight cut is perfect (%.2f)" % r.get("quality", -1))
		else:
			check(r.get("quality", 1) < 0.45, "a wobbly cut is sloppy (%.2f)" % r.get("quality", -1))
	# Timing: dead center, then way off.
	for aim in ["center", "off"]:
		var tb := _add(TimingBar.new({"style": "grommet", "hits": 4, "zone": 0.13}))
		for n in 4:
			tb.pos = tb.center if aim == "center" else fmod(tb.center + 0.5, 1.0)
			tb.anim = -1.0
			tb.on_press(Vector2.ZERO)
		r = _finish(tb)
		if aim == "center":
			check(r.get("quality", 0) >= 0.9, "timing in the gold is perfect")
		else:
			check(r.get("quality", 1) < 0.45, "timing outside the green is sloppy")
	# Heat press: let go in the middle of the green, then hold far too long.
	for how in ["right", "scorch"]:
		var h := _add(HoldRelease.new({"style": "press", "presses": 2}))
		for n in 2:
			h.on_press(Vector2.ZERO)
			var target: float = (h.zone[0] + h.zone[1]) / 2.0 if how == "right" else 1.2
			var guard := 0
			while h.heat < target and guard < 2000 and h.holding:
				h.tick(0.01)
				guard += 1
			if h.holding:
				h.on_release(Vector2.ZERO)
		r = _finish(h)
		if how == "right":
			check(r.get("quality", 0) >= 0.9, "a good press is perfect (%.2f)" % r.get("quality", -1))
		else:
			check(r.get("quality", 1) < 0.45, "a scorched shirt is sloppy (%.2f)" % r.get("quality", -1))
	# Rolling: slow is clean.
	var ro := _add(RollUp.new())
	ro.on_press(Vector2(ro.roll_x, ro.print_rect.get_center().y))
	var guard2 := 0
	while ro.tube_t < 0.0 and guard2 < 5000:
		ro.on_drag(Vector2(ro.roll_x - 0.4, 140), Vector2(-0.4, 0))
		guard2 += 1
	for i in 4:
		ro.tick(0.3)
	r = _finish(ro)
	check(r.get("quality", 0) >= 0.9, "rolling slowly doesn't crease (%.2f)" % r.get("quality", -1))
	# Passport photo: wait for open eyes, snap with the face in the oval, keep it.
	var sh := _add(Shutter.new())
	sh.seed_a = 1.0
	sh.t = 0.5
	sh.tick(0.0)
	sh.face = sh.guide
	sh.shot = null
	sh.set_process(false)
	sh.on_press(Vector2.ZERO)
	sh.shot.face = sh.guide
	sh.on_press(sh.keep_btn.get_center())
	sh.set_process(true)
	r = _finish(sh)
	check(r.has("quality"), "the photo gets taken (%.2f)" % r.get("quality", -1))
	# Shredding: feed it all; feeding fast jams it.
	var sr := _add(Shredder.new({"bundles": 6}))
	var guard3 := 0
	while not sr.is_over() and guard3 < 400:
		guard3 += 1
		if sr.jammed:
			sr.on_press(Vector2(400, 100))
			continue
		if sr.feeding < 0.0:
			sr.on_press(sr.bundle_pos)
			sr.on_drag(sr.slot.get_center(), Vector2.ZERO)
			sr.on_release(Vector2.ZERO)
		sr.tick(0.2)
	r = _finish(sr)
	check(r.has("jams"), "shredding finishes (jams: %s)" % r.get("jams", "?"))
	# Cash: two singles and hand it over.
	var cd := _add(CashDrawer.new({"due": 1800, "given": 2000}))
	cd.on_press(cd.slots[3].get_center())
	cd.on_press(cd.slots[3].get_center())
	cd.on_press(cd.give_btn.get_center())
	r = _finish(cd)
	check(r.get("change", 0) == 200, "counting out change")
	print("\nmini-games: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
