class_name Customize
extends Control
## Make it yours: how you look, how the shop looks, and what's standing in it. The real shop is on the left and changes
## as you pick; the choices are on the right, as swatches and pictures. main.gd opens it for a new shop (before day 1)
## and from the "Shop and skills" screen.

const TABS := [["you", "You"], ["shop", "Shop"], ["decor", "Decorate"]]
const SIDE_X := 980.0  # (the whole shop stays in view)
const WIDE := 272.0
const LIGHT := Color("#f2efe6")
const GOLD := Color("#f2cf5b")

var main: Node
var game: Game
var first := false  # before a day (a new shop, or from the day card): Done opens the shop
var tab := "you"
var spot := "corner"  # where the next decoration goes
var side: VBoxContainer
var buttons := {}  # name -> Button (tests press them)
var preview: AtlasTexture
var trying := {}  # something you don't have yet, on show in the shop: {field, value, cost, name}, or decor's {spot, value, ...}
var note := ""
var t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game = main.game
	mouse_filter = Control.MOUSE_FILTER_STOP
	main.world.vis.clear()
	main.world.stop()
	main.world.player = Vector2(320, 366)
	main.world.player_dir = 0
	main.world.dress(game)
	var top := Panel.new()
	top.add_theme_stylebox_override("panel", Art.panel_style(1.0, 10))
	top.size = Vector2(SIDE_X, 64)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top)
	var title := _text("Make it yours", 28, GOLD)
	title.position = Vector2(18, 12)
	top.add_child(title)
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", Art.panel_style(1.0, 10))
	back.position = Vector2(SIDE_X, 0)
	back.size = Vector2(maxf(size.x, 1280.0) - SIDE_X, maxf(size.y, 720.0))
	add_child(back)
	side = VBoxContainer.new()
	side.position = Vector2(14, 12)
	side.custom_minimum_size = Vector2(WIDE, 0)
	side.add_theme_constant_override("separation", 6)
	back.add_child(side)
	_build()


func _process(dt: float) -> void:
	t += dt
	if preview != null:
		var turn: int = [0, 2, 1, 3][int(t / 1.4) % 4]
		preview.region = Art.person_frame(turn, 1 + int(t * 6.0) % 2)
	queue_redraw()


func _changed() -> void:
	_show_shop()
	_build()


## Dresses the real shop, with whatever you're trying on top.
func _show_shop() -> void:
	var extra := {}
	if trying.has("spot"):
		extra = {"decor": {trying.spot: trying.value}}
	elif not trying.is_empty():
		extra = {trying.field: trying.value}
	main.world.dress(game, extra)


## A brand new shop has no money yet: you pick your look and a name, and start with the plain shop.
func _brand_new() -> bool:
	return first and game.day == 1 and game.results.is_empty()


## Something with a price goes on show first; the button at the bottom buys it.
func _buy() -> void:
	note = game.decorate(trying.spot, trying.value) if trying.has("spot") else game.set_style(trying.field, trying.value)
	if note == "":
		trying = {}
	_changed()


# =====================================================================================================
# the choices
# =====================================================================================================

func _build() -> void:
	for ch in side.get_children():
		ch.queue_free()
	buttons.clear()
	preview = null
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 5)
	for x in TABS if not _brand_new() else []:
		var id: String = x[0]
		var pick := func():
			tab = id
			note = ""
			trying = {}
			_changed()
		var b := _button("tab:" + id, x[1], pick, Color("#c9a53a") if tab == id else Color("#6e6a7c"))
		b.custom_minimum_size = Vector2(87, 40)
		b.add_theme_font_size_override("font_size", 16)
		tabs.add_child(b)
	side.add_child(tabs)
	match tab:
		"you":
			if _brand_new():
				_name_field()
			_you()
		"shop":
			_shop()
		"decor":
			_decor()
	if not trying.is_empty():
		var short: int = trying.cost - game.cash
		var buy := _button("buy", "Buy it: %s" % _price(trying.cost) if short <= 0 else "%s. You need %s more" % [_price(trying.cost), Lines.money(short)], _buy, Color("#c9a53a"))
		buy.custom_minimum_size = Vector2(WIDE, 46)
		buy.disabled = short > 0
		if short > 0:
			buy.add_theme_font_size_override("font_size", 15)
		side.add_child(buy)
	var done := _button("done", "Open the shop" if first else "Done", _finish, Color("#5f9e4a"))
	done.custom_minimum_size = Vector2(WIDE, 46)
	side.add_child(done)


func _price(cents: int) -> String:
	return Lines.money(cents).trim_suffix(".00")


func _finish() -> void:
	trying = {}
	if first:
		if game.day > 1:
			game.save()  # (a brand new shop isn't saved until its first day's done)
		main._start_day()
	else:
		game.save()
		main._show_upgrades()


