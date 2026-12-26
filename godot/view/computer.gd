class_name Computer
extends Control
## The shop computer: a little desktop with app icons down the left and one window on the right.
##   Orders   every open order, and the order form (icon tiles, no menus)
##   Email    the inbox; web orders are taken from here
##   Web      your shop's review page
##   Devices  printers, the card reader, the Wi-Fi: how they're doing, and the resets
## The station panel builds one of these when you sit down, and rebuilds it when something changes. What has to
## outlive a rebuild (the open app, the email you're reading, a half-filled form) is in `st`, which the panel keeps.

const SIZE := Vector2(860, 600)
const APPS := [["orders", "Orders"], ["email", "Email"], ["web", "Web"], ["devices", "Devices"]]
const INK := Color("#2b2333")
const SOFT := Color("#6e6a7c")
const BAD := Color("#c9474f")
const GOOD := Color("#3a6b3a")

const PAPER_TILE := {
	"letter": "Letter", "legal": "Legal", "tabloid": "11x17", "cardstock": "Cardstock",
	"business_card": "Biz cards", "large_format": "24x36", "banner": "Banner", "transfer": "T-shirt", "sticker": "Stickers",
}

var panel: StationPanel
var main: Node
var st: Dictionary
var body: VBoxContainer  # the open window's contents
var buttons := {}  # name -> Button, so tests can press what a person would
var badges := {}  # app -> Label
var glows := {}  # app -> Panel, lit on the app to open next
var clock: Label
var progress: ProgressBar
var taken: ProgressBar = null  # whoever's on it instead of you
var marks := {}  # order form row -> its check mark


static func fresh_state() -> Dictionary:
	return {"app": "", "mail": -1, "draft": {}, "step": ""}


## Opens the app the job you're on needs, once per step (so you can still look around).
static func route(s: Sim, state: Dictionary) -> void:
	var step := s.current_step()
	var key := ""
	if step.get("station", "") == "computer":
		key = "%s/%s" % [step.type, s.workflow.get("job_id", -1)]
	if key == state.step:
		return
	state.step = key
	match step.get("type", "") if key != "" else "":
		"enter_order", "send_job":
			state.app = "orders"
		"open_message":
			state.app = "email"
			state.mail = s.workflow.get("message_id", -1)


## What the open window shows, boiled down: the panel rebuilds when this changes. (Not new mail while you're on the
## order form: badges update live, so nothing resets under your hands.)
static func signature(s: Sim, state: Dictionary) -> String:
	var parts := [state.app, state.mail, s.workflow == null, s.workflow.get("job_id", -1) if s.workflow != null else -1]
	match state.app:
		"orders":
			if s.current_step().get("type", "") != "enter_order":
				for n in s.notes():
					parts.append(str(n.job_id) + n.next)
		"email":
			for m in s.messages:
				parts.append([m.id, m.read])
		"web":
			parts.append([s.reviews.size(), s.wifi.down])
		"devices":
			parts.append([s.printer.status, s.printer.queue.size(), s.machines.cards.current, s.machines.wide.current, s.card_reader, s.wifi.down, s.wifi.restarting])
	return str(parts)


# ---------------------------------------------------------------------------------------------------
# the desktop
# ---------------------------------------------------------------------------------------------------

func setup(p: StationPanel, state: Dictionary) -> void:
	panel = p
	main = p.main
	st = state
	custom_minimum_size = SIZE
	clip_contents = true
	var s: Sim = main.sim
	var wall := TextureRect.new()
	wall.texture = Art.tex("ui_wallpaper")
	wall.stretch_mode = TextureRect.STRETCH_TILE
	wall.size = SIZE
	add_child(wall)
	for i in APPS.size():
		_app_icon(APPS[i][0], APPS[i][1], Vector2(8, 10 + i * 112))
	_taskbar()
	if panel._in_your_spot(s) != "":
		_taken(s)
	elif st.app != "":
		_window(s)
	live(s)


