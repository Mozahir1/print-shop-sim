class_name Talk
extends RefCounted
## Makes up a customer: why they came in, how they talk, and what they'd say back. Nothing here is a finished line;
## it's put together from data/stories.json (situations and the words that fill them), data/voices.json (ways of
## talking, by manner and by trait) and data/dialogue.json (the ways to say each detail of an order).
##
## A story's words are chosen once and kept, so the same person's sister, party and goose come up all visit long.
## Everything is a keyed roll, so the same day tells the same stories. `told` (hashes of what was used lately, carried
## from day to day) keeps the same line from coming back until the others have had a turn.

const TOLD_KEEP := 700  # how much is remembered
const REPLIES := ["ask", "joke", "quick"]  # what you can say back

static var _rx_slot: RegEx
static var _rx_start: RegEx
static var _rx_an: RegEx

var key: Array
var told: Array
var words := {}  # what each {slot} turned out to be
var _n := 0


func _init(key_: Array, told_: Array = [], words_: Dictionary = {}) -> void:
	key = key_
	told = told_
	words = words_


# ---------- picking and filling ----------

## One of these: not one that was used lately, or the one used longest ago when they all were.
func pick(options: Array) -> String:
	_n += 1
	var fresh: Array = []
	var oldest: String = str(options[0])
	var oldest_at := told.size()
	for o in options:
		var at := told.rfind(str(o).hash())
		if at == -1:
			fresh.append(o)
		elif at < oldest_at:
			oldest_at = at
			oldest = str(o)
	var got: String = str(fresh[int(Rng.keyed(key + [_n]) * fresh.size())]) if not fresh.is_empty() else oldest
	if options.size() > 1:
		told.append(got.hash())
		if told.size() > TOLD_KEEP:
			told.pop_front()
	return got


## Fills {slots} with this story's words, picking them the first time they come up ({name2} is a different one).
func fill(text: String) -> String:
	var out := text
	for deep in 5:
		var found := _slots().search_all(out)
		if found.is_empty():
			break
		for m in found:
			var slot := m.get_string(1)
			if not words.has(slot):
				words[slot] = _new_word(slot)
			out = out.replace("{%s}" % slot, words[slot])
	return out


func _new_word(slot: String) -> String:
	var all: Dictionary = Lines.data("stories").words
	var base := slot.trim_suffix("2")
	if not all.has(base):
		push_warning("No words for {%s}" % slot)
		return "..."
	if base == slot:
		return fill(pick(all[base]))
	# (a second one: worked out apart from the first, and not the same)
	for i in 6:
		var other := Talk.new(key + [slot, i], told)
		var got := other.fill(other.pick(all[base]))
		if got != words.get(base, ""):
			return got
	return "something else"


static func _slots() -> RegEx:
	if _rx_slot == null:
		_rx_slot = RegEx.create_from_string("\\{(\\w+)\\}")
	return _rx_slot


## Tidies up a finished line: capitals where sentences start, no doubled words or dots.
static func neat(text: String) -> String:
	if _rx_start == null:
		_rx_start = RegEx.create_from_string("(^|[.!?]\"? )(\"?)([a-z])")
		_rx_an = RegEx.create_from_string("\\b([Aa]) (?=[aei]|o(?!ne)|um)")
	var out := text.strip_edges().replace("  ", " ").replace("just just", "just").replace("Just just", "Just").replace("..\"", ".\"")
	out = _rx_an.sub(Lines.tidy(out), "$1n ", true)
	for m in _rx_start.search_all(out):
		var at := m.get_start(3)
		var initial := m.get_start(1) >= 2 and out[m.get_start(1)] == "." and out[m.get_start(1) - 2] == " " and out[m.get_start(1) - 1] == out[m.get_start(1) - 1].to_upper()
		if not initial:  # ("Dana R. is here" stays as it is)
			out = out.substr(0, at) + out[at].to_upper() + out.substr(at + 1)
	return out


static func plural(item: String) -> String:
	if item.ends_with("s"):
		return item
	if item.ends_with("ch") or item.ends_with("sh"):
		return item + "es"
	if item.ends_with("y") and not item[item.length() - 2] in "aeiou":
		return item.left(-1) + "ies"
	return item + "s"


static func a(item: String) -> String:
	return ("an " if item[0].to_lower() in "aeiou" else "a ") + item


# ---------- a whole customer ----------

static func voice(id: String) -> Dictionary:
	var all: Dictionary = Lines.data("voices")
	return all.traits[id] if all.traits.has(id) else all.manners.get(id, all.manners.plain)


## The ways this person might put something. Their manner and their traits all have a say, the stronger traits more
## often: someone shy and a bit cheap sounds shy most of the time and cheap now and then. `because` are traits that
## are the reason for saying it at all ("no" to the copier), so if they have one, that's the one talking.
static func ways(key_: Array, nature: Dictionary, what: String, because: Array = []) -> Array:
	for t in Person.strongest(nature):
		if t in because:
			return voice(t)[what]
	var who := {nature.manner: 0.6}
	for t in nature.traits:
		who[t] = float(nature.traits[t])
	return voice(Rng.weighted(Rng.keyed(key_ + ["who-says", what]), who))[what]


