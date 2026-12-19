extends Node
## Headless checks for the first playable version. Run from the project folder:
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
	_test_salads()
	_test_customers()
	_test_shop()
	_test_orders()
	_test_compost()
	_test_save_load()
	_test_guide_rules()
	await _test_screen()
	await _test_pictures()
	await _test_guide()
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


func count_on_board(id: String) -> int:
	return GS.board.count(id)


# --- Data ------------------------------------------------------------------

func _test_data() -> void:
	section("data")
	for id in GD.dishes:
		for ingredient in GD.dishes[id]["ingredients"]:
			check(GD.items.has(ingredient), "%s uses unknown item %s" % [id, ingredient])
	var v1_dishes: Array = []
	for dish in GD.recipes_for_station("cutting_board"):
		if int(dish["unlock_level"]) <= 9:
			v1_dishes.append(dish["id"])
	check(v1_dishes == ["carrot_and_apple_salad", "cabbage_and_lemon_slaw",
			"watermelon_and_tomato_salad", "fresh_tomato_salsa"], "four v1 salads, got %s" % [v1_dishes])
	for id in v1_dishes:
		check(GD.has_art(id), "art for " + id)
	for chain in ["fruit", "vegetables"]:
		check(GD.chain_items[chain].size() == 8, chain + " has 8 tiers")
		for id in GD.chain_items[chain]:
			check(GD.has_art(id), "art for " + id)
	for shop in ["fruit_stall", "vegetable_stall"]:
		check(GD.has_art(shop), "art for the " + shop)
	check(GD.shops["fruit_stall"]["chains"] == ["fruit"], "the fruit stall sells only fruit")
	check(GD.shops["vegetable_stall"]["chains"] == ["vegetables"], "the vegetable stall sells only vegetables")
	check(not GD.shops.has("greengrocer"), "the Greengrocer is split into two stalls")
	check(GD.has_art("cutting_board"), "art for the cutting board")
	for shop in ["fruit_stall", "vegetable_stall"]:
		check(GD.shop_tap_price(shop) == 3, "%s tap costs 3, got %d" % [shop, GD.shop_tap_price(shop)])
	for level in range(1, 10):
		var odds: Array = GD.drop_odds("fruit", level)
		var total := 0.0
		for p in odds:
			total += float(p)
		check(absf(total - 1.0) < 0.001, "drop odds add to 1 at shop level %d" % level)


# --- Merging ---------------------------------------------------------------

func _test_merging() -> void:
	section("merging")
	fresh()
	GS.board[0] = "onion"
	GS.board[1] = "onion"
	GS.move_item(0, 1)
	check(GS.board[1] == "carrot" and GS.board[0] == "", "two onions make a carrot")

	# Walk a whole chain from tier 1 to the top.
	for chain in ["fruit", "vegetables"]:
		var list: Array = GD.chain_items[chain]
		for t in range(list.size() - 1):
			GS.board[10] = list[t]
			GS.board[11] = list[t]
			GS.move_item(10, 11)
			check(GS.board[11] == list[t + 1] and GS.board[10] == "",
					"%s + %s make %s" % [list[t], list[t], list[t + 1]])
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
	GS.board[5] = "carrot_and_apple_salad"
	GS.board[6] = "carrot_and_apple_salad"
	GS.move_item(5, 6)
	check(count_on_board("carrot_and_apple_salad") == 2, "dishes don't merge")
	GS.board[48] = "onion"
	GS.board[49] = "onion"
	GS.move_item(48, 49)
	check(GS.board[48] == "onion" and GS.board[49] == "onion", "locked cells take nothing")


# --- The four salads -------------------------------------------------------

