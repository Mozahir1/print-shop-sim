extends SceneTree
## Draws every sprite in godot/art/ from code, in the palette from ART_DIRECTION.md, then quits.
##   godot --headless --script res://tools/make_art.gd && godot --headless --import
## To swap in hand-drawn art, overwrite the PNG (same name, same size) and drop that sprite from this list.

const C := {
	"ink": Color("#2b2333"), "dark": Color("#3d3447"), "shadow": Color("#5a4e66"),
	"grey_d": Color("#6e6a7c"), "grey": Color("#9a97a8"), "grey_l": Color("#c8c6d0"), "white": Color("#f2efe6"),
	"wood_d": Color("#6b4630"), "wood": Color("#8f5f3e"), "wood_l": Color("#b5825a"), "wood_p": Color("#d6a77a"),
	"tile_a": Color("#e6e1d3"), "tile_b": Color("#cfc8b6"),
	"blue_d": Color("#2e4a7a"), "blue": Color("#4174b8"), "blue_l": Color("#7fb0e3"),
	"teal_d": Color("#23615f"), "teal": Color("#2f9488"), "teal_l": Color("#6cc9b4"),
	"red_d": Color("#8a2f3a"), "red": Color("#c9474f"), "red_l": Color("#ef8a7d"),
	"orange": Color("#e07a35"), "orange_l": Color("#f2a65a"), "yellow": Color("#f2cf5b"), "yellow_l": Color("#fbe8a0"),
	"green_d": Color("#3a6b3a"), "green": Color("#5f9e4a"), "green_l": Color("#a3d07a"),
	"purple": Color("#7a52a3"), "purple_l": Color("#b18bd6"),
	"skin0": Color("#f3c9a5"), "skin1": Color("#d9a27a"), "skin2": Color("#a86d48"), "skin3": Color("#6e452f"),
	"paper": Color("#f7f5ee"), "card": Color("#c79a5f"), "card_d": Color("#9c7442"), "kraft": Color("#d1a96f"),
}
const CLEAR := Color(0, 0, 0, 0)

var img: Image
var made: Array = []


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art"))
	tiles()
	counter()
	printer()
	card_machine()
	finish_table()
	wide_printer()
	table_machines()
	second_ones()
	ship_bench()
	shelf()
	desk()
	register()
	copier()
	heat_press()
	shredder()
	backdrop()
	camera()
	truck()
	truck_top()
	props()
	decor()
	people()
	ui()
	icons()
	title()
	print("made %d sprites: %s" % [made.size(), ", ".join(made)])
	quit()


# =====================================================================================================
# the painter
# =====================================================================================================

func canvas(w: int, h: int) -> void:
	img = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(CLEAR)


