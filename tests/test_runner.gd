extends Node
## Headless checks for the game. Run from the project folder:
##   godot --headless --path . res://tests/test_runner.tscn -- --test-save
## "--test-save" makes GameState use user://test_save.json, so a real save is
## never touched. Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0
var _main: Control
var GS: Node
var GD: Node


func _ready() -> void:
	GS = get_node("/root/GameState")
	GD = get_node("/root/GameData")
	if GS.save_path == GS.SAVE_PATH:
		push_error("Run the tests with '-- --test-save' so they don't overwrite your save.")
		get_tree().quit(2)
		return
	GS.rng.seed = 12345
	_test_data()
	_test_merging()
	_test_machines()
	_test_stalls()
	_test_workshop()
	_test_customers()
	_test_orders()
	_test_compost()
	_test_market()
	_test_farm()
	_test_renovations()
	_test_save_load()
	_test_guide_rules()
	await _test_screen()
	await _test_pictures()
	await _test_fun()
	_test_batches()
	await _test_guide()
	_test_lesson_rules()
	await _test_hints()
	print("\n%d checks, %d failed" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		print("FAIL: ", what)


func section(title: String) -> void:
	print("-- ", title)


## A fresh game with an empty board, every seat waiting, at the given level.
func fresh(level := 1) -> void:
	GS.new_game()
	GS.level = level
	GS.xp = 0
	GS.coins = 1000
	GS.energy = 100
	GS.board.fill("")
	for i in GS.seats.size():
		GS.seats[i] = {"arrive_at": GS.now() + 9999.0}


## Finishes the current level, as serving all of its orders would.
func level_up(times := 1) -> void:
	for k in times:
		GS._add_xp(GS.xp_needed() - GS.xp)


## Makes `orders` this level's set, nothing served yet.
func set_batch(orders: Array) -> void:
	GS.batch = []
	for id in orders:
		GS.batch.append({"order": id, "xp": GS.batch_order_xp(id), "done": false})


func count_on_board(id: String) -> int:
	return GS.board.count(id)


# --- Data ------------------------------------------------------------------

## Pictures still to come (none right now).
const AWAITING_ART: Array = []


func _test_data() -> void:
	section("data")
	check(GD.items.size() == 81 and GD.prep.size() == 28 and GD.dishes.size() == 112 and GD.machines.size() == 14
			and GD.shops.size() == 7 and GD.chains.size() == 14,
			"81 items, 28 prep items, 112 dishes, 14 machines, 7 stalls, 14 chains")
	check(GD.chain_items["poultry"][0] == "egg" and GD.chain_items["poultry"][1] == "drumstick" and GD.items["egg"]["chain"] == "poultry",
			"two eggs merge into a drumstick, at the Butcher")
	check(GD.shops["butcher"]["unlock_level"] == 6 and GD.shops["dairy"]["unlock_level"] == 13 and GD.shops["cafe"]["unlock_level"] == 51,
			"stalls open from level 1 to 51")
	var opens := {}
	for kind in GD.machine_order:
		opens[kind] = int(GD.machines[kind]["unlock_level"])
	check(opens == {"cutting_board": 1, "salad_bowl": 1, "stove": 4, "grill": 10, "juicer": 18, "mixing_bowl": 24, "fryer": 30,
			"oven": 39, "coffee_machine": 51, "ice_cream_maker": 66, "wok": 84, "pasta_maker": 99, "smoker": 117, "steamer": 135},
			"stations open from level 1 to 135: %s" % opens)
	var new_dish_levels := {}
	for id in GD.dishes:
		new_dish_levels[int(GD.dishes[id]["unlock_level"])] = true
	check(new_dish_levels.size() >= 85 and new_dish_levels.has(150), "new dishes come up to level 150 (on %d levels)" % new_dish_levels.size())
	for id in GD.dishes:
		var r: Dictionary = GD.dishes[id]
		var needs := int(GD.machines[r["machine"]]["unlock_level"])
		for ingredient in r["ingredients"]:
			if GD.items.has(ingredient):
				needs = maxi(needs, int(GD.shops[GD.chains[GD.items[ingredient]["chain"]]["shop"]]["unlock_level"]))
			else:
				needs = maxi(needs, int(GD.prep[ingredient]["unlock_level"]))
		check(int(r["unlock_level"]) >= needs, "%s opens once its station, stalls and prep items are open" % id)
	for id in GD.dishes:
		check(["main", "dessert", "drink"].has(GD.dishes[id].get("course", "")), "%s is a main, a dessert or a drink" % id)
	for list in [GD.prep, GD.dishes]:
		for id in list:
			var r: Dictionary = list[id]
			check(GD.machines.has(r["machine"]), "%s is made by a known machine" % id)
			for ingredient in r["ingredients"]:
				check(GD.items.has(ingredient) or GD.prep.has(ingredient), "%s uses unknown %s" % [id, ingredient])
			check(int(r["seconds"]) > 0 and int(r["machine_level"]) >= 1 and int(r["machine_level"]) <= 5, "%s has a time and a machine level" % id)
	for list in [GD.items, GD.prep, GD.dishes, GD.shops, GD.machines, GD.parts]:
		for id in list:
			if not id in AWAITING_ART:
				check(GD.has_art(id), "art for " + id)
	for chain in GD.chains:
		check(GD.chain_items[chain].size() == int(GD.chains[chain]["tiers"]), chain + " has its tiers")
	check(GD.chain_items["vegetables"] == ["onion", "potato", "carrot", "tomato", "cabbage", "pumpkin", "bell_pepper", "asparagus"],
			"the new vegetable chain")
	# The average value of a level 1 stall's drops, rounded up (the plan's
	# rougher numbers were 13, 17 and 24 for the last three).
	var tap_coins := {"fruit_stall": 2, "vegetable_stall": 2, "butcher": 4, "dairy": 6, "grocer": 8, "fishmonger": 10, "cafe": 12}
	for kind in GD.shops:
		var want: int = 0 if kind in ["fruit_stall", "vegetable_stall"] else int(tap_coins[kind])
		check(GD.shop_tap_price(kind) == want, "%s taps cost %d coins at level 1, got %d" % [kind, want, GD.shop_tap_price(kind)])
		check(GD.shop_tap_price(kind, 2) == int(round(tap_coins[kind] * 1.15)), "%s taps cost %d coins at level 2" % [kind, int(round(tap_coins[kind] * 1.15))])
	for kind in GD.shops:
		for lv in range(1, 6):
			for side in [false, true]:
				var odds: Array = GD.drop_odds(GD.shops[kind]["side_chain" if side else "main_chain"], lv, side)
				var total := 0.0
				for p in odds:
					total += float(p)
				check(absf(total - 1.0) < 0.001, "%s drop odds add to 1 at stall level %d" % [kind, lv])
	var l1: Array = GD.drop_odds("fruit", 1)
	check(absf(l1[0] - 0.625) < 0.001 and absf(l1[1] - 0.375) < 0.001 and l1[2] == 0.0, "a level 1 fruit stall drops watermelons 62%% and lemons 38%%: %s" % [l1])
	var l2: Array = GD.drop_odds("fruit", 2)
	check(int(round(l2[0] * 100)) == 54 and int(round(l2[1] * 100)) == 32 and int(round(l2[2] * 100)) == 14, "level 2 splits 54, 32, 14")
	check(GD.stall_top_tier("fruit", 4, false) == 6 and GD.stall_top_tier("fruit", 5, false) == 6, "the top two tiers never drop")
	check(GD.stall_top_tier("nuts", 1, true) == 1 and GD.stall_top_tier("nuts", 2, true) == 2, "the side chain drops tier 1, then 1 and 2")
	check(GD.stall_refill_seconds(1) == 60.0 and GD.stall_refill_seconds(5) == 30.0, "refills every 60 s at level 1, 30 s at level 5 (the farm makes it faster)")
	check(GD.bolts_for_level(10) == 6 and GD.bolts_for_level(80) == 31, "6 bolts at level 10 and 31 at level 80")
	check(GD.recipe_seconds("lemon_slaw", 1) == 45 and GD.recipe_seconds("lemon_slaw", 5) == 18, "a machine level divides the time by its speed")
	check(GD.part_makes("planks") == "stall_frame" and GD.part_makes("stall_frame") == "stall"
			and GD.part_makes("wood_round") == "rough_board" and GD.part_makes("rough_board") == "machine:cutting_board",
			"planks make a frame, frames a stall; a wood round a rough board, rough boards a cutting board")
	check(GD.dishes["carrot_and_apple_salad"]["ingredients"] == ["carrot_and_apple_sticks", "lemon"]
			and GD.prep["carrot_and_apple_sticks"]["machine"] == "cutting_board", "the first salad is cut, then made in the salad bowl")


# --- Merging ---------------------------------------------------------------

func _test_merging() -> void:
	section("merging")
	fresh()
	GS.board[0] = "onion"
	GS.board[1] = "onion"
	GS.move_item(0, 1)
	check(GS.board[1] == "potato" and GS.board[0] == "", "two onions make a potato")
	for chain in GD.chains:
		var list: Array = GD.chain_items[chain]
		for t in range(list.size() - 1):
			GS.board[10] = list[t]
			GS.board[11] = list[t]
			GS.move_item(10, 11)
			check(GS.board[11] == list[t + 1] and GS.board[10] == "", "%s + %s make %s" % [list[t], list[t], list[t + 1]])
		GS.board[10] = list[-1]
		GS.board[11] = list[-1]
		GS.move_item(10, 11)
		check(GS.board[10] == list[-1] and GS.board[11] == list[-1], "top tier %s doesn't merge" % list[-1])
	GS.board[2] = "apple"
	GS.board[3] = ""
	GS.move_item(2, 3)
	check(GS.board[3] == "apple" and GS.board[2] == "", "move onto an empty cell")
	GS.board[4] = "lemon"
	GS.move_item(3, 4)
	check(GS.board[4] == "apple" and GS.board[3] == "lemon", "different items swap")
	for id in ["carrot_and_apple_salad", "carrot_and_apple_sticks"]:
		GS.board[5] = id
		GS.board[6] = id
		GS.move_item(5, 6)
		check(count_on_board(id) == 2, "%s doesn't merge" % id)
	GS.board[48] = "onion"
	GS.board[49] = "onion"
	GS.move_item(48, 49)
	check(GS.board[48] == "onion" and GS.board[49] == "onion", "locked cells take nothing")


# --- Machines --------------------------------------------------------------

## Loads a machine with ingredients put on the board, one drop each.
func load_machine(uid: int, ids: Array) -> void:
	for id in ids:
		var cell: int = GS.board.find("")
		GS.board[cell] = id
		GS.machine_drop(uid, cell)


func finish(uid: int) -> void:
	GS.machine(uid)["end"] = GS.now() - 1.0


func _test_machines() -> void:
	section("machines")
	fresh(1)
	check(GS.machines.size() == 2 and GS.machine_at(0)["kind"] == "cutting_board" and GS.machine_at(1)["kind"] == "salad_bowl",
			"a new game has a cutting board and a salad bowl in the grid")
	var board_uid: int = GS.machine_at(0)["uid"]
	var bowl_uid: int = GS.machine_at(1)["uid"]
	for order in [["apple", "carrot"], ["carrot", "apple"]]:
		fresh(1)
		load_machine(board_uid, order)
		var m: Dictionary = GS.machine(board_uid)
		check(m["contents"] == order and GS.board.count("") == GS.cell_count(), "both go on the cutting board (%s first)" % order[0])
		check(GS.machine_ready_recipe(m).get("id", "") == "carrot_and_apple_sticks", "the cutting board is ready to cut")
		GS.machine_start(board_uid)
		check(GS.machine_running(m) and GS.machine_seconds_left(m) == 5, "cutting takes 5 seconds")
		GS.machine_collect(board_uid)
		check(count_on_board("carrot_and_apple_sticks") == 0, "nothing comes off before the timer ends")
		finish(board_uid)
		check(GS.machine_done(m), "the timer ends")
		GS.machine_collect(board_uid)
		check(count_on_board("carrot_and_apple_sticks") == 1 and m["contents"].is_empty() and m["recipe"] == "",
				"tapping the finished board sends the plate to the board")
	load_machine(bowl_uid, ["carrot_and_apple_sticks", "lemon"])
	GS.machine_start(bowl_uid)
	finish(bowl_uid)
	GS.machine_collect(bowl_uid)
	check(count_on_board("carrot_and_apple_salad") == 1 and count_on_board("lemon") == 0,
			"the plate and a lemon in the salad bowl make the salad")

	fresh(1)
	GS.board[0] = "onion"
	GS.machine_drop(bowl_uid, 0)
	check(GS.board[0] == "onion", "an onion is no step to a salad bowl recipe")
	GS.board[1] = "carrot_and_apple_salad"
	GS.machine_drop(board_uid, 1)
	check(GS.board[1] == "carrot_and_apple_salad", "a dish can't go into a machine")
	fresh(1)
	GS.board[0] = "cabbage"
	GS.machine_drop(board_uid, 0)
	check(GS.board[0] == "cabbage", "slaw mix is locked below level 2")
	fresh(int(GD.prep["slaw_mix"]["unlock_level"]))
	GS.board[0] = "cabbage"
	GS.machine_drop(board_uid, 0)
	check(GS.board[0] == "", "once the slaw opens the cabbage goes on for slaw mix")
	GS.machine_take_back(board_uid, 0)
	check(count_on_board("cabbage") == 1 and GS.machine(board_uid)["contents"].is_empty(), "an ingredient can be taken back")
	fresh(int(GD.dishes["yogurt_fruit_bowl"]["unlock_level"]))
	GS.board[0] = "yogurt"
	GS.machine_drop(bowl_uid, 0)
	check(GS.board[0] == "yogurt", "a level 1 salad bowl can't make the level 2 yogurt fruit bowl")
	GS.machine(bowl_uid)["level"] = 2
	GS.machine_drop(bowl_uid, 0)
	check(GS.board[0] == "", "a level 2 salad bowl takes the yogurt")
	fresh(1)
	load_machine(board_uid, ["apple", "carrot"])
	GS.machine_start(board_uid)
	GS.board[5] = "apple"
	GS.machine_drop(board_uid, 5)
	check(GS.board[5] == "apple", "a busy machine takes nothing")
	GS.machine_stop(board_uid)
	check(GS.machine(board_uid)["recipe"] == "" and GS.machine(board_uid)["contents"].size() == 2, "stopping keeps the ingredients")
	GS.machine(board_uid)["level"] = 3
	GS.machine_start(board_uid)
	check(GS.machine_seconds_left(GS.machine(board_uid)) == 3, "a level 3 board cuts 1.75 times faster (3 s)")
	# Both machines run at the same time
	load_machine(bowl_uid, ["carrot_and_apple_sticks", "lemon"])
	GS.machine_start(bowl_uid)
	check(GS.machine_running(GS.machine(board_uid)) and GS.machine_running(GS.machine(bowl_uid)), "two machines run at the same time")
	# A full board keeps the result on the machine
	finish(board_uid)
	for i in GS.open_cells:
		GS.board[i] = "onion"
	GS.machine_collect(board_uid)
	check(GS.machine_done(GS.machine(board_uid)), "with a full board the result waits on the machine")

	# Every recipe can be made by its machine at the level it needs
	for list in [GD.prep, GD.dishes]:
		for id in list:
			var r: Dictionary = list[id]
			fresh(150)
			GS.machines = []
			var m: Dictionary = GS._add_machine(r["machine"], int(r["machine_level"]))
			load_machine(m["uid"], r["ingredients"])
			GS.machine_start(m["uid"])
			finish(m["uid"])
			GS.machine_collect(m["uid"])
			check(count_on_board(id) == 1, "%s is made by its machine" % id)


# --- Stalls ------------------------------------------------------------------

func _test_stalls() -> void:
	section("stalls")
	fresh()
	GS.free_tap_at = 0.0
	check(GS.stall_kinds() == ["fruit_stall", "vegetable_stall"], "a new game has a fruit and a vegetable stall")
	var fruit: Dictionary = GS.stalls_of("fruit_stall")[0]
	var cap: int = GS.stall_stock_cap()
	check(cap == 50 and int(fruit["stock"]) == cap and int(fruit["level"]) == 1, "a stall starts with 50 items at level 1")
	GS.stall_tap(fruit["uid"])
	check(GS.energy == 100 and GS.coins == 1000 and int(fruit["stock"]) == cap - 1, "the free tap costs nothing but one item of stock")
	var veg: Dictionary = GS.stalls_of("vegetable_stall")[0]
	GS.stall_tap(veg["uid"])
	check(GS.energy == 99 and GS.coins == 1000, "a tap at a level 1 vegetable stall costs 1 energy and no coins (the free tap is shared)")
	GS.energy = 999
	for k in cap - 1:
		GS.stall_tap(fruit["uid"])
		GS.board.fill("")
	check(int(fruit["stock"]) == 0, "50 taps empty the stall")
	var empty_before: int = GS.board.count("")
	GS.stall_tap(fruit["uid"])
	check(GS.board.count("") == empty_before, "a sold-out stall drops nothing")
	fruit["clock"] = GS.now() - 125.0
	GS.catch_up()
	check(int(fruit["stock"]) == 2, "two items come back after 125 seconds at level 1")
	fruit["level"] = 5
	fruit["clock"] = GS.now() - 65.0
	GS.catch_up()
	check(int(fruit["stock"]) == 4, "a level 5 stall refills every 30 seconds")
	fruit["clock"] = GS.now() - 9999.0
	GS.catch_up()
	check(int(fruit["stock"]) == cap, "stock stops at 50")
	# What each level drops
	for kind in ["fruit_stall", "vegetable_stall"]:
		var shop: Dictionary = GD.shops[kind]
		var side_count := 0
		for k in 600:
			var id: String = GD.roll_drop(kind, 1, GS.rng)
			var chain: String = GD.items[id]["chain"]
			check(chain == shop["main_chain"] or chain == shop["side_chain"], "%s drops from its chains, got %s" % [kind, id])
			if chain == shop["side_chain"]:
				side_count += 1
				check(GD.tier(id) == 1, "a level 1 stall drops only tier 1 of its side chain, got %s" % id)
			else:
				check(GD.tier(id) <= 2, "a level 1 stall drops tiers 1 and 2 of its main chain, got %s" % id)
		check(side_count > 100 and side_count < 200, "about a quarter come from the side chain: %d of 600" % side_count)
	var top := 0
	for k in 2000:
		var id: String = GD.roll_drop("fruit_stall", 4, GS.rng)
		if GD.items[id]["chain"] == "fruit":
			top = maxi(top, GD.tier(id))
	check(top == 6, "a level 4 stall drops up to tier 6, got %d" % top)
	GS.energy = 0
	fruit["stock"] = 5
	empty_before = GS.board.count("")
	GS.stall_tap(fruit["uid"])
	check(GS.board.count("") == empty_before, "no tap without energy")
	GS.energy = 10
	for i in GS.open_cells:
		if GS.board[i] == "":
			GS.board[i] = "onion"
	GS.stall_tap(fruit["uid"])
	check(GS.energy == 10 and int(fruit["stock"]) == 5, "no tap on a full board")


# --- Workshop, market and bolts ----------------------------------------------

# --- Orders per level, helpful taps, energy for bolts --------------------------

func _test_batches() -> void:
	section("orders per level")
	check(GS.batch_size(1) == 3 and GS.batch_size(8) == 3 and GS.batch_size(9) == 4 and GS.batch_size(41) == 8 and GS.batch_size(90) == 8,
			"3 orders at level 1, one more every 8 levels, 8 at most")
	fresh(1)
	GS._new_batch()
	check(GS.batch.size() == 3, "level 1 has 3 orders")
	var total := 0
	for e in GS.batch:
		total += int(e["xp"])
		check(int(e["xp"]) == GS.batch_order_xp(e["order"]), "%s gives its own XP" % e["order"])
	check(GS.xp_needed() == total, "the level needs the total of its orders' XP, %d" % total)
	check(GS.batch.any(func(e): return e["order"] == "carrot_and_apple_salad"), "the dish that opens at level 1 is in the set")
	for lvl in [5, 12, 30]:
		fresh(lvl)
		for kind in GD.shop_order:
			if int(GD.shops[kind]["unlock_level"]) <= lvl and not GS.owns_stall_kind(kind):
				GS._add_stall(kind, 1)
		for kind in GD.machine_order:
			if int(GD.machines[kind]["unlock_level"]) <= lvl and GS.machines_of(kind).is_empty():
				GS._add_machine(kind, 1)
		GS._new_batch()
		check(GS.batch.size() == GS.batch_size(lvl), "level %d has %d orders" % [lvl, GS.batch_size(lvl)])
		var dishes: Array = GS.batch.filter(func(e): return GD.is_dish(e["order"]))
		check(dishes.all(func(e): return GS.available_dishes().has(e["order"])), "level %d asks only for dishes the player can make" % lvl)
		check(dishes.size() >= 2, "level %d's set has dishes: %d" % [lvl, dishes.size()])

	# Serving: this level's orders give XP, other customers coins only
	fresh(1)
	set_batch(["onion", "lemon"])
	GS.seats[0] = {"order": "onion", "look": 1, "batch": 0}
	GS.seats[1] = {"order": "carrot", "look": 2}
	GS.board[0] = "carrot"
	GS.board[1] = "onion"
	check(GS.seat_xp(0) == GS.batch_order_xp("onion") and GS.seat_xp(1) == 0, "the card shows XP only on this level's orders")
	var coins_before: int = GS.coins
	GS.serve(1, 0)
	check(GS.xp == 0 and GS.coins > coins_before, "a customer outside the set pays coins and no XP")
	GS.serve(0, 1)
	check(GS.xp == GS.batch_order_xp("onion") and GS.batch[0]["done"] and GS.batch_left() == 1, "serving a set order gives its XP")
	GS.seats[2] = {"arrive_at": GS.now() - 1.0}
	GS.catch_up()
	check(GS.order_of(2) == "lemon" and int(GS.seats[2].get("batch", -1)) == 1, "the next customer brings the set's next order")
	GS.board[2] = "lemon"
	GS.serve(2, 2)
	check(GS.level == 2 and GS.xp == 0 and GS.batch.size() == 3 and GS.batch_left() == 3,
			"serving the whole set levels up, and level 2 gets a new set")
	check(GS.seats.filter(func(st): return st.has("batch")).size() == mini(3, GS.seats.filter(func(st): return st.has("order")).size()),
			"the new set takes the seats of coins-only customers")
	GS.claim_all_rewards()

	# This level's orders can't be sent away; coins-only customers can
	fresh(3)
	set_batch(["onion", "lemon", "carrot"])
	GS.seats[0] = {"order": "onion", "look": 1, "batch": 0}
	GS.dismiss(0)
	check(GS.order_of(0) == "onion" and GS.batch[0]["order"] == "onion", "a customer with one of this level's orders stays")
	GS.seats[2] = {"order": "carrot", "look": 3}
	GS.dismiss(2)
	check(GS.order_of(2) == "", "coins-only customers can be sent away")

	# Saving keeps the set; an old save gets a fresh one
	fresh(2)
	set_batch(["onion", "lemon", "carrot"])
	GS.batch[1]["done"] = true
	GS.seats[0] = {"order": "onion", "look": 1, "batch": 0}
	GS.save_game()
	GS.batch = []
	GS.load_game()
	check(GS.batch.size() == 3 and GS.batch[1]["done"] and GS.xp == GS.batch_order_xp("lemon") and int(GS.seats[0].get("batch", -1)) == 0,
			"the set, what's served and the seats come back")
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GS.save_path))
	raw.erase("batch")
	raw["xp"] = 50
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(raw))
	file.close()
	GS.load_game()
	check(GS.batch.size() == 3 and GS.xp == 0, "a save from before sets of orders starts this level's set")

	# XP grows with the level
	check(is_equal_approx(GS.xp_factor(1), 1.0) and GS.xp_factor(17) > 2.2 and GS.xp_factor(50) > 4.8, "an order's XP grows about 8%% a level")
	fresh(17)
	set_batch(["carrot"])
	check(GS.batch[0]["xp"] == int(round(GD.order_xp("carrot") * GS.xp_factor(17))), "a level 17 order gives its XP times the level's growth")

	section("helpful taps")
	check(is_equal_approx(GS.helpful_chance(1), 0.8) and is_equal_approx(GS.helpful_chance(40), 0.4) and is_equal_approx(GS.helpful_chance(80), 0.4)
			and GS.helpful_chance(20) < 0.8 and GS.helpful_chance(20) > 0.4, "8 in 10 helpful taps at level 1, 4 in 10 from level 40")
	fresh(1)
	set_batch(["lemon"])
	var need: Dictionary = GS.needed_items()
	check(need.has("lemon"), "what the orders need is known")
	GS.board[0] = "lemon"
	check(not GS.needed_items().has("lemon"), "an item on the board isn't needed again")
	GS.board[0] = ""
	set_batch(["carrot_and_apple_salad"])
	need = GS.needed_items()
	check(need.has("lemon") and need.has("carrot") and need.has("apple"), "a dish's needs include its prep item's ingredients")
	var helpful := 0
	var plain := 0
	var lemon_chain: String = GD.items["lemon"]["chain"]
	set_batch(["lemon"])
	GS.rng.seed = 7
	for k in 400:
		var id: String = GS.roll_tap("fruit_stall", 1)
		if GD.items[id]["chain"] == lemon_chain and GD.tier(id) <= GD.tier("lemon"):
			helpful += 1
	GS.level = 40
	for k in 400:
		var id: String = GS.roll_tap("fruit_stall", 1)
		if GD.items[id]["chain"] == lemon_chain and GD.tier(id) <= GD.tier("lemon"):
			plain += 1
	check(helpful > plain, "early taps help more than late ones: %d vs %d of 400" % [helpful, plain])
	# Steering keeps the stall's usual split: herbs about 1 tap in 4 at the
	# vegetable stall, even when an order only needs a herb
	GS.level = 1
	var herb_chain: String = GD.shops["vegetable_stall"]["side_chain"]
	set_batch([GD.chain_items[herb_chain][1]])
	var herbs := 0
	for k in 800:
		if GD.items[GS.roll_tap("vegetable_stall", 1)]["chain"] == herb_chain:
			herbs += 1
	check(herbs > 140 and herbs < 260, "about 1 tap in 4 is a herb even when only a herb is needed: %d of 800" % herbs)
	# Customers who pay coins only don't steer taps
	set_batch([])
	GS.seats[0] = {"order": GD.chain_items[herb_chain][2], "look": 1}
	check(GS.needed_items().is_empty(), "coins-only customers' orders don't steer taps")

	section("orders spread across stalls")
	check(GS.order_stalls("carrot_and_apple_salad").has("fruit_stall") and GS.order_stalls("carrot_and_apple_salad").has("vegetable_stall"),
			"the salad draws on the fruit and vegetable stalls")
	for lvl in [3, 6, 10, 15]:
		for trial in 20:
			fresh(lvl)
			for kind in GD.shop_order:
				if int(GD.shops[kind]["unlock_level"]) <= lvl and not GS.owns_stall_kind(kind):
					GS._add_stall(kind, 1)
			for kind in GD.machine_order:
				if int(GD.machines[kind]["unlock_level"]) <= lvl and GS.machines_of(kind).is_empty():
					GS._add_machine(kind, 1)
			GS._new_batch()
			var uses := {}
			for e in GS.batch:
				for kind in GS.order_stalls(e["order"]):
					uses[kind] = int(uses.get(kind, 0)) + 1
			check(uses.size() >= 2, "level %d's set uses 2 or more kinds of stall" % lvl)
			var busiest := 0
			for kind in uses:
				busiest = maxi(busiest, int(uses[kind]))
			check(busiest < GS.batch.size() or GS.batch.size() <= 1, "level %d: no stall feeds every order of the set (%s)" % [lvl, uses])

	section("extra customers follow the stock")
	fresh(5)
	GS._add_stall("butcher", 1)
	for st in GS.stalls:
		if st["kind"] == "vegetable_stall":
			st["stock"] = 0
	GS.board.fill("")
	GS.seats[0] = {"order": "onion", "look": 0}
	GS.board[0] = "onion"
	var from_empty := 0
	for k in 400:
		if GS.order_stalls(GS._new_order(1)).has("vegetable_stall"):
			from_empty += 1
	check(from_empty < 120, "with the vegetable stall empty, few new extra customers need it: %d of 400" % from_empty)

	section("ready customers come forward")
	fresh(2)
	GS.seats[0] = {"order": "onion", "look": 0}
	GS.seats[1] = {"order": "lemon", "look": 1}
	GS.seats[2] = {"order": "carrot", "look": 2}
	var moved := [-1]
	var on_move := func(from: int): moved[0] = from
	GS.seat_moved.connect(on_move)
	GS.board[0] = "carrot"
	GS._changed()
	check(GS.order_of(0) == "carrot" and GS.order_of(1) == "onion" and GS.order_of(2) == "lemon" and moved[0] == 2,
			"the customer whose order is on the board moves to the front, the others step back")
	GS.board[1] = "lemon"
	GS._changed()
	check(GS.order_of(0) == "carrot" and GS.order_of(1) == "lemon" and GS.order_of(2) == "onion",
			"the next ready customer moves up behind the first")
	moved[0] = -1
	GS._changed()
	check(moved[0] == -1, "nobody moves when nothing new is ready")
	GS.seat_moved.disconnect(on_move)

	section("double orders")
	check(GS.double_chance(17) == 0.0 and is_equal_approx(GS.double_chance(18), 0.25) and is_equal_approx(GS.double_chance(75), 0.5),
			"double orders from level 18, when the juicer opens: 1 in 4, up to 1 in 2 by level 75")
	fresh(30)
	GS._add_stall("butcher", 1)
	GS._add_stall("dairy", 1)
	GS._add_stall("grocer", 1)
	for kind in ["stove", "grill", "juicer", "mixing_bowl", "fryer"]:
		GS._add_machine(kind, 1)
	var doubles := 0
	var mains_only := true
	for k in 200:
		var side: String = GS._companion_for("chicken_soup")
		if side != "":
			doubles += 1
			mains_only = mains_only and GD.dishes[side]["course"] != "main"
	check(doubles > 20 and doubles < 110 and mains_only, "a main dish sometimes comes with a dessert or a drink: %d of 200" % doubles)
	check(GS._companion_for("lemonade") == "" and GS._companion_for("onion") == "", "drinks, desserts and ingredients come alone")
	GS.seats[0] = {"order": "chicken_soup", "order2": "lemonade", "got": [], "look": 0}
	check(GS.seat_price(0) == GD.order_price("chicken_soup") + GD.order_price("lemonade"), "a double order pays both prices together")
	check(GS.wanted_ids().has("lemonade") and GS.wanted_ids().has("chicken_soup"), "both items count as wanted")
	GS.board[0] = "lemonade"
	check(not GS.seat_ready(0), "with only the drink on the board the order isn't ready")
	var coins_now: int = GS.coins
	GS.serve(0, 0)
	check(GS.board[0] == "" and GS.seat_got(0, "lemonade") and GS.coins == coins_now and GS.order_of(0) == "chicken_soup",
			"handing over the drink first: the customer keeps it and waits for the dish")
	check(GS.seat_wants(0) == ["chicken_soup"], "now they want only the dish")
	GS.board[3] = "chicken_soup"
	check(GS.seat_ready(0), "with the dish on the board too the order is ready")
	check(GS.serve_all(0) and GS.order_of(0) == "" and GS.coins == coins_now + GD.order_price("chicken_soup") + GD.order_price("lemonade"),
			"the Serve button hands it over and the customer pays for both")
	GS.seats[0] = {"order": "chicken_soup", "order2": "lemonade", "got": [], "look": 1}
	GS.board[5] = "chicken_soup"
	check(not GS.serve_all(0) and GS.board[5] == "chicken_soup", "Serve does nothing while something is missing")
	GS.board[6] = "lemonade"
	check(GS.serve_all(0) and GS.board[5] == "" and GS.board[6] == "", "and serves both once the board has them")
	# A double order in this level's set gives both XP
	set_batch(["chicken_soup"])
	GS.batch[0]["order2"] = "lemonade"
	GS.batch[0]["xp"] = GS.batch_order_xp("chicken_soup") + GS.batch_order_xp("lemonade")
	GS.seats[2] = GS._batch_seat(0)
	check(GS.order2_of(2) == "lemonade" and GS.seat_xp(2) == int(GS.batch[0]["xp"]), "a set's double order shows both items and their XP")

	section("level badge milestones")
	var MainScript: GDScript = load("res://scripts/main.gd")
	check(MainScript.badge_tier(1) == 0 and MainScript.badge_tier(2) == 0 and MainScript.badge_tier(3) == 1 and MainScript.badge_tier(10) == 3
			and MainScript.badge_tier(80) == 8 and MainScript.badge_tier(249) == 10 and MainScript.badge_tier(250) == 11,
			"12 level badges, closer together early on, the last one at the max level 250")
	for k in 12:
		check(ResourceLoader.exists("res://assets/ui/levels/badge_%d.png" % (k + 1)), "badge %d has its picture" % (k + 1))
	fresh(249)
	level_up()
	check(GS.level == 250 and GS.at_max_level(), "level 250 is the last")
	GS._add_xp(100000)
	check(GS.level == 250, "past the max level XP no longer levels up")
	GS.claim_all_rewards()

	section("energy for bolts")
	fresh(5)
	GS.bolts = 120
	GS.energy = 0
	var energy_before: int = GS.energy
	GS.buy_energy_pack()
	check(GS.bolts == 70 and GS.energy == energy_before + 50 and GS.coins == 1000, "50 energy for 50 bolts, no coins")
	GS.buy_energy_pack()
	check(GS.bolts == 20 and GS.energy == energy_before + 100, "the second pack costs the same")
	GS.buy_energy_pack()
	check(GS.bolts == 20 and GS.energy == energy_before + 100, "with too few bolts nothing is bought")
	GS.bolts = 120
	GS.energy = GS.energy_cap() - 10
	GS.buy_energy_pack()
	check(GS.energy == GS.energy_cap(), "energy never goes past the top of the bar")
	GS.buy_energy_pack()
	check(GS.bolts == 70, "with a full bar no pack is bought")
	GS.energy = GS.energy_cap() + 300
	GS.catch_up()
	check(GS.energy == GS.energy_cap(), "an old save above the bar comes back to its top")

