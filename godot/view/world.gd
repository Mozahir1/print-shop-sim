class_name World
extends Node2D
## The top-down shop: floor, stations, furniture, customers, and you, in sprites drawn back to front. Walking uses a
## grid path, so click or tap to move works, and customers go around things too. Anything standing on the floor is
## solid: add new furniture through _solids(), not just to the drawing.

signal arrived(station: String)

## Everything here is in shop units (a sprite is 2 units an art pixel) and drawn ZOOM times bigger, under the top bar.
## So one art pixel is 3 screen pixels. The whole shop is always in view: once you've expanded it (wing), the view
## steps back to zoom 1, and there's a back room on the right, the lot behind and the street out front.
const ZOOM := 1.5
const WING := Rect2(661, 26, 311, 404)  # the back room's floor
const DOORWAY := Rect2(645, 112, 16, 36)  # from the shop into it
const LOT := 80.0  # how much of the lot shows behind the shop, stepped back
const TOP := 64.0
const CELL := 10
const SIZE := Vector2(653, 437)
const FLOOR := Rect2(8, 26, 637, 404)
const COUNTER_Y := 254.0
const COUNTER_L := Rect2(8, 254, 496, 36)
const COUNTER_R := Rect2(566, 254, 79, 36)
const PLAYER_R := 12.0
const SPEED := 210.0

const STATIONS := {
	"printer": {"rect": Rect2(12, 46, 112, 66), "stand": Vector2(68, 136)},
	"finishing": {"rect": Rect2(198, 46, 156, 66), "stand": Vector2(276, 136)},
	"shipping": {"rect": Rect2(446, 46, 190, 66), "stand": Vector2(526, 136)},
	"shelf": {"rect": Rect2(564, 148, 80, 98), "stand": Vector2(538, 206)},
	"computer": {"rect": Rect2(374, 164, 120, 46), "stand": Vector2(434, 230)},
	"counter": {"rect": Rect2(290, 250, 60, 42), "stand": Vector2(320, 232)},
	"self_serve": {"rect": Rect2(12, 322, 112, 60), "stand": Vector2(148, 356)},
	"press": {"rect": Rect2(14, 162, 140, 48), "stand": Vector2(84, 142)},
	"shredder": {"rect": Rect2(170, 162, 88, 48), "stand": Vector2(214, 142)},
	"photo": {"rect": Rect2(562, 306, 80, 38), "stand": Vector2(506, 356)},
	"door": {"rect": Rect2(268, 428, 104, 10), "stand": Vector2(320, 410)},
}
## Things you have to buy first (Cfg.MACHINE_SHOP): the station it makes, or the station it stands beside.
const MACHINE_AT := {
	"heat_press": {"station": "press"}, "shredder": {"station": "shredder"}, "camera": {"station": "photo"},
	"card_machine": {"beside": "printer", "rect": Rect2(128, 50, 54, 62)},
	"wide_printer": {"beside": "finishing", "rect": Rect2(360, 50, 72, 62)},
	"sticker_cutter": {"on": "finishing"}, "coil_binder": {"on": "finishing"},  # (on the table: nothing to walk into)
}
## More of what you have (Cfg.SPACE): the station it adds a spot to and where you stand for it. Small ones sit on
## something that's already there (art, at, y: what to draw, where, and how far forward); big ones have a rect.
const EXTRAS := {
	"register_2": {"station": "counter", "stand": Vector2(246, 232)},
	"register_3": {"station": "counter", "stand": Vector2(172, 232)},
	"register_4": {"station": "counter", "stand": Vector2(98, 232)},
	"computer_2": {"station": "computer", "stand": Vector2(480, 230), "art": "laptop", "at": Vector2(456, 186), "y": 214.5},
	"tools_2": {"station": "finishing", "stand": Vector2(324, 136), "art": "tools_2", "at": Vector2(248, 94), "y": 114.5},
	"printer_2": {"station": "printer", "stand": Vector2(44, 232), "art": "small_printer", "at": Vector2(16, 268), "y": 290.5},
	"printer_3": {"station": "printer", "stand": Vector2(724, 136), "rect": Rect2(670, 46, 112, 66), "art": "printer", "at": Vector2(668, 114)},
	"cards_2": {"station": "printer", "rect": Rect2(792, 50, 54, 62), "art": "card_machine", "at": Vector2(790, 114)},
	"wide_2": {"station": "finishing", "rect": Rect2(880, 50, 72, 62), "art": "wide_printer", "at": Vector2(878, 114)},
	"table_2": {"station": "finishing", "stand": Vector2(786, 226), "rect": Rect2(708, 154, 156, 48), "art": "finish_table", "at": Vector2(706, 204)},
	"shredder_2": {"station": "shredder", "stand": Vector2(922, 226), "rect": Rect2(880, 154, 88, 48), "art": "shredder", "at": Vector2(878, 204)},
	"computer_3": {"station": "computer", "stand": Vector2(762, 412), "rect": Rect2(702, 342, 120, 48), "art": "desk", "at": Vector2(700, 392)},
	"press_2": {"station": "press", "stand": Vector2(898, 412), "rect": Rect2(830, 342, 138, 48), "art": "heat_press", "at": Vector2(826, 392)},
}
const TALK_SPOT := Vector2(320, 316)
const PHOTO_SPOT := Vector2(600, 362)
const DOOR := Vector2(320, 470)
const INSIDE := Vector2(320, 414)  # just inside the door: where a customer's path starts and ends
const FEET := 12.0  # how far below a person's position their feet are
const CHAIRS := 3
const CHAIR_BASE := 426.0  # where the waiting chairs stand
const CAMERA_AT := Vector2(540, 382)

var main: Node
var astar := AStarGrid2D.new()
var player := Vector2(320, 232)
var path: PackedVector2Array = []
var path_goal := ""
var vis := {}  # customer id -> Vector2
var t := 0.0
var font: Font
var floats: Array = []  # {pos, text, color, t}: words that rise and fade (tips, "Sloppy")
var truck_x := 760.0
var last_player := Vector2.ZERO
var moving := 0.0
var player_dir := 1  # 0 down, 1 up, 2 left, 3 right
var cdir := {}  # customer id -> facing
var cmoving := {}  # customer id -> walking right now
var cpath := {}  # customer id -> {goal, pts}: the way there
var shop := Looks.default_shop()  # how the shop looks
var player_sheet: Texture2D = null  # how you look
var machines: Variant = null  # the machines standing in the shop, or null for all of them
var svis := {}  # employee id -> Vector2
var splace := {}  # employee id -> {key, at, face, busy}: where they're standing or headed
var extras: Array = []  # the second ones you have (EXTRAS)
var wing := false  # is the back room open?
var zoom := ZOOM
var sdir := {}
var smoving := {}
var ssheet := {}
var rsheet := {}  # regulars always look the same
var bits: Array = []  # {pos, v, color, t}: confetti and coins
var hover := {}  # what the mouse is over (hit_boxes)
var hand_shown := false


