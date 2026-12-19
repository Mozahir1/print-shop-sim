class_name Shutter
extends MiniGame
## Passport photos: they sway, they blink. Snap when their face is in the oval and their eyes are open.
## Then keep the shot or take another one (up to two retakes).

var face := Vector2.ZERO
var guide := Vector2(302, 140)
var shot: Variant = null  # {face, blink, score}
var retakes := 2
var flash := 0.0
var seed_a := randf() * 10.0
var keep_btn := Rect2(150, 244, 140, 38)
var retake_btn := Rect2(314, 244, 140, 38)


func setup() -> void:
	prompt = "Snap when their face is in the oval and their eyes are open."


func _blinking() -> bool:
	if params.get("steady", false):
		return false  # (the photo light: nobody blinks)
	return fmod(t + seed_a, 2.6) < 0.22


func tick(dt: float) -> void:
	flash = maxf(0.0, flash - dt * 3.0)
	if shot == null:
		var sway := 0.35 if params.get("steady", false) else 1.0
		face = guide + Vector2(sin(t * 1.3 + seed_a) * 34 + sin(t * 3.1) * 10, cos(t * 0.9 + seed_a) * 20 + sin(t * 2.3) * 6) * sway


func on_press(p: Vector2) -> void:
	if shot == null:
		var off := face.distance_to(guide)
		var score := grade(off, 46.0)
		if _blinking():
			score = minf(score, 0.2)
		shot = {"face": face, "blink": _blinking(), "score": score}
		flash = 1.0
		var word := "Eyes closed!" if shot.blink else ("Perfect!" if score >= 0.9 else ("Okay" if score >= 0.5 else "Off center"))
		pop(Vector2(W / 2, 60), word, Color("#ffd54f") if score >= 0.9 else (Color("#a5d6a7") if score >= 0.5 else Color("#ef9a9a")))
		prompt = "Keep it, or take another?" if retakes > 0 else "That's the one."
		if retakes <= 0:
			complete(score)
		return
	if keep_btn.has_point(p):
		complete(shot.score)
	elif retake_btn.has_point(p) and retakes > 0:
		retakes -= 1
		shot = null
		prompt = "Snap when their face is in the oval and their eyes are open."


func on_key() -> void:
	if shot == null:
		on_press(mouse)
	else:
		complete(shot.score)


func paint() -> void:
	var frame := Rect2(162, 40, 280, 196)
	draw_rect(frame, Color("#eceff1"))
	var f: Vector2 = face if shot == null else shot.face
	var blink: bool = _blinking() if shot == null else shot.blink
	# Shoulders and head.
	draw_circle(f + Vector2(0, 110), 70, Color("#455a64"))
	draw_circle(f, 42, Color("#ffcc80"))
	draw_circle(f + Vector2(0, -30), 34, Color("#5d4037"))
	draw_circle(f, 38, Color("#ffcc80"))
	for side in [-1, 1]:
		var e: Vector2 = f + Vector2(14 * side, -4)
		if blink:
			draw_line(e - Vector2(6, 0), e + Vector2(6, 0), Color("#3e2723"), 2.0)
		else:
			draw_circle(e, 4, Color("#3e2723"))
	draw_arc(f + Vector2(0, 12), 10, 0.3, PI - 0.3, 12, Color("#8d6e63"), 2.0)
	# Mask outside the frame (it's a viewfinder).
	draw_rect(Rect2(0, 0, W, frame.position.y), Color("#33434b"))
	draw_rect(Rect2(0, frame.end.y, W, H - frame.end.y), Color("#33434b"))
	draw_rect(Rect2(0, 0, frame.position.x, H), Color("#33434b"))
	draw_rect(Rect2(frame.end.x, 0, W - frame.end.x, H), Color("#33434b"))
	draw_rect(frame, Color("#212121"), false, 6.0)
	# The guide oval.
	var pts := PackedVector2Array()
	for k in 33:
		var a := k * TAU / 32.0
		pts.append(guide + Vector2(cos(a) * 44, sin(a) * 54))
	var inside := f.distance_to(guide) < 20 and not blink
	draw_polyline(pts, Color("#76ff03") if inside else Color(1, 1, 1, 0.7), 2.0)
	if flash > 0.0:
		draw_rect(frame, Color(1, 1, 1, flash))
	if shot != null and result_t < 0.0:
		shadow_rect(keep_btn, Color("#2e7d32"))
		text(keep_btn.get_center() + Vector2(0, 6), "Keep it", 17)
		if retakes > 0:
			shadow_rect(retake_btn, Color("#455a64"))
			text(retake_btn.get_center() + Vector2(0, 6), "Retake (%d left)" % retakes, 15)
