class_name StationPanel
extends PanelContainer
## What you see when you step up to a station: its status, the hands-on part of the step you're on (tap, hold,
## pick, form), the Do / Don't choices, and anything else you could do there. One panel at a time.
## The sim decides what's possible (offers, can_start); this only collects what you did and calls main.act().

const HOLD_SECONDS := 0.8

var main: Node
var station := ""
var sig := ""
var status_label: Label
var progress: ProgressBar
var body: VBoxContainer
var holding: Dictionary = {}  # {bar, req, t}
var turn_away_armed := false
var reading: Variant = null  # a message open on the computer
var game: MiniGame = null  # the hands-on job being played, if any
var pending: Variant = null  # a chore or job picked from this station's buttons, being played before it starts


func _ready() -> void:
	custom_minimum_size = Vector2(640, 0)
	add_theme_stylebox_override("panel", Art.panel_style(1.0, 18))
	visible = false


func open(st: String) -> void:
	station = st
	sig = ""
	reading = null
	pending = null
	turn_away_armed = false
	visible = true
	_rebuild()


func close() -> void:
	visible = false
	station = ""
	holding = {}
	pending = null
	game = null


func _process(dt: float) -> void:
	if not visible:
		return
	var s: Sim = main.sim
	if s == null:
		return
	var now := _signature(s)
	if now != sig:
		_rebuild()
	if status_label:
		status_label.text = _status(s)
	if progress and s.task != null:
		progress.value = 100.0 * s.task.elapsed / maxf(0.01, s.task.duration)
	if not holding.is_empty():
		holding.t += dt
		holding.bar.value = 100.0 * holding.t / HOLD_SECONDS
		if holding.t >= HOLD_SECONDS:
			var req: Dictionary = holding.req
			holding = {}
			main.act(req)


func _signature(s: Sim) -> String:
	var parts := [station, s.task.type if s.task != null else "", reading != null, pending]
	var step := s.current_step()
	parts.append(step.get("type", ""))
	# While a hands-on job is being played, only a change of step rebuilds (so it isn't reset under your hands).
	if game != null and is_instance_valid(game) and not game.sent:
		return str(parts)
	parts.append(str(s.workflow.get("customer_id", -1)) + "/" + str(s.workflow.get("job_id", -1)) if s.workflow != null else "")
	for o in s.offers(station):
		parts.append(o.label + str(o.get("why", "")))
	if station == "computer":
		parts.append(s.messages.size())
	if station == "door":
		parts.append(s.closed)
	return str(parts)


# ---------------------------------------------------------------------------------------------------
# building blocks
# ---------------------------------------------------------------------------------------------------

func _label(text: String, size := 18, color := Color("#eceff1"), wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(600, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable, kind := "do", enabled := true) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", 18)
	Art.style_button(b, {"do": Color("#5f9e4a"), "dont": Color("#c97a3a"), "ignore": Color("#7a7590"), "plain": Color("#6e6a7c")}.get(kind, Color("#6e6a7c")))
	b.pressed.connect(cb)
	return b


func _act_button(text: String, req: Dictionary, kind := "do") -> Button:
	return _button(text, func(): main.act(req), kind)


func _row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	return h


func _grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func _option(items: Array, labels: Array, selected: Variant) -> OptionButton:
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 18)
	for i in items.size():
		o.add_item(labels[i], i)
	var at := items.find(selected)
	o.select(maxi(0, at))
	o.custom_minimum_size = Vector2(220, 40)
	return o


func _spin(lo: int, hi: int, value: int) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.value = value
	sp.custom_minimum_size = Vector2(220, 40)
	sp.get_line_edit().add_theme_font_size_override("font_size", 18)
	return sp


# ---------------------------------------------------------------------------------------------------
# the panel
# ---------------------------------------------------------------------------------------------------

func _rebuild() -> void:
	var s: Sim = main.sim
	game = null
	_build(s)
	sig = _signature(s)


