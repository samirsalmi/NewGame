extends Node
## Autoload "GameState": the player's progress and every rule that changes it.
## The UI only reads this and calls its actions; it never edits state itself.

signal changed                                  # anything changed, redraw
signal layout_changed                           # stalls or machines were added, merged or moved
signal toast(text: String)                      # short message for the player
signal merged(index: int)                       # a merge happened in this cell
signal item_added(index: int)                   # a new item landed in this cell
signal served(seat: int, coins: int, xp: int)   # a customer paid
signal leveled_up(level: int, unlocks: Array, gift_coins: int, gift_energy: int, gift_bolts: int)
signal composted(bags_made: int)                # an item went into the compost bin
signal served_part(seat: int)                     # one item of a double order was handed over
signal seat_moved(from: int)                     # a customer whose order is on the board moved to the front
signal seat_left(seat: int)                      # a customer left; the ones after moved one seat left
signal built(what: String)                      # the workshop made a part, a stall or a machine
signal gained(kinds: Array)                     # gifts came in: "coins", "energy", "bolts", "stall", "part"
signal sound(name: String)                      # a moment with its own sound effect (see sfx.gd)
signal stall_placed(uid: int)                    # a stall was set up on its spot in the market
signal market_upgraded(kind: String)             # a market area got one more spot
signal farm_harvested(cell: Vector2i, amount: int)   # a ripe soil tile was harvested
signal farm_harvest_paid(cell: Vector2i, cash: int)   # and the cash it paid
signal farm_planted(cell: Vector2i)
signal farm_tile_changed(cell: Vector2i)              # a soil or path tile was dug, laid, planted or removed
signal farm_removed(id: String)                       # a building was taken off the farm
signal farm_sold(kind: String, units: int, earned: int)       # stock sold for cash
signal farm_moved(id: String)                                  # a building moved on the farm map
signal farm_area_opened(area: int)
signal farm_level_up(level: int, energy: int, bolts: int)
signal farm_cleared(cell: Vector2i, kind: String)
signal farm_made(building: String, good: String, amount: int)   # a farm building's goods went into the barn
signal farm_order_done(index: int, cash: int, xp: int)
signal renovated(restaurant: String, step: int)               # a renovation step was paid for
signal restaurant_done(restaurant: String, bolts: int, energy: int)

const SAVE_PATH := "user://save.json"
const SAVE_VERSION := 2

var coins := 0
var energy := 0
var energy_clock := 0.0          # unix time the next energy point counts from
var bolts := 0                   # the upgrade coin, earned by levelling up
var xp := 0
var level := 1
var board: Array = []            # one item, prep item or dish id per cell, "" when empty
var open_cells := 0              # cells 0 .. open_cells - 1 are open
# Every stall the player owns: {"uid", "kind", "level", "stock", "clock"}. All
# of them are in the dock: swipe sideways for the kind, up or down for copies.
# clock is the unix time the next item back counts from. "placed" is true for
# a stall set up on a spot in the local market (only those are in the dock);
# the rest wait in storage until a spot is free.
var stalls: Array = []
var market: Dictionary = {}      # stall kind -> its market area's level (1 when never upgraded)
var cash := 0                    # the farm's own money: earned by selling farm stock, spent on the farm
var farm_tiles: Dictionary = {}    # Vector2i -> soil or path tile (see "The farm" below)
var farm_stock: Dictionary = {}    # stall kind -> {"stock": units, "clock": unix time}
var renovations: Dictionary = {}   # restaurant id -> renovation steps done
var farm_areas: Array = [0]        # areas of the farm map that are open (see rules farm_areas)
var farm_xp := 0                   # farm experience: harvests bring it, farm levels need it
var farm_level := 1
var farm_crop_homes_given := false   # existing farms got the buildings for the crops they grow
var farm_cleared_cells: Dictionary = {}   # Vector2i -> true: trees and rocks already cleared
var farm_barn: Dictionary = {}           # farm good -> how many the barn holds
var farm_barn_level := 1
var farm_buildings: Dictionary = {}      # building id -> {"cell": Vector2i, "job": {"recipe": i, "end": t} or {}}
var farm_orders: Array = []              # [{"want": {good: n}, "cash": n, "xp": n, "after": t}]
# Every machine: {"uid", "kind", "level", "slot" (page * 10 + place, or -1 when
# spare in the workshop), "contents": [ids], "recipe": "" or what it cooks,
# "end": unix time the job is done}. A machine with a recipe whose end has
# passed holds a finished result to collect.
var machines: Array = []
var parts: Dictionary = {}       # workshop part id -> how many the player has
var pages := 1                   # station grid pages owned
var planks_bought := 0           # every plank ever bought (each costs a little more)
var parts_bought: Dictionary = {}  # machine kind -> first parts ever bought
var next_uid := 1
var seats: Array = []            # per seat: {"order": id, "look": int} or {"arrive_at": unix time}
var free_tap_at := 0.0           # unix time the next free stall tap is ready
var packs_bought := 0            # energy packs bought today
var packs_day := ""
var compost_fill := 0            # the compost bin's bar, 0 .. compost_capacity()
var compost_bags := 0            # bags of compost at the farm, to speed up crops
var timers := 0                  # kitchen timers: each finishes a station's cooking at once
var restocks := 0                # restock crates: each fills a stall's stock at once
var renovation_unlocked := false  # the player had the coins renovation asks for, at its level (once)
var small_restocks := 0          # small restock crates (one per level-up): each fills a quarter of a stall
var guide_done := false          # the first-sale guide was finished or skipped
# The guided start's later lessons that are done or skipped (id -> true):
# "rewards" (the level 2 gifts), "own_order" (a sale on their own, with idle
# hints), "first_harvest" (one crop on the farm), "hints_off" (the player
# turned the hints off).
var lessons: Dictionary = {}
const EARLY_LESSONS := ["rewards", "own_order", "first_harvest"]
var rewards: Array = []          # level-up rewards waiting to be claimed, one by one
var fun_at := 0.0                # when the next small energy task is ready
var fun_index := 0               # which kind of small task comes next (FUN_KINDS)
var wheel_at := 0.0              # when the next free wheel spin is ready
var request: Array = []          # what the neighbour asks for, while that task is open
var crates: Array = []           # the 9 crates' contents, while that task is open
var crates_opened: Array = []    # which crates the player opened
var batch: Array = []            # this level's orders: {"order": id, "xp": int, "done": bool}
var batch_swapped := false       # the one free swap of this level is used
var found: Dictionary = {}       # every item, prep item and dish the player has had (id -> true)
var focus_order := ""
var recent_asks: Array = []      # the chains the last orders drew on, oldest first (fair turns for every chain)            # the order the player last tapped: the helper leans toward it

# While the first-sale guide runs (not saved): what each stall kind drops
# next, for free (an empty list means that stall is kept for later in the
# guide), and the seat whose customer belongs to the guide and can't be sent away.
var guide_drops: Dictionary = {}
var guide_seat := -1
# A practice round: the player was short of coins or energy, so the guide pays
# for its stall taps and its sale earns no coins or XP.
var guide_practice := false

var rng := RandomNumberGenerator.new()
var save_path := SAVE_PATH
var _save_pending := false
var _layout_dirty := false


func _ready() -> void:
	rng.randomize()
	item_added.connect(_note_cell)
	merged.connect(_note_cell)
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
	bolts = 0
	xp = 0
	level = 1
	board = []
	board.resize(cell_count())
	board.fill("")
	open_cells = int(rule("start_open_cells", 49))
	stalls = []
	market = {}
	cash = 0
	farm_tiles = {}
	farm_stock = {}
	renovations = {}
	farm_areas = [0]
	farm_xp = 0
	farm_level = 1
	farm_crop_homes_given = false
	farm_cleared_cells = {}
	farm_barn = {}
	farm_barn_level = 1
	farm_buildings = {}
	farm_orders = []
	machines = []
	parts = {}
	pages = 1
	planks_bought = 0
	parts_bought = {}
	next_uid = 1
	for kind in rule("start_stalls", ["fruit_stall", "vegetable_stall"]):
		_add_stall(kind, 1)
	for kind in rule("start_machines", ["cutting_board", "salad_bowl"]):
		_add_machine(kind, 1)
	seats = []
	free_tap_at = 0.0
	packs_bought = 0
	packs_day = _today()
	compost_fill = 0
	compost_bags = 0
	timers = 0
	restocks = 0
	small_restocks = 0
	renovation_unlocked = false
	recent_asks = []
	guide_done = false
	lessons = {}
	found = {}
	rewards = []
	fun_at = now() + float(rule("fun_first_minutes", 10)) * 60.0
	fun_index = 0
	wheel_at = now()
	request = []
	crates = []
	crates_opened = []
	guide_drops = {}
	guide_seat = -1
	batch = []
	_new_batch()
	_fill_seats()
	_layout_dirty = false
	layout_changed.emit()
	save_game()


func save_game() -> void:
	_save_pending = false
	var data := {
		"version": SAVE_VERSION,
		"saved_at": now(),
		"coins": coins, "energy": energy, "energy_clock": energy_clock, "bolts": bolts,
		"xp": xp, "level": level,
		"board": board, "open_cells": open_cells,
		"stalls": stalls, "market": market, "cash": cash, "farm_tiles": _farm_for_save(), "farm_stock": farm_stock, "renovations": renovations, "farm_areas": farm_areas, "farm_xp": farm_xp, "farm_level": farm_level, "farm_crop_homes": farm_crop_homes_given, "farm_cleared": farm_cleared_cells.keys().map(func(c): return [c.x, c.y]),
		"farm_barn": farm_barn, "farm_barn_level": farm_barn_level, "farm_buildings": _buildings_for_save(), "farm_orders": farm_orders, "machines": machines, "parts": parts, "pages": pages,
		"planks_bought": planks_bought, "parts_bought": parts_bought, "next_uid": next_uid,
		"seats": seats, "free_tap_at": free_tap_at,
		"packs_bought": packs_bought, "packs_day": packs_day,
		"compost_fill": compost_fill, "compost_bags": compost_bags,
		"timers": timers, "restocks": restocks, "small_restocks": small_restocks, "renovation_unlocked": renovation_unlocked, "recent_asks": recent_asks,
		"guide_done": guide_done,
		"lessons": lessons.keys(),
		"found": found.keys(),
		"rewards": rewards,
		"fun_at": fun_at, "fun_index": fun_index, "wheel_at": wheel_at,
		"request": request, "crates": crates, "crates_opened": crates_opened,
		"batch": batch, "batch_swapped": batch_swapped,
	}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save: %s" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(data))


## Reads the save. A broken save, or one from a newer version, starts a new
## game rather than crash. A version 1 save (one cutting board, a stall level
## per kind, the old food list) is brought over by _from_version_1.
func load_game() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not parsed is Dictionary:
		return false
	var version := int(parsed.get("version", 0))
	if version == 1:
		_from_version_1(parsed)
		return true
	if version != SAVE_VERSION:
		return false
	var data: Dictionary = parsed
	coins = int(data["coins"])
	energy = int(data["energy"])
	energy_clock = float(data["energy_clock"])
	bolts = int(data.get("bolts", 0))
	xp = int(data["xp"])
	level = int(data["level"])
	_load_board(data)
	_find_held()
	stalls = []
	for s in data.get("stalls", []):
		if GameData.shops.has(str(s.get("kind", ""))):
			stalls.append({"uid": int(s["uid"]), "kind": str(s["kind"]), "level": int(s["level"]),
					"stock": int(s["stock"]), "clock": float(s["clock"]), "placed": bool(s.get("placed", true))})
	market = {}
	var saved_market: Variant = data.get("market", {})
	if saved_market is Dictionary:
		for kind in saved_market:
			if GameData.shops.has(str(kind)):
				market[str(kind)] = clampi(int(saved_market[kind]), 1, market_max_level())
	_fit_market()
	cash = maxi(0, int(data.get("cash", 0)))
	renovations = {}
	var saved_renovations: Variant = data.get("renovations", {})
	if saved_renovations is Dictionary:
		for id in saved_renovations:
			if not restaurant_data(str(id)).is_empty():
				renovations[str(id)] = clampi(int(saved_renovations[id]), 0, restaurant_steps(str(id)).size())
	farm_areas = [0]
	for a in data.get("farm_areas", []):
		if int(a) > 0 and int(a) < farm_area_count() and not farm_areas.has(int(a)):
			farm_areas.append(int(a))
	farm_xp = maxi(0, int(data.get("farm_xp", 0)))
	farm_barn = {}
	var saved_barn: Variant = data.get("farm_barn", {})
	if saved_barn is Dictionary:
		for g in saved_barn:
			if farm_goods().has(str(g)) and int(saved_barn[g]) > 0:
				farm_barn[str(g)] = int(saved_barn[g])
	farm_barn_level = maxi(1, int(data.get("farm_barn_level", 1)))
	farm_buildings = {}
	var saved_buildings: Variant = data.get("farm_buildings", {})
	if saved_buildings is Dictionary:
		for id in saved_buildings:
			var b: Variant = saved_buildings[id]
			if b is Dictionary and not farm_building_data(str(id)).is_empty():
				var job: Variant = b.get("job", {})
				farm_buildings[str(id)] = {"type": str(b.get("type", str(id).get_slice("#", 0))), "cell": _cell_from(b.get("cell", null)),
						"job": {"recipe": int(job.get("recipe", 0)), "end": float(job.get("end", 0.0)), "dur": float(job.get("dur", 0.0))} if job is Dictionary and job.has("recipe") else {}}
	farm_orders = []
	for o in data.get("farm_orders", []):
		if o is Dictionary and o.get("want", {}) is Dictionary:
			var want := {}
			for g in o["want"]:
				if farm_goods().has(str(g)):
					want[str(g)] = int(o["want"][g])
			farm_orders.append({"want": want, "cash": int(o.get("cash", 0)), "xp": int(o.get("xp", 0)), "after": float(o.get("after", 0.0))})
	farm_cleared_cells = {}
	for c in data.get("farm_cleared", []):
		var cell: Variant = _cell_from(c)
		if cell != null:
			farm_cleared_cells[cell] = true
	farm_level = clampi(int(data.get("farm_level", 1)), 1, farm_max_level())
	farm_crop_homes_given = bool(data.get("farm_crop_homes", false))
	farm_stock = {}
	var saved_stock: Variant = data.get("farm_stock", {})
	if saved_stock is Dictionary:
		for kind in saved_stock:
			var st: Variant = saved_stock[kind]
			if st is Dictionary:
				farm_stock[str(kind)] = {"stock": maxi(0, int(st.get("stock", 0))), "clock": float(st.get("clock", now()))}
	_load_farm_tiles(data.get("farm_tiles", null))
	if not data.has("farm_tiles") and data.get("farm", null) is Dictionary:
		_from_old_farm(data["farm"])
	for id in farm_buildings:   # a building saved off the map finds a free place
		if farm_buildings[id]["cell"] == null:
			farm_buildings[id]["cell"] = _free_cell_near("bld:" + id, Vector2i(7, 4))
	machines = []
	for m in data.get("machines", []):
		if GameData.machines.has(str(m.get("kind", ""))):
			var contents: Array = []
			for id in m.get("contents", []):
				if _known(str(id)):
					contents.append(str(id))
			var recipe := str(m.get("recipe", ""))
			machines.append({"uid": int(m["uid"]), "kind": str(m["kind"]), "level": int(m["level"]),
					"slot": int(m["slot"]), "contents": contents,
					"recipe": recipe if GameData.is_recipe(recipe) else "", "end": float(m.get("end", 0)),
					"stored": bool(m.get("stored", false)) and int(m["slot"]) < 0})
	parts = {}
	for id in data.get("parts", {}):
		if GameData.parts.has(id) and int(data["parts"][id]) > 0:
			parts[id] = int(data["parts"][id])
	pages = maxi(1, int(data.get("pages", 1)))
	# Pages hold one row of stations now: give saved stations the pages they sit on.
	for m in machines:
		if int(m["slot"]) >= 0:
			pages = maxi(pages, int(m["slot"]) / slots_per_page() + 1)
	pages = mini(pages, rule("grid_page_prices", [0]).size())
	planks_bought = int(data.get("planks_bought", 0))
	parts_bought = {}
	for id in data.get("parts_bought", {}):
		parts_bought[id] = int(data["parts_bought"][id])
	next_uid = int(data.get("next_uid", 1))
	for list in [stalls, machines]:
		for x in list:
			next_uid = maxi(next_uid, int(x["uid"]) + 1)
	# A guide customer saved mid-guide leaves; the guide adds a new one if it runs again.
	seats = data["seats"].filter(func(seat): return not seat.get("guide", false) and _known(str(seat.get("order", "watermelon"))))
	free_tap_at = float(data["free_tap_at"])
	packs_bought = int(data["packs_bought"])
	packs_day = str(data["packs_day"])
	compost_fill = int(data.get("compost_fill", 0))
	compost_bags = int(data.get("compost_bags", 0))
	timers = int(data.get("timers", 0))
	restocks = int(data.get("restocks", 0))
	small_restocks = int(data.get("small_restocks", 0))
	# Older saves that already renovated keep renovation open
	renovation_unlocked = bool(data.get("renovation_unlocked", not renovations.is_empty()))
	recent_asks = data.get("recent_asks", []).filter(func(c): return GameData.chain_items.has(str(c)))
	guide_done = bool(data.get("guide_done", true))
	_load_lessons(data)
	fun_at = float(data.get("fun_at", now()))
	fun_index = int(data.get("fun_index", 0))
	wheel_at = float(data.get("wheel_at", now()))
	request = data.get("request", []).filter(func(id): return GameData.is_item(str(id)))
	crates = data.get("crates", [])
	crates_opened = data.get("crates_opened", []).map(func(k): return int(k))
	rewards = []
	for r in data.get("rewards", []):
		if r is Dictionary and _valid_reward(r):
			rewards.append(r)
	found = {}
	for id in data.get("found", []):
		if _known(str(id)):
			found[str(id)] = true
	_find_held()
	_ensure_start_kit()
	_load_batch(data)
	_layout_dirty = false
	layout_changed.emit()
	return true


# --- What the player has found ------------------------------------------------
# Chains and recipe books show only what the player has had, the next item of
# a chain as a shadow, and the rest locked, so what comes next is a surprise.

func _note_cell(index: int) -> void:
	if index >= 0 and index < board.size():
		note_found(str(board[index]))


func note_found(id: String) -> void:
	if id != "" and not found.has(id) and _known(id):
		found[id] = true


## Counts everything on the board and in the stations as found (old saves).
func _find_held() -> void:
	for id in board:
		note_found(str(id))
	for m in machines:
		for id in m["contents"]:
			note_found(str(id))


## How far the player has got along an item's chain: the index of the highest
## item found, or -1.
func chain_reach(chain: String) -> int:
	var list: Array = GameData.chain_items.get(chain, [])
	for k in range(list.size() - 1, -1, -1):
		if found.has(list[k]):
			return k
	return -1


## "found", "next" (shown as a shadow) or "locked" for an ingredient; "found"
## or "next" for a prep item or dish (made before or not).
func seen_state(id: String) -> String:
	if GameData.is_item(id):
		var chain: String = GameData.items[id]["chain"]
		var k: int = GameData.chain_items[chain].find(id)
		var reach := chain_reach(chain)
		if k <= reach:
			return "found"
		return "next" if k == reach + 1 else "locked"
	return "found" if found.has(id) else "next"


func _known(id: String) -> bool:
	return GameData.is_item(id) or GameData.is_recipe(id)


