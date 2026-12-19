extends SceneTree
## Lays every sprite in art/ out on one big image, scaled up (for checking art). Writes to the path given after --.
func _initialize() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "/tmp/contact.png"
	var scale := 4
	var files := DirAccess.get_files_at("res://art")
	var sheet := Image.create_empty(1400, 1400, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#4a5560"))
	var x := 8
	var y := 8
	var row_h := 0
	for f in files:
		if not f.ends_with(".png"):
			continue
		var im := Image.load_from_file(ProjectSettings.globalize_path("res://art/" + f))
		var w := im.get_width() * scale
		var h := im.get_height() * scale
		if f == "floor_wood.png" or f == "floor_tile.png" or f == "backlot.png" or f == "counter.png":
			var tiled := Image.create_empty(im.get_width() * 4, im.get_height(), false, Image.FORMAT_RGBA8)
			for k in 4:
				tiled.blit_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(k * im.get_width(), 0))
			im = tiled
			w = im.get_width() * scale
		im.resize(w, h, Image.INTERPOLATE_NEAREST)
		if x + w > 1392:
			x = 8
			y += row_h + 8
			row_h = 0
		sheet.blend_rect(im, Rect2i(Vector2i.ZERO, im.get_size()), Vector2i(x, y))
		x += w + 8
		row_h = maxi(row_h, h)
	sheet.save_png(out)
	quit()
