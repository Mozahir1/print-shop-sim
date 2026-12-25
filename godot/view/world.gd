class_name World
extends Node2D
## The top-down shop: floor, stations, furniture, customers, and you, in sprites drawn back to front. Walking uses a
## grid path, so click or tap to move works, and customers go around things too. Anything standing on the floor is
## solid: add new furniture through _solids(), not just to the drawing.

signal arrived(station: String)

const CELL := 10
const ORIGIN := Vector2(0, 64)
const SIZE := Vector2(980, 656)
const FLOOR := Rect2(10, 100, 960, 610)
const COUNTER_Y := 410.0
const COUNTER_L := Rect2(10, 410, 690, 36)
const COUNTER_R := Rect2(790, 410, 180, 36)
const PLAYER_R := 12.0
const SPEED := 260.0

const STATIONS := {
	"printer": {"rect": Rect2(30, 130, 170, 70), "stand": Vector2(115, 228), "color": Color("#5c6bc0")},
	"finishing": {"rect": Rect2(250, 130, 230, 70), "stand": Vector2(365, 228), "color": Color("#26a69a")},
	"shipping": {"rect": Rect2(530, 130, 190, 70), "stand": Vector2(625, 228), "color": Color("#a1887f")},
	"shelf": {"rect": Rect2(880, 130, 80, 230), "stand": Vector2(848, 245), "color": Color("#8e7cc3")},
	"computer": {"rect": Rect2(470, 320, 120, 50), "stand": Vector2(530, 390), "color": Color("#455a64")},
	"counter": {"rect": Rect2(280, 404, 120, 48), "stand": Vector2(340, 384), "color": Color("#6d4c41")},
	"self_serve": {"rect": Rect2(840, 590, 110, 62), "stand": Vector2(812, 620), "color": Color("#ef6c00")},
	"press": {"rect": Rect2(30, 300, 140, 60), "stand": Vector2(100, 280), "color": Color("#8d6e63")},
	"shredder": {"rect": Rect2(220, 318, 90, 52), "stand": Vector2(265, 296), "color": Color("#37474f")},
	"photo": {"rect": Rect2(880, 462, 80, 40), "stand": Vector2(812, 520), "color": Color("#90caf9")},
	"door": {"rect": Rect2(380, 700, 100, 12), "stand": Vector2(430, 680), "color": Color("#90a4ae")},
}
const TALK_SPOT := Vector2(340, 482)
const PHOTO_SPOT := Vector2(920, 540)
const DOOR := Vector2(430, 760)
const INSIDE := Vector2(430, 694)  # just inside the door: where a customer's path starts and ends
const FEET := 12.0  # how far below a person's position their feet are
const CHAIRS := 5
const CHAIR_BASE := 674.0  # where the waiting chairs stand

var main: Node
var astar := AStarGrid2D.new()
var player := Vector2(340, 300)
var path: PackedVector2Array = []
var path_goal := ""
var vis := {}  # customer id -> Vector2
var t := 0.0
var font: Font
var floats: Array = []  # {pos, text, color, t}: words that rise and fade (tips, "Sloppy")
var truck_x := 1100.0
var last_player := Vector2.ZERO
var moving := 0.0
var player_dir := 1  # 0 down, 1 up, 2 left, 3 right
var cdir := {}  # customer id -> facing
var cmoving := {}  # customer id -> walking right now
var cpath := {}  # customer id -> {goal, pts}: the way there
var shop := Looks.default_shop()  # how the shop looks
var player_sheet: Texture2D = null  # how you look


func _ready() -> void:
	font = ThemeDB.fallback_font
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	astar.region = Rect2i(0, 0, int(SIZE.x / CELL), int(SIZE.y / CELL))
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = ORIGIN + Vector2(CELL, CELL) / 2.0
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	dress(null)


## Puts on a game's look: yours, and the shop's. Call it again whenever either changes.
func dress(game: Game) -> void:
	shop = Looks.fill_shop(game.shop if game != null else {})
	player_sheet = PersonArt.texture(Looks.fill_look(game.look if game != null else {}))
	_build_grid()


## A chair, by number: the middle of its base.
static func chair_at(i: int) -> Vector2:
	return Vector2(50 + 46 * i, CHAIR_BASE)


