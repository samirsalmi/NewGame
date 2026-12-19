extends Control
## The one game screen: top bar, customers, board, shop and station, plus the
## panels that slide over it. Built in code so it follows the data files.

const CellScript := preload("res://scripts/cell.gd")
const CustomerCardScript := preload("res://scripts/customer_card.gd")
const ShopTileScript := preload("res://scripts/shop_tile.gd")
const StationPanelScript := preload("res://scripts/station_panel.gd")
const BackdropScript := preload("res://scripts/backdrop.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const UiKit := preload("res://scripts/ui_kit.gd")

const CELL_SIZE := 136
const MAX_SEATS := 6
const INK := Color("1f3a56")

var _cells: Array = []
var _cards: Array = []
var _shops: Array = []
var _stations: Array = []
var _level_label: Label
var _level_number: Label
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_button: Button
var _energy_button: Button
var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _overlay: Control
var _fx: Control                # flying coins, floating text, confetti
var _panel_queue: Array = []   # Callables that build the next panel to show
var _clock := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.make_theme()

	var backdrop := BackdropScript.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	margin.add_theme_constant_override("margin_top", 90)  # clear of the phone's status bar
	margin.add_theme_constant_override("margin_bottom", 50)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(_build_top_bar())
	# Taller phones get more sky and bunting between the top bar and the guests.
	var sky := Control.new()
	sky.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(sky)
	column.add_child(_build_customers())
	column.add_child(_build_board())
	column.add_child(_build_dock())

	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx)
	_build_toast()

	GameState.changed.connect(_refresh)
	GameState.toast.connect(show_toast)
	GameState.merged.connect(func(i: int): _cells[i].squash())
	GameState.item_added.connect(func(i: int): _cells[i].pop())
	GameState.served.connect(_on_served)
	GameState.leveled_up.connect(_on_leveled_up)
	_refresh()


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= 1.0:
		_clock = 0.0
		GameState.catch_up()
		_refresh_top_bar()
		for shop in _shops:
			shop.refresh()


# --- Building the screen ---------------------------------------------------

func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER

	# Level: a star badge with the number, then the XP bar
	var badge := GlyphScript.new("star", 100.0)
	_level_number = UiKit.label("1", 38, Color.WHITE, true)
	_level_number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_number.offset_top = 8
	badge.add_child(_level_number)
	bar.add_child(badge)

	var level_box := VBoxContainer.new()
	level_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_box.alignment = BoxContainer.ALIGNMENT_CENTER
	level_box.add_theme_constant_override("separation", 2)
	_level_label = UiKit.label("", 30, INK)
	_level_label.add_theme_font_override("font", UiKit.FONT_BOLD)
	_level_label.add_theme_color_override("font_outline_color", Color.WHITE)
	_level_label.add_theme_constant_override("outline_size", 8)
	_level_label.clip_text = true  # never pushes the buttons off a narrow screen
	level_box.add_child(_level_label)
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(0, 40)
	_xp_text = UiKit.label("", 22, Color.WHITE, true)
	_xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_bar.add_child(_xp_text)
	level_box.add_child(_xp_bar)
	bar.add_child(level_box)

	_coins_button = _resource_pill("coin")
	_coins_button.pressed.connect(_show_store)
	bar.add_child(_coins_button)
	_energy_button = _resource_pill("energy")
	_energy_button.pressed.connect(_show_store)
	bar.add_child(_energy_button)

	var menu := Button.new()
	menu.tooltip_text = "Menu"
	UiKit.style_button(menu, "blue", 0, 0)
	menu.custom_minimum_size = Vector2(84, 84)
	var lines := GlyphScript.new("menu", 42.0)
	lines.position = Vector2(21, 14)
	menu.add_child(lines)
	menu.pressed.connect(_show_menu)
	bar.add_child(menu)
	return bar


