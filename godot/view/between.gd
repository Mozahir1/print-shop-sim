class_name Between
extends RefCounted
## The cards over the shop: the start of a day, the report at the end of one, the pause menu, buying the shop, losing
## it. Each one builds itself into main's overlay. main.gd decides when.

const GOLD := Color("#f2cf5b")
const PAPER := Color("#f2efe6")
const SOFT := Color("#c8c6d0")
const DIM := Color("#9a97a8")
const GOOD := Color("#a3d07a")
const BAD := Color("#ef8a7d")
const WARN := Color("#f2a65a")
const SKY := Color("#7fb0e3")

var main: Node
var buttons := {}  # name -> Button (tests press them)


func _init(m: Node) -> void:
	main = m


# ---------------------------------------------------------------------------------------------------
# pieces
# ---------------------------------------------------------------------------------------------------

func label(text: String, size := 18, color := PAPER, wrap := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap, 0)
	return l


## A dark screen with a panel in the middle of it. Returns the column to fill.
func card(wide := 760.0) -> VBoxContainer:
	main._clear_overlay()
	main.close_panel()
	buttons.clear()
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.14, 0.2, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.ui.add_child(dim)
	main.overlay = dim
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(mid)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.panel_style(1.0, 22))
	p.custom_minimum_size = Vector2(wide, 0)
	mid.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	# (it pops in)
	dim.modulate.a = 0.0
	var tw := dim.create_tween()
	tw.tween_property(dim, "modulate:a", 1.0, 0.15)
	return v


func row(into: Container, gap := 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	into.add_child(h)
	return h


func pic(name: String, px := 48.0) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Art.tex(name)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## A person's face, from their sheet.
func face(sheet: Texture2D, px := 56.0) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(0, 0, 18, 18)
	var t := pic("", px)
	t.texture = at
	return t


func button(into: Container, name: String, text: String, cb: Callable, color := Color("#5a4e66"), wide := 220.0) -> Button:
	var b := Button.new()
	b.text = text
	Art.style_button(b, color)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(wide, 52)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	into.add_child(b)
	buttons[name] = b
	return b


## A number with a name under it.
func stat(into: Container, value: String, name: String, color := PAPER) -> Label:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.button_style(Color("#3d3447")))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -2)
	p.add_child(v)
	var n := label(value, 26, color)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	var l := label(name, 14, SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	into.add_child(p)
	return n


## A strip with a picture and a line or two: a special day, a new kind of job, a present.
func strip(into: Container, icon: Control, title: String, text: String, color := GOLD, wide := 620.0) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.button_style(Color("#4c4158")))
	into.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	h.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(v)
	v.add_child(label(title, 19, color))
	if text != "":
		v.add_child(label(text, 15, PAPER, wide))


## (empty stars sit back a bit)
const EMPTY := Color(0.55, 0.5, 0.62)


func stars_row(n: float) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 1)
	for i in 5:
		var star := pic("icon_star" if i < roundi(n) else "icon_star_empty", 32)
		star.modulate = Color.WHITE if i < roundi(n) else EMPTY
		h.add_child(star)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h


static func dollars(cents: int) -> String:
	return Lines.money(cents).trim_suffix(".00")


## The kinds of job that start on a day, and whether you can do them.
func new_jobs(into: Container, day: int, when: String) -> void:
	for kind in Cfg.new_jobs(day):
		var need: String = Cfg.NEEDS.get(kind, "")
		var icon := pic("icon_" + JOB_ICON.get(kind, "orders"), 40)
		if need == "" or need in main.game.machines:
			strip(into, icon, "%s: %s" % [when, Cfg.JOB_NAME[kind].to_lower().replace("t-shirts", "T-shirts")], "", SKY)
		else:
			var m := Cfg.entry(Cfg.MACHINE_SHOP, need)
			strip(into, icon, "%s: %s" % [when, Cfg.JOB_NAME[kind].to_lower().replace("t-shirts", "T-shirts")], "You need a %s (%s). Without one they leave%s." % [m.name.to_lower(), dollars(m.cost), "" if main.game.independent else ", and corporate hears about it"], WARN)


const JOB_ICON := {
	"ship": "ground", "self_serve_help": "single", "passport_photos": "passport", "large_job": "staple", "shredding": "shred",
	"poster": "laminate", "web_order": "web", "tshirt": "transfer", "business_cards": "business_card", "stickers": "sticker",
	"large_format": "large_format", "banner": "banner", "business": "orders", "booklets": "coil",
}


func special_strip(into: Container, id: String, when: String) -> void:
	var sp := Cfg.entry(Cfg.SPECIALS, id)
	if not sp.is_empty():
		strip(into, pic("icon_" + sp.icon, 48), "%s: %s" % [when, sp.name.to_lower()], sp.text)


