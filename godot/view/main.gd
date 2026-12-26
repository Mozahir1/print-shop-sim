extends Node2D
## The controller: owns the game and today's sim, runs the clock, and builds the screen (top bar, the shop,
## the right rail of sticky notes, the dialogue box, the station panel, and the between-day screens).
##
## Screen regions are fixed so nothing overlaps: top bar y 0-64, the shop x 0-980, the right rail x 980-1280.
## Controls: click or tap to walk (click a station to walk up to it), WASD / arrows to walk, E or Enter to use the
## station you're at, Space to stop the clock, 1-3 for speed, Esc to step back or for the menu, G to go home after 5,
## backtick for dev. The cards over the shop (day start, report, pause, endings) are in between.gd.

const RAIL_X := 980.0

var game: Game
var sim: Sim
var world: World
var ui: Control
var panel: StationPanel
var panel_station := ""
var speed_i := 0
var paused := false
var screen := "title"
var turned_away_once := false
var dialogue: Dictionary = {}
var dev := false
var notes_page := 0
var notes_sig := ""

var lbl_clock: Label
var meter: CorporateMeter
var goal_bar: ProgressBar
var last_mood := ""
var shop_tab := "staff"
var shop_buttons := {}  # name -> Button (tests press them)
var lbl_sales: Label
var lbl_doing: Label
var btn_next: Button
var btn_home: Button
var speed_buttons: Array = []
var rail_notes: VBoxContainer
var lbl_thought: Label
var lbl_log: Label
var toasts: VBoxContainer
var dlg: PanelContainer
var dlg_name: Label
var dlg_text: Label
var dlg_face: CenterContainer
var dlg_says: HFlowContainer  # what you could say back
var dlg_hint: Label
var overlay: Control
var dev_label: Label
var cards: Between
var pause_overlay: Control
var streak_row: HBoxContainer
var lbl_streak: Label
var streak_was := 0
var day_icon: TextureRect
var lbl_yours: Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#2b2333"))
	world = World.new()
	world.main = self
	add_child(world)
	world.arrived.connect(func(st): open_panel(st))
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font_size = 18
	ui.theme = theme
	layer.add_child(ui)
	_build_top_bar()
	_build_rail()
	toasts = VBoxContainer.new()
	toasts.position = Vector2(RAIL_X + 8, 548)
	toasts.custom_minimum_size = Vector2(284, 0)
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(toasts)
	panel = StationPanel.new()
	panel.main = self
	panel.position = Vector2(170, 92)
	ui.add_child(panel)
	_build_dialogue()
	dev_label = _label("", 14, Color("#f2cf5b"))
	dev_label.position = Vector2(16, 600)
	dev_label.visible = false
	ui.add_child(dev_label)
	Settings.load_saved()
	Sfx.setup(self)
	cards = Between.new(self)
	_show_title()


# =====================================================================================================
# building the screen
# =====================================================================================================

func _label(text: String, size := 18, color := Color("#f2efe6")) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Dark colors get the pixel panel frame; light ones are sticky-note paper tinted that color.
func _box(color: Color, _radius := 0) -> StyleBox:
	if color.get_luminance() < 0.35:
		return Art.panel_style(color.a, 10)
	return Art.note_style(color)


func _button(text: String, cb: Callable, color := Color("#5a4e66")) -> Button:
	var b := Button.new()
	b.text = text
	Art.style_button(b, color)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _build_top_bar() -> void:
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel", _box(Color("#2b2333")))
	bar.position = Vector2.ZERO
	bar.size = Vector2(1280, 64)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 64)
	ui.add_child(bar)
	lbl_clock = _label("", 22, Color("#f7f5ee"))
	lbl_clock.position = Vector2(14, 4)
	bar.add_child(lbl_clock)
	meter = CorporateMeter.new()
	meter.position = Vector2(326, 8)
	meter.visible = false
	bar.add_child(meter)
	day_icon = cards_icon("icon_rain", 28)
	day_icon.position = Vector2(288, 6)
	day_icon.mouse_filter = Control.MOUSE_FILTER_STOP
	day_icon.visible = false
	bar.add_child(day_icon)
	lbl_yours = _label("All yours. Nobody to answer to.", 16, Color("#f2cf5b"))
	lbl_yours.position = Vector2(326, 8)
	lbl_yours.visible = false
	bar.add_child(lbl_yours)
	streak_row = HBoxContainer.new()
	streak_row.position = Vector2(900, 3)
	streak_row.add_theme_constant_override("separation", 3)
	streak_row.add_child(cards_icon("icon_flame", 24))
	lbl_streak = _label("", 18, Color("#f2a65a"))
	streak_row.add_child(lbl_streak)
	streak_row.visible = false
	bar.add_child(streak_row)
	lbl_sales = _label("", 16, Color("#a3d07a"))
	lbl_sales.position = Vector2(590, 6)
	bar.add_child(lbl_sales)
	goal_bar = ProgressBar.new()
	goal_bar.show_percentage = false
	goal_bar.position = Vector2(800, 10)
	goal_bar.size = Vector2(84, 14)
	goal_bar.custom_minimum_size = Vector2(84, 14)
	Between.style_bar(goal_bar, Color("#a3d07a"))
	goal_bar.visible = false
	bar.add_child(goal_bar)
	lbl_doing = _label("", 15, Color("#c8c6d0"))
	lbl_doing.position = Vector2(14, 38)
	bar.add_child(lbl_doing)
	var go_next := func():
		var sug: Dictionary = sim.suggested() if sim != null else {}
		if not sug.is_empty() and World.STATIONS.has(sug.station):
			go_to(sug.station)
	btn_next = _button("", go_next, Color("#6b4630"))
	btn_next.position = Vector2(590, 27)
	btn_next.add_theme_font_size_override("font_size", 15)
	btn_next.add_theme_color_override("font_color", Color("#f2cf5b"))
	bar.add_child(btn_next)
	var x := 1012.0  # (clear of the longest "Next" button)
	for i in 4:
		var text: String = ["Pause", "1x", "2x", "4x"][i]
		var set_speed := func():
			if i == 0:
				paused = not paused
			else:
				speed_i = i - 1
				paused = false
		var b := _button(text, set_speed)
		b.position = Vector2(x, 4)
		b.custom_minimum_size = Vector2(60 if i == 0 else 44, 28)
		b.add_theme_font_size_override("font_size", 14)
		bar.add_child(b)
		speed_buttons.append(b)
		x += 66 if i == 0 else 50
	var btn_menu := _button("Menu", func(): pause_menu())
	btn_menu.position = Vector2(1206, 34)
	btn_menu.custom_minimum_size = Vector2(62, 26)
	btn_menu.add_theme_font_size_override("font_size", 14)
	bar.add_child(btn_menu)
	btn_home = _button("Go home", func(): act({"type": "go_home"}), Color("#5f9e4a"))
	btn_home.position = Vector2(1120, 34)
	btn_home.add_theme_font_size_override("font_size", 14)
	btn_home.visible = false
	bar.add_child(btn_home)


