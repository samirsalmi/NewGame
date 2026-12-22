extends Control
## The farm, a game of its own on its own screen. A big farm map seen slanted, split
## into areas: the first is open, the others wait under fog until you open them with
## cash at a high enough farm level. Only the part on screen is drawn, so a big map
## stays light. Every land has its stand (its stock crate, with its barn or coop) and
## its fields. Tap an empty field to plant it, a ripe one to harvest it, a stand to see
## its stock. Hold a field or stand to pick it up and drag it somewhere free. Harvests
## bring farm XP; farm levels open new land and give energy and bolts for the kitchen.
## Every window opens here on the farm; only the Kitchen button leaves.

signal closed

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const FarmLandScript := preload("res://scripts/farm_land.gd")

const TOP := 180.0        # the farm's top bar: level, cash, coins
const CELLS_ACROSS := 6.5 # how many cell widths fit across the screen
const ISO := 0.56         # a cell's diamond is this much as tall as it is wide, like the farm art
const ART_DIAMOND := 220.0 / 256.0   # in the 256 px farm pictures, the ground diamond is this wide
const ART_CENTRE := 174.0 / 256.0    # and its middle is this far down the picture
const DRAG_START := 18.0  # a finger must move this far before a press becomes a drag
const HOLD_TIME := 0.42   # holding a field or stand this long picks it up

const WOOD := Color("8c5a2b")
const WOOD_DARK := Color("5e3a1a")
const PAPER := Color("fbeccd")
const INK := Color("4a2c1a")
const LEAF := Color("2f6b2f")

var view: MapView
var move_mode := false        # true while something is picked up (the grid shows)
var _cash_label: Label
var _coins_label: Label
var _level_label: Label
var _xp_bar: Control
var _popup: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	view = MapView.new()
	view.name = "Map"
	view.screen = self
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.clip_contents = true
	add_child(view)
	_build_top()
	_build_zoom()
	_build_buttons()
	GameState.changed.connect(_refresh_bar)
	GameState.farm_level_up.connect(_on_level_up)
	_refresh_bar()
	view.centre_on_farm.call_deferred()


func _exit_tree() -> void:
	for pair in [[GameState.changed, _refresh_bar], [GameState.farm_level_up, _on_level_up]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("4f7f33"))


# --- Top bar -----------------------------------------------------------------------

func _build_top() -> void:
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = 40
	bar.offset_bottom = TOP
	bar.add_theme_constant_override("separation", 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	# farm level: a shield with the number, and the XP bar beside it
	var level := Control.new()
	level.custom_minimum_size = Vector2(330, 120)
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar = XpBar.new()
	_xp_bar.position = Vector2(70, 34)
	_xp_bar.size = Vector2(250, 50)
	level.add_child(_xp_bar)
	var shield := TextureRect.new()
	shield.texture = load("res://assets/ui/juice/level_shield.png")
	shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shield.size = Vector2(118, 118)
	shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level.add_child(shield)
	_level_label = UiKit.label("1", 46, Color.WHITE, true)
	_level_label.name = "FarmLevel"
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_label.size = Vector2(118, 110)
	level.add_child(_level_label)
	bar.add_child(level)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(gap)
	var cash_note := FarmLandScript.CashNote.new(44.0)
	_cash_label = _pill(bar, cash_note, "CashLabel")
	_coins_label = _pill(bar, GlyphScript.new("coin", 56.0), "CoinsLabel")


func _pill(bar: Control, icon: Control, id: String) -> Label:
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color(0.18, 0.11, 0.05, 0.72), 34, 0, 3, Color(1, 1, 1, 0.35)), 18, 8))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	var label := UiKit.label("0", 40, Color.WHITE, true)
	label.name = id
	label.custom_minimum_size = Vector2(90, 0)
	row.add_child(label)
	pill.add_child(row)
	bar.add_child(pill)
	return label


func _refresh_bar() -> void:
	if _cash_label:
		_cash_label.text = str(GameState.cash)
	if _coins_label:
		_coins_label.text = str(GameState.coins)
	if _level_label:
		_level_label.text = str(GameState.farm_level)
	if _xp_bar:
		var goal := GameState.farm_level_goal()
		var start := GameState.farm_level_start()
		_xp_bar.fill = 1.0 if goal < 0 else clampf(float(GameState.farm_xp - start) / float(maxi(1, goal - start)), 0.0, 1.0)
		_xp_bar.text = "Max" if goal < 0 else "%d/%d" % [GameState.farm_xp - start, goal - start]
		_xp_bar.queue_redraw()


## The farm XP bar: a rounded track with a green fill and the numbers on it.
class XpBar extends Control:
	var fill := 0.0
	var text := ""

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UiKit.box(Color(0.18, 0.11, 0.05, 0.78), 25, 0, 3, Color(1, 1, 1, 0.4)), r)
		if fill > 0.0:
			var f := Rect2(r.position + Vector2(52, 7), Vector2((r.size.x - 60) * fill, r.size.y - 14))
			draw_style_box(UiKit.box(Color("7ccf4e"), 18), f)
			draw_rect(Rect2(f.position + Vector2(8, 4), Vector2(maxf(0.0, f.size.x - 16), 6)), Color(1, 1, 1, 0.35))
		var font := UiKit.FONT_BOLD
		draw_string_outline(font, Vector2(60, 36), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 66, 26, 6, Color(0.2, 0.12, 0.05))
		draw_string(font, Vector2(60, 36), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 66, 26, Color.WHITE)


# --- Bottom buttons ------------------------------------------------------------------

## Zoom buttons on the right, for a mouse; on a phone, pinch.
func _build_zoom() -> void:
	var column := VBoxContainer.new()
	column.name = "Zoom"
	column.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	column.offset_left = -130
	column.offset_right = -24
	column.offset_top = -40
	column.offset_bottom = 200
	column.add_theme_constant_override("separation", 18)
	add_child(column)
	for pair in [["ZoomIn", "+", 1.25], ["ZoomOut", "-", 0.8]]:
		var b := Button.new()
		b.name = pair[0]
		b.text = pair[1]
		UiKit.style_button(b, "blue", 52, 10)
		b.custom_minimum_size = Vector2(100, 100)
		var factor: float = pair[2]
		b.pressed.connect(func(): view.zoom_by(factor, view.size / 2.0))
		column.add_child(b)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -250
	row.offset_bottom = -40
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 30)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var build := RoundButton.new("BuildButton", "Build", load("res://assets/ui/renovate.png"), Color("f2b33d"), Color("d9822b"))
	build.pressed.connect(open_build)
	row.add_child(build)
	var barn := RoundButton.new("BarnButton", "Barn", FarmLandScript.art_texture("farm/buildings/red_barn"), Color("e56a5a"), Color("b8443a"))
	barn.pressed.connect(open_barn)
	row.add_child(barn)
	var orders := RoundButton.new("OrdersButton", "Orders", FarmLandScript.art_texture("farm/truck"), Color("8fd16a"), Color("4f9a3a"))
	orders.pressed.connect(open_orders)
	row.add_child(orders)
	var kitchen := RoundButton.new("KitchenButton", "Kitchen", load("res://assets/dishes/apple_pie.png"), Color("5aa9e6"), Color("3a78c2"))
	kitchen.pressed.connect(close)
	row.add_child(kitchen)


## A round picture button with its name under it, the way farm games do them.
class RoundButton extends Control:
	signal pressed
	var picture: Texture2D
	var text := ""
	var light := Color.WHITE
	var deep := Color.WHITE
	var _down := false
	var _t := 0.0

	func _init(id: String, label_text: String, tex: Texture2D, colour: Color, dark: Color) -> void:
		name = id
		text = label_text
		picture = tex
		light = colour
		deep = dark
		custom_minimum_size = Vector2(170, 210)
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_down = true
			elif _down:
				_down = false
				_t = 0.0
				if Rect2(Vector2.ZERO, size).has_point(event.position):
					GameState.sound.emit("button")
					pressed.emit()
			queue_redraw()
			accept_event()

	func _process(delta: float) -> void:
		if _t < 1.0:
			_t += delta * 4.0
			queue_redraw()

	func _draw() -> void:
		var r := 76.0
		var squash := 0.92 if _down else 1.0 + sin(minf(_t, 1.0) * PI) * 0.06
		var c := Vector2(size.x / 2.0, r + 6.0)
		draw_set_transform(c, 0.0, Vector2(squash, squash))
		draw_circle(Vector2(0, 8), r, Color(0, 0, 0, 0.3))                  # shadow
		draw_circle(Vector2.ZERO, r, Color("fff4dc"))                       # rim
		draw_circle(Vector2.ZERO, r - 8, deep)
		draw_circle(Vector2(0, -6), r - 14, light)                          # face, lit from the top
		draw_circle(Vector2(-r * 0.3, -r * 0.42), r * 0.22, Color(1, 1, 1, 0.28))
		if picture:
			var side := r * 1.5
			draw_texture_rect(picture, Rect2(Vector2(-side / 2.0, -side / 2.0 - 4), Vector2(side, side)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		var font := UiKit.FONT_BOLD
		var at := Vector2(0, r * 2.0 + 44)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, 9, Color(0.24, 0.14, 0.06))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 36, Color.WHITE)