## Someone else is on it: who, and how long they'll be.
func _taken(s: Sim) -> void:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _card_style(Color("#f2efe6")))
	box.position = Vector2(220, 200)
	box.custom_minimum_size = Vector2(500, 150)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)
	v.add_child(_text("%s You're next." % s.full_at("computer"), 22))
	taken = ProgressBar.new()
	taken.custom_minimum_size = Vector2(0, 24)
	taken.show_percentage = false
	v.add_child(taken)
	v.add_child(_text("Or do something else, and whoever's free will pick this up.%s" % ("" if s.perks.has("room_computer") else " A second computer would help."), 16, SOFT, 480))
	add_child(box)


func _app_icon(app: String, title: String, at: Vector2) -> void:
	var glow := Panel.new()
	var lit := StyleBoxFlat.new()
	lit.bg_color = Color(0.95, 0.81, 0.36, 0.25)
	lit.border_color = Color("#f2cf5b")
	lit.set_border_width_all(4)
	glow.add_theme_stylebox_override("panel", lit)
	glow.position = at
	glow.size = Vector2(100, 108)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)
	glows[app] = glow
	var b := Button.new()
	b.text = title
	b.icon = Art.icon(app)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.focus_mode = Control.FOCUS_NONE
	b.position = at
	b.size = Vector2(100, 100)
	b.add_theme_font_size_override("font_size", 15)
	var on: bool = st.app == app
	for state in ["normal", "hover", "pressed"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1, 1, 1, 0.22 if on else (0.14 if state != "normal" else 0.0))
		box.set_content_margin_all(8)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(func(): open_app(app))
	add_child(b)
	buttons["app:" + app] = b
	var badge := _text("", 13, Color.WHITE)
	badge.position = at + Vector2(68, 2)
	badge.custom_minimum_size = Vector2(24, 22)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_theme_stylebox_override("normal", Art.button_style(Color("#c9474f")))
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(badge)
	badges[app] = badge


func _taskbar() -> void:
	var bar := ColorRect.new()
	bar.color = INK
	bar.position = Vector2(0, SIZE.y - 38)
	bar.size = Vector2(SIZE.x, 38)
	add_child(bar)
	clock = _text("", 15, Color("#f2efe6"))
	clock.position = Vector2(12, SIZE.y - 30)
	add_child(clock)
	var away := Button.new()
	away.text = "Step away (Esc)"
	Art.style_button(away, Color("#6e6a7c"))
	away.focus_mode = Control.FOCUS_NONE
	away.add_theme_font_size_override("font_size", 14)
	away.position = Vector2(SIZE.x - 152, SIZE.y - 36)
	away.size = Vector2(146, 34)
	away.pressed.connect(func(): main.close_panel())
	add_child(away)
	buttons["away"] = away


func open_app(app: String) -> void:
	st.app = app
	panel.pending = null
	if app == "email":
		# Straight to the first web order nobody's taken, if there is one.
		for m in main.sim.messages:
			if m.kind == "web_order" and not m.read:
				st.mail = m.id
				break
	panel.sig = ""


## Called every frame: the clock, the badges, the progress bar, and the glow on the app to open next.
func live(s: Sim) -> void:
	if taken != null:
		taken.value = 100.0 * s.progress_at("computer")
	clock.text = "%s   Day %d%s" % [Lines.clock(s.time), s.day, "   No internet" if s.wifi.down else ""]
	var counts := {"orders": 0, "email": 0, "web": 0, "devices": 0}
	for o in s.offers("computer"):
		if o.req.type in ["enter_order", "send_job"]:
			counts.orders += 1
	for m in s.messages:
		if not m.read:
			counts.email += 1
	for r in s.reviews:
		if not r.seen:
			counts.web += 1
	counts.devices = (1 if s.card_reader == "down" else 0) + (1 if s.wifi.down and not s.wifi.restarting else 0)
	var next := _next_app(s)
	for app in badges:
		badges[app].visible = counts[app] > 0
		badges[app].text = str(counts[app])
		glows[app].visible = app == next and st.app != app
		glows[app].modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 200.0)
	if progress != null and s.task != null:
		progress.value = 100.0 * s.task.elapsed / maxf(0.01, s.task.duration)


