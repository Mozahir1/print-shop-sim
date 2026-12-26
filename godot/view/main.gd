extends Node2D
## The controller: owns the game and today's sim, runs the clock, and builds the screen (top bar, the shop,
## the right rail of sticky notes, the dialogue box, the station panel, and the between-day screens).
##
## Screen regions are fixed so nothing overlaps: top bar y 0-64, the shop x 0-980, the right rail x 980-1280.
## Controls: click or tap to walk (click a station to walk up to it), WASD / arrows to walk, E or Enter to use the
## station you're at, Space to pause, 1-3 for speed, Esc to step back, G to go home after 5, backtick for dev.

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
var overlay: Control
var dev_label: Label


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("#263238"))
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
	dev_label = _label("", 14, Color("#ffeb3b"))
	dev_label.position = Vector2(16, 600)
	dev_label.visible = false
	ui.add_child(dev_label)
	Settings.load_saved()
	_show_title()


# =====================================================================================================
# building the screen
# =====================================================================================================

func _label(text: String, size := 18, color := Color("#eceff1")) -> Label:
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
	bar.add_theme_stylebox_override("panel", _box(Color("#102027")))
	bar.position = Vector2.ZERO
	bar.size = Vector2(1280, 64)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, 64)
	ui.add_child(bar)
	lbl_clock = _label("", 22, Color("#ffffff"))
	lbl_clock.position = Vector2(14, 4)
	bar.add_child(lbl_clock)
	meter = CorporateMeter.new()
	meter.position = Vector2(326, 8)
	meter.visible = false
	bar.add_child(meter)
	lbl_sales = _label("", 16, Color("#c5e1a5"))
	lbl_sales.position = Vector2(590, 6)
	bar.add_child(lbl_sales)
	goal_bar = ProgressBar.new()
	goal_bar.show_percentage = false
	goal_bar.position = Vector2(800, 10)
	goal_bar.size = Vector2(84, 14)
	goal_bar.custom_minimum_size = Vector2(84, 14)
	for part in [["background", Color("#3d3447")], ["fill", Color("#a3d07a")]]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = part[1]
		if part[0] == "background":
			sb.border_color = Color("#2b2333")
			sb.set_border_width_all(2)
			sb.set_expand_margin_all(2)
		goal_bar.add_theme_stylebox_override(part[0], sb)
	goal_bar.visible = false
	bar.add_child(goal_bar)
	lbl_doing = _label("", 15, Color("#b0bec5"))
	lbl_doing.position = Vector2(14, 38)
	bar.add_child(lbl_doing)
	var go_next := func():
		var sug: Dictionary = sim.suggested() if sim != null else {}
		if not sug.is_empty() and World.STATIONS.has(sug.station):
			go_to(sug.station)
	btn_next = _button("", go_next, Color("#5d4b00"))
	btn_next.position = Vector2(590, 27)
	btn_next.add_theme_font_size_override("font_size", 15)
	btn_next.add_theme_color_override("font_color", Color("#ffca28"))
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
	btn_home = _button("Go home", func(): act({"type": "go_home"}), Color("#2e7d32"))
	btn_home.position = Vector2(1120, 34)
	btn_home.add_theme_font_size_override("font_size", 14)
	btn_home.visible = false
	bar.add_child(btn_home)


func _build_rail() -> void:
	var rail := Panel.new()
	rail.add_theme_stylebox_override("panel", _box(Color("#1c262b")))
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
	v.add_child(_label("Sticky notes", 18, Color("#ffca28")))
	rail_notes = VBoxContainer.new()
	rail_notes.add_theme_constant_override("separation", 6)
	v.add_child(rail_notes)
	v.add_child(HSeparator.new())
	lbl_thought = _label("", 15, Color("#cfd8dc"))
	lbl_thought.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_thought.custom_minimum_size = Vector2(280, 0)
	v.add_child(lbl_thought)
	v.add_child(HSeparator.new())
	lbl_log = _label("", 13, Color("#90a4ae"))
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
	var v := VBoxContainer.new()
	dlg.add_child(v)
	dlg_name = _label("", 20, Color("#ffca28"))
	v.add_child(dlg_name)
	dlg_text = _label("", 22)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_text.custom_minimum_size = Vector2(900, 60)
	v.add_child(dlg_text)
	v.add_child(_label("Click, Space or Enter for more.  The clock stops while they talk.", 14, Color("#90a4ae")))
	ui.add_child(dlg)


