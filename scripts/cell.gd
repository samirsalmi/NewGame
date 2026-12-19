extends Panel
## One board cell. Shows its item, starts drags, takes drops, and reports taps.

signal tapped(index: int)

const TAP_DISTANCE := 24.0

var index := 0
var _item_id := ""
var _icon: TextureRect
var _label: Label
var _tick: Panel
var _lock: Label
var _press_position := Vector2.ZERO
var _style_open: StyleBoxFlat
var _style_locked: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style_open = _box(Color(1, 1, 1, 0.55))
	_style_locked = _box(Color(0.35, 0.3, 0.28, 0.35))

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 8
	_icon.offset_top = 8
	_icon.offset_right = -8
	_icon.offset_bottom = -8
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_icon)

	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color(0.2, 0.15, 0.1))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	# Green dot: a customer wants this item.
	_tick = Panel.new()
	var dot := _box(Color(0.25, 0.7, 0.3))
	dot.set_corner_radius_all(14)
	_tick.add_theme_stylebox_override("panel", dot)
	_tick.size = Vector2(28, 28)
	_tick.position = Vector2(6, 6)
	_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tick)

	_lock = Label.new()
	_lock.text = "LOCKED"
	_lock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lock.add_theme_font_size_override("font_size", 20)
	_lock.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	_lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_lock)


func _ready() -> void:
	resized.connect(func(): _icon.pivot_offset = _icon.size / 2.0)


static func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(18)
	return box


func refresh(wanted: Dictionary) -> void:
	var open := GameState.is_open(index)
	_item_id = GameState.board[index] if open else ""
	add_theme_stylebox_override("panel", _style_open if open else _style_locked)
	_lock.visible = not open
	_icon.visible = _item_id != ""
	_icon.modulate = Color.WHITE
	_label.visible = false
	_tick.visible = _item_id != "" and wanted.has(_item_id)
	if _item_id != "":
		_icon.texture = GameData.texture(_item_id)
		if not GameData.has_art(_item_id):
			_label.text = GameData.display_name(_item_id)
			_label.visible = true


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
	for k in 6:
		var star := ColorRect.new()
		star.color = Color(1, 0.92, 0.45)
		star.size = Vector2(12, 12)
		star.position = size / 2.0 - star.size / 2.0
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)
		var direction := Vector2.RIGHT.rotated(TAU * k / 6.0)
		var tween := create_tween().set_parallel()
		tween.tween_property(star, "position", star.position + direction * size.x * 0.55, 0.35)
		tween.tween_property(star, "modulate:a", 0.0, 0.35)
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
