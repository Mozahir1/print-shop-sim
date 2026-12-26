class_name Title
extends Control
## The title screen: your street in the morning. People walk by (some go in), the carrier truck goes past, paper blows
## down the road, and the logo prints itself, one ink at a time. The menu's on the left.
## main.gd makes one and frees it when a day starts.

const GROUND := 572.0  # where the buildings meet the sidewalk
const CURB := 632.0
const SHOP_AT := Vector2(740, GROUND)  # bottom left
const DOOR_X := 1044.0
const LOGO_AT := Vector2(64, 44)
const INKS := [Color("#41a6d6"), Color("#d6518f"), Color("#f2cf5b")]  # cyan, magenta, yellow, then black over them
const PRINT_TIME := 1.1

var main: Node
var saved: Game = null
var t := 0.0
var people: Array = []  # {pos, dir, speed, sheet, goes_in, gone}
var next_person := 0.0
var papers: Array = []
var truck_x := -700.0
var menu: Control
var buttons := {}  # name -> Button (tests press them)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	for i in 9:
		papers.append({"x": randf() * 1500.0, "y": randf_range(260, 690), "speed": randf_range(40, 90), "seed": randf() * 10.0})
	for i in 4:
		_add_person(randf_range(60, 1220))
	_show_menu()


# =====================================================================================================
# the menu
# =====================================================================================================

func _swap(to: Control) -> void:
	if menu != null:
		menu.queue_free()
	buttons.clear()
	menu = to
	menu.position = Vector2(64, 250)
	add_child(menu)


func _menu_button(into: Container, name: String, text: String, cb: Callable, color := Color("#5a4e66"), width := 330.0) -> Button:
	var b := Button.new()
	b.text = text
	Art.style_button(b, color)
	# (arrow keys and Enter work too, so the picked one needs to show)
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Color("#f2cf5b")
	ring.set_border_width_all(4)
	b.add_theme_stylebox_override("focus", ring)
	b.add_theme_font_size_override("font_size", 21)
	b.custom_minimum_size = Vector2(width, 50)
	b.pressed.connect(cb)
	b.mouse_entered.connect(func(): b.grab_focus())
	into.add_child(b)
	buttons[name] = b
	return b


func _show_menu() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	_swap(v)
	var first: Button
	if saved != null:
		first = _menu_button(v, "continue", "Continue: day %d" % saved.day, func(): main.resume(saved), Color("#5f9e4a"))
		first.custom_minimum_size.y = 58
		first.add_theme_font_size_override("font_size", 24)
		var stars := "" if saved.reviews.is_empty() else ",  %.1f stars" % Sim.rating(saved.reviews)
		var about := PanelContainer.new()
		about.add_theme_stylebox_override("panel", Art.panel_style(1.0, 7))
		var words := "Level %d,  %s in cash%s" % [saved.level, Lines.money(saved.cash), stars]
		if saved.shop.name.strip_edges() != "":
			words = "%s\n%s" % [Looks.shop_name(saved.shop), words]
		about.add_child(_text(words, 15, Color("#f2cf5b")))
		v.add_child(about)
	var fresh := _menu_button(v, "new", "New shop", _new_shop, Color("#5f9e4a") if saved == null else Color("#5a4e66"))
	if first == null:
		first = fresh
	_menu_button(v, "how", "How to play", _show_how)
	_menu_button(v, "options", "Options", _show_options)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		_menu_button(v, "quit", "Quit", func(): get_tree().quit())
	first.grab_focus.call_deferred()


func _show_options() -> void:
	var v := _card()
	v.add_child(_text("Options", 24, Color("#f2cf5b")))
	v.add_child(Settings.controls(buttons))
	_menu_button(v, "back", "Back", _show_menu, Color("#5f9e4a")).grab_focus.call_deferred()


func _new_shop() -> void:
	if saved == null:
		main.new_shop()
		return
	var v := _card()
	v.add_child(_text("Start a new shop?", 24, Color("#f2cf5b")))
	v.add_child(_text("It replaces your day %d shop once you finish a day." % saved.day, 17, Color("#f2efe6"), 400))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	_menu_button(row, "yes", "Start over", func(): main.new_shop(), Color("#c97a3a"), 195)
	_menu_button(row, "back", "Keep my shop", _show_menu, Color("#5f9e4a"), 195).grab_focus.call_deferred()


