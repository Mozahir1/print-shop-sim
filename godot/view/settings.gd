class_name Settings
extends RefCounted
## What the player's set up on this computer (not part of a shop's save): full screen, and how loud things are.

static var fullscreen := false
static var sound := 7  # 0 to 10
static var music := 5


static func _path() -> String:
	return "user://test_settings.cfg" if Game.is_test_run() else "user://settings.cfg"


static func load_saved() -> void:
	var f := ConfigFile.new()
	if f.load(_path()) == OK:
		fullscreen = f.get_value("screen", "full", false)
		sound = clampi(f.get_value("sound", "effects", sound), 0, 10)
		music = clampi(f.get_value("sound", "music", music), 0, 10)
	if fullscreen:
		_apply()


static func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_apply()
	_save()


## which: "sound" or "music".
static func set_volume(which: String, to: int) -> void:
	if which == "music":
		music = clampi(to, 0, 10)
	else:
		sound = clampi(to, 0, 10)
	Sfx.set_volumes()
	_save()


static func _save() -> void:
	var f := ConfigFile.new()
	f.set_value("screen", "full", fullscreen)
	f.set_value("sound", "effects", sound)
	f.set_value("sound", "music", music)
	f.save(_path())


static func _apply() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


## Volume and screen controls, for the title's options and the pause menu alike: rows of [-] ||||| [+].
static func controls(buttons: Dictionary) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	for which in ["sound", "music"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var name := Label.new()
		name.text = {"sound": "Sound", "music": "Music"}[which]
		name.custom_minimum_size = Vector2(86, 0)
		name.add_theme_font_size_override("font_size", 19)
		name.add_theme_color_override("font_color", Color("#f2efe6"))
		row.add_child(name)
		var pips := HBoxContainer.new()
		pips.add_theme_constant_override("separation", 3)
		for i in 10:
			var pip := ColorRect.new()
			pip.custom_minimum_size = Vector2(11, 20)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pips.add_child(pip)
		var show := func():
			var now: int = music if which == "music" else sound
			for i in 10:
				pips.get_child(i).color = Color("#f2cf5b") if i < now else Color("#5a4e66")
		show.call()
		for by in [-1, 1]:
			var b := Button.new()
			b.text = "-" if by < 0 else "+"
			b.custom_minimum_size = Vector2(44, 40)
			b.add_theme_font_size_override("font_size", 20)
			Art.style_button(b, Color("#5a4e66"))
			b.focus_mode = Control.FOCUS_NONE
			b.pressed.connect(func():
				set_volume(which, (music if which == "music" else sound) + by)
				show.call())
			buttons["%s%s" % [which, b.text]] = b
			row.add_child(b)
			if by < 0:
				row.add_child(pips)
		v.add_child(row)
	var full := Button.new()
	full.text = "Full screen: %s" % ("on" if fullscreen else "off")
	full.custom_minimum_size = Vector2(0, 44)
	full.add_theme_font_size_override("font_size", 18)
	full.focus_mode = Control.FOCUS_NONE
	Art.style_button(full, Color("#5a4e66"))
	full.pressed.connect(func():
		set_fullscreen(not fullscreen)
		full.text = "Full screen: %s" % ("on" if fullscreen else "off"))
	buttons["fullscreen"] = full
	v.add_child(full)
	return v
