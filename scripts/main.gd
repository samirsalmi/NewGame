extends Control
## The one game screen: top bar, customers, board, shop and station, plus the
## panels that slide over it. Built in code so it follows the data files.

const CellScript := preload("res://scripts/cell.gd")
const CustomerCardScript := preload("res://scripts/customer_card.gd")
const StallDockScript := preload("res://scripts/stall_dock.gd")
const StationGridScript := preload("res://scripts/station_grid.gd")
const BackdropScript := preload("res://scripts/backdrop.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const CompostBinScript := preload("res://scripts/compost_bin.gd")
const InfoStripScript := preload("res://scripts/info_strip.gd")
const MenuButtonScript := preload("res://scripts/menu_button.gd")
const GuideScript := preload("res://scripts/guide.gd")
const Picto := preload("res://scripts/picto.gd")

const CELL_SIZE := 124
const MAX_SEATS := 7   # 6 customers, plus the guide's extra one while it runs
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
var _bin: Control
var _stall_dock: Control         # one stall at a time; swipe sideways for the kind, up or down for copies
var _grid: Control               # the station grid of machines
var _market_button: TextureButton
var _rewards_button: TextureButton
var _rewards_count: Label
var _workshop_button: TextureButton
var _info: Control
var _selected := -1             # the board cell whose item is selected, or -1
var _level_number: Label
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_button: Button
var _energy_button: Button
var _bolts_button: Button
var _workshop_tab := "stalls"
var _toast: PanelContainer
var _toast_label: Label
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
	margin.add_theme_constant_override("margin_top", 76)  # clear of the phone's status bar
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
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
	GameState.layout_changed.connect(_rebuild_dock)
	GameState.built.connect(_on_built)
	GameState.toast.connect(show_toast)
	GameState.merged.connect(func(i: int):
		_cells[i].squash()
		_select(i))
	GameState.compost_sold.connect(_on_compost_sold)
	GameState.item_added.connect(func(i: int): _cells[i].pop())
	GameState.served.connect(_on_served)
	GameState.seat_left.connect(_shift_cards)
	GameState.leveled_up.connect(_on_leveled_up)
	_rebuild_dock()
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
		_stall_dock.refresh()


# --- Building the screen ---------------------------------------------------

func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 14)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER

	# Level: the gold shield with the number sits on the left end of the XP
	# bar, and the bar stops short of the coins so the two don't touch.
	var level := Control.new()
	level.custom_minimum_size = Vector2(170, 104)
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
	_coins_button.pressed.connect(_show_market)
	bar.add_child(_coins_button)
	_energy_button = _resource_pill("energy")
	_energy_button.pressed.connect(_show_market)
	bar.add_child(_energy_button)
	_bolts_button = _resource_pill("bolt", false)
	_bolts_button.pressed.connect(_show_market)
	bar.add_child(_bolts_button)

	var menu := MenuButtonScript.new()
	menu.pressed.connect(_show_menu)
	bar.add_child(menu)
	return bar


## A thick cream pill for coins, energy or bolts: the icon sits in the round
## knob at its left end and a green plus at the right opens the market. The
## pill keeps the art's own height, so the knob stays round.
func _resource_pill(kind: String, with_plus := true) -> Button:
	var pill := Button.new()
	pill.custom_minimum_size = Vector2(0, PILL_HEIGHT)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := Juice.box("pill", 0, 0)
		face.content_margin_left = 96
		face.content_margin_right = 46 if with_plus else 26
		face.content_margin_top = 4
		face.content_margin_bottom = 10
		if state.begins_with("hover") or state == "pressed":
			face.modulate_color = Color(0.94, 0.94, 0.9)
		pill.add_theme_stylebox_override(state, face)
	pill.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	pill.add_theme_font_override("font", UiKit.FONT_BOLD)
	pill.add_theme_font_size_override("font_size", 34)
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
	plus.visible = with_plus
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
	# One stall (swipe sideways for the kind, up or down for copies), the
	# station grid of machines, then the compost bin.
	# The stall sits over the compost bin on the left; the station grid takes
	# the rest of the width, so its slots are big enough for a thumb.
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", 10)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	dock.add_child(left)
	_stall_dock = StallDockScript.new()
	_stall_dock.info_target = _show_shop_info
	left.add_child(_stall_dock)
	_bin = CompostBinScript.new()
	left.add_child(_bin)
	_grid = StationGridScript.new()
	_grid.opened.connect(_show_machine)
	dock.add_child(_grid)
	return dock