func _ready() -> void:
	font = ThemeDB.fallback_font
	position = Vector2(0, TOP)
	scale = Vector2(ZOOM, ZOOM)
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	astar.region = Rect2i(0, 0, ceili(width() / CELL), ceili(SIZE.y / CELL))
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = Vector2(CELL, CELL) / 2.0
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	dress(null)


## Puts on a game's look: yours, and the shop's. Call it again whenever either changes.
func dress(game: Game, trying: Dictionary = {}) -> void:
	shop = Looks.fill_shop(game.shop if game != null else {})
	for k in trying:  # (something you're looking at but haven't bought)
		if k == "decor":
			shop.decor.merge(trying.decor, true)
		else:
			shop[k] = trying[k]
	var look := Looks.fill_look(game.look if game != null else {})
	player_sheet = PersonArt.texture(look)
	machines = game.machines if game != null else null
	extras = EXTRAS.keys().filter(func(id): return id == "register_2" or (game != null and id in game.owned))  # (two registers come with the shop)
	wing = game != null and "wing" in game.owned
	zoom = 1.0 if wing else ZOOM
	scale = Vector2(zoom, zoom)
	position = Vector2(0, TOP + (LOT if wing else 0.0))
	splace.clear()
	ssheet.clear()
	for m in Cfg.STAFF:  # (your people wear the shop's colors too)
		var worn: Dictionary = m.look.duplicate()
		worn.merge({"shirt": look.shirt, "pants": "dark", "apron": look.apron})
		ssheet[m.id] = PersonArt.texture(worn)
	if rsheet.is_empty():
		for r in Lines.data("regulars").people:
			rsheet[r.id] = PersonArt.texture(Looks.fill_look(r.look))
	_build_grid()


## How wide the place is, in shop units.
func width() -> float:
	return 980.0 if wing else SIZE.x


## A chair, by number: the middle of its base.
static func chair_at(i: int) -> Vector2:
	return Vector2(540 + 40 * i, CHAIR_BASE)


func has_machine(id: String) -> bool:
	return machines == null or id in machines


## Is this station in the shop? (Some need their machine bought first.)
func has_station(k: String) -> bool:
	for id in MACHINE_AT:
		if MACHINE_AT[id].get("station", "") == k:
			return has_machine(id)
	return true


## What each station covers, as [station, rect]: some have a second machine beside them.
func _rects() -> Array:
	var out := []
	for k in STATIONS:
		if has_station(k):
			out.append([k, STATIONS[k].rect])
	for id in MACHINE_AT:
		if MACHINE_AT[id].has("beside") and has_machine(id):
			out.append([MACHINE_AT[id].beside, MACHINE_AT[id].rect])
	for id in extras:
		if EXTRAS[id].has("rect"):
			out.append([EXTRAS[id].station, EXTRAS[id].rect])
	return out


## Everywhere you can stand to work at a station: [{at, face, id}]. The first is the one you started with. Registers
## are in the sim's order (a customer's reg).
func spots(k: String) -> Array:
	var out := [{"at": STATIONS[k].stand, "face": STATION_FACE.get(k, 0), "id": ""}]
	for id in extras:
		if EXTRAS[id].station == k and EXTRAS[id].has("stand"):
			out.append({"at": EXTRAS[id].stand, "face": 0 if k == "counter" else (0 if id == "printer_2" else 1), "id": id})
	return out


## The spot you'd use at a station: your customer's register, or the nearest one nobody's working at.
func spot_for(k: String, near := player) -> Dictionary:
	var all := spots(k)
	if k == "counter" and main.sim != null:
		var c: Variant = main.sim.talking()
		var reg: int = c.get("reg", -1) if c != null else -1
		if reg == -1:
			reg = main.sim.free_register()
		return all[clampi(reg, 0, all.size() - 1)]
	var best: Dictionary = {}
	for sp in all:
		var taken: bool = splace.values().any(func(p): return p.busy and p.at.distance_to(sp.at) < 16.0)
		if not taken and (best.is_empty() or near.distance_to(sp.at) < near.distance_to(best.at)):
			best = sp
	return best if not best.is_empty() else all[0]


## Small things that stand on the floor: [middle of the base, how wide it is there]. Nobody walks through these.
func _solids() -> Array:
	var out := [[CAMERA_AT, 28.0]] if has_machine("camera") else []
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
	var region := Rect2i(0, 0, ceili(width() / CELL), ceili(SIZE.y / CELL))
	if astar.region != region:
		astar.region = region
		astar.update()
	var blocks: Array = [COUNTER_L.grow(PLAYER_R), COUNTER_R.grow(PLAYER_R)]
	for r in _rects():
		if r[0] != "counter" and r[0] != "door":
			blocks.append(r[1].grow(PLAYER_R))
	for thing in _solids():
		blocks.append(_keep_out(thing[0], thing[1]))
	var inner := FLOOR.grow(-PLAYER_R)
	if wing:
		inner.end.x = WING.end.x - PLAYER_R
		blocks.append(Rect2(DOORWAY.position.x, 0, DOORWAY.size.x, DOORWAY.position.y).grow(PLAYER_R))
		blocks.append(Rect2(DOORWAY.position.x, DOORWAY.end.y, DOORWAY.size.x, SIZE.y).grow(PLAYER_R))
	for x in astar.region.size.x:
		for y in astar.region.size.y:
			var p := Vector2(x * CELL + CELL / 2.0, y * CELL + CELL / 2.0)
			var solid := not inner.has_point(p)
			for r in blocks:
				if r.has_point(p):
					solid = true
			astar.set_point_solid(Vector2i(x, y), solid)
	cpath.clear()


func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floor(p.x / CELL), floor(p.y / CELL))


func solid_at(p: Vector2) -> bool:
	var c := _cell(p)
	if not astar.is_in_boundsv(c):
		return true
	return astar.is_point_solid(c)