func cards_icon(name: String, px: float) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Art.tex(name)
	t.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(px, px)
	t.size = Vector2(px, px)
	return t


func _build_rail() -> void:
	var rail := Panel.new()
	rail.add_theme_stylebox_override("panel", _box(Color("#2b2333")))
	rail.position = Vector2(RAIL_X, 64)
	rail.size = Vector2(300, 656)
	rail.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(rail)
	var v := VBoxContainer.new()
	v.position = Vector2(10, 8)
	v.custom_minimum_size = Vector2(280, 0)
	v.size = Vector2(280, 640)
	v.add_theme_constant_override("separation", 6)
	rail.add_child(v)
	v.add_child(_label("Sticky notes", 18, Color("#f2cf5b")))
	rail_notes = VBoxContainer.new()
	rail_notes.add_theme_constant_override("separation", 6)
	v.add_child(rail_notes)
	v.add_child(HSeparator.new())
	lbl_thought = _label("", 15, Color("#c8c6d0"))
	lbl_thought.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_thought.custom_minimum_size = Vector2(280, 0)
	v.add_child(lbl_thought)
	v.add_child(HSeparator.new())
	lbl_log = _label("", 13, Color("#9a97a8"))
	lbl_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_log.custom_minimum_size = Vector2(280, 0)
	v.add_child(lbl_log)


func _build_dialogue() -> void:
	dlg = PanelContainer.new()
	dlg.add_theme_stylebox_override("panel", _box(Color(0.06, 0.08, 0.1, 0.96), 10))
	dlg.position = Vector2(20, 556)
	dlg.custom_minimum_size = Vector2(940, 150)
	dlg.size = Vector2(940, 150)
	dlg.visible = false
	dlg.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			advance_dialogue())
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 14)
	dlg.add_child(across)
	dlg_face = CenterContainer.new()
	dlg_face.custom_minimum_size = Vector2(90, 0)
	dlg_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(dlg_face)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(v)
	dlg_name = _label("", 20, Color("#f2cf5b"))
	v.add_child(dlg_name)
	dlg_text = _label("", 22)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.custom_minimum_size = Vector2(806, 60)
	v.add_child(dlg_text)
	dlg_says = HFlowContainer.new()
	dlg_says.add_theme_constant_override("h_separation", 8)
	dlg_says.add_theme_constant_override("v_separation", 6)
	dlg_says.custom_minimum_size = Vector2(806, 0)
	v.add_child(dlg_says)
	dlg_hint = _label("", 14, Color("#9a97a8"))
	v.add_child(dlg_hint)
	ui.add_child(dlg)


# =====================================================================================================
# screens between days
# =====================================================================================================

func _clear_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null


func _show_title() -> void:
	screen = "title"
	sim = null
	streak_row.visible = false
	day_icon.visible = false
	lbl_yours.visible = false
	Sfx.music("title")
	meter.visible = false
	goal_bar.visible = false
	_clear_overlay()
	close_panel()
	var title := Title.new()
	title.main = self
	var found := Game.load_saved()
	title.saved = found if found != null and not found.fired else null
	ui.add_child(title)
	overlay = title


func resume(from: Game) -> void:
	game = from
	_start_day()


## A new shop starts with you: how you look, and what the place is called.
func new_shop() -> void:
	game = Game.create(int(Time.get_unix_time_from_system()) % 100000)
	turned_away_once = false
	sim = null
	_show_customize(true)


