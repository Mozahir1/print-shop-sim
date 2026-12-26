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
var theirs: ProgressBar = null  # someone else's, while you wait for the spot
var body: VBoxContainer
var holding: Dictionary = {}  # {bar, req, t}
var turn_away_armed := false
var computer: Computer = null  # the computer's screen, while you're at it
var pc := Computer.fresh_state()  # what's open on it (survives rebuilds, and walking away mid-form)
var game: MiniGame = null  # the hands-on job being played, if any
var pending: Variant = null  # a chore or job picked from this station's buttons, being played before it starts


func _ready() -> void:
	custom_minimum_size = Vector2(640, 0)
	add_theme_stylebox_override("panel", Art.panel_style(1.0, 18))
	visible = false


func open(st: String) -> void:
	station = st
	sig = ""
	pending = null
	turn_away_armed = false
	visible = true
	# The computer's a whole screen; everything else is a panel.
	var pc_open := st == "computer"
	custom_minimum_size = Vector2.ZERO if pc_open else Vector2(640, 0)
	position = Vector2(48, 78) if pc_open else Vector2(170, 92)
	add_theme_stylebox_override("panel", Art.panel_style(1.0, 12 if pc_open else 18))
	if pc_open:
		pc.app = ""
		pc.step = ""
	_rebuild()
	reset_size()


var service := ""  # the shipping service you've picked, and for which package (kept if the panel rebuilds)
var service_for := -1


var reply := {}  # what a customer just said back to you (Sim.reply), until you move on


func close() -> void:
	reply = {}
	# Walking away once it says "Done": it's done.
	if game != null and is_instance_valid(game) and game.is_over() and not game.sent:
		game.hand_over()
	visible = false
	station = ""
	holding = {}
	pending = null
	game = null
	computer = null
	for ch in get_children():
		ch.queue_free()  # (so the next station doesn't open at this one's size)


func _process(dt: float) -> void:
	if not visible:
		return
	var s: Sim = main.sim
	if s == null:
		return
	if station == "computer":
		Computer.route(s, pc)
	var now := _signature(s)
	if now != sig:
		_rebuild()
	if size != get_combined_minimum_size():
		reset_size()  # (shrink back after something bigger, like the computer)
	if computer != null:
		computer.live(s)
		return
	if status_label:
		status_label.text = _status(s)
	if theirs != null:
		theirs.value = 100.0 * s.progress_at(station)
	if progress and s.task != null:
		progress.value = 100.0 * s.task.elapsed / maxf(0.01, s.task.duration)
	if not holding.is_empty():
		holding.t += dt
		holding.bar.value = 100.0 * holding.t / HOLD_SECONDS
		if holding.t >= HOLD_SECONDS:
			var req: Dictionary = holding.req
			holding = {}
			main.act(req)


## Who's in the spot you need here, or "".
func _in_your_spot(s: Sim) -> String:
	if s.task != null or station == "door":
		return ""
	var step := s.current_step()
	if step.get("station", "") == station:
		return s._no_spot(s._req_for(step))
	return s.full_at(station) if s.no_room(station) else ""


func _signature(s: Sim) -> String:
	var parts := [station, s.task.type if s.task != null else "", pc.app if station == "computer" else "", pending]
	var step := s.current_step()
	parts.append(step.get("type", ""))
	parts.append(_in_your_spot(s))
	# While a hands-on job is being played, only a change of step rebuilds (so it isn't reset under your hands).
	if game != null and is_instance_valid(game) and not game.sent:
		return str(parts)
	if station == "computer":
		return str(parts) + Computer.signature(s, pc)
	parts.append(str(s.workflow.get("customer_id", -1)) + "/" + str(s.workflow.get("job_id", -1)) if s.workflow != null else "")
	for o in s.offers(station):
		parts.append(o.label + str(o.get("why", "")))
	if station == "door":
		parts.append(s.closed)
	if station == "counter":
		parts.append(reply.get("text", ""))
		var c: Variant = s.talking()
		if step.get("type", "") == "respond" and c != null:  # (what you can offer them changed)
			parts.append([c.refused_ss, c.choices, s.copier.status])
	return str(parts)


# ---------------------------------------------------------------------------------------------------
# building blocks
# ---------------------------------------------------------------------------------------------------