func _next_app(s: Sim) -> String:
	var sug := s.suggested()
	if sug.get("station", "") != "computer":
		return ""
	return {"enter_order": "orders", "send_job": "orders", "open_message": "email", "fix_card_reader": "devices", "restart_router": "devices"}.get(sug.action.get("type", ""), "")


func _window(s: Sim) -> void:
	var w := PanelContainer.new()
	w.add_theme_stylebox_override("panel", Art.window_style())
	w.position = Vector2(116, 8)
	w.custom_minimum_size = Vector2(736, 546)
	add_child(w)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	w.add_child(v)
	# title bar
	var bar := PanelContainer.new()
	var blue := StyleBoxFlat.new()
	blue.bg_color = Color("#2e4a7a")
	blue.content_margin_left = 10
	bar.add_theme_stylebox_override("panel", blue)
	var row := HBoxContainer.new()
	bar.add_child(row)
	var title := ""
	for a in APPS:
		if a[0] == st.app:
			title = a[1]
	var t := _text(title, 16, Color("#f2efe6"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	var x := Button.new()
	x.text = " x "
	Art.style_button(x, Color("#c9474f"))
	x.focus_mode = Control.FOCUS_NONE
	x.add_theme_font_size_override("font_size", 13)
	x.pressed.connect(func():
		st.app = ""
		panel.pending = null
		panel.sig = "")
	row.add_child(x)
	buttons["x"] = x
	v.add_child(bar)
	var pad := MarginContainer.new()
	for side in ["left", "right"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	for side in ["top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 8)
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pad)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 7)
	pad.add_child(body)
	if s.task != null:
		_busy(s)
		return
	match st.app:
		"orders":
			_orders(s)
		"email":
			_email(s)
		"web":
			_web(s)
		"devices":
			_devices(s)


func _busy(s: Sim) -> void:
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	var t := _text("%s..." % str(s.task.doing).capitalize(), 22, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 26)
	progress.show_percentage = false
	body.add_child(progress)


# ---------------------------------------------------------------------------------------------------
# building blocks
# ---------------------------------------------------------------------------------------------------

func _text(text: String, size := 16, color := INK, wrap := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap, 0)
	return l


func _button(name: String, text: String, cb: Callable, color := Color("#5f9e4a"), icon := "") -> Button:
	var b := Button.new()
	b.text = text
	if icon != "":
		b.icon = Art.icon(icon)
	Art.style_button(b, color)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	buttons[name] = b
	return b


## A button for something the sim offers here: greyed out, with the reason, when it can't be done now.
func _offer(name: String, text: String, req: Dictionary, icon := "") -> Control:
	var v := VBoxContainer.new()
	var b := _button(name, text, func(): panel._start_or_play(req), Color("#5f9e4a"), icon)
	v.add_child(b)
	var why: String = main.sim.can_start(req)
	if why != "":
		b.disabled = true
		v.add_child(_text(why, 13, SOFT, 260))
	return v


func _scroll(inner: Control, size: Vector2) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size = size
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(inner)
	return sc


## A row of picture tiles, one picked at a time (the picked one's yellow). items: [[id, icon, label]].
static func tiles(items: Array, selected: Variant, on_pick: Callable, width := 84.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var group := ButtonGroup.new()
	for it in items:
		var id: Variant = it[0]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = str(id) == str(selected)
		b.text = it[2]
		b.icon = Art.icon(it[1])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(width, 84)
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_stylebox_override("normal", _tile_style(Color("#c8c6d0")))
		b.add_theme_stylebox_override("hover", _tile_style(Color("#e6e1d3")))
		b.add_theme_stylebox_override("pressed", _tile_style(Color("#f2cf5b")))
		b.add_theme_stylebox_override("hover_pressed", _tile_style(Color("#f2cf5b")))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, INK)
		b.set_meta("id", id)
		b.pressed.connect(func(): on_pick.call(id))
		row.add_child(b)
	return row


static func _tile_style(color: Color) -> StyleBox:
	var sb := Art.button_style(color)
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	sb.content_margin_top = 5
	sb.content_margin_bottom = 4
	return sb


# ---------------------------------------------------------------------------------------------------
# Orders
# ---------------------------------------------------------------------------------------------------

func _orders(s: Sim) -> void:
	var step := s.current_step()
	match step.get("type", ""):
		"enter_order":
			_order_form(s, s._req_for(step))
			return
		"send_job":
			_send(s, s._req_for(step))
			return
	var notes := s.notes()
	if notes.is_empty():
		body.add_child(_text("No open orders.", 18, SOFT))
		return
	var offers := {}
	for o in s.offers("computer"):
		if o.req.type in ["enter_order", "send_job"]:
			offers[o.req.job_id] = o.req
		elif o.req.type == "open_message":
			offers[s.msg(o.req.message_id).job_id] = o.req
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	for n in notes:
		var j: Dictionary = s.job(n.job_id)
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _card_style(Color("#fbe8a0") if n.rank == 1 else Color("#e6e1d3")))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		row.add_child(_picture(j.spec.media))
		var wide := 480.0 if offers.has(j.id) else 610.0
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.add_child(_text(n.text, 15, INK, wide))
		v.add_child(_text(n.next, 14, BAD if n.late else (SOFT if n.done else GOOD), wide))
		row.add_child(v)
		if offers.has(j.id):
			row.add_child(_offer("order:%d" % j.id, {"new": "Enter it", "entered": "Send it"}.get(j.status, "Take it"), offers[j.id]))
		list.add_child(card)
	body.add_child(_scroll(list, Vector2(700, 480)))


func _card_style(color: Color) -> StyleBox:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = Color("#9a97a8")
	b.set_border_width_all(2)
	b.set_content_margin_all(7)
	return b


func _picture(name: String) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Art.icon(name)
	t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	return t


## One row per thing to pick, with what the customer said about it right beside it. Nothing's picked for you (unless
## it's a web order or you have the Order entry skill), so an unchecked row is one you still have to do.
func _order_form(s: Sim, req: Dictionary) -> void:
	var j: Dictionary = s.job(req.job_id)
	var c: Variant = s.cust(j.customer_id)
	var skilled: bool = s.perks.get("auto_order", false)
	var filled: bool = skilled or j.channel == "web"
	if st.draft.get("job_id", -1) != j.id:
		st.draft = {"job_id": j.id}
		for f in Orders.ENTRY_FIELDS:
			st.draft[f] = j.asked[f] if filled else null
	var d: Dictionary = st.draft
	var words: Dictionary = {} if filled else s.order_words(j)
	if d.media == null and not words.is_empty():
		words = words.duplicate()
		words.merge({"duplex": "", "finishing": ""})  # (what they didn't mention may not apply: the paper settles it)
	# Who, when, and the file (already loaded: there's nothing to do about the pages).
	var due := ("tomorrow, " if j.due_day > s.day else "") + Lines.clock(j.due_at)
	body.add_child(_text("Order #%d for %s, due %s" % [j.id, c.name if c != null else "?", due], 17, INK))
	var note := "Their design is loaded."
	if not Orders.FIXED_FINISHING.has(j.asked.media):
		note = "Their file is loaded: %s, %s." % [Talk.a(j.asked.item), Lines.plural(j.asked.originals, "page")]
	if filled:
		note += "  " + ("Filled in from the website." if j.channel == "web" else "Filled in for you (Order entry).")
	body.add_child(_text(note, 14, GOOD if filled else SOFT))
	# The paper comes first: it decides which of the other rows there are.
	var papers := []
	for m in Orders.MEDIA:
		if _can_make(s, m) or m == j.asked.media:
			papers.append([m, m, PAPER_TILE[m]])
	_row_of("What it's on", "media", words, _tile_row("media", papers, d.media, func(id): _pick_media(id), minf(84.0, 660.0 / papers.size())), body)
	var one_sided: bool = d.media in Orders.ONE_SIDED
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 14)
	body.add_child(mid)
	_row_of("How many", "copies", words, _copies(d), mid)
	_row_of("Color", "color", words, _tile_row("color", [["bw", "bw", "B&W"], ["color", "color", "Color"]], d.color, func(id): _set_field("color", id), 84), mid)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 14)
	body.add_child(low)
	if d.media != null and one_sided:
		pass  # (banners, T-shirts and big prints only have the one side: nothing to ask)
	else:
		_row_of("Sides", "duplex", words, _tile_row("duplex", [[false, "single", "1-sided"], [true, "double", "2-sided"]], d.duplex, func(id): _set_field("duplex", id), 84), low)
	if d.media != null and Orders.FIXED_FINISHING.has(d.media):
		var how: String = {"banner": "Banners always get grommets.", "transfer": "T-shirts always get the heat press.", "sticker": "Stickers get cut and peeled.", "business_card": "Cards come out of the machine already cut.", "large_format": "You trim and roll big prints by hand."}[d.media]
		var f: String = Orders.FIXED_FINISHING[d.media]
		var fixed := HBoxContainer.new()
		fixed.add_theme_constant_override("separation", 10)
		fixed.custom_minimum_size = Vector2(0, 84)
		fixed.add_child(_picture(f if f != "none" else d.media))
		fixed.add_child(_text(how, 15, INK))
		_row_of("Finishing", "finishing", {"finishing": ""}, fixed, low)
	else:
		var ways := [["none", "none", "Nothing"], ["staple", "staple", "Staple"], ["cut", "cut", "Cut"], ["laminate", "laminate", "Laminate"]]
		if _can_make(s, "coil") or j.asked.finishing == "coil":
			ways.append(["coil", "coil", "Coil"])
		_row_of("Finishing", "finishing", words, _tile_row("finishing", ways, d.finishing, func(id): _set_field("finishing", id), 84), low)
	var enter := func():
		var r := req.duplicate()
		r.entry = {}
		for k in Orders.ENTRY_FIELDS:
			r.entry[k] = d[k]
		main.act(r)
	var go := _button("enter", "Enter the order", enter)
	go.custom_minimum_size = Vector2(0, 46)
	go.add_theme_color_override("font_disabled_color", Color("#f2efe6"))
	body.add_child(go)
	_check_form()


