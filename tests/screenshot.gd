extends Node
## Saves a picture of the game screen with a sample board, for checking the look.
## Needs a real renderer, not --headless. From the project folder:
##   godot --path . --rendering-driver opengl3 res://tests/screenshot.tscn -- --test-save --out=/tmp/shot.png


func _ready() -> void:
	var out := "user://screenshot.png"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	var GS := get_node("/root/GameState")
	GS.rng.seed = 4
	GS.new_game()
	GS.level = 3
	GS.xp = 40
	GS.coins = 240
	GS.energy = 86
	GS.board.fill("")
	var sample := ["onion", "carrot", "apple", "lemon", "potato", "parsley", "carrot_and_apple_salad", "carrot_and_apple_sticks"]
	for k in sample.size():
		GS.board[k * 3 + 8] = sample[k]
	GS.board[1] = "onion"
	GS.board[2] = "onion"
	GS.compost_fill = 35
	GS.machines[0]["contents"] = ["apple"]
	GS.machines[1]["contents"] = ["carrot_and_apple_sticks", "lemon"]
	GS.bolts = 14
	GS.parts = {"planks": 3, "stall_frame": 2, "wood_round": 1}
	GS._add_machine("juicer", 1)
	GS.machines[2]["recipe"] = "apple_juice"
	GS.machines[2]["end"] = GS.now() + 3
	if "--done" in OS.get_cmdline_user_args():
		GS.machines[2]["end"] = GS.now() - 1   # a finished juice waiting in its station
	GS._add_stall("fruit_stall", 2)
	GS.stalls[0]["stock"] = 0
	if "--stocked" in OS.get_cmdline_user_args():
		GS.stalls[0]["stock"] = 50   # a stall with stock, to show its blue price pill
		GS.free_tap_at = GS.now() + 600
	GS._find_held()
	GS.layout_changed.emit()
	GS.guide_done = true
	GS.lessons = {"rewards": true, "own_order": true, "first_harvest": true}
	var guide_step := -1   # --guide=N: a new game, with the first-sale guide at step N
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--guide="):
			guide_step = int(arg.trim_prefix("--guide="))
			GS.new_game()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			GS.level = int(arg.trim_prefix("--level="))
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	GS.changed.emit()
	for k in 40:
		await get_tree().process_frame
	if "--select" in OS.get_cmdline_user_args():
		main._select(8)
		for k in 20:
			await get_tree().process_frame
	if "--double" in OS.get_cmdline_user_args():
		# A double order, half handed over, and a single one ready to serve
		GS.seats[0] = {"order": "omelette", "order2": "apple_juice", "got": ["apple_juice"], "look": 3}
		GS.seats[1] = {"order": "chicken_soup", "order2": "lemonade", "got": [], "look": 5}
		GS.board[4] = "omelette"
		GS.changed.emit()
		for k in 30:
			await get_tree().process_frame
	if "--merge" in OS.get_cmdline_user_args():
		GS.move_item(1, 2)
		for k in 6:
			await get_tree().process_frame
	if guide_step >= 0:
		await _guide_to(main, GS, guide_step)
	# --farm-lesson=plant|seeds|grow|harvest|done: the first-harvest lesson on the farm
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--farm-lesson="):
			var at := arg.trim_prefix("--farm-lesson=")
			GS.lessons.erase("first_harvest")
			GS._open_farm()
			main._open_farm_map()
			for k in 20:
				await get_tree().process_frame
			var lesson: Control = main._farm_map.find_child("FarmLesson", true, false)
			if at != "plant":
				main._farm_map.view.press_cell(lesson.cell)
				await get_tree().process_frame
			if at in ["grow", "harvest", "done"]:
				main._farm_map.find_child("Plant_carrot", true, false).pressed.emit()
				main._farm_map.set_tool("")
			if at in ["harvest", "done"]:
				GS.farm_tiles[lesson.cell]["end"] = GS.now() - 1.0
				await get_tree().process_frame
			if at == "done":
				main._farm_map.view.press_cell(lesson.cell)
				main._farm_map.set_tool("")
			for k in 30:
				await get_tree().process_frame
	# --hints=card: level 1 just after the guide, with the Your turn card;
	# --hints=hint: the card closed and a hint showing after the idle wait
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--hints="):
			GS.level = 1
			GS.lessons = {}
			main._hints._card_shown = false
			for k in 10:
				await get_tree().process_frame
			if arg == "--hints=hint":
				main._hints._close_card()
				main._hints.idle = 11.0
			for k in 30:
				await get_tree().process_frame
	if "--emptystation" in OS.get_cmdline_user_args():
		# The first station empty, so its name shows in place of its items
		GS.machines[0]["contents"] = []
		GS.changed.emit()
		for k in 5:
			await get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--panel="):
			match arg.trim_prefix("--panel="):
				"store": main._show_shop()
				"market":
					# A market a while into the game: some areas upgraded, a stall waiting
					GS.level = maxi(GS.level, 14)
					GS.bolts = 200
					GS.coins = 100000
					for kind in ["butcher", "dairy"]:
						if not GS.owns_stall_kind(kind):
							GS._add_stall(kind, 1)
					GS.upgrade_market("fruit_stall")
					GS.upgrade_market("fruit_stall")
					GS.upgrade_market("fruit_stall")
					GS.upgrade_market("vegetable_stall")
					for i in 3:
						GS.buy_ready_stall("fruit_stall")
					GS.buy_ready_stall("vegetable_stall")
					GS.buy_ready_stall("butcher")
					GS.buy_ready_stall("butcher")
					GS.market["dairy"] = 5
					main._market_fresh = []
					main._show_local_market()
					main._toast.visible = false
				"farm", "farmmap", "farmmove", "farmbuild", "farmbarn", "farmorders", "farmdig", "farmharvest", "farmwindows", "farmout", "farmmill", "farmgrid", "farmcoop":
					GS.level = maxi(GS.level, 14)
					GS.catch_up()
					GS.farm_level = 6
					GS.farm_xp = GS.farm_level_start()
					GS.cash = 20000
					GS.farm_areas = [0, 1]
					var t: float = GS.now()
					# a big field of corn, carrots, apples and wheat beside the barn, with paths
					var crops := {"corn": [Rect2i(2, 2, 4, 5), t - 1.0], "carrot": [Rect2i(8, 6, 4, 2), t + 300.0],
							"apple": [Rect2i(2, 8, 3, 2), t + 900.0], "wheat": [Rect2i(8, 8, 4, 2), t - 1.0], "sunflower": [Rect2i(2, 11, 3, 2), t + 600.0]}
					# each crop's building beside its field
					if GS.farm_buildings.has("carrot_patch"):
						GS.farm_buildings["carrot_patch"]["cell"] = Vector2i(6, 6)
					for home in [["apple_orchard", Vector2i(5, 8)], ["corn_crib", Vector2i(0, 3)], ["wheat_granary", Vector2i(12, 8)], ["sunflower_press", Vector2i(5, 11)]]:
						GS._add_building(home[0], home[1])
					for crop in crops:
						var r: Rect2i = crops[crop][0]
						for y in range(r.position.y, r.end.y):
							for x in range(r.position.x, r.end.x):
								if GS.farm_obstacle(Vector2i(x, y)) == "" and GS.farm_building_at(Vector2i(x, y)) == "":
									GS.farm_tiles[Vector2i(x, y)] = {"t": "soil", "crop": crop, "end": crops[crop][1] + (x + y) * 2.0}
					for x in range(6, 13):
						if GS.farm_building_at(Vector2i(x, 5)) == "":
							GS.farm_tiles[Vector2i(x, 5)] = {"t": "path"}
					for y in range(1, 5):
						GS.farm_tiles[Vector2i(8, y)] = {"t": "path"}
					GS.buy_farm_building("feed_mill", Vector2i(9, 3))
					GS.buy_farm_building("coop", Vector2i(13, 2))
					GS.buy_farm_building("orders", Vector2i(11, 0))
					GS.buy_farm_building("cow_barn", Vector2i(12, 6))
					GS.farm_barn = {"corn": 6, "egg": 3, "milk": 2, "chicken_feed": 2, "apple": 14, "carrot": 50}
					GS.start_farm_job("feed_mill", 0)
					GS.start_farm_job("coop#1", 0)
					GS.start_farm_job("cow_barn#1", 0)
					GS.farm_stock = {"vegetable_stall": {"stock": 6, "clock": t}}
					GS.cash = 186
					if arg.trim_prefix("--panel=") == "farm":
						main._show_farm()
					else:
						main._open_farm_map()
						for k in 3:
							await get_tree().process_frame
						match arg.trim_prefix("--panel="):
							"farmmove": main._farm_map.set_move_mode(true)
							"farmbuild": main._farm_map.open_build()
							"farmbarn": main._farm_map.open_barn()
							"farmorders":
								GS.farm_orders.clear()
								GS._fill_orders()
								GS.farm_orders[1]["after"] = GS.now() + 105.0   # one truck on its way
								main._farm_map.open_orders()
							"farmdig": main._farm_map.set_tool("dig")
							"farmharvest": main._farm_map.set_tool("harvest")
							"farmwindows":
								# every farm window in turn: its size against the screen, and a picture of each
								var fm = main._farm_map
								var soil: Vector2i = GS.farm_tiles.keys().filter(func(c): return GS.tile_state(c) == "empty" or GS.farm_tile_kind(c) == "soil")[0]
								var empty := Vector2i(1, 9)
								GS.farm_tiles[empty] = {"t": "soil", "crop": "", "end": 0.0}
								var growing: Vector2i = GS.farm_tiles.keys().filter(func(c): return GS.tile_state(c) == "growing")[0]
								var rock: Variant = null
								for y in 30:
									for x in 30:
										if rock == null and GS.farm_obstacle(Vector2i(x, y)) != "" and GS.farm_area_open(GS.farm_area_at(Vector2i(x, y))):
											rock = Vector2i(x, y)
								var opens := {"seeds": func(): fm.open_seeds(empty), "crop": func(): fm.open_crop(growing),
										"build": func(): fm.open_build(), "barn": func(): fm.open_barn(), "orders": func(): fm.open_orders(),
										"area": func(): fm.open_area(2), "clear": func(): fm.open_clear(rock if rock != null else soil),
										"levelup": func(): fm._on_level_up(GS.farm_level, 20, 2), "mill": func(): fm.open_building("feed_mill"),
										"coop": func(): fm.open_building("coop#1"), "orchard": func(): fm.open_building("apple_orchard")}
								var out_base := ""
								for a2 in OS.get_cmdline_user_args():
									if a2.begins_with("--out="):
										out_base = a2.trim_prefix("--out=").trim_suffix(".png")
								for wname in opens:
									opens[wname].call()
									for k in 12:
										await get_tree().process_frame
									var card: Control = null
									if is_instance_valid(fm._popup):
										for child in fm._popup.get_children():
											if child is PanelContainer:
												card = child
									var view_size: Vector2 = get_viewport().get_visible_rect().size
									if card:
										var r := card.get_global_rect()
										print("WINDOW %s %s view %s %s" % [wname, r, view_size, "OVERFLOW" if r.position.x < 0 or r.end.x > view_size.x or r.end.y > view_size.y or r.position.y < 0 else "ok"])
									else:
										print("WINDOW %s none" % wname)
									get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out_base, wname])
									fm._close_popup()
									await get_tree().process_frame
							"farmcoop":
								main._farm_map.view.zoom_by(1.8, main._farm_map.view.size / 2.0)
								main._farm_map.view.pan = (main._farm_map.view._centre("bld:coop#1") + main._farm_map.view._centre("bld:cow_barn#1")) / 2.0 - main._farm_map.view.size / 2.0
							"farmmill", "farmgrid":
								main._farm_map.view.pan = main._farm_map.view._centre("bld:feed_mill") - main._farm_map.view.size / 2.0
								if arg.ends_with("farmgrid"):
									main._farm_map.set_move_mode(true)
									main._farm_map.view.zoom_by(1.4, main._farm_map.view.size / 2.0)
									for id in GS.farm_item_ids():
										print("RECT ", id, " ", GS.farm_item_rect(id))
							"farmout":
								main._farm_map.view.zoom_by(0.4, main._farm_map.view.size / 2.0)
								main._farm_map.view.centre_on_farm()
						for k in 8:
							await get_tree().process_frame
				"cafe", "cafe_half", "cafe_start", "cafe_task":
					GS.level = maxi(GS.level, 3)
					var name := arg.trim_prefix("--panel=")
					GS.coins = 5000
					GS.renovations["algiers_cafe"] = {"cafe": 14, "cafe_half": 6, "cafe_start": 0, "cafe_task": 3}[name]
					main._open_renovation("algiers_cafe")
					if name == "cafe_task":
						for k in 3:
							await get_tree().process_frame
						main._renovation.open_task()
				"events", "events_locked":
					if arg.trim_prefix("--panel=") == "events":
						GS.level = maxi(GS.level, 3)
						GS.catch_up()
						GS.coins = 1200
						GS.renovations["algiers_cafe"] = 5
						var now: float = GS.now()
						for c in GS.farm_tiles:
							GS.farm_tiles[c]["end"] = now - 1.0
					main._refresh()
					for k in 3:
						await get_tree().process_frame
					main.row_go("events")
					await get_tree().create_timer(1.3).timeout
				"world":
					GS.level = maxi(GS.level, 3)
					GS.renovations["algiers_cafe"] = 5
					main._show_world()
				"station": main._show_machine(GS.machines[1]["uid"])
				"recipes": main._show_recipes("salad_bowl")
				"workshop":
					if "--rich" in OS.get_cmdline_user_args():
						# A stall row of every kind: levels to merge, a locked level, parts
						GS.level = 20
						GS.stalls.clear()
						for lv in [1, 1, 2, 3, 3]:
							GS._add_stall("fruit_stall", lv)
						GS._add_stall("vegetable_stall", 2)
						GS._add_stall("butcher", 1)
						for st in GS.stalls:
							st["placed"] = true
						GS.parts = {"planks": 3, "stall_frame": 2}
						GS.coins = 1840
					main._show_workshop("stalls")
					if "--open" in OS.get_cmdline_user_args():
						await get_tree().create_timer(0.8).timeout
						GS.toast.emit("The farm is open! Find it beside the orders.")
					if "--leveldown" in OS.get_cmdline_user_args():
						await get_tree().create_timer(0.8).timeout
						main._confirm_level_down(int(GS.stalls_of("fruit_stall")[-1]["uid"]))
				"machines": main._show_workshop("machines")
				"inventory":
					# One stall waiting for a spot, so the inventory shows both lists
					GS._add_stall("vegetable_stall", 2)
					GS.stalls[-1]["placed"] = false
					main._show_workshop("inventory")
				"menu": main._show_menu()
				"item": main._show_item("carrot")
				"dish": main._show_item("carrot_and_apple_salad")
				"fun": main._show_fun()
				"wheel": main._show_wheel()
				"crates":
					GS.fun_index = 1
					GS.fun_at = GS.now() - 1
					main._show_crates()
				"request":
					GS.fun_index = 0
					GS.fun_at = GS.now() - 1
					main._show_request()
				"catch":
					GS.fun_index = 2
					main._play_catch()
				"sort":
					GS.fun_index = 3
					main._play_sort()
				"toast": main.show_toast("The board is full. Merge or serve to make room.")
				"finale": main._on_guide_finished(true)
				"yum":
					Engine.time_scale = 0.03   # slow it down, so the picture catches the bubble
					main._say_yum(main._cards[0], true)
				"shop": main._show_shop_info(GS.stalls[1]["uid"])
				"level":
					GS.rewards = [{"kind": "coins", "n": 25}, {"kind": "energy", "n": 20}, {"kind": "bolts", "n": 7},
							{"kind": "coins", "n": 30}, {"kind": "energy", "n": 20}, {"kind": "bolts", "n": 8},
							{"kind": "stall", "id": "dairy"}, {"kind": "part", "id": "iron_bars", "n": 2}]
					main._on_leveled_up(6, GS.unlocks_at(6), 30, 20, 8)
				"level2":
					# The level 2 panel with its tip on the gifts
					GS.level = 2
					GS.lessons = {"own_order": true}
					GS.rewards = [{"kind": "coins", "n": 30}, {"kind": "energy_fill", "n": 1}, {"kind": "bolts", "n": 6},
							{"kind": "timers", "n": 1}, {"kind": "restocks", "n": 1}, {"kind": "part", "id": "wood_round", "n": 1}]
					main._on_leveled_up(2, GS.unlocks_at(2), 30, 20, 6)
				"rewards":
					GS.rewards = [{"kind": "coins", "n": 60}, {"kind": "energy", "n": 20}, {"kind": "bolts", "n": 8},
							{"kind": "stall", "id": "dairy"}, {"kind": "part", "id": "iron_bars", "n": 2}]
					main._refresh_rewards_button()
					main._show_rewards()
			for k in 30:
				await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if "--perf" in OS.get_cmdline_user_args():
		# frame time while the farm map scrolls: the average of 180 frames, vsync off
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var map: Control = main._farm_map if is_instance_valid(main._farm_map) else null
		var square: Control = main._market_screen if is_instance_valid(main._market_screen) else null
		if square:
			square.view.paint_usec = 0
		var start := Time.get_ticks_usec()
		for k in 180:
			if map:
				map.view.pan += Vector2(6, 3) * (1.0 if (k / 60) % 2 == 0 else -1.0)
			if square:
				square.view.pan += Vector2(6, 3) * (1.0 if (k / 60) % 2 == 0 else -1.0)
				square.view._clamp_pan()
			await get_tree().process_frame
		if square:
			print("PERF market drawing script_ms=%.2f a frame" % (square.view.paint_usec / 180000.0))
		print("PERF frame_ms=%.2f process_ms=%.2f draw_calls=%d objects=%d" % [(Time.get_ticks_usec() - start) / 180000.0,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	if "--notoast" in OS.get_cmdline_user_args():
		main.hide_toast()
		for k in 20:
			await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()


## Plays the guide up to a step the way a player would, through the game's own
## rules (taps, merges, drops), then lets the screen settle.
func _guide_to(main: Control, GS: Node, target: int) -> void:
	var guide: Control = main._guide
	while is_instance_valid(guide) and guide.step < target and guide.step >= 0:
		var board: Dictionary = GS.guide_machine("cutting_board")
		var bowl: Dictionary = GS.guide_machine("salad_bowl")
		match guide.step:
			0, 1, 6: guide.next()
			2: GS.stall_tap(GS.stalls_of("fruit_stall")[0]["uid"])
			3:
				var a: int = GS.board.find("lemon")
				GS.move_item(a, GS.board.find("lemon", a + 1))
			4: main._stall_dock.show_kind_id("vegetable_stall")
			5: GS.stall_tap(GS.stalls_of("vegetable_stall")[0]["uid"])
			7:
				GS.machine_drop(board["uid"], GS.board.find("apple"))
				GS.machine_drop(board["uid"], GS.board.find("carrot"))
			8: GS.machine_start(board["uid"])
			9:
				board["end"] = GS.now() - 1
				GS.machine_collect(board["uid"])
			10:
				GS.machine_drop(bowl["uid"], GS.board.find("carrot_and_apple_sticks"))
				GS.machine_drop(bowl["uid"], GS.board.find("lemon"))
			11:
				if bowl["recipe"] == "":
					GS.machine_start(bowl["uid"])
				else:
					bowl["end"] = GS.now() - 1
					GS.machine_collect(bowl["uid"])
			12: GS.serve(0, GS.board.find("carrot_and_apple_salad"))
		for k in 3:
			await get_tree().process_frame
	for k in 40:
		await get_tree().process_frame
