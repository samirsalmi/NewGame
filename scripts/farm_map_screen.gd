extends Control
## The farm, a game of its own on its own screen. A big farm map seen slanted, split
## into areas: the first is open, the others wait under fog until you open them with
## cash at a high enough farm level. The open land is one grid: dig soil with the shovel
## anywhere beside your farm, plant it tile by tile (drag to sow or harvest many), lay
## paths, and put buildings wherever there is room. Hold a building to move it. Harvests
## bring farm XP; farm levels allow more soil, open land and give energy and bolts.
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
var tool := ""                # the tool in hand (see "Tools"), or ""
var _buttons: Control
var _mode_bar: PanelContainer
var _mode_icon: TextureRect
var _mode_title: Label
var _mode_line: Label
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
	_build_mode_bar()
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
	_refresh_mode_bar()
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
	_buttons = row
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
	const FRAME_ART: Texture2D = preload("res://assets/ui/workshop/dock_button.png")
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
		if FRAME_ART:
			# Mr.Salmi's wooden frame with a cream face, like the kitchen's buttons
			draw_texture_rect(FRAME_ART, Rect2(Vector2(-r, -r), Vector2(r, r) * 2.0), false)
		else:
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
	# never wider than the screen: rows wrap their words instead
	card.custom_minimum_size = Vector2(minf(width, size.x - 56.0), 0)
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
	content.custom_minimum_size.x = card.custom_minimum_size.x - 72.0   # so wrapping words know their width
	var place := func():
		_pass_presses(content)
		# wrapped words settle their height once laid out at the window's width
		scroll.custom_minimum_size.y = minf(content.get_combined_minimum_size().y, size.y - TOP - 520.0)
		await get_tree().process_frame
		if not is_instance_valid(card):
			return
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
	words.custom_minimum_size.x = 160
	words.add_child(_wrapping(UiKit.label(title, 38, INK, false)))
	if line != "":
		words.add_child(_wrapping(UiKit.label(line, 28, Color("8a6a4a"), false)))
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
	buy.custom_minimum_size = Vector2(210, 102)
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
	var label := _wrapping(UiKit.label(text, 30, Color("8a6a4a"), false))
	label.custom_minimum_size.x = 200
	row.add_child(label)
	return row


## How long a crop takes, in words: "20 min", "1 h", "1 h 30".
static func grow_text(seconds: int) -> String:
	var minutes := int(round(seconds / 60.0))
	if minutes < 60:
		return "%d min" % maxi(1, minutes)
	return "%d h" % (minutes / 60) if minutes % 60 == 0 else "%d h %02d" % [minutes / 60, minutes % 60]


## A label that breaks onto more lines rather than widening its window past the screen.
static func _wrapping(label: Label) -> Label:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## The picture for a stall kind's farm stock: the crop or animal good that fills it.
func stall_texture(kind: String) -> Texture2D:
	for crop in GameState.farm_crops():
		if GameState.crop_stall(crop) == kind:
			return GameState.farm_good_texture(str(GameState.crop_data(crop).get("good", crop)))
	for b in GameState.farm_building_ids():
		if str(GameState.farm_building_data(b).get("stall", "")) == kind:
			return GameState.farm_good_texture(str(GameState.farm_building_data(b).get("good", "")))
	return null


func crop_texture(crop: String) -> Texture2D:
	return GameState.farm_good_texture(str(GameState.crop_data(crop).get("good", crop)))


# --- Tools ---------------------------------------------------------------------------
# A tool turns taps and finger drags on the map into work: "dig" makes soil, "path" lays
# paths, "remove" takes soil and paths back to grass, "plant:<crop>" sows that crop and
# "harvest" picks ripe crops. While a tool is on, a bar with Done replaces the buttons.

func set_tool(t: String) -> void:
	tool = t
	_close_popup()
	if _buttons:
		_buttons.visible = t == ""
	if _mode_bar:
		_mode_bar.visible = t != ""
	_refresh_mode_bar()
	view.invalidate_ground()


func _build_mode_bar() -> void:
	_mode_bar = PanelContainer.new()
	_mode_bar.name = "ModeBar"
	_mode_bar.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(PAPER, 40, 12, 8, WOOD), 26, 16))
	_mode_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_mode_bar.offset_left = 40
	_mode_bar.offset_right = -40
	_mode_bar.offset_top = -230
	_mode_bar.offset_bottom = -60
	_mode_bar.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	_mode_bar.add_child(row)
	_mode_icon = TextureRect.new()
	_mode_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mode_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mode_icon.custom_minimum_size = Vector2(110, 110)
	row.add_child(_mode_icon)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	_mode_title = UiKit.label("", 40, INK, false)
	_mode_title.name = "ModeTitle"
	words.add_child(_mode_title)
	_mode_line = UiKit.label("", 28, Color("8a6a4a"), false)
	_mode_line.name = "ModeLine"
	words.add_child(_mode_line)
	row.add_child(words)
	var done := Button.new()
	done.name = "DoneButton"
	done.text = "Done"
	UiKit.style_button(done, "green", 36, 26)
	done.custom_minimum_size = Vector2(200, 100)
	done.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	done.pressed.connect(func(): set_tool(""))
	row.add_child(done)
	add_child(_mode_bar)


func _refresh_mode_bar() -> void:
	if _mode_bar == null or tool == "":
		return
	var icon: Texture2D
	var title := ""
	var line := ""
	if tool == "dig":
		icon = FarmLandScript.art_texture("farm/fields/empty")
		title = "Dig soil, %d cash" % GameState.dig_price()
		line = "Soil %d of %d. Tap or drag beside your farm." % [GameState.soil_count(), GameState.soil_cap()]
	elif tool == "path":
		icon = FarmLandScript.art_texture("farm/ground/path")
		title = "Lay paths, %d cash" % GameState.path_price()
		line = "Buildings beside a path work faster."
	elif tool == "remove":
		icon = load("res://assets/ui/juice/button_close.png")
		title = "Remove soil or path"
		line = "Soil costs 3 cash, a path 1. Tap or drag."
	elif tool == "compost":
		icon = Juice.texture("compost_full")
		title = "Compost, %d left" % GameState.compost_bags
		line = "Drag over growing crops: each bag halves the time left."
	elif tool == "harvest":
		icon = FarmLandScript.art_texture("farm/tools/sickle")
		title = "Harvest"
		line = "Drag over ripe crops."
	elif tool.begins_with("plant:"):
		var crop := tool.trim_prefix("plant:")
		icon = crop_texture(crop)
		title = "Plant %s, %d cash" % [str(GameState.crop_data(crop).get("name", crop)).to_lower(), GameState.seed_price(crop)]
		line = "Ready in %s. Drag over empty soil." % GameState.time_text(int(GameState.crop_data(crop).get("grow_seconds", 60)))
	_mode_icon.texture = icon
	_mode_title.text = title
	_mode_line.text = line


## Uses the current tool on one cell. Returns true when it did something.
func use_tool(cell: Vector2i) -> bool:
	if tool == "dig":
		return GameState.dig_soil(cell)
	if tool == "path":
		return GameState.lay_path(cell)
	if tool == "remove":
		return GameState.clear_tile(cell)
	if tool == "harvest":
		return GameState.harvest_tile(cell)
	if tool == "compost":
		return GameState.compost_crop(cell)
	if tool.begins_with("plant:"):
		var crop := tool.trim_prefix("plant:")
		if GameState.tile_state(cell) == "empty" and not GameState.crop_reaches(cell, crop):
			return false   # dragging over soil of another crop's building: skip it quietly
		return GameState.plant_tile(cell, crop)
	return false


## The seeds window for an empty soil tile: pick a crop, and it is planted there; drag
## over more empty soil to plant the same crop.
func open_seeds(cell: Vector2i) -> void:
	var column := _window("SeedsWindow", "Plant", 860.0)
	for crop in GameState.farm_crops():
		var c := GameState.crop_data(crop)
		var name := str(c.get("name", crop))
		var line := "%s, %d to %s" % [grow_text(int(c.get("grow_seconds", 60))), int(c.get("yield", 2)),
				"the barn" if GameState.crop_stall(crop) == "" else str(GameData.shops.get(GameState.crop_stall(crop), {}).get("name", "the barn")).to_lower()]
		line += ", +%d cash" % GameState.harvest_cash(crop)
		if GameState.crop_unlocked(crop) and not GameState.crop_reaches(cell, crop):
			var home := str(GameState.farm_building_data(GameState.crop_home(crop)).get("name", ""))
			_row(column, crop_texture(crop), name, line, _lock_note("Needs %s" % home.to_lower()))
		elif GameState.crop_unlocked(crop):
			_row(column, crop_texture(crop), name, line, _cash_button("Plant_" + crop, GameState.seed_price(crop), func():
				set_tool("plant:" + crop)
				if GameState.plant_tile(cell, crop):
					view._pops[cell] = 0.0))
		elif GameState.farm_level < int(c.get("level", 1)):
			_row(column, crop_texture(crop), name, "", _lock_note("Farm level %d" % int(c.get("level", 1))))
		else:
			_row(column, crop_texture(crop), name, "", _lock_note("Kitchen stall first"))