## Only what your machines can make: no banners on the form until there's something to print them on.
static func _can_make(s: Sim, what: String) -> bool:
	return s.machines_owned == null or not Orders.NEEDS.has(what) or Orders.NEEDS[what] in s.machines_owned


## A form row: a check mark, its name, what they said about it, and the tiles.
func _row_of(title: String, field: String, words: Dictionary, what: Control, into: Container) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 7)
	var mark := _picture("todo")
	head.add_child(mark)
	marks[field] = mark
	head.add_child(_text(title, 15, INK))
	if not words.is_empty():
		var said: String = Talk.neat(words.get(field, "They didn't say. Right paper?"))
		if said != "":
			head.add_child(_text("\"%s\"" % said if words.has(field) else said, 15, Color("#2e4a7a") if words.has(field) else BAD))
	v.add_child(head)
	v.add_child(what)
	into.add_child(v)


func _tile_row(key: String, items: Array, selected: Variant, on_pick: Callable, width: float) -> HBoxContainer:
	var row := tiles(items, selected, on_pick, width)
	for b in row.get_children():
		buttons["%s:%s" % [key, b.get_meta("id")]] = b
	return row


const FIELD_NAME := {"media": "what it's on", "copies": "how many", "color": "color", "duplex": "sides", "finishing": "finishing"}