func _build(s: Sim) -> void:
	holding = {}
	for ch in get_children():
		ch.queue_free()
	progress = null
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var head := _row()
	head.add_child(_grow(_label(Sim.STATION_LABEL.get(station, "Door"), 24, Color("#ffca28"), false)))
	head.add_child(_button("Close (Esc)", func(): main.close_panel(), "plain"))
	v.add_child(head)
	status_label = _label(_status(s), 16, Color("#b0bec5"))
	v.add_child(status_label)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	v.add_child(body)
	# Busy: just the progress.
	if s.task != null:
		body.add_child(_label("%s..." % str(s.task.doing).capitalize(), 20))
		progress = ProgressBar.new()
		progress.custom_minimum_size = Vector2(0, 26)
		progress.show_percentage = false
		body.add_child(progress)
		return
	game = null
	if pending != null:
		var preq: Dictionary = pending
		body.add_child(_label(s.step_def(preq.type).get("hint", preq.type), 20, Color("#ffffff")))
		_play(s, preq)
		var cancel := func():
			pending = null
			sig = ""
		body.add_child(_button("Never mind", cancel, "plain"))
		return
	var step := s.current_step()
	var here: bool = not step.is_empty() and step.station == station
	if here:
		_build_step(s, step)
	elif not step.is_empty():
		body.add_child(_label("You're in the middle of something: %s." % s.workflow_label().to_lower(), 17, Color("#ffcc80")))
		body.add_child(_button("Go: %s (%s)" % [step.hint, Sim.STATION_LABEL[step.station]], func(): main.go_to(step.station), "plain"))
	if station == "computer":
		_inbox(s)
	if station == "door":
		if s.closed:
			body.add_child(_label("It's after 5:00. You can go home.", 18))
			var undone := s.left_undone()
			if not undone.is_empty():
				body.add_child(_label("Still undone: " + ", ".join(undone), 16, Color("#ffab91")))
			body.add_child(_button("Go home", func(): main.act({"type": "go_home"}), "do"))
		else:
			body.add_child(_label("The door's open until 5:00 PM.", 18))
	var others: Array = []
	for o in s.offers(station):
		if not o.get("step", false):
			others.append(o)
	if not others.is_empty():
		if here:
			body.add_child(HSeparator.new())
		for o in others:
			var oreq: Dictionary = o.req
			var b := _button(o.label, func(): _start_or_play(oreq), "dont" if o.get("dont", false) else "do")
			if o.has("why"):
				b.disabled = true
				b.tooltip_text = o.why
			body.add_child(b)
			if o.has("why"):
				body.add_child(_label(o.why, 14, Color("#90a4ae")))
	if not here and others.is_empty() and station != "computer" and station != "door":
		body.add_child(_label("Nothing to do here right now.", 18, Color("#90a4ae")))


func _status(s: Sim) -> String:
	match station:
		"printer":
			var p := s.printer
			var line := "Printer: "
			match p.status:
				"jammed":
					line += "JAMMED"
				"tray_empty":
					line += "out of paper"
				"printing":
					var j: Variant = s.job(p.current)
					line += "printing order #%d (%d of %d sheets)" % [j.id, int(j.sheets_printed), j.sheets] if j != null else "printing"
				_:
					line += "idle"
			line += ". Waiting: %d." % p.queue.size()
			var cm: Dictionary = s.machines.cards
			line += "\nCard machine: " + ("making #%d, %d min left" % [cm.current, ceili(cm.left)] if cm.current != -1 else "idle")
			return line
		"finishing":
			var wm: Dictionary = s.machines.wide
			return "Wide-format printer: " + ("printing #%d, %d min left" % [wm.current, ceili(wm.left)] if wm.current != -1 else "idle")
		"shipping":
			var t := s.truck
			var binned := s._binned().size()
			var line := "Outbound bin: %d. " % binned
			match t.status:
				"coming":
					line += "Truck due about %s." % Lines.clock(t.arrives_at)
				"waiting":
					line += "The truck's here (leaves about %s)." % Lines.clock(t.leaves_at)
				_:
					line += "The truck's been."
			return line
		"shelf":
			var bags := 0
			for j in s.jobs:
				if j.status == "bagged":
					bags += 1
			return "Bags waiting: %d. Packages: %d of %d slots." % [bags, s._shelf_count(), Cfg.SHIPPING.shelf_max]
		"computer":
			var unread := 0
			for m in s.messages:
				if not m.read:
					unread += 1
			var line := "Inbox: %d unread." % unread
			if s.card_reader != "ok":
				line += " Card reader: %s." % ("down" if s.card_reader == "down" else "restarting")
			if s.wifi.down:
				line += " Wi-Fi: %s." % ("restarting" if s.wifi.restarting else "down")
			return line
		"counter":
			var line := "In line: %d." % s.line().size()
			if s.card_reader != "ok":
				line += " Card reader: %s." % s.card_reader
			return line
		"self_serve":
			var n := 0
			for c in s.customers:
				if c.state == "self_serve":
					n += 1
			return "Copier: %s. Copying now: %d." % ["broken" if s.copier.status == "broken" else "working", n]
	return ""


# ---------------------------------------------------------------------------------------------------
# hands-on parts, by step
# ---------------------------------------------------------------------------------------------------