func _you() -> void:
	var look := game.look
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var pic := TextureRect.new()
	preview = AtlasTexture.new()
	preview.atlas = main.world.player_sheet
	preview.region = Art.person_frame(0, 0)
	pic.texture = preview
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.custom_minimum_size = Art.CELL * 4.0
	var behind := PanelContainer.new()  # (light, so dark clothes show)
	behind.add_theme_stylebox_override("panel", Art.button_style(Color("#e6e1d3")))
	behind.add_child(pic)
	row.add_child(behind)
	var again := _button("surprise", "Surprise me", func():
		game.look = Looks.random_look()
		_changed())
	again.custom_minimum_size = Vector2(150, 44)
	again.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(again)
	side.add_child(row)
	_swatches("Skin", "skin", Looks.SKINS, look)
	_faces("Hair", "style", Looks.HAIR_STYLES, look)
	_swatches("Hair color", "hair", Looks.HAIRS, look)
	_swatches("Shirt", "shirt", Looks.SHIRTS, look)
	_swatches("Pants", "pants", Looks.PANTS, look)
	_swatches("Apron", "apron", Looks.APRONS, look)
	_faces("Extras", "extra", Looks.EXTRAS, look)


func _name_field() -> void:
	var shop := game.shop
	side.add_child(_text("Shop name", 15, LIGHT))
	var field := LineEdit.new()
	field.text = shop.name
	field.placeholder_text = Looks.shop_name({})
	field.max_length = 20
	field.custom_minimum_size = Vector2(WIDE, 42)
	field.add_theme_font_size_override("font_size", 20)
	field.text_changed.connect(func(x: String): shop.name = x)
	field.text_submitted.connect(func(_x): field.release_focus())
	side.add_child(field)
	buttons["name"] = field


func _shop() -> void:
	var shop := game.shop.duplicate()
	if trying.has("field"):
		shop[trying.field] = trying.value
	side.add_child(_text("Cash %s" % Lines.money(game.cash), 18, Color("#a3d07a")))
	_name_field()
	_textures("Behind the counter", "floor", Looks.FLOORS, shop)
	_textures("Out front", "tile", Looks.TILES, shop)
	_textures("Counter", "counter", Looks.COUNTERS, shop)
	_textures("Chairs", "chairs", Looks.CHAIRS, shop)
	_textures("Rug", "rug", Looks.RUGS, shop)
	_swatches("Walls", "wall", Looks.WALLS, shop)


func _decor() -> void:
	var cash := _text("Cash %s" % Lines.money(game.cash), 18, Color("#a3d07a"))
	side.add_child(cash)
	var help := _text("Click a spot in the shop, then pick what goes there.", 15, LIGHT)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.custom_minimum_size = Vector2(WIDE, 0)
	side.add_child(help)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	side.add_child(grid)
	var now: String = trying.value if trying.has("spot") else game.shop.decor.get(spot, "")
	_item(grid, "", "Nothing", null, "", now == "", false)
	for it in Looks.DECOR:
		var have: bool = it.id in game.decor_owned
		_item(grid, it.id, it.name, Art.tex(it.art), "" if have else Lines.money(it.cost).trim_suffix(".00"), now == it.id, not have and game.cash < it.cost)
	if note != "":
		side.add_child(_text(note, 15, Color("#ef8a7d")))


func _item(into: Container, id: String, name: String, tex: Texture2D, price: String, on: bool, dear: bool) -> void:
	var pick := func():
		trying = {}
		note = ""
		if price == "":
			note = game.decorate(spot, id)
		else:
			trying = {"spot": spot, "value": id, "cost": Looks.item(id).cost}
		_changed()
	var b := _button("item:" + id, "", pick)
	b.custom_minimum_size = Vector2(87, 103)
	_tile_look(b, on)
	b.modulate.a = 0.55 if dear else 1.0
	if tex != null:
		var pic := TextureRect.new()
		pic.texture = tex
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.size = tex.get_size() * (2.0 if tex.get_height() <= 32 else 1.0)  # (whole sizes only)
		pic.position = Vector2(43, 34) - (pic.size / 2.0).floor()
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
	var words := _text(name + ("" if price == "" else "\n" + price), 13, Color("#2b2333"))
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	words.add_theme_constant_override("line_spacing", -3)
	words.position = Vector2(0, 58)
	words.size = Vector2(87, 0)
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(words)
	words.position.y = 98 - words.get_combined_minimum_size().y  # (sits on the bottom of the tile, one line or two)
	into.add_child(b)


# =====================================================================================================
# building blocks
# =====================================================================================================

