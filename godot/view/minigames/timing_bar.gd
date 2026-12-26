class_name TimingBar
extends MiniGame
## A marker slides back and forth; tap (or Space) when it's in the green. Gold is perfect. Each tap drives a staple,
## feeds a sheet into the laminator, sets a grommet, or gives the copier a whack. It speeds up as you go.
## params: hits, zone (share of the bar that's green), speed (sweeps a second), style: staple|laminate|grommet|whack

var hits := 3
var zone := 0.2
var speed := 1.0
var style := "staple"
var pos := 0.0
var dir := 1.0
var center := 0.5
var scores: Array = []
var anim := -1.0  # time since the last tap (for the stroke animation)
var last := 1.0
var bar := Rect2(52, 236, 500, 26)


func setup() -> void:
	hits = params.get("hits", 3)
	zone = params.get("zone", 0.2)
	speed = params.get("speed", 1.0)
	style = params.get("style", "staple")
	_new_zone()
	_say()


func _say() -> void:
	prompt = {
		"staple": "Tap when it's in the green to staple (set %d of %d)",
		"laminate": "Feed it in when it's in the green (sheet %d of %d)",
		"grommet": "Set the grommet in the green (corner %d of %d)",
		"whack": "Give it a whack in the green (%d of %d)",
	}[style] % [scores.size() + 1, hits]


func _new_zone() -> void:
	center = randf_range(zone / 2.0 + 0.05, 1.0 - zone / 2.0 - 0.05)


func tick(dt: float) -> void:
	pos += dir * dt * speed * (1.0 + params.get("ramp", Cfg.MINIGAMES.timing_ramp) * scores.size())
	if pos > 1.0:
		pos = 2.0 - pos
		dir = -1.0
	elif pos < 0.0:
		pos = -pos
		dir = 1.0
	if anim >= 0.0:
		anim += dt


func on_press(_p: Vector2) -> void:
	if anim >= 0.0 and anim < 0.25:
		return
	var off := absf(pos - center)
	var score := 0.25
	var word := "Miss"
	var col := Color("#ef8a7d")
	if off <= zone / 6.0:
		score = 1.0
		word = "Perfect!"
		col = Color("#f2cf5b")
	elif off <= zone / 2.0:
		score = 0.8 if params.get("near_miss", true) else 0.75  # (stapling keeps its old grading)
		word = "Good"
		col = Color("#a3d07a")
	elif off <= zone and params.get("near_miss", true):
		score = 0.55
		word = "Close"
		col = Color("#c8c6d0")
	else:
		shake = 0.6
	Sfx.play({"staple": "staple", "laminate": "page"}.get(style, "whack") if score >= 0.5 else "bad", 1.0 + 0.06 * scores.size())
	scores.append(score)
	last = score
	anim = 0.0
	pop(Vector2(bar.position.x + pos * bar.size.x, bar.position.y - 10), word, col)
	if scores.size() >= hits:
		var total := 0.0
		for s in scores:
			total += s
		complete(total / hits)
	else:
		_new_zone()
		_say()


func paint() -> void:
	match style:
		"staple":
			_paint_staple()
		"laminate":
			_paint_laminate()
		"grommet":
			_paint_grommet()
		"whack":
			_paint_whack()
	# The bar.
	draw_rect(bar, Color("#2b2333"))
	var z := Rect2(bar.position.x + (center - zone / 2.0) * bar.size.x, bar.position.y, zone * bar.size.x, bar.size.y)
	draw_rect(z, Color("#5f9e4a"))
	var g := Rect2(bar.position.x + (center - zone / 6.0) * bar.size.x, bar.position.y, zone / 3.0 * bar.size.x, bar.size.y)
	draw_rect(g, Color("#f2cf5b"))
	draw_rect(bar, Color("#9a97a8"), false, 2.0)
	var mx := bar.position.x + pos * bar.size.x
	draw_rect(Rect2(mx - 3, bar.position.y - 8, 6, bar.size.y + 16), Color.WHITE)


func _stroke() -> float:
	# 0..1..0 over a quarter second after a tap: the tool coming down and back up.
	if anim < 0.0:
		return 0.0
	return clampf(1.0 - absf(anim - 0.08) / 0.12, 0.0, 1.0)