## Small things that stand on the floor: [middle of the base, how wide it is there]. Nobody walks through these.
func _solids() -> Array:
	var out := [[Vector2(844, 522), 28.0]]  # the camera
	for i in CHAIRS:
		out.append([chair_at(i), 28.0])
	for spot in shop.decor:
		out.append([Looks.SPOTS[spot], float(Looks.item(shop.decor[spot]).w)])
	return out


## Where a person's position can't be, for something with this base: their body's width either side, and their feet
## (which are lower than their position) neither on it nor in it.
static func _keep_out(base: Vector2, wide: float) -> Rect2:
	return Rect2(base.x - wide / 2.0 - PLAYER_R, base.y - 16.0 - FEET, wide + PLAYER_R * 2.0, 20.0)


func _build_grid() -> void:
	var blocks: Array = [COUNTER_L.grow(PLAYER_R), COUNTER_R.grow(PLAYER_R)]
	for k in STATIONS:
		if k != "counter" and k != "door":
			blocks.append(STATIONS[k].rect.grow(PLAYER_R))
	for thing in _solids():
		blocks.append(_keep_out(thing[0], thing[1]))
	var inner := FLOOR.grow(-PLAYER_R)
	for x in astar.region.size.x:
		for y in astar.region.size.y:
			var p := ORIGIN + Vector2(x * CELL + CELL / 2.0, y * CELL + CELL / 2.0)
			var solid := not inner.has_point(p)
			for r in blocks:
				if r.has_point(p):
					solid = true
			astar.set_point_solid(Vector2i(x, y), solid)
	cpath.clear()


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floor((p.x - ORIGIN.x) / CELL), floor((p.y - ORIGIN.y) / CELL))


func solid_at(p: Vector2) -> bool:
	var c := _cell(p)
	if not astar.is_in_boundsv(c):
		return true
	return astar.is_point_solid(c)


## Which station a point is on (its rect, a little grown), or "".
func station_at(p: Vector2) -> String:
	for k in STATIONS:
		if STATIONS[k].rect.grow(14).has_point(p):
			return k
	return ""


## The station you're standing at, or "".
func near_station() -> String:
	var best := ""
	var best_d := 46.0
	for k in STATIONS:
		var d := player.distance_to(STATIONS[k].stand)
		if d < best_d:
			best_d = d
			best = k
	return best


func walk_to_station(station: String) -> void:
	walk_to(STATIONS[station].stand, station)


func walk_to(p: Vector2, goal := "") -> void:
	var from := _cell(player)
	var to := _cell(p)
	if not astar.is_in_boundsv(to):
		return
	var exact := not astar.is_point_solid(to)
	if not exact:
		to = _nearest_free(to)  # (clicked on something solid: walk up to it)
	if astar.is_point_solid(from):
		from = _nearest_free(from)
	path = astar.get_point_path(from, to)
	path_goal = goal
	if path.size() > 0 and exact:
		path[path.size() - 1] = p


func _nearest_free(c: Vector2i) -> Vector2i:
	for r in range(1, 12):
		var best := c
		var best_d := INF
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				var d := Vector2(dx, dy).length()
				if d < best_d and astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					best = n
					best_d = d
		if best_d < INF:
			return best
	return c


func stop() -> void:
	path = PackedVector2Array()
	path_goal = ""


func move(dir: Vector2, dt: float) -> void:
	if dir == Vector2.ZERO:
		return
	stop()
	var step := dir.normalized() * _speed() * dt
	var next := player + step
	if not solid_at(next):
		player = next
	elif not solid_at(Vector2(next.x, player.y)):
		player.x = next.x
	elif not solid_at(Vector2(player.x, next.y)):
		player.y = next.y


func _speed() -> float:
	return SPEED * (main.sim.perks.get("walk_speed", 1.0) if main.sim != null else 1.0)


func float_text(p: Vector2, text: String, color: Color) -> void:
	floats.append({"pos": p, "text": text, "color": color, "t": 0.0})


