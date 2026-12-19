class_name Rng
extends RefCounted
## Seeded random numbers (mulberry32, the same as the TS prototype). Same seed = same day, every time.
## Never call randf() or randi() inside sim/.

const MASK := 0xFFFFFFFF
var a: int


func _init(start: int) -> void:
	a = start & MASK


## 32-bit multiply, like JavaScript's Math.imul (kept inside 64-bit ints without overflow).
static func imul(x: int, y: int) -> int:
	x &= MASK
	y &= MASK
	var xh := x >> 16
	var xl := x & 0xFFFF
	var yh := y >> 16
	var yl := y & 0xFFFF
	return ((((xh * yl + xl * yh) & 0xFFFF) << 16) + xl * yl) & MASK


## A float in [0, 1).
func next() -> float:
	a = (a + 0x6D2B79F5) & MASK
	var t := a
	t = imul(t ^ (t >> 15), t | 1)
	t = t ^ ((t + imul(t ^ (t >> 7), t | 61)) & MASK)
	return float((t ^ (t >> 14)) & MASK) / 4294967296.0


func randint(lo: int, hi: int) -> int:
	return int(floor(next() * (hi - lo + 1))) + lo


func pick(items: Array) -> Variant:
	return items[int(floor(next() * items.size()))]


## FNV-1a over the keys: a seed made from what a roll is for.
static func hash_keys(keys: Array) -> int:
	var h := 0x811c9dc5
	for k in keys:
		var s := str(k)
		for i in s.length():
			h = imul(h ^ s.unicode_at(i), 0x01000193)
		h = imul(h ^ 0xff, 0x01000193)
	return h


## A roll keyed by what it's for (seed, "mood", customer id, ...) instead of drawn from a stream. Used for the
## "usually" outcomes of your choices: the same choices always get the same results, and making a choice never
## shifts any other system's rolls.
static func keyed(keys: Array) -> float:
	return Rng.new(hash_keys(keys)).next()


## Picks a key by weight, given a roll in [0, 1).
static func weighted(roll: float, weights: Dictionary) -> String:
	var total := 0.0
	var last := ""
	for k in weights:
		if weights[k] > 0:
			total += weights[k]
			last = k
	var r := roll * total
	for k in weights:
		if weights[k] <= 0:
			continue
		r -= weights[k]
		if r < 0:
			return k
	return last