func _test_fun() -> void:
	section("energy tasks and the wheel")
	fresh(5)
	GS.wheel_at = GS.now() - 1.0
	var before: int = GS.energy
	var pick: int = GS.spin_wheel()
	check(pick >= 0 and GS.energy == before + int(GS.wheel_prizes()[pick]), "a spin gives its wedge's energy (%d)" % (GS.energy - before))
	check(not GS.wheel_ready() and GS.spin_wheel() == -1, "then the wheel waits for its next spin")
	var total := 0
	for w in GS.wheel_weights():
		total += int(w)
	check(total == 100 and GS.wheel_prizes().max() == 50 and GS.wheel_prizes().has(0), "the wheel gives nothing up to 50")
	# The tasks take turns
	GS.fun_at = GS.now() - 1.0
	GS.fun_index = 0
	check(GS.fun_kind() == "request" and GS.fun_ready(), "the first task is the neighbour's request")
	GS.found["watermelon"] = true
	GS.found["onion"] = true
	var wanted: Array = GS.start_request()
	check(wanted.size() >= 2 and wanted.size() <= 3, "the neighbour asks for 2 or 3 items")
	check(not GS.request_filled() and not GS.give_request(), "they can't be given before they're on the board")
	for k in wanted.size():
		GS.board[k] = wanted[k]
	before = GS.energy
	check(GS.give_request() and GS.energy == before + 35 and GS.board[0] == "", "giving them takes them off the board for 35 energy")
	check(GS.fun_kind() == "crates" and not GS.fun_ready(), "then the next task, lucky crates, waits its turn")
	GS.fun_at = GS.now() - 1.0
	var prizes: Array = GS.start_crates()
	check(prizes.size() == 9, "9 crates")
	before = GS.coins + GS.energy
	for k in 4:
		GS.open_crate(k)
	check(GS.crates_opened.size() == 3 and GS.crate_picks_left() == 0, "only 3 crates open")
	GS.finish_crates()
	check(GS.fun_kind() == "catch", "then catch the fruit")
	check(GS.round_energy(7) == 14 and GS.round_energy(40) == 40, "a round gives 2 energy a point, up to 40")
	GS.fun_at = GS.now() - 1.0
	GS.skip_fun()
	check(GS.fun_kind() == "sort" and GS.fun_ready(), "skipping moves on to the next task at once")
	# The play screens build
	_main._show_fun()
	await get_tree().process_frame
	check(_main._overlay != null, "the fun panel opens")
	_main._show_wheel()
	await get_tree().process_frame
	check(_main._overlay != null and _find_button(_main._overlay, "Spin") == null, "the wheel shows its wait after a spin")
	_main._play_sort()
	await get_tree().process_frame
	var sorter: Control = _main._overlay.find_children("*", "Control", true, false).filter(func(c): return c.has_method("choose"))[0]
	var item: String = sorter.current()
	sorter.choose(GD.items[item]["chain"])
	check(sorter.points() == 1, "the right basket scores a point")
	_main._close_panel(false)
	_main._nav_stack.clear()


func _test_workshop() -> void:
	section("workshop and market")
	fresh(1)
	GS.coins = 10000
	check(not GS.workshop_ready(), "a fresh game has nothing to do in the workshop")
	GS.buy_plank()
	check(not GS.workshop_ready(), "one plank isn't enough for the workshop's !")
	GS.buy_plank()
	check(GS.part_count("planks") == 2 and GS.coins == 10000 - 20 - 22, "planks cost 20, then 22")
	check(GS.workshop_ready(), "two planks to merge put a ! on the workshop")
	GS.merge_parts("planks")
	check(GS.part_count("planks") == 0 and GS.part_count("stall_frame") == 1, "two planks make a stall frame")
	check(not GS.workshop_ready(), "and the ! goes once nothing is left to merge")
	GS.buy_frame()
	check(GS.part_count("stall_frame") == 1, "a frame costs bolts, and there are none yet")
	GS.bolts = 10
	GS.buy_frame()
	check(GS.part_count("stall_frame") == 1, "a frame costs 12 bolts, more than 10")
	GS.bolts = 24
	GS.buy_frame()
	check(GS.part_count("stall_frame") == 2 and GS.bolts == 12, "a frame costs 12 bolts")
	GS.build_stall("dairy")
	check(GS.part_count("stall_frame") == 2 and GS.stalls_of("dairy").is_empty(), "a dairy stall can't be built before level 6")
	GS.build_stall("fruit_stall")
	check(GS.part_count("stall_frame") == 0 and GS.stalls_of("fruit_stall").size() == 2, "two frames make a second fruit stall")
	check(GS.stalls[0]["kind"] == "fruit_stall" and GS.stalls[1]["kind"] == "fruit_stall", "copies of a kind stay together")
	var pair: Array = GS.stall_pair("fruit_stall", 1)
	check(pair.size() == 2, "two level 1 fruit stalls can merge")
	GS.stall(pair[1])["stock"] = 3
	GS.merge_stalls(pair[0], pair[1])
	var merged: Dictionary = GS.stalls_of("fruit_stall")[0]
	check(GS.stalls_of("fruit_stall").size() == 1 and int(merged["level"]) == 2 and int(merged["stock"]) == GS.stall_stock_cap(),
			"they make one level 2 stall, full of stock")
	GS.buy_ready_stall("fruit_stall")
	check(GS.stalls_of("fruit_stall").size() == 1, "a ready stall costs 30 bolts, more than 12")
	GS.bolts = 32
	GS.buy_ready_stall("fruit_stall")
	check(GS.stalls_of("fruit_stall").size() == 2 and GS.bolts == 2, "a ready stall costs 30 bolts")
	check(GS.stall_pair("fruit_stall", 1).is_empty() and GS.stall_pair("fruit_stall", 2).is_empty(), "different levels don't merge")
	var a: Dictionary = GS.stalls_of("fruit_stall")[0]
	var b: Dictionary = GS.stalls_of("fruit_stall")[1]
	a["level"] = 5
	b["level"] = 5
	GS.merge_stalls(a["uid"], b["uid"])
	check(GS.stalls_of("fruit_stall").size() == 2, "level 5 is the top stall level")

	# Machines from parts
	fresh(25)
	GS.coins = 10000
	for k in 4:
		GS.buy_part("juicer")
	check(GS.part_count("gears") == 4 and GS.coins == 10000 - 4 * 625, "a juicer's first part costs 625 coins")
	GS.buy_part("juicer")
	check(GS.coins == 10000 - 4 * 625 - 781, "after a machine's worth of parts they cost 25%% more")
	GS.buy_part("ice_cream_maker")
	check(GS.part_count("ice_cubes") == 0, "an ice cream maker part can't be bought before level 40")
	GS.merge_parts("gears")
	GS.merge_parts("gears")
	check(GS.part_count("gears") == 1 and GS.part_count("motor_base") == 2, "two gears make a motor base")
	GS.merge_parts("motor_base")
	var juicers: Array = GS.machines_of("juicer")
	check(juicers.size() == 1 and int(juicers[0]["slot"]) == 2 and int(juicers[0]["level"]) == 1,
			"two motor bases make a juicer, placed in the first empty slot")
	var juicer_price := int(GD.machines["juicer"]["ready_bolts"])
	GS.bolts = 2 * juicer_price + 16
	for k in 2:
		GS.buy_ready_machine("juicer")
	check(GS.machines_of("juicer").size() == 3 and GS.bolts == 16 and GS.first_free_slot() == -1,
			"ready juicers cost %d bolts; five fill the row of stations" % juicer_price)
	GS.bolts = 50
	GS.buy_ready_machine("juicer")
	var spare: Array = GS.machines.filter(func(m): return int(m["slot"]) < 0)
	check(spare.size() == 1, "with the grid full a new machine waits in the workshop")
	GS.buy_page()
	check(GS.pages == 2 and GS.coins == 10000 - 4 * 625 - 781 - 1000 and int(spare[0]["slot"]) == 5,
			"a second page costs 1,000 coins and the spare machine moves onto it")
	GS.move_machine(spare[0]["uid"], 3)
	check(int(spare[0]["slot"]) == 3 and GS.machine_at(5)["kind"] == "juicer", "dragging a machine onto a slot swaps the two")
	# Merging machines (two more juicers, so there are pairs to try)
	GS.bolts = 100
	GS.buy_ready_machine("juicer")
	GS.buy_ready_machine("juicer")
	var j: Array = GS.machine_pair("juicer", 1)
	check(j.size() == 2, "two idle juicers can merge")
	GS.machine(j[0])["contents"] = ["apple"]
	var keep_slot: int = GS.machine(j[1])["slot"]
	check(GS.merge_machines(j[0], j[1]), "two juicers merge")
	check(GS.machine(j[1])["level"] == 2 and GS.machine(j[0]).is_empty() and GS.machine(j[1])["slot"] == keep_slot,
			"into one level 2 juicer in the second one's slot")
	check(count_on_board("apple") == 1, "what the juicer held goes onto the board")
	j = GS.machine_pair("juicer", 1)
	GS.machine(j[0])["contents"] = ["apple"]
	for i in GS.open_cells:
		GS.board[i] = "onion"
	check(not GS.merge_machines(j[0], j[1]) and GS.machine(j[0])["level"] == 1, "with no room for what it held, the merge waits")
	var fill: int = GS.compost_fill
	check(GS.merge_machines(j[0], j[1], true) and GS.compost_fill > fill, "or what it held goes in the compost bin")
	j = GS.machine_pair("juicer", 1)
	GS.machine(j[0])["recipe"] = "apple_juice"
	GS.machine(j[0])["end"] = GS.now() + 100
	check(not GS.merge_machines(j[0], j[1]), "a working machine can't merge")
	check(GS.machine_pair("juicer", 1).size() == 2 or GS.machines.filter(func(m): return m["kind"] == "juicer" and int(m["level"]) == 1 and m["recipe"] == "").size() < 2,
			"a working machine isn't offered for a merge")

	# Bolts and gifts from levelling up
	fresh(1)
	GS.bolts = 0
	level_up(4)
	check(GS.bolts == 0 and GS.part_count("iron_plate") == 0 and not GS.rewards.is_empty(), "level-up gifts wait to be claimed")
	var first_reward: Dictionary = GS.rewards[0]
	var coins_then: int = GS.coins
	GS.claim_reward(0)
	check(first_reward["kind"] == "coins" and GS.coins == coins_then + int(first_reward["n"]), "claiming one reward gives just that one")
	GS.claim_all_rewards()
	check(GS.rewards.all(func(r): return str(r["kind"]) in ["energy", "energy_fill"]) and GS.energy == GS.energy_cap(),
			"claiming them all takes everything, and energy gifts wait while the bar is full")
	GS.rewards.clear()
	var expect := 0
	for l in range(2, 6):
		expect += GD.bolts_for_level(l) * (2 if GS.is_gap_level(l) else 1)
	check(GS.level == 5 and GS.bolts == expect, "levels 2 to 5 give their bolts, double on levels that open nothing: %d, got %d" % [expect, GS.bolts])
	check(GS.part_count("iron_plate") == 4 and GS.part_count("iron_bars") == 0, "the stove's 4 pieces came by level 4, the grill's not yet")
	# Orders only for dishes whose stalls and stations the player has
	fresh(int(GD.dishes["chicken_soup"]["unlock_level"]))
	GS._add_machine("stove", 1)
	GS.found["chicken_breast"] = true
	check(not GS.available_dishes().has("chicken_soup"), "no chicken soup orders without a Butcher stall")
	GS._add_stall("butcher", 1)
	check(GS.available_dishes().has("chicken_soup"), "with the Butcher and a stove, chicken soup can be ordered")
	fresh(6)
	level_up(4)
	GS.claim_all_rewards()
	check(GS.level == 10 and GS.part_count("iron_bars") == 4, "levels 7 to 10 bring the grill's 4 pieces, one each")
	fresh(12)
	level_up()
	GS.claim_all_rewards()
	check(GS.level == 13 and GS.stalls_of("dairy").size() == 1, "level 13 brings a free dairy stall")


	# Station pieces as level rewards: two the level before a station opens,
	# two the level it opens, and four merge into the station
	fresh(1)
	level_up()
	GS.claim_all_rewards()
	check(GS.level == 2 and GS.part_count("iron_plate") == 2 and GS.machines_of("stove").is_empty(), "level 2 gives 2 stove pieces")
	level_up()
	GS.claim_all_rewards()
	check(GS.level == 3 and GS.part_count("iron_plate") == 3, "level 3 gives 1 more")
	level_up()
	GS.claim_all_rewards()
	check(GS.level == 4 and GS.part_count("iron_plate") == 4, "level 4, where the stove's first recipe opens, gives the last")
	GS.merge_parts("iron_plate")
	GS.merge_parts("iron_plate")
	GS.merge_parts("burner_ring")
	check(GS.machines_of("stove").size() == 1, "4 pieces merge into the stove just as the vegetable soup opens")
	level_up(2)
	GS.claim_all_rewards()
	check(GS.level == 6 and GS.stalls_of("butcher").size() == 1, "level 6 brings the first Butcher stall")
	for kind in GD.machine_order:
		var total := 0
		for l in range(2, 251):
			total += GS.station_pieces_at(kind, l)
		check(total == (0 if kind in GS.rule("start_machines", []) else 4), "%s: its 4 pieces all come by its first recipe's level" % kind)
	for kind in GD.machine_order:
		var opens := int(GD.machines[kind]["unlock_level"])
		var first := 999
		for r in GD.recipes_for(kind):
			first = mini(first, int(r["unlock_level"]))
		check(opens == first, "%s opens at its first recipe's level" % kind)