func _test_salads() -> void:
	section("salads")
	for dish in GD.recipes_for_station("cutting_board"):
		if int(dish["unlock_level"]) > 9:
			continue
		var ingredients: Array = dish["ingredients"]
		for order in [ingredients, [ingredients[1], ingredients[0]]]:
			fresh(int(dish["unlock_level"]))
			GS.board[0] = order[0]
			GS.board[1] = order[1]
			GS.station_drop("cutting_board", 0)
			check(GS.board[0] == "", "%s taken by the cutting board" % order[0])
			check(count_on_board(dish["id"]) == 0, "%s not made from one ingredient" % dish["id"])
			GS.station_drop("cutting_board", 1)
			check(count_on_board(dish["id"]) == 1, "%s made from %s then %s" % [dish["id"], order[0], order[1]])
			check(GS.station_slots["cutting_board"].is_empty(), "cutting board empties after %s" % dish["id"])
			check(count_on_board(order[0]) + count_on_board(order[1]) == 0, "ingredients used up for %s" % dish["id"])

		# One level too low: the recipe is refused and the item stays on the board.
		if int(dish["unlock_level"]) > 1:
			fresh(int(dish["unlock_level"]) - 1)
			GS.board[0] = ingredients[0]
			GS.board[1] = ingredients[1]
			GS.station_drop("cutting_board", 0)
			GS.station_drop("cutting_board", 1)
			check(count_on_board(dish["id"]) == 0, "%s locked below level %d" % [dish["id"], dish["unlock_level"]])

	# Things that are no step to any recipe stay on the board.
	fresh(9)
	GS.board[0] = "onion"
	GS.station_drop("cutting_board", 0)
	check(GS.board[0] == "onion", "onion refused by the cutting board")
	GS.board[1] = "carrot_and_apple_salad"
	GS.station_drop("cutting_board", 1)
	check(GS.board[1] == "carrot_and_apple_salad", "a dish can't go back on the cutting board")
	GS.board[2] = "carrot"
	GS.board[3] = "lemon"
	GS.station_drop("cutting_board", 2)
	GS.station_drop("cutting_board", 3)
	check(GS.board[3] == "lemon", "carrot and lemon is no recipe, lemon refused")
	GS.station_take_back("cutting_board", "vegetables")
	check(GS.station_slots["cutting_board"].is_empty() and count_on_board("carrot") == 1, "tap takes the carrot back")
	GS.board[4] = "carrot"
	GS.station_drop("cutting_board", 4)
	GS.board[5] = "cabbage"
	GS.station_drop("cutting_board", 5)
	check(GS.board[5] == "cabbage", "second vegetable refused while one waits")


# --- Customers -------------------------------------------------------------