## Stalls or machines were added, merged or moved: the dock follows.
func _rebuild_dock() -> void:
	if _stall_dock == null:
		return
	if _stall_dock.tiles.size() != GameState.stalls.size() or _dock_uids() != _stall_uids():
		_stall_dock.rebuild()
	_grid.refresh()


func _dock_uids() -> Array:
	return _stall_dock.tiles.map(func(t): return t.uid)


func _stall_uids() -> Array:
	return GameState.stalls.map(func(s): return int(s["uid"]))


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
	organize.custom_minimum_size = Vector2(124, 112)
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
	_market_button = _round_button("button_market", _show_market)
	row.add_child(_market_button)
	_workshop_button = _round_button("button_workshop", func(): _show_workshop())
	row.add_child(_workshop_button)
	_rewards_button = _round_button("gift_box", func(): _show_rewards())
	_rewards_count = UiKit.label("", 26, Color.WHITE, true)
	_rewards_count.position = Vector2(60, -8)
	_rewards_button.add_child(_rewards_count)
	row.add_child(_rewards_button)
	_refresh_rewards_button()
	GameState.changed.connect(_refresh_rewards_button)
	return row


## The gift button shows only while level-up rewards wait, with how many.
func _refresh_rewards_button() -> void:
	if not is_instance_valid(_rewards_button):
		return
	var n := GameState.rewards.size()
	_rewards_button.visible = n > 0
	_rewards_count.text = str(n)