# --- Customers -------------------------------------------------------------

## A finger drag from `a` to `b` in a few steps.
func _drag_row(a: Vector2, b: Vector2, steps := 10) -> void:
	await _mouse(a, true)
	for k in range(1, steps + 1):
		await get_tree().create_timer(0.03).timeout   # a finger's pace, not a flick
		await _mouse(a.lerp(b, float(k) / steps))
	await _mouse(b, false)


## Scrolls the orders row to its start, where the events are.
func _show_events() -> void:
	_main.row_go("events")
	await get_tree().create_timer(0.5).timeout


func _test_customers() -> void:
	section("customers")
	fresh()
	GS.coins = 100
	set_batch(["carrot", "lemon"])
	GS.seats[0] = {"order": "carrot", "look": 1, "batch": 0}
	GS.board[0] = "potato"
	GS.serve(0, 0)
	check(GS.board[0] == "potato" and GS.order_of(0) == "carrot", "wrong item refused")
	GS.board[1] = "carrot"
	var price: int = GD.order_price("carrot")
	check(price == 13, "a carrot pays 150%% of 8.82 = 13, got %d" % price)
	GS.serve(0, 1)
	check(GS.board[1] == "", "served item leaves the board")
	check(GS.coins == 100 + price, "coins paid: %d" % GS.coins)
	check(GS.order_of(0) == "", "seat empties after serving")
	check(GS.level == 1 and GS.xp == 3, "a carrot (tier 3) gives 3 XP, got %d" % GS.xp)
	check(float(GS.seats[0].get("arrive_at", 0)) > GS.now(), "next customer is on the way")
	GS.seats[0]["arrive_at"] = GS.now() - 1.0
	GS.catch_up()
	check(GS.order_of(0) != "", "next customer sits down")

	fresh()
	set_batch(["carrot_and_apple_salad"])
	GS.seats[1] = {"order": "carrot_and_apple_salad", "look": 2, "batch": 0}
	GS.board[7] = "carrot_and_apple_salad"
	var coins_before: int = GS.coins
	var energy_before: int = GS.energy
	GS.serve(1, 7)
	# The salad gives 8 XP: exactly the 8 that level 1 needs.
	check(GS.coins == coins_before + 33, "the salad pays half its 66, so 33, got %d" % (GS.coins - coins_before))
	GS.claim_all_rewards()
	var per_level := int(GS.rule("level_gift_coins_per_level", 5))
	check(GS.coins == coins_before + 33 + per_level * 2 * 2, "and the claimed level gift, doubled on a level with nothing new: %d, got %d" % [per_level * 4, GS.coins - coins_before - 33])
	check(GS.level == 2 and GS.xp == 0, "the salad's 8 XP gives exactly one level, got level %d xp %d" % [GS.level, GS.xp])
	check(GS.energy == GS.energy_cap() and GS.bolts == 2 * GD.bolts_for_level(2) and GS.part_count("planks") == 3,
			"level 2 opens nothing new: energy to the top, double bolts and 3 planks")
	level_up(2)
	var merged: Array = GS.merged_rewards()
	check(merged[0]["kind"] == "coins" and int(merged[0]["n"]) == per_level * 3 + per_level * 4 and merged.filter(func(r): return r["kind"] == "coins").size() == 1,
			"two levels' coins show as one reward, %d + %d" % [per_level * 3, per_level * 4])
	GS.claim_all_rewards()

	fresh()
	GS.seats[0] = {"order": "onion", "look": 1}
	GS.seats[1] = {"order": "carrot", "look": 2}
	GS.seats[2] = {"order": "lemon", "look": 3}
	GS.board[5] = "onion"
	var left_from := [-1]
	var on_left := func(seat: int): left_from[0] = seat
	GS.seat_left.connect(on_left)
	GS.serve(0, 5)
	GS.seat_left.disconnect(on_left)
	check(GS.order_of(0) == "carrot" and GS.order_of(1) == "lemon" and GS.order_of(2) == "",
			"after serving seat 1 the others move left: %s" % [GS.seats.map(func(x): return x.get("order", "-"))])
	check(left_from[0] == 0, "the screen hears which seat emptied")
	GS.dismiss(0)
	check(GS.order_of(0) == "lemon" and GS.order_of(1) == "", "sending a customer away moves the rest left too")

	fresh()
	GS.board[40] = "onion"
	GS.board[3] = "carrot_and_apple_salad"
	GS.board[17] = "lemon"
	GS.board[25] = "onion"
	GS.board[9] = "carrot_and_apple_sticks"
	GS.board[12] = "carrot"
	var before: Dictionary = GS.holdings()
	GS.organize()
	check(GS.holdings() == before, "organize keeps every item")
	check(GS.board[4] == "carrot_and_apple_sticks" and GS.board[5] == "carrot_and_apple_salad" and GS.board[6] == "",
			"organize packs items into the first cells, then prep items, dishes last")
	var onion_at: int = GS.board.find("onion")
	check(GS.board[onion_at + 1] == "onion", "organize puts matching onions side by side")
	check(GD.seats_at_level(1) == 6 and GD.seats_at_level(9) == 6, "6 seats at every level")


# --- What customers ask for ------------------------------------------------

## The helper picks the recipe the player is making when an item goes into
## two waiting orders: the one a station is being filled for, then the one
## they tapped, then the first.
func _test_helper_focus() -> void:
	section("helper")
	var found := []
	for a in GD.dishes:
		for b in GD.dishes:
			if a >= b or GD.dishes[a]["machine"] == GD.dishes[b]["machine"]:
				continue
			for x in GD.dishes[a]["ingredients"]:
				if GD.dishes[b]["ingredients"].has(x) and GD.dishes[b]["ingredients"].size() > 1:
					var other := ""
					for y in GD.dishes[b]["ingredients"]:
						if y != x:
							other = y
					if other != "" and not GD.dishes[a]["ingredients"].has(other):
						found = [a, b, x, other]
	check(not found.is_empty(), "two dishes on different stations share an ingredient")
	if found.is_empty():
		return
	var a: String = found[0]
	var b: String = found[1]
	var x: String = found[2]
	var other: String = found[3]
	fresh(int(max(GD.dishes[a]["unlock_level"], GD.dishes[b]["unlock_level"])))
	GS.machines.clear()
	GS._add_machine(GD.dishes[a]["machine"], 5)
	var mb: Dictionary = GS._add_machine(GD.dishes[b]["machine"], 5)
	GS.focus_order = ""
	GS.seats[0] = {"order": a, "look": 0}
	GS.seats[1] = {"order": b, "look": 0}
	check(GS.order_steps().get(x, "") == a, "with nothing else to go on, the helper shows the first order's recipe")
	GS.set_focus(b)
	check(GS.order_steps().get(x, "") == b, "after tapping the second order, the helper shows its recipe")
	GS.focus_order = ""
	mb["contents"] = [other]
	check(GS.order_steps().get(x, "") == b, "a station already holding part of a recipe wins")
	mb["contents"] = []
	# Reloading with station pieces still waiting in the rewards panel must
	# not hand out a second set.
	var station_kind := ""
	for k in GD.machine_order:
		if int(GD.machines[k]["unlock_level"]) > 5 and station_kind == "":
			station_kind = k
	var opens := int(GD.machines[station_kind]["unlock_level"])
	fresh(opens - 4)
	for i in 4:
		GS._add_xp(GS.xp_needed())
	GS.save_game()
	GS.load_game()
	GS.claim_all_rewards()
	var first: String = GD.machine_part(station_kind, 1)
	check(GS.part_count(first) == int(GS.rule("station_pieces", 4)), "a reload doesn't double the station pieces waiting to be claimed (%d)" % GS.part_count(first))
	# A dish finished in a station doesn't make its order ready until it is
	# taken out onto the board.
	fresh(1)
	GS.seats[0] = {"order": "carrot_and_apple_salad", "look": 0}
	var bowl: Dictionary = GS.machines_of("salad_bowl")[0]
	bowl["recipe"] = "carrot_and_apple_salad"
	bowl["end"] = GS.now() - 1.0
	check(not GS.seat_ready(0), "a dish still in its station doesn't light the order's bell")
	GS.machine_collect(int(bowl["uid"]))
	check(GS.seat_ready(0), "once taken out onto the board, the order is ready")
	# Speed-ups: level-ups give them, the shop sells them, and each one
	# finishes a station's cooking or fills a stall at once.
	check(GS.speedups_for_level(1) == 0 and GS.speedups_for_level(7) == 1 and GS.speedups_for_level(10) == 2,
			"level-ups give one kitchen timer and one restock crate, two every 5th level")
	fresh(9)
	GS._add_xp(GS.xp_needed())
	var got_timers := 0
	var got_restocks := 0
	for r in GS.rewards:
		if r["kind"] == "timers":
			got_timers += int(r["n"])
		if r["kind"] == "restocks":
			got_restocks += int(r["n"])
	check(got_timers == 2 and got_restocks == 1, "reaching level 10 puts 2 timers and a full restock crate in the rewards")
	GS.claim_all_rewards()
	GS.restocks += 1
	check(GS.timers == 2 and GS.restocks == 2, "claimed, they're the player's")
	var cook: Dictionary = GS.machines_of("salad_bowl")[0]
	cook["recipe"] = "carrot_and_apple_salad"
	cook["end"] = GS.now() + 500.0
	check(GS.use_timer(int(cook["uid"])) and GS.machine_done(cook) and GS.timers == 1, "a kitchen timer finishes the cooking now")
	var shop_s: Dictionary = GS.stalls[0]
	shop_s["stock"] = 0
	check(GS.use_restock(int(shop_s["uid"])) and int(shop_s["stock"]) == GS.stall_stock_cap() and GS.restocks == 1,
			"a restock crate fills the stall")
	check(not GS.use_restock(int(shop_s["uid"])) and GS.restocks == 1, "a full stall doesn't use a crate")
	GS.bolts = GS.timer_price() + GS.restock_price()
	GS.buy_timer()
	GS.buy_restock()
	check(GS.timers == 2 and GS.restocks == 2 and GS.bolts == 0, "the shop sells them for bolts")
	GS.save_game()
	GS.load_game()
	check(GS.timers == 2 and GS.restocks == 2, "speed-ups are saved")
	# Every chain of the player's stalls gets asked for: the nut chain shows up
	# in the level's orders at level 30.
	fresh(30)
	for shop_kind in GD.shop_order:
		if GS.stall_kind_unlocked(shop_kind) and GS.stalls_of(shop_kind).is_empty():
			GS._add_stall(shop_kind, 3)
	for st in GS.stalls:
		st["placed"] = true
	for m_kind in GD.machine_order:
		if GS.machine_kind_unlocked(m_kind):
			GS._add_machine(m_kind, 5)
	var nut_orders := 0
	var orders := 0
	for k in 100:
		GS._new_batch()
		for e in GS.batch:
			orders += 1
			var chains := {}
			GS._order_chains(e["order"], chains, 0)
			if chains.has("nuts"):
				nut_orders += 1
	check(nut_orders * 100 >= orders * 5, "at level 30 at least 5%% of the level's orders use nuts (%d of %d)" % [nut_orders, orders])
	# The energy bar grows with the level, and a level has at most 8 orders.
	fresh(1)
	check(GS.energy_cap() == 150, "the energy bar holds 150 at level 1")
	GS.level = 41
	check(GS.energy_cap() == 230, "and 230 at level 41")
	check(GS.batch_size(60) == 8 and GS.batch_size(9) == 4, "a level has at most 8 orders, one more every 8 levels")
	# Dearer stall taps: a quarter more per stall level.
	check(GD.shop_tap_price("fruit_stall", 1) == 0 and GD.shop_tap_price("fruit_stall", 2) == 2 and GD.shop_tap_price("fruit_stall", 5) == 3
			and GD.shop_tap_price("cafe", 1) == 12 and GD.shop_tap_price("cafe", 5) == 19,
			"level 1 fruit taps are free, 2 coins at level 2, 3 at level 5; cafe taps 12 at level 1, 19 at level 5")
	# Stall levels are capped by the player's level, and a stall can drop a level.
	fresh(10)
	check(GS.stall_level_cap() == 3, "at level 10 stalls go up to level 3")
	GS.level = 30
	check(GS.stall_level_cap() == 4, "at level 30 up to level 4")
	GS.level = 50
	check(GS.stall_level_cap() == 5, "at level 50 up to level 5")
	GS.level = 10
	GS.stalls_of("fruit_stall")[0]["level"] = 3
	GS._add_stall("fruit_stall", 3)
	check(GS.stall_pair("fruit_stall", 3).is_empty(), "two level 3 stalls can't merge before level 25")
	var top: Dictionary = GS.stalls_of("fruit_stall")[0]
	var count_before: int = GS.stalls_of("fruit_stall").size()
	check(GS.drop_stall_level(int(top["uid"])) and int(top["level"]) == 2 and GS.stalls_of("fruit_stall").size() == count_before,
			"a stall drops a level for free, and no stall comes back")
	# Renovation opens at level 15 once 10,000 coins are saved, and only spends
	# what is above the stall reserve.
	fresh(16)
	GS.coins = 9000
	GS._changed()
	check(not GS.restaurant_open("algiers_cafe"), "the cafe stays closed until 10,000 coins are saved")
	GS.coins = 10000
	GS._changed()
	check(GS.renovation_unlocked and GS.restaurant_open("algiers_cafe"), "with 10,000 coins at level 16 renovation opens")
	check(GS.stall_reserve() == 2800 and GS.renovation_money() == 7200, "it keeps 2,000 + 50 a level for the stalls (%d)" % GS.stall_reserve())
	GS.coins = 2850
	check(not GS.renovate("algiers_cafe") and GS.coins == 2850, "a 100-coin step can't use the stall money")
	GS.coins = 3000
	check(GS.renovate("algiers_cafe") and GS.coins == 2900, "with coins above the reserve it can")
	GS.coins = 500
	GS._changed()
	check(GS.renovation_unlocked, "once open, renovation stays open")
	# The warning before spending stall money
	GS._add_stall("butcher", 1)
	for st in GS.stalls:
		st["placed"] = true
	GS.coins = 100
	check(GS.tap_reserve() == 80 and GS.spend_leaves_short(90) and not GS.spend_leaves_short(10) and not GS.spend_leaves_short(200),
			"with a butcher (4 coins a tap) 20 taps are 80 coins: spending 90 of 100 warns, 10 doesn't")
	# Small restock crates: one each level-up, a quarter of a stall each.
	fresh(6)
	GS._add_xp(GS.xp_needed())
	var smalls := 0
	var fulls := 0
	for r in GS.rewards:
		if r["kind"] == "small_restocks":
			smalls += int(r["n"])
		if r["kind"] == "restocks":
			fulls += int(r["n"])
	check(smalls == 1 and fulls == 0, "level 7 gives one small restock crate and no full one")
	GS.claim_all_rewards()
	var st: Dictionary = GS.stalls[0]
	st["stock"] = 0
	check(GS.use_small_restock(int(st["uid"])) and int(st["stock"]) == GS.small_restock_amount() and GS.small_restocks == 0,
			"a small crate fills a quarter of a stall (%d)" % GS.small_restock_amount())
	fresh(9)
	GS._add_xp(GS.xp_needed())
	check(GS.rewards.any(func(r): return r["kind"] == "restocks"), "level 10 also gives a full restock crate")
	# The hidden help: more when a stall is about to run short, less at higher levels.
	fresh(1)
	var need := {"apple": true, "banana": true}
	for s2 in GS.placed_of("fruit_stall"):
		s2["stock"] = 0
	var short_1: float = GS.tap_help("fruit_stall", need)
	for s2 in GS.placed_of("fruit_stall"):
		s2["stock"] = 50
	var calm_1: float = GS.tap_help("fruit_stall", need)
	check(is_equal_approx(short_1, 0.5) and is_equal_approx(calm_1, 0.1), "help at level 1: 50%% when the stall is short, 10%% when not (%s, %s)" % [short_1, calm_1])
	GS.level = 60
	for s2 in GS.placed_of("fruit_stall"):
		s2["stock"] = 0
	check(is_equal_approx(GS.tap_help("fruit_stall", need), 0.15), "and 15% when short at level 60")
	check(GS.tap_help("vegetable_stall", need) == 0.0, "no help at a stall nothing needed comes from")
	# Level-up energy: a full bar up to level 15, easing to 15% of what's missing by 30.
	check(is_equal_approx(GS.energy_refill_share(10), 1.0) and is_equal_approx(GS.energy_refill_share(20), 0.1)
			and GS.energy_refill_share(15) < 0.7 and GS.energy_refill_share(15) > 0.4, "level-up energy share: 100% to 10, 10% from 20")
	fresh(29)
	GS.rewards.clear()
	GS._add_xp(GS.xp_needed())
	GS.energy = 0
	GS.claim_all_rewards()
	var want := int(round(0.1 * GS.energy_cap())) + int(GS.rule("level_gift_energy", 10))
	check(GS.level == 30 and GS.energy == want, "reaching level 30 with no energy gives 10%% of the bar plus 10 (%d, got %d)" % [want, GS.energy])
	# One level 2 and two level 1 stations make exactly one level 3.
	fresh(1)
	GS.machines.clear()
	GS._add_machine("cutting_board", 2)
	GS._add_machine("cutting_board", 1)
	GS._add_machine("cutting_board", 1)
	var pair: Array = GS.machine_pair("cutting_board", 1)
	GS.merge_machines(pair[0], pair[1])
	pair = GS.machine_pair("cutting_board", 2)
	GS.merge_machines(pair[0], pair[1])
	var levels: Array = GS.machines_of("cutting_board").map(func(m): return int(m["level"]))
	check(levels == [3], "a level 2 and two level 1 cutting boards make one level 3 and nothing else (%s)" % str(levels))


func _test_orders() -> void:
	section("orders")
	_test_helper_focus()
	for level in [1, 3, 5, 9, 12]:
		fresh(level)
		var seen_dish := false
		for k in 300:
			GS.seats[0] = {"order": "onion", "look": 0}
			GS.board.fill("")
			GS.board[0] = "onion"
			var order: String = GS._new_order(1)
			if GD.is_dish(order):
				seen_dish = true
				check(GS.can_make(GD.dishes[order]), "level %d order %s is a dish the player's machines make" % [level, order])
			else:
				check(GD.is_item(order) and GD.tier(order) >= 2, "level %d order %s is a tier 2 or higher item" % [level, order])
				check(["fruit", "nuts", "vegetables", "herbs"].has(GD.items[order]["chain"]), "level %d order %s is from a stall's chains" % [level, order])
		check(seen_dish, "level %d customers ask for dishes too" % level)
	fresh(1)
	check(GS.available_dishes() == ["carrot_and_apple_salad"], "at level 1 the only dish is the carrot and apple salad")
	# When the customer is steered (always, for this test), the order is one
	# the board can fill, or an easy one
	GD.rules["fillable_customer_share"] = 10.0
	fresh(5)
	GS.board.fill("")
	for k in 50:
		var order: String = GS._new_order(0)
		check(GD.tier(order) == 2, "easy order on an empty board: %s" % order)
	fresh(1)
	GS.board.fill("")
	GS.board[0] = "carrot_and_apple_sticks"
	GS.board[1] = "lemon"
	check(GS.fillable("carrot_and_apple_salad", GS.holdings()), "the salad can be filled from its plate and a lemon")
	GS.board[0] = "apple"
	GS.board[2] = "carrot"
	check(GS.fillable("carrot_and_apple_salad", GS.holdings()), "or from an apple, a carrot and a lemon")
	for k in 50:
		var order: String = GS._new_order(0)
		check(GS.fillable(order, GS.holdings()), "order %s can be filled from the board" % order)
	# Normally only some customers are steered, so it doesn't feel arranged
	GD.rules.erase("fillable_customer_share")
	var steered := 0
	for k in 400:
		if GS.fillable(GS._new_order(0), GS.holdings()):
			steered += 1
	check(steered > 60 and steered < 340, "only some new customers want what the board can give: %d of 400" % steered)


# --- Compost bin -----------------------------------------------------------