func _build_step(s: Sim, step: Dictionary) -> void:
	var req := s._req_for(step)
	body.add_child(_label(step.hint, 20, Color("#ffffff")))
	if step.type != "pack" and _play(s, req):
		_alts(s, step, req)
		return
	match step.type:
		"talk":
			body.add_child(_button("Hear them out", func(): main.open_dialogue(), "do"))
		"respond":
			_respond(s, req)
		"enter_order":
			_order_form(s, req)
		"fetch_bag", "find_package":
			_pick(s, req, step.type == "find_package")
		"label":
			_label_form(s, req)
		"pack":
			_pack(s, req)
		"clear_jam":
			_taps(req, 3, "Pull out a jammed sheet")
		"load_paper":
			_sequence(req, ["Pick up a ream of paper", "Put it in the tray"])
		"finish", "trim", "roll", "tape", "fix_copier", "fix_card_reader", "restart_router":
			_hold(req, {"finish": "Hold to " + step.hint.to_lower(), "trim": "Hold the cutter on the print", "roll": "Hold to roll it up", "tape": "Hold the tape gun across the flaps", "fix_copier": "Hold to fix the copier", "fix_card_reader": "Hold the reader's reset button", "restart_router": "Hold the router's power button"}[step.type])
		"collect":
			body.add_child(_act_button("Pick up the stack (#%d)" % req.get("job_id", 0), req))
		"bag":
			var j: Variant = s.job(req.get("job_id", -1))
			var who: String = s.cust(j.customer_id).name if j != null and s.cust(j.customer_id) != null else ""
			body.add_child(_act_button("Bag it, tag it \"%s #%d\", shelve it" % [who, req.get("job_id", 0)], req))
		"reprint":
			body.add_child(_label("The copies came out smudged.", 17, Color("#ffcc80")))
			body.add_child(_act_button("Reprint it", req))
		"weigh":
			body.add_child(_act_button("Put it on the scale", req))
		_:
			body.add_child(_act_button(step.hint, req))
	_alts(s, step, req)


func _alts(s: Sim, step: Dictionary, req: Dictionary) -> void:
	for alt in step.alts:
		var r := req.duplicate()
		r.type = alt
		var dont: bool = alt in ["skip_finish", "use_anyway", "tape_shut", "out_of_order_sign"]
		var text: String = s.step_def(alt).get("hint", alt)
		match alt:
			"skip_finish":
				text = "Skip it (Don't)"
			"use_anyway":
				text = "Use it anyway (Don't)"
			"tape_shut":
				text = "Just tape it shut, no packing paper (Don't)"
			"out_of_order_sign":
				text = "Tape up an out of order sign (Don't)"
		body.add_child(_act_button(text, r, "dont" if dont else "do"))


func _hold(req: Dictionary, text: String) -> void:
	var b := _button(text, func(): pass, "do")
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	b.button_down.connect(func(): holding = {"bar": bar, "req": req, "t": 0.0})
	b.button_up.connect(func():
		if not holding.is_empty():
			holding = {})
	body.add_child(b)
	body.add_child(bar)
	body.add_child(_label("Letting go just pauses it.", 14, Color("#90a4ae")))


func _taps(req: Dictionary, n: int, text: String) -> void:
	var row := _row()
	var left := [n]
	for i in n:
		var b := _button("%s %d" % [text, i + 1], func(): pass, "do")
		b.pressed.connect(func():
			b.disabled = true
			left[0] -= 1
			if left[0] == 0:
				main.act(req))
		row.add_child(_grow(b))
	body.add_child(row)


func _sequence(req: Dictionary, texts: Array) -> void:
	var buttons: Array = []
	for i in texts.size():
		var b := _button(texts[i], func(): pass, "do", i == 0)
		buttons.append(b)
		body.add_child(b)
	for i in buttons.size():
		var b: Button = buttons[i]
		b.pressed.connect(func():
			b.disabled = true
			if i + 1 < buttons.size():
				buttons[i + 1].disabled = false
			else:
				main.act(req))


func _transcript(s: Sim, c: Variant) -> void:
	if c == null:
		return
	var lines := s.request_lines(c)
	var t := "They said: " + " ".join(lines)
	body.add_child(_label(t, 16, Color("#b3e5fc")))


