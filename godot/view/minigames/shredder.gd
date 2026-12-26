class_name Shredder
extends MiniGame
## Feed the bundles into the shredder. Each one heats the motor; if it overheats it jams, and you have to rattle
## it loose. Feeding fast is quicker until it isn't. Jams cost time (they come back as `jams`).
## params: bundles

var bundles := 6
var fed := 0
var heat := 0.0
var jammed := false
var rattles := 0
var jams := 0
var dragging := false
var bundle_pos := Vector2.ZERO
var feeding := -1.0
var strips: Array = []
var slot := Rect2(330, 64, 200, 22)
var stack_at := Vector2(130, 190)


func setup() -> void:
	bundles = params.get("bundles", 6)
	bundle_pos = stack_at
	_say()


func _say() -> void:
	if jammed:
		prompt = "JAMMED. Tap it to rattle it loose (%d more)" % (5 - rattles)
	else:
		prompt = "Drag each bundle into the slot. Watch the heat. (%d left)" % (bundles - fed)


func on_press(p: Vector2) -> void:
	if jammed:
		if Rect2(300, 40, 260, 190).has_point(p):
			rattles += 1
			Sfx.play("whack")
			shake = 0.5
			if rattles >= 5:
				jammed = false
				rattles = 0
				heat = 0.45
				pop(Vector2(430, 60), "Cleared", Color("#a3d07a"))
			_say()
		return
	if feeding < 0.0 and fed < bundles and Rect2(bundle_pos - Vector2(60, 40), Vector2(120, 80)).has_point(p):
		dragging = true


func on_drag(p: Vector2, _rel: Vector2) -> void:
	if dragging:
		bundle_pos = p


func on_release(_p: Vector2) -> void:
	if not dragging:
		return
	dragging = false
	if bundle_pos.distance_to(slot.get_center()) < 90:
		feeding = 0.0
		Sfx.play("shred")
		bundle_pos = slot.get_center() + Vector2(0, -30)


func tick(dt: float) -> void:
	heat = maxf(0.0, heat - dt * (0.0 if jammed else 0.14))
	if feeding >= 0.0:
		feeding += dt
		if fmod(feeding, 0.05) < dt:
			strips.append({"x": slot.position.x + randf() * slot.size.x, "t": 0.0})
		if feeding > 0.55:
			feeding = -1.0
			fed += 1
			heat += params.get("heat", 0.3)
			bundle_pos = stack_at
			if heat >= 1.0:
				jammed = true
				Sfx.play("bad")
				jams += 1
				shake = 1.0
				pop(Vector2(430, 120), "JAM!", Color("#c9474f"))
			if fed >= bundles and not jammed:
				complete(maxf(0.1, 1.0 - jams * 0.3), {"jams": jams})
			_say()
	elif not dragging:
		bundle_pos = bundle_pos.lerp(stack_at, minf(1.0, dt * 10.0))
	if fed >= bundles and not jammed and feeding < 0.0 and result_t < 0.0:
		complete(maxf(0.1, 1.0 - jams * 0.3), {"jams": jams})
	for s in strips:
		s.t += dt
	strips = strips.filter(func(s): return s.t < 0.8)


func paint() -> void:
	# The shredder.
	var body := Rect2(300, 80, 260, 160)
	shadow_rect(body, Color("#5a4e66"))
	draw_rect(slot, Color("#2b2333"))
	for s in strips:
		draw_rect(Rect2(s.x, body.position.y + 20 + s.t * 160, 3, 18), Color(1, 1, 1, 1.0 - s.t))
	text(body.get_center() + Vector2(0, 30), "SHREDDER", 18, Color("#c8c6d0"))
	if jammed:
		text(body.get_center() + Vector2(0, 60), "JAMMED", 22, Color("#ef8a7d"))
	# Heat.
	var g := Rect2(330, 250, 200, 14)
	draw_rect(g, Color("#2b2333"))
	draw_rect(Rect2(g.position, Vector2(g.size.x * clampf(heat, 0, 1), g.size.y)), Color("#e07a35") if heat < 0.7 else Color("#c9474f"))
	draw_rect(g, Color("#9a97a8"), false, 1.5)
	text(Vector2(g.get_center().x, g.end.y + 18), "Motor heat", 12, Color("#c8c6d0"))
	# What's left to feed.
	for k in range(mini(5, bundles - fed - 1), 0, -1):
		sheet(Rect2(stack_at - Vector2(55, 35) + Vector2(k * 3, k * 4), Vector2(110, 70)), Color("#f7f5ee"), false)
	if fed < bundles:
		var r := Rect2(bundle_pos - Vector2(55, 35), Vector2(110, 70))
		if feeding >= 0.0:
			r.size.y *= maxf(0.0, 1.0 - feeding * 1.8)
		sheet(r, Color("#f7f5ee"))
		draw_rect(Rect2(r.position.x, r.get_center().y - 4, r.size.x, 8), Color("#8f5f3e"))
	text(Vector2(stack_at.x, 270), "%d of %d fed" % [fed, bundles], 14, Color("#c8c6d0"))
