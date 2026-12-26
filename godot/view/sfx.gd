class_name Sfx
extends RefCounted
## Every sound: Sfx.play("staple"), Sfx.music("day"). The files are in res://sounds/ (tools/make_sounds.gd makes them).
## A missing one is just quiet. Volumes are in Settings (0 to 10).

const VOICES := 10

static var heard: Array = []  # the last few played, by name (for tests, which run without sound)
static var _players: Array = []
static var _music: AudioStreamPlayer
static var _next := 0
static var _last := {}  # name -> when, so ten things at once don't pile up


static func setup(under: Node) -> void:
	for bus in ["Sfx", "Music"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
	_players.clear()
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		p.process_mode = Node.PROCESS_MODE_ALWAYS  # (the pause menu clicks too)
		under.add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.process_mode = Node.PROCESS_MODE_ALWAYS
	under.add_child(_music)
	set_volumes()


static func set_volumes() -> void:
	for pair in [["Sfx", Settings.sound], ["Music", Settings.music]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i != -1:
			AudioServer.set_bus_mute(i, pair[1] <= 0)
			AudioServer.set_bus_volume_db(i, linear_to_db(pow(maxi(pair[1], 1) / 10.0, 1.6)))


static func play(name: String, pitch := 1.0) -> void:
	heard.append(name)
	if heard.size() > 60:
		heard.pop_front()
	if Game.is_test_run() or _players.is_empty() or not is_instance_valid(_players[0]):
		return
	var now := Time.get_ticks_msec()
	if now - _last.get(name, -1000) < 45:
		return
	_last[name] = now
	var stream := _stream(name)
	if stream == null:
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = stream
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()


## Changes the tune (or keeps going, if it's already that one). "" stops it.
static func music(name: String) -> void:
	if Game.is_test_run() or _music == null or not is_instance_valid(_music):
		return
	var stream := _stream("music_" + name) if name != "" else null
	if _music.stream == stream and _music.playing:
		return
	_music.stop()
	_music.stream = stream
	if stream != null:
		_music.play()


static func _stream(name: String) -> AudioStream:
	var path := "res://sounds/%s.wav" % name
	if not ResourceLoader.exists(path):
		return null
	var s: AudioStream = load(path)
	if s is AudioStreamWAV and name.begins_with("music_") and s.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
	return s