## What still has to be picked, in the order the form shows it.
static func missing(d: Dictionary) -> Array:
	var out := []
	for f in ["media", "copies", "color", "duplex", "finishing"]:
		if d.get(f) == null:
			out.append(f)
	return out


## Checks off what's been picked. The button says what's still missing until nothing is.
func _check_form() -> void:
	var left := missing(st.draft)
	for f in marks:
		marks[f].texture = Art.icon("todo" if f in left else "done")
	var go: Button = buttons["enter"]
	go.disabled = not left.is_empty()
	go.text = "Enter the order" if left.is_empty() else "Still to pick: " + ", ".join(left.map(func(f): return FIELD_NAME[f]))


func _set_field(field: String, value: Variant) -> void:
	st.draft[field] = value
	_check_form()


## The paper settles some of the rest: a banner's one-sided and gets grommets, so those rows aren't yours to pick.
func _pick_media(id: String) -> void:
	var d: Dictionary = st.draft
	var was: Variant = d.media
	d.media = id
	if id in Orders.ONE_SIDED:
		d.duplex = false
	elif was in Orders.ONE_SIDED:
		d.duplex = null
	if Orders.FIXED_FINISHING.has(id):
		d.finishing = Orders.FIXED_FINISHING[id]
	elif Orders.FIXED_FINISHING.has(was):
		d.finishing = null
	panel.sig = ""