## A growing crop: how long it has left, and compost from the kitchen's bin to halve
## that. Using it keeps the compost in hand to drag over more crops.
func open_crop(cell: Vector2i) -> void:
	var crop := GameState.tile_crop(cell)
	var column := _window("CropWindow", str(GameState.crop_data(crop).get("name", crop)), 820.0)
	_row(column, crop_texture(crop), "Ready in %s" % GameState.time_text(GameState.tile_left(cell)),
			"%d of %s" % [int(GameState.crop_data(crop).get("yield", 2)), str(GameState.crop_data(crop).get("name", crop)).to_lower()])
	var use := Button.new()
	use.name = "UseCompost"
	use.text = "Use"
	UiKit.style_button(use, "green", 34, 24)
	use.custom_minimum_size = Vector2(190, 102)
	use.disabled = GameState.compost_bags <= 0
	use.pressed.connect(func():
		set_tool("compost")
		if GameState.compost_crop(cell):
			view._pops[cell] = 0.0)
	var line := "%d bag%s from the kitchen's bin. Halves the time left." % [GameState.compost_bags, "" if GameState.compost_bags == 1 else "s"]
	_row(column, Juice.texture("compost_full"), "Compost", line, use)


## Build: the shovel, paths and remover first, then every building.
func open_build() -> void:
	var list := _window("BuildWindow", "Build")
	var soil_line := "Soil %d of %d" % [GameState.soil_count(), GameState.soil_cap()]
	if GameState.soil_count() >= GameState.soil_cap():
		soil_line += ", more at the next farm level"
	_row(list, FarmLandScript.art_texture("farm/fields/empty"), "Shovel", soil_line, _tool_button("Tool_dig", "dig", GameState.dig_price()))
	_row(list, FarmLandScript.art_texture("farm/ground/path"), "Path", "Buildings beside one work faster", _tool_button("Tool_path", "path", GameState.path_price()))
	var remove := Button.new()
	remove.name = "Tool_remove"
	remove.text = "Use"
	UiKit.style_button(remove, "red", 34, 24)
	remove.custom_minimum_size = Vector2(210, 102)
	remove.pressed.connect(func(): set_tool("remove"))
	_row(list, load("res://assets/ui/juice/button_close.png"), "Remove", "Soil 3 cash, path 1", remove)
	for id in GameState.farm_building_ids():
		var b := GameState.farm_building_data(id)
		var have := GameState.farm_building_count(id)
		var most := GameState.farm_building_max(id)
		if id == "barn" or (have >= most and most == 1):
			continue
		var pic := FarmLandScript.art_texture(str(b.get("art", "")))
		var makes := ", ".join(GameState.farm_recipes(id).map(func(r): return GameState.farm_good_name(str(r["out"]))))
		if GameState.home_crop(id) != "":
			makes = "Lets %s grow on soil joined to it" % str(GameState.crop_data(GameState.home_crop(id)).get("name", "")).to_lower()
		if b.get("many", false):
			makes += ", %d of %d" % [have, most]
		var stall_kind := str(b.get("stall", ""))
		if GameState.farm_level < int(b.get("level", 1)):
			_row(list, pic, str(b["name"]), makes, _lock_note("Farm level %d" % int(b.get("level", 1))))
		elif stall_kind != "" and not GameState.stall_kind_unlocked(stall_kind):
			_row(list, pic, str(b["name"]), makes, _lock_note("Kitchen stall first"))
		elif have >= most:
			_row(list, pic, str(b["name"]), makes, _lock_note("Next farm level"))
		else:
			_row(list, pic, str(b["name"]), makes, _cash_button("Building_" + id, int(b.get("cash", 0)), func():
				var before := GameState.farm_buildings.keys()
				if GameState.buy_farm_building(id):
					_close_popup()
					for key in GameState.farm_buildings:
						if not before.has(key):
							view.pop_item("bld:" + key)))


func _tool_button(id: String, t: String, price: int) -> Button:
	var b := _cash_button(id, price, func(): set_tool(t))
	b.disabled = false   # the price is per tile; the tool itself is free to pick up
	return b


## The barn: the farm's goods and how full it is, then every land's stall stock.
func open_barn() -> void:
	var column := _window("BarnWindow", "Barn")
	_add_move_row.call_deferred(column, "barn")
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	# Each good has its own limit; an upgrade raises all of them
	var limit := UiKit.label("Holds up to %d of each" % GameState.barn_capacity(), 34, INK, false)
	limit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	limit.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(limit)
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
		grid.add_child(_good_tile(g, GameState.barn_count(g), GameState.barn_capacity()))
	if grid.get_child_count() == 0:
		column.add_child(UiKit.label("Harvest to fill it", 32, Color("8a6a4a"), false))
	else:
		column.add_child(grid)
	_row(column, Juice.texture("compost_full"), "Compost: %d" % GameState.compost_bags, "From the kitchen's compost bin. Tap a growing crop to use it.")
	var kinds: Array = []
	for kind in GameData.shops:
		if GameState.stock_cap(kind) > 0:
			kinds.append(kind)
	if not kinds.is_empty():
		column.add_child(UiKit.label("Stall stock", 36, INK, false))
	for kind in kinds:
		var stock := GameState.land_stock(kind)
		var cap := GameState.stock_cap(kind)
		var sells := "Sells for %d cash each, slowly" % GameState.unit_price(kind)
		var count := UiKit.label("%d/%d" % [stock, cap], 38, LEAF if stock * 2 >= cap else Color("b4552f"), true)
		_row(column, stall_texture(kind), str(GameData.shops[kind].get("name", kind)), sells, count)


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


## The truck's orders: goods from the barn for cash and farm XP.
func open_orders() -> void:
	if not GameState.farm_building_built("orders"):
		var column := _window("OrdersWindow", "Orders", 760.0)
		var data := GameState.farm_building_data("orders")
		_row(column, FarmLandScript.art_texture(str(data.get("art", ""))), str(data.get("name", "")), "Build it first", null)
		return
	GameState._fill_orders()
	var column := _window("OrdersWindow", "Orders")
	_add_move_row.call_deferred(column, "orders")
	for i in GameState.farm_orders.size():
		var order: Dictionary = GameState.farm_orders[i]
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff8ea"), 26, 0, 3, Color("e0b77c")), 18, 12))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		if not GameState.farm_order_ready(i):
			row.add_child(UiKit.picture(FarmLandScript.art_texture("farm/truck"), 110.0))
			var wait_label := UiKit.label("Next truck in %s" % GameState.time_text(GameState.farm_order_wait_left(i)), 34, Color("8a6a4a"), false)
			wait_label.name = "TruckWait"
			row.add_child(wait_label)
			column.add_child(card)
			# counts down each second; the window refreshes when the truck comes
			var tick := Timer.new()
			tick.wait_time = 1.0
			tick.autostart = true
			var slot := i
			tick.timeout.connect(func():
				var left := GameState.farm_order_wait_left(slot)
				if left <= 0:
					tick.stop()
					open_orders()
				else:
					wait_label.text = "Next truck in %s" % GameState.time_text(left))
			card.add_child(tick)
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
		send.custom_minimum_size = Vector2(150, 102)
		send.disabled = not GameState.barn_has(order["want"])
		send.pressed.connect(func():
			if GameState.deliver_farm_order(i):
				open_orders())
		buttons.add_child(send)
		var skip := Button.new()
		skip.name = "Skip_%d" % i
		skip.text = "Skip"
		UiKit.style_button(skip, "red", 26, 18)
		skip.custom_minimum_size = Vector2(150, 102)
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