func _respond(s: Sim, req: Dictionary) -> void:
	var c: Dictionary = s.cust(req.customer_id)
	var q := s.quote_for(c)
	var scene := s.scene_of(c)
	var head: String = c.name
	if c.trait != null:
		head += " (%s)" % c.trait
	head += "  ·  " + {"fine": "patient", "annoyed": "annoyed", "angry": "angry"}.get(c.stage, "")
	body.add_child(_label(head, 17, Color("#ffe082")))
	_transcript(s, c)
	var info: Array = []
	var choices: Array = []  # [text, choice, kind]
	if scene == "missing_order":
		var j: Dictionary = s.job(c.job_id)
		info.append("Order #%d isn't ready. It's %s." % [j.id, {"new": "not entered", "unread": "still in the inbox", "entered": "not sent", "queued": "waiting to print", "printing": "printing", "printed": "printed, not collected", "collected": "not finished", "finished": "not bagged"}.get(j.status, j.status)])
		choices = [["Rush it now while they wait", "rush", "do"], ["Apologize and refund", "turn_away", "dont"]]
	elif Sim.is_print_kind(c.kind):
		var st: Dictionary = q.standard
		var fee := " (printing %s + service fee %s)" % [Lines.money(st.print), Lines.money(st.fee)] if st.fee > 0 else ""
		info.append("Full service: %s%s" % [Lines.money(st.total), fee])
		if q.tomorrow:
			info.append("Ready: tomorrow morning, by %s" % Lines.clock(q.morning_at))
		else:
			info.append("Ready by %s on %s" % [Lines.clock(q.standard_ready_at), Orders.MACHINE_LABEL[Orders.machine_for(c.spec)]])
		info.append("They need it: " + ("by " + Lines.clock(c.need_by) if c.need_by != null else "tomorrow is fine"))
		info.append("Your time: about %d min (the machine runs on its own for %d)" % [q.your_minutes, q.print_minutes])
		choices.append(["Take it  %s" % Lines.money(st.total), "take", "do"])
		if q.rush != null:
			info.append("Rush: %s, ready by %s" % [Lines.money(q.rush.total), Lines.clock(q.rush_ready_at)])
			choices.append(["Rush it  %s" % Lines.money(q.rush.total), "rush", "do"])
		if q.self_serve_cents != null:
			info.append("Self-serve: %s (they make it themselves)" % Lines.money(q.self_serve_cents))
			choices.append(["Send to self-serve", "self_serve", "do"])
		elif q.self_serve_blocker != "":
			info.append("No self-serve: " + q.self_serve_blocker)
		if not q.doable:
			info.append("It can't be ready in time.")
		if q.behind != null:
			info.append("You're behind on order #%d." % q.behind.id)
		choices.append(["Turn away", "turn_away", "dont"])
	else:
		var do_text: String = {
			"ship": "Ship it", "dropoff": "Take the drop-off", "package_pickup": "Get their package",
			"order_pickup": "Get their order", "self_serve_help": "Help them", "complaint": "Make it right",
		}.get(c.kind, "Help them")
		if c.kind == "ship":
			var sq: Dictionary = q.ship
			info.append("Postage %s + packing %s = %s. The store keeps %s." % [Lines.money(sq.postage), Lines.money(sq.packing), Lines.money(sq.total), Lines.money(sq.store)])
		choices = [[do_text, "take", "do"], ["Turn away", "turn_away", "dont"]]
	for line in info:
		body.add_child(_label(line, 16))
	var row := _row()
	for ch in choices:
		var r := req.duplicate()
		r.choice = ch[1]
		if ch[1] == "turn_away" and not main.turned_away_once:
			var b := _button(ch[0], func(): pass, ch[2])
			b.pressed.connect(func():
				if turn_away_armed:
					main.turned_away_once = true
					main.act(r)
				else:
					turn_away_armed = true
					b.text = "Really turn them away?")
			row.add_child(_grow(b))
		else:
			row.add_child(_grow(_act_button(ch[0], r, ch[2])))
	var ig := req.duplicate()
	ig.choice = "ignore"
	row.add_child(_grow(_act_button("Ignore", ig, "ignore")))
	body.add_child(row)
	body.add_child(_button("What was that?", func(): main.ask_again(), "plain"))


func _order_form(s: Sim, req: Dictionary) -> void:
	var j: Dictionary = s.job(req.job_id)
	var c: Variant = s.cust(j.customer_id)
	var skilled: bool = s.perks.get("auto_order", false)
	var prefill: bool = j.channel == "web" or skilled
	if j.channel == "web":
		body.add_child(_label("Web order: the form's filled in from the website.", 16, Color("#b3e5fc")))
	elif skilled:
		body.add_child(_label("Filled in for you (Order entry skill). Just send it in.", 16, Color("#a3d07a")))
	else:
		_transcript(s, c)
	var spec: Dictionary = j.asked if prefill else {"copies": 1, "color": "bw", "duplex": false, "media": "letter", "finishing": "none"}
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	var copies := _spin(1, 5000, spec.copies)
	var color := _option(["bw", "color"], ["B&W", "Color"], spec.color)
	var sides := _option([false, true], ["Single-sided", "Double-sided"], spec.duplex)
	var media_labels: Array = []
	for m in Orders.MEDIA:
		media_labels.append(Orders.MEDIA_LABEL[m])
	var media := _option(Orders.MEDIA, media_labels, spec.media)
	var fin_labels: Array = []
	for f in Orders.FINISHINGS:
		fin_labels.append(Orders.FINISHING_LABEL[f])
	var finishing := _option(Orders.FINISHINGS, fin_labels, spec.finishing)
	for pair in [["Copies", copies], ["Color", color], ["Sides", sides], ["Paper", media], ["Finishing", finishing]]:
		grid.add_child(_label(pair[0], 18, Color("#eceff1"), false))
		grid.add_child(pair[1])
	body.add_child(grid)
	body.add_child(_label("Pages per copy: %d (from their file)" % j.asked.originals, 15, Color("#90a4ae")))
	var submit := func():
		var r := req.duplicate()
		r.entry = {
			"copies": int(copies.value), "color": ["bw", "color"][color.selected], "duplex": sides.selected == 1,
			"media": Orders.MEDIA[media.selected], "finishing": Orders.FINISHINGS[finishing.selected],
		}
		main.act(r)
	body.add_child(_button("Enter the order", submit, "do"))