func _copies(d: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var field := LineEdit.new()
	field.text = str(d.copies) if d.copies != null else ""
	field.placeholder_text = "?"
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.max_length = 4
	field.select_all_on_focus = true
	field.custom_minimum_size = Vector2(84, 46)
	field.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	field.add_theme_font_size_override("font_size", 22)
	field.add_theme_stylebox_override("normal", _card_style(Color.WHITE))
	field.add_theme_stylebox_override("focus", _card_style(Color("#fbe8a0")))
	field.add_theme_color_override("font_color", INK)
	field.add_theme_color_override("font_placeholder_color", SOFT)
	field.add_theme_color_override("caret_color", INK)
	field.text_changed.connect(func(t: String): _set_field("copies", clampi(t.to_int(), 1, 5000) if t.to_int() > 0 else null))
	buttons["copies"] = field
	for by in [-100, -10, -1, 0, 1, 10, 100]:
		if by == 0:
			row.add_child(field)
			continue
		var step_by: int = by
		var bump := func():
			var now: int = d.copies if d.copies != null else 0
			_set_field("copies", clampi(now + step_by, 1, 5000))
			field.text = str(d.copies)
		var b := _button("copies:%+d" % by, "%+d" % by, bump, Color("#6e6a7c"))
		b.add_theme_font_size_override("font_size", 14)
		b.custom_minimum_size = Vector2(48, 46)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, _tile_style(Color("#6e6a7c") if state != "hover" else Color("#8d8a9c")))
		row.add_child(b)
	row.custom_minimum_size = Vector2(0, 84)
	return row