func _process(dt: float) -> void:
	t += dt
	for f in floats:
		f.t += dt
	floats = floats.filter(func(f): return f.t < 1.8)
	var step := player - last_player
	moving = lerpf(moving, 1.0 if step.length() > 0.5 else 0.0, minf(1.0, dt * 10.0))
	if step.length() > 0.5:
		player_dir = _dir_of(step)
	elif moving < 0.2:
		var near := near_station()
		if near != "":
			player_dir = STATION_FACE.get(near, player_dir)
	last_player = player
	if main.sim != null:
		var want := 560.0 if main.sim.truck.status == "waiting" else (1100.0 if main.sim.truck.status == "coming" else -300.0)
		if main.sim.truck.status == "gone" and truck_x > 1000:
			want = 1100.0
		truck_x = move_toward(truck_x, want, dt * 420.0)
	if path.size() > 0:
		var left := _speed() * dt
		while left > 0 and path.size() > 0:
			var target := path[0]
			var d := player.distance_to(target)
			if d <= left:
				player = target
				left -= d
				path.remove_at(0)
			else:
				player += (target - player) / d * left
				left = 0
		if path.size() == 0 and path_goal != "":
			var goal := path_goal
			path_goal = ""
			arrived.emit(goal)
	_move_customers(dt)
	queue_redraw()


# ---------------------------------------------------------------------------------------------------
# customers
# ---------------------------------------------------------------------------------------------------

func _target_for(s: Sim, c: Dictionary, slots: Dictionary) -> Variant:
	match c.state:
		"talking":
			var w: Variant = s.workflow
			if w != null and w.kind == "passport" and w.get("customer_id", -1) == c.id and not w.done.has("take_photo"):
				return PHOTO_SPOT
			return TALK_SPOT
		"line":
			var i: int = slots.line
			slots.line += 1
			return Vector2(340 + 74 * (i / 4), 530 + 54 * (i % 4))
		"waiting":
			var i: int = slots.wait
			slots.wait += 1
			return Vector2(50 + 46 * (i % 5), 668 - 40 * (i / 5))
		"self_serve":
			var i: int = slots.ss
			slots.ss += 1
			return Vector2(895 - 50 * i, 682)
	return null


func _move_customers(dt: float) -> void:
	var s: Sim = main.sim
	if s == null:
		return
	var slots := {"line": 0, "wait": 0, "ss": 0}
	var ordered: Array = s.line()
	for c in s.customers:
		if not ordered.has(c):
			ordered.append(c)
	for c in ordered:
		var target: Variant = _target_for(s, c, slots)
		if target == null:
			if vis.has(c.id):
				var from: Vector2 = vis[c.id]
				_walk_customer(c.id, DOOR, 200 * dt)
				cmoving[c.id] = true
				cdir[c.id] = _dir_of(vis[c.id] - from) if from != vis[c.id] else 0
				if vis[c.id].distance_to(DOOR) < 2:
					vis.erase(c.id)
					cpath.erase(c.id)
			continue
		if not vis.has(c.id):
			vis[c.id] = DOOR
		var before: Vector2 = vis[c.id]
		_walk_customer(c.id, target, 220 * dt)
		var moved: Vector2 = vis[c.id] - before
		cmoving[c.id] = moved.length() > 0.3
		if moved.length() > 0.3:
			cdir[c.id] = _dir_of(moved)
		else:
			cdir[c.id] = _rest_dir(s, c)


## Takes a customer a step along their way to a spot, around whatever's in between.
func _walk_customer(id: int, target: Vector2, far: float) -> void:
	var way: Dictionary = cpath.get(id, {})
	if way.is_empty() or way.goal.distance_to(target) > 1.0:
		way = {"goal": target, "pts": _route(vis[id], target)}
		cpath[id] = way
	while far > 0.0 and not way.pts.is_empty():
		var next: Vector2 = way.pts[0]
		var d: float = vis[id].distance_to(next)
		vis[id] = vis[id].move_toward(next, far)
		far -= d
		if far >= 0.0:
			way.pts.pop_front()


func _route(from: Vector2, to: Vector2) -> Array:
	var pts: Array = []
	var a := from
	if from.y > INSIDE.y + 4:  # (coming in)
		pts.append(INSIDE)
		a = INSIDE
	var b := INSIDE if to.y > INSIDE.y + 4 else to  # (or going out)
	var ca := _cell(a)
	var cb := _cell(b)
	if astar.is_point_solid(ca):
		ca = _nearest_free(ca)
	if astar.is_point_solid(cb):
		cb = _nearest_free(cb)
	var mid := astar.get_point_path(ca, cb)
	for i in range(1, mid.size() - 1):
		pts.append(mid[i])
	pts.append(b)
	if b != to:
		pts.append(to)
	return pts


static func _dir_of(v: Vector2) -> int:
	if absf(v.x) > absf(v.y):
		return 3 if v.x > 0 else 2
	return 0 if v.y > 0 else 1