func _pick(s: Sim, req: Dictionary, packages: bool) -> void:
	var c: Dictionary = s.cust(req.customer_id)
	body.add_child(_label("%s is here for %s." % [c.name, ("package #%d" % c.package_id) if packages else ("order #%d" % c.job_id)], 17))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var any := false
	if packages:
		for p in s.packages:
			if p.kind == "held" and p.status == "held":
				any = true
				var r := req.duplicate()
				r.fetch = p.id
				grid.add_child(_grow(_act_button("Box: %s #%d" % [p.to, p.id], r, "plain")))
	else:
		for j in s.jobs:
			if j.status == "bagged":
				any = true
				var owner: Variant = s.cust(j.customer_id)
				var r := req.duplicate()
				r.fetch = j.id
				grid.add_child(_grow(_act_button("Bag: %s #%d" % [owner.name if owner != null else "?", j.id], r, "plain")))
	body.add_child(grid)
	if not any:
		body.add_child(_label("The shelf's empty.", 16, Color("#ffab91")))


func _label_form(s: Sim, req: Dictionary) -> void:
	var p: Dictionary = s.pkg(req.package_id)
	var c: Variant = s.cust(req.customer_id)
	body.add_child(_label("The scale reads %d lb." % p.weight, 18, Color("#c5e1a5")))
	if c != null:
		_transcript(s, c)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	var skilled: bool = s.perks.get("auto_label", false)
	if skilled:
		body.add_child(_label("Filled in for you (Label pro skill).", 16, Color("#a3d07a")))
	var weight := _spin(0, 200, p.weight if skilled else 0)
	var service := _option(Orders.SERVICES, [Orders.SERVICE_LABEL.ground, Orders.SERVICE_LABEL.two_day, Orders.SERVICE_LABEL.overnight], p.service if skilled else "ground")
	grid.add_child(_label("Weight (lb)", 18, Color("#eceff1"), false))
	grid.add_child(weight)
	grid.add_child(_label("Service", 18, Color("#eceff1"), false))
	grid.add_child(service)
	body.add_child(grid)
	var submit := func():
		var r := req.duplicate()
		r.label = {"weight": int(weight.value), "service": Orders.SERVICES[service.selected]}
		main.act(r)
	body.add_child(_button("Print the label", submit, "do"))


func _pack(s: Sim, req: Dictionary) -> void:
	var p: Dictionary = s.pkg(req.package_id)
	var size: String = {"small": "a shoebox", "medium": "a microwave", "large": "a suitcase"}[Orders.box_for(p.weight)]
	body.add_child(_label("It's about the size of %s. Pick a box it fits in." % size, 17))
	var need := Orders.BOXES.find(Orders.box_for(p.weight))
	var row := _row()
	var note := _label("", 16, Color("#ffab91"))
	var paper_row := _row()
	for i in Orders.BOXES.size():
		var box: String = Orders.BOXES[i]
		var pick_box := func():
			if i < need:
				note.text = "It doesn't fit. Try a bigger one."
				return
			note.text = ""
			for ch in paper_row.get_children():
				ch.queue_free()
			var r := req.duplicate()
			r.box = box
			var g := DragSeq.new({
				"scenery": [{"look": "box", "rect": Rect2(330, 110, 220, 150), "label": "%s box" % box.capitalize()}],
				"items": [
					{"look": "bag", "at": Vector2(130, 190), "size": Vector2(90, 70), "to": Rect2(350, 130, 180, 110), "say": "Put their stuff in the box", "target": "Box"},
					{"look": "crumpled", "at": Vector2(80, 90), "size": Vector2(46, 46), "to": Rect2(340, 120, 200, 130), "say": "Stuff in packing paper (1 of 3)", "target": "Box"},
					{"look": "crumpled", "at": Vector2(150, 80), "size": Vector2(46, 46), "to": Rect2(340, 120, 200, 130), "say": "Stuff in packing paper (2 of 3)", "target": "Box"},
					{"look": "crumpled", "at": Vector2(220, 90), "size": Vector2(46, 46), "to": Rect2(340, 120, 200, 130), "say": "Stuff in packing paper (3 of 3)", "target": "Box"},
				],
			})
			g.finished.connect(func(_res): main.act(r))
			game = g
			sig = _signature(main.sim)
			paper_row.add_child(_mount(g))
		row.add_child(_grow(_button(box.capitalize() + " box", pick_box, "plain")))
	body.add_child(row)
	body.add_child(note)
	body.add_child(paper_row)


