class_name MiniGame
extends Control
## A hands-on job you do with the mouse or a finger, drawn on a workbench inside the station panel.
## Each game measures how well it went (quality 0..1). Skill never blocks the job: a bad result still finishes it,
## it just turns out worse (and the customer notices). When it's over, `finished` carries {quality, ...extras}.
##
## Subclasses override setup(), tick(dt), paint(), and the on_press / on_drag / on_release / on_key hooks.

signal finished(result: Dictionary)

const W := 604.0
const H := 290.0

var params: Dictionary = {}
var font: Font
var t := 0.0
var mouse := Vector2.ZERO
var pressed := false
var prompt := ""
var skill := true  # false: no grade, just a "Done" (dragging a ream into a tray isn't a skill)
var final: Dictionary = {}
var result_t := -1.0
var result_text := ""
var result_color := Color.WHITE
var sent := false
var shake := 0.0
var bits: Array = []  # confetti: {pos, v, color}
var pops: Array = []  # little floating words: {pos, text, color, t}
## When the game is drawn at half resolution (pixelated), its words go here instead and a sharp layer on top
## draws them (see StationPanel._mount). Null: draw them in place.
var text_layer: Control = null
var texts: Array = []


func _init(p: Dictionary = {}) -> void:
	params = p


func _ready() -> void:
	custom_minimum_size = Vector2(W, H)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	font = ThemeDB.fallback_font
	setup()
	call_deferred("grab_focus")


func setup() -> void:
	pass


func tick(_dt: float) -> void:
	pass


func paint() -> void:
	pass


func on_press(_p: Vector2) -> void:
	pass


func on_drag(_p: Vector2, _rel: Vector2) -> void:
	pass


func on_release(_p: Vector2) -> void:
	pass


func on_key() -> void:
	on_press(mouse)


func is_over() -> bool:
	return result_t >= 0.0


func _process(dt: float) -> void:
	t += dt
	shake = maxf(0.0, shake - dt * 3.0)
	for p in pops:
		p.t += dt
	pops = pops.filter(func(p): return p.t < 0.9)
	for b in bits:
		b.v.y += 900.0 * dt
		b.pos += b.v * dt
	if result_t >= 0.0:
		result_t += dt
		if result_t > 0.6 and not sent:
			hand_over()
	else:
		tick(dt)
	queue_redraw()
	if text_layer != null:
		text_layer.queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if result_t >= 0.0:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		pressed = e.pressed
		mouse = e.position
		if e.pressed:
			on_press(e.position)
		else:
			on_release(e.position)
		accept_event()
	elif e is InputEventMouseMotion:
		mouse = e.position
		if pressed:
			on_drag(e.position, e.relative)
		accept_event()
	elif e is InputEventKey and e.keycode == KEY_SPACE:
		if e.pressed and not e.echo:
			pressed = true
			on_key()
		elif not e.pressed:
			pressed = false
			on_release(mouse)
		accept_event()


## Gives the result back (once).
func hand_over() -> void:
	sent = true
	finished.emit(final)


## The job's done: show how it went, then hand the result back.
func complete(quality: float, extra: Dictionary = {}) -> void:
	if result_t >= 0.0:
		return
	final = extra.duplicate()
	final["quality"] = clampf(quality, 0.0, 1.0)
	if not skill:
		result_text = "Done"
		result_color = Color("#f2efe6")
		Sfx.play("good")
	elif quality >= 0.9:
		result_text = "PERFECT"
		Sfx.play("perfect")
		_confetti()
		result_color = Color("#f2cf5b")
	elif quality >= 0.65:
		result_text = "Good"
		Sfx.play("good")
		result_color = Color("#a3d07a")
	elif quality >= 0.45:
		result_text = "Okay"
		Sfx.play("good", 0.85)
		result_color = Color("#c8c6d0")
	else:
		result_text = "Sloppy"
		Sfx.play("bad")
		result_color = Color("#ef8a7d")
	result_t = 0.0


func _confetti() -> void:
	var inks := [Color("#f2cf5b"), Color("#6cc9b4"), Color("#ef8a7d"), Color("#7fb0e3"), Color("#b18bd6")]
	for i in 44:
		bits.append({"pos": Vector2(W / 2 + randf_range(-150, 150), H / 2), "v": Vector2(randf_range(-260, 260), randf_range(-420, -120)), "color": inks[i % inks.size()]})