# --- Windows -----------------------------------------------------------------------

## A wooden farm window in the middle of the screen with a title ribbon and a close
## button. Returns the column to fill.
func _window(id: String, title: String, width := 900.0) -> VBoxContainer:
	_close_popup()
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.05, 0.02, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed:
			_close_popup())
	add_child(dim)
	_popup = dim
	var card := PanelContainer.new()
	card.name = id
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(PAPER, 44, 14, 10, WOOD), 36, 30))
	card.custom_minimum_size = Vector2(width, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	card.add_child(column)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(WOOD, 26, 0, 4, WOOD_DARK), 30, 10))
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var title_label := UiKit.label(title, 46, Color.WHITE, true)
	title_label.add_theme_color_override("font_outline_color", WOOD_DARK)
	head.add_child(title_label)
	column.add_child(head)
	# the window's content scrolls with a finger drag when it is taller than the screen
	var scroll := ScrollContainer.new()
	scroll.name = "WindowScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	column.add_child(scroll)
	dim.add_child(card)
	var close_button := TextureButton.new()
	close_button.name = "CloseButton"
	close_button.texture_normal = load("res://assets/ui/juice/button_close.png")
	close_button.ignore_texture_size = true
	close_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	close_button.custom_minimum_size = Vector2(96, 96)
	close_button.size = Vector2(96, 96)
	close_button.pressed.connect(_close_popup)
	dim.add_child(close_button)
	var place := func():
		_pass_presses(content)
		scroll.custom_minimum_size.y = minf(content.get_combined_minimum_size().y, size.y - TOP - 520.0)
		card.reset_size()
		card.position = ((size - card.size) / 2.0).max(Vector2(0, TOP))
		close_button.position = card.position + Vector2(card.size.x - 76, -20)
		card.pivot_offset = card.size / 2.0
	place.call_deferred()
	card.scale = Vector2(0.8, 0.8)
	card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return content


## Lets presses on a window's rows and pictures through to its scroll area, so a long
## window scrolls with a finger drag; buttons still get their taps.
static func _pass_presses(node: Node) -> void:
	if node is Control and not node is BaseButton and node.mouse_filter == Control.MOUSE_FILTER_STOP:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		_pass_presses(child)


func _close_popup() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


## A row card inside a window: picture on the left, words in the middle, `action` on the right.
func _row(column: Control, picture: Texture2D, title: String, line: String, action: Control = null) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff8ea"), 26, 0, 3, Color("e0b77c")), 20, 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(110, 110)
	if picture:
		var pic := UiKit.picture(picture, 110.0)
		holder.add_child(pic)
	row.add_child(holder)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UiKit.label(title, 38, INK, false))
	if line != "":
		words.add_child(UiKit.label(line, 28, Color("8a6a4a"), false))
	row.add_child(words)
	if action:
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)
	column.add_child(card)
	return card


func _cash_button(id: String, price: int, on_press: Callable) -> Button:
	var buy := Button.new()
	buy.name = id
	buy.text = str(price)
	UiKit.style_button(buy, "green", 36, 26)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		buy.get_theme_stylebox(state).content_margin_left = 82
	buy.custom_minimum_size = Vector2(210, 96)
	var note := FarmLandScript.CashNote.new(42.0)
	buy.add_child(note)
	buy.resized.connect(func(): note.position = Vector2(18, (buy.size.y - UiKit.BUTTON_LIP - note.size.y) / 2.0 - 6.0))
	buy.disabled = GameState.cash < price
	buy.pressed.connect(on_press)
	return buy


func _lock_note(text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(GlyphScript.new("lock", 44.0))
	row.add_child(UiKit.label(text, 30, Color("8a6a4a"), false))
	return row


func _crop_texture(kind: String) -> Texture2D:
	return GameState.farm_good_texture(str(GameState.land_data(kind).get("crop", "")))


## The card for a land's stand: its stock, the boost it gives its stalls, and one more field.
func open_stand(kind: String) -> void:
	var data := GameState.land_data(kind)
	var column := _window("StandCard", str(data.get("name", "")), 820.0)
	if GameState.stock_cap(kind) <= 0:   # a land that fills the barn
		_row(column, _crop_texture(kind), "Fills the barn", "%d a harvest" % int(data.get("barn_yield", 3)))
	var stock := GameState.land_stock(kind)
	var cap := maxi(1, GameState.stock_cap(kind))
	var top := HBoxContainer.new()
	top.visible = GameState.stock_cap(kind) > 0
	top.add_theme_constant_override("separation", 20)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(UiKit.picture(_crop_texture(kind), 120.0))
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 8)
	var bar := ProgressBar.new()
	bar.max_value = cap
	bar.value = stock
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(460, 40)
	bar.add_theme_stylebox_override("fill", UiKit.box(Color("5dbb4a") if stock * 2 >= cap else Color("f3b63f"), 16))
	bar.add_theme_stylebox_override("background", UiKit.box(Color(0.35, 0.22, 0.1, 0.25), 16))
	bars.add_child(bar)
	bars.add_child(UiKit.label("Stock %d/%d" % [stock, cap], 34, INK, false))
	var boost := UiKit.label("Stalls %d%% faster" % int(round(GameState.farm_boost(kind) * 100.0)), 32, LEAF, false)
	boost.name = "BoostLabel"
	bars.add_child(boost)
	top.add_child(bars)
	column.add_child(top)
	var price := GameState.plot_price(kind)
	if price >= 0:
		_row(column, FarmLandScript.art_texture("farm/plots/soil_empty"), "+1 field", "%d of %d" % [GameState.plot_count(kind), GameState.farm_max_plots()],
				_cash_button("FieldButton", price, func():
					if GameState.buy_plot(kind):
						_close_popup()
						view.pop_new_field(kind)))


## Build: one more field for each land, and new lands as they open.
func open_build() -> void:
	var list := _window("BuildWindow", "Build")
	for kind in GameState.land_kinds():
		var data := GameState.land_data(kind)
		var name := str(data.get("name", ""))
		if GameState.land_owned(kind):
			var price := GameState.plot_price(kind)
			var line := "%d fields" % GameState.plot_count(kind)
			if price >= 0:
				_row(list, _crop_texture(kind), name, line + ", +1 field", _cash_button("Field_" + kind, price, func():
					if GameState.buy_plot(kind):
						_close_popup()
						view.pop_new_field(kind)))
			else:
				_row(list, _crop_texture(kind), name, line + ", all built")
		elif GameState.land_open(kind):
			_row(list, _crop_texture(kind), name, "New land", _cash_button("Land_" + kind, GameState.land_price(kind), func():
				if GameState.buy_land(kind):
					_close_popup()
					view.pop_new_land(kind)))
		elif data.get("barn_only", false):
			_row(list, _crop_texture(kind), name, "", _lock_note("Farm level %d" % int(data.get("farm_level", 1))))
		else:
			_row(list, _crop_texture(kind), name, "", _lock_note("Kitchen stall first"))
	for id in GameState.farm_building_ids():
		if GameState.farm_building_built(id):
			continue
		var b := GameState.farm_building_data(id)
		var pic := FarmLandScript.art_texture(str(b.get("art", "")))
		var makes := ", ".join(GameState.farm_recipes(id).map(func(r): return GameState.farm_good_name(str(r["out"]))))
		if GameState.farm_level >= int(b.get("level", 1)):
			_row(list, pic, str(b["name"]), makes, _cash_button("Building_" + id, int(b.get("cash", 0)), func():
				if GameState.buy_farm_building(id):
					_close_popup()
					view.pop_item("bld:" + id)))
		else:
			_row(list, pic, str(b["name"]), makes, _lock_note("Farm level %d" % int(b.get("level", 1))))


## The barn: the farm's goods and how full it is, then every land's stall stock.
func open_barn() -> void:
	var column := _window("BarnWindow", "Barn")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	var bar := ProgressBar.new()
	bar.max_value = GameState.barn_capacity()
	bar.value = GameState.barn_used()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 40)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", UiKit.box(Color("5dbb4a"), 16))
	bar.add_theme_stylebox_override("background", UiKit.box(Color(0.35, 0.22, 0.1, 0.25), 16))
	head.add_child(bar)
	head.add_child(UiKit.label("%d/%d" % [GameState.barn_used(), GameState.barn_capacity()], 36, INK, false))
	var price := GameState.barn_upgrade_price()
	if price >= 0:
		head.add_child(_cash_button("BarnUpgrade", price, func():
			if GameState.upgrade_barn():
				open_barn()))
	column.add_child(head)
	var grid := GridContainer.new()
	grid.name = "BarnGoods"
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	for g in GameState.farm_goods():
		if GameState.barn_count(g) <= 0:
			continue
		grid.add_child(_good_tile(g, GameState.barn_count(g)))
	if grid.get_child_count() == 0:
		column.add_child(UiKit.label("Harvest to fill it", 32, Color("8a6a4a"), false))
	else:
		column.add_child(grid)
	column.add_child(UiKit.label("Stall stock", 36, INK, false))
	for kind in GameState.land_kinds():
		if not GameState.land_owned(kind) or GameState.stock_cap(kind) <= 0:
			continue
		var data := GameState.land_data(kind)
		var stock := GameState.land_stock(kind)
		var cap := GameState.stock_cap(kind)
		var sells := "Sells %d every %ds" % [GameState.plot_count(kind), int(data.get("sell_seconds", 30))]
		var count := UiKit.label("%d/%d" % [stock, cap], 38, LEAF if stock * 2 >= cap else Color("b4552f"), true)
		_row(column, _crop_texture(kind), str(data.get("name", "")), sells, count)