## A dark pill for coins or energy, with its drawn icon hanging off the left.
func _resource_pill(kind: String) -> Button:
	var pill := Button.new()
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := UiKit.art_box("pill", 24, 6)
		face.content_margin_left = 72
		if state.begins_with("hover") or state == "pressed":
			face.modulate_color = Color(0.94, 0.97, 1.0)
		pill.add_theme_stylebox_override(state, face)
	pill.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	pill.add_theme_font_override("font", UiKit.FONT_BOLD)
	pill.add_theme_font_size_override("font_size", 36)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		pill.add_theme_color_override(state, INK)
	pill.add_theme_constant_override("outline_size", 0)
	var icon := GlyphScript.new(kind, 76.0)
	pill.add_child(icon)
	pill.resized.connect(func(): icon.position = Vector2(-14, (pill.size.y - icon.size.y) / 2.0 - 3))
	return pill


func _build_customers() -> Control:
	# Six orders in a row; drag the row sideways to see them all.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 350)
	scroll.follow_focus = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	scroll.add_child(row)
	for seat in MAX_SEATS:
		var card := CustomerCardScript.new()
		card.seat = seat
		card.order_tapped.connect(_show_item)
		row.add_child(card)
		_cards.append(card)
	return scroll


func _build_board() -> Control:
	var centre := CenterContainer.new()
	# A teal crate frame around the tiles
	var frame := PanelContainer.new()
	var frame_style := UiKit.art_box("board_frame", 14, 14)
	frame.add_theme_stylebox_override("panel", frame_style)
	centre.add_child(frame)
	var grid := GridContainer.new()
	grid.columns = GameState.columns()
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	frame.add_child(grid)
	for i in GameState.cell_count():
		var cell := CellScript.new()
		cell.index = i
		cell.custom_minimum_size = Vector2(CELL_SIZE, CELL_SIZE)
		cell.tapped.connect(_on_cell_tapped)
		grid.add_child(cell)
		_cells.append(cell)
	return centre


func _build_dock() -> Control:
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", 16)
	for shop_id in GameState.owned_shops:
		var tile := ShopTileScript.new()
		tile.setup(shop_id)
		tile.info_requested.connect(_show_shop_info)
		dock.add_child(tile)
		_shops.append(tile)
	dock.add_child(_build_organize())
	for station_id in GameState.owned_stations:
		var station := StationPanelScript.new()
		station.setup(station_id)
		station.recipes_requested.connect(_show_recipes)
		dock.add_child(station)
		_stations.append(station)
	return dock


## The Organize panel: a button that lines matching items up side by side.
func _build_organize() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(230, 300)
	panel.add_theme_stylebox_override("panel", UiKit.art_box("panel", 14, 16))
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(stack)
	var button := Button.new()
	button.text = "Organize"
	button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiKit.style_button(button, "green", 30, 16)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.get_theme_stylebox(state).content_margin_left = 62
	var icon := GlyphScript.new("organize", 46.0)
	icon.position = Vector2(12, 12)
	button.add_child(icon)
	button.pressed.connect(func(): GameState.organize())
	stack.add_child(button)
	var hint := UiKit.label("Tap to line up matching items.", 24, UiKit.PLUM_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(hint)
	return panel


func _build_toast() -> void:
	_toast = PanelContainer.new()
	var style := UiKit.box(Color(INK, 0.92), 30, 10, 4, UiKit.SUN)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 28)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 16)
	_toast.add_theme_stylebox_override("panel", style)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 380
	_toast_label = UiKit.label("", 32, Color.WHITE)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.custom_minimum_size = Vector2(760, 0)
	_toast.add_child(_toast_label)
	_toast.modulate.a = 0.0
	add_child(_toast)


# --- Keeping it up to date -------------------------------------------------

func _refresh() -> void:
	_refresh_top_bar()
	var wanted := GameState.wanted_ids()
	for cell in _cells:
		cell.refresh(wanted)
	for card in _cards:
		card.visible = card.seat < GameState.seats.size()
		if card.visible:
			card.refresh()
	for shop in _shops:
		shop.refresh()
	for station in _stations:
		station.refresh()


func _refresh_top_bar() -> void:
	_level_number.text = str(GameState.level)
	_level_label.text = "Level %d" % GameState.level
	_xp_text.text = "%d / %d XP" % [GameState.xp, GameData.xp_to_next(GameState.level)]
	_xp_bar.max_value = GameData.xp_to_next(GameState.level)
	_xp_bar.value = GameState.xp
	_coins_button.text = str(GameState.coins)
	var text := str(GameState.energy)
	if GameState.energy < GameState.energy_cap():
		var wait := GameState.seconds_to_next_energy()
		text += "  %d:%02d" % [wait / 60, wait % 60]
	_energy_button.text = text


