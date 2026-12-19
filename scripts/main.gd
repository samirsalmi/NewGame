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
const Juice := preload("res://scripts/juice.gd")
const CompostBinScript := preload("res://scripts/compost_bin.gd")
const DockCarouselScript := preload("res://scripts/dock_carousel.gd")
const InfoStripScript := preload("res://scripts/info_strip.gd")
const MenuButtonScript := preload("res://scripts/menu_button.gd")
const GuideScript := preload("res://scripts/guide.gd")
const Picto := preload("res://scripts/picto.gd")

const CELL_SIZE := 136
const MAX_SEATS := 6
const INK := Color("1f3a56")
const BROWN := Color("4a2c1a")       # the dark brown outline and text of the glossy look
const HONEY := Color("c98a4b")
const CREAM := Color("fff4dc")
const PILL_HEIGHT := 104.0           # the pill art's own height
const PILL_KNOB := Vector2(51, 50)   # centre of the round knob at the pill art's left end
const PILL_ICON := 80.0
const PANEL_WIDTH := 940.0
const CLOSE_SIDE := 104.0
const CLIP_SIZE := Vector2(66, 205)   # the frame's red side clip, at its own size
const SOFT := Color("8a6a4f")        # quieter brown text in panels
const GOLD := Color("a5650f")        # prices and gifts in panels

