extends Control
## The market, a town square of its own, seen slanted like the farm. A fountain plaza
## in the middle, and around it a quarter for each stall kind, each a block of six
## stall spots in its own colour, with streets between them where shoppers stroll.
## Houses line the back of the square. A quarter that hasn't opened is rubble behind a
## sign; each upgrade paves it, opens a spot and dresses it up (crates, bunting,
## flowers, lanterns, then its signature piece). Stalls stand on their spots: tap one
## to move it to storage, tap a quarter's sign or an empty spot for its upgrade. The
## rules are the market's as before; only the look is new. Kitchen goes back.

signal closed

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const PictoScript := preload("res://scripts/picto.gd")
const FarmMapScript := preload("res://scripts/farm_map_screen.gd")

const TOP := 170.0
const WOOD := Color("8c5a2b")
const WOOD_DARK := Color("5e3a1a")
const PAPER := Color("fbeccd")
const INK := Color("4a2c1a")

## Which block of the 3 x 3 grid each stall kind's quarter takes; the middle is the plaza.
const QUARTERS := {"fruit_stall": Vector2i(0, 0), "vegetable_stall": Vector2i(1, 0), "butcher": Vector2i(2, 0),
		"dairy": Vector2i(0, 1), "grocer": Vector2i(2, 1), "fishmonger": Vector2i(0, 2), "cafe": Vector2i(1, 2)}
const SIGNATURE := {"fruit_stall": "fruit_cart", "vegetable_stall": "fruit_cart", "butcher": "crates", "dairy": "olive",
		"grocer": "crates", "fishmonger": "fish_arch", "cafe": "bench"}
const COLOURS := {"fruit_stall": Color("e0523f"), "vegetable_stall": Color("5aa245"), "butcher": Color("d9718e"),
		"dairy": Color("3f6fc4"), "grocer": Color("e3b23c"), "fishmonger": Color("3aa6a8"), "cafe": Color("8a5a3a")}

var view: SquareView
var fresh: Array = []         # stalls placed since the market was last open: they drop in
var areas: Dictionary = {}    # stall kind -> true for each quarter that is open (kept for callers)
var _coins_label: Label
var _popup: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	view = SquareView.new()
	view.name = "Square"
	view.screen = self
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.clip_contents = true
	add_child(view)
	_build_top()
	_build_buttons()
	GameState.changed.connect(_refresh)
	rebuild()


func _exit_tree() -> void:
	if GameState.changed.is_connected(_refresh):
		GameState.changed.disconnect(_refresh)


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("c9b28c"))


## Takes in the stalls as they stand now (after an upgrade, a stall placed or stored).
## The quarter named by `celebrate` sparkles.
func rebuild(celebrate := "") -> void:
	areas = {}
	for kind in QUARTERS:
		if GameState.market_area_open(kind):
			areas[kind] = true
	for uid in fresh:
		view.drop[uid] = 0.0
	fresh = []
	view.redraw()
	if celebrate != "":
		view.celebrate(celebrate)


func _refresh() -> void:
	if _coins_label:
		_coins_label.text = str(GameState.coins)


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


func _build_buttons() -> void:
	var row := HBoxContainer.new()
	row.name = "Buttons"
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -250
	row.offset_bottom = -40
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var kitchen = FarmMapScript.RoundButton.new("KitchenButton", "Kitchen", load("res://assets/dishes/apple_pie.png"), Color("5aa9e6"), Color("3a78c2"))
	kitchen.pressed.connect(close)
	row.add_child(kitchen)


# --- Windows ---------------------------------------------------------------------------

func _window(id: String, title: String, width := 820.0) -> VBoxContainer:
	_close_popup()
	var dim := ColorRect.new()
	dim.name = id
	dim.color = Color(0.08, 0.05, 0.02, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed:
			_close_popup())
	add_child(dim)
	_popup = dim
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(PAPER, 44, 14, 10, WOOD), 40, 34))
	card.custom_minimum_size = Vector2(width, 0)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 22)
	card.add_child(column)
	var head := PanelContainer.new()
	head.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(WOOD, 26, 0, 4, WOOD_DARK), 30, 10))
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label := UiKit.label(title, 44, Color.WHITE, true)
	label.add_theme_color_override("font_outline_color", WOOD_DARK)
	head.add_child(label)
	column.add_child(head)
	dim.add_child(card)
	var close_button := TextureButton.new()
	close_button.name = "CloseButton"
	close_button.texture_normal = load("res://assets/ui/juice/button_close.png")
	close_button.ignore_texture_size = true
	close_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	close_button.custom_minimum_size = Vector2(96, 96)
	close_button.size = Vector2(96, 96)
	close_button.pressed.connect(_close_popup)
	dim.add_child(close_button)
	(func():
		card.reset_size()
		card.position = ((size - card.size) / 2.0).max(Vector2(0, TOP))
		close_button.position = card.position + Vector2(card.size.x - 76, -20)).call_deferred()
	return column


func _close_popup() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