func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast.reset_size()
	_toast.position.x = (size.x - _toast.size.x) / 2.0
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast.pivot_offset = _toast.size / 2.0
	_toast.scale = Vector2(0.8, 0.8)
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)


func _on_served(seat: int, coins: int, xp: int) -> void:
	if seat >= _cards.size():
		return
	var card: Control = _cards[seat]
	card.celebrate()
	var at := card.get_global_rect().get_center()
	_fly_coins(at, clampi(2 + coins / 8, 3, 8))
	_float_text("+%d" % coins, at + Vector2(0, -40), UiKit.SUN)
	_float_text("+%d XP" % xp, at + Vector2(0, 30), UiKit.LIME, 0.15)


# --- Effects ---------------------------------------------------------------

## Coins arc from a point to the coin counter, which bounces as they land.
func _fly_coins(from: Vector2, count: int) -> void:
	var target := _coins_button.get_global_rect().position + Vector2(26, _coins_button.size.y / 2.0)
	for k in count:
		var coin := GlyphScript.new("coin", 58.0)
		var start := from - coin.size / 2.0 + Vector2(randf_range(-50, 50), randf_range(-40, 40))
		var end := target - coin.size / 2.0
		var bend := (start + end) / 2.0 + Vector2(randf_range(-180, 180), -160)
		coin.position = start
		coin.scale = Vector2.ZERO
		_fx.add_child(coin)
		var tween := coin.create_tween()
		tween.tween_interval(k * 0.06)
		tween.tween_property(coin, "scale", Vector2.ONE, 0.12)
		tween.tween_method(func(t: float):
			coin.position = start.lerp(bend, t).lerp(bend.lerp(end, t), t), 0.0, 1.0, 0.55) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_callback(func():
			coin.queue_free()
			_bump(_coins_button))


func _bump(control: Control) -> void:
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2(1.14, 1.14)
	control.create_tween().tween_property(control, "scale", Vector2.ONE, 0.18)


func _float_text(text: String, at: Vector2, colour: Color, delay := 0.0) -> void:
	var label := UiKit.label(text, 52, colour, true)
	label.add_theme_color_override("font_color", colour)
	_fx.add_child(label)
	label.reset_size()
	label.position = at - label.size / 2.0
	label.modulate.a = 0.0
	var tween := label.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(label, "modulate:a", 1.0, 0.08)
	tween.parallel().tween_property(label, "position:y", label.position.y - 130, 0.9) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(label.queue_free)


## Confetti falls over the whole screen.
func _confetti() -> void:
	for k in 80:
		var bit := ColorRect.new()
		bit.color = UiKit.FESTIVE[k % UiKit.FESTIVE.size()]
		bit.size = Vector2(randf_range(14, 24), randf_range(22, 36))
		bit.pivot_offset = bit.size / 2.0
		bit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bit.position = Vector2(randf() * size.x, randf_range(-300, -20))
		bit.rotation = randf() * TAU
		_fx.add_child(bit)
		var fall := randf_range(1.4, 2.4)
		var tween := bit.create_tween().set_parallel()
		tween.tween_property(bit, "position", bit.position + Vector2(randf_range(-160, 160), size.y + 400), fall) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(bit, "rotation", bit.rotation + randf_range(-9.0, 9.0), fall)
		tween.chain().tween_callback(bit.queue_free)


func _on_cell_tapped(index: int) -> void:
	if GameState.is_open(index):
		if GameState.board[index] != "":
			_show_item(GameState.board[index])
	elif GameState.cells_for_sale():
		_show_buy_cell()
	else:
		show_toast("Extra board cells go on sale at level %d." % int(GameState.rule("cells_for_sale_level", 5)))


# --- Panels ----------------------------------------------------------------