## Everything you can click, front to back: {station, rect, y, near}. A thing's box is all you see of it, from the top
## of its sprite to the name on the floor in front. near: the spot it's worked from. A new station needs nothing here.
func hit_boxes() -> Array:
	var out := []
	var tag := _tall(12)
	for k in PLACES:
		if not has_station(k):
			continue
		var main_box: Rect2 = STATIONS[k].rect
		for p in _sprites_at(k):
			var r := Rect2(p[1] - Vector2(0, Art.size_of(p[0]).y), Art.size_of(p[0]))
			if p[0] == PLACES[k][0][0] or p.size() > 2:  # (the station itself, and what's sitting on it)
				main_box = main_box.merge(r)
			else:
				out.append({"station": k, "rect": r, "y": r.end.y, "near": STATIONS[k].stand})
		out.append({"station": k, "rect": main_box.grow_individual(0, 0, 0, tag), "y": main_box.end.y, "near": STATIONS[k].stand})
	for id in extras:
		var e: Dictionary = EXTRAS[id]
		if not e.has("art"):
			continue
		var r := Rect2(e.at - Vector2(0, Art.size_of(e.art).y), Art.size_of(e.art))
		if e.has("rect"):
			r = r.merge(e.rect).grow_individual(0, 0, 0, tag if e.has("stand") else 0.0)
		out.append({"station": e.station, "rect": r, "y": e.get("y", e.at.y), "near": e.get("stand", r.get_center())})
	for seg in [COUNTER_L, COUNTER_R]:  # (all of the counter is the counter)
		out.append({"station": "counter", "rect": Rect2(seg.position.x, seg.end.y - 48, seg.size.x, 48), "y": seg.end.y, "near": STATIONS.counter.stand})
	for sp in spots("counter"):
		out.append({"station": "counter", "rect": Rect2(sp.at.x - 36, COUNTER_Y - 24, 72, 60), "y": COUNTER_L.end.y + 0.1, "near": sp.at})
	if main.sim != null:
		for c in main.sim.customers:  # (click the person to serve them)
			if vis.has(c.id) and c.state in ["line", "talking"]:
				var sitting: bool = c.state == "talking" and c.get("reg", -1) == -1 and has_station("photo")
				var at: Vector2 = vis[c.id]
				out.append({"station": "photo" if sitting else "counter", "rect": Rect2(at.x - 14, at.y - 44, 28, 44 + FEET), "y": at.y + FEET, "near": STATIONS["photo" if sitting else "counter"].stand})
	out.sort_custom(func(a, b): return a.y > b.y)
	return out


## What a click there is on, front-most first (then anything it only just missed), or {}.
func hit_at(p: Vector2) -> Dictionary:
	var boxes := hit_boxes()
	for near_miss in [0.0, 4.0]:
		for b in boxes:
			if b.rect.grow(near_miss).has_point(p):
				return b
	return {}


## Which station a point is on, or "".
func station_at(p: Vector2) -> String:
	return hit_at(p).get("station", "")


## What the mouse is over, if clicking would do something.
func _hovering() -> Dictionary:
	if main.screen != "play" or main.sim == null or main.panel.visible or main.overlay != null or not main.dialogue.is_empty():
		return {}
	var on := get_viewport().gui_get_hovered_control()
	if on != null and on.mouse_filter == Control.MOUSE_FILTER_STOP:
		return {}
	return hit_at(get_local_mouse_position())


## Brackets around what you'd be clicking.
func _draw_hover() -> void:
	var r: Rect2 = hover.rect.grow(2)
	var c := Color("#f2efe6")
	for corner in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		var into := Vector2(1 if corner.x == r.position.x else -1, 1 if corner.y == r.position.y else -1)
		for arm in [Vector2(10, 2), Vector2(2, 10)]:
			draw_rect(Rect2(corner, arm * into).abs(), c)


## The station you're standing at, or "".
func near_station() -> String:
	return near_spot().get("station", "")


func near_spot() -> Dictionary:
	var best := {}
	var best_d := 34.0
	for k in STATIONS:
		if not has_station(k):
			continue
		for sp in spots(k):
			var d := player.distance_to(sp.at)
			if d < best_d:
				best_d = d
				best = {"station": k, "face": sp.face}
	return best


func walk_to_station(station: String, near := player) -> void:
	walk_to(spot_for(station, near).at, station)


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


## A little burst where something went well.
func burst(p: Vector2, colors: Array, n := 14) -> void:
	for i in n:
		bits.append({"pos": p, "v": Vector2(randf_range(-70, 70), randf_range(-150, -60)), "color": colors[i % colors.size()], "t": 0.0, "life": randf_range(0.5, 0.9)})


func _process(dt: float) -> void:
	t += dt
	for f in floats:
		f.t += dt
	floats = floats.filter(func(f): return f.t < 1.8)
	for b in bits:
		b.t += dt
		b.v.y += 260.0 * dt
		b.pos += b.v * dt
	bits = bits.filter(func(b): return b.t < b.life)
	var step := player - last_player
	if step.length() > 0.5 and int(t * 3.6) != int((t - dt) * 3.6):
		Sfx.play("step")
	moving = lerpf(moving, 1.0 if step.length() > 0.5 else 0.0, minf(1.0, dt * 10.0))
	if step.length() > 0.5:
		player_dir = _dir_of(step)
	elif moving < 0.2:
		player_dir = near_spot().get("face", player_dir)
	last_player = player
	if main.sim != null:
		var off := width() + 107.0
		var want := 440.0 if main.sim.truck.status == "waiting" else (off if main.sim.truck.status == "coming" else -220.0)
		if main.sim.truck.status == "gone" and truck_x > 700:
			want = off
		truck_x = move_toward(truck_x, want, dt * 300.0)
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
	_move_staff(dt)
	hover = _hovering()
	var hand := Input.CURSOR_POINTING_HAND if not hover.is_empty() else Input.CURSOR_ARROW
	if hover.is_empty() == hand_shown:
		Input.set_default_cursor_shape(hand)
		hand_shown = not hover.is_empty()
	queue_redraw()


# ---------------------------------------------------------------------------------------------------
# customers
# ---------------------------------------------------------------------------------------------------