## The order's in: what you entered, as pictures, and one big button.
func _send(s: Sim, req: Dictionary) -> void:
	var j: Dictionary = s.job(req.job_id)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 16)
	var t := _text("Order #%d: %s" % [j.id, Orders.describe_quantity(j.spec)], 20, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	for pair in [[j.spec.color, "Color" if j.spec.color == "color" else "B&W"], ["double" if j.spec.duplex else "single", "2-sided" if j.spec.duplex else "1-sided"], [j.spec.media, PAPER_TILE[j.spec.media]], [j.spec.finishing, "Nothing extra" if j.spec.finishing == "none" else Orders.FINISHING_LABEL[j.spec.finishing]]]:
		var v := VBoxContainer.new()
		v.add_child(_picture(pair[0]))
		var l := _text(pair[1], 14, SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		row.add_child(v)
	body.add_child(row)
	var go := _button("send", "Send it to %s" % Orders.MACHINE_LABEL[j.machine], func(): main.act(req))
	go.custom_minimum_size = Vector2(0, 56)
	body.add_child(go)


# ---------------------------------------------------------------------------------------------------
# Email
# ---------------------------------------------------------------------------------------------------

func _email(s: Sim) -> void:
	if s.messages.is_empty():
		body.add_child(_text("No email. Enjoy it.", 18, SOFT))
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(row)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	var open_mail: Variant = s.msg(st.mail)
	if open_mail != null and open_mail.kind != "web_order":
		open_mail.read = true
	for i in range(s.messages.size() - 1, -1, -1):
		var m: Dictionary = s.messages[i]
		var id: int = m.id
		var pick := func():
			st.mail = id
			panel.sig = ""
		var b := _button("mail:%d" % id, "%s%s\n%s" % ["" if m.read else "NEW  ", m.from, m.subject], pick)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, 52)
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_constant_override("outline_size", 0)
		var color := Color("#f2cf5b") if id == st.mail else (Color("#d5d2dc") if m.read else Color("#7fb0e3"))
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, Art.button_style(color if state != "hover" else color.lightened(0.15)))
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, INK)
		list.add_child(b)
	row.add_child(_scroll(list, Vector2(250, 470)))
	var read := VBoxContainer.new()
	read.add_theme_constant_override("separation", 10)
	row.add_child(read)
	if open_mail == null:
		read.add_child(_text("Pick an email to read it.", 16, SOFT))
		return
	read.add_child(_text(open_mail.subject, 20, INK, 430))
	read.add_child(_text("From %s, %s" % [open_mail.from, Lines.clock(open_mail.at)], 14, SOFT))
	read.add_child(_text(open_mail.body, 16, INK, 430))
	if open_mail.kind == "web_order":
		if open_mail.read:
			read.add_child(_text("Taken. It's in Orders.", 15, GOOD))
		else:
			read.add_child(_offer("take", "Take this order", {"type": "open_message", "message_id": open_mail.id}))


# ---------------------------------------------------------------------------------------------------
# Web
# ---------------------------------------------------------------------------------------------------

func _stars(n: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	for i in 5:
		row.add_child(_picture("star" if i < n else "star_empty"))
	return row


func _web(s: Sim) -> void:
	var address := PanelContainer.new()
	address.add_theme_stylebox_override("panel", _card_style(Color.WHITE))
	address.add_child(_text("shopreviews.example / %s" % Looks.shop_name(main.game.shop).to_lower().replace(" ", "-"), 14, SOFT))
	body.add_child(address)
	if s.wifi.down:
		body.add_child(_text("No internet.", 24, INK))
		body.add_child(_text("The Wi-Fi's down. You can restart the router in Devices.", 16, SOFT))
		return
	var all: Array = main.game.reviews + s.reviews
	if all.is_empty():
		body.add_child(_text(Looks.shop_name(main.game.shop), 26, INK))
		body.add_child(_text("No reviews yet. Some customers leave one after they've been in.", 16, SOFT, 680))
		return
	# The big number, and how many of each.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 30)
	var left := VBoxContainer.new()
	left.add_child(_text(Looks.shop_name(main.game.shop), 24, INK))
	var score := HBoxContainer.new()
	score.add_theme_constant_override("separation", 10)
	score.add_child(_text("%.1f" % Sim.rating(all), 34, INK))
	score.add_child(_stars(roundi(Sim.rating(all))))
	left.add_child(score)
	left.add_child(_text(Lines.plural(all.size(), "review"), 15, SOFT))
	head.add_child(left)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 3)
	for n in range(5, 0, -1):
		var count := 0
		for r in all:
			if r.stars == n:
				count += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.add_child(_text(str(n), 13, SOFT))
		var back := ColorRect.new()
		back.color = Color("#cfc8b6")
		back.custom_minimum_size = Vector2(260, 12)
		back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := ColorRect.new()
		fill.color = Color("#f2cf5b")
		fill.size = Vector2(260.0 * count / all.size(), 12)
		back.add_child(fill)
		row.add_child(back)
		row.add_child(_text(str(count), 13, SOFT))
		bars.add_child(row)
	head.add_child(bars)
	body.add_child(head)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	for i in range(all.size() - 1, -1, -1):
		var r: Dictionary = all[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _card_style(Color("#fbe8a0") if not r.seen else Color("#e6e1d3")))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		card.add_child(v)
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		line.add_child(_stars(r.stars))
		line.add_child(_text("%s   %s%s" % [r.name, "Today" if r.day == s.day else "Day %d" % r.day, "" if r.seen else "   NEW"], 14, SOFT))
		v.add_child(line)
		v.add_child(_text(r.text, 16, INK, 660))
		list.add_child(card)
		r.seen = true
	body.add_child(_scroll(list, Vector2(700, 300)))