func _test_customers() -> void:
	section("customers")
	fresh()
	GS.coins = 100
	GS.seats[0] = {"order": "cabbage", "look": 1}
	GS.board[0] = "carrot"
	GS.serve(0, 0)
	check(GS.board[0] == "carrot" and GS.order_of(0) == "cabbage", "wrong item refused")
	GS.board[1] = "cabbage"
	var price: int = GD.order_price("cabbage")
	check(price == 13, "cabbage pays 150%% of 8.82 = 13, got %d" % price)
	GS.serve(0, 1)
	check(GS.board[1] == "", "served item leaves the board")
	check(GS.coins == 100 + price, "coins paid: %d" % GS.coins)
	check(GS.order_of(0) == "", "seat empties after serving")
	check(GS.level == 1 and GS.xp == price, "XP gained: %d" % GS.xp)
	check(float(GS.seats[0].get("arrive_at", 0)) > GS.now(), "next customer is on the way")
	GS.seats[0]["arrive_at"] = GS.now() - 1.0
	GS.catch_up()
	check(GS.order_of(0) != "", "next customer sits down")

	fresh()
	GS.seats[1] = {"order": "carrot_and_apple_salad", "look": 2}
	GS.board[7] = "carrot_and_apple_salad"
	var coins_before: int = GS.coins
	var energy_before: int = GS.energy
	GS.serve(1, 7)
	# 39 XP: 15 for level 2, 24 of 25 towards level 3.
	check(GS.coins == coins_before + 39 + 20, "salad pays 39 plus the level 2 gift of 20, got %d" % (GS.coins - coins_before))
	check(GS.level == 2 and GS.xp == 24, "salad's 39 XP gives level 2 and 24 XP, got level %d xp %d" % [GS.level, GS.xp])
	check(GS.energy == energy_before + 20, "level gift of 20 energy")

	# Serving moves the customers after the served one a seat left.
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
	check(GS.seats.size() == 6 and float(GS.seats[2].get("arrive_at", 0)) > GS.now() and float(GS.seats[2]["arrive_at"]) < GS.now() + 9000.0,
			"the next guest is coming to the first empty seat")
	GS.dismiss(0)
	check(GS.order_of(0) == "lemon" and GS.order_of(1) == "", "sending a customer away moves the rest left too")

	# Organize groups matching items without merging or losing any.
	fresh()
	GS.board[40] = "onion"
	GS.board[3] = "carrot_and_apple_salad"
	GS.board[17] = "lemon"
	GS.board[25] = "onion"
	GS.board[9] = "carrot"
	var before: Dictionary = GS.holdings()
	GS.organize()
	check(GS.holdings() == before, "organize keeps every item")
	check(GS.board[0] != "" and GS.board[4] == "carrot_and_apple_salad" and GS.board[5] == "", "organize packs items into the first cells, dishes last")
	var onion_at: int = GS.board.find("onion")
	check(GS.board[onion_at + 1] == "onion", "organize puts matching onions side by side")

	# Six orders at a time from the start, in a row that scrolls.
	check(GD.seats_at_level(1) == 6 and GD.seats_at_level(9) == 6, "6 seats at every level")
	fresh(3)
	check(GS.seats.size() == 6, "a new game has 6 seats, got %d" % GS.seats.size())
	GS.xp = 34
	GS.seats[0] = {"order": "onion", "look": 0}
	GS.board[0] = "onion"
	GS.serve(0, 0)
	check(GS.level == 4 and GS.seats.size() == 6, "level 4 keeps 6 seats")

	fresh()
	GS.seats[2] = {"order": "lemon", "look": 0}
	GS.dismiss(2)
	check(GS.order_of(2) == "", "X sends a customer away")

	# Level 1 to level 9 takes 15 + 25 + ... + 85 = 400 XP.
	fresh()
	GS._add_xp(400)
	check(GS.level == 9 and GS.xp == 0, "400 XP reaches level 9, got level %d xp %d" % [GS.level, GS.xp])


# --- Shop ------------------------------------------------------------------

func _test_shop() -> void:
	section("shop")
	fresh()
	GS.free_tap_at = 0.0
	check(GS.owned_shops == ["fruit_stall", "vegetable_stall"], "a new game owns both stalls, got %s" % [GS.owned_shops])
	GS.shop_tap("fruit_stall")
	check(GS.energy == 99 and GS.coins == 1000, "free tap costs 1 energy and no coins")
	check(GS.board.count("") == GS.cell_count() - 1, "tap drops one item")
	GS.shop_tap("vegetable_stall")
	check(GS.energy == 98 and GS.coins == 997, "paid tap costs 3 coins and 1 energy (the free tap is shared)")
	for shop in ["fruit_stall", "vegetable_stall"]:
		var chain: String = GD.shops[shop]["chains"][0]
		var tiers := {}
		for k in 400:
			var id: String = GD.roll_drop(shop, 1, GS.rng)
			check(GD.items[id]["chain"] == chain, "%s drops only %s, got %s" % [shop, chain, id])
			check(GD.tier(id) >= 1 and GD.tier(id) <= 3, "level-1 drop %s is tier 1 to 3" % id)
			tiers[GD.tier(id)] = tiers.get(GD.tier(id), 0) + 1
		check(tiers.get(1, 0) > 250, "mostly tier 1 drops at the %s: %s" % [shop, tiers])
	GS.energy = 0
	GS.shop_tap("fruit_stall")
	check(GS.board.count("") == GS.cell_count() - 2, "no tap without energy")
	GS.energy = 10
	for i in GS.open_cells:
		if GS.board[i] == "":
			GS.board[i] = "onion"
	GS.shop_tap("fruit_stall")
	check(GS.energy == 10, "no tap on a full board")