## A square tile with a farm good's picture and a count in its corner.
func _good_tile(good: String, count: int, need := -1) -> Control:
	var tile := PanelContainer.new()
	tile.add_theme_stylebox_override("panel", UiKit.box(Color("fff8ea"), 22, 0, 3, Color("e0b77c")))
	tile.custom_minimum_size = Vector2(140, 140)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(140, 140)
	var pic := UiKit.picture(GameState.farm_good_texture(good), 104.0)
	pic.position = Vector2(18, 8)
	holder.add_child(pic)
	var text := str(count) if need < 0 else "%d/%d" % [count, need]
	var label := UiKit.label(text, 30, Color.WHITE, true)
	if need >= 0 and count < need:
		label.add_theme_color_override("font_color", Color("ffb3a0"))
	label.position = Vector2(8, 96)
	label.size = Vector2(124, 40)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	holder.add_child(label)
	tile.add_child(holder)
	return tile


## A building: the barn and the order board open their windows; the rest show what they make.
func open_building(id: String) -> void:
	match id:
		"barn":
			open_barn()
			return
		"orders":
			open_orders()
			return
	var data := GameState.farm_building_data(id)
	var state := GameState.farm_job_state(id)
	if state == "ready":
		if GameState.collect_farm_job(id):
			Juice.sparkle_burst(self, view._centre("bld:" + id) - view.pan, 10, 90.0, 40.0)
		return
	var column := _window("BuildingWindow", str(data.get("name", "")), 860.0)
	if state == "working":
		var r := GameState.farm_job_recipe(id)
		_row(column, GameState.farm_good_texture(str(r["out"])), GameState.farm_good_name(str(r["out"])),
				"Ready in %s" % GameState.time_text(GameState.farm_job_left(id)))
		return
	var recipes := GameState.farm_recipes(id)
	for index in recipes.size():
		var r: Dictionary = recipes[index]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff8ea"), 26, 0, 3, Color("e0b77c")), 18, 12))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		row.add_child(_good_tile(str(r["out"]), int(r.get("n", 1))))
		row.add_child(UiKit.label("=", 44, INK, false))
		for g in r["in"]:
			row.add_child(_good_tile(str(g), GameState.barn_count(str(g)), int(r["in"][g])))
		var gap := Control.new()
		gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(gap)
		var make := Button.new()
		make.name = "Make_%d" % index
		make.text = GameState.time_text(int(r["seconds"]))
		UiKit.style_button(make, "green", 32, 20)
		make.custom_minimum_size = Vector2(150, 96)
		make.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		make.disabled = not GameState.barn_has(r["in"])
		make.pressed.connect(func():
			if GameState.start_farm_job(id, index):
				_close_popup())
		row.add_child(make)
		column.add_child(card)


