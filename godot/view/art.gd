class_name Art
extends RefCounted
## The sprites in res://art/ (see ART_DIRECTION.md). Art pixels are drawn at 2x, nearest-neighbour.
## A missing file is fine: callers get null and draw a placeholder, so the game plays with no art at all.

const SCALE := 2.0
const CELL := Vector2(18, 26)  # one frame of a person sheet
const CUSTOMER_LOOKS := 16

static var _cache := {}


static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		var path := "res://art/%s.png" % name
		_cache[name] = load(path) if ResourceLoader.exists(path) else null
	return _cache[name]


## Screen size of a sprite.
static func size_of(name: String) -> Vector2:
	var t := tex(name)
	return t.get_size() * SCALE if t != null else Vector2(32, 32)


## Which part of a person sheet: dir 0 down, 1 up, 2 left, 3 right; frame 0 stand, 1 and 2 steps.
static func person_frame(dir: int, frame: int) -> Rect2:
	return Rect2(Vector2(frame * CELL.x, dir * CELL.y), CELL)


static func customer_sheet(id: int) -> String:
	return "person_%d" % (posmod(id * 7 + 3, CUSTOMER_LOOKS))


## A dark pixel frame for panels (the top bar, the rail, the station panel, dialogs).
static func panel_style(alpha := 1.0, margin := 14) -> StyleBox:
	var t := tex("ui_panel")
	if t == null:
		var f := StyleBoxFlat.new()
		f.bg_color = Color(0.17, 0.14, 0.2, alpha)
		f.set_content_margin_all(margin)
		return f
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.set_texture_margin_all(12)
	sb.set_content_margin_all(margin)
	sb.modulate_color = Color(1, 1, 1, alpha)
	return sb


## A raised pixel button, tinted. (The texture is grey, so the tint comes through with its shading.)
static func button_style(color: Color, pressed := false) -> StyleBox:
	var t := tex("ui_button")
	if t == null:
		var f := StyleBoxFlat.new()
		f.bg_color = color
		f.set_content_margin_all(8)
		return f
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.set_texture_margin_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6 if not pressed else 8
	sb.content_margin_bottom = 8 if not pressed else 6
	sb.modulate_color = color.lightened(0.15) if not pressed else color.darkened(0.1)
	return sb


## A sticky note, tinted.
static func note_style(color: Color) -> StyleBox:
	var t := tex("ui_note")
	if t == null:
		var f := StyleBoxFlat.new()
		f.bg_color = color
		f.set_content_margin_all(6)
		return f
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.set_texture_margin_all(8)
	sb.set_content_margin_all(7)
	sb.modulate_color = color
	return sb


## Pixel-styles a button: normal, hover, pressed, disabled.
static func style_button(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", button_style(color))
	b.add_theme_stylebox_override("hover", button_style(color.lightened(0.12)))
	b.add_theme_stylebox_override("pressed", button_style(color, true))
	b.add_theme_stylebox_override("disabled", button_style(Color(0.45, 0.43, 0.5)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", Color("#f2efe6"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_outline_color", Color("#2b2333"))
	b.add_theme_constant_override("outline_size", 4)
	if not b.has_meta("clicks"):
		b.set_meta("clicks", true)
		b.pressed.connect(func(): Sfx.play("click"))


## A light computer window.
static func window_style(margin := 0) -> StyleBox:
	var t := tex("ui_window")
	if t == null:
		var f := StyleBoxFlat.new()
		f.bg_color = Color("#f7f5ee")
		f.set_content_margin_all(margin + 2)
		return f
	var sb := StyleBoxTexture.new()
	sb.texture = t
	sb.set_texture_margin_all(6)
	sb.set_content_margin_all(margin + 2)
	return sb


static func icon(name: String) -> Texture2D:
	return tex("icon_" + name)