func _test_compost() -> void:
	section("compost bin")
	fresh(1)
	var coins_before: int = GS.coins
	GS.board[0] = "onion"
	GS.compost(0)
	check(GS.board[0] == "", "an item dropped on the bin leaves the board")
	check(GS.compost_fill == GS.compost_points("onion") and GS.compost_fill > 0, "the item fills the bin's bar")
	check(GS.coins == coins_before, "composting is not selling: no coins for the item")
	check(GS.compost_points("tomato") > GS.compost_points("onion"), "higher tiers fill the bar more")
	GS.compost_fill = GS.compost_capacity() - 1
	GS.board[1] = "onion"
	GS.compost(1)
	check(GS.compost_bags == 1 and GS.compost_fill == GS.compost_points("onion") - 1, "a full bar makes a bag and the rest carries over")
	GS.tap_compost_bin()
	check(GS.compost_bags == 1 and GS.coins == coins_before, "tapping the bin sells nothing: the bag is for the farm")
	GS.compost(5)
	check(GS.compost_fill == GS.compost_points("onion") - 1, "an empty cell adds nothing")
	GS.board[2] = "carrot_and_apple_salad"
	GS.compost(2)
	check(GS.board[2] == "", "dishes can go in the bin too")


# --- Saving ----------------------------------------------------------------

func _test_market() -> void:
	section("local market")
	fresh(1)
	GS.coins = 1000
	GS.bolts = 100
	check(GS.market_spots("fruit_stall") == 2 and GS.free_spots("fruit_stall") == 1, "the fruit area starts with 2 spots, 1 free")
	check(GS.market_area_open("fruit_stall") and not GS.market_area_open("dairy"), "areas open with their stall kind")
	GS.buy_ready_stall("fruit_stall")
	check(GS.placed_of("fruit_stall").size() == 2 and GS.stored_stalls().is_empty(), "a second fruit stall takes the free spot")
	var toasts: Array = []
	var catch := func(t: String): toasts.append(t)
	GS.toast.connect(catch)
	GS.buy_ready_stall("fruit_stall")
	GS.toast.disconnect(catch)
	check(GS.stalls_of("fruit_stall").size() == 3 and GS.placed_of("fruit_stall").size() == 2 and GS.stored_stalls("fruit_stall").size() == 1,
			"a third fruit stall waits in storage")
	check(not toasts.is_empty() and toasts[-1].begins_with("No room"), "the player hears that it waits in storage")
	check(GS.placed_stalls().size() == 3, "only placed stalls are in the dock")
	var waiting: Dictionary = GS.stored_stalls("fruit_stall")[0]
	var empty_before: int = GS.empty_cells()
	GS.stall_tap(int(waiting["uid"]))
	check(GS.empty_cells() == empty_before, "a stall in storage can't be tapped")
	check(not GS.place_stall(int(waiting["uid"])), "no free spot, no placing")
	check(GS.market_upgrade_price("fruit_stall") == 300 and GS.market_upgrade_price("vegetable_stall") == 450,
			"upgrades cost more for later stall kinds")
	check(GS.upgrade_market("fruit_stall") and GS.coins == 700 and GS.market_spots("fruit_stall") == 3, "an upgrade costs 300 and adds a spot")
	check(GS.stored_stalls().is_empty() and GS.placed_of("fruit_stall").size() == 3, "the waiting stall moves onto the new spot")
	var only_veg: Dictionary = GS.placed_of("vegetable_stall")[0]
	check(not GS.store_stall(int(only_veg["uid"])), "the last stall of a kind stays in the market")
	var a: Dictionary = GS.placed_of("fruit_stall")[0]
	check(GS.store_stall(int(a["uid"])) and GS.stored_stalls().size() == 1 and GS.placed_stalls().filter(func(s): return s["kind"] == "fruit_stall").size() == 2,
			"a stall can be moved to storage")
	check(GS.place_stall(int(a["uid"])) and GS.stored_stalls().is_empty(), "and placed again")
	GS.buy_ready_stall("fruit_stall")
	check(GS.stored_stalls("fruit_stall").size() == 1, "a fourth fruit stall waits in storage")
	var pair: Array = GS.stall_pair("fruit_stall", 1)
	GS.merge_stalls(pair[0], pair[1])
	check(GS.stalls_of("fruit_stall").size() == 3 and GS.placed_of("fruit_stall").size() == 3 and GS.stored_stalls().is_empty(),
			"merging frees a spot and the waiting stall takes it")
	GS.coins = 1000000
	for i in 10:
		GS.upgrade_market("fruit_stall")
	check(GS.market_level("fruit_stall") == 5 and GS.market_spots("fruit_stall") == 6 and GS.market_upgrade_price("fruit_stall") == -1,
			"an area tops out at 6 spots")
	check(not GS.upgrade_market("fruit_stall"), "no upgrade past the top")
	# Save and load keep the areas and storage; an old save with too many stalls fits the market
	fresh(1)
	GS.coins = 5000
	GS.bolts = 100
	GS.upgrade_market("vegetable_stall")
	for i in 3:
		GS.buy_ready_stall("vegetable_stall")
	check(GS.placed_of("vegetable_stall").size() == 3 and GS.stored_stalls().size() == 1, "3 vegetable spots, one stall waits")
	GS.save_game()
	GS.market = {}
	GS.stalls = []
	check(GS.load_game(), "the save loads")
	check(GS.market_level("vegetable_stall") == 2 and GS.placed_of("vegetable_stall").size() == 3 and GS.stored_stalls().size() == 1,
			"market areas and stored stalls come back")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GS.save_path))
	data.erase("market")
	var old: Array = []
	for i in 4:
		old.append({"uid": 100 + i, "kind": "fruit_stall", "level": 1 + (i % 2), "stock": 10, "clock": GS.now()})
	old.append({"uid": 110, "kind": "vegetable_stall", "level": 1, "stock": 10, "clock": GS.now()})
	data["stalls"] = old
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file = null
	check(GS.load_game(), "a save from before the market loads")
	var kept: Array = GS.placed_of("fruit_stall")
	check(kept.size() == 2 and kept.all(func(s): return int(s["level"]) == 2) and GS.stored_stalls("fruit_stall").size() == 2,
			"extra stalls in an old save wait in storage, the best ones stay")
	check(GS.stalls.size() == 5, "no stall is lost")
	fresh(12)
	check(not GS.market_area_open("dairy"), "the dairy area is closed at level 12")
	GS.level = 13
	check(GS.market_area_open("dairy"), "and opens at level 13")


func _test_farm() -> void:
	section("farm")
	fresh(2)
	GS.catch_up()
	check(not GS.farm_open() and GS.farm_tiles.is_empty() and GS.cash == 0, "the farm is closed at level 2")
	GS.level = 3
	GS.catch_up()
	check(GS.farm_open() and GS.farm_buildings.has("barn") and GS.cash == 30, "at level 3 the farm opens with the barn and 30 cash")
	check(GS.soil_count() == int(GS.rule("farm_free_soil", 8)), "and a few free soil tiles beside the barn")
	var soil: Array = GS.farm_tiles.keys()
	var c0: Vector2i = soil[0]
	check(GS.tile_state(c0) == "empty" and GS.crop_unlocked("carrot") and GS.crop_unlocked("apple") and not GS.crop_unlocked("corn"),
			"carrots and apples can be planted at first, corn waits for farm level 2")
	check(GS.plant_tile(c0, "carrot") and GS.cash == 30 - GS.seed_price("carrot") and GS.tile_state(c0) == "growing", "planting a tile costs its seeds")
	check(not GS.plant_tile(c0, "carrot") and not GS.harvest_tile(c0), "a growing tile can't be planted or harvested")
	check(float(GS.crop_data("carrot")["grow_seconds"]) >= 600, "crops take a while to grow: plant, go merge, come back")
	GS.farm_tiles[c0]["end"] = GS.now() - 1.0
	check(GS.tile_state(c0) == "ripe" and GS.ripe_count() == 1, "it ripens after its time")
	var barn_before: int = GS.barn_count("carrot")
	check(GS.harvest_tile(c0) and GS.barn_count("carrot") == barn_before + 2 and GS.tile_state(c0) == "empty" and GS.tile_crop(c0) == "carrot",
			"harvesting puts the whole harvest in the barn and empties the tile, which keeps its crop")
	# Compost from the kitchen's bin halves a growing crop's time left
	GS.compost_bags = 1
	check(GS.plant_tile(c0, "carrot"), "replanted")
	var left_before: int = GS.tile_left(c0)
	check(GS.compost_crop(c0) and GS.compost_bags == 0 and absi(GS.tile_left(c0) - left_before / 2) <= 2, "a bag of compost halves the time left")
	check(not GS.compost_crop(c0), "with no compost left, nothing happens")
	GS.farm_tiles[c0]["end"] = GS.now() - 1.0
	GS.harvest_tile(c0)
	GS.farm_stock["vegetable_stall"] = {"stock": 2, "clock": GS.now()}
	# Stock and boost follow how much of the farm grows a stall's crops
	for i in 4:
		GS.farm_tiles[soil[i]]["crop"] = "carrot"
	check(absf(GS.farm_fields_for("vegetable_stall") - 1.0) < 0.001 and GS.stock_cap("vegetable_stall") == 10, "4 carrot tiles make a field: 10 in stock")
	var boost: float = GS.farm_boost("vegetable_stall")
	check(absf(boost - 0.07 * 1.0 * 2.0 / 10.0) < 0.001, "the boost follows how full the stock is")
	var veg: Dictionary = GS.placed_of("vegetable_stall")[0]
	check(GS.stall_refill_seconds(veg) < GD.stall_refill_seconds(1), "the vegetable stall refills faster")
	var every: float = float(GS.rule("farm_sell_seconds", 2880))
	check(every * GS.stock_cap("vegetable_stall") / GS.farm_fields_for("vegetable_stall") >= 8 * 3600, "a full stock lasts 8 hours")
	GS.farm_stock["vegetable_stall"]["clock"] = GS.now() - every * 1.5
	var before: int = GS.cash
	var unit: int = GS.unit_price("vegetable_stall")
	GS.catch_up()
	check(GS.land_stock("vegetable_stall") == 1 and GS.cash == before + unit, "a field sells one unit every %d minutes" % int(every / 60))
	GS.farm_stock["vegetable_stall"]["clock"] = GS.now() - every * 100.0
	GS.catch_up()
	check(GS.land_stock("vegetable_stall") == 0 and GS.cash == before + 2 * unit and GS.farm_boost("vegetable_stall") == 0.0,
			"selling stops when the stock runs out, and the boost is gone")
	GS.farm_stock["vegetable_stall"] = {"stock": 10, "clock": GS.now()}
	GS.farm_barn = {"carrot": GS.barn_capacity(), "egg": 5}
	GS.farm_tiles[c0]["end"] = GS.now() - 1.0
	check(not GS.harvest_tile(c0) and GS.tile_state(c0) == "ripe", "a barn full of carrots takes no carrot harvest")
	check(GS.barn_room("apple") == GS.barn_capacity(), "each crop has its own limit, so apples still fit")
	GS.farm_barn = {"carrot": 30}
	GS.farm_stock["vegetable_stall"] = {"stock": 0, "clock": GS.now()}
	GS._refill_stalls_from_barn()
	check(GS.land_stock("vegetable_stall") == GS.stock_cap("vegetable_stall") and GS.barn_count("carrot") >= int(GS.rule("farm_barn_keep", 10)),
			"the stall refills from the barn and leaves a few in the barn")
	GS.farm_barn = {}
	# Digging soil with the shovel
	GS.cash = 1000
	var barn_cell: Vector2i = GS.farm_item_cell("bld:barn")
	var far := Vector2i(12, 8)
	check(GS.farm_tile_buildable(far) and not GS.dig_soil(far), "new soil must touch the farm")
	var beside := barn_cell + Vector2i(2, 0)
	var price: int = GS.dig_price()
	check(GS.dig_soil(beside) and GS.farm_tile_kind(beside) == "soil" and GS.cash == 1000 - price, "soil beside the barn can be dug for cash")
	check(not GS.dig_soil(beside) and not GS.dig_soil(barn_cell), "not twice, and not under a building")
	check(GS.dig_price() >= price, "each soil tile costs a little more")
	var dug := 0
	var x := beside.x + 1
	while GS.soil_count() < GS.soil_cap() and x < 15:
		if GS.dig_soil(Vector2i(x, beside.y)):
			dug += 1
		x += 1
	check(GS.soil_count() == GS.soil_cap() and GS.soil_cap() == int(GS.rule("farm_soil_start", 12)), "farm level 1 allows 12 soil tiles")
	check(not GS.dig_soil(Vector2i(beside.x, beside.y + 1)), "and no more until the next farm level")
	GS.farm_level = 30
	check(GS.soil_cap() == int(GS.rule("farm_soil_max", 150)), "at most 150 soil tiles, however high the farm level")
	GS.farm_level = 1
	# Paths and removing
	var path_cell := Vector2i(beside.x, beside.y + 1)
	check(GS.lay_path(path_cell) and GS.farm_tile_kind(path_cell) == "path" and GS.soil_count() == GS.soil_cap(), "paths don't count as soil")
	var cash_then: int = GS.cash
	check(GS.clear_tile(path_cell) and GS.farm_tile_kind(path_cell) == "" and GS.cash == cash_then - 1, "removing a path costs 1 cash")
	cash_then = GS.cash
	check(GS.clear_tile(beside) and GS.cash == cash_then - 3 and GS.soil_count() == GS.soil_cap() - 1, "removing soil costs 3 cash")
	GS.cash = 0
	check(not GS.plant_tile(soil[1], "carrot"), "no cash, no planting")
	# Save and load
	GS.farm_tiles[soil[1]] = {"t": "soil", "crop": "apple", "end": GS.now() + 500.0}
	GS.farm_tiles[path_cell] = {"t": "path"}
	GS.farm_stock["vegetable_stall"] = {"stock": 5, "clock": GS.now()}
	GS.cash = 77
	var tiles_before: int = GS.farm_tiles.size()
	GS.save_game()
	GS.farm_tiles = {}
	GS.farm_stock = {}
	GS.cash = 0
	check(GS.load_game(), "the save loads")
	check(GS.cash == 77 and GS.land_stock("vegetable_stall") == 5 and GS.farm_tiles.size() == tiles_before
			and GS.tile_crop(soil[1]) == "apple" and GS.tile_state(soil[1]) == "growing" and GS.farm_tile_kind(path_cell) == "path",
			"cash, soil, crops, paths and stock come back")
	# An older save with lands of 2 x 2 fields becomes soil tiles and animal houses
	var data := {"farm": {"fruit_stall": {"plots": 2, "stock": 7, "clock": GS.now(), "fields": [GS.now() + 60.0, 0.0], "spots": [[2, 7], [4, 7]]},
			"butcher": {"plots": 1, "stock": 0, "fields": [0.0], "spots": [[10, 7]]}}}
	GS.farm_tiles = {}
	GS.farm_stock = {}
	GS._from_old_farm(data["farm"])
	check(GS.farm_tile_kind(Vector2i(2, 7)) == "soil" and GS.tile_crop(Vector2i(3, 8)) == "apple" and GS.tile_state(Vector2i(3, 8)) == "growing"
			and GS.tile_crop(Vector2i(4, 7)) == "apple" and GS.land_stock("fruit_stall") == 7, "old fields become apple soil with their stock")
	check(GS.farm_building_count("coop") >= 1, "and the old hen house becomes a chicken coop")
	GS.load_game()
	_test_farm_map()


func _test_farm_map() -> void:
	section("farm map")
	var ids: Array = GS.farm_item_ids()
	check(ids.size() == GS.farm_buildings.size() and ids.has("bld:barn"), "every building is on the map")
	var all_placed := true
	var no_overlap := true
	for a in ids:
		if GS.farm_item_cell(a) == null:
			all_placed = false
			continue
		var ra: Rect2i = GS.farm_item_rect(a)
		if ra.position.x < 0 or ra.position.y < 0 or ra.end.x > GS.farm_map_size().x or ra.end.y > GS.farm_map_size().y:
			all_placed = false
		for b in ids:
			if a != b and GS.farm_item_cell(b) != null and ra.intersects(GS.farm_item_rect(b)):
				no_overlap = false
		for y in range(ra.position.y, ra.end.y):
			for x in range(ra.position.x, ra.end.x):
				if GS.farm_tiles.has(Vector2i(x, y)):
					no_overlap = false
	check(all_placed, "all of them sit inside the map")
	check(no_overlap, "none stands on another or on soil or a path")
	check(GS.farm_item_size("bld:barn") == Vector2i(2, 2), "buildings take 2 x 2 cells")
	var spot: Vector2i = GS.farm_item_cell("bld:barn")
	var soil_cell: Vector2i = GS.farm_tiles.keys()[0]
	check(not GS.move_farm_item("bld:barn", soil_cell) and GS.farm_item_cell("bld:barn") == spot, "a building can't move onto soil")
	check(not GS.move_farm_item("bld:barn", Vector2i(-1, 0)), "or off the map")
	# A building with its own crop planted beside it stays; soil growing anything else doesn't hold it
	var patch := ""
	for bid in GS.farm_buildings:
		if GS.farm_building_type(bid) == "carrot_patch" and GS.farm_buildings[bid]["cell"] != null:
			patch = "bld:" + bid
	if patch != "":
		var pr: Rect2i = GS.farm_item_rect(patch)
		var beside := Vector2i(pr.end.x, pr.position.y)
		var saved: Variant = GS.farm_tiles.get(beside, null)
		GS.farm_tiles[beside] = {"t": "soil", "crop": "carrot", "end": GS.now() + 60.0}
		check(GS.farm_item_has_soil(patch) and not GS.farm_item_movable(patch), "a building with its own crop growing beside it stays where it is")
		GS.farm_tiles[beside] = {"t": "soil", "crop": "apple", "end": GS.now() + 60.0}
		check(not GS.farm_item_has_soil(patch), "soil growing another crop doesn't hold it")
		if saved == null:
			GS.farm_tiles.erase(beside)
		else:
			GS.farm_tiles[beside] = saved
	check(not GS.farm_item_has_soil("bld:barn"), "the barn grows nothing, so soil beside it never holds it")
	check(GS.farm_item_movable("bld:barn"), "so it can move")
	var free_cell := Vector2i(10, 6)
	check(GS.farm_cell_free("bld:barn", free_cell) and GS.move_farm_item("bld:barn", free_cell) and GS.farm_item_cell("bld:barn") == free_cell,
			"it moves to any free place, no lots or fixed paths")
	GS.save_game()
	GS.farm_buildings = {}
	check(GS.load_game() and GS.farm_item_cell("bld:barn") == free_cell, "where things stand comes back after loading")
	GS.move_farm_item("bld:barn", spot)
	# Areas: only the first is open; the next opens with cash at its farm level
	check(GS.farm_area_open(0) and not GS.farm_area_open(1) and GS.farm_area_reachable(1), "the farm starts with one open area")
	var outside: Vector2i = GS.farm_area_rect(1).position + Vector2i(3, 0)
	while GS.farm_obstacle(outside) != "":
		outside.x += 1
	check(not GS.farm_tile_buildable(outside) and not GS.farm_cell_free("bld:barn", outside), "nothing goes on a locked area")
	GS.farm_level = 1
	GS.cash = 5000
	check(not GS.open_farm_area(1), "an area waits for its farm level")
	GS.farm_level = GS.farm_area_level(1)
	check(GS.open_farm_area(1) and GS.farm_area_open(1) and GS.cash == 5000 - GS.farm_area_price(1), "then it opens for its cash")
	check(GS.farm_tile_buildable(outside), "and soil can go there")
	# Trees and rocks grow on the areas past the first, always in the same cells
	var rock: Variant = null
	var ar: Rect2i = GS.farm_area_rect(1)
	for y in range(ar.position.y, ar.end.y):
		for x in range(ar.position.x, ar.end.x):
			if rock == null and GS.farm_obstacle(Vector2i(x, y)) != "":
				rock = Vector2i(x, y)
	check(rock != null and GS.farm_obstacle(GS.farm_area_rect(0).position + Vector2i(2, 2)) == "", "the second area has trees and rocks, the first none")
	if rock != null:
		check(not GS.farm_tile_buildable(rock), "nothing goes where a tree or rock stands")
		var kind: String = GS.farm_obstacle(rock)
		var cash_then: int = GS.cash
		check(GS.clear_farm_obstacle(rock) and GS.farm_obstacle(rock) == "" and GS.cash == cash_then - GS.farm_clear_price(kind),
				"clearing it costs a little cash and frees the cell")
		GS.save_game()
		GS.farm_cleared_cells = {}
		check(GS.load_game() and GS.farm_obstacle(rock) == "", "cleared cells stay clear after loading")
	_test_farm_production()
	# Farm XP and levels
	GS.farm_level = 1
	GS.farm_xp = 0
	GS.energy = 0
	var energy_before: int = GS.energy
	var bolts_before: int = GS.bolts
	GS.add_farm_xp(GS.farm_level_goal())
	check(GS.farm_level == 2 and GS.energy == energy_before + 20 and GS.bolts == bolts_before + 4, "farm level 2 gives energy and bolts")
	check(GS.soil_cap() == int(GS.rule("farm_soil_start", 12)) + int(GS.rule("farm_soil_step", 6)), "and room for 6 more soil tiles")
	GS.farm_stock = {}
	var c0: Vector2i = GS.farm_tiles.keys().filter(func(c): return GS.farm_tile_kind(c) == "soil")[0]
	GS.farm_tiles[c0] = {"t": "soil", "crop": "carrot", "end": GS.now() - 1.0}
	var xp_before: int = GS.farm_xp
	GS.harvest_tile(c0)
	check(GS.farm_xp > xp_before, "harvests bring farm XP")
	GS.save_game()
	GS.farm_areas = [0]
	GS.farm_level = 1
	check(GS.load_game() and GS.farm_area_open(1) and GS.farm_level == 2, "open areas and the farm level come back after loading")


