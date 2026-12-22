extends Control
## The local market on its own screen: a sunny harbour town at the top, then one street
## for each stall kind, stacked down the square. Each street has its shop fronts, its
## row of spots with the stalls standing on them (see market_area.gd), and shoppers
## strolling past behind a low flower wall. Upgrading a street adds a spot and dresses it
## up: dirt and rubble, then planks, cobbles, bunting, lamps and trees. Tap a stall to
## move it to storage; a street's button places a stored stall or buys the next spot.
## The rules are the market's as before; only the look is new. Kitchen goes back.

signal closed

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const PictoScript := preload("res://scripts/picto.gd")
const MarketAreaScript := preload("res://scripts/market_area.gd")
const FarmMapScript := preload("res://scripts/farm_map_screen.gd")

const TOP := 170.0          # the bar with the coins
const HEADER := 760.0       # the town picture shows above the first street
const AREA_SCALE := 1.38    # streets are drawn bigger than the old market cards
const STREET_HEIGHT := 640.0

const WOOD := Color("8c5a2b")
const WOOD_DARK := Color("5e3a1a")
const PAPER := Color("fbeccd")
const INK := Color("4a2c1a")

var areas: Dictionary = {}    # stall kind -> its MarketArea
var fresh: Array = []         # stalls placed since the market was last open: they drop in
var scroll: ScrollContainer
var _column: VBoxContainer
var _coins_label: Label
var _popup: Control
var _town: Texture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	_town = load("res://assets/ui/backdrop_village.jpg")
	scroll = ScrollContainer.new()
	scroll.name = "MarketScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_column = VBoxContainer.new()
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column.add_theme_constant_override("separation", 0)
	scroll.add_child(_column)
	_build_top()
	_build_buttons()
	GameState.changed.connect(_refresh_coins)
	rebuild()


func _exit_tree() -> void:
	if GameState.changed.is_connected(_refresh_coins):
		GameState.changed.disconnect(_refresh_coins)


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("d8c7a6"))


## Lays the streets out again (after an upgrade, a stall placed or stored). The street
## named by `celebrate` glows.
func rebuild(celebrate := "") -> void:
	var at := scroll.scroll_vertical
	for child in _column.get_children():
		child.queue_free()
	areas = {}
	var town := TownHeader.new()
	town.picture = _town
	town.custom_minimum_size = Vector2(0, HEADER)
	_column.add_child(town)
	for kind in GameData.shop_order:
		if not GameState.market_area_open(kind):
			_column.add_child(_locked_street(kind))
			break   # only the next street to open is shown
		_column.add_child(_street(kind))
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 300)   # room above the Kitchen button
	_column.add_child(spacer)
	(func(): scroll.scroll_vertical = at).call_deferred()
	if celebrate != "" and areas.has(celebrate):
		var area: Control = areas[celebrate]
		get_tree().process_frame.connect(func():
			if is_instance_valid(area):
				area.celebrate(), CONNECT_ONE_SHOT)


func _street(kind: String) -> Control:
	var street := Street.new()
	street.name = "Street_" + kind
	street.kind = kind
	street.custom_minimum_size = Vector2(0, STREET_HEIGHT)
	var width := 1080.0 - 60.0
	# the stalls' row, drawn bigger
	var dropping: Array = fresh.filter(func(uid): return GameState.stall(uid).get("kind", "") == kind)
	for uid in dropping:
		fresh.erase(uid)
	var area := MarketAreaScript.new()
	area.name = "Area_" + kind
	area.scene = true
	area.setup(kind, width / AREA_SCALE, dropping)
	area.scale = Vector2.ONE * AREA_SCALE
	area.position = Vector2(30, 92)
	area.stall_pressed.connect(ask_store_stall)
	street.add_child(area)
	areas[kind] = area
	# its name on a hanging sign, and the spots taken
	var sign := PanelContainer.new()
	sign.name = "Sign_" + kind
	sign.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(WOOD, 26, 6, 5, WOOD_DARK), 26, 8))
	sign.position = Vector2(30, 14)
	sign.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sign.z_index = 2
	var sign_row := HBoxContainer.new()
	sign_row.add_theme_constant_override("separation", 16)
	sign_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := UiKit.label(str(GameData.shops[kind]["name"]), 38, Color.WHITE, true)
	title.add_theme_color_override("font_outline_color", WOOD_DARK)
	sign_row.add_child(title)
	sign_row.add_child(UiKit.label("%d/%d" % [GameState.placed_of(kind).size(), GameState.market_spots(kind)], 32, Color("ffe7b0"), true))
	sign.add_child(sign_row)
	street.add_child(sign)
	# what the street can do: place a stored stall, buy the next spot
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 16)
	row.position = Vector2(30, STREET_HEIGHT - 118)
	row.z_index = 2   # over the shoppers and the kerb
	row.size = Vector2(width, 100)
	var stored := GameState.stored_stalls(kind)
	if not stored.is_empty():
		var note := UiKit.label("In storage: %d" % stored.size(), 30, INK, false)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
		if GameState.free_spots(kind) > 0:
			stored.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
			var uid := int(stored[0]["uid"])
			var place := Button.new()
			place.name = "Place_" + kind
			place.text = "Place"
			UiKit.style_button(place, "green", 34, 26)
			place.custom_minimum_size = Vector2(170, 92)
			place.pressed.connect(func():
				GameState.place_stall(uid)
				fresh.append(uid)
				rebuild())
			row.add_child(place)
	var price := GameState.market_upgrade_price(kind)
	if price >= 0:
		var plus := UiKit.label("+1 spot", 32, INK, true)
		plus.add_theme_color_override("font_outline_color", Color(1, 0.95, 0.85))
		row.add_child(plus)
		var up := _coin_button("Upgrade_" + kind, price, func():
			if GameState.upgrade_market(kind):
				rebuild(kind))
		row.add_child(up)
	else:
		row.add_child(UiKit.label("Top level", 32, Color("b8860b"), true))
	street.add_child(row)
	return street


