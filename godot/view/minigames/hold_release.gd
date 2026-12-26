class_name HoldRelease
extends MiniGame
## Hold to build it up, let go in the green. The heat press: too short and the transfer peels, too long and it
## scorches. It speeds up near the top, so you have to commit. With no_over (resetting the card reader, the router)
## holding past the line is fine: it's just "hold it long enough".
## params: presses, zone: [lo, hi] (0..1 of the gauge), style: "press" | "reset", no_over

var presses := 1
var zone := [0.62, 0.8]
var style := "press"
var no_over := false
var heat := 0.0
var holding := false
var scores: Array = []
var shirt_state: Array = []  # per pressed shirt: "great" | "ok" | "peel" | "scorch"
var lift := 1.0


func setup() -> void:
	presses = params.get("presses", 1)
	zone = params.get("zone", [0.62, 0.8])
	style = params.get("style", "press")
	no_over = params.get("no_over", false)
	_say()


func _say() -> void:
	if style == "press":
		prompt = "Hold to press. Let go in the green (shirt %d of %d)" % [scores.size() + 1, presses]
	else:
		prompt = params.get("say", "Hold the button until it's in the green")


func on_press(_p: Vector2) -> void:
	holding = true


func on_release(_p: Vector2) -> void:
	if not holding:
		return
	holding = false
	if heat < 0.05:
		return
	var score := 0.0
	var word := ""
	var col := Color.WHITE
	var state := ""
	if heat < zone[0]:
		score = 0.35 if style == "press" else -1.0
		word = "Too soon" if style == "press" else "Keep holding"
		col = Color("#f2a65a")
		state = "peel"
	elif heat <= zone[1] or no_over:
		var mid: float = (zone[0] + zone[1]) / 2.0
		score = 1.0 if absf(heat - mid) <= (zone[1] - zone[0]) / 4.0 or no_over else 0.8
		word = "Perfect!" if score >= 1.0 else "Good"
		col = Color("#f2cf5b") if score >= 1.0 else Color("#a3d07a")
		state = "great" if score >= 1.0 else "ok"
	else:
		score = 0.15
		word = "Scorched!"
		col = Color("#c9474f")
		state = "scorch"
		shake = 0.7
	pop(Vector2(W / 2, 120), word, col)
	Sfx.play("steam" if style == "press" else "click", 1.0 if state != "scorch" else 0.7)
	heat = 0.0
	lift = 0.0
	if score < 0.0:
		return  # (a reset that wasn't held long enough: just try again)
	scores.append(score)
	shirt_state.append(state)
	if scores.size() >= presses:
		var total := 0.0
		for s in scores:
			total += s
		if style != "press":
			skill = false
		complete(total / presses)
	else:
		_say()


func tick(dt: float) -> void:
	if holding:
		heat += dt * (0.45 if params.get("steady", false) else (0.35 + heat * 0.65))
		if heat > 1.15:
			heat = 1.15 if no_over else heat
		if heat > 1.25:
			on_release(mouse)
	lift = minf(1.0, lift + dt * 2.0)


func paint() -> void:
	if style == "press":
		_paint_press()
	else:
		_paint_reset()
	# The gauge.
	var g := Rect2(540, 50, 34, 200)
	draw_rect(g, Color("#2b2333"))
	var zlo: float = g.end.y - zone[1] * g.size.y
	var zhi: float = g.end.y - zone[0] * g.size.y
	draw_rect(Rect2(g.position.x, zlo, g.size.x, zhi - zlo), Color("#5f9e4a"))
	var fill := clampf(heat, 0.0, 1.0) * g.size.y
	var col := Color("#e07a35") if heat < zone[1] or no_over else Color("#c9474f")
	draw_rect(Rect2(g.position.x + 6, g.end.y - fill, g.size.x - 12, fill), col)
	draw_rect(g, Color("#9a97a8"), false, 2.0)
	text(Vector2(g.get_center().x, g.end.y + 22), "Heat" if style == "press" else "Hold", 13, Color("#c8c6d0"))


func _paint_press() -> void:
	# The shirt on the lower platen.
	var shirt := Rect2(170, 150, 220, 110)
	var pts := PackedVector2Array([
		shirt.position + Vector2(40, 0), shirt.position + Vector2(180, 0), shirt.position + Vector2(220, 30),
		shirt.position + Vector2(190, 50), shirt.position + Vector2(180, 110), shirt.position + Vector2(40, 110),
		shirt.position + Vector2(30, 50), shirt.position + Vector2(0, 30)])
	shadow_rect(Rect2(140, 240, 280, 20), Color("#3d3447"))
	draw_colored_polygon(pts, Color("#f2efe6"))
	var state: String = shirt_state[-1] if not shirt_state.is_empty() and lift < 1.0 and not holding else ""
	var art := Rect2(shirt.position.x + 70, shirt.position.y + 30, 80, 50)
	var art_col := Color("#4174b8")
	match state:
		"peel":
			art_col = Color(0.12, 0.53, 0.9, 0.45)
		"scorch":
			art_col = Color("#6b4630")
	draw_rect(art, art_col)
	if state == "peel":
		draw_line(art.position, art.position + Vector2(20, 14), Color.WHITE, 3.0)
	# The upper platen: comes down while you hold.
	var down := 1.0 if holding else (1.0 - lift)
	var top := Rect2(140, 40 + down * 90, 280, 36)
	shadow_rect(top, Color("#6e6a7c"))
	draw_rect(Rect2(top.position.x + 120, top.position.y - 30, 40, 30), Color("#3d3447"))
	if holding:
		for k in 4:
			var sx := 180 + k * 60 + sin(t * 3.0 + k) * 8.0
			var sy := top.position.y - 10 - fmod(t * 60.0 + k * 20.0, 40.0)
			draw_circle(Vector2(sx, sy), 6, Color(1, 1, 1, 0.25))
	text(Vector2(280, top.position.y + 23), "HEAT PRESS", 14, Color("#f2efe6"))


func _paint_reset() -> void:
	var r := Rect2(200, 80, 200, 120)
	shadow_rect(r, Color("#5a4e66"))
	text(r.get_center() + Vector2(0, -24), params.get("thing", "Card reader"), 18, Color.WHITE)
	var on := 0.5 + 0.5 * sin(t * (20.0 if holding else 3.0))
	draw_circle(r.get_center() + Vector2(0, 20), 22, Color("#8a2f3a") if not holding else Color("#ef8a7d"))
	draw_circle(r.position + Vector2(180, 14), 6, Color(0.4, 1.0, 0.4, on))