## A round honey-wood picture button (the market and the workshop).
func _round_button(art: String, on_press: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = Juice.texture(art)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = Vector2(112, 112)
	button.pressed.connect(func():
		button.pivot_offset = button.size / 2.0
		button.scale = Vector2(0.85, 0.85)
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		on_press.call())
	return button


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
	_toast.add_child(_toast_label)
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
	_stall_dock.refresh()
	_grid.refresh()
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
	_bolts_button.text = str(GameState.bolts)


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


func _on_served(seat: int, coins: int, _xp: int) -> void:
	if seat >= _cards.size():
		return
	var card: Control = _cards[seat]
	card.celebrate()
	var at := card.get_global_rect().get_center()
	_thumbs_up(card.order_centre())
	if coins > 0:   # a practice sale in the guide pays nothing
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
		show_toast("Board cells go on sale at level %d." % int(GameState.rule("cells_for_sale_level", 5)))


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
	pass_presses(body)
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


## Lets presses on a panel's cards, rows and pictures through to the scroll
## area, so a long panel scrolls with a finger drag. Buttons and slots that
## take taps still get them.
static func pass_presses(node: Node) -> void:
	if node is Control and not node is BaseButton and node.mouse_filter == Control.MOUSE_FILTER_STOP:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		pass_presses(child)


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


## A slot for an item as far as the player knows it: its picture once found,
## a dark shape for the next one, a padlock for the rest.
func _seen_slot(id: String, side: int) -> PanelContainer:
	var token := Picto.seen(id)
	var slot := PanelContainer.new()
	var style := UiKit.box(Color("f3e2bf"), 18, 0, 2, Color(HONEY, 0.6))
	UiKit.margins(style, 4, 4)
	slot.add_theme_stylebox_override("panel", style)
	slot.add_child(Picto.make(token, float(side), BROWN))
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
		lines.add_child(Picto.row(tokens, Picto.fit_side(tokens, 820.0, 130.0), BROWN))
	body.add_child(_card(lines, 22))
	if GameData.is_item(id):
		# The chain so far: found items, the next one as a shadow, the rest locked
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
			chain_row.add_child(_seen_slot(other, 100))
		body.add_child(chain_row)
	_open_panel(GameData.display_name(id), body)


## A machine opened: what is in it (tap one to put it back on the board), what
## it is doing, and its recipe book.
func _show_machine(uid: int) -> void:
	var m := GameState.machine(uid)
	if m.is_empty():
		return
	var kind: String = m["kind"]
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	# The machine with its level, and how fast that level is
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 20)
	head.add_child(Picto.make("machine:%s:%d" % [kind, int(m["level"])], 130.0, BROWN))
	var speeds: Array = GameState.rule("machine_speed", [1.0])
	head.add_child(Picto.row(["clock", "t:x%s" % _speed_text(float(speeds[int(m["level"]) - 1]))], 60.0, BROWN))
	body.add_child(head)
	if GameState.machine_running(m) or GameState.machine_done(m):
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 18)
		var tokens: Array = Picto.recipe(m["recipe"], false, false)
		line.add_child(Picto.row(tokens, Picto.fit_side(tokens, 700.0, 100.0), BROWN))
		body.add_child(_card(line, 22))
		var action := Button.new()
		action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if GameState.machine_done(m):
			action.text = "Collect"
			UiKit.style_button(action, "green", 34, 40)
			action.pressed.connect(func():
				GameState.machine_collect(uid)
				_close_panel())
		else:
			action.text = "Stop  " + GameState.time_text(GameState.machine_seconds_left(m))
			UiKit.style_button(action, "red", 34, 40)
			action.pressed.connect(func():
				GameState.machine_stop(uid)
				_show_machine(uid))
		body.add_child(action)
	else:
		# The ingredients in it, each with a put-back arrow, and empty slots
		var slots := HBoxContainer.new()
		slots.alignment = BoxContainer.ALIGNMENT_CENTER
		slots.add_theme_constant_override("separation", 18)
		var contents: Array = m["contents"]
		for k in maxi(2, contents.size() + (1 if contents.size() < 5 else 0)):
			var id: String = contents[k] if k < contents.size() else ""
			var slot := _slot(id, 120)
			if id != "":
				slot.mouse_filter = Control.MOUSE_FILTER_STOP
				var index := k
				slot.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
						GameState.machine_take_back(uid, index)
						_show_machine(uid))
				var back := GlyphScript.new("back", 50.0, Color("1c7d75"))
				back.position = Vector2(80, -16)
				slot.get_child(0).add_child(back)
			slots.add_child(slot)
		body.add_child(_card(slots, 22))
		var ready := GameState.machine_ready_recipe(m)
		if not ready.is_empty():
			var start := Button.new()
			start.text = "Start  " + GameState.time_text(GameData.recipe_seconds(ready["id"], int(m["level"])))
			UiKit.style_button(start, "green", 34, 40)
			start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			start.pressed.connect(func():
				GameState.machine_start(uid)
				_close_panel())
			body.add_child(start)
	body.add_child(_book_button(func(): _show_recipes(kind, int(m["level"]))))
	_open_panel(str(GameData.machines[kind]["name"]), body)


func _speed_text(speed: float) -> String:
	return str(speed).trim_suffix(".0")


## The recipe book, as a picture button.
func _book_button(on_press: Callable) -> Button:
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
	recipes.pressed.connect(on_press)
	return recipes


## A machine's recipes: ingredients = result, with its price or time, or the
## lock: the level shield for the player level, the machine with a level on
## it for the machine level it needs.
func _show_recipes(kind: String, machine_level := 1) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	for recipe in GameData.recipes_for(kind):
		var level_ok := GameState.recipe_unlocked(recipe)
		var machine_ok := machine_level >= int(recipe["machine_level"])
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var known := level_ok and machine_ok and GameState.recipe_known(recipe)
		var tokens: Array
		if known:
			tokens = Picto.recipe(recipe["id"], false, false)
		else:
			# Not reached yet: no pictures, only how many ingredients
			for k in recipe["ingredients"].size():
				if k > 0:
					tokens.append("+")
				tokens.append("unknown")
			tokens.append_array(["=", "unknown"])
		var line := Picto.row(tokens, Picto.fit_side(tokens, 800.0, 124.0), BROWN)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		var tail_tokens: Array
		if not level_ok:
			tail_tokens = ["lock", "level:%d" % int(recipe["unlock_level"])]
		elif not machine_ok:
			tail_tokens = ["lock", "machine:%s:%d" % [kind, int(recipe["machine_level"])]]
		elif not known:
			tail_tokens = ["lock"]
		elif GameData.is_dish(recipe["id"]):
			tail_tokens = ["coin:%d" % int(recipe["price"])]
		else:
			tail_tokens = ["clock", "t:" + GameState.time_text(GameData.recipe_seconds(recipe["id"], machine_level))]
		var tail := Picto.row(tail_tokens, 76.0, GOLD)
		tail.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(tail)
		body.add_child(_card(row, 18))
	_open_panel("Recipes", body)