func _inbox(s: Sim) -> void:
	body.add_child(HSeparator.new())
	body.add_child(_label("Email", 20, Color("#ffca28")))
	if reading != null:
		body.add_child(_label("From %s: %s" % [reading.from, reading.subject], 17, Color("#ffe082")))
		body.add_child(_label(reading.body, 16))
		var back := func():
			reading = null
			sig = ""
		body.add_child(_button("Back to the inbox", back, "plain"))
		return
	var shown := 0
	for i in range(s.messages.size() - 1, -1, -1):
		var m: Dictionary = s.messages[i]
		if shown >= 6:
			break
		shown += 1
		var text := "%s%s: %s" % ["" if m.read else "NEW  ", m.from, m.subject]
		if m.kind == "web_order":
			body.add_child(_label(text + ("" if m.read else "  (open it above)"), 15))
		else:
			var open_it := func():
				m.read = true
				reading = m
				sig = ""
			body.add_child(_button(text, open_it, "plain"))
	if shown == 0:
		body.add_child(_label("Nothing in the inbox.", 16, Color("#90a4ae")))


# ---------------------------------------------------------------------------------------------------
# hands-on mini-games
# ---------------------------------------------------------------------------------------------------

## A button on the station: if the job has a hands-on part, play it here first; otherwise just do it.
func _start_or_play(req: Dictionary) -> void:
	var s: Sim = main.sim
	if s.can_start(req) != "":
		main.act(req)  # (shows why not)
		return
	if _game_for(s, req) != null:
		pending = req
		sig = ""
	else:
		main.act(req)


## Adds the mini-game for this step, if it has one. Returns whether it did.
func _play(s: Sim, req: Dictionary) -> bool:
	var g := _game_for(s, req)
	if g == null:
		return false
	game = g
	var mount := _mount(g)
	g.finished.connect(func(r: Dictionary):
		var rq := req.duplicate()
		for k in r:
			if k != "quality" or g.skill:
				rq[k] = r[k]
		pending = null
		main.act(rq))
	body.add_child(mount)
	return true


## Puts a mini-game in a half-resolution viewport so it comes out in chunky pixels like the rest of the game,
## with its words drawn sharp on top. Clicks and drags pass through to the game at its own coordinates.
func _mount(g: MiniGame) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(MiniGame.W, MiniGame.H)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.stretch_shrink = 2
	box.custom_minimum_size = Vector2(MiniGame.W, MiniGame.H)
	box.size = Vector2(MiniGame.W, MiniGame.H)
	box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var vp := SubViewport.new()
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	vp.handle_input_locally = true
	box.add_child(vp)
	g.scale = Vector2(0.5, 0.5)
	vp.add_child(g)
	holder.add_child(box)
	var layer := MiniGame.TextLayer.new()
	layer.game = g
	layer.size = Vector2(MiniGame.W, MiniGame.H)
	holder.add_child(layer)
	g.text_layer = layer
	return holder


