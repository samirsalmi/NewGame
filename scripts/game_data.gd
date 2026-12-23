extends Node
## Autoload "GameData": reads data/*.json once and answers questions about
## items, chains, stalls, machines, prep items and dishes. Holds no player
## progress. The food lists come from tools/build_data.py.

const DATA_DIR := "res://data/"
const ART_DIR := "res://assets/"
const PLANKS := "planks"
const FRAME := "stall_frame"

var items: Dictionary = {}        # item id -> item entry (raw ingredients on chains)
var chains: Dictionary = {}       # chain id -> chain entry
var shops: Dictionary = {}        # stall kind id -> stall entry
var machines: Dictionary = {}     # machine kind id -> machine entry
var prep: Dictionary = {}         # prep item id -> entry (made by a machine, feeds another)
var dishes: Dictionary = {}       # dish id -> dish entry
var parts: Dictionary = {}        # workshop part id -> {"id", "name", "sprite", "machine" or "", "step" 1 or 2}
var settings: Dictionary = {}     # economy settings (data/settings.json)
var rules: Dictionary = {}        # game rules (data/rules.json)
var xp_table: Array = []          # XP to go from level n to n + 1, index n - 1
var chain_items: Dictionary = {}  # chain id -> Array of item ids, lowest tier first
var shop_order: Array = []        # stall kinds in unlock order
var machine_order: Array = []     # machine kinds in unlock order

var _textures: Dictionary = {}
var _has_art: Dictionary = {}
var _recipes: Dictionary = {}     # machine kind -> Array of prep and dish entries


func _init() -> void:
	for entry in _load_list("items"):
		items[entry["id"]] = entry
	for entry in _load_list("chains"):
		chains[entry["id"]] = entry
	for entry in _load_list("shops"):
		shops[entry["id"]] = entry
		shop_order.append(entry["id"])
	for entry in _load_list("machines"):
		machines[entry["id"]] = entry
		machine_order.append(entry["id"])
		for k in entry["parts"].size():
			var part: Dictionary = entry["parts"][k].duplicate()
			part["machine"] = entry["id"]
			part["step"] = k + 1
			parts[part["id"]] = part
	parts[PLANKS] = {"id": PLANKS, "name": "Wood planks", "sprite": "parts/planks.png", "machine": "", "step": 1}
	parts[FRAME] = {"id": FRAME, "name": "Stall frame", "sprite": "parts/stall_frame.png", "machine": "", "step": 2}
	for entry in _load_list("prep"):
		prep[entry["id"]] = entry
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
	for id in machines:
		_recipes[id] = []
	for list in [prep, dishes]:
		for id in list:
			_recipes[list[id]["machine"]].append(list[id])
	for id in _recipes:
		_recipes[id].sort_custom(func(a, b):
			if int(a["unlock_level"]) != int(b["unlock_level"]):
				return int(a["unlock_level"]) < int(b["unlock_level"])
			return str(a["id"]) < str(b["id"]))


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


func rule(key: String, fallback: Variant = 0) -> Variant:
	return rules.get(key, fallback)


# --- Items, prep items and dishes --------------------------------------------

func is_dish(id: String) -> bool:
	return dishes.has(id)


func is_prep(id: String) -> bool:
	return prep.has(id)


func is_item(id: String) -> bool:
	return items.has(id)


## Something a machine makes: a prep item or a dish.
func is_recipe(id: String) -> bool:
	return prep.has(id) or dishes.has(id)


func entry(id: String) -> Dictionary:
	for list in [items, dishes, prep, shops, machines, parts]:
		if list.has(id):
			return list[id]
	return {}


func display_name(id: String) -> String:
	return str(entry(id).get("name", id))


func tier(id: String) -> int:
	return int(items[id]["tier"]) if items.has(id) else 0


func max_tier(chain: String) -> int:
	return chain_items.get(chain, []).size()