func _coin_button(id: String, price: int, on_press: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.text = str(price)
	UiKit.style_button(b, "green", 38, 30)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.get_theme_stylebox(state).content_margin_left = 84
	b.custom_minimum_size = Vector2(230, 102)
	var coin := GlyphScript.new("coin", 56.0)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(coin)
	b.resized.connect(func(): coin.position = Vector2(18, (b.size.y - UiKit.BUTTON_LIP - coin.size.y) / 2.0 - 4.0))
	b.disabled = GameState.coins < price
	b.pressed.connect(on_press)
	return b


## A quarter: its spots, what's in storage, and the upgrade for one more spot.
func open_quarter(kind: String) -> void:
	var name := str(GameData.shops[kind]["name"])
	var column := _window("QuarterWindow", name)
	if not GameState.market_area_open(kind):
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 24)
		row.add_child(PictoScript.row(["shadow:stall:" + kind], 140.0, INK))
		row.add_child(PictoScript.row(["lock", "level:%d" % int(GameData.shops[kind]["unlock_level"])], 70.0, INK))
		column.add_child(row)
		return
	var spots := HBoxContainer.new()
	spots.alignment = BoxContainer.ALIGNMENT_CENTER
	spots.add_theme_constant_override("separation", 18)
	spots.add_child(PictoScript.row(["stall:" + kind], 120.0, INK))
	spots.add_child(UiKit.label("%d/%d" % [GameState.placed_of(kind).size(), GameState.market_spots(kind)], 48, INK, true))
	column.add_child(spots)
	var stored := GameState.stored_stalls(kind)
	if not stored.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		row.add_child(UiKit.label("In storage: %d" % stored.size(), 34, INK, false))
		if GameState.free_spots(kind) > 0:
			stored.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
			var uid := int(stored[0]["uid"])
			var place := Button.new()
			place.name = "Place_" + kind
			place.text = "Place"
			UiKit.style_button(place, "green", 34, 26)
			place.custom_minimum_size = Vector2(170, 102)
			place.pressed.connect(func():
				GameState.place_stall(uid)
				fresh.append(uid)
				_close_popup()
				rebuild())
			row.add_child(place)
		column.add_child(row)
	var price := GameState.market_upgrade_price(kind)
	var up_row := HBoxContainer.new()
	up_row.alignment = BoxContainer.ALIGNMENT_CENTER
	up_row.add_theme_constant_override("separation", 18)
	if price >= 0:
		up_row.add_child(UiKit.label("+1 spot", 38, INK, true))
		up_row.add_child(_coin_button("Upgrade_" + kind, price, func():
			if GameState.spend_leaves_short(price):
				_confirm_spend(kind, price)
			elif GameState.upgrade_market(kind):
				_close_popup()
				rebuild(kind)))
	else:
		up_row.add_child(UiKit.label("Top level", 38, Color("b8860b"), true))
	column.add_child(up_row)


## Tap a stall in the market: move it to storage, after a check.
func ask_store_stall(uid: int) -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	var column := _window("StoreWindow", "Move to storage?")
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


## Asks before an upgrade that would leave fewer coins than 20 stall taps.
func _confirm_spend(kind: String, price: int) -> void:
	var left := GameState.coins - price
	var per_tap := maxi(1, GameState.tap_reserve() / maxi(1, int(GameState.rule("spend_warning_taps", 20))))
	var column := _window("SpendWindow", "Keep coins for stalls?")
	var words := UiKit.label("This leaves you %d coins, about %d stall taps. Spend anyway?" % [left, left / per_tap], 34, INK)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size = Vector2(700, 0)
	column.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var spend := Button.new()
	spend.name = "SpendIt"
	spend.text = "Spend %d" % price
	UiKit.style_button(spend, "red", 32, 30)
	spend.pressed.connect(func():
		GameState.upgrade_market(kind)
		_close_popup()
		rebuild(kind))
	buttons.add_child(spend)
	var keep := Button.new()
	keep.name = "KeepCoins"
	keep.text = "Keep my coins"
	UiKit.style_button(keep, "green", 32, 30)
	keep.pressed.connect(_close_popup)
	buttons.add_child(keep)
	column.add_child(buttons)


# --- The square ---------------------------------------------------------------------------

