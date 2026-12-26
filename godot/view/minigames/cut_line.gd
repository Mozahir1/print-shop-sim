class_name CutLine
extends MiniGame
## Drag a tool along a guide line: the rotary cutter across a poster, the tape gun along a box seam, the trimmer
## across passport photos. The straighter you stay on the line, the cleaner it comes out. Letting go just pauses.
## params: cuts (how many lines), mode: "cut" | "trim" | "tape" | "photo", tolerance (px off the line that's a fail)

var mode := "cut"
var cuts := 2
var tolerance := 22.0
var index := 0
var x0 := 70.0
var x1 := 534.0
var line_y := 0.0
var tool := Vector2.ZERO
var on_tool := false
var trail: PackedVector2Array = []
var offs: Array = []  # deviation samples for this cut
var scores: Array = []
var done_trails: Array = []  # [{trail, y, score}]
var paper := Rect2()
var falling: Array = []  # offcut strips: {rect, t}


func setup() -> void:
	mode = params.get("mode", "cut")
	cuts = params.get("cuts", 2)
	tolerance = params.get("tolerance", 22.0)
	match mode:
		"tape":
			paper = Rect2(60, 70, 484, 180)
		"photo":
			paper = Rect2(150, 60, 300, 200)
			x0 = 130
			x1 = 470
		_:
			paper = Rect2(60, 56, 484, 210)
	_next_line()


func _next_line() -> void:
	match mode:
		"tape":
			line_y = paper.get_center().y
		"photo":
			line_y = [paper.position.y + 50, paper.end.y - 50][index % 2]
		_:
			line_y = [paper.position.y + 34, paper.end.y - 34, paper.get_center().y][index % 3]
	tool = Vector2(x0, line_y)
	trail = PackedVector2Array([tool])
	offs = []
	prompt = {
		"tape": "Drag the tape gun along the seam. Stay on the line.",
		"photo": "Slide the trimmer along the line (cut %d of %d)" % [index + 1, cuts],
		"trim": "Cut it off the roll: drag the blade along the line (%d of %d)" % [index + 1, cuts],
	}.get(mode, "Drag the cutter along the line (cut %d of %d)" % [index + 1, cuts])


func on_press(p: Vector2) -> void:
	if p.distance_to(tool) < 46:
		on_tool = true
		Sfx.play("cut")


func on_release(_p: Vector2) -> void:
	on_tool = false


func on_drag(p: Vector2, _rel: Vector2) -> void:
	if not on_tool:
		return
	var nx := clampf(p.x, tool.x, x1)  # it only goes forward
	var ny := clampf(p.y, line_y - 70, line_y + 70)
	ny = lerpf(ny, line_y, params.get("assist", 0.0))  # (a straight-edge rail pulls the blade onto the line)
	var steps := int(ceil((nx - tool.x) / 4.0))
	for k in steps:
		var x := minf(tool.x + 4.0, nx)
		var y := lerpf(tool.y, ny, 1.0 / float(steps - k))
		tool = Vector2(x, y)
		trail.append(tool)
		offs.append(absf(y - line_y))
	if steps == 0:
		tool.y = ny
	elif int(tool.x / 34.0) != int((tool.x - steps * 4.0) / 34.0):
		Sfx.play("cut", 1.0 if mode != "tape" else 0.7)
	if tool.x >= x1 - 0.5:
		_finish_line()