## The item one tier up the same chain, or "" for a top-tier item, a prep item or a dish.
func next_item(id: String) -> String:
	if not items.has(id):
		return ""
	var list: Array = chain_items[items[id]["chain"]]
	var i := list.find(id)
	return list[i + 1] if i >= 0 and i + 1 < list.size() else ""


## The item one tier down the same chain, or "" for tier 1 or anything else.
func prev_item(id: String) -> String:
	if not items.has(id):
		return ""
	var list: Array = chain_items[items[id]["chain"]]
	var i := list.find(id)
	return list[i - 1] if i > 0 else ""


func can_merge(id: String) -> bool:
	return next_item(id) != ""


## What something is worth in coins: an item's or prep item's value, a dish's price.
func value(id: String) -> float:
	if dishes.has(id):
		return float(dishes[id]["price"])
	return float(entry(id).get("value", 0.0))


## What a customer pays: 150% of an item's value, or a dish's listed price.
func order_price(id: String) -> int:
	if dishes.has(id):
		return maxi(1, int(round(float(dishes[id]["price"]) * float(rule("dish_coin_rate", 1.0)))))
	if items.has(id):
		return int(round(float(items[id]["value"]) * float(settings.get("order_share", 1.5))))
	return 0


## The XP an order gives: about the square root of a dish's full price (8 for
## the first salad), or an ingredient's tier.
func order_xp(id: String) -> int:
	if dishes.has(id):
		return maxi(1, int(round(sqrt(float(dishes[id]["price"])))))
	if items.has(id):
		return int(items[id]["tier"])
	return 1


## The prep items and dishes a machine kind makes, lowest player level first.
func recipes_for(machine_kind: String) -> Array:
	return _recipes.get(machine_kind, [])


## The prep items and dishes that use an ingredient.
func used_in(id: String) -> Array:
	var list: Array = []
	for kind in machine_order:
		for recipe in _recipes[kind]:
			if recipe["ingredients"].has(id):
				list.append(recipe["id"])
	return list


## A recipe's time at a machine level, in seconds.
func recipe_seconds(recipe_id: String, machine_level: int) -> int:
	var r := entry(recipe_id)
	var speeds: Array = rule("machine_speed", [1.0])
	var speed := float(speeds[clampi(machine_level - 1, 0, speeds.size() - 1)])
	return maxi(1, int(round(float(r.get("seconds", 10)) / speed)))


func max_machine_level() -> int:
	return rule("machine_speed", [1.0]).size()


# --- Stalls --------------------------------------------------------------------

func stall_level_row(stall_level: int) -> Dictionary:
	var table: Array = rule("stall_levels", [{"main_tiers": 2, "side_tiers": 1, "refill": 30}])
	return table[clampi(stall_level - 1, 0, table.size() - 1)]


func max_stall_level() -> int:
	return rule("stall_levels", [1]).size()


func stall_refill_seconds(stall_level: int) -> float:
	return float(stall_level_row(stall_level).get("refill", 30))


## The highest tier of a chain a stall drops: its level's limit, and never the
## top two tiers of the chain.
func stall_top_tier(chain: String, stall_level: int, side: bool) -> int:
	var row := stall_level_row(stall_level)
	var limit := int(row["side_tiers" if side else "main_tiers"])
	return clampi(mini(limit, max_tier(chain) - 2), 1, max_tier(chain))


## Drop chances for every tier of a chain at a stall level, as shares of that
## chain's drops (0 for tiers it can't drop).
func drop_odds(chain: String, stall_level: int, side := false) -> Array:
	var weights: Array = rule("drop_weights", [50, 30, 13, 5, 2, 1])
	var top := stall_top_tier(chain, stall_level, side)
	var odds: Array = []
	var total := 0.0
	for t in max_tier(chain):
		var w := float(weights[t]) if t < top and t < weights.size() else 0.0
		odds.append(w)
		total += w
	for t in odds.size():
		odds[t] = odds[t] / total if total > 0.0 else 0.0
	return odds