func _test_farm_production() -> void:
	section("farm buildings")
	GS.farm_level = 1
	GS.cash = 5000
	check(not GS.buy_farm_building("feed_mill"), "the feed mill waits for farm level 2")
	GS.farm_level = 5
	check(GS.crop_unlocked("corn") and GS.crop_stall("corn") == "", "corn fills the barn, not a stall stock")
	var c0: Vector2i = GS.farm_tiles.keys().filter(func(c): return GS.farm_tile_kind(c) == "soil")[0]
	GS.farm_tiles[c0] = {"t": "soil", "crop": "", "end": 0.0}
	check(not GS.crop_reaches(c0, "corn") and not GS.plant_tile(c0, "corn"), "corn won't grow without a corn crib connected to its soil")
	check(GS.crop_reaches(c0, "carrot"), "the free carrot shed lets carrots grow on the first soil")
	var crib_at: Variant = null
	for spot in [Vector2i(-2, 0), Vector2i(1, 0), Vector2i(0, -2), Vector2i(0, 1), Vector2i(-2, -1), Vector2i(-1, -2), Vector2i(1, -1), Vector2i(-1, 1)]:
		if crib_at == null and GS.farm_cell_free("bld:corn_crib", c0 + spot):
			crib_at = c0 + spot
	if crib_at == null:   # no room beside it: a fresh strip of soil beside a free spot
		crib_at = GS._free_cell_near("bld:corn_crib", c0)
	check(GS.buy_farm_building("corn_crib", crib_at), "the corn crib can be built")
	if not GS.crop_reaches(c0, "corn"):
		c0 = Vector2i(crib_at.x - 1, crib_at.y)
		GS.farm_tiles[c0] = {"t": "soil", "crop": "", "end": 0.0}
	check(GS.crop_reaches(c0, "corn"), "and soil connected to it can grow corn")
	check(GS.plant_tile(c0, "corn"), "corn is planted")
	# a farm saved before crops needed their buildings gets them, once, beside its fields
	var kept_buildings: Dictionary = GS.farm_buildings.duplicate(true)
	var kept_tiles: Dictionary = GS.farm_tiles.duplicate(true)
	for b in GS.farm_buildings.keys():
		if GS.home_crop(GS.farm_building_type(b)) != "":
			GS.farm_buildings.erase(b)
	var apple_cell: Vector2i = GS.farm_tiles.keys().filter(func(c): return GS.farm_tile_kind(c) == "soil")[0]
	GS.farm_tiles[apple_cell] = {"t": "soil", "crop": "apple", "end": GS.now() + 100.0}
	GS.farm_crop_homes_given = false
	check(GS._give_crop_homes() and GS.farm_building_built("apple_orchard") and GS.farm_building_built("carrot_patch"),
			"an older farm gets its carrot shed and the building of each crop it grows, free")
	GS.farm_tiles[apple_cell]["end"] = 0.0
	check(GS.crop_reaches(apple_cell, "apple"), "and the orchard lands beside the apple field")
	check(not GS._give_crop_homes(), "only once")
	GS.farm_buildings = kept_buildings
	GS.farm_tiles = kept_tiles
	GS.farm_tiles[c0]["end"] = GS.now() - 1.0
	var corn_before: int = GS.barn_count("corn")
	var cash_before_harvest: int = GS.cash
	check(GS.harvest_tile(c0) and GS.barn_count("corn") == corn_before + 2, "a corn tile puts 2 corn in the barn")
	check(GS.cash == cash_before_harvest + GS.harvest_cash("corn") and GS.harvest_cash("corn") == 5, "and pays its cash on the spot")
	var per_hour := func(crop: String) -> float: return GS.harvest_cash(crop) * 3600.0 / float(GS.crop_data(crop)["grow_seconds"])
	var by_time: Array = GS.farm_crops().keys()
	by_time.sort_custom(func(a, b): return int(GS.crop_data(a)["grow_seconds"]) < int(GS.crop_data(b)["grow_seconds"]))
	var balanced := true
	for i in range(1, by_time.size()):
		if GS.harvest_cash(by_time[i]) <= GS.harvest_cash(by_time[i - 1]) or per_hour.call(by_time[i]) > per_hour.call(by_time[i - 1]):
			balanced = false
	check(balanced, "slower crops pay more a harvest but less an hour")
	check(GS.buy_farm_building("feed_mill") and GS.farm_item_cell("bld:feed_mill") != null, "the feed mill is built and placed")
	GS.farm_barn["corn"] = 2
	check(GS.start_farm_job("feed_mill", 0) and GS.barn_count("corn") == 0 and GS.farm_job_state("feed_mill") == "working", "the mill takes 2 corn and starts")
	check(not GS.start_farm_job("feed_mill", 0), "one job at a time")
	GS.farm_buildings["feed_mill"]["job"]["end"] = GS.now() - 1.0
	check(GS.farm_job_state("feed_mill") == "ready" and GS.collect_farm_job("feed_mill") and GS.barn_count("chicken_feed") == 2, "collecting puts 2 chicken feed in the barn")
	# Paths: a building with a path beside it works faster
	var mill: Vector2i = GS.farm_item_cell("bld:feed_mill")
	for c in GS.farm_tiles.keys():
		if GS.farm_tile_kind(c) == "path":
			GS.farm_tiles.erase(c)
	check(not GS.farm_building_on_path("feed_mill"), "the mill has no path beside it yet")
	GS.farm_tiles[mill + Vector2i(2, 0)] = {"t": "path"}
	check(GS.farm_building_on_path("feed_mill"), "a path along its side counts")
	GS.farm_barn["corn"] = 2
	GS.start_farm_job("feed_mill", 0)
	var secs: float = float(GS.farm_recipes("feed_mill")[0]["seconds"])
	check(absf(float(GS.farm_buildings["feed_mill"]["job"]["end"]) - GS.now() - secs * float(GS.rule("farm_path_speed", 0.85))) < 2.0, "and the job is 15% faster")
	GS.farm_buildings["feed_mill"]["job"] = {}
	# Animal houses: more than one, fed with feed or cash, filling their stall's stock
	GS.level = 6
	GS.catch_up()
	check(GS.buy_farm_building("coop") and GS.farm_building_count("coop") == 1, "a chicken coop is built")
	var most: int = GS.farm_building_max("coop")
	check(most > 1, "the farm can keep more than one coop")
	for i in most:
		GS.buy_farm_building("coop")
	check(GS.farm_building_count("coop") == most and not GS.buy_farm_building("coop"), "up to the farm level's limit")
	var coop := "coop#1"
	check(GS.farm_buildings.has(coop) and GS.farm_is_animal_house(coop), "each coop has its own name")
	check(GS.farm_feed(coop) == "chicken_feed" and GS.start_farm_job(coop, 0) and GS.barn_count("chicken_feed") == 1, "hens eat feed from the barn")
	GS.farm_barn.erase("chicken_feed")
	var cash_then: int = GS.cash
	check(GS.start_farm_job("coop#2", 0) and GS.cash == cash_then - GS.farm_feed_cash("coop#2"), "with no feed they're fed with cash")
	GS.farm_buildings[coop]["job"]["end"] = GS.now() - 1.0
	GS.farm_stock = {}
	var eggs: int = GS.barn_count("egg")
	check(GS.collect_farm_job(coop) and GS.barn_count("egg") + GS.land_stock("butcher") > eggs, "eggs go to the barn, and the butcher's stock fills from there")
	# Removing a building costs cash; the barn stays
	var price: int = GS.remove_building_price(coop)
	cash_then = GS.cash
	check(GS.remove_farm_building(coop) and not GS.farm_buildings.has(coop) and GS.cash == cash_then - price, "a building can be removed for cash")
	check(not GS.remove_farm_building("barn"), "the barn can't be removed")
	check(GS.buy_farm_building("coop") and GS.farm_buildings.has("coop#1"), "and its place can take another")
	check(GS.buy_farm_building("dairy_house") and GS.buy_farm_building("bakery"), "the dairy and bakery are built at farm level 5")
	GS.farm_barn["flour"] = 2
	GS.farm_barn["egg"] = 1
	check(GS.start_farm_job("bakery", 0), "the bakery bakes bread from flour and an egg")
	var at := Vector2i(12, 7)
	check(GS.buy_farm_building("juice_maker", at) and GS.farm_item_cell("bld:juice_maker") == at, "a building can be bought onto a chosen free place")
	# The barn fills up and grows
	var cap: int = GS.barn_capacity()
	GS.farm_barn["corn"] = cap
	check(GS.barn_room("corn") == 0, "the barn can fill up with one crop")
	GS.farm_tiles[c0] = {"t": "soil", "crop": "corn", "end": GS.now() - 1.0}
	check(not GS.harvest_tile(c0), "a full barn takes no more corn")
	check(GS.upgrade_barn() and GS.barn_capacity() > cap, "an upgrade gives it more room")
	GS.farm_barn = {}
	# Orders
	check(GS.buy_farm_building("orders") and GS.farm_orders.size() == 3, "the order board brings 3 orders")
	var order: Dictionary = GS.farm_orders[0]
	check(not GS.deliver_farm_order(0), "an order waits until the barn has its goods")
	GS.add_to_barn(order["want"])
	cash_then = GS.cash
	check(GS.deliver_farm_order(0) and GS.cash == cash_then + int(order["cash"]) and GS.farm_orders.size() == 3, "sending it pays cash and a new order comes")
	check(not GS.farm_order_ready(0) and GS.farm_order_wait_left(0) > 100 and GS.farm_order_wait_left(0) <= 120, "the next order after a send comes in after a 2-minute wait")
	check(not GS.deliver_farm_order(0), "a waiting order can't be sent")
	GS.farm_orders[0]["after"] = 0.0
	check(GS.skip_farm_order(1) and not GS.farm_order_ready(1), "a skipped order is replaced after a wait")
	# Orders ask only for what the farm can make, plus one pointing to the cheapest next building
	var reach: Array = GS._farm_goods_in_reach()
	var next_good: String = GS._farm_next_good()
	var only_first := false
	var all_reachable := true
	for o in GS.farm_orders:
		var w: Dictionary = o["want"]
		if w.size() == 1 and w.has(reach[0]):
			only_first = true
		for g in w:
			if not reach.has(g) and g != next_good:
				all_reachable = false
		check(int(o["cash"]) % 5 == 0, "order pay is rounded to 5")
	check(only_first and all_reachable, "one order wants only the first crop, and none wants what the farm can't make")
	GS.save_game()
	GS.farm_buildings = {}
	GS.farm_orders = []
	GS.farm_barn = {}
	check(GS.load_game() and GS.farm_building_built("bakery") and GS.farm_job_state("bakery") == "working" and GS.farm_orders.size() == 3
			and GS.farm_building_count("coop") == most and GS.farm_job_state("coop#2") == "working",
			"buildings, coops, their jobs and the orders come back after loading")


func _test_renovations() -> void:
	section("world renovations")
	fresh(14)
	GS.renovation_unlocked = true
	check(not GS.restaurant_open("algiers_cafe"), "the café is closed at level 14")
	GS.level = 15
	check(GS.restaurant_open("algiers_cafe") and not GS.restaurant_open("paris_bistro"), "at level 15 the café opens, not the bistro")
	var steps: Array = GS.restaurant_steps("algiers_cafe")
	check(steps.size() == 14, "the café has 14 steps")
	var layout: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/renovation_algiers_cafe.json"))
	check(layout is Dictionary and layout["steps"].size() == 14, "every café step has the spot it changes")
	for k in 15:
		check(ResourceLoader.exists("res://assets/world/algiers_cafe/state_%02d.jpg" % k), "café picture %d is there" % k)
	GS.coins = GS.stall_reserve() + 50
	check(not GS.renovate("algiers_cafe") and GS.steps_done("algiers_cafe") == 0, "a step costs coins above the stall reserve")
	GS.coins = GS.stall_reserve() + 100
	check(GS.renovate("algiers_cafe") and GS.coins == GS.stall_reserve() and GS.steps_done("algiers_cafe") == 1, "the first step costs 100")
	GS.coins = 1000000
	var bolts_before: int = GS.bolts
	GS.energy = 0
	var energy_before: int = GS.energy
	for i in 20:
		GS.renovate("algiers_cafe")
	check(GS.restaurant_finished("algiers_cafe") and GS.steps_done("algiers_cafe") == 14, "all 14 steps can be done")
	check(GS.bolts == bolts_before + 15 and GS.energy == energy_before + 100, "finishing gives 15 bolts and 100 energy")
	check(GS.next_renovation("algiers_cafe").is_empty() and not GS.renovate("algiers_cafe"), "nothing left to do")
	GS.level = 20
	check(not GS.restaurant_open("paris_bistro"), "the bistro waits for its pictures and steps")
	GS.save_game()
	GS.renovations = {}
	check(GS.load_game() and GS.steps_done("algiers_cafe") == 14, "renovations come back after loading")


func _test_save_load() -> void:
	section("save and load")
	fresh(4)
	GS.coins = 321
	GS.bolts = 9
	GS.board[3] = "lemon_slaw"
	GS.machines[0]["contents"] = ["apple"]
	GS.machines[1]["recipe"] = "carrot_and_apple_salad"
	GS.machines[1]["end"] = GS.now() + 50.0
	GS.parts = {"planks": 3}
	GS._add_stall("fruit_stall", 2)
	GS.stalls[0]["stock"] = 4
	GS.seats[0] = {"order": "tomato", "look": 7}
	GS.compost_fill = 42
	GS.compost_bags = 2
	GS.found["cheddar"] = true
	GS.save_game()
	GS.found = {}
	var stalls_before: Array = GS.stalls.duplicate(true)
	GS.compost_fill = 0
	GS.compost_bags = 0
	GS.coins = 0
	GS.bolts = 0
	GS.level = 1
	GS.board.fill("")
	GS.machines = []
	GS.stalls = []
	GS.parts = {}
	GS.seats[0] = {"arrive_at": 0.0}
	check(GS.load_game(), "save loads")
	check(GS.coins == 321 and GS.level == 4 and GS.bolts == 9, "coins, level and bolts come back")
	check(GS.found.has("cheddar"), "what the player has found comes back")
	check(GS.board[3] == "lemon_slaw", "board comes back")
	check(GS.machines.size() == 2 and GS.machines[0]["contents"] == ["apple"] and GS.machine_running(GS.machines[1]),
			"machines come back, with what's in them and the running timer")
	check(GS.stalls.size() == 3 and int(GS.stalls[0]["stock"]) == 4 and GS.stalls_of("fruit_stall").size() == 2
			and int(GS.stalls[1]["level"]) == int(stalls_before[1]["level"]), "stalls come back with their stock and levels")
	check(GS.part_count("planks") == 3, "workshop parts come back")
	check(GS.order_of(0) == "tomato", "customer comes back")
	check(GS.compost_fill == 42 and GS.compost_bags == 2, "compost bin comes back")
	GS.board[0] = "lemon"
	GS.board[1] = "lemon"
	GS.move_item(0, 1)
	check(GS.board[1] == "apple", "merging still works after a load")
	# A version 1 save: one cutting board with slots, stall levels by kind, the old food list
	var old := {"version": 1, "coins": 500, "energy": 60, "energy_clock": GS.now(), "xp": 10, "level": 7,
			"board": ["broccoli", "cabbage_and_lemon_slaw", "onion", "watermelon_and_tomato_salad"], "open_cells": 49,
			"shop_levels": {"fruit_stall": 2, "vegetable_stall": 1}, "owned_shops": ["fruit_stall", "vegetable_stall"],
			"owned_stations": ["cutting_board"], "station_slots": {"cutting_board": {"fruit": "apple"}},
			"seats": [], "free_tap_at": 0.0, "packs_bought": 0, "packs_day": "", "compost_fill": 12, "compost_bags": 1,
			"guide_done": true}
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	check(GS.load_game(), "a version 1 save loads")
	check(GS.coins == 500 and GS.level == 7 and GS.xp == 10 and GS.compost_bags == 1, "coins, level and compost carry over")
	check(GS.board[0] == "" and GS.board[1] == "lemon_slaw" and GS.board[2] == "onion" and GS.board[3] == "",
			"food that left the list goes, the slaw becomes the lemon slaw: %s" % [GS.board.slice(0, 4)])
	check(count_on_board("apple") == 1, "what was on the cutting board goes back to the board")
	check(int(GS.stalls_of("fruit_stall")[0]["level"]) == 2 and int(GS.stalls_of("vegetable_stall")[0]["level"]) == 1,
			"stalls keep their levels")
	check(GS.machines_of("cutting_board").size() == 1 and GS.machines_of("salad_bowl").size() == 1, "the player gets the starting machines")
	var earned := 0
	for l in range(2, 8):
		earned += GD.bolts_for_level(l)
	check(GS.bolts == earned, "and the bolts levels 2 to 7 would have given, %d" % GS.bolts)
	check(GS.seats.size() == 6, "customers come in")


# --- The real screen, with mouse drags -------------------------------------