func _load_board(data: Dictionary) -> void:
	board = data["board"]
	board.resize(cell_count())
	for i in board.size():
		var id := "" if board[i] == null else str(board[i])
		board[i] = id if _known(id) else ""
	open_cells = int(data["open_cells"])


## Old dish ids that became new dishes with the new food list.
const RENAMED := {"cabbage_and_lemon_slaw": "lemon_slaw", "fresh_tomato_salsa": "tomato_salsa"}


## A save from before stalls and machines: coins, level, XP, the board and
## the compost bin carry over (food the new list dropped leaves the board),
## the stalls become one of each kind at the old stall level, and the player
## gets the starting cutting board and salad bowl, and the bolts their level
## would have earned. What was on the cutting board goes back to the board.
func _from_version_1(data: Dictionary) -> void:
	new_game()
	coins = int(data.get("coins", coins))
	energy = int(data.get("energy", energy))
	energy_clock = float(data.get("energy_clock", energy_clock))
	xp = int(data.get("xp", 0))
	level = int(data.get("level", 1))
	var old_board: Array = data.get("board", [])
	for i in old_board.size():
		if old_board[i] != null and RENAMED.has(str(old_board[i])):
			old_board[i] = RENAMED[str(old_board[i])]
	_load_board(data)
	var old_levels: Dictionary = data.get("shop_levels", {})
	for s in stalls:
		var old := int(old_levels.get(s["kind"], old_levels.get("greengrocer", 1)))
		s["level"] = clampi(old, 1, GameData.max_stall_level())
	for kind in GameData.shop_order:
		if int(GameData.shops[kind]["unlock_level"]) <= level and not owns_stall_kind(kind):
			_add_stall(kind, 1)
	for station in data.get("station_slots", {}):
		for chain in data["station_slots"][station]:
			var id := str(data["station_slots"][station][chain])
			var cell := nearest_empty(_drop_point())
			if _known(id) and cell >= 0:
				board[cell] = id
	seats = []
	_fill_seats()
	free_tap_at = float(data.get("free_tap_at", 0.0))
	compost_fill = int(data.get("compost_fill", 0))
	compost_bags = int(data.get("compost_bags", 0))
	guide_done = bool(data.get("guide_done", true))
	_load_lessons(data)
	bolts = 0
	for l in range(2, level + 1):
		bolts += GameData.bolts_for_level(l)
	_new_batch()
	_seat_batch()
	_layout_dirty = false
	layout_changed.emit()


## Every player has at least one stall of each starting kind and a starting
## cutting board and salad bowl.
func _ensure_start_kit() -> void:
	for kind in rule("start_stalls", []):
		if not owns_stall_kind(kind):
			_add_stall(kind, 1)
	for kind in rule("start_machines", []):
		if machines_of(kind).is_empty():
			_add_machine(kind, 1)
	# A player already past a station's opening level (an older save) who has
	# none of it gets the pieces the level-ups would have given.
	for kind in GameData.machine_order:
		var first := GameData.machine_part(kind, 1)
		var second := GameData.machine_part(kind, 2)
		if machine_kind_unlocked(kind) and machines_of(kind).is_empty() and part_count(first) == 0 \
				and part_count(second) == 0 and not kind in rule("start_machines", []) \
				and not _reward_waits(first) and not _reward_waits(second):
			_give_part(first, int(rule("station_pieces", 4)))


## Whether a part waits in the rewards panel, not claimed yet. (The pieces a
## level-up gives wait there, so a reload must not hand them out a second time.)
func _reward_waits(part_id: String) -> bool:
	return rewards.any(func(r): return str(r.get("kind", "")) == "part" and str(r.get("id", "")) == part_id)


func request_save() -> void:
	if not _save_pending:
		_save_pending = true
		call_deferred("save_game")


func _changed() -> void:
	_check_renovation_unlock()
	_bring_ready_forward()
	if _layout_dirty:
		_layout_dirty = false
		layout_changed.emit()
	changed.emit()
	request_save()


## A customer whose order is on the board moves to the front of the row,
## ahead of those still waiting for theirs (not while the guide runs).
func _bring_ready_forward() -> void:
	if guide_seat >= 0:
		return
	var front := 0   # the ready customers already at the front
	while front < seats.size() and _seat_ready(front):
		front += 1
	for i in range(front + 1, seats.size()):
		if _seat_ready(i):
			var moving: Dictionary = seats[i]
			seats.remove_at(i)
			seats.insert(front, moving)
			seat_moved.emit(i)
			front += 1


func _seat_ready(i: int) -> bool:
	return seat_ready(i)


## Runs every second and on start: refills energy and stall stock (also for
## time spent away) and seats customers whose wait is over.
func catch_up() -> void:
	var dirty := false
	var interval := float(GameData.settings.get("minutes_per_energy", 2)) * 60.0
	var cap := energy_cap()
	var t := now()
	if energy > cap:
		energy = cap   # older saves held more than the bar; the bar is the limit now
		dirty = true
	if energy >= cap:
		energy_clock = t
	else:
		var gained := int(floor((t - energy_clock) / interval))
		if gained > 0:
			energy = mini(cap, energy + gained)
			energy_clock = t if energy >= cap else energy_clock + gained * interval
			dirty = true
	if _farm_tick(t):
		dirty = true
	for s in stalls:
		if _refill(s, t):
			dirty = true
	if _today() != packs_day:
		packs_day = _today()
		packs_bought = 0
		dirty = true
	if _fill_seats():
		dirty = true
	if dirty:
		_changed()


## Adds energy, never past the top of the bar (Mr.Salmi: the bar has a hard limit).
func gain_energy(n: int) -> void:
	if n > 0 and energy < energy_cap():
		energy = mini(energy_cap(), energy + n)


func seconds_to_next_energy() -> int:
	var interval := float(GameData.settings.get("minutes_per_energy", 2)) * 60.0
	return maxi(0, int(ceil(energy_clock + interval - now())))


## The energy bar's top: 240, and 4 more for each level, so later levels
## (which need more taps) start from a bigger refill.
func energy_cap() -> int:
	return int(GameData.settings.get("energy_cap", 100)) + int(GameData.settings.get("energy_cap_per_level", 0)) * (level - 1)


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


func empty_cells() -> int:
	var n := 0
	for i in open_cells:
		if board[i] == "":
			n += 1
	return n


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
	# Stalls and machines sit below the board, so new things land low and central.
	return Vector2((columns() - 1) / 2.0, rows())


## Something can't be done: says why, with the soft "no" sound.
func _refuse(text: String) -> void:
	toast.emit(text)
	sound.emit("no")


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
		sound.emit("place")
	elif a == b and GameData.can_merge(a):
		board[to] = GameData.next_item(a)
		board[from] = ""
		merged.emit(to)
	else:
		if a == b:
			if GameData.is_item(a):
				_refuse("%s is at the top of its chain." % GameData.display_name(a))
			elif GameData.is_prep(a):
				_refuse("Prep items don't merge. Cook them into a dish.")
			else:
				_refuse("Dishes don't merge. Serve it to a customer.")
		else:
			sound.emit("place")
		board[to] = a
		board[from] = b
	_changed()