func _show_how() -> void:
	var v := _card()
	v.add_theme_constant_override("separation", 7)
	v.add_child(_text("How to play", 24, Color("#f2cf5b")))
	for line in [
		["person_player", "Click the floor to walk, or use WASD."],
		["register", "Click a station to use it. The one with the arrow is what's next."],
		["icon_cut", "Do the job by hand. Careful work earns a tip."],
		["icon_star", "Sales buy machines and hire people. You need both as it gets busier."],
		["icon_heart", "Regulars remember you. Good visits fill their hearts."],
		["icon_email", "Keep corporate happy. Three strikes and you lose the shop."],
		["icon_keys", "Save up %s and you can buy the shop from them." % Between.dollars(Cfg.BUYOUT)],
	]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var pic := TextureRect.new()
		var tex := Art.tex(line[0])
		if line[0] == "person_player":
			var one := AtlasTexture.new()
			one.atlas = tex
			one.region = Art.person_frame(0, 0)
			tex = one
		pic.texture = tex
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		# (whole-number sizes only: icons are saved at 2x already, the other sprites get doubled)
		pic.custom_minimum_size = tex.get_size() * (1.0 if line[0].begins_with("icon_") else Art.SCALE)
		var hold := CenterContainer.new()
		hold.custom_minimum_size = Vector2(66, 44)
		hold.add_child(pic)
		row.add_child(hold)
		row.add_child(_text(line[1], 17, Color("#f2efe6"), 390))
		v.add_child(row)
	v.add_child(_text("Space stops the clock. 1, 2 and 3 set the speed. Esc is the menu.", 15, Color("#9a97a8"), 460))
	_menu_button(v, "back", "Back", _show_menu, Color("#5f9e4a")).grab_focus.call_deferred()


func _card() -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Art.panel_style(1.0, 18))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	_swap(p)
	return v


func _text(text: String, size: int, color: Color, wrap := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap, 0)
	return l


func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and e is InputEventKey and e.keycode == KEY_ESCAPE and buttons.has("back"):
		_show_menu()


# =====================================================================================================
# the street
# =====================================================================================================

func _add_person(x: float) -> void:
	var right := randf() < 0.5
	if x < 0.0:
		x = -40.0 if right else maxf(size.x, 1280.0) + 40.0
	people.append({
		"pos": Vector2(x, randf_range(GROUND + 24, CURB - 6)), "dir": 3 if right else 2, "speed": randf_range(50, 85),
		"sheet": PersonArt.of(Looks.someone([randi()])), "goes_in": randf() < 0.4, "gone": false, "off": randf() * 3.0,
	})


func _process(dt: float) -> void:
	t += dt
	next_person -= dt
	if next_person <= 0.0 and people.size() < 8:
		next_person = randf_range(1.2, 3.0)
		_add_person(-1.0)
	for p in people:
		if p.goes_in and absf(p.pos.x - DOOR_X) < 3.0:
			p.dir = 1  # up the step and in
			p.pos.y -= p.speed * dt
			p.gone = p.pos.y < GROUND + 6
			continue
		p.pos.x += p.speed * dt * (1.0 if p.dir == 3 else -1.0)
		p.gone = p.pos.x < -60 or p.pos.x > maxf(size.x, 1280.0) + 60
	people = people.filter(func(p): return not p.gone)
	truck_x += 230.0 * dt
	if truck_x > size.x + 200:
		truck_x = -1400.0  # (a while till the next one)
	for p in papers:
		p.x += p.speed * dt
		if p.x > size.x + 40:
			p.x = -40.0
			p.y = randf_range(260, 690)
	queue_redraw()


func _sprite(name: String, bottom_left: Vector2, modulate := Color.WHITE) -> void:
	var tex := Art.tex(name)
	if tex != null:
		var s := Art.size_of(name)
		draw_texture_rect(tex, Rect2((bottom_left - Vector2(0, s.y)).round(), s), false, modulate)


func _draw() -> void:
	var w := maxf(size.x, 1280.0)
	var h := maxf(size.y, 720.0)
	# Morning sky, in flat bands.
	var bands := [Color("#7fb0e3"), Color("#92bce4"), Color("#a9c9e2"), Color("#c6d6dc"), Color("#e6e1d3")]
	for i in bands.size():
		draw_rect(Rect2(0, i * 96, w, h), bands[i])
	for i in 4:
		var span := w + 300.0
		_sprite("title_cloud", Vector2(fmod(i * 390.0 + t * (7.0 + i * 2.0), span) - 150.0, 90 + (i * 71) % 170))
	for x in range(0, int(w), 320):
		_sprite("title_skyline", Vector2(x, GROUND - 130))
	draw_rect(Rect2(0, GROUND - 130, w, 200), Color("#a9add9"))
	# The street, either side of your shop.
	_sprite("title_house_b", Vector2(-60, GROUND))
	_sprite("title_house_a", Vector2(166, GROUND))
	_sprite("title_house_b", Vector2(432, GROUND))
	for x in range(int(SHOP_AT.x) + 426, int(w), 488):
		_sprite("title_house_a", Vector2(x, GROUND))
		_sprite("title_house_b", Vector2(x + 264, GROUND))
	draw_rect(Rect2(0, GROUND, w, CURB - GROUND), Color("#c8c6d0"))
	for x in range(0, int(w), 64):
		draw_rect(Rect2(x, GROUND, 2, CURB - GROUND), Color("#9a97a8"))
	draw_rect(Rect2(0, GROUND + 28, w, 2), Color("#9a97a8"))
	draw_rect(Rect2(0, CURB, w, 6), Color("#f2efe6"))
	draw_rect(Rect2(0, CURB + 6, w, 4), Color("#6e6a7c"))
	draw_rect(Rect2(0, CURB + 10, w, h - CURB), Color("#5a4e66"))
	for x in range(0, int(w), 120):
		draw_rect(Rect2(x, CURB + 46, 60, 6), Color("#fbe8a0"))
	_draw_shop()
	_sprite("title_tree", Vector2(646, GROUND + 26))
	_sprite("title_lamp", Vector2(1186, GROUND + 22))
	# People, nearest last.
	var order := people.duplicate()
	order.sort_custom(func(a, b): return a.pos.y < b.pos.y)
	for p in order:
		var feet: Vector2 = p.pos.round()
		draw_rect(Rect2(feet + Vector2(-12, -3), Vector2(24, 6)), Color(0.17, 0.14, 0.2, 0.25))
		var tex: Texture2D = p.sheet
		if tex != null:
			draw_texture_rect_region(tex, Rect2(feet - Vector2(18, 48), Art.CELL * Art.SCALE), Art.person_frame(p.dir, 1 + int(t * 7.0 + p.off) % 2))
	if truck_x > -200.0:
		_sprite("truck", Vector2(truck_x, CURB + 44 + (2 if fmod(t, 0.3) < 0.15 else 0)))
	for p in papers:
		_draw_paper(p)
	_draw_logo()