# =====================================================================================================
# screens between days
# =====================================================================================================

func _clear_overlay() -> void:
	if overlay:
		overlay.queue_free()
		overlay = null


func _overlay(lines: Array, buttons: Array) -> void:
	_clear_overlay()
	close_panel()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(dim)
	overlay = dim
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(Color("#1c262b"), 12))
	p.position = Vector2(240, 70)
	p.custom_minimum_size = Vector2(800, 0)
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	for l in lines:
		var lab := _label(l[0], l[1], l[2] if l.size() > 2 else Color("#eceff1"))
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lab.custom_minimum_size = Vector2(770, 0)
		v.add_child(lab)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	for b in buttons:
		var btn := _button(b[0], b[1], Color("#2e7d32"))
		btn.custom_minimum_size = Vector2(220, 52)
		btn.add_theme_font_size_override("font_size", 20)
		row.add_child(btn)
	v.add_child(row)


func _show_title() -> void:
	screen = "title"
	sim = null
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
	world.truck_x = 760.0
	world.stop()
	notes_sig = ""
	screen = "day_start"
	last_mood = Sim.manager_mood(sim.manager.heat)
	var unread := 0
	for m in sim.messages:
		if not m.read:
			unread += 1
	var lines: Array = [
		["Day %d at %s" % [sim.day, Looks.shop_name(game.shop)], 36, Color("#ffca28")],
		["Corporate wants %s in sales today. Expect about %s." % [Lines.money(sim.plan.goal).trim_suffix(".00"), Lines.plural(sim.plan.customers, "customer")], 20],
	]
	lines.append_array(_new_job_lines(sim.day, "New today"))
	lines.append(["Cash %s   Level %d" % [Lines.money(game.cash), game.level], 18, Color("#a3d07a")])
	if game.write_ups > 0:
		var left: int = Cfg.HEAT.strikes - game.write_ups
		lines.append(["Strikes from corporate: %d of %d. %s and you lose the shop." % [game.write_ups, Cfg.HEAT.strikes, "One more" if left == 1 else "%d more" % left], 18, Color("#ffab91")])
	elif sim.day == 1:
		lines.append(["Keep corporate happy: help people before they give up, and make your sales. Three strikes and you lose the shop.", 18, Color("#cfd8dc")])
	if unread > 0:
		lines.append(["%s waiting on the computer." % Lines.plural(unread, "email"), 18])
	if sim.thought != null:
		lines.append(["\"%s\"" % sim.thought.text, 18, Color("#cfd8dc")])
	var open_shop := func():
		_clear_overlay()
		screen = "play"
	_overlay(lines, [["Open the shop", open_shop], ["Buy and hire", func(): _show_upgrades()], ["Change the look", func(): _show_customize(true)]])