## Organize button: gathers the board's items into reading order, matching
## items side by side (each chain together, highest tier first, then prep
## items, dishes last), so pairs to merge are easy to spot. Nothing is merged or lost.
func organize() -> void:
	var things: Array = []
	var spots: Array = []
	for i in cell_count():
		if is_open(i):
			spots.append(i)
			if board[i] != "":
				things.append(board[i])
	if things.is_empty():
		_refuse("The board is empty.")
		return
	things.sort_custom(func(a: String, b: String) -> bool:
		var rank_a := 2 if GameData.is_dish(a) else (1 if GameData.is_prep(a) else 0)
		var rank_b := 2 if GameData.is_dish(b) else (1 if GameData.is_prep(b) else 0)
		if rank_a != rank_b:
			return rank_a < rank_b
		if rank_a > 0:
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
	sound.emit("shuffle")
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
		_refuse("You need %d coins." % price)
		return
	coins -= price
	open_cells += 1
	sound.emit("spend")
	toast.emit("New board cell opened!")
	_changed()


## Counts every item, prep item and dish the player has on the board or in machines.
## What is on the open board cells, id -> count.
func board_counts() -> Dictionary:
	var counts := {}
	for i in open_cells:
		if board[i] != "":
			counts[board[i]] = counts.get(board[i], 0) + 1
	return counts


func holdings() -> Dictionary:
	var counts := {}
	for i in open_cells:
		if board[i] != "":
			counts[board[i]] = counts.get(board[i], 0) + 1
	for m in machines:
		if m["recipe"] != "":
			if machine_done(m):
				counts[m["recipe"]] = counts.get(m["recipe"], 0) + 1
			continue
		for id in m["contents"]:
			counts[id] = counts.get(id, 0) + 1
	return counts


# --- Stalls ------------------------------------------------------------------

func _add_stall(kind: String, stall_level: int) -> Dictionary:
	var s := {"uid": next_uid, "kind": kind, "level": stall_level, "stock": stall_stock_cap(), "clock": now(),
			"placed": free_spots(kind) > 0}
	next_uid += 1
	# Keep each kind's copies together, in the kinds' unlock order.
	var at := stalls.size()
	var order: int = GameData.shop_order.find(kind)
	for i in stalls.size():
		if GameData.shop_order.find(stalls[i]["kind"]) > order:
			at = i
			break
	stalls.insert(at, s)
	_layout_dirty = true
	if s["placed"]:
		stall_placed.emit(int(s["uid"]))
	else:
		toast.emit("No room in the %s area of the market, so the stall waits in storage. Upgrade the area for another spot." % str(GameData.shops[kind]["short_name"]))
	return s


func stall(uid: int) -> Dictionary:
	for s in stalls:
		if int(s["uid"]) == uid:
			return s
	return {}


func stalls_of(kind: String) -> Array:
	return stalls.filter(func(s): return s["kind"] == kind)


func owns_stall_kind(kind: String) -> bool:
	return not stalls_of(kind).is_empty()


## The stall kinds set up in the market, in unlock order.
func stall_kinds() -> Array:
	var kinds: Array = []
	for s in placed_stalls():
		if not kinds.has(s["kind"]):
			kinds.append(s["kind"])
	return kinds


func stall_kind_unlocked(kind: String) -> bool:
	return level >= int(GameData.shops[kind]["unlock_level"])


func stall_stock_cap() -> int:
	return int(rule("stall_stock", 10))


# --- The farm --------------------------------------------------------------------
# The farm is one big grid of cells (see rules farm_map_cols/rows), opened area by
# area. On it the player digs soil tiles with the shovel and plants crops on them,
# draws path tiles, and puts buildings (the barn, mills, coops ...) anywhere free.
# farm_tiles: Vector2i -> {"t": "soil", "crop": id, "end": unix time or 0} or {"t": "path"}.
# A soil tile keeps its last crop after the harvest, so a tap replants it.
# farm_stock: stall kind -> {"stock": units, "clock": unix time the next sale counts from}:
# crops and animals of a stall's kind fill its stock, which sells slowly for cash and
# makes that stall refill faster while it is full.

func farm_open() -> bool:
	return level >= int(rule("farm_unlock_level", 3))


## When the farm opens: the barn, a few free soil tiles beside it and starting cash.
func _open_farm() -> bool:
	if not farm_open() or farm_buildings.has("barn"):
		return false
	cash += int(rule("farm_start_cash", 30))
	_add_building("barn", Vector2i(6, 3))
	var free := int(rule("farm_free_soil", 8))
	var n := 0
	for y in range(3, 7):
		for x in range(2, 6):
			if n < free and farm_tile_buildable(Vector2i(x, y)):
				farm_tiles[Vector2i(x, y)] = {"t": "soil", "crop": "", "end": 0.0}
				n += 1
	# the carrot shed comes free beside the first soil, so carrots can grow from the start
	_add_building(crop_home("carrot"), Vector2i(2, 5))
	farm_crop_homes_given = true
	toast.emit("The farm is open! Find it beside the orders.")
	return true


func farm_map_size() -> Vector2i:
	return Vector2i(int(rule("farm_map_cols", 30)), int(rule("farm_map_rows", 30)))


func _cell_from(v: Variant) -> Variant:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return null


# --- Crops ---

func farm_crops() -> Dictionary:
	return rule("farm_crops", {})


func crop_data(id: String) -> Dictionary:
	return farm_crops().get(id, {})


func crop_unlocked(id: String) -> bool:
	var c := crop_data(id)
	if c.is_empty() or farm_level < int(c.get("level", 1)):
		return false
	var stall_kind := crop_stall(id)
	return stall_kind == "" or stall_kind_unlocked(stall_kind)


## The stall kind a crop fills, or "" for crops that only go to the barn.
func crop_stall(crop: String) -> String:
	var k := str(crop_data(crop).get("stall", ""))
	return "" if k == "barn" else k


func seed_price(crop: String) -> int:
	return int(crop_data(crop).get("seed_cash", 1))


# --- Tiles: soil and paths ---

func farm_tile(cell: Vector2i) -> Dictionary:
	return farm_tiles.get(cell, {})


func farm_tile_kind(cell: Vector2i) -> String:
	return str(farm_tile(cell).get("t", ""))


func soil_count() -> int:
	var n := 0
	for c in farm_tiles:
		if farm_tiles[c]["t"] == "soil":
			n += 1
	return n


func path_count() -> int:
	return farm_tiles.size() - soil_count()


## Soil tiles the farm level allows (only soil counts, never buildings).
func soil_cap() -> int:
	return mini(int(rule("farm_soil_max", 150)), int(rule("farm_soil_start", 12)) + (farm_level - 1) * int(rule("farm_soil_step", 6)))


## Cash for the next soil tile: a little more for each one you have.
func dig_price() -> int:
	return 2 + soil_count() / 3


func path_price() -> int:
	return int(rule("farm_path_cash", 1))


## What removing the tile costs.
func clear_tile_price(cell: Vector2i) -> int:
	return 3 if farm_tile_kind(cell) == "soil" else 1


## The building whose box covers the cell, or "".
func farm_building_at(cell: Vector2i) -> String:
	for b in farm_buildings:
		var c: Variant = farm_buildings[b].get("cell", null)
		if c != null and Rect2i(c, farm_building_size(b)).has_point(cell):
			return b
	return ""


## True when nothing stands on the cell and it is on open land.
func farm_tile_buildable(cell: Vector2i) -> bool:
	var m := farm_map_size()
	if cell.x < 0 or cell.y < 0 or cell.x >= m.x or cell.y >= m.y:
		return false
	if not farm_area_open(farm_area_at(cell)) or farm_obstacle(cell) != "" or farm_tiles.has(cell):
		return false
	return farm_building_at(cell) == ""


## New soil and paths grow out from the barn: a new tile must touch the barn, or a
## soil or path tile (which all grew from it).
func farm_tile_connected(cell: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = cell + d
		if farm_tiles.has(n):
			return true
		var b := farm_building_at(n)
		if b != "" and (farm_building_type(b) == "barn" or home_crop(farm_building_type(b)) != ""):
			return true
	return false


## The building a crop grows from (its soil must connect to it), or "".
func crop_home(crop: String) -> String:
	for b in rule("farm_buildings", []):
		if str(b.get("crop", "")) == crop:
			return str(b["id"])
	return ""


## The crop a building grows, or "".
func home_crop(type: String) -> String:
	return str(farm_building_data(type).get("crop", ""))


## Whether a soil tile can grow `crop`: the soil it belongs to (tiles joined side by side)
## touches that crop's building. Soil beside only the barn grows nothing.
func crop_reaches(cell: Vector2i, crop: String) -> bool:
	var home := crop_home(crop)
	if home == "" or str(farm_tile(cell).get("t", "")) != "soil":
		return home == ""
	var rects: Array = []
	for b in farm_buildings:
		if farm_building_type(b) == home and farm_buildings[b]["cell"] != null:
			rects.append(farm_item_rect("bld:" + b))
	if rects.is_empty():
		return false
	var seen := {cell: true}
	var todo: Array = [cell]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			for r in rects:
				if (r as Rect2i).has_point(n):
					return true
			if not seen.has(n) and str(farm_tiles.get(n, {}).get("t", "")) == "soil":
				seen[n] = true
				todo.append(n)
	return false


## Once, for a farm from before crops needed their buildings: the carrot shed, and the
## building of every crop growing now, free, beside that crop's soil.
func _give_crop_homes() -> bool:
	if farm_crop_homes_given or not farm_buildings.has("barn"):
		return false
	farm_crop_homes_given = true
	var crops := ["carrot"]
	var near := {}
	for c in farm_tiles:
		var crop := str(farm_tiles[c].get("crop", ""))
		if crop != "" and str(farm_tiles[c].get("t", "")) == "soil":
			if not crops.has(crop):
				crops.append(crop)
			if not near.has(crop):
				near[crop] = c
	if not near.has("carrot"):
		for c in farm_tiles:
			if str(farm_tiles[c].get("t", "")) == "soil":
				near["carrot"] = c
				break
	for crop in crops:
		var home := crop_home(crop)
		if home == "" or farm_building_built(home):
			continue
		var spot: Variant = _home_spot(home, near.get(crop, null))
		if spot != null:
			_add_building(home, spot)
	return true


## A free place for a crop building that touches the soil around `soil_cell`, or the
## free place closest to it.
func _home_spot(home: String, soil_cell: Variant) -> Variant:
	if soil_cell == null:
		return _free_cell_near("bld:" + home, farm_buildings.get("barn", {}).get("cell", Vector2i(7, 4)))
	farm_buildings[home] = {"type": home, "cell": null, "job": {}}   # so the size checks work
	var best: Variant = null
	var best_d := INF
	var size := farm_building_size(home)
	for y in range(soil_cell.y - 8, soil_cell.y + 9):
		for x in range(soil_cell.x - 8, soil_cell.x + 9):
			var at := Vector2i(x, y)
			if not farm_cell_free("bld:" + home, at) or not farm_area_open(farm_area_at(at)):
				continue
			farm_buildings[home]["cell"] = at
			var touches := false
			var r := Rect2i(at, size).grow(1)
			for c in farm_tiles:
				var side: bool = (c.x >= at.x and c.x < at.x + size.x) != (c.y >= at.y and c.y < at.y + size.y)
				if r.has_point(c) and side and str(farm_tiles[c].get("t", "")) == "soil" and _same_soil(c, soil_cell):
					touches = true
					break
			farm_buildings[home]["cell"] = null
			var d := Vector2(at - soil_cell).length_squared()
			if touches and d < best_d:
				best = at
				best_d = d
	farm_buildings.erase(home)
	if best == null:
		return _free_cell_near("bld:" + home, soil_cell)
	return best


## Whether two soil tiles are joined through soil.
func _same_soil(a: Vector2i, b: Vector2i) -> bool:
	if a == b:
		return true
	var seen := {a: true}
	var todo: Array = [a]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n == b:
				return true
			if not seen.has(n) and str(farm_tiles.get(n, {}).get("t", "")) == "soil":
				seen[n] = true
				todo.append(n)
	return false


## Digs a soil tile with the shovel.
func dig_soil(cell: Vector2i) -> bool:
	if not farm_tile_buildable(cell):
		return false
	if not farm_tile_connected(cell):
		_refuse("New soil must touch your farm.")
		return false
	if soil_count() >= soil_cap():
		_refuse("Reach the next farm level to dig more soil.")
		return false
	var price := dig_price()
	if cash < price:
		_refuse("Digging costs %d cash." % price)
		return false
	cash -= price
	farm_tiles[cell] = {"t": "soil", "crop": "", "end": 0.0}
	farm_tile_changed.emit(cell)
	_changed()
	return true


func lay_path(cell: Vector2i) -> bool:
	if not farm_tile_buildable(cell):
		return false
	if not farm_tile_connected(cell):
		_refuse("A path must touch your farm.")
		return false
	if path_count() >= int(rule("farm_path_max", 300)):
		_refuse("That's as many paths as the farm takes.")
		return false
	if cash < path_price():
		_refuse("A path costs %d cash." % path_price())
		return false
	cash -= path_price()
	farm_tiles[cell] = {"t": "path"}
	farm_tile_changed.emit(cell)
	_changed()
	return true


## Turns a soil or path tile back into grass, for a little cash.
func clear_tile(cell: Vector2i) -> bool:
	if not farm_tiles.has(cell):
		return false
	var price := clear_tile_price(cell)
	if cash < price:
		_refuse("Removing it costs %d cash." % price)
		return false
	cash -= price
	farm_tiles.erase(cell)
	farm_tile_changed.emit(cell)
	_changed()
	return true


## "", "empty", "growing" or "ripe" for a soil tile.
func tile_state(cell: Vector2i) -> String:
	var t := farm_tile(cell)
	if t.get("t", "") != "soil":
		return ""
	var end := float(t.get("end", 0.0))
	if end <= 0.0:
		return "empty"
	return "ripe" if now() >= end else "growing"


func tile_crop(cell: Vector2i) -> String:
	return str(farm_tile(cell).get("crop", ""))


func tile_left(cell: Vector2i) -> int:
	if tile_state(cell) != "growing":
		return 0
	return maxi(0, int(ceil(float(farm_tiles[cell]["end"]) - now())))


func tile_progress(cell: Vector2i) -> float:
	match tile_state(cell):
		"ripe":
			return 1.0
		"growing":
			var grow := float(crop_data(tile_crop(cell)).get("grow_seconds", 60))
			return clampf(1.0 - float(tile_left(cell)) / grow, 0.0, 1.0)
	return 0.0


func plant_tile(cell: Vector2i, crop: String) -> bool:
	if tile_state(cell) != "empty" or not crop_unlocked(crop):
		return false
	if not crop_reaches(cell, crop):
		_refuse("%s grow only on soil connected to the %s." % [str(crop_data(crop).get("name", crop)), str(farm_building_data(crop_home(crop)).get("name", "")).to_lower()])
		return false
	if cash < seed_price(crop):
		_refuse("Seeds cost %d cash. Your stock sells for cash over time." % seed_price(crop))
		return false
	cash -= seed_price(crop)
	farm_tiles[cell] = {"t": "soil", "crop": crop, "end": now() + float(crop_data(crop)["grow_seconds"])}
	sound.emit("place")
	farm_planted.emit(cell)
	farm_tile_changed.emit(cell)
	_changed()
	return true


## Harvests a ripe tile: its crop goes to its stall's stock (one to the barn), or all to
## the barn for crops no stall sells.
func harvest_tile(cell: Vector2i) -> bool:
	if tile_state(cell) != "ripe":
		return false
	var crop := tile_crop(cell)
	var c := crop_data(crop)
	var n := int(c.get("yield", 2))
	var good := str(c.get("good", crop))
	# The whole harvest goes to the barn (Mr.Salmi); stalls refill from it
	if barn_room(good) <= 0:
		_refuse("The barn is full of %s." % farm_good_name(good).to_lower())
		return false
	add_to_barn({good: mini(n, barn_room(good))})
	_refill_stalls_from_barn()
	farm_tiles[cell]["end"] = 0.0
	var paid := harvest_cash(crop)
	cash += paid
	sound.emit("collect")
	farm_harvested.emit(cell, n)
	farm_harvest_paid.emit(cell, paid)
	farm_tile_changed.emit(cell)
	add_farm_xp(n)
	return true


## The cash a ripe tile pays when it is harvested: the crop's own amount (slower crops
## pay more a harvest, less an hour), else the price of one unit at its stall, or the
## goods' value for a crop that goes to the barn.
func harvest_cash(crop: String) -> int:
	if crop_data(crop).has("harvest_cash"):
		return int(crop_data(crop)["harvest_cash"])
	var stall_kind := crop_stall(crop)
	if stall_kind != "":
		return unit_price(stall_kind)
	var good := str(crop_data(crop).get("good", crop))
	return maxi(1, int(farm_goods().get(good, {}).get("value", 1)))


# --- Stall stock ---

## How much of the farm feeds this stall kind, in fields of 4 tiles: soil tiles of
## its crops, and its animal houses (each counts as a field).
func farm_fields_for(kind: String) -> float:
	var n := 0.0
	var per_tile := float(rule("farm_field_per_tile", 0.25))
	for c in farm_tiles:
		var t: Dictionary = farm_tiles[c]
		if t["t"] == "soil" and crop_stall(str(t.get("crop", ""))) == kind:
			n += per_tile
	for b in farm_buildings:
		if str(farm_building_data(b).get("stall", "")) == kind:
			n += 1.0
	return n


func stock_cap(kind: String) -> int:
	var f := farm_fields_for(kind)
	return 0 if f <= 0.0 else maxi(10, int(round(10.0 * f)))


func land_stock(kind: String) -> int:
	# Never more than the stall can hold now (its cap drops when its soil is cleared)
	return mini(int(farm_stock.get(kind, {}).get("stock", 0)), stock_cap(kind))


func _add_stock(kind: String, n: int) -> void:
	if n <= 0:
		return
	if not farm_stock.has(kind):
		farm_stock[kind] = {"stock": 0, "clock": now()}
	if int(farm_stock[kind]["stock"]) == 0:
		farm_stock[kind]["clock"] = now()   # sales count from now, not from when it ran out
	farm_stock[kind]["stock"] = mini(stock_cap(kind), int(farm_stock[kind]["stock"]) + n)


## How much faster the stall kind refills, 0 .. under 1: more of the farm gives more,
## and it follows how full the stock is.
func farm_boost(kind: String) -> float:
	var cap := stock_cap(kind)
	if cap <= 0:
		return 0.0
	var full := float(land_stock(kind)) / float(cap)
	return clampf(float(rule("farm_boost_per_plot", 0.07)) * farm_fields_for(kind) * full, 0.0, float(rule("farm_boost_max", 0.9)))


func unit_price(kind: String) -> int:
	return int(rule("farm_stall_cash", {}).get(kind, 1))


## Sells farm stock for the time passed, slowly: a full stock lasts many hours.
func _farm_tick(t: float) -> bool:
	var dirty := _open_farm()
	if _give_crop_homes():
		dirty = true
	_refill_stalls_from_barn()
	if farm_building_count("orders") > 0:
		var before := farm_orders.size()
		var first: Variant = farm_orders[0] if before > 0 else null
		_fill_orders()
		if farm_orders.size() != before or (before > 0 and farm_orders[0] != first):
			dirty = true
	var every := float(rule("farm_sell_seconds", 2880))
	for kind in farm_stock:
		var s: Dictionary = farm_stock[kind]
		if int(s["stock"]) <= 0:
			s["clock"] = t
			continue
		var rounds := int(floor((t - float(s["clock"])) / every))
		if rounds <= 0:
			continue
		var per := maxi(1, int(round(farm_fields_for(kind))))
		var units := mini(int(s["stock"]), rounds * per)
		s["stock"] = int(s["stock"]) - units
		s["clock"] = t if int(s["stock"]) <= 0 else float(s["clock"]) + rounds * every
		var earned := units * unit_price(kind)
		cash += earned
		farm_sold.emit(kind, units, earned)
		dirty = true
	return dirty


## Ripe tiles and finished buildings, for the farm's badge.
func ripe_count() -> int:
	var n := 0
	for c in farm_tiles:
		if tile_state(c) == "ripe":
			n += 1
	for b in farm_buildings:
		if farm_job_state(b) == "ready":
			n += 1
	return n


# --- Buildings on the map ---

func farm_item_ids() -> Array:
	return farm_buildings.keys().map(func(b): return "bld:" + str(b))


func farm_building_type(b: String) -> String:
	return str(farm_buildings.get(b, {}).get("type", b.get_slice("#", 0)))


func farm_building_size(_b: String) -> Vector2i:
	return Vector2i(2, 2)


func farm_item_size(id: String) -> Vector2i:
	return farm_building_size(id.trim_prefix("bld:"))


func farm_item_cell(id: String) -> Variant:
	return farm_buildings.get(id.trim_prefix("bld:"), {}).get("cell", null)


func farm_item_rect(id: String) -> Rect2i:
	var cell: Variant = farm_item_cell(id)
	return Rect2i() if cell == null else Rect2i(cell, farm_item_size(id))


## True when the building could stand at `cell`: on open land, on no tile, tree or building.
func farm_cell_free(id: String, cell: Vector2i) -> bool:
	var me := id.trim_prefix("bld:")
	var r := Rect2i(cell, farm_item_size(id))
	var m := farm_map_size()
	if r.position.x < 0 or r.position.y < 0 or r.end.x > m.x or r.end.y > m.y or not farm_rect_open(r):
		return false
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			if farm_obstacle(c) != "" or farm_tiles.has(c):
				return false
			var other := farm_building_at(c)
			if other != "" and other != me:
				return false
	return true


## True when soil beside the building grows this building's own crop (Mr.Salmi: a building
## next to soil that grows something else moves freely).
func farm_item_has_soil(id: String) -> bool:
	var r := farm_item_rect(id)
	if r.size == Vector2i.ZERO:
		return false
	var own := home_crop(farm_building_type(id.trim_prefix("bld:")))
	if own == "":
		return false
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var c := Vector2i(x, y)
			var side := (x >= r.position.x and x < r.end.x) != (y >= r.position.y and y < r.end.y)
			if side and str(farm_tiles.get(c, {}).get("t", "")) == "soil" and str(farm_tiles[c].get("crop", "")) == own:
				return true
	return false


## Whether a building can be lifted: not while soil touches it (says so when not).
func farm_item_movable(id: String) -> bool:
	if farm_item_cell(id) == null:
		return false
	if farm_item_has_soil(id):
		_refuse("This building's crop is growing next to it. Harvest or clear that soil to move it.")
		return false
	return true


func move_farm_item(id: String, cell: Vector2i) -> bool:
	if farm_item_cell(id) == null or not farm_cell_free(id, cell):
		return false
	if farm_item_has_soil(id):
		_refuse("This building's crop is growing next to it. Harvest or clear that soil to move it.")
		return false
	farm_buildings[id.trim_prefix("bld:")]["cell"] = cell
	farm_moved.emit(id)
	sound.emit("place")
	_changed()
	return true


## The free cell for `id` closest to `near`, or null when the map is full.
func _free_cell_near(id: String, near: Vector2i) -> Variant:
	var m := farm_map_size()
	var best: Variant = null
	var best_d := INF
	for y in m.y:
		for x in m.x:
			var c := Vector2i(x, y)
			var d := Vector2(c - near).length_squared() + y * 0.01
			if d < best_d and farm_area_open(farm_area_at(c)) and farm_cell_free(id, c):
				best = c
				best_d = d
	return best


func _farm_for_save() -> Array:
	var out: Array = []
	for c in farm_tiles:
		var t: Dictionary = farm_tiles[c]
		out.append([c.x, c.y, t["t"], str(t.get("crop", "")), float(t.get("end", 0.0))])
	return out


func _load_farm_tiles(list: Variant) -> void:
	farm_tiles = {}
	if not list is Array:
		return
	for v in list:
		if v is Array and v.size() >= 3:
			var cell := Vector2i(int(v[0]), int(v[1]))
			if str(v[2]) == "path":
				farm_tiles[cell] = {"t": "path"}
			else:
				var crop := str(v[3]) if v.size() > 3 else ""
				farm_tiles[cell] = {"t": "soil", "crop": crop if farm_crops().has(crop) else "", "end": float(v[4]) if v.size() > 4 else 0.0}


## An older save kept lands with 2 x 2 fields: each field becomes 4 soil tiles with
## its crop, each animal field an animal house, and the stock carries over.
func _from_old_farm(old: Dictionary) -> void:
	var crops := {"fruit_stall": "apple", "vegetable_stall": "carrot", "grocer": "wheat", "cafe": "coffee", "corn_field": "corn"}
	var houses := {"butcher": "coop", "dairy": "cow_barn", "fishmonger": "fish_pond"}
	for kind in old:
		var land: Variant = old[kind]
		if not land is Dictionary:
			continue
		if int(land.get("stock", 0)) > 0:
			farm_stock[str(kind)] = {"stock": int(land["stock"]), "clock": float(land.get("clock", now()))}
		var spots: Array = land.get("spots", [])
		var fields: Array = land.get("fields", [])
		for i in spots.size():
			var spot: Variant = _cell_from(spots[i])
			if spot == null:
				continue
			if crops.has(kind):
				for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var cell: Vector2i = spot + d
					if farm_tile_buildable(cell):
						var end := float(fields[i]) if i < fields.size() else 0.0
						farm_tiles[cell] = {"t": "soil", "crop": crops[kind], "end": end}
			elif houses.has(kind):
				_add_building(_new_building_key(houses[kind]), spot)


# --- Trees and rocks to clear --------------------------------------------------------
# Every area but the first grows a few trees, bushes, rocks and stumps, always in the
# same cells. They block building until cleared for a little cash.

const FARM_OBSTACLES := ["tree_big", "tree_small", "bush", "rock_big", "rock_small", "stump"]


## What stands in the cell ("tree_big" ...), or "" for nothing.
func farm_obstacle(cell: Vector2i) -> String:
	var area := farm_area_at(cell)
	if area <= 0 or farm_cleared_cells.has(cell):
		return ""
	var h := absi((cell.x * 73856093) ^ (cell.y * 19349663) ^ (area * 83492791)) % 1000
	if h >= 70:
		return ""
	return FARM_OBSTACLES[h % FARM_OBSTACLES.size()]


func farm_clear_price(kind: String) -> int:
	return {"tree_big": 25, "tree_small": 12, "bush": 6, "rock_big": 30, "rock_small": 10, "stump": 8}.get(kind, 10)


func clear_farm_obstacle(cell: Vector2i) -> bool:
	var kind := farm_obstacle(cell)
	if kind == "" or not farm_area_open(farm_area_at(cell)):
		return false
	var price := farm_clear_price(kind)
	if cash < price:
		_refuse("Clearing this costs %d cash." % price)
		return false
	cash -= price
	farm_cleared_cells[cell] = true
	sound.emit("collect")
	farm_cleared.emit(cell, kind)
	add_farm_xp(3)
	return true


# --- The barn, farm buildings and truck orders -----------------------------------------

func farm_goods() -> Dictionary:
	return rule("farm_goods", {})


func farm_good_name(good: String) -> String:
	return str(farm_goods().get(good, {}).get("name", good.capitalize()))


var _good_textures: Dictionary = {}   # kept loaded: a picture drawn and dropped in the same frame would draw white


## The picture of a farm good: its own farm art, or the kitchen item's picture.
func farm_good_texture(good: String) -> Texture2D:
	var data: Dictionary = farm_goods().get(good, {})
	if data.has("icon"):
		if _good_textures.has(good):
			return _good_textures[good]
		var path := "res://assets/%s.png" % str(data["icon"])
		if ResourceLoader.exists(path):
			_good_textures[good] = load(path)
			return _good_textures[good]
	if data.has("item"):
		return GameData.texture(str(data["item"]))
	return GameData.texture(good)


## How many of EACH good the barn holds (Mr.Salmi: a limit per crop, not one shared limit).
func barn_capacity() -> int:
	return int(rule("farm_barn_capacity", 50)) + (farm_barn_level - 1) * int(rule("farm_barn_step", 25))


func barn_used() -> int:
	var n := 0
	for g in farm_barn:
		n += int(farm_barn[g])
	return n


## Room left for one good (each good has its own limit).
func barn_room(good: String) -> int:
	return maxi(0, barn_capacity() - barn_count(good))


## The stall kind a barn good sells at, or "": a crop's stall, or an animal house's.
func good_stall(good: String) -> String:
	for crop in rule("farm_crops", {}):
		var c: Dictionary = rule("farm_crops", {})[crop]
		if str(c.get("good", crop)) == good and str(c.get("stall", "")) not in ["", "barn"]:
			return str(c["stall"])
	for b in rule("farm_buildings", []):
		if str(b.get("good", "")) == good and str(b.get("stall", "")) != "":
			return str(b["stall"])
	return ""


## How many of a good the open farm orders still want.
func _orders_want(good: String) -> int:
	var n := 0
	for o in farm_orders:
		n += int((o.get("want", {}) as Dictionary).get(good, 0))
	return n


## Stalls take their stock from the barn, but leave what open orders need and a few spare
## for the kitchen, so the barn is the one place every harvest goes.
func _refill_stalls_from_barn() -> void:
	var keep_spare := int(rule("farm_barn_keep", 10))
	for good in farm_barn.keys():
		var kind := good_stall(str(good))
		if kind == "" or stock_cap(kind) <= 0:
			continue
		var spare := barn_count(good) - maxi(_orders_want(good), keep_spare)
		var room := stock_cap(kind) - land_stock(kind)
		var n := mini(spare, room)
		if n > 0:
			take_from_barn({good: n})
			_add_stock(kind, n)


func barn_count(good: String) -> int:
	return int(farm_barn.get(good, 0))


func add_to_barn(goods: Dictionary) -> void:
	for g in goods:
		farm_barn[g] = barn_count(g) + int(goods[g])
	_changed()


func barn_has(goods: Dictionary) -> bool:
	for g in goods:
		if barn_count(g) < int(goods[g]):
			return false
	return true


func take_from_barn(goods: Dictionary) -> bool:
	if not barn_has(goods):
		return false
	for g in goods:
		farm_barn[g] = barn_count(g) - int(goods[g])
		if farm_barn[g] <= 0:
			farm_barn.erase(g)
	_changed()
	return true


## Cash for the next barn upgrade, or -1 at the top.
func barn_upgrade_price() -> int:
	var prices: Array = rule("farm_barn_upgrade_cash", [])
	return int(prices[farm_barn_level - 1]) if farm_barn_level - 1 < prices.size() else -1


func upgrade_barn() -> bool:
	var price := barn_upgrade_price()
	if price < 0:
		return false
	if cash < price:
		_refuse("You need %d cash to grow the barn." % price)
		return false
	cash -= price
	farm_barn_level += 1
	sound.emit("spend")
	_changed()
	return true


## The building's line in the rules, from a type ("coop") or a building on the map ("coop#2").
func farm_building_data(id: String) -> Dictionary:
	var type := farm_building_type(id)
	for b in rule("farm_buildings", []):
		if str(b.get("id", "")) == type:
			return b
	return {}


func farm_building_ids() -> Array:
	return rule("farm_buildings", []).map(func(b): return str(b["id"]))


## True when the farm has at least one building of this type.
func farm_building_built(type: String) -> bool:
	return farm_building_count(type) > 0


func farm_building_count(type: String) -> int:
	var n := 0
	for b in farm_buildings:
		if farm_building_type(b) == type:
			n += 1
	return n


## How many of this type the farm may have: one, or for animal houses more as the farm grows.
func farm_building_max(type: String) -> int:
	if not farm_building_data(type).get("many", false):
		return 1
	return mini(int(rule("farm_animal_max", 6)), 1 + (farm_level - 1) / 2)


func _new_building_key(type: String) -> String:
	if not farm_building_data(type).get("many", false):
		return type
	var n := 1
	while farm_buildings.has("%s#%d" % [type, n]):
		n += 1
	return "%s#%d" % [type, n]


## Puts a building on the map at `cell`, or on the free place closest to the barn.
func _add_building(key: String, cell: Variant = null) -> void:
	farm_buildings[key] = {"type": key.get_slice("#", 0), "cell": null, "job": {}}
	if cell != null and farm_cell_free("bld:" + key, cell):
		farm_buildings[key]["cell"] = cell
		return
	var near: Variant = cell if cell != null else farm_buildings.get("barn", {}).get("cell", Vector2i(7, 4))
	farm_buildings[key]["cell"] = _free_cell_near("bld:" + key, near if near != null else Vector2i(7, 4))


## Buys a building of `type`, standing at `cell` when that is free (else near the barn).
func buy_farm_building(type: String, cell: Variant = null) -> bool:
	var data := farm_building_data(type)
	if data.is_empty() or not farm_open():
		return false
	if farm_building_count(type) >= farm_building_max(type):
		if farm_building_max(type) > 1 and farm_building_max(type) < int(rule("farm_animal_max", 6)):
			_refuse("Reach the next farm level for another %s." % str(data["name"]).to_lower())
		return false
	if farm_level < int(data.get("level", 1)):
		_refuse("Reach farm level %d for the %s." % [int(data.get("level", 1)), str(data["name"]).to_lower()])
		return false
	var stall_kind := str(data.get("stall", ""))
	if stall_kind != "" and not stall_kind_unlocked(stall_kind):
		_refuse("Unlock its stall in the kitchen first.")
		return false
	var price := int(data.get("cash", 0))
	if cash < price:
		_refuse("You need %d cash for the %s." % [price, str(data["name"]).to_lower()])
		return false
	var key := _new_building_key(type)
	var at: Variant = cell if cell != null and farm_cell_free("bld:" + key, cell) else _free_cell_near("bld:" + key, farm_buildings.get("barn", {}).get("cell", Vector2i(7, 4)))
	if at == null:
		_refuse("No room left. Open more land first.")
		return false
	cash -= price
	_add_building(key, at)
	if type == "orders":
		_fill_orders()
	sound.emit("spend")
	built.emit("farm_building")
	_changed()
	return true


## What taking the building off the farm costs (the barn stays).
func remove_building_price(b: String) -> int:
	return maxi(10, int(farm_building_data(b).get("cash", 0)) / 5)


func remove_farm_building(b: String) -> bool:
	if not farm_buildings.has(b) or farm_building_type(b) == "barn":
		return false
	var price := remove_building_price(b)
	if cash < price:
		_refuse("Removing it costs %d cash." % price)
		return false
	cash -= price
	farm_buildings.erase(b)
	sound.emit("spend")
	farm_removed.emit("bld:" + b)
	_changed()
	return true


## True when a path tile touches the building's side: it works a little faster.
func farm_building_on_path(b: String) -> bool:
	var cell: Variant = farm_buildings.get(b, {}).get("cell", null)
	if cell == null:
		return false
	var r := Rect2i(cell, farm_building_size(b))
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var c := Vector2i(x, y)
			if not r.has_point(c) and (x == r.position.x - 1 or x == r.end.x or y == r.position.y - 1 or y == r.end.y) \
					and not ((x == r.position.x - 1 or x == r.end.x) and (y == r.position.y - 1 or y == r.end.y)) \
					and farm_tile_kind(c) == "path":
				return true
	return false


## True for animal houses: they are fed, and their goods fill a stall's stock.
func farm_is_animal_house(b: String) -> bool:
	return farm_building_data(b).has("good") and farm_building_data(b).has("seconds")


func farm_recipes(id: String) -> Array:
	var data := farm_building_data(id)
	if farm_is_animal_house(id):
		var feed := str(data.get("feed", ""))
		return [{"in": {feed: 1} if feed != "" else {}, "out": str(data["good"]), "n": int(data.get("yield", 5)), "seconds": int(data["seconds"])}]
	return data.get("recipes", [])


## The feed an animal house eats from the barn now, or "" when it's fed with cash.
func farm_feed(b: String) -> String:
	var feed := str(farm_building_data(b).get("feed", ""))
	return feed if feed != "" and barn_count(feed) > 0 else ""


func farm_feed_cash(b: String) -> int:
	return int(farm_building_data(b).get("feed_cash", 0))


## "idle", "working" or "ready".
func farm_job_state(id: String) -> String:
	var job: Dictionary = farm_buildings.get(id, {}).get("job", {})
	if job.is_empty():
		return "idle"
	return "ready" if now() >= float(job["end"]) else "working"


func farm_job_recipe(id: String) -> Dictionary:
	var job: Dictionary = farm_buildings.get(id, {}).get("job", {})
	var recipes := farm_recipes(id)
	if job.is_empty() or int(job["recipe"]) >= recipes.size():
		return {}
	return recipes[int(job["recipe"])]


func farm_job_progress(id: String) -> float:
	var job: Dictionary = farm_buildings.get(id, {}).get("job", {})
	var r := farm_job_recipe(id)
	if r.is_empty():
		return 0.0
	var dur := float(job.get("dur", 0.0))
	if dur <= 0.0:
		dur = float(r["seconds"])
	return clampf(1.0 - (float(job["end"]) - now()) / dur, 0.0, 1.0)


func farm_job_left(id: String) -> int:
	var job: Dictionary = farm_buildings.get(id, {}).get("job", {})
	return 0 if job.is_empty() else maxi(0, int(ceil(float(job["end"]) - now())))


## Starts recipe `index` in the building, taking its goods from the barn.
func start_farm_job(id: String, index: int) -> bool:
	var recipes := farm_recipes(id)
	if not farm_buildings.has(id) or index < 0 or index >= recipes.size() or farm_job_state(id) != "idle":
		return false
	var r: Dictionary = recipes[index]
	if farm_is_animal_house(id):
		if farm_feed(id) != "":
			take_from_barn({farm_feed(id): 1})
		elif cash >= farm_feed_cash(id):
			cash -= farm_feed_cash(id)
		else:
			_refuse("Feeding costs %d cash, or feed from the barn." % farm_feed_cash(id))
			return false
	elif not take_from_barn(r["in"]):
		_refuse("Not enough in the barn.")
		return false
	var dur := float(r["seconds"]) * (float(rule("farm_path_speed", 0.85)) if farm_building_on_path(id) else 1.0)
	farm_buildings[id]["job"] = {"recipe": index, "end": now() + dur, "dur": dur}
	sound.emit("place")
	_changed()
	return true


## Puts a finished building's goods in the barn.
func collect_farm_job(id: String) -> bool:
	if farm_job_state(id) != "ready":
		return false
	var r := farm_job_recipe(id)
	var n := int(r.get("n", 1))
	if farm_is_animal_house(id):
		var out := str(r["out"])
		if barn_room(out) <= 0:
			_refuse("The barn is full of %s." % farm_good_name(out).to_lower())
			return false
		farm_buildings[id]["job"] = {}
		add_to_barn({out: mini(n, barn_room(out))})
		_refill_stalls_from_barn()
		sound.emit("collect")
		farm_made.emit(id, str(r["out"]), n)
		add_farm_xp(n)
		return true
	if barn_room(str(r["out"])) < n:
		_refuse("The barn is full of %s." % farm_good_name(str(r["out"])).to_lower())
		return false
	farm_buildings[id]["job"] = {}
	add_to_barn({str(r["out"]): n})
	sound.emit("collect")
	farm_made.emit(id, str(r["out"]), n)
	add_farm_xp(2 * n * maxi(1, int(r.get("seconds", 30)) / 30))
	return true


## Goods the player can make right now: crops they can plant AND have the building for,
## and what their buildings make (Mr.Salmi: orders only ask for what can be farmed).
func _farm_goods_in_reach() -> Array:
	var out: Array = []
	for crop in farm_crops():
		var good := str(crop_data(crop).get("good", crop))
		var home := crop_home(crop)
		if crop_unlocked(crop) and farm_goods().has(good) and not out.has(good) \
				and (home == "" or farm_building_count(home) > 0):
			out.append(good)
	for id in farm_buildings:
		for r in farm_recipes(id):
			if not out.has(str(r["out"])):
				out.append(str(r["out"]))
	out.erase("chicken_feed")
	out.erase("cow_feed")
	out.sort_custom(func(x, y): return int(farm_goods()[x]["value"]) < int(farm_goods()[y]["value"]))
	return out


## The next good to aim for: what the cheapest building not yet owned (at this farm level)
## would make, so a new order points to the 150-cash building before the 500 one.
func _farm_next_good() -> String:
	var best := ""
	var best_cash := 1 << 30
	for b in rule("farm_buildings", []):
		var good := str(b.get("good", ""))
		if str(b.get("crop", "")) != "":
			good = str(crop_data(str(b["crop"])).get("good", b["crop"]))
			if not crop_unlocked(str(b["crop"])):
				continue
		if good == "" or not farm_goods().has(good) or farm_building_count(str(b["id"])) > 0:
			continue
		if int(b.get("level", 1)) > farm_level:
			continue
		if int(b.get("cash", 0)) < best_cash:
			best_cash = int(b.get("cash", 0))
			best = good
	return best


## How much an order is worth in goods value at this farm level, so pay grows evenly.
func _farm_order_target() -> int:
	return int(rule("farm_order_value_base", 6)) + int(rule("farm_order_value_per_level", 3)) * (farm_level - 1)


func _farm_order_of(goods: Array) -> Dictionary:
	var want := {}
	var value := 0
	var share := float(_farm_order_target()) / maxf(1.0, goods.size())
	for g in goods:
		var v := int(farm_goods()[g]["value"])
		var n := clampi(int(round(share / v)), 1, 6)
		want[g] = n
		value += n * v
	var cash := int(round(value * float(rule("farm_order_pay", 2.5)) / 5.0)) * 5   # round to 5, so amounts read evenly
	return {"want": want, "cash": maxi(5, cash), "xp": maxi(2, value / 2), "after": 0.0}


func _new_farm_order() -> Dictionary:
	var reach := _farm_goods_in_reach()
	if reach.is_empty():
		reach = ["carrot"]
	# Always one order of only the first crop (carrots at the start)
	var has_first := false
	for o in farm_orders:
		if (o["want"] as Dictionary).size() == 1 and (o["want"] as Dictionary).has(reach[0]):
			has_first = true
	if not has_first:
		return _farm_order_of([reach[0]])
	# At most one order asks for the next building's good, so it points the way
	var next := _farm_next_good()
	var has_next := next == ""
	for o in farm_orders:
		if (o["want"] as Dictionary).has(next):
			has_next = true
	if not has_next:
		return _farm_order_of([next])
	var pool := reach.duplicate()
	pool.shuffle()
	return _farm_order_of(pool.slice(0, mini(pool.size(), 1 + randi() % 2)))


func _fill_orders() -> void:
	# Old orders for goods the farm can't make yet (and that aren't the next goal) are replaced
	var reach := _farm_goods_in_reach()
	var next := _farm_next_good()
	for i in range(farm_orders.size() - 1, -1, -1):
		for g in (farm_orders[i]["want"] as Dictionary):
			if not reach.has(g) and g != next:
				farm_orders.remove_at(i)
				break
	while farm_orders.size() < int(rule("farm_order_count", 3)):
		farm_orders.append(_new_farm_order())


## An order that waits (after being thrown away) shows again after its time.
func farm_order_ready(i: int) -> bool:
	return i < farm_orders.size() and now() >= float(farm_orders[i].get("after", 0.0))


## Seconds until a waiting order comes in (0 when it is here).
func farm_order_wait_left(i: int) -> int:
	if i >= farm_orders.size():
		return 0
	return maxi(0, int(ceil(float(farm_orders[i].get("after", 0.0)) - now())))


func deliver_farm_order(i: int) -> bool:
	if not farm_building_built("orders") or not farm_order_ready(i):
		return false
	var order: Dictionary = farm_orders[i]
	if not take_from_barn(order["want"]):
		_refuse("Not enough in the barn yet.")
		return false
	cash += int(order["cash"])
	var fresh := _new_farm_order()
	fresh["after"] = now() + float(rule("farm_order_cooldown", 120))   # the next truck takes a while to come
	farm_orders[i] = fresh
	sound.emit("coins")
	farm_order_done.emit(i, int(order["cash"]), int(order["xp"]))
	add_farm_xp(int(order["xp"]))
	return true


## Throws an order away; a new one comes after a short wait.
func skip_farm_order(i: int) -> bool:
	if not farm_order_ready(i):
		return false
	var fresh := _new_farm_order()
	fresh["after"] = now() + float(rule("farm_order_wait", 60))
	farm_orders[i] = fresh
	_changed()
	return true


func _buildings_for_save() -> Dictionary:
	var out := {}
	for id in farm_buildings:
		var b: Dictionary = farm_buildings[id]
		var cell: Variant = b.get("cell", null)
		out[id] = {"type": farm_building_type(id), "cell": [cell.x, cell.y] if cell is Vector2i else null, "job": b.get("job", {})}
	return out


# --- Farm areas and farm levels ---------------------------------------------------

func farm_area_count() -> int:
	return rule("farm_areas", []).size()


func farm_area_rect(i: int) -> Rect2i:
	var areas: Array = rule("farm_areas", [])
	if i < 0 or i >= areas.size():
		return Rect2i()
	var r: Array = areas[i]["rect"]
	return Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))


