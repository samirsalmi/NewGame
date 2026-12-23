extends PanelContainer
## One stall under the board. Tap to buy a random item; the wooden "i" (or a
## long press) opens its menu. Its level sits on a small shield, its stock on a cream tag (how many
## items are left before it needs time to refill), and when it is sold out the
## price pill turns into a clock with the time until the next item comes back.
## A round badge with the first item of the main chain tells the Fruit and
## Vegetable stalls apart, since they share a picture.

signal info_requested(uid: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")
const Picto := preload("res://scripts/picto.gd")
const SHARED_ART := ["fruit_stall", "vegetable_stall"]
const LONG_PRESS := 0.5

var uid := -1
var kind := ""
var _price: Label
var _price_pill: PanelContainer
var _coin: Control
var _energy: Control
var _energy_cost: Label
var _clock: Control
var _free_mark: Control      # a tap finger on the green pill: this tap costs nothing
var _free_style: StyleBox
var _paid_style: StyleBox
var _wait_style: StyleBox
var _picture: TextureRect
var _stock: Label
var _level: Control
var _pressed_at := -1.0
var _time := 0.0
var _badge: Control


func setup(stall_uid: int) -> void:
	uid = stall_uid
	kind = GameState.stall(uid).get("kind", "fruit_stall")
	custom_minimum_size = Vector2(236, 288)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiKit.art_box("panel", 12, 10))
	var card_art := "res://assets/ui/workshop/station_card.png"
	var thin := StyleBoxFlat.new()   # the reference's light card: cream, a thin warm-brown edge
	thin.bg_color = Color("fffaf0")
	thin.set_corner_radius_all(18)
	thin.set_border_width_all(6)   # a honey-wood edge: there, but thinner than the old wooden card
	thin.border_color = Color("b47c43")
	thin.shadow_color = Color(0.3, 0.15, 0.0, 0.25)
	thin.shadow_size = 5
	thin.shadow_offset = Vector2(0, 3)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		thin.set_content_margin(side, 10)
	add_theme_stylebox_override("panel", thin)
	if false:
		# The same wooden card as the stations beside it (Mr.Salmi's restyle)
		var card := StyleBoxTexture.new()
		card.texture = load(card_art)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			card.set_texture_margin(side, 54)
			card.set_content_margin(side, 16)
		add_theme_stylebox_override("panel", card)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stack)
	_picture = TextureRect.new()
	_picture.texture = GameData.texture(kind)
	if kind == "vegetable_stall" and ResourceLoader.exists("res://assets/ui/ref/stall_vegetable_green.png"):
		_picture.texture = load("res://assets/ui/ref/stall_vegetable_green.png")   # the green awning from the reference
	_picture.custom_minimum_size = Vector2(200, 168)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_picture)
	var name_label := UiKit.label(str(GameData.shops.get(kind, {}).get("name", kind)), 29, Color("5a3214"))
	name_label.add_theme_font_override("font", UiKit.FONT_BOLD)
	name_label.add_theme_color_override("font_outline_color", Color("fff3d6"))
	name_label.add_theme_constant_override("outline_size", 6)
	name_label.add_theme_font_override("font", UiKit.FONT_BOLD)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(name_label)
	if false:   # the paper tag already says what it sells (Mr.Salmi, Dec 23)
		var chain_badge := _chain_badge()
		_picture.add_child(chain_badge)
		_picture.resized.connect(func(): chain_badge.position = _picture.size - chain_badge.size + Vector2(6, 4))
	_level = Picto.level_shield("1", 62.0)
	load("res://scripts/machine_tile.gd")._rosette(_level)
	_picture.add_child(_level)
	_level.position = Vector2(-6, -8)
	# How many items are left: a cream tag on the top-right corner
	var tag := PanelContainer.new()
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_style := UiKit.box(Color("fff4dc"), 16, 0, 3, Color("c98a4b"))
	UiKit.margins(tag_style, 8, 0)
	tag.add_theme_stylebox_override("panel", tag_style)
	_stock = UiKit.label("10", 24, Color("4a2c1a"))
	_stock.add_theme_font_override("font", UiKit.FONT_BOLD)
	tag.add_child(_stock)
	_picture.add_child(tag)
	_picture.resized.connect(func(): tag.position = Vector2(_picture.size.x - tag.get_combined_minimum_size().x + 4, -6))
	# A round wooden "i" at the picture's bottom-left opens the stall's menu
	# (restock, upgrade, what it sells), so it doesn't need a long press
	var menu := TextureButton.new()
	menu.name = "StallMenu"
	# No wooden "i" any more (Mr.Salmi, Dec 23): the paper tag itself opens the menu,
	# so this button is an unseen area laid over the tag
	menu.ignore_texture_size = true
	menu.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	menu.custom_minimum_size = Vector2(100, 70)
	menu.size = Vector2(100, 70)
	menu.mouse_filter = Control.MOUSE_FILTER_STOP
	menu.pressed.connect(func(): info_requested.emit(uid))
	menu.button_down.connect(func():
		menu.pivot_offset = menu.size / 2.0
		menu.scale = Vector2(0.88, 0.88))
	menu.button_up.connect(func(): menu.scale = Vector2.ONE)
	_picture.add_child(menu)
	_picture.resized.connect(func(): menu.position = Vector2(_picture.size.x - 96, 90 - 56))
	var tag_art := "res://assets/ui/ref/stall_tag.png"
	if ResourceLoader.exists(tag_art):
		# A paper tag hanging from the awning saying what the stall sells
		var paper := TextureRect.new()
		paper.texture = load(tag_art)
		paper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		paper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
		paper.size = Vector2(46, 92)
		paper.rotation = -1.3
		var word := UiKit.label(str({"fruit_stall": "Fruit", "vegetable_stall": "Produce", "butcher": "Meat", "dairy": "Dairy", "grocer": "Grocer", "fishmonger": "Fish", "cafe": "Café"}.get(kind, "Shop")), 17, Color("5a3214"))
		word.add_theme_font_override("font", UiKit.FONT_BOLD)
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		word.size = Vector2(66, 30)
		word.rotation = 1.3 - 0.18
		word.position = Vector2(28, 30)
		paper.add_child(word)
		if word.text != "":
			_picture.add_child(paper)
			_picture.resized.connect(func(): paper.position = Vector2(_picture.size.x - 92, 90))
	_badge = Juice.Badge.new(46.0)
	_picture.add_child(_badge)
	_picture.resized.connect(func(): _badge.place(Vector2(_picture.size.x / 2.0, -16)))

	_price_pill = PanelContainer.new()
	_price_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_price_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_free_style = _pill_style("green")
	_paid_style = _pill_style("blue")
	_wait_style = _pill_style("red")
	stack.add_child(_price_pill)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price_pill.add_child(row)
	_coin = GlyphScript.new("coin", 34.0)
	row.add_child(_coin)
	_price = _white_label("")
	row.add_child(_price)
	_energy = GlyphScript.new("energy", 34.0)
	row.add_child(_energy)
	_energy_cost = _white_label("1")
	row.add_child(_energy_cost)
	_clock = GlyphScript.new("clock", 32.0)
	row.add_child(_clock)
	_free_mark = GlyphScript.new("tap", 40.0)
	row.add_child(_free_mark)
	refresh()