# ---------------------------------------------------------------------------------------------------
# Devices
# ---------------------------------------------------------------------------------------------------

func _devices(s: Sim) -> void:
	if panel.pending != null:
		panel.body = body
		body.add_child(_text(s.step_def(panel.pending.type).get("hint", ""), 20, INK))
		panel._play(s, panel.pending)
		body.add_child(_button("cancel", "Never mind", func():
			panel.pending = null
			panel.sig = ""))
		return
	var p := s.printer
	var waiting: String = "" if p.queue.is_empty() else ", %d waiting" % p.queue.size()
	for name in s.machines:  # (the extra ones you bought)
		var m: Dictionary = s.machines[name]
		if m.has("feed"):
			_device({"printer": "Printer", "cards": "Card machine", "wide": "Wide-format printer"}[m.feed] + " " + name.get_slice("_", 1), "Printing order #%d" % m.current if m.current != -1 else "Ready", true)
	var printer_now: String = {"jammed": "Jammed. Clear it at the printer.", "tray_empty": "Out of paper. Load it at the printer.", "printing": "Printing" + waiting}.get(p.status, "Ready")
	_device("Printer", printer_now, not p.status in ["jammed", "tray_empty"])
	_device("Card machine", "Making order #%d" % s.machines.cards.current if s.machines.cards.current != -1 else "Ready", true)
	_device("Wide-format printer", "Printing order #%d" % s.machines.wide.current if s.machines.wide.current != -1 else "Ready", true)
	_device("Card reader", {"ok": "Working", "down": "Not responding", "restarting": "Restarting"}[s.card_reader], s.card_reader == "ok", _offer("fix_reader", "Reset it", {"type": "fix_card_reader"}) if s.card_reader == "down" else null)
	var wifi := "Connected"
	if s.wifi.down:
		wifi = "Restarting" if s.wifi.restarting else "Down. Web orders aren't coming through."
	_device("Wi-Fi", wifi, not s.wifi.down, _offer("fix_wifi", "Restart it", {"type": "restart_router"}) if s.wifi.down and not s.wifi.restarting else null)


func _device(name: String, status: String, ok: bool, action: Control = null) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _card_style(Color("#e6e1d3") if ok else Color("#f5d5cf")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var light := ColorRect.new()
	light.color = Color("#5f9e4a") if ok else BAD
	light.custom_minimum_size = Vector2(12, 12)
	light.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(light)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(_text(name, 17, INK))
	v.add_child(_text(status, 14, SOFT if ok else BAD))
	row.add_child(v)
	if action != null:
		row.add_child(action)
	body.add_child(card)
