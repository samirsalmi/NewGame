extends PanelContainer
## One customer seat at the counter. A placeholder card (colour and speech
## bubble) until customer characters are drawn. Takes the item it asked for.

signal order_tapped(id: String)

var seat := 0
var _order := ""
var _style: StyleBoxFlat
var _icon: TextureRect
var _name: Label
var _pay: Label
var _waiting: Label
var _send_away: Button
var _bubble: VBoxContainer


func _init() -> void:
	custom_minimum_size = Vector2(190, 290)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style = StyleBoxFlat.new()
	_style.set_corner_radius_all(24)
	_style.content_margin_left = 10
	_style.content_margin_right = 10
	_style.content_margin_top = 10
	_style.content_margin_bottom = 10
	add_theme_stylebox_override("panel", _style)

	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	_send_away = Button.new()
	_send_away.text = "X"
	_send_away.tooltip_text = "Send this customer away"
	_send_away.size_flags_horizontal = Control.SIZE_SHRINK_END
	_send_away.custom_minimum_size = Vector2(56, 56)
	_send_away.add_theme_font_size_override("font_size", 26)
	_send_away.pressed.connect(func(): GameState.dismiss(seat))
	stack.add_child(_send_away)

	_bubble = VBoxContainer.new()
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_bubble)

	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(110, 110)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(_icon)

	_name = _make_label(24)
	_bubble.add_child(_name)
	_pay = _make_label(26)
	_pay.add_theme_color_override("font_color", Color(0.55, 0.38, 0.0))
	_bubble.add_child(_pay)

	_waiting = _make_label(26)
	_waiting.text = "Next customer\ncoming..."
	_waiting.add_theme_color_override("font_color", Color(0.4, 0.35, 0.3))
	stack.add_child(_waiting)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.2, 0.15, 0.1))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func refresh() -> void:
	_order = GameState.order_of(seat)
	var has_order := _order != ""
	_bubble.visible = has_order
	_send_away.visible = has_order
	_waiting.visible = not has_order
	if has_order:
		var look := int(GameState.seats[seat].get("look", 0))
		_style.bg_color = Color.from_hsv(float(look % 360) / 360.0, 0.25, 0.97)
		_icon.texture = GameData.texture(_order)
		_name.text = GameData.display_name(_order)
		_pay.text = "%d coins" % GameData.order_price(_order)
	else:
		_style.bg_color = Color(1, 1, 1, 0.25)


func celebrate() -> void:
	pivot_offset = size / 2.0
	scale = Vector2(1.08, 1.08)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.25)


func _gui_input(event: InputEvent) -> void:
	if _order != "" and event is InputEventMouseButton and not event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		order_tapped.emit(_order)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return _order != "" and data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.serve(seat, int(data["index"]))
