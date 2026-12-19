extends Node
## Autoload "GameState": the player's progress and every rule that changes it.
## The UI only reads this and calls its actions; it never edits state itself.

signal changed                                  # anything changed, redraw
signal toast(text: String)                      # short message for the player
signal merged(index: int)                       # a merge happened in this cell
signal item_added(index: int)                   # a new item landed in this cell
signal served(seat: int, coins: int, xp: int)   # a customer paid
signal leveled_up(level: int, unlocks: Array, gift_coins: int, gift_energy: int)
signal composted(bags_made: int)                # an item went into the compost bin
signal compost_sold(bags: int, coins: int)      # bags of compost sold
signal seat_left(seat: int)                      # a customer left; the ones after moved one seat left

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 1

var coins := 0
var energy := 0
var energy_clock := 0.0          # unix time the next energy point counts from
var xp := 0
var level := 1
var board: Array = []            # one item or dish id per cell, "" when empty
var open_cells := 0              # cells 0 .. open_cells - 1 are open
var shop_levels: Dictionary = {} # shop id -> shop level
var owned_shops: Array = []
var owned_stations: Array = []
var station_slots: Dictionary = {}  # station id -> {chain id: item id}
var seats: Array = []            # per seat: {"order": id, "look": int} or {"arrive_at": unix time}
var free_tap_at := 0.0           # unix time the next free shop tap is ready
var packs_bought := 0            # energy packs bought today
var packs_day := ""
var compost_fill := 0            # the compost bin's bar, 0 .. compost_capacity()
var compost_bags := 0            # full bags waiting to be sold (used on the farm later)
var guide_done := false          # the first-sale guide was finished or skipped

# While the first-sale guide runs (not saved): what each stall drops next, for
# free (an empty list means that stall is kept for later in the guide), and the
# seat whose customer belongs to the guide and can't be sent away.
var guide_drops: Dictionary = {}
var guide_seat := -1
# A practice round: the player was short of coins or energy, so the guide pays
# for its stall taps and its sale earns no coins or XP.
var guide_practice := false

var rng := RandomNumberGenerator.new()
var save_path := SAVE_PATH
var _save_pending := false


func _ready() -> void:
	rng.randomize()
	# The test scene runs with "-- --test-save" so it never touches a real save.
	if OS.get_cmdline_user_args().has("--test-save"):
		save_path = "user://test_save.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if not load_game():
		new_game()
	catch_up()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST \
			or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		save_game()


static func now() -> float:
	return Time.get_unix_time_from_system()


func rule(key: String, fallback: Variant = 0) -> Variant:
	return GameData.rules.get(key, fallback)


# --- Starting, saving and loading ------------------------------------------

func new_game() -> void:
	coins = int(rule("start_coins", 100))
	energy = int(rule("start_energy", 100))
	energy_clock = now()
	xp = 0
	level = 1
	board = []
	board.resize(cell_count())
	board.fill("")
	open_cells = int(rule("start_open_cells", 49))
	owned_shops = rule("v1_shops", ["fruit_stall", "vegetable_stall"]).duplicate()
	owned_stations = rule("v1_stations", ["cutting_board"]).duplicate()
	shop_levels = {}
	for shop in owned_shops:
		shop_levels[shop] = 1
	station_slots = {}
	for station in owned_stations:
		station_slots[station] = {}
	seats = []
	free_tap_at = 0.0
	packs_bought = 0
	packs_day = _today()
	compost_fill = 0
	compost_bags = 0
	guide_done = false
	guide_drops = {}
	guide_seat = -1
	_fill_seats()
	save_game()


## Saves from before the stalls split had one Greengrocer selling fruit and
## vegetables. It becomes the two stalls, at the Greengrocer's level; shops the
## data no longer knows are dropped, and v1 shops are always owned.
func _migrate_shops() -> void:
	var shops: Array = []
	for shop in owned_shops:
		var ids: Array = ["fruit_stall", "vegetable_stall"] if shop == "greengrocer" else [shop]
		for id in ids:
			if GameData.shops.has(id) and not shops.has(id):
				shops.append(id)
				if not shop_levels.has(id):
					shop_levels[id] = int(shop_levels.get(shop, 1))
	for id in rule("v1_shops", []):
		if GameData.shops.has(id) and not shops.has(id):
			shops.append(id)
	for id in shop_levels.keys():
		if not shops.has(id):
			shop_levels.erase(id)
	for id in shops:
		if not shop_levels.has(id):
			shop_levels[id] = 1
	owned_shops = shops