func _paint_staple() -> void:
	var r := Rect2(190, 70, 220, 140)
	for k in range(4, -1, -1):
		sheet(Rect2(r.position + Vector2(k * 3, -k * 3), r.size), Color.WHITE, k == 0)
	# Staples so far, top left corner of each set (stacked view: the latest on top).
	for i in scores.size():
		var good: bool = scores[i] >= 0.75
		var a := 0.0 if good else 0.5
		var c := r.position + Vector2(22 + i * 4, 18 + i * 3)
		draw_line(c, c + Vector2(cos(a), sin(a)) * 22, Color("#6e6a7c"), 3.0)
	var down := _stroke()
	var head := Rect2(r.position.x - 6, r.position.y - 46 + down * 34, 90, 26)
	shadow_rect(head, Color("#3d3447"))
	shadow_rect(Rect2(r.position.x - 6, r.end.y - 6, 90, 14), Color("#3d3447"))


func _paint_laminate() -> void:
	var rollers := Rect2(140, 60, 320, 40)
	shadow_rect(rollers, Color("#5a4e66"))
	draw_rect(Rect2(150, 96, 300, 6), Color("#e07a35"))
	var feed := clampf(anim * 3.0, 0.0, 1.0) if anim >= 0.0 else 0.0
	var r := Rect2(180, 110 + (1.0 - feed) * 20 - feed * 60, 240, 110)
	sheet(r, Color(1, 1, 1, 1.0 - feed * 0.7))
	draw_rect(r, Color(0.7, 0.9, 1.0, 0.25))
	if last < 0.75 and anim >= 0.0:
		for k in 5:
			draw_circle(r.position + Vector2(30 + k * 45, 30 + (k % 2) * 40), 7, Color(1, 1, 1, 0.8))
	text(Vector2(300, 86), "Laminator", 14, Color("#c8c6d0"))


func _paint_grommet() -> void:
	var r := Rect2(110, 60, 380, 150)
	shadow_rect(r, Color("#7a52a3"))
	text(r.get_center() + Vector2(0, 10), "GRAND OPENING", 30, Color.WHITE)
	var corners := [r.position + Vector2(18, 18), r.position + Vector2(r.size.x - 18, 18), r.end - Vector2(18, 18), r.position + Vector2(18, r.size.y - 18)]
	for i in corners.size():
		var c: Vector2 = corners[i]
		if i < scores.size():
			var good: bool = scores[i] >= 0.75
			var off := Vector2.ZERO if good else Vector2(5, -4)
			draw_circle(c + off, 10, Color("#c8c6d0"))
			draw_circle(c + off, 5, Color("#3d3447"))
			if not good:
				draw_line(c - Vector2(8, 8), c + Vector2(8, 8), Color("#5a4e66"), 2.0)
		elif i == scores.size():
			draw_circle(c, 12, Color(1, 0.85, 0.2, 0.4 + 0.3 * sin(t * 8.0)), false, 3.0)
			var down := _stroke()
			shadow_rect(Rect2(c + Vector2(-8, -64 + down * 40), Vector2(16, 40)), Color("#6b4630"))
			shadow_rect(Rect2(c + Vector2(-20, -80 + down * 40), Vector2(40, 18)), Color("#6e6a7c"))


func _paint_whack() -> void:
	var r := Rect2(200, 70, 200, 130)
	var wob := sin(anim * 60.0) * 4.0 * maxf(0.0, 0.4 - anim) if anim >= 0.0 else 0.0
	shadow_rect(Rect2(r.position + Vector2(wob, 0), r.size), Color("#e07a35"))
	text(r.get_center() + Vector2(wob, 6), "COPIER", 20, Color.WHITE)
	var fixed := scores.size()
	draw_circle(r.position + Vector2(170 + wob, 20), 7, Color("#a3d07a") if fixed >= hits else Color("#ef8a7d"))
	var down := _stroke()
	shadow_rect(Rect2(r.position.x - 70 + down * 60, r.position.y + 40, 60, 34), Color("#f2a65a"))