func _test_screen() -> void:
	section("screen")
	fresh(1)
	GS.guide_done = true   # the guide has its own checks below
	GS.lessons = {"own_order": true, "hints_off": true, "first_harvest": true}   # and the lessons theirs
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	var cells: Array = _main._cells
	check(cells.size() == GS.cell_count(), "63 board cells on screen")
	var base_width := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var layout: Control = _main.get_child(1)
	check(layout.get_combined_minimum_size().x <= base_width,
			"screen layout fits %d wide, needs %d" % [base_width, layout.get_combined_minimum_size().x])
	GS.board[0] = "onion"
	GS.board[1] = "onion"
	GS.changed.emit()
	await _drag(cells[0], cells[1])
	check(GS.board[1] == "potato" and GS.board[0] == "", "dragging onion onto onion merges")

	# The station grid: drop on the cutting board, tap play, tap to collect
	var grid: Control = _main._grid
	check(grid.tiles.size() == 5, "the stations sit in one row of 5 slots")
	var board_tile: Control = grid.tiles[0]
	var bowl_tile: Control = grid.tiles[1]
	check(board_tile.uid == GS.machines[0]["uid"] and bowl_tile.uid == GS.machines[1]["uid"] and grid.tiles[2].uid == -1,
			"the cutting board and salad bowl sit in the first two slots")
	GS.board[2] = "apple"
	GS.board[3] = "carrot"
	GS.changed.emit()
	await _drag(cells[2], board_tile)
	await _drag(cells[3], board_tile)
	check(GS.machines[0]["contents"].size() == 2, "dragging the apple and carrot onto the cutting board loads it")
	check(board_tile._play.visible, "a play button shows")
	await _tap(board_tile)
	check(GS.machine_running(GS.machines[0]), "tapping it starts the timer")
	check(board_tile._time_label.visible, "the time left shows")
	finish(GS.machines[0]["uid"])
	await get_tree().process_frame
	await get_tree().process_frame
	check(board_tile._result.visible, "the plate shows on top of the finished board")
	await _tap(board_tile)
	check(count_on_board("carrot_and_apple_sticks") == 1, "tapping it sends the plate to the board")
	await _tap(bowl_tile)
	await get_tree().process_frame
	check(_main._overlay != null, "tapping an idle machine opens its panel")
	_main._close_panel()
	await get_tree().process_frame
	# A quick drag doesn't pick a station up; press and hold first
	await _drag(bowl_tile, grid.tiles[4])
	check(int(GS.machines[1]["slot"]) == 1, "a quick drag over a station doesn't move it")
	await _hold_drag(bowl_tile, grid.tiles[4])
	check(int(GS.machines[1]["slot"]) == 4, "holding then dragging the salad bowl to another slot moves it")
	await _hold_drag(grid.tiles[4], grid.tiles[1])
	check(int(GS.machines[1]["slot"]) == 1, "and back")
	# The inventory: drop a station on the workshop button to put it away
	await _hold_drag(grid.tiles[1], _main._workshop_button)
	check(int(GS.machines[1]["slot"]) < 0 and GS.stored_machines().size() == 1, "a station dropped on the workshop button goes into the inventory")
	_main._show_workshop("inventory")
	await get_tree().process_frame
	check(_main._overlay != null and _main._workshop_tab == "inventory", "the workshop has an Inventory tab")
	_main._workshop_tab = "stalls"
	GS.place_machine(int(GS.machines[1]["uid"]))
	_main._close_panel()
	await get_tree().process_frame
	check(int(GS.machines[1]["slot"]) >= 0 and GS.stored_machines().is_empty(), "a stored station goes back on the grid")
	GS.move_machine(int(GS.machines[1]["uid"]), 1)
	# A full row still swipes to the next one
	GS.pages = 2
	for k in 5:
		if GS.machine_at(k).is_empty():
			GS._add_machine("salad_bowl", 1)
			GS.machines[-1]["slot"] = k
	GS._changed()
	grid.show_page(0, 0, false)
	await get_tree().process_frame
	await _swipe(grid.tiles[2], -120.0)
	check(grid.page == 1, "a quick swipe up over a full row turns to the next row")
	await _swipe(grid.tiles[2], 120.0)
	check(grid.page == 0, "and back")
	for m in GS.machines.duplicate():
		if int(m["slot"]) >= 2 and int(m["slot"]) < 5:
			GS.machines.erase(m)
	GS.pages = 1
	GS._changed()
	await get_tree().process_frame

	var salad_cell: int = GS.board.find("")
	GS.board[salad_cell] = "carrot_and_apple_salad"
	set_batch(["carrot_and_apple_salad"])
	GS.seats[0] = {"order": "carrot_and_apple_salad", "look": 3, "batch": 0}
	GS.xp = 0
	GS.changed.emit()
	await get_tree().process_frame
	var coins_before: int = GS.coins
	await _drag(cells[salad_cell], _main._cards[0])
	check(GS.coins > coins_before and count_on_board("carrot_and_apple_salad") == 0, "dragging the salad onto the customer pays")
	check(_main._overlay != null, "the salad's XP opens the level panel")
	await _tap(cells[40])  # a tap outside the panel closes it
	await get_tree().process_frame
	_close_all_panels()
	await get_tree().process_frame
	check(_main._overlay == null, "the level panels close")
	# The salad's XP can reach level 3, which opens the Butcher; these checks
	# swipe between the two starting stalls only.
	GS.stalls = GS.stalls.filter(func(st): return st["kind"] in ["fruit_stall", "vegetable_stall"])
	GS.layout_changed.emit()
	await get_tree().process_frame

	# The stall: one at a time, sideways for kinds, up and down for copies
	var dock: Control = _main._stall_dock
	check(dock.kinds == ["fruit_stall", "vegetable_stall"] and dock.tiles.size() == 2, "two stalls in the dock (%s, level %d)" % [str(dock.kinds), GS.level])
	check(dock.current_kind() == "fruit_stall" and dock.tiles[0].visible and not dock.tiles[1].visible, "one stall shows at a time")
	var screen_w := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	check(dock.get_global_rect().end.x <= grid.get_global_rect().position.x
			and grid.get_global_rect().end.y <= _main._shop_button.get_global_rect().position.y + 1.0
			and grid.get_global_rect().end.y <= _main._bin.get_global_rect().position.y + 1.0
			and _main._shop_button.get_global_rect().size.y >= 120.0,
			"the stall, then the row of stations with big square buttons under it")
	check(grid.tiles[0].size.x >= 115.0, "station slots are at least 115 wide, got %d" % grid.tiles[0].size.x)
	check(_main._cells[0].size.x >= 140.0, "the board reaches across the screen, cells %d wide" % _main._cells[0].size.x)
	# A drag that never becomes a swipe takes nothing out of the stall
	var still: Array = GS.board.duplicate()
	var p := _point(dock.current_tile())
	await _mouse(p, true)
	for k in range(1, 4):
		await _mouse(p + Vector2(0, 8.0 * k))
	await _mouse(p + Vector2(0, 24), false)
	await get_tree().process_frame
	check(GS.board == still, "a short or upward drag on the stall takes no item")
	check(grid.get_parent().get_combined_minimum_size().x <= screen_w - 60.0,
			"the dock fits the screen, needs %d" % grid.get_parent().get_combined_minimum_size().x)
	for k in 2:
		var tile: Control = dock.current_tile()
		var shop: Dictionary = GD.shops[tile.kind]
		var before: Array = GS.board.duplicate()
		await _tap(tile)
		check(GS.board.count("") == before.count("") - 1, "tapping the %s drops an item" % tile.kind)
		var dropped := ""
		for i in before.size():
			if before[i] == "" and GS.board[i] != "":
				dropped = GS.board[i]
		check(GD.is_item(dropped) and GD.items[dropped]["chain"] in [shop["main_chain"], shop["side_chain"]], "the %s dropped %s" % [tile.kind, dropped])
		var empty_before: int = GS.board.count("")
		await _swipe_x(dock, -90.0)
		check(GS.board.count("") == empty_before, "swiping the stalls doesn't tap one")
		check(dock.kind_index == (k + 1) % 2, "swiping left shows the next kind, showing %d" % dock.kind_index)
	await _swipe_x(dock, 90.0)
	check(dock.current_kind() == "vegetable_stall", "swiping right goes back a kind")
	await _swipe_x(dock, -90.0)
	check(dock.current_kind() == "fruit_stall" and dock.tiles[0].visible and not dock.tiles[1].visible,
			"after the slide only the shown stall is visible")
	# A second fruit stall: up and down move between the copies
	GS.coins = 1000
	GS.bolts = int(GS.rule("ready_stall_bolts", 5)) * 2
	GS.buy_ready_stall("fruit_stall")
	await get_tree().process_frame
	check(dock.tiles.size() == 3 and dock.copies("fruit_stall").size() == 2, "a new fruit stall joins the dock")
	var first_uid: int = dock.current_uid()
	await _swipe(dock, -90.0)
	check(dock.current_kind() == "fruit_stall" and dock.current_uid() != first_uid, "swiping up shows the other fruit stall")
	await _swipe(dock, 90.0)
	check(dock.current_uid() == first_uid, "swiping down goes back")

	GS.board[10] = "lemon"
	GS.changed.emit()
	await get_tree().process_frame
	var fill_before: int = GS.compost_fill
	await _drag(cells[10], _main._bin)
	check(GS.board[10] == "" and GS.compost_fill > fill_before, "dragging an item onto the compost bin composts it")

	GS.board[11] = "apple"
	GS.changed.emit()
	await get_tree().process_frame
	await _tap(cells[11])
	check(_main._selected == 11 and _main._overlay == null, "tapping an item selects it and shows it in the info strip")
	await _tap(cells[11])
	check(_main._overlay != null, "tapping the selected item again opens its card")
	var close_x := _find_close(_main._overlay)
	check(close_x != null, "the panel has a round X at the top")
	if close_x:
		await get_tree().process_frame
		await _tap(close_x)
		await get_tree().process_frame
		check(_main._overlay == null, "the X closes the panel")
	# The orders row opens on the first order; the events wait to its left
	var row_scroll: ScrollContainer = _main._customers_scroll()
	check(_main._events.size() == 3 and _main._events[2].position.x < _main._cards[0].position.x,
			"the farm, market and renovation events sit before the first order")
	check(row_scroll.scroll_horizontal >= int(_main._orders_start()) - 2 and _main._events_tab.visible,
			"the row opens on the first order, with the events tab at its left edge")
	await _tap(_main._events_tab)
	await get_tree().create_timer(0.6).timeout
	check(row_scroll.scroll_horizontal == 0 and not _main._events_tab.visible, "the events tab slides the events into view")
	# The row is two pages: each stops hard at its edge, and only a firm swipe
	# from resting at that edge moves to the other page
	var row_start: float = _main._orders_start()
	var events_end: float = _main._row_bounds().y
	var row_y: float = row_scroll.get_global_rect().get_center().y
	if events_end > 50.0:   # on a wide test screen the events fit without scrolling
		_main._set_row(0)
		await _drag_row(Vector2(900, row_y), Vector2(300, row_y))
		await get_tree().create_timer(0.5).timeout
		check(absf(row_scroll.scroll_horizontal - events_end) <= 1.0 and _main._row_zone == "events",
				"a long swipe through the events stops hard at their end, without moving on")
	_main._set_row(events_end)
	await _drag_row(Vector2(700, row_y), Vector2(620, row_y))
	await get_tree().create_timer(0.4).timeout
	check(absf(row_scroll.scroll_horizontal - events_end) <= 1.0 and _main._row_zone == "events", "a short pull from that edge springs back")
	await _drag_row(Vector2(800, row_y), Vector2(500, row_y))
	await get_tree().create_timer(0.6).timeout
	check(absf(row_scroll.scroll_horizontal - row_start) <= 1.0 and _main._row_zone == "orders", "a firm swipe from the edge moves on to the first order")
	await _drag_row(Vector2(300, row_y), Vector2(900, row_y))
	await get_tree().create_timer(0.6).timeout
	check(row_scroll.scroll_horizontal == 0 and _main._row_zone == "events", "a firm swipe from the first order moves on to the events")
	_main.row_go("orders")
	await get_tree().create_timer(0.5).timeout
	await _drag_row(Vector2(900, row_y), Vector2(400, row_y))
	await get_tree().create_timer(0.1).timeout
	_main._row_stop()
	check(row_scroll.scroll_horizontal > row_start + 300, "the orders scroll freely to the right")
	await _drag_row(Vector2(200, row_y), Vector2(1000, row_y))
	await get_tree().create_timer(0.5).timeout
	check(absf(row_scroll.scroll_horizontal - row_start) <= 1.0 and _main._row_zone == "orders",
			"swiping back through the orders stops hard at the first order, never halfway")
	await get_tree().create_timer(0.5).timeout   # let the stop settle before the next swipe
	await _drag_row(Vector2(300, row_y), Vector2(900, row_y))
	await get_tree().create_timer(1.0).timeout   # give the glide time to settle on a busy machine
	check(row_scroll.scroll_horizontal == 0 and _main._row_zone == "events", "and the next firm swipe from there moves on to the events (%d, %s, start %d)" % [row_scroll.scroll_horizontal, _main._row_zone, row_start])
	await _tap(_main._shop_button)
	await get_tree().process_frame
	check(_has_title("Shop"), "the square under the stations opens the shop")
	_main._close_panel(false)
	await _show_events()
	await _tap(_main._events[1])
	await get_tree().process_frame
	var square: Control = _main._market_screen
	check(is_instance_valid(square) and square.areas.has("fruit_stall") and square.areas.has("vegetable_stall"),
			"the market event opens the market square, with the fruit and vegetable quarters open")
	if is_instance_valid(square):
		check(not square.areas.has("dairy"), "the dairy quarter stays closed until its level")
		check(square.find_child("FarmButton", true, false) == null and square.find_child("WorldButton", true, false) == null
				and square.find_child("KitchenButton", true, false) != null, "the market square goes back to the kitchen, no Farm or World buttons")
		var v = square.view
		var fruit_uid := _fruit_uid()
		check(int(v.stall_on("fruit_stall", 0).get("uid", -1)) == fruit_uid, "the fruit stall stands on the first spot of its quarter")
		check(v.spot_at(v.spot_cell("fruit_stall", 0)) == ["fruit_stall", 0] and v.spot_at(v.block_origin(Vector2i(1, 1))).is_empty(),
				"spots are found by cell, and the plaza has none")
		# no two spots of the square share a cell, and none is on a street or the plaza
		var spot_cells := {}
		var clash := false
		for kind in square.QUARTERS:
			for i in v.total_spots():
				for dx in 2:
					for dy in 2:
						var c: Vector2i = v.spot_cell(kind, i) + Vector2i(dx, dy)
						if spot_cells.has(c) or not Rect2i(v.block_origin(square.QUARTERS[kind]), v.BLOCK).has_point(c):
							clash = true
						spot_cells[c] = true
		check(not clash and v.total_spots() == 6, "six spots per quarter, each inside its own block")
		v.press_stall(fruit_uid)
		await get_tree().process_frame
		check(square.find_child("StoreWindow", true, false) != null, "tapping a stall in the market asks to move it to storage")
		var keep: Button = square.find_child("KeepIt", true, false)
		if keep:
			keep.pressed.emit()
			await get_tree().process_frame
			await get_tree().process_frame
		check(square.find_child("StoreWindow", true, false) == null and int(v.stall_on("fruit_stall", 0).get("uid", -1)) == fruit_uid,
				"Keep it leaves the stall where it stands")
		var spots_before: int = GS.market_spots("fruit_stall")
		v.press_cell(v.spot_cell("fruit_stall", GS.placed_of("fruit_stall").size()))
		await get_tree().process_frame
		check(square.find_child("QuarterWindow", true, false) != null and square.find_child("Upgrade_fruit_stall", true, false) != null,
				"an empty or closed spot opens its quarter, with the upgrade for one more spot")
		var coins_kept: int = GS.coins
		GS.coins = 100000
		var up: Button = square.find_child("Upgrade_fruit_stall", true, false)
		if up:
			up.pressed.emit()
			await get_tree().process_frame
		check(GS.market_spots("fruit_stall") == spots_before + 1 and square.find_child("QuarterWindow", true, false) == null,
				"the upgrade adds a spot and closes the window")
		GS.market.erase("fruit_stall")
		GS.coins = coins_kept
		v.press_cell(v.spot_cell("dairy", 0))
		await get_tree().process_frame
		check(square.find_child("QuarterWindow", true, false) != null and square.find_child("Upgrade_dairy", true, false) == null,
				"a closed quarter shows its lock and no upgrade")
		square._close_popup()
		var gap := Vector2i(v.block_origin(Vector2i(0, 0)).x + v.BLOCK.x, v.block_origin(Vector2i(0, 0)).y + 1)
		v.press_cell(gap + Vector2i(1, 0))
		await get_tree().process_frame
		var opened: bool = square.find_child("QuarterWindow", true, false) != null or square.find_child("StoreWindow", true, false) != null
		check(not opened or v.spot_at(gap + Vector2i(1, 0)).is_empty(), "a tap in the street middle opens nothing it shouldn't")
		square._close_popup()
		square.close()
		await get_tree().process_frame
		check(not is_instance_valid(_main._market_screen) or _main._market_screen.is_queued_for_deletion(), "Kitchen closes the market square")
	var level_before: int = GS.level
	GS.level = 1
	_main._refresh()
	check(_main._events[0]._lock_row.visible, "the farm event shows a lock before its level")
	GS.level = 3
	GS.catch_up()
	_main._refresh()
	_main._close_panel(false)
	await _show_events()
	var farm_event: Control = _main._events[0]
	check(not farm_event._lock_row.visible, "the farm event opens at level 3")
	if true:
		await _tap(farm_event)
		await get_tree().process_frame
		await get_tree().process_frame
		var map: Control = _main._farm_map
		check(is_instance_valid(map) and _main._overlay == null, "the farm event opens the farm map on its own screen")
		if is_instance_valid(map):
			var view: Control = map.view
			GS.cash = 500
			var row: Array = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(4, 3), Vector2i(5, 3)]
			for c in row:
				GS.farm_tiles[c] = {"t": "soil", "crop": "", "end": 0.0}
			view.invalidate_ground()
			var px := func(c: Vector2i) -> Vector2: return view.to_view(Vector2(c) + Vector2(0.5, 0.5))
			check(view.cell > 100.0 and Rect2(Vector2.ZERO, view.size).has_point(px.call(row[0])), "soil tiles are on screen and big enough to tap")
			# a tap on bare grass with no tool picked builds nothing: only the shovel makes soil
			var grass := Vector2i(-1, -1)
			for gy in range(0, 12):
				for gx in range(0, 12):
					var g := Vector2i(gx, gy)
					if grass.x < 0 and GS.tile_state(g) == "" and GS.farm_tile_buildable(g) and GS.farm_tile_connected(g) and GS.farm_obstacle(g) == "":
						grass = g
			if grass.x >= 0:
				var soil_before: int = GS.soil_count()
				map.set_tool("")
				view.press_cell(grass)
				await _tap_at(view, px.call(grass))
				await get_tree().process_frame
				check(GS.tile_state(grass) == "" and GS.soil_count() == soil_before, "tapping grass with no tool picked makes no soil")
				map._close_popup()
			await _tap_at(view, px.call(row[0]))
			await get_tree().process_frame
			check(map.find_child("SeedsWindow", true, false) != null, "tapping empty soil offers seeds")
			var plant: Control = map.find_child("Plant_carrot", true, false)
			var cash_before: int = GS.cash
			if plant:
				await _tap(plant)
				await get_tree().process_frame
			var bar: Control = map.find_child("ModeBar", true, false)
			check(GS.tile_state(row[0]) == "growing" and GS.cash == cash_before - GS.seed_price("carrot") and map.tool == "plant:carrot"
					and bar != null and bar.visible, "picking carrots plants the tile and keeps the seeds in hand")
			# one drag across the row plants the rest
			var pa: Vector2 = view.global_position + px.call(row[1])
			var pb: Vector2 = view.global_position + px.call(row[3])
			await _mouse(pa, true)
			for k in range(1, 11):
				await _mouse(pa.lerp(pb, k / 10.0))
			await _mouse(pb, false)
			check(row.all(func(c): return GS.tile_state(c) == "growing" and GS.tile_crop(c) == "carrot"), "dragging over soil plants every tile it crosses")
			map.set_tool("")
			GS.compost_bags = 2
			await _tap_at(view, px.call(row[0]))
			await get_tree().process_frame
			var use: Control = map.find_child("UseCompost", true, false)
			check(map.find_child("CropWindow", true, false) != null and use != null, "tapping a growing crop shows its time and the compost")
			var left_before: int = GS.tile_left(row[0])
			if use:
				await _tap(use)
				await get_tree().process_frame
			check(GS.compost_bags == 1 and GS.tile_left(row[0]) < left_before and map.tool == "compost", "compost halves its time and stays in hand")
			map.set_tool("plant:carrot")
			var done: Control = map.find_child("DoneButton", true, false)
			if done:
				await _tap(done)
				await get_tree().process_frame
			check(map.tool == "" and not bar.visible and map.find_child("Buttons", true, false).visible, "Done puts the seeds away")
			for c in row:
				GS.farm_tiles[c]["end"] = GS.now() - 1.0
			GS.farm_stock = {}
			await _tap_at(view, px.call(row[0]))
			check(GS.tile_state(row[0]) == "empty" and map.tool == "harvest", "tapping a ripe crop harvests it and picks up the sickle")
			pa = view.global_position + px.call(row[1])
			await _mouse(pa, true)
			for k in range(1, 11):
				await _mouse(pa.lerp(pb, k / 10.0))
			await _mouse(pb, false)
			check(row.all(func(c): return GS.tile_state(c) == "empty") and GS.barn_count("carrot") + GS.land_stock("vegetable_stall") > 0, "dragging the sickle harvests the rest")
			map.set_tool("")
			map.open_build()
			await get_tree().process_frame
			var dig: Control = map.find_child("Tool_dig", true, false)
			check(dig != null and map.find_child("Tool_path", true, false) != null and map.find_child("Tool_remove", true, false) != null,
					"Build offers the shovel, paths and the remover")
			if dig:
				await _tap(dig)
				await get_tree().process_frame
			var barn_cell: Vector2i = GS.farm_item_cell("bld:barn")
			var new_soil := barn_cell + Vector2i(2, 1)
			var soil_before: int = GS.soil_count()
			await _tap_at(view, px.call(new_soil))
			check(map.tool == "dig" and GS.farm_tile_kind(new_soil) == "soil" and GS.soil_count() == soil_before + 1, "the shovel digs soil where you tap")
			map.set_tool("remove")
			await _tap_at(view, px.call(new_soil))
			check(GS.farm_tile_kind(new_soil) == "", "the remover takes it back to grass")
			map.set_tool("")
			await get_tree().process_frame
			var from: Vector2i = barn_cell
			pa = view.global_position + view.item_screen_rect("bld:barn").get_center()
			await _mouse(pa, true)
			for k in range(1, 7):
				await _mouse(pa + Vector2(-20.0 * k, 0))
			await _mouse(pa + Vector2(-120.0, 0), false)
			check(GS.farm_item_cell("bld:barn") == from, "a quick drag scrolls the map and doesn't move the barn")
			for c in GS.farm_tiles.keys():   # no soil beside the barn, so it can be moved
				if GS.farm_item_rect("bld:barn").grow(1).has_point(c):
					GS.farm_tiles.erase(c)
			view.invalidate_ground()
			# find a free place, hold the barn to pick it up and drag it there
			var target: Variant = null
			for y in GS.farm_map_size().y - 1:
				for x in GS.farm_map_size().x - 1:
					var c := Vector2i(x, y)
					if target == null and GS.farm_cell_free("bld:barn", c) and c != from \
							and view.to_view(Vector2(c)).distance_to(view.to_view(Vector2(from))) < 450.0:
						target = c
			check(target != null, "there is a free place near the barn")
			if target != null:
				var start: Vector2 = view.global_position + view.item_screen_rect("bld:barn").get_center()
				var end: Vector2 = start + view.to_view(Vector2(target)) - view.to_view(Vector2(from))
				await _mouse(start, true)
				await get_tree().create_timer(0.6).timeout
				check(map.move_mode, "holding a building picks it up")
				for k in range(1, 9):
					await _mouse(start.lerp(end, k / 8.0))
				await _mouse(end, false)
				check(GS.farm_item_cell("bld:barn") == target and not map.move_mode, "and it drops on a free place")
				# the free Move button: lift the barn, then a tap sets it down there
				var spot2: Variant = null
				for y in GS.farm_map_size().y - 1:
					for x in GS.farm_map_size().x - 1:
						var c2 := Vector2i(x, y)
						if spot2 == null and GS.farm_cell_free("bld:barn", c2) and c2 != target \
								and view.to_view(Vector2(c2)).distance_to(view.to_view(Vector2(target))) < 400.0:
							spot2 = c2
				var cash_at_move: int = GS.cash
				for c in GS.farm_tiles.keys():
					if GS.farm_item_rect("bld:barn").grow(1).has_point(c):
						GS.farm_tiles.erase(c)
				check(map.start_move("barn") and map.move_mode and view.moving == "bld:barn", "the Move button lifts the building")
				if spot2 != null:
					await _tap_at(view, view.to_view(Vector2(spot2) + Vector2(1.0, 1.0)))
					await get_tree().process_frame
					check(GS.farm_item_cell("bld:barn") == spot2 and not map.move_mode and view.moving == "" and GS.cash == cash_at_move,
							"a tap sets it down there, for free")
					# soil right behind a building: a tap there reaches the soil, not the building
					var behind: Vector2i = GS.farm_item_rect("bld:barn").position - Vector2i(0, 1)
					if GS.farm_tile_kind(behind) == "" and GS.farm_obstacle(behind) == "":
						GS.farm_tiles[behind] = {"t": "soil", "crop": "", "end": 0.0}
						check(view.item_at(view.to_view(Vector2(behind) + Vector2(0.5, 0.5))) == "", "a tap on soil behind a building reaches the soil")
						GS.farm_tiles.erase(behind)
			var opened := 0
			for pair in [["BuildButton", "BuildWindow"], ["BarnButton", "BarnWindow"]]:
				var b: Control = map.find_child(pair[0], true, false)
				if b:
					await _tap(b)
					await get_tree().process_frame
					if map.find_child(pair[1], true, false) != null and _main._overlay == null:
						opened += 1
					map._close_popup()
					await get_tree().process_frame
			check(opened == 2, "Build and Barn open their windows on the farm, not over the kitchen")
			map.open_build()
			await get_tree().process_frame
			check(map.find_child("Building_feed_mill", true, false) != null or GS.farm_level < 2, "Build lists the buildings")
			map._close_popup()
			var locked := -1
			for area_i in GS.farm_area_count():
				if locked < 0 and not GS.farm_area_open(area_i):
					locked = area_i
			view.reveal_area(locked)
			await get_tree().process_frame
			await _tap_at(view, view.area_sign_point(locked))
			check(map.find_child("AreaWindow", true, false) != null, "tapping a locked area shows what it takes to open it")
			map._close_popup()
			await get_tree().process_frame
			GS.toast.emit("Ready in 5m.")
			await get_tree().create_timer(0.3).timeout
			var tween_before: Tween = _main._toast_tween
			GS.toast.emit("Ready in 5m.")
			check(_main._toast_tween == tween_before, "the same message again doesn't restart the ribbon")
			await _tap(_main._toast)
			await get_tree().create_timer(0.3).timeout
			check(_main._toast.modulate.a < 0.05 and _main._toast.mouse_filter == Control.MOUSE_FILTER_IGNORE, "a tap on the ribbon closes it")
			# two fingers: the map zooms and follows their middle at once
			var cell_before: float = view.cell
			var pan_start: Vector2 = view.pan
			for pair in [[0, Vector2(400, 1000)], [1, Vector2(700, 1000)]]:
				var t := InputEventScreenTouch.new()
				t.index = pair[0]
				t.position = pair[1]
				t.pressed = true
				view._gui_input(t)
			for k in range(1, 6):
				for pair in [[0, Vector2(400 - 20 * k, 1000 + 30 * k)], [1, Vector2(700 + 20 * k, 1000 + 30 * k)]]:
					var d := InputEventScreenDrag.new()
					d.index = pair[0]
					d.position = pair[1]
					view._gui_input(d)
			for i in 2:
				var up := InputEventScreenTouch.new()
				up.index = i
				up.pressed = false
				view._gui_input(up)
			check(view.cell > cell_before and view.pan != pan_start, "a pinch zooms in and moves the map with the fingers")
			var kitchen: Control = map.find_child("KitchenButton", true, false)
			if kitchen:
				await _tap(kitchen)
				await get_tree().process_frame
				await get_tree().process_frame
			check(not is_instance_valid(map) and _main._overlay == null, "the Kitchen button goes back to the kitchen")
	GS.level = level_before
	GS.level = 15
	GS.renovation_unlocked = true
	_main._close_panel(false)
	_main._refresh()
	await _show_events()
	check(_main._events[2]._line.text.ends_with("0/14"), "the renovation event shows the café's steps done")
	if true:
		await _tap(_main._events[2])
		await get_tree().process_frame
		check(_has_title("World") and _main._overlay.find_child("MarketButton", true, false) == null,
				"the renovation event opens the world, with no button to another event")
		var open_cafe: Button = _main._overlay.find_child("Open_algiers_cafe", true, false)
		check(open_cafe != null, "the café can be opened at level 15 once renovation is open")
		if open_cafe:
			await _tap(open_cafe)
			await get_tree().process_frame
			var screen: Control = _main._renovation
			check(screen != null and _main._overlay == null and screen.state_count() == 15,
					"the café opens on its own screen with its 15 pictures")
			if screen:
				var task: Control = screen.find_child("Task0", true, false)
				check(task != null and screen.find_child("Task1", true, false) != null, "the next task waits on the room, the one after it dim")
				GS.coins = GS.stall_reserve() + 1000
				if task:
					await _tap(task)
					await get_tree().process_frame
				var buy: Button = screen.find_child("BuyButton", true, false)
				check(buy != null and buy.text == "100", "tapping the task offers it for 100 coins")
				if buy:
					await _tap(buy)
					await get_tree().process_frame
				check(GS.steps_done("algiers_cafe") == 1 and GS.coins == GS.stall_reserve() + 900 and screen.find_child("Task1", true, false) != null,
						"buying it does the step and the next task comes up")
				var back: Button = screen.find_child("BackButton", true, false)
				if back:
					await _tap(back)
					await get_tree().process_frame
					await get_tree().process_frame
				check(not is_instance_valid(screen) and _has_title("World"), "the back button returns to the world list")
	GS.renovations = {}
	GS.catch_up()
	_main._show_farm()
	await get_tree().process_frame
	check(_has_title("Farm") and _main._overlay.find_child("MapButton", true, false) != null, "the farm panel leads to the farm map")
	GS.farm_tiles = {}
	GS.cash = 0
	GS.level = 1
	_main._show_local_market()
	await get_tree().process_frame
	check(is_instance_valid(_main._market_screen) and _main._market_screen.find_child("ShopButton", true, false) == null,
			"the market stands on its own, with no Shop button")
	if is_instance_valid(_main._market_screen):
		_main._market_screen.close()
		await get_tree().process_frame
	_main._close_panel(false)
	await get_tree().process_frame
	await get_tree().process_frame
	await _tap(_main._shop_button)
	await get_tree().process_frame
	check(_has_title("Shop") and _find_button(_main._overlay, "20") != null, "the shop square opens the shop, with planks for 20")
	_main._close_panel()
	await get_tree().process_frame
	_main._coins_button.pressed.emit()
	await get_tree().process_frame
	check(_has_title("Shop"), "the plus on the coins pill opens the shop")
	_main._close_panel()
	await get_tree().process_frame
	await _tap(_main._workshop_button)
	await get_tree().process_frame
	check(_main._overlay != null and _find_button(_main._overlay, "Stations") != null, "the workshop button opens the workshop")
	var stuck: Array = _main._overlay.find_children("*", "Control", true, false).filter(func(c):
		return not c is BaseButton and not c is ScrollContainer and not c is ScrollBar and c.mouse_filter == Control.MOUSE_FILTER_STOP and _inside_scroll(c))
	check(stuck.is_empty(), "nothing inside a panel's scroll area blocks a finger drag (%s)" % str(stuck.map(func(c): return c.get_class())))
	# The planks' and frames' Merge buttons are off (none to merge); the stalls' one is on
	var merges: Array = _main._overlay.find_children("*", "Button", true, false).filter(func(b): return b.name.begins_with("Upgrade_") and not b.disabled)
	check(merges.size() == 1 and merges[0].text == "Upgrade", "two level 1 fruit stalls show an Upgrade button")
	check(_main._overlay.find_child("MakeFrame", true, false).disabled and _main._overlay.find_child("BuildStall", true, false).disabled,
			"with no planks or frames, Make a frame and Build a stall are off")
	var fruit_count: int = GS.stalls_of("fruit_stall").size()
	if merges.size() == 1:
		await _tap(merges[0])
		await get_tree().process_frame
	check(GS.stalls_of("fruit_stall").size() == fruit_count - 1 and int(GS.stalls_of("fruit_stall")[0]["level"]) == 2,
			"pressing it merges them into a level 2 stall")
	await get_tree().process_frame
	check(dock.tiles.size() == 2, "the dock follows")
	# A stall's menu opens from the workshop's inventory, with one tap, without buying from it
	_close_all_panels()
	_main._show_workshop("inventory")
	await get_tree().process_frame
	var menu_button: BaseButton = _main.find_child("OpenStall", true, false)
	check(menu_button != null, "the inventory lists each stall with a button to open its menu")
	if menu_button:
		var menu_coins := GameState.coins
		var board_before: Array = GameState.board.duplicate()
		menu_button.pressed.emit()
		await get_tree().process_frame
		check(_main._overlay != null and GameState.coins == menu_coins and GameState.board == board_before,
				"one tap opens the stall's menu and buys nothing")
	_close_all_panels()
	_main._show_workshop("stalls")
	await get_tree().process_frame
	# An empty station shows its name; once something is in it, its items show instead
	var tile = null
	for t in _main._grid.tiles:
		if t.uid >= 0 and not GameState.machine_running(GameState.machine(t.uid)) and not GameState.machine_done(GameState.machine(t.uid)):
			tile = t
			break
	check(tile != null, "a station is free to look at")
	if tile:
		var m := GameState.machine(tile.uid)
		var keep: Array = (m["contents"] as Array).duplicate()
		m["contents"] = []
		tile.refresh()
		check(tile._name_label.visible and tile._name_label.text != "", "an empty station shows its name (%s)" % tile._name_label.text)
		m["contents"] = ["apple"]
		tile.refresh()
		check(not tile._name_label.visible, "a station with items in it shows the items, not its name")
		m["contents"] = keep
		tile.refresh()
	# Taking a stall down a level asks first, and says what is lost
	var down: Button = _main._overlay.find_child("LevelDown_fruit_stall", true, false) if _main._overlay else null
	check(down != null, "a level 2 fruit stall offers to go down a level")
	if down:
		await _tap(down)
		await get_tree().process_frame
		check(_has_title("Take a stall down a level?") and int(GS.stalls_of("fruit_stall")[0]["level"]) == 2,
				"pressing it asks first and changes nothing yet")
		var keep: Button = _main._overlay.find_child("KeepLevel", true, false)
		if keep:
			await _tap(keep)
			await get_tree().process_frame
		check(int(GS.stalls_of("fruit_stall")[0]["level"]) == 2, "Keep it keeps the stall's level")
		down = _main._overlay.find_child("LevelDown_fruit_stall", true, false) if _main._overlay else null
		if down:
			await _tap(down)
			await get_tree().process_frame
		var yes: Button = _main._overlay.find_child("ConfirmLevelDown", true, false) if _main._overlay else null
		if yes:
			await _tap(yes)
			await get_tree().process_frame
		check(int(GS.stalls_of("fruit_stall")[0]["level"]) == 1, "Take it down takes it to level 1")
	_close_all_panels()
	check(_no_tooltips(_main), "nothing on the screen shows a tooltip after a drop or a press")

	# The cooking helper: light green behind what the orders need, and the
	# strip under the board names the recipe a tapped item goes into
	_close_all_panels()
	for i in GS.seats.size():
		GS.seats[i] = {"arrive_at": GS.now() + 9999.0}
	GS.seats[0] = {"order": "chicken_soup", "look": 0}
	for i in GS.board.size():
		GS.board[i] = ""
	var steps: Dictionary = GS.order_steps()
	check(steps.get("chicken_soup") == "chicken_soup" and steps.get("soup_vegetables") == "chicken_soup"
			and steps.get("onion") == "soup_vegetables" and steps.get("parsley") == "chicken_soup",
			"order steps follow chicken soup down to the onion (%s)" % str(steps))
	check(not steps.has("apple"), "an apple isn't part of chicken soup")
	GS.board[0] = "onion"
	GS.board[1] = "parsley"
	GS.board[2] = "apple"
	GS.changed.emit()
	await get_tree().process_frame
	check(cells[0].is_helpful() and cells[1].is_helpful() and not cells[2].is_helpful(),
			"the onion and parsley get the light green, the apple doesn't")
	_main._select(0)
	check("soup_vegetables" in _main._info.tokens and "need:potato" in _main._info.tokens and "have:onion" in _main._info.tokens,
			"tapping the onion shows the soup vegetables it goes into, the onion ticked (%s)" % str(_main._info.tokens))
	_main._select(2)
	check(_main._info.tokens == Picto.merge("apple"), "an apple no order needs shows what it merges into")
	_main._select(-1)
	GS.board[3] = "soup_vegetables"
	GS.changed.emit()
	await get_tree().process_frame
	check(not cells[0].is_helpful() and cells[3].is_helpful(), "once the soup vegetables are made, the onion isn't needed for them")
	check(_main._info.get_global_rect().end.y <= _main._grid.get_global_rect().position.y + 12
			and _main._info.get_global_rect().position.y >= cells[cells.size() - 1].get_global_rect().end.y,
			"the helper strip sits between the board and the stations")
	# The bell: big, and a tap anywhere on a ready order's card serves it
	GS.board[4] = "chicken_soup"
	GS.changed.emit()
	await get_tree().process_frame
	var card: Control = _main._cards[0]
	check(card._serve.visible and card._serve.size.x >= 120.0, "a ready order shows a big bell")
	var coins_at_tap: int = GS.coins
	var spot := card.get_global_rect().position + Vector2(60, card.size.y - 50)
	await _mouse(spot, true)
	await _mouse(spot, false)
	await get_tree().process_frame
	check(GS.board[4] == "" and GS.coins > coins_at_tap, "tapping the ready card serves the order")
	var bubbles: Array = _main._fx.find_children("*", "Label", true, false).filter(func(l): return l.text in _main.YUM_WORDS)
	check(bubbles.size() == 1, "the customer says something happy in a speech bubble")
	check(_main._fx.find_children("*", "Control", true, false).all(func(c): return not (c.get_script() == load("res://scripts/glyph.gd") and c.kind == "thumb")),
			"no thumbs-up any more")
	# Sound: effects on the moments that matter, music, and switches in the menu
	var sfx: Node = get_node("/root/Sfx")
	check(sfx._streams.size() == sfx.SOUNDS.size(), "every sound effect is in the game (%d of %d)" % [sfx._streams.size(), sfx.SOUNDS.size()])
	check(sfx._music.stream != null and sfx._music.stream.loop, "the music loops")
	GS.board[10] = "onion"
	GS.board[11] = "onion"
	GS.changed.emit()
	sfx.last_played = ""
	GS.move_item(10, 11)
	check(sfx.last_played == "merge", "merging chimes")
	sfx.last_played = ""
	GS.served.emit(0, 5, 0)
	check(sfx.last_played == "coins", "serving jingles coins")
	sfx.last_played = ""
	GS.sound.emit("pop")
	check(sfx.last_played == "pop", "a stall tap pops")
	for kind in GameData.machines:
		sfx.play("cook_" + str(kind))
		check(sfx.last_played == "cook_" + str(kind), "the %s has its own cooking sound" % kind)
	sfx.play("cook_nothing_yet")
	check(sfx.last_played == "start", "a station without its own sound uses the shared one")
	GS.composted.emit(0)
	check(sfx.last_played == "plop", "composting plops")
	GS.composted.emit(1)
	check(sfx.last_played == "compost_bag", "a full bag of compost has its own sound")
	GS._refuse("No.")
	check(sfx.last_played == "no", "something that can't be done sounds a soft no")
	var bolts_at_sound: int = GS.bolts
	var energy_at_sound: int = GS.energy
	GS.bolts = GS.energy_pack_price()
	GS.buy_energy_pack()
	check(sfx.last_played == "energy", "gaining energy has its own sound")
	GS.bolts = bolts_at_sound
	GS.energy = energy_at_sound
	GS.board[10] = "onion"
	GS.board[11] = ""
	GS.move_item(10, 11)
	check(sfx.last_played == "place", "setting an item down taps")
	GS.board[11] = ""
	var dock_kinds: Array = _main.find_children("*", "Control", true, false).filter(func(c): return c.get_script() == load("res://scripts/stall_dock.gd"))
	if not dock_kinds.is_empty() and dock_kinds[0].kinds.size() > 1:
		sfx.last_played = ""
		dock_kinds[0].show_kind(dock_kinds[0].kind_index + 1, 1)
		check(sfx.last_played == "flip", "turning to another stall flicks")
		dock_kinds[0].show_kind(dock_kinds[0].kind_index - 1, -1, false)
	else:
		check(false, "the stall dock has kinds to turn between")
	_main._show_menu()
	await get_tree().process_frame
	check(_main._music_switch != null and _main._music_switch.text == "Music: On", "the menu has a Music switch, on")
	var music_was: bool = sfx.music_on
	var sounds_was: bool = sfx.sounds_on
	await _tap(_main._music_switch)
	check(not sfx.music_on and not sfx.music_playing() and _main._music_switch.text == "Music: Off", "tapping it turns the music off")
	await _tap(_main._sounds_switch)
	check(not sfx.sounds_on and _main._sounds_switch.text == "Sounds: Off", "and the Sounds switch turns the effects off")
	sfx.set_music(music_was)
	sfx.set_sounds(sounds_was)
	_close_all_panels()
	# The level badge: the number sits on the shield and the XP bar starts behind it
	var holder: Control = _main._badge_holder
	await get_tree().create_timer(0.8).timeout   # let a level change's badge bounce finish
	check(holder.get_global_rect().encloses(_main._level_number.get_global_rect()), "the level number sits inside the badge")
	check(_main._xp_bar.get_global_rect().position.x < holder.get_global_rect().end.x - 30.0, "the XP bar starts behind the badge")


