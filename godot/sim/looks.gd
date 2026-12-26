class_name Looks
extends RefCounted
## What you can change about yourself and your shop, and what everything starts as. Plain data: Game keeps the
## choices ({look, shop, decor_owned}), World and PersonArt draw them, Customize is the screen.

## The palette names used here (ART_DIRECTION.md has the whole palette).
const COLORS := {
	"ink": Color("#2b2333"), "dark": Color("#3d3447"), "grey_d": Color("#6e6a7c"), "grey": Color("#9a97a8"),
	"white": Color("#f2efe6"), "wood_d": Color("#6b4630"), "wood": Color("#8f5f3e"),
	"blue_d": Color("#2e4a7a"), "blue": Color("#4174b8"), "blue_l": Color("#7fb0e3"),
	"teal_d": Color("#23615f"), "teal": Color("#2f9488"), "red_d": Color("#8a2f3a"), "red": Color("#c9474f"),
	"red_l": Color("#ef8a7d"), "orange": Color("#e07a35"), "yellow": Color("#f2cf5b"),
	"green_d": Color("#3a6b3a"), "green": Color("#5f9e4a"), "purple": Color("#7a52a3"),
	"skin0": Color("#f3c9a5"), "skin1": Color("#d9a27a"), "skin2": Color("#a86d48"), "skin3": Color("#6e452f"),
	"skin4": Color("#fbe0cb"), "skin5": Color("#c28660"),
}

# ---------- you ----------

const SKINS := ["skin4", "skin0", "skin1", "skin5", "skin2", "skin3"]
const HAIR_STYLES := [0, 1, 2, 3, 4, 5]  # short, long, curly, ponytail, mohawk, none (PersonArt._hair)
const HAIRS := ["ink", "wood_d", "red_d", "orange", "yellow", "grey", "teal", "purple"]
const SHIRTS := ["blue", "red", "green", "purple", "teal", "orange", "white", "dark"]
const PANTS := ["dark", "blue_d", "wood_d", "grey_d", "green_d"]
const APRONS := ["none", "red", "blue_d", "green_d", "yellow", "white", "ink"]
const EXTRAS := ["none", "glasses", "cap", "beard"]

# ---------- the shop: choice -> the art it uses ----------

const FLOORS := {"oak": "floor_wood", "walnut": "floor_walnut", "grey": "floor_grey", "carpet": "floor_carpet"}
const TILES := {"cream": "floor_tile", "check": "tile_check", "mint": "tile_mint", "rose": "tile_rose", "slate": "tile_slate"}
const COUNTERS := {"oak": "counter", "walnut": "counter_walnut", "white": "counter_white", "teal": "counter_teal"}
const CHAIRS := {"blue": "chair", "red": "chair_red", "green": "chair_green", "yellow": "chair_yellow", "purple": "chair_purple"}
const RUGS := {"none": "", "red": "rug_red", "blue": "rug_blue", "green": "rug_green", "purple": "rug_purple"}
const WALLS := ["dark", "red_d", "blue_d", "teal_d", "green_d", "wood_d"]

## What a new style costs, once, in cents. (The ones you start with are free.)
const STYLE_COST := {"floor": 6000, "tile": 6000, "counter": 5000, "chairs": 3000, "rug": 2500, "wall": 2000}

## Things to put in your shop. Buy one once and use it wherever you like. w is how wide it stands on the floor, in
## screen pixels: nobody walks through that. Costs are in cents.
const DECOR := [
	{"id": "plant", "name": "Plant", "cost": 0, "art": "plant", "w": 22},
	{"id": "big_plant", "name": "Big plant", "cost": 4000, "art": "decor_big_plant", "w": 26},
	{"id": "lamp", "name": "Lamp", "cost": 4500, "art": "decor_lamp", "w": 20},
	{"id": "table", "name": "Magazines", "cost": 5000, "art": "decor_table", "w": 56},
	{"id": "cooler", "name": "Water", "cost": 7500, "art": "decor_cooler", "w": 28},
	{"id": "gumball", "name": "Gumballs", "cost": 9000, "art": "decor_gumball", "w": 22},
	{"id": "fish", "name": "Fish tank", "cost": 15000, "art": "decor_fish", "w": 60},
	{"id": "cat", "name": "Shop cat", "cost": 20000, "art": "decor_cat", "w": 40},
	{"id": "vending", "name": "Vending", "cost": 25000, "art": "decor_vending", "w": 50},
]
## Where they can go: the middle of the item's base, in World's units. All out of the way of the line, the chairs and
## the stations.
const SPOTS := {
	"corner": Vector2(38, 428), "by_counter": Vector2(170, 312), "door_left": Vector2(226, 428),
	"door_right": Vector2(410, 428), "window": Vector2(486, 428),
}
## Where things stood in the bigger shop, for saves from then.
const OLD_SPOTS := {"left_mid": "corner", "left_top": "by_counter", "front_left": "door_left", "front_mid": "door_right", "front_right": "window"}


static func default_look() -> Dictionary:
	return {"skin": "skin1", "hair": "wood_d", "style": 0, "shirt": "blue", "pants": "dark", "apron": "red", "extra": "none"}


static func default_shop() -> Dictionary:
	return {
		"name": "", "floor": "oak", "tile": "cream", "counter": "oak", "wall": "dark", "chairs": "blue", "rug": "none",
		"decor": {"corner": "plant", "door_right": "plant"},
	}


## Saves from before there was a choice (or with one that's gone) fall back to the defaults, bit by bit.
static func fill_look(from: Dictionary) -> Dictionary:
	var out := default_look()
	var allowed := {"skin": SKINS, "hair": HAIRS, "style": HAIR_STYLES, "shirt": SHIRTS, "pants": PANTS, "apron": APRONS, "extra": EXTRAS}
	for k in out:
		if from.get(k) in allowed[k]:
			out[k] = from[k]
	return out


static func fill_shop(from: Dictionary) -> Dictionary:
	var out := default_shop()
	var allowed := {"floor": FLOORS.keys(), "tile": TILES.keys(), "counter": COUNTERS.keys(), "wall": WALLS, "chairs": CHAIRS.keys(), "rug": RUGS.keys()}
	for k in allowed:
		if from.get(k) in allowed[k]:
			out[k] = from[k]
	out.name = str(from.get("name", "")).left(20)
	if from.has("decor"):
		out.decor = {}
		for was in from.decor:
			var spot: String = OLD_SPOTS.get(was, was)
			if SPOTS.has(spot) and not item(from.decor[was]).is_empty():
				out.decor[spot] = from.decor[was]
	return out


static func item(id: String) -> Dictionary:
	for d in DECOR:
		if d.id == id:
			return d
	return {}


static func random_look() -> Dictionary:
	return {
		"skin": SKINS.pick_random(), "hair": HAIRS.pick_random(), "style": HAIR_STYLES.pick_random(),
		"shirt": SHIRTS.pick_random(), "pants": PANTS.pick_random(), "apron": APRONS.pick_random(), "extra": EXTRAS.pick_random(),
	}


static func shop_name(shop: Dictionary) -> String:
	var n: String = str(shop.get("name", "")).strip_edges()
	return n if n != "" else "Your Print Shop"
