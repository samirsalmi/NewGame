extends PanelContainer
## A shop under the board. Tap to buy a random item; long press for its info.

signal info_requested(shop_id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const LONG_PRESS := 0.5

var shop_id := ""
var _price: Label
var _price_pill: PanelContainer
var _pill_style: StyleBoxFlat
var _coin: Control
var _picture: TextureRect
var _pressed_at := -1.0
var _time := 0.0


func setup(id: String) -> void:
	shop_id = id
	custom_minimum_size = Vector2(300, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiKit.margins(UiKit.box(UiKit.CREAM, 30, 12, 0, 5, UiKit.TANGERINE), 12, 10)
	add_theme_stylebox_override("panel", style)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	_picture = TextureRect.new()
	_picture.texture = GameData.texture(id)
	_picture.custom_minimum_size = Vector2(190, 180)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_picture)
	var title := UiKit.label(str(GameData.shops[id]["name"]), 30)
	title.add_theme_font_override("font", UiKit.FONT_BOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(title)

	_price_pill = PanelContainer.new()
	_price_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_price_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill_style = UiKit.margins(UiKit.box(UiKit.LIME, 20, 0, 5), 14, 2)
	_price_pill.add_theme_stylebox_override("panel", _pill_style)
	stack.add_child(_price_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price_pill.add_child(row)
	_coin = GlyphScript.new("coin", 30.0)
	row.add_child(_coin)
	_price = UiKit.label("", 26, Color.WHITE, true)
	row.add_child(_price)
	refresh()


func refresh() -> void:
	var free := GameState.free_tap_ready()
	_coin.visible = not free
	if free:
		_price.text = "Free tap!"
		_pill_style.bg_color = UiKit.LIME
		_pill_style.border_color = UiKit.LIME.darkened(0.25)
	else:
		_price.text = "%d  +1 energy" % GameData.shop_tap_price(shop_id)
		_pill_style.bg_color = UiKit.TANGERINE
		_pill_style.border_color = UiKit.TANGERINE.darkened(0.25)


func _process(delta: float) -> void:
	# The stall breathes while its free tap is waiting, to invite a tap.
	_time += delta
	_picture.pivot_offset = _picture.size / 2.0
	if GameState.free_tap_ready():
		_picture.scale = Vector2.ONE * (1.0 + 0.035 * sin(_time * 4.0))
	else:
		_picture.scale = Vector2.ONE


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
				scale = Vector2(0.92, 0.92)
				create_tween().tween_property(self, "scale", Vector2.ONE, 0.2) \
						.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				GameState.shop_tap(shop_id)
