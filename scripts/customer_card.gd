extends PanelContainer
## One customer seat at the counter: a drawn portrait and a speech bubble with
## what they want and what they pay. Takes the item it asked for.

signal order_tapped(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const PortraitScript := preload("res://scripts/portrait.gd")
const GlyphScript := preload("res://scripts/glyph.gd")

var seat := 0
var _order := ""
var _style: StyleBoxFlat
var _portrait: Control
var _icon: TextureRect
var _pay: Label
var _waiting: Label
var _send_away: Button
var _bubble: PanelContainer
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(180, 330)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_style = UiKit.box(UiKit.CREAM, 30, 10, 0, 5, UiKit.TEAL)
	UiKit.margins(_style, 10, 10)
	add_theme_stylebox_override("panel", _style)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 6)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)

	# Portrait with the send-away button in its corner
	var top := Control.new()
	top.custom_minimum_size = Vector2(0, 150)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(top)
	_portrait = PortraitScript.new()
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.add_child(_portrait)

	_send_away = Button.new()
	_send_away.tooltip_text = "Send this customer away"
	UiKit.style_button(_send_away, UiKit.CORAL, 0, 26)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var b: StyleBoxFlat = _send_away.get_theme_stylebox(state)
		b.content_margin_left = 0
		b.content_margin_right = 0
	_send_away.custom_minimum_size = Vector2(52, 52)
	_send_away.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_send_away.offset_left = -52
	_send_away.offset_right = 0
	_send_away.offset_top = 0
	_send_away.offset_bottom = 52
	_send_away.pressed.connect(func(): GameState.dismiss(seat))
	var cross := GlyphScript.new("close", 34.0)
	cross.position = Vector2(9, 6)
	_send_away.add_child(cross)
	top.add_child(_send_away)

	# Speech bubble
	_bubble = PanelContainer.new()
	_bubble.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bubble_style := UiKit.box(Color.WHITE, 24, 0, 0, 3, Color(UiKit.PLUM, 0.15))
	UiKit.margins(bubble_style, 6, 4)
	_bubble.add_theme_stylebox_override("panel", bubble_style)
	stack.add_child(_bubble)
	var inside := VBoxContainer.new()
	inside.add_theme_constant_override("separation", 0)
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.add_child(inside)

	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(84, 84)
	_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(_icon)

	var price := HBoxContainer.new()
	price.alignment = BoxContainer.ALIGNMENT_CENTER
	price.add_theme_constant_override("separation", 6)
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inside.add_child(price)
	price.add_child(GlyphScript.new("coin", 30.0))
	_pay = UiKit.label("", 28, Color("a8570f"))
	_pay.add_theme_font_override("font", UiKit.FONT_BOLD)
	price.add_child(_pay)

	_waiting = UiKit.label("Next guest\nsoon...", 26, Color.WHITE, true)
	_waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_waiting.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_waiting)


func refresh() -> void:
	_order = GameState.order_of(seat)
	var has_order := _order != ""
	_bubble.visible = has_order
	_send_away.visible = has_order
	_portrait.visible = has_order
	_waiting.visible = not has_order
	if has_order:
		var look := int(GameState.seats[seat].get("look", 0))
		_portrait.set_look(look)
		var colour: Color = UiKit.FESTIVE[absi(hash(look)) % 7]
		_style.bg_color = UiKit.CREAM.lerp(colour, 0.28)
		_style.border_color = colour
		_icon.texture = GameData.texture(_order)
		_icon.tooltip_text = GameData.display_name(_order)
		_pay.text = str(GameData.order_price(_order))
	else:
		_style.bg_color = Color(1, 0.96, 0.9, 0.3)
		_style.border_color = Color(1, 1, 1, 0.4)


func _process(delta: float) -> void:
	# The wanted item bobs gently in its bubble.
	_time += delta
	if _bubble.visible:
		_icon.pivot_offset = _icon.size / 2.0
		_icon.scale = Vector2.ONE * (1.0 + 0.04 * sin(_time * 3.0 + seat))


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