func _white_label(text: String) -> Label:
	var label := UiKit.label(text, 29, Color.WHITE, true)
	label.add_theme_color_override("font_outline_color", Color(0, 0.1, 0.2, 0.35))
	label.add_theme_constant_override("outline_size", 6)
	return label


func refresh() -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	var sold_out := int(s["stock"]) <= 0 and not GameState.guide_drops.has(kind)
	var free := GameState.free_tap_ready() and not sold_out
	var tap_price := GameData.shop_tap_price(kind, int(s["level"]))
	var paid := tap_price > 0
	_coin.visible = not free and not sold_out and paid
	_energy.visible = not free and not sold_out
	_energy_cost.visible = not free and not sold_out
	_clock.visible = sold_out
	_free_mark.visible = free
	_price.visible = not free and (sold_out or paid)
	_price_pill.add_theme_stylebox_override("panel", _wait_style if sold_out else (_free_style if free else _paid_style))
	_price.text = GameState.time_text(GameState.stall_wait(s)) if sold_out else str(tap_price)
	_badge.set_text("!" if free else "")
	_stock.text = "%d/%d" % [int(s["stock"]), GameState.stall_stock_cap()]
	_level.get_child(0).text = str(int(s["level"]))
	_picture.modulate = Color(0.75, 0.75, 0.75) if sold_out else Color.WHITE


## A white disc with a gold rim holding the first item of the main chain.
func _chain_badge() -> Control:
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
	var chain: String = GameData.shops[kind]["main_chain"]
	var icon := TextureRect.new()
	icon.texture = GameData.texture(GameData.chain_items[chain][0])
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
	if colour in ["red", "green"] and ResourceLoader.exists("res://assets/ui/ref/pill_%s_small.png" % colour):
		# The same gold-rimmed pill as every other button, drawn at this pill's small size
		var rp := StyleBoxTexture.new()
		rp.texture = load("res://assets/ui/ref/pill_%s_small.png" % colour)
		rp.texture_margin_left = 28
		rp.texture_margin_right = 28
		rp.texture_margin_top = 20
		rp.texture_margin_bottom = 22
		rp.content_margin_left = 22
		rp.content_margin_right = 20
		rp.content_margin_top = 6
		rp.content_margin_bottom = 10
		return rp
	if colour == "blue" and ResourceLoader.exists("res://assets/ui/ref/energy_pill_blue.png"):
		# Mr.Salmi's sky-blue pill with its gold rim (the bolt on it is the pill's own)
		var p := StyleBoxTexture.new()
		p.texture = load("res://assets/ui/ref/energy_pill_blue.png")
		p.texture_margin_left = 54
		p.texture_margin_right = 54
		p.texture_margin_top = 30
		p.texture_margin_bottom = 30
		p.content_margin_left = 22
		p.content_margin_right = 20
		p.content_margin_top = 6
		p.content_margin_bottom = 10
		return p
	return b


func _process(delta: float) -> void:
	# The stall breathes while its free tap is waiting, to invite a tap.
	_time += delta
	_picture.pivot_offset = _picture.size / 2.0
	if _free_mark.visible:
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
				info_requested.emit(uid)
			else:
				pivot_offset = size / 2.0
				scale = Vector2(0.92, 0.92)
				create_tween().tween_property(self, "scale", Vector2.ONE, 0.2) \
						.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				GameState.stall_tap(uid)
