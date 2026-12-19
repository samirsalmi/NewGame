extends PanelContainer
## A shop under the board. Tap to buy a random item; long press for its info.

signal info_requested(shop_id: String)

const LONG_PRESS := 0.5

var shop_id := ""
var _price: Label
var _pressed_at := -1.0


func setup(id: String) -> void:
	shop_id = id
	custom_minimum_size = Vector2(300, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1, 0.98, 0.9, 0.85)
	style.set_corner_radius_all(28)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 12
	style.content_margin_bottom = 12
	add_theme_stylebox_override("panel", style)

	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	var picture := TextureRect.new()
	picture.texture = GameData.texture(id)
	picture.custom_minimum_size = Vector2(190, 190)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(picture)
	var title := Label.new()
	title.text = str(GameData.shops[id]["name"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(0.2, 0.15, 0.1))
	stack.add_child(title)
	_price = Label.new()
	_price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_price.add_theme_font_size_override("font_size", 24)
	_price.add_theme_color_override("font_color", Color(0.45, 0.35, 0.2))
	stack.add_child(_price)
	refresh()


func refresh() -> void:
	if GameState.free_tap_ready():
		_price.text = "FREE tap! (1 energy)"
	else:
		_price.text = "%d coins + 1 energy" % GameData.shop_tap_price(shop_id)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed_at = GameState.now()
		elif _pressed_at >= 0.0:
			var held := GameState.now() - _pressed_at
			_pressed_at = -1.0
			if held >= LONG_PRESS:
				info_requested.emit(shop_id)
			else:
				pivot_offset = size / 2.0
				scale = Vector2(0.94, 0.94)
				create_tween().tween_property(self, "scale", Vector2.ONE, 0.15)
				GameState.shop_tap(shop_id)