func pop(pos: Vector2, text: String, color: Color) -> void:
	pops.append({"pos": pos, "text": text, "color": color, "t": 0.0})


## A 0..1 grade from how far off something was (0 off = 1.0, `limit` or more off = 0).
static func grade(off: float, limit: float) -> float:
	return clampf(1.0 - off / limit, 0.0, 1.0)


## Rubs out little squares inside a circle: marks everything within r of p in a grid of cells. Returns how many were new.
static func rub(cells: Dictionary, p: Vector2, r: float, cell: float, from: Vector2) -> int:
	var n := 0
	var c := (p - from) / cell
	var k := ceili(r / cell)
	for x in range(int(c.x) - k, int(c.x) + k + 1):
		for y in range(int(c.y) - k, int(c.y) + k + 1):
			if cells.has(Vector2i(x, y)) and ((Vector2(x + 0.5, y + 0.5) * cell + from) - p).length() <= r:
				cells.erase(Vector2i(x, y))
				n += 1
	return n


# ---------------------------------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------------------------------

func _draw() -> void:
	texts.clear()
	var off := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 6.0
	draw_set_transform(off)
	# The workbench: palette dark, with faint boards.
	draw_rect(Rect2(0, 0, W, H), Color("#3d3447"))
	for i in range(0, int(H), 24):
		draw_rect(Rect2(0, i + 22, W, 2), Color("#342c3d"))
	paint()
	draw_set_transform(Vector2.ZERO)
	if prompt != "" and result_t < 0.0:
		text(Vector2(W / 2, 22), prompt, 17, Color("#fbe8a0"))
	for p in pops:
		var a: float = 1.0 - p.t / 0.9
		text(p.pos - Vector2(0, p.t * 40.0), p.text, 20, Color(p.color, a))
	if result_t >= 0.0:
		var s := 1.0 + 0.5 * maxf(0.0, 1.0 - result_t * 5.0)
		draw_rect(Rect2(0, H / 2 - 34, W, 68), Color(0.17, 0.14, 0.2, 0.8))
		for b in bits:
			draw_rect(Rect2(b.pos, Vector2(8, 8)), b.color)
		text(Vector2(W / 2, H / 2 + 14 * s), result_text, int(40 * s), result_color)


func text(pos: Vector2, s: String, size := 16, color := Color.WHITE, center := true) -> void:
	if text_layer != null:
		texts.append([pos, s, size, color, center])
		return
	var x := pos.x
	if center:
		x -= font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	draw_string(font, Vector2(x, pos.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func shadow_rect(r: Rect2, color: Color, outline := true) -> void:
	draw_rect(Rect2(r.position + Vector2(4, 5), r.size), Color(0, 0, 0, 0.25))
	draw_rect(r, color)
	if outline:
		draw_rect(r, Color(0, 0, 0, 0.35), false, 2.0)


## A printed sheet: white with grey "text" lines.
func sheet(r: Rect2, tint := Color.WHITE, lines := true) -> void:
	shadow_rect(r, tint)
	if lines and r.size.y > 24:
		var y := r.position.y + 10
		while y < r.end.y - 8:
			draw_line(Vector2(r.position.x + 8, y), Vector2(r.end.x - 8 - fmod(y * 7.0, 30.0), y), Color(0.55, 0.6, 0.65, 0.6), 2.0)
			y += 9


func box(r: Rect2) -> void:
	shadow_rect(r, Color("#c79a5f"))
	draw_line(Vector2(r.position.x, r.get_center().y), Vector2(r.end.x, r.get_center().y), Color("#9c7442"), 3.0)


## The sharp layer: draws a pixelated game's words at full resolution, over it.
class TextLayer:
	extends Control
	var game: MiniGame

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if game == null or not is_instance_valid(game):
			return
		var f := game.font
		for e in game.texts:
			var size: int = e[2]
			var x: float = e[0].x
			if e[4]:
				x -= f.get_string_size(e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
			draw_string_outline(f, Vector2(x, e[0].y), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.17, 0.14, 0.2, e[3].a))
			draw_string(f, Vector2(x, e[0].y), e[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, e[3])