# --- What customers ask for ------------------------------------------------

func _test_orders() -> void:
	section("orders")
	var salads := ["carrot_and_apple_salad", "cabbage_and_lemon_slaw",
			"watermelon_and_tomato_salad", "fresh_tomato_salsa"]
	for level in range(1, 10):
		fresh(level)
		var seen_dish := false
		for k in 300:
			# A board that can fill anything keeps the "someone can be served" rule out of the way.
			GS.seats[0] = {"order": "onion", "look": 0}
			GS.board.fill("")
			GS.board[0] = "onion"
			var order: String = GS._new_order(1)
			if GD.is_dish(order):
				seen_dish = true
				check(salads.has(order) and GS.recipe_unlocked(GD.dishes[order]),
						"level %d order %s is an unlocked salad" % [level, order])
			else:
				check(GD.is_item(order) and GD.tier(order) >= 2, "level %d order %s is tier 2 or more" % [level, order])
				check(["fruit", "vegetables"].has(GD.items[order]["chain"]), "level %d order %s is from the Greengrocer" % [level, order])
		check(seen_dish, "level %d customers ask for dishes too" % level)

	# With nothing useful on the board, a new customer asks for something two taps and a merge make.
	fresh(5)
	GS.board.fill("")
	for k in 50:
		var order: String = GS._new_order(0)
		check(GD.tier(order) == 2, "easy order on an empty board: %s" % order)

	# With an apple and a carrot on the board, and no one else servable, the order is servable.
	fresh(1)
	GS.board.fill("")
	GS.board[0] = "apple"
	GS.board[1] = "carrot"
	for k in 50:
		var order: String = GS._new_order(0)
		check(GS.fillable(order, GS.holdings()), "order %s can be filled from the board" % order)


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
	GS.sell_compost()
	check(GS.compost_bags == 0 and GS.coins == coins_before + GS.compost_bag_price(), "tapping the bin sells the bag for coins")
	GS.sell_compost()
	check(GS.coins == coins_before + GS.compost_bag_price(), "an empty bin sells nothing")
	GS.compost(5)
	check(GS.compost_fill == GS.compost_points("onion") - 1, "an empty cell adds nothing")
	GS.board[2] = "carrot_and_apple_salad"
	GS.compost(2)
	check(GS.board[2] == "", "dishes can go in the bin too")


# --- Saving ----------------------------------------------------------------

func _test_save_load() -> void:
	section("save and load")
	fresh(4)
	GS.coins = 321
	GS.board[3] = "watermelon_and_tomato_salad"
	GS.station_slots["cutting_board"] = {"fruit": "lemon"}
	GS.seats[0] = {"order": "tomato", "look": 7}
	GS.compost_fill = 42
	GS.compost_bags = 2
	GS.save_game()
	GS.compost_fill = 0
	GS.compost_bags = 0
	GS.coins = 0
	GS.level = 1
	GS.board.fill("")
	GS.station_slots["cutting_board"] = {}
	GS.seats[0] = {"arrive_at": 0.0}
	check(GS.load_game(), "save loads")
	check(GS.coins == 321 and GS.level == 4, "coins and level come back")
	check(GS.board[3] == "watermelon_and_tomato_salad", "board comes back")
	check(GS.station_slots["cutting_board"].get("fruit", "") == "lemon", "station comes back")
	check(GS.order_of(0) == "tomato", "customer comes back")
	check(GS.compost_fill == 42 and GS.compost_bags == 2, "compost bin comes back")
	GS.board[0] = "lemon"
	GS.board[1] = "lemon"
	GS.move_item(0, 1)
	check(GS.board[1] == "apple", "merging still works after a load")
	# A save from before the split still has the Greengrocer: it becomes both stalls.
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GS.save_path))
	old["owned_shops"] = ["greengrocer"]
	old["shop_levels"] = {"greengrocer": 2}
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	check(GS.load_game(), "a save with the old Greengrocer loads")
	check(GS.owned_shops == ["fruit_stall", "vegetable_stall"], "the Greengrocer becomes both stalls, got %s" % [GS.owned_shops])
	check(GS.shop_levels.get("fruit_stall", 0) == 2 and GS.shop_levels.get("vegetable_stall", 0) == 2
			and not GS.shop_levels.has("greengrocer"), "the stalls keep the Greengrocer's level: %s" % [GS.shop_levels])


