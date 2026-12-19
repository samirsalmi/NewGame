extends PanelContainer
## A cooking station in the dock under the board, shown as one board you drop
## ingredients straight onto. What is on it lies on the picture; tap it to open
## a dialog with each ingredient (tap one there to take it back) and the recipes.
## A red badge counts the unlocked recipes you could make right now.

signal opened(station_id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const TAP_DISTANCE := 24.0
const BROWN := Color("4a2c1a")
## Generated dock art for a station, when there is some, and where on that
## picture (as a fraction of it) the middle of its empty surface is.
const BOARD_ART := {"cutting_board": "station_board"}
const SURFACE := {"cutting_board": Vector2(0.4, 0.34)}

var station_id := ""
var _picture: TextureRect
var _on_board: Control       # the ingredients lying on the board picture
var _badge: Control          # how many unlocked recipes you could make now
var _press_position := Vector2.ZERO
var _hovering := false


func setup(id: String) -> void:
	station_id = id
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiKit.art_box("panel", 14, 10))

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	_picture = TextureRect.new()
	_picture.texture = Juice.texture(BOARD_ART[id]) if BOARD_ART.has(id) else GameData.texture(id)
	_picture.custom_minimum_size = Vector2(200, 190)
	_picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.resized.connect(_show_on_board)
	stack.add_child(_picture)
	_on_board = Control.new()
	_on_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_on_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.add_child(_on_board)
	var title := UiKit.label(str(GameData.stations[id]["name"]), 28, BROWN)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(title)
	var hint := UiKit.label("Drop ingredients here", 20, UiKit.PLUM_SOFT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(hint)

	# The badge rides on the tile's top-right corner, outside the layout.
	var corner := Control.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.size_flags_horizontal = Control.SIZE_SHRINK_END
	corner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	add_child(corner)
	_badge = Juice.Badge.new(50.0)
	corner.add_child(_badge)
	_badge.place(Vector2(-30, -22))
	refresh()


func refresh() -> void:
	var counts := GameState.holdings()
	var makeable := 0
	for dish in GameData.recipes_for_station(station_id):
		if not GameState.recipe_unlocked(dish):
			continue
		var all := true
		for ingredient in dish["ingredients"]:
			if counts.get(ingredient, 0) <= 0:
				all = false
		if all:
			makeable += 1
	if _badge:
		_badge.set_text(str(makeable) if makeable > 0 else "")
	_show_on_board()


## Lays what is on the station across the middle of the board picture.
func _show_on_board() -> void:
	if _on_board == null:
		return
	for child in _on_board.get_children():
		child.queue_free()
	var items: Array = held()
	if items.is_empty() or _picture.texture == null:
		return
	# Where the picture is drawn inside its box, and its surface's middle
	var tex_size := _picture.texture.get_size()
	var fit := minf(_picture.size.x / tex_size.x, _picture.size.y / tex_size.y)
	var drawn := tex_size * fit
	var origin := (_picture.size - drawn) / 2.0
	var spot: Vector2 = SURFACE.get(station_id, Vector2(0.5, 0.5))
	var middle := origin + drawn * spot
	var side := clampf(drawn.y * 0.42, 48.0, 76.0)
	var gap := 2.0
	var width := items.size() * side + maxf(0, items.size() - 1) * gap
	for k in items.size():
		var icon := UiKit.picture(GameData.texture(items[k]), side)
		icon.material = Juice.shine_material()
		icon.size = Vector2(side, side)
		icon.position = middle + Vector2(-width / 2.0 + k * (side + gap), -side / 2.0)
		_on_board.add_child(icon)


## The ingredients on the station now, in chain order.
func held() -> Array:
	var filled: Dictionary = GameState.station_slots.get(station_id, {})
	var result: Array = []
	for chain in GameData.station_chains(station_id):
		if filled.has(chain):
			result.append(filled[chain])
	return result


func _process(_delta: float) -> void:
	# Glow while an item is dragged over the board
	var over := get_viewport().gui_is_dragging() and get_global_rect().has_point(get_global_mouse_position())
	if over != _hovering:
		_hovering = over
		modulate = Color(1.12, 1.1, 0.95) if over else Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_DISTANCE:
			_picture.pivot_offset = _picture.size / 2.0
			_picture.scale = Vector2(0.92, 0.92)
			_picture.create_tween().tween_property(_picture, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
			opened.emit(station_id)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.station_drop(station_id, int(data["index"]))