func side_share() -> float:
	return float(rule("side_chain_share", 0.25))


## Coins per stall tap: the average value of what a level 1 stall of this kind
## drops, rounded up (3 coins at the fruit and vegetable stalls). Higher stall
## levels never change it.
func shop_tap_price(kind: String, stall_level := 1) -> int:
	if not bool(rule("taps_cost_coins", true)):
		return 0   # stall taps cost energy only
	if stall_level <= 1 and kind in rule("free_tap_stalls", []):
		return 0   # level 1 fruit and vegetable stalls never cost coins
	var fixed: Dictionary = rule("tap_coins", {})
	if fixed.has(kind):
		# A few coins a tap, more at stalls that open later, and a quarter more
		# for each stall level above 1 (a higher stall drops better food)
		var step := float(rule("tap_coins_level_step", 0.0))
		return int(round(float(fixed[kind]) * (1.0 + step * (stall_level - 1))))
	var shop: Dictionary = shops[kind]
	var total := 0.0
	for side in [false, true]:
		var chain: String = shop["side_chain" if side else "main_chain"]
		var odds := drop_odds(chain, 1, side)
		var share := side_share() if side else 1.0 - side_share()
		for t in odds.size():
			total += share * float(odds[t]) * float(items[chain_items[chain][t]]["value"])
	return maxi(1, int(ceil(total - 0.0001)))


func roll_drop(kind: String, stall_level: int, rng: RandomNumberGenerator) -> String:
	var shop: Dictionary = shops[kind]
	var side := rng.randf() < side_share()
	var chain: String = shop["side_chain" if side else "main_chain"]
	var odds := drop_odds(chain, stall_level, side)
	var roll := rng.randf()
	var sum := 0.0
	for t in odds.size():
		sum += float(odds[t])
		if roll < sum:
			return chain_items[chain][t]
	return chain_items[chain][0]


# --- Workshop parts ------------------------------------------------------------

## The part a machine kind is built from at a step (1 or 2).
func machine_part(kind: String, step: int) -> String:
	return str(machines[kind]["parts"][step - 1]["id"])


## What two of a part merge into: the next part, a machine ("machine:<kind>"),
## or "stall" for two stall frames.
func part_makes(part_id: String) -> String:
	var part: Dictionary = parts[part_id]
	if part_id == PLANKS:
		return FRAME
	if part_id == FRAME:
		return "stall"
	if int(part["step"]) == 1:
		return machine_part(part["machine"], 2)
	return "machine:" + str(part["machine"])


# --- Levels ----------------------------------------------------------------

func xp_to_next(level: int) -> int:
	if xp_table.is_empty():
		return 100
	if level - 1 < xp_table.size():
		return int(xp_table[level - 1])
	# Past the table: keep growing by the table's last step.
	var last := int(xp_table[-1])
	var step := last - int(xp_table[-2]) if xp_table.size() > 1 else 10
	return last + step * (level - xp_table.size())


func seats_at_level(level: int) -> int:
	var seats := 3
	for row in rules.get("customer_seats", []):
		if level >= int(row["level"]):
			seats = int(row["seats"])
	return seats


## Bolts earned for reaching a level: 5 plus half the level (10 at level 10).
func bolts_for_level(level: int) -> int:
	return int(floor(float(rule("bolts_per_level_base", 5)) + float(rule("bolts_per_level", 0.5)) * level))


# --- Art -------------------------------------------------------------------

func sprite_path(id: String) -> String:
	var e := entry(id)
	if e.has("sprite"):
		return ART_DIR + str(e["sprite"])
	return ""


func has_art(id: String) -> bool:
	texture(id)
	return _has_art.get(id, false)


## The sprite for an item, prep item, dish, stall, machine or part. Missing art
## gets a coloured circle so nothing waits for pictures; Cell shows the name on top of it.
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