## A building: the barn and the order board open their windows; the rest show what they
## make (animal houses: what feeding them brings), and can be removed for a little cash.
func open_building(id: String) -> void:
	match GameState.farm_building_type(id):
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
	var grows := GameState.home_crop(GameState.farm_building_type(id))
	if grows != "":
		_row(column, crop_texture(grows), str(GameState.crop_data(grows).get("name", grows)), "Grow on soil joined to it", null)
	if GameState.farm_building_on_path(id):
		column.add_child(UiKit.label("Beside a path: works faster", 30, LEAF, false))
	if state == "working":
		var r := GameState.farm_job_recipe(id)
		_row(column, GameState.farm_good_texture(str(r["out"])), GameState.farm_good_name(str(r["out"])),
				"Ready in %s" % GameState.time_text(GameState.farm_job_left(id)))
	else:
		var recipes := GameState.farm_recipes(id)
		var animal := GameState.farm_is_animal_house(id)
		for index in recipes.size():
			var r: Dictionary = recipes[index]
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff8ea"), 26, 0, 3, Color("e0b77c")), 18, 12))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)
			row.add_child(_good_tile(str(r["out"]), int(r.get("n", 1))))
			row.add_child(UiKit.label("=", 44, INK, false))
			var can := true
			if animal:
				var feed := GameState.farm_feed(id)
				if feed != "":
					row.add_child(_good_tile(feed, GameState.barn_count(feed), 1))
				else:
					var cash_row := HBoxContainer.new()
					cash_row.add_theme_constant_override("separation", 6)
					cash_row.add_child(FarmLandScript.CashNote.new(40.0))
					cash_row.add_child(UiKit.label(str(GameState.farm_feed_cash(id)), 38, LEAF, false))
					cash_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					row.add_child(cash_row)
					can = GameState.cash >= GameState.farm_feed_cash(id)
			else:
				for g in r["in"]:
					row.add_child(_good_tile(str(g), GameState.barn_count(str(g)), int(r["in"][g])))
				can = GameState.barn_has(r["in"])
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(gap)
			var make := Button.new()
			make.name = "Make_%d" % index
			var secs := int(r["seconds"])
			if GameState.farm_building_on_path(id):
				secs = int(secs * float(GameState.rule("farm_path_speed", 0.85)))
			make.text = GameState.time_text(secs)
			UiKit.style_button(make, "green", 32, 20)
			make.custom_minimum_size = Vector2(150, 102)
			make.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			make.disabled = not can
			make.pressed.connect(func():
				if GameState.start_farm_job(id, index):
					_close_popup())
			row.add_child(make)
			column.add_child(card)
		if animal:
			column.add_child(UiKit.label("Fills the %s's stock, and 1 goes to the barn" % str(GameData.shops.get(str(data.get("stall", "")), {}).get("name", "stall")).to_lower(), 28, Color("8a6a4a"), false))
	var remove := Button.new()
	remove.name = "RemoveBuilding"
	remove.text = "Remove  %d" % GameState.remove_building_price(id)
	UiKit.style_button(remove, "red", 28, 18)
	remove.custom_minimum_size = Vector2(0, 102)
	remove.size_flags_horizontal = Control.SIZE_SHRINK_END
	remove.disabled = GameState.cash < GameState.remove_building_price(id)
	remove.pressed.connect(func():
		var at: Vector2 = view._centre("bld:" + id) - view.pan
		if GameState.remove_farm_building(id):
			_close_popup()
			Juice.sparkle_burst(self, at, 14, 120.0, 46.0))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 16)
	row.add_child(_move_button(id))
	row.add_child(remove)
	column.add_child(row)


## The Move button at the foot of a window, once the window's rows are in.
func _add_move_row(column: Control, id: String) -> void:
	if not is_instance_valid(column) or column.is_queued_for_deletion():
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(_move_button(id))
	column.add_child(row)


## A free Move button for a building: it lifts the building, and the next tap on the map
## (or a drag of the building) sets it down. A building with soil touching it stays put.
func _move_button(id: String) -> Button:
	var b := Button.new()
	b.name = "MoveBuilding"
	b.text = "Move"
	UiKit.style_button(b, "blue", 28, 22)
	b.custom_minimum_size = Vector2(0, 102)
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.pressed.connect(func(): start_move(id))
	return b


## Lifts a building to move it, unless soil touches it.
func start_move(id: String) -> bool:
	if not GameState.farm_item_movable("bld:" + id):
		return false
	_close_popup()
	view.moving = "bld:" + id
	set_move_mode(true)
	GameState.toast.emit("Tap where it should go, or drag it there.")
	return true


# --- The map -----------------------------------------------------------------------