## The town square, slanted like the farm: cell (x, y) runs down-right with x and
## down-left with y. A 3 x 3 grid of blocks (6 x 4 cells) with streets of 2 between them,
## a border street all round and a ring of houses and trees outside it.
class SquareView extends Control:
	const BLOCK := Vector2i(6, 4)
	const STREET := 2
	const RING := 3                  # cells of houses and trees around the square
	const ISO := 0.56
	const ART_DIAMOND := 220.0 / 256.0
	const ART_CENTRE := 174.0 / 256.0
	const TILE_TOP := 92.0
	const TILE_FACE := 150.0
	const DRAG_START := 18.0

	var screen
	var pan := Vector2.ZERO
	var cell := 160.0
	var drop: Dictionary = {}        # stall uid -> seconds since it was placed (it drops in)
	var _glow: Dictionary = {}       # kind -> seconds since its upgrade
	var _time := 0.0
	var _press_at := Vector2.ZERO
	var _pressing := false
	var _panning := false
	var _pan_from := Vector2.ZERO
	var _touches: Dictionary = {}
	var _pinch_gap := 0.0
	var _pinch_mid := Vector2.ZERO
	var _pinching := false
	var _coins: Array = []           # [map point, seconds]
	var _next_coin := 2.0
	var _tex: Dictionary = {}
	var _people: Array = []          # [shopper number, loop index, speed, phase]
	var _loops: Array = []           # loops of street cells the shoppers walk round
	var _noise := FastNoiseLite.new()
	var ci: CanvasItem               # the layer being drawn
	var off := Vector2.ZERO          # layers draw in map space; nothing to take off
	var _coin_tex: Texture2D
	var _settling := false           # a stall was dropping or glowing last frame: draw it once more at rest
	var _layers: Dictionary = {}     # part -> its layer
	var _window := Rect2()           # the map area the ground and things layers hold
	var _window_cell := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_noise.seed = 11
		_noise.frequency = 0.12
		var m := map_size_cells()
		# shoppers walk round the plaza and round the whole square, on the streets
		var a := block_origin(Vector2i(1, 1)) - Vector2i(1, 1)
		_loops.append([Vector2(a), Vector2(a.x + BLOCK.x + 1, a.y), Vector2(a.x + BLOCK.x + 1, a.y + BLOCK.y + 1), Vector2(a.x, a.y + BLOCK.y + 1)])
		_loops.append([Vector2(1, 1), Vector2(m.x - 1, 1), Vector2(m.x - 1, m.y - 1), Vector2(1, m.y - 1)])
		var b := block_origin(Vector2i(0, 0)) + Vector2i(BLOCK.x, 0)
		_loops.append([Vector2(b.x + 1, 1), Vector2(b.x + 1, m.y - 1)])
		var c := block_origin(Vector2i(0, 0)) + Vector2i(0, BLOCK.y)
		_loops.append([Vector2(1, c.y + 1), Vector2(m.x - 1, c.y + 1)])
		for i in 9:
			_people.append([1 + i % 8, i % _loops.size(), 0.45 + 0.12 * (i % 3), float(i) * 0.37])
		for part in ["ground", "things", "live"]:
			var layer := Layer.new()
			layer.name = part.capitalize()
			layer.view = self
			layer.part = part
			layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(layer)
			_layers[part] = layer
		resized.connect(_fit)
		_fit.call_deferred()

	## Draws again what changed: "ground" after a zoom, "things" when the market changes
	## or a stall drops in; "live" every frame.
	func redraw(parts := ["ground", "things", "live"]) -> void:
		for part in parts:
			if _layers.has(part):
				_layers[part].queue_redraw()

	func tex(name: String) -> Texture2D:
		if not _tex.has(name):
			var path := ("res://assets/farm/ground/%s.png" if name.begins_with("grass") else "res://assets/market/iso/%s.png") % name
			if name.begins_with("farm:"):
				path = "res://assets/farm/clear/%s.png" % name.trim_prefix("farm:")
			_tex[name] = load(path) if ResourceLoader.exists(path) else null
		return _tex[name]

	func map_size_cells() -> Vector2i:
		return Vector2i(STREET + 3 * BLOCK.x + 2 * STREET + STREET, STREET + 3 * BLOCK.y + 2 * STREET + STREET)

	func block_origin(b: Vector2i) -> Vector2i:
		return Vector2i(STREET + b.x * (BLOCK.x + STREET), STREET + b.y * (BLOCK.y + STREET))

	## The cell where spot `i` of a quarter starts (spots are 2 x 2, three across, two deep).
	func spot_cell(kind: String, i: int) -> Vector2i:
		return block_origin(QUARTERS[kind]) + Vector2i((i % 3) * 2, (i / 3) * 2)

	func total_spots() -> int:
		return int(GameState.rule("market_base_spots", 2)) + GameState.market_max_level() - 1

	func _fit() -> void:
		if size.x > 0.0 and cell == 160.0:
			cell = maxf(min_cell(), floorf(size.x / 9.0))
			centre_on(iso(Vector2(block_origin(Vector2i(1, 1))) + Vector2(BLOCK) / 2.0))
		_clamp_pan()
		redraw()

	func cell_h() -> float:
		return cell * ISO

	func _margin() -> float:
		return cell * (RING + 1.0)

	func iso(c: Vector2) -> Vector2:
		var rows := float(map_size_cells().y)
		return Vector2(_margin() + rows * cell / 2.0 + (c.x - c.y) * cell / 2.0, _margin() + (c.x + c.y) * cell_h() / 2.0)

	func cell_at(px: Vector2) -> Vector2:
		var rows := float(map_size_cells().y)
		var dx := (px.x - _margin() - rows * cell / 2.0) / (cell / 2.0)
		var dy := (px.y - _margin()) / (cell_h() / 2.0)
		return Vector2((dx + dy) / 2.0, (dy - dx) / 2.0)

	func to_view(c: Vector2) -> Vector2:
		return iso(c) - pan

	func map_size() -> Vector2:
		var m := Vector2(map_size_cells())
		return Vector2((m.x + m.y) * cell / 2.0, (m.x + m.y) * cell_h() / 2.0) + Vector2.ONE * _margin() * 2.0

	func min_cell() -> float:
		var m := Vector2(map_size_cells())
		return maxf(size.y / ((m.x + m.y) * ISO / 2.0 + (RING + 1.0) * 2.0), size.x / ((m.x + m.y) / 2.0 + (RING + 1.0) * 2.0))

	func zoom_by(factor: float, around: Vector2) -> void:
		var before := cell_at(around + pan)
		cell = clampf(cell * factor, min_cell(), size.x / 4.0)
		pan = iso(before) - around
		_clamp_pan()
		redraw()

	func centre_on(p: Vector2) -> void:
		pan = p - size / 2.0
		_clamp_pan()

	func _clamp_pan() -> void:
		var limit := (map_size() - size).max(Vector2.ZERO)
		pan = pan.clamp(Vector2.ZERO, limit)
		_place_layers()

	## The ground and what stands on it are drawn for a window a little bigger than the
	## screen, and slid with the map; only when the view leaves that window (or zooms) are
	## they drawn again. The moving layer covers the screen.
	func _place_layers() -> void:
		if _layers.is_empty():
			return
		var view_rect := Rect2(pan, size)
		if _window_cell != cell or not _window.encloses(view_rect):
			_window = Rect2(pan - size * 0.3, size * 1.6)
			_window_cell = cell
			redraw(["ground", "things"])
		for part in ["ground", "things"]:
			_layers[part].position = _window.position - pan
			_layers[part].size = _window.size   # a Control only draws inside its own box
		_layers["live"].position = Vector2.ZERO
		_layers["live"].size = size

	func celebrate(kind: String) -> void:
		_glow[kind] = 0.0
		var o := block_origin(QUARTERS[kind])
		centre_on(iso(Vector2(o) + Vector2(BLOCK) / 2.0))
		Juice.sparkle_burst(self, size / 2.0, 16, 240.0, 50.0)

	# --- what is where ---

	## [kind, spot] under a cell, or [] when it is not on a quarter's spot.
	func spot_at(c: Vector2i) -> Array:
		for kind in QUARTERS:
			for i in total_spots():
				if Rect2i(spot_cell(kind, i), Vector2i(2, 2)).has_point(c):
					return [kind, i]
		return []

	## The stall standing on spot `i` of a quarter, or {} (stalls fill spots best first).
	func stall_on(kind: String, i: int) -> Dictionary:
		var placed := GameState.placed_of(kind)
		placed.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
		return placed[i] if i < placed.size() else {}

	## A tap on a cell: a stall asks to go to storage; an empty or locked spot, or the
	## quarter's sign, opens the quarter.
	func press_cell(c: Vector2i) -> void:
		var hit := spot_at(c)
		if hit.is_empty():
			for kind in QUARTERS:
				if Rect2i(block_origin(QUARTERS[kind]) + Vector2i(-1, -1), BLOCK + Vector2i(2, 2)).has_point(c):
					screen.open_quarter(kind)
					return
			return
		var s := stall_on(hit[0], hit[1])
		if not s.is_empty():
			screen.ask_store_stall(int(s["uid"]))
		else:
			screen.open_quarter(hit[0])

	## The tap on a stall, as a finger would make it (for the tests).
	func press_stall(uid: int) -> void:
		var s := GameState.stall(uid)
		for i in total_spots():
			if int(stall_on(str(s.get("kind", "")), i).get("uid", -1)) == uid:
				press_cell(spot_cell(str(s["kind"]), i))
				return

	# --- input ---

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch:
			if event.pressed:
				_touches[event.index] = event.position
			else:
				_touches.erase(event.index)
			if _touches.size() >= 2:
				_pinching = true
				_pressing = false
				_panning = false
				var pts := _touches.values()
				_pinch_gap = (pts[0] as Vector2).distance_to(pts[1])
				_pinch_mid = ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0
			elif _touches.is_empty():
				_pinching = false
			accept_event()
			return
		if event is InputEventScreenDrag:
			_touches[event.index] = event.position
			if _touches.size() >= 2:
				var pts := _touches.values()
				var gap := (pts[0] as Vector2).distance_to(pts[1])
				var mid := ((pts[0] as Vector2) + (pts[1] as Vector2)) / 2.0
				pan -= mid - _pinch_mid
				if _pinch_gap > 10.0 and gap > 10.0:
					zoom_by(gap / _pinch_gap, mid)
				else:
					_clamp_pan()
				_pinch_gap = gap
				_pinch_mid = mid
			accept_event()
			return
		if _pinching:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_panning = false
				_press_at = event.position
				_pan_from = pan
			else:
				if not _panning:
					var p := cell_at(event.position + pan + Vector2(0, cell_h() * 0.3))
					press_cell(Vector2i(floori(p.x), floori(p.y)))
				_pressing = false
				_panning = false
			accept_event()
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoom_by(1.1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1, event.position)
			accept_event()
		elif event is InputEventMouseMotion and _pressing:
			var moved: Vector2 = event.position - _press_at
			if not _panning and moved.length() > DRAG_START:
				_panning = true
			if _panning:
				pan = _pan_from - moved
				_clamp_pan()
			accept_event()

	func _process(delta: float) -> void:
		_time += delta
		for d in [drop, _glow]:
			for k in d.keys():
				d[k] += delta
				if d[k] > 1.2:
					d.erase(k)
		for c in _coins:
			c[1] += delta
		_coins = _coins.filter(func(c): return c[1] < 1.2)
		_next_coin -= delta
		if _next_coin <= 0.0:   # now and then a stall makes a sale
			_next_coin = 2.5 + randf() * 2.5
			var spots: Array = []
			for kind in QUARTERS:
				for i in GameState.placed_of(kind).size():
					spots.append(spot_cell(kind, i))
			if not spots.is_empty():
				var c: Vector2i = spots[randi() % spots.size()]
				_coins.append([iso(Vector2(c) + Vector2(1, 1)) - Vector2(0, cell_h() * 1.6), 0.0])
		redraw(["live", "things"] if not drop.is_empty() or not _glow.is_empty() or _settling else ["live"])
		_settling = not drop.is_empty() or not _glow.is_empty()

	# --- drawing ---

	func _diamond(corner: Vector2, span: Vector2) -> PackedVector2Array:
		return PackedVector2Array([iso(corner), iso(corner + Vector2(span.x, 0)), iso(corner + span), iso(corner + Vector2(0, span.y))])

	func _tile_dest(x: int, y: int) -> Rect2:
		var side := cell / ART_DIAMOND * 1.03
		var k := side / 256.0
		var centre := iso(Vector2(x + 0.5, y + 0.5))
		return Rect2(centre.x - side / 2.0, centre.y - side * ART_CENTRE + TILE_TOP * k, side, TILE_FACE * k)

	## A picture framed like the farm art (its ground diamond ART_DIAMOND wide), its base
	## cut along the diamond's front edges so it sits in the ground, `span` cells wide.
	func _flush(t: Texture2D, corner: Vector2, span: float, scale_by := 1.0, tint := Color.WHITE) -> void:
		if t == null:
			return
		var width := span * cell
		var centre := iso(corner + Vector2(span, span) / 2.0)
		var side := width / ART_DIAMOND
		var foot := centre + Vector2(0, side * (1.0 - ART_CENTRE))
		var half := ART_DIAMOND / 2.0
		var hh := half * ISO
		var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, ART_CENTRE), Vector2(0.5 + half, ART_CENTRE),
				Vector2(0.5, ART_CENTRE + hh), Vector2(0.5 - half, ART_CENTRE), Vector2(0, ART_CENTRE)])
		var pts := PackedVector2Array()
		for u in uv:
			pts.append(Vector2((u.x - 0.5) * side, (u.y - 1.0) * side))
		ci.draw_set_transform(foot - off, 0.0, Vector2.ONE * scale_by)
		ci.draw_polygon(pts, PackedColorArray([tint]), uv, t)
		ci.draw_set_transform(-off, 0.0, Vector2.ONE)

	## A standing picture (lamp, bench, shopper) with its feet at cell point `at`, `tall` cells high.
	func _stand(t: Texture2D, at: Vector2, tall: float, flip := false, tint := Color.WHITE) -> void:
		if t == null:
			return
		var side := tall * cell / 0.86
		var foot := iso(at)
		ci.draw_set_transform(foot - off, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
		ci.draw_texture_rect(t, Rect2(Vector2(-side / 2.0, -side * 0.96), Vector2(side, side)), false, tint)
		ci.draw_set_transform(-off, 0.0, Vector2.ONE)

	## The ground picture of a cell: the plaza's mosaic, a quarter's paving by its level,
	## cobbled streets, and a sandy apron outside the square.
	func _ground(c: Vector2i) -> String:
		var m := map_size_cells()
		if c.x < 0 or c.y < 0 or c.x >= m.x or c.y >= m.y:
			var n := _noise.get_noise_2d(c.x * 1.3 + 50.0, c.y * 1.3)
			var h := absi((c.x * 73856093) ^ (c.y * 19349663)) % 100
			if n > 0.32 and h < 35:
				return "grass_flowers"
			return "grass_%d" % (1 + h % 4)
		var plaza := Rect2i(block_origin(Vector2i(1, 1)) - Vector2i.ONE, BLOCK + Vector2i(2, 2))
		if plaza.has_point(c):
			return "tile_mosaic"
		for kind in QUARTERS:
			var r := Rect2i(block_origin(QUARTERS[kind]), BLOCK)
			if r.has_point(c):
				if not GameState.market_area_open(kind):
					return "tile_dirt"
				var level := GameState.market_level(kind)
				if level <= 1:
					return "tile_dirt"
				return "tile_mosaic" if level >= 5 else "tile_cobble"
		return "tile_cobble"

	## A gentle shade that drifts across the square (never cell by cell, so no grid
	## shows): streets a touch lighter, quarters warmer.
	func _ground_tint(c: Vector2i, name: String) -> Color:
		var n := _noise.get_noise_2d(c.x, c.y)
		var shade := 1.0 + n * 0.07
		if name.begins_with("grass"):
			return Color(shade, shade, shade)
		if name == "tile_cobble":
			for kind in QUARTERS:
				if Rect2i(block_origin(QUARTERS[kind]), BLOCK).has_point(c):
					return Color(shade * 1.0, shade * 0.95, shade * 0.86)
			return Color(minf(1.0, shade * 1.04), minf(1.0, shade * 1.03), minf(1.0, shade * 1.0))
		return Color(shade, shade, shade)

	## The square is drawn in three layers that move with the view instead of being drawn
	## again: the ground (drawn once per zoom), everything that stands (drawn again only
	## when the market changes), and what moves (shoppers, the fountain's spray, coins),
	## the only part drawn every frame. Like the farm, this keeps a phone smooth.
	var paint_usec := 0   # time spent drawing, for the speed check

	func paint(layer: CanvasItem, part: String) -> void:
		var t0 := Time.get_ticks_usec()
		_paint(layer, part)
		paint_usec += Time.get_ticks_usec() - t0

	func _paint(layer: CanvasItem, part: String) -> void:
		ci = layer
		off = pan if part == "live" else _window.position
		ci.draw_set_transform(-off, 0.0, Vector2.ONE)
		match part:
			"ground":
				_paint_ground()
			"things":
				_paint_things()
			"live":
				_paint_live()

	func _paint_ground() -> void:
		var src := Rect2(0, TILE_TOP, 256, TILE_FACE)
		var area := _window.grow(cell)
		var m := map_size_cells()
		var reach := m.x + m.y
		var groups := {}
		for y in range(-reach, m.y + reach):
			for x in range(-reach, m.x + reach):
				var d := _tile_dest(x, y)
				if not area.intersects(d):
					continue
				var c := Vector2i(x, y)
				var name := _ground(c)
				if not groups.has(name):
					groups[name] = []
				groups[name].append([d, _ground_tint(c, name)])
		for name in groups:
			var t := tex(name)
			if t == null:
				continue
			for d in groups[name]:
				ci.draw_texture_rect_region(t, d[0], src, d[1])
		_draw_kerbs()

	func _paint_things() -> void:
		var things: Array = []   # [depth, kind of thing, data]
		var m := map_size_cells()
		for kind in QUARTERS:
			_collect_quarter(kind, things)
		_collect_plaza(things)
		_collect_ring(things, m)
		things.sort_custom(func(a, b): return a[0] < b[0])
		for t in things:
			_draw_thing(t)
		for kind in QUARTERS:
			_draw_sign(kind)

	func _paint_live() -> void:
		var o := block_origin(Vector2i(1, 1))
		var mid := Vector2(o) + Vector2(BLOCK) / 2.0
		for k in 6:   # spray glinting in the sun
			var a := _time * 2.0 + k
			ci.draw_circle(iso(mid) - Vector2(0, cell * (0.9 + 0.25 * sin(a * 1.7))) + Vector2(cos(a) * cell * 0.25, 0), cell * 0.03, Color(1, 1, 1, 0.6))
		var people: Array = []
		for p in _people:
			var at := _person_at(p)
			people.append([at[0].x + at[0].y, "person", [p, at]])
		people.sort_custom(func(a, b): return a[0] < b[0])
		for t in people:
			_draw_thing(t)
		if _coin_tex == null and ResourceLoader.exists("res://assets/ui/juice/coin.png"):
			_coin_tex = Juice.texture("coin")
		for c in _coins:
			var t: float = c[1] / 1.2
			var at: Vector2 = c[0] - Vector2(0, t * 70.0)
			if _coin_tex:
				ci.draw_texture_rect(_coin_tex, Rect2(at - Vector2(26, 26), Vector2(52, 52)), false, Color(1, 1, 1, 1.0 - t))
			else:
				ci.draw_circle(at, 20, Color(1, 0.8, 0.2, 1.0 - t))

	## A stone kerb round every block and round the square, so streets and quarters read
	## as built, not painted on.
	func _draw_kerbs() -> void:
		var stone := Color(0.42, 0.36, 0.3, 0.5)
		var light := Color(1, 0.96, 0.88, 0.35)
		var w := maxf(2.0, cell * 0.035)
		var rects: Array = [Rect2(Vector2.ZERO, Vector2(map_size_cells()))]
		for bx in 3:
			for by in 3:
				rects.append(Rect2(Vector2(block_origin(Vector2i(bx, by))), Vector2(BLOCK)))
		for r in rects:
			var shape := _diamond(r.position, r.size)
			var loop := shape + PackedVector2Array([shape[0]])
			ci.draw_polyline(loop, stone, w * 1.8)
			ci.draw_polyline(loop, light, w * 0.6)

	func _collect_quarter(kind: String, things: Array) -> void:
		var o := block_origin(QUARTERS[kind])
		var open := GameState.market_area_open(kind)
		var level := GameState.market_level(kind) if open else 0
		var spots := GameState.market_spots(kind) if open else 0
		for i in total_spots():
			var c := spot_cell(kind, i)
			var depth := c.x + c.y + 2.0
			if not open:
				if i == 1 or i == 3:   # a closed quarter: dug ground, a couple of frames going up
					things.append([depth, "rubble", c])
				elif i == 5:
					things.append([depth, "prop", ["crates", Vector2(c) + Vector2(1, 1), 0.8]])
				continue
			if i >= spots:
				things.append([depth, "rubble", c])
				continue
			var s := stall_on(kind, i)
			if s.is_empty():
				things.append([depth - 0.5, "empty_spot", c])
			else:
				things.append([depth, "stall", [kind, s, c]])
		if not open:
			return
		# dressing by level, along the quarter's front edges (on the street side)
		if level >= 2:
			things.append([o.x + o.y + BLOCK.y + 0.5, "prop", ["crates", Vector2(o.x + 0.2, o.y + BLOCK.y + 0.6), 0.8]])
		if level >= 3:
			for k in 2:
				things.append([o.x + o.y + BLOCK.x + k * 3 + 0.4, "prop", ["bunting", Vector2(o.x + 1.0 + k * 3, o.y + BLOCK.y + 0.4), 1.25]])
			things.append([o.x + BLOCK.x + o.y + 0.5, "prop", ["flowers", Vector2(o.x + BLOCK.x + 0.5, o.y + 0.5), 0.7]])
		if level >= 4:
			things.append([o.x + o.y + BLOCK.x - 0.2, "prop", ["lamp", Vector2(o.x + BLOCK.x - 0.3, o.y - 0.3), 1.4]])
			things.append([o.x + o.y + BLOCK.y + 3.0, "prop", ["lanterns", Vector2(o.x + 3.0, o.y + BLOCK.y + 0.5), 1.25]])
		if level >= 5:
			things.append([o.x + BLOCK.x + o.y + 2.5, "prop", [SIGNATURE[kind], Vector2(o.x + BLOCK.x + 0.6, o.y + 2.5), 1.1]])

	func _collect_plaza(things: Array) -> void:
		var o := block_origin(Vector2i(1, 1))
		var mid := Vector2(o) + Vector2(BLOCK) / 2.0
		things.append([mid.x + mid.y + 1.0, "fountain", mid])
		for corner in [Vector2(0.4, 0.4), Vector2(BLOCK.x - 0.4, 0.4), Vector2(0.4, BLOCK.y - 0.4), Vector2(BLOCK.x - 0.4, BLOCK.y - 0.4)]:
			var at: Vector2 = Vector2(o) + corner
			things.append([at.x + at.y, "prop", ["lamp", at, 1.4]])
		var bench_at := Vector2(o) + Vector2(1.2, BLOCK.y - 0.6)
		things.append([bench_at.x + bench_at.y, "prop", ["bench", bench_at, 0.8]])
		var bench2 := Vector2(o) + Vector2(BLOCK.x - 1.2, BLOCK.y - 0.6)
		things.append([bench2.x + bench2.y, "prop", ["bench", bench2, 0.8]])
		var birds := mid + Vector2(1.6, 1.4)
		things.append([birds.x + birds.y, "prop", ["pigeons", birds, 0.55]])
		# the block in front of the plaza: a little garden of olive trees, flowers and benches
		var g := Vector2(block_origin(Vector2i(2, 2)))
		var garden := [["olive", Vector2(0.7, 0.7), 1.5], ["olive", Vector2(5.3, 0.7), 1.5], ["olive", Vector2(0.7, 3.3), 1.5],
				["olive", Vector2(5.3, 3.3), 1.5], ["flowers", Vector2(3.0, 0.6), 0.7], ["flowers", Vector2(3.0, 3.4), 0.7],
				["flowers", Vector2(0.6, 2.0), 0.7], ["flowers", Vector2(5.4, 2.0), 0.7], ["bench", Vector2(1.7, 2.0), 0.8],
				["bench", Vector2(4.3, 2.0), 0.8], ["lamp", Vector2(3.0, 2.0), 1.4], ["signpost", Vector2(-0.4, 3.9), 1.1]]
		for d in garden:
			var at: Vector2 = g + d[1]
			things.append([at.x + at.y, "prop", [d[0], at, d[2]]])
		var birds2 := g + Vector2(3.1, 2.8)
		things.append([birds2.x + birds2.y, "prop", ["pigeons", birds2, 0.55]])

	## Houses along the back of the square (top and left), trees and lamps along the
	## front, so the square is framed but nothing hides it.
	func _collect_ring(things: Array, m: Vector2i) -> void:
		var n := 0
		for x in range(0, m.x, 3):   # back right edge: houses facing the square
			things.append([x - 3 + 0.0, "house", [Vector2(x, -3), 1 + n % 4]])
			n += 1
		for y in range(0, m.y, 3):   # back left edge
			things.append([y - 3 + 0.0, "house", [Vector2(-3, y), 1 + n % 4]])
			n += 1
		things.append([-6.0, "house", [Vector2(-3, -3), 2]])
		# a lamp on the corner of every block, facing the crossing
		for bx in 3:
			for by in 3:
				if Vector2i(bx, by) == Vector2i(1, 1):
					continue   # the plaza has its own four
				var corner := Vector2(block_origin(Vector2i(bx, by)) + BLOCK) + Vector2(0.3, 0.3)
				things.append([corner.x + corner.y, "prop", ["lamp", corner, 1.4]])
		# where each street leaves the square: a flower box on either side
		var mouths: Array = [1.0]
		for k in 2:
			mouths.append(float(block_origin(Vector2i(k, 0)).x + BLOCK.x + 1))
		mouths.append(float(m.x - 1))
		for mx in mouths:
			for side in [-1.15, 1.15]:
				var at := Vector2(mx + side, m.y + 0.45)
				things.append([at.x + at.y, "prop", ["flowers", at, 0.7]])
		var ymouths: Array = [1.0]
		for k in 2:
			ymouths.append(float(block_origin(Vector2i(0, k)).y + BLOCK.y + 1))
		ymouths.append(float(m.y - 1))
		for my in ymouths:
			for side in [-1.15, 1.15]:
				var at := Vector2(m.x + 0.45, my + side)
				things.append([at.x + at.y, "prop", ["flowers", at, 0.7]])
		# outside the square, on the grass: two olive trees in front of each block, and
		# behind them a line of big trees with bushes between, like the edge of a park
		for k in 3:
			var ox := float(block_origin(Vector2i(k, 0)).x)
			var oy := float(block_origin(Vector2i(0, k)).y)
			for d in [1.5, 4.5]:
				things.append([ox + d + m.y + 1.3, "prop", ["olive", Vector2(ox + d, m.y + 1.3), 1.35]])
				things.append([m.x + 1.3 + oy + d * 0.67, "prop", ["olive", Vector2(m.x + 1.3, oy + d * 0.67), 1.35]])
		var i := 0
		var x := -1.0
		while x < m.x + 5:
			var big := i % 2 == 0
			var at := Vector2(x, m.y + (3.5 if big else 2.7))
			things.append([at.x + at.y, "prop", ["farm:tree_big" if big else "farm:bush", at, 1.55 if big else 0.75]])
			x += 1.6
			i += 1
		i = 1
		var y := -1.0
		while y < m.y + 3:
			var big := i % 2 == 0
			var at := Vector2(m.x + (3.5 if big else 2.7), y)
			things.append([at.x + at.y, "prop", ["farm:tree_big" if big else "farm:bush", at, 1.55 if big else 0.75]])
			y += 1.6
			i += 1

	## Where a shopper is on its loop: [cell point, moving left on screen].
	func _person_at(p: Array) -> Array:
		var loop: Array = _loops[int(p[1])]
		var lengths: Array = []
		var total := 0.0
		var count := loop.size()
		var closed := count > 2
		var legs := count if closed else 1
		for i in legs:
			var l: float = (loop[(i + 1) % count] as Vector2).distance_to(loop[i])
			lengths.append(l)
			total += l
		var d := fmod(_time * float(p[2]) + float(p[3]) * total, total * (1.0 if closed else 2.0))
		var back := false
		if not closed and d > total:   # an open path: walk back along it
			d = 2.0 * total - d
			back = true
		var i := 0
		while i < legs - 1 and d > lengths[i]:
			d -= lengths[i]
			i += 1
		var a: Vector2 = loop[i]
		var b: Vector2 = loop[(i + 1) % count]
		if back:
			var t := a
			a = b
			b = t
			d = lengths[i] - d
		var at := a.lerp(b, d / maxf(0.01, lengths[i]))
		var dir := iso(b) - iso(a)
		return [at + Vector2(0.5, 0.5), dir.x < 0.0]

	func _draw_thing(t: Array) -> void:
		match t[1]:
			"rubble":
				_flush(tex("tile_rubble"), Vector2(t[2]), 2.0)
			"empty_spot":
				var c: Vector2i = t[2]
				var shape := _diamond(Vector2(c) + Vector2(0.15, 0.15), Vector2(1.7, 1.7))
				ci.draw_colored_polygon(shape, Color(1, 0.97, 0.88, 0.14))
				ci.draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 0.97, 0.88, 0.5), 2.5)
			"stall":
				var kind: String = t[2][0]
				var s: Dictionary = t[2][1]
				var c: Vector2i = t[2][2]
				var grade := 2 if int(s.get("level", 1)) >= 3 or GameState.market_level(kind) >= 4 else 1
				var drop_t: float = drop.get(int(s.get("uid", -1)), 1.2)
				var lift := 0.0 if drop_t >= 0.6 else (1.0 - drop_t / 0.6) * 220.0
				var scale := 1.0 + (sin(_glow[kind] * 10.0) * 0.04 if _glow.has(kind) else 0.0)
				if lift > 0.0:
					ci.draw_set_transform(-off - Vector2(0, lift), 0.0, Vector2.ONE)
					_flush(tex("stall_%s_%d" % [kind, grade]), Vector2(c), 2.0, scale)
					ci.draw_set_transform(-off, 0.0, Vector2.ONE)
				else:
					_flush(tex("stall_%s_%d" % [kind, grade]), Vector2(c), 2.0, scale)
			"prop":
				var d: Array = t[2]
				_stand(tex(str(d[0])), d[1], float(d[2]))
			"fountain":
				var mid: Vector2 = t[2]
				var side := cell * 3.4
				var foot := iso(mid) + Vector2(0, cell_h() * 1.15)
				var f := tex("fountain")
				if f:
					ci.draw_texture_rect(f, Rect2(foot - Vector2(side / 2.0, side * 0.96), Vector2(side, side)), false)
			"house":
				var d: Array = t[2]
				_flush(tex("house_%d" % int(d[1])), d[0], 3.0)
			"person":
				var p: Array = t[2][0]
				var at: Array = t[2][1]
				var pose := 1 + int(_time * 3.0 + float(p[3]) * 5.0) % 2
				var foot: Vector2 = at[0]
				ci.draw_set_transform(iso(foot) - off, 0.0, Vector2(1.0, 0.35))
				ci.draw_circle(Vector2(0, -2), cell * 0.16, Color(0.1, 0.07, 0.03, 0.2))
				ci.draw_set_transform(-off, 0.0, Vector2.ONE)
				_stand(tex("shopper_%d_%d" % [int(p[0]), pose]), foot, 0.95, at[1])

	## Each quarter's wooden sign on a post at its front corner: its colour, its spots,
	## and a padlock or the price of the next spot.
	func _draw_sign(kind: String) -> void:
		var o := block_origin(QUARTERS[kind])
		var at := iso(Vector2(o) + Vector2(0, BLOCK.y)) + Vector2(-cell * 0.15, 0)
		var open := GameState.market_area_open(kind)
		var w := cell * 1.25
		var h := cell * 0.5
		ci.draw_rect(Rect2(at + Vector2(-4, -h * 0.9), Vector2(8, h * 0.9)), Color("6e4320"))
		var board := Rect2(at + Vector2(-w / 2.0, -h * 1.9), Vector2(w, h))
		ci.draw_style_box(UiKit.box(Color("c98a4b"), 14, 4, 4, Color("6e4320")), board)
		ci.draw_rect(Rect2(board.position + Vector2(6, 6), Vector2(14, board.size.y - 12)), COLOURS[kind])
		var font := UiKit.FONT_BOLD
		var size_px := int(maxf(18.0, h * 0.42))
		var text := ""
		if not open:
			text = "Lv %d" % int(GameData.shops[kind]["unlock_level"])
			var lock_tex: Texture2D = load("res://assets/ui/icon_lock.png")
			if lock_tex:
				ci.draw_texture_rect(lock_tex, Rect2(board.position + Vector2(24, 4), Vector2(h - 8, h - 8)), false)
		else:
			text = "%d/%d" % [GameState.placed_of(kind).size(), GameState.market_spots(kind)]
		var pos := board.position + Vector2(h + 18 if not open else 30, h * 0.68)
		ci.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 5, Color("4a2c1a"))
		ci.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, Color.WHITE)


## One layer of the square: it asks the view to draw its part, in map space, and the
## view moves it as the map pans.
class Layer extends Control:
	var view
	var part := ""

	func _draw() -> void:
		view.paint(self, part)
