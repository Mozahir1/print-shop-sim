class_name RollUp
extends MiniGame
## Roll a big print into a tube: drag the roll from right to left across it. Go too fast and it creases.
## Then slide the tube over it.

const SAFE_SPEED := 900.0  # px a second; faster than this and it creases

var print_rect := Rect2(50, 60, 500, 170)
var roll_x := 550.0
var holding := false
var creases: Array = []
var speed := 0.0
var tube_t := -1.0
var crease_cool := 0.0


func setup() -> void:
	prompt = "Drag the roll to the left to roll it up. Slowly, or it creases."
	roll_x = print_rect.end.x


func on_press(p: Vector2) -> void:
	if tube_t < 0.0 and absf(p.x - roll_x) < 50 and p.y > print_rect.position.y - 20 and p.y < print_rect.end.y + 20:
		holding = true
		Sfx.play("page")


func on_release(_p: Vector2) -> void:
	holding = false


func on_drag(p: Vector2, rel: Vector2) -> void:
	if not holding or tube_t >= 0.0:
		return
	var nx := clampf(p.x, print_rect.position.x + 20, roll_x)
	roll_x = nx
	var dt := maxf(get_process_delta_time(), 0.001)
	speed = lerpf(speed, absf(rel.x) / dt, 0.5)
	if speed > SAFE_SPEED and crease_cool <= 0.0:
		creases.append(roll_x)
		Sfx.play("bad")
		crease_cool = 0.35
		shake = 0.6
		pop(Vector2(roll_x, print_rect.position.y - 6), "Crease!", Color("#ef8a7d"))
	if roll_x <= print_rect.position.x + 21:
		holding = false
		Sfx.play("thunk")
		tube_t = 0.0
		prompt = ""


func tick(dt: float) -> void:
	crease_cool -= dt
	speed = lerpf(speed, 0.0, minf(1.0, dt * 4.0))
	if tube_t >= 0.0:
		tube_t += dt
		if tube_t > 0.7:
			complete(maxf(0.1, 1.0 - creases.size() * 0.3))


func paint() -> void:
	# The flat part still to roll.
	var flat := Rect2(print_rect.position.x, print_rect.position.y, roll_x - print_rect.position.x, print_rect.size.y)
	draw_rect(print_rect, Color(1, 1, 1, 0.12), false, 1.5)
	if flat.size.x > 0:
		shadow_rect(flat, Color("#f7f5ee"))
		draw_rect(flat.grow(-24), Color("#2f9488"))
		for c in creases:
			if c < roll_x:
				draw_line(Vector2(c, print_rect.position.y), Vector2(c + 6, print_rect.end.y), Color(0, 0, 0, 0.4), 2.0)
	# The roll.
	var rolled := print_rect.end.x - roll_x
	var radius := 10.0 + sqrt(rolled) * 1.1
	var roll := Rect2(roll_x - radius, print_rect.position.y - 6, radius * 2, print_rect.size.y + 12)
	shadow_rect(roll, Color("#c8c6d0"))
	for k in 3:
		var x := roll.position.x + roll.size.x * (0.3 + 0.2 * k)
		draw_line(Vector2(x, roll.position.y + 4), Vector2(x, roll.end.y - 4), Color(0, 0, 0, 0.12), 2.0)
	if holding:
		var warn := clampf(speed / SAFE_SPEED, 0.0, 1.0)
		draw_rect(Rect2(40, 252, 300 * warn, 10), Color("#c9474f") if warn > 0.8 else Color("#5f9e4a"))
		text(Vector2(190, 280), "Speed", 12, Color("#c8c6d0"))
	elif tube_t < 0.0:
		draw_circle(Vector2(roll_x, print_rect.get_center().y), 34, Color(1, 0.85, 0.2, 0.25 + 0.2 * sin(t * 6.0)))
	# The tube sliding over at the end.
	if tube_t >= 0.0:
		var f := clampf(tube_t / 0.5, 0, 1)
		var tube := Rect2(roll.position.x - 6, lerpf(-200, roll.position.y - 10, f), roll.size.x + 12, roll.size.y + 20)
		shadow_rect(tube, Color("#8f5f3e"))