func _show_customize(first := false) -> void:
	screen = "customize"
	_clear_overlay()
	close_panel()
	var c := Customize.new()
	c.main = self
	c.first = first
	ui.add_child(c)
	overlay = c


## Straight to day 1, with the usual looks (tests use this).
func _new_game() -> void:
	game = Game.create(int(Time.get_unix_time_from_system()) % 100000)
	turned_away_once = false
	_start_day()


func _start_day() -> void:
	sim = game.start_day()
	world.dress(game)
	world.vis.clear()
	world.player = World.STATIONS.counter.stand
	world.svis.clear()
	world.truck_x = world.width() + 107.0
	world.stop()
	notes_sig = ""
	panel.pc = Computer.fresh_state()  # (nothing half-typed from a day you left)
	screen = "day_start"
	last_mood = Sim.manager_mood(sim.manager.heat)
	streak_was = sim.streak
	Sfx.music("day")
	_update_hud()
	cards.day_card()


func open_shop() -> void:
	_clear_overlay()
	screen = "play"
	Sfx.play("door")


## The menu over the shop: everything stops, wherever you were.
func pause_menu() -> void:
	if screen != "play" or pause_overlay != null:
		return
	pause_overlay = cards.pause_card()
	ui.add_child(pause_overlay)
	get_tree().paused = true


func unpause() -> void:
	get_tree().paused = false
	if pause_overlay != null:
		pause_overlay.queue_free()
		pause_overlay = null


## Leaves in the middle of a day: the shop's as it was this morning when you come back.
func quit_day() -> void:
	unpause()
	_hide_dialogue()
	_show_title()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not Game.is_test_run():
		pause_menu()  # (you went to do something else: they'll wait)


## Saves, once there's a finished day to save. (A brand new shop doesn't replace your old one until then.)
func _keep() -> void:
	if game.day > 1:
		game.save()


func _end_day() -> void:
	close_panel()
	_hide_dialogue()
	var result := game.end_day(sim)
	var r := Game.report(sim, result)
	if game.fired:
		Game.clear_save()
	else:
		game.save()
	screen = "report"
	var fix: Dictionary = sim.bottleneck(game.owned).get("fix", {})
	if not fix.is_empty() and game.can_buy(fix.id) == "":
		shop_tab = "space"  # (the shop opens on what would have helped)
	if result.outcome in ["write_up", "fired"]:
		Sfx.play("strike")
	cards.report(result, r)


const SHOP_TABS := [["staff", "People"], ["machines", "Machines"], ["space", "Extra spots"], ["equipment", "Equipment"], ["skills", "Skills"], ["regulars", "Regulars"]]


