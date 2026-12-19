extends Panel
## One board cell. Shows its item, starts drags, takes drops, and reports taps.

signal tapped(index: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const TAP_DISTANCE := 24.0

var index := 0
var _item_id := ""
var _icon: TextureRect
var _label: Label
var _tick: Control
var _lock: Control
var _press_position := Vector2.ZERO
var _style_light: StyleBoxFlat
var _style_dark: StyleBoxFlat
var _style_locked: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Two cream tones in a checker pattern, like tiles on a market counter.
	_style_light = _box(UiKit.CREAM)
	_style_dark = _box(UiKit.PEACH)
	_style_locked = _box(Color(UiKit.TEAL_DEEP, 0.55))

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 8
	_icon.offset_top = 6
	_icon.offset_right = -8
	_icon.offset_bottom = -10
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", UiKit.PLUM)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	# Green tick: a customer wants this item.
	_tick = GlyphScript.new("check", 38.0)
	_tick.position = Vector2(2, 2)
	add_child(_tick)

	_lock = GlyphScript.new("lock", 56.0, Color(1, 1, 1, 0.55))
	add_child(_lock)


func _ready() -> void:
	resized.connect(func():
		_icon.pivot_offset = _icon.size / 2.0
		_lock.position = (size - _lock.size) / 2.0)


static func _box(color: Color) -> StyleBoxFlat:
	var box := UiKit.box(color, 22)
	box.border_width_bottom = 5
	box.border_color = color.darkened(0.12)
	return box


func _draw() -> void:
	# A soft shadow under the item, so it sits on the tile.
	if _item_id != "" and _icon.visible:
		var centre := Vector2(size.x / 2.0, size.y * 0.82)
		var points := PackedVector2Array()
		for k in 24:
			var a := TAU * k / 24.0
			points.append(centre + Vector2(cos(a) * size.x * 0.3, sin(a) * size.y * 0.07))
		draw_colored_polygon(points, Color(UiKit.PLUM, 0.13))


func refresh(wanted: Dictionary) -> void:
	var open := GameState.is_open(index)
	_item_id = GameState.board[index] if open else ""
	var dark := (index % GameState.columns() + index / GameState.columns()) % 2 == 1
	add_theme_stylebox_override("panel", (_style_dark if dark else _style_light) if open else _style_locked)
	_lock.visible = not open
	_lock.position = (size - _lock.size) / 2.0
	_icon.visible = _item_id != ""
	_icon.modulate = Color.WHITE
	_label.visible = false
	_tick.visible = _item_id != "" and wanted.has(_item_id)
	if _item_id != "":
		_icon.texture = GameData.texture(_item_id)
		if not GameData.has_art(_item_id):
			_label.text = GameData.display_name(_item_id)
			_label.visible = true
	queue_redraw()


func pop() -> void:
	_icon.pivot_offset = _icon.size / 2.0
	_icon.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(_icon, "scale", Vector2.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func squash() -> void:
	_icon.pivot_offset = _icon.size / 2.0
	_icon.scale = Vector2(1.35, 0.75)
	var tween := create_tween()
	tween.tween_property(_icon, "scale", Vector2(0.9, 1.15), 0.08)
	tween.tween_property(_icon, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
	_sparkle()


func _sparkle() -> void:
	# A flash, an expanding ring and a burst of coloured stars.
	var flash := Panel.new()
	flash.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.9)))
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	move_child(flash, 0)
	var fade := create_tween()
	fade.tween_property(flash, "modulate:a", 0.0, 0.3)
	fade.tween_callback(flash.queue_free)

	var ring := GlyphScript.new("ring", size.x, UiKit.SUN)
	ring.position = Vector2.ZERO
	ring.scale = Vector2(0.4, 0.4)
	ring.z_index = 5
	add_child(ring)
	var grow := create_tween().set_parallel()
	grow.tween_property(ring, "scale", Vector2(1.5, 1.5), 0.4).set_ease(Tween.EASE_OUT)
	grow.tween_property(ring, "modulate:a", 0.0, 0.4)
	grow.chain().tween_callback(ring.queue_free)

	for k in 8:
		var colour: Color = UiKit.FESTIVE[k % UiKit.FESTIVE.size()]
		var star := GlyphScript.new("sparkle", randf_range(22.0, 34.0), colour)
		star.position = size / 2.0 - star.size / 2.0
		star.z_index = 5
		add_child(star)
		var direction := Vector2.RIGHT.rotated(TAU * k / 8.0 + randf() * 0.4)
		var tween := create_tween().set_parallel()
		tween.tween_property(star, "position", star.position + direction * size.x * randf_range(0.55, 0.8), 0.45) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(star, "rotation", randf_range(-3.0, 3.0), 0.45)
		tween.tween_property(star, "modulate:a", 0.0, 0.45).set_delay(0.15)
		tween.chain().tween_callback(star.queue_free)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_DISTANCE:
			tapped.emit(index)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not GameState.is_open(index) or _item_id == "":
		return null
	var preview := Control.new()
	var picture := TextureRect.new()
	picture.texture = _icon.texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size = size * 1.15
	picture.position = -picture.size / 2.0
	preview.add_child(picture)
	set_drag_preview(preview)
	_icon.modulate = Color(1, 1, 1, 0.3)
	return {"type": "board_item", "index": index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "board_item" \
			and data["index"] != index and GameState.is_open(index)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.move_item(int(data["index"]), index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_icon.modulate = Color.WHITE
