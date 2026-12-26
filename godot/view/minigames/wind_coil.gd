class_name WindCoil
extends MiniGame
## Bind a booklet: turn the crank round and round, and the coil winds itself through the holes. Round and round at an
## easy pace; whip it and it kinks.
## params: books

const HUB := Vector2(470, 160)
const REACH := 74.0
const HOLES := 14

var books := 1
var done := 0
var wound := 0.0  # 0..1 along this booklet
var angle := 0.0
var speed := 0.0  # turns a second, smoothed
var kinks := 0
var kink_cool := 0.0
var gripping := false
var way := 0.0  # which way they started turning: either is fine, but not both
var swap_t := -1.0
var clicks := 0


func setup() -> void:
	books = params.get("books", 1)
	_say()


func _say() -> void:
	prompt = "Turn the crank in circles to wind the coil on" + (" (booklet %d of %d)" % [done + 1, books] if books > 1 else "")


func on_press(p: Vector2) -> void:
	gripping = p.distance_to(HUB) < REACH + 60.0
	if gripping:
		angle = (p - HUB).angle()


func on_release(_p: Vector2) -> void:
	gripping = false


func on_drag(p: Vector2, _rel: Vector2) -> void:
	if not gripping or swap_t >= 0.0 or p.distance_to(HUB) < 12.0:
		return
	var now := (p - HUB).angle()
	var by := angle_difference(angle, now)
	angle = now
	if way == 0.0 and absf(by) > 0.02:
		way = signf(by)
	turn(by * way)


## Moves the crank by an angle (a turn is TAU).
func turn(by: float) -> void:
	if by <= 0.0 or is_over() or swap_t >= 0.0:
		return
	speed += by / TAU * 5.0  # (tick() lets it die away: this settles at turns a second)
	wound += by / TAU / Cfg.MINIGAMES.coil.turns
	if int(wound * HOLES) > clicks:
		clicks = int(wound * HOLES)
		Sfx.play("click", 1.0 + wound * 0.5)
	if speed > Cfg.MINIGAMES.coil.too_fast and kink_cool <= 0.0:
		kinks += 1
		kink_cool = 0.8
		shake = 0.6
		pop(Vector2(200, 90), "Kink! Easy does it", Color("#ef8a7d"))
		Sfx.play("bad")
	if wound >= 1.0:
		done += 1
		swap_t = 0.0
		wound = 1.0
		pop(Vector2(200, 80), "Bound!", Color("#f2cf5b"))


func tick(dt: float) -> void:
	speed *= exp(-5.0 * dt)
	kink_cool -= dt
	if swap_t >= 0.0:
		swap_t += dt
		if swap_t > 0.45:
			if done >= books:
				complete(maxf(0.35, 1.0 - kinks * 0.18))
				return
			swap_t = -1.0
			wound = 0.0
			clicks = 0
			_say()


func paint() -> void:
	# The booklet, its holes down the left, and the coil as far as it's got.
	var slide := 0.0 if swap_t < 0.0 else swap_t * 60.0
	var book := Rect2(110 - slide, 46, 210, 214)
	for k in range(3, 0, -1):
		draw_rect(Rect2(book.position + Vector2(k * 3, k * 3), book.size), Color("#c8c6d0") if k % 2 else Color("#f7f5ee"))
	shadow_rect(book, Color("#4174b8"))
	draw_rect(Rect2(book.position + Vector2(50, 50), Vector2(120, 34)), Color("#f7f5ee"))
	draw_rect(Rect2(book.position + Vector2(62, 62), Vector2(96, 8)), Color("#2e4a7a"))
	for i in HOLES:
		var y := book.position.y + 12 + i * (book.size.y - 24) / (HOLES - 1)
		draw_circle(Vector2(book.position.x + 16, y), 4, Color("#2b2333"))
		if float(i) / HOLES < wound:
			var bent := 5.0 if kinks > 0 and i % 5 == 2 else 0.0
			draw_arc(Vector2(book.position.x + 2, y + bent), 15, -PI * 0.2, PI * 1.2, 10, Color("#2b2333"), 7.0)
			draw_arc(Vector2(book.position.x + 2, y + bent), 15, -PI * 0.2, PI * 1.2, 10, Color("#e07a35"), 3.0)
	# The crank.
	draw_circle(HUB + Vector2(3, 5), REACH + 12, Color(0, 0, 0, 0.25))
	draw_circle(HUB, REACH + 12, Color("#6e6a7c"))
	draw_circle(HUB, REACH + 4, Color("#5a4e66"))
	var hand := HUB + Vector2.from_angle(angle) * REACH * 0.8
	draw_line(HUB, hand, Color("#2b2333"), 20.0)
	draw_line(HUB, hand, Color("#c8c6d0"), 12.0)
	draw_circle(HUB, 13, Color("#2b2333"))
	draw_circle(HUB, 9, Color("#9a97a8"))
	draw_circle(hand, 20, Color("#2b2333"))
	draw_circle(hand, 16, Color("#c9474f") if gripping else Color("#e07a35"))
	if not gripping and swap_t < 0.0:
		draw_arc(hand, 26 + sin(t * 6.0) * 3.0, 0, TAU, 20, Color("#f2cf5b"), 3.0)
	# How fast: stay out of the red.
	var f := clampf(speed / Cfg.MINIGAMES.coil.too_fast, 0.0, 1.0)
	draw_rect(Rect2(388, 262, 164, 12), Color("#2b2333"))
	draw_rect(Rect2(390, 264, 160 * f, 8), Color("#c9474f") if f > 0.8 else Color("#a3d07a"))