## A stall's info (long press): its level, stock and refill time, what a tap
## costs, and every item of its two chains with the chance of each.
func _show_shop_info(uid: int) -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	var kind: String = s["kind"]
	var shop: Dictionary = GameData.shops[kind]
	var stall_level := int(s["level"])
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	var costs := VBoxContainer.new()
	costs.add_theme_constant_override("separation", 14)
	costs.add_child(Picto.row(["stalllevel:%s:%d" % [kind, stall_level], "tap", "=", "coin:%d" % GameData.shop_tap_price(kind), "energy:1"], 76.0, BROWN))
	costs.add_child(Picto.row(["t:%d/%d" % [int(s["stock"]), GameState.stall_stock_cap()], "clock", "t:%ds" % int(GameData.stall_refill_seconds(stall_level)), ">", "t:+1"], 64.0, BROWN))
	costs.add_child(Picto.row(["clock", "t:%dh" % int(GameState.rule("free_tap_hours", 4)), ">", "tap", "=", "coin:0"], 64.0, BROWN))
	body.add_child(_card(costs))
	for side in [false, true]:
		var chain: String = shop["side_chain" if side else "main_chain"]
		var share := GameData.side_share() if side else 1.0 - GameData.side_share()
		var odds := GameData.drop_odds(chain, stall_level, side)
		var row := HFlowContainer.new()
		row.alignment = FlowContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("h_separation", 12)
		row.add_theme_constant_override("v_separation", 12)
		var list: Array = GameData.chain_items[chain]
		for k in list.size():
			var part := VBoxContainer.new()
			part.add_theme_constant_override("separation", 2)
			var chance := float(odds[k]) * share
			part.add_child(_seen_slot(list[k], 100))
			var mark := _title("%d%%" % maxi(1, int(round(chance * 100.0))) if chance > 0.0 else " ", 24, GOLD, false)
			mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			part.add_child(mark)
			row.add_child(part)
		body.add_child(_card(row))
	_open_panel(str(shop["name"]), body)


# --- The market ------------------------------------------------------------------