func save_game() -> void:
	_save_pending = false
	var data := {
		"version": SAVE_VERSION,
		"saved_at": now(),
		"coins": coins, "energy": energy, "energy_clock": energy_clock,
		"xp": xp, "level": level,
		"board": board, "open_cells": open_cells,
		"shop_levels": shop_levels, "owned_shops": owned_shops,
		"owned_stations": owned_stations, "station_slots": station_slots,
		"seats": seats, "free_tap_at": free_tap_at,
		"packs_bought": packs_bought, "packs_day": packs_day,
		"compost_fill": compost_fill, "compost_bags": compost_bags,
		"guide_done": guide_done,
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save: %s" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(data))


## Reads the save. A save from a newer version, or a broken one, starts a new
## game rather than crash. Later versions migrate older saves here.
func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary or int(parsed.get("version", 0)) != SAVE_VERSION:
		return false
	var data: Dictionary = parsed
	coins = int(data["coins"])
	energy = int(data["energy"])
	energy_clock = float(data["energy_clock"])
	xp = int(data["xp"])
	level = int(data["level"])
	board = data["board"]
	board.resize(cell_count())
	for i in board.size():
		board[i] = "" if board[i] == null else str(board[i])
	open_cells = int(data["open_cells"])
	shop_levels = {}
	for shop in data["shop_levels"]:
		shop_levels[shop] = int(data["shop_levels"][shop])
	owned_shops = data["owned_shops"]
	_migrate_shops()
	owned_stations = data["owned_stations"]
	station_slots = data["station_slots"]
	for station in owned_stations:
		if not station_slots.has(station):
			station_slots[station] = {}
	# A guide customer saved mid-guide leaves; the guide adds a new one if it runs again.
	seats = data["seats"].filter(func(seat): return not seat.get("guide", false))
	free_tap_at = float(data["free_tap_at"])
	packs_bought = int(data["packs_bought"])
	packs_day = str(data["packs_day"])
	compost_fill = int(data.get("compost_fill", 0))  # saves from before the bin have none
	compost_bags = int(data.get("compost_bags", 0))
	# Saves from before the guide: a player who has already started playing
	# doesn't need it (it can be replayed from the menu).
	guide_done = bool(data.get("guide_done", level > 1 or xp > 0 or board.any(func(id): return id != "")))
	return true


func request_save() -> void:
	if not _save_pending:
		_save_pending = true
		call_deferred("save_game")


func _changed() -> void:
	_finish_waiting_dishes()
	changed.emit()
	request_save()


## Runs every second and on start: refills energy (also for time spent away)
## and seats customers whose wait is over.
func catch_up() -> void:
	var dirty := false
	var interval := float(GameData.settings.get("minutes_per_energy", 2)) * 60.0
	var cap := int(GameData.settings.get("energy_cap", 100))
	var t := now()
	if energy >= cap:
		energy_clock = t
	else:
		var gained := int(floor((t - energy_clock) / interval))
		if gained > 0:
			energy = mini(cap, energy + gained)
			energy_clock = t if energy >= cap else energy_clock + gained * interval
			dirty = true
	if _today() != packs_day:
		packs_day = _today()
		packs_bought = 0
		dirty = true
	if _fill_seats():
		dirty = true
	if dirty:
		_changed()


func seconds_to_next_energy() -> int:
	var interval := float(GameData.settings.get("minutes_per_energy", 2)) * 60.0
	return maxi(0, int(ceil(energy_clock + interval - now())))


func energy_cap() -> int:
	return int(GameData.settings.get("energy_cap", 100))


func _today() -> String:
	return Time.get_date_string_from_system()


# --- Board -----------------------------------------------------------------

func columns() -> int:
	return int(rule("board_columns", 7))


func rows() -> int:
	return int(rule("board_rows", 9))


func cell_count() -> int:
	return columns() * rows()


func is_open(index: int) -> bool:
	return index >= 0 and index < open_cells


## The empty open cell closest to a point given in cell units (column, row).
func nearest_empty(target: Vector2) -> int:
	var best := -1
	var best_distance := INF
	for i in open_cells:
		if board[i] == "":
			var d := Vector2(i % columns(), i / columns()).distance_squared_to(target)
			if d < best_distance:
				best_distance = d
				best = i
	return best


func _drop_point() -> Vector2:
	# Shops and stations sit below the board, so new things land low and central.
	return Vector2((columns() - 1) / 2.0, rows())


## Drag from one cell to another: move to an empty cell, merge two identical
## items, or swap with a different one.
func move_item(from: int, to: int) -> void:
	if from == to or not is_open(from) or not is_open(to) or board[from] == "":
		return
	var a: String = board[from]
	var b: String = board[to]
	if b == "":
		board[to] = a
		board[from] = ""
	elif a == b and GameData.can_merge(a):
		board[to] = GameData.next_item(a)
		board[from] = ""
		merged.emit(to)
	else:
		if a == b:
			toast.emit("%s is at the top of its chain." % GameData.display_name(a)
					if GameData.is_item(a) else "Dishes don't merge. Serve it to a customer.")
		board[to] = a
		board[from] = b
	_changed()


## Organize button: gathers the board's items into reading order, matching
## items side by side (each chain together, highest tier first, dishes last),
## so pairs to merge are easy to spot. Nothing is merged or lost.
func organize() -> void:
	var things: Array = []
	var spots: Array = []
	for i in cell_count():
		if is_open(i):
			spots.append(i)
			if board[i] != "":
				things.append(board[i])
	if things.is_empty():
		toast.emit("The board is empty.")
		return
	things.sort_custom(func(a: String, b: String) -> bool:
		var dish_a := GameData.is_dish(a)
		var dish_b := GameData.is_dish(b)
		if dish_a != dish_b:
			return dish_b  # items before dishes
		if dish_a:
			return a < b
		var chain_a: String = GameData.items[a]["chain"]
		var chain_b: String = GameData.items[b]["chain"]
		if chain_a != chain_b:
			return chain_a < chain_b
		if GameData.tier(a) != GameData.tier(b):
			return GameData.tier(a) > GameData.tier(b)
		return a < b)
	for k in spots.size():
		board[spots[k]] = things[k] if k < things.size() else ""
	_changed()


func locked_cells_left() -> int:
	return cell_count() - open_cells


func cells_for_sale() -> bool:
	return level >= int(rule("cells_for_sale_level", 5)) and locked_cells_left() > 0


func buy_cell() -> void:
	if not cells_for_sale():
		return
	var price := int(rule("cell_price", 100))
	if coins < price:
		toast.emit("You need %d coins." % price)
		return
	coins -= price
	open_cells += 1
	toast.emit("New board cell opened!")
	_changed()


## Counts every item and dish the player has on the board or in stations.
func holdings() -> Dictionary:
	var counts := {}
	for i in open_cells:
		if board[i] != "":
			counts[board[i]] = counts.get(board[i], 0) + 1
	for station in station_slots:
		for chain in station_slots[station]:
			var id: String = station_slots[station][chain]
			counts[id] = counts.get(id, 0) + 1
	return counts


# --- Shops -----------------------------------------------------------------

func free_tap_ready() -> bool:
	return now() >= free_tap_at


func shop_tap(shop_id: String) -> void:
	if not owned_shops.has(shop_id):
		return
	if guide_drops.has(shop_id):
		_guide_tap(shop_id)
		return
	var free := free_tap_ready()
	var price := 0 if free else GameData.shop_tap_price(shop_id)
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		toast.emit("The board is full. Merge or serve to make room.")
		return
	if energy < 1:
		toast.emit("Out of energy. You get 1 back every %d minutes." % int(GameData.settings.get("minutes_per_energy", 2)))
		return
	if coins < price:
		toast.emit("You need %d coins." % price)
		return
	energy -= 1
	coins -= price
	if free:
		free_tap_at = now() + float(rule("free_tap_hours", 4)) * 3600.0
	board[cell] = GameData.roll_drop(shop_id, int(shop_levels.get(shop_id, 1)), rng)
	item_added.emit(cell)
	_changed()


## A stall tap during the guide: drops the guide's next item for free, or
## says to follow the guide when this stall's turn hasn't come.
func _guide_tap(shop_id: String) -> void:
	var queue: Array = guide_drops[shop_id]
	if queue.is_empty():
		toast.emit("Follow the guide for now.")
		return
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		toast.emit("The board is full. Merge or serve to make room.")
		return
	if not guide_practice:
		# A real purchase, like any other tap (the free tap counts too).
		var free := free_tap_ready()
		var price := 0 if free else GameData.shop_tap_price(shop_id)
		if energy < 1 or coins < price:
			toast.emit("You need %d coins and 1 energy." % price)
			return
		energy -= 1
		coins -= price
		if free:
			free_tap_at = now() + float(rule("free_tap_hours", 4)) * 3600.0
	board[cell] = queue.pop_front()
	item_added.emit(cell)
	_changed()


# --- The first-sale guide ----------------------------------------------------

## Free cells the guide needs: two lemons at once, then an apple and a carrot.
const GUIDE_ROOM := 2


## How many more empty cells the board needs before the guide can start
## (things on a station come back to the board first). 0 means it can start.
func guide_room_missing() -> int:
	var need := GUIDE_ROOM
	for station in station_slots:
		need += station_slots[station].size()
	var empty := 0
	for i in open_cells:
		if board[i] == "":
			empty += 1
	return maxi(0, need - empty)


## Stall taps the guide makes: two at the Fruit stall, one at the Vegetable stall.
const GUIDE_TAPS := {"fruit_stall": 2, "vegetable_stall": 1}


## What the guide's stall taps cost: [coins, energy].
func guide_cost() -> Array:
	var price := 0
	var taps := 0
	for shop in GUIDE_TAPS:
		price += GameData.shop_tap_price(shop) * int(GUIDE_TAPS[shop])
		taps += int(GUIDE_TAPS[shop])
	return [price, taps]


## Gets the board ready for the guide: anything on a station goes back to the
## board, an extra guide customer who wants the salad joins at the front of
## the row (the waiting customers keep their orders) and stalls drop only what
## the guide hands out. A player short of coins or energy gets a practice
## round. False if the board has no room.
func guide_start(dish := "carrot_and_apple_salad") -> bool:
	if guide_room_missing() > 0:
		return false
	for station in station_slots:
		for chain in station_slots[station].keys():
			station_take_back(station, chain)
	seats = seats.filter(func(seat): return not seat.get("guide", false))
	_fill_seats()
	seats.insert(0, {"order": dish, "look": rng.randi_range(0, 999), "guide": true})
	guide_seat = 0
	var cost := guide_cost()
	guide_practice = coins < int(cost[0]) or energy < int(cost[1])
	guide_drops = {}
	for shop in owned_shops:
		guide_drops[shop] = []
	_changed()
	return true


## The guide hands the next free items to a stall.
func guide_give(shop_id: String, items: Array) -> void:
	guide_drops[shop_id] = items.duplicate()


## The guide finished or was skipped: back to normal play.
func guide_end() -> void:
	var left := -1
	for i in seats.size():
		if seats[i].get("guide", false):
			left = i
	if left >= 0:
		seats.remove_at(left)   # skipped: the guide customer goes; the others keep their seats
		seat_left.emit(left)
	guide_drops = {}
	guide_seat = -1
	guide_practice = false
	guide_done = true
	_changed()


# --- Stations --------------------------------------------------------------

func recipe_unlocked(dish: Dictionary) -> bool:
	return owned_stations.has(dish["station"]) and level >= int(dish["unlock_level"])


func _same_items(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for x in a:
		if not b.has(x):
			return false
	return true


func _contains_all(whole: Array, part: Array) -> bool:
	for x in part:
		if not whole.has(x):
			return false
	return true


## Drop a board item into a station. It is taken only if it is a step towards
## an unlocked recipe; a finished recipe turns into its dish on the board.
func station_drop(station_id: String, from: int) -> void:
	if not is_open(from) or board[from] == "" or not station_slots.has(station_id):
		return
	var id: String = board[from]
	if GameData.is_dish(id):
		toast.emit("This dish is ready. Serve it to a customer.")
		return
	var slots: Dictionary = station_slots[station_id]
	var chain: String = GameData.items[id]["chain"]
	if slots.has(chain):
		toast.emit("The %s already has a %s." % [str(GameData.stations[station_id]["name"]).to_lower(), GameData.display_name(slots[chain]).to_lower()])
		return
	var combo: Array = slots.values()
	combo.append(id)
	var partial := false
	var locked_level := 0
	var found: Dictionary = {}
	for dish in GameData.recipes_for_station(station_id):
		var ingredients: Array = dish["ingredients"]
		if not _contains_all(ingredients, combo):
			continue
		if not recipe_unlocked(dish):
			if locked_level == 0 or int(dish["unlock_level"]) < locked_level:
				locked_level = int(dish["unlock_level"])
			continue
		if _same_items(ingredients, combo):
			found = dish
		else:
			partial = true
	if found.is_empty() and not partial:
		if locked_level > 0:
			toast.emit("That recipe unlocks at level %d." % locked_level)
		else:
			toast.emit("No recipe uses %s." % _names(combo))
		return
	board[from] = ""
	slots[chain] = id
	if not found.is_empty():
		_cook(station_id, found)
	_changed()


func _cook(station_id: String, dish: Dictionary) -> void:
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		toast.emit("The board is full. Merge or serve to make room.")
		return
	station_slots[station_id] = {}
	board[cell] = dish["id"]
	item_added.emit(cell)


## Tap a filled station slot to put the ingredient back on the board.
func station_take_back(station_id: String, chain: String) -> void:
	var slots: Dictionary = station_slots.get(station_id, {})
	if not slots.has(chain):
		return
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		toast.emit("The board is full. Merge or serve to make room.")
		return
	board[cell] = slots[chain]
	slots.erase(chain)
	item_added.emit(cell)
	_changed()


## Called after a board cell frees up: a full recipe waiting in a station
## (because the board was full) is finished now.
func _finish_waiting_dishes() -> void:
	if nearest_empty(_drop_point()) < 0:
		return
	for station in station_slots:
		var combo: Array = station_slots[station].values()
		if combo.is_empty():
			continue
		for dish in GameData.recipes_for_station(station):
			if recipe_unlocked(dish) and _same_items(dish["ingredients"], combo):
				_cook(station, dish)
				break


func _names(ids: Array) -> String:
	var names: Array = []
	for id in ids:
		names.append(GameData.display_name(id).to_lower())
	return " and ".join(PackedStringArray(names))


# --- Customers -------------------------------------------------------------

func seat_count() -> int:
	return GameData.seats_at_level(level)


## Seats a customer in every free seat whose wait is over. Returns true if
## anything changed.
func _fill_seats() -> bool:
	var dirty := false
	while seats.size() < seat_count():
		seats.append({"arrive_at": now()})
		dirty = true
	for i in seats.size():
		var seat: Dictionary = seats[i]
		if not seat.has("order") and now() >= float(seat.get("arrive_at", 0)):
			seats[i] = {"order": _new_order(i), "look": rng.randi_range(0, 999)}
			dirty = true
	return dirty


## The customer in `seat` leaves. The customers after them move one seat left,
## and the empty seat goes to the back of the row with the others still waiting
## for someone (soonest arrival first).
func _empty_seat(seat: int) -> void:
	var wait: Array = rule("next_customer_seconds", [3, 5])
	seats[seat] = {"arrive_at": now() + rng.randf_range(float(wait[0]), float(wait[1]))}
	var waiting: Array = seats.filter(func(s): return not s.has("order"))
	waiting.sort_custom(func(a, b): return float(a["arrive_at"]) < float(b["arrive_at"]))
	seats = seats.filter(func(s): return s.has("order")) + waiting
	seat_left.emit(seat)


func order_of(seat: int) -> String:
	if seat < 0 or seat >= seats.size():
		return ""
	return str(seats[seat].get("order", ""))


func wanted_ids() -> Dictionary:
	var wanted := {}
	for seat in seats:
		if seat.has("order"):
			wanted[seat["order"]] = true
	return wanted


func available_dishes() -> Array:
	var list: Array = []
	for id in GameData.dishes:
		if recipe_unlocked(GameData.dishes[id]):
			list.append(id)
	return list


## True if the order can be filled from what the player holds, or with one
## more merge.
func fillable(order: String, counts: Dictionary) -> bool:
	if GameData.is_item(order):
		var below := GameData.prev_item(order)
		return counts.get(order, 0) > 0 or (below != "" and counts.get(below, 0) >= 2)
	var merges_needed := 0
	for ingredient in GameData.dishes[order]["ingredients"]:
		if counts.get(ingredient, 0) > 0:
			continue
		var below := GameData.prev_item(ingredient)
		if below != "" and counts.get(below, 0) >= 2:
			merges_needed += 1
		else:
			return false
	return merges_needed <= 1


## Picks what a new customer asks for. Early on that is mostly chain items;
## more dishes as the level grows. If no other waiting customer can be served
## from the board (or one more merge), this one can.
func _new_order(seat: int) -> String:
	var item_choices: Array = []
	var item_weights: Array = []
	var min_tier := int(rule("order_min_tier", 2))
	for shop in owned_shops:
		for chain in GameData.shops[shop]["chains"]:
			var top := mini(GameData.max_tier(chain), min_tier + 1 + level / 2)
			for t in range(min_tier, top + 1):
				item_choices.append(GameData.chain_items[chain][t - 1])
				item_weights.append(1.0 / float(t - min_tier + 1))
	var dish_choices := available_dishes()

	var counts := holdings()
	var others_fillable := false
	for i in seats.size():
		if i != seat and order_of(i) != "" and fillable(order_of(i), counts):
			others_fillable = true
	if not others_fillable:
		var item_fill: Array = []
		var item_fill_weights: Array = []
		for k in item_choices.size():
			if fillable(item_choices[k], counts):
				item_fill.append(item_choices[k])
				item_fill_weights.append(item_weights[k])
		var dish_fill: Array = dish_choices.filter(func(d): return fillable(d, counts))
		if not item_fill.is_empty() or not dish_fill.is_empty():
			item_choices = item_fill
			item_weights = item_fill_weights
			dish_choices = dish_fill
		else:
			# Nothing on the board helps yet: ask for a tier-2 item, which two
			# shop taps and one merge can make.
			var easy: Array = []
			for k in item_choices.size():
				if GameData.tier(item_choices[k]) == min_tier:
					easy.append(item_choices[k])
			return easy[rng.randi_range(0, easy.size() - 1)] if not easy.is_empty() else item_choices[0]

	var share: Dictionary = rule("dish_order_share", {})
	var dish_share := minf(float(share.get("max", 0.6)),
			float(share.get("start", 0.2)) + float(share.get("per_level", 0.05)) * (level - 1))
	if not dish_choices.is_empty() and (item_choices.is_empty() or rng.randf() < dish_share):
		return dish_choices[rng.randi_range(0, dish_choices.size() - 1)]
	return item_choices[rng.rand_weighted(PackedFloat32Array(item_weights))]


## Drag a board item onto a customer.
func serve(seat: int, from: int) -> void:
	var order := order_of(seat)
	if order == "" or not is_open(from) or board[from] == "":
		return
	if board[from] != order:
		toast.emit("This customer wants %s." % GameData.display_name(order).to_lower())
		return
	board[from] = ""
	var paid := GameData.order_price(order)
	var gained := maxi(1, int(round(paid * float(rule("xp_per_coin", 1.0)))))
	if seat == guide_seat:
		if guide_practice:
			paid = 0     # a practice round earns nothing
			gained = 0
		seats.remove_at(seat)   # the guide's extra customer leaves the row for good
		seat_left.emit(seat)
	else:
		_empty_seat(seat)
	coins += paid
	served.emit(seat, paid, gained)
	if gained > 0:
		_add_xp(gained)
	_changed()


# --- Compost bin --------------------------------------------------------------
# Items on the board are never sold. Ones the player doesn't need go into the
# compost bin; each fills its bar, higher tiers more. A full bar makes a bag of
# compost, which sells for coins until the farm is built (used there later).

func compost_capacity() -> int:
	return int(rule("compost_capacity", 100))


## How much of the bar one item or dish fills.
func compost_points(id: String) -> int:
	if GameData.is_dish(id):
		return int(rule("compost_dish_points", 40))
	var by_tier: Array = rule("compost_points_by_tier", [5, 10, 20, 35, 55, 80, 100])
	var t := clampi(GameData.tier(id), 1, by_tier.size())
	return int(by_tier[t - 1])


func compost_bag_price() -> int:
	return int(rule("compost_bag_price", 20))


## Drag a board item onto the compost bin.
func compost(from: int) -> void:
	if not is_open(from) or board[from] == "":
		return
	compost_fill += compost_points(board[from])
	board[from] = ""
	var made := 0
	while compost_fill >= compost_capacity():
		compost_fill -= compost_capacity()
		compost_bags += 1
		made += 1
	composted.emit(made)
	if made > 0:
		toast.emit(("A bag of compost is ready!" if made == 1 else "%d bags of compost are ready!" % made) + " Tap the bin to sell.")
	_changed()


## Tap the bin: sells every waiting bag of compost.
func sell_compost() -> void:
	if compost_bags <= 0:
		toast.emit("Drag items you don't need onto the bin. A full bin makes a bag of compost.")
		return
	var paid := compost_bags * compost_bag_price()
	var sold := compost_bags
	coins += paid
	compost_bags = 0
	compost_sold.emit(sold, paid)
	_changed()


## Tap the X on a customer to send them away; someone new comes in shortly.
func dismiss(seat: int) -> void:
	if order_of(seat) == "":
		return
	if seat == guide_seat:
		toast.emit("This customer is part of the guide.")
		return
	_empty_seat(seat)
	_changed()


# --- Levels ----------------------------------------------------------------

func _add_xp(amount: int) -> void:
	xp += amount
	while xp >= GameData.xp_to_next(level):
		xp -= GameData.xp_to_next(level)
		level += 1
		var gift_energy := int(rule("level_gift_energy", 20))
		var gift_coins := int(rule("level_gift_coins_per_level", 10)) * level
		energy += gift_energy
		coins += gift_coins
		leveled_up.emit(level, unlocks_at(level), gift_coins, gift_energy)
	_fill_seats()


## What becomes available at a level, as picture lines (see picto.gd) for
## the level-up panel.
func unlocks_at(at_level: int) -> Array:
	var lines: Array = []
	for id in GameData.dishes:
		var dish: Dictionary = GameData.dishes[id]
		if int(dish["unlock_level"]) == at_level and owned_stations.has(dish["station"]):
			lines.append(["star"] + _plus(dish["ingredients"]) + ["=", id])
	if GameData.seats_at_level(at_level) > GameData.seats_at_level(at_level - 1):
		lines.append(["guest", "t:+1"])
	if at_level == int(rule("cells_for_sale_level", 5)):
		lines.append(["tile", "t:+1", "=", "coin:%d" % int(rule("cell_price", 100))])
	return lines


# --- Store -----------------------------------------------------------------

func energy_pack_price() -> int:
	return int(rule("energy_pack_first_price", 50)) * int(pow(2, packs_bought))


func buy_energy_pack() -> void:
	catch_up()
	var price := energy_pack_price()
	if coins < price:
		toast.emit("You need %d coins." % price)
		return
	coins -= price
	energy += int(rule("energy_pack_amount", 20))
	packs_bought += 1
	_changed()


## Wipes progress and starts again (Settings > New game).
func reset() -> void:
	new_game()
	changed.emit()


## The ids with a "+" between each, for a picture hint.
func _plus(ids: Array) -> Array:
	var tokens: Array = []
	for id in ids:
		if not tokens.is_empty():
			tokens.append("+")
		tokens.append(id)
	return tokens