# --- The real screen, with mouse drags -------------------------------------

func _test_screen() -> void:
	section("screen")
	fresh(1)
	GS.guide_done = true   # the guide has its own checks below
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().process_frame
	await get_tree().process_frame
	var cells: Array = _main._cells
	check(cells.size() == GS.cell_count(), "63 board cells on screen")
	# The layout must fit the 1080-wide base screen, or rows run off the right edge.
	var base_width := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var layout: Control = _main.get_child(1)
	check(layout.get_combined_minimum_size().x <= base_width,
			"screen layout fits %d wide, needs %d" % [base_width, layout.get_combined_minimum_size().x])

	GS.board[0] = "onion"
	GS.board[1] = "onion"
	GS.changed.emit()
	await _drag(cells[0], cells[1])
	check(GS.board[1] == "carrot" and GS.board[0] == "", "dragging onion onto onion merges")

	GS.board[2] = "apple"
	GS.changed.emit()
	var station: Control = _main._stations[0]
	await _drag(cells[1], station)
	await _drag(cells[2], station)
	check(count_on_board("carrot_and_apple_salad") == 1, "dragging carrot and apple onto the cutting board makes the salad")

	var salad_cell: int = GS.board.find("carrot_and_apple_salad")
	GS.seats[0] = {"order": "carrot_and_apple_salad", "look": 3}
	GS.changed.emit()
	await get_tree().process_frame
	var coins_before: int = GS.coins
	await _drag(cells[salad_cell], _main._cards[0])
	check(GS.coins > coins_before and count_on_board("carrot_and_apple_salad") == 0, "dragging the salad onto the customer pays")

	check(_main._overlay != null, "the salad's XP opens the level 2 panel")
	await _tap(_main._shops[0])  # a tap outside the panel closes it
	await get_tree().process_frame
	check(_main._overlay == null, "tapping outside the panel closes it")

	check(_main._shops.size() == 2, "two stalls in the dock")
	var carousel: Control = _main._shop_carousel
	check(_main._shops[0].visible and not _main._shops[1].visible, "one stall shows at a time")
	var screen_w := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var station_box: Control = _main._station_carousel
	check(carousel.get_global_rect().end.x <= station_box.get_global_rect().position.x
			and station_box.get_global_rect().end.x <= _main._bin.get_global_rect().position.x,
			"the dock runs stall, cutting board, compost bin")
	check(station_box.get_parent().get_combined_minimum_size().x <= screen_w - 60.0,
			"the dock fits the screen, needs %d" % station_box.get_parent().get_combined_minimum_size().x)
	for k in 2:
		var tile: Control = _main._shops[k]
		check(carousel.current == k and tile.visible, "the %s is showing" % tile.shop_id)
		var chain: String = GD.shops[tile.shop_id]["chains"][0]
		var before: Array = GS.board.duplicate()
		await _tap(tile)
		check(GS.board.count("") == before.count("") - 1, "tapping the %s drops an item" % tile.shop_id)
		var dropped := ""
		for i in before.size():
			if before[i] == "" and GS.board[i] != "":
				dropped = GS.board[i]
		check(GD.is_item(dropped) and GD.items[dropped]["chain"] == chain, "the %s dropped %s" % [tile.shop_id, dropped])
		# Swipe up to bring in the next stall; the swipe itself buys nothing.
		var empty_before: int = GS.board.count("")
		await _swipe(carousel, -90.0)
		check(GS.board.count("") == empty_before, "swiping the stalls doesn't tap one")
		check(carousel.current == (k + 1) % 2, "swiping up shows the next stall, showing %d" % carousel.current)
	await _swipe(carousel, 90.0)
	check(carousel.current == 1, "swiping down goes back a stall")
	await _swipe(carousel, -90.0)
	check(carousel.current == 0 and _main._shops[0].visible and not _main._shops[1].visible,
			"after the slide only the shown stall is visible")
	check(_main._station_carousel.pages.size() == 1, "one station for now, with no dots")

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

	# The cutting board is one drop target; a tap opens what's on it.
	GS.station_slots["cutting_board"] = {}
	GS.board[12] = "apple"
	GS.changed.emit()
	await get_tree().process_frame
	await _drag(cells[12], station)
	check(GS.station_slots["cutting_board"].get("fruit", "") == "apple", "dropping an apple on the board puts it on")
	check(station.held() == ["apple"], "the board shows the apple lying on it")
	await _tap(station)
	await get_tree().process_frame
	check(_main._overlay != null, "tapping the cutting board opens its dialog")
	_main._close_panel()
	GS.station_take_back("cutting_board", "fruit")
	check(GS.station_slots["cutting_board"].is_empty(), "the apple comes back off the board")
	check(_no_tooltips(_main), "nothing on the screen shows a tooltip after a drop or a press")