func _target_for(s: Sim, c: Dictionary, slots: Dictionary) -> Variant:
	match c.state:
		"talking":
			var reg: int = c.get("reg", 0)
			return PHOTO_SPOT if reg == -1 else talk_spot(reg)
		"line":
			var i: int = slots.line
			slots.line += 1
			return line_spot(i)
		"waiting":
			var i: int = slots.wait
			slots.wait += 1
			if i < CHAIRS:
				return chair_at(i) - Vector2(0, 6)
			return Vector2(520 + 40 * (i % 3), 384) if i < CHAIRS * 2 else Vector2(212 + 34 * (i % 4), 384)
		"self_serve":
			var i: int = slots.ss
			slots.ss += 1
			return Vector2(100 + 42 * (i % 2), 402)
	return null


## Where a customer stands at a register. (The fourth is by the copier, so they stand a bit closer in.)
func talk_spot(reg: int) -> Vector2:
	var sp: Dictionary = spots("counter")[mini(reg, spots("counter").size() - 1)]
	return Vector2(sp.at.x, 305.0 if sp.id == "register_4" else TALK_SPOT.y)


## Where people come from and go to: the door, or down the street once you can see it.
func outside(id: int) -> Vector2:
	if not wing:
		return DOOR
	return Vector2(-30.0 if id % 2 == 0 else width() + 30.0, 462)


## The line runs right from the register, doubles back, then goes past the door.
static func line_spot(i: int) -> Vector2:
	if i < 4:
		return Vector2(362 + 38 * i, TALK_SPOT.y)
	if i < 8:
		return Vector2(476 - 38 * (i - 4), 364)
	return Vector2(286 - 38 * ((i - 8) % 4), 364)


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
				_walk_customer(c.id, outside(c.id), (260 if from.y > FLOOR.end.y else 150) * dt)
				cmoving[c.id] = true
				cdir[c.id] = _dir_of(vis[c.id] - from) if from != vis[c.id] else 0
				if vis[c.id].distance_to(outside(c.id)) < 2:
					vis.erase(c.id)
					cpath.erase(c.id)
			continue
		if not vis.has(c.id):
			vis[c.id] = outside(c.id)
		var before: Vector2 = vis[c.id]
		_walk_customer(c.id, target, (300 if before.y > FLOOR.end.y else 165) * dt)
		var moved: Vector2 = vis[c.id] - before
		cmoving[c.id] = moved.length() > 0.3
		if moved.length() > 0.3:
			cdir[c.id] = _dir_of(moved)
		else:
			cdir[c.id] = _rest_dir(s, c)


## Takes a customer a step along their way to a spot, around whatever's in between.
func _walk_customer(id: int, target: Vector2, far: float) -> void:
	_step_along(vis, id, target, far)


func _step_along(where: Dictionary, id: Variant, target: Vector2, far: float) -> void:
	var way: Dictionary = cpath.get(id, {})
	if way.is_empty() or way.goal.distance_to(target) > 1.0:
		way = {"goal": target, "pts": _route(where[id], target)}
		cpath[id] = way
	while far > 0.0 and not way.pts.is_empty():
		var next: Vector2 = way.pts[0]
		var d: float = where[id].distance_to(next)
		where[id] = where[id].move_toward(next, far)
		far -= d
		if far >= 0.0:
			way.pts.pop_front()


## Your employees walk to whatever they're working on. Waiting for a spot, they stay put; with nothing to do, they
## stand by what they're best at.
func _move_staff(dt: float) -> void:
	var s: Sim = main.sim
	if s == null:
		return
	for m in s.staff:
		var c: Variant = null
		for x in s.customers:
			if x.state == "talking" and x.get("with", "") == m.id and x.get("reg", -1) != -1:
				c = x
		var at: String = m.task.station if m.task != null else ("counter" if c != null else m.best)
		var busy: bool = m.task != null or c != null
		var reg: int = c.reg if c != null and at == "counter" else -1
		var key := "%s/%s/%d" % [at, busy, reg]
		if not splace.has(m.id) or (splace[m.id].key != key and (busy or m.waiting == "")):
			var sp: Dictionary = spots("counter")[reg] if reg != -1 else _place_for(m.id, at if has_station(at) else "counter", busy)
			splace[m.id] = {"key": key, "at": sp.at, "face": sp.face if busy else 0, "busy": busy}
		if not svis.has(m.id):
			svis[m.id] = splace[m.id].at
		var before: Vector2 = svis[m.id]
		_step_along(svis, m.id, splace[m.id].at, (280 if wing else 210) * dt)
		var moved: Vector2 = svis[m.id] - before
		smoving[m.id] = moved.length() > 0.3
		sdir[m.id] = _dir_of(moved) if smoving[m.id] else splace[m.id].face


## Somewhere for one of your people to stand at a station that nobody's standing: the nearest one, though they'd
## rather leave you the one you use. If they're all taken, beside it. Someone with nothing to do stays off the main one.
func _place_for(id: String, k: String, busy: bool) -> Dictionary:
	var all := spots(k)
	var from: Vector2 = svis.get(id, all[0].at)
	if wing and k != "counter" and Cfg.STAFF.find_custom(func(m): return m.id == id) >= 3:
		from = WING.get_center()  # (the newer half of the crew mostly works in the back)
	var works: Array = all if busy else all.slice(1)
	works.sort_custom(func(a, b): return from.distance_to(a.at) + (60.0 if a.id == "" else 0.0) < from.distance_to(b.at) + (60.0 if b.id == "" else 0.0))
	var out: Array = works.duplicate()
	for off in [Vector2(32, 0), Vector2(-32, 0), Vector2(0, -26), Vector2(0, 26), Vector2(56, 0), Vector2(-56, 0)]:
		if not solid_at(all[0].at + off):
			out.append({"at": all[0].at + off, "face": all[0].face, "id": ""})
	for sp in out:
		var taken := player.distance_to(sp.at) < 24.0
		for other in splace:
			if other != id and splace[other].at.distance_to(sp.at) < 24.0:
				taken = true
		if not taken:
			return sp
	return out[0]


func _route(from: Vector2, to: Vector2) -> Array:
	var pts: Array = []
	var a := from
	var step := Vector2(DOOR.x, 462)
	if from.y > INSIDE.y + 4:  # (coming in)
		if absf(from.x - step.x) > 20.0:
			pts.append(step)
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
		if absf(to.x - step.x) > 20.0:
			pts.append(step)
		pts.append(to)
	return pts


static func _dir_of(v: Vector2) -> int:
	if absf(v.x) > absf(v.y):
		return 3 if v.x > 0 else 2
	return 0 if v.y > 0 else 1