# --- Picture hints -------------------------------------------------------------

const Picto := preload("res://scripts/picto.gd")


func _test_pictures() -> void:
	section("picture hints")
	fresh(1)
	GS.found = {}
	check(GS.seen_state("watermelon") == "next" and GS.seen_state("lemon") == "locked",
			"with nothing found, a chain shows its first item as a shadow and the rest locked")
	GS.board[0] = "watermelon"
	GS.item_added.emit(0)
	check(GS.seen_state("watermelon") == "found" and GS.seen_state("lemon") == "next" and GS.seen_state("apple") == "locked",
			"a watermelon on the board is found, the lemon is the next shadow, the apple stays locked")
	check(Picto.merge("watermelon") == ["watermelon", "+", "watermelon", "=", "shadow:lemon"], "the merge hint shows the next item as a shadow")
	GS.board[1] = "mango"
	GS.item_added.emit(1)
	check(GS.seen_state("apple") == "found" and GS.seen_state("raspberries") == "next", "a higher item counts everything below it as found")
	check(Picto.recipe("carrot_and_apple_salad")[-1] == "carrot_and_apple_salad" and not str(Picto.recipe("carrot_and_apple_salad")).contains("shadow"),
			"a recipe shows in full, even a dish never made")
	var salad: Dictionary = GD.dishes["carrot_and_apple_salad"]
	check(not GS.recipe_known(salad), "the recipe book keeps it locked until its ingredients were all made")
	GS.found["carrot_and_apple_salad"] = true
	GS.found["carrot"] = true
	GS.found["carrot_and_apple_sticks"] = true
	GS.found["lemon"] = true
	check(GS.recipe_known(salad), "once the sticks and the lemon were made, the recipe book shows it")
	check(Picto.merge("lemon") == ["lemon", "+", "lemon", "=", "apple"], "a merge reads lemon + lemon = apple")
	var top: String = GameData.chain_items["fruit"][-1]
	check(Picto.merge(top)[-1] == "no", "the top of a chain reads item + item, crossed out")
	var recipe := Picto.recipe("carrot_and_apple_salad")
	check(recipe.has("station:salad_bowl") and recipe[-1] == "carrot_and_apple_salad"
			and recipe.has("carrot_and_apple_sticks") and recipe.has("lemon"), "a dish's recipe shows its ingredients, the machine and the dish")
	recipe = Picto.recipe("carrot_and_apple_sticks")
	check(recipe.has("station:cutting_board") and recipe.has("carrot") and recipe.has("apple"), "a prep item's recipe too")
	var toasts: Array = []
	var catch := func(text: String): toasts.append(text)
	GS.toast.connect(catch)
	fresh(1)
	GS.board[0] = "lemon"
	GS.board[1] = "carrot"
	GS.seats[0] = {"order": "apple", "look": 0}
	GS.serve(0, 0)
	check(not toasts.is_empty() and "apple" in toasts[-1], "serving the wrong item says in words what the customer wants")
	GS.coins = 0
	GS.energy = 0
	GS.free_tap_at = GS.now() + 999.0
	GS.stall_tap(GS.stalls_of("fruit_stall")[0]["uid"])
	check(toasts[-1].begins_with("Out of energy"), "no energy says so in words")
	GS.toast.disconnect(catch)
	check(not GS.unlocks_at(5).is_empty() and GS.unlocks_at(5)[0] is Array, "level-up news comes as picture lines")
	# Panels: no sentences, only pictures, numbers and the title
	for open in [func(): _main._show_item("carrot"), func(): _main._show_item("carrot_and_apple_salad"),
			func(): _main._show_item("carrot_and_apple_sticks"),
			func(): _main._show_recipes("cutting_board"), func(): _main._show_machine(GS.machines[0]["uid"]),
			func(): _main._show_shop_info(GS.stalls[0]["uid"]), func(): _main._show_shop(), func(): _main._show_farm(), func(): _main._show_world(),
			func(): _main._show_workshop("machines")]:
		open.call()
		await get_tree().process_frame
		check(_longest_words(_main._overlay) <= 4, "a panel has no sentences (%d words: %s)" % [_longest_words(_main._overlay), _wordiest(_main._overlay)])
		_main._close_panel(false)
	_main._info.show_item("apple")
	check(_longest_words(_main._info) <= 1, "the info ribbon shows pictures, not words")
	# Linked panels: a dish's ingredient opens that item, Back returns to the dish
	_main._show_item("carrot_and_apple_salad")
	await get_tree().create_timer(0.4).timeout
	var dish_title: String = _panel_title()
	var lemon_tile: Control = _tile_with(_main._overlay, "lemon")
	check(lemon_tile != null, "the salad's panel shows the lemon as a tile")
	if lemon_tile:
		await _tap(lemon_tile)
		await get_tree().create_timer(0.4).timeout
		check(_panel_title() == "Lemon", "tapping the lemon opens the lemon's panel, got %s" % _panel_title())
		var back: Button = _main._overlay.find_child("Back", true, false)
		check(back != null, "a linked panel has a Back button")
		if back:
			await _tap(back)
			await get_tree().create_timer(0.4).timeout
			check(_panel_title() == dish_title, "Back returns to the salad")
	_main._close_panel(false)
	_main._nav_stack.clear()


func _inside_scroll(node: Node) -> bool:
	var p := node.get_parent()
	while p:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


## True when the open panel's ribbon says `text`.
func _has_title(text: String) -> bool:
	if _main._overlay == null:
		return false
	return _main._overlay.find_children("*", "Label", true, false).any(func(l): return l.text == text and (l.uppercase or l.get_theme_font_size("font_size") >= 46))


func _panel_title() -> String:
	if _main._overlay == null:
		return ""
	for label in _main._overlay.find_children("*", "Label", true, false):
		if label.get_theme_font_size("font_size") >= 46:
			return label.text
	return ""


## The tile in `node` whose picture is the item `id`.
func _tile_with(node: Node, id: String) -> Control:
	var tex := GameData.texture(id)
	for pic in node.find_children("*", "TextureRect", true, false):
		if pic.texture == tex and pic.get_parent() is PanelContainer and pic.get_parent().custom_minimum_size.x >= 150.0:
			return pic.get_parent()
	return null


func _wordiest(node: Node) -> String:
	var best := ""
	for label in node.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.split(" ", false).size() > best.split(" ", false).size():
			best = label.text
	return best


## The most words in any label under `node`, not counting the panel title.
func _longest_words(node: Node, skip_first := true) -> int:
	var most := 0
	var labels: Array = node.find_children("*", "Label", true, false)
	for label in labels:
		if skip_first and label.get_parent() is PanelContainer and label.get_parent().get_parent() is Control \
				and label.get_theme_font_size("font_size") >= 40:
			continue   # the title on the ribbon
		if label.visible and label.is_visible_in_tree():
			most = maxi(most, label.text.strip_edges().split(" ", false).size())
	return most


# --- The first-sale guide ------------------------------------------------------

func _fruit_uid() -> int:
	return int(GS.stalls_of("fruit_stall")[0]["uid"])