func farm_area_open(i: int) -> bool:
	return farm_areas.has(i)


func farm_area_price(i: int) -> int:
	return int(rule("farm_areas", [])[i].get("cash", 0))


func farm_area_level(i: int) -> int:
	return int(rule("farm_areas", [])[i].get("level", 1))


## The area a cell is in, or -1.
func farm_area_at(cell: Vector2i) -> int:
	for i in farm_area_count():
		if farm_area_rect(i).has_point(cell):
			return i
	return -1


## A locked area can be opened once it touches an open one.
func farm_area_reachable(i: int) -> bool:
	if farm_area_open(i):
		return false
	var r := farm_area_rect(i).grow(1)
	for j in farm_areas:
		if r.intersects(farm_area_rect(j)):
			return true
	return false


func open_farm_area(i: int) -> bool:
	if not farm_area_reachable(i):
		return false
	if farm_level < farm_area_level(i):
		_refuse("Reach farm level %d to open this land." % farm_area_level(i))
		return false
	var price := farm_area_price(i)
	if cash < price:
		_refuse("You need %d cash to open this land." % price)
		return false
	cash -= price
	farm_areas.append(i)
	sound.emit("spend")
	farm_area_opened.emit(i)
	_changed()
	return true


## True when every cell of `r` is in an open area.
func farm_rect_open(r: Rect2i) -> bool:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if not farm_area_open(farm_area_at(Vector2i(x, y))):
				return false
	return true


func farm_max_level() -> int:
	return rule("farm_level_xp", [0]).size()


## Farm XP needed to reach the next farm level from this one's start, or -1 at the top.
func farm_level_goal() -> int:
	var table: Array = rule("farm_level_xp", [0])
	return int(table[farm_level]) if farm_level < table.size() else -1


func farm_level_start() -> int:
	var table: Array = rule("farm_level_xp", [0])
	return int(table[farm_level - 1])


func add_farm_xp(amount: int) -> void:
	farm_xp += amount
	while farm_level < farm_max_level() and farm_xp >= farm_level_goal():
		farm_level += 1
		var gift_energy := int(rule("farm_level_energy", 20)) * farm_level
		var gift_bolts := int(rule("farm_level_bolts", 2)) * farm_level
		gain_energy(gift_energy)
		bolts += gift_bolts
		sound.emit("level_up")
		farm_level_up.emit(farm_level, gift_energy, gift_bolts)
	_changed()



# --- World renovations -----------------------------------------------------------
# Restaurants around the world, renovated one after another with coins. Each has
# a list of steps; every step adds pieces to its room. Finishing one gives bolts
# and energy, and the next opens at its player level.

func restaurant_ids() -> Array:
	return rule("restaurants", []).map(func(r): return str(r["id"]))


func restaurant_data(id: String) -> Dictionary:
	for r in rule("restaurants", []):
		if str(r.get("id", "")) == id:
			return r
	return {}


func restaurant_steps(id: String) -> Array:
	return restaurant_data(id).get("steps", [])


func steps_done(id: String) -> int:
	return int(renovations.get(id, 0))


func restaurant_finished(id: String) -> bool:
	var steps := restaurant_steps(id)
	return not steps.is_empty() and steps_done(id) >= steps.size()


## A restaurant opens at its level once the one before it is finished. One with
## no steps yet is coming later.
func restaurant_open(id: String) -> bool:
	var data := restaurant_data(id)
	if data.is_empty() or restaurant_steps(id).is_empty():
		return false
	# A restaurant already started (an older save) stays open below its level
	if level < int(data.get("unlock_level", 1)) and steps_done(id) == 0:
		return false
	if not renovation_unlocked:
		return false
	var ids := restaurant_ids()
	var at := ids.find(id)
	return at <= 0 or restaurant_finished(ids[at - 1])


## The next step's numbers, or {} when the restaurant is finished.
func next_renovation(id: String) -> Dictionary:
	var steps := restaurant_steps(id)
	var done := steps_done(id)
	return steps[done] if done < steps.size() else {}


## Renovation opens once, at its level, when the player has saved the coins it
## asks for (10,000) at one time.
func _check_renovation_unlock() -> void:
	if renovation_unlocked:
		return
	var r: Dictionary = rule("renovation_unlock", {})
	if r.is_empty():
		renovation_unlocked = true
		return
	if level >= int(r.get("level", 15)) and coins >= int(r.get("coins", 10000)):
		renovation_unlocked = true
		toast.emit("You saved %d coins: renovation is open!" % int(r.get("coins", 10000)))


## The level and coins renovation opens at.
func renovation_unlock_level() -> int:
	return int(rule("renovation_unlock", {}).get("level", 1))


func renovation_unlock_coins() -> int:
	return int(rule("renovation_unlock", {}).get("coins", 0))


## Coins kept for stall taps, which renovation never spends: 2,000 and 50 a level.
func stall_reserve() -> int:
	var r: Dictionary = rule("renovation_unlock", {})
	return int(r.get("reserve", 0)) + int(r.get("reserve_per_level", 0)) * level


## What renovation can spend: the coins above the stall reserve.
func renovation_money() -> int:
	return maxi(0, coins - stall_reserve())


## Twenty taps at the player's dearest stall: what a purchase warns about leaving.
func tap_reserve() -> int:
	var dearest := 0
	for st in placed_stalls():
		dearest = maxi(dearest, GameData.shop_tap_price(str(st["kind"]), int(st["level"])))
	return dearest * int(rule("spend_warning_taps", 20))


## Whether paying `price` would leave fewer coins than tap_reserve().
func spend_leaves_short(price: int) -> bool:
	return coins >= price and coins - price < tap_reserve()


## The highest level a stall can reach at the player's level: 3 early, 4 from
## level 25, 5 from level 45.
func stall_level_cap() -> int:
	var cap := GameData.max_stall_level()
	for pair in rule("stall_level_caps", []):
		if level >= int(pair[0]):
			cap = int(pair[1])
	return mini(cap, GameData.max_stall_level())