## Which way someone faces while standing still.
func _rest_dir(_s: Sim, c: Dictionary) -> int:
	match c.state:
		"waiting":
			return 0
		"talking":
			if c.get("reg", 0) == -1:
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
	"printer": [["printer", Vector2(10, 114)], ["card_machine", Vector2(126, 114)]],
	"finishing": [["finish_table", Vector2(196, 114)], ["wide_printer", Vector2(358, 114)], ["sticker_cutter", Vector2(198, 68), 114.5], ["coil_binder", Vector2(282, 72), 114.5]],
	"shipping": [["ship_bench", Vector2(444, 114)]],
	"shelf": [["shelf", Vector2(562, 250)]],
	"computer": [["desk", Vector2(372, 214)]],
	"self_serve": [["copier", Vector2(10, 386)]],
	"press": [["heat_press", Vector2(12, 214)]],
	"shredder": [["shredder", Vector2(168, 214)]],
	"photo": [["backdrop", Vector2(560, 348)], ["camera", CAMERA_AT - Vector2(14, 0)]],
	"door": [["door", Vector2(268, 437)]],
}


## Words in the shop: px is their size on the screen, everything else is shop units. (Undoing the zoom keeps them sharp.)
func _text(pos: Vector2, text: String, px := 14, color := Color.WHITE, width := -1.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		p.x -= _wide(text, px) / 2.0
	draw_set_transform(p, 0.0, Vector2.ONE / zoom)
	draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, width * zoom if width > 0 else -1.0, px, color)
	draw_set_transform(Vector2.ZERO)


## How wide words come out, in shop units.
func _wide(text: String, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x / zoom


## A height that goes with words (they stay the same size on the screen when the view steps back).
func _tall(h: float) -> float:
	return h * ZOOM / zoom


## The sprites a station has right now.
func _sprites_at(k: String) -> Array:
	if not has_station(k):
		return []
	return PLACES[k].filter(func(p): return not MACHINE_AT.has(p[0]) or has_machine(p[0]))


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
	_tiles("backlot", Rect2(0, 0, width() + 1, 20))
	if wing:
		_draw_outside()
	var wall: Color = Looks.COLORS[shop.wall]
	draw_rect(FLOOR.grow(8), wall)
	draw_rect(Rect2(FLOOR.position.x - 8, FLOOR.position.y - 8, FLOOR.size.x + 16, 4), wall.lightened(0.2))
	_tiles(Looks.FLOORS[shop.floor], Rect2(FLOOR.position, Vector2(FLOOR.size.x, COUNTER_Y - FLOOR.position.y)))
	_tiles(Looks.TILES[shop.tile], Rect2(FLOOR.position.x, COUNTER_Y, FLOOR.size.x, FLOOR.end.y - COUNTER_Y))
	if wing:
		draw_rect(WING.grow_individual(16, 8, 8, 8), wall)
		draw_rect(Rect2(WING.position - Vector2(16, 8), Vector2(WING.size.x + 24, 4)), wall.lightened(0.2))
		_tiles(Looks.FLOORS[shop.floor], WING)
		_tiles(Looks.FLOORS[shop.floor], DOORWAY)
	# the back door to the lot
	draw_rect(Rect2(498, 18, 54, 8), Color("#2b2333"))
	draw_rect(Rect2(500, 18, 50, 8), Color("#8f6340"))
	draw_rect(Rect2(524, 18, 2, 8), Color("#2b2333"))
	if shop.rug != "none":
		_sprite(Looks.RUGS[shop.rug], Vector2(212, 428))
	for id in MACHINE_AT:  # (tape on the floor where a machine could go)
		if not has_machine(id) and not MACHINE_AT[id].has("on"):
			_tape(MACHINE_AT[id].rect if MACHINE_AT[id].has("rect") else STATIONS[MACHINE_AT[id].station].rect)
	# (While you're decorating it's just the shop: no work going on.)
	var busy: bool = s != null and main.screen != "customize"
	var sug: Dictionary = s.suggested() if busy else {}
	if busy:
		_draw_truck(s)
	# Everything that stands on the floor, back to front.
	var things: Array = []  # [y, kind, data]
	for id in extras:
		var e: Dictionary = EXTRAS[id]
		if e.has("art"):
			things.append([e.get("y", e.at.y), "sprite", [e.art, e.at, e.station, e.has("y")]])
		if e.has("rect") and e.has("stand") and busy:
			things.append([e.at.y + 1.0, "tag2", id])
	for k in PLACES:
		for p in _sprites_at(k):
			things.append([p[2] if p.size() > 2 else p[1].y, "sprite", [p[0], p[1], k, p.size() > 2]])
	things.append([COUNTER_L.end.y, "counter", null])
	for i in CHAIRS:
		things.append([CHAIR_BASE, "prop", [Looks.CHAIRS[shop.chairs], chair_at(i)]])
	for spot in shop.decor:
		things.append([Looks.SPOTS[spot].y, "prop", [Looks.item(shop.decor[spot]).art, Looks.SPOTS[spot]]])
	if busy:
		for c in s.customers:
			if vis.has(c.id):
				things.append([vis[c.id].y + FEET, "customer", c])
		for m in s.staff:
			if svis.has(m.id):
				things.append([svis[m.id].y + FEET, "staff", m])
	things.append([player.y + FEET, "player", null])
	# (Names lie just in front of the furniture, so people stand over them.)
	if busy:
		for k in STATIONS:
			if has_station(k):
				things.append([COUNTER_L.end.y + 1.0 if k == "counter" else _bounds(k).end.y + 1.0, "tag", k])
	things.sort_custom(func(a, b): return a[0] < b[0])
	for th in things:
		match th[1]:
			"sprite":
				if th[2][0] != "door" and not th[2][3]:
					var wide := Art.size_of(th[2][0]).x
					_shadow(th[2][1] + Vector2(wide / 2.0, -2), wide * 0.5)
				_sprite(th[2][0], th[2][1])
			"counter":
				_draw_counter()
			"prop":
				_draw_prop(th[2][0], th[2][1])
			"customer":
				_draw_customer(s, th[2], vis[th[2].id])
			"staff":
				_draw_staff(th[2])
			"tag":
				_draw_tag(s, th[2], sug)
			"tag2":
				var there: Dictionary = EXTRAS[th[2]]
				if player.distance_to(there.stand) > 30.0:
					_tag_at(Vector2(there.rect.get_center().x, there.at.y - 2), Sim.STATION_LABEL[there.station], false)
			"player":
				_draw_player(s)
	if main.screen == "customize":
		return
	# What the machines are up to, on top.
	if s == null:
		return
	for k in PLACES:
		if has_station(k):
			_draw_status(s, k)
	_draw_lanes(s)
	_draw_light(s)
	if not hover.is_empty():
		_draw_hover()
	for b in bits:
		draw_rect(Rect2(b.pos.round(), Vector2(4, 4)), Color(b.color, clampf((b.life - b.t) * 5.0, 0.0, 1.0)))
	for f in floats:
		var a: float = clampf(1.8 - f.t, 0.0, 1.0)
		var p: Vector2 = f.pos - Vector2(0, f.t * 24.0)
		var sz := 22 if f.t > 0.15 else int(22 + (0.15 - f.t) * 80)
		_text(p + Vector2(1, 2), f.text, sz, Color(0, 0, 0, a * 0.5))
		_text(p, f.text, sz, Color(f.color, a))
	# The arrow: what to do next.
	if not sug.is_empty() and STATIONS.has(sug.station) and main.panel_station != sug.station and has_station(sug.station):
		var to := spot_for(sug.station)
		var r := _bounds(sug.station)
		if sug.station == "counter":
			r = Rect2(to.at.x - 34, COUNTER_Y - 18, 68, 54)
		elif to.id != "" and EXTRAS[to.id].has("rect"):
			r = EXTRAS[to.id].rect
		var bob := sin(t * 5.0) * 4.0
		var tip := Vector2(r.get_center().x, r.position.y - 6 + bob)
		if sug.station == "counter":
			tip = Vector2(to.at.x, to.at.y - 40 + bob)
		var a := 0.45 + 0.3 * sin(t * 5.0)
		draw_rect(r.grow(3), Color(1.0, 0.8, 0.16, a), false, 2.0)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-9, -13), tip + Vector2(9, -13)]), Color("#f2cf5b"))
		draw_polyline(PackedVector2Array([tip, tip + Vector2(-9, -13), tip + Vector2(9, -13), tip]), Color("#2b2333"), 2.0)
		var label: String = sug.text
		var w := _wide(label, 16) + 12
		var box := Rect2(tip.x - w / 2, tip.y - 14 - _tall(18), w, _tall(18))
		box.position.x = clampf(box.position.x, 3, width() - 3 - w)
		box.position.y = maxf(box.position.y, 3)
		draw_rect(box, Color("#2b2333"))
		draw_rect(box.grow(-1.5), Color("#3d3447"))
		_text(Vector2(box.position.x + 6, box.position.y + _tall(13)), label, 16, Color("#f2cf5b"), w, HORIZONTAL_ALIGNMENT_LEFT)


