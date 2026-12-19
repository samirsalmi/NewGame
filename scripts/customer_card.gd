extends Control
## One customer at the counter: their portrait above a white order card with
## the item they want and what they pay. Takes the item it asked for.
## Portraits come from assets/customers/guest_<n>.png when that art exists;
## until then a plain stand-in shows.

signal order_tapped(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const PORTRAIT := 136.0
const TAP_DISTANCE := 24.0
const RINGS := {"teal": Color("3d9db3"), "lavender": Color("8a83d4"), "blue": Color("3f8bd0")}

static var _portraits: Array = []   # textures found in assets/customers/

var seat := 0
var _order := ""
var _card: PanelContainer
var _face: Control
var _face_texture: Texture2D
var _ring := Color("3d9db3")
var _icon: TextureRect
var _pay: Label
var _price: HBoxContainer
var _waiting: Label
var _send_away: Button
var _press_position := Vector2.ZERO
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(300, 344)
	mouse_filter = Control.MOUSE_FILTER_PASS   # lets the row scroll when dragged


func _ready() -> void:
	if _portraits.is_empty():
		for k in range(1, 41):
			var path := "res://assets/customers/guest_%d.png" % k
			if ResourceLoader.exists(path):
				_portraits.append(load(path))
	var colour: String = UiKit.CARD_COLOURS[seat % UiKit.CARD_COLOURS.size()]
	_ring = RINGS[colour]

	_card = PanelContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.offset_top = PORTRAIT * 0.42
	_card.offset_left = 4
	_card.offset_right = -4
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", UiKit.art_box("card_" + colour, 14, 10))
	add_child(_card)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(stack)
	var room := Control.new()   # space under the portrait
	room.custom_minimum_size = Vector2(0, PORTRAIT * 0.58)
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(room)
	_icon = UiKit.picture(null, 110)
	_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_icon)
	_price = HBoxContainer.new()
	_price.alignment = BoxContainer.ALIGNMENT_CENTER
	_price.add_theme_constant_override("separation", 8)
	_price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_price)
	_price.add_child(GlyphScript.new("coin", 40.0))
	_pay = UiKit.label("", 32, UiKit.PLUM)
	_pay.add_theme_font_override("font", UiKit.FONT_BOLD)
	_price.add_child(_pay)
	_waiting = UiKit.label("Next guest\nsoon...", 26, UiKit.PLUM_SOFT)
	_waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_waiting.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(_waiting)

	# Round portrait over the top edge of the card
	_face = Control.new()
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	_face.size = Vector2(PORTRAIT, PORTRAIT)
	_face.draw.connect(_draw_face)
	add_child(_face)

	_send_away = Button.new()
	_send_away.tooltip_text = "Send this customer away"
	UiKit.style_button(_send_away, "red", 0, 0)
	_send_away.size = Vector2(58, 58)
	_send_away.pressed.connect(func(): GameState.dismiss(seat))
	var cross := GlyphScript.new("close", 30.0)
	cross.position = Vector2(14, 10)
	_send_away.add_child(cross)
	add_child(_send_away)

	resized.connect(_place)
	_place()
	refresh()


func _place() -> void:
	_face.position = Vector2((size.x - PORTRAIT) / 2.0, 0)
	_send_away.position = Vector2(size.x - 70, PORTRAIT * 0.42 - 14)


func _draw_face() -> void:
	var c := Vector2(PORTRAIT, PORTRAIT) / 2.0
	var r := PORTRAIT / 2.0
	_face.draw_circle(c + Vector2(0, 4), r, Color(0.08, 0.2, 0.32, 0.25))
	_face.draw_circle(c, r, _ring)
	_face.draw_circle(c, r - 4, Color.WHITE)
	var inner := r - 9
	if _face_texture:
		_face.draw_texture_rect(_face_texture, Rect2(c - Vector2(inner, inner), Vector2(inner, inner) * 2.0), false)
	else:
		# Stand-in until portraits are drawn: a soft silhouette
		_face.draw_circle(c, inner, Color("dcebf3"))
		_face.draw_circle(c + Vector2(0, -inner * 0.18), inner * 0.36, Color("aac6d6"))
		var shoulders := PackedVector2Array()
		for k in 17:
			var a := PI + PI * k / 16.0
			shoulders.append(c + Vector2(cos(a) * inner * 0.62, inner * 0.78 + sin(a) * inner * 0.48))
		_face.draw_colored_polygon(shoulders, Color("aac6d6"))
	_face.draw_arc(c, inner, 0, TAU, 64, _ring.lightened(0.4), 3.0, true)


func refresh() -> void:
	if _card == null:
		return
	_order = GameState.order_of(seat)
	var has_order := _order != ""
	_icon.visible = has_order
	_price.visible = has_order
	_send_away.visible = has_order
	_face.visible = has_order
	_waiting.visible = not has_order
	_card.modulate.a = 1.0 if has_order else 0.6
	if has_order:
		var look := int(GameState.seats[seat].get("look", 0))
		_face_texture = _portraits[look % _portraits.size()] if not _portraits.is_empty() else null
		_face.queue_redraw()
		_icon.texture = GameData.texture(_order)
		_icon.tooltip_text = GameData.display_name(_order)
		_pay.text = str(GameData.order_price(_order))


func _process(delta: float) -> void:
	# The wanted item bobs gently.
	_time += delta
	if _icon and _icon.visible:
		_icon.pivot_offset = _icon.size / 2.0
		_icon.scale = Vector2.ONE * (1.0 + 0.04 * sin(_time * 2.6 + seat))


func celebrate() -> void:
	pivot_offset = size / 2.0
	scale = Vector2(1.1, 1.1)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.12)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif _order != "" and event.position.distance_to(_press_position) < TAP_DISTANCE:
			order_tapped.emit(_order)


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return _order != "" and data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.serve(seat, int(data["index"]))
