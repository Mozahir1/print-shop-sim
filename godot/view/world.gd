class_name World
extends Node2D
## The top-down shop: floor, stations, customers, and you. Everything is drawn with shapes and text, so the game
## plays fully with no art (sprites can replace each station's rect later). Walking uses a grid path so tap/click
## to move works on mobile too.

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
	"computer": {"rect": Rect2(470, 320, 120, 50), "stand": Vector2(530, 296), "color": Color("#455a64")},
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


func _ready() -> void:
	font = ThemeDB.fallback_font
	astar.region = Rect2i(0, 0, int(SIZE.x / CELL), int(SIZE.y / CELL))
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = ORIGIN + Vector2(CELL, CELL) / 2.0
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	var blocks: Array = [COUNTER_L, COUNTER_R]
	for k in STATIONS:
		if k != "counter" and k != "door":
			blocks.append(STATIONS[k].rect)
	var inner := FLOOR.grow(-PLAYER_R)
	for x in astar.region.size.x:
		for y in astar.region.size.y:
			var p := ORIGIN + Vector2(x * CELL + CELL / 2.0, y * CELL + CELL / 2.0)
			var solid := not inner.has_point(p)
			for r in blocks:
				if r.grow(PLAYER_R).has_point(p):
					solid = true
			astar.set_point_solid(Vector2i(x, y), solid)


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
	if not astar.is_in_boundsv(to) or astar.is_point_solid(to):
		return
	if astar.is_point_solid(from):
		from = _nearest_free(from)
	path = astar.get_point_path(from, to)
	path_goal = goal
	if path.size() > 0:
		path[path.size() - 1] = p


func _nearest_free(c: Vector2i) -> Vector2i:
	for r in range(1, 6):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
	return c


func stop() -> void:
	path = PackedVector2Array()
	path_goal = ""


func move(dir: Vector2, dt: float) -> void:
	if dir == Vector2.ZERO:
		return
	stop()
	var step := dir.normalized() * SPEED * dt
	var next := player + step
	if not solid_at(next):
		player = next
	elif not solid_at(Vector2(next.x, player.y)):
		player.x = next.x
	elif not solid_at(Vector2(player.x, next.y)):
		player.y = next.y


func float_text(p: Vector2, text: String, color: Color) -> void:
	floats.append({"pos": p, "text": text, "color": color, "t": 0.0})


func _process(dt: float) -> void:
	t += dt
	for f in floats:
		f.t += dt
	floats = floats.filter(func(f): return f.t < 1.8)
	moving = lerpf(moving, 1.0 if player.distance_to(last_player) > 0.5 else 0.0, minf(1.0, dt * 10.0))
	last_player = player
	if main.sim != null:
		var want := 560.0 if main.sim.truck.status == "waiting" else (1100.0 if main.sim.truck.status == "coming" else -300.0)
		if main.sim.truck.status == "gone" and truck_x > 1000:
			want = 1100.0
		truck_x = move_toward(truck_x, want, dt * 420.0)
	if path.size() > 0:
		var left := SPEED * dt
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
			return Vector2(340 + 60 * (i / 4), 530 + 46 * (i % 4))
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
				vis[c.id] = vis[c.id].move_toward(DOOR, 200 * dt)
				if vis[c.id].distance_to(DOOR) < 2:
					vis.erase(c.id)
			continue
		if not vis.has(c.id):
			vis[c.id] = DOOR
		vis[c.id] = vis[c.id].move_toward(target, 220 * dt)


# ---------------------------------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------------------------------

