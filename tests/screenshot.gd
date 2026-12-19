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
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--panel="):
			match arg.trim_prefix("--panel="):
				"store": main._show_store()
				"station": main._show_station("cutting_board")
				"recipes": main._show_recipes("cutting_board")
				"menu": main._show_menu()
				"item": main._show_item("carrot")
				"shop": main._show_shop_info("fruit_stall")
				"level": main._on_leveled_up(4, ["New recipe: Fresh tomato salsa"], 50, 20)
			for k in 30:
				await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