# ---------------------------------------------------------------------------------------------------
# the start of a day
# ---------------------------------------------------------------------------------------------------

func day_card() -> void:
	var g: Game = main.game
	var s: Sim = main.sim
	var v := card()
	var head := row(v, 16)
	head.add_child(label("Day %d" % s.day, 42, GOLD))
	var name := label(Looks.shop_name(g.shop), 20, SOFT)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name)
	if not g.reviews.is_empty():
		head.add_child(stars_row(Sim.rating(g.reviews.slice(-Cfg.WORD_OF_MOUTH.last))))
	var tiles := row(v)
	stat(tiles, dollars(s.plan.goal), "to sell today" if g.independent else "corporate wants", GOLD)
	stat(tiles, "About %d" % s.plan.customers, "customers")
	stat(tiles, Lines.money(g.cash), "in cash", GOOD)
	stat(tiles, str(g.level), "your level")
	special_strip(v, g.special, "Today")
	new_jobs(v, s.day, "New today")
	if not s.word.is_empty() and s.word.customers != 1.0:
		strip(v, pic("icon_star" if s.word.customers > 1.0 else "icon_star_empty", 36), "%.1f stars lately" % s.word.stars, s.word.text, GOLD if s.word.customers > 1.0 else BAD)
	if g.write_ups > 0:
		var left: int = Cfg.HEAT.strikes - g.write_ups
		v.add_child(label("Strikes from corporate: %d of %d. %s and you lose the shop." % [g.write_ups, Cfg.HEAT.strikes, "One more" if left == 1 else "%d more" % left], 17, BAD, 700))
	elif s.day == 1:
		v.add_child(label("It's your shop, but it's a franchise. Help people before they give up and make your sales, and corporate stays happy. Three strikes and you lose the shop. Save up enough and you can buy it from them.", 17, SOFT, 700))
	if s.thought != null:
		v.add_child(label("\"%s\"" % s.thought.text, 16, DIM, 700))
	var go := row(v, 12)
	button(go, "open", "Open the shop", func(): main.open_shop(), Color("#5f9e4a"), 280).custom_minimum_size.y = 60
	button(go, "shop", "Buy and hire", func(): main._show_upgrades(), Color("#5a4e66"), 210).custom_minimum_size.y = 60
	button(go, "looks", "Decorate", func(): main._show_customize(true), Color("#7a52a3"), 190).custom_minimum_size.y = 60


# ---------------------------------------------------------------------------------------------------
# the end of one
# ---------------------------------------------------------------------------------------------------

## Where people got in each other's way today, and what would fix it.
func _held_up(v: Container, s: Sim, g: Game) -> bool:
	var slow := s.bottleneck(g.owned)
	if slow.is_empty():
		return false
	var where: String = {"counter": "the register", "computer": "the computer", "finishing": "the finishing table", "shipping": "the shipping bench", "printer": "the printers", "press": "the heat press", "shredder": "the shredder", "photo": "the photo corner"}.get(slow.station, "the " + slow.station)
	var fix: Dictionary = slow.fix
	var text := "You have all of them that fit. Quicker hands would help."
	if not fix.is_empty():
		if not fix.get("own", false) or "wing" in g.owned:
			text = "A %s would help (%s, under Extra spots)." % [fix.name.to_lower(), dollars(fix.cost)]
		elif g.independent:
			text = "There's no room for another. Expand the shop."
		else:
			text = "There's no room for another in here. In your own shop you could expand."
	v.add_child(label("People waited on each other for %s. %s" % [where, text], 16, WARN, 740))
	return true


