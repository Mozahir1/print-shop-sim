extends SceneTree
## Makes every sound in godot/sounds/ from code, then quits.
##   godot --headless --script res://tools/make_sounds.gd && godot --headless --import
## To swap in a recorded one, overwrite the WAV (same name) and drop it from this list.

const RATE := 22050

var buf: PackedFloat32Array
var made: Array = []
var noise_state := 1


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://sounds"))
	effects()
	music_day()
	music_title()
	print("made %d sounds: %s" % [made.size(), ", ".join(made)])
	quit()


# ---------- the synth ----------

func start(seconds: float) -> void:
	buf = PackedFloat32Array()
	buf.resize(int(seconds * RATE))


func noise() -> float:
	noise_state = (noise_state * 1103515245 + 12345) & 0x7FFFFFFF
	return (noise_state >> 8) / float(0x7FFFFF) * 2.0 - 1.0


## A note: at seconds, hz (sliding to hz2), how long it takes to fade, how loud, and its overtones [[times hz, loud]].
func tone(at: float, hz: float, fade: float, loud: float, over: Array = [[1.0, 1.0]], hz2 := -1.0, attack := 0.004) -> void:
	var from := int(at * RATE)
	var n := mini(int(fade * 5.0 * RATE), buf.size() - from)
	var phase := 0.0
	for i in n:
		var s := i / float(RATE)
		var f := hz if hz2 < 0.0 else lerpf(hz, hz2, minf(1.0, s / (fade * 2.0)))
		phase += f / RATE
		var env := minf(1.0, s / attack) * exp(-s / fade)
		var v := 0.0
		for o in over:
			v += sin(phase * TAU * o[0]) * o[1]
		buf[from + i] += v * env * loud


## Noise through a filter that keeps what's below low (and drops what's below high).
func hiss(at: float, seconds: float, loud: float, low: float, high := 0.0, attack := 0.003, shape := 1.0) -> void:
	var from := int(at * RATE)
	var n := mini(int(seconds * RATE), buf.size() - from)
	var a := 1.0 - exp(-TAU * low / RATE)
	var b := 1.0 - exp(-TAU * high / RATE)
	var y := 0.0
	var z := 0.0
	for i in n:
		var s := i / float(RATE)
		y += (noise() - y) * a
		z += (y - z) * b
		buf[from + i] += (y - z) * minf(1.0, s / attack) * pow(1.0 - float(i) / n, shape) * loud