# --- Picture hints -------------------------------------------------------------

const Picto := preload("res://scripts/picto.gd")


func _test_pictures() -> void:
	section("picture hints")
	check(Picto.merge("lemon") == ["lemon", "+", "lemon", "=", "apple"], "a merge reads lemon + lemon = apple")
	var top: String = GameData.chain_items["fruit"][-1]
	check(Picto.merge(top)[-1] == "no", "the top of a chain reads item + item, crossed out")
	var recipe := Picto.recipe("carrot_and_apple_salad")
	check(recipe.has("station:cutting_board") and recipe[-1] == "carrot_and_apple_salad"
			and recipe.has("carrot") and recipe.has("apple"), "a dish's recipe shows its ingredients, the cutting board and the dish")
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
	GS.energy = 10
	GS.free_tap_at = GS.now() + 999.0
	GS.shop_tap("fruit_stall")
	check(toasts[-1].begins_with("You need"), "no coins says so in words")
	GS.toast.disconnect(catch)
	check(not GS.unlocks_at(5).is_empty() and GS.unlocks_at(5)[0] is Array, "level-up news comes as picture lines")
	# Panels: no sentences, only pictures, numbers and the title
	for open in [func(): _main._show_item("carrot"), func(): _main._show_item("carrot_and_apple_salad"),
			func(): _main._show_recipes("cutting_board"), func(): _main._show_station("cutting_board"),
			func(): _main._show_shop_info("fruit_stall"), func(): _main._show_store()]:
		open.call()
		await get_tree().process_frame
		check(_longest_words(_main._overlay) <= 2, "a panel has no sentences (%d words)" % _longest_words(_main._overlay))
		_main._close_panel(false)
	_main._info.show_item("apple")
	check(_longest_words(_main._info) <= 1, "the info ribbon shows pictures, not words")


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
	GS.shop_tap("fruit_stall")
	check(GS.board.count("") == GS.cell_count(), "a stall drops nothing before its turn in the guide")
	GS.guide_give("fruit_stall", ["lemon", "lemon"])
	GS.shop_tap("fruit_stall")
	GS.shop_tap("fruit_stall")
	check(count_on_board("lemon") == 2 and GS.coins == 0 and GS.energy == 0,
			"in a practice round the guide pays for the stall taps")
	GS.shop_tap("fruit_stall")
	check(count_on_board("lemon") == 2, "the stall stops once the guide's items are out")
	GS.dismiss(0)
	check(GS.order_of(0) == "carrot_and_apple_salad", "the guide's customer can't be sent away")
	GS.board[30] = "carrot_and_apple_salad"
	GS.serve(0, 30)
	check(GS.coins == 0 and GS.xp == 0 and GS.level == 1, "a practice sale earns no coins and no XP")
	check(GS.seats.size() == 6 and GS.seats.map(func(seat): return seat["order"]) == orders_before,
			"the guide's customer leaves and the row is back to its 6 customers")
	GS.guide_end()
	check(GS.seats.size() == 6, "ending the guide after the sale removes no one else")

	# With coins and energy, the guide's taps cost as usual and the sale pays
	fresh(1)
	GS.free_tap_at = GS.now() + 999.0
	for i in GS.seats.size():
		GS.seats[i] = {"order": "lemon", "look": i}
	GS.guide_start()
	check(not GS.guide_practice, "with enough coins and energy the guide is a real sale")
	GS.guide_give("fruit_stall", ["lemon"])
	GS.shop_tap("fruit_stall")
	check(GS.coins == 997 and GS.energy == 99 and count_on_board("lemon") == 1, "a guide tap costs 3 coins and 1 energy")
	GS.board[30] = "carrot_and_apple_salad"
	GS.serve(0, 30)
	check(GS.coins >= 997 + GD.order_price("carrot_and_apple_salad") and (GS.xp > 0 or GS.level > 1),
			"the real sale pays coins and XP")
	GS.guide_end()
	check(GS.seats.size() == 6, "6 customers after the guide")

	# Skipping removes the extra customer and keeps the others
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
	GS.shop_tap("fruit_stall")
	check(GS.coins == 7 and GS.energy == 9, "after the guide a tap costs 3 coins and 1 energy again")
	GS.save_game()
	GS.guide_done = false
	GS.load_game()
	check(GS.guide_done, "finishing the guide is saved")

	# Saves from before the guide: skip it if they already played
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(GS.save_path))
	data.erase("guide_done")
	var file := FileAccess.open(GS.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	GS.load_game()
	check(GS.guide_done, "an older save with progress doesn't get the guide by itself")

	# Room: things on the cutting board come back first, and a full board waits
	fresh(1)
	GS.station_slots["cutting_board"] = {"fruit": "apple"}
	check(GS.guide_start() and GS.station_slots["cutting_board"].is_empty() and count_on_board("apple") == 1,
			"starting the guide puts what was on the cutting board back on the board")
	GS.guide_end()
	fresh(1)
	for i in GS.open_cells:
		GS.board[i] = "watermelon" if i % 2 == 0 else "onion"
	GS.board[0] = ""
	check(GS.guide_room_missing() == 1 and not GS.guide_start(), "the guide waits for 2 free cells")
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
	var fruit: Control = _main._shops[0]
	var veg: Control = _main._shops[1]
	var station: Control = _main._stations[0]
	var guest: Control = _main._cards[0]

	await _tap(fruit)
	check(GS.board.count("") == GS.cell_count(), "the stall can't be tapped behind the welcome card")
	await _tap(guide._next)
	check(_guide_step() == 1, "Let's go moves on to the customer")
	check(GS.order_of(0) == "carrot_and_apple_salad", "the customer wants the guide's salad")
	await _tap(guide._next)
	check(_guide_step() == 2 and fruit.visible, "next, the Fruit stall is showing")
	await _swipe(_main._shop_carousel, -90.0)
	check(_main._shop_carousel.current == 0, "the stalls can't be swiped before that step")
	await _tap(fruit)
	await _tap(fruit)
	check(count_on_board("lemon") == 2 and GS.coins == 0 and GS.energy == 0,
			"two free taps on the Fruit stall give two lemons, with no coins or energy")
	await get_tree().process_frame
	check(_guide_step() == 3, "then the merge step")
	var lemons: Array = []
	for i in GS.cell_count():
		if GS.board[i] == "lemon":
			lemons.append(i)
	await _drag(cells[lemons[0]], _main._bin)
	check(count_on_board("lemon") == 2, "a lemon can't go in the compost bin during the guide")
	var empty: int = GS.board.find("")
	await _drag(cells[lemons[0]], cells[empty])
	check(GS.board[empty] == "", "a lemon can't be moved outside the lit cells")
	await _drag(cells[lemons[0]], cells[lemons[1]])
	check(count_on_board("apple") == 1 and count_on_board("lemon") == 0, "dragging lemon onto lemon makes an apple")
	await get_tree().process_frame
	check(_guide_step() == 4, "then the swipe step")
	await _tap(fruit)
	check(count_on_board("watermelon") + count_on_board("lemon") == 0, "the Fruit stall gives nothing more")
	await _swipe(_main._shop_carousel, -90.0)
	await get_tree().process_frame
	check(_main._shop_carousel.current == 1 and _guide_step() == 5, "swiping up shows the Vegetable stall")
	await _tap(veg)
	check(count_on_board("carrot") == 1 and GS.energy == 0, "a free tap on the Vegetable stall gives a carrot")
	await get_tree().process_frame
	check(_guide_step() == 6, "then the cutting board explained")
	await _tap(station)
	check(_main._overlay == null, "the cutting board doesn't open while it is being explained")
	await _tap(guide._next)
	check(_guide_step() == 7, "then the cooking step")
	await _drag(cells[GS.board.find("apple")], station)
	check(GS.station_slots["cutting_board"].get("fruit", "") == "apple", "the apple goes on the cutting board")
	await _drag(cells[GS.board.find("carrot")], station)
	check(count_on_board("carrot_and_apple_salad") == 1, "the carrot finishes the salad")
	await get_tree().process_frame
	check(_guide_step() == 8, "then the serving step")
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
	check(not _main._shop_carousel.locked, "the stalls can be swiped again")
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
		await _tap(fruit)
		check(count_on_board("lemon") == 1, "the practice round's first tap gives a lemon")
		await _tap(_main._guide._skip)
		await get_tree().process_frame
	check(not is_instance_valid(_main._guide) and GS.guide_done and GS.guide_drops.is_empty(), "Skip guide ends it")
	check(count_on_board("lemon") == 0, "skipping a practice round takes back what the guide paid for")
	check(GS.seats.size() == 6, "skipping removes the guide's customer")
	GS.energy = 50
	GS.coins = 50
	GS.free_tap_at = GS.now() + 999.0
	_main._shop_carousel.show_page(0, 1, false)
	await get_tree().process_frame
	var empty_before: int = GS.board.count("")
	await _tap(fruit)
	check(GS.board.count("") == empty_before - 1 and GS.coins == 47, "after skipping, the stall sells as usual")

	# A full board: the guide says to make room instead of starting
	for i in GS.open_cells:
		GS.board[i] = "watermelon" if i % 2 == 0 else "onion"
	GS.changed.emit()
	check(not _main.start_guide() and not is_instance_valid(_main._guide), "a full board doesn't start the guide")
	check(_no_tooltips(_main), "nothing shows a tooltip")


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
		if child is TextureButton and child.texture_normal and child.texture_normal.resource_path.ends_with("button_close.png"):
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


## Press on a control, move up (negative dy) or down, and let go.
func _swipe(control: Control, dy: float) -> void:
	var a := _point(control)
	await _mouse(a, true)
	for k in range(1, 7):
		await _mouse(a + Vector2(0, dy * k / 6.0))
	await _mouse(a + Vector2(0, dy), false)
	await get_tree().create_timer(0.35).timeout


func _tap(control: Control) -> void:
	await _mouse(_point(control), true)
	await _mouse(_point(control), false)