func _text(text: String, size_px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


func _button(name: String, text: String, cb: Callable, color := Color("#6e6a7c")) -> Button:
	var b := Button.new()
	b.text = text
	Art.style_button(b, color)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(cb)
	buttons[name] = b
	return b


func _tile_look(b: Button, on: bool, margin := 10) -> void:
	for state in ["normal", "hover", "pressed"]:
		var box := Art.button_style(GOLD if on else (Color("#e6e1d3") if state == "hover" else Color("#c8c6d0")))
		box.content_margin_left = margin
		box.content_margin_right = margin
		b.add_theme_stylebox_override(state, box)


func _row(title: String) -> HBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(_text(title, 15, LIGHT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	v.add_child(row)
	side.add_child(v)
	return row


func _choose(field: String, value: Variant, into: Dictionary) -> Callable:
	return func():
		trying = {}
		note = ""
		if not Looks.STYLE_COST.has(field):
			into[field] = value
		elif game.style_cost(field, value) == 0:
			game.set_style(field, value)
		else:
			trying = {"field": field, "value": value, "cost": game.style_cost(field, value)}
		_changed()


## Under a style you don't have yet: what it costs.
func _tag_price(b: Button, field: String, value: Variant) -> void:
	if not Looks.STYLE_COST.has(field) or game.style_cost(field, value) == 0:
		return
	var tag := _text(_price(game.style_cost(field, value)), 11, LIGHT)
	tag.add_theme_color_override("font_outline_color", Color("#2b2333"))
	tag.add_theme_constant_override("outline_size", 5)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.offset_top = -17
	b.add_child(tag)


## Colors to pick from. "none" is an empty box with a line through it.
func _swatches(title: String, field: String, values: Array, into: Dictionary) -> void:
	var row := _row(title)
	for x in values:
		var on: bool = into[field] == x
		var b := _button("%s:%s" % [field, x], "", _choose(field, x, into))
		b.custom_minimum_size = Vector2(31, 30)
		for state in ["normal", "hover", "pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Looks.COLORS.get(x, Color("#2b2333"))
			box.border_color = GOLD if on else (LIGHT if state == "hover" else Color("#9a97a8"))
			box.set_border_width_all(4 if on else 2)
			b.add_theme_stylebox_override(state, box)
		if x == "none":
			b.text = "None"
			b.add_theme_font_size_override("font_size", 10)
		_tag_price(b, field, x)
		row.add_child(b)


## You, with each of these on.
func _faces(title: String, field: String, values: Array, into: Dictionary) -> void:
	var row := _row(title)
	for x in values:
		var as_worn := into.duplicate()
		as_worn[field] = x
		var head := AtlasTexture.new()
		var img := PersonArt.sheet(as_worn)
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		head.atlas = ImageTexture.create_from_image(img)
		head.region = Rect2(0, 0, 36, 28)
		var b := _button("%s:%s" % [field, x], "", _choose(field, x, into))
		b.icon = head
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(42, 44)
		_tile_look(b, into[field] == x, 2)
		row.add_child(b)


## A square of each floor, counter, chair or rug.
func _textures(title: String, field: String, choices: Dictionary, into: Dictionary) -> void:
	var row := _row(title)
	for x in choices:
		var on: bool = into[field] == x
		var b := _button("%s:%s" % [field, x], "", _choose(field, x, into))
		b.custom_minimum_size = Vector2(52, 48)
		_tile_look(b, on, 2)
		if choices[x] == "":
			b.text = "None"
			b.add_theme_font_size_override("font_size", 14)
		else:
			var pic := TextureRect.new()
			var part := AtlasTexture.new()
			part.atlas = Art.tex(choices[x])
			var full := part.atlas.get_size()
			part.region = Rect2(Vector2.ZERO, Vector2(minf(full.x, 20), minf(full.y, 18)))
			pic.texture = part
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.size = part.region.size * 2.0
			pic.position = (Vector2(52, 46) - pic.size) / 2.0
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(pic)
		_tag_price(b, field, x)
		row.add_child(b)


# =====================================================================================================
# the spots, over the shop itself
# =====================================================================================================

## (In screen pixels.)
func _spot_box(id: String) -> Rect2:
	var at: Vector2 = Looks.SPOTS[id]
	var it := Looks.item(main.world.shop.decor.get(id, ""))
	var s := Vector2(40, 40)
	if not it.is_empty():
		s = Art.size_of(it.art)
	return Rect2((at - Vector2(s.x / 2.0, s.y)) * World.ZOOM + Vector2(0, World.TOP), s * World.ZOOM).grow(4)


func _gui_input(e: InputEvent) -> void:
	if tab != "decor" or not (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT):
		return
	for id in Looks.SPOTS:
		if _spot_box(id).grow(10).has_point(e.position):
			spot = id
			note = ""
			trying = {}
			_changed()
			accept_event()
			return


func _draw() -> void:
	if tab != "decor":
		return
	for id in Looks.SPOTS:
		var box := _spot_box(id)
		var on: bool = id == spot
		var c := GOLD if on else LIGHT
		c.a = 0.75 + 0.25 * sin(t * 5.0) if on else 0.7
		if not main.world.shop.decor.has(id):
			draw_rect(box, Color(0.17, 0.14, 0.2, 0.35))
			var mid := box.get_center()
			draw_rect(Rect2(mid - Vector2(8, 2), Vector2(16, 4)), c)
			draw_rect(Rect2(mid - Vector2(2, 8), Vector2(4, 16)), c)
		draw_rect(box, c, false, 4.0 if on else 2.0)


func _unhandled_key_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE and not first:
		_finish()