## Between days: hire people, buy machines and equipment with cash, and spend skill points.
func _show_upgrades() -> void:
	screen = "upgrades"
	_clear_overlay()
	close_panel()
	shop_buttons.clear()
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.08, 0.12, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(dim)
	overlay = dim
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color("#2b2333")))
	p.position = Vector2(40, 24)
	p.custom_minimum_size = Vector2(1200, 672)
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var name_label := _label(Looks.shop_name(game.shop), 32, Color("#f2cf5b"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	_buyout(top)
	var bar := "Cash %s     Level %d (%d / %d XP)%s" % [Lines.money(game.cash), game.level, game.xp, game.xp_to_next(), "" if game.independent else "     Strikes: %d of %d" % [game.write_ups, Cfg.HEAT.strikes]]
	v.add_child(_label(bar, 20, Color("#a3d07a")))
	var plan := Cfg.plan_for(game.day, game.staff, Cfg.entry(Cfg.SPECIALS, game.special), game.word_of_mouth(), game.independent, "wing" in game.owned)
	var sp := Cfg.entry(Cfg.SPECIALS, game.special)
	v.add_child(_label("Day %d: about %s, %s %s in sales.%s" % [game.day, Lines.plural(plan.customers, "customer"), "aim for" if game.independent else "and corporate wants", Lines.money(plan.goal).trim_suffix(".00"), "  %s: %s" % [sp.name, sp.text] if not sp.is_empty() else ""], 17))
	if plan.full:
		v.add_child(_label("That's as many as %s." % ("this place can take" if "wing" in game.owned else ("fit in here. Expand the shop to take more" if game.independent else "corporate sends a shop this size. Your own shop could take more")), 15, Color("#c8c6d0")))
	for l in _new_job_lines(game.day, "New on day %d" % game.day) + _new_job_lines(game.day + 1, "And on day %d" % (game.day + 1)):
		v.add_child(_label(l[0], 17, l[2]))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	for x in SHOP_TABS:
		var id: String = x[0]
		var pick := func():
			shop_tab = id
			_show_upgrades()
		var b := _button(x[1] + (" (%d)" % game.skill_points if id == "skills" and game.skill_points > 0 else ""), pick, Color("#c9a53a") if shop_tab == id else Color("#5a4e66"))
		b.custom_minimum_size = Vector2(156, 42)
		shop_buttons["tab:" + id] = b
		tabs.add_child(b)
	if shop_tab in ["staff", "space"]:
		_sharing(v)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if shop_tab == "space":  # (a long list)
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.add_child(grid)
		v.add_child(scroll)
	else:
		v.add_child(grid)
	if shop_tab == "regulars":
		grid.columns = 3
		for r in Lines.data("regulars").people:
			grid.add_child(_regular_card(r))
	else:
		for it in {"staff": Cfg.STAFF, "machines": Cfg.MACHINE_SHOP, "equipment": Cfg.EQUIPMENT, "skills": Cfg.SKILLS, "space": Cfg.SPACE}[shop_tab]:
			if it.get("own", false) and not game.independent:
				continue  # (nothing for a shop that isn't yours)
			grid.add_child(_shop_card(it))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for b in [["open", "Open the shop: day %d" % game.day, func(): _start_day(), Color("#5f9e4a")], ["looks", "Decorate and dress up", func(): _show_customize(), Color("#7a52a3")]]:
		var go := _button(b[1], b[2], b[3])
		go.custom_minimum_size = Vector2(300, 50)
		go.add_theme_font_size_override("font_size", 20)
		shop_buttons[b[0]] = go
		row.add_child(go)
	v.add_child(row)


## How many of you there are and what you share, and where to get more of it.
func _sharing(into: Container) -> void:
	var people := game.staff.size() + 1
	var pk := game.perks()
	var have := func(st: String) -> int: return Cfg.ROOM[st] + int(pk.get("room_" + st, 0))
	var share := "%s, %s and %s" % [Lines.plural(have.call("counter"), "register"), Lines.plural(have.call("computer"), "computer"), Lines.plural(have.call("finishing"), "worktable spot")]
	var crowd := game.crowding()
	var words := "Just you, with %s. One more person fits right in." % share
	var color := Color("#a3d07a")
	if people > 1:
		words = "%d of you share %s. " % [people, share]
		if crowd == 0:
			words += "Plenty to go around."
		elif crowd == 1:
			words += "You'll bump into each other now and then."
			color = Color("#f2cf5b")
		else:
			words += "You'll be waiting on each other a lot."
			color = Color("#f2a65a")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := _label(words, 17, color)
	row.add_child(l)
	if shop_tab == "staff" and crowd > 0:
		var pick := func():
			shop_tab = "space"
			_show_upgrades()
		shop_buttons["more_spots"] = _button("Get extra spots", pick, Color("#5f9e4a"))
		row.add_child(shop_buttons["more_spots"])
	into.add_child(row)


## What a day starts, as lines for the shop screen: [words, size, color].
func _new_job_lines(day: int, words: String) -> Array:
	var out: Array = []
	for kind in Cfg.new_jobs(day):
		var need: String = Cfg.NEEDS.get(kind, "")
		if need == "" or need in game.machines:
			out.append(["%s: %s." % [words, Cfg.JOB_NAME[kind]], 17, Color("#7fb0e3")])
		else:
			var m := Cfg.entry(Cfg.MACHINE_SHOP, need)
			out.append(["%s: %s. You need a %s (%s), or they'll leave." % [words, Cfg.JOB_NAME[kind], m.name.to_lower(), Lines.money(m.cost).trim_suffix(".00")], 17, Color("#f2a65a")])
	return out


## The thing you're saving for: the shop itself.
func _buyout(into: Container) -> void:
	if game.independent:
		into.add_child(cards_icon("icon_keys", 40))
		into.add_child(_label("You own this place.", 18, Color("#f2cf5b")))
		return
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	into.add_child(v)
	v.add_child(_label("Buy the shop from corporate: %s" % Lines.money(Cfg.BUYOUT).trim_suffix(".00"), 16, Color("#f2efe6")))
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(300, 14)
	bar.value = 100.0 * game.cash / Cfg.BUYOUT
	Between.style_bar(bar, Color("#f2cf5b"))
	v.add_child(bar)
	var why := game.can_buy_shop()
	var b := _button("Buy it", func():
		if game.buy_shop() == "":
			_keep()
			_show_won(), Color("#c9a53a") if why == "" else Color("#6e6a7c"))
	b.disabled = why != ""
	b.tooltip_text = why
	b.custom_minimum_size = Vector2(110, 44)
	shop_buttons["buyout"] = b
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(12, 0)
	into.add_child(gap)
	into.add_child(b)


## Someone who keeps coming back: their hearts, and a bit about them once you've met.
func _regular_card(r: Dictionary) -> Control:
	var known: Dictionary = game.regulars.get(r.id, {})
	var met := not known.is_empty()
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Art.button_style(Color("#3d3447")))
	card.custom_minimum_size = Vector2(380, 92)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var pic := cards.face(world.rsheet[r.id], 72)
	if not met:
		pic.modulate = Color(0.12, 0.1, 0.15)
	row.add_child(pic)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 1)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(words)
	var hearts: int = known.get("hearts", 0)
	words.add_child(_label(r.name if met else "Someone you haven't met", 18, Color("#f2cf5b") if met else Color("#9a97a8")))
	if met:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 1)
		for i in Cfg.REGULARS.hearts:
			line.add_child(cards_icon("icon_heart" if i < hearts else "icon_heart_empty", 24))
		words.add_child(line)
	var about := _label("%s %s" % [r.about, "A friend: patient, and always tips." if hearts >= Cfg.REGULARS.hearts else ""] if met else "Comes in for %s." % Cfg.JOB_NAME.get(r.kind, "quick copies").to_lower().replace("t-shirts", "T-shirts"), 13, Color("#c8c6d0"))
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(266, 0)
	words.add_child(about)
	return card