## Shows a panel over the screen. A tap outside it, or Close, closes it.
func _open_panel(title: String, body: Control) -> void:
	_close_panel(false)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.04, 0.12, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and not event.pressed:
			_close_panel())
	_overlay.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(centre)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(940, 0)
	centre.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 20)
	panel.add_child(stack)

	# Title on a tangerine ribbon
	var ribbon := PanelContainer.new()
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var ribbon_style := UiKit.art_box("button_blue", 44, 6)
	ribbon_style.content_margin_bottom = 6 + UiKit.BUTTON_LIP
	ribbon.add_theme_stylebox_override("panel", ribbon_style)
	var heading := UiKit.label(title, 48, Color.WHITE, true)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ribbon.add_child(heading)
	stack.add_child(ribbon)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	stack.add_child(scroll)

	var close := Button.new()
	close.text = "Close"
	UiKit.style_button(close, "red")
	close.pressed.connect(_close_panel)
	stack.add_child(close)

	panel.modulate.a = 0.0
	get_tree().process_frame.connect(_fit_panel.bind(panel, scroll, body), CONNECT_ONE_SHOT)


## Sizes the scroll area to its content once the layout has run, then fades
## the panel in.
func _fit_panel(panel: Variant, scroll: Variant, body: Variant) -> void:
	if not is_instance_valid(panel) or not panel.is_inside_tree():
		return
	scroll.custom_minimum_size.y = mini(1500, int(body.get_combined_minimum_size().y) + 10)
	panel.pivot_offset = panel.get_combined_minimum_size() / 2.0
	panel.scale = Vector2(0.85, 0.85)
	var tween: Tween = panel.create_tween().set_parallel()
	tween.tween_property(panel, "modulate:a", 1.0, 0.15)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_panel(show_next := true) -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	if show_next and not _panel_queue.is_empty():
		var next: Callable = _panel_queue.pop_front()
		next.call()


