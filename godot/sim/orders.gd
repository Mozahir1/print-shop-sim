class_name Orders
extends RefCounted
## Everything you can work out from an order's specs alone: sheets, prices and fees, self-serve, shipping.
## A spec is a Dictionary:
## {item, originals, copies, color: "bw"|"color", media, duplex: bool, finishing}

const MEDIA := ["letter", "legal", "tabloid", "cardstock", "business_card", "large_format", "banner", "transfer", "sticker"]
const FINISHINGS := ["none", "staple", "cut", "laminate", "grommets", "press", "weed", "coil"]
## Some papers settle the rest: these only print on one side, and these only go with one kind of finishing.
const ONE_SIDED := ["large_format", "banner", "transfer", "sticker"]
const FIXED_FINISHING := {"banner": "grommets", "transfer": "press", "sticker": "weed", "business_card": "none", "large_format": "none"}
const ENTRY_FIELDS := ["copies", "color", "media", "duplex", "finishing"]
const BOXES := ["small", "medium", "large"]
const SERVICES := ["ground", "two_day", "overnight"]

const MEDIA_LABEL := {
	"letter": "Letter 8.5x11", "legal": "Legal 8.5x14", "tabloid": "Tabloid 11x17",
	"cardstock": "Cardstock 8.5x11", "business_card": "Business cards", "large_format": "Large format 24x36",
	"banner": "Vinyl banner 3x6 ft", "transfer": "Heat transfer (T-shirt)", "sticker": "Sticker vinyl",
}
const PAPER := {
	"letter": "letter", "legal": "legal", "tabloid": "11x17", "cardstock": "cardstock",
	"business_card": "business cards", "large_format": "24x36", "banner": "vinyl", "transfer": "transfer", "sticker": "sticker vinyl",
}
const FINISHING_LABEL := {"none": "No finishing", "staple": "Staple", "cut": "Cut", "laminate": "Laminate", "grommets": "Grommets", "press": "Heat press", "weed": "Peel", "coil": "Coil"}
## What the step says, where the label isn't enough.
const FINISHING_HINT := {"weed": "Peel the stickers", "coil": "Wind the coil on"}
## Finishing and paper you need a machine for (Cfg.MACHINE_SHOP): the order form leaves out what you can't make.
const NEEDS := {"business_card": "card_machine", "large_format": "wide_printer", "banner": "wide_printer", "transfer": "heat_press", "sticker": "sticker_cutter", "coil": "coil_binder"}
const SERVICE_LABEL := {"ground": "Ground", "two_day": "2-day", "overnight": "Overnight"}
const MACHINE_LABEL := {"printer": "the printer", "cards": "the card machine", "wide": "the wide-format printer"}


static func sheets_per_copy(spec: Dictionary) -> int:
	return int(ceil(spec.originals / 2.0)) if spec.duplex else int(spec.originals)


static func total_sheets(spec: Dictionary) -> int:
	return sheets_per_copy(spec) * int(spec.copies)


static func impressions(spec: Dictionary) -> int:
	return int(spec.originals) * int(spec.copies)


static func side_size(media: String) -> String:
	return media if media == "legal" or media == "tabloid" else "letter"


## Where it's made: business cards on the card machine, large format on the wide-format printer, the rest on the
## production printer.
static func machine_for(spec: Dictionary) -> String:
	if spec.media == "business_card":
		return "cards"
	if spec.media == "large_format" or spec.media == "banner":
		return "wide"
	return "printer"


static func price_cents(spec: Dictionary) -> int:
	if spec.media == "business_card":
		var boxes := int(ceil(spec.copies / float(Cfg.BUSINESS_CARDS.box_of)))
		return boxes * (Cfg.BUSINESS_CARDS.per_250[spec.color] + (Cfg.BUSINESS_CARDS.double_sided_per_250 if spec.duplex else 0))
	if spec.media == "large_format":
		return Cfg.LARGE_FORMAT_EACH[spec.color] * int(spec.copies)
	if spec.media == "banner":
		return Cfg.BANNER_EACH[spec.color] * int(spec.copies)
	if spec.media == "transfer":
		return Cfg.TSHIRT_EACH[spec.color] * int(spec.copies)
	if spec.media == "sticker":
		return Cfg.STICKER_EACH[spec.color] * int(spec.copies)
	var sheets := total_sheets(spec)
	var cents: int = Cfg.PRICE_PER_SIDE[spec.color][side_size(spec.media)] * impressions(spec)
	if spec.media == "cardstock":
		cents += Cfg.CARDSTOCK_UPCHARGE * sheets
	return cents + finishing_price(spec.finishing, sheets) + (Cfg.FINISHING_PRICE.coil_copy * int(spec.copies) if spec.finishing == "coil" else 0)