func _label(text: String, size := 18, color := Color("#f2efe6"), wrap := true) -> Label:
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
	theirs = null
	computer = null
	status_label = null
	if station == "computer":
		Computer.route(s, pc)
		computer = Computer.new()
		add_child(computer)
		computer.setup(self, pc)
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	add_child(v)
	var head := _row()
	head.add_child(_grow(_label(Sim.STATION_LABEL.get(station, "Door"), 24, Color("#f2cf5b"), false)))
	head.add_child(_button("Close (Esc)", func(): main.close_panel(), "plain"))
	v.add_child(head)
	status_label = _label(_status(s), 16, Color("#c8c6d0"))
	v.add_child(status_label)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	v.add_child(body)
	if station == "counter" and not reply.is_empty():
		body.add_child(_label("%s: \"%s\"" % [reply.name, reply.text], 20, Color("#f2a65a") if reply.no else Color("#f2cf5b")))
		body.add_child(_label(reply.result, 16))
		body.add_child(HSeparator.new())
	# Busy: just the progress.
	if s.task != null:
		var doing := "%s..." % str(s.task.doing).capitalize()
		if s.task.type in Sim.CHECKOUT:
			var who: Variant = s.cust(s.task.get("customer_id", -1))
			doing = "Checking out %s" % who.name if who != null else "Checking out"
			if s.amount_due() > 0 and s.task.type != "hand_over":
				doing += "   %s" % Lines.money(s.amount_due())
		body.add_child(_label(doing, 20))
		progress = ProgressBar.new()
		progress.custom_minimum_size = Vector2(0, 26)
		progress.show_percentage = false
		body.add_child(progress)
		return
	game = null
	if pending != null:
		var preq: Dictionary = pending
		body.add_child(_label(s.step_def(preq.type).get("hint", preq.type), 20, Color("#f7f5ee")))
		_play(s, preq)
		var cancel := func():
			pending = null
			sig = ""
		body.add_child(_button("Never mind", cancel, "plain"))
		return
	var step := s.current_step()
	var here: bool = not step.is_empty() and step.station == station
	var who := _in_your_spot(s)
	if who != "":
		body.add_child(_label("%s You're next." % who, 20, Color("#f2cf5b")))
		_their_progress()
		if here and s.set_aside == null and s.can_set_aside():
			body.add_child(_label("Or go do something else. Whoever's free will pick this up.", 15, Color("#c8c6d0")))
		return
	if here:
		_build_step(s, step)
	elif not step.is_empty():
		body.add_child(_label("You're in the middle of something: %s." % s.workflow_label().to_lower(), 17, Color("#f2a65a")))
		body.add_child(_button("Go: %s (%s)" % [step.hint, Sim.STATION_LABEL[step.station]], func(): main.go_to(step.station), "plain"))
	if station == "door":
		if s.closed:
			body.add_child(_label("It's after 5:00. You can go home.", 18))
			var undone := s.left_undone()
			if not undone.is_empty():
				body.add_child(_label("Still undone: " + ", ".join(undone), 16, Color("#ef8a7d")))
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
				body.add_child(_label(o.why, 14, Color("#9a97a8")))
	if not here and others.is_empty() and station != "door":
		body.add_child(_label("Nothing to do here right now.", 18, Color("#9a97a8")))


## How far along whoever's in your spot is.
func _their_progress() -> void:
	theirs = ProgressBar.new()
	theirs.custom_minimum_size = Vector2(0, 26)
	theirs.show_percentage = false
	body.add_child(theirs)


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
			line += "\nCard machine: " + ("making #%d, %d min left" % [cm.current, Cfg.shown_minutes(cm.left)] if cm.current != -1 else "idle")
			return line
		"finishing":
			var wm: Dictionary = s.machines.wide
			return "Wide-format printer: " + ("printing #%d, %d min left" % [wm.current, Cfg.shown_minutes(wm.left)] if wm.current != -1 else "idle")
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
	body.add_child(_label(step.hint, 20, Color("#f7f5ee")))
	if step.type != "pack" and _play(s, req):
		_alts(s, step, req)
		return
	match step.type:
		"talk":
			body.add_child(_button("Hear them out", func(): main.open_dialogue(), "do"))
		"respond":
			_respond(s, req)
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
			body.add_child(_label("The copies came out smudged.", 17, Color("#f2a65a")))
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
	body.add_child(_label("Letting go just pauses it.", 14, Color("#9a97a8")))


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
	var lines := s.order_lines(c)
	if lines.is_empty():
		lines = s.request_lines(c)
	var t := "They said: " + " ".join(lines)
	body.add_child(_label(t, 16, Color("#7fb0e3")))


