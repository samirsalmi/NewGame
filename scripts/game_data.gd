extends Node
## Autoload "GameData": reads data/*.json once and answers questions about
## items, chains, shops, stations and dishes. Holds no player progress.

const DATA_DIR := "res://data/"
const ART_DIR := "res://assets/"

var items: Dictionary = {}        # item id -> item entry
var chains: Dictionary = {}       # chain id -> chain entry
var shops: Dictionary = {}        # shop id -> shop entry
var stations: Dictionary = {}     # station id -> station entry
var dishes: Dictionary = {}       # dish id -> dish entry
var settings: Dictionary = {}     # economy settings (data/settings.json)
var rules: Dictionary = {}        # first-version rules (data/rules.json)
var xp_table: Array = []          # XP to go from level n to n + 1, index n - 1
var chain_items: Dictionary = {}  # chain id -> Array of item ids, lowest tier first

var _textures: Dictionary = {}
var _has_art: Dictionary = {}


func _init() -> void:
	for entry in _load_list("items"):
		items[entry["id"]] = entry
	for entry in _load_list("chains"):
		chains[entry["id"]] = entry
	for entry in _load_list("shops"):
		shops[entry["id"]] = entry
	for entry in _load_list("stations"):
		stations[entry["id"]] = entry
	for entry in _load_list("dishes"):
		dishes[entry["id"]] = entry
	settings = _load_json("settings")
	rules = _load_json("rules")
	xp_table = _load_json("levels").get("xp_to_next", [])

	for id in items:
		var chain: String = items[id]["chain"]
		if not chain_items.has(chain):
			chain_items[chain] = []
		chain_items[chain].append(id)
	for chain in chain_items:
		chain_items[chain].sort_custom(func(a, b): return int(items[a]["tier"]) < int(items[b]["tier"]))


func _load_json(file_name: String) -> Variant:
	var path := DATA_DIR + file_name + ".json"
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Could not read " + path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null:
		push_error("Bad JSON in " + path)
		return {}
	return parsed


func _load_list(file_name: String) -> Array:
	var parsed: Variant = _load_json(file_name)
	return parsed if parsed is Array else []


# --- Items and dishes ------------------------------------------------------

func is_dish(id: String) -> bool:
	return dishes.has(id)


func is_item(id: String) -> bool:
	return items.has(id)


func entry(id: String) -> Dictionary:
	if items.has(id):
		return items[id]
	if dishes.has(id):
		return dishes[id]
	return {}


func display_name(id: String) -> String:
	return str(entry(id).get("name", id))


func tier(id: String) -> int:
	return int(items[id]["tier"]) if items.has(id) else 0


func max_tier(chain: String) -> int:
	return chain_items.get(chain, []).size()


## The item one tier up the same chain, or "" for a top-tier item or a dish.
func next_item(id: String) -> String:
	if not items.has(id):
		return ""
	var list: Array = chain_items[items[id]["chain"]]
	var i := list.find(id)
	return list[i + 1] if i >= 0 and i + 1 < list.size() else ""


## The item one tier down the same chain, or "" for tier 1 or a dish.
func prev_item(id: String) -> String:
	if not items.has(id):
		return ""
	var list: Array = chain_items[items[id]["chain"]]
	var i := list.find(id)
	return list[i - 1] if i > 0 else ""


func can_merge(id: String) -> bool:
	return next_item(id) != ""


## What a customer pays: 150% of an item's value, or a dish's listed price.
func order_price(id: String) -> int:
	if dishes.has(id):
		return int(dishes[id]["price"])
	if items.has(id):
		return int(round(float(items[id]["value"]) * float(settings.get("order_share", 1.5))))
	return 0


func recipes_for_station(station_id: String) -> Array:
	var list: Array = []
	for id in dishes:
		if dishes[id]["station"] == station_id:
			list.append(dishes[id])
	list.sort_custom(func(a, b): return int(a["unlock_level"]) < int(b["unlock_level"]))
	return list


## The chains a station's recipes draw from, in the order they first appear.
func station_chains(station_id: String) -> Array:
	var list: Array = []
	for dish in recipes_for_station(station_id):
		for ingredient in dish["ingredients"]:
			if items.has(ingredient):
				var chain: String = items[ingredient]["chain"]
				if not list.has(chain):
					list.append(chain)
	return list


# --- Shops -----------------------------------------------------------------

## Drop chances for tiers 1 to 5 at a shop level, with the top two tiers of a
## chain moved down to the highest tier that can drop.
func drop_odds(chain: String, shop_level: int) -> Array:
	var table: Array = settings.get("drop_odds_by_shop_level", [[1.0]])
	var odds: Array = table[clampi(shop_level - 1, 0, table.size() - 1)].duplicate()
	var highest_drop := maxi(1, max_tier(chain) - 2)
	for t in range(odds.size() - 1, highest_drop - 1, -1):
		if t >= highest_drop:
			odds[highest_drop - 1] = float(odds[highest_drop - 1]) + float(odds[t])
			odds[t] = 0.0
	return odds


## Coins per shop tap: the average value of what the shop drops at level 1,
## rounded up (3 coins at the fruit and vegetable stalls).
func shop_tap_price(shop_id: String) -> int:
	var shop: Dictionary = shops[shop_id]
	var total := 0.0
	for chain in shop["chains"]:
		var odds := drop_odds(chain, 1)
		for t in odds.size():
			if t < max_tier(chain):
				total += float(odds[t]) * float(items[chain_items[chain][t]]["value"])
	return int(ceil(total / float(shop["chains"].size())))


func roll_drop(shop_id: String, shop_level: int, rng: RandomNumberGenerator) -> String:
	var shop_chains: Array = shops[shop_id]["chains"]
	var chain: String = shop_chains[rng.randi_range(0, shop_chains.size() - 1)]
	var odds := drop_odds(chain, shop_level)
	var roll := rng.randf()
	var sum := 0.0
	for t in odds.size():
		sum += float(odds[t])
		if roll < sum:
			return chain_items[chain][t]
	return chain_items[chain][0]


# --- Levels ----------------------------------------------------------------

func xp_to_next(level: int) -> int:
	if xp_table.is_empty():
		return 100
	return int(xp_table[clampi(level - 1, 0, xp_table.size() - 1)])


func seats_at_level(level: int) -> int:
	var seats := 3
	for row in rules.get("customer_seats", []):
		if level >= int(row["level"]):
			seats = int(row["seats"])
	return seats


# --- Art -------------------------------------------------------------------

func sprite_path(id: String) -> String:
	var e := entry(id)
	if e.has("sprite"):
		return ART_DIR + str(e["sprite"])
	if shops.has(id):
		return ART_DIR + str(shops[id]["sprite"])
	if stations.has(id):
		return ART_DIR + str(stations[id]["sprite"])
	return ""


func has_art(id: String) -> bool:
	texture(id)
	return _has_art.get(id, false)


## The sprite for an item, dish, shop or station. Missing art gets a coloured
## circle so nothing waits for pictures; Cell shows the name on top of it.
func texture(id: String) -> Texture2D:
	if _textures.has(id):
		return _textures[id]
	var path := sprite_path(id)
	var tex: Texture2D = null
	if path != "" and ResourceLoader.exists(path):
		tex = load(path)
	_has_art[id] = tex != null
	if tex == null:
		tex = _placeholder(id)
	_textures[id] = tex
	return tex


func _placeholder(id: String) -> Texture2D:
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var color := Color.from_hsv(float(hash(id) % 360) / 360.0, 0.45, 0.9)
	var centre := Vector2(size, size) / 2.0
	for y in size:
		for x in size:
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) <= size * 0.45:
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)
