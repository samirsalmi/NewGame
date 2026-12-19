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
	var sample := ["onion", "carrot", "apple", "lemon", "onion", "tomato", "carrot_and_apple_salad"]
	for k in sample.size():
		GS.board[k * 3 + 8] = sample[k]
	GS.board[1] = "onion"
	GS.board[2] = "onion"
	GS.compost_fill = 35
	GS.station_slots["cutting_board"] = {"fruit": "apple"}
	GS.guide_done = true
	var guide_step := -1   # --guide=N: a new game, with the first-sale guide at step N
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--guide="):
			guide_step = int(arg.trim_prefix("--guide="))
			GS.new_game()
	var main: Control = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	GS.changed.emit()
	for k in 40:
		await get_tree().process_frame
	if "--select" in OS.get_cmdline_user_args():
		main._select(8)
		for k in 20:
			await get_tree().process_frame
	if "--merge" in OS.get_cmdline_user_args():
		GS.move_item(1, 2)
		for k in 6:
			await get_tree().process_frame
	if guide_step >= 0:
		await _guide_to(main, GS, guide_step)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--panel="):
			match arg.trim_prefix("--panel="):
				"store": main._show_store()
				"station": main._show_station("cutting_board")
				"recipes": main._show_recipes("cutting_board")
				"menu": main._show_menu()
				"item": main._show_item("carrot")
				"dish": main._show_item("carrot_and_apple_salad")
				"toast": main.show_toast("The board is full. Merge or serve to make room.")
				"finale": main._on_guide_finished(true)
				"thumb":
					Engine.time_scale = 0.03   # slow it down, so the picture catches the thumb
					main._thumbs_up(main._cards[0].order_centre())
				"shop": main._show_shop_info("fruit_stall")
				"level": main._on_leveled_up(5, GS.unlocks_at(5), 50, 20)
			for k in 30:
				await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()


## Plays the guide up to a step the way a player would, through the game's own
## rules (taps, merges, drops), then lets the screen settle.
func _guide_to(main: Control, GS: Node, target: int) -> void:
	var guide: Control = main._guide
	while is_instance_valid(guide) and guide.step < target and guide.step >= 0:
		match guide.step:
			0, 1, 6: guide.next()
			2: GS.shop_tap("fruit_stall")
			3:
				var a: int = GS.board.find("lemon")
				GS.move_item(a, GS.board.find("lemon", a + 1))
			4: main._shop_carousel.show_page(1, 1, false)
			5: GS.shop_tap("vegetable_stall")
			7:
				GS.station_drop("cutting_board", GS.board.find("apple"))
				GS.station_drop("cutting_board", GS.board.find("carrot"))
			8: GS.serve(0, GS.board.find("carrot_and_apple_salad"))
		for k in 3:
			await get_tree().process_frame
	for k in 40:
		await get_tree().process_frame
