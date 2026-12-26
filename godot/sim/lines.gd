class_name Lines
extends RefCounted
## All text lives in data/*.json as tagged lines: { "moment": "request", "request": "ship", "text": "..." }.
## A line fits when every tag it has matches the situation; the most specific fitting lines win, and n picks
## among them, so the same situation always gets the same line. (Port of client/src/sim/lines.ts.)

const NOT_TAGS := ["moment", "text", "subject"]

static var _cache := {}
static var _rx_fill: RegEx
static var _rx_tidy: RegEx


## A data file, parsed (whole-number floats turned back into ints).
static func data(name: String) -> Variant:
	if not _cache.has(name):
		var f := FileAccess.open("res://data/%s.json" % name, FileAccess.READ)
		if f == null:
			push_error("Missing data file: %s" % name)
			return {}
		_cache[name] = ints(JSON.parse_string(f.get_as_text()))
	return _cache[name]


static func pool(name: String) -> Array:
	return data(name).get("lines", [])


## JSON numbers come back as floats: whole ones go back to ints so ids and counts compare and print cleanly.
static func ints(v: Variant) -> Variant:
	if v is float and v == floor(v) and absf(v) < 9.0e15:
		return int(v)
	if v is Array:
		var out := []
		for x in v:
			out.append(ints(x))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = ints(v[k])
		return out
	return v


static func pick_line(lines: Array, moment: String, ctx: Dictionary = {}, n: int = 0) -> Dictionary:
	var best: Array = []
	var best_score := -1
	for line in lines:
		if line.get("moment", "") != moment:
			continue
		var tags: Array = []
		for k in line:
			if k in NOT_TAGS:
				continue
			if k == "speaker" and not ctx.has("speaker"):
				continue
			tags.append(k)
		var ok := true
		for k in tags:
			if ctx.get(k) == null or str(ctx[k]) != str(line[k]):
				ok = false
				break
		if not ok:
			continue
		if tags.size() > best_score:
			best = [line]
			best_score = tags.size()
		elif tags.size() == best_score:
			best.append(line)
	if best.is_empty():
		push_warning("No line for %s %s" % [moment, ctx])
		return {"moment": moment, "text": "..."}
	return best[absi(n) % best.size()]


static func say(lines: Array, moment: String, ctx: Dictionary = {}, n: int = 0, vars: Dictionary = {}) -> String:
	return fill(pick_line(lines, moment, ctx, n).get("text", ""), vars)


## Fills {placeholders}.
static func fill(text: String, vars: Dictionary) -> String:
	if _rx_fill == null:
		_rx_fill = RegEx.create_from_string("\\{(\\w+)\\}")
		_rx_tidy = RegEx.create_from_string("\\b([A-Z])\\.\\.")
	var out := text
	for m in _rx_fill.search_all(text):
		var k := m.get_string(1)
		if vars.has(k):
			out = out.replace(m.get_string(0), str(vars[k]))
	return tidy(out)


## "Dana R." at the end of a sentence, not "Dana R..".
static func tidy(text: String) -> String:
	if _rx_tidy == null:
		_rx_tidy = RegEx.create_from_string("\\b([A-Z])\\.\\.")
	return _rx_tidy.sub(text, "$1.", true)


static func money(cents: int) -> String:
	var sign := "-" if cents < 0 else ""
	var c := absi(cents)
	var dollars := c / 100
	var s := str(dollars)
	var with_commas := ""
	while s.length() > 3:
		with_commas = "," + s.substr(s.length() - 3) + with_commas
		s = s.substr(0, s.length() - 3)
	return "%s$%s%s.%02d" % [sign, s, with_commas, c % 100]


## The wall clock: 9:00 AM plus this many ticks.
static func clock(t: float) -> String:
	var total := int(floor(t * Cfg.CLOCK_MINUTES + 0.001)) + Cfg.OPEN_HOUR * 60
	var h := (total / 60) % 24
	var m := total % 60
	var ampm := "AM" if h < 12 else "PM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, m, ampm]


static func plural(n: int, one: String, many: String = "") -> String:
	if many == "":
		many = one + "s"
	return "%d %s" % [n, one if n == 1 else many]