## Which way someone faces while standing still.
func _rest_dir(s: Sim, c: Dictionary) -> int:
	match c.state:
		"waiting":
			return 0
		"talking":
			var w: Variant = s.workflow
			if w != null and w.kind == "passport" and w.get("customer_id", -1) == c.id and not w.done.has("take_photo"):
				return 2
	return 1


# ---------------------------------------------------------------------------------------------------
# drawing: sprites at 2x, back to front by where they touch the floor
# ---------------------------------------------------------------------------------------------------

## Which way you face when you're standing at a station.
const STATION_FACE := {
	"printer": 1, "finishing": 1, "shipping": 1, "shelf": 3, "computer": 1, "counter": 0, "self_serve": 3,
	"press": 0, "shredder": 0, "photo": 3, "door": 0,
}
## Where each station's sprites go: [art name, bottom-left corner on screen].
const PLACES := {
	"printer": [["printer", Vector2(30, 202)], ["card_machine", Vector2(146, 202)]],
	"finishing": [["finish_table", Vector2(250, 202)], ["wide_printer", Vector2(408, 202)]],
	"shipping": [["ship_bench", Vector2(526, 204)]],
	"shelf": [["shelf", Vector2(878, 364)]],
	"computer": [["desk", Vector2(468, 374)]],
	"self_serve": [["copier", Vector2(838, 654)]],
	"press": [["heat_press", Vector2(28, 364)]],
	"shredder": [["shredder", Vector2(220, 372)]],
	"photo": [["backdrop", Vector2(878, 504)], ["camera", Vector2(830, 522)]],
	"door": [["door", Vector2(378, 718)]],
}


func _text(pos: Vector2, text: String, size := 14, color := Color.WHITE, width := -1.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var w := width
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		w = 300.0
		p.x -= 150.0
	draw_string(font, p, text, align, w, size, color)


## Draws a sprite by its bottom-left corner (where it meets the floor). Returns the screen rect it covers.
func _sprite(name: String, bottom_left: Vector2, modulate := Color.WHITE) -> Rect2:
	var tex := Art.tex(name)
	var size := Art.size_of(name)
	var r := Rect2(bottom_left - Vector2(0, size.y), size)
	if tex != null:
		draw_texture_rect(tex, r, false, modulate)
	else:
		draw_rect(r, Color("#8f9bab"))
		_text(r.get_center(), name, 11, Color.WHITE)
	return r


func _tiles(name: String, r: Rect2) -> void:
	var tex := Art.tex(name)
	if tex == null:
		draw_rect(r, Color("#d7ccc8"))
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(Art.SCALE, Art.SCALE))
	draw_texture_rect(tex, Rect2(r.position / Art.SCALE, r.size / Art.SCALE), true)
	draw_set_transform(Vector2.ZERO)


func _person(tex: Texture2D, feet: Vector2, dir: int, frame: int, seated := false) -> void:
	if tex == null:
		draw_circle(feet - Vector2(0, 18), 14, Color("#5d8bb8"))
		return
	var src := Art.person_frame(dir, frame)
	var dst := Rect2(feet - Vector2(Art.CELL.x, Art.CELL.y * 2 - 4), Art.CELL * Art.SCALE)
	if seated:
		# Sitting: everything above the knees comes down a bit, over the seat, and the shins stay where they are.
		var up := Rect2(src.position, Vector2(src.size.x, 19))
		var down := Rect2(src.position + Vector2(0, 21), Vector2(src.size.x, 5))
		draw_texture_rect_region(tex, Rect2(dst.position + Vector2(0, 42), down.size * Art.SCALE), down)
		draw_texture_rect_region(tex, Rect2(dst.position + Vector2(0, 6), up.size * Art.SCALE), up)
		return
	_shadow(feet, 13)
	draw_texture_rect_region(tex, dst, src)


## The shadow under something, so it sits on the floor instead of floating over it.
func _shadow(at: Vector2, w: float) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		var a := k * TAU / 16.0
		pts.append(at + Vector2(cos(a) * w, sin(a) * minf(w * 0.35, 9.0)))
	draw_colored_polygon(pts, Color(0.17, 0.14, 0.2, 0.28))


