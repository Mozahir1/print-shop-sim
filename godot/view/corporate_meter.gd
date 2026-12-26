class_name CorporateMeter
extends Control
## How unhappy corporate is with you: a bar that fills up through the day (past the mark, the day ends in a strike), and
## a box for each strike you have. Three and you lose the shop.

var heat := 0.0
var strikes := 0
var shown := 0.0
var t := 0.0
var font := ThemeDB.fallback_font

const BAR := Rect2(0, 22, 170, 14)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(270, 40)


func _process(dt: float) -> void:
	t += dt
	shown = move_toward(shown, heat, dt * 40.0)
	queue_redraw()


func _draw() -> void:
	var mood := Sim.manager_mood(heat)
	var color: Color = {"calm": Color("#a3d07a"), "annoyed": Color("#f2cf5b"), "furious": Color("#c9474f")}[mood]
	draw_string(font, Vector2(0, 16), "Corporate: %s" % mood, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, color)
	draw_rect(BAR.grow(2), Color("#2b2333"))
	draw_rect(BAR, Color("#3d3447"))
	if mood == "furious" and fmod(t, 0.6) < 0.3:
		color = color.lightened(0.35)
	draw_rect(Rect2(BAR.position, Vector2(BAR.size.x * clampf(shown / 100.0, 0, 1), BAR.size.y)), color)
	draw_rect(Rect2(BAR.position.x + BAR.size.x * Cfg.HEAT.strike_at / 100.0 - 1, BAR.position.y - 2, 3, BAR.size.y + 4), Color("#f2efe6"))
	for i in Cfg.HEAT.strikes:
		var r := Rect2(BAR.end.x + 14 + i * 26, 18, 20, 20)
		draw_rect(r, Color("#2b2333"))
		draw_rect(r.grow(-2), Color("#8a2f3a") if i < strikes else Color("#3d3447"))
		if i < strikes:
			for d in [[Vector2(5, 5), Vector2(15, 15)], [Vector2(15, 5), Vector2(5, 15)]]:
				draw_line(r.position + d[0], r.position + d[1], Color("#f2efe6"), 3.0)