## What starts on a day, and whether you can do it.
func _new_job_lines(day: int, words: String) -> Array:
	var out: Array = []
	for kind in Cfg.new_jobs(day):
		var need: String = Cfg.NEEDS.get(kind, "")
		if need == "" or need in game.machines:
			out.append(["%s: %s." % [words, Cfg.JOB_NAME[kind]], 20, Color("#7fb0e3")])
		else:
			var m := Cfg.entry(Cfg.MACHINE_SHOP, need)
			out.append(["%s: %s. You need a %s (%s), or people will leave and corporate will hear about it." % [words, Cfg.JOB_NAME[kind], m.name.to_lower(), Lines.money(m.cost).trim_suffix(".00")], 20, Color("#f2a65a")])
	return out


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
	var lines: Array = [
		["End of day %d" % r.day, 34, Color("#ffca28")],
		["Served %d   Late orders %d   Walked out %d   Turned away %d" % [r.served, r.late, r.left, r.turned_away], 18],
		["Sales %s. Corporate wanted %s%s" % [r.revenue, r.goal, ". You made it!" if r.met else ", so you came up short."], 20, Color("#a3d07a") if r.met else Color("#ffab91")],
	]
	if r.home != "":
		lines.append([r.home, 17, Color("#b0bec5")])
	if r.failures.is_empty():
		lines.append(["Nothing went wrong today.", 17, Color("#c5e1a5")])
	else:
		lines.append(["What went wrong:", 18, Color("#ffab91")])
		for i in mini(6, r.failures.size()):
			lines.append(["  " + r.failures[i], 16])
		if r.failures.size() > 6:
			lines.append(["  ...and %d more." % (r.failures.size() - 6), 16])
	lines.append([r.tone, 18, Color("#cfd8dc")])
	if result.outcome != "none":
		lines.append(["%s %s" % [r.verdict, "That makes %d of %d." % [mini(game.write_ups, Cfg.HEAT.strikes), Cfg.HEAT.strikes] if result.outcome in ["write_up", "fired"] else ""], 20, Color("#ef8a7d") if result.outcome != "warning" else Color("#ffca28")])
	if r.cleared:
		lines.append(["Three good days in a row. Corporate took a strike back.", 20, Color("#a3d07a")])
	var earned := "You have %s now.   XP +%d" % [Lines.money(game.cash), r.xp]
	lines.append([earned, 20, Color("#a3d07a")])
	if r.reviews > 0:
		lines.append(["%s today, %.1f stars on average." % [Lines.plural(r.reviews, "new review"), r.stars], 18, Color("#f2cf5b")])
	if r.levels > 0:
		lines.append(["Level up! You're level %d. A skill point to spend." % game.level, 20, Color("#f2cf5b")])
	if game.fired:
		_overlay(lines, [["See what happens", func(): _show_ending()]])
	else:
		lines.append_array(_new_job_lines(game.day, "Tomorrow"))
		_overlay(lines, [["Buy and hire", func(): _show_upgrades()], ["Quit to title", func(): _show_title()]])


const SHOP_TABS := [["staff", "People"], ["machines", "Machines"], ["equipment", "Equipment"], ["skills", "Skills"]]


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
	p.add_theme_stylebox_override("panel", _box(Color("#1c262b")))
	p.position = Vector2(40, 24)
	p.custom_minimum_size = Vector2(1200, 672)
	dim.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(_label(Looks.shop_name(game.shop), 32, Color("#f2cf5b")))
	var bar := "Cash %s     Level %d (%d / %d XP)     Skill points: %d     Strikes: %d of %d" % [Lines.money(game.cash), game.level, game.xp, game.xp_to_next(), game.skill_points, game.write_ups, Cfg.HEAT.strikes]
	v.add_child(_label(bar, 20, Color("#a3d07a")))
	var plan := Cfg.day_plan(game.day)
	v.add_child(_label("Day %d: about %s, and corporate wants %s in sales." % [game.day, Lines.plural(plan.customers, "customer"), Lines.money(plan.goal).trim_suffix(".00")], 18))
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
		b.custom_minimum_size = Vector2(180, 42)
		shop_buttons["tab:" + id] = b
		tabs.add_child(b)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for it in {"staff": Cfg.STAFF, "machines": Cfg.MACHINE_SHOP, "equipment": Cfg.EQUIPMENT, "skills": Cfg.SKILLS}[shop_tab]:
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


## One thing to hire, buy or learn: what it is, what it does, and a button.
func _shop_card(it: Dictionary) -> Control:
	var id: String = it.id
	var why := ""
	var label := ""
	var title: String = it.name
	var text: String = it.text
	var have := false
	match shop_tab:
		"staff":
			var level: int = game.staff.get(id, 0)
			have = level > 0
			why = game.can_hire(id)
			title = "%s, %s" % [it.name, it.role.to_lower()]
			if have:
				title += "  (level %d of %d)" % [level, it.cost.size()]
			label = "Fully trained" if game.staff_cost(id) < 0 else "%s %s" % ["Train" if have else "Hire", Lines.money(game.staff_cost(id)).trim_suffix(".00")]
			text = "%s %s" % [it.text, it.about if not have else "Training makes them faster and better at it."]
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
	row.add_child(words)
	var get_it := func():
		var err: String = game.hire(id) if shop_tab == "staff" else (game.learn(id) if shop_tab == "skills" else game.buy(id))
		if err == "":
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
	var e: Dictionary = game.ending
	sim = null
	world.vis.clear()
	world.svis.clear()
	var sold := 0
	var served := 0
	for r in game.results:
		sold += r.get("earned", 0)
		served += r.get("served", 0)
	_overlay([
		["You lost the shop", 44, Color("#ef5350")],
		["Three strikes. Corporate pulled your franchise and changed the locks.", 22, Color("#ffab91")],
		[e.text, 18],
		[e.message, 17, Color("#cfd8dc")],
		["\"%s\"" % e.mc, 17, Color("#b0bec5")],
		["%s kept its doors open for %s, served %s and sold %s." % [Looks.shop_name(game.shop), Lines.plural(game.day, "day"), Lines.plural(served, "customer"), Lines.money(sold)], 20, Color("#f2cf5b")],
	], [["New shop", func(): new_shop()], ["Title", func(): _show_title()]])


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
		toast(err, Color("#ffcc80"))