## The player level the next stall level opens at, or 0 if it's open.
func stall_level_opens(stall_level: int) -> int:
	for pair in rule("stall_level_caps", []):
		if int(pair[1]) >= stall_level:
			return int(pair[0]) if int(pair[0]) > level else 0
	return 0


## Takes a stall down one level, for free; the stall that went into that merge
## is gone. A way out when coins run short: a level 1 fruit or vegetable stall
## taps for energy only.
func drop_stall_level(uid: int) -> bool:
	var s := stall(uid)
	if s.is_empty() or int(s["level"]) <= 1:
		return false
	s["level"] = int(s["level"]) - 1
	s["stock"] = mini(int(s["stock"]), stall_stock_cap())
	_layout_dirty = true
	sound.emit("drop")
	_changed()
	return true


func renovate(id: String) -> bool:
	var step := next_renovation(id)
	if not restaurant_open(id) or step.is_empty():
		return false
	var price := int(step.get("coins", 0))
	if renovation_money() < price:
		_refuse("Renovation only uses coins above the %d kept for your stalls. You need %d more." % [stall_reserve(), price - renovation_money()])
		return false
	coins -= price
	sound.emit("spend")
	renovations[id] = steps_done(id) + 1
	renovated.emit(id, steps_done(id) - 1)
	if restaurant_finished(id):
		var reward: Dictionary = restaurant_data(id).get("reward", {})
		var b := int(reward.get("bolts", 0))
		var e := int(reward.get("energy", 0))
		bolts += b
		gain_energy(e)
		var kinds: Array = []
		if b > 0:
			kinds.append("bolts")
		if e > 0:
			kinds.append("energy")
		gained.emit(kinds)
		restaurant_done.emit(id, b, e)
		toast.emit("%s is renovated! +%d bolts, +%d energy." % [str(restaurant_data(id)["name"]), b, e])
	_changed()
	return true


# --- The local market ----------------------------------------------------------
# Every stall in the dock stands on a spot in the local market. Each stall kind
# has its own area there, which opens with the kind (by player level) and starts
# with a few spots; coins upgrade an area for one more spot and a nicer look.
# A stall with no free spot waits in storage, and can still be merged.

func market_max_level() -> int:
	return int(rule("market_max_level", 5))


func market_level(kind: String) -> int:
	return clampi(int(market.get(kind, 1)), 1, market_max_level())


func market_spots(kind: String) -> int:
	return int(rule("market_base_spots", 2)) + market_level(kind) - 1


func market_area_open(kind: String) -> bool:
	return GameData.shops.has(kind) and stall_kind_unlocked(kind)


func placed_stalls() -> Array:
	return stalls.filter(func(s): return bool(s.get("placed", true)))


func placed_of(kind: String) -> Array:
	return stalls.filter(func(s): return s["kind"] == kind and bool(s.get("placed", true)))


func stored_stalls(kind := "") -> Array:
	return stalls.filter(func(s): return not bool(s.get("placed", true)) and (kind == "" or s["kind"] == kind))


func free_spots(kind: String) -> int:
	return maxi(0, market_spots(kind) - placed_of(kind).size())


## Coins for the area's next spot, or -1 at the top level.
func market_upgrade_price(kind: String) -> int:
	var prices: Array = rule("market_upgrade_coins", [300, 900, 2500, 6000])
	var at := market_level(kind) - 1
	if at >= prices.size() or market_level(kind) >= market_max_level():
		return -1
	var factor := 1.0 + float(maxi(0, GameData.shop_order.find(kind))) * float(rule("market_kind_step", 0.5))
	return int(round(float(prices[at]) * factor / 10.0)) * 10


func upgrade_market(kind: String) -> bool:
	var price := market_upgrade_price(kind)
	if not market_area_open(kind) or price < 0:
		return false
	if coins < price:
		_refuse("You need %d coins to upgrade this area." % price)
		return false
	coins -= price
	sound.emit("spend")
	market[kind] = market_level(kind) + 1
	_fill_spots(kind)
	market_upgraded.emit(kind)
	built.emit("market")
	_changed()
	return true


## Puts a stall from storage on a free spot in its area.
func place_stall(uid: int) -> bool:
	var s := stall(uid)
	if s.is_empty() or bool(s.get("placed", true)):
		return false
	if free_spots(str(s["kind"])) <= 0:
		_refuse("No free spot. Upgrade the area, or merge two stalls.")
		return false
	_set_placed(s)
	_changed()
	return true


## Takes a stall off its spot into storage. The last one of a kind stays.
func store_stall(uid: int) -> bool:
	var s := stall(uid)
	if s.is_empty() or not bool(s.get("placed", true)):
		return false
	if placed_of(str(s["kind"])).size() <= 1:
		_refuse("Keep at least one %s in the market." % str(GameData.shops[s["kind"]]["name"]))
		return false
	_refill(s, now())
	s["placed"] = false
	_layout_dirty = true
	_changed()
	return true


func _set_placed(s: Dictionary) -> void:
	_refill(s, now())
	s["placed"] = true
	s["clock"] = now() if int(s["stock"]) >= stall_stock_cap() else float(s["clock"])
	_layout_dirty = true
	stall_placed.emit(int(s["uid"]))


## Fills free spots of an area from storage, highest level first.
func _fill_spots(kind: String) -> void:
	var waiting := stored_stalls(kind)
	waiting.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
	for s in waiting:
		if free_spots(kind) <= 0:
			break
		_set_placed(s)


## Stalls beyond an area's spots (an old save) go to storage, lowest level first.
func _fit_market() -> void:
	for kind in GameData.shop_order:
		var here := placed_of(kind)
		here.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
		for i in range(market_spots(kind), here.size()):
			here[i]["placed"] = false
			_layout_dirty = true


## Brings items back to a stall for the time passed. True if any came back.
func _refill(s: Dictionary, t: float) -> bool:
	var cap := stall_stock_cap()
	if int(s["stock"]) >= cap:
		s["clock"] = t
		return false
	var interval := stall_refill_seconds(s)
	var gained := int(floor((t - float(s["clock"])) / interval))
	if gained <= 0:
		return false
	s["stock"] = mini(cap, int(s["stock"]) + gained)
	s["clock"] = t if int(s["stock"]) >= cap else float(s["clock"]) + gained * interval
	return true


## Seconds until the stall's next item comes back (0 when it is full).
func stall_wait(s: Dictionary) -> int:
	if int(s["stock"]) >= stall_stock_cap():
		return 0
	return maxi(0, int(ceil(float(s["clock"]) + stall_refill_seconds(s) - now())))


## Seconds between items coming back to a stall: its level's time, shortened by
## its farm land's boost.
func stall_refill_seconds(s: Dictionary) -> float:
	return GameData.stall_refill_seconds(int(s["level"])) * (1.0 - farm_boost(str(s["kind"])))


func free_tap_ready() -> bool:
	return now() >= free_tap_at


## Tap a stall: one random item from what its level has unlocked, for its
## coins and 1 energy (or free once every few hours). It takes one item from
## the stall's stock, which comes back over time.
func stall_tap(uid: int) -> void:
	var s := stall(uid)
	if s.is_empty() or not bool(s.get("placed", true)):
		return
	var kind: String = s["kind"]
	_refill(s, now())
	if guide_drops.has(kind):
		_guide_tap(s)
		return
	if int(s["stock"]) <= 0:
		_refuse(("Sold out. One comes back in %s." % time_text(stall_wait(s)))
				+ (" Hold the stall to use a restock crate." if restocks > 0 or small_restocks > 0 else ""))
		return
	var free := free_tap_ready()
	var price := 0 if free else GameData.shop_tap_price(kind, int(s["level"]))
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		_refuse("The board is full. Merge or serve to make room.")
		return
	if energy < 1 and not free:
		_refuse("Out of energy. You get 1 back every %s." % time_text(int(float(GameData.settings.get("minutes_per_energy", 2)) * 60.0)))
		return
	if coins < price:
		_refuse("You need %d coins." % price)
		return
	if not free:
		energy -= 1   # the free tap costs nothing at all
	coins -= price
	if free:
		free_tap_at = now() + float(rule("free_tap_hours", 4)) * 3600.0
	_take_stock(s)
	board[cell] = roll_tap(kind, int(s["level"]))
	item_added.emit(cell)
	sound.emit("pop")
	_changed()


## How often a stall tap is steered towards what the orders need: often at
## first, less as the levels go up, so later on luck matters more.
func helpful_chance(at_level: int) -> float:
	var r: Dictionary = rule("helpful_drop_chance", {})
	var start := float(r.get("start", 0.8))
	var end := float(r.get("end", 0.4))
	var end_level := maxi(2, int(r.get("end_level", 40)))
	var t := clampf(float(at_level - 1) / float(end_level - 1), 0.0, 1.0)
	return lerpf(start, end, t)


## The chain items this level's unserved orders still need and the board
## doesn't hold, with the ingredients of their dishes and prep items
## (customers who pay coins only don't count). Item id -> true.
func needed_items() -> Dictionary:
	var orders: Array = []
	for e in batch:
		if not e["done"]:
			orders.append(e["order"])
			if e.get("order2", "") != "":
				orders.append(e["order2"])
	var counts := holdings()
	var need := {}
	for id in orders:
		_collect_needs(id, counts, need, 0)
	return need


func _collect_needs(id: String, counts: Dictionary, need: Dictionary, depth: int) -> void:
	if depth > 4:
		return
	if counts.get(id, 0) > 0:
		return
	if GameData.is_item(id):
		need[id] = true
	elif GameData.is_recipe(id):
		for ingredient in GameData.entry(id)["ingredients"]:
			_collect_needs(ingredient, counts, need, depth + 1)


## One stall tap's item. The chain is the stall's main one or, a quarter of
## the time, its side one. With helpful_chance() the item is on the way to
## something this level's orders need from that chain (that item, or a lower
## one); otherwise it follows the stall's usual odds.
func roll_tap(kind: String, stall_level: int) -> String:
	# The main chain or the side chain, with the stall's usual share (a
	# quarter for the side chain), whether or not the tap is steered
	var shop: Dictionary = GameData.shops[kind]
	var side := rng.randf() < GameData.side_share()
	var need := needed_items()
	var helping := rng.randf() < tap_help(kind, need)
	if helping:
		# The help may also pick the stall's other chain when only that one is needed
		var main_needs := need.keys().any(func(id): return GameData.items[id]["chain"] == shop["main_chain"])
		var side_needs := need.keys().any(func(id): return GameData.items[id]["chain"] == shop["side_chain"])
		if main_needs != side_needs:
			side = side_needs
	var chain: String = shop["side_chain" if side else "main_chain"]
	var odds := GameData.drop_odds(chain, stall_level, side)
	var ids: Array = []
	var weights: Array = []
	if helping:
		var top := 0
		for id in need:
			if GameData.items[id]["chain"] == chain:
				top = maxi(top, GameData.tier(id))
		for t in mini(top, odds.size()):
			if float(odds[t]) > 0.0:
				ids.append(GameData.chain_items[chain][t])
				weights.append(float(odds[t]))
	if ids.is_empty():
		for t in odds.size():
			ids.append(GameData.chain_items[chain][t])
			weights.append(float(odds[t]))
	return ids[rng.rand_weighted(PackedFloat32Array(weights))]


## How often a tap at a stall of `kind` leans toward what this level's orders
## still need. More when that stall is about to run short of it (its stock
## won't cover the taps the missing food takes), less as the player levels up;
## the farm doesn't change it, it only refills the stalls faster.
func tap_help(kind: String, need: Dictionary) -> float:
	var r: Dictionary = rule("tap_help", {})
	if r.is_empty():
		return helpful_chance(level)
	var shop: Dictionary = GameData.shops[kind]
	var taps := 0.0
	for id in need:
		var chain: String = GameData.items[id]["chain"]
		if chain == shop["main_chain"] or chain == shop["side_chain"]:
			taps += pow(2.0, GameData.tier(id) - 1) / maxf(0.1, _units_per_tap(chain, kind))
	if taps <= 0.0:
		return 0.0
	var stock := 0
	for st in placed_of(kind):
		stock += int(st["stock"])
	var points: Array = r.get("short" if taps > float(stock) else "calm", [[1, 0.1]])
	return _by_level(points, level)


## A value that follows the level along [[level, value], ...] points, straight
## lines between them, flat past the ends.
static func _by_level(points: Array, at_level: int) -> float:
	if points.is_empty():
		return 0.0
	if at_level <= int(points[0][0]):
		return float(points[0][1])
	for k in range(1, points.size()):
		if at_level <= int(points[k][0]):
			var a: Array = points[k - 1]
			var b: Array = points[k]
			return lerpf(float(a[1]), float(b[1]), float(at_level - int(a[0])) / float(maxi(1, int(b[0]) - int(a[0]))))
	return float(points[-1][1])


## How much of a chain (in its first-tier items) one tap of a stall gives on average.
func _units_per_tap(chain: String, kind: String) -> float:
	var shop: Dictionary = GameData.shops[kind]
	var side: bool = shop["side_chain"] == chain
	var best := 1
	for st in placed_of(kind):
		best = maxi(best, int(st["level"]))
	var odds := GameData.drop_odds(chain, best, side)
	var units := 0.0
	for t in odds.size():
		units += float(odds[t]) * pow(2.0, t)
	return units * (GameData.side_share() if side else 1.0 - GameData.side_share())


func _take_stock(s: Dictionary) -> void:
	if int(s["stock"]) >= stall_stock_cap():
		s["clock"] = now()
	s["stock"] = int(s["stock"]) - 1


## A stall tap during the guide: drops the guide's next item, or says to
## follow the guide when this stall's turn hasn't come.
func _guide_tap(s: Dictionary) -> void:
	var queue: Array = guide_drops[s["kind"]]
	if queue.is_empty():
		toast.emit("Follow the guide for now.")
		return
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		_refuse("The board is full. Merge or serve to make room.")
		return
	if not guide_practice:
		# A real purchase, like any other tap (the free tap counts too).
		var free := free_tap_ready()
		var price := 0 if free else GameData.shop_tap_price(s["kind"], int(s["level"]))
		if (energy < 1 and not free) or coins < price:
			_refuse("You need 1 energy.")
			return
		if not free:
			energy -= 1
		coins -= price
		if free:
			free_tap_at = now() + float(rule("free_tap_hours", 4)) * 3600.0
	if int(s["stock"]) > 0:
		_take_stock(s)
	board[cell] = queue.pop_front()
	item_added.emit(cell)
	sound.emit("pop")
	_changed()


# --- Machines ------------------------------------------------------------------

func _add_machine(kind: String, machine_level: int) -> Dictionary:
	var m := {"uid": next_uid, "kind": kind, "level": machine_level, "slot": first_free_slot(),
			"contents": [], "recipe": "", "end": 0.0}
	next_uid += 1
	machines.append(m)
	_layout_dirty = true
	return m


func machine(uid: int) -> Dictionary:
	for m in machines:
		if int(m["uid"]) == uid:
			return m
	return {}


func machines_of(kind: String) -> Array:
	return machines.filter(func(m): return m["kind"] == kind)


func machine_kind_unlocked(kind: String) -> bool:
	return level >= int(GameData.machines[kind]["unlock_level"])


func slots_per_page() -> int:
	return int(rule("grid_columns", 5)) * int(rule("grid_rows", 2))


func machine_at(slot: int) -> Dictionary:
	for m in machines:
		if int(m["slot"]) == slot:
			return m
	return {}


func first_free_slot() -> int:
	for slot in pages * slots_per_page():
		if machine_at(slot).is_empty():
			return slot
	return -1


func machine_running(m: Dictionary) -> bool:
	return m["recipe"] != "" and now() < float(m["end"])


func machine_done(m: Dictionary) -> bool:
	return m["recipe"] != "" and now() >= float(m["end"])


func machine_seconds_left(m: Dictionary) -> int:
	return maxi(0, int(ceil(float(m["end"]) - now()))) if m["recipe"] != "" else 0


## Whether the player level has unlocked a recipe.
func recipe_unlocked(recipe: Dictionary) -> bool:
	return level >= int(recipe["unlock_level"])


## Whether some machine the player owns can make a recipe now: its kind, at
## the machine level the recipe needs, with the player level reached.
func can_make(recipe: Dictionary) -> bool:
	if not recipe_unlocked(recipe):
		return false
	for m in machines_of(recipe["machine"]):
		if int(m["level"]) >= int(recipe["machine_level"]):
			return true
	return false


## True if every item of `part` is in `whole` (counting repeats).
static func _covers(whole: Array, part: Array) -> bool:
	var left := whole.duplicate()
	for x in part:
		var i := left.find(x)
		if i < 0:
			return false
		left.remove_at(i)
	return true


static func _same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and _covers(a, b)


## The recipe a machine's contents make right now, or {} if they make none it can start.
func machine_ready_recipe(m: Dictionary) -> Dictionary:
	if m.is_empty() or m["recipe"] != "" or m["contents"].is_empty():
		return {}
	for recipe in GameData.recipes_for(m["kind"]):
		if _same(recipe["ingredients"], m["contents"]) and recipe_unlocked(recipe) \
				and int(m["level"]) >= int(recipe["machine_level"]):
			return recipe
	return {}


## Drop a board item into a machine in the station grid. It is taken only if
## it is a step towards a recipe this machine can make.
func machine_drop(uid: int, from: int) -> void:
	var m := machine(uid)
	if m.is_empty() or not is_open(from) or board[from] == "" or int(m["slot"]) < 0:
		return
	var id: String = board[from]
	var name := str(GameData.machines[m["kind"]]["name"]).to_lower()
	if machine_running(m):
		_refuse("The %s is busy." % name)
		return
	if machine_done(m):
		_refuse("Collect what the %s made first." % name)
		return
	if GameData.is_dish(id):
		_refuse("This dish is ready. Serve it to a customer.")
		return
	var combo: Array = m["contents"].duplicate()
	combo.append(id)
	var ok := false
	var locked_level := 0
	var machine_needed := 0
	for recipe in GameData.recipes_for(m["kind"]):
		if not _covers(recipe["ingredients"], combo):
			continue
		if not recipe_unlocked(recipe):
			if locked_level == 0 or int(recipe["unlock_level"]) < locked_level:
				locked_level = int(recipe["unlock_level"])
			continue
		if int(m["level"]) < int(recipe["machine_level"]):
			if machine_needed == 0 or int(recipe["machine_level"]) < machine_needed:
				machine_needed = int(recipe["machine_level"])
			continue
		ok = true
	if not ok:
		if machine_needed > 0:
			_refuse("That recipe needs a level %d %s." % [machine_needed, name])
		elif locked_level > 0:
			_refuse("That recipe unlocks at level %d." % locked_level)
		elif m["contents"].is_empty():
			_refuse("The %s doesn't use %s." % [name, GameData.display_name(id).to_lower()])
		else:
			_refuse("No recipe uses %s." % _names(combo))
		return
	board[from] = ""
	m["contents"].append(id)
	sound.emit("drop")
	_changed()


## Tap the play button: the machine starts cooking what is in it.
func machine_start(uid: int) -> void:
	var m := machine(uid)
	var recipe := machine_ready_recipe(m)
	if recipe.is_empty():
		return
	m["recipe"] = recipe["id"]
	m["end"] = now() + GameData.recipe_seconds(recipe["id"], int(m["level"]))
	sound.emit("cook_" + str(m["kind"]))   # each station has its own sound
	_changed()


## Stops a running job; its ingredients stay in the machine.
func machine_stop(uid: int) -> void:
	var m := machine(uid)
	if m.is_empty() or not machine_running(m):
		return
	m["recipe"] = ""
	m["end"] = 0.0
	_changed()