func report(result: Dictionary, r: Dictionary) -> void:
	var g: Game = main.game
	var s: Sim = main.sim
	var v := card(800)
	v.add_theme_constant_override("separation", 9)
	var head := row(v, 14)
	var title := label("End of day %d" % r.day, 34, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	if r.home != "":
		head.add_child(label(r.home, 15, DIM))
	# The day's stars land one at a time.
	var earned := s.day_stars()
	var sky := row(v, 10)
	for i in earned.size():
		var got: bool = earned[i][0]
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 0)
		var hold := CenterContainer.new()
		hold.custom_minimum_size = Vector2(0, 74)
		cell.add_child(hold)
		var star := pic("icon_star_empty", 64)
		star.modulate = EMPTY
		hold.add_child(star)
		var words := label(earned[i][1], 15, GOLD if got else DIM)
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(words)
		sky.add_child(cell)
		if got:
			var tw := star.create_tween()
			tw.tween_interval(0.35 + i * 0.3)
			tw.tween_callback(func():
				star.texture = Art.icon("star")
				star.modulate = Color.WHITE
				star.pivot_offset = star.size / 2.0
				star.scale = Vector2(1.7, 1.7)
				Sfx.play("star", 1.0 + i * 0.12))
			tw.tween_property(star, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var tiles := row(v)
	var sales := stat(tiles, "$0.00", "sales, of %s" % r.goal.trim_suffix(".00"), GOOD if r.met else BAD)
	var count := sales.create_tween()
	count.tween_method(func(c: float): sales.text = Lines.money(int(c)), 0.0, float(s.revenue), 0.8)
	stat(tiles, str(r.served), "customers helped")
	stat(tiles, Lines.money(s.stats.tips), "of it tips", GOLD if s.stats.tips > 0 else PAPER)
	stat(tiles, str(s.stats.best_streak), "great in a row")
	var bad: int = r.left + r.late + r.turned_away
	if bad > 0:
		var parts := []
		for x in [[r.left, "walked out", "walked out"], [r.late, "late order", "late orders"], [r.turned_away, "turned away", "turned away"]]:
			if x[0] > 0:
				parts.append("%d %s" % [x[0], x[1] if x[0] == 1 else x[2]])
		v.add_child(label(",  ".join(parts), 16, WARN))
	var held := not g.fired and _held_up(v, s, g)
	for i in mini(1 if held else (3 if bad > 0 else 4), r.failures.size()):
		v.add_child(label("- " + r.failures[i], 15, SOFT, 740))
	if r.failures.size() > 4 and not held:
		v.add_child(label("...and %d more like that." % (r.failures.size() - 3), 15, DIM))
	if not g.independent:
		if result.outcome == "none":
			v.add_child(label(r.tone if r.tone.begins_with("No word") else "Corporate: \"%s\"" % r.tone, 16, SOFT, 740))
		else:
			strip(v, pic("icon_email", 36), "%s%s" % [r.verdict, " That makes %d of %d." % [mini(g.write_ups, Cfg.HEAT.strikes), Cfg.HEAT.strikes] if result.outcome in ["write_up", "fired"] else ""], r.tone, BAD if result.outcome != "warning" else WARN)
		if r.cleared:
			v.add_child(label("Three good days in a row. Corporate took a strike back.", 17, GOOD))
	for gift in result.get("gifts", []):
		var what: String = " (%s for your shop: put it out in Decorate)" % Looks.item(gift.decor).name.to_lower() if gift.decor != "" else " (%s)" % dollars(gift.cents)
		strip(v, face(main.world.rsheet[gift.id], 48), "A present from %s%s" % [gift.name, what], gift.text)
	# Experience: the bar fills up.
	var xp := row(v, 12)
	xp.add_child(label("Level %d" % g.level, 18, GOLD))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(230, 16)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Between.style_bar(bar, GOLD)
	xp.add_child(bar)
	bar.create_tween().tween_property(bar, "value", 100.0 * g.xp / g.xp_to_next(), 0.9)
	xp.add_child(label("+%d XP" % r.xp + ("   Level up! You have a skill point." if r.levels > 0 else ""), 16, GOLD if r.levels > 0 else SOFT))
	var cash := label("%s%s in cash" % ["Best day yet!   " if result.get("record", false) and r.met and r.day > 2 else "", Lines.money(g.cash)], 18, GOOD)
	cash.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp.add_child(cash)
	if r.levels > 0:
		Sfx.play("level")
	var go := row(v, 12)
	if g.fired:
		button(go, "next", "See what happens", func(): main._show_ending(), Color("#8a2f3a"), 280)
		return
	special_strip(v, g.special, "Tomorrow")
	new_jobs(v, g.day, "Tomorrow")
	v.move_child(go, -1)
	button(go, "next", "Buy and hire", func(): main._show_upgrades(), Color("#5f9e4a"), 280)
	button(go, "open", "Straight to day %d" % g.day, func(): main._start_day())
	button(go, "title", "Save and quit", func(): main._show_title())


static func style_bar(bar: ProgressBar, color: Color) -> void:
	for part in [["background", Color("#3d3447")], ["fill", color]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = part[1]
		if part[0] == "background":
			sb.border_color = Color("#2b2333")
			sb.set_border_width_all(2)
			sb.set_expand_margin_all(2)
		bar.add_theme_stylebox_override(part[0], sb)


# ---------------------------------------------------------------------------------------------------
# stopping for a bit
# ---------------------------------------------------------------------------------------------------

## Everything holds still behind it (the whole tree is paused; this keeps going).
class PauseCard:
	extends CenterContainer
	var close: Callable

	func _input(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ESCAPE, KEY_P]:
			get_viewport().set_input_as_handled()
			close.call()


func pause_card() -> Control:
	buttons.clear()
	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.14, 0.2, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.process_mode = Node.PROCESS_MODE_ALWAYS
	var mid := PauseCard.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	mid.close = func(): main.unpause()
	dim.add_child(mid)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.panel_style(1.0, 22))
	mid.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(label("Paused", 32, GOLD))
	button(v, "resume", "Back to work", func(): main.unpause(), Color("#5f9e4a"), 400)
	v.add_child(Settings.controls(buttons))
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 16)
	for k in [["Click or WASD", "walk"], ["E or Enter", "use a station"], ["1, 2, 3", "speed"], ["Space", "stop the clock"], ["Esc", "step back, or this menu"]]:
		keys.add_child(label(k[0], 15, GOLD))
		keys.add_child(label(k[1], 15, SOFT))
	v.add_child(keys)
	button(v, "title", "Quit to title", func(): main.quit_day(), Color("#c97a3a"), 400)
	v.add_child(label("Today isn't saved. You'd start day %d again." % main.game.day, 14, DIM))
	return dim


