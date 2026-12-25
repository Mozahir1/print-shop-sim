class_name Settings
extends RefCounted
## What the player's set up on this computer (not part of a shop's save): just full screen, so far.


static var fullscreen := false


static func _path() -> String:
	return "user://test_settings.cfg" if Game.is_test_run() else "user://settings.cfg"


static func load_saved() -> void:
	var f := ConfigFile.new()
	if f.load(_path()) == OK:
		fullscreen = f.get_value("screen", "full", false)
	if fullscreen:
		_apply()


static func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_apply()
	var f := ConfigFile.new()
	f.set_value("screen", "full", on)
	f.save(_path())


static func _apply() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