func _draw_shop() -> void:
	_sprite("title_shop", SHOP_AT)
	# The printer in the window's running: a light, and pages dropping into the tray.
	var glass := SHOP_AT + Vector2(0, -324)
	draw_rect(Rect2(glass + Vector2(140, 202), Vector2(4, 4)), Color("#a3d07a") if fmod(t, 0.7) < 0.45 else Color("#3d3447"))
	var ph := fmod(t * 1.3, 1.0)
	draw_rect(Rect2(glass + Vector2(38, 224 + roundf(ph * 6.0) * 2.0), Vector2(14, 6)), Color(0.97, 0.96, 0.93, 1.0 - ph))
	# The open sign, a little loose in its socket.
	var lit := not (fmod(t, 6.0) > 5.6 and fmod(t, 0.16) < 0.08)
	var sign := Rect2(glass + Vector2(284, 218), Vector2(40, 18))
	draw_rect(sign, Color("#2b2333"))
	draw_string(ThemeDB.fallback_font, sign.position + Vector2(3, 14), "OPEN", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#ef8a7d") if lit else Color("#6e6a7c"))


## A loose page, tumbling: it only ever shows flat, half or edge on (pixel art doesn't rotate).
func _draw_paper(p: Dictionary) -> void:
	var turn: int = int(t * 5.0 + p.seed) % 4
	var wide: float = [16.0, 10.0, 4.0, 10.0][turn]
	var at := Vector2(p.x, p.y + sin(t * 1.7 + p.seed) * 26.0).round()
	draw_rect(Rect2(at - Vector2(wide / 2.0 + 2, 12), Vector2(wide + 4, 24)), Color("#2b2333"))
	draw_rect(Rect2(at - Vector2(wide / 2.0, 10), Vector2(wide, 20)), Color("#f7f5ee"))
	if turn == 0:
		for k in 3:
			draw_rect(Rect2(at + Vector2(-5, -6 + k * 5), Vector2(10, 2)), Color("#9a97a8"))


## The logo comes off the press: the head sweeps across laying down cyan, magenta and yellow, a little out of
## register, and they slide into place as the black goes on.
func _draw_logo() -> void:
	var tex := Art.tex("title_logo")
	if tex == null:
		draw_string(ThemeDB.fallback_font, LOGO_AT + Vector2(0, 80), "PRINT SHOP SIM", HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color("#2b2333"))
		return
	var full := tex.get_size()
	var printed := clampf(t / PRINT_TIME, 0.0, 1.0)
	var settle := clampf((t - PRINT_TIME * 0.6) / 0.5, 0.0, 1.0)
	var off := roundf(lerpf(9.0, 3.0, settle)) * 2.0
	var part := Rect2(0, 0, roundf(full.x * printed), full.y)
	var dst := Rect2(LOGO_AT, part.size * Art.SCALE)
	for i in 3:
		var push: Vector2 = [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1)][i] * off
		draw_texture_rect_region(tex, Rect2(dst.position + push, dst.size), part, INKS[i])
	if settle > 0.0:
		var black := Rect2(0, 0, roundf(full.x * settle), full.y)
		draw_texture_rect_region(tex, Rect2(LOGO_AT, black.size * Art.SCALE), black, Color("#2b2333"))
	if printed < 1.0:
		var x := LOGO_AT.x + dst.size.x
		draw_rect(Rect2(x - 4, LOGO_AT.y - 14, 26, full.y * Art.SCALE + 28), Color("#2b2333"))
		draw_rect(Rect2(x, LOGO_AT.y - 10, 18, full.y * Art.SCALE + 20), Color("#6e6a7c"))
		for i in 3:
			draw_rect(Rect2(x + 5, LOGO_AT.y + 10 + i * 20, 8, 12), INKS[i])
	else:
		draw_string(ThemeDB.fallback_font, LOGO_AT + Vector2(206, 142), "Cut. Staple. Press. Repeat.", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("#2b2333"))
