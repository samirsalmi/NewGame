extends PanelContainer
## A shop under the board. Tap to buy a random item; long press for its info.
## A round badge with the first item of the shop's chain tells stalls that
## share a picture apart (an apple-style badge for fruit, an onion for vegetables).

signal info_requested(shop_id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")
## Generated art that replaces a shop's sheet picture, when there is some.
const STALL_ART := {"fruit_stall": "shop_stall", "vegetable_stall": "shop_stall"}
const LONG_PRESS := 0.5

var shop_id := ""
var _price: Label
var _price_pill: PanelContainer
var _coin: Control
var _energy: Control
var _energy_cost: Label
var _free_mark: Control      # a tap finger on the green pill: this tap costs nothing
var _free_style: StyleBox
var _paid_style: StyleBox
var _picture: TextureRect
var _pressed_at := -1.0
var _time := 0.0
var _badge: Control


func setup(id: String) -> void:
	shop_id = id
	custom_minimum_size = Vector2(236, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiKit.art_box("panel", 12, 10)
	add_theme_stylebox_override("panel", style)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	_picture = TextureRect.new()
	_picture.texture = Juice.texture(STALL_ART[id]) if STALL_ART.has(id) else GameData.texture(id)
	_picture.custom_minimum_size = Vector2(170, 210)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_picture)
	# A small blue lightning badge: this tile makes items
	var bolt := Juice.picture("badge_generator", Vector2(48, 48))
	bolt.position = Vector2(4, 0)
	_picture.add_child(bolt)
	var chain_badge := _chain_badge(id)
	_picture.add_child(chain_badge)
	_picture.resized.connect(func(): chain_badge.position = _picture.size - chain_badge.size + Vector2(6, 4))
	_badge = Juice.Badge.new(50.0)
	_picture.add_child(_badge)
	_picture.resized.connect(func(): _badge.place(Vector2(_picture.size.x - 30, -18)))

	_price_pill = PanelContainer.new()
	_price_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_price_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_free_style = _pill_style("green")
	_paid_style = _pill_style("blue")
	stack.add_child(_price_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price_pill.add_child(row)
	_coin = GlyphScript.new("coin", 30.0)
	row.add_child(_coin)
	_price = UiKit.label("", 26, Color.WHITE, true)
	_price.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.2, 0.35))
	_price.add_theme_constant_override("outline_size", 6)
	row.add_child(_price)
	_energy = GlyphScript.new("energy", 30.0)
	row.add_child(_energy)
	_energy_cost = UiKit.label("1", 26, Color.WHITE, true)
	_energy_cost.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.2, 0.35))
	_energy_cost.add_theme_constant_override("outline_size", 6)
	row.add_child(_energy_cost)
	_free_mark = GlyphScript.new("tap", 40.0)
	row.add_child(_free_mark)
	refresh()


func refresh() -> void:
	var free := GameState.free_tap_ready()
	_coin.visible = not free
	_price.visible = not free
	_energy.visible = not free
	_energy_cost.visible = not free
	_free_mark.visible = free
	_price_pill.add_theme_stylebox_override("panel", _free_style if free else _paid_style)
	_badge.set_text("!" if free else "")
	_price.text = str(GameData.shop_tap_price(shop_id))


## A white disc with a gold rim holding the first item of the shop's chain.
func _chain_badge(id: String) -> Control:
	var chains: Array = GameData.shops[id]["chains"]
	var disc := Panel.new()
	disc.size = Vector2(70, 70)
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("fff8ec")
	style.border_color = Color("e7a93a")
	style.set_border_width_all(4)
	style.set_corner_radius_all(35)
	style.shadow_color = Color(0.2, 0.1, 0.0, 0.3)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	disc.add_theme_stylebox_override("panel", style)
	if not chains.is_empty() and GameData.chain_items.has(chains[0]):
		var icon := TextureRect.new()
		icon.texture = GameData.texture(GameData.chain_items[chains[0]][0])
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.position = Vector2(9, 9)
		icon.size = Vector2(52, 52)
		disc.add_child(icon)
	return disc


## A swipe to another stall began on this one: don't take its release as a tap.
func cancel_press() -> void:
	_pressed_at = -1.0
	scale = Vector2.ONE


func _pill_style(colour: String) -> StyleBox:
	var b := UiKit.art_box("button_" + colour, 14, 2)
	b.content_margin_bottom = 2 + UiKit.BUTTON_LIP
	return b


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