## Whose taste they have in small talk: their strongest trait's, if it's plain to see, or else their manner's.
static func taste(nature: Dictionary) -> Dictionary:
	var top := Person.strongest(nature)
	return voice(top[0] if not top.is_empty() and Person.much(nature, top[0]) >= 0.34 else nature.manner)


## What gives their traits away, said as strongly as they feel it: the main one, and any other that's plain to see.
func hints(nature: Dictionary) -> String:
	var all: Dictionary = Lines.data("voices").hints
	var out := []
	for t in Person.strongest(nature):
		var much := Person.much(nature, t)
		if out.is_empty() or (out.size() == 1 and much >= 0.34):
			out.append(fill(pick(all[t][Person.level(much)])))
	return " ".join(out) if not out.is_empty() else fill(pick(voice(nature.manner).tag))


## Everything about why this person is here, or {} for the kinds of visit that have no story of their own.
## `back` is someone you've met (Game.faces): they start with how the last thing went.
static func story(key_: Array, kind: String, nature: Dictionary, told_: Array, back: Dictionary = {}) -> Dictionary:
	var all: Array = Lines.data("stories").stories.filter(func(s): return s.items.has(kind) and s.id != back.get("story", ""))
	if all.is_empty():
		return {}
	var t := Talk.new(key_, told_)
	var id := t.pick(all.map(func(s): return s.id))
	var s: Dictionary = Cfg.entry(all, id)
	var v := taste(nature)
	var item: String = t.fill(s.items[kind])
	var hello := t.fill(t.pick(ways(key_, nature, "hello")))
	if not back.is_empty():
		var last: String = back.again if back.get("work", "") != "sloppy" else t.pick(Lines.data("voices").again_sloppy)
		hello = "%s %s Anyway." % [t.pick(Lines.data("voices").again), last]
	var open := t.fill(t.pick(s.why))
	var tag := t.hints(nature)
	var qa: Array = _pair(t, s.ask)
	var out := {
		"id": id, "item": item, "hello": neat(hello), "why": neat(open), "tag": neat(tag),
		"ask": neat(qa[0]), "joke": neat(t.fill(t.pick(s.joke))), "quick": t.pick(Lines.data("stories").quick),
		"likes": v.likes, "bye": neat(t.fill(t.pick(s.bye))),
		"again": neat(t.fill(t.pick(s.again))) if s.has("again") else "",
		"thing": t.fill(s.get("thing", "")), "who": t.fill("{who}"), "back": not back.is_empty(),
	}
	for r in REPLIES:
		out["re_" + r] = neat(t.fill(t.pick(v.react[r]).replace("{answer}", qa[1])))
	out["review"] = {}
	for stars in ["good", "ok"]:
		t.words["items"] = plural(item)
		t.words["bye"] = out.bye
		out.review[stars] = neat(t.fill(t.pick(Lines.data("stories").review[stars])))
	return out


static func _pair(t: Talk, pairs: Array) -> Array:
	var q := t.pick(pairs.map(func(p): return p[0]))
	for p in pairs:
		if p[0] == q:
			return [t.fill(q), t.fill(p[1])]
	return [t.fill(pairs[0][0]), t.fill(pairs[0][1])]


# ---------- the order, in their words ----------

## The details of a request: [[field, words], ...]. The words are pieces of a sentence ("on both sides"); the same
## pieces go in what they say and beside the rows of the order form, so the two always agree.
static func details(key_: Array, fields: Array, keys: Dictionary, vars: Dictionary, hurried := false) -> Array:
	var say: Dictionary = Lines.data("dialogue").say
	var out := []
	for f in fields:
		var options: Array = say[f].get(keys.get(f, "any"), say[f].values()[0])
		if hurried:
			options = options.filter(func(w): return not UNHURRIED.any(func(u): return w.begins_with(u)))
		out.append([f, Lines.fill(options[int(Rng.keyed(key_ + ["say", f]) * options.size())], vars)])
	return out


## Those details as a few sentences, said the way this person talks.
static func sentences(key_: Array, nature: Dictionary, said: Array, who := "my cousin") -> Array:
	var bits: Array = said.filter(func(x): return not x[0] in WHOLE).map(func(x): return x[1])
	var out := []
	if not bits.is_empty():
		# (how they break it up: all at once, or in two goes)
		var cuts: int = mini(bits.size(), 2 if bits.size() > 4 else 1 + int(Rng.keyed(key_ + ["cuts"]) * 2))
		var from := 0
		var parts := []
		for i in cuts:
			var to := roundi(bits.size() * float(i + 1) / cuts)
			var shapes := ways(key_, nature, "first" if i == 0 else "more")
			var shape: String = shapes[int(Rng.keyed(key_ + ["shape", i]) * shapes.size())]
			parts.append(neat(shape.replace("{x}", ", ".join(bits.slice(from, to))).replace("{who}", who)))
			from = to
		out.append(" ".join(parts))
	for x in said:
		if x[0] in WHOLE:
			out.append(neat(x[1]))
	return out


const UNHURRIED := ["No rush", "No hurry", "Slow is", "Any time"]  # (not from someone who's double-parked)
const WHOLE := ["timing", "service", "name", "pounds"]  # these are sentences already


## One of the ways to say something in dialogue.json, by a keyed roll.
static func way(key_: Array, options: Array, vars: Dictionary = {}) -> String:
	return neat(Lines.fill(options[int(Rng.keyed(key_) * options.size())], vars))