var _cells: Array = []
var _cards: Array = []
var _shops: Array = []
var _stations: Array = []
var _bin: Control
var _shop_carousel: Control      # one stall at a time; swipe up or down for the next
var _station_carousel: Control   # one station at a time, the same way
var _info: Control
var _selected := -1             # the board cell whose item is selected, or -1
var _level_number: Label
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_button: Button
var _energy_button: Button
var _toast: PanelContainer
var _toast_label: Label
var _toast_pictures: Control   # a picture hint shown in the toast instead of text
var _toast_tween: Tween
var _overlay: Control
var _fx: Control                # flying coins, floating text, confetti
var _panel_queue: Array = []   # Callables that build the next panel to show
var _clock := 0.0
var _organize_glow: Control
var _guide: Control             # the first-sale guide, while it runs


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
	margin.add_theme_constant_override("margin_top", 84)  # clear of the phone's status bar
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	column.add_child(_build_top_bar())
	# Taller phones get more sky and bunting between the top bar and the guests.
	var sky := Control.new()
	sky.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(sky)
	column.add_child(_build_customers())
	column.add_child(_build_board())
	column.add_child(_build_info_row())
	column.add_child(_build_dock())

	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 55   # confetti and flying coins pass over open panels
	add_child(_fx)
	add_child(_sunlight())
	_build_toast()

	GameState.changed.connect(_refresh)
	GameState.toast.connect(show_toast)
	GameState.hint.connect(show_hint)
	GameState.merged.connect(func(i: int):
		_cells[i].squash()
		_select(i))
	GameState.compost_sold.connect(_on_compost_sold)
	GameState.item_added.connect(func(i: int): _cells[i].pop())
	GameState.served.connect(_on_served)
	GameState.seat_left.connect(_shift_cards)
	GameState.leveled_up.connect(_on_leveled_up)
	_refresh()
	if not GameState.guide_done:
		# A new player: walk them through a first sale once the screen is laid out.
		get_tree().process_frame.connect(func():
			get_tree().process_frame.connect(start_guide, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	if _organize_glow:
		_organize_glow.queue_redraw()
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
	bar.add_theme_constant_override("separation", 14)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER

	# Level: the gold shield with the number sits on the left end of the XP
	# bar, and the bar stops short of the coins so the two don't touch.
	var level := Control.new()
	level.custom_minimum_size = Vector2(220, 104)
	level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.anchor_right = 1.0
	_xp_bar.anchor_top = 0.5
	_xp_bar.anchor_bottom = 0.5
	_xp_bar.offset_left = 58
	_xp_bar.offset_right = -12
	_xp_bar.offset_top = -22
	_xp_bar.offset_bottom = 22
	_xp_text = UiKit.label("", 22, Color.WHITE, true)
	_xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_text.offset_left = 30   # centred in the part the shield doesn't cover
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_bar.add_child(_xp_text)
	level.add_child(_xp_bar)
	var badge := Juice.picture("level_shield", Vector2(92, 104))
	_level_number = UiKit.label("1", 42, Color.WHITE, true)
	_level_number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_number.offset_top = 10
	_level_number.add_theme_color_override("font_outline_color", Color("1d4f80"))
	badge.add_child(_level_number)
	level.add_child(badge)
	bar.add_child(level)

	_coins_button = _resource_pill("coin")
	_coins_button.pressed.connect(_show_store)
	bar.add_child(_coins_button)
	_energy_button = _resource_pill("energy")
	_energy_button.pressed.connect(_show_store)
	bar.add_child(_energy_button)

	var menu := MenuButtonScript.new()
	menu.pressed.connect(_show_menu)
	bar.add_child(menu)
	return bar


## A thick cream pill for coins or energy: the icon sits in the round knob at
## its left end and a green plus at the right opens the store. The pill keeps
## the art's own height, so the knob stays round.
func _resource_pill(kind: String) -> Button:
	var pill := Button.new()
	pill.custom_minimum_size = Vector2(0, PILL_HEIGHT)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := Juice.box("pill", 0, 0)
		face.content_margin_left = 100
		face.content_margin_right = 50
		face.content_margin_top = 4
		face.content_margin_bottom = 10
		if state.begins_with("hover") or state == "pressed":
			face.modulate_color = Color(0.94, 0.94, 0.9)
		pill.add_theme_stylebox_override(state, face)
	pill.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	pill.add_theme_font_override("font", UiKit.FONT_BOLD)
	pill.add_theme_font_size_override("font_size", 36)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		pill.add_theme_color_override(state, BROWN)
	pill.add_theme_constant_override("outline_size", 0)
	var icon := GlyphScript.new(kind, PILL_ICON)
	icon.position = PILL_KNOB - icon.size / 2.0
	pill.add_child(icon)
	var plus := Control.new()
	plus.size = Vector2(40, 40)
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus.draw.connect(func():
		var c := Vector2(20, 20)
		plus.draw_circle(c + Vector2(0, 2), 19, Color("2e7d1e"))
		plus.draw_circle(c, 19, Color("6cc24a"))
		plus.draw_circle(c + Vector2(-5, -6), 6, Color(1, 1, 1, 0.45))
		plus.draw_arc(c, 19, 0, TAU, 32, BROWN, 2.5, true)
		plus.draw_line(c - Vector2(10, 0), c + Vector2(10, 0), Color.WHITE, 6.0, true)
		plus.draw_line(c - Vector2(0, 10), c + Vector2(0, 10), Color.WHITE, 6.0, true))
	pill.add_child(plus)
	pill.resized.connect(func():
		plus.position = Vector2(pill.size.x - 46, PILL_KNOB.y - 20))
	return pill


func _build_customers() -> Control:
	# Six orders in a row; drag the row sideways to see them all.
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 356)
	scroll.follow_focus = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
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
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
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
	# One stall, then one station, then the compost bin. Swipe a stall or
	# station up or down to bring in the next one.
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", 16)
	_shop_carousel = DockCarouselScript.new()
	dock.add_child(_shop_carousel)
	for shop_id in GameState.owned_shops:
		var tile := ShopTileScript.new()
		tile.setup(shop_id)
		tile.info_requested.connect(_show_shop_info)
		_shop_carousel.add_page(tile)
		_shops.append(tile)
	_station_carousel = DockCarouselScript.new()
	_station_carousel.expand = true
	dock.add_child(_station_carousel)
	for station_id in GameState.owned_stations:
		var station := StationPanelScript.new()
		station.setup(station_id)
		station.opened.connect(_show_station)
		_station_carousel.add_page(station)
		_stations.append(station)
	_bin = CompostBinScript.new()
	dock.add_child(_bin)
	return dock


## Under the board: the item info ribbon, and the Organize basket that lines
## matching items up side by side.
func _build_info_row() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_info = InfoStripScript.new()
	_info.info_requested.connect(_show_item)
	row.add_child(_info)
	var organize := TextureButton.new()
	organize.texture_normal = Juice.texture("organize_basket")
	organize.ignore_texture_size = true
	organize.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	organize.custom_minimum_size = Vector2(124, 104)
	organize.pressed.connect(func():
		organize.pivot_offset = organize.size / 2.0
		organize.scale = Vector2(0.85, 0.85)
		organize.create_tween().tween_property(organize, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		_select(-1)
		GameState.organize())
	var glow := Control.new()   # a soft gold glow that breathes behind the basket
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.show_behind_parent = true
	glow.draw.connect(func():
		var a := 0.22 + 0.12 * sin(Time.get_ticks_msec() / 400.0)
		for k in 4:
			glow.draw_circle(glow.size / 2.0, 30.0 + k * 9.0, Color(1.0, 0.85, 0.3, a / (k + 1.5))))
	organize.add_child(glow)
	row.add_child(organize)
	_organize_glow = glow
	return row


## Golden late-morning light from the upper left, laid over the whole screen.
func _sunlight() -> Control:
	var light := ColorRect.new()
	light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
render_mode blend_add;
void fragment() {
	float sun = smoothstep(1.0, 0.0, distance(UV * vec2(0.6, 1.0), vec2(0.0, 0.0)));
	COLOR = vec4(vec3(1.0, 0.78, 0.4) * sun * 0.10, 1.0);
}"""
	m.shader = sh
	light.material = m
	return light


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
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_toast_label)
	_toast.add_child(stack)
	_toast.modulate.a = 0.0
	_toast.z_index = 60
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
	_bin.refresh()
	if _selected >= 0 and (not GameState.is_open(_selected) or GameState.board[_selected] == ""):
		_select(-1)
	elif _selected >= 0:
		_info.show_item(GameState.board[_selected])


## Selects a board cell: golden brackets on it and its details in the info strip.
func _select(index: int) -> void:
	if _selected >= 0 and _selected < _cells.size():
		_cells[_selected].set_selected(false)
	_selected = index
	if index >= 0 and GameState.board[index] != "":
		_cells[index].set_selected(true)
		_info.show_item(GameState.board[index])
	else:
		_selected = -1
		_info.show_item("")


func _refresh_top_bar() -> void:
	_level_number.text = str(GameState.level)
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
	_toast_label.visible = true
	if is_instance_valid(_toast_pictures):
		_toast_pictures.queue_free()
		_toast_pictures = null
	_pop_toast()


## Shows a short message made of pictures (see picto.gd) in the toast.
func show_hint(tokens: Array) -> void:
	_toast_label.visible = false
	if is_instance_valid(_toast_pictures):
		_toast_pictures.free()
	_toast_pictures = Picto.row(tokens, 84.0, Color.WHITE, true)
	_toast_label.get_parent().add_child(_toast_pictures)
	_pop_toast()


func _pop_toast() -> void:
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


func _on_served(seat: int, coins: int, _xp: int) -> void:
	if seat >= _cards.size():
		return
	var card: Control = _cards[seat]
	card.celebrate()
	var at := card.get_global_rect().get_center()
	_thumbs_up(card.order_centre())
	_fly_coins(at, clampi(2 + coins / 8, 3, 8))


## A green thumbs-up pops out of a customer's order box when they're served,
## bounces, floats up a little and fades.
func _thumbs_up(at: Vector2) -> void:
	var thumb := GlyphScript.new("thumb", 120.0)
	thumb.position = at - thumb.size / 2.0
	thumb.scale = Vector2(0.2, 0.2)
	thumb.rotation = -0.4
	_fx.add_child(thumb)
	Juice.sparkle_burst(_fx, at, 8, 130.0, 56.0)
	var tween := thumb.create_tween()
	tween.tween_property(thumb, "scale", Vector2(1.2, 1.2), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(thumb, "rotation", 0.0, 0.22)
	tween.tween_property(thumb, "scale", Vector2.ONE, 0.12)
	tween.tween_interval(0.35)
	tween.tween_property(thumb, "position:y", thumb.position.y - 60.0, 0.35).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(thumb, "modulate:a", 0.0, 0.35)
	tween.tween_callback(thumb.queue_free)


## A customer left `seat`: the cards from there on slide in from the right, so
## the row looks as if everyone moved one place left.
func _shift_cards(seat: int) -> void:
	var step: float = _cards[0].size.x + float(_cards[0].get_parent().get_theme_constant("separation"))
	for card in _cards:
		if card.seat >= seat:
			card.slide_in(step, 0.04 * (card.seat - seat))


# --- Effects ---------------------------------------------------------------

## Coins burst out of a point, hang for a moment, then arc to the coin counter,
## which bounces as they land.
func _fly_coins(from: Vector2, count: int) -> void:
	var target := _coins_button.get_global_rect().position + PILL_KNOB
	Juice.sparkle_burst(_fx, from, 6, 150.0, 70.0)
	for k in count:
		var coin := GlyphScript.new("coin", 64.0)
		var centre := from - coin.size / 2.0
		var start := centre + Vector2.RIGHT.rotated(TAU * k / count + randf() * 0.5) * randf_range(70, 140)
		var end := target - coin.size / 2.0
		var bend := (start + end) / 2.0 + Vector2(randf_range(-180, 180), -160)
		coin.position = centre
		coin.scale = Vector2.ZERO
		_fx.add_child(coin)
		var tween := coin.create_tween()
		tween.tween_property(coin, "scale", Vector2(1.15, 1.15), 0.14)
		tween.parallel().tween_property(coin, "position", start, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(coin, "scale", Vector2.ONE, 0.1)
		tween.tween_interval(0.08 + k * 0.05)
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


func _on_compost_sold(bags: int, coins: int) -> void:
	var at := _bin.get_global_rect().get_center()
	_fly_coins(at, clampi(2 + bags * 2, 3, 8))
	_float_text("+%d" % coins, at + Vector2(0, -60), UiKit.SUN)


## First tap selects an item (details in the info strip); a second tap on it
## opens its full card.
func _on_cell_tapped(index: int) -> void:
	if GameState.is_open(index):
		if GameState.board[index] == "":
			_select(-1)
		elif _selected == index:
			_show_item(GameState.board[index])
		else:
			_select(index)
	elif GameState.cells_for_sale():
		_show_buy_cell()
	else:
		show_hint(["tile", "lock", "level:%d" % int(GameState.rule("cells_for_sale_level", 5))])


# --- Panels ----------------------------------------------------------------

## Shows a panel over the screen, in the glossy look: a honey-wood frame round
## a cream card, the title on a red ribbon across its top edge and a round red
## X on its top-right corner. A tap outside it, or the X, closes it.
func _open_panel(title: String, body: Control) -> void:
	_close_panel(false)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.z_index = 50   # over the bouncing badges and ready ticks
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.08, 0.03, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and not event.pressed:
			_close_panel())
	_overlay.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(centre)
	# A plain holder, so the ribbon and the X can stick out past the frame
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(holder)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	var frame := Juice.box("panel_frame", 100, 50)
	frame.content_margin_top = 112       # room under the title ribbon
	frame.content_margin_bottom = 96
	panel.add_theme_stylebox_override("panel", frame)
	holder.add_child(panel)
	# Red clips on the middle of each side, when the panel is tall enough
	var clips: Array = []
	for flip in [false, true]:
		var clip := Juice.picture("panel_clip", CLIP_SIZE)
		clip.flip_h = flip
		holder.add_child(clip)
		clips.append(clip)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	panel.add_child(scroll)

	# Title on a glossy red ribbon across the top edge
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 86, 10))
	var heading := UiKit.label(title, 46, Color.WHITE, true)
	heading.add_theme_color_override("font_outline_color", Color("7a1a14"))
	heading.add_theme_color_override("font_shadow_color", Color(0.3, 0.05, 0.02, 0.5))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.offset_top = -4
	ribbon.add_child(heading)
	holder.add_child(ribbon)

	var close := TextureButton.new()
	close.texture_normal = Juice.texture("button_close")
	close.ignore_texture_size = true
	close.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	close.size = Vector2(CLOSE_SIDE, CLOSE_SIDE)
	close.pressed.connect(_close_panel)
	close.button_down.connect(func():
		close.pivot_offset = close.size / 2.0
		close.scale = Vector2(0.88, 0.88))
	close.button_up.connect(func(): close.scale = Vector2.ONE)
	holder.add_child(close)

	holder.modulate.a = 0.0
	get_tree().process_frame.connect(_fit_panel.bind(holder, panel, scroll, body, ribbon, close, clips), CONNECT_ONE_SHOT)


## Sizes the scroll area to its content once the layout has run, places the
## ribbon and the X on the frame, then pops the panel in.
func _fit_panel(holder: Variant, panel: Variant, scroll: Variant, body: Variant, ribbon: Variant, close: Variant, clips: Array) -> void:
	if not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	var room := int(size.y) - 520    # keeps the frame clear of the screen's edges
	scroll.custom_minimum_size.y = clampi(int(body.get_combined_minimum_size().y) + 10, 120, maxi(400, room))
	panel.reset_size()
	var panel_size: Vector2 = panel.get_combined_minimum_size()
	panel.size = panel_size
	holder.custom_minimum_size = panel_size
	var ribbon_size: Vector2 = ribbon.get_combined_minimum_size()
	ribbon_size.x = clampf(maxf(ribbon_size.x, 460.0), 0.0, panel_size.x - 2.0 * CLOSE_SIDE)
	ribbon.size = ribbon_size
	ribbon.position = Vector2((panel_size.x - ribbon_size.x) / 2.0, -ribbon_size.y / 2.0 + 18)
	close.position = Vector2(panel_size.x - CLOSE_SIDE + 22, -30)
	for k in clips.size():
		var clip: Control = clips[k]
		clip.visible = panel_size.y >= CLIP_SIZE.y + 260.0   # clear of the corner caps
		clip.position = Vector2(0.0 if k == 0 else panel_size.x - CLIP_SIZE.x, (panel_size.y - CLIP_SIZE.y) / 2.0)
	holder.pivot_offset = panel_size / 2.0
	holder.scale = Vector2(0.85, 0.85)
	var tween: Tween = holder.create_tween().set_parallel()
	tween.tween_property(holder, "modulate:a", 1.0, 0.15)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_panel(show_next := true) -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	if show_next and not _panel_queue.is_empty():
		var next: Callable = _panel_queue.pop_front()
		next.call()


func _label(text: String, font_size := 32, color := BROWN) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _title(text: String, font_size := 36, color := BROWN, wrap := true) -> Label:
	var label := _label(text, font_size, color)
	label.add_theme_font_override("font", UiKit.FONT_BOLD)
	if not wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


## A soft cream card with a honey edge, for one row or section of a panel.
func _card(content: Control, padding := 20) -> PanelContainer:
	var card := PanelContainer.new()
	var style := UiKit.box(Color("fffaee"), 26, 0, 3, Color(HONEY, 0.75))
	style.shadow_color = Color(BROWN, 0.12)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 3)
	UiKit.margins(style, padding, padding * 0.8)
	card.add_theme_stylebox_override("panel", style)
	card.add_child(content)
	return card


## A small sunken slot for an item picture in a panel.
func _slot(id: String, side: int, dim := false) -> PanelContainer:
	var slot := PanelContainer.new()
	var style := UiKit.box(Color("f3e2bf"), 18, 0, 2, Color(HONEY, 0.6))
	UiKit.margins(style, 4, 4)
	slot.add_theme_stylebox_override("panel", style)
	var picture := _picture(id, side)
	if id != "":
		picture.material = Juice.shine_material()
	if dim:
		picture.modulate = Color(1, 1, 1, 0.4)
	slot.add_child(picture)
	return slot


func _picture(id: String, side: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = GameData.texture(id) if id != "" else null
	picture.custom_minimum_size = Vector2(side, side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return picture


func _show_item(id: String) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	var big := _picture(id, 240)
	big.material = Juice.shine_material()
	big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(big)
	# What it makes (two merge into the next) or how it is made, in pictures
	var facts: Array = []
	if GameData.is_item(id):
		facts.append(Picto.merge(id))
	else:
		facts.append(Picto.recipe(id, true))
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 22)
	for tokens in facts:
		lines.add_child(Picto.row(tokens, Picto.fit_side(tokens, 780.0), BROWN))
	body.add_child(_card(lines, 22))
	if GameData.is_item(id):
		# The whole chain, this item lit and the rest faded
		var chain: String = GameData.items[id]["chain"]
		var chain_row := HFlowContainer.new()
		chain_row.alignment = FlowContainer.ALIGNMENT_CENTER
		chain_row.add_theme_constant_override("h_separation", 10)
		chain_row.add_theme_constant_override("v_separation", 10)
		var items: Array = GameData.chain_items[chain]
		for k in items.size():
			var other: String = items[k]
			if k > 0:
				var arrow := GlyphScript.new("arrow", 30.0, SOFT)
				arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				chain_row.add_child(arrow)
			chain_row.add_child(_slot(other, 84, other != id))
		body.add_child(chain_row)
	_open_panel(GameData.display_name(id), body)


## The cutting board (or another station) opened: what is on it, one slot per
## ingredient kind, and the recipes. Tap an ingredient to put it back on the board.
func _show_station(station_id: String) -> void:
	var filled: Dictionary = GameState.station_slots.get(station_id, {})
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 24)
	for chain in GameData.station_chains(station_id):
		if not filled.has(chain) and not _chain_sold(chain):
			continue
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		var slot := _slot(filled.get(chain, ""), 150)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP
		if filled.has(chain):
			var chain_id: String = chain
			slot.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
					GameState.station_take_back(station_id, chain_id)
					_show_station(station_id))
		if filled.has(chain):
			# A small "put back" arrow: tap it to send it back to the board
			var back := GlyphScript.new("back", 58.0, Color("1c7d75"))
			back.position = Vector2(104, -18)
			slot.get_child(0).add_child(back)   # on the picture, so the slot doesn't stretch it
		else:
			# A faded first item of the chain shows what kind goes here
			var ghost := _picture(GameData.chain_items[chain][0], 150)
			ghost.modulate = Color(1, 1, 1, 0.3)
			ghost.position = Vector2(4, 4)
			ghost.size = Vector2(150, 150)
			slot.add_child(ghost)
		column.add_child(slot)
		slots.add_child(column)
	body.add_child(_card(slots, 24))
	# The recipe book, as a picture button
	var recipes := Button.new()
	recipes.name = "Recipes"
	UiKit.style_button(recipes, "blue", 34, 30)
	recipes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	recipes.custom_minimum_size = Vector2(220, 110)
	var book := Juice.picture("recipe_book", Vector2(96, 96))
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -48
	book.offset_right = 48
	book.offset_top = -56
	book.offset_bottom = 40
	recipes.add_child(book)
	recipes.pressed.connect(_show_recipes.bind(station_id))
	body.add_child(recipes)
	_open_panel(str(GameData.stations[station_id]["name"]), body)


## Whether one of the player's shops sells this chain.
func _chain_sold(chain: String) -> bool:
	for shop in GameState.owned_shops:
		if GameData.shops[shop]["chains"].has(chain):
			return true
	return false


func _show_recipes(station_id: String) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	for dish in GameData.recipes_for_station(station_id):
		var unlocked := GameState.recipe_unlocked(dish)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		# ingredients (ticked when you have them) = dish
		var tokens := Picto.recipe(dish["id"], unlocked, false)
		var recipe := Picto.row(tokens, Picto.fit_side(tokens, 560.0, 96.0), BROWN)
		recipe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(recipe)
		var reward: Array = ["coin:%d" % int(dish["price"])] if unlocked \
				else ["lock", "level:%d" % int(dish["unlock_level"])]
		var tail := Picto.row(reward, 66.0, GOLD)
		tail.custom_minimum_size = Vector2(190, 0)
		row.add_child(tail)
		var card := _card(row, 18)
		if not unlocked:
			recipe.modulate = Color(0.55, 0.5, 0.5, 0.7)
		body.add_child(card)
	_open_panel("Recipes", body)


func _show_shop_info(shop_id: String) -> void:
	var shop: Dictionary = GameData.shops[shop_id]
	var shop_level := int(GameState.shop_levels.get(shop_id, 1))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	# A tap costs coins and energy; one tap every few hours is free
	var costs := VBoxContainer.new()
	costs.add_theme_constant_override("separation", 14)
	costs.add_child(Picto.row(["tap", "=", "coin:%d" % GameData.shop_tap_price(shop_id), "energy:1"], 76.0, BROWN))
	costs.add_child(Picto.row(["clock", "t:%dh" % int(GameState.rule("free_tap_hours", 4)), ">", "tap", "=", "coin:0"], 76.0, BROWN))
	body.add_child(_card(costs))
	# What it drops: every item of its chain, with the chance under the ones
	# a tap can give at this shop level
	var odds := GameData.drop_odds(shop["chains"][0], shop_level)
	for chain in shop["chains"]:
		var row := HFlowContainer.new()
		row.alignment = FlowContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("h_separation", 12)
		row.add_theme_constant_override("v_separation", 12)
		var items: Array = GameData.chain_items[chain]
		for k in items.size():
			var part := VBoxContainer.new()
			part.add_theme_constant_override("separation", 2)
			var chance := float(odds[k]) if chain == shop["chains"][0] and k < odds.size() else 0.0
			part.add_child(_slot(items[k], 84, chance <= 0.0))
			var mark := _title("%d%%" % int(round(chance * 100.0)) if chance > 0.0 else " ", 24, GOLD, false)
			mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			part.add_child(mark)
			row.add_child(part)
		body.add_child(_card(row))
	_open_panel(str(shop["name"]), body)


func _show_store() -> void:
	GameState.catch_up()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var pack_price := GameState.energy_pack_price()
	# +20 energy; the faded price after it is what the next pack costs today
	body.add_child(_store_row(["energy:+%d" % int(GameState.rule("energy_pack_amount", 20))],
			[">", "coin:%d" % (pack_price * 2)], pack_price, func(): GameState.buy_energy_pack()))
	if GameState.cells_for_sale():
		body.add_child(_store_row(["tile", "t:+1"], ["lock", "t:x%d" % GameState.locked_cells_left()],
				int(GameState.rule("cell_price", 100)), func(): GameState.buy_cell()))
	elif GameState.locked_cells_left() > 0:
		body.add_child(_card(Picto.row(["tile", "lock", "level:%d" % int(GameState.rule("cells_for_sale_level", 5))], 80.0, SOFT)))
	_open_panel("Store", body)


func _store_row(what: Array, detail: Array, price: int, buy: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	var main_row := Picto.row(what, 96.0, BROWN)
	main_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	info.add_child(main_row)
	var small := Picto.row(detail, 44.0, SOFT)
	small.alignment = BoxContainer.ALIGNMENT_BEGIN
	small.modulate = Color(1, 1, 1, 0.75)
	info.add_child(small)
	row.add_child(info)
	row.add_child(_price_button(price, func():
		buy.call()
		_show_store()))
	return _card(row, 22)


## A glossy green button showing a price with a coin.
func _price_button(price: int, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = str(price)
	UiKit.style_button(button, "green", 34, 26)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.get_theme_stylebox(state).content_margin_left = 76
	button.custom_minimum_size = Vector2(190, 0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var coin := GlyphScript.new("coin", 54.0)
	button.add_child(coin)
	button.resized.connect(func(): coin.position = Vector2(16, (button.size.y - UiKit.BUTTON_LIP - coin.size.y) / 2.0))
	button.disabled = GameState.coins < price
	button.pressed.connect(on_press)
	return button


func _show_buy_cell() -> void:
	var price := int(GameState.rule("cell_price", 100))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.add_child(Picto.row(["lock", ">", "tile"], 110.0, BROWN))
	var buy := _price_button(price, func():
		GameState.buy_cell()
		_close_panel())
	buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(buy)
	_open_panel("Board cell", body)


func _on_leveled_up(level: int, unlocks: Array, gift_coins: int, gift_energy: int) -> void:
	_confetti()
	var build := func():
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 16)
		var news := VBoxContainer.new()
		news.add_theme_constant_override("separation", 8)
		for line in unlocks:
			if line is Array:
				news.add_child(Picto.row(line, Picto.fit_side(line, 760.0, 84.0), BROWN))
			else:
				news.add_child(_label(str(line), 32))
		if not unlocks.is_empty():
			body.add_child(_card(news))
		var gift := HBoxContainer.new()
		gift.alignment = BoxContainer.ALIGNMENT_CENTER
		gift.add_theme_constant_override("separation", 14)
		gift.add_child(GlyphScript.new("coin", 64.0))
		gift.add_child(_title("+%d" % gift_coins, 40, GOLD, false))
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(20, 0)
		gift.add_child(spacer)
		gift.add_child(GlyphScript.new("energy", 64.0))
		gift.add_child(_title("+%d" % gift_energy, 40, GOLD, false))
		body.add_child(gift)
		_open_panel("Level %d!" % level, body)
	if _overlay:
		_panel_queue.append(build)
	else:
		build.call()


# --- The first-sale guide ------------------------------------------------------

## Starts the guided first sale (on a new game, or from the menu). Says so
## instead when the board has no room for the guide's items.
func start_guide() -> bool:
	if is_instance_valid(_guide) or not is_inside_tree():
		return false
	if not GameState.guide_start():
		var missing := GameState.guide_room_missing()
		show_hint(["grid", "no", "t: ", "t:+%d" % missing, "tile"])
		return false
	_select(-1)
	_customers_scroll().scroll_horizontal = 0
	_guide = GuideScript.new()
	_guide.main = self
	_guide.finished.connect(_on_guide_finished)
	add_child(_guide)
	return true


func _customers_scroll() -> ScrollContainer:
	return _cards[0].get_parent().get_parent()


func _on_guide_finished(completed: bool) -> void:
	_guide = null
	if not completed:
		show_hint(["menu", ">", "tap"])
		return
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var dish := _picture("carrot_and_apple_salad", 200)
	dish.material = Juice.shine_material()
	dish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(dish)
	var paid := GameData.order_price("carrot_and_apple_salad")
	body.add_child(Picto.row(["coin:+%d" % paid], 96.0, GOLD))
	# The whole game in one line: buy, merge, cook, serve
	var loop: Array = ["stall:fruit_stall", ">", "lemon", "+", "lemon", ">", "station:cutting_board", ">", "guest"]
	body.add_child(_card(Picto.row(loop, Picto.fit_side(loop, 780.0, 90.0), BROWN), 24))
	var play := Button.new()
	play.name = "Play"
	UiKit.style_button(play, "green", 38, 50)
	play.custom_minimum_size = Vector2(240, 110)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var triangle := GlyphScript.new("play", 80.0, Color.WHITE)
	triangle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	triangle.position -= Vector2(0, 6)
	play.add_child(triangle)
	play.pressed.connect(_close_panel)
	body.add_child(play)
	_confetti()
	_open_panel("First sale!", body)


func _show_menu() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var guide := Button.new()
	guide.text = "Play the guide"
	UiKit.style_button(guide, "blue", 34, 40)
	guide.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	guide.pressed.connect(func():
		_panel_queue.clear()
		_close_panel()
		start_guide())
	body.add_child(guide)
	var reset := Button.new()
	reset.text = "Start a new game"
	UiKit.style_button(reset, "red", 34, 40)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(_confirm_new_game)
	body.add_child(reset)
	_open_panel("Menu", body)


func _confirm_new_game() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	# Your level, coins and board all go
	body.add_child(Picto.row(["level:%d" % GameState.level, "coin:%d" % GameState.coins, "grid", ">", "no"], 84.0, BROWN))
	var question := _label("This wipes your coins, level and board. Start again?", 30, SOFT)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(question)
	var yes := Button.new()
	yes.text = "Yes, start a new game"
	UiKit.style_button(yes, "red", 34, 40)
	yes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	yes.pressed.connect(_new_game)
	body.add_child(yes)
	_open_panel("New game", body)


func _new_game() -> void:
	_panel_queue.clear()
	_close_panel()
	if is_instance_valid(_guide):
		_guide.finished.disconnect(_on_guide_finished)
		_guide.skip()
		_guide = null
	GameState.reset()
	start_guide.call_deferred()   # a new game starts with the guide again