## The next street to open: its stall as a shadow and the level it opens at.
func _locked_street(kind: String) -> Control:
	var street := Street.new()
	street.name = "Locked_" + kind
	street.kind = kind
	street.locked = true
	street.custom_minimum_size = Vector2(0, 360)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	row.position = Vector2(0, 110)
	row.size = Vector2(1080, 200)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(PictoScript.row(["shadow:stall:" + kind], 150.0, INK))
	var words := VBoxContainer.new()
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_child(UiKit.label("New street", 40, Color.WHITE, true))
	words.add_child(PictoScript.row(["lock", "level:%d" % int(GameData.shops[kind]["unlock_level"])], 64.0, Color.WHITE))
	row.add_child(words)
	street.add_child(row)
	return street


func _coin_button(id: String, price: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = str(price)
	UiKit.style_button(b, "green", 38, 30)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.get_theme_stylebox(state).content_margin_left = 84
	b.custom_minimum_size = Vector2(230, 96)
	var coin := GlyphScript.new("coin", 56.0)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(coin)
	b.resized.connect(func(): coin.position = Vector2(18, (b.size.y - UiKit.BUTTON_LIP - coin.size.y) / 2.0 - 4.0))
	b.disabled = GameState.coins < price
	b.pressed.connect(on_press)
	return b


# --- Bars ------------------------------------------------------------------------------

func _build_top() -> void:
	var bar := HBoxContainer.new()
	bar.name = "TopBar"
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 24
	bar.offset_right = -24
	bar.offset_top = 40
	bar.offset_bottom = TOP
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var ribbon := PanelContainer.new()
	ribbon.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("c9433a"), 30, 8, 5, Color("7e231d")), 34, 10))
	ribbon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := UiKit.label("Market", 46, Color.WHITE, true)
	title.add_theme_color_override("font_outline_color", Color("7e231d"))
	ribbon.add_child(title)
	bar.add_child(ribbon)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(gap)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color(0.18, 0.11, 0.05, 0.72), 34, 0, 3, Color(1, 1, 1, 0.35)), 18, 8))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var coin := GlyphScript.new("coin", 56.0)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(coin)
	_coins_label = UiKit.label(str(GameState.coins), 40, Color.WHITE, true)
	_coins_label.name = "CoinsLabel"
	_coins_label.custom_minimum_size = Vector2(110, 0)
	row.add_child(_coins_label)
	pill.add_child(row)
	bar.add_child(pill)


func _refresh_coins() -> void:
	if _coins_label:
		_coins_label.text = str(GameState.coins)


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	row.offset_left = -220
	row.offset_top = -250
	row.offset_right = -30
	row.offset_bottom = -40
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var kitchen = FarmMapScript.RoundButton.new("KitchenButton", "Kitchen", load("res://assets/dishes/apple_pie.png"), Color("5aa9e6"), Color("3a78c2"))
	kitchen.pressed.connect(close)
	row.add_child(kitchen)


# --- Storage -----------------------------------------------------------------------------

## Tap a stall in the market: move it to storage, after a check.
func ask_store_stall(uid: int) -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	_close_popup()
	var dim := ColorRect.new()
	dim.name = "StoreWindow"
	dim.color = Color(0.08, 0.05, 0.02, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed:
			_close_popup())
	add_child(dim)
	_popup = dim
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(PAPER, 44, 14, 10, WOOD), 40, 34))
	card.custom_minimum_size = Vector2(820, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 24)
	card.add_child(column)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(WOOD, 26, 0, 4, WOOD_DARK), 30, 10))
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var title := UiKit.label("Move to storage?", 44, Color.WHITE, true)
	title.name = "StoreTitle"
	title.add_theme_color_override("font_outline_color", WOOD_DARK)
	head.add_child(title)
	column.add_child(head)
	var pics := PictoScript.row(["stalllevel:%s:%d" % [s["kind"], int(s["level"])], ">", "workshop"], 150.0, INK)
	pics.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(pics)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var store := Button.new()
	store.name = "StoreIt"
	store.text = "Store it"
	UiKit.style_button(store, "red", 32, 30)
	store.pressed.connect(func():
		GameState.store_stall(uid)
		_close_popup()
		rebuild())
	buttons.add_child(store)
	var keep := Button.new()
	keep.name = "KeepIt"
	keep.text = "Keep it"
	UiKit.style_button(keep, "blue", 32, 30)
	keep.pressed.connect(_close_popup)
	buttons.add_child(keep)
	column.add_child(buttons)
	dim.add_child(card)
	(func():
		card.reset_size()
		card.position = (size - card.size) / 2.0).call_deferred()


