class_name Person
extends RefCounted
## What someone's like: {manner, traits: {trait: strength}}. The manner is only how they talk. Traits change what they
## do, and each has a strength from 0 (barely) to 1 (as much as anyone could be): two cheap people are both easily put
## off by a price, but not by the same price. What each trait does, from its mildest to its strongest, is Cfg.TRAITS.


## Someone new. Most people have one thing about them, some have none, and a few have two or three.
static func someone(key: Array) -> Dictionary:
	var many := int(Rng.weighted(Rng.keyed(key + ["how-many"]), Cfg.NATURE.how_many))
	var traits := {}
	var could: Dictionary = Cfg.NATURE.weights.duplicate()
	for i in many:
		var t := Rng.weighted(Rng.keyed(key + ["trait", i]), could)
		if t == "":
			break
		# (two rolls averaged: most people are somewhere in the middle, and the extremes are rare)
		var much := (Rng.keyed(key + ["much", i]) + Rng.keyed(key + ["much-2", i])) / 2.0
		traits[t] = snappedf(clampf(much, 0.05, 1.0), 0.01)
		could.erase(t)
		for pair in Cfg.NATURE.clash:
			if t in pair:
				for other in pair:
					could.erase(other)
	var manners: Array = Lines.data("voices").manners.keys()
	return {"manner": manners[int(Rng.keyed(key + ["manner"]) * manners.size())], "traits": traits}


static func plain() -> Dictionary:
	return {"manner": "plain", "traits": {}}


## What a customer (or someone you remember) is like. People saved before traits had strengths had one quirk, or none.
static func of(d: Dictionary) -> Dictionary:
	if d.has("nature"):
		return d.nature
	var was: String = str(d.get("trait")) if d.get("trait") != null else ""
	var now: String = {"frantic": "hurried", "confused": "lost", "cheapskate": "cheap", "chatty": "chatty", "hands-off": "hands_off"}.get(was, "")
	var manner: String = d.get("voice", "plain")
	return {"manner": manner if Lines.data("voices").manners.has(manner) else "plain", "traits": {now: 0.6} if now != "" else {}}


## How much of a trait they have: 0 is none.
static func much(nature: Dictionary, t: String) -> float:
	return float(nature.traits.get(t, 0.0))


## What all their traits together do to one thing (Cfg.TRAITS): each multiplies it, more the stronger it is.
static func effect(nature: Dictionary, what: String) -> float:
	var out := 1.0
	for t in nature.traits:
		var range_of: Array = Cfg.TRAITS[t].get(what, [])
		if not range_of.is_empty():
			out *= lerpf(range_of[0], range_of[1], float(nature.traits[t]))
	return out


## 0 a little, 1 plainly, 2 as strong as it gets.
static func level(strength: float) -> int:
	return 0 if strength < 0.34 else (1 if strength < 0.67 else 2)


## Their traits, strongest first.
static func strongest(nature: Dictionary) -> Array:
	var out: Array = nature.traits.keys()
	out.sort_custom(func(a, b): return float(nature.traits[a]) > float(nature.traits[b]))
	return out


## "frantic, careful with money": the word says how much.
static func words(nature: Dictionary) -> String:
	return ", ".join(strongest(nature).map(func(t): return Cfg.TRAITS[t].words[level(float(nature.traits[t]))]))


# ---------- money ----------

## How freely they spend on extras (the service fee, a rush). Everyone's a bit different; cheap people are all low.
static func purse(key: Array, nature: Dictionary) -> float:
	var usual: Array = Cfg.NATURE.purse
	return snappedf(lerpf(usual[0], usual[1], Rng.keyed(key + ["purse"])) * effect(nature, "purse"), 0.001)


## The most extra they'd pay on a job at this price: people put up with more on a bigger one.
static func most_extra(purse_: float, print_cents: int) -> int:
	return roundi(purse_ * (Cfg.NATURE.extra_cents + print_cents * Cfg.NATURE.extra_share))
