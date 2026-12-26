class_name Peel
extends MiniGame
## Stickers, fresh off the cutter: rub all the scrap away until there's nothing left but stickers. Any way you like;
## doing it without letting go is the perfect peel.
## params: color ("bw" or "color"), seed (which set of stickers)

const CELL := 10.0
const SHEET := Rect2(72, 40, 460, 226)

var scrap := {}  # Vector2i -> true: what's still to peel
var total := 0
var shapes: Array = []  # {at, r, kind, color}
var lifts := 0
var curls: Array = []  # {pos, v, t, turn}: bits coming off
var brush := 34.0


func setup() -> void:
	brush = Cfg.MINIGAMES.peel.brush
	var kinds := ["round", "star", "heart", "square", "frog"]
	var inks := [Color("#c9474f"), Color("#f2cf5b"), Color("#2f9488"), Color("#7a52a3"), Color("#4174b8"), Color("#e07a35")]
	var grey := [Color("#5a4e66"), Color("#9a97a8"), Color("#3d3447")]
	var first: int = params.get("seed", randi() % 30)
	for i in 8:
		var at := SHEET.position + Vector2(62 + (i % 4) * 112, 62 + (i / 4) * 102)
		var ink: Color = inks[(i + first) % inks.size()] if params.get("color", "color") == "color" else grey[i % grey.size()]
		shapes.append({"at": at, "r": 32.0, "kind": kinds[(i + first) % kinds.size()], "color": ink})
	for x in int(SHEET.size.x / CELL):
		for y in int(SHEET.size.y / CELL):
			var p := SHEET.position + Vector2(x + 0.5, y + 0.5) * CELL
			if not shapes.any(func(s): return s.at.distance_to(p) < s.r + 3.0):
				scrap[Vector2i(x, y)] = true
	total = scrap.size()
	_say()


func _say() -> void:
	prompt = "Rub the scrap away, all in one go if you can (%d%% left)" % ceili(100.0 * scrap.size() / total)


func on_press(p: Vector2) -> void:
	_rub(p)


func on_drag(p: Vector2, rel: Vector2) -> void:
	# (fast hands skip pixels: fill in between)
	var steps := maxi(1, ceili(rel.length() / 14.0))
	for i in range(steps, 0, -1):
		_rub(p - rel * (float(i - 1) / steps))


func on_release(_p: Vector2) -> void:
	if not is_over() and scrap.size() < total:
		lifts += 1


func _rub(p: Vector2) -> void:
	if is_over():
		return
	var n := MiniGame.rub(scrap, p, brush, CELL, SHEET.position)
	if n > 0:
		curls.append({"pos": p, "v": Vector2(randf_range(-60, 60), randf_range(-120, -40)), "t": 0.0, "turn": randf() * TAU})
		if curls.size() % 4 == 0:
			Sfx.play("peel")
		_say()
	if scrap.size() <= total * 0.03:  # (the last few crumbs come off by themselves)
		scrap.clear()
		complete(maxf(0.55, 1.0 - lifts * Cfg.MINIGAMES.peel.per_lift))


func tick(dt: float) -> void:
	for c in curls:
		c.t += dt
		c.v.y += 420.0 * dt
		c.pos += c.v * dt
	curls = curls.filter(func(c): return c.t < 0.7)


func paint() -> void:
	shadow_rect(SHEET.grow(6), Color("#d1a96f"))
	draw_rect(SHEET, Color("#e6e1d3"))
	for s in shapes:
		_sticker(s)
	for c in scrap:
		var r := Rect2(SHEET.position + Vector2(c) * CELL, Vector2(CELL, CELL))
		draw_rect(r, Color("#f7f5ee") if (c.x + c.y) % 2 == 0 else Color("#f2efe6"))
		# (a lifted edge wherever it's been peeled back to)
		if not scrap.has(c + Vector2i(0, 1)):
			draw_rect(Rect2(r.position + Vector2(0, CELL - 2), Vector2(CELL, 2)), Color("#9a97a8"))
		if not scrap.has(c + Vector2i(1, 0)):
			draw_rect(Rect2(r.position + Vector2(CELL - 2, 0), Vector2(2, CELL)), Color("#c8c6d0"))
	for c in curls:
		var a := Vector2.from_angle(c.turn + c.t * 9.0) * 9.0
		draw_line(c.pos - a, c.pos + a, Color("#f7f5ee"), 6.0)
	if not is_over() and Rect2(0, 0, W, H).has_point(mouse):
		draw_arc(mouse, brush, 0, TAU, 24, Color(0.95, 0.81, 0.36, 0.9 if pressed else 0.45), 3.0)


func _sticker(s: Dictionary) -> void:
	var c: Vector2 = s.at
	var r: float = s.r
	var ink: Color = s.color
	draw_circle(c, r + 2, Color("#c8c6d0"))
	draw_circle(c, r, Color("#f7f5ee"))
	match s.kind:
		"round":
			draw_circle(c, r - 6, ink)
			draw_circle(c + Vector2(-9, -6), 4, Color("#2b2333"))
			draw_circle(c + Vector2(9, -6), 4, Color("#2b2333"))
			draw_arc(c + Vector2(0, 2), 11, 0.3, PI - 0.3, 10, Color("#2b2333"), 4.0)
		"star":
			var pts := PackedVector2Array()
			for i in 10:
				pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * ((r - 5) if i % 2 == 0 else (r - 5) * 0.48))
			draw_colored_polygon(pts, ink)
		"heart":
			draw_circle(c + Vector2(-10, -7), 11, ink)
			draw_circle(c + Vector2(10, -7), 11, ink)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-20, -2), c + Vector2(20, -2), c + Vector2(0, 22)]), ink)
		"square":
			draw_rect(Rect2(c - Vector2(18, 18), Vector2(36, 36)), ink)
			draw_rect(Rect2(c - Vector2(12, 3), Vector2(24, 6)), Color("#f7f5ee"))
		"frog":
			draw_circle(c + Vector2(0, 4), 20, ink)
			for side in [-1, 1]:
				draw_circle(c + Vector2(12 * side, -13), 9, ink)
				draw_circle(c + Vector2(12 * side, -13), 5, Color("#f7f5ee"))
				draw_circle(c + Vector2(12 * side, -12), 3, Color("#2b2333"))
			draw_line(c + Vector2(-11, 9), c + Vector2(11, 9), Color("#2b2333"), 4.0)