const STAFF_BEST := {"counter": "at the counter", "shipping": "at shipping", "computer": "on the computer", "finishing": "at finishing", "printer": "at the printers", "press": "on the heat press"}


## One thing to hire, buy or learn: what it is, what it does, and a button.
func _shop_card(it: Dictionary) -> Control:
	var id: String = it.id
	var why := ""
	var label := ""
	var title: String = it.name
	var text: String = it.get("text", "")
	var have := false
	match shop_tab:
		"staff":
			var level: int = game.staff.get(id, 0)
			have = level > 0
			why = game.can_hire(id)
			var lv: Dictionary = Cfg.STAFF_LEVELS[(level if have else it.level) - 1]
			title = "%s, %s" % [it.name, lv.name.to_lower()]
			label = "Fully trained" if game.staff_cost(id) < 0 else "%s %s" % ["Train" if have else "Hire", Lines.money(game.staff_cost(id)).trim_suffix(".00")]
			text = "%s Quickest %s. %s" % [lv.about, STAFF_BEST[it.best], it.about]
			if not have:
				text = "Does everything you do. %s Brings in about %d more customers a day." % [text, lv.customers]
			elif level < Cfg.STAFF_LEVELS.size():
				var up: Dictionary = Cfg.STAFF_LEVELS[level]
				text = "%s\nNext: %s. %s About %d more customers a day." % [text, up.name.to_lower(), up.about, up.customers - lv.customers]
		"skills":
			have = id in game.skills
			why = game.can_learn(id)
			label = "Learned" if have else "Learn"
		_:
			have = id in game.owned or id in game.machines
			why = game.can_buy(id)
			label = "Yours" if have else "Buy %s" % Lines.money(it.cost).trim_suffix(".00")
			if shop_tab == "machines":
				var starts: int = Cfg.NEEDS.keys().filter(func(k): return Cfg.NEEDS[k] == id).map(func(k): return Cfg.STARTS[k]).min()
				text += "" if have else (" People ask from day %d." % starts if starts > game.day else " People are asking for this now.")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Art.button_style(Color("#3a5a3a") if have else Color("#3d3447")))
	card.custom_minimum_size = Vector2(578, 72)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var pic := _shop_picture(it)
	if pic != null:
		row.add_child(pic)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	words.add_theme_constant_override("separation", 0)
	words.add_child(_label(title, 18, Color("#f2cf5b") if have else Color("#f2efe6")))
	var desc := _label(text, 14, Color("#d8d6de"))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(300, 0)
	words.add_child(desc)
	if shop_tab in ["staff", "space"] and not have and why != "" and why != "Not enough cash.":
		words.add_child(_label(why, 13, Color("#f2a65a")))
	if shop_tab == "space" and not have and it.get("room", "") != "" and it.room == game.slow_spot():
		words.add_child(_label("People waited on each other for this yesterday.", 13, Color("#f2cf5b")))
	row.add_child(words)
	var get_it := func():
		var err: String = game.hire(id) if shop_tab == "staff" else (game.learn(id) if shop_tab == "skills" else game.buy(id))
		if err == "":
			Sfx.play("paid")
			_keep()
			world.dress(game)
		_show_upgrades()
	var b := _button(label, get_it, Color("#5f9e4a") if why == "" else Color("#6e6a7c"))
	b.disabled = why != ""
	b.tooltip_text = why
	b.custom_minimum_size = Vector2(132, 44)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shop_buttons[id] = b
	row.add_child(b)
	return card


## A person's face, or the machine itself.
func _shop_picture(it: Dictionary) -> Control:
	var tex: Texture2D = null
	if shop_tab == "staff":
		world.dress(game)
		var face := AtlasTexture.new()
		face.atlas = world.ssheet[it.id]
		face.region = Rect2(0, 0, 18, 20)
		tex = face
	elif shop_tab == "machines":
		tex = Art.tex(it.id)
	elif shop_tab == "space":
		tex = Art.tex(World.EXTRAS.get(it.id, {}).get("art", "register" if it.id != "wing" else "icon_keys"))
	if tex == null:
		return null
	var pic := TextureRect.new()
	pic.texture = tex
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.custom_minimum_size = Vector2(72, 64)
	return pic


func _show_ending() -> void:
	screen = "ending"
	sim = null
	world.vis.clear()
	world.svis.clear()
	cards.lost()


func _show_won() -> void:
	screen = "won"
	sim = null
	world.vis.clear()
	world.svis.clear()
	cards.won()


# =====================================================================================================
# acting
# =====================================================================================================

## The one way the screen acts on the sim.
func act(req: Dictionary) -> void:
	if sim == null:
		return
	var err := ""
	match req.type:
		"next_please":
			err = sim.next_please()
			if err == "":
				open_dialogue()
		"talk":
			open_dialogue()
		"go_home":
			err = sim.go_home()
		_:
			err = sim.start_task(req)
	if err != "":
		toast(err, Color("#f2a65a"))