# ---------------------------------------------------------------------------------------------------
# the two endings
# ---------------------------------------------------------------------------------------------------

func _so_far() -> Array:
	var sold := 0
	var served := 0
	for r in main.game.results:
		sold += r.get("earned", 0)
		served += r.get("served", 0)
	return [sold, served]


func _numbers(v: Container) -> void:
	var g: Game = main.game
	var n := _so_far()
	var tiles := row(v)
	stat(tiles, str(g.results.size()), "days open")
	stat(tiles, str(n[1]), "customers helped")
	stat(tiles, dollars(n[0]), "sold", GOOD)
	stat(tiles, str(g.records.stars), "three-star days", GOLD)
	stat(tiles, str(g.records.streak), "great in a row")


func lost() -> void:
	var e: Dictionary = main.game.ending
	var v := card(820)
	v.add_child(label("You lost the shop", 40, BAD))
	v.add_child(label("Three strikes. Corporate pulled your franchise and changed the locks.", 20, WARN, 760))
	v.add_child(label(e.text, 17, PAPER, 760))
	v.add_child(label(e.message, 16, SOFT, 760))
	v.add_child(label("\"%s\"" % e.mc, 16, DIM, 760))
	_numbers(v)
	var go := row(v, 12)
	button(go, "new", "New shop", func(): main.new_shop(), Color("#5f9e4a"))
	button(go, "title", "Title", func(): main._show_title())


func won() -> void:
	var v := card(820)
	var head := row(v, 18)
	head.add_child(pic("icon_keys", 96))
	var words := VBoxContainer.new()
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(words)
	words.add_child(label("It's yours", 44, GOLD))
	words.add_child(label("%s doesn't belong to corporate anymore. It belongs to you." % Looks.shop_name(main.game.shop), 20, PAPER, 620))
	v.add_child(label("They sent a card. It says \"Best of luck in your future endeavors.\" You laminated it and put it by the register.", 17, SOFT, 760))
	_numbers(v)
	var friends: Array = Lines.data("regulars").people.filter(func(r): return main.game.regulars.get(r.id, {}).get("hearts", 0) > 0)
	if not friends.is_empty():
		var who := row(v, 8)
		for r in friends:
			who.add_child(face(main.world.rsheet[r.id], 54))
		v.add_child(label("%s came by to see the new sign go up." % _names(friends.map(func(r): return r.name)), 17, SOFT, 760))
	v.add_child(label("No more goals to answer for, no more strikes. The door still opens at nine.", 17, GOOD, 760))
	button(row(v), "on", "Keep the shop open", func(): main._show_upgrades(), Color("#5f9e4a"), 300)
	Sfx.play("win")
	var party := Confetti.new()
	party.set_anchors_preset(Control.PRESET_FULL_RECT)
	party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.overlay.add_child(party)


static func _names(list: Array) -> String:
	if list.size() == 1:
		return list[0]
	return ", ".join(list.slice(0, -1)) + " and " + list[-1]


class Confetti:
	extends Control
	var bits: Array = []

	func _ready() -> void:
		var inks := [Color("#f2cf5b"), Color("#6cc9b4"), Color("#ef8a7d"), Color("#7fb0e3"), Color("#b18bd6")]
		for i in 140:
			bits.append({"x": randf() * 1280.0, "y": randf_range(-720, 0), "v": randf_range(90, 220), "sway": randf() * TAU, "color": inks[i % inks.size()]})

	func _process(dt: float) -> void:
		for b in bits:
			b.y += b.v * dt
			b.sway += dt * 3.0
			if b.y > 740:
				b.y = -20.0
		queue_redraw()

	func _draw() -> void:
		for b in bits:
			draw_rect(Rect2(roundf(b.x + sin(b.sway) * 18.0), roundf(b.y), 9, 9 if sin(b.sway * 2.0) > 0.0 else 4), b.color)