## The market: energy, board cells and station grid pages; wood planks and
## machines' first parts for coins; stall frames, machines' second parts and
## ready-built stalls and machines for bolts.
func _show_market() -> void:
	GameState.catch_up()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	var pack_price := GameState.energy_pack_price()
	body.add_child(_store_row(["energy:+%d" % int(GameState.rule("energy_pack_amount", 20))],
			[">", "coin:%d" % (pack_price * 2)], pack_price, func(): GameState.buy_energy_pack(), false, "Energy"))
	if GameState.cells_for_sale():
		body.add_child(_store_row(["tile", "t:+1"], ["lock", "t:x%d" % GameState.locked_cells_left()],
				int(GameState.rule("cell_price", 100)), func(): GameState.buy_cell(), false, "Board cell"))
	elif GameState.locked_cells_left() > 0:
		body.add_child(_card(Picto.row(["tile", "lock", "level:%d" % int(GameState.rule("cells_for_sale_level", 5))], 80.0, SOFT)))
	if GameState.page_price() >= 0:
		body.add_child(_store_row(["grid", "t:+10"], ["t:%d/%d" % [GameState.pages, GameState.rule("grid_page_prices", []).size()]],
				GameState.page_price(), func(): GameState.buy_page(), false, "Station page"))
	body.add_child(_section_title("Stalls"))
	body.add_child(_store_row([GameData.PLANKS], ["t:x%d" % GameState.part_count(GameData.PLANKS)],
			GameState.plank_price(), func(): GameState.buy_plank(), false, "Wood planks"))
	body.add_child(_store_row([GameData.FRAME], ["t:x%d" % GameState.part_count(GameData.FRAME)],
			int(GameState.rule("frame_bolts", 3)), func(): GameState.buy_frame(), true, "Stall frame"))
	for kind in GameData.shop_order:
		if GameState.stall_kind_unlocked(kind):
			body.add_child(_store_row(["stalllevel:%s:1" % kind], ["t:x%d" % GameState.stalls_of(kind).size()],
					int(GameState.rule("ready_stall_bolts", 5)), func(): GameState.buy_ready_stall(kind), true,
					str(GameData.shops[kind]["name"])))
	body.add_child(_section_title("Stations"))
	for kind in GameData.machine_order:
		var machine: Dictionary = GameData.machines[kind]
		if not GameState.machine_kind_unlocked(kind):
			body.add_child(_card(Picto.row(["shadow:station:" + kind, "lock", "level:%d" % int(machine["unlock_level"])], 80.0, SOFT)))
			break   # only the next machine to unlock is shown locked
		var first := GameData.machine_part(kind, 1)
		var second := GameData.machine_part(kind, 2)
		body.add_child(_store_row([first], ["t:x%d" % GameState.part_count(first), ">", "station:" + kind],
				GameState.part_price(kind), func(): GameState.buy_part(kind), false, GameData.display_name(first)))
		body.add_child(_store_row([second], ["t:x%d" % GameState.part_count(second), ">", "station:" + kind],
				int(machine["parts"][1]["bolts"]), func(): GameState.buy_second_part(kind), true, GameData.display_name(second)))
		body.add_child(_store_row(["machine:%s:1" % kind], ["t:x%d" % GameState.machines_of(kind).size()],
				int(machine["ready_bolts"]), func(): GameState.buy_ready_machine(kind), true, str(machine["name"])))
	_open_panel("Market", body)


## The store from before the market; the coins and energy pills open the market.
func _show_store() -> void:
	_show_market()