func go_to(station: String, near := world.player) -> void:
	close_panel()
	if world.near_station() == station and near.distance_to(world.player) < 90.0:
		open_panel(station)
	else:
		world.walk_to_station(station, near)


func open_panel(st: String) -> void:
	if screen != "play" or not dialogue.is_empty():
		return
	panel_station = st
	_auto_checkout()
	panel.open(st)
	world.stop()
	world.walk_to(world.spot_for(st).at)  # (the last step, up to where you work)


## Checkout isn't something you do, it just happens: at the counter with their order, it runs by itself.
func _auto_checkout() -> void:
	if panel_station != "counter" or paused or sim.task != null or not dialogue.is_empty():
		return
	var step := sim.current_step()
	if step.get("type", "") in Sim.CHECKOUT:
		sim.start_task(sim._req_for(step))


func close_panel() -> void:
	if panel:
		panel.close()
	panel_station = ""


func open_dialogue() -> void:
	var c: Variant = sim.talking()
	if c == null:
		return
	close_panel()
	dialogue = {"customer_id": c.id, "lines": sim.request_lines(c), "i": 0}
	_show_dialogue_line()


func ask_again() -> void:
	act({"type": "ask_again"})
	open_dialogue()


func _show_dialogue_line() -> void:
	var c: Dictionary = sim.cust(dialogue.customer_id)
	var name: String = c.name
	var like := Person.words(Person.of(c))
	if like != "":
		name += "  (%s)" % like
	dlg_name.text = name
	dlg_name.add_theme_color_override("font_color", Color("#f2cf5b"))
	dlg_text.text = dialogue.lines[dialogue.i]
	for b in dlg_says.get_children():
		dlg_says.remove_child(b)
		b.queue_free()
	for old in dlg_face.get_children():
		dlg_face.remove_child(old)
		old.queue_free()
	dlg_face.add_child(cards.face(world.sheet_of(c), 88))
	# After they've said why they came, you can say something back. You never have to.
	var says: Array = sim.replies(c) if dialogue.i == 0 else []
	for i in says.size():
		var b := _button("%d  %s" % [i + 1, says[i][1]], say_back.bind(says[i][0]), Color("#4c6b8a"))
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size = Vector2(0, 38)
		dlg_says.add_child(b)
	dlg_says.visible = not says.is_empty()
	dlg_hint.text = "Say something back, or click or press Space to go on." if not says.is_empty() else "Click, Space or Enter for more.  The clock stops while they talk."
	dlg.visible = true
	_place_dialogue()
	_place_dialogue.call_deferred()  # (again once the words have wrapped)


func _place_dialogue() -> void:
	dlg.reset_size()
	dlg.position = Vector2(20, 706 - dlg.get_combined_minimum_size().y)


## You say something back, and they answer. If it's their kind of thing, you can see it.
func say_back(what: String) -> void:
	if dialogue.is_empty():
		return
	var c: Dictionary = sim.cust(dialogue.customer_id)
	var answer := sim.chat(c, what)
	if answer == "":
		return
	dialogue.lines[0] = answer
	_show_dialogue_line()
	if c.get("warm", false):
		dlg_name.text = "%s liked that" % c.name
		dlg_name.add_theme_color_override("font_color", Color("#a5d67b"))
		Sfx.play("heart")


func advance_dialogue() -> void:
	if dialogue.is_empty():
		return
	dialogue.i += 1
	if dialogue.i < dialogue.lines.size():
		_show_dialogue_line()
		return
	_hide_dialogue()
	if sim.current_step().get("type", "") == "talk":
		sim.start_task({"type": "talk"})
	open_panel("counter")


func _hide_dialogue() -> void:
	dialogue = {}
	dlg.visible = false