## The light through the day: a cool morning, plain noon, gold toward closing, blue after. Grey and wet when it rains.
func _draw_light(s: Sim) -> void:
	var f := s.time / s.close_at
	var tint := Color(0.5, 0.69, 0.89, clampf(0.10 - f * 0.4, 0.0, 0.1))
	if f > 0.6:
		tint = Color(0.95, 0.55, 0.2, clampf((f - 0.6) * 0.3, 0.0, 0.12))
	if s.closed:
		tint = Color(0.18, 0.2, 0.48, clampf(0.12 + (f - 1.0) * 0.4, 0.12, 0.26))
	var wet: bool = s.special.get("id", "") == "rain"
	if wet and not s.closed:
		tint = Color(0.3, 0.36, 0.5, 0.14)
	draw_rect(Rect2(0, 0, width() + 1, SIZE.y + 1) if not wing else Rect2(0, -LOT, width() + 1, 657), tint)
	if wet:  # (out in the lot, and puddles off everyone's shoes by the door)
		for i in 40:
			var x := fmod(i * 73.0 + t * 30.0, width())
			var y := fmod(i * 37.0 + t * 90.0, 22.0)
			draw_rect(Rect2(x, y - 4, 1, 5), Color("#7fb0e3"))
		for puddle in [[Vector2(300, 416), 12.0], [Vector2(342, 408), 8.0], [Vector2(318, 392), 6.0]]:
			_shadow(puddle[0], puddle[1])


## The screen area a station's sprites cover (or its rect, if it has none).
func _bounds(k: String) -> Rect2:
	if k == "counter":
		return Rect2(STATIONS.counter.stand.x - 34, COUNTER_Y - 18, 68, 54)
	var r: Rect2 = STATIONS[k].rect
	if PLACES.has(k):
		var first := true
		for p in _sprites_at(k):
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
			draw_rect(r, Color("#8f5f3e"))
	for sp in spots("counter"):
		_sprite("register", Vector2(sp.at.x - 32, COUNTER_Y + 18))
	_sprite("packing_2", Vector2(STATIONS.counter.stand.x + 38, COUNTER_Y + 18))  # (flat boxes and the tape gun)
	if main.sim != null:  # what's being packed, at its register
		for p in main.sim.packages:
			var c: Variant = main.sim.cust(p.customer_id) if p.kind == "ship" and not p.paid else null
			if c != null and c.state == "talking" and c.get("reg", -1) >= 0 and c.reg < spots("counter").size():
				_sprite("box", Vector2(spots("counter")[c.reg].at.x - 62, COUNTER_Y + 16))


## Behind the shop and in front of it, once the view steps back far enough to see: parking, the sidewalk, the road.
func _draw_outside() -> void:
	_tiles("backlot", Rect2(0, -LOT, width() + 1, LOT))
	for i in 12:
		draw_rect(Rect2(40 + i * 80, -LOT, 3, 46), Color("#c8c6d0"))
	_sprite("car_blue", Vector2(140, -40))
	_sprite("car_yellow", Vector2(700, -40))
	draw_rect(Rect2(0, 438, width() + 1, 44), Color("#9a97a8"))
	for i in 25:
		draw_rect(Rect2(i * 40, 438, 2, 44), Color("#6e6a7c"))
	draw_rect(Rect2(0, 480, width() + 1, 6), Color("#c8c6d0"))
	draw_rect(Rect2(0, 486, width() + 1, 90), Color("#3d3447"))
	for i in 17:
		draw_rect(Rect2(10 + i * 60, 528, 30, 4), Color("#f2cf5b"))
	# (someone's always driving past)
	_sprite("car_red", Vector2(fmod(t * 120.0, 1900.0) - 200.0, 574))
	_sprite("car_blue", Vector2(fmod(t * 95.0 + 1100.0, 2600.0) - 200.0, 574))