## Tap a finished machine: what it made goes to the nearest empty board cell.
func machine_collect(uid: int) -> void:
	var m := machine(uid)
	if m.is_empty() or not machine_done(m):
		return
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		_refuse("The board is full. Merge or serve to make room.")
		return
	board[cell] = m["recipe"]
	m["recipe"] = ""
	m["end"] = 0.0
	m["contents"] = []
	item_added.emit(cell)
	sound.emit("collect")
	_changed()


## Takes an ingredient back out of an idle machine onto the board.
func machine_take_back(uid: int, index: int) -> void:
	var m := machine(uid)
	if m.is_empty() or m["recipe"] != "" or index < 0 or index >= m["contents"].size():
		return
	var cell := nearest_empty(_drop_point())
	if cell < 0:
		_refuse("The board is full. Merge or serve to make room.")
		return
	board[cell] = m["contents"][index]
	m["contents"].remove_at(index)
	item_added.emit(cell)
	sound.emit("drop")
	_changed()


## Moves a machine to another slot of the station grid, swapping with the
## machine there. A working machine keeps its timer.
func move_machine(uid: int, slot: int) -> void:
	var m := machine(uid)
	if m.is_empty() or slot < 0 or slot >= pages * slots_per_page() or int(m["slot"]) == slot:
		return
	var other := machine_at(slot)
	if not other.is_empty():
		other["slot"] = m["slot"]
	m["slot"] = slot
	_layout_dirty = true
	sound.emit("drop")
	_changed()


## Puts a spare machine from the workshop into the first empty grid slot.
func place_machine(uid: int) -> void:
	var m := machine(uid)
	if m.is_empty() or int(m["slot"]) >= 0:
		return
	var slot := first_free_slot()
	if slot < 0:
		_refuse("The station grid is full. Buy another page in the shop.")
		return
	m["slot"] = slot
	m.erase("stored")
	_layout_dirty = true
	sound.emit("drop")
	_changed()


## Puts a station from the grid into the storage crate. It has to be empty
## and not cooking; its grid slot frees up.
func store_machine(uid: int) -> bool:
	var m := machine(uid)
	if m.is_empty() or int(m["slot"]) < 0:
		return false
	if m["recipe"] != "" or not m["contents"].is_empty():
		_refuse("Empty the station before you store it.")
		return false
	m["slot"] = -1
	m["stored"] = true
	_layout_dirty = true
	sound.emit("drop")
	_changed()
	return true


## The stations in the storage crate (and any waiting for a grid slot).
func stored_machines() -> Array:
	return machines.filter(func(m): return int(m["slot"]) < 0)


func _place_spares() -> void:
	for m in machines:
		if int(m["slot"]) < 0 and not m.get("stored", false):
			var slot := first_free_slot()
			if slot < 0:
				return
			m["slot"] = slot
			_layout_dirty = true


func _names(ids: Array) -> String:
	var names: Array = []
	for id in ids:
		names.append(GameData.display_name(id).to_lower())
	return " and ".join(PackedStringArray(names))


# --- The workshop: parts, building and merging ------------------------------

func part_count(id: String) -> int:
	return int(parts.get(id, 0))


func _give_part(id: String, n := 1) -> void:
	parts[id] = part_count(id) + n
	if parts[id] <= 0:
		parts.erase(id)


## Merge two of a part into the next one: planks into a stall frame, a
## machine's first part into its second, two second parts into the machine.
## (Two stall frames make a stall: see build_stall.)
func merge_parts(id: String) -> void:
	if part_count(id) < 2 or id == GameData.FRAME:
		return
	var makes := GameData.part_makes(id)
	_give_part(id, -2)
	if makes.begins_with("machine:"):
		var kind := makes.trim_prefix("machine:")
		var m := _add_machine(kind, 1)
		if int(m["slot"]) < 0:
			toast.emit("Your station grid is full, so it waits in the workshop.")
		built.emit(kind)
	else:
		_give_part(makes)
		built.emit(makes)
	_changed()


## Two stall frames make a level 1 stall of an unlocked kind. It joins its
## kind's copies in the dock, full of stock.
func build_stall(kind: String) -> void:
	if part_count(GameData.FRAME) < 2 or not GameData.shops.has(kind) or not stall_kind_unlocked(kind):
		return
	_give_part(GameData.FRAME, -2)
	_add_stall(kind, 1)
	built.emit(kind)
	_changed()


## Two stalls of the same kind and level make one of the next level, in the
## second one's place in the dock, full of stock.
func merge_stalls(uid_a: int, uid_b: int) -> void:
	var a := stall(uid_a)
	var b := stall(uid_b)
	if a.is_empty() or b.is_empty() or uid_a == uid_b or a["kind"] != b["kind"] \
			or int(a["level"]) != int(b["level"]) or int(a["level"]) >= stall_level_cap():
		return
	stalls.erase(a)
	b["placed"] = bool(a.get("placed", true)) or bool(b.get("placed", true))
	b["level"] = int(b["level"]) + 1
	b["stock"] = stall_stock_cap()
	b["clock"] = now()
	_layout_dirty = true
	_fill_spots(str(b["kind"]))
	built.emit(b["kind"])
	_changed()


## Two stalls that can merge: [uid, uid] for a kind and level, or [] if none.
func stall_pair(kind: String, stall_level: int) -> Array:
	var same: Array = stalls.filter(func(s): return s["kind"] == kind and int(s["level"]) == stall_level)
	if same.size() < 2 or stall_level >= stall_level_cap():
		return []
	return [int(same[0]["uid"]), int(same[1]["uid"])]


## Whether the workshop has something to do: two of a part to merge, two frames to
## build a stall from, or two stalls or idle stations of a kind and level to merge.
func workshop_ready() -> bool:
	for id in parts:
		if part_count(id) >= 2:
			return true
	for s in stalls:
		if not stall_pair(str(s["kind"]), int(s["level"])).is_empty():
			return true
	for m in machines:
		if not machine_pair(str(m["kind"]), int(m["level"])).is_empty():
			return true
	return false


## Whether a machine can go into a merge: not working and not holding a
## finished result.
func machine_mergeable(m: Dictionary) -> bool:
	return m["recipe"] == ""


## Two idle machines of a kind and level that can merge, or [].
func machine_pair(kind: String, machine_level: int) -> Array:
	if machine_level >= GameData.max_machine_level():
		return []
	var same: Array = machines.filter(func(m): return m["kind"] == kind and int(m["level"]) == machine_level and machine_mergeable(m))
	if same.size() < 2:
		return []
	# The one that stays (the second) is one with a grid slot, if there is one.
	same.sort_custom(func(x, y): return int(x["slot"]) < 0 and int(y["slot"]) >= 0)
	return [int(same[0]["uid"]), int(same[-1]["uid"])]


## Ingredients two machines hold that would go back to the board in a merge.
func merge_leftovers(uid_a: int, uid_b: int) -> Array:
	var list: Array = []
	for uid in [uid_a, uid_b]:
		list.append_array(machine(uid).get("contents", []))
	return list


## Two idle machines of the same kind and level make one of the next level,
## faster. What they held goes back onto the board; with no room there the
## player chooses: `compost_leftovers` puts it in the compost bin instead.
## Returns false (and changes nothing) when the board has no room for it.
func merge_machines(uid_a: int, uid_b: int, compost_leftovers := false) -> bool:
	var a := machine(uid_a)
	var b := machine(uid_b)
	if a.is_empty() or b.is_empty() or uid_a == uid_b or a["kind"] != b["kind"] \
			or int(a["level"]) != int(b["level"]) or int(a["level"]) >= GameData.max_machine_level() \
			or not machine_mergeable(a) or not machine_mergeable(b):
		return false
	var leftovers := merge_leftovers(uid_a, uid_b)
	if not compost_leftovers and leftovers.size() > empty_cells():
		return false
	for id in leftovers:
		if compost_leftovers:
			_compost_id(id)
		else:
			var cell := nearest_empty(_drop_point())
			board[cell] = id
			item_added.emit(cell)
	machines.erase(a)
	b["level"] = int(b["level"]) + 1
	b["contents"] = []
	if int(b["slot"]) < 0 and int(a["slot"]) >= 0:
		b["slot"] = a["slot"]
	_layout_dirty = true
	built.emit(b["kind"])
	_changed()
	return true


# --- The market ----------------------------------------------------------------

func plank_price() -> int:
	return int(rule("plank_price", 20)) + int(rule("plank_price_step", 2)) * planks_bought


## A machine's first part: a quarter of the machine's price, 25% more for each
## machine's worth (4 parts) bought before.
func part_price(kind: String) -> int:
	var base := int(GameData.machines[kind]["parts"][0]["coins"])
	var worth := int(parts_bought.get(kind, 0)) / 4
	return int(round(base * (1.0 + float(rule("part_price_step", 0.25)) * worth)))


func page_price() -> int:
	var prices: Array = rule("grid_page_prices", [0, 2000, 10000, 40000])
	return int(prices[pages]) if pages < prices.size() else -1


func _pay_coins(price: int) -> bool:
	if coins < price:
		_refuse("You need %d coins." % price)
		return false
	coins -= price
	sound.emit("spend")
	return true


func _pay_bolts(price: int) -> bool:
	if bolts < price:
		_refuse("You need %d bolts. You earn bolts by levelling up." % price)
		return false
	bolts -= price
	sound.emit("bolts")
	return true


func buy_plank() -> void:
	if _pay_coins(plank_price()):
		planks_bought += 1
		_give_part(GameData.PLANKS)
		_changed()


func buy_part(kind: String) -> void:
	if not machine_kind_unlocked(kind):
		return
	if _pay_coins(part_price(kind)):
		parts_bought[kind] = int(parts_bought.get(kind, 0)) + 1
		_give_part(GameData.machine_part(kind, 1))
		_changed()


func buy_frame() -> void:
	if _pay_bolts(int(rule("frame_bolts", 3))):
		_give_part(GameData.FRAME)
		_changed()


func buy_second_part(kind: String) -> void:
	if machine_kind_unlocked(kind) and _pay_bolts(int(GameData.machines[kind]["parts"][1]["bolts"])):
		_give_part(GameData.machine_part(kind, 2))
		_changed()


func buy_ready_stall(kind: String) -> void:
	if stall_kind_unlocked(kind) and _pay_bolts(int(rule("ready_stall_bolts", 5))):
		_add_stall(kind, 1)
		built.emit(kind)
		_changed()


func buy_ready_machine(kind: String) -> void:
	if machine_kind_unlocked(kind) and _pay_bolts(int(GameData.machines[kind]["ready_bolts"])):
		var m := _add_machine(kind, 1)
		if int(m["slot"]) < 0:
			toast.emit("Your station grid is full, so it waits in the workshop.")
		built.emit(kind)
		_changed()


# --- Speed-ups -------------------------------------------------------------------
# A kitchen timer finishes a station's cooking at once; a restock crate fills
# a stall's stock at once. Level-ups give them, and the shop sells them for bolts.

## How many of each speed-up a level-up to `at_level` gives.
func speedups_for_level(at_level: int) -> int:
	var r: Dictionary = rule("speedups", {})
	if at_level < int(r.get("from_level", 2)):
		return 0
	return int(r.get("every_5th_level", 2)) if at_level % 5 == 0 else int(r.get("per_level", 1))


func timer_price() -> int:
	return int(rule("speedups", {}).get("timer_bolts", 8))


func restock_price() -> int:
	return int(rule("speedups", {}).get("restock_bolts", 10))


func buy_timer() -> void:
	if _pay_bolts(timer_price()):
		timers += 1
		_changed()


func buy_restock() -> void:
	if _pay_bolts(restock_price()):
		restocks += 1
		_changed()


## Uses a kitchen timer on a cooking station: what it makes is done now.
func use_timer(uid: int) -> bool:
	var m := machine(uid)
	if m.is_empty() or not machine_running(m):
		return false
	if timers <= 0:
		_refuse("You have no kitchen timers. Level up or buy one in the shop.")
		return false
	timers -= 1
	m["end"] = now()
	sound.emit("bolts")
	_changed()
	return true


## Uses a restock crate on a stall that isn't full: its stock fills up now.
func use_restock(uid: int) -> bool:
	var s := stall(uid)
	if s.is_empty() or int(s["stock"]) >= stall_stock_cap():
		return false
	if restocks <= 0:
		_refuse("You have no restock crates. Level up or buy one in the shop.")
		return false
	restocks -= 1
	s["stock"] = stall_stock_cap()
	s["clock"] = now()
	sound.emit("bolts")
	_changed()
	return true



## Uses a small restock crate on a stall that isn't full: a quarter of its
## stock comes back now.
func use_small_restock(uid: int) -> bool:
	var s := stall(uid)
	if s.is_empty() or int(s["stock"]) >= stall_stock_cap():
		return false
	if small_restocks <= 0:
		_refuse("You have no small restock crates. You get one each level-up.")
		return false
	small_restocks -= 1
	s["stock"] = mini(stall_stock_cap(), int(s["stock"]) + small_restock_amount())
	if int(s["stock"]) >= stall_stock_cap():
		s["clock"] = now()
	sound.emit("bolts")
	_changed()
	return true


func small_restock_amount() -> int:
	return maxi(1, int(round(stall_stock_cap() * float(rule("small_restock_share", 0.25)))))

func buy_page() -> void:
	var price := page_price()
	if price < 0:
		return
	if _pay_coins(price):
		pages += 1
		_place_spares()
		_layout_dirty = true
		toast.emit("A new station page! Swipe the grid up or down.")
		_changed()


# --- The first-sale guide ----------------------------------------------------

## Free cells the guide needs: three lemons at once, then an apple and a carrot.
const GUIDE_ROOM := 3
## Stall taps the guide makes: three at the Fruit stall, one at the Vegetable stall.
const GUIDE_TAPS := {"fruit_stall": 3, "vegetable_stall": 1}
const GUIDE_MACHINES := ["cutting_board", "salad_bowl"]


## How many more empty cells the board needs before the guide can start
## (things in the guide's machines come back to the board first). 0 means it can start.
func guide_room_missing() -> int:
	var need := GUIDE_ROOM
	for kind in GUIDE_MACHINES:
		var m := guide_machine(kind)
		if not m.is_empty():
			need += m["contents"].size() if not machine_done(m) else 1
	return maxi(0, need - empty_cells())


## The machine of a kind the guide uses: the one in the lowest grid slot.
func guide_machine(kind: String) -> Dictionary:
	var best := {}
	for m in machines_of(kind):
		if int(m["slot"]) >= 0 and (best.is_empty() or int(m["slot"]) < int(best["slot"])):
			best = m
	return best


## What the guide's stall taps cost: [coins, energy].
func guide_cost() -> Array:
	var price := 0
	var taps := 0
	for shop in GUIDE_TAPS:
		price += GameData.shop_tap_price(shop) * int(GUIDE_TAPS[shop])
		taps += int(GUIDE_TAPS[shop])
	return [price, taps]


## Gets the game ready for the guide: the guide's machines are cleared
## (a running job stops, a finished result and any ingredients go to the
## board), an extra guide customer who wants the salad joins at the front of
## the row (the waiting customers keep their orders) and stalls drop only what
## the guide hands out. A player short of coins or energy gets a practice
## round. False if the board has no room.
func guide_start(dish := "carrot_and_apple_salad") -> bool:
	for kind in GUIDE_MACHINES:
		if guide_machine(kind).is_empty():
			return false
	if guide_room_missing() > 0:
		return false
	for kind in GUIDE_MACHINES:
		var m := guide_machine(kind)
		if machine_running(m):
			machine_stop(m["uid"])
		if machine_done(m):
			machine_collect(m["uid"])
		while not m["contents"].is_empty():
			machine_take_back(m["uid"], 0)
	seats = seats.filter(func(seat): return not seat.get("guide", false))
	_fill_seats()
	seats.insert(0, {"order": dish, "look": rng.randi_range(0, 999), "guide": true})
	guide_seat = 0
	# The guide's customer stands in for this level's order of the same dish.
	for i in range(1, seats.size()):
		if seats[i].has("batch") and seats[i].get("order", "") == dish:
			seats[i] = {"order": _new_order(i), "look": rng.randi_range(0, 999)}
	var cost := guide_cost()
	guide_practice = coins < int(cost[0]) or energy < int(cost[1])
	guide_drops = {}
	for kind in stall_kinds():
		guide_drops[kind] = []
	_changed()
	return true


## The guide hands the next items to a stall kind.
func guide_give(kind: String, list: Array) -> void:
	guide_drops[kind] = list.duplicate()


## Lessons from a save. A save from before the lessons is a player who is past
## them, so the early ones count as done.
func _load_lessons(data: Dictionary) -> void:
	lessons = {}
	if data.has("lessons"):
		for id in data["lessons"]:
			lessons[str(id)] = true
	else:
		for id in EARLY_LESSONS:
			lessons[id] = true


func lesson_done(id: String) -> bool:
	return lessons.has(id)


func finish_lesson(id: String) -> void:
	if not lessons.has(id):
		lessons[id] = true
		_changed()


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
			var k := _unseated_batch()
			if k >= 0:
				seats[i] = _batch_seat(k)
			else:
				var main := _new_order(i)
				seats[i] = {"order": main, "look": rng.randi_range(0, 999)}
				var side := _companion_for(main)
				if side != "":
					seats[i]["order2"] = side
					seats[i]["got"] = []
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


## The second item of a double order (a dessert or a drink), or "".
func order2_of(seat: int) -> String:
	if seat < 0 or seat >= seats.size():
		return ""
	return str(seats[seat].get("order2", ""))


## What the customer in `seat` still waits for: one item, or the two of a
## double order less what they already got.
func seat_wants(seat: int) -> Array:
	if seat < 0 or seat >= seats.size() or not seats[seat].has("order"):
		return []
	var wants: Array = [seats[seat]["order"]]
	if seats[seat].get("order2", "") != "":
		wants.append(seats[seat]["order2"])
	for id in seats[seat].get("got", []):
		wants.erase(id)
	return wants


## Whether the customer in `seat` already got `id` (one item of a double order).
func seat_got(seat: int, id: String) -> bool:
	return seat >= 0 and seat < seats.size() and seats[seat].get("got", []).has(id)


## What the customer in `seat` pays: both items of a double order together.
func seat_price(seat: int) -> int:
	if order_of(seat) == "":
		return 0
	var price := GameData.order_price(order_of(seat))
	if order2_of(seat) != "":
		price += GameData.order_price(order2_of(seat))
	return price


## Whether the board holds everything the customer in `seat` still waits for.
func seat_ready(seat: int) -> bool:
	var wants := seat_wants(seat)
	if wants.is_empty():
		return false
	# Only what is on the board counts: a dish still in its station has to be
	# taken out first (the station blinks to say it's done).
	var counts := board_counts()
	for id in wants:
		if int(counts.get(id, 0)) <= 0:
			return false
		counts[id] = int(counts[id]) - 1
	return true


## Everything the customers' orders could still be cooked from, each with the
## recipe it goes into next: an ordered dish maps to itself, an ingredient to
## the dish or prep item it is mixed into. A dish or prep item already made
## (on the board or ready in a station) isn't looked into further.
func order_steps() -> Dictionary:
	# Every recipe each item could go into, from the orders waiting now...
	var options := {}   # id -> [[into, root order, order number], ...]
	var counts := holdings()
	var n := 0
	for i in seats.size():
		for id in seat_wants(i):
			_walk_steps(id, id, id, n, counts, options, 0)
			n += 1
	# ...and for each item the one the player is most likely making: the one a
	# station is already being filled for, then the order they last tapped,
	# then the one with most of its ingredients on hand, then the first order.
	var steps := {}
	for id in options:
		var best: Array = options[id][0]
		var best_score := -INF
		for option in options[id]:
			var score := _step_score(option, counts)
			if score > best_score:
				best_score = score
				best = option
		steps[id] = best[0]
	return steps