## The truck's orders: goods from the barn for cash and farm XP.
func open_orders() -> void:
	if not GameState.farm_building_built("orders"):
		var column := _window("OrdersWindow", "Orders", 760.0)
		var data := GameState.farm_building_data("orders")
		_row(column, FarmLandScript.art_texture(str(data.get("art", ""))), str(data.get("name", "")), "Build it first", null)
		return
	GameState._fill_orders()
	var column := _window("OrdersWindow", "Orders")
	for i in GameState.farm_orders.size():
		var order: Dictionary = GameState.farm_orders[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff8ea"), 26, 0, 3, Color("e0b77c")), 18, 12))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		if not GameState.farm_order_ready(i):
			row.add_child(UiKit.picture(FarmLandScript.art_texture("farm/truck"), 110.0))
			row.add_child(UiKit.label("Next truck soon", 34, Color("8a6a4a"), false))
			column.add_child(card)
			continue
		for g in order["want"]:
			row.add_child(_good_tile(str(g), GameState.barn_count(str(g)), int(order["want"][g])))
		var reward := VBoxContainer.new()
		reward.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		reward.alignment = BoxContainer.ALIGNMENT_CENTER
		var cash_row := HBoxContainer.new()
		cash_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cash_row.add_child(FarmLandScript.CashNote.new(34.0))
		cash_row.add_child(UiKit.label("%d" % int(order["cash"]), 34, LEAF, false))
		reward.add_child(cash_row)
		var xp := UiKit.label("+%d XP" % int(order["xp"]), 28, Color("8a6a4a"), false)
		xp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reward.add_child(xp)
		row.add_child(reward)
		var buttons := VBoxContainer.new()
		buttons.add_theme_constant_override("separation", 8)
		var send := Button.new()
		send.name = "Deliver_%d" % i
		send.text = "Send"
		UiKit.style_button(send, "green", 32, 22)
		send.custom_minimum_size = Vector2(150, 84)
		send.disabled = not GameState.barn_has(order["want"])
		send.pressed.connect(func():
			if GameState.deliver_farm_order(i):
				open_orders())
		buttons.add_child(send)
		var skip := Button.new()
		skip.name = "Skip_%d" % i
		skip.text = "Skip"
		UiKit.style_button(skip, "red", 26, 18)
		skip.custom_minimum_size = Vector2(150, 70)
		skip.pressed.connect(func():
			if GameState.skip_farm_order(i):
				open_orders())
		buttons.add_child(skip)
		row.add_child(buttons)
		column.add_child(card)


## A locked area: its price and the farm level it needs.
func open_area(i: int) -> void:
	var column := _window("AreaWindow", "New land", 760.0)
	var line := "Farm level %d" % GameState.farm_area_level(i)
	if GameState.farm_level < GameState.farm_area_level(i):
		_row(column, FarmLandScript.art_texture("farm/ground/sign_lock"), "Open land", "", _lock_note(line))
	elif not GameState.farm_area_reachable(i):
		_row(column, FarmLandScript.art_texture("farm/ground/sign_lock"), "Open land", "", _lock_note("Open nearer land"))
	else:
		_row(column, FarmLandScript.art_texture("farm/ground/sign_lock"), "Open land", line, _cash_button("OpenArea", GameState.farm_area_price(i), func():
			if GameState.open_farm_area(i):
				_close_popup()
				view.reveal_area(i)))


## A tree, bush, rock or stump: clear it for a little cash and some farm XP.
func open_clear(cell: Vector2i) -> void:
	var kind := GameState.farm_obstacle(cell)
	if kind == "":
		return
	if not GameState.farm_area_open(GameState.farm_area_at(cell)):
		open_area(GameState.farm_area_at(cell))
		return
	var names := {"tree_big": "Big tree", "tree_small": "Small tree", "bush": "Bush", "rock_big": "Big rock", "rock_small": "Small rock", "stump": "Stump"}
	var column := _window("ClearWindow", "Clear", 760.0)
	_row(column, FarmLandScript.art_texture("farm/clear/" + kind), str(names.get(kind, kind)), "Makes room",
			_cash_button("ClearButton", GameState.farm_clear_price(kind), func():
				if GameState.clear_farm_obstacle(cell):
					_close_popup()
					Juice.sparkle_burst(self, view.to_view(Vector2(cell) + Vector2(0.5, 0.5)), 14, 120.0, 46.0)))


func _on_level_up(level: int, energy: int, bolts: int) -> void:
	var column := _window("LevelUpWindow", "Farm level %d" % level, 760.0)
	var medal := TextureRect.new()
	medal.texture = load("res://assets/ui/medal.png")
	medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	medal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	medal.custom_minimum_size = Vector2(220, 220)
	column.add_child(medal)
	var gifts := HBoxContainer.new()
	gifts.alignment = BoxContainer.ALIGNMENT_CENTER
	gifts.add_theme_constant_override("separation", 22)
	gifts.add_child(GlyphScript.new("energy", 64.0))
	gifts.add_child(UiKit.label("+%d" % energy, 44, INK, false))
	gifts.add_child(GlyphScript.new("bolt", 64.0))
	gifts.add_child(UiKit.label("+%d" % bolts, 44, INK, false))
	column.add_child(gifts)
	Juice.sparkle_burst(self, size / 2.0, 18, 300.0, 60.0)


func set_move_mode(on: bool) -> void:
	move_mode = on
	view.invalidate_ground()
	view.queue_redraw()


# --- The map -----------------------------------------------------------------------

## The scrolling farm, seen slanted like the farm pictures: cells are diamonds. Cell
## (x, y) runs down-right with x and down-left with y. Drawn in map pixels, shifted by `pan`.
class MapView extends Control:
	var screen
	var pan := Vector2.ZERO          # map pixel at the view's top-left corner
	var cell := 160.0                # a cell's diamond width
	var _press_at := Vector2.ZERO
	var _press_item := ""
	var _pressing := false
	var _dragging := false           # moving an item
	var _panning := false
	var _pan_from := Vector2.ZERO
	var _drag_cell := Vector2.ZERO   # finger, in cells, while dragging an item
	var _drag_grab := Vector2.ZERO   # finger offset from the item's corner, in cells
	var _press_time := 0.0           # seconds the finger has been down
	var _touches: Dictionary = {}    # finger index -> where it is, for pinching
	var _pinch_gap := 0.0            # distance between two fingers when the pinch last moved
	var _pinch_mid := Vector2.ZERO   # the point between them then
	var _pinching := false
	var _reveal: Dictionary = {}     # area -> seconds since it opened (the fog lifts)
	var _time := 0.0
	var _flyers: Array = []          # {"kind", "from": Vector2 map px, "t"}
	var _floats: Array = []          # {"kind", "text", "t"}
	var _pops: Dictionary = {}       # item id -> seconds
	var _bounce: Dictionary = {}     # item id -> seconds (refused move)
	var _font: Font
	var _grass: Texture2D
	var _ground: GroundLayer       # the ground, drawn once for a window around the screen
	var _ground_cell := 0.0
	var _ground_dirty := true
	var _c: CanvasItem              # where the ground functions draw
	var _areas_of := PackedInt32Array()   # area of each cell, row by row
	var _obstacles: Array = []      # cells with a tree or rock, kept so the map needn't look each frame

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_grass = FarmLandScript.art_texture("farm/tiles/grass")
		_c = self
		var m := GameState.farm_map_size()
		_areas_of.resize(m.x * m.y)
		for y in m.y:
			for x in m.x:
				_areas_of[y * m.x + x] = GameState.farm_area_at(Vector2i(x, y))
		_find_obstacles()
		_ground = GroundLayer.new()
		_ground.view = self
		_ground.show_behind_parent = true
		_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ground)
		GameState.farm_area_opened.connect(_on_land_changed)
		GameState.farm_cleared.connect(_on_cleared)
		GameState.farm_harvested.connect(_on_harvested)
		GameState.farm_planted.connect(_on_planted)
		GameState.farm_sold.connect(_on_sold)
		resized.connect(_fit)
		_fit()

	func _area_at(x: int, y: int) -> int:
		var m := GameState.farm_map_size()
		return _areas_of[y * m.x + x] if x >= 0 and y >= 0 and x < m.x and y < m.y else -1

	func _find_obstacles() -> void:
		_obstacles = []
		var m := GameState.farm_map_size()
		for y in m.y:
			for x in m.x:
				if GameState.farm_obstacle(Vector2i(x, y)) != "":
					_obstacles.append(Vector2i(x, y))

	func _on_land_changed(_area: int) -> void:
		_find_obstacles()
		invalidate_ground()

	func _on_cleared(_cell: Vector2i, _kind: String) -> void:
		_find_obstacles()

	func invalidate_ground() -> void:
		_ground_dirty = true

	## Moves the ground layer with the map, and redraws it only when the screen leaves
	## the part it has drawn, the zoom changes or the land changes.
	func _update_ground() -> void:
		if _ground == null or size.x <= 0.0:
			return
		var view_rect := Rect2(pan, size)
		if _ground_dirty or _ground_cell != cell or not _ground.window.encloses(view_rect) or not _reveal.is_empty():
			_ground.window = Rect2(pan - size * 0.6, size * 2.2)
			_ground_cell = cell
			_ground_dirty = false
			_ground.queue_redraw()
		_ground.position = _ground.window.position - pan
		_ground.size = _ground.window.size   # a Control only draws inside its own box

	## Paints the ground on its layer (called from the layer's own drawing).
	func paint_ground(layer: CanvasItem) -> void:
		_c = layer
		layer.draw_set_transform(-_ground.window.position, 0.0, Vector2.ONE)
		_draw_ground()
		_draw_fog()
		_c = self

	func _exit_tree() -> void:
		for pair in [[GameState.farm_area_opened, _on_land_changed], [GameState.farm_cleared, _on_cleared]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])
		for pair in [[GameState.farm_harvested, _on_harvested], [GameState.farm_planted, _on_planted], [GameState.farm_sold, _on_sold]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])

	func _fit() -> void:
		if size.x > 0.0 and cell == 160.0:
			cell = floorf(size.x / CELLS_ACROSS)
		_clamp_pan()

	## Zooms in or out around a point on screen.
	func zoom_by(factor: float, around: Vector2) -> void:
		var before := cell_at(around + pan)
		cell = clampf(cell * factor, size.x / 16.0, size.x / 4.0)
		pan = iso(before) - around
		_clamp_pan()
		queue_redraw()

	func cell_h() -> float:
		return cell * ISO

	func _margin() -> float:
		return cell * 1.2

	## Map pixel of a point given in cells (fractions allowed).
	func iso(c: Vector2) -> Vector2:
		var rows := float(GameState.farm_map_size().y)
		return Vector2(_margin() + rows * cell / 2.0 + (c.x - c.y) * cell / 2.0, _margin() + (c.x + c.y) * cell_h() / 2.0)

	## The point in cells under a map pixel.
	func cell_at(map_px: Vector2) -> Vector2:
		var rows := float(GameState.farm_map_size().y)
		var dx := (map_px.x - _margin() - rows * cell / 2.0) / (cell / 2.0)
		var dy := (map_px.y - _margin()) / (cell_h() / 2.0)
		return Vector2((dx + dy) / 2.0, (dy - dx) / 2.0)

	## A cell point on screen (relative to this view).
	func to_view(c: Vector2) -> Vector2:
		return iso(c) - pan

	func map_size() -> Vector2:
		var m := Vector2(GameState.farm_map_size())
		return Vector2((m.x + m.y) * cell / 2.0, (m.x + m.y) * cell_h() / 2.0) + Vector2.ONE * _margin() * 2.0

	func _clamp_pan() -> void:
		var limit := (map_size() - size).max(Vector2.ZERO)
		pan = pan.clamp(Vector2.ZERO, limit)
		if map_size().x < size.x:
			pan.x = -(size.x - map_size().x) / 2.0
		if map_size().y < size.y:
			pan.y = -(size.y - map_size().y) / 2.0

	## Looks at the middle of the farm's open land.
	func centre_on_farm() -> void:
		_fit()
		var ids := GameState.farm_item_ids().filter(func(id): return GameState.farm_item_cell(id) != null)
		if ids.is_empty():
			var r := GameState.farm_area_rect(0)
			pan = iso(Vector2(r.position) + Vector2(r.size) / 2.0) - size / 2.0
		else:
			var sum := Vector2.ZERO
			for id in ids:
				sum += _centre(id)
			pan = sum / ids.size() - size / 2.0
		_clamp_pan()
		queue_redraw()

	## Middle of the item's diamond, in map pixels.
	func _centre(id: String) -> Vector2:
		var r := GameState.farm_item_rect(id)
		return iso(Vector2(r.position) + Vector2(r.size) / 2.0)

	## The box around the item's diamond on screen (relative to this view).
	func item_screen_rect(id: String) -> Rect2:
		var r := GameState.farm_item_rect(id)
		var span := float(r.size.x + r.size.y) / 2.0
		var s := Vector2(span * cell, span * cell_h())
		return Rect2(_centre(id) - pan - s / 2.0, s)

	func item_at(view_point: Vector2) -> String:
		var ids := _draw_order()
		ids.reverse()
		# the ground under the finger first, then a little lower (a tall picture's foot)
		for lift in [0.0, cell_h() * 0.7]:
			var c := cell_at(view_point + pan + Vector2(0, lift))
			for id in ids:
				var r := GameState.farm_item_rect(id)
				if Rect2(Vector2(r.position), Vector2(r.size)).has_point(c):
					return id
		return ""

	func _draw_order() -> Array:
		var ids := GameState.farm_item_ids().filter(func(id): return GameState.farm_item_cell(id) != null)
		ids.sort_custom(func(a, b): return _depth(a) < _depth(b))
		return ids

	func _depth(id: String) -> float:
		var r := GameState.farm_item_rect(id)
		return r.position.x + r.position.y + (r.size.x + r.size.y) / 2.0

	## The tap on an item, as a finger would make it (also used by the tests).
	func press_item(id: String) -> void:
		if id.begins_with("bld:"):
			screen.open_building(id.trim_prefix("bld:"))
			return
		var kind := GameState.farm_item_kind(id)
		var plot := GameState.farm_item_plot(id)
		if plot < 0:
			screen.open_stand(kind)
			return
		match GameState.field_state(kind, plot):
			"empty":
				GameState.plant(kind, plot)
			"ripe":
				GameState.harvest(kind, plot)
			"growing":
				GameState.toast.emit("Ready in %s." % GameState.time_text(GameState.field_left(kind, plot)))

	## Drops a dragged item with its corner at `corner` (in cells): moves it to that
	## cell, or bounces it back.
	func drop_item(id: String, corner: Vector2) -> bool:
		var c := GameState.farm_nearest_lot(corner)   # things only stand on lots, never on paths
		if GameState.move_farm_item(id, c):
			_pops[id] = 0.0
			Juice.sparkle_burst(self, _centre(id) - pan, 6, 50.0, 30.0)
			return true
		_bounce[id] = 0.0
		return false

	## Lifts the fog off a new area and looks at it.
	func reveal_area(i: int) -> void:
		_reveal[i] = 0.0
		var r := GameState.farm_area_rect(i)
		pan = iso(Vector2(r.position) + Vector2(r.size) / 2.0) - size / 2.0
		_clamp_pan()
		Juice.sparkle_burst(self, size / 2.0, 16, 260.0, 50.0)

	func pop_item(id: String) -> void:
		if GameState.farm_item_cell(id) == null:
			return
		_pops[id] = 0.0
		pan = _centre(id) - size / 2.0
		_clamp_pan()
		Juice.sparkle_burst(self, _centre(id) - pan, 14, 140.0, 46.0)

	func pop_new_land(kind: String) -> void:
		for id in GameState.farm_item_ids():
			if GameState.farm_item_kind(id) == kind:
				_pops[id] = 0.0
		if GameState.farm_item_cell(kind + ":home") != null:
			pan = _centre(kind + ":home") - size / 2.0
			_clamp_pan()
			Juice.sparkle_burst(self, _centre(kind + ":home") - pan, 14, 140.0, 46.0)

	## The locked area under a point on screen, or -1.
	func locked_area_at(view_point: Vector2) -> int:
		var c := cell_at(view_point + pan)
		var a := GameState.farm_area_at(Vector2i(floori(c.x), floori(c.y)))
		return a if a >= 0 and not GameState.farm_area_open(a) else -1

	## Where an area's sign stands, on screen.
	func area_sign_point(i: int) -> Vector2:
		var r := GameState.farm_area_rect(i)
		return iso(Vector2(r.position) + Vector2(r.size) / 2.0) - pan

	func _start_drag(at: Vector2) -> void:
		_dragging = true
		screen.set_move_mode(true)
		_drag_grab = cell_at(_press_at + pan) - Vector2(GameState.farm_item_rect(_press_item).position)
		_drag_cell = cell_at(at + pan)
		GameState.sound.emit("button")

	func pop_new_field(kind: String) -> void:
		var id := "%s:%d" % [kind, GameState.plot_count(kind) - 1]
		_pops[id] = 0.0
		pan = _centre(id) - size / 2.0
		_clamp_pan()
		Juice.sparkle_burst(self, _centre(id) - pan, 12, 90.0, 40.0)

	func _gui_input(event: InputEvent) -> void:
		# two fingers pinch to zoom; while they do, the single-finger handling waits
		if event is InputEventScreenTouch:
			if event.pressed:
				_touches[event.index] = event.position
			else:
				_touches.erase(event.index)
			if _touches.size() >= 2:
				_pinching = true
				_pressing = false
				_dragging = false
				_panning = false
				var pts := _touches.values()
				_pinch_gap = (pts[0] as Vector2).distance_to(pts[1])
				_pinch_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0
			elif _touches.is_empty():
				_pinching = false
			accept_event()
			return
		if event is InputEventScreenDrag:
			_touches[event.index] = event.position
			if _touches.size() >= 2:
				var pts := _touches.values()
				var gap := (pts[0] as Vector2).distance_to(pts[1])
				var mid := ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0
				# the map follows the fingers: it moves with their middle while it zooms around it
				pan -= mid - _pinch_mid
				if _pinch_gap > 10.0 and gap > 10.0:
					zoom_by(gap / _pinch_gap, mid)
				else:
					_clamp_pan()
				_pinch_gap = gap
				_pinch_mid = mid
			accept_event()
			return
		if _pinching:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_press_time = 0.0
				_press_at = event.position
				_press_item = item_at(event.position)
				_pan_from = pan
				_dragging = false
				_panning = false
			else:
				if _dragging:
					drop_item(_press_item, _drag_cell - _drag_grab)
					screen.set_move_mode(false)
				elif not _panning:
					if _press_item != "":
						press_item(_press_item)
					elif locked_area_at(event.position) >= 0:
						screen.open_area(locked_area_at(event.position))
					else:
						var c := cell_at(event.position + pan + Vector2(0, cell_h() * 0.3))
						var cell := Vector2i(floori(c.x), floori(c.y))
						if GameState.farm_obstacle(cell) != "":
							screen.open_clear(cell)
				_pressing = false
				_dragging = false
				_panning = false
				queue_redraw()
			accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1, event.position)
			accept_event()
		elif event is InputEventMagnifyGesture:
			zoom_by(event.factor, event.position)
			accept_event()
		elif event is InputEventMouseMotion and _pressing:
			var moved: Vector2 = event.position - _press_at
			if not _dragging and not _panning and moved.length() > DRAG_START:
				if screen.move_mode and _press_item != "":
					_start_drag(event.position)
				else:
					_panning = true
			if _dragging:
				_drag_cell = cell_at(event.position + pan)
			elif _panning:
				pan = _pan_from - moved
				_clamp_pan()
			queue_redraw()
			accept_event()

	func _on_harvested(kind: String, plot: int, _amount: int) -> void:
		var c := _centre("%s:%d" % [kind, plot])
		for k in 4:
			_flyers.append({"kind": kind, "from": c + Vector2(randf_range(-30, 30), randf_range(-20, 10)), "t": -k * 0.07})
		Juice.sparkle_burst(self, c - pan, 6, 60.0, 36.0)

	func _on_planted(kind: String, plot: int) -> void:
		_pops["%s:%d" % [kind, plot]] = 0.0

	func _on_sold(kind: String, _units: int, earned: int) -> void:
		if is_visible_in_tree():
			_floats.append({"kind": kind, "text": "+%d" % earned, "t": 0.0})

	func _process(delta: float) -> void:
		_time += delta
		_update_ground()
		if _pressing and not _dragging and not _panning and _press_item != "":
			_press_time += delta
			if _press_time >= HOLD_TIME:   # held still: pick it up
				_start_drag(_press_at)
		for a in _reveal.keys():
			_reveal[a] += delta
			if _reveal[a] > 1.2:
				_reveal.erase(a)
		for list in [_flyers, _floats]:
			for f in list:
				f["t"] += delta
		_flyers = _flyers.filter(func(f): return f["t"] < 0.65)
		_floats = _floats.filter(func(f): return f["t"] < 1.4)
		for d in [_pops, _bounce]:
			for k in d.keys():
				d[k] += delta
				if d[k] > 0.5:
					d.erase(k)
		queue_redraw()

	# --- drawing ---

	func _diamond(corner: Vector2, span: Vector2) -> PackedVector2Array:
		return PackedVector2Array([iso(corner), iso(corner + Vector2(span.x, 0)), iso(corner + span), iso(corner + Vector2(0, span.y))])

	func _draw() -> void:
		if _font == null:
			_font = get_theme_default_font()
		draw_set_transform(-pan, 0.0, Vector2.ONE)
		# fields, stands, trees and rocks on screen, from the back to the front
		var view_rect := Rect2(pan - Vector2(cell * 1.5, cell * 1.5), size + Vector2(cell * 3.0, cell * 3.5))
		var things: Array = []
		for id in _draw_order():
			if not (_dragging and id == _press_item) and view_rect.has_point(_centre(id)):
				things.append([_depth(id), id])
		for c in _obstacles:
			if view_rect.has_point(iso(Vector2(c.x + 0.5, c.y + 0.5))):
				things.append([c.x + c.y + 1.0, c])
		things.sort_custom(func(a, b): return a[0] < b[0])
		for t in things:
			if t[1] is String:
				_draw_item(t[1], _centre(t[1]), 1.0)
			else:
				_draw_obstacle(t[1])
		for a in GameState.farm_area_count():
			if not GameState.farm_area_open(a):
				var r := GameState.farm_area_rect(a)
				if view_rect.grow(cell).has_point(iso(Vector2(r.position) + Vector2(r.size) / 2.0)):
					_draw_area_sign(a)
		if _dragging:
			var corner := _drag_cell - _drag_grab
			var c := GameState.farm_nearest_lot(corner)
			var span := Vector2(GameState.farm_item_size(_press_item))
			var ok := GameState.farm_cell_free(_press_item, c)
			var shape := _diamond(Vector2(c), span)
			draw_colored_polygon(shape, Color(0.3, 0.9, 0.3, 0.4) if ok else Color(0.95, 0.25, 0.2, 0.4))
			draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 1, 1, 0.85), 4.0)
			_draw_item(_press_item, iso(corner + span / 2.0) - Vector2(0, 20), 0.85)
		for f in _flyers:
			if f["t"] < 0.0:
				continue
			var t := clampf(float(f["t"]) / 0.65, 0.0, 1.0)
			var target := _centre(str(f["kind"]) + ":home") - Vector2(0, cell_h() * 0.5)
			var p: Vector2 = f["from"].lerp(target, t) - Vector2(0, sin(t * PI) * 100.0)
			var crop := GameState.farm_good_texture(str(GameState.land_data(str(f["kind"])).get("crop", "")))
			if crop:
				var side := cell * 0.42 * (1.0 - t * 0.3)
				draw_texture_rect(crop, Rect2(p - Vector2(side, side) / 2.0, Vector2(side, side)), false)
		for f in _floats:
			var t := float(f["t"]) / 1.4
			var home := _centre(str(f["kind"]) + ":home")
			var at := home + Vector2(-20, -cell_h() * 1.4 - t * 80.0)
			FarmLandScript.draw_cash(self, at + Vector2(-50, -32), 30.0, Color(1, 1, 1, 1.0 - t))
			draw_string(_font, at, f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color(0.12, 0.45, 0.18, 1.0 - t))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _is_path(x: int, y: int) -> bool:
		return x % 15 == 7 or y % 5 == 0

	## The range of cells on screen (or in `rect`, in map pixels), with a margin, clamped to the map.
	func _visible_cells(rect := Rect2()) -> Rect2i:
		if rect.size == Vector2.ZERO:
			rect = Rect2(pan, size)
		var m := GameState.farm_map_size()
		var pts := [cell_at(rect.position + Vector2(-cell, -cell)), cell_at(rect.position + Vector2(rect.size.x + cell, -cell)),
				cell_at(rect.position + Vector2(-cell, rect.size.y + cell * 2.0)), cell_at(rect.end + Vector2(cell, cell * 2.0))]
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var x0 := clampi(floori(lo.x), 0, m.x)
		var y0 := clampi(floori(lo.y), 0, m.y)
		var x1 := clampi(ceili(hi.x), 0, m.x)
		var y1 := clampi(ceili(hi.y), 0, m.y)
		return Rect2i(x0, y0, x1 - x0, y1 - y0)

	func _ground_tile(x: int, y: int) -> Texture2D:
		var h := absi((x * 92837111) ^ (y * 689287499)) % 24
		var name := "grass_flowers" if h == 0 else ("grass_clover" if h == 1 else "grass_%d" % (1 + h % 4))
		var tex := FarmLandScript.art_texture("farm/ground/" + name)
		return tex if tex else _grass

	## Draws a ground tile picture with its diamond on cell (x, y).
	const TILE_TOP := 92.0     # in a 256 px tile, its top face (with grass tufts) starts here
	const TILE_FACE := 150.0   # and is this tall; the earth side below it is left out

	## Where a ground tile's top face goes for cell (x, y), and the part of the picture it shows.
	func _tile_rects(x: int, y: int) -> Array:
		var side := cell / ART_DIAMOND * 1.03   # a little overlap hides the seams
		var k := side / 256.0
		var centre := iso(Vector2(x + 0.5, y + 0.5))
		var dest := Rect2(centre.x - side / 2.0, centre.y - side * ART_CENTRE + TILE_TOP * k, side, TILE_FACE * k)
		return [dest, Rect2(0, TILE_TOP, 256, TILE_FACE)]

	func _draw_ground() -> void:
		var seen := _visible_cells(_ground.window)
		var path_tex := FarmLandScript.art_texture("farm/ground/path")
		var pebbles := FarmLandScript.art_texture("farm/ground/path_pebbles")
		var dark := FarmLandScript.art_texture("farm/ground/grass_dark")
		# Only the tiles' flat tops are drawn, so their order doesn't matter: they are drawn
		# grouped by picture, which lets the phone draw each group in one go.
		var groups := {}   # Texture2D -> [[dest, tint], ...]
		var fades: Array = []   # [dest, alpha] of dark tiles fading as an area opens
		for y in range(seen.position.y, seen.end.y):
			for x in range(seen.position.x, seen.end.x):
				var area := _area_at(x, y)
				var open := GameState.farm_areas.has(area)
				var tex: Texture2D
				var tint := Color.WHITE
				if open and _is_path(x, y) and path_tex:
					tex = pebbles if (pebbles and (x * 7 + y * 3) % 5 == 0) else path_tex
				elif not open and dark:
					tex = dark
				else:
					tex = _ground_tile(x, y)
					if not open:
						tint = Color(0.6, 0.68, 0.55)
				var rects := _tile_rects(x, y)
				if _reveal.has(area) and dark:
					tex = _ground_tile(x, y)
					fades.append([rects[0], 1.0 - float(_reveal[area]) / 1.2])
				if tex == null:
					_c.draw_colored_polygon(_diamond(Vector2(x, y), Vector2.ONE), Color("8fc95c") * tint)
					continue
				if not groups.has(tex):
					groups[tex] = []
				groups[tex].append([rects[0], tint])
		var src := Rect2(0, TILE_TOP, 256, TILE_FACE)
		for tex in groups:
			for item in groups[tex]:
				_c.draw_texture_rect_region(tex, item[0], src, item[1])
		for f in fades:
			_c.draw_texture_rect_region(dark, f[0], src, Color(1, 1, 1, f[1]))
		_draw_fence()
		if screen and screen.move_mode:
			for cx in range(seen.position.x, seen.end.x + 1):
				_c.draw_line(iso(Vector2(cx, seen.position.y)), iso(Vector2(cx, seen.end.y)), Color(1, 1, 1, 0.45), 3.0)
			for cy in range(seen.position.y, seen.end.y + 1):
				_c.draw_line(iso(Vector2(seen.position.x, cy)), iso(Vector2(seen.end.x, cy)), Color(1, 1, 1, 0.45), 3.0)

	## Soft drifting clouds over locked areas, and each one's sign.
	func _draw_fog() -> void:
		var seen := _visible_cells(_ground.window)
		var fog := FarmLandScript.art_texture("farm/ground/fog")
		for a in GameState.farm_area_count():
			var r := GameState.farm_area_rect(a)
			if not Rect2i(seen.position - Vector2i.ONE, seen.size + Vector2i(2, 2)).intersects(r):
				continue
			if GameState.farm_area_open(a) and not _reveal.has(a):
				continue
			var fade: float = 1.0 - (float(_reveal[a]) / 1.2 if _reveal.has(a) else 0.0)
			for k in 7:
				var fx := float(r.position.x) + 2.0 + fmod(k * 4.3 + a * 1.3, float(r.size.x) - 4.0)
				var fy := float(r.position.y) + 2.0 + fmod(k * 2.9 + a * 2.1, float(r.size.y) - 4.0)
				var p := iso(Vector2(fx, fy))
				if fog:
					var side := cell * 3.2
					_c.draw_texture_rect(fog, Rect2(p - Vector2(side / 2.0, side * 0.6), Vector2(side, side)), false, Color(1, 1, 1, 0.55 * fade))
				else:
					_c.draw_circle(p, cell * 0.8, Color(1, 1, 1, 0.1 * fade))

	## Fence pieces along the edges between open land and the rest.
	func _draw_fence() -> void:
		var m := GameState.farm_map_size()
		var along_x := FarmLandScript.art_texture("farm/ground/fence_dr")
		var along_y := FarmLandScript.art_texture("farm/ground/fence_dl")
		for a in GameState.farm_areas:
			var r := GameState.farm_area_rect(a)
			var runs := []   # [start cell point, step, count, picture]
			if r.position.y == 0 or not GameState.farm_area_open(GameState.farm_area_at(Vector2i(r.position.x, r.position.y - 1))):
				runs.append([Vector2(r.position.x, r.position.y), Vector2(1, 0), r.size.x, along_x])
			if r.position.x == 0 or not GameState.farm_area_open(GameState.farm_area_at(Vector2i(r.position.x - 1, r.position.y))):
				runs.append([Vector2(r.position.x, r.position.y), Vector2(0, 1), r.size.y, along_y])
			if r.end.y >= m.y or not GameState.farm_area_open(GameState.farm_area_at(Vector2i(r.position.x, r.end.y))):
				runs.append([Vector2(r.position.x, r.end.y), Vector2(1, 0), r.size.x, along_x])
			if r.end.x >= m.x or not GameState.farm_area_open(GameState.farm_area_at(Vector2i(r.end.x, r.position.y))):
				runs.append([Vector2(r.end.x, r.position.y), Vector2(0, 1), r.size.y, along_y])
			for run in runs:
				for k in int(run[2]):
					var mid := iso(run[0] + run[1] * (k + 0.5))
					var tex: Texture2D = run[3]
					if tex:
						var side := cell * 0.82
						_c.draw_texture_rect(tex, Rect2(mid - Vector2(side / 2.0, side * 0.86), Vector2(side, side)), false)
					else:
						_c.draw_line(iso(run[0] + run[1] * k) - Vector2(0, 20), iso(run[0] + run[1] * (k + 1)) - Vector2(0, 20), Color("8a5f37"), 6.0)

	## A tree, bush, rock or stump standing in its cell.
	func _draw_obstacle(c: Vector2i) -> void:
		var kind := GameState.farm_obstacle(c)
		var tex := FarmLandScript.art_texture("farm/clear/" + kind)
		if tex == null:
			return
		var big := kind in ["tree_big", "rock_big"]
		var side := cell * (1.45 if kind == "tree_big" else (1.1 if big or kind == "tree_small" else 0.8))
		var foot := iso(Vector2(c.x + 0.5, c.y + 0.5)) + Vector2(0, cell_h() * 0.32)
		var sway := sin(_time * 1.3 + c.x * 0.7 + c.y) * 0.02 if kind.begins_with("tree") else 0.0
		draw_set_transform(foot - pan, sway, Vector2.ONE)
		draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side * 0.96), Vector2(side, side)), false)
		draw_set_transform(-pan, 0.0, Vector2.ONE)

	func _draw_area_sign(a: int) -> void:
		var r := GameState.farm_area_rect(a)
		var p := iso(Vector2(r.position) + Vector2(r.size) / 2.0)
		var bob := sin(_time * 2.0 + a) * 4.0
		# a wooden post and board with a padlock and the price or level
		draw_rect(Rect2(p + Vector2(-7, -40), Vector2(14, 70)), Color("7a4e26"))
		var board := Rect2(p + Vector2(-120, -150 + bob), Vector2(240, 120))
		draw_style_box(UiKit.box(Color("c98a4b"), 20, 6, 5, Color("6e4320")), board)
		var lock_tex: Texture2D = load("res://assets/ui/icon_lock.png")
		if lock_tex:
			draw_texture_rect(lock_tex, Rect2(board.position + Vector2(14, 22), Vector2(70, 70)), false)
		var font := UiKit.FONT_BOLD
		var reach := GameState.farm_level >= GameState.farm_area_level(a)
		var text := str(GameState.farm_area_price(a)) if reach else "Lv %d" % GameState.farm_area_level(a)
		if reach:
			FarmLandScript.draw_cash(self, board.position + Vector2(92, 26), 26.0)
		var at := board.position + Vector2(92, 96)
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, 7, Color("4a2c1a"))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color.WHITE)

	func _draw_item(id: String, centre: Vector2, alpha: float) -> void:
		var kind := GameState.farm_item_kind(id)
		var plot := GameState.farm_item_plot(id)
		var span := Vector2(GameState.farm_item_size(id))
		var scale := 1.0
		if _pops.has(id):
			var t: float = _pops[id] / 0.5
			scale = 0.5 + 0.5 * minf(1.0, t * 2.0) + sin(t * PI) * 0.15
		if _bounce.has(id):
			centre.x += sin(float(_bounce[id]) * 40.0) * 10.0 * (1.0 - float(_bounce[id]) * 2.0)
		var width := (span.x + span.y) / 2.0 * cell   # the diamond's width on screen
		if id.begins_with("bld:"):
			_draw_building(id.trim_prefix("bld:"), centre, width, alpha, scale)
		elif plot < 0:
			_draw_stand(kind, centre, width, alpha, scale)
		else:
			_draw_field(kind, plot, centre, width, alpha, scale)

	func _art(kind: String, key: String) -> Texture2D:
		return FarmLandScript.art_texture(str(GameState.land_data(kind).get("art", {}).get(key, "")))

	## Draws a 256 px farm picture with its ground diamond on `centre`, the diamond
	## `width` wide, swaying by `angle` and scaled by `scale_by` from its foot.
	func _sprite(tex: Texture2D, centre: Vector2, width: float, angle := 0.0, scale_by := 1.0, tint := Color.WHITE) -> void:
		var side := width / ART_DIAMOND
		var foot := centre + Vector2(0, side * (1.0 - ART_CENTRE))
		draw_set_transform(foot - pan, angle, Vector2.ONE * scale_by)
		draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side), Vector2(side, side)), false, tint)
		draw_set_transform(-pan, 0.0, Vector2.ONE)

	func _draw_field(kind: String, plot: int, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var data := GameState.land_data(kind)
		var art: Dictionary = data.get("art", {})
		var state := GameState.field_state(kind, plot)
		var white := Color(1, 1, 1, alpha)
		var grow: Array = art.get("grow", [])
		var building := str(art.get("empty", "")).contains("/build/")   # coops, cow barns and ponds
		var crop := GameState.farm_good_texture(str(data.get("crop", "")))
		match state:
			"empty":
				var tex := _art(kind, "empty")
				if tex and building:
					_sprite(tex, centre, width, 0.0, 1.0, Color(0.85, 0.85, 0.85, alpha))
				elif tex:
					_flat_field(tex, centre, width, alpha)
				# a plus and the seed price: tap to plant
				var c := centre + Vector2(0, -width * 0.12)
				draw_circle(c, cell * 0.24, Color(1, 1, 1, 0.8 * alpha))
				draw_arc(c, cell * 0.24, 0, TAU, 24, Color(0.42, 0.68, 0.26, alpha), 5.0)
				draw_line(c + Vector2(-cell * 0.12, 0), c + Vector2(cell * 0.12, 0), Color(0.3, 0.5, 0.18, alpha), 8.0)
				draw_line(c + Vector2(0, -cell * 0.12), c + Vector2(0, cell * 0.12), Color(0.3, 0.5, 0.18, alpha), 8.0)
				var price := Rect2(c + Vector2(-cell * 0.3, cell * 0.3), Vector2(cell * 0.6, 40))
				draw_style_box(UiKit.box(Color(0.18, 0.11, 0.05, 0.7 * alpha), 18), price)
				var feed := GameState.land_feed(kind)
				if feed != "":   # animals eat feed from the barn
					draw_texture_rect(GameState.farm_good_texture(feed), Rect2(price.position + Vector2(4, -8), Vector2(52, 52)), false, white)
					draw_string(UiKit.FONT_BOLD, price.position + Vector2(58, 31), "1", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, white)
				else:
					FarmLandScript.draw_cash(self, price.position + Vector2(8, 8), 22.0, white)
					draw_string(UiKit.FONT_BOLD, price.position + Vector2(48, 31), str(GameState.seed_price(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 28, white)
			"growing":
				var p := GameState.field_progress(kind, plot)
				var tex: Texture2D = null
				if not grow.is_empty():
					tex = FarmLandScript.art_texture(str(grow[mini(grow.size() - 1, int(p * grow.size()))]))
				if tex and building:
					_sprite(tex, centre, width, 0.0, scale, white)
				elif tex:
					_draw_crop(kind, tex, centre, width, alpha, scale, sin(_time * 2.2 + plot * 1.3) * 0.025)
				_draw_animals(kind, plot, centre, width, alpha)
				var bar := Rect2(centre + Vector2(-width * 0.26, width * ISO * 0.3), Vector2(width * 0.52, 16))
				draw_style_box(UiKit.box(Color(0.18, 0.11, 0.05, 0.75 * alpha), 8), bar.grow(3))
				draw_style_box(UiKit.box(Color(0.98, 0.78, 0.25, alpha), 6), Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * p), bar.size.y)))
			"ripe":
				var tex := _art(kind, "ripe")
				if tex == null:
					tex = crop
				if tex and building:
					_sprite(tex, centre, width, 0.0, 1.0, white)
				elif tex:
					_draw_crop(kind, tex, centre, width, alpha, 1.0, sin(_time * 2.6 + plot * 1.3) * 0.025)
				_draw_animals(kind, plot, centre, width, alpha)
				if crop:   # the crop bobs over it in a bubble: ready to collect
					var bob := sin(_time * 4.0 + plot) * 8.0
					var s2 := cell * 0.46
					var at := centre + Vector2(width * 0.12, -width * 0.62 + bob)
					draw_circle(at + Vector2(0, 5), s2 * 0.62, Color(0, 0, 0, 0.2 * alpha))
					draw_circle(at, s2 * 0.62, Color(1, 1, 1, 0.95 * alpha))
					draw_arc(at, s2 * 0.62, 0, TAU, 28, Color(0.98, 0.76, 0.25, alpha), 5.0)
					draw_colored_polygon(PackedVector2Array([at + Vector2(-10, s2 * 0.56), at + Vector2(10, s2 * 0.56), at + Vector2(0, s2 * 0.85)]), Color(1, 1, 1, 0.95 * alpha))
					draw_texture_rect(crop, Rect2(at - Vector2(s2, s2) / 2.0, Vector2(s2, s2)), false, white)

	## A field's soil, flat in the ground: the picture's top face only, its earth sides left
	## out, with a soft shadow along the back edges so it looks dug in.
	func _flat_field(tex: Texture2D, centre: Vector2, width: float, alpha: float) -> void:
		var side := width / ART_DIAMOND
		var corner := centre - Vector2(side / 2.0, side * ART_CENTRE)
		var half_h := width * ISO / 2.0
		var pts := PackedVector2Array([centre + Vector2(-width / 2.0, 0), corner, corner + Vector2(side, 0),
				centre + Vector2(width / 2.0, 0), centre + Vector2(0, half_h)])
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append((p - corner) / side)
		draw_polygon(pts, PackedColorArray([Color(1, 1, 1, alpha)]), uvs, tex)
		var back := PackedVector2Array([centre + Vector2(-width / 2.0, 0), centre + Vector2(0, -half_h), centre + Vector2(width / 2.0, 0)])
		draw_polyline(back, Color(0.16, 0.09, 0.03, 0.35 * alpha), 6.0)
		draw_polyline(PackedVector2Array([centre + Vector2(-width / 2.0, 0), centre + Vector2(0, half_h), centre + Vector2(width / 2.0, 0)]),
				Color(1, 0.95, 0.8, 0.18 * alpha), 3.0)

	## A crop: the soil flat in the ground, then only the plants, swaying a little.
	func _draw_crop(kind: String, tex: Texture2D, centre: Vector2, width: float, alpha: float, scale: float, sway: float) -> void:
		var path := tex.resource_path.trim_suffix(".png")
		var plants_path := path + "_plants.png"
		if ResourceLoader.exists(plants_path):
			var soil := _art(kind, "empty")
			if soil:
				_flat_field(soil, centre, width, alpha)
			_sprite(FarmLandScript.art_texture(plants_path.trim_prefix("res://assets/").trim_suffix(".png")), centre, width, sway, scale, Color(1, 1, 1, alpha))
		else:   # seeds and other pictures with no separate plants: flat as they are
			_flat_field(tex, centre, width, alpha)

	## Chickens or cows strolling in front of their coop or barn.
	func _draw_animals(kind: String, plot: int, centre: Vector2, width: float, alpha: float) -> void:
		var animal := str(GameState.land_data(kind).get("art", {}).get("animal", ""))
		if animal == "":
			return
		var stand := FarmLandScript.art_texture("farm/animals/" + ("chicken" if animal == "chicken" else "cow_stand"))
		var walk := FarmLandScript.art_texture("farm/animals/" + ("chicken_walk" if animal == "chicken" else "cow_walk"))
		var side := cell * (0.42 if animal == "chicken" else 0.62)
		for k in 2:
			var phase := _time * (0.35 + 0.1 * k) + plot * 1.7 + k * 2.3
			var dx := sin(phase) * width * 0.2
			var facing := 1.0 if cos(phase) > 0.0 else -1.0
			var foot := centre + Vector2(dx + (k - 0.5) * width * 0.22, width * ISO * 0.2 + k * 10.0)
			var tex := walk if int(_time * 4.0 + k) % 2 == 0 else stand
			if tex == null:
				continue
			draw_set_transform(foot - pan, 0.0, Vector2(-facing, 1.0))
			draw_circle(Vector2(0, -2), side * 0.28, Color(0, 0, 0, 0.15 * alpha))
			draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side * 0.96), Vector2(side, side)), false, Color(1, 1, 1, alpha))
			draw_set_transform(-pan, 0.0, Vector2.ONE)

	func _draw_stand(kind: String, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var white := Color(1, 1, 1, alpha)
		var home := _art(kind, "home")
		var stock := GameState.land_stock(kind)
		var cap := maxi(1, GameState.stock_cap(kind))
		var full := float(stock) / float(cap)
		var shake := 0.0
		for f in _floats:
			if f["kind"] == kind:
				shake = sin(float(f["t"]) * 40.0) * 4.0 * maxf(0.0, 1.0 - float(f["t"]) * 3.0)
		if home:
			_sprite(home, centre + Vector2(shake, 0), width, 0.0, scale, white)
		else:
			var crate := FarmLandScript.art_texture("farm/crate_full" if stock > 0 else "farm/crate_empty")
			if crate:
				_sprite(crate, centre, width * 0.85, 0.0, scale, white)
		if GameState.stock_cap(kind) <= 0:
			return   # a land that fills the barn keeps no stock of its own
		# which crop it keeps, and how full its stock is, on a little wooden sign
		var crop := GameState.farm_good_texture(str(GameState.land_data(kind).get("crop", "")))
		var board := Rect2(centre + Vector2(-width * 0.34, width * ISO * 0.26), Vector2(width * 0.68, 52))
		draw_style_box(UiKit.box(Color(0.25, 0.15, 0.07, 0.82 * alpha), 20, 0, 3, Color(1, 1, 1, 0.35 * alpha)), board)
		if crop:
			draw_texture_rect(crop, Rect2(board.position + Vector2(4, -10), Vector2(64, 64)), false, white)
		var bar := Rect2(board.position + Vector2(74, 16), Vector2(board.size.x - 90, 20))
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.4 * alpha), 10), bar)
		var fill := Color("6fd04e") if full >= 0.5 else (Color("f3b63f") if full > 0.0 else Color("e0604f"))
		fill.a = alpha
		if full > 0.0:
			draw_style_box(UiKit.box(fill, 10), Rect2(bar.position, Vector2(maxf(20.0, bar.size.x * full), bar.size.y)))
		# a truck drives off down-left with what sold
		var truck := FarmLandScript.art_texture("farm/truck")
		if truck:
			for f in _floats:
				if f["kind"] != kind:
					continue
				var t := float(f["t"]) / 1.4
				var tw := cell * 1.1
				var p := centre + Vector2(-width * 0.3, width * ISO * 0.3) + Vector2(-cell * 2.0, cell_h() * 2.0) * t * t
				draw_texture_rect(truck, Rect2(p - Vector2(tw / 2.0, tw * 0.8), Vector2(tw, tw)), false, Color(1, 1, 1, alpha * (1.0 - t)))

	## A farm building: the barn, the order board, or one that makes goods, with what
	## it is making and a bubble when it is done.
	func _draw_building(id: String, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var white := Color(1, 1, 1, alpha)
		var data := GameState.farm_building_data(id)
		var tex := FarmLandScript.art_texture(str(data.get("art", "")))
		var state := GameState.farm_job_state(id)
		var wobble := sin(_time * 9.0) * 0.012 if state == "working" else 0.0
		if tex:
			_sprite(tex, centre, width * 1.08, wobble, scale, white)
		if state == "working":
			var r := GameState.farm_job_recipe(id)
			var p := GameState.farm_job_progress(id)
			var bar := Rect2(centre + Vector2(-width * 0.26, width * ISO * 0.3), Vector2(width * 0.52, 16))
			draw_style_box(UiKit.box(Color(0.18, 0.11, 0.05, 0.75 * alpha), 8), bar.grow(3))
			draw_style_box(UiKit.box(Color(0.45, 0.8, 0.95, alpha), 6), Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * p), bar.size.y)))
			var icon := GameState.farm_good_texture(str(r.get("out", "")))
			if icon:
				draw_texture_rect(icon, Rect2(bar.position + Vector2(-50, -20), Vector2(52, 52)), false, white)
			for k in 3:   # a puff of smoke
				var t := fmod(_time * 0.6 + k / 3.0, 1.0)
				draw_circle(centre + Vector2(width * 0.12 + t * 20.0, -width * 0.75 - t * 70.0), 10.0 + t * 16.0, Color(1, 1, 1, 0.35 * (1.0 - t) * alpha))
		elif state == "ready":
			var r := GameState.farm_job_recipe(id)
			var icon := GameState.farm_good_texture(str(r.get("out", "")))
			var bob := sin(_time * 4.0) * 8.0
			var s2 := cell * 0.5
			var at := centre + Vector2(width * 0.1, -width * 0.7 + bob)
			draw_circle(at + Vector2(0, 5), s2 * 0.64, Color(0, 0, 0, 0.2 * alpha))
			draw_circle(at, s2 * 0.64, Color(1, 1, 1, 0.95 * alpha))
			draw_arc(at, s2 * 0.64, 0, TAU, 28, Color(0.98, 0.76, 0.25, alpha), 5.0)
			if icon:
				draw_texture_rect(icon, Rect2(at - Vector2(s2, s2) / 2.0, Vector2(s2, s2)), false, white)
		elif id == "orders" and _orders_ready():
			var at := centre + Vector2(width * 0.1, -width * 0.7 + sin(_time * 4.0) * 8.0)
			draw_circle(at, cell * 0.24, Color("e8574f"))
			draw_string(UiKit.FONT_BOLD, at + Vector2(-8, 13), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)

	## True when an order can be delivered with what the barn holds.
	func _orders_ready() -> bool:
		for i in GameState.farm_orders.size():
			if GameState.farm_order_ready(i) and GameState.barn_has(GameState.farm_orders[i]["want"]):
				return true
		return false


## The farm's ground (tiles, paths, fences, fog), drawn once for a window a little bigger
## than the screen and slid with the map, so scrolling costs nothing until it runs out.
class GroundLayer extends Control:
	var view
	var window := Rect2()

	func _draw() -> void:
		if view:
			view.paint_ground(self)