func _label(text: String, font_size := 32, color := INK) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _picture(id: String, side: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = GameData.texture(id)
	picture.custom_minimum_size = Vector2(side, side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.tooltip_text = GameData.display_name(id)
	return picture


func _show_item(id: String) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	var big := _picture(id, 260)
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(big)
	if GameData.is_item(id):
		var item: Dictionary = GameData.items[id]
		var chain: String = item["chain"]
		body.add_child(_label("%s, tier %d of %d" % [GameData.chains[chain]["name"], int(item["tier"]), GameData.max_tier(chain)]))
		body.add_child(_label("Worth %s coins. A customer pays %d for it." % [str(snapped(float(item["value"]), 0.01)), GameData.order_price(id)]))
		var next := GameData.next_item(id)
		if next != "":
			body.add_child(_label("Merge two to make: %s" % GameData.display_name(next)))
		else:
			body.add_child(_label("Top of its chain. It doesn't merge any further."))
		var chain_row := HFlowContainer.new()
		for other in GameData.chain_items[chain]:
			var small := _picture(other, 100)
			if other != id:
				small.modulate = Color(1, 1, 1, 0.45)
			chain_row.add_child(small)
		body.add_child(chain_row)
	else:
		var dish: Dictionary = GameData.dishes[id]
		var names: Array = []
		for ingredient in dish["ingredients"]:
			names.append(GameData.display_name(ingredient).to_lower())
		body.add_child(_label("Made at the %s from %s." % [str(GameData.stations[dish["station"]]["name"]).to_lower(), ", ".join(PackedStringArray(names))]))
		body.add_child(_label("A customer pays %d coins for it. Dishes don't merge." % int(dish["price"])))
	_open_panel(GameData.display_name(id), body)


func _show_recipes(station_id: String) -> void:
	var counts := GameState.holdings()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	for dish in GameData.recipes_for_station(station_id):
		var unlocked := GameState.recipe_unlocked(dish)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var picture := _picture(dish["id"], 130)
		if not unlocked:
			picture.modulate = Color(0.3, 0.3, 0.3, 0.6)
		row.add_child(picture)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := str(dish["name"])
		if not unlocked:
			title += "  (level %d)" % int(dish["unlock_level"])
		info.add_child(_label(title, 32, INK if unlocked else Color(0.5, 0.45, 0.4)))
		var needs := HBoxContainer.new()
		needs.add_theme_constant_override("separation", 10)
		for ingredient in dish["ingredients"]:
			var have: bool = counts.get(ingredient, 0) > 0
			var part := VBoxContainer.new()
			part.add_child(_picture(ingredient, 72))
			part.add_child(_label("have" if have else "need", 20,
					Color(0.2, 0.55, 0.25) if have else Color(0.6, 0.5, 0.4)))
			needs.add_child(part)
		info.add_child(needs)
		info.add_child(_label("Sells for %d coins" % int(dish["price"]), 26, Color(0.55, 0.38, 0.0)))
		row.add_child(info)
		body.add_child(row)
	_open_panel("%s recipes" % GameData.stations[station_id]["name"], body)


func _show_shop_info(shop_id: String) -> void:
	var shop: Dictionary = GameData.shops[shop_id]
	var shop_level := int(GameState.shop_levels.get(shop_id, 1))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.add_child(_label("Shop level %d. Each tap costs %d coins and 1 energy, and drops a random item from one of its chains. One tap every %d hours is free." % [shop_level, GameData.shop_tap_price(shop_id), int(GameState.rule("free_tap_hours", 4))]))
	for chain in shop["chains"]:
		body.add_child(_label(str(GameData.chains[chain]["name"]), 36))
		var row := HFlowContainer.new()
		for id in GameData.chain_items[chain]:
			row.add_child(_picture(id, 90))
		body.add_child(row)
	var odds := GameData.drop_odds(shop["chains"][0], shop_level)
	var parts: Array = []
	for t in odds.size():
		if float(odds[t]) > 0.0:
			parts.append("tier %d: %d%%" % [t + 1, int(round(float(odds[t]) * 100.0))])
	body.add_child(_label("Drop chances: " + ", ".join(PackedStringArray(parts)), 28))
	_open_panel(str(shop["name"]), body)


func _show_store() -> void:
	GameState.catch_up()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	body.add_child(_store_row("%d energy" % int(GameState.rule("energy_pack_amount", 20)),
			"The price doubles with each pack you buy today.", GameState.energy_pack_price(),
			func(): GameState.buy_energy_pack()))
	if GameState.cells_for_sale():
		body.add_child(_store_row("Board cell", "Opens one more cell on the board. %d still locked." % GameState.locked_cells_left(),
				int(GameState.rule("cell_price", 100)), func(): GameState.buy_cell()))
	elif GameState.locked_cells_left() > 0:
		body.add_child(_label("Extra board cells go on sale at level %d." % int(GameState.rule("cells_for_sale_level", 5)), 28, Color(0.45, 0.4, 0.35)))
	_open_panel("Store", body)


func _store_row(title: String, detail: String, price: int, buy: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(_label(title, 36))
	info.add_child(_label(detail, 24, Color(0.45, 0.4, 0.35)))
	row.add_child(info)
	var button := Button.new()
	button.text = "%d coins" % price
	button.disabled = GameState.coins < price
	button.pressed.connect(func():
		buy.call()
		_show_store())
	row.add_child(button)
	return row


func _show_buy_cell() -> void:
	var price := int(GameState.rule("cell_price", 100))
	var body := VBoxContainer.new()
	body.add_child(_label("Open one more board cell for %d coins?" % price))
	var buy := Button.new()
	buy.text = "Buy for %d coins" % price
	buy.disabled = GameState.coins < price
	buy.pressed.connect(func():
		GameState.buy_cell()
		_close_panel())
	body.add_child(buy)
	_open_panel("Board cell", body)


func _on_leveled_up(level: int, unlocks: Array, gift_coins: int, gift_energy: int) -> void:
	_confetti()
	var build := func():
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 14)
		for line in unlocks:
			body.add_child(_label(line, 34))
		body.add_child(_label("Gift: %d coins and %d energy" % [gift_coins, gift_energy], 32, Color(0.55, 0.38, 0.0)))
		_open_panel("Level %d!" % level, body)
	if _overlay:
		_panel_queue.append(build)
	else:
		build.call()


func _show_menu() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.add_child(_label("Your progress saves by itself after every move.", 28, Color(0.45, 0.4, 0.35)))
	var reset := Button.new()
	reset.text = "Start a new game"
	reset.pressed.connect(_confirm_new_game)
	body.add_child(reset)
	_open_panel("Menu", body)


func _confirm_new_game() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.add_child(_label("This wipes your coins, level and board. Start again?"))
	var yes := Button.new()
	yes.text = "Yes, start a new game"
	yes.pressed.connect(_new_game)
	body.add_child(yes)
	_open_panel("New game", body)


func _new_game() -> void:
	_panel_queue.clear()
	_close_panel()
	GameState.reset()