func _test_guide_rules() -> void:
	section("guide rules")
	fresh(1)
	check(not GS.guide_done, "a new game hasn't had the guide yet")
	GS.coins = 0
	GS.energy = 0
	for i in GS.seats.size():
		GS.seats[i] = {"order": "lemon" if i % 2 == 0 else "carrot", "look": i}
	var orders_before: Array = GS.seats.map(func(seat): return seat["order"])
	check(GS.guide_start(), "the guide starts on an empty board")
	check(GS.seats.size() == 7 and GS.order_of(0) == "carrot_and_apple_salad",
			"the guide adds a 7th customer at the front, who wants the salad")
	check(GS.seats.slice(1).map(func(seat): return seat["order"]) == orders_before,
			"the waiting customers keep their orders")
	check(GS.guide_practice, "with no coins or energy the guide is a practice round")
	GS.stall_tap(_fruit_uid())
	check(GS.board.count("") == GS.cell_count(), "a stall drops nothing before its turn in the guide")
	GS.guide_give("fruit_stall", ["lemon", "lemon", "lemon"])
	for k in 3:
		GS.stall_tap(_fruit_uid())
	check(count_on_board("lemon") == 3 and GS.coins == 0 and GS.energy == 0,
			"in a practice round the guide pays for the stall taps")
	GS.stall_tap(_fruit_uid())
	check(count_on_board("lemon") == 3, "the stall stops once the guide's items are out")
	GS.dismiss(0)
	check(GS.order_of(0) == "carrot_and_apple_salad", "the guide's customer can't be sent away")
	GS.board[30] = "carrot_and_apple_salad"
	GS.serve(0, 30)
	check(GS.coins == 0 and GS.xp == 0 and GS.level == 1, "a practice sale earns no coins and no XP")
	check(GS.seats.size() == 6 and GS.seats.map(func(seat): return seat["order"]) == orders_before,
			"the guide's customer leaves and the row is back to its 6 customers")
	GS.guide_end()
	check(GS.seats.size() == 6, "ending the guide after the sale removes no one else")

	fresh(1)
	GS.free_tap_at = GS.now() + 999.0
	for i in GS.seats.size():
		GS.seats[i] = {"order": "lemon", "look": i}
	GS.guide_start()
	check(not GS.guide_practice, "with enough coins and energy the guide is a real sale")
	GS.guide_give("fruit_stall", ["lemon"])
	GS.stall_tap(_fruit_uid())
	check(GS.coins == 1000 and GS.energy == 99 and count_on_board("lemon") == 1, "a guide tap at the level 1 fruit stall costs 1 energy and no coins")
	GS.board[30] = "carrot_and_apple_salad"
	GS.serve(0, 30)
	check(GS.coins >= 997 + GD.order_price("carrot_and_apple_salad") and (GS.xp > 0 or GS.level > 1),
			"the real sale pays coins and XP")
	GS.guide_end()
	check(GS.seats.size() == 6, "6 customers after the guide")

	fresh(1)
	for i in GS.seats.size():
		GS.seats[i] = {"order": "lemon", "look": i}
	GS.guide_start()
	GS.guide_end()
	check(GS.seats.size() == 6 and GS.order_of(0) == "lemon" and GS.guide_seat == -1,
			"skipping the guide removes its customer and nobody else")
	GS.guide_start()
	GS.save_game()
	GS.load_game()
	check(GS.seats.size() == 6 and GS.order_of(0) == "lemon", "a guide customer saved mid-guide isn't loaded back")
	GS.guide_end()
	check(GS.guide_done and GS.guide_drops.is_empty() and GS.guide_seat == -1, "ending the guide goes back to normal play")
	GS.energy = 10
	GS.coins = 10
	GS.free_tap_at = GS.now() + 999.0
	GS.stall_tap(_fruit_uid())
	check(GS.coins == 10 and GS.energy == 9, "after the guide a level 1 fruit stall tap costs 1 energy and no coins")
	GS.save_game()
	GS.guide_done = false
	GS.load_game()
	check(GS.guide_done, "finishing the guide is saved")

	# Room: what is in the guide's machines comes back first, and a full board waits
	fresh(1)
	GS.machines[0]["contents"] = ["apple"]
	GS.machines[1]["recipe"] = "carrot_and_apple_salad"
	GS.machines[1]["end"] = GS.now() - 1.0
	check(GS.guide_start() and GS.machines[0]["contents"].is_empty() and GS.machines[1]["recipe"] == ""
			and count_on_board("apple") == 1 and count_on_board("carrot_and_apple_salad") == 1,
			"starting the guide clears its machines onto the board")
	GS.guide_end()
	fresh(1)
	for i in GS.open_cells:
		GS.board[i] = "watermelon" if i % 2 == 0 else "onion"
	GS.board[0] = ""
	GS.board[1] = ""
	check(GS.guide_room_missing() == 1 and not GS.guide_start(), "the guide waits for 3 free cells")
	check(GS.guide_seat == -1 and GS.guide_drops.is_empty(), "a guide that couldn't start leaves the game alone")
	GS.new_game()
	check(not GS.guide_done, "a new game gets the guide again")


func _guide_step() -> int:
	return _main._guide.step if is_instance_valid(_main._guide) else -1


func _test_guide() -> void:
	section("guide on the screen")
	_main.queue_free()
	_close_all_panels()
	await get_tree().process_frame
	fresh(1)
	GS.guide_done = false
	GS.coins = 0
	GS.energy = 0
	for i in GS.seats.size():
		GS.seats[i] = {"order": "lemon", "look": i}
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	for k in 4:
		await get_tree().process_frame
	var guide: Control = _main._guide
	check(is_instance_valid(guide) and guide.step == 0, "a new player gets the guide by itself")
	check(guide.practice and guide._card_text.text.contains("practice"), "with no coins or energy the welcome says it is a practice sale")
	check(_main._cards[6].visible and GS.order_of(0) == "carrot_and_apple_salad", "the guide's customer joins as a 7th card at the front")
	var cells: Array = _main._cells
	var dock: Control = _main._stall_dock
	var board_tile: Control = _main._grid.tiles[0]
	var bowl_tile: Control = _main._grid.tiles[1]
	var board_m: Dictionary = GS.machines[0]
	var bowl_m: Dictionary = GS.machines[1]
	var guest: Control = _main._cards[0]

	await _tap(dock)
	check(GS.board.count("") == GS.cell_count(), "the stall can't be tapped behind the welcome card")
	await _tap(guide._next)
	check(_guide_step() == 1, "Let's go moves on to the customer")
	await _tap(guide._next)
	check(_guide_step() == 2 and dock.current_kind() == "fruit_stall", "next, the Fruit stall is showing")
	await _swipe_x(dock, -90.0)
	check(dock.current_kind() == "fruit_stall", "the stalls can't be swiped before that step")
	for k in 3:
		await _tap(dock.current_tile())
	check(count_on_board("lemon") == 3 and GS.coins == 0 and GS.energy == 0,
			"three free taps on the Fruit stall give three lemons, with no coins or energy")
	await get_tree().process_frame
	check(_guide_step() == 3, "then the merge step")
	var lemons: Array = []
	for i in GS.cell_count():
		if GS.board[i] == "lemon":
			lemons.append(i)
	await _drag(cells[lemons[0]], _main._bin)
	check(count_on_board("lemon") == 3, "a lemon can't go in the compost bin during the guide")
	var empty: int = GS.board.find("")
	await _drag(cells[lemons[0]], cells[empty])
	check(GS.board[empty] == "", "a lemon can't be moved outside the lit cells")
	await _drag(cells[lemons[0]], cells[lemons[1]])
	check(count_on_board("apple") == 1 and count_on_board("lemon") == 1, "dragging lemon onto lemon makes an apple")
	await get_tree().process_frame
	check(_guide_step() == 4, "then the swipe step")
	await _swipe_x(dock, -90.0)
	await get_tree().process_frame
	check(dock.current_kind() == "vegetable_stall" and _guide_step() == 5, "swiping sideways shows the Vegetable stall")
	await _tap(dock.current_tile())
	check(count_on_board("carrot") == 1 and GS.energy == 0, "a free tap on the Vegetable stall gives a carrot")
	await get_tree().process_frame
	check(_guide_step() == 6, "then the machines explained")
	await _tap(board_tile)
	check(_main._overlay == null, "the cutting board doesn't open while it is being explained")
	await _tap(guide._next)
	check(_guide_step() == 7, "then the cutting step")
	await _drag(cells[GS.board.find("apple")], board_tile)
	check(board_m["contents"] == ["apple"], "the apple goes on the cutting board")
	await _drag(cells[GS.board.find("carrot")], board_tile)
	await get_tree().process_frame
	check(_guide_step() == 8, "then the start step")
	await _tap(board_tile)
	await get_tree().process_frame
	check(GS.machine_running(board_m) and _guide_step() == 9, "tapping play starts the cutting board")
	await _tap(board_tile)
	check(_main._overlay == null or true, "waiting")
	_main._close_panel(false)
	finish(board_m["uid"])
	await get_tree().process_frame
	await get_tree().process_frame
	await _tap(board_tile)
	await get_tree().process_frame
	check(count_on_board("carrot_and_apple_sticks") == 1 and _guide_step() == 10, "tapping the finished board brings the plate")
	await _drag(cells[GS.board.find("carrot_and_apple_sticks")], bowl_tile)
	await _drag(cells[GS.board.find("lemon")], bowl_tile)
	await get_tree().process_frame
	check(bowl_m["contents"].size() == 2 and _guide_step() == 11, "the plate and the lemon go in the salad bowl")
	await _tap(bowl_tile)
	check(GS.machine_running(bowl_m), "tapping play starts the salad bowl")
	finish(bowl_m["uid"])
	await get_tree().process_frame
	await get_tree().process_frame
	await _tap(bowl_tile)
	await get_tree().process_frame
	check(count_on_board("carrot_and_apple_salad") == 1 and _guide_step() == 12, "tapping the finished bowl brings the salad")
	var coins_before: int = GS.coins
	await _drag(cells[GS.board.find("carrot_and_apple_salad")], _main._cards[1])
	check(count_on_board("carrot_and_apple_salad") == 1, "the salad can't go to another customer")
	await _drag(cells[GS.board.find("carrot_and_apple_salad")], guest)
	await get_tree().process_frame
	check(GS.coins == coins_before and GS.xp == 0 and count_on_board("carrot_and_apple_salad") == 0,
			"serving the salad ends the practice sale, which earns nothing")
	check(not is_instance_valid(_main._guide) and GS.guide_done, "the guide ends after the sale")
	check(_main._overlay != null and _main._panel_queue.is_empty(), "the end panel shows, with no level-up after a practice sale")
	await get_tree().process_frame
	check(GS.seats.size() == 6 and GS.seats.all(func(seat): return seat.get("order", "") == "lemon"),
			"the waiting customers are back in the row with their own orders")
	check(not _main._cards[6].visible, "the 7th card hides again")
	check(not dock.locked and not _main._grid.locked, "the stalls can be swiped again")
	_close_all_panels()
	await get_tree().process_frame

	# Replay from the menu, then skip it
	_main._show_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var replay := _find_button(_main._overlay, "Play the guide")
	check(replay != null, "the menu has Play the guide")
	if replay:
		await _tap(replay)
		await get_tree().process_frame
	check(is_instance_valid(_main._guide) and _main._overlay == null, "Play the guide starts it again")
	if is_instance_valid(_main._guide):
		var g: Control = _main._guide
		await get_tree().process_frame
		await _tap(g._next)
		await _tap(g._next)
		await _tap(dock.current_tile())
		check(count_on_board("lemon") == 1, "the practice round's first tap gives a lemon")
		await _tap(_main._guide._skip)
		await get_tree().process_frame
	check(not is_instance_valid(_main._guide) and GS.guide_done and GS.guide_drops.is_empty(), "Skip guide ends it")
	check(count_on_board("lemon") == 0, "skipping a practice round takes back what the guide paid for")
	check(GS.seats.size() == 6, "skipping removes the guide's customer")
	GS.energy = 50
	GS.coins = 50
	GS.free_tap_at = GS.now() + 999.0
	dock.show_kind_id("fruit_stall")
	await get_tree().process_frame
	var empty_before: int = GS.board.count("")
	await _tap(dock.current_tile())
	check(GS.board.count("") == empty_before - 1 and GS.energy == 49, "after skipping, the stall sells as usual")

	for i in GS.open_cells:
		GS.board[i] = "watermelon" if i % 2 == 0 else "onion"
	GS.changed.emit()
	check(not _main.start_guide() and not is_instance_valid(_main._guide), "a full board doesn't start the guide")
	check(_no_tooltips(_main), "nothing shows a tooltip")


# --- The guided start's later lessons -------------------------------------------

func _test_lesson_rules() -> void:
	section("lesson rules")
	GS.new_game()
	check(GS.lessons.is_empty() and not GS.lesson_done("rewards"), "a new game has had no lessons")
	GS.finish_lesson("rewards")
	check(GS.lesson_done("rewards") and not GS.lesson_done("own_order"), "a lesson counts as done once finished")
	GS.save_game()
	GS.lessons = {}
	GS.load_game()
	check(GS.lesson_done("rewards") and not GS.lesson_done("own_order"), "lessons done come back after a load")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GS.save_path))
	data.erase("lessons")
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	GS.load_game()
	check(GS.lesson_done("rewards") and GS.lesson_done("own_order") and not GS.lesson_done("hints_off"),
			"a save from before the lessons skips the early ones but keeps hints on")


func _test_hints() -> void:
	section("first levels' hints")
	if _main and is_instance_valid(_main):
		_close_all_panels()
		_main.queue_free()
	await get_tree().process_frame
	fresh(1)
	GS.guide_done = true
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	for k in 4:
		await get_tree().process_frame
	var hints: Control = _main._hints
	var card: Control = hints.find_child("YourTurn", true, false)
	check(card != null, "after the guide a Your turn card asks for an order on their own")
	check(hints.hint.is_empty(), "no hint shows while the card is up")
	if card:
		await _tap(card.find_child("Okay", true, false))
		await get_tree().process_frame
	check(hints.find_child("YourTurn", true, false) == null and not GS.lesson_done("own_order"),
			"Okay closes the card and the lesson waits for a sale")
	# Nothing on the board: after 10 seconds with no progress, the hint points at a stall
	hints.idle = 11.0
	hints.quiet = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	check(not hints.hint.is_empty() and ["tap", "swipe"].has(hints.hint["kind"]) and hints.hint["from"] == _main._stall_dock,
			"after a while with no progress, a hint points at the stall: %s" % [hints.hint])
	await _mouse(_point(_main._cells[40]), true)
	await _mouse(_point(_main._cells[40]), false)
	check(hints.hint.is_empty() and hints.idle >= 10.0 and hints.quiet > 0.0,
			"a touch hides the hint but isn't progress: it comes back a few seconds later")
	hints.quiet = 0.0
	await get_tree().process_frame
	await get_tree().process_frame
	check(not hints.hint.is_empty(), "with still no progress, the hint shows again")
	GS.board[30] = "onion"
	GS.board[31] = "onion"
	GS.move_item(30, 31)
	await get_tree().process_frame
	check(hints.hint.is_empty() and hints.idle < 1.0, "a merge is progress: the hint goes and the wait starts again")
	GS.board[31] = ""
	# Toward an apple with one lemon and two watermelons: merge the watermelons, don't buy
	set_batch(["apple"])
	GS.board[10] = "lemon"
	GS.board[12] = "watermelon"
	GS.board[14] = "watermelon"
	GS._changed()
	var toward: Dictionary = hints.pick_hint()
	check(toward.get("kind", "") == "drag" and toward.get("from") == 12 and toward.get("to") == 14,
			"short of an apple, the hint merges two watermelons into a second lemon: %s" % [toward])
	GS.board[10] = ""
	GS.board[12] = ""
	GS.board[14] = ""
	# A full board with a finished station: never "collect", make room instead
	var bowl: Dictionary = GS.machines_of("salad_bowl")[0]
	bowl["contents"] = ["carrot_and_apple_sticks", "lemon"]
	bowl["recipe"] = "carrot_and_apple_salad"
	bowl["end"] = GS.now() - 1.0
	var fill := ["parsley", "onion"]
	for i in GS.open_cells:
		GS.board[i] = fill[i % 2]
	GS._changed()
	var full: Dictionary = hints.pick_hint()
	check(full.get("kind", "") == "drag" and full.get("from") is int and full.get("to") is int \
			and GS.board[full["from"]] == GS.board[full["to"]],
			"on a full board the hint merges a pair instead of collecting: %s" % [full])
	var tops := []
	for chain in GD.chain_items:
		tops.append(GD.chain_items[chain][-1])
	for i in GS.open_cells:
		GS.board[i] = tops[i % tops.size()] if i < tops.size() else ["mango", "raspberries"][i % 2]
	# no pairs that can merge: top-tier items only
	for i in GS.open_cells:
		GS.board[i] = tops[i % tops.size()]
	GS._changed()
	full = hints.pick_hint()
	check(full.get("kind", "") == "drag" and full.get("to") == _main._bin,
			"with nothing to merge, the hint drops an unneeded item in the compost bin: %s" % [full])
	bowl["contents"] = []
	bowl["recipe"] = ""
	GS.board.fill("")
	GS._changed()
	# A customer whose order is on the board: the hint points at their card
	GS.seats[0] = {"order": "apple", "look": 0}
	GS.board[5] = "apple"
	GS._changed()
	await get_tree().process_frame
	var pick: Dictionary = hints.pick_hint()
	check(pick.get("kind", "") == "tap" and pick.get("from") == _main._cards[0], "with an order on the board, the hint says to serve it")
	# Two lemons and an order for an apple: merge them
	GS.board[5] = ""
	GS.board[6] = "lemon"
	GS.board[7] = "lemon"
	set_batch(["apple"])
	GS._changed()
	pick = hints.pick_hint()
	check(pick.get("kind", "") == "drag" and pick.get("from") == 6 and pick.get("to") == 7,
			"with two lemons and an apple wanted, the hint says to merge them: %s" % [pick])
	# Their own sale finishes the lesson
	GS.board[6] = ""
	GS.board[7] = ""
	GS.board[5] = "apple"
	GS.serve(0, 5)
	await get_tree().process_frame
	check(GS.lesson_done("own_order"), "a sale on their own finishes the lesson")
	# Level 3: no more hints
	GS.level = 3
	hints.idle = 11.0
	await get_tree().process_frame
	check(hints.hint.is_empty() and not hints.active(), "hints stop at level 3")
	# The level 2 panel explains the gifts and its Claim finishes the rewards lesson
	fresh(1)
	GS.guide_done = true
	GS.lessons = {"own_order": true}
	level_up()
	await get_tree().process_frame
	check(_main._overlay != null and _main._overlay.find_child("RewardsTip", true, false) != null,
			"the level 2 panel explains the gifts")
	var claim: Button = _main._overlay.find_child("ClaimRewards", true, false) if _main._overlay else null
	if claim:
		claim.pressed.emit()
	await get_tree().process_frame
	check(GS.lesson_done("rewards") and GS.rewards.is_empty(), "Claim takes the gifts and finishes the rewards lesson")
	level_up()
	await get_tree().process_frame
	check(_main._overlay == null or _main._overlay.find_child("RewardsTip", true, false) == null,
			"later level panels don't repeat it")
	_close_all_panels()
	# The No hints button turns them off for good
	fresh(1)
	GS.guide_done = true
	_main.queue_free()
	await get_tree().process_frame
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	for k in 4:
		await get_tree().process_frame
	var off: Control = _main._hints.find_child("NoHints", true, false)
	check(off != null, "the Your turn card has a No hints button")
	if off:
		await _tap(off)
		await get_tree().process_frame
	check(GS.lesson_done("hints_off") and not _main._hints.active(), "No hints turns the hints off")
	await _test_farm_lesson()


func _test_farm_lesson() -> void:
	section("first harvest lesson")
	_close_all_panels()
	_main.queue_free()
	await get_tree().process_frame
	fresh(3)
	GS.guide_done = true
	GS.lessons = {"rewards": true, "own_order": true}
	GS._open_farm()
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	for k in 4:
		await get_tree().process_frame
	var card: Control = _main._hints.find_child("FarmOpen", true, false)
	check(card != null, "at level 3 a card says the farm is open")
	if card == null:
		return
	await _tap(card.find_child("GoFarm", true, false))
	for k in 4:
		await get_tree().process_frame
	var map: Control = _main._farm_map
	check(is_instance_valid(map), "Go to the farm opens the farm")
	if not is_instance_valid(map):
		return
	var lesson: Control = map.find_child("FarmLesson", true, false)
	check(lesson != null and lesson.step == "plant" and GS.tile_state(lesson.cell) == "empty",
			"the lesson starts on an empty soil tile")
	if lesson == null:
		return
	check(lesson.target() != null, "an arrow points at the soil")
	map.view.press_cell(lesson.cell)
	await get_tree().process_frame
	var plant: Button = map.find_child("Plant_carrot", true, false)
	check(plant != null, "tapping the soil opens the seeds")
	check(lesson.target() != null and plant != null and lesson.target().distance_to(lesson._local(plant.get_global_rect().get_center())) < 1.0,
			"the arrow moves to the carrots")
	if plant:
		plant.pressed.emit()
	await get_tree().process_frame
	check(lesson.step == "grow" and GS.tile_left(lesson.cell) <= 6, "planting starts a crop that grows in a few seconds")
	GS.farm_tiles[lesson.cell]["end"] = GS.now() - 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	check(lesson.step == "harvest", "once ripe, the lesson says to harvest")
	map.set_tool("")
	map.view.press_cell(lesson.cell)
	await get_tree().process_frame
	check(lesson.step == "done" and GS.tile_state(lesson.cell) == "empty", "a tap harvests and the lesson says well done")
	await _tap(lesson.find_child("GotIt", true, false))
	await get_tree().process_frame
	check(GS.lesson_done("first_harvest") and not is_instance_valid(lesson), "Got it ends the lesson for good")
	map.close()
	await get_tree().process_frame
	_main._farm_map = null
	await get_tree().process_frame
	check(_main._hints.find_child("FarmOpen", true, false) == null, "the farm card doesn't come back")


func _close_all_panels() -> void:
	if _main and is_instance_valid(_main) and _main.is_inside_tree():
		_main._panel_queue.clear()
		_main._close_panel(false)


func _find_button(node: Node, text: String) -> Button:
	if node == null:
		return null
	for child in node.get_children():
		if child is Button and child.text == text:
			return child
		var found := _find_button(child, text)
		if found:
			return found
	return null


func _find_close(node: Node) -> Control:
	for child in node.get_children():
		if child is TextureButton and child.texture_normal and (child.texture_normal.resource_path.ends_with("button_close.png") or child.texture_normal.resource_path.ends_with("close_red.png")):
			return child
		var found := _find_close(child)
		if found:
			return found
	return null


func _no_tooltips(node: Node) -> bool:
	if node is Control and node.tooltip_text != "":
		return false
	for child in node.get_children():
		if not _no_tooltips(child):
			return false
	return true


func _point(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


var _last_mouse := Vector2.ZERO


func _mouse(pos: Vector2, pressed: Variant = null) -> void:
	var event: InputEvent
	if pressed == null:
		event = InputEventMouseMotion.new()
		event.button_mask = MOUSE_BUTTON_MASK_LEFT
		event.relative = pos - _last_mouse  # Godot starts a drag from the summed movement
	else:
		event = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = pos
	event.global_position = pos
	_last_mouse = pos
	get_viewport().push_input(event, true)
	await get_tree().process_frame


func _drag(from: Control, to: Control) -> void:
	var a := _point(from)
	var b := _point(to)
	await _mouse(a, true)
	for k in range(1, 9):
		await _mouse(a.lerp(b, k / 8.0))
	await _mouse(b, false)
	await get_tree().process_frame


## Press on a control, hold a moment (long enough to pick up a station), drag and let go.
func _hold_drag(from: Control, to: Control) -> void:
	var a := _point(from)
	var b := _point(to)
	await _mouse(a, true)
	await get_tree().create_timer(0.4).timeout
	for k in range(1, 9):
		await _mouse(a.lerp(b, k / 8.0))
	await _mouse(b, false)
	await get_tree().process_frame


## Press on a control, move up (negative dy) or down, and let go.
func _swipe(control: Control, dy: float) -> void:
	var a := _point(control)
	await _mouse(a, true)
	for k in range(1, 7):
		await _mouse(a + Vector2(0, dy * k / 6.0))
	await _mouse(a + Vector2(0, dy), false)
	await get_tree().create_timer(0.35).timeout


## Press on a control, move left (negative dx) or right, and let go.
func _swipe_x(control: Control, dx: float) -> void:
	var a := _point(control)
	await _mouse(a, true)
	for k in range(1, 7):
		await _mouse(a + Vector2(dx * k / 6.0, 0))
	await _mouse(a + Vector2(dx, 0), false)
	await get_tree().create_timer(0.35).timeout


func _tap_at(control: Control, local: Vector2) -> void:
	await _mouse(control.global_position + local, true)
	await _mouse(control.global_position + local, false)


func _tap(control: Control) -> void:
	await _mouse(_point(control), true)
	await _mouse(_point(control), false)