func _close_popup() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


## The town at the top of the square: the harbour picture, faded into the street below.
class TownHeader extends Control:
	var picture: Texture2D

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _draw() -> void:
		if picture == null:
			return
		var w := size.x
		var k := w / picture.get_width()
		var shown := picture.get_height() * 0.36   # the sky, the harbour and the start of the street
		draw_texture_rect_region(picture, Rect2(0, 0, w, shown * k), Rect2(0, 0, picture.get_width(), shown))
		var fade := Rect2(0, shown * k - 140.0, w, 140.0)
		draw_polygon(PackedVector2Array([fade.position, fade.position + Vector2(w, 0), fade.end, fade.position + Vector2(0, fade.size.y)]),
				PackedColorArray([Color(0.85, 0.78, 0.65, 0.0), Color(0.85, 0.78, 0.65, 0.0), Color("d8c7a6"), Color("d8c7a6")]))
		if size.y > shown * k:
			draw_rect(Rect2(0, shown * k, w, size.y - shown * k), Color("d8c7a6"))


## One street of the square: cobbles under it, shoppers strolling past the stalls and a
## low flower wall in front of their feet.
class Street extends Control:
	const SHOPPERS := 3
	var kind := ""
	var locked := false
	var _time := 0.0
	var _cobble: Texture2D
	var _planter: Texture2D
	var _curb: Texture2D
	var _people: Array = []   # [texture, speed, phase]

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_PASS
		_cobble = load("res://assets/market/street_cobbles.png")
		_curb = load("res://assets/market/street_curb.png")
		_planter = load("res://assets/market/planter.png")
		var level := GameState.market_level(kind) if not locked else 0
		var count := 0 if locked else mini(SHOPPERS, 1 + level / 2)
		for i in count:
			var n := 1 + absi(hash(kind + str(i))) % 24
			var tex: Texture2D = load("res://assets/customers/guest_%d_full.png" % n)
			_people.append([tex, 34.0 + 14.0 * i, float(i) / maxf(1.0, count) + absi(hash(kind)) % 100 / 100.0])
		# the shoppers walk in front of the stalls, behind the flower wall
		var front := Front.new()
		front.street = self
		front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		front.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(front)
		front.z_index = 1

	func _process(delta: float) -> void:
		_time += delta
		if not _people.is_empty():
			for c in get_children():
				if c is Front:
					c.queue_redraw()

	func _draw() -> void:
		var w := size.x
		var h := size.y
		# cobbled ground for the whole street, darker for a street still to open
		var tint := Color(0.62, 0.58, 0.52) if locked else Color(1, 1, 1)
		if _cobble:
			var k := 1.7
			var tw := _cobble.get_width() * k
			var th := _cobble.get_height() * k
			var y := 0.0
			while y < h:
				var x := 0.0
				while x < w:
					draw_texture_rect(_cobble, Rect2(x, y, tw, th), false, tint)
					x += tw
				y += th
		else:
			draw_rect(Rect2(0, 0, w, h), Color("cbb994"))
		draw_rect(Rect2(0, h - 6, w, 6), Color(0.35, 0.25, 0.15, 0.25))

	## The shoppers and the flower wall, drawn over the stalls.
	class Front extends Control:
		var street

		func _draw() -> void:
			if street == null or street.locked:
				return
			var w := size.x
			var wall_y := size.y - 150.0
			for p in street._people:
				var tex: Texture2D = p[0]
				if tex == null:
					continue
				var t: float = fmod(street._time * float(p[1]) / w + float(p[2]), 1.0)
				var going_right := int(floor(street._time * float(p[1]) / w + float(p[2]))) % 2 == 0
				var x := lerpf(-80.0, w + 80.0, t if going_right else 1.0 - t)
				var bob := absf(sin(street._time * 6.0 + float(p[2]) * 9.0)) * 6.0
				var tall := 150.0
				var wide := tall * tex.get_width() / tex.get_height()
				draw_set_transform(Vector2(x, wall_y + 30.0 - bob), 0.0, Vector2(1.0 if going_right else -1.0, 1.0))
				draw_texture_rect(tex, Rect2(-wide / 2.0, -tall, wide, tall), false)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# the kerb in front of their feet
			var curb: Texture2D = street._curb
			if curb:
				var k := 1.45
				var cw := curb.get_width() * k
				var x := 0.0
				while x < w:
					draw_texture_rect(curb, Rect2(x, wall_y - 10.0, cw, curb.get_height() * k), false)
					x += cw
			else:
				draw_rect(Rect2(0, wall_y, w, 36), Color("b9a27e"))
			var planter: Texture2D = street._planter
			if planter:
				for x in [70.0, w - 70.0]:
					draw_texture_rect(planter, Rect2(x - 60.0, wall_y - 76.0, 120.0, 120.0), false)