func _draw() -> void:
	var s: Sim = main.sim
	# The back lot, the walls, the floors.
	_tiles("backlot", Rect2(0, 64, 980, 30))
	draw_rect(Rect2(0, 64, 980, 3), Color("#3d3447"))
	var wall: Color = Looks.COLORS[shop.wall]
	draw_rect(FLOOR.grow(8), wall)
	draw_rect(Rect2(FLOOR.position.x - 8, FLOOR.position.y - 8, FLOOR.size.x + 16, 4), wall.lightened(0.2))
	_tiles(Looks.FLOORS[shop.floor], Rect2(FLOOR.position, Vector2(FLOOR.size.x, COUNTER_Y - FLOOR.position.y)))
	_tiles(Looks.TILES[shop.tile], Rect2(FLOOR.position.x, COUNTER_Y, FLOOR.size.x, FLOOR.end.y - COUNTER_Y))
	# the back door to the lot
	draw_rect(Rect2(600, 92, 64, 10), Color("#b5825a"))
	if shop.rug != "none":
		_sprite(Looks.RUGS[shop.rug], Vector2(292, 648))
	# (While you're decorating it's just the shop: no work going on.)
	var busy: bool = s != null and main.screen != "customize"
	var sug: Dictionary = s.suggested() if busy else {}
	if busy:
		_draw_truck(s)
	# Everything that stands on the floor, back to front.
	var things: Array = []  # [y, kind, data]
	for k in PLACES:
		for p in PLACES[k]:
			things.append([p[1].y, "sprite", [p[0], p[1], k]])
	things.append([COUNTER_L.end.y, "counter", null])
	for i in CHAIRS:
		things.append([CHAIR_BASE, "prop", [Looks.CHAIRS[shop.chairs], chair_at(i)]])
	for spot in shop.decor:
		things.append([Looks.SPOTS[spot].y, "prop", [Looks.item(shop.decor[spot]).art, Looks.SPOTS[spot]]])
	if busy:
		for c in s.customers:
			if vis.has(c.id):
				things.append([vis[c.id].y + FEET, "customer", c])
	things.append([player.y + FEET, "player", null])
	things.sort_custom(func(a, b): return a[0] < b[0])
	for th in things:
		match th[1]:
			"sprite":
				if th[2][0] != "door":
					var wide := Art.size_of(th[2][0]).x
					_shadow(th[2][1] + Vector2(wide / 2.0, -2), wide * 0.5)
				_sprite(th[2][0], th[2][1])
			"counter":
				_draw_counter()
			"prop":
				_draw_prop(th[2][0], th[2][1])
			"customer":
				_draw_customer(s, th[2], vis[th[2].id])
			"player":
				_draw_player(s)
	if main.screen == "customize":
		return
	# What the machines are up to, on top.
	if s == null:
		return
	for k in PLACES:
		_draw_status(s, k)
	for k in STATIONS:
		_draw_tag(s, k, sug)
	for f in floats:
		var a: float = clampf(1.8 - f.t, 0.0, 1.0)
		var p: Vector2 = f.pos - Vector2(0, f.t * 36.0)
		var sz := 22 if f.t > 0.15 else int(22 + (0.15 - f.t) * 80)
		_text(p + Vector2(1, 2), f.text, sz, Color(0, 0, 0, a * 0.5))
		_text(p, f.text, sz, Color(f.color, a))
	# The arrow: what to do next.
	if not sug.is_empty() and STATIONS.has(sug.station) and main.panel_station != sug.station:
		var r := _bounds(sug.station)
		var bob := sin(t * 5.0) * 6.0
		var tip := Vector2(r.get_center().x, r.position.y - 6 + bob)
		if sug.station == "counter":
			tip = Vector2(STATIONS.counter.stand.x, STATIONS.counter.stand.y - 50 + bob)
		var a := 0.45 + 0.3 * sin(t * 5.0)
		draw_rect(r.grow(4), Color(1.0, 0.8, 0.16, a), false, 3.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-12, -18), tip + Vector2(12, -18)]), Color("#f2cf5b"))
		draw_polyline(PackedVector2Array([tip, tip + Vector2(-12, -18), tip + Vector2(12, -18), tip]), Color("#2b2333"), 2.0)
		var label: String = sug.text
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		var box := Rect2(tip.x - w / 2, tip.y - 44, w, 24)
		box.position.x = clampf(box.position.x, 4, 976 - w)
		box.position.y = maxf(box.position.y, 70)
		draw_rect(box, Color("#2b2333"))
		draw_rect(box.grow(-2), Color("#3d3447"))
		_text(Vector2(box.position.x + 8, box.position.y + 17), label, 15, Color("#f2cf5b"), w, HORIZONTAL_ALIGNMENT_LEFT)