func _walk_steps(id: String, into: String, root: String, order_number: int, counts: Dictionary,
		options: Dictionary, depth: int) -> void:
	if depth > 5:
		return
	var list: Array = options.get(id, [])
	if not list.any(func(o): return o[0] == into and o[1] == root):
		list.append([into, root, order_number])
	options[id] = list
	if GameData.is_recipe(id) and counts.get(id, 0) == 0:
		for ingredient in GameData.entry(id)["ingredients"]:
			_walk_steps(ingredient, id, root, order_number, counts, options, depth + 1)


## How sure the helper is that an item goes into `option` ([into, root, n]).
func _step_score(option: Array, counts: Dictionary) -> float:
	var into: String = option[0]
	var root: String = option[1]
	var score := -0.01 * float(option[2])
	for recipe in [into, root]:
		if GameData.is_recipe(recipe):
			score += 100.0 * _station_progress(recipe)
	if focus_order != "" and root == focus_order:
		score += 50.0
	if GameData.is_recipe(into):
		score += 10.0 * _on_hand_share(into, counts)
	return score


## How many of a recipe's ingredients sit in an idle station of its kind.
func _station_progress(recipe_id: String) -> int:
	var recipe := GameData.entry(recipe_id)
	var best := 0
	for m in machines_of(str(recipe.get("machine", ""))):
		if m["recipe"] != "" or m["contents"].is_empty() or not _covers(recipe["ingredients"], m["contents"]):
			continue
		best = maxi(best, m["contents"].size())
	return best


## The share of a recipe's ingredients the player holds (0 .. 1).
func _on_hand_share(recipe_id: String, counts: Dictionary) -> float:
	var ingredients: Array = GameData.entry(recipe_id)["ingredients"]
	if ingredients.is_empty():
		return 0.0
	var left := counts.duplicate()
	var have := 0
	for id in ingredients:
		if int(left.get(id, 0)) > 0:
			left[id] = int(left[id]) - 1
			have += 1
	return float(have) / float(ingredients.size())


## The player tapped an order: the helper now leans toward its recipe when an
## item could go into more than one waiting order.
func set_focus(order_id: String) -> void:
	if focus_order != order_id:
		focus_order = order_id
		changed.emit()


func wanted_ids() -> Dictionary:
	var wanted := {}
	for i in seats.size():
		for id in seat_wants(i):
			wanted[id] = true
	return wanted


## How often a main dish comes with a dessert or a drink: from level 12, one
## customer in 4, growing to one in 2 by level 50.
func double_chance(at_level: int) -> float:
	var r: Dictionary = rule("double_orders", {})
	var from := int(r.get("from_level", 12))
	if at_level < from:
		return 0.0
	var t := clampf(float(at_level - from) / float(maxi(1, int(r.get("full_level", 50)) - from)), 0.0, 1.0)
	return lerpf(float(r.get("start", 0.25)), float(r.get("end", 0.5)), t)


## A dessert or a drink to go with a main dish, sometimes: "" when not.
func _companion_for(main: String) -> String:
	if not GameData.is_dish(main) or str(GameData.dishes[main].get("course", "main")) != "main":
		return ""
	if rng.randf() >= double_chance(level):
		return ""
	var sides: Array = available_dishes().filter(func(d): return str(GameData.dishes[d].get("course", "main")) != "main")
	if sides.is_empty():
		return ""
	return sides[rng.randi_range(0, sides.size() - 1)]


## The dishes the player can make now, with the machines they own.
func available_dishes() -> Array:
	var list: Array = []
	for id in GameData.dishes:
		if can_make(GameData.dishes[id]) and _ingredients_makeable(GameData.dishes[id]):
			list.append(id)
	return list


## Every prep item a dish needs can be made with the player's stations, and
## every ingredient comes from a stall the player has.
func _ingredients_makeable(recipe: Dictionary) -> bool:
	for id in recipe["ingredients"]:
		if GameData.is_prep(id):
			if not can_make(GameData.prep[id]) or not _ingredients_makeable(GameData.prep[id]):
				return false
		elif GameData.is_item(id):
			var shop: String = GameData.chains[GameData.items[id]["chain"]]["shop"]
			if not owns_stall_kind(shop):
				return false
	return true


## A recipe shows in full in the recipe book once its level is reached and the
## player has had every one of its ingredients.
func recipe_known(recipe: Dictionary) -> bool:
	if not recipe_unlocked(recipe):
		return false
	for id in recipe["ingredients"]:
		if not found.has(id) and seen_state(id) != "found":
			return false
	return true


## True if the order can be filled from what the player holds, or with one
## more merge. A prep item a dish needs counts if it is held, or if what it is
## made from is.
func fillable(order: String, counts: Dictionary) -> bool:
	return _merges_needed(order, counts, 0) <= 1


## How many merges it takes to have `id` from what is held (99: can't).
func _merges_needed(id: String, counts: Dictionary, depth: int) -> int:
	if counts.get(id, 0) > 0:
		return 0
	if GameData.is_item(id):
		var below := GameData.prev_item(id)
		return 1 if below != "" and counts.get(below, 0) >= 2 else 99
	if depth > 1 or not GameData.is_recipe(id):
		return 99
	var total := 0
	for ingredient in GameData.entry(id)["ingredients"]:
		total += _merges_needed(ingredient, counts, depth + 1)
	return mini(total, 99)


## True if every stall an order draws on has a copy with items left.
func _order_in_stock(id: String) -> bool:
	for kind in order_stalls(id):
		if not placed_stalls().any(func(st): return st["kind"] == kind and int(st["stock"]) > 0):
			return false
	return true


## Picks what a new customer asks for. Early on that is mostly chain items;
## more dishes as the level grows. Sometimes, if no other waiting customer can be served
## from the board (or one more merge), this one can.
func _new_order(seat: int) -> String:
	var id := _pick_new_order(seat)
	_note_asked(id)
	return id


func _pick_new_order(seat: int) -> String:
	var item_choices: Array = []
	var item_weights: Array = []
	var min_tier := int(rule("order_min_tier", 2))
	for kind in stall_kinds():
		for chain in GameData.shops[kind]["chains"]:
			var top := mini(GameData.max_tier(chain), min_tier + 1 + level / 2)
			for t in range(min_tier, top + 1):
				item_choices.append(GameData.chain_items[chain][t - 1])
				item_weights.append(_tier_weight(t - min_tier) * _chain_weight(chain))
	var dish_choices := available_dishes()

	var counts := holdings()
	var others_fillable := false
	for i in seats.size():
		if i != seat and order_of(i) != "" and fillable(order_of(i), counts):
			others_fillable = true
	# Only now and then does this customer want something the board can give,
	# so it doesn't feel arranged (less often as the levels go up).
	if not others_fillable and rng.randf() < helpful_chance(level) * float(rule("fillable_customer_share", 0.5)):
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
			# stall taps and one merge can make.
			var easy: Array = []
			for k in item_choices.size():
				if GameData.tier(item_choices[k]) == min_tier:
					easy.append(item_choices[k])
			return easy[rng.randi_range(0, easy.size() - 1)] if not easy.is_empty() else item_choices[0]

	# Mostly ask for what stalls with stock can make, so an empty stall sends
	# the player to the others
	var empty := float(rule("empty_stall_order_weight", 0.15))
	for k in item_weights.size():
		if not _order_in_stock(item_choices[k]):
			item_weights[k] = float(item_weights[k]) * empty
	if not dish_choices.is_empty() and rng.randf() > empty:
		var stocked: Array = dish_choices.filter(func(d): return _order_in_stock(d))
		if not stocked.is_empty() or item_choices.any(func(id): return _order_in_stock(id)):
			dish_choices = stocked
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
	var wants := seat_wants(seat)
	if not wants.has(board[from]):
		var names: Array = wants.map(func(id): return GameData.display_name(id).to_lower())
		_refuse("This customer wants %s." % " and ".join(names))
		return
	if wants.size() > 1:
		# One item of a double order: the customer keeps it and waits for the other.
		seats[seat]["got"].append(board[from])
		board[from] = ""
		served_part.emit(seat)
		_changed()
		return
	board[from] = ""
	var paid := seat_price(seat)
	var gained := _batch_xp_for(seat, order)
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


## The Serve button: hands over everything the customer waits for, when the
## board holds it all. Returns false when something is missing.
func serve_all(seat: int) -> bool:
	if not seat_ready(seat):
		return false
	for id in seat_wants(seat):
		var from := -1
		for i in board.size():
			if board[i] == id and is_open(i):
				from = i
				break
		if from < 0:
			return false
		serve(seat, from)
	return true


## Tap the X on a customer to send them away; someone new comes in shortly.
func dismiss(seat: int) -> void:
	if order_of(seat) == "":
		return
	if seat == guide_seat:
		_refuse("This customer is part of the guide.")
		return
	if seats[seat].has("batch"):
		_refuse("This order counts toward your level, so it stays.")
		return
	_empty_seat(seat)
	_changed()


# --- This level's orders ---------------------------------------------------------
# Each level has a set of orders made from what the player can make. Serving
# them all is the level: its XP is the total of their XP, harder dishes giving
# more. A dish that opens at this level is always in the set. One order per
# level can be swapped for another. Customers beyond the set pay coins only.

## The last level; its badge is the golden crest.
func max_level() -> int:
	return int(rule("max_level", 130))


func at_max_level() -> bool:
	return level >= max_level()


## How many orders a level's set has: 3 at level 1, one more every 8 levels.
func batch_size(at_level: int) -> int:
	var start := int(rule("batch_orders_start", 3))
	var every := maxi(1, int(rule("batch_orders_every", 8)))
	return mini(int(rule("batch_orders_max", 8)), start + (at_level - 1) / every)


## The XP that finishes this level: the total of its orders.
func xp_needed() -> int:
	var total := 0
	for entry in batch:
		total += int(entry["xp"])
	return total if total > 0 else GameData.xp_to_next(level)


func batch_left() -> int:
	return batch.filter(func(e): return not e["done"]).size()


func batch_done_count() -> int:
	return batch.size() - batch_left()


## What a new customer could ask for at this level: chain items from the
## player's stalls and the dishes they can make.
func _order_choices() -> Dictionary:
	var items: Array = []
	var weights: Array = []
	# The lowest tier asked for rises every few levels, so later levels ask
	# for longer merges.
	var base := int(rule("order_min_tier", 2)) + (level - 1) / maxi(1, int(rule("order_tier_step_levels", 20)))
	for kind in stall_kinds():
		for chain in GameData.shops[kind]["chains"]:
			var min_tier := mini(base, GameData.max_tier(chain))
			var top := mini(GameData.max_tier(chain), min_tier + 1 + level / 2)
			for t in range(min_tier, top + 1):
				items.append(GameData.chain_items[chain][t - 1])
				weights.append(_tier_weight(t - min_tier) * _chain_weight(chain))
	return {"items": items, "weights": weights, "dishes": available_dishes()}


## Lower tiers of a chain are asked for more often than higher ones, though
## not by much, so a chain's top items (pistachios, lobster) come up too.
func _tier_weight(steps_up: int) -> float:
	return 1.0 / pow(float(steps_up + 1), float(rule("order_tier_weight_power", 1.0)))


## Chains asked for less than their share lately come up more: a chain that
## had its share weighs a third, one that had none weighs the full amount.
func _chain_weight(chain: String) -> float:
	if recent_asks.is_empty():
		return 1.0
	var open := 0
	for kind in stall_kinds():
		open += GameData.shops[kind]["chains"].size()
	var expected := float(recent_asks.size()) / float(maxi(1, open))
	var ratio := float(recent_asks.count(chain)) / maxf(expected, 0.001)
	return 1.0 / (1.0 + float(rule("chain_fairness", 0.0)) * ratio)


## Remembers the chains an order draws on (a dish's ingredients too).
func _note_asked(id: String) -> void:
	var chains := {}
	_order_chains(id, chains, 0)
	for chain in chains:
		recent_asks.append(chain)
	while recent_asks.size() > RECENT_ASKS:
		recent_asks.pop_front()


func _order_chains(id: String, chains: Dictionary, depth: int) -> void:
	if depth > 4:
		return
	if GameData.is_item(id):
		chains[GameData.items[id]["chain"]] = true
	elif GameData.is_recipe(id):
		for ingredient in GameData.entry(id)["ingredients"]:
			_order_chains(ingredient, chains, depth + 1)


## How much more XP an order gives at this level than at level 1.
func xp_factor(at_level: int) -> float:
	return 1.0 + float(rule("xp_growth_per_level", 0.08)) * (at_level - 1)


## The XP one of this level's orders gives: its own XP, grown with the level.
func batch_order_xp(id: String) -> int:
	return maxi(1, int(round(GameData.order_xp(id) * xp_factor(level))))


## Makes this level's set of orders. Dishes that open at this level come first.
func _new_batch() -> void:
	batch_swapped = false
	batch = []
	var n := batch_size(level)
	var choices := _order_choices()
	var dishes: Array = choices["dishes"]
	var share: Dictionary = rule("batch_dish_share", {})
	var dish_share := minf(float(share.get("max", 1.0)),
			float(share.get("start", 0.34)) + float(share.get("per_level", 0.06)) * (level - 1))
	var dish_count := mini(n, int(round(n * dish_share))) if not dishes.is_empty() else 0
	var picks: Array = []
	for id in dishes:
		if int(GameData.dishes[id]["unlock_level"]) == level and picks.size() < n:
			picks.append(id)
	dish_count = maxi(dish_count, picks.size())
	# Each pick leans away from stalls the set already leans on, so when one
	# stall runs dry another order still needs a different one.
	var limit := int(ceil(n / 2.0))
	var uses := {}
	for id in picks:
		_count_stalls(id, uses)
	var items: Array = choices["items"]
	var weights: Array = choices["weights"]
	while picks.size() < dish_count and not dishes.is_empty():
		var fresh: Array = dishes.filter(func(d): return not picks.has(d))
		var dish_pool: Array = fresh if not fresh.is_empty() else dishes
		# Newer dishes come up more often than the first ones
		var dish_weights: Array = dish_pool.map(func(x): return 1.0 + 3.0 * float(GameData.dishes[x]["unlock_level"]) / float(level))
		var d := _spread_pick(dish_pool, dish_weights, uses, limit)
		# When every dish leans on a stall the set already leans on, an
		# ingredient order from another stall takes the slot instead.
		if _stall_load(d, uses) > limit and items.any(func(id): return _stall_load(id, uses) <= limit):
			break
		picks.append(d)
		_count_stalls(d, uses)
	while picks.size() < n and not items.is_empty():
		var fresh_items: Array = []
		var fresh_weights: Array = []
		for k in items.size():
			if not picks.has(items[k]):
				fresh_items.append(items[k])
				fresh_weights.append(weights[k])
		if fresh_items.is_empty():
			fresh_items = items
			fresh_weights = weights
		var id := _spread_pick(fresh_items, fresh_weights, uses, limit)
		picks.append(id)
		_count_stalls(id, uses)
	picks.shuffle()
	for id in picks:
		var entry := {"order": id, "xp": batch_order_xp(id), "done": false}
		_note_asked(id)
		var side := _companion_for(id)
		if side != "":
			entry["order2"] = side
			entry["xp"] = int(entry["xp"]) + batch_order_xp(side)
			_note_asked(side)
		batch.append(entry)


## The kinds of stall an order draws on: the stalls of its chain items, and
## of its dish's and prep items' ingredients. Kind -> true.
func order_stalls(id: String) -> Dictionary:
	var kinds := {}
	_add_order_stalls(id, kinds, 0)
	return kinds


func _add_order_stalls(id: String, kinds: Dictionary, depth: int) -> void:
	if depth > 4:
		return
	if GameData.is_item(id):
		kinds[GameData.chains[GameData.items[id]["chain"]]["shop"]] = true
	elif GameData.is_recipe(id):
		for ingredient in GameData.entry(id)["ingredients"]:
			_add_order_stalls(ingredient, kinds, depth + 1)


func _count_stalls(id: String, uses: Dictionary) -> void:
	for kind in order_stalls(id):
		uses[kind] = int(uses.get(kind, 0)) + 1


## How many of the set's orders the busiest of `id`'s stalls would feed with `id` added.
func _stall_load(id: String, uses: Dictionary) -> int:
	var load := 0
	for kind in order_stalls(id):
		load = maxi(load, int(uses.get(kind, 0)) + 1)
	return load


## Picks one of `pool` (by `weights`, or evenly if none) that keeps every
## stall under `limit` orders of the set; if none can, the one that leans
## least on the busiest stall.
func _spread_pick(pool: Array, weights: Array, uses: Dictionary, limit: int) -> String:
	var ok: Array = []
	var ok_weights: Array = []
	var best := ""
	var best_load := 1 << 30
	for k in pool.size():
		var load := _stall_load(pool[k], uses)
		if load <= limit:
			ok.append(pool[k])
			ok_weights.append(float(weights[k]) if not weights.is_empty() else 1.0)
		if load < best_load or (load == best_load and rng.randf() < 0.5):
			best_load = load
			best = pool[k]
	if ok.is_empty():
		return best
	return ok[rng.rand_weighted(PackedFloat32Array(ok_weights))]


## A customer for this level's order `k`.
func _batch_seat(k: int) -> Dictionary:
	var seat := {"order": batch[k]["order"], "look": rng.randi_range(0, 999), "batch": k}
	if str(batch[k].get("order2", "")) != "":
		seat["order2"] = batch[k]["order2"]
		seat["got"] = []
	return seat


## The first order of the set that is neither served nor waiting at a seat, or -1.
func _unseated_batch() -> int:
	var seated := {}
	for seat in seats:
		if seat.has("batch"):
			seated[int(seat["batch"])] = true
		elif seat.get("guide", false):
			for k in batch.size():
				if batch[k]["order"] == seat.get("order", "") and not batch[k]["done"] and not seated.has(k):
					seated[k] = true
					break
	for k in batch.size():
		if not batch[k]["done"] and not seated.has(k):
			return k
	return -1


## The XP the customer in `seat` gives when served (0: coins only).
func seat_xp(seat: int) -> int:
	if seat < 0 or seat >= seats.size():
		return 0
	var k := int(seats[seat].get("batch", -1))
	if k < 0 and seat == guide_seat:
		if guide_practice:
			return 0
		for j in batch.size():
			if batch[j]["order"] == seats[seat].get("order", "") and not batch[j]["done"]:
				return int(batch[j]["xp"])
	if k < 0 or k >= batch.size() or batch[k]["done"]:
		return 0
	return int(batch[k]["xp"])


## A new set of orders takes the seats of customers who pay coins only.
func _seat_batch() -> void:
	for i in seats.size():
		var seat: Dictionary = seats[i]
		if seat.get("guide", false) or seat.has("batch") or not seat.has("order"):
			continue
		var k := _unseated_batch()
		if k < 0:
			return
		seats[i] = _batch_seat(k)