func toast(text: String, color := Color("#f7f5ee")) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.05, 0.07, 0.09, 0.88), 6))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _label(text, 14, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(266, 0)
	p.add_child(l)
	toasts.add_child(p)
	while toasts.get_child_count() > 3:
		toasts.get_child(0).free()
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


# =====================================================================================================
# the loop
# =====================================================================================================

## Game minutes per real second: slow while something waits on you, stopped while a customer talks, fast when
## nothing's going on, slower after close.
func _rate() -> float:
	if paused or not dialogue.is_empty():
		return 0.0
	var base: float = Cfg.CLOCK.speeds[speed_i]
	if sim.closed:
		return base * Cfg.CLOCK.overtime
	if sim.task != null:
		return base
	if not sim.current_step().is_empty() or panel.visible:
		return base * Cfg.CLOCK.deciding * sim.perks.get("work_speed", 1.0)
	if not sim.line().is_empty():
		return base * Cfg.CLOCK.deciding
	if sim.active_count() == 0 and sim.workflow == null:
		return base * Cfg.CLOCK.quiet
	return base


func _process(dt: float) -> void:
	if screen != "play" or sim == null:
		return
	if not panel.visible and dialogue.is_empty() and sim.task == null:
		var dir := Vector2.ZERO
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir.x -= 1
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir.x += 1
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			dir.y -= 1
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			dir.y += 1
		world.move(dir, dt)
	sim.here = "counter" if not dialogue.is_empty() else (panel_station if panel.visible else "")
	sim.tick(_rate() * dt)
	_drain_events()
	_auto_checkout()
	if sim.over:
		_end_day()
		return
	_update_hud()


func _drain_events() -> void:
	for e in sim.events:
		match e.kind:
			"customer_arrived":
				var c: Variant = sim.cust(e.customer_id)
				Sfx.play("door")
				if c != null and c.get("regular", "") != "" and c.kind != "order_pickup":
					toast("%s is here!" % c.name, Color("#f2cf5b"))
				elif c != null and panel_station != "counter":
					toast(("%s is here for their order." % c.name) if e.get("ready", false) or c.kind == "order_pickup" else "Ding. %s walked in." % c.name, Color("#7fb0e3"))
			"failure":
				toast(e.text, Color("#ef8a7d"))
				Sfx.play("bad")
			"bad_luck":
				Sfx.play("warn")
				toast(e.text, Color("#f2a65a"))
			"message":
				Sfx.play("mail")
				toast("New email: %s" % e.subject, Color("#b18bd6"))
			"review":
				toast("New %d-star review" % e.stars, Color("#f2cf5b"))
			"truck_arrived":
				Sfx.play("truck")
				toast("The carrier truck is here.", Color("#7fb0e3"))
			"closed":
				Sfx.play("closing")
				toast("5:00 PM. The door's locked.", Color("#f2cf5b"))
			"box_ripped":
				Sfx.play("bad")
				toast("The box ripped. Pack it again.", Color("#f2a65a"))
			"paper_out":
				Sfx.play("warn")
				toast("The printer's out of paper.", Color("#f2a65a"))
			"put_down":
				toast("%s Someone will pick this one up." % e.text, Color("#c8c6d0"))
				close_panel()
			"reply":
				if e.get("by", "") == "":
					panel.reply = e if panel_station == "counter" else {}
					toast("%s: \"%s\" %s" % [e.name, e.text, e.result], Color("#f2a65a") if e.no else Color("#f2cf5b"))
			"caption":
				toast("\"%s\"" % e.text, Color("#c8c6d0"))
			"task_done":
				_after_task(e.type)
			"paid":
				world.float_text(_where(e) - Vector2(0, 54), "+%s" % Lines.money(e.cents), Color("#a3d07a"))
				Sfx.play("paid")
			"heart":
				toast("%s likes it here. +1 heart" % e.name, Color("#ef8a7d"))
				var at: Vector2 = world.vis.get(e.customer_id, world.player)
				world.float_text(at - Vector2(0, 60), "+1 heart", Color("#ef8a7d"))
				world.burst(at - Vector2(0, 40), [Color("#c9474f"), Color("#ef8a7d")], 10)
				Sfx.play("heart")
			"judged":
				var good: bool = e.good
				world.float_text(_where(e) - Vector2(0, 34), e.text, Color("#f2cf5b") if good else Color("#c9474f"))
				if good:
					Sfx.play("tip", 1.0 + mini(sim.streak, 10) * 0.02)
					world.burst(_where(e) - Vector2(0, 30), [Color("#f2cf5b"), Color("#fbe8a0"), Color("#f2a65a")])
				else:
					toast(e.text, Color("#ef8a7d"))
					Sfx.play("bad")
	sim.events.clear()


## Where something just happened: at you, or at whichever employee did it.
func _where(e: Dictionary) -> Vector2:
	if e.has("at"):  # (paid at the machine)
		return World.STATIONS[e.at].rect.get_center()
	return world.svis.get(e.get("by", ""), world.player)


## After a step: stay at this station if the next step's here, else step back so the arrow shows where to go.
func _after_task(type: String) -> void:
	if type == "talk" or type == "ask_again":
		return
	var step := sim.current_step()
	if panel.visible and not step.is_empty() and step.station != panel_station:
		close_panel()
	elif type in Sim.CHECKOUT and step.is_empty() and sim.line().is_empty():
		close_panel()  # (all done, and nobody's next)


func _update_hud() -> void:
	lbl_clock.text = "Day %d   %s%s" % [sim.day, Lines.clock(sim.time), "  closed" if sim.closed else ""]
	var mood := Sim.manager_mood(sim.manager.heat)
	meter.visible = not game.independent
	lbl_yours.visible = game.independent
	meter.heat = sim.manager.heat
	meter.strikes = game.write_ups
	if mood != last_mood:
		if mood == "furious":
			toast("Corporate is furious. End the day like this and it's a strike.", Color("#ef8a7d"))
		elif mood == "annoyed" and last_mood == "calm":
			toast("Corporate is getting annoyed with you.", Color("#f2a65a"))
		last_mood = mood
	lbl_sales.text = "Sales %s of %s" % [Lines.money(sim.revenue), Lines.money(sim.plan.goal).trim_suffix(".00")]
	goal_bar.visible = true
	goal_bar.value = 100.0 * sim.revenue / sim.plan.goal
	var who := sim.helping_name()
	if sim.workflow != null:
		lbl_doing.text = ("Helping %s: %s" % [who, sim.workflow_label()]) if who != "" else sim.workflow_label()
	else:
		lbl_doing.text = "Free" + ("  ·  %d in line" % sim.line().size() if not sim.line().is_empty() else "")
	var sug := sim.suggested()
	if sug.is_empty():
		btn_next.text = "Next: nothing. Wait for someone."
	else:
		var where: String = Sim.STATION_LABEL.get(sug.station, "Door")
		btn_next.text = "Next: %s  (%s)" % [sug.text, where]
	btn_home.visible = sim.closed
	day_icon.visible = not sim.special.is_empty()
	if day_icon.visible:
		day_icon.texture = Art.icon(sim.special.icon)
		day_icon.tooltip_text = "%s. %s" % [sim.special.name, sim.special.text]
	streak_row.visible = sim.streak >= 2
	lbl_streak.text = "%d great" % sim.streak if sim.streak < 100 else str(sim.streak)
	if sim.streak != streak_was:
		if sim.streak == 0 and streak_was >= 3:
			toast("There goes your streak of %d." % streak_was, Color("#f2a65a"))
		streak_was = sim.streak
	for i in speed_buttons.size():
		var on := (i == 0 and paused) or (i > 0 and not paused and speed_i == i - 1)
		speed_buttons[i].modulate = Color(1, 0.85, 0.3) if on else Color(1, 1, 1)
	_update_notes()
	var th: Variant = sim.thought
	lbl_thought.text = ("You think: \"%s\"" % th.text) if th != null and sim.time - th.at < Cfg.THOUGHTS.shown_for else ""
	var tail: Array = []
	for i in range(maxi(0, sim.log_lines.size() - 3), sim.log_lines.size()):
		var l: Dictionary = sim.log_lines[i]
		tail.append("%s  %s" % [Lines.clock(l.time), l.text])
	lbl_log.text = "\n".join(tail)
	if dev:
		dev_label.visible = true
		dev_label.text = "DEV  heat %.1f %s  active %d of %d  arrivals %d of %d  N: skip 10" % [sim.manager.heat, sim.manager.heat_by, sim.active_count(), sim.plan.at_once, sim.director.arrivals, sim.plan.customers]
	else:
		dev_label.visible = false


func _update_notes() -> void:
	var notes := sim.notes()
	var per_page := 4
	var pages := maxi(1, ceili(notes.size() / float(per_page)))
	notes_page = notes_page % pages
	var s := str(notes) + str(notes_page)
	if s == notes_sig:
		return
	notes_sig = s
	for ch in rail_notes.get_children():
		ch.queue_free()
	if notes.is_empty():
		rail_notes.add_child(_label("No orders yet.", 15, Color("#9a97a8")))
		return
	for i in range(notes_page * per_page, mini(notes.size(), (notes_page + 1) * per_page)):
		var n: Dictionary = notes[i]
		var col := Color("#fbe8a0")
		if n.rank == 1:
			col = Color("#a3d07a")
		elif n.done:
			col = Color("#c8c6d0")
		elif n.late:
			col = Color("#ef8a7d")
		var p := PanelContainer.new()
		var sb := _box(col, 3)
		sb.set_content_margin_all(6)
		p.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		p.add_child(v)
		var t := _label(n.text, 13, Color("#2b2333"))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(264, 0)
		v.add_child(t)
		var nx := _label(("Done" if n.done else "Next: " + n.next), 13, Color("#3a6b3a") if n.rank == 1 else Color("#5a4e66"))
		nx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nx.custom_minimum_size = Vector2(264, 0)
		v.add_child(nx)
		if n.done:
			p.modulate = Color(1, 1, 1, 0.55)
		rail_notes.add_child(p)
	if pages > 1:
		var next_page := func():
			notes_page += 1
			notes_sig = ""
		rail_notes.add_child(_button("+%d more (page %d of %d)" % [notes.size() - per_page, notes_page + 1, pages], next_page))


# =====================================================================================================
# input
# =====================================================================================================

func _unhandled_input(event: InputEvent) -> void:
	if screen != "play" or sim == null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if panel.visible:
					close_panel()
				else:
					pause_menu()
			KEY_E, KEY_ENTER, KEY_KP_ENTER:
				if not dialogue.is_empty():
					advance_dialogue()
				elif not panel.visible:
					var near := world.near_station()
					if near != "":
						open_panel(near)
			KEY_SPACE:
				if not dialogue.is_empty():
					advance_dialogue()
				else:
					paused = not paused
			KEY_1, KEY_2, KEY_3 when not dialogue.is_empty():
				var says := sim.replies(sim.cust(dialogue.customer_id)) if dialogue.i == 0 else []
				if event.keycode - KEY_1 < says.size():
					say_back(says[event.keycode - KEY_1][0])
			KEY_1, KEY_2, KEY_3:
				speed_i = event.keycode - KEY_1
				paused = false
			KEY_G:
				if sim.closed:
					act({"type": "go_home"})
			KEY_QUOTELEFT:
				dev = not dev
			KEY_N:
				if dev:
					sim.tick(10)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not dialogue.is_empty():
			advance_dialogue()
			return
		if sim.task != null:
			return
		var p := world.get_local_mouse_position()
		if p.y < 0 or p.x > world.width():
			return
		if panel.visible:
			close_panel()
		var hit := world.hit_at(p)
		if not hit.is_empty():
			go_to(hit.station, hit.near)
		else:
			world.walk_to(p)