## Who's in front of you, what they said, and what you could answer, each with what it costs and when it'd be done.
func _respond(s: Sim, req: Dictionary) -> void:
	var c: Dictionary = s.cust(req.customer_id)
	var q := s.quote_for(c)
	var scene := s.scene_of(c)
	var who := _row()
	who.add_theme_constant_override("separation", 14)
	who.add_child(main.cards.face(main.world.sheet_of(c), 84))
	var said := VBoxContainer.new()
	said.add_theme_constant_override("separation", 3)
	said.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(said)
	var name := _row()
	name.add_child(_label(c.name + (" (%s)" % Person.words(Person.of(c)) if not Person.of(c).traits.is_empty() else ""), 19, Color("#f2cf5b"), false))
	name.add_child(_label({"fine": "", "annoyed": "is getting annoyed", "angry": "is angry"}.get(c.stage, ""), 16, Color("#ef8a7d") if c.stage == "angry" else Color("#f2a65a"), false))
	if c.get("regular", "") != "":
		for i in Cfg.REGULARS.hearts:
			name.add_child(main.cards_icon("icon_heart" if i < c.hearts else "icon_heart_empty", 24))
	said.add_child(name)
	# (just what they need: you've heard the rest, and "What was that?" says it all again)
	var need := s.order_lines(c)
	var words := _label("\"%s\"" % " ".join(need if not need.is_empty() else s.request_lines(c)), 16, Color("#f2efe6"))
	words.custom_minimum_size.x = 500
	said.add_child(words)
	body.add_child(who)
	var choices: Array = []  # [what, the small print, choice, kind]
	var note := ""
	if scene == "missing_order":
		var j: Dictionary = s.job(c.job_id)
		note = "Order #%d isn't ready. It's %s." % [j.id, {"new": "not entered", "unread": "still in the inbox", "entered": "not sent", "queued": "waiting to print", "printing": "printing", "printed": "printed, not collected", "collected": "not finished", "finished": "not bagged"}.get(j.status, j.status)]
		choices = [["Rush it", "They wait while you finish it", "rush", "do"], ["Refund it", "Say sorry", "turn_away", "dont"]]
	elif Sim.is_print_kind(c.kind):
		_needs(c)
		var late: bool = c.need_by != null and not q.tomorrow and q.standard_ready_at > c.need_by
		var when := "Ready tomorrow by %s" % Lines.clock(q.morning_at) if q.tomorrow else "Ready by %s%s" % [Lines.clock(q.standard_ready_at), ", too late" if late else ""]
		choices.append(["Take it  %s" % Lines.money(q.standard.total), when, "take", "do" if not late else "plain"])
		if q.rush != null:
			var tight: bool = c.need_by != null and q.rush_ready_at > c.need_by
			choices.append(["Rush it  %s" % Lines.money(q.rush.total), "Ready by %s%s" % [Lines.clock(q.rush_ready_at), ", too late" if tight else ""], "rush", "do" if not tight else "plain"])
		if q.self_serve_cents != null:
			choices.append(["Self-serve  %s" % Lines.money(q.self_serve_cents), "They do it, and save %s" % Lines.money(maxi(0, q.standard.total - q.self_serve_cents)), "self_serve", "do"])
		elif c.refused_ss:
			choices.append(["Self-serve", "They said no", "", "plain"])
		choices.append(["Turn away", "", "turn_away", "dont"])
		if q.behind != null:
			note = "You're behind on order #%d." % q.behind.id
		elif q.standard.fee > 0:
			note = "The price has a %s service fee in it: it's a small order." % Lines.money(q.standard.fee)
		if Person.much(Person.of(c), "cheap") > 0.0 and (q.rush != null or q.standard.fee > 0):
			note = (note + " They may not pay extra.").strip_edges()
	else:
		var small := ""
		if c.kind == "ship":
			small = "Pack it here, then they pay"
		elif c.kind == "passport_photos":
			small = Lines.money(Cfg.PASSPORT_CENTS)
		elif c.kind == "shredding":
			small = Lines.money(c.weight * Cfg.SHRED_PER_LB)
		choices = [[{
			"ship": "Ship it", "dropoff": "Take the drop-off", "package_pickup": "Get their package", "shredding": "Shred it",
			"order_pickup": "Get their order", "self_serve_help": "Help them", "complaint": "Make it right", "passport_photos": "Take their photo",
		}.get(c.kind, "Help them"), small, "take", "do"], ["Turn away", "", "turn_away", "dont"]]
	if note != "":
		body.add_child(_label(note, 15, Color("#c8c6d0")))
	var row := _row()
	for ch in choices:
		var r := req.duplicate()
		r.choice = ch[2]
		var words2: String = ch[0] + ("\n" + ch[1] if ch[1] != "" else "")
		var b: Button
		if ch[2] == "turn_away" and not main.turned_away_once:
			b = _button(words2, func(): pass, ch[3])
			b.pressed.connect(func():
				if turn_away_armed:
					main.turned_away_once = true
					main.act(r)
				else:
					turn_away_armed = true
					b.text = "Really?")
		elif ch[2] == "":
			b = _button(words2, func(): pass, ch[3], false)
		else:
			b = _act_button(words2, r, ch[3])
		b.custom_minimum_size = Vector2(0, 66)
		b.add_theme_font_size_override("font_size", 16)
		row.add_child(_grow(b) if ch[2] != "turn_away" else b)
	body.add_child(row)
	var ig := req.duplicate()
	ig.choice = "ignore"
	var small_row := _row()
	small_row.add_child(_grow(_button("What was that?", func(): main.ask_again(), "plain")))
	small_row.add_child(_grow(_act_button("Ignore them", ig, "ignore")))
	body.add_child(small_row)