## The XP serving `seat` gives: its order's XP if it is one of this level's
## set, otherwise none. The guide's customer counts if the set has its dish.
func _batch_xp_for(seat: int, order: String) -> int:
	var k := int(seats[seat].get("batch", -1))
	if k < 0 and seat == guide_seat:
		if guide_practice:
			return 0
		for j in batch.size():
			if batch[j]["order"] == order and not batch[j]["done"]:
				k = j
				break
	if k < 0 or k >= batch.size() or batch[k]["done"]:
		return 0
	batch[k]["done"] = true
	return int(batch[k]["xp"])


func _load_batch(data: Dictionary) -> void:
	batch = []
	for e in data.get("batch", []):
		if e is Dictionary and _known(str(e.get("order", ""))):
			var entry := {"order": str(e["order"]), "xp": int(e.get("xp", 1)), "done": bool(e.get("done", false))}
			if e.get("order2", "") != "" and _known(str(e["order2"])):
				entry["order2"] = str(e["order2"])
			batch.append(entry)
	batch_swapped = bool(data.get("batch_swapped", false))
	if batch.is_empty():
		# A save from before sets of orders: this level starts a fresh set.
		_new_batch()
		xp = 0
		for i in seats.size():
			seats[i].erase("batch")
		_seat_batch()
	else:
		xp = 0
		for e in batch:
			if e["done"]:
				xp += int(e["xp"])
	for i in seats.size():
		var k := int(seats[i].get("batch", -1))
		if k >= batch.size() or (k >= 0 and (batch[k]["done"] or batch[k]["order"] != seats[i].get("order", ""))):
			seats[i].erase("batch")


# --- Compost bin --------------------------------------------------------------
# Items on the board are never sold. Ones the player doesn't need go into the
# compost bin; each fills its bar, higher tiers more. A full bar makes a bag of
# compost, which goes to the farm: a bag on a growing crop halves the time it has left.

func compost_capacity() -> int:
	return int(rule("compost_capacity", 100))


## How much of the bar one item, prep item or dish fills.
func compost_points(id: String) -> int:
	if GameData.is_dish(id):
		return int(rule("compost_dish_points", 40))
	if GameData.is_prep(id):
		return int(rule("compost_prep_points", 20))
	var by_tier: Array = rule("compost_points_by_tier", [5, 10, 20, 35, 55, 80, 100])
	var t := clampi(GameData.tier(id), 1, by_tier.size())
	return int(by_tier[t - 1])


## Drag a board item onto the compost bin.
func compost(from: int) -> void:
	if not is_open(from) or board[from] == "":
		return
	var made := _compost_id(board[from])
	board[from] = ""
	composted.emit(made)
	if made > 0:
		var what := "A bag of compost" if made == 1 else "%d bags of compost" % made
		toast.emit(what + (" went to the farm! Use it to speed up a crop." if farm_open() else " will go to the farm when it opens."))
	_changed()


func _compost_id(id: String) -> int:
	compost_fill += compost_points(id)
	var made := 0
	while compost_fill >= compost_capacity():
		compost_fill -= compost_capacity()
		compost_bags += 1
		made += 1
	return made


## Tap the bin: says where its compost goes.
func tap_compost_bin() -> void:
	if compost_bags <= 0:
		toast.emit("Drag items you don't need onto the bin. A full bin sends a bag of compost to the farm.")
	elif farm_open():
		toast.emit("%d bag%s of compost at the farm. Each one halves a crop's time left." % [compost_bags, "" if compost_bags == 1 else "s"])
	else:
		toast.emit("Your compost waits for the farm, which opens at level %d." % int(rule("farm_unlock_level", 3)))


## A bag of compost on a growing crop: it has half as long left to grow.
func compost_crop(cell: Vector2i) -> bool:
	if tile_state(cell) != "growing":
		return false
	if compost_bags <= 0:
		_refuse("No compost left. A full compost bin in the kitchen sends more.")
		return false
	compost_bags -= 1
	var left := float(farm_tiles[cell]["end"]) - now()
	farm_tiles[cell]["end"] = now() + left * float(rule("compost_speed", 0.5))
	sound.emit("collect")
	farm_tile_changed.emit(cell)
	_changed()
	return true


# --- Levels ----------------------------------------------------------------

func _add_xp(amount: int) -> void:
	if at_max_level():
		return   # the last level: orders still pay coins, but no more levels
	xp += amount
	while xp >= xp_needed() and not at_max_level():
		xp -= xp_needed()
		level += 1
		_new_batch()
		var gift_energy := int(rule("level_gift_energy", 20))
		var gift_coins := int(rule("level_gift_coins_per_level", 10)) * level
		var gift_bolts := GameData.bolts_for_level(level)
		# A level that opens nothing new gives double coins and bolts, and
		# a bundle of planks for the workshop.
		var gap := is_gap_level(level)
		if gap:
			gift_coins *= 2
			gift_bolts *= 2
		# The gifts wait in the rewards panel for the player to claim. A new
		# kind of stall comes with its first stall. A station's four first
		# pieces come one a level, the last on the level its first recipe
		# opens, so the player can merge it just as the recipe unlocks.
		rewards.append({"kind": "coins", "n": gift_coins})
		# Early levels fill the energy bar; later ones give back a share of
		# what is missing (the fuller the bar, the less), plus a small gift.
		var share := energy_refill_share(level)
		rewards.append({"kind": "energy_fill", "n": 1, "share": share})
		if share < 1.0 and gift_energy > 0:
			rewards.append({"kind": "energy", "n": gift_energy})
		if gift_bolts > 0:
			rewards.append({"kind": "bolts", "n": gift_bolts})
		var speedups := speedups_for_level(level)
		if speedups > 0:
			rewards.append({"kind": "timers", "n": speedups})
			# A small crate (a quarter of a stall) each level-up, a full one every 5th
			rewards.append({"kind": "small_restocks", "n": 1})
			if level % 5 == 0:
				rewards.append({"kind": "restocks", "n": 1})
		if gap:
			rewards.append({"kind": "part", "id": GameData.PLANKS, "n": int(rule("gap_level_planks", 3))})
		for kind in GameData.shop_order:
			if int(GameData.shops[kind]["unlock_level"]) == level and not owns_stall_kind(kind):
				rewards.append({"kind": "stall", "id": kind})
		for kind in GameData.machine_order:
			var pieces := station_pieces_at(kind, level)
			if pieces > 0:
				rewards.append({"kind": "part", "id": GameData.machine_part(kind, 1), "n": pieces})
		leveled_up.emit(level, unlocks_at(level), gift_coins, gift_energy, gift_bolts)
		_seat_batch()
	_fill_seats()


# --- Small energy tasks and the wheel -------------------------------------------
# Every few hours one small task is ready (they take turns, so it never gets
# the same twice in a row), and a free wheel spin every few hours. Each gives
# energy; the energy can go past the cap.

const RECENT_ASKS := 60
const FUN_KINDS := ["request", "crates", "catch", "sort"]


func fun_ready() -> bool:
	return now() >= fun_at


func wheel_ready() -> bool:
	return now() >= wheel_at


func fun_kind() -> String:
	return FUN_KINDS[posmod(fun_index, FUN_KINDS.size())]


func fun_seconds_left() -> int:
	return maxi(0, int(ceil(fun_at - now())))


func wheel_seconds_left() -> int:
	return maxi(0, int(ceil(wheel_at - now())))


## The task is done (or skipped): the next kind waits its turn.
func finish_fun(gift_energy := 0) -> void:
	if gift_energy > 0:
		gain_energy(gift_energy)
		sound.emit("energy")
	fun_index += 1
	fun_at = now() + float(rule("fun_task_hours", 2.5)) * 3600.0
	request = []
	crates = []
	crates_opened = []
	_changed()


## Skips a task you can't do now: the next kind takes its place at once.
func skip_fun() -> void:
	fun_index += 1
	request = []
	crates = []
	crates_opened = []
	_changed()


## The wheel's energy amounts and how likely each is, in the order of its
## wedges clockwise from the top.
func wheel_prizes() -> Array:
	return rule("wheel_prizes", [0, 5, 10, 20, 30, 50]).map(func(n): return int(n))


func wheel_weights() -> Array:
	return rule("wheel_weights", [25, 25, 20, 15, 10, 5])


## Spins the wheel: picks a wedge, gives its energy and starts the wait for
## the next spin. Returns the wedge's index, or -1 when no spin is ready.
func spin_wheel() -> int:
	if not wheel_ready():
		return -1
	var weights := wheel_weights()
	var total := 0.0
	for w in weights:
		total += float(w)
	var roll := rng.randf() * total
	var pick := weights.size() - 1
	for k in weights.size():
		roll -= float(weights[k])
		if roll < 0.0:
			pick = k
			break
	gain_energy(int(wheel_prizes()[pick]))
	wheel_at = now() + float(rule("wheel_hours", 4)) * 3600.0
	_changed()
	return pick


## The neighbour's request: 2 or 3 ingredients the player has found, from the
## low tiers of their stalls' chains.
func start_request() -> Array:
	if not request.is_empty():
		return request
	var pool: Array = []
	for kind in stall_kinds():
		for chain in GameData.shops[kind]["chains"]:
			for id in GameData.chain_items[chain]:
				if GameData.tier(id) <= 3 and seen_state(id) == "found":
					pool.append(id)
	if pool.is_empty():
		pool = ["watermelon", "onion"]
	var count := 2 + rng.randi_range(0, 1)
	request = []
	for k in count:
		request.append(pool[rng.randi_range(0, pool.size() - 1)])
	_changed()
	return request


## True when every item the neighbour asks for is on the board.
func request_filled() -> bool:
	return not request.is_empty() and _covers(_board_items(), request)


func _board_items() -> Array:
	var list: Array = []
	for i in open_cells:
		if board[i] != "":
			list.append(board[i])
	return list


## Hands the requested items over: they leave the board, and the energy comes.
func give_request() -> bool:
	if not request_filled():
		return false
	for id in request:
		var cell := board.find(id)
		if cell >= 0:
			board[cell] = ""
	finish_fun(int(rule("request_energy", 35)))
	return true


## The 9 crates: energy, a few coins, and two empty ones, shuffled.
func start_crates() -> Array:
	if crates.is_empty():
		crates = rule("crate_prizes", ["energy:15", "energy:10", "energy:10", "energy:5", "energy:5",
				"coins:20", "coins:10", "none", "none"]).duplicate()
		for k in range(crates.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var t = crates[k]
			crates[k] = crates[j]
			crates[j] = t
		crates_opened = []
		_changed()
	return crates


func crate_picks_left() -> int:
	return int(rule("crate_picks", 3)) - crates_opened.size()


## Opens crate `k` and gives what is inside. After the last pick the task ends.
func open_crate(k: int) -> String:
	if crates.is_empty() or k < 0 or k >= crates.size() or crates_opened.has(k) or crate_picks_left() <= 0:
		return ""
	crates_opened.append(k)
	sound.emit("crate")
	var prize := str(crates[k])
	match prize.get_slice(":", 0):
		"energy":
			gain_energy(int(prize.get_slice(":", 1)))
			gained.emit(["energy"])
		"coins":
			coins += int(prize.get_slice(":", 1))
			gained.emit(["coins"])
	_changed()
	return prize


## Ends the crates task once its picks are used.
func finish_crates() -> void:
	if not crates.is_empty() and crate_picks_left() <= 0:
		finish_fun()


## Energy for a round of catch the fruit or sort the basket: 2 a point, up
## to 40.
static func round_energy(points: int) -> int:
	return clampi(points * int(GameData.rules.get("round_energy_per_point", 2)), 0, int(GameData.rules.get("round_energy_max", 40)))


# --- Level-up rewards ----------------------------------------------------------

func _valid_reward(r: Dictionary) -> bool:
	match str(r.get("kind", "")):
		"coins", "energy", "bolts", "energy_fill", "timers", "restocks", "small_restocks":
			return int(r.get("n", 0)) > 0
		"stall":
			return GameData.shops.has(str(r.get("id", "")))
		"part":
			return GameData.parts.has(str(r.get("id", ""))) and int(r.get("n", 0)) > 0
	return false


## The picture tokens for a reward (see picto.gd).
static func reward_tokens(r: Dictionary) -> Array:
	match str(r["kind"]):
		"coins", "energy", "bolts":
			return ["%s:+%d" % [str(r["kind"]).trim_suffix("s"), int(r["n"])]]
		"energy_fill":
			var share := float(r.get("share", 1.0))
			return ["energy:MAX"] if share >= 1.0 else ["energy:+%d%%" % int(round(share * 100.0))]
		"timers":
			return ["timer:+%d" % int(r["n"])]
		"restocks":
			return ["restock:+%d" % int(r["n"])]
		"small_restocks":
			return ["small_restock:+%d" % int(r["n"])]
		"stall":
			return ["stall:" + str(r["id"]), "t:+1"]
		"part":
			return [str(r["id"]), "t:+%d" % int(r["n"])]
	return []


## Gives the player the reward at `index` and takes it off the list.
func claim_reward(index: int) -> void:
	if index < 0 or index >= rewards.size():
		return
	var r: Dictionary = rewards[index]
	if str(r["kind"]) in ["energy", "energy_fill"] and energy >= energy_cap():
		_refuse("Your energy bar is full. Claim this once you've used some.")
		return
	rewards.remove_at(index)
	match str(r["kind"]):
		"coins":
			coins += int(r["n"])
		"energy":
			gain_energy(int(r["n"]))
		"bolts":
			bolts += int(r["n"])
		"energy_fill":
			var share := float(r.get("share", 1.0))
			if share >= 1.0:
				energy = maxi(energy, energy_cap())
			else:
				energy += int(round(share * maxi(0, energy_cap() - energy)))
		"timers":
			timers += int(r["n"])
		"restocks":
			restocks += int(r["n"])
		"small_restocks":
			small_restocks += int(r["n"])
		"stall":
			if not owns_stall_kind(str(r["id"])):
				_add_stall(str(r["id"]), 1)
				layout_changed.emit()
		"part":
			_give_part(str(r["id"]), int(r["n"]))
	_changed()


func claim_all_rewards() -> void:
	var kinds: Array = []
	for r in rewards:
		var kind := str(r["kind"]).trim_suffix("_fill")
		if not kinds.has(kind):
			kinds.append(kind)
	# Energy gifts wait while the bar is full; everything else is claimed
	var i := 0
	while i < rewards.size():
		if str(rewards[i]["kind"]) in ["energy", "energy_fill"] and energy >= energy_cap():
			i += 1
			continue
		claim_reward(i)
	if not kinds.is_empty():
		gained.emit(kinds)


## The waiting rewards with the same kind added together (20 + 40 coins is
## one 60-coin reward), coins, energy and bolts first.
func merged_rewards() -> Array:
	var order := ["coins", "energy", "bolts", "energy_fill", "timers", "restocks", "small_restocks"]
	var sums := {}
	var extra: Array = []
	var fill_share := 0.0
	for r in rewards:
		var kind := str(r["kind"])
		if kind == "energy_fill":
			sums[kind] = 1   # one fill (or share of what's missing), shown once
			fill_share = maxf(fill_share, float(r.get("share", 1.0)))
		elif kind in order:
			sums[kind] = int(sums.get(kind, 0)) + int(r["n"])
		elif kind == "part":
			var found := false
			for e in extra:
				if e["kind"] == "part" and e["id"] == r["id"]:
					e["n"] = int(e["n"]) + int(r["n"])
					found = true
			if not found:
				extra.append(r.duplicate())
		else:
			extra.append(r.duplicate())
	var list: Array = []
	for kind in order:
		if sums.has(kind):
			var entry := {"kind": kind, "n": sums[kind]}
			if kind == "energy_fill":
				entry["share"] = fill_share
			list.append(entry)
	return list + extra


## How much of the missing energy a level-up to `at_level` gives back: all of
## it up to level 15, easing to 15% by level 30.
func energy_refill_share(at_level: int) -> float:
	var points: Array = rule("energy_refill_share", [])
	return 1.0 if points.is_empty() else _by_level(points, at_level)


## How many first pieces of a station a level-up to `at_level` gives: some
## the level before the station opens and the rest the level it opens.
## How many of a station's first pieces a level-up gives: one on each of
## the 4 levels up to the one its first recipe opens (the first of those
## levels gives the rest when there are fewer than 4 since level 2).
func station_pieces_at(kind: String, at_level: int) -> int:
	var opens := int(GameData.machines[kind]["unlock_level"])
	if opens <= 1 or kind in rule("start_machines", []):
		return 0
	var total := int(rule("station_pieces", 4))
	var first := maxi(2, opens - total + 1)
	if at_level < first or at_level > opens:
		return 0
	if at_level == first:
		return total - (opens - first)
	return 1


## A level that opens no new dish, prep item, station or stall.
func is_gap_level(at_level: int) -> bool:
	for kind in GameData.shop_order:
		if int(GameData.shops[kind]["unlock_level"]) == at_level:
			return false
	for list in [GameData.dishes, GameData.prep]:
		for id in list:
			if int(list[id]["unlock_level"]) == at_level:
				return false
	return true


## What becomes available at a level, as picture lines (see picto.gd) for
## the level-up panel.
func unlocks_at(at_level: int) -> Array:
	var lines: Array = []
	for kind in GameData.shop_order:
		if int(GameData.shops[kind]["unlock_level"]) == at_level:
			lines.append(["star", "stall:" + kind, "t:+1"])
	for kind in GameData.machine_order:
		var pieces := station_pieces_at(kind, at_level)
		if pieces > 0:
			lines.append(["star", GameData.machine_part(kind, 1), "t:+%d" % pieces, ">", "shadow:station:" + kind
					if int(GameData.machines[kind]["unlock_level"]) > at_level else "station:" + kind])
	for kind in GameData.machine_order:
		for recipe in GameData.recipes_for(kind):
			if int(recipe["unlock_level"]) == at_level and not machines_of(kind).is_empty():
				lines.append(["star"] + _plus(recipe["ingredients"]) + [">", "station:" + kind, ">", recipe["id"]])
	if GameData.seats_at_level(at_level) > GameData.seats_at_level(at_level - 1):
		lines.append(["guest", "t:+1"])
	if at_level == int(rule("cells_for_sale_level", 5)):
		lines.append(["tile", "t:+1", "=", "coin:%d" % int(rule("cell_price", 100))])
	return lines


# --- Store -----------------------------------------------------------------

## An energy pack costs bolts, always the same price.
func energy_pack_price() -> int:
	return int(rule("energy_pack_bolts", 50))


func energy_pack_amount() -> int:
	return int(rule("energy_pack_amount", 50))


func buy_energy_pack() -> void:
	catch_up()
	var price := energy_pack_price()
	if energy >= energy_cap():
		_refuse("Your energy bar is already full.")
		return
	if bolts < price:
		_refuse("You need %d bolts. You earn bolts by levelling up." % price)
		return
	bolts -= price
	gain_energy(energy_pack_amount())
	packs_bought += 1
	sound.emit("energy")
	_changed()


## Wipes progress and starts again (Settings > New game).
func reset() -> void:
	new_game()
	changed.emit()


## "1:05", "45s", "2h 10m": a short time for a countdown.
static func time_text(seconds: int) -> String:
	if seconds >= 3600:
		return "%dh %02dm" % [seconds / 3600, (seconds % 3600) / 60]
	if seconds >= 60:
		return "%d:%02d" % [seconds / 60, seconds % 60]
	return "%ds" % seconds


## The ids with a "+" between each, for a picture hint.
func _plus(ids: Array) -> Array:
	var tokens: Array = []
	for id in ids:
		if not tokens.is_empty():
			tokens.append("+")
		tokens.append(id)
	return tokens