## The screen area a station's sprites cover (or its rect, if it has none).
func _bounds(k: String) -> Rect2:
	if k == "counter":
		return Rect2(STATIONS.counter.stand.x - 34, COUNTER_Y - 14, 68, 50)
	var r: Rect2 = STATIONS[k].rect
	if PLACES.has(k):
		var first := true
		for p in PLACES[k]:
			var size := Art.size_of(p[0])
			var sr := Rect2(p[1] - Vector2(0, size.y), size)
			r = sr if first else r.merge(sr)
			first = false
	return r


## Furniture, by the middle of its base, with its shadow.
func _draw_prop(art: String, base: Vector2) -> void:
	var size := Art.size_of(art)
	_shadow(base + Vector2(0, -2), size.x * 0.46)
	_sprite(art, base - Vector2(size.x / 2.0, 0))
	var at := base - Vector2(size.x / 2.0, size.y)
	match art:
		"decor_fish":  # a fish, there and back
			var lap := fmod(t * 0.25, 2.0)
			var x := roundf((lap if lap < 1.0 else 2.0 - lap) * 17.0) * 2.0
			draw_rect(Rect2(at + Vector2(10 + x, 18), Vector2(8, 4)), Color("#e07a35"))
			draw_rect(Rect2(at + Vector2(8 + x if lap < 1.0 else 18 + x, 16), Vector2(2, 8)), Color("#e07a35"))
		"decor_cat":  # a tail, and a slow blink
			var up := 2.0 if fmod(t, 2.4) < 1.2 else 0.0
			draw_rect(Rect2(at + Vector2(40, 10 - up), Vector2(4, 8)), Color("#e07a35"))
			if fmod(t, 5.0) < 0.6:
				draw_rect(Rect2(at + Vector2(10, 14), Vector2(8, 2)), Color("#e07a35"))


func _draw_counter() -> void:
	var tex := Art.tex(Looks.COUNTERS[shop.counter])
	for seg in [COUNTER_L, COUNTER_R]:
		var r: Rect2 = seg
		if tex != null:
			_tiles(Looks.COUNTERS[shop.counter], Rect2(r.position.x, r.end.y - 48, r.size.x, 48))
		else:
			draw_rect(r, Color("#8d6e63"))
	_sprite("register", Vector2(STATIONS.counter.stand.x - 32, COUNTER_Y + 18))


func _draw_tag(s: Sim, k: String, sug: Dictionary) -> void:
	if k == "door" and not s.closed:
		return
	if near_station() == k:
		return  # (you're standing there: the tag would be on top of you)
	var r := _bounds(k)
	var label: String = Sim.STATION_LABEL.get(k, "Door")
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 10
	var at := Vector2(r.get_center().x - w / 2, r.end.y + 2)
	if k == "counter":
		at = Vector2(STATIONS.counter.stand.x - w / 2, COUNTER_Y + 22)
	if k == "shelf":
		at = Vector2(r.position.x - w - 2, r.position.y + 4)
	var lit: bool = sug.get("station", "") == k
	draw_rect(Rect2(at, Vector2(w, 15)), Color(0.17, 0.14, 0.2, 0.8 if lit else 0.5))
	_text(Vector2(at.x + 5, at.y + 11), label, 11, Color("#f2cf5b") if lit else Color(0.95, 0.94, 0.9, 0.75), w, HORIZONTAL_ALIGNMENT_LEFT)


func _light(at: Vector2, on: bool, color: Color) -> void:
	draw_rect(Rect2(at, Vector2(4, 4)), color if on else Color("#3d3447"))