static func finishing_price(f: String, sheets: int) -> int:
	match f:
		"cut":
			return Cfg.FINISHING_PRICE.cut_per_250_sheets * int(ceil(sheets / 250.0))
		"laminate":
			return Cfg.FINISHING_PRICE.laminate_sheet * sheets
	return 0


## {print, fee, rush, total} in cents.
static func full_service(spec: Dictionary, rush: bool) -> Dictionary:
	var p := price_cents(spec)
	var fee: int = Cfg.FULL_SERVICE.service_fee_cents if p < Cfg.FULL_SERVICE.service_fee_under_cents else 0
	var r := maxi(Cfg.FULL_SERVICE.rush_min_cents, roundi(p * Cfg.FULL_SERVICE.rush_rate)) if rush else 0
	return {"print": p, "fee": fee, "rush": r, "total": p + fee + r}


## What's different between what they asked for and what was entered.
static func wrong_fields(asked: Dictionary, entered: Dictionary) -> Array:
	var out := []
	for f in ENTRY_FIELDS:
		if str(asked[f]) != str(entered[f]):
			out.append(f)
	return out


## Minutes of finishing work: grows with the job.
static func finish_minutes(spec: Dictionary) -> int:
	if spec.finishing == "none":
		return 0
	var f: Dictionary = Cfg.FINISH[spec.finishing]
	return maxi(1, roundi(f.base + f.per_copy * spec.copies + f.per_sheet * total_sheets(spec)))


## Why this job can't be done at the self-serve copier, or "" if it can.
static func self_serve_blocker(spec: Dictionary) -> String:
	match spec.media:
		"business_card":
			return "Business cards are made on the card machine, behind the counter."
		"large_format", "banner":
			return "That's a job for the wide-format printer, behind the counter."
		"transfer":
			return "T-shirts go on the heat press, behind the counter."
		"sticker":
			return "Stickers get cut and peeled, behind the counter."
		"cardstock":
			return "Self-serve only has plain paper."
	if spec.finishing == "cut":
		return "It needs to be cut, which is done behind the counter."
	if spec.finishing != "none" and spec.finishing != "staple":
		return "It needs finishing behind the counter."
	return ""


static func self_serve_price(spec: Dictionary) -> int:
	return Cfg.SELF_SERVE_PER_SIDE[spec.color][side_size(spec.media)] * impressions(spec)


static func self_serve_minutes(spec: Dictionary) -> float:
	return minf(Cfg.SELF_SERVE.max_minutes, roundf(Cfg.SELF_SERVE.setup_minutes + impressions(spec) / Cfg.SELF_SERVE.sides_per_minute))


# ---------- shipping ----------

static func box_for(weight: int) -> String:
	if weight <= Cfg.SHIPPING.box_max_lb.small:
		return "small"
	if weight <= Cfg.SHIPPING.box_max_lb.medium:
		return "medium"
	return "large"


## {postage, packing, total (what they pay), store (what the store keeps)}
static func ship_quote(weight: int, service: String) -> Dictionary:
	var rate: Dictionary = Cfg.SHIP_RATE[service]
	var postage: int = rate.base + rate.per_lb * weight
	var packing: int = Cfg.PACKING_FEE[box_for(weight)]
	return {"postage": postage, "packing": packing, "total": postage + packing, "store": packing + roundi(postage * Cfg.POSTAGE_CUT)}


# ---------- words ----------

## "25 copies of a 3-page handout"
static func describe_quantity(spec: Dictionary) -> String:
	if spec.media == "business_card":
		return Lines.plural(spec.copies, "business card")
	if spec.media == "large_format":
		return Lines.plural(spec.copies, "large print")
	if spec.media == "banner":
		return Lines.plural(spec.copies, "vinyl banner")
	if spec.media == "transfer":
		return Lines.plural(spec.copies, "custom T-shirt")
	if spec.media == "sticker":
		return Lines.plural(spec.copies, "sticker sheet")
	return "%s of a %d-page %s" % [Lines.plural(spec.copies, "copy", "copies"), spec.originals, spec.item]


## "Color, double-sided, cardstock, staple"
static func describe_specs(spec: Dictionary) -> String:
	var parts := ["Color" if spec.color == "color" else "B&W", "double-sided" if spec.duplex else "single-sided", PAPER[spec.media]]
	if spec.finishing != "none":
		parts.append(FINISHING_LABEL[spec.finishing].to_lower())
	return ", ".join(parts)


## Short, for notes: "handout x25, B&W, cardstock, staple"
static func short_spec(spec: Dictionary) -> String:
	var parts := ["%s x%d" % [spec.item, spec.copies], "Color" if spec.color == "color" else "B&W"]
	if spec.duplex:
		parts.append("2-sided")
	parts.append(PAPER[spec.media])
	if spec.finishing != "none":
		parts.append(FINISHING_LABEL[spec.finishing].to_lower())
	return ", ".join(parts)