func _section_title(text: String) -> Label:
	var label := _title(text, 34, SOFT, false)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _store_row(what: Array, detail: Array, price: int, buy: Callable, bolts := false, name := "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var main_row := Picto.row(what, 104.0, BROWN)
	main_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_child(main_row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 4)
	if name != "":
		info.add_child(_title(name, 34, BROWN, false))
	var small := Picto.row(detail, 50.0, SOFT)
	small.alignment = BoxContainer.ALIGNMENT_BEGIN
	small.modulate = Color(1, 1, 1, 0.75)
	info.add_child(small)
	row.add_child(info)
	var on_press := func():
		buy.call()
		var scroll := _panel_scroll()
		var at := scroll.scroll_vertical if scroll else 0
		_show_market()
		_restore_scroll(at)
	row.add_child(_bolt_button(price, on_press) if bolts else _price_button(price, on_press))
	return _card(row, 20)


## The open panel's scroll area, to keep its place when the panel is rebuilt.
func _panel_scroll() -> ScrollContainer:
	if _overlay == null:
		return null
	var found := _overlay.find_children("*", "ScrollContainer", true, false)
	return found[0] if not found.is_empty() else null


func _restore_scroll(at: int) -> void:
	get_tree().process_frame.connect(func():
		get_tree().process_frame.connect(func():
			var scroll := _panel_scroll()
			if scroll:
				scroll.scroll_vertical = at, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


## A glossy green button showing a price with a coin.
func _price_button(price: int, on_press: Callable) -> Button:
	return _cost_button(price, "coin", GameState.coins >= price, on_press)


## A glossy blue button showing a price in bolts.
func _bolt_button(price: int, on_press: Callable) -> Button:
	return _cost_button(price, "bolt", GameState.bolts >= price, on_press)


func _cost_button(price: int, icon: String, affordable: bool, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = str(price)
	UiKit.style_button(button, "green" if icon == "coin" else "blue", 38, 30)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.get_theme_stylebox(state).content_margin_left = 76
	button.custom_minimum_size = Vector2(210, 96)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var glyph := GlyphScript.new(icon, 60.0)
	button.add_child(glyph)
	button.resized.connect(func(): glyph.position = Vector2(16, (button.size.y - UiKit.BUTTON_LIP - glyph.size.y) / 2.0))
	button.disabled = not affordable
	button.pressed.connect(on_press)
	return button


# --- The workshop ------------------------------------------------------------------

## The workshop: every stall and station the player owns, grouped by kind
## and level, with the parts that build them. Two of the same make the next
## one up, with a button for each pair. Two tabs: stalls and stations.
func _show_workshop(tab := "") -> void:
	if tab != "":
		_workshop_tab = tab
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 16)
	for t in [["stalls", "Stalls"], ["machines", "Stations"]]:
		var b := Button.new()
		b.text = t[1]
		UiKit.style_button(b, "green" if _workshop_tab == t[0] else "blue", 38, 40)
		var id: String = t[0]
		b.pressed.connect(func(): _rebuild_workshop(id))
		tabs.add_child(b)
	body.add_child(tabs)
	if _workshop_tab == "stalls":
		_workshop_stalls(body)
	else:
		_workshop_machines(body)
	_open_panel("Workshop", body)


func _rebuild_workshop(tab := "") -> void:
	var scroll := _panel_scroll()
	var at := scroll.scroll_vertical if scroll and tab == "" else 0
	_show_workshop(tab)
	_restore_scroll(at)


## One row of the workshop: a picture, its name and a line of pictures under
## the name (what it makes), and a button on the right.
func _workshop_row(picture: Array, name: String, hint: Array, button: Control = null) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var pic := Picto.row(picture, 100.0, BROWN)
	pic.custom_minimum_size = Vector2(124, 0)
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	info.add_child(_title(name, 34, BROWN, false))
	if not hint.is_empty():
		var line := Picto.row(hint, 56.0, SOFT)
		line.alignment = BoxContainer.ALIGNMENT_BEGIN
		info.add_child(line)
	row.add_child(info)
	if button:
		row.add_child(button)
	return _card(row, 16)


func _workshop_stalls(body: VBoxContainer) -> void:
	body.add_child(_section_title("Parts"))
	body.add_child(_part_row(GameData.PLANKS))
	var frames := GameState.part_count(GameData.FRAME)
	var build := _merge_button(func(): _choose_stall_kind(), "Build")
	build.disabled = frames < 2
	body.add_child(_workshop_row([GameData.FRAME], "Stall frames x%d" % frames,
			[GameData.FRAME, "+", GameData.FRAME, "=", "stall:fruit_stall"], build))
	for kind in GameData.shop_order:
		var owned := GameState.stalls_of(kind)
		if owned.is_empty():
			continue
		body.add_child(_section_title(str(GameData.shops[kind]["name"])))
		var levels := {}
		for s in owned:
			levels[int(s["level"])] = levels.get(int(s["level"]), 0) + 1
		var keys := levels.keys()
		keys.sort()
		for lv in keys:
			var pair := GameState.stall_pair(kind, lv)
			var hint: Array = []
			var button: Control = null
			if not pair.is_empty():
				hint = ["stalllevel:%s:%d" % [kind, lv], "+", "stalllevel:%s:%d" % [kind, lv], "=", "stalllevel:%s:%d" % [kind, lv + 1]]
				button = _merge_button(func():
					GameState.merge_stalls(pair[0], pair[1])
					_rebuild_workshop())
			body.add_child(_workshop_row(["stalllevel:%s:%d" % [kind, lv]], "Level %d  x%d" % [lv, levels[lv]], hint, button))


func _workshop_machines(body: VBoxContainer) -> void:
	var shown := 0
	for kind in GameData.machine_order:
		var owned := GameState.machines_of(kind)
		var first := GameData.machine_part(kind, 1)
		var second := GameData.machine_part(kind, 2)
		if owned.is_empty() and GameState.part_count(first) == 0 and GameState.part_count(second) == 0:
			continue
		shown += 1
		body.add_child(_section_title(str(GameData.machines[kind]["name"])))
		var levels := {}
		for m in owned:
			levels[int(m["level"])] = levels.get(int(m["level"]), []) + [m]
		var keys := levels.keys()
		keys.sort()
		for lv in keys:
			var list: Array = levels[lv]
			var pair := GameState.machine_pair(kind, lv)
			var spare := list.filter(func(m): return int(m["slot"]) < 0)
			var hint: Array = []
			var buttons := HBoxContainer.new()
			buttons.add_theme_constant_override("separation", 10)
			if not spare.is_empty():
				var place := _merge_button(func():
					GameState.place_machine(int(spare[0]["uid"]))
					_rebuild_workshop(), "Place")
				buttons.add_child(place)
			if not pair.is_empty():
				hint = ["machine:%s:%d" % [kind, lv], "+", "machine:%s:%d" % [kind, lv], "=", "machine:%s:%d" % [kind, lv + 1]]
				buttons.add_child(_merge_button(func(): _merge_machines(pair[0], pair[1])))
			body.add_child(_workshop_row(["machine:%s:%d" % [kind, lv]], "Level %d  x%d" % [lv, list.size()], hint,
					buttons if buttons.get_child_count() > 0 else null))
		if GameState.part_count(first) > 0 or GameState.part_count(second) > 0:
			body.add_child(_part_row(first))
			body.add_child(_part_row(second))
	if shown == 0:
		body.add_child(_label("Buy parts in the market to build stations.", 30, SOFT))


## A part, how many the player has, what two of them make, and a merge button.
func _part_row(part: String) -> Control:
	var count := GameState.part_count(part)
	var makes := GameData.part_makes(part)
	var result := "station:" + makes.trim_prefix("machine:") if makes.begins_with("machine:") else makes
	var merge := _merge_button(func():
		GameState.merge_parts(part)
		_rebuild_workshop())
	merge.disabled = count < 2
	return _workshop_row([part], "%s x%d" % [GameData.display_name(part), count], [part, "+", part, "=", result], merge)


## A green merge button.
func _merge_button(on_press: Callable, text := "Merge") -> Button:
	var button := Button.new()
	button.text = text
	UiKit.style_button(button, "green", 36, 30)
	button.custom_minimum_size = Vector2(0, 92)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_press)
	return button


## Two stall frames merge: the player picks which unlocked kind of stall to build.
func _choose_stall_kind() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	for kind in GameData.shop_order:
		if not GameState.stall_kind_unlocked(kind):
			continue
		var b := Button.new()
		UiKit.style_button(b, "blue", 26, 10)
		b.custom_minimum_size = Vector2(240, 230)
		var pic := Picto.stall(kind, 150.0)
		pic.position = Vector2(45, 10)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var name_label := _title(str(GameData.shops[kind]["name"]), 26, Color.WHITE, false)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.position = Vector2(0, 170)
		name_label.size = Vector2(240, 40)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name_label)
		b.pressed.connect(func():
			GameState.build_stall(kind)
			_stall_dock.show_uid(int(GameState.stalls_of(kind)[-1]["uid"]))
			_show_workshop("stalls"))
		grid.add_child(b)
	body.add_child(grid)
	_open_panel("Build a stall", body)


## Merges two machines. If what they hold has no room on the board, the player
## chooses: put it in the compost bin, or cancel.
func _merge_machines(uid_a: int, uid_b: int) -> void:
	if GameState.merge_machines(uid_a, uid_b):
		_rebuild_workshop()
		return
	var leftovers := GameState.merge_leftovers(uid_a, uid_b)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	var tokens: Array = leftovers.duplicate()
	tokens.append_array([">", "bin"])
	body.add_child(_card(Picto.row(tokens, Picto.fit_side(tokens, 760.0, 96.0), BROWN)))
	var words := _label("These ingredients have no room on the board. Put them in the compost bin?", 30, SOFT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var yes := Button.new()
	yes.text = "Compost them"
	UiKit.style_button(yes, "red", 32, 30)
	yes.pressed.connect(func():
		GameState.merge_machines(uid_a, uid_b, true)
		_show_workshop("machines"))
	buttons.add_child(yes)
	var no := Button.new()
	no.text = "Cancel"
	UiKit.style_button(no, "blue", 32, 30)
	no.pressed.connect(func(): _show_workshop("machines"))
	buttons.add_child(no)
	body.add_child(buttons)
	_open_panel("No room", body)


## Something new came out of the workshop or the market: a little sparkle on
## the workshop button.
func _on_built(_what: String) -> void:
	if _workshop_button:
		Juice.sparkle_burst(_fx, _workshop_button.get_global_rect().get_center(), 8, 120.0, 50.0)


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


func _on_leveled_up(level: int, unlocks: Array, _gift_coins: int, _gift_energy: int, _gift_bolts := 0) -> void:
	_confetti()
	_refresh_rewards_button()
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
		var claim := Button.new()
		claim.name = "ClaimRewards"
		UiKit.style_button(claim, "green", 34, 40)
		claim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		claim.custom_minimum_size = Vector2(240, 110)
		var gift := Juice.picture("gift_box", Vector2(90, 90))
		gift.set_anchors_preset(Control.PRESET_CENTER)
		gift.offset_left = -45
		gift.offset_right = 45
		gift.offset_top = -48
		gift.offset_bottom = 42
		gift.mouse_filter = Control.MOUSE_FILTER_IGNORE
		claim.add_child(gift)
		claim.pressed.connect(func(): _show_rewards())
		body.add_child(claim)
		_open_panel("Level %d!" % level, body)
	if _overlay:
		_panel_queue.append(build)
	else:
		build.call()


## The rewards panel: every level-up gift waiting, each with its own Claim
## button. What isn't claimed stays for later, behind the gift button.
func _show_rewards() -> void:
	if GameState.rewards.is_empty():
		_close_panel()
		return
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	for k in GameState.rewards.size():
		var r: Dictionary = GameState.rewards[k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var pic := Picto.row(GameState.reward_tokens(r), 112.0, GOLD)
		pic.alignment = BoxContainer.ALIGNMENT_BEGIN
		pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(pic)
		var button := _merge_button(func():
			GameState.claim_reward(k)
			_sparkle_at(row.get_global_rect().get_center())
			_show_rewards(), "Claim")
		button.custom_minimum_size = Vector2(210, 104)
		row.add_child(button)
		body.add_child(_card(row, 20))
	_open_panel("Rewards", body)


func _sparkle_at(at: Vector2) -> void:
	Juice.sparkle_burst(_fx, at, 10, 140.0, 50.0)


# --- The first-sale guide ------------------------------------------------------

## Starts the guided first sale (on a new game, or from the menu). Says so
## instead when the board has no room for the guide's items.
func start_guide() -> bool:
	if is_instance_valid(_guide) or not is_inside_tree():
		return false
	if not GameState.guide_start():
		var missing := GameState.guide_room_missing()
		show_toast("Free %d more %s on the board first." % [missing, "space" if missing == 1 else "spaces"])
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


func _on_guide_finished(completed: bool, practice := false) -> void:
	_guide = null
	if not completed:
		show_toast("You can play the guide again from the menu.")
		return
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var dish := _picture("carrot_and_apple_salad", 200)
	dish.material = Juice.shine_material()
	dish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(dish)
	if not practice:
		var paid := GameData.order_price("carrot_and_apple_salad")
		body.add_child(Picto.row(["coin:+%d" % paid], 96.0, GOLD))
	var words := _label("A practice sale, so it earns nothing. That's the game: buy, merge, cook and serve." if practice
			else "Your first sale! That's the game: buy, merge, cook and serve.", 32)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(words)
	# The whole game in one line: buy, merge, cook, serve
	var loop: Array = ["stall:fruit_stall", ">", "lemon", "+", "lemon", ">", "station:cutting_board", ">", "station:salad_bowl", ">", "guest"]
	body.add_child(_card(Picto.row(loop, Picto.fit_side(loop, 780.0, 90.0), BROWN), 24))
	var play := Button.new()
	play.text = "Let's play!"
	UiKit.style_button(play, "green", 38, 50)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(_close_panel)
	body.add_child(play)
	_confetti()
	_open_panel("Well done!" if practice else "First sale!", body)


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