func go_to(station: String) -> void:
	close_panel()
	if world.near_station() == station:
		open_panel(station)
	else:
		world.walk_to_station(station)


func open_panel(st: String) -> void:
	if screen != "play" or not dialogue.is_empty():
		return
	panel_station = st
	_auto_checkout()
	panel.open(st)
	world.stop()
	world.player = World.STATIONS[st].stand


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
	if c.trait != null:
		name += "  (%s)" % c.trait
	dlg_name.text = name
	dlg_text.text = dialogue.lines[dialogue.i]
	dlg.visible = true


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


func toast(text: String, color := Color("#ffffff")) -> void:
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
	if not sim.current_step().is_empty() or not sim.line().is_empty() or panel.visible:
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
				if c != null and panel_station != "counter":
					toast(("%s is here for their order." % c.name) if e.get("ready", false) or c.kind == "order_pickup" else "Ding. %s walked in." % c.name, Color("#b3e5fc"))
			"failure":
				toast(e.text, Color("#ff8a80"))
			"bad_luck":
				toast(e.text, Color("#ffcc80"))
			"message":
				toast("New email: %s" % e.subject, Color("#e1bee7"))
			"review":
				toast("New %d-star review" % e.stars, Color("#f2cf5b"))
			"truck_arrived":
				toast("The carrier truck is here.", Color("#b3e5fc"))
			"closed":
				toast("5:00 PM. The door's locked.", Color("#ffca28"))
			"box_ripped":
				toast("The box ripped. Pack it again.", Color("#ffcc80"))
			"paper_out":
				toast("The printer's out of paper.", Color("#ffcc80"))
			"caption":
				toast("\"%s\"" % e.text, Color("#cfd8dc"))
			"task_done":
				_after_task(e.type)
			"paid":
				world.float_text(_where(e) - Vector2(0, 54), "+%s" % Lines.money(e.cents), Color("#a3d07a"))
			"judged":
				var good: bool = e.good
				world.float_text(_where(e) - Vector2(0, 34), e.text, Color("#ffd54f") if good else Color("#ef5350"))
				if not good:
					toast(e.text, Color("#ff8a80"))
	sim.events.clear()


## Where something just happened: at you, or at whichever employee did it.
func _where(e: Dictionary) -> Vector2:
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
	meter.visible = true
	meter.heat = sim.manager.heat
	meter.strikes = game.write_ups
	if mood != last_mood:
		if mood == "furious":
			toast("Corporate is furious. End the day like this and it's a strike.", Color("#ff8a80"))
		elif mood == "annoyed" and last_mood == "calm":
			toast("Corporate is getting annoyed with you.", Color("#ffcc80"))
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
		rail_notes.add_child(_label("No orders yet.", 15, Color("#78909c")))
		return
	for i in range(notes_page * per_page, mini(notes.size(), (notes_page + 1) * per_page)):
		var n: Dictionary = notes[i]
		var col := Color("#fff59d")
		if n.rank == 1:
			col = Color("#a5d6a7")
		elif n.done:
			col = Color("#e0e0e0")
		elif n.late:
			col = Color("#ef9a9a")
		var p := PanelContainer.new()
		var sb := _box(col, 3)
		sb.set_content_margin_all(6)
		p.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		p.add_child(v)
		var t := _label(n.text, 13, Color("#3e2723"))
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		t.custom_minimum_size = Vector2(264, 0)
		v.add_child(t)
		var nx := _label(("Done" if n.done else "Next: " + n.next), 13, Color("#1b5e20") if n.rank == 1 else Color("#5d4037"))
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
		if p.y < 0 or p.x * World.ZOOM > RAIL_X:
			return
		if panel.visible:
			close_panel()
		var st := world.station_at(p)
		if st != "":
			go_to(st)
		else:
			world.walk_to(p)
