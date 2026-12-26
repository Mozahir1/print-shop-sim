class_name PersonArt
extends RefCounted
## Draws people. The customers' sheets are made ahead of time (tools/make_art.gd calls this), yours is made in the game
## whenever you change how you look. A look is {skin, hair, style, shirt, pants, apron, extra}: see Looks.

const C := Looks.COLORS


## A sheet of 18x26 cells: frames across (stand, step, step), directions down the sheet (down, up, left, right).
static func sheet(look: Dictionary) -> Image:
	var img := Image.create_empty(54, 104, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for dir in 3:
		for f in 3:
			_draw_person(img, f * 18 + 1, dir * 26 + 1, dir, f, look)
	# right = left, mirrored
	var left := img.get_region(Rect2i(0, 52, 54, 26))
	for f in 3:
		var cell := left.get_region(Rect2i(f * 18, 0, 18, 26))
		cell.flip_x()
		img.blit_rect(cell, Rect2i(0, 0, 18, 26), Vector2i(f * 18, 78))
	_outline(img)
	return img


static var _drawn := {}


## The same, kept: a customer's is drawn the first time you see them.
static func of(look: Dictionary) -> ImageTexture:
	var key := look.hash()
	if not _drawn.has(key):
		if _drawn.size() > 150:
			_drawn.clear()
		_drawn[key] = texture(look)
	return _drawn[key]


static func texture(look: Dictionary) -> ImageTexture:
	return ImageTexture.create_from_image(sheet(look))


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	for yy in range(y, y + h):
		for xx in range(x, x + w):
			_px(img, xx, yy, c)


static func _hl(img: Image, x: int, y: int, w: int, c: Color) -> void:
	_rect(img, x, y, w, 1, c)


static func _vl(img: Image, x: int, y: int, h: int, c: Color) -> void:
	_rect(img, x, y, 1, h, c)


static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for yy in range(int(cy - ry) - 1, int(cy + ry) + 2):
		for xx in range(int(cx - rx) - 1, int(cx + rx) + 2):
			var dx := (xx + 0.5 - cx) / rx
			var dy := (yy + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_px(img, xx, yy, c)


static func _outline(img: Image) -> void:
	var src: Image = img.duplicate()
	var w := img.get_width()
	var h := img.get_height()
	for y in h:
		for x in w:
			if src.get_pixel(x, y).a > 0.5:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n := Vector2i(x, y) + Vector2i(d)
				if n.x >= 0 and n.y >= 0 and n.x < w and n.y < h and src.get_pixelv(n).a > 0.5:
					img.set_pixel(x, y, C.ink)
					break


static func _draw_person(img: Image, ox: int, oy: int, dir: int, f: int, look: Dictionary) -> void:
	var skin: Color = C[look.skin]
	var hair: Color = C[look.hair]
	var shirt: Color = C[look.shirt]
	var shirt_d := shirt.darkened(0.25)
	var pants: Color = C[look.pants]
	var shoe: Color = C.dark
	var has_apron: bool = look.apron != "none"
	var apron: Color = C[look.apron] if has_apron else C.dark
	var apron_d: Color = C.red_d if look.apron == "red" else apron.darkened(0.25)
	var step := 0 if f == 0 else (1 if f == 1 else -1)
	var bob := 0 if f == 0 else -1
	var y0 := oy + bob
	# legs and shoes
	if dir == 2:
		# side view: front and back leg
		_rect(img, ox + 6 + step, oy + 17, 3, 5, pants)
		_rect(img, ox + 7 - step, oy + 17, 3, 5, pants.darkened(0.2))
		_rect(img, ox + 6 + step, oy + 22, 4, 2, shoe)
		_rect(img, ox + 7 - step, oy + 22, 3, 2, shoe)
	else:
		var l := maxi(0, step)
		var r := maxi(0, -step)
		_rect(img, ox + 5, oy + 17, 3, 5 - l, pants)
		_rect(img, ox + 8, oy + 17, 3, 5 - r, pants)
		_rect(img, ox + 5, oy + 22 - l, 3, 2, shoe)
		_rect(img, ox + 8, oy + 22 - r, 3, 2, shoe)
	# body
	if dir == 2:
		_rect(img, ox + 5, y0 + 10, 6, 7, shirt)
		_vl(img, ox + 10, y0 + 10, 7, shirt_d)
		# one arm, swinging
		_rect(img, ox + 7 - step, y0 + 11, 2, 4, shirt_d)
		_rect(img, ox + 7 - step, y0 + 15, 2, 1, skin)
		if has_apron:
			_rect(img, ox + 5, y0 + 11, 2, 7, apron)
	else:
		_rect(img, ox + 4, y0 + 10, 8, 7, shirt)
		_vl(img, ox + 11, y0 + 10, 7, shirt_d)
		_hl(img, ox + 4, y0 + 16, 8, shirt_d)
		_rect(img, ox + 3, y0 + 11 + maxi(0, step), 1, 4, shirt_d)
		_rect(img, ox + 12, y0 + 11 + maxi(0, -step), 1, 4, shirt_d)
		_px(img, ox + 3, y0 + 15 + maxi(0, step), skin)
		_px(img, ox + 12, y0 + 15 + maxi(0, -step), skin)
		if has_apron and dir == 0:
			_rect(img, ox + 5, y0 + 11, 6, 8, apron)
			_vl(img, ox + 5, y0 + 10, 1, apron)
			_vl(img, ox + 10, y0 + 10, 1, apron)
			_hl(img, ox + 6, y0 + 13, 4, apron_d)
		elif has_apron:
			_hl(img, ox + 4, y0 + 13, 8, apron)
		if dir == 0 and not has_apron and look.get("top", "plain") == "plain":
			_px(img, ox + 7, y0 + 10, shirt_d)
			_px(img, ox + 8, y0 + 10, shirt_d)
	_top(img, ox, y0, dir, look, shirt, shirt_d)
	# head
	if dir == 2:
		_rect(img, ox + 5, y0 + 2, 7, 8, skin)
		_px(img, ox + 4, y0 + 6, skin)
		_px(img, ox + 6, y0 + 6, C.ink)
		_vl(img, ox + 11, y0 + 3, 6, skin.darkened(0.12))
	else:
		_rect(img, ox + 4, y0 + 2, 8, 8, skin)
		_vl(img, ox + 11, y0 + 3, 6, skin.darkened(0.12))
		if dir == 0:
			_px(img, ox + 6, y0 + 6, C.ink)
			_px(img, ox + 9, y0 + 6, C.ink)
			_px(img, ox + 5, y0 + 8, skin.lerp(C.red_l, 0.35))
			_px(img, ox + 10, y0 + 8, skin.lerp(C.red_l, 0.35))
	_hair(img, ox, y0, dir, look.style, hair)
	_extra(img, ox, y0, dir, look, hair)


static func _hair(img: Image, ox: int, y0: int, dir: int, style: int, hair: Color) -> void:
	var hi := hair.lightened(0.25)
	match style:
		0:  # short
			_rect(img, ox + 4, y0 + 1, 8, 3, hair)
			if dir == 1:
				_rect(img, ox + 4, y0 + 1, 8, 7, hair)
			elif dir == 2:
				_rect(img, ox + 7, y0 + 1, 5, 6, hair)
			else:
				_vl(img, ox + 4, y0 + 3, 2, hair)
				_vl(img, ox + 11, y0 + 3, 2, hair)
		1:  # long
			_rect(img, ox + 4, y0 + 1, 8, 3, hair)
			if dir == 1:
				_rect(img, ox + 3, y0 + 1, 10, 11, hair)
			elif dir == 2:
				_rect(img, ox + 7, y0 + 1, 5, 10, hair)
			else:
				_rect(img, ox + 3, y0 + 2, 2, 9, hair)
				_rect(img, ox + 11, y0 + 2, 2, 9, hair)
		2:  # big and round
			_ellipse(img, ox + 8, y0 + 3, 5.5, 3.5, hair)
			if dir == 1:
				_ellipse(img, ox + 8, y0 + 5, 5.5, 5, hair)
			elif dir == 2:
				_ellipse(img, ox + 10, y0 + 4, 3.5, 4.5, hair)
		3:  # ponytail
			_rect(img, ox + 4, y0 + 1, 8, 3, hair)
			if dir == 1:
				_rect(img, ox + 4, y0 + 1, 8, 6, hair)
				_rect(img, ox + 7, y0 + 7, 2, 6, hair)
				_hl(img, ox + 7, y0 + 7, 2, C.red)
			elif dir == 2:
				_rect(img, ox + 7, y0 + 1, 5, 4, hair)
				_rect(img, ox + 12, y0 + 4, 2, 6, hair)
				_vl(img, ox + 12, y0 + 4, 1, C.red)
			else:
				_vl(img, ox + 4, y0 + 3, 2, hair)
				_vl(img, ox + 11, y0 + 3, 2, hair)
				_vl(img, ox + 12, y0 + 5, 5, hair)
		4:  # mohawk
			if dir == 2:
				_rect(img, ox + 5, y0, 7, 3, hair)
				_rect(img, ox + 11, y0 + 3, 2, 3, hair)
			else:
				_rect(img, ox + 7, y0, 2, 8 if dir == 1 else 4, hair)
		5:  # none
			return
		6:  # a bun on top
			_rect(img, ox + 4, y0 + 1, 8, 3, hair)
			_rect(img, ox + 6, y0 - 1, 4, 2, hair)
			if dir == 1:
				_rect(img, ox + 4, y0 + 1, 8, 6, hair)
			elif dir == 2:
				_rect(img, ox + 7, y0 + 1, 5, 5, hair)
			else:
				_vl(img, ox + 4, y0 + 3, 3, hair)
				_vl(img, ox + 11, y0 + 3, 3, hair)
		7:  # to the chin
			_rect(img, ox + 4, y0 + 1, 8, 3, hair)
			if dir == 1:
				_rect(img, ox + 3, y0 + 2, 10, 7, hair)
			elif dir == 2:
				_rect(img, ox + 7, y0 + 1, 6, 8, hair)
			else:
				_rect(img, ox + 3, y0 + 2, 2, 7, hair)
				_rect(img, ox + 11, y0 + 2, 2, 7, hair)
				_hl(img, ox + 5, y0 + 4, 4, hair)
		8:  # only the sides
			if dir == 1:
				_rect(img, ox + 4, y0 + 5, 8, 3, hair)
			elif dir == 2:
				_rect(img, ox + 8, y0 + 4, 4, 3, hair)
			else:
				_vl(img, ox + 4, y0 + 4, 3, hair)
				_vl(img, ox + 11, y0 + 4, 3, hair)
			return
	_hl(img, ox + 6, y0 + 1, 3 if style != 4 else 0, hi)


## What kind of top it is (customers only; yours has the apron).
static func _top(img: Image, ox: int, y0: int, dir: int, look: Dictionary, shirt: Color, shirt_d: Color) -> void:
	var x := ox + (5 if dir == 2 else 4)
	var w := 6 if dir == 2 else 8
	match look.get("top", "plain"):
		"stripes":
			for y in [11, 13, 15]:
				_hl(img, x, y0 + y, w, shirt.lerp(C.white, 0.6))
		"jacket":  # open, with something light underneath
			if dir == 0:
				_rect(img, ox + 7, y0 + 10, 2, 7, C.white)
				_vl(img, ox + 6, y0 + 10, 7, shirt_d)
				_vl(img, ox + 9, y0 + 10, 7, shirt_d)
			_hl(img, x, y0 + 16, w, shirt_d)
		"dress":  # it goes down over the knees
			_rect(img, x, y0 + 17, w, 3, shirt)
			_hl(img, x, y0 + 14, w, shirt_d)
			_hl(img, x, y0 + 19, w, shirt_d)
		"overalls":
			var o: Color = C[look.pants]
			_rect(img, x, y0 + 14, w, 3, o)
			if dir == 0:
				_rect(img, ox + 6, y0 + 12, 4, 3, o)
			if dir != 2:
				_vl(img, ox + 5, y0 + 10, 4, o)
				_vl(img, ox + 10, y0 + 10, 4, o)
			else:
				_vl(img, ox + 7, y0 + 10, 4, o)


## Shades, a cap in the apron's color, or a beard. Customers have a few more.
static func _extra(img: Image, ox: int, y0: int, dir: int, look: Dictionary, hair: Color) -> void:
	match look.get("extra", "none"):
		"glasses":  # dark ones, with a glint
			if dir == 0:
				_hl(img, ox + 4, y0 + 5, 8, C.ink)
				_rect(img, ox + 5, y0 + 5, 2, 3, C.ink)
				_rect(img, ox + 9, y0 + 5, 2, 3, C.ink)
				_px(img, ox + 5, y0 + 6, C.blue_l)
				_px(img, ox + 9, y0 + 6, C.blue_l)
			elif dir == 2:
				_hl(img, ox + 5, y0 + 5, 6, C.ink)
				_rect(img, ox + 5, y0 + 5, 2, 3, C.ink)
				_px(img, ox + 5, y0 + 6, C.blue_l)
		"specs":  # clear ones
			if dir == 0:
				for x in [5, 9]:
					_hl(img, ox + x, y0 + 5, 2, C.grey_d)
					_hl(img, ox + x, y0 + 7, 2, C.grey_d)
				_hl(img, ox + 7, y0 + 6, 2, C.grey_d)
			elif dir == 2:
				_hl(img, ox + 5, y0 + 5, 3, C.grey_d)
				_hl(img, ox + 5, y0 + 7, 2, C.grey_d)
		"hat":  # with a brim all the way round
			var felt: Color = C[look.pants].lightened(0.15)
			_rect(img, ox + 5, y0 - 1, 6, 4, felt)
			_hl(img, ox + 5, y0 + 2, 6, C[look.shirt])
			_hl(img, ox + 2, y0 + 3, 12, felt.darkened(0.2))
		"scarf":
			var wool: Color = C[look.shirt].lerp(C.yellow, 0.65)
			_rect(img, ox + (5 if dir == 2 else 4), y0 + 10, 7 if dir == 2 else 8, 2, wool)
			if dir == 0:
				_rect(img, ox + 9, y0 + 12, 2, 3, wool.darkened(0.15))
		"headband":
			_hl(img, ox + 4, y0 + 3, 8, C[look.shirt].lightened(0.2))
		"cap":
			var c: Color = C[look.apron if look.apron != "none" else look.shirt]
			var brim := c.darkened(0.3)
			if dir == 2:
				_rect(img, ox + 5, y0, 8, 4, c)
				_hl(img, ox + 2, y0 + 4, 7, brim)
			else:
				_rect(img, ox + 4, y0, 8, 4 if dir == 0 else 5, c)
				if dir == 0:
					_hl(img, ox + 3, y0 + 4, 10, brim)
		"beard":
			if dir == 0:
				_rect(img, ox + 4, y0 + 8, 8, 3, hair)
				_vl(img, ox + 4, y0 + 7, 1, hair)
				_vl(img, ox + 11, y0 + 7, 1, hair)
				_hl(img, ox + 7, y0 + 8, 2, hair.darkened(0.4))
			elif dir == 2:
				_rect(img, ox + 5, y0 + 8, 5, 3, hair)