func save(name: String, peak := 0.7, loop := false) -> void:
	var most := 0.0001
	for v in buf:
		most = maxf(most, absf(v))
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	var fade := 0 if loop else mini(200, buf.size())
	for i in buf.size():
		var v := buf[i] / most * peak
		if i >= buf.size() - fade:
			v *= float(buf.size() - i) / fade  # (no click at the end)
		bytes.encode_s16(i * 2, int(clampf(v, -1, 1) * 32000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.save_to_wav(ProjectSettings.globalize_path("res://sounds/%s.wav" % name))
	made.append(name)


const BELL := [[1.0, 1.0], [2.0, 0.35], [3.01, 0.18]]
const WOOD := [[1.0, 1.0], [2.7, 0.3]]


# ---------- effects ----------

func effects() -> void:
	start(0.05)
	tone(0, 900, 0.008, 1.0, WOOD, 500)
	save("click", 0.35)
	start(0.07)
	hiss(0, 0.06, 1.0, 700, 80, 0.004, 3.0)
	save("step", 0.4)
	start(1.1)  # the shop door
	tone(0, 1319, 0.22, 1.0, BELL)
	tone(0.16, 1047, 0.28, 0.9, BELL)
	save("door", 0.45)
	start(0.7)  # the register
	hiss(0, 0.04, 0.7, 4000, 800)
	tone(0.05, 1568, 0.05, 0.6, BELL)
	tone(0.12, 2093, 0.18, 1.0, BELL)
	save("paid", 0.45)
	start(1.0)
	for i in 4:
		tone(i * 0.07, [1047, 1319, 1568, 2093][i], 0.16, 0.8, BELL)
	save("tip", 0.5)
	start(0.8)
	for i in 3:
		tone(i * 0.06, [784, 988, 1175][i], 0.2, 0.8, BELL)
	save("perfect", 0.5)
	start(0.35)
	tone(0, 659, 0.08, 1.0, BELL)
	tone(0.05, 784, 0.1, 0.8, BELL)
	save("good", 0.4)
	start(0.4)
	tone(0, 220, 0.09, 1.0, [[1.0, 1.0], [1.5, 0.5], [3.0, 0.2]], 140)
	save("bad", 0.5)
	start(0.22)  # the stapler: down, and back up
	hiss(0, 0.03, 1.0, 3500, 500)
	tone(0, 160, 0.03, 1.0, WOOD)
	hiss(0.09, 0.03, 0.4, 5000, 1500)
	save("staple", 0.7)
	start(0.3)
	tone(0, 110, 0.05, 1.0, WOOD, 60)
	hiss(0, 0.05, 0.4, 1200, 100)
	save("thunk", 0.6)
	start(0.2)
	hiss(0, 0.18, 1.0, 5000, 1800, 0.03)
	save("page", 0.35)
	start(0.16)
	hiss(0, 0.15, 1.0, 6500, 2500, 0.05)
	save("cut", 0.3)
	start(0.14)
	for i in 6:
		hiss(i * 0.02, 0.02, 0.7 + 0.3 * (i % 2), 5000, 900)
	save("peel", 0.35)
	start(0.9)
	hiss(0, 0.85, 1.0, 6000, 2200, 0.06, 1.5)
	save("steam", 0.4)
	start(0.75)  # the shredder, chewing
	for i in 24:
		hiss(i * 0.03, 0.03, 0.7 + 0.3 * (i % 2), 3200, 300)
	tone(0, 95, 0.4, 0.5, [[1.0, 1.0], [2.0, 0.6], [3.0, 0.4]])
	save("shred", 0.45)
	start(0.25)
	hiss(0, 0.02, 1.0, 6000, 1500)
	hiss(0.1, 0.03, 0.8, 4000, 1000)
	save("camera", 0.55)
	start(0.35)  # a hammer on a grommet, a hand on a copier
	tone(0, 420, 0.05, 1.0, [[1.0, 1.0], [2.76, 0.6], [5.4, 0.3]])
	hiss(0, 0.03, 0.8, 3000, 200)
	save("whack", 0.6)
	start(0.5)
	tone(0, 440, 0.12, 1.0, [[1.0, 1.0], [2.0, 0.3]])
	tone(0.16, 349, 0.14, 1.0, [[1.0, 1.0], [2.0, 0.3]])
	save("warn", 0.4)
	start(0.7)  # the truck
	for hz in [294, 370]:
		tone(0, hz, 0.35, 0.5, [[1.0, 1.0], [2.0, 0.5], [3.0, 0.3]], -1.0, 0.03)
	save("truck", 0.3)
	start(0.4)
	tone(0, 880, 0.06, 1.0, BELL)
	tone(0.09, 1175, 0.09, 1.0, BELL)
	save("mail", 0.35)
	start(1.2)
	for i in 5:
		tone(i * 0.09, [523, 659, 784, 1047, 1319][i], 0.25, 0.7, BELL)
	save("level", 0.55)
	start(0.7)
	tone(0, 1047, 0.16, 1.0, BELL)
	tone(0.02, 1568, 0.16, 0.5, BELL)
	save("star", 0.5)
	start(0.8)
	tone(0, 698, 0.15, 1.0, BELL)
	tone(0.12, 880, 0.2, 1.0, BELL)
	save("heart", 0.45)
	start(1.6)
	tone(0, 98, 0.45, 1.0, [[1.0, 1.0], [1.51, 0.5], [2.1, 0.3]], 82)
	hiss(0, 0.08, 0.5, 900, 60)
	save("strike", 0.7)
	start(2.0)  # five o'clock
	for i in 3:
		tone(i * 0.32, 784, 0.4, 1.0, BELL)
	save("closing", 0.45)
	start(2.6)
	for i in 8:
		tone(i * 0.13, [523, 659, 784, 1047, 784, 1047, 1319, 1568][i], 0.3, 0.7, BELL)
	for hz in [523, 659, 784, 1047]:
		tone(1.1, hz, 0.5, 0.5, BELL)
	save("win", 0.6)


# ---------- music: slow chords, a soft lead, and not much else ----------

const KEYS := [[1.0, 1.0], [2.0, 0.22], [3.0, 0.08], [4.0, 0.05]]


static func hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Notes that ring past the end come back in at the start, so the loop has no seam.
func _loop_tail(seconds: float) -> void:
	var n := int(seconds * RATE)
	for i in range(n, buf.size()):
		buf[i - n] += buf[i]
	buf.resize(n)


## chords: [root, [notes above it]], a bar each. lead: [beat, note, loud].
func _tune(bpm: float, chords: Array, lead: Array, drums: float) -> void:
	var beat := 60.0 / bpm
	var bars := chords.size()
	start(bars * 4 * beat + 4.0)
	for b in bars:
		var at := b * 4 * beat
		var root: float = chords[b][0]
		tone(at, hz(root - 12), 0.7, 0.42, [[1.0, 1.0], [2.0, 0.3]], -1.0, 0.012)
		tone(at + 2.5 * beat, hz(root - 12), 0.35, 0.28, [[1.0, 1.0], [2.0, 0.3]], -1.0, 0.012)
		for i in chords[b][1].size():
			var note: float = root + chords[b][1][i]
			tone(at + i * 0.025, hz(note), 0.75, 0.15, KEYS, -1.0, 0.01)
			tone(at + 1.5 * beat + i * 0.02, hz(note), 0.35, 0.09, KEYS, -1.0, 0.01)
			tone(at + 3.0 * beat + i * 0.02, hz(note), 0.35, 0.08, KEYS, -1.0, 0.01)
		if drums > 0.0:
			for k in 8:
				hiss(at + k * beat / 2.0 + (0.03 if k % 2 else 0.0), 0.05, drums * (0.5 if k % 2 else 0.3), 7000, 4000, 0.004, 2.0)
			for k in [0, 2]:
				tone(at + k * beat, 62, 0.07, drums * 1.6, [[1.0, 1.0]], 45)
			for k in [1, 3]:
				hiss(at + k * beat, 0.12, drums * 0.7, 2600, 500, 0.004, 2.5)
	for n in lead:
		tone(n[0] * beat, hz(n[1]), 0.4, n[2] * 0.2, [[1.0, 1.0], [2.0, 0.12], [3.0, 0.05]], -1.0, 0.015)
	_loop_tail(bars * 4 * beat)


func music_day() -> void:
	# F, Dm, Bb, C with sevenths, twice around with a change in the second half.
	var maj7 := [0, 4, 7, 11]
	var min7 := [0, 3, 7, 10]
	var dom := [0, 4, 7, 10]
	var chords := [[53, maj7], [50, min7], [55, min7], [48, dom], [53, maj7], [50, min7], [46, maj7], [48, dom],
		[46, maj7], [45, min7], [50, min7], [55, min7], [46, maj7], [45, min7], [55, min7], [48, dom]]
	var lead := []
	var phrases := [[0, 72, 1.0], [1.5, 69, 0.8], [2, 72, 0.9], [3, 74, 0.9], [4, 77, 1.0], [6, 74, 0.7],
		[8, 70, 1.0], [9.5, 74, 0.8], [10, 72, 0.9], [12, 67, 0.9], [13.5, 70, 0.7], [14.5, 72, 0.7]]
	for p in phrases:
		lead.append([p[0], p[1], p[2]])
		lead.append([p[0] + 16, p[1] if p[0] < 12 else p[1] + 2, p[2] * 0.9])
	for p in [[32, 74, 0.9], [34, 77, 0.8], [36, 76, 0.9], [38, 72, 0.7], [40, 74, 0.9], [41.5, 72, 0.7], [42, 69, 0.8], [44, 70, 0.8],
		[48, 77, 0.9], [50, 74, 0.8], [52, 72, 0.9], [54, 69, 0.7], [56, 70, 0.9], [57.5, 72, 0.7], [58, 74, 0.8], [60, 72, 0.9]]:
		lead.append(p)
	_tune(84.0, chords, lead, 0.1)
	save("music_day", 0.5, true)


func music_title() -> void:
	var maj7 := [0, 4, 7, 11]
	var min7 := [0, 3, 7, 10]
	var chords := [[48, maj7], [45, min7], [53, maj7], [55, [0, 4, 7, 10]], [48, maj7], [52, min7], [53, maj7], [55, [0, 4, 7, 10]]]
	var lead := [[0, 76, 1.0], [2, 79, 0.8], [3, 76, 0.7], [4, 72, 1.0], [7, 74, 0.7], [8, 76, 0.9], [10, 72, 0.8], [12, 74, 1.0],
		[16, 76, 1.0], [18, 79, 0.8], [19, 83, 0.7], [20, 79, 1.0], [23, 76, 0.7], [24, 77, 0.9], [26, 76, 0.8], [28, 74, 1.0], [30, 71, 0.7]]
	_tune(76.0, chords, lead, 0.05)
	save("music_title", 0.5, true)