func _finish_line() -> void:
	var avg := 0.0
	for o in offs:
		avg += o
	avg /= maxf(1.0, offs.size())
	var score := grade(avg, tolerance)
	scores.append(score)
	done_trails.append({"trail": trail, "y": line_y, "score": score})
	on_tool = false
	pop(Vector2(W / 2, line_y - 18), "Clean!" if score >= 0.9 else ("Not bad" if score >= 0.6 else "Wobbly"), Color("#f2cf5b") if score >= 0.9 else (Color("#a3d07a") if score >= 0.6 else Color("#ef8a7d")))
	if mode == "cut" or mode == "trim" or mode == "photo":
		var strip := Rect2(paper.position.x, paper.position.y, paper.size.x, line_y - paper.position.y) if line_y < paper.get_center().y else Rect2(paper.position.x, line_y, paper.size.x, paper.end.y - line_y)
		falling.append({"rect": strip, "t": 0.0})
	index += 1
	if index >= cuts:
		var total := 0.0
		for s in scores:
			total += s
		complete(total / scores.size())
	else:
		_next_line()


func tick(dt: float) -> void:
	for f in falling:
		f.t += dt


func paint() -> void:
	# The work piece.
	if mode == "tape":
		box(paper)
		draw_rect(Rect2(paper.position.x, line_y - 2, paper.size.x, 4), Color("#9c7442"))
	elif mode == "photo":
		shadow_rect(paper, Color.WHITE)
		for k in 2:
			var face := Rect2(paper.position.x + 30 + k * 140, paper.position.y + 60, 100, 80)
			draw_rect(face, Color("#f2efe6"))
			draw_circle(face.get_center(), 24, Color("#f2a65a"))
	else:
		sheet(paper, Color("#f7f5ee"), false)
		var art := paper.grow(-40)
		draw_rect(art, Color("#7a52a3") if mode == "trim" else Color("#6cc9b4"))
		text(art.get_center() + Vector2(0, 8), params.get("label", "GRAND OPENING" if mode == "trim" else "POSTER"), 26, Color.WHITE)
	# Strips already cut off, falling away.
	for f in falling:
		var r: Rect2 = f.rect
		var drop: float = f.t * f.t * 600.0
		draw_rect(Rect2(r.position + Vector2(f.t * 30.0, drop), r.size), Color(1, 1, 1, maxf(0, 1.0 - f.t * 2.0)))
	# Finished lines.
	for d in done_trails:
		var col := Color("#c9474f") if mode != "tape" else Color(0.95, 0.85, 0.55, 0.9)
		draw_polyline(d.trail, col, 6.0 if mode == "tape" else 2.0)
	# The guide.
	if result_t < 0.0:
		var x := x0
		while x < x1:
			draw_line(Vector2(x, line_y), Vector2(minf(x + 10, x1), line_y), Color(0.1, 0.1, 0.1, 0.6), 2.0)
			x += 18
		draw_rect(Rect2(Vector2(x0 - 4, line_y - tolerance), Vector2(x1 - x0 + 8, tolerance * 2)), Color(0.3, 1.0, 0.5, 0.06))
		if params.get("assist", 0.0) > 0.0:
			draw_rect(Rect2(x0 - 6, line_y + 6, x1 - x0 + 12, 4), Color("#9a97a8"))  # the rail
		if trail.size() > 1:
			draw_polyline(trail, Color(0.95, 0.85, 0.55, 0.95) if mode == "tape" else Color("#c9474f"), 6.0 if mode == "tape" else 2.5)
		_draw_tool(tool)


func _draw_tool(p: Vector2) -> void:
	var glow := 0.4 + 0.3 * sin(t * 6.0)
	if not on_tool:
		draw_circle(p, 30, Color(1, 0.85, 0.2, glow * 0.4))
	match mode:
		"tape":
			draw_rect(Rect2(p + Vector2(-18, -34), Vector2(36, 26)), Color("#c9474f"))
			draw_circle(p + Vector2(0, -8), 12, Color("#c8c6d0"))
			draw_rect(Rect2(p + Vector2(-6, -60), Vector2(12, 28)), Color("#8a2f3a"))
		_:
			draw_circle(p, 14, Color("#c8c6d0"))
			draw_circle(p, 14, Color("#5a4e66"), false, 3.0)
			draw_rect(Rect2(p + Vector2(-6, -52), Vector2(12, 40)), Color("#e07a35"))
