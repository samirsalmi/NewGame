extends PanelContainer
## One customer's order at the counter: the item they want on a plate, and
## what they pay. Takes the item it asked for. (Customer characters come later
## with real art.)

signal order_tapped(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")

var seat := 0
var _order := ""
var _plate: Control
var _icon: TextureRect
var _pay: Label
var _price: PanelContainer
var _waiting: Label
var _send_away: Button
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(180, 300)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiKit.art_box("card", 10, 10))

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	# The plate with the wanted item, and the send-away button in its corner
	_plate = Control.new()
	_plate.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_plate)
	var dish := UiKit.picture(UiKit.texture("plate"), 0)
	dish.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dish.offset_top = 14
	_plate.add_child(dish)
	_icon = UiKit.picture(null, 0)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 30
	_icon.offset_right = -30
	_icon.offset_top = 22
	_icon.offset_bottom = -10
	_plate.add_child(_icon)

	_send_away = Button.new()
	_send_away.tooltip_text = "Send this customer away"
	UiKit.style_button(_send_away, "coral", 0, 0)
	_send_away.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_send_away.offset_left = -50
	_send_away.offset_right = 4
	_send_away.offset_top = -4
	_send_away.offset_bottom = 50
	_send_away.pressed.connect(func(): GameState.dismiss(seat))
	var cross := GlyphScript.new("close", 30.0)
	cross.position = Vector2(12, 8)
	_send_away.add_child(cross)
	_plate.add_child(_send_away)

	# Price tag
	_price = PanelContainer.new()
	_price.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag := UiKit.art_box("pill", 14, 2)
	tag.content_margin_left = 6
	tag.content_margin_bottom = 7
	_price.add_theme_stylebox_override("panel", tag)
	stack.add_child(_price)
	var price_row := HBoxContainer.new()
	price_row.add_theme_constant_override("separation", 6)
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price.add_child(price_row)
	price_row.add_child(GlyphScript.new("coin", 40.0))
	_pay = UiKit.label("", 30, Color.WHITE, true)
	price_row.add_child(_pay)

	_waiting = UiKit.label("Next guest\nsoon...", 26, UiKit.PLUM_SOFT)
	_waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_waiting.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_waiting)


func refresh() -> void:
	_order = GameState.order_of(seat)
	var has_order := _order != ""
	_plate.visible = has_order
	_price.visible = has_order
	_waiting.visible = not has_order
	modulate.a = 1.0 if has_order else 0.6
	if has_order:
		_icon.texture = GameData.texture(_order)
		_icon.tooltip_text = GameData.display_name(_order)
		_pay.text = str(GameData.order_price(_order))


func _process(delta: float) -> void:
	# The wanted item bobs gently on its plate.
	_time += delta
	if _plate.visible:
		_icon.pivot_offset = _icon.size / 2.0
		_icon.position.y = 22.0 + sin(_time * 2.6 + seat) * 4.0
		_icon.scale = Vector2.ONE * (1.0 + 0.03 * sin(_time * 2.6 + seat))


func celebrate() -> void:
	pivot_offset = size / 2.0
	scale = Vector2(1.12, 1.12)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(0.96, 0.96), 0.12)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)


func _gui_input(event: InputEvent) -> void:
	if _order != "" and event is InputEventMouseButton and not event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		order_tapped.emit(_order)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return _order != "" and data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.serve(seat, int(data["index"]))