func px(x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


func rect(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			px(xx, yy, c)


func hl(x: int, y: int, w: int, c: Color) -> void:
	rect(x, y, w, 1, c)


func vl(x: int, y: int, h: int, c: Color) -> void:
	rect(x, y, 1, h, c)


func frame(x: int, y: int, w: int, h: int, c: Color) -> void:
	hl(x, y, w, c)
	hl(x, y + h - 1, w, c)
	vl(x, y, h, c)
	vl(x + w - 1, y, h, c)


func ellipse(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for yy in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for xx in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx := (xx + 0.5 - cx) / rx
			var dy := (yy + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				px(xx, yy, c)


func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		px(x0, y0, c)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy


## A checker of two colors (for subtle texture).
func dither(x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			if (xx + yy) % 2 == 0:
				px(xx, yy, c)


## A block in 3/4 view: a lighter top face, then the front face, a highlight on the top edge, shade at the bottom.
func block(x: int, y: int, w: int, top: int, front: int, ctop: Color, cfront: Color, cshade: Color) -> void:
	rect(x, y, w, top, ctop)
	hl(x, y, w, ctop.lerp(C.white, 0.35))
	rect(x, y + top, w, front, cfront)
	hl(x, y + top, w, cshade)
	hl(x, y + top + front - 1, w, cshade)
	vl(x + w - 1, y + top, front, cshade)


## A 1px ink outline around everything that's drawn.
func outline(c: Color = C.ink) -> void:
	var src := img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and src.get_pixel(nx, ny).a > 0.5:
					img.set_pixel(x, y, c)
					break


func save(name: String) -> void:
	if name.begins_with("ui_") or name.begins_with("icon_"):
		img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	img.save_png(ProjectSettings.globalize_path("res://art/%s.png" % name))
	made.append(name)


# =====================================================================================================
# floors and the counter
# =====================================================================================================

func tiles() -> void:
	boards("floor_wood", C.wood_l, C.wood, C.wood_p)
	boards("floor_walnut", C.wood, C.wood_d, C.wood_l)
	boards("floor_grey", C.grey, C.grey_d, C.grey_l)
	# carpet: no boards, just a weave
	canvas(16, 16)
	rect(0, 0, 16, 16, C.blue_d.lerp(C.shadow, 0.35))
	for k in 32:
		px((k * 5) % 16, (k * 7 + k / 16) % 16, C.blue_d.lerp(C.blue, 0.4))
	save("floor_carpet")
	# Customer side: big cream tiles with grout.
	big_tiles("floor_tile", C.tile_a, C.tile_b.lerp(C.tile_a, 0.5), C.tile_b, C.white)
	big_tiles("tile_check", C.white, C.shadow, C.grey, C.white)
	big_tiles("tile_mint", C.teal_l.lerp(C.white, 0.72), C.teal_l.lerp(C.white, 0.5), C.teal_l.lerp(C.white, 0.3), C.white)
	big_tiles("tile_rose", C.red_l.lerp(C.white, 0.78), C.red_l.lerp(C.white, 0.6), C.red_l.lerp(C.white, 0.42), C.white)
	big_tiles("tile_slate", C.grey, C.grey.lerp(C.grey_d, 0.4), C.grey_d, C.grey_l)
	# The back lot: asphalt.
	canvas(16, 16)
	rect(0, 0, 16, 16, C.grey_d)
	for k in 9:
		px((k * 7) % 16, (k * 11) % 16, C.shadow)
		px((k * 5 + 3) % 16, (k * 3 + 7) % 16, C.grey)
	save("backlot")


## Long boards (a tile is 64 wide, one seam a row), soft seams, grain streaks.
func boards(name: String, c: Color, dark: Color, light: Color) -> void:
	canvas(64, 16)
	rect(0, 0, 64, 16, c)
	var seam := c.lerp(dark, 0.4)
	var grain := c.lerp(dark, 0.18)
	var hi := c.lerp(light, 0.45)
	var seams := [41, 9, 55, 25]
	for i in 4:
		var y := i * 4
		hl(0, y + 3, 64, seam)
		vl(seams[i], y, 3, seam)
		hl((seams[i] + 6) % 64, y + 1, 9, grain)
		hl((seams[i] + 30) % 64, y + 2, 6, grain)
		hl((seams[i] + 20) % 64, y, 4, hi)
	save(name)


func big_tiles(name: String, a: Color, b: Color, grout: Color, glint: Color) -> void:
	canvas(16, 16)
	rect(0, 0, 16, 16, a)
	rect(0, 0, 8, 8, b)
	rect(8, 8, 8, 8, b)
	hl(0, 15, 16, grout)
	vl(15, 0, 16, grout)
	px(3, 3, glint)
	px(11, 11, glint)
	save(name)


func counter() -> void:
	counter_in("counter", C.wood_p, C.yellow_l, C.wood_l, C.wood, C.wood_d)
	counter_in("counter_walnut", C.wood_l, C.wood_p, C.wood, C.wood_d, C.dark)
	counter_in("counter_white", C.white, C.paper, C.grey_l, C.grey_l, C.grey)
	counter_in("counter_teal", C.white, C.paper, C.grey_l, C.teal, C.teal_d)


func counter_in(name: String, top: Color, edge: Color, lip: Color, front: Color, dark: Color) -> void:
	canvas(16, 24)
	rect(0, 0, 16, 8, top)
	hl(0, 0, 16, edge)
	hl(0, 7, 16, lip)
	rect(0, 8, 16, 14, front)
	hl(0, 8, 16, dark)
	frame(2, 11, 12, 8, dark)
	hl(3, 12, 10, lip)
	rect(0, 22, 16, 2, dark)
	save(name)


# =====================================================================================================
# machines and furniture
# =====================================================================================================

func printer() -> void:
	canvas(58, 46)
	block(1, 9, 56, 10, 25, C.grey_l, C.white, C.grey)
	rect(1, 40, 56, 5, C.grey_d)
	hl(1, 40, 56, C.shadow)
	# paper drawers
	for i in 3:
		hl(4, 22 + i * 6, 50, C.grey_l)
		rect(25, 24 + i * 6, 9, 1, C.grey_d)
	# the blue accent stripe
	rect(1, 19, 56, 2, C.blue)
	# document feeder on top, with a sheet on it
	block(6, 3, 30, 6, 2, C.grey_l, C.grey, C.grey_d)
	rect(10, 4, 18, 4, C.paper)
	# control panel
	rect(40, 4, 14, 6, C.dark)
	rect(42, 5, 7, 3, C.blue_l)
	px(51, 6, C.green_l)
	# output tray sticking out the left side, with paper
	rect(0, 14, 5, 3, C.grey)
	rect(0, 13, 4, 1, C.paper)
	outline()
	save("printer")


func card_machine() -> void:
	canvas(28, 32)
	block(1, 6, 26, 8, 16, C.grey_l, C.white, C.grey)
	rect(1, 27, 26, 4, C.grey_d)
	rect(1, 14, 26, 2, C.purple)
	rect(5, 18, 18, 2, C.dark)
	rect(7, 22, 14, 4, C.purple_l)
	frame(7, 22, 14, 4, C.purple)
	rect(18, 1, 7, 5, C.dark)
	rect(19, 2, 4, 2, C.purple_l)
	outline()
	save("card_machine")


func finish_table() -> void:
	canvas(80, 36)
	# table
	block(1, 10, 78, 14, 6, C.wood_p, C.wood, C.wood_d)
	rect(3, 30, 4, 5, C.wood_d)
	rect(73, 30, 4, 5, C.wood_d)
	# a stack of paper
	rect(6, 8, 12, 9, C.paper)
	hl(6, 16, 12, C.grey_l)
	hl(6, 13, 12, C.grey_l)
	# the paper cutter (guillotine)
	rect(24, 11, 18, 11, C.grey_l)
	frame(24, 11, 18, 11, C.grey)
	line(25, 12, 40, 6, C.grey_d)
	line(25, 13, 40, 7, C.dark)
	rect(39, 4, 3, 3, C.red)
	# the stapler
	rect(48, 14, 10, 3, C.dark)
	rect(48, 12, 9, 2, C.red)
	# the laminator
	block(62, 8, 14, 4, 8, C.grey_l, C.grey, C.grey_d)
	hl(64, 15, 10, C.orange)
	outline()
	save("finish_table")


## Small machines that stand at the back of the finishing table.
func table_machines() -> void:
	canvas(22, 16)  # the sticker cutter: a carriage on a rail, a sheet of stickers coming out
	block(1, 3, 20, 3, 6, C.grey_l, C.teal, C.teal_d)
	hl(2, 7, 18, C.dark)
	rect(12, 5, 4, 4, C.white)
	px(13, 9, C.red)
	rect(4, 9, 14, 5, C.paper)
	for d in [[6, C.red], [10, C.yellow], [14, C.blue]]:
		rect(d[0], 10, 2, 2, d[1])
	outline()
	save("sticker_cutter")
	canvas(19, 17)  # the coil binder: a punch with a lever, and a coil hanging out
	block(1, 7, 17, 3, 5, C.grey_l, C.purple, C.shadow)
	line(14, 8, 17, 1, C.grey_d)
	rect(15, 1, 3, 2, C.red)
	for i in 6:
		vl(2 + i * 2, 5, 4, C.dark)
		px(2 + i * 2, 4, C.grey)
	outline()
	save("coil_binder")


## The small second ones that share a table, desk or counter with the first, and a car for the street.
func second_ones() -> void:
	canvas(16, 13)  # a laptop
	rect(2, 1, 12, 8, C.dark)
	rect(3, 2, 10, 6, C.teal)
	hl(4, 3, 6, C.teal_l)
	hl(4, 5, 8, C.teal_l)
	rect(1, 9, 14, 3, C.grey_l)
	dither(2, 9, 12, 2, C.grey)
	outline()
	save("laptop")
	canvas(20, 11)  # a cutting mat with a knife and a stapler
	rect(1, 3, 13, 7, C.green_d)
	dither(1, 3, 13, 7, C.green)
	line(3, 8, 9, 4, C.grey_l)
	px(9, 4, C.red)
	block(14, 2, 5, 2, 4, C.red_l, C.red, C.red_d)
	outline()
	save("tools_2")
	canvas(20, 13)  # a stack of flat boxes with a tape gun on it
	block(1, 4, 14, 3, 5, C.card.lerp(C.white, 0.2), C.card, C.card_d)
	hl(1, 9, 14, C.card_d)
	rect(5, 1, 6, 4, C.blue)
	ellipse(12, 4, 2, 2, C.grey_l)
	outline()
	save("packing_2")
	canvas(26, 20)  # a desktop printer
	block(1, 5, 24, 6, 8, C.grey_l, C.white, C.grey)
	rect(1, 11, 24, 2, C.blue)
	rect(5, 1, 14, 5, C.paper)
	hl(6, 3, 10, C.grey_l)
	rect(19, 7, 4, 2, C.green_l)
	rect(5, 15, 16, 2, C.dark)
	outline()
	save("small_printer")
	for c in [["car_red", C.red, C.red_l, C.red_d], ["car_blue", C.blue, C.blue_l, C.blue_d], ["car_yellow", C.yellow, C.white, C.orange]]:
		canvas(48, 22)  # seen from above, driving right
		rect(1, 2, 46, 18, c[1])
		hl(2, 2, 44, c[2])
		hl(2, 19, 44, c[3])
		rect(10, 4, 6, 14, C.dark)
		rect(16, 3, 16, 16, c[2])
		rect(32, 4, 6, 14, C.blue_l)
		rect(45, 3, 2, 4, C.white)
		rect(45, 15, 2, 4, C.white)
		outline()
		save(c[0])


func wide_printer() -> void:
	canvas(38, 42)
	# legs
	rect(4, 26, 3, 15, C.grey_d)
	rect(31, 26, 3, 15, C.grey_d)
	hl(4, 36, 30, C.grey_d)
	# body
	block(1, 6, 36, 8, 13, C.grey_l, C.white, C.grey)
	rect(1, 14, 36, 2, C.teal)
	# paper roll coming out the front
	rect(6, 19, 26, 6, C.paper)
	hl(6, 24, 26, C.grey_l)
	# panel
	rect(26, 2, 9, 4, C.dark)
	rect(27, 3, 5, 2, C.teal_l)
	outline()
	save("wide_printer")


func ship_bench() -> void:
	canvas(97, 38)
	block(1, 12, 72, 13, 6, C.wood_p, C.wood, C.wood_d)
	rect(3, 31, 4, 6, C.wood_d)
	rect(66, 31, 4, 6, C.wood_d)
	# flattened boxes leaning at the back, and a stack of boxes
	for i in 3:
		block(4 + i * 9, 3 + i, 9, 3, 9 - i, C.card.lerp(C.white, 0.2), C.card, C.card_d)
	block(30, 6, 12, 3, 8, C.card.lerp(C.white, 0.2), C.card, C.card_d)
	hl(30, 13, 12, C.card_d)
	# the scale
	block(46, 12, 12, 2, 4, C.grey_l, C.grey, C.grey_d)
	rect(49, 17, 6, 2, C.green_l)
	# tape gun
	rect(60, 12, 7, 4, C.red)
	ellipse(63.5, 14, 2, 2, C.grey_l)
	# label printer
	block(30, 16, 10, 2, 4, C.white, C.grey_l, C.grey)
	# the outbound bin
	block(75, 12, 21, 4, 21, C.blue_l, C.blue, C.blue_d)
	rect(77, 13, 17, 3, C.dark)
	outline()
	save("ship_bench")


func shelf() -> void:
	canvas(42, 62)
	rect(1, 1, 40, 60, C.wood)
	rect(3, 3, 36, 56, C.wood_d)
	for i in 3:
		var y := 3 + i * 19
		rect(1, y + 15, 40, 4, C.wood_l)
		hl(1, y + 15, 40, C.wood_p)
	vl(1, 1, 60, C.wood_l)
	outline()
	save("shelf")


func desk() -> void:
	canvas(62, 38)
	block(1, 14, 60, 12, 7, C.wood_p, C.wood, C.wood_d)
	rect(3, 32, 4, 5, C.wood_d)
	rect(55, 32, 4, 5, C.wood_d)
	# the monitor
	rect(18, 1, 22, 15, C.dark)
	rect(20, 3, 18, 10, C.blue)
	dither(20, 3, 18, 10, C.blue_d)
	hl(21, 5, 10, C.blue_l)
	hl(21, 8, 13, C.blue_l)
	rect(27, 16, 4, 2, C.dark)
	# keyboard and mouse
	rect(18, 19, 20, 4, C.grey_l)
	dither(19, 20, 18, 2, C.grey)
	rect(41, 20, 3, 3, C.grey_l)
	# router with a light
	rect(4, 15, 9, 4, C.dark)
	px(6, 15, C.green_l)
	vl(5, 12, 3, C.dark)
	# card reader box
	rect(49, 15, 8, 6, C.dark)
	rect(50, 16, 6, 2, C.teal_l)
	outline()
	save("desk")


func register() -> void:
	canvas(32, 24)
	block(1, 10, 30, 4, 9, C.grey_l, C.grey, C.grey_d)
	rect(1, 19, 30, 4, C.dark)
	hl(13, 20, 6, C.grey)
	# the display on a post
	rect(19, 1, 11, 7, C.dark)
	rect(20, 2, 9, 4, C.green_l)
	vl(24, 8, 2, C.dark)
	# keys
	for k in 3:
		hl(4, 11 + k, 10, C.white if k % 2 == 0 else C.grey_l)
	outline()
	save("register")


func copier() -> void:
	canvas(58, 40)
	block(1, 8, 56, 10, 20, C.grey_l, C.white, C.grey)
	rect(1, 34, 56, 5, C.grey_d)
	rect(1, 18, 56, 3, C.orange)
	for i in 2:
		hl(4, 24 + i * 5, 50, C.grey_l)
		rect(25, 25 + i * 5, 9, 1, C.grey_d)
	block(6, 2, 28, 6, 2, C.grey_l, C.grey, C.grey_d)
	rect(40, 3, 14, 6, C.dark)
	rect(42, 4, 7, 3, C.orange_l)
	# a coin box on the side
	rect(48, 22, 6, 8, C.dark)
	px(50, 24, C.yellow)
	outline()
	save("copier")


func heat_press() -> void:
	canvas(72, 34)
	block(1, 12, 70, 12, 6, C.wood_p, C.wood, C.wood_d)
	rect(3, 30, 4, 4, C.wood_d)
	rect(65, 30, 4, 4, C.wood_d)
	# lower platen with a shirt
	rect(18, 15, 30, 8, C.grey_d)
	rect(22, 16, 22, 6, C.white)
	rect(29, 17, 8, 3, C.blue_l)
	# the clamshell top, open, and its handle
	block(16, 2, 34, 6, 5, C.grey, C.dark, C.ink)
	rect(20, 3, 26, 2, C.red)
	rect(48, 0, 12, 3, C.red_d)
	# a folded stack of shirts
	block(54, 10, 12, 3, 4, C.white, C.grey_l, C.grey)
	block(54, 6, 12, 3, 4, C.blue_l, C.blue, C.blue_d)
	outline()
	save("heat_press")


func shredder() -> void:
	canvas(46, 32)
	block(1, 4, 44, 6, 21, C.grey, C.dark, C.ink)
	rect(1, 25, 44, 6, C.shadow)
	rect(6, 6, 34, 2, C.ink)
	rect(36, 12, 6, 3, C.grey_d)
	px(38, 13, C.green_l)
	# strips peeking through the window
	rect(8, 14, 20, 8, C.grey_d)
	for k in 6:
		vl(9 + k * 3, 15, 6, C.paper)
	outline()
	save("shredder")


func backdrop() -> void:
	canvas(42, 28)
	vl(2, 2, 25, C.grey_d)
	vl(39, 2, 25, C.grey_d)
	rect(1, 1, 40, 3, C.grey)
	rect(4, 4, 34, 20, C.white)
	rect(4, 4, 34, 6, C.blue_l.lerp(C.white, 0.6))
	hl(4, 23, 34, C.grey_l)
	outline()
	save("backdrop")


func camera() -> void:
	canvas(14, 24)
	line(7, 9, 2, 22, C.dark)
	line(7, 9, 12, 22, C.dark)
	vl(7, 9, 13, C.dark)
	rect(2, 2, 10, 7, C.ink)
	rect(3, 3, 8, 5, C.dark)
	ellipse(7, 5.5, 2.5, 2.5, C.blue_l)
	px(6, 4, C.white)
	outline()
	save("camera")


func truck() -> void:
	canvas(82, 20)
	# box
	rect(1, 1, 56, 14, C.white)
	rect(1, 7, 56, 3, C.blue)
	hl(1, 1, 56, C.paper)
	vl(56, 1, 14, C.grey_l)
	# cab
	rect(57, 5, 22, 10, C.white)
	rect(66, 6, 10, 4, C.blue_l)
	rect(57, 10, 22, 2, C.blue)
	rect(76, 12, 4, 3, C.grey)
	# wheels
	for x in [12, 44, 68]:
		ellipse(x, 16, 3.5, 3.5, C.ink)
		ellipse(x, 16, 1.5, 1.5, C.grey)
	outline()
	save("truck")


## From above, for the lot behind the shop (there's only room for its roof).
func truck_top() -> void:
	canvas(82, 11)
	rect(1, 1, 57, 9, C.white)
	rect(1, 4, 57, 3, C.blue)
	hl(1, 1, 57, C.paper)
	hl(1, 9, 57, C.grey_l)
	vl(58, 2, 7, C.dark)
	rect(59, 1, 20, 9, C.white)
	rect(70, 2, 5, 7, C.blue_l)
	rect(59, 4, 9, 3, C.blue)
	rect(79, 2, 2, 2, C.yellow)
	rect(79, 7, 2, 2, C.yellow)
	outline()
	save("truck_top")


func chair(name: String, c: Color, light: Color, dark: Color) -> void:
	canvas(16, 18)
	rect(2, 1, 12, 6, c)
	hl(2, 1, 12, light)
	block(2, 7, 12, 4, 2, light, c, dark)
	vl(3, 13, 4, C.dark)
	vl(12, 13, 4, C.dark)
	outline()
	save(name)


func props() -> void:
	# waiting chairs
	chair("chair", C.blue, C.blue_l, C.blue_d)
	chair("chair_red", C.red, C.red_l, C.red_d)
	chair("chair_green", C.green, C.green_l, C.green_d)
	chair("chair_yellow", C.yellow, C.yellow_l, C.orange)
	chair("chair_purple", C.purple, C.purple_l, C.blue_d)
	# plant
	canvas(16, 24)
	block(4, 15, 8, 2, 6, C.orange_l, C.orange, C.red_d)
	ellipse(8, 9, 6, 6, C.green)
	ellipse(6, 7, 3, 3, C.green_l)
	ellipse(11, 11, 2.5, 2.5, C.green_d)
	vl(8, 12, 3, C.green_d)
	outline()
	save("plant")
	# the front door (seen from above: glass doors and a mat)
	canvas(52, 10)
	rect(1, 1, 50, 8, C.blue_l)
	vl(26, 1, 8, C.grey)
	hl(1, 1, 50, C.white)
	frame(1, 1, 50, 8, C.grey)
	outline()
	save("door")
	# a paper bag for the pickup shelf
	canvas(10, 12)
	rect(1, 3, 8, 8, C.kraft)
	hl(1, 3, 8, C.wood_p)
	rect(3, 1, 4, 2, C.kraft)
	rect(2, 7, 6, 2, C.white)
	outline()
	save("bag")
	# a package
	canvas(12, 11)
	block(1, 1, 10, 3, 6, C.card.lerp(C.white, 0.25), C.card, C.card_d)
	vl(6, 1, 9, C.yellow_l)
	rect(2, 6, 4, 2, C.white)
	outline()
	save("box")
	# out of order sign
	canvas(16, 12)
	rect(1, 1, 14, 10, C.yellow)
	hl(3, 4, 10, C.ink)
	hl(3, 7, 8, C.ink)
	outline()
	save("sign")


# =====================================================================================================
# things you can put in your shop, and rugs
# =====================================================================================================

func decor() -> void:
	canvas(20, 38)  # a big leafy plant
	block(5, 28, 10, 2, 7, C.grey_l, C.white, C.grey)
	vl(9, 14, 15, C.green_d)
	vl(10, 14, 15, C.wood_d)
	for e in [[10, 6, 4, 5], [5, 11, 4, 5], [15, 12, 4, 5], [7, 19, 5, 4], [14, 21, 4, 4]]:
		ellipse(e[0], e[1], e[2], e[3], C.green)
		ellipse(e[0] - 1, e[1] - 1, e[2] - 2, e[3] - 2, C.green_l)
	outline()
	save("decor_big_plant")
	canvas(16, 40)  # a floor lamp
	for y in 9:
		rect(5 - y / 2, 2 + y, 6 + (y / 2) * 2, 1, C.yellow_l if y < 7 else C.yellow)
	vl(7, 11, 24, C.dark)
	vl(8, 11, 24, C.grey_d)
	rect(3, 35, 10, 3, C.dark)
	outline()
	save("decor_lamp")
	canvas(32, 18)  # a low table with magazines
	block(1, 5, 30, 6, 3, C.wood_l, C.wood, C.wood_d)
	rect(3, 14, 3, 3, C.wood_d)
	rect(26, 14, 3, 3, C.wood_d)
	rect(5, 4, 8, 5, C.red)
	hl(6, 5, 5, C.white)
	rect(10, 6, 8, 4, C.blue_l)
	hl(11, 7, 4, C.white)
	rect(21, 4, 7, 5, C.yellow)
	hl(22, 6, 4, C.purple)
	outline()
	save("decor_table")
	canvas(18, 36)  # a water cooler
	rect(5, 1, 8, 4, C.blue)
	rect(4, 4, 10, 9, C.blue_l)
	vl(5, 5, 7, C.white)
	block(2, 13, 14, 3, 19, C.grey_l, C.white, C.grey)
	rect(4, 19, 3, 3, C.blue)
	rect(10, 19, 3, 3, C.red)
	rect(4, 24, 10, 2, C.grey_d)
	outline()
	save("decor_cooler")
	canvas(16, 32)  # a gumball machine
	rect(5, 1, 6, 2, C.red_d)
	ellipse(8, 9, 6.5, 6.5, C.blue_l.lerp(C.white, 0.6))
	for k in 14:
		var gum: Color = [C.red, C.yellow, C.green, C.purple, C.orange][k % 5]
		rect(3 + (k * 4) % 9, 8 + (k * 3) % 6, 2, 2, gum)
	px(5, 5, C.white)
	rect(3, 15, 10, 8, C.red)
	hl(3, 15, 10, C.red_l)
	rect(6, 18, 4, 3, C.grey_l)
	rect(6, 23, 4, 6, C.grey_d)
	rect(3, 28, 10, 3, C.red_d)
	outline()
	save("decor_gumball")
	canvas(34, 34)  # a fish tank on a stand
	rect(1, 2, 32, 2, C.dark)
	rect(2, 4, 30, 14, C.blue_l)
	rect(2, 4, 30, 2, C.white)
	rect(2, 15, 30, 3, C.yellow)
	vl(7, 9, 7, C.green)
	vl(8, 11, 5, C.green_l)
	vl(27, 8, 8, C.green)
	rect(18, 12, 5, 4, C.grey)
	block(1, 18, 32, 2, 13, C.wood_l, C.wood, C.wood_d)
	vl(17, 21, 9, C.wood_d)
	outline()
	save("decor_fish")
	canvas(24, 18)  # a cat, loafing on a cushion
	ellipse(12, 13, 11, 4, C.purple)
	ellipse(12, 12, 9.5, 3, C.purple_l)
	ellipse(13, 9, 8, 4.5, C.orange)
	rect(3, 5, 8, 6, C.orange)
	rect(3, 3, 2, 2, C.orange)
	rect(9, 3, 2, 2, C.orange)
	px(5, 7, C.ink)
	px(8, 7, C.ink)
	px(6, 9, C.red_l)
	for x in [13, 16, 19]:
		vl(x, 5, 3, C.orange_l)
	outline()
	save("decor_cat")
	canvas(28, 46)  # a vending machine
	block(1, 1, 26, 3, 41, C.red_l, C.red, C.red_d)
	rect(3, 7, 15, 25, C.dark)
	for r in 4:
		for q in 4:
			rect(4 + q * 3 + q / 2, 9 + r * 6, 2, 4, [C.yellow, C.blue_l, C.green_l, C.orange_l][(q + r) % 4])
		hl(3, 13 + r * 6, 15, C.grey_d)
	rect(20, 8, 5, 6, C.ink)
	hl(21, 9, 3, C.green_l)
	for r in 3:
		hl(20, 17 + r * 2, 5, C.white)
	rect(4, 35, 13, 5, C.ink)
	rect(2, 43, 24, 2, C.dark)
	outline()
	save("decor_vending")
	for r in [["rug_red", C.red_d, C.red, C.yellow], ["rug_blue", C.blue_d, C.blue, C.white], ["rug_green", C.green_d, C.green, C.yellow_l], ["rug_purple", C.blue_d, C.purple, C.purple_l]]:
		canvas(108, 66)
		rect(2, 0, 104, 66, r[1])
		rect(5, 3, 98, 60, r[2])
		frame(9, 7, 90, 52, r[3])
		for k in 11:
			rect(14 + k * 8, 11, 3, 3, r[3])
			rect(14 + k * 8, 52, 3, 3, r[3])
		for k in 7:
			hl(54 - k * 4, 33 - 6 + k, k * 8 + 1, r[1])
			hl(54 - k * 4, 33 + 6 - k, k * 8 + 1, r[1])
		for y in range(1, 66, 3):  # the fringe
			hl(0, y, 2, r[3])
			hl(106, y, 2, r[3])
		save(r[0])


# =====================================================================================================
# people
# =====================================================================================================

const SKINS := ["skin0", "skin1", "skin2", "skin3"]
const HAIRS := ["ink", "wood_d", "red_d", "yellow", "grey", "orange"]
const SHIRTS := ["red", "green", "purple", "teal", "orange", "blue_l", "yellow", "grey"]
const PANTS := ["blue_d", "dark", "wood_d"]


func people() -> void:
	person("person_player", {"skin": "skin1", "hair": "wood_d", "style": 0, "shirt": "blue", "pants": "dark", "apron": "red"})
	for i in 16:
		person("person_%d" % i, {
			"skin": SKINS[i % 4], "hair": HAIRS[(i * 5 + i / 4) % HAIRS.size()], "style": (i * 7 + i / 3) % 3,
			"shirt": SHIRTS[(i * 3) % SHIRTS.size()], "pants": PANTS[(i / 2) % PANTS.size()], "apron": "none",
		})


func person(name: String, look: Dictionary) -> void:
	img = PersonArt.sheet(look)
	save(name)


# =====================================================================================================
# UI frames
# =====================================================================================================

func ui() -> void:
	# A dark panel with a light bevel (9-slice, 6px margins).
	canvas(24, 24)
	rect(0, 0, 24, 24, C.ink)
	rect(1, 1, 22, 22, C.dark)
	hl(2, 2, 20, C.shadow)
	vl(2, 2, 20, C.shadow)
	hl(2, 21, 20, C.ink)
	vl(21, 2, 20, C.ink)
	rect(3, 3, 18, 18, Color("#2f2838"))
	px(0, 0, CLEAR)
	px(23, 0, CLEAR)
	px(0, 23, CLEAR)
	px(23, 23, CLEAR)
	save("ui_panel")
	# A grey button (tinted by the game), raised.
	canvas(12, 12)
	rect(0, 0, 12, 12, C.ink)
	rect(1, 1, 10, 10, C.grey_l)
	hl(1, 1, 10, C.white)
	vl(1, 1, 10, C.white)
	hl(1, 9, 10, C.grey)
	hl(1, 10, 10, C.grey_d)
	vl(10, 1, 10, C.grey)
	px(0, 0, CLEAR)
	px(11, 0, CLEAR)
	px(0, 11, CLEAR)
	px(11, 11, CLEAR)
	save("ui_button")
	# A sticky note.
	canvas(16, 16)
	rect(0, 0, 16, 16, C.white)
	hl(0, 0, 16, C.grey_l)
	hl(0, 1, 16, C.grey_l)
	vl(15, 2, 10, C.grey_l)
	rect(12, 12, 4, 4, CLEAR)
	line(12, 15, 15, 12, C.grey)
	rect(13, 13, 2, 2, C.grey_l)
	save("ui_note")
	# The computer: a light window and the desktop behind it.
	canvas(24, 24)
	rect(0, 0, 24, 24, C.ink)
	rect(1, 1, 22, 22, C.paper)
	hl(1, 22, 22, C.grey_l)
	vl(22, 1, 22, C.grey_l)
	save("ui_window")
	canvas(32, 32)
	rect(0, 0, 32, 32, C.teal_d)
	for k in 4:
		px(4 + k * 8, 6 + (k % 2) * 16, C.teal)
		px(8 + k * 8, 14 + (k % 2) * 8, C.teal)
	save("ui_wallpaper")


# =====================================================================================================
# icons: 24x24, for the computer's apps and the order form's tiles
# =====================================================================================================

func icon(name: String) -> void:
	outline()
	save("icon_" + name)


## A sheet of paper with a few lines of text.
func page(x: int, y: int, w: int, h: int, c: Color = C.paper, ink: Color = C.grey) -> void:
	rect(x, y, w, h, c)
	for yy in range(y + 2, y + h - 1, 3):
		hl(x + 2, yy, w - 4 - (yy % 2) * 2, ink)


func icons() -> void:
	# --- apps
	canvas(24, 24)  # a clipboard
	rect(4, 3, 16, 19, C.wood)
	rect(6, 6, 12, 14, C.paper)
	rect(9, 1, 6, 4, C.grey)
	for i in 3:
		px(7, 9 + i * 4, C.green)
		px(8, 9 + i * 4, C.green)
		hl(10, 9 + i * 4, 7, C.grey)
	icon("orders")
	canvas(24, 24)  # an envelope
	rect(2, 5, 20, 14, C.paper)
	line(2, 5, 11, 13, C.grey)
	line(21, 5, 12, 13, C.grey)
	line(2, 18, 8, 12, C.grey_l)
	line(21, 18, 15, 12, C.grey_l)
	rect(17, 3, 5, 5, C.red)
	icon("email")
	canvas(24, 24)  # a globe
	ellipse(12, 12, 10, 10, C.blue)
	ellipse(8.5, 8.5, 4, 3.5, C.green)
	ellipse(15.5, 15, 3.5, 4, C.green)
	ellipse(17, 7, 2, 1.5, C.green_l)
	px(6, 6, C.green_l)
	hl(8, 3, 5, C.blue_l)
	icon("web")
	canvas(24, 24)  # a plug and a light
	rect(6, 9, 12, 8, C.grey_l)
	hl(6, 9, 12, C.white)
	rect(8, 4, 2, 5, C.grey_d)
	rect(14, 4, 2, 5, C.grey_d)
	rect(11, 17, 2, 5, C.dark)
	rect(10, 12, 4, 3, C.yellow)
	icon("devices")
	# --- color
	canvas(24, 24)
	rect(5, 2, 14, 20, C.paper)
	rect(7, 4, 10, 7, C.grey)
	ellipse(10, 7.5, 2, 2, C.grey_l)
	hl(7, 14, 10, C.grey_d)
	hl(7, 17, 8, C.grey_d)
	icon("bw")
	canvas(24, 24)
	rect(5, 2, 14, 20, C.paper)
	rect(7, 4, 10, 7, C.blue_l)
	ellipse(10, 7.5, 2, 2, C.yellow)
	rect(7, 9, 10, 2, C.green)
	rect(7, 13, 3, 6, C.red)
	rect(10, 13, 4, 6, C.yellow)
	rect(14, 13, 3, 6, C.purple)
	icon("color")
	# --- sides
	canvas(24, 24)
	page(6, 3, 12, 18)
	icon("single")
	canvas(24, 24)
	page(3, 2, 11, 16, C.grey_l, C.grey_d)
	page(10, 6, 11, 16)
	vl(9, 6, 16, C.ink)
	hl(9, 5, 12, C.ink)
	icon("double")
	# --- paper
	canvas(24, 24)
	page(6, 5, 12, 15)
	icon("letter")
	canvas(24, 24)
	page(6, 1, 12, 21)
	icon("legal")
	canvas(24, 24)
	page(1, 3, 22, 17)
	vl(12, 3, 17, C.grey_l)
	icon("tabloid")
	canvas(24, 24)  # thick stock: you can see the edge
	rect(5, 4, 14, 17, C.wood_p)
	page(5, 2, 13, 16, C.yellow_l, C.wood_l)
	icon("cardstock")
	canvas(24, 24)
	rect(6, 4, 16, 9, C.grey_l)
	rect(2, 9, 16, 10, C.paper)
	vl(18, 9, 10, C.ink)
	hl(2, 8, 17, C.ink)
	rect(4, 11, 4, 4, C.purple)
	hl(10, 12, 6, C.grey_d)
	hl(10, 14, 5, C.grey)
	icon("business_card")
	canvas(24, 24)  # a big print coming off a roll
	rect(3, 6, 18, 16, C.paper)
	rect(5, 9, 14, 10, C.teal_l)
	ellipse(9, 13, 2.5, 2.5, C.yellow)
	rect(5, 16, 14, 3, C.teal)
	rect(1, 2, 22, 5, C.grey_l)
	hl(1, 6, 22, C.grey_d)
	icon("large_format")
	canvas(24, 24)
	rect(1, 6, 22, 12, C.purple)
	hl(1, 6, 22, C.purple_l)
	rect(6, 9, 12, 2, C.white)
	rect(8, 13, 8, 2, C.yellow)
	for c in [[3, 8], [20, 8], [3, 15], [20, 15]]:
		px(c[0], c[1], C.white)
	icon("banner")
	canvas(24, 24)
	rect(7, 4, 10, 17, C.blue)
	rect(2, 4, 20, 6, C.blue)
	rect(2, 9, 4, 1, C.blue_d)
	rect(18, 9, 4, 1, C.blue_d)
	rect(10, 4, 4, 2, C.blue_d)
	rect(10, 10, 4, 4, C.yellow)
	icon("transfer")
	# --- finishing
	canvas(24, 24)
	page(3, 6, 12, 14, C.grey_l)
	page(8, 4, 12, 14)
	vl(7, 4, 14, C.ink)
	icon("none")
	canvas(24, 24)
	page(7, 5, 14, 17)
	rect(1, 2, 13, 4, C.red)
	hl(1, 2, 13, C.red_l)
	rect(1, 7, 13, 2, C.dark)
	icon("staple")
	canvas(24, 24)  # scissors
	line(6, 2, 14, 14, C.grey)
	line(7, 2, 15, 14, C.grey_l)
	line(17, 2, 9, 14, C.grey)
	line(18, 2, 10, 14, C.grey_l)
	ellipse(7, 18, 4, 3.5, C.red)
	ellipse(17, 18, 4, 3.5, C.red)
	ellipse(7, 18, 1.8, 1.5, CLEAR)
	ellipse(17, 18, 1.8, 1.5, CLEAR)
	icon("cut")
	canvas(24, 24)  # a shiny sheet
	rect(3, 2, 18, 20, C.blue_l)
	page(6, 5, 12, 14)
	line(5, 14, 14, 5, C.white)
	line(6, 14, 15, 5, C.white)
	px(19, 4, C.white)
	icon("laminate")
	canvas(24, 24)
	rect(2, 2, 20, 20, C.purple)
	ellipse(12, 12, 6, 6, C.grey_l)
	ellipse(12, 12, 4.5, 4.5, C.grey)
	ellipse(12, 12, 2.8, 2.8, C.ink)
	icon("grommets")
	canvas(24, 24)
	rect(3, 3, 18, 6, C.dark)
	hl(3, 3, 18, C.red)
	rect(17, 1, 6, 2, C.red_d)
	for i in 3:
		vl(7 + i * 5, 11, 2, C.orange_l)
	rect(5, 14, 14, 3, C.blue_l)
	rect(3, 17, 18, 4, C.grey_d)
	icon("press")
	canvas(24, 24)  # a sheet of stickers
	page(3, 2, 18, 20)
	ellipse(8.5, 8, 3.5, 3.5, C.red)
	ellipse(16, 8, 3, 3, C.yellow)
	rect(6, 14, 6, 5, C.teal)
	ellipse(16, 16.5, 3.5, 3, C.purple)
	icon("sticker")
	canvas(24, 24)  # peeling the scrap off
	page(3, 4, 18, 18)
	ellipse(9, 15, 4, 4, C.red)
	for i in 9:
		hl(12 + i, 4 + i, 9 - i, C.grey_l)
	line(11, 3, 21, 13, C.grey_d)
	rect(10, 5, 3, 3, C.white)
	icon("weed")
	canvas(24, 24)  # a booklet with a coil down the side
	page(7, 3, 14, 18)
	rect(10, 7, 8, 4, C.blue)
	for i in 6:
		rect(3, 4 + i * 3, 6, 2, C.dark)
		hl(4, 4 + i * 3, 4, C.grey)
	icon("coil")
	# --- kinds of day
	canvas(24, 24)
	ellipse(9, 9, 6, 5, C.grey_l)
	ellipse(15, 8, 6, 6, C.white)
	rect(4, 9, 17, 5, C.grey_l)
	for d in [[5, 16], [10, 18], [15, 16], [19, 19]]:
		vl(d[0], d[1], 4, C.blue_l)
	icon("rain")
	canvas(24, 24)
	rect(4, 2, 16, 20, C.blue_d)
	frame(4, 2, 16, 20, C.blue)
	ellipse(12, 9, 4, 4, C.yellow)
	ellipse(12, 9, 2.6, 2.6, C.blue_d)
	rect(7, 16, 10, 2, C.yellow)
	icon("passport")
	canvas(24, 24)
	rect(3, 5, 18, 7, C.grey_d)
	hl(3, 5, 18, C.grey)
	rect(6, 2, 12, 5, C.paper)
	hl(5, 8, 14, C.ink)
	for i in 6:
		vl(5 + i * 3, 13, 5 + (i * 5) % 4, C.paper)
	icon("shred")
	# --- hearts for regulars, 10x10, and the streak's flame
	for full in [true, false]:
		canvas(12, 12)
		var h: Color = C.red if full else C.shadow
		rect(1, 3, 10, 3, h)
		rect(2, 2, 3, 1, h)
		rect(7, 2, 3, 1, h)
		rect(2, 6, 8, 1, h)
		rect(3, 7, 6, 1, h)
		rect(4, 8, 4, 1, h)
		rect(5, 9, 2, 1, h)
		if full:
			rect(2, 3, 2, 1, C.red_l)
		icon("heart" if full else "heart_empty")
	canvas(12, 12)
	rect(3, 5, 6, 6, C.orange)
	rect(5, 2, 2, 4, C.orange)
	rect(2, 7, 8, 3, C.orange)
	px(4, 4, C.orange)
	px(8, 4, C.orange)
	rect(4, 7, 4, 4, C.yellow)
	rect(5, 6, 2, 1, C.yellow)
	icon("flame")
	canvas(24, 24)  # the shop's keys
	ellipse(8, 8, 6, 6, C.yellow)
	ellipse(8, 8, 2.8, 2.8, CLEAR)
	line(12, 12, 20, 20, C.yellow)
	line(13, 12, 21, 20, C.yellow)
	line(12, 13, 20, 21, C.yellow)
	rect(18, 15, 4, 2, C.yellow)
	rect(15, 18, 2, 4, C.yellow)
	icon("keys")
	# --- shipping
	canvas(24, 24)
	rect(1, 6, 13, 11, C.white)
	rect(1, 10, 13, 2, C.blue)
	rect(15, 9, 7, 8, C.blue)
	rect(17, 10, 4, 3, C.blue_l)
	ellipse(6, 18, 2.5, 2.5, C.dark)
	ellipse(18, 18, 2.5, 2.5, C.dark)
	icon("ground")
	canvas(24, 24)  # a plane
	rect(2, 10, 19, 4, C.white)
	rect(20, 11, 2, 2, C.blue_l)
	line(9, 10, 5, 3, C.blue)
	line(10, 10, 6, 3, C.blue)
	line(11, 10, 7, 3, C.blue)
	line(9, 13, 5, 20, C.blue)
	line(10, 13, 6, 20, C.blue)
	line(11, 13, 7, 20, C.blue)
	rect(1, 6, 3, 5, C.blue)
	icon("two_day")
	canvas(24, 24)  # a moon
	ellipse(11, 12, 9, 9, C.yellow)
	ellipse(15, 9.5, 7.5, 7.5, CLEAR)
	rect(17, 5, 2, 2, C.yellow_l)
	rect(20, 12, 2, 2, C.yellow_l)
	icon("overnight")
	# --- the order form's marks, 10x10: picked, and not yet
	canvas(12, 12)
	rect(1, 1, 10, 10, C.blue)  # (blue, not green: it means picked, not right)
	line(3, 6, 5, 8, C.white)
	line(5, 8, 9, 3, C.white)
	line(3, 5, 5, 7, C.white)
	line(5, 7, 9, 2, C.white)
	icon("done")
	canvas(12, 12)
	rect(1, 1, 10, 10, C.paper)
	icon("todo")
	# --- stars, 14x13: reviews, and how the day went
	var star := ["......##......", ".....####.....", ".....####.....", "....######....", "##############", ".############.", "..##########..",
		"...########...", "...########...", "..##########..", "..####..####..", ".###......###.", ".#..........#."]
	for full in [true, false]:
		canvas(16, 15)
		for y in star.size():
			for x in 14:
				if star[y][x] == "#":
					px(x + 1, y + 1, C.yellow if full else C.grey_l)
		icon("star" if full else "star_empty")


# =====================================================================================================
# the title screen: the street, your shop, and the logo
# =====================================================================================================

## 5x7 letters, for signs and the logo (the only words that live in the art).
const GLYPHS := {
	"P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
	"R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
	"I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
	"N": ["#...#", "##..#", "##..#", "#.#.#", "#..##", "#..##", "#...#"],
	"T": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
	"S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
	"H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
	"M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"&": [".##..", "#..#.", "#..#.", ".##..", "#.#.#", "#..#.", ".##.#"],
}


func words(x: int, y: int, text: String, k: int, c: Color, bold := 0) -> void:
	for ch in text:
		if GLYPHS.has(ch):
			for r in 7:
				for q in 5:
					if GLYPHS[ch][r][q] == "#":
						rect(x + q * k, y + r * k, k + bold, k + bold, c)
		x += 6 * k


## Puts a sprite that's already been made onto this one.
func paste(name: String, x: int, y: int, from := Rect2i()) -> void:
	var other := Image.load_from_file(ProjectSettings.globalize_path("res://art/%s.png" % name))
	var r := from if from.size != Vector2i.ZERO else Rect2i(Vector2i.ZERO, other.get_size())
	img.blend_rect(other, r, Vector2i(x, y))


func bricks(x: int, y: int, w: int, h: int, c: Color, mortar: Color) -> void:
	rect(x, y, w, h, c)
	for r in range(0, h, 4):
		hl(x, y + r + 3, w, mortar)
		for q in range(4 if (r / 4) % 2 == 0 else 0, w, 8):
			vl(x + q, y + r, mini(3, h - r), mortar)


## A sash window: lit (someone's up) or dark.
func window(x: int, y: int, w: int, h: int, lit: bool) -> void:
	rect(x - 2, y - 2, w + 4, h + 4, C.white)
	rect(x - 3, y + h + 2, w + 6, 2, C.grey_l)
	rect(x, y, w, h, C.yellow if lit else C.blue_d)
	if lit:
		rect(x, y, 4, h, C.orange_l)
		rect(x + w - 4, y, 4, h, C.orange_l)
	else:
		line(x + 3, y + w - 4, x + w - 5, y + 4, C.blue)
		line(x + 5, y + w - 4, x + w - 3, y + 4, C.blue)
	hl(x, y + h / 2, w, C.white)


func title() -> void:
	shop_front()
	house("title_house_a", 132, 124, C.wood_p, C.wood_p.lerp(C.wood_l, 0.5), C.teal, [true, false, false])
	house("title_house_b", 112, 142, C.teal, C.teal_d, C.orange, [false, true])
	# far-off rooftops, one flat color
	canvas(160, 64)
	var far := C.blue_l.lerp(C.purple_l, 0.45)
	for b in [[0, 26, 26], [24, 12, 22], [46, 34, 30], [74, 18, 18], [92, 28, 34], [124, 6, 14], [138, 24, 22]]:
		rect(b[0], b[1], b[2], 64 - b[1], far)
		for yy in range(b[1] + 5, 60, 7):
			for xx in range(b[0] + 4, b[0] + b[2] - 4, 6):
				if (xx * 3 + yy) % 5 != 0:
					rect(xx, yy, 2, 3, far.lerp(C.yellow_l, 0.45))
	save("title_skyline")
	canvas(64, 22)
	for e in [[18, 14, 14, 7], [32, 9, 14, 9], [46, 14, 14, 7]]:
		ellipse(e[0], e[1], e[2], e[3], C.white)
	rect(8, 16, 48, 5, C.white)
	for x in range(8, 56):
		if img.get_pixel(x, 19).a > 0.5:
			px(x, 19, C.grey_l)
			px(x, 20, C.grey_l)
	save("title_cloud")
	canvas(20, 76)
	rect(9, 14, 3, 58, C.dark)
	rect(6, 70, 9, 5, C.dark)
	rect(4, 4, 13, 11, C.yellow_l)
	rect(3, 2, 15, 3, C.dark)
	rect(4, 14, 13, 2, C.dark)
	outline()
	save("title_lamp")
	canvas(48, 64)
	rect(21, 40, 6, 22, C.wood_d)
	ellipse(24, 24, 21, 20, C.green)
	ellipse(17, 17, 10, 9, C.green_l)
	ellipse(33, 32, 9, 8, C.green_d)
	outline()
	save("title_tree")
	# the logo: white letters, so the game can lay them down one ink at a time
	canvas(300, 80)
	words(0, 0, "PRINT SHOP", 5, C.white, 2)
	words(0, 42, "SIM", 5, C.white, 2)
	save("title_logo")


## Next door: a plain building with its shutters down.
func house(name: String, w: int, h: int, wall: Color, mortar: Color, trim: Color, lit: Array) -> void:
	canvas(w, h)
	bricks(4, 8, w - 8, h - 8, wall, mortar)
	rect(1, 1, w - 2, 7, trim)
	hl(1, 1, w - 2, trim.lerp(C.white, 0.4))
	var gap := (w - 8) / lit.size()
	for i in lit.size():
		window(4 + i * gap + gap / 2 - 9, 20, 18, 24, lit[i])
	rect(10, h - 62, w - 20, 8, trim)
	for x in range(10, w - 10, 8):
		rect(x, h - 54, 4, 4, trim)
	rect(14, h - 46, w - 28, 45, C.grey)
	for y in range(h - 44, h - 2, 4):
		hl(14, y, w - 28, C.grey_d)
	rect(w / 2 - 4, h - 7, 8, 3, C.dark)
	outline()
	save(name)


func shop_front() -> void:
	canvas(212, 162)
	var mortar: Color = C.red_d.lerp(C.ink, 0.35)
	bricks(5, 10, 202, 151, C.red_d, mortar)
	# the roof edge
	rect(1, 1, 210, 9, C.wood_l)
	hl(1, 1, 210, C.wood_p)
	hl(1, 9, 210, C.wood_d)
	for x in range(6, 206, 10):
		rect(x, 6, 5, 3, C.wood)
	for i in 3:
		window(26 + i * 68, 19, 24, 24, i == 1)
	# the sign
	rect(10, 52, 192, 24, C.ink)
	rect(12, 54, 188, 20, C.blue_d)
	frame(13, 55, 186, 18, C.blue)
	words(35, 58, "PRINT & SHIP", 2, C.yellow_l)
	# the shop window, and what's in it
	rect(13, 94, 108, 58, C.wood_d)
	rect(16, 97, 102, 52, C.yellow_l)
	rect(16, 134, 102, 15, C.wood_l)
	hl(16, 134, 102, C.wood)
	paste("printer", 18, 92 + 4)
	rect(76, 102, 22, 16, C.white)
	frame(76, 102, 22, 16, C.dark)
	rect(79, 105, 16, 5, C.teal)
	rect(79, 111, 16, 4, C.orange)
	paste("plant", 101, 120)
	rect(74, 131, 26, 4, C.wood)
	rect(74, 135, 26, 14, C.wood_d)
	paste("register", 72, 110)
	rect(66, 97, 2, 52, C.wood_d)
	line(20, 124, 44, 100, C.white)
	line(22, 124, 46, 100, C.white)
	# the door
	rect(132, 92, 40, 69, C.wood_d)
	rect(135, 95, 34, 66, C.wood)
	rect(139, 99, 26, 40, C.blue_l)
	line(142, 134, 160, 104, C.white)
	line(144, 134, 162, 104, C.white)
	rect(139, 144, 26, 12, C.wood_d)
	rect(162, 141, 3, 5, C.yellow)
	# a poster by the door
	rect(180, 100, 22, 30, C.paper)
	rect(182, 102, 18, 14, C.purple)
	rect(184, 106, 14, 2, C.white)
	rect(184, 110, 9, 2, C.yellow)
	hl(183, 120, 16, C.grey)
	hl(183, 123, 12, C.grey)
	# stone along the bottom
	for r in [[5, 9], [121, 11], [172, 35]]:
		rect(r[0], 152, r[1], 9, C.grey_d)
		hl(r[0], 152, r[1], C.grey)
	rect(14, 152, 107, 9, C.grey_d)
	hl(14, 152, 107, C.grey)
	# the awning
	for i in 20:
		var c: Color = C.red if i % 2 == 0 else C.white
		rect(6 + i * 10, 77, 10, 13, c)
		rect(7 + i * 10, 90, 8, 2, c)
		hl(6 + i * 10, 77, 10, c.lerp(C.white, 0.4))
	hl(6, 88, 200, C.red_d)
	outline()
	save("title_shop")