## The scrolling farm, seen slanted like the farm pictures: cells are diamonds. Cell
## (x, y) runs down-right with x and down-left with y. Drawn in map pixels, shifted by `pan`.
## Around the map lies a ring of scenery (woods, ponds, rocks) so the screen never shows
## bare green; the camera stops at the map's edge.
class MapView extends Control:
	const RING := 32                 # cells of scenery drawn around the map
	const MARGIN_CELLS := 5.0
	const PROPS := ["tree_big", "tree_small", "bush", "rock_big", "rock_small", "stump"]

	var screen
	var pan := Vector2.ZERO          # map pixel at the view's top-left corner
	var cell := 160.0                # a cell's diamond width
	var _press_at := Vector2.ZERO
	var _press_item := ""
	var _pressing := false
	var _dragging := false           # moving an item
	var _panning := false
	var _painting := false           # dragging a tool over cells
	var _stroke: Dictionary = {}     # cells the tool already worked in this stroke
	var _pan_from := Vector2.ZERO
	var _drag_cell := Vector2.ZERO   # finger, in cells, while dragging an item
	var _drag_grab := Vector2.ZERO   # finger offset from the item's corner, in cells
	var _press_time := 0.0           # seconds the finger has been down
	var moving := ""                 # a building lifted with the Move button, waiting for a tap
	var _touches: Dictionary = {}    # finger index -> where it is, for pinching
	var _pinch_gap := 0.0            # distance between two fingers when the pinch last moved
	var _pinch_mid := Vector2.ZERO   # the point between them then
	var _pinching := false
	var _reveal: Dictionary = {}     # area -> seconds since it opened (the fog lifts)
	var _time := 0.0
	var _flyers: Array = []          # {"tex", "from": Vector2 map px, "t"}
	var _floats: Array = []          # {"text", "t"}
	var _pops: Dictionary = {}       # item id or cell -> seconds
	var _bounce: Dictionary = {}     # item id -> seconds (refused move)
	var _font: Font
	var _grass: Texture2D
	var _ground: GroundLayer       # the ground, drawn once for a window around the screen
	var _ground_cell := 0.0
	var _ground_dirty := true
	var _c: CanvasItem              # where the ground functions draw
	var _areas_of := PackedInt32Array()   # area of each cell, row by row
	var _obstacles: Array = []      # cells with a tree or rock, kept so the map needn't look each frame
	var _noise := FastNoiseLite.new()     # smooth patches: meadows, woods, ponds
	var _decor: Dictionary = {}     # map cell -> [prop, size, offset]: small rocks and bushes on the grass
	var _decor_order: Array = []    # the decorated cells, back to front
	var _scenery: Dictionary = {}   # cell outside the map -> its ground picture
	var _scenery_props: Array = []  # [cell, prop, size, offset], back to front
	var _atlas: Texture2D           # the props in one picture, so a forest draws in one go
	var _atlas_at: Dictionary = {}  # prop -> its square in the atlas
	var _map := Vector2i(30, 30)    # the map's size in cells, kept so drawing needn't ask each time
	var _grass_of: Dictionary = {}  # map cell -> its grass picture, picked once

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_grass = FarmLandScript.art_texture("farm/tiles/grass")
		_c = self
		_noise.seed = 7
		_noise.frequency = 0.09
		var m := GameState.farm_map_size()
		_map = m
		_areas_of.resize(m.x * m.y)
		for y in m.y:
			for x in m.x:
				_areas_of[y * m.x + x] = GameState.farm_area_at(Vector2i(x, y))
		_find_obstacles()
		_make_atlas()
		_make_scenery()
		_ground = GroundLayer.new()
		_ground.view = self
		_ground.show_behind_parent = true
		_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_ground)
		for pair in _signals():
			pair[0].connect(pair[1])
		resized.connect(_fit)
		_fit()

	func _signals() -> Array:
		return [[GameState.farm_area_opened, _on_land_changed], [GameState.farm_cleared, _on_cleared],
				[GameState.farm_harvested, _on_harvested], [GameState.farm_planted, _on_planted],
				[GameState.farm_harvest_paid, _on_harvest_paid],
				[GameState.farm_sold, _on_sold], [GameState.farm_tile_changed, _on_tile_changed],
				[GameState.farm_moved, _on_item_changed], [GameState.farm_removed, _on_item_changed],
				[GameState.built, _on_built]]

	func _exit_tree() -> void:
		for pair in _signals():
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])

	func _area_at(x: int, y: int) -> int:
		return _areas_of[y * _map.x + x] if x >= 0 and y >= 0 and x < _map.x and y < _map.y else -1

	func _inside(x: int, y: int) -> bool:
		return x >= 0 and y >= 0 and x < _map.x and y < _map.y

	func _find_obstacles() -> void:
		_obstacles = []
		var m := GameState.farm_map_size()
		for y in m.y:
			for x in m.x:
				if GameState.farm_obstacle(Vector2i(x, y)) != "":
					_obstacles.append(Vector2i(x, y))
		_make_decor()

	static func _hash01(x: int, y: int, salt: int) -> float:
		return float(absi((x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)) % 10007) / 10007.0

	## Small rocks and bushes on the grass, placed by what is around each cell: more beside
	## trees and rocks still standing, along the edges of an area and in meadow patches, so
	## newly opened land joins the rest looking lived in rather than plain green.
	func _make_decor() -> void:
		_decor = {}
		var m := GameState.farm_map_size()
		for y in m.y:
			for x in m.x:
				var c := Vector2i(x, y)
				if GameState.farm_obstacle(c) != "":
					continue
				var trees := 0
				var rocks := 0
				var edge := false
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						if dx == 0 and dy == 0:
							continue
						var n := Vector2i(x + dx, y + dy)
						if not _inside(n.x, n.y) or _area_at(n.x, n.y) != _area_at(x, y):
							edge = true
							continue
						var o := GameState.farm_obstacle(n)
						if o.begins_with("tree") or o == "bush":
							trees += 1
						elif o != "":
							rocks += 1
				var meadow := maxf(0.0, _noise.get_noise_2d(x, y))
				var chance := 0.025 + 0.11 * trees + 0.1 * rocks + (0.1 if edge else 0.0) + meadow * 0.1
				if _hash01(x, y, 1) >= chance:
					continue
				var pick := _hash01(x, y, 2)
				var prop := "bush"
				if rocks > trees or (trees == 0 and pick < 0.45):
					prop = "rock_small"
				elif pick > 0.93:
					prop = "stump"
				var size := (0.34 if prop == "rock_small" else 0.44) + _hash01(x, y, 3) * 0.14
				var off := Vector2(_hash01(x, y, 4) - 0.5, _hash01(x, y, 5) - 0.5) * 0.36
				_decor[c] = [prop, size, off]
		_decor_order = _decor.keys()
		_decor_order.sort_custom(func(a, b): return a.x + a.y < b.x + b.y)

	## The ring of scenery around the map: grass at the map's edge, then woods and ponds.
	func _make_scenery() -> void:
		_scenery = {}
		_scenery_props = []
		var m := GameState.farm_map_size()
		var dark := FarmLandScript.art_texture("farm/ground/grass_dark")
		var water := FarmLandScript.art_texture("farm/ground/water")
		var lily := FarmLandScript.art_texture("farm/ground/water_lily")
		for y in range(-RING, m.y + RING):
			for x in range(-RING, m.x + RING):
				if _inside(x, y):
					continue
				var d := maxi(maxi(-x, x - m.x + 1), maxi(-y, y - m.y + 1))   # cells from the map
				var wood := _noise.get_noise_2d(x, y)
				var wet := _noise.get_noise_2d(x * 1.7 + 300.0, y * 1.7 - 200.0)
				var c := Vector2i(x, y)
				if d >= 3 and wet < -0.38 and water:
					_scenery[c] = lily if (lily and _hash01(x, y, 6) < 0.15) else water
					continue
				_scenery[c] = dark if (dark and (d >= 3 or wood > 0.15)) else _ground_tile(x, y)
				var chance := clampf(0.12 + 0.07 * d + wood * 0.6, 0.06, 0.8)
				if wet < -0.3:
					chance *= 0.4   # an open bank beside a pond
				if _hash01(x, y, 7) >= chance:
					continue
				var pick := _hash01(x, y, 8)
				var prop := "bush"
				if wood > 0.0 or d >= 4:
					prop = "tree_big" if pick < 0.55 else ("tree_small" if pick < 0.85 else "bush")
				else:
					prop = "bush" if pick < 0.4 else ("rock_small" if pick < 0.7 else ("rock_big" if pick < 0.85 else "tree_small"))
				var size: float = {"tree_big": 1.5, "tree_small": 1.15, "bush": 0.85, "rock_big": 1.0, "rock_small": 0.7, "stump": 0.8}[prop] * (0.85 + _hash01(x, y, 9) * 0.3)
				var off := Vector2(_hash01(x, y, 10) - 0.5, _hash01(x, y, 11) - 0.5) * 0.3
				_scenery_props.append([c, prop, size, off])
		_scenery_props.sort_custom(func(a, b): return a[0].x + a[0].y < b[0].x + b[0].y)

	## Puts the trees, bushes, rocks and stump pictures side by side in one texture.
	func _make_atlas() -> void:
		var img := Image.create(256 * PROPS.size(), 256, false, Image.FORMAT_RGBA8)
		for i in PROPS.size():
			_atlas_at[PROPS[i]] = Rect2(256 * i, 0, 256, 256)
			var tex := FarmLandScript.art_texture("farm/clear/" + PROPS[i])
			if tex == null:
				continue
			var part := tex.get_image()
			if part == null:
				continue
			if part.is_compressed():
				part.decompress()
			part.convert(Image.FORMAT_RGBA8)
			if part.get_size() != Vector2i(256, 256):
				part.resize(256, 256)
			img.blit_rect(part, Rect2i(0, 0, 256, 256), Vector2i(256 * i, 0))
		_atlas = ImageTexture.create_from_image(img)

	## A prop from the atlas standing on cell point `at` (in cells), `size` cells wide.
	func _draw_prop(prop: String, at: Vector2, size: float, tint := Color.WHITE) -> void:
		var side := cell * size
		var foot := iso(at) + Vector2(0, cell_h() * 0.3 * size)
		_c.draw_texture_rect_region(_atlas, Rect2(foot - Vector2(side / 2.0, side * 0.96), Vector2(side, side)), _atlas_at[prop], tint)

	func _on_land_changed(_area: int) -> void:
		_find_obstacles()
		invalidate_ground()

	func _on_cleared(_cell: Vector2i, _kind: String) -> void:
		_find_obstacles()
		invalidate_ground()

	func _on_tile_changed(_cell: Vector2i) -> void:
		invalidate_ground()
		if screen:
			screen._refresh_mode_bar()

	func _on_item_changed(_id: String) -> void:
		invalidate_ground()

	func _on_built(_what: String) -> void:
		invalidate_ground()

	func invalidate_ground() -> void:
		_ground_dirty = true

	## Moves the ground layer with the map, and redraws it only when the screen leaves
	## the part it has drawn, the zoom changes or the land changes.
	func _update_ground() -> void:
		if _ground == null or size.x <= 0.0:
			return
		var view_rect := Rect2(pan, size)
		if _ground_dirty or _ground_cell != cell or not _ground.window.encloses(view_rect) or not _reveal.is_empty():
			_ground.window = Rect2(pan - size * 0.3, size * 1.6)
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

	func _fit() -> void:
		if size.x > 0.0 and cell == 160.0:
			cell = floorf(size.x / CELLS_ACROSS)
		_clamp_pan()

	## Zooms in or out around a point on screen.
	func zoom_by(factor: float, around: Vector2) -> void:
		var before := cell_at(around + pan)
		cell = clampf(cell * factor, min_cell(), size.x / 4.0)
		pan = iso(before) - around
		_clamp_pan()
		queue_redraw()

	## The smallest cell (most zoomed out) at which the map and its scenery still cover the view.
	func min_cell() -> float:
		var m := Vector2(GameState.farm_map_size())
		var tall := (m.x + m.y) * ISO / 2.0 + MARGIN_CELLS * 2.0
		var wide := (m.x + m.y) / 2.0 + MARGIN_CELLS * 2.0
		return maxf(size.x / 16.0, maxf(size.y / tall, size.x / wide))

	func cell_h() -> float:
		return cell * ISO

	## Scenery shown past the map's corners, in pixels: enough that zoomed out, the map
	## and its scenery still fill the screen.
	func _margin() -> float:
		return cell * MARGIN_CELLS

	## Map pixel of a point given in cells (fractions allowed).
	func iso(c: Vector2) -> Vector2:
		var rows := float(_map.y)
		return Vector2(_margin() + rows * cell / 2.0 + (c.x - c.y) * cell / 2.0, _margin() + (c.x + c.y) * cell_h() / 2.0)

	## The point in cells under a map pixel.
	func cell_at(map_px: Vector2) -> Vector2:
		var rows := float(_map.y)
		var dx := (map_px.x - _margin() - rows * cell / 2.0) / (cell / 2.0)
		var dy := (map_px.y - _margin()) / (cell_h() / 2.0)
		return Vector2((dx + dy) / 2.0, (dy - dx) / 2.0)

	## The cell under a point on screen.
	func cell_under(view_point: Vector2) -> Vector2i:
		var c := cell_at(view_point + pan)
		return Vector2i(floori(c.x), floori(c.y))

	## A cell point on screen (relative to this view).
	func to_view(c: Vector2) -> Vector2:
		return iso(c) - pan

	## The map's box with its margin: the camera never goes past it.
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

	## Looks at the middle of the farm: its buildings and soil.
	func centre_on_farm() -> void:
		_fit()
		var sum := Vector2.ZERO
		var n := 0
		for id in GameState.farm_item_ids():
			if GameState.farm_item_cell(id) != null:
				sum += _centre(id)
				n += 1
		for c in GameState.farm_tiles:
			sum += iso(Vector2(c) + Vector2(0.5, 0.5))
			n += 1
		if n == 0:
			var r := GameState.farm_area_rect(0)
			pan = iso(Vector2(r.position) + Vector2(r.size) / 2.0) - size / 2.0
		else:
			pan = sum / n - size / 2.0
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
		# the ground under the finger first, then a little lower (a tall picture's foot),
		# unless the finger is on soil: a crop behind a building is tapped, not the building
		var under := cell_at(view_point + pan)
		var on_soil := str(GameState.farm_tiles.get(Vector2i(floori(under.x), floori(under.y)), {}).get("t", "")) == "soil"
		for lift in ([0.0] if on_soil else [0.0, cell_h() * 0.7]):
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

	## The tap on a building, as a finger would make it (also used by the tests).
	func press_item(id: String) -> void:
		screen.open_building(id.trim_prefix("bld:"))

	## A tap on a cell with no tool: plant empty soil, harvest a ripe crop (and pick up the
	## sickle to drag over more), clear a tree, open a locked area.
	func press_cell(c: Vector2i) -> void:
		var area := GameState.farm_area_at(c)
		if area >= 0 and not GameState.farm_area_open(area):
			screen.open_area(area)
			return
		match GameState.tile_state(c):
			"empty":
				screen.open_seeds(c)
				return
			"ripe":
				if GameState.harvest_tile(c):
					screen.set_tool("harvest")
				return
			"growing":
				screen.open_crop(c)
				return
		if GameState.farm_obstacle(c) != "":
			screen.open_clear(c)

	## The current tool on a cell, once per stroke.
	func paint_cell(c: Vector2i) -> void:
		if _stroke.has(c):
			return
		_stroke[c] = true
		if screen.use_tool(c):
			_pops[c] = 0.0

	## Drops a dragged building with its corner at `corner` (in cells): moves it to that
	## cell, or bounces it back.
	func drop_item(id: String, corner: Vector2) -> bool:
		var c := Vector2i(roundi(corner.x), roundi(corner.y))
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

	## The locked area under a point on screen, or -1.
	func locked_area_at(view_point: Vector2) -> int:
		var a := GameState.farm_area_at(cell_under(view_point))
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
				_painting = false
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
		var tool_on: bool = screen != null and screen.tool != ""
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_press_time = 0.0
				_press_at = event.position
				_press_item = "" if tool_on else item_at(event.position)
				_pan_from = pan
				_dragging = false
				_panning = false
				_painting = false
				_stroke = {}
			else:
				if _dragging:
					drop_item(_press_item, _drag_cell - _drag_grab)
					moving = ""
					screen.set_move_mode(false)
				elif moving != "" and not _panning:
					# the building lifted with Move goes down centred where the finger lifts
					var r := GameState.farm_item_rect(moving)
					var at := cell_at(event.position + pan) - Vector2(r.size) / 2.0
					drop_item(moving, at)
					moving = ""
					screen.set_move_mode(false)
				elif tool_on:
					if not _painting:
						paint_cell(cell_under(event.position))
				elif not _panning:
					if _press_item != "":
						press_item(_press_item)
					else:
						press_cell(cell_under(event.position))
				_pressing = false
				_dragging = false
				_panning = false
				_painting = false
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
			if not _dragging and not _panning and not _painting and moved.length() > DRAG_START:
				if tool_on:
					_painting = true
					paint_cell(cell_under(_press_at))
				elif screen.move_mode and _press_item != "":
					_start_drag(event.position)
				else:
					_panning = true
			if _dragging:
				_drag_cell = cell_at(event.position + pan)
			elif _painting:
				# every cell between the last point and this one, so a fast swipe leaves no gaps
				var from := cell_at(event.position - event.relative + pan)
				var to := cell_at(event.position + pan)
				var steps := maxi(1, ceili(from.distance_to(to) * 3.0))
				for k in steps + 1:
					var p := from.lerp(to, float(k) / steps)
					paint_cell(Vector2i(floori(p.x), floori(p.y)))
			elif _panning:
				pan = _pan_from - moved
				_clamp_pan()
			queue_redraw()
			accept_event()

	func _barn_point() -> Vector2:
		return _centre("bld:barn") if GameState.farm_item_cell("bld:barn") != null else iso(Vector2(7, 4))

	func _on_harvested(c: Vector2i, _amount: int) -> void:
		var at := iso(Vector2(c) + Vector2(0.5, 0.5))
		var tex: Texture2D = screen.crop_texture(GameState.tile_crop(c)) if screen else null
		for k in 2:
			_flyers.append({"tex": tex, "from": at + Vector2(randf_range(-16, 16), randf_range(-12, 6)), "t": -k * 0.07})
		Juice.sparkle_burst(self, at - pan, 4, 40.0, 26.0)

	func _on_harvest_paid(c: Vector2i, paid: int) -> void:
		if paid > 0 and is_visible_in_tree():
			_floats.append({"text": "+%d" % paid, "t": 0.0, "at": iso(Vector2(c) + Vector2(0.5, 0.2))})

	func _on_planted(c: Vector2i) -> void:
		_pops[c] = 0.0

	func _on_sold(_kind: String, _units: int, earned: int) -> void:
		if is_visible_in_tree():
			_floats.append({"text": "+%d" % earned, "t": 0.0})

	func _process(delta: float) -> void:
		_time += delta
		_update_ground()
		if _pressing and not _dragging and not _panning and not _painting and _press_item != "":
			_press_time += delta
			if _press_time >= HOLD_TIME:   # held still: pick it up, unless soil touches it
				if GameState.farm_item_movable(_press_item):
					_start_drag(_press_at)
				else:
					_press_item = ""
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
		# crops, buildings, trees and rocks on screen, from the back to the front
		var view_rect := Rect2(pan - Vector2(cell * 1.5, cell * 1.5), size + Vector2(cell * 3.0, cell * 3.5))
		var things: Array = []
		for id in _draw_order():
			if not (_dragging and id == _press_item) and view_rect.has_point(_centre(id)):
				things.append([_depth(id), id])
		for c in _obstacles:
			if view_rect.has_point(iso(Vector2(c.x + 0.5, c.y + 0.5))):
				things.append([c.x + c.y + 1.0, c])
		for c in GameState.farm_tiles:
			if GameState.farm_tiles[c]["t"] == "soil" and GameState.tile_state(c) != "empty" and view_rect.has_point(iso(Vector2(c.x + 0.5, c.y + 0.5))):
				things.append([c.x + c.y + 1.0, [c]])
		things.sort_custom(func(a, b): return a[0] < b[0])
		for t in things:
			if t[1] is String:
				_draw_item(t[1], _centre(t[1]), 1.0)
			elif t[1] is Array:
				_draw_crop(t[1][0])
			else:
				_draw_obstacle(t[1])
		for a in GameState.farm_area_count():
			if not GameState.farm_area_open(a):
				var r := GameState.farm_area_rect(a)
				if view_rect.grow(cell).has_point(iso(Vector2(r.position) + Vector2(r.size) / 2.0)):
					_draw_area_sign(a)
		if screen and screen.move_mode:   # every building's squares, while one is picked up
			for id in _draw_order():
				var r := GameState.farm_item_rect(id)
				var shape := _diamond(Vector2(r.position), Vector2(r.size))
				draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 0.9, 0.3, 0.9), 4.0)
		if _dragging:
			var corner := _drag_cell - _drag_grab
			var c := Vector2i(roundi(corner.x), roundi(corner.y))
			var span := Vector2(GameState.farm_item_size(_press_item))
			var ok := GameState.farm_cell_free(_press_item, c)
			var shape := _diamond(Vector2(c), span)
			draw_colored_polygon(shape, Color(0.3, 0.9, 0.3, 0.4) if ok else Color(0.95, 0.25, 0.2, 0.4))
			draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 1, 1, 0.85), 4.0)
			_draw_item(_press_item, iso(corner + span / 2.0) - Vector2(0, 20), 0.85)
		var target := _barn_point() - Vector2(0, cell_h() * 0.6)
		for f in _flyers:
			if f["t"] < 0.0 or f["tex"] == null:
				continue
			var t := clampf(float(f["t"]) / 0.65, 0.0, 1.0)
			var p: Vector2 = f["from"].lerp(target, t) - Vector2(0, sin(t * PI) * 100.0)
			var side := cell * 0.36 * (1.0 - t * 0.3)
			draw_texture_rect(f["tex"], Rect2(p - Vector2(side, side) / 2.0, Vector2(side, side)), false)
		for f in _floats:
			var t := float(f["t"]) / 1.4
			var at: Vector2 = (f["at"] if f.has("at") else _barn_point() + Vector2(-20, -cell_h() * 1.6)) + Vector2(0, -t * 80.0)
			FarmLandScript.draw_cash(self, at + Vector2(-50, -32), 30.0, Color(1, 1, 1, 1.0 - t))
			draw_string(_font, at, f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color(0.12, 0.45, 0.18, 1.0 - t))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	## The range of cells in `rect` (map pixels), with a margin, clamped to the map and
	## `extra` cells of scenery around it.
	func _visible_cells(rect: Rect2, extra := 0) -> Rect2i:
		var m := GameState.farm_map_size()
		var pts := [cell_at(rect.position + Vector2(-cell, -cell)), cell_at(rect.position + Vector2(rect.size.x + cell, -cell)),
				cell_at(rect.position + Vector2(-cell, rect.size.y + cell * 2.0)), cell_at(rect.end + Vector2(cell, cell * 2.0))]
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p in pts:
			lo = lo.min(p)
			hi = hi.max(p)
		var x0 := clampi(floori(lo.x), -extra, m.x + extra)
		var y0 := clampi(floori(lo.y), -extra, m.y + extra)
		var x1 := clampi(ceili(hi.x), -extra, m.x + extra)
		var y1 := clampi(ceili(hi.y), -extra, m.y + extra)
		return Rect2i(x0, y0, x1 - x0, y1 - y0)

	## A grass picture for a cell: meadow patches of clover and flowers where the noise is
	## high, plain grass in four shades elsewhere.
	func _ground_tile(x: int, y: int) -> Texture2D:
		var c := Vector2i(x, y)
		if _grass_of.has(c):
			return _grass_of[c]
		var tex := _pick_grass(x, y)
		if _inside(x, y):
			_grass_of[c] = tex
		return tex

	func _pick_grass(x: int, y: int) -> Texture2D:
		var n := _noise.get_noise_2d(x * 1.3 + 50.0, y * 1.3)
		var h := _hash01(x, y, 12)
		var name := "grass_%d" % (1 + int(h * 4.0) % 4)
		if n > 0.32:
			name = "grass_flowers" if h < 0.35 else ("grass_clover" if h < 0.7 else name)
		elif h < 0.03:
			name = "grass_clover"
		var tex := FarmLandScript.art_texture("farm/ground/" + name)
		return tex if tex else _grass

	## Draws a ground tile picture with its diamond on cell (x, y).
	const TILE_TOP := 92.0     # in a 256 px tile, its top face (with grass tufts) starts here
	const TILE_FACE := 150.0   # and is this tall; the earth side below it is left out

	## Where a ground tile's top face goes for cell (x, y).
	func _tile_dest(x: int, y: int, grow := 1.03) -> Rect2:
		var side := cell / ART_DIAMOND * grow   # a little overlap hides the seams
		var k := side / 256.0
		var centre := iso(Vector2(x + 0.5, y + 0.5))
		return Rect2(centre.x - side / 2.0, centre.y - side * ART_CENTRE + TILE_TOP * k, side, TILE_FACE * k)

	func _draw_ground() -> void:
		var seen := _visible_cells(_ground.window, RING)
		var path_tex := FarmLandScript.art_texture("farm/ground/path")
		var pebbles := FarmLandScript.art_texture("farm/ground/path_pebbles")
		var soil_tex := FarmLandScript.art_texture("farm/fields/empty")
		var dark := FarmLandScript.art_texture("farm/ground/grass_dark")
		# Only the tiles' flat tops are drawn, so their order doesn't matter: they are drawn
		# grouped by picture, which lets the phone draw each group in one go.
		var groups := {}   # Texture2D -> [[dest, tint], ...]
		var fades: Array = []   # [dest, alpha] of dark tiles fading as an area opens
		var soils: Array = []   # soil cells on screen, for their edges
		var taken := {}         # cells under buildings: no decoration there
		for id in GameState.farm_item_ids():
			var r := GameState.farm_item_rect(id)
			for yy in range(r.position.y, r.end.y):
				for xx in range(r.position.x, r.end.x):
					taken[Vector2i(xx, yy)] = true
		for y in range(seen.position.y, seen.end.y):
			for x in range(seen.position.x, seen.end.x):
				var c := Vector2i(x, y)
				var tex: Texture2D
				var tint := Color.WHITE
				var dest := _tile_dest(x, y)
				if not _inside(x, y):
					tex = _scenery.get(c, dark)
				else:
					var area := _area_at(x, y)
					var open := GameState.farm_areas.has(area)
					var kind := GameState.farm_tile_kind(c)
					if kind == "path" and path_tex:
						tex = pebbles if (pebbles and _hash01(x, y, 13) < 0.2) else path_tex
					elif kind == "soil" and soil_tex:
						tex = soil_tex
						soils.append(c)
						dest = _tile_dest(x, y, 1.0)
					elif not open and dark:
						tex = dark
					else:
						tex = _ground_tile(x, y)
					if _reveal.has(area) and dark:
						fades.append([dest, 1.0 - float(_reveal[area]) / 1.2])
				if tex == null:
					_c.draw_colored_polygon(_diamond(Vector2(x, y), Vector2.ONE), Color("8fc95c") * tint)
					continue
				if not groups.has(tex):
					groups[tex] = []
				groups[tex].append([dest, tint])
		var src := Rect2(0, TILE_TOP, 256, TILE_FACE)
		for tex in groups:
			for item in groups[tex]:
				_c.draw_texture_rect_region(tex, item[0], src, item[1])
		for f in fades:
			_c.draw_texture_rect_region(dark, f[0], src, Color(1, 1, 1, f[1]))
		_draw_soil_edges(soils)
		if screen and (screen.tool == "path" or (screen.tool == "dig" and GameState.soil_count() < GameState.soil_cap())):
			# where the shovel or a path can go now: free cells touching the farm
			var m := GameState.farm_map_size()
			var g := Rect2i(Vector2i.ZERO, m).intersection(seen)
			for y in range(g.position.y, g.end.y):
				for x in range(g.position.x, g.end.x):
					var c := Vector2i(x, y)
					if GameState.farm_tile_buildable(c) and GameState.farm_tile_connected(c):
						_c.draw_colored_polygon(_diamond(Vector2(c) + Vector2(0.08, 0.08), Vector2(0.84, 0.84)), Color(1.0, 0.95, 0.5, 0.28))
		_draw_fence()
		# decorations and scenery props, all from one picture, back to front
		# both lists are kept back to front, so they merge without sorting
		var decor: Array = []
		for c in _decor_order:
			if seen.has_point(c) and not GameState.farm_tiles.has(c) and not taken.has(c):
				decor.append(c)
		var scenery: Array = []
		for p in _scenery_props:
			if seen.has_point(p[0]):
				scenery.append(p)
		var i := 0
		var j := 0
		var locked_tint := Color(0.62, 0.68, 0.58)
		while i < decor.size() or j < scenery.size():
			if j >= scenery.size() or (i < decor.size() and decor[i].x + decor[i].y <= scenery[j][0].x + scenery[j][0].y):
				var c: Vector2i = decor[i]
				var d: Array = _decor[c]
				_draw_prop(d[0], Vector2(c) + Vector2(0.5, 0.5) + d[2], d[1], Color.WHITE if GameState.farm_areas.has(_area_at(c.x, c.y)) else locked_tint)
				i += 1
			else:
				var p: Array = scenery[j]
				_draw_prop(p[1], Vector2(p[0]) + Vector2(0.5, 0.5) + p[3], p[2])
				j += 1
		if screen and (screen.move_mode or screen.tool != ""):
			var m := GameState.farm_map_size()
			var g := Rect2i(Vector2i.ZERO, m).intersection(seen)
			for cx in range(g.position.x, g.end.x + 1):
				_c.draw_line(iso(Vector2(cx, g.position.y)), iso(Vector2(cx, g.end.y)), Color(1, 1, 1, 0.3), 2.0)
			for cy in range(g.position.y, g.end.y + 1):
				_c.draw_line(iso(Vector2(g.position.x, cy)), iso(Vector2(g.end.x, cy)), Color(1, 1, 1, 0.3), 2.0)

	## Soil tiles side by side read as one field: a dug-in shadow along a field's back
	## edges and a light lip along its front, only where soil meets something else.
	func _draw_soil_edges(soils: Array) -> void:
		var shade := Color(0.16, 0.09, 0.03, 0.4)
		var lip := Color(1, 0.95, 0.8, 0.22)
		for c in soils:
			var n := iso(Vector2(c.x, c.y))
			var e := iso(Vector2(c.x + 1, c.y))
			var s := iso(Vector2(c.x + 1, c.y + 1))
			var w := iso(Vector2(c.x, c.y + 1))
			if GameState.farm_tile_kind(c + Vector2i(0, -1)) != "soil":
				_c.draw_line(n, e, shade, 5.0)
			if GameState.farm_tile_kind(c + Vector2i(-1, 0)) != "soil":
				_c.draw_line(w, n, shade, 5.0)
			if GameState.farm_tile_kind(c + Vector2i(1, 0)) != "soil":
				_c.draw_line(e, s, lip, 3.0)
			if GameState.farm_tile_kind(c + Vector2i(0, 1)) != "soil":
				_c.draw_line(s, w, lip, 3.0)

	## Soft drifting clouds over locked areas.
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
		var span := Vector2(GameState.farm_item_size(id))
		var scale := 1.0
		if _pops.has(id):
			var t: float = _pops[id] / 0.5
			scale = 0.5 + 0.5 * minf(1.0, t * 2.0) + sin(t * PI) * 0.15
		if _bounce.has(id):
			centre.x += sin(float(_bounce[id]) * 40.0) * 10.0 * (1.0 - float(_bounce[id]) * 2.0)
		var width := (span.x + span.y) / 2.0 * cell   # the diamond's width on screen
		# a building turns see-through over the soil behind it while a tool is in hand, and
		# over a ripe crop at any time, so hidden crops can be seen and tapped
		if alpha >= 1.0 and _hides_soil(id, centre, width, screen == null or screen.tool == ""):
			alpha = SEE_THROUGH
		_draw_building(id.trim_prefix("bld:"), centre, width, alpha, scale)

	const SEE_THROUGH := 0.55

	## True when the building's picture stands over soil behind it (higher on the screen);
	## with `ripe_only`, over a ripe crop.
	func _hides_soil(id: String, centre: Vector2, width: float, ripe_only := false) -> bool:
		var r := GameState.farm_item_rect(id)
		var side := width / ART_DIAMOND
		var picture := Rect2(centre.x - side * 0.42, centre.y - side * ART_CENTRE, side * 0.84, side * ART_CENTRE - cell_h() * 0.3)
		for y in range(r.position.y - 4, r.end.y):
			for x in range(r.position.x - 4, r.end.x):
				var c := Vector2i(x, y)
				if r.has_point(c) or x + y >= r.position.x + r.position.y + 1:
					continue
				if str(GameState.farm_tiles.get(c, {}).get("t", "")) != "soil":
					continue
				if ripe_only and GameState.tile_state(c) != "ripe":
					continue
				if picture.has_point(iso(Vector2(c) + Vector2(0.5, 0.5))):
					return true
		return false

	## Draws a 256 px farm picture with its ground diamond on `centre`, the diamond
	## `width` wide, swaying by `angle` and scaled by `scale_by` from its foot.
	func _sprite(tex: Texture2D, centre: Vector2, width: float, angle := 0.0, scale_by := 1.0, tint := Color.WHITE) -> void:
		var side := width / ART_DIAMOND
		var foot := centre + Vector2(0, side * (1.0 - ART_CENTRE))
		draw_set_transform(foot - pan, angle, Vector2.ONE * scale_by)
		draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side), Vector2(side, side)), false, tint)
		draw_set_transform(-pan, 0.0, Vector2.ONE)

	## Like _sprite, but cut along the two front edges of the picture's ground diamond, so
	## its earth sides are left out and the building's base sits flush in the ground,
	## exactly on its cells.
	func _sprite_flush(tex: Texture2D, centre: Vector2, width: float, angle := 0.0, scale_by := 1.0, tint := Color.WHITE) -> void:
		var side := width / ART_DIAMOND
		var foot := centre + Vector2(0, side * (1.0 - ART_CENTRE))
		var half := ART_DIAMOND / 2.0
		var cy := ART_CENTRE
		var hh := half * ISO
		var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, cy), Vector2(0.5 + half, cy),
				Vector2(0.5, cy + hh), Vector2(0.5 - half, cy), Vector2(0, cy)])
		var pts := PackedVector2Array()
		for u in uv:
			pts.append(Vector2((u.x - 0.5) * side, (u.y - 1.0) * side))
		draw_set_transform(foot - pan, angle, Vector2.ONE * scale_by)
		draw_polygon(pts, PackedColorArray([tint]), uv, tex)
		# a soft line along the front edges: the base meets the grass
		draw_polyline(PackedVector2Array([pts[3], pts[4], pts[5]]), Color(0.15, 0.1, 0.04, 0.25 * tint.a), 3.0)
		draw_set_transform(-pan, 0.0, Vector2.ONE)

	## What grows on a soil tile: seeds flat in the soil at first, then the plants of its
	## crop, young and then ripe. Only the plants sway.
	func _draw_crop(c: Vector2i) -> void:
		var crop := GameState.tile_crop(c)
		var art: Dictionary = GameState.crop_data(crop).get("art", {})
		var state := GameState.tile_state(c)
		var p := GameState.tile_progress(c)
		var centre := iso(Vector2(c) + Vector2(0.5, 0.5))
		var scale := 1.0
		if _pops.has(c):
			var t: float = _pops[c] / 0.5
			scale = 0.6 + 0.4 * minf(1.0, t * 2.0) + sin(t * PI) * 0.12
		var key := "ripe" if state == "ripe" else ("seeds" if p < 0.25 else "sprout")
		var path := str(art.get(key, ""))
		if path == "":
			return
		if key == "seeds":
			var tex := FarmLandScript.art_texture(path)
			if tex:
				draw_texture_rect_region(tex, _tile_dest(c.x, c.y, 0.98), Rect2(0, TILE_TOP, 256, TILE_FACE))
			return
		var plants := FarmLandScript.art_texture(path + "_plants")
		if plants == null:
			plants = FarmLandScript.art_texture(path)
		if plants == null:
			return
		var sway := sin(_time * (2.6 if state == "ripe" else 2.2) + c.x * 0.9 + c.y * 1.3) * 0.03
		var grow := 0.7 + 0.3 * clampf((p - 0.25) / 0.75, 0.0, 1.0) if state != "ripe" else 1.0
		_sprite(plants, centre, cell * 1.08, sway, scale * grow)
		if state == "ripe" and int(_time * 1.5 + c.x * 3 + c.y * 5) % 9 == 0:   # a glint now and then
			draw_circle(centre + Vector2(0, -cell_h() * 0.9), cell * 0.05, Color(1, 1, 0.85, 0.9))

	## Where animals stroll inside their house's fenced yard, as parts of the picture:
	## [left, right, back, front] of where their feet may go, and their size. They stay
	## behind the front fence, so none stands outside it.
	const YARDS := {"chicken": [0.56, 0.72, 0.595, 0.65, 0.075, 2], "cow": [0.60, 0.66, 0.615, 0.625, 0.14, 1]}

	## Chickens or cows strolling inside their coop's or barn's yard.
	func _draw_animals(b: String, centre: Vector2, width: float, alpha: float) -> void:
		var animal := str(GameState.farm_building_data(b).get("animal", ""))
		if animal == "" or not YARDS.has(animal):
			return
		var yard: Array = YARDS[animal]
		var kind := "hen" if animal == "chicken" else "cow"
		var pic := width / ART_DIAMOND                       # the house picture's side
		var corner := centre - Vector2(pic / 2.0, pic * ART_CENTRE)
		var side: float = pic * float(yard[4])
		var seed := float(absi(b.hash()) % 100)
		var count: int = int(yard[5])
		var lane := (float(yard[1]) - float(yard[0])) / count   # each animal keeps to its own part of the yard
		for k in count:
			var pose := _animal_pose(kind, seed + k * 37.0)
			var u := float(yard[0]) + lane * (k + 0.5 + 0.32 * float(pose[1]))   # never at the edge of its part
			var v := lerpf(float(yard[3]), float(yard[2]), float(k) / maxf(1.0, count - 1))   # the left one nearer the front
			var foot := corner + Vector2(u, v) * pic
			var tex := FarmLandScript.art_texture("farm/animals/" + str(pose[0]))
			if tex == null:
				continue
			var lift := _feet_gap(tex) * side   # the picture's empty space under its feet
			draw_set_transform(foot - pan, 0.0, Vector2(1.0, 0.35))   # one soft shadow right under its feet
			draw_circle(Vector2(0, -side * 0.06), side * 0.32, Color(0.12, 0.08, 0.03, 0.22 * alpha))
			draw_set_transform(foot - pan, 0.0, Vector2(float(pose[2]), 1.0))
			draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side + lift), Vector2(side, side)), false, Color(1, 1, 1, alpha))
			draw_set_transform(-pan, 0.0, Vector2.ONE)

	## What an animal is doing now: [picture, where it is along its part of the yard
	## (-1 to 1), facing (1 right, -1 left)]. It walks across, stops to peck or graze,
	## walks back, and now and then sits (hens) or lies down (cows) for a while.
	func _animal_pose(kind: String, seed: float) -> Array:
		const CYCLE := 14.0
		var t := _time + seed * 3.1
		var n := floori(t / CYCLE)
		var s := fposmod(t, CYCLE)
		var rests := (n * 7 + int(seed)) % 3 == 0          # every third round has a rest
		var walk: String = ["%s_walk_1" % kind, "%s_walk_2" % kind, "%s_walk_3" % kind, "%s_walk_4" % kind][int(t * 5.0) % 4]
		var nibble := ("%s_peck" % kind if kind == "hen" else "%s_eat" % kind)
		var still := "%s_stand" % kind if int(t * (1.2 if kind == "hen" else 0.5)) % 2 == 0 else nibble
		if s < 4.0:          # across to the right
			return [walk, lerpf(-1.0, 1.0, smoothstep(0.0, 4.0, s)), 1.0]
		if s < 7.0:          # stops for a bite
			return [still, 1.0, 1.0]
		if s < 11.0:         # back to the left
			return [walk, lerpf(1.0, -1.0, smoothstep(7.0, 11.0, s)), -1.0]
		return ["%s_%s" % [kind, "sit" if kind == "hen" else "lie"] if rests else still, -1.0, -1.0]

	var _gaps: Dictionary = {}   # texture -> how much of it lies empty under the lowest pixels

	## How much of a picture, from 0 to 1, is empty below its lowest visible row, so an
	## animal's feet can be put right on the ground.
	func _feet_gap(tex: Texture2D) -> float:
		if _gaps.has(tex):
			return _gaps[tex]
		var gap := 0.04
		var img := tex.get_image()
		if img:
			if img.is_compressed():
				img.decompress()
			var h := img.get_height()
			for y in range(h - 1, 0, -1):
				var solid := 0
				for x in range(0, img.get_width(), 2):
					if img.get_pixel(x, y).a > 0.5:
						solid += 1
				if solid >= 2:
					gap = float(h - 1 - y) / h
					break
		_gaps[tex] = gap
		return gap

	## A farm building: the barn, the order board, an animal house, or one that makes
	## goods, with what it is making and a bubble when it is done.
	func _draw_building(id: String, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var white := Color(1, 1, 1, alpha)
		var data := GameState.farm_building_data(id)
		var tex := FarmLandScript.art_texture(str(data.get("art", "")))
		var state := GameState.farm_job_state(id)
		var wobble := sin(_time * 9.0) * 0.012 if state == "working" and not GameState.farm_is_animal_house(id) else 0.0
		if tex:
			_sprite_flush(tex, centre, width, wobble, scale, white)
		if state != "idle":
			_draw_animals(id, centre, width, alpha)
		if state == "working":
			var r := GameState.farm_job_recipe(id)
			var p := GameState.farm_job_progress(id)
			var bar := Rect2(centre + Vector2(-width * 0.26, width * ISO * 0.3), Vector2(width * 0.52, 16))
			draw_style_box(UiKit.box(Color(0.18, 0.11, 0.05, 0.75 * alpha), 8), bar.grow(3))
			draw_style_box(UiKit.box(Color(0.45, 0.8, 0.95, alpha), 6), Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * p), bar.size.y)))
			var icon := GameState.farm_good_texture(str(r.get("out", "")))
			if icon:
				draw_texture_rect(icon, Rect2(bar.position + Vector2(-50, -20), Vector2(52, 52)), false, white)
			if not GameState.farm_is_animal_house(id):
				for k in 3:   # a puff of smoke
					var t := fmod(_time * 0.6 + k / 3.0, 1.0)
					draw_circle(centre + Vector2(width * 0.12 + t * 20.0, -width * 0.75 - t * 70.0), 10.0 + t * 16.0, Color(1, 1, 1, 0.35 * (1.0 - t) * alpha))
		elif state == "ready" or (state == "idle" and GameState.farm_is_animal_house(id)):
			# done: what it made bobs in a bubble; a hungry animal house shows its feed
			var icon: Texture2D
			if state == "ready":
				icon = GameState.farm_good_texture(str(GameState.farm_job_recipe(id).get("out", "")))
			else:
				var feed := str(data.get("feed", ""))
				icon = GameState.farm_good_texture(feed) if feed != "" else null
			var bob := sin(_time * 4.0) * 8.0
			var s2 := cell * 0.5
			var at := centre + Vector2(width * 0.1, -width * 0.7 + bob)
			draw_circle(at + Vector2(0, 5), s2 * 0.64, Color(0, 0, 0, 0.2 * alpha))
			draw_circle(at, s2 * 0.64, Color(1, 1, 1, 0.95 * alpha))
			draw_arc(at, s2 * 0.64, 0, TAU, 28, Color(0.98, 0.76, 0.25, alpha) if state == "ready" else Color(0.6, 0.6, 0.6, alpha), 5.0)
			if icon:
				draw_texture_rect(icon, Rect2(at - Vector2(s2, s2) / 2.0, Vector2(s2, s2)), false, white)
			elif state == "idle":
				FarmLandScript.draw_cash(self, at - Vector2(s2 * 0.38, s2 * 0.25), s2 * 0.5, white)
		elif GameState.farm_building_type(id) == "orders" and _orders_ready():
			var at := centre + Vector2(width * 0.1, -width * 0.7 + sin(_time * 4.0) * 8.0)
			draw_circle(at, cell * 0.24, Color("e8574f"))
			draw_string(UiKit.FONT_BOLD, at + Vector2(-8, 13), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color.WHITE)

	## True when an order can be delivered with what the barn holds.
	func _orders_ready() -> bool:
		for i in GameState.farm_orders.size():
			if GameState.farm_order_ready(i) and GameState.barn_has(GameState.farm_orders[i]["want"]):
				return true
		return false


## The farm's ground (tiles, soil, paths, fences, decorations, scenery, fog), drawn once
## for a window a little bigger than the screen and slid with the map, so scrolling costs
## nothing until it runs out.
class GroundLayer extends Control:
	var view
	var window := Rect2()

	func _draw() -> void:
		if view:
			view.paint_ground(self)