## A print job at a glance: how many, on what, and when it's for.
func _needs(c: Dictionary) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.button_style(Color("#4c4158")))
	var row := _row()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	for icon in [c.spec.media, c.spec.color, c.spec.finishing]:
		if icon != "none":
			row.add_child(main.cards_icon("icon_" + icon, 40))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.add_child(_label(Orders.describe_quantity(c.spec), 18, Color("#f2efe6"), false))
	v.add_child(_label("Needed by %s" % Lines.clock(c.need_by) if c.need_by != null else "Tomorrow is fine", 15, Color("#f2cf5b"), false))
	row.add_child(v)
	body.add_child(p)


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
		body.add_child(_label("The shelf's empty.", 16, Color("#ef8a7d")))


## The one thing that matters about shipping: which service. What they said, and what each one costs them.
func _label_form(s: Sim, req: Dictionary) -> void:
	var p: Dictionary = s.pkg(req.package_id)
	var c: Variant = s.cust(req.customer_id)
	body.add_child(_label("The scale reads %d lb. How should it go?" % p.weight, 17, Color("#c8c6d0")))
	if c != null:
		_transcript(s, c)
	var skilled: bool = s.perks.get("auto_label", false)
	if service_for != p.id:
		service_for = p.id
		service = p.service if skilled else ""
	var submit := func():
		var r := req.duplicate()
		r.service = service
		main.act(r)
	var print_it := _button("Print the label", submit, "do", service != "")
	var kinds := []
	for k in Orders.SERVICES:
		kinds.append([k, k, "%s\n%s" % [Orders.SERVICE_LABEL[k], Lines.money(Orders.ship_quote(p.weight, k).total)]])
	var pick := func(id):
		service = id
		print_it.disabled = false
	var tiles := Computer.tiles(kinds, service, pick, 150)
	body.add_child(tiles)
	if skilled:
		body.add_child(_label("Picked for you (Label pro skill).", 15, Color("#a3d07a")))
	body.add_child(print_it)


func _pack(s: Sim, req: Dictionary) -> void:
	var p: Dictionary = s.pkg(req.package_id)
	var size: String = {"small": "a shoebox", "medium": "a microwave", "large": "a suitcase"}[Orders.box_for(p.weight)]
	body.add_child(_label("It's about the size of %s. Pick a box it fits in." % size, 17))
	var need := Orders.BOXES.find(Orders.box_for(p.weight))
	var row := _row()
	var note := _label("", 16, Color("#ef8a7d"))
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
				"weed":
					return Peel.new({"color": j.spec.color, "seed": j.id})
				"coil":
					return WindCoil.new({"books": clampi(j.spec.copies / 2, 1, 2)})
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
			return Shutter.new({"steady": pk.get("photo_steady", false), "sheet": main.world.sheet_of(c) if c != null else Art.tex("person_0")})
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
	return null