## The lights on your extra machines, and how far along they are.
func _draw_lanes(s: Sim) -> void:
	var n := {}
	for e in Cfg.SPACE:
		if not e.has("lane") or not e.id in extras:
			continue
		n[e.lane] = n.get(e.lane, 1) + 1
		var m: Dictionary = s.machines.get("%s_%d" % [e.lane, n[e.lane]], {})
		if not m.is_empty() and m.current != -1 and m.total > 0:
			var at: Vector2 = EXTRAS[e.id].at
			var size := Art.size_of(EXTRAS[e.id].art)
			_bar(at + Vector2(size.x / 2.0, -size.y - 8), 1.0 - m.left / m.total, Color("#7fb0e3"))


## A dashed outline where something isn't yet.
func _tape(r: Rect2) -> void:
	var c := Color(0.95, 0.81, 0.36, 0.5)
	var x := r.position.x
	while x < r.end.x - 4:
		draw_rect(Rect2(x, r.position.y, 8, 2), c)
		draw_rect(Rect2(x, r.end.y - 2, 8, 2), c)
		x += 14
	var y := r.position.y
	while y < r.end.y - 4:
		draw_rect(Rect2(r.position.x, y, 2, 8), c)
		draw_rect(Rect2(r.end.x - 2, y, 2, 8), c)
		y += 14


func _draw_tag(s: Sim, k: String, sug: Dictionary) -> void:
	if k == "door" and not s.closed:
		return
	if near_station() == k:
		return  # (you're standing there: the tag would be on top of you)
	var r := _bounds(k)
	var at := Vector2(r.get_center().x, r.end.y - 2)
	if k == "counter":
		at = Vector2(STATIONS.counter.stand.x, COUNTER_Y + 21)
	elif k == "door":
		at.y = r.position.y - 6
	_tag_at(at, Sim.STATION_LABEL.get(k, "Door"), sug.get("station", "") == k)


## A station's name on the floor, by the middle of its top edge.
func _tag_at(top: Vector2, label: String, lit: bool) -> void:
	var w := _wide(label, 13) + 8
	var at := top - Vector2(w / 2, 0)
	draw_rect(Rect2(at, Vector2(w, _tall(12))), Color(0.17, 0.14, 0.2, 0.85 if lit else 0.6))
	_text(Vector2(at.x + 4, at.y + _tall(9.5)), label, 13, Color("#f2cf5b") if lit else Color(0.95, 0.94, 0.9, 0.85), w, HORIZONTAL_ALIGNMENT_LEFT)


func _light(at: Vector2, on: bool, color: Color) -> void:
	draw_rect(Rect2(at, Vector2(4, 4)), color if on else Color("#3d3447"))