func _game_for(s: Sim, req: Dictionary) -> MiniGame:
	var pk: Dictionary = s.perks
	var tz: float = pk.get("timing_zone", 1.0)  # (steady hands)
	var assist: float = pk.get("cut_assist", 0.0)  # (the straight-edge cutter)
	var j: Variant = s.job(req.get("job_id", -1))
	var p: Variant = s.pkg(req.get("package_id", -1))
	var c: Variant = s.cust(req.get("customer_id", -1))
	var table := {"look": "table", "rect": Rect2(30, 160, 200, 100), "label": "Table"}
	match req.type:
		"clear_jam":
			return DragSeq.new({
				"scenery": [{"look": "machine", "rect": Rect2(150, 60, 280, 160), "label": "Printer (door open)"}, {"look": "bin", "rect": Rect2(470, 170, 100, 100), "label": "Recycling"}],
				"items": [
					{"look": "crumpled", "at": Vector2(220, 140), "size": Vector2(54, 54), "to": Rect2(470, 160, 100, 110), "say": "Pull out the jammed sheets (1 of 3)", "target": "Recycling"},
					{"look": "crumpled", "at": Vector2(300, 115), "size": Vector2(54, 54), "to": Rect2(470, 160, 100, 110), "say": "Pull out the jammed sheets (2 of 3)", "target": "Recycling"},
					{"look": "crumpled", "at": Vector2(370, 160), "size": Vector2(54, 54), "to": Rect2(470, 160, 100, 110), "say": "Pull out the jammed sheets (3 of 3)", "target": "Recycling"},
				]})
		"load_paper":
			return DragSeq.new({
				"scenery": [{"look": "table", "rect": Rect2(30, 170, 170, 90), "label": "Paper shelf"}, {"look": "machine", "rect": Rect2(320, 50, 250, 120), "label": "Printer"}, {"look": "slot", "rect": Rect2(350, 180, 190, 60), "label": ""}],
				"items": [{"look": "ream", "at": Vector2(115, 150), "size": Vector2(120, 64), "to": Rect2(350, 175, 190, 70), "say": "Drag a ream into the tray", "target": "Paper tray"}]})
		"collect":
			var cards: bool = j != null and j.machine == "cards"
			return DragSeq.new({
				"scenery": [{"look": "machine", "rect": Rect2(30, 60, 250, 130), "label": "Card machine" if cards else "Printer output"}, {"look": "table", "rect": Rect2(370, 150, 200, 110), "label": "Your table"}],
				"items": [{"look": "box" if cards else "stack", "at": Vector2(155, 150), "size": Vector2(120, 80), "to": Rect2(370, 140, 200, 120), "say": "Grab the %s (#%d)" % ["box of cards" if cards else "stack", req.get("job_id", 0)], "target": "Your table"}]})
		"bag":
			var who: String = s.cust(j.customer_id).name if j != null and s.cust(j.customer_id) != null else ""
			var wide: bool = j != null and j.machine == "wide"
			return DragSeq.new({
				"scenery": [table, {"look": "bag", "rect": Rect2(380, 100, 150, 160), "label": "Bag"}],
				"items": [
					{"look": "stack" if not wide else "box", "at": Vector2(130, 190), "size": Vector2(110, 70) if not wide else Vector2(150, 40), "to": Rect2(380, 100, 150, 160), "say": "Put it in the bag", "target": "Bag"},
					{"look": "label", "at": Vector2(130, 90), "size": Vector2(130, 30), "label": "%s #%d" % [who, req.get("job_id", 0)], "to": Rect2(390, 150, 130, 60), "say": "Stick their name on it", "target": "Bag"},
				]})
		"weigh":
			return DragSeq.new({
				"scenery": [table, {"look": "scale", "rect": Rect2(360, 200, 200, 50), "label": "Scale"}],
				"items": [{"look": "box", "at": Vector2(130, 170), "size": Vector2(110, 80), "to": Rect2(370, 110, 180, 130), "say": "Put it on the scale", "target": "Scale"}],
				"reading": str(p.weight if p != null else 1)})
		"scan_dropoff":
			return DragSeq.new({
				"scenery": [{"look": "box", "rect": Rect2(300, 110, 240, 150), "label": "Their package"}, {"look": "barcode", "rect": Rect2(350, 150, 140, 60), "label": ""}],
				"items": [{"look": "scanner", "at": Vector2(110, 120), "size": Vector2(80, 56), "to": Rect2(340, 130, 170, 90), "say": "Scan the barcode", "target": "Barcode"}]})
		"bin":
			return DragSeq.new({
				"scenery": [table, {"look": "bin", "rect": Rect2(400, 120, 160, 140), "label": "Outbound bin"}],
				"items": [{"look": "box", "at": Vector2(130, 170), "size": Vector2(110, 80), "to": Rect2(400, 110, 160, 150), "say": "Into the outbound bin", "target": "Bin"}]})
		"help_self_serve":
			return DragSeq.new({
				"scenery": [{"look": "copier", "rect": Rect2(320, 80, 250, 170), "label": "Self-serve copier"}],
				"items": [{"look": "stack", "at": Vector2(120, 180), "size": Vector2(110, 70), "to": Rect2(350, 90, 190, 70), "say": "Set their originals in the feeder", "target": "Feeder"}]})
		"finish":
			if j == null:
				return null
			match j.spec.finishing:
				"staple":
					return TimingBar.new({"style": "staple", "hits": clampi(2 + j.spec.copies / 25, 2, 5), "zone": Cfg.MINIGAMES.staple.zone * tz * pk.get("staple_zone", 1.0), "speed": Cfg.MINIGAMES.staple.speed, "ramp": Cfg.MINIGAMES.staple.ramp, "near_miss": Cfg.MINIGAMES.staple.near_miss})
				"cut":
					return CutLine.new({"mode": "cut", "cuts": 2, "assist": assist, "tolerance": Cfg.MINIGAMES.cut_tolerance, "label": str(j.spec.item).to_upper()})
				"laminate":
					return TimingBar.new({"style": "laminate", "hits": clampi(j.sheets, 2, 4), "zone": Cfg.MINIGAMES.laminate.zone * tz, "speed": Cfg.MINIGAMES.laminate.speed})
			return null
		"trim":
			return CutLine.new({"mode": "trim", "cuts": 2, "assist": assist, "tolerance": Cfg.MINIGAMES.cut_tolerance})
		"roll":
			return RollUp.new()
		"grommets":
			return TimingBar.new({"style": "grommet", "hits": 4, "zone": Cfg.MINIGAMES.grommet.zone * tz, "speed": Cfg.MINIGAMES.grommet.speed})
		"press":
			var widen: float = pk.get("press_zone", 1.0)
			var half: float = 0.09 * widen
			return HoldRelease.new({"style": "press", "presses": mini(j.spec.copies, 3) if j != null else 1, "zone": [0.71 - half, 0.71 + half], "steady": widen > 1.0})
		"take_photo":
			return Shutter.new({"steady": pk.get("photo_steady", false)})
		"cut_photos":
			return CutLine.new({"mode": "photo", "cuts": 2, "assist": assist, "tolerance": Cfg.MINIGAMES.photo_cut_tolerance})
		"shred":
			return Shredder.new({"bundles": clampi((p.weight if p != null else 8) / 2, 3, 10), "heat": 0.3 * pk.get("shred_heat", 1.0)})
		"tape":
			return CutLine.new({"mode": "tape", "cuts": 1, "tolerance": Cfg.MINIGAMES.tape_tolerance})
		"fix_copier":
			return TimingBar.new({"style": "whack", "hits": 3, "zone": Cfg.MINIGAMES.whack.zone * tz, "speed": Cfg.MINIGAMES.whack.speed})
		"fix_card_reader":
			return HoldRelease.new({"style": "reset", "no_over": true, "zone": [0.6, 1.0], "thing": "Card reader", "say": "Hold the reset button until it's in the green"})
		"restart_router":
			return HoldRelease.new({"style": "reset", "no_over": true, "zone": [0.6, 1.0], "thing": "Router", "say": "Hold the power button until it's in the green"})
		"ring_up", "manual_ring_up":
			# The register works out the total and the change; you just take the money.
			var due := s.amount_due()
			var total := {"look": "register", "rect": Rect2(330, 40, 240, 80), "label": "Total %s" % Lines.money(due)}
			if c != null and c.pays == "cash":
				var given := Sim.cash_given(due)
				var change := given - due
				var screen := total.duplicate()
				screen.label = "Total %s. Change %s" % [Lines.money(due), Lines.money(change)]
				var items: Array = [{"look": "cash", "label": Lines.money(given), "at": Vector2(120, 210), "size": Vector2(110, 54), "to": Rect2(340, 150, 220, 110), "say": "Put their %s in the drawer" % Lines.money(given), "target": "Drawer", "pop": "Ka-ching"}]
				if change > 0:
					items.append({"look": "cash", "label": Lines.money(change), "at": Vector2(450, 205), "size": Vector2(90, 46), "to": Rect2(30, 60, 200, 110), "say": "Hand them their %s change" % Lines.money(change), "target": "Their hand", "pop": "Thanks"})
				return DragSeq.new({"scenery": [screen, {"look": "slot", "rect": Rect2(340, 150, 220, 110)}, {"look": "hand", "rect": Rect2(30, 60, 200, 110), "label": "Their hand"}], "items": items})
			if req.type == "manual_ring_up":
				return DragSeq.new({
					"scenery": [total, {"look": "machine", "rect": Rect2(360, 150, 180, 100), "label": "Card imprinter (the old way)"}],
					"items": [{"look": "card", "at": Vector2(120, 200), "size": Vector2(96, 60), "to": Rect2(360, 140, 180, 120), "say": "Run their card through the imprinter", "target": "Imprinter", "pop": "Ka-chunk"}]})
			return DragSeq.new({
				"scenery": [total, {"look": "reader", "rect": Rect2(390, 150, 120, 110), "label": "Card reader"}],
				"items": [{"look": "card", "at": Vector2(120, 200), "size": Vector2(96, 60), "to": Rect2(380, 140, 140, 130), "say": "Tap their card on the reader", "target": "Reader", "pop": "Beep. Approved"}]})
	return null
