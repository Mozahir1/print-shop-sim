class_name CashDrawer
extends MiniGame
## Count out change from the drawer: tap bills and coins onto the counter, then hand it over. Nobody checks it now;
## a wrong count shows up at close, when the drawer's off. params: due, given (cents)

const MONEY := [2000, 1000, 500, 100, 25, 10, 5, 1]
const LABEL := ["$20", "$10", "$5", "$1", "25c", "10c", "5c", "1c"]

var due := 0
var given := 0
var counted: Array = []
var slots: Array = []
var give_btn := Rect2(400, 236, 180, 42)
var undo_btn := Rect2(290, 236, 100, 42)


func setup() -> void:
	skill = false
	due = params.get("due", 0)
	given = params.get("given", 0)
	prompt = "Total %s. They gave you %s. Count out the change." % [Lines.money(due), Lines.money(given)]
	for i in MONEY.size():
		var bill: bool = MONEY[i] >= 100
		var r := Rect2(20 + i * 72, 60, 64, 70) if bill else Rect2(20 + i * 72, 70, 64, 64)
		slots.append(r)


func total() -> int:
	var s := 0
	for c in counted:
		s += c
	return s


func on_press(p: Vector2) -> void:
	for i in slots.size():
		if slots[i].has_point(p):
			counted.append(MONEY[i])
			pop(slots[i].get_center(), "+" + LABEL[i], Color("#c5e1a5"))
			return
	if undo_btn.has_point(p) and not counted.is_empty():
		counted.pop_back()
	elif give_btn.has_point(p):
		complete(1.0, {"change": total()})


func on_key() -> void:
	complete(1.0, {"change": total()})


func paint() -> void:
	draw_rect(Rect2(10, 50, 584, 92), Color("#263238"))
	for i in slots.size():
		var r: Rect2 = slots[i]
		if MONEY[i] >= 100:
			shadow_rect(r, Color("#81c784"))
			draw_rect(r.grow(-6), Color("#a5d6a7"), false, 2.0)
		else:
			draw_circle(r.get_center() + Vector2(2, 3), 26, Color(0, 0, 0, 0.25))
			draw_circle(r.get_center(), 26, Color("#cfd8dc") if MONEY[i] != 1 else Color("#d7a86e"))
		text(r.get_center() + Vector2(0, 6), LABEL[i], 15, Color("#1b5e20") if MONEY[i] >= 100 else Color("#37474f"))
	# What you've counted out, on the counter.
	draw_rect(Rect2(10, 150, 584, 76), Color("#5d4037"))
	for k in counted.size():
		var v: int = counted[k]
		var x := 24 + (k % 20) * 28
		var y := 162 + (k / 20) * 30
		if v >= 100:
			draw_rect(Rect2(x, y, 40, 22), Color("#81c784"))
		else:
			draw_circle(Vector2(x + 10, y + 12), 10, Color("#cfd8dc"))
	text(Vector2(140, 262), "Change: %s" % Lines.money(total()), 22, Color("#fff59d"))
	shadow_rect(undo_btn, Color("#455a64"))
	text(undo_btn.get_center() + Vector2(0, 6), "Undo", 16)
	shadow_rect(give_btn, Color("#2e7d32"))
	text(give_btn.get_center() + Vector2(0, 6), "Hand it over", 17)