func _bubble(at: Vector2, text: String, color: Color) -> void:
	var w := _wide(text, 14) + 10
	var r := Rect2(at.x - w / 2, maxf(2, at.y - _tall(15) + sin(t * 4.0) * 1.5), w, _tall(15))
	draw_rect(r, Color("#2b2333"))
	draw_rect(r.grow(-1.5), color)
	_text(Vector2(r.position.x + 5, r.position.y + _tall(11)), text, 14, Color("#2b2333"), w, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_status(s: Sim, k: String) -> void:
	var blink := fmod(t, 0.8) < 0.4
	match k:
		"printer":
			var p := s.printer
			var base := Vector2(10, 114 - 92)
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
				_bubble(Vector2(68, 24), "%d ready" % out, Color("#a3d07a"))
			var cm: Dictionary = s.machines.cards
			if has_machine("card_machine"):
				_light(Vector2(126 + 40, 114 - 60 + 4), cm.current != -1 and blink, Color("#b18bd6"))
		"finishing":
			var wm: Dictionary = s.machines.wide
			if wm.current != -1 and wm.total > 0:
				var grown: float = (1.0 - wm.left / wm.total) * 22.0
				draw_rect(Rect2(370, 114 - 84 + 50, 52, grown), Color("#f7f5ee"))
				draw_rect(Rect2(370, 114 - 84 + 50, 52, grown), Color("#2b2333"), false, 1.0)
			if _printed(s, ["wide"]) > 0:
				_bubble(Vector2(396, 30), "Ready", Color("#a3d07a"))
			if s.task != null and s.task.station == "finishing":
				_sparkle(Vector2(276, 66))
		"shipping":
			var binned := 0
			for p in s.packages:
				if p.status == "binned":
					binned += 1
			for n in mini(binned, 4):
				draw_texture_rect(Art.tex("box"), Rect2(598 + (n % 2) * 16, 68 + (n / 2) * 12, 24, 22), false) if Art.tex("box") else null
		"shelf":
			_draw_shelf(s)
		"computer":
			var unread := 0
			for m in s.messages:
				if not m.read:
					unread += 1
			if unread > 0:
				draw_circle(Vector2(452, 142), 9, Color("#2b2333"))
				draw_circle(Vector2(452, 142), 7, Color("#c9474f"))
				_text(Vector2(452, 146), str(unread), 14, Color.WHITE)
			_light(Vector2(372 + 100, 214 - 76 + 32), s.card_reader != "ok" and blink, Color("#c9474f"))
			_light(Vector2(372 + 10, 214 - 76 + 30), not s.wifi.down or blink, Color("#a3d07a") if not s.wifi.down else Color("#c9474f"))
		"self_serve":
			if s.copier.status == "broken":
				if s.copier.sign:
					_sprite("sign", Vector2(42, 372))
				else:
					_light(Vector2(10 + 86, 386 - 80 + 8), blink, Color("#c9474f"))
					if blink:
						_bubble(Vector2(68, 306), "Broken", Color("#ef8a7d"))
		"shredder":
			var waiting := 0
			for p in s.packages:
				if p.kind == "shred" and p.status == "paid":
					waiting += 1
			if waiting > 0:
				_bubble(Vector2(214, 150), "%d to shred" % waiting, Color("#f2cf5b"))
			if s.task != null and s.task.type == "shred":
				for n in 6:
					draw_rect(Rect2(180 + n * 12, 214 + fmod(t * 60.0 + n * 7.0, 14.0), 3, 7), Color("#f7f5ee"))
		"press":
			if s.task != null and s.task.type == "press":
				for n in 4:
					draw_circle(Vector2(60 + n * 18, 150 - fmod(t * 40.0 + n * 9.0, 28.0)), 5, Color(1, 1, 1, 0.45))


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
	var at := Vector2(562, 250) - Vector2(0, Art.size_of("shelf").y)
	for i in mini(items.size(), 9):
		var x := at.x + 10 + (i % 3) * 22
		var y := at.y + 36 + 38 * (i / 3)
		_sprite(items[i][0], Vector2(x, y))
		_text(Vector2(x + 11, y + 7), "#%d" % items[i][1], 11, Color("#f2efe6"))
	if items.size() > 9:
		_bubble(Vector2(604, at.y + 2), "+%d more" % (items.size() - 9), Color("#d6a77a"))


func _printed(s: Sim, which: Array) -> int:
	var n := 0
	for j in s.jobs:
		if j.status == "printed" and j.machine in which:
			n += 1
	return n


func _draw_truck(_s: Sim) -> void:
	if truck_x > width() or truck_x < -170:
		return
	_sprite("truck_top", Vector2(truck_x, 19))


const STAGE_COLOR := {"fine": Color("#a3d07a"), "annoyed": Color("#f2cf5b"), "angry": Color("#c9474f"), "gone": Color("#c9474f")}


func sheet_of(c: Dictionary) -> Texture2D:
	var who: String = c.get("regular", "")
	if rsheet.has(who):
		return rsheet[who]
	return PersonArt.of(c.look if c.get("look") is Dictionary else Looks.someone(["old", c.get("look", c.id)]))


func _draw_customer(s: Sim, c: Dictionary, p0: Vector2) -> void:
	var p := p0
	if c.stage == "angry":
		p.x += sin(t * 30.0) * 1.5
	var walking: bool = cmoving.get(c.id, false)
	var frame := (1 + int(t * 8.0 + c.id) % 2) if walking else 0
	var dir: int = cdir.get(c.id, 1)
	var who: String = c.get("regular", "")
	_person(sheet_of(c), p + Vector2(0, FEET), dir, frame, c.state == "waiting" and not walking and p0.y > CHAIR_BASE - 8)
	# how they're doing, over their head
	if c.state in ["line", "talking", "waiting"]:
		var col: Color = STAGE_COLOR.get(c.stage, Color.WHITE)
		draw_rect(Rect2(p.x - 3, p.y - 46, 6, 6), Color("#2b2333"))
		draw_rect(Rect2(p.x - 2, p.y - 45, 4, 4), col)
	var tag: String = c.name
	if (who != "" or c.get("warm", false)) and not walking and c.state != "gone":  # (someone you know, or got on with)
		draw_texture_rect(Art.icon("heart"), Rect2(p.x + 5, p.y - 49, 12, 12), false)
	if c.job_id != -1:
		tag += " #%d" % c.job_id
	if c.state == "talking":
		_name_tag(p + Vector2(0, 21), tag)
	elif c.state == "line" and not walking and (not wing or c.job_id != -1 or who != ""):  # (it gets crowded, stepped back)
		_name_tag(p + Vector2(0, 21), "#%d" % c.job_id if c.job_id != -1 else (c.name if who != "" else c.name.get_slice(" ", 0)))
	elif c.job_id != -1 and not walking:
		_name_tag(p + Vector2(0, 5 if c.state == "waiting" and p0.y > CHAIR_BASE - 8 else 21), "#%d" % c.job_id)
	if c.said != null and c.said_at != null and s.time - c.said_at < 6 and c.state != "gone":
		var w := minf(220.0, _wide(c.said, 15) + 12)
		var box := Rect2(p.x - w / 2, p.y - 51 - _tall(17), w, _tall(17))
		box.position.x = clampf(box.position.x, 10, width() - 10 - w)
		draw_rect(box, Color("#2b2333"))
		draw_rect(box.grow(-1.5), Color("#f2efe6"))
		draw_colored_polygon(PackedVector2Array([Vector2(p.x - 5, box.end.y), Vector2(p.x + 5, box.end.y), Vector2(p.x, box.end.y + 6)]), Color("#2b2333"))
		_text(Vector2(box.position.x + 6, box.position.y + _tall(12.5)), c.said, 15, Color("#2b2333"), w - 8, HORIZONTAL_ALIGNMENT_LEFT)


## A name on a little card, so it reads over any floor.
func _name_tag(at: Vector2, text: String, card := Color(0.95, 0.94, 0.9, 0.9)) -> void:
	var wide := _wide(text, 13)
	draw_rect(Rect2(at.x - wide / 2.0 - 2, at.y - 9, wide + 4, _tall(11)), card)
	_text(at + Vector2(0, _tall(9) - 9), text, 13, Color("#2b2333"))


func _bar(at: Vector2, f: float, color: Color) -> void:
	draw_rect(Rect2(at.x - 18, at.y, 36, 7), Color("#2b2333"))
	draw_rect(Rect2(at.x - 16, at.y + 2, 32 * clampf(f, 0, 1), 3), color)


func _draw_staff(m: Dictionary) -> void:
	var p: Vector2 = svis[m.id]
	var walking: bool = smoving.get(m.id, false)
	var hop := absf(sin(t * 12.0 + p.x)) * 2.0 if m.task != null and not walking else 0.0
	_person(ssheet.get(m.id), p + Vector2(0, FEET - hop), sdir.get(m.id, 0), (1 + int(t * 8.0) % 2) if walking else 0)
	_name_tag(p + Vector2(0, 21), m.name, Color(0.64, 0.82, 0.44, 0.95))
	if m.task != null and not walking:
		_bar(p - Vector2(0, 46), m.task.elapsed / m.task.duration, Color("#a3d07a"))
	elif m.waiting != "":  # (someone's in their spot)
		_bubble(p - Vector2(0, 44), ".".repeat(1 + int(t * 2.0) % 3), Color("#f2cf5b"))


func _draw_player(s: Sim) -> void:
	var frame := (1 + int(t * 8.0) % 2) if moving > 0.5 else 0
	var p := player
	if s != null and s.task != null:
		p.y -= absf(sin(t * 14.0)) * 2.0  # busy hands
	_person(player_sheet, p + Vector2(0, FEET), player_dir, frame)
	if s != null and s.task != null and s.task.duration > 0:
		_bar(player - Vector2(0, 46), s.task.elapsed / s.task.duration, Color("#f2cf5b"))