func _bubble(at: Vector2, text: String, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 12
	var r := Rect2(at.x - w / 2, at.y - 20 + sin(t * 4.0) * 2.0, w, 18)
	draw_rect(r, Color("#2b2333"))
	draw_rect(r.grow(-2), color)
	_text(Vector2(r.position.x + 6, r.position.y + 13), text, 12, Color("#2b2333"), w, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_status(s: Sim, k: String) -> void:
	var blink := fmod(t, 0.8) < 0.4
	match k:
		"printer":
			var p := s.printer
			var base := Vector2(30, 202 - 92)
			var bad: bool = p.status == "jammed" or p.status == "tray_empty"
			_light(base + Vector2(100, 10), bad and blink or p.status == "printing", Color("#c9474f") if bad else Color("#a3d07a"))
			if p.status == "jammed":
				_bubble(base + Vector2(58, -4), "JAM!", Color("#ef8a7d"))
			elif p.status == "tray_empty":
				_bubble(base + Vector2(58, -4), "No paper", Color("#f2cf5b"))
			if p.status == "printing" and p.warmup_left <= 0:
				for n in 3:
					var ph := fmod(t * 1.8 + n / 3.0, 1.0)
					draw_rect(Rect2(base.x - 2 - ph * 18, base.y + 26 + ph * 6, 14, 6), Color(0.97, 0.96, 0.93, 1.0 - ph))
			var out := _printed(s, ["printer", "cards"])
			if out > 0:
				_bubble(Vector2(115, 110 - 22), "%d ready" % out, Color("#a3d07a"))
			var cm: Dictionary = s.machines.cards
			_light(Vector2(146 + 40, 202 - 60 + 4), cm.current != -1 and blink, Color("#b18bd6"))
		"finishing":
			var wm: Dictionary = s.machines.wide
			if wm.current != -1 and wm.total > 0:
				var grown: float = (1.0 - wm.left / wm.total) * 22.0
				draw_rect(Rect2(420, 202 - 84 + 50, 52, grown), Color("#f7f5ee"))
				draw_rect(Rect2(420, 202 - 84 + 50, 52, grown), Color("#2b2333"), false, 1.0)
			if _printed(s, ["wide"]) > 0:
				_bubble(Vector2(446, 112), "Ready", Color("#a3d07a"))
			if s.task != null and s.task.station == "finishing":
				_sparkle(Vector2(330, 150))
		"shipping":
			var binned := 0
			for p in s.packages:
				if p.status == "binned":
					binned += 1
			for n in mini(binned, 4):
				draw_texture_rect(Art.tex("box"), Rect2(680 + (n % 2) * 16, 156 + (n / 2) * 12, 24, 22), false) if Art.tex("box") else null
		"shelf":
			_draw_shelf(s)
		"computer":
			var unread := 0
			for m in s.messages:
				if not m.read:
					unread += 1
			if unread > 0:
				draw_circle(Vector2(548, 302), 9, Color("#2b2333"))
				draw_circle(Vector2(548, 302), 7, Color("#c9474f"))
				_text(Vector2(548, 307), str(unread), 11, Color.WHITE)
			_light(Vector2(468 + 100, 374 - 76 + 32), s.card_reader != "ok" and blink, Color("#c9474f"))
			_light(Vector2(468 + 10, 374 - 76 + 30), not s.wifi.down or blink, Color("#a3d07a") if not s.wifi.down else Color("#c9474f"))
		"self_serve":
			if s.copier.status == "broken":
				if s.copier.sign:
					_sprite("sign", Vector2(870, 640))
				else:
					_light(Vector2(838 + 86, 654 - 80 + 8), blink, Color("#c9474f"))
					if blink:
						_bubble(Vector2(896, 572), "Broken", Color("#ef8a7d"))
		"shredder":
			var waiting := 0
			for p in s.packages:
				if p.kind == "shred" and p.status == "paid":
					waiting += 1
			if waiting > 0:
				_bubble(Vector2(266, 306), "%d to shred" % waiting, Color("#f2cf5b"))
			if s.task != null and s.task.type == "shred":
				for n in 6:
					draw_rect(Rect2(232 + n * 12, 372 + fmod(t * 60.0 + n * 7.0, 14.0), 3, 7), Color("#f7f5ee"))
		"press":
			if s.task != null and s.task.type == "press":
				for n in 4:
					draw_circle(Vector2(76 + n * 18, 300 - fmod(t * 40.0 + n * 9.0, 28.0)), 5, Color(1, 1, 1, 0.45))


func _sparkle(at: Vector2) -> void:
	for n in 3:
		var ph := fmod(t * 2.0 + n * 0.33, 1.0)
		var p := at + Vector2(sin(n * 2.1) * 30, -ph * 30)
		draw_rect(Rect2(p, Vector2(4, 4)), Color(1, 0.95, 0.6, 1.0 - ph))


func _draw_shelf(s: Sim) -> void:
	var items: Array = []
	for j in s.jobs:
		if j.status == "bagged":
			items.append(["bag", j.id])
	for p in s.packages:
		if p.kind == "held" and (p.status == "held" or p.status == "found"):
			items.append(["box", p.id])
	for i in mini(items.size(), 18):
		var shelf_i := i / 3
		var x := 888 + (i % 3) * 22
		var y := 128 + (18 + 19 * shelf_i) * 2 + 2
		var it: Array = items[i]
		_sprite(it[0], Vector2(x, y))
		_text(Vector2(x + 10, y + 11), "#%d" % it[1], 9, Color("#f2efe6"))


func _printed(s: Sim, which: Array) -> int:
	var n := 0
	for j in s.jobs:
		if j.status == "printed" and j.machine in which:
			n += 1
	return n


func _draw_truck(_s: Sim) -> void:
	if truck_x > 990 or truck_x < -200:
		return
	_sprite("truck", Vector2(truck_x, 96))


const STAGE_COLOR := {"fine": Color("#a3d07a"), "annoyed": Color("#f2cf5b"), "angry": Color("#c9474f"), "gone": Color("#c9474f")}


func _draw_customer(s: Sim, c: Dictionary, p0: Vector2) -> void:
	var p := p0
	if c.stage == "angry":
		p.x += sin(t * 30.0) * 1.5
	var walking: bool = cmoving.get(c.id, false)
	var frame := (1 + int(t * 8.0 + c.id) % 2) if walking else 0
	var dir: int = cdir.get(c.id, 1)
	_person(Art.tex(Art.customer_sheet(c.id)), p + Vector2(0, FEET), dir, frame, c.state == "waiting" and not walking and p0.y > 660)
	# how they're doing, over their head
	if c.state in ["line", "talking", "waiting"]:
		var col: Color = STAGE_COLOR.get(c.stage, Color.WHITE)
		draw_rect(Rect2(p.x - 3, p.y - 46, 6, 6), Color("#2b2333"))
		draw_rect(Rect2(p.x - 2, p.y - 45, 4, 4), col)
	var tag: String = c.name
	if c.job_id != -1:
		tag += " #%d" % c.job_id
	if c.state == "line" and not walking:
		_name_tag(p + Vector2(17, -6), tag, false)
	elif c.state == "talking":
		_name_tag(p + Vector2(0, 27), tag, true)
	elif c.job_id != -1 and not walking:
		_name_tag(p + Vector2(0, 27), "#%d" % c.job_id, true)
	if c.said != null and c.said_at != null and s.time - c.said_at < 6 and c.state != "gone":
		var w := minf(260.0, font.get_string_size(c.said, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14)
		var box := Rect2(p.x - w / 2, p.y - 74, w, 22)
		box.position.x = clampf(box.position.x, 14, 966 - w)
		draw_rect(box, Color("#2b2333"))
		draw_rect(box.grow(-2), Color("#f2efe6"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - 5, box.end.y), Vector2(p.x + 5, box.end.y), Vector2(p.x, box.end.y + 6)]), Color("#2b2333"))
		_text(Vector2(box.position.x + 7, box.position.y + 16), c.said, 13, Color("#2b2333"), w - 10, HORIZONTAL_ALIGNMENT_LEFT)


## A name on a little card, so it reads over any floor.
func _name_tag(at: Vector2, text: String, centered: bool) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
	var left := at.x - (wide / 2.0 if centered else 0.0)
	draw_rect(Rect2(left - 3, at.y - 11, wide + 6, 15), Color(0.95, 0.94, 0.9, 0.85))
	draw_string(font, Vector2(left, at.y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("#2b2333"))


func _draw_player(s: Sim) -> void:
	var frame := (1 + int(t * 8.0) % 2) if moving > 0.5 else 0
	var p := player
	if s != null and s.task != null:
		p.y -= absf(sin(t * 14.0)) * 2.0  # busy hands
	_person(player_sheet, p + Vector2(0, FEET), player_dir, frame)
	if s != null and s.task != null and s.task.duration > 0:
		var f := clampf(s.task.elapsed / s.task.duration, 0, 1)
		draw_rect(Rect2(player.x - 24, player.y - 52, 48, 8), Color("#2b2333"))
		draw_rect(Rect2(player.x - 22, player.y - 50, 44 * f, 4), Color("#f2cf5b"))
