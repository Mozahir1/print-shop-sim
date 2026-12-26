class_name DragSeq
extends MiniGame
## Pick things up and put them where they go, one after another: a ream into the tray, the stack into a bag, the
## box onto the scale. Not graded; it's the feel of doing it. params:
##   items: [{look, at: Vector2, size: Vector2, to: Rect2, say: "Put it in the tray"}]
##   scenery: [{look, rect: Rect2, label}]     drawn under everything
##   reading: "12 lb"                            optional: a readout that ticks up after the last drop (the scale)

var items: Array = []
var scenery: Array = []
var current := 0
var grab := Vector2.ZERO
var holding := false
var settle := -1.0


func setup() -> void:
	skill = false
	for it in params.get("items", []):
		var d: Dictionary = it.duplicate()
		d["pos"] = d.at
		d["placed"] = false
		items.append(d)
	scenery = params.get("scenery", [])
	_say()


func _say() -> void:
	if current < items.size():
		prompt = items[current].get("say", "Drag it over")


func _rect(it: Dictionary) -> Rect2:
	return Rect2(it.pos - it.size / 2.0, it.size)


func on_press(p: Vector2) -> void:
	if current >= items.size():
		return
	var it: Dictionary = items[current]
	if _rect(it).grow(14).has_point(p):
		holding = true
		Sfx.play("page")
		grab = it.pos - p


func on_drag(p: Vector2, _rel: Vector2) -> void:
	if holding:
		items[current].pos = p + grab


func on_release(_p: Vector2) -> void:
	if not holding:
		return
	holding = false
	var it: Dictionary = items[current]
	if it.to.has_point(it.pos):
		it.placed = true
		Sfx.play("thunk")
		it["drop_t"] = t
		pop(it.to.get_center() - Vector2(0, 20), it.get("pop", "Thunk"), Color("#f2efe6"))
		current += 1
		_say()
		if current >= items.size():
			settle = 0.0
			prompt = ""


func tick(dt: float) -> void:
	for i in items.size():
		var it: Dictionary = items[i]
		if it.placed:
			it.pos = it.pos.lerp(it.to.get_center(), minf(1.0, dt * 12.0))
		elif i != current or not holding:
			it.pos = it.pos.lerp(it.at, minf(1.0, dt * 10.0))
	if settle >= 0.0:
		settle += dt
		if settle > (0.9 if params.has("reading") else 0.25):
			complete(1.0)


func paint() -> void:
	for s in scenery:
		draw_look(s.look, s.rect, s.get("label", ""))
	if current < items.size():
		var target: Rect2 = items[current].to
		var a := 0.35 + 0.25 * sin(t * 6.0)
		draw_rect(target.grow(4), Color(1.0, 0.8, 0.2, a), false, 3.0)
		text(Vector2(target.get_center().x, target.end.y + 18), items[current].get("target", ""), 13, Color("#fbe8a0"))
	for i in items.size():
		var it: Dictionary = items[i]
		if i > current:
			continue
		var r := _rect(it)
		if i == current and holding:
			r = r.grow(3)
		draw_look(it.look, r, it.get("label", ""))
	if params.has("reading") and settle >= 0.0:
		var shown: String = params.reading
		var f := clampf(settle / 0.6, 0, 1)
		var digits := shown.to_int()
		var show_n := roundi(digits * f + sin(settle * 30.0) * (1.0 - f) * 3.0)
		text(Vector2(W / 2, H - 20), "Scale: %d lb" % maxi(0, show_n), 26, Color("#a3d07a"))


## How things look. Plain shapes, readable at a glance.
func draw_look(look: String, r: Rect2, label: String) -> void:
	match look:
		"paper", "stack":
			var n := 1 if look == "paper" else 5
			for k in range(n - 1, -1, -1):
				sheet(Rect2(r.position + Vector2(k * 2, -k * 2), r.size), Color.WHITE, k == 0)
		"ream":
			shadow_rect(r, Color("#f2efe6"))
			draw_rect(Rect2(r.position.x, r.get_center().y - 8, r.size.x, 16), Color("#7fb0e3"))
			text(r.get_center() + Vector2(0, 5), "500 sheets", 11, Color("#2e4a7a"))
		"crumpled":
			var pts := PackedVector2Array()
			for k in 10:
				var ang := k * TAU / 10.0
				var rad := r.size.x / 2.0 * (0.75 + 0.25 * sin(k * 2.7 + r.position.x))
				pts.append(r.get_center() + Vector2(cos(ang), sin(ang)) * rad)
			draw_colored_polygon(pts, Color("#f7f5ee"))
			draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.4, 0.4, 0.4), 1.5)
		"box":
			box(r)
		"bag":
			shadow_rect(r, Color("#d6a77a"))
			draw_rect(Rect2(r.position.x, r.position.y, r.size.x, 10), Color("#d1a96f"))
		"label":
			shadow_rect(r, Color("#f7f5ee"))
		"scanner":
			shadow_rect(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.5)), Color("#5a4e66"))
			draw_rect(Rect2(r.position.x + r.size.x * 0.35, r.get_center().y, r.size.x * 0.3, r.size.y * 0.5), Color("#2b2333"))
			draw_line(Vector2(r.position.x, r.position.y + 4), Vector2(r.position.x - 30, r.position.y + 4), Color(1, 0.2, 0.2, 0.6 + 0.4 * sin(t * 20.0)), 2.0)
		"barcode":
			shadow_rect(r, Color.WHITE)
			for k in 18:
				var w := 1.0 + float((k * 7) % 3)
				draw_rect(Rect2(r.position.x + 8 + k * (r.size.x - 16) / 18.0, r.position.y + 6, w, r.size.y - 12), Color.BLACK)
		"machine":
			shadow_rect(r, Color("#4174b8"))
		"slot":
			draw_rect(r, Color("#2b2333"))
			draw_rect(r, Color("#9a97a8"), false, 2.0)
		"bin":
			shadow_rect(r, Color("#6e6a7c"))
			draw_rect(Rect2(r.position.x - 4, r.position.y, r.size.x + 8, 8), Color("#5a4e66"))
		"scale":
			shadow_rect(r, Color("#c8c6d0"))
			draw_rect(Rect2(r.position.x + 10, r.position.y + 6, r.size.x - 20, 10), Color("#9a97a8"))
		"table":
			shadow_rect(r, Color("#8f5f3e"))
		"copier":
			shadow_rect(r, Color("#e07a35"))
	if label != "":
		text(Vector2(r.get_center().x, r.position.y - 8), label, 13, Color("#c8c6d0"))