func _text(pos: Vector2, text: String, size := 14, color := Color.WHITE, width := -1.0, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	var w := width
	var p := pos
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		w = 300.0
		p.x -= 150.0
	draw_string(font, p, text, align, w, size, color)


func _draw() -> void:
	var s: Sim = main.sim
	# outside, walls, floors
	draw_rect(Rect2(0, 64, 980, 36), Color("#78909c"))
	_text(Vector2(80, 88), "Back lot", 13, Color("#eceff1"))
	draw_rect(FLOOR.grow(8), Color("#37474f"))
	draw_rect(Rect2(FLOOR.position, Vector2(FLOOR.size.x, COUNTER_Y - FLOOR.position.y)), Color("#d7ccc8"))
	draw_rect(Rect2(FLOOR.position.x, COUNTER_Y, FLOOR.size.x, FLOOR.end.y - COUNTER_Y), Color("#eceff1"))
	for x in range(int(FLOOR.position.x), int(FLOOR.end.x), 40):
		draw_line(Vector2(x, COUNTER_Y), Vector2(x, FLOOR.end.y), Color(0, 0, 0, 0.04))
	draw_rect(Rect2(380, 702, 100, 16), Color("#b0bec5"))
	_text(Vector2(430, 716), "Door", 12, Color("#37474f"))
	draw_rect(Rect2(600, 92, 60, 10), Color("#bcaaa4"))
	# counter
	draw_rect(COUNTER_L, Color("#8d6e63"))
	draw_rect(COUNTER_R, Color("#8d6e63"))
	_text(Vector2(160, 434), "Counter", 13, Color("#efebe9"))
	if s == null:
		return
	var sug := s.suggested()
	for k in STATIONS:
		_draw_station(s, k, sug)
	_draw_truck(s)
	for c in s.customers:
		if vis.has(c.id):
			_draw_customer(s, c, vis[c.id])
	_draw_player(s)
	for f in floats:
		var a: float = clampf(1.8 - f.t, 0.0, 1.0)
		var p: Vector2 = f.pos - Vector2(0, f.t * 36.0)
		var sz := 22 if f.t > 0.15 else int(22 + (0.15 - f.t) * 80)
		_text(p + Vector2(1, 2), f.text, sz, Color(0, 0, 0, a * 0.5))
		_text(p, f.text, sz, Color(f.color, a))
	# the arrow: what to do next
	if not sug.is_empty() and STATIONS.has(sug.station) and main.panel_station != sug.station:
		var r: Rect2 = STATIONS[sug.station].rect
		var bob := sin(t * 5.0) * 6.0
		var tip := Vector2(r.get_center().x, r.position.y - 8 + bob)
		if sug.station == "counter":
			tip = Vector2(STATIONS.counter.stand.x, STATIONS.counter.stand.y - 26 + bob)
		draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-12, -18), tip + Vector2(12, -18)]), Color("#ffca28"))
		var label: String = sug.text
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 16
		var box := Rect2(tip.x - w / 2, tip.y - 44, w, 24)
		box.position.x = clampf(box.position.x, 4, 976 - w)
		draw_rect(box, Color(0.1, 0.1, 0.1, 0.85))
		_text(Vector2(box.position.x + 8, box.position.y + 17), label, 15, Color("#ffca28"), w, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_station(s: Sim, k: String, sug: Dictionary) -> void:
	var st: Dictionary = STATIONS[k]
	var r: Rect2 = st.rect
	var glow: bool = not sug.is_empty() and sug.station == k
	if glow:
		var a := 0.35 + 0.25 * sin(t * 5.0)
		draw_rect(r.grow(7), Color(1.0, 0.8, 0.16, a))
	if k == "door":
		return
	draw_rect(r, st.color)
	draw_rect(r, Color(0, 0, 0, 0.35), false, 2.0)
	var title: String = Sim.STATION_LABEL.get(k, k)
	var cx := r.get_center().x
	match k:
		"printer":
			_text(Vector2(r.position.x + 55, r.position.y + 20), "Printer", 14)
			_text(Vector2(r.position.x + 140, r.position.y + 20), "Cards", 12)
			draw_line(Vector2(r.position.x + 110, r.position.y + 4), Vector2(r.position.x + 110, r.end.y - 4), Color(0, 0, 0, 0.3), 2)
			var p := s.printer
			var status := ""
			var col := Color("#e8eaf6")
			match p.status:
				"jammed":
					status = "JAMMED"
					col = Color("#ff5252")
				"tray_empty":
					status = "NO PAPER"
					col = Color("#ff5252")
				"printing":
					var j: Variant = s.job(p.current)
					status = "#%d %d/%d" % [j.id, int(j.sheets_printed), j.sheets] if j != null else "printing"
				_:
					status = "idle"
			_text(Vector2(r.position.x + 55, r.position.y + 40), status, 13, col)
			var cm: Dictionary = s.machines.cards
			_text(Vector2(r.position.x + 140, r.position.y + 40), ("#%d" % cm.current) if cm.current != -1 else "idle", 12, Color("#e8eaf6"))
			if p.status == "printing" and p.warmup_left <= 0:
				for n in 3:
					var ph := fmod(t * 1.6 + n / 3.0, 1.0)
					var sx := r.position.x + 30 + ph * 50
					draw_rect(Rect2(sx, r.end.y + 2 + ph * 10, 26, 18), Color(1, 1, 1, 1.0 - ph))
			var out := _printed(s, ["printer", "cards"])
			if out > 0:
				_text(Vector2(cx, r.position.y + 62), "%d ready to collect" % out, 12, Color("#fff59d"))
		"finishing":
			_text(Vector2(r.position.x + 80, r.position.y + 20), "Finishing", 14)
			_text(Vector2(r.position.x + 195, r.position.y + 20), "Wide", 12)
			draw_line(Vector2(r.position.x + 160, r.position.y + 4), Vector2(r.position.x + 160, r.end.y - 4), Color(0, 0, 0, 0.3), 2)
			var wm: Dictionary = s.machines.wide
			_text(Vector2(r.position.x + 195, r.position.y + 40), ("#%d %dm" % [wm.current, ceili(wm.left)]) if wm.current != -1 else "idle", 12)
			if wm.current != -1 and wm.total > 0:
				var grown: float = (1.0 - wm.left / wm.total) * 26.0
				draw_rect(Rect2(r.position.x + 172, r.end.y, 46, grown), Color("#f3e5f5"))
			var wide_out := _printed(s, ["wide"])
			if wide_out > 0:
				_text(Vector2(r.position.x + 195, r.position.y + 60), "%d ready" % wide_out, 12, Color("#fff59d"))
		"shipping":
			_text(Vector2(cx, r.position.y + 20), "Shipping", 14)
			var binned := 0
			for p in s.packages:
				if p.status == "binned":
					binned += 1
			_text(Vector2(cx, r.position.y + 42), "Outbound bin: %d" % binned, 12)
		"shelf":
			_text(Vector2(cx, r.position.y + 18), "Pickup", 13)
			_text(Vector2(cx, r.position.y + 34), "shelf", 13)
			var y := r.position.y + 50
			for j in s.jobs:
				if j.status == "bagged" and y < r.end.y - 8:
					draw_rect(Rect2(r.position.x + 6, y - 12, r.size.x - 12, 16), Color("#fff8e1"))
					_text(Vector2(cx, y), "bag #%d" % j.id, 11, Color("#4e342e"))
					y += 19
			for p in s.packages:
				if p.kind == "held" and (p.status == "held" or p.status == "found") and y < r.end.y - 8:
					draw_rect(Rect2(r.position.x + 6, y - 12, r.size.x - 12, 16), Color("#d7b98e"))
					_text(Vector2(cx, y), "box #%d" % p.id, 11, Color("#3e2723"))
					y += 19
		"computer":
			_text(Vector2(cx, r.position.y + 20), "Computer", 14)
			var unread := 0
			for m in s.messages:
				if not m.read:
					unread += 1
			var line := "Inbox %d" % unread if unread > 0 else ""
			if s.card_reader != "ok":
				line = "Reader " + ("DOWN" if s.card_reader == "down" else "restarting")
			if s.wifi.down:
				line = "Wi-Fi DOWN"
			_text(Vector2(cx, r.position.y + 40), line, 12, Color("#ffab91") if line.contains("DOWN") else Color("#e0f7fa"))
		"counter":
			draw_rect(Rect2(r.position.x + 30, r.position.y + 8, 60, 28), Color("#263238"))
			_text(Vector2(cx, r.position.y + 27), "Register", 12)
		"press":
			_text(Vector2(cx, r.position.y + 22), "Heat press", 14)
			var pressing: bool = s.task != null and s.task.type == "press"
			draw_rect(Rect2(r.position.x + 20, r.position.y + (34 if pressing else 28), r.size.x - 40, 10), Color("#424242"))
			if pressing:
				for n in 3:
					draw_circle(Vector2(r.position.x + 40 + n * 30, r.position.y - fmod(t * 40.0 + n * 9.0, 24.0)), 5, Color(1, 1, 1, 0.4))
		"shredder":
			_text(Vector2(cx, r.position.y + 22), "Shredder", 13)
			var waiting := 0
			for p in s.packages:
				if p.kind == "shred" and p.status == "paid":
					waiting += 1
			if waiting > 0:
				_text(Vector2(cx, r.position.y + 42), "%d to shred" % waiting, 12, Color("#fff59d"))
			if s.task != null and s.task.type == "shred":
				for n in 6:
					draw_rect(Rect2(r.position.x + 12 + n * 12, r.end.y + fmod(t * 60.0 + n * 7.0, 18.0), 3, 8), Color.WHITE)
		"photo":
			draw_rect(r, Color("#e3f2fd"))
			_text(Vector2(cx, r.position.y + 25), "Photo", 13, Color("#0d47a1"))
			draw_rect(Rect2(r.position.x - 60, r.position.y + 50, 10, 30), Color("#424242"))
			draw_rect(Rect2(r.position.x - 68, r.position.y + 40, 26, 16), Color("#212121"))
		"self_serve":
			_text(Vector2(cx, r.position.y + 22), "Self-serve", 14)
			var label := "copier"
			var col := Color.WHITE
			if s.copier.status == "broken":
				label = "OUT OF ORDER" if s.copier.sign else "BROKEN"
				col = Color("#ffcdd2")
			_text(Vector2(cx, r.position.y + 44), label, 12, col)


func _printed(s: Sim, which: Array) -> int:
	var n := 0
	for j in s.jobs:
		if j.status == "printed" and j.machine in which:
			n += 1
	return n


func _draw_truck(_s: Sim) -> void:
	if truck_x > 990 or truck_x < -200:
		return
	var r := Rect2(truck_x, 66, 150, 32)
	draw_rect(r, Color("#eeeeee"))
	draw_rect(Rect2(r.end.x, r.position.y + 6, 30, 26), Color("#bdbdbd"))
	_text(Vector2(r.get_center().x, r.position.y + 22), "Carrier truck", 13, Color("#263238"))


const KIND_COLOR := {
	"quick_copies": Color("#42a5f5"), "large_job": Color("#1e88e5"), "poster": Color("#ab47bc"),
	"business": Color("#212121"), "business_cards": Color("#5e35b1"), "large_format": Color("#8e24aa"),
	"ship": Color("#8d6e63"), "dropoff": Color("#a1887f"), "order_pickup": Color("#43a047"),
	"package_pickup": Color("#7cb342"), "self_serve_help": Color("#fb8c00"), "complaint": Color("#e53935"),
}
const STAGE_COLOR := {"fine": Color("#66bb6a"), "annoyed": Color("#ffca28"), "angry": Color("#ef5350"), "gone": Color("#ef5350")}


func _draw_customer(s: Sim, c: Dictionary, p0: Vector2) -> void:
	var p := p0
	if c.state == "talking" or c.state == "line" or c.state == "waiting" or c.state == "self_serve":
		p.y += sin(t * 2.0 + c.id) * 1.5
	if c.stage == "angry":
		p.x += sin(t * 30.0) * 1.5
	draw_circle(p0 + Vector2(0, 3), 15, Color(0, 0, 0, 0.18))
	draw_circle(p, 15, STAGE_COLOR.get(c.stage, Color.WHITE))
	draw_circle(p, 12, KIND_COLOR.get(c.kind, Color("#78909c")))
	var tag: String = c.name
	if c.job_id != -1:
		tag += " #%d" % c.job_id
	_text(p + Vector2(0, 30), tag, 12, Color("#263238"))
	if c.said != null and c.said_at != null and s.time - c.said_at < 6 and c.state != "gone":
		var w := minf(260.0, font.get_string_size(c.said, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14)
		var box := Rect2(p.x - w / 2, p.y - 46, w, 22)
		box.position.x = clampf(box.position.x, 14, 966 - w)
		draw_rect(box, Color(1, 1, 1, 0.95))
		draw_rect(box, Color(0, 0, 0, 0.3), false, 1)
		_text(Vector2(box.position.x + 7, box.position.y + 16), c.said, 13, Color("#263238"), w - 10, HORIZONTAL_ALIGNMENT_LEFT)


func _draw_player(s: Sim) -> void:
	var bob := Vector2(0, -absf(sin(t * 12.0)) * 4.0 * moving)
	if s.task != null:
		bob = Vector2(sin(t * 18.0) * 1.5, 0)  # busy hands
	draw_circle(player + Vector2(0, 3), 14, Color(0, 0, 0, 0.2))
	draw_circle(player + bob, 14, Color("#1565c0"))
	draw_circle(player + bob, 10, Color("#64b5f6"))
	_text(player + bob + Vector2(0, -20), "You", 12, Color("#0d47a1"))
	if s.task != null and s.task.duration > 0:
		var f := clampf(s.task.elapsed / s.task.duration, 0, 1)
		draw_rect(Rect2(player.x - 24, player.y + 18, 48, 7), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(player.x - 24, player.y + 18, 48 * f, 7), Color("#ffca28"))
