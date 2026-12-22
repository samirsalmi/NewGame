extends Control
## The farm, on its own screen: a map of grass where every land has its stand (the
## stock crate, with its barn or coop when it has one) and its fields, each on a grid
## of cells. Drag the map to look around. Tap an empty field to plant it, a ripe one
## to harvest it, a stand to see its stock and buy another field. In move mode, drag
## a field or a stand to a free spot. Harvests fly to their stand, sales float up from
## it as cash, and a truck drives off with the goods.

signal closed
signal lands_pressed     # the Lands button: buy new lands
signal market_pressed

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const FarmLandScript := preload("res://scripts/farm_land.gd")

const TOP := 170.0        # the bar with the back button and cash
const BOTTOM := 190.0     # the bar with Move, Lands and Market
const CELLS_ACROSS := 6.5 # how many cell widths fit across the screen
const ISO := 0.58         # a cell's diamond is this much as tall as it is wide, like the farm art
const ART_DIAMOND := 220.0 / 256.0   # in the 256 px farm pictures, the ground diamond is this wide
const ART_CENTRE := 174.0 / 256.0    # and its middle is this far down the picture
const DRAG_START := 18.0  # a finger must move this far before a press becomes a drag

var view: MapView
var move_mode := false
var _cash_label: Label
var _move_button: Button
var _popup: Control


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	view = MapView.new()
	view.name = "Map"
	view.screen = self
	view.set_anchors_preset(Control.PRESET_FULL_RECT)
	view.offset_top = TOP
	view.offset_bottom = -BOTTOM
	view.clip_contents = true
	add_child(view)
	_build_bar()
	_build_buttons()
	GameState.changed.connect(_refresh_bar)
	_refresh_bar()
	view.centre_on_farm.call_deferred()


func _exit_tree() -> void:
	if GameState.changed.is_connected(_refresh_bar):
		GameState.changed.disconnect(_refresh_bar)


func close() -> void:
	closed.emit()
	queue_free()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("5f8f3a"))


# --- Bars --------------------------------------------------------------------------

func _build_bar() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiKit.box(Color(0.24, 0.15, 0.08, 0.9), 0))
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TOP
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	bar.add_child(row)
	var back := _round_button("BackButton", "blue", "back")
	back.pressed.connect(close)
	row.add_child(back)
	var title := UiKit.label("Farm", 50, Color.WHITE, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	var cash := HBoxContainer.new()
	cash.add_theme_constant_override("separation", 10)
	cash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cash.add_child(FarmLandScript.CashNote.new(46.0))
	_cash_label = UiKit.label("", 44, Color.WHITE, true)
	_cash_label.name = "CashLabel"
	cash.add_child(_cash_label)
	row.add_child(cash)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(12, 0)
	row.add_child(pad)
	bar.add_theme_constant_override("margin_left", 20)


func _build_buttons() -> void:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UiKit.box(Color(0.24, 0.15, 0.08, 0.9), 0))
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -BOTTOM
	add_child(bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	bar.add_child(row)
	_move_button = _text_button("MoveButton", "Move", "red")
	_move_button.pressed.connect(func(): set_move_mode(not move_mode))
	row.add_child(_move_button)
	var lands := _text_button("LandsButton", "Lands", "green")
	lands.pressed.connect(func(): lands_pressed.emit())
	row.add_child(lands)
	var market := _text_button("MarketButton", "Market", "blue")
	market.pressed.connect(func(): market_pressed.emit())
	row.add_child(market)


func _text_button(id: String, text: String, colour: String) -> Button:
	var b := Button.new()
	b.name = id
	b.text = text
	UiKit.style_button(b, colour, 40, 30)
	b.custom_minimum_size = Vector2(270, 120)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _round_button(id: String, colour: String, glyph: String) -> Button:
	var b := Button.new()
	b.name = id
	UiKit.style_button(b, colour, 30, 14)
	b.custom_minimum_size = Vector2(120, 110)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var g := GlyphScript.new(glyph, 60.0, Color.WHITE)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(g)
	b.resized.connect(func(): g.position = (b.size - g.size) / 2.0 - Vector2(0, 4))
	return b


func _refresh_bar() -> void:
	if _cash_label:
		_cash_label.text = str(GameState.cash)


func set_move_mode(on: bool) -> void:
	move_mode = on
	_close_popup()
	if _move_button:
		_move_button.text = "Done" if on else "Move"
	if on:
		GameState.toast.emit("Drag a field to move it.")
	view.queue_redraw()


# --- Stand card --------------------------------------------------------------------

## The card for a land's stand: its stock, the boost it gives its stalls, and one more field.
func open_stand(kind: String) -> void:
	_close_popup()
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.05, 0.02, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed:
			_close_popup())
	add_child(dim)
	_popup = dim
	var card := PanelContainer.new()
	card.name = "StandCard"
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff6e6"), 40, 10, 6, Color("6aa843")), 40, 32))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	card.add_child(column)
	var data := GameState.land_data(kind)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	var crop := GameData.texture(str(data.get("crop", "")))
	if crop:
		head.add_child(UiKit.picture(crop, 80.0))
	head.add_child(UiKit.label(str(data.get("name", "")), 46, Color("4a2c1a"), false))
	column.add_child(head)
	# stock bar
	var stock := GameState.land_stock(kind)
	var cap := maxi(1, GameState.stock_cap(kind))
	var bar := ProgressBar.new()
	bar.max_value = cap
	bar.value = stock
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(520, 36)
	var fill := UiKit.box(Color("4fae6a") if stock * 2 >= cap else Color("f3b63f"), 14)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", UiKit.box(Color(0, 0, 0, 0.18), 14))
	column.add_child(bar)
	var numbers := UiKit.label("Stock %d/%d" % [stock, cap], 34, Color("4a2c1a"), false)
	numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(numbers)
	var boost := UiKit.label("Stalls %d%% faster" % int(round(GameState.farm_boost(kind) * 100.0)), 34, Color("2f6b2f"), false)
	boost.name = "BoostLabel"
	boost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(boost)
	var price := GameState.plot_price(kind)
	if price >= 0:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 18)
		row.add_child(UiKit.label("+1 field", 36, Color("4a2c1a"), false))
		var buy := Button.new()
		buy.name = "FieldButton"
		buy.text = str(price)
		UiKit.style_button(buy, "green", 38, 30)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			buy.get_theme_stylebox(state).content_margin_left = 86
		buy.custom_minimum_size = Vector2(220, 100)
		var note := FarmLandScript.CashNote.new(44.0)
		buy.add_child(note)
		buy.resized.connect(func(): note.position = Vector2(18, (buy.size.y - UiKit.BUTTON_LIP - note.size.y) / 2.0 - 6.0))
		buy.disabled = GameState.cash < price
		buy.pressed.connect(func():
			if GameState.buy_plot(kind):
				_close_popup()
				view.pop_new_field(kind))
		row.add_child(buy)
		column.add_child(row)
	dim.add_child(card)
	card.reset_size()
	card.position = (size - card.size) / 2.0
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2(0.7, 0.7)
	card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_popup() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


# --- The map -----------------------------------------------------------------------

## The scrolling farm, seen slanted like the farm pictures: cells are diamonds. Cell
## (x, y) runs down-right with x and down-left with y. Drawn in map pixels, shifted by `pan`.
class MapView extends Control:
	var screen
	var pan := Vector2.ZERO          # map pixel at the view's top-left corner
	var cell := 160.0                # a cell's diamond width
	var _press_at := Vector2.ZERO
	var _press_item := ""
	var _pressing := false
	var _dragging := false           # moving an item
	var _panning := false
	var _pan_from := Vector2.ZERO
	var _drag_cell := Vector2.ZERO   # finger, in cells, while dragging an item
	var _drag_grab := Vector2.ZERO   # finger offset from the item's corner, in cells
	var _time := 0.0
	var _flyers: Array = []          # {"kind", "from": Vector2 map px, "t"}
	var _floats: Array = []          # {"kind", "text", "t"}
	var _pops: Dictionary = {}       # item id -> seconds
	var _bounce: Dictionary = {}     # item id -> seconds (refused move)
	var _font: Font
	var _grass: Texture2D

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		_grass = FarmLandScript.art_texture("farm/tiles/grass")
		GameState.farm_harvested.connect(_on_harvested)
		GameState.farm_planted.connect(_on_planted)
		GameState.farm_sold.connect(_on_sold)
		resized.connect(_fit)
		_fit()

	func _exit_tree() -> void:
		for pair in [[GameState.farm_harvested, _on_harvested], [GameState.farm_planted, _on_planted], [GameState.farm_sold, _on_sold]]:
			if pair[0].is_connected(pair[1]):
				pair[0].disconnect(pair[1])

	func _fit() -> void:
		if size.x > 0.0:
			cell = floorf(size.x / CELLS_ACROSS)
		_clamp_pan()

	func cell_h() -> float:
		return cell * ISO

	func _margin() -> float:
		return cell * 1.2

	## Map pixel of a point given in cells (fractions allowed).
	func iso(c: Vector2) -> Vector2:
		var rows := float(GameState.farm_map_size().y)
		return Vector2(_margin() + rows * cell / 2.0 + (c.x - c.y) * cell / 2.0, _margin() + (c.x + c.y) * cell_h() / 2.0)

	## The point in cells under a map pixel.
	func cell_at(map_px: Vector2) -> Vector2:
		var rows := float(GameState.farm_map_size().y)
		var dx := (map_px.x - _margin() - rows * cell / 2.0) / (cell / 2.0)
		var dy := (map_px.y - _margin()) / (cell_h() / 2.0)
		return Vector2((dx + dy) / 2.0, (dy - dx) / 2.0)

	## A cell point on screen (relative to this view).
	func to_view(c: Vector2) -> Vector2:
		return iso(c) - pan

	func map_size() -> Vector2:
		var m := Vector2(GameState.farm_map_size())
		return Vector2((m.x + m.y) * cell / 2.0, (m.x + m.y) * cell_h() / 2.0) + Vector2.ONE * _margin() * 2.0

	func _clamp_pan() -> void:
		var limit := (map_size() - size).max(Vector2.ZERO)
		pan = pan.clamp(Vector2.ZERO, limit)
		if map_size().x < size.x:
			pan.x = -(size.x - map_size().x) / 2.0
		if map_size().y < size.y:
			pan.y = -(size.y - map_size().y) / 2.0

	## Looks at the first land's stand.
	func centre_on_farm() -> void:
		_fit()
		var ids := GameState.farm_item_ids()
		if not ids.is_empty():
			pan = _centre(ids[0]) - size * Vector2(0.4, 0.3)
		_clamp_pan()
		queue_redraw()

	## Middle of the item's diamond, in map pixels.
	func _centre(id: String) -> Vector2:
		var r := GameState.farm_item_rect(id)
		return iso(Vector2(r.position) + Vector2(r.size) / 2.0)

	## The box around the item's diamond on screen (relative to this view).
	func item_screen_rect(id: String) -> Rect2:
		var r := GameState.farm_item_rect(id)
		var span := float(r.size.x + r.size.y) / 2.0
		var s := Vector2(span * cell, span * cell_h())
		return Rect2(_centre(id) - pan - s / 2.0, s)

	func item_at(view_point: Vector2) -> String:
		var ids := _draw_order()
		ids.reverse()
		# the ground under the finger first, then a little lower (a tall picture's foot)
		for lift in [0.0, cell_h() * 0.7]:
			var c := cell_at(view_point + pan + Vector2(0, lift))
			for id in ids:
				var r := GameState.farm_item_rect(id)
				if Rect2(Vector2(r.position), Vector2(r.size)).has_point(c):
					return id
		return ""

	func _draw_order() -> Array:
		var ids := GameState.farm_item_ids().filter(func(id): return GameState.farm_item_cell(id) != null)
		ids.sort_custom(func(a, b): return _depth(a) < _depth(b))
		return ids

	func _depth(id: String) -> float:
		var r := GameState.farm_item_rect(id)
		return r.position.x + r.position.y + (r.size.x + r.size.y) / 2.0

	## The tap on an item, as a finger would make it (also used by the tests).
	func press_item(id: String) -> void:
		var kind := GameState.farm_item_kind(id)
		var plot := GameState.farm_item_plot(id)
		if plot < 0:
			screen.open_stand(kind)
			return
		match GameState.field_state(kind, plot):
			"empty":
				GameState.plant(kind, plot)
			"ripe":
				GameState.harvest(kind, plot)
			"growing":
				GameState.toast.emit("Ready in %s." % GameState.time_text(GameState.field_left(kind, plot)))

	## Drops a dragged item with its corner at `corner` (in cells): moves it to that
	## cell, or bounces it back.
	func drop_item(id: String, corner: Vector2) -> bool:
		var c := Vector2i(roundi(corner.x), roundi(corner.y))
		if GameState.move_farm_item(id, c):
			_pops[id] = 0.0
			Juice.sparkle_burst(self, _centre(id) - pan, 6, 50.0, 30.0)
			return true
		_bounce[id] = 0.0
		return false

	func pop_new_field(kind: String) -> void:
		var id := "%s:%d" % [kind, GameState.plot_count(kind) - 1]
		_pops[id] = 0.0
		pan = _centre(id) - size / 2.0
		_clamp_pan()
		Juice.sparkle_burst(self, _centre(id) - pan, 12, 90.0, 40.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressing = true
				_press_at = event.position
				_press_item = item_at(event.position)
				_pan_from = pan
				_dragging = false
				_panning = false
			else:
				if _dragging:
					drop_item(_press_item, _drag_cell - _drag_grab)
				elif not _panning and _press_item != "" and not screen.move_mode:
					press_item(_press_item)
				_pressing = false
				_dragging = false
				_panning = false
				queue_redraw()
			accept_event()
		elif event is InputEventMouseMotion and _pressing:
			var moved: Vector2 = event.position - _press_at
			if not _dragging and not _panning and moved.length() > DRAG_START:
				if screen.move_mode and _press_item != "":
					_dragging = true
					_drag_grab = cell_at(_press_at + pan) - Vector2(GameState.farm_item_rect(_press_item).position)
				else:
					_panning = true
			if _dragging:
				_drag_cell = cell_at(event.position + pan)
			elif _panning:
				pan = _pan_from - moved
				_clamp_pan()
			queue_redraw()
			accept_event()

	func _on_harvested(kind: String, plot: int, _amount: int) -> void:
		var c := _centre("%s:%d" % [kind, plot])
		for k in 4:
			_flyers.append({"kind": kind, "from": c + Vector2(randf_range(-30, 30), randf_range(-20, 10)), "t": -k * 0.07})
		Juice.sparkle_burst(self, c - pan, 6, 60.0, 36.0)

	func _on_planted(kind: String, plot: int) -> void:
		_pops["%s:%d" % [kind, plot]] = 0.0

	func _on_sold(kind: String, _units: int, earned: int) -> void:
		if is_visible_in_tree():
			_floats.append({"kind": kind, "text": "+%d" % earned, "t": 0.0})

	func _process(delta: float) -> void:
		_time += delta
		for list in [_flyers, _floats]:
			for f in list:
				f["t"] += delta
		_flyers = _flyers.filter(func(f): return f["t"] < 0.65)
		_floats = _floats.filter(func(f): return f["t"] < 1.4)
		for d in [_pops, _bounce]:
			for k in d.keys():
				d[k] += delta
				if d[k] > 0.5:
					d.erase(k)
		queue_redraw()

	# --- drawing ---

	func _diamond(corner: Vector2, span: Vector2) -> PackedVector2Array:
		return PackedVector2Array([iso(corner), iso(corner + Vector2(span.x, 0)), iso(corner + span), iso(corner + Vector2(0, span.y))])

	func _draw() -> void:
		if _font == null:
			_font = get_theme_default_font()
		draw_set_transform(-pan, 0.0, Vector2.ONE)
		_draw_ground()
		for id in _draw_order():
			if _dragging and id == _press_item:
				continue
			_draw_item(id, _centre(id), 1.0)
		if _dragging:
			var corner := _drag_cell - _drag_grab
			var c := Vector2i(roundi(corner.x), roundi(corner.y))
			var span := Vector2(GameState.farm_item_size(_press_item))
			var ok := GameState.farm_cell_free(_press_item, c)
			var shape := _diamond(Vector2(c), span)
			draw_colored_polygon(shape, Color(0.3, 0.9, 0.3, 0.4) if ok else Color(0.95, 0.25, 0.2, 0.4))
			draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 1, 1, 0.85), 4.0)
			_draw_item(_press_item, iso(corner + span / 2.0) - Vector2(0, 20), 0.85)
		for f in _flyers:
			if f["t"] < 0.0:
				continue
			var t := clampf(float(f["t"]) / 0.65, 0.0, 1.0)
			var target := _centre(str(f["kind"]) + ":home") - Vector2(0, cell_h() * 0.5)
			var p: Vector2 = f["from"].lerp(target, t) - Vector2(0, sin(t * PI) * 100.0)
			var crop := GameData.texture(str(GameState.land_data(str(f["kind"])).get("crop", "")))
			if crop:
				var side := cell * 0.42 * (1.0 - t * 0.3)
				draw_texture_rect(crop, Rect2(p - Vector2(side, side) / 2.0, Vector2(side, side)), false)
		for f in _floats:
			var t := float(f["t"]) / 1.4
			var home := _centre(str(f["kind"]) + ":home")
			var at := home + Vector2(-20, -cell_h() * 1.4 - t * 80.0)
			FarmLandScript.draw_cash(self, at + Vector2(-50, -32), 30.0, Color(1, 1, 1, 1.0 - t))
			draw_string(_font, at, f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 42, Color(0.12, 0.45, 0.18, 1.0 - t))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	func _is_path(x: int, y: int) -> bool:
		return x == 7 or y % 5 == 0

	func _draw_ground() -> void:
		var m := GameState.farm_map_size()
		# grass tiles from the back to the front, so each covers the sides of the one behind
		var side := cell / ART_DIAMOND
		for d in range(m.x + m.y - 1):
			for x in range(maxi(0, d - m.y + 1), mini(m.x, d + 1)):
				var y := d - x
				var centre := iso(Vector2(x + 0.5, y + 0.5))
				if _grass:
					var tint := Color(1, 1, 1) if (x + y) % 2 == 0 else Color(0.96, 0.99, 0.94)
					var s2 := side * 1.04   # a little overlap hides the seams
					draw_texture_rect(_grass, Rect2(centre - Vector2(s2 / 2.0, s2 * 120.0 / 256.0), Vector2(s2, s2)), false, tint)
				else:
					draw_colored_polygon(_diamond(Vector2(x, y), Vector2.ONE), Color("8fc95c"))
		# dirt paths between the lands
		for y in m.y:
			for x in m.x:
				if _is_path(x, y):
					draw_colored_polygon(_diamond(Vector2(x - 0.02, y - 0.02), Vector2(1.04, 1.04)), Color("d9b783"))
					for k in 3:   # a few pebbles
						var p := iso(Vector2(x + 0.25 + 0.25 * k, y + fmod(0.3 + k * 0.37, 1.0)))
						draw_circle(p, 4.0, Color(0.7, 0.55, 0.36, 0.7))
		# a wooden fence along the back two edges and posts on the front two
		var rail := Color("8a5f37")
		var post := Color("b88a5a")
		var top := iso(Vector2.ZERO)
		var right := iso(Vector2(m.x, 0))
		var left := iso(Vector2(0, m.y))
		for edge in [[top, right], [top, left]]:
			var a: Vector2 = edge[0] - Vector2(0, 26)
			var b: Vector2 = edge[1] - Vector2(0, 26)
			draw_line(a, b, rail, 6.0)
			draw_line(a + Vector2(0, 16), b + Vector2(0, 16), rail, 6.0)
			var steps := int(a.distance_to(b) / (cell * 0.4))
			for k in steps + 1:
				var p := a.lerp(b, float(k) / maxf(1.0, steps))
				draw_rect(Rect2(p - Vector2(5, 14), Vector2(10, 44)), post)
		if screen and screen.move_mode:
			for cx in range(m.x + 1):
				draw_line(iso(Vector2(cx, 0)), iso(Vector2(cx, m.y)), Color(1, 1, 1, 0.55), 3.0)
			for cy in range(m.y + 1):
				draw_line(iso(Vector2(0, cy)), iso(Vector2(m.x, cy)), Color(1, 1, 1, 0.55), 3.0)

	func _draw_item(id: String, centre: Vector2, alpha: float) -> void:
		var kind := GameState.farm_item_kind(id)
		var plot := GameState.farm_item_plot(id)
		var span := Vector2(GameState.farm_item_size(id))
		var scale := 1.0
		if _pops.has(id):
			var t: float = _pops[id] / 0.5
			scale = 0.5 + 0.5 * minf(1.0, t * 2.0) + sin(t * PI) * 0.15
		if _bounce.has(id):
			centre.x += sin(float(_bounce[id]) * 40.0) * 10.0 * (1.0 - float(_bounce[id]) * 2.0)
		var width := (span.x + span.y) / 2.0 * cell   # the diamond's width on screen
		if plot < 0:
			_draw_stand(kind, centre, width, alpha, scale)
		else:
			_draw_field(kind, plot, centre, width, alpha, scale)

	func _art(kind: String, key: String) -> Texture2D:
		return FarmLandScript.art_texture(str(GameState.land_data(kind).get("art", {}).get(key, "")))

	## Draws a 256 px farm picture with its ground diamond on `centre`, the diamond
	## `width` wide, swaying by `angle` and scaled by `scale_by` from its foot.
	func _sprite(tex: Texture2D, centre: Vector2, width: float, angle := 0.0, scale_by := 1.0, tint := Color.WHITE) -> void:
		var side := width / ART_DIAMOND
		var foot := centre + Vector2(0, side * (1.0 - ART_CENTRE))
		draw_set_transform(foot - pan, angle, Vector2.ONE * scale_by)
		draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side), Vector2(side, side)), false, tint)
		draw_set_transform(-pan, 0.0, Vector2.ONE)

	func _draw_field(kind: String, plot: int, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var data := GameState.land_data(kind)
		var art: Dictionary = data.get("art", {})
		var state := GameState.field_state(kind, plot)
		var white := Color(1, 1, 1, alpha)
		var empty := _art(kind, "empty")
		var grow: Array = art.get("grow", [])
		var same := grow.size() > 0 and str(grow[0]) == str(art.get("empty", ""))   # a pond is its own picture
		if empty and (state == "empty" or not same):
			_sprite(empty, centre, width, 0.0, 1.0, white)
		elif empty == null:
			draw_colored_polygon(PackedVector2Array([centre + Vector2(0, -width * ISO / 2.0), centre + Vector2(width / 2.0, 0),
					centre + Vector2(0, width * ISO / 2.0), centre + Vector2(-width / 2.0, 0)]), Color(0.42, 0.27, 0.16, alpha))
		match state:
			"empty":
				# a plus and the seed price: tap to plant
				var c := centre + Vector2(0, -6)
				draw_circle(c, cell * 0.22, Color(1, 1, 1, 0.65 * alpha))
				draw_line(c + Vector2(-cell * 0.12, 0), c + Vector2(cell * 0.12, 0), Color("4a2c1a"), 7.0)
				draw_line(c + Vector2(0, -cell * 0.12), c + Vector2(0, cell * 0.12), Color("4a2c1a"), 7.0)
				FarmLandScript.draw_cash(self, c + Vector2(-46, cell * 0.24), 24.0, white)
				draw_string(_font, c + Vector2(-6, cell * 0.24 + 22), str(GameState.seed_price(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color(0.29, 0.17, 0.1, alpha))
			"growing":
				var p := GameState.field_progress(kind, plot)
				var tex: Texture2D = null
				if not grow.is_empty():
					tex = FarmLandScript.art_texture(str(grow[mini(grow.size() - 1, int(p * grow.size()))]))
				if tex:
					var sway := 0.0 if same else sin(_time * 2.2 + plot) * 0.035
					_sprite(tex, centre, width * (1.0 if same else 0.9 + 0.1 * p), sway, scale, white)
				var bar := Rect2(centre + Vector2(-width * 0.28, width * ISO * 0.32), Vector2(width * 0.56, 12))
				draw_rect(bar.grow(2), Color(0.2, 0.12, 0.06, 0.6 * alpha))
				draw_rect(Rect2(bar.position, Vector2(bar.size.x * p, bar.size.y)), Color(0.95, 0.76, 0.23, alpha))
			"ripe":
				draw_circle(centre, width * 0.3, Color(1.0, 0.92, 0.5, (0.22 + 0.12 * sin(_time * 3.0)) * alpha))
				var tex := _art(kind, "ripe")
				var crop := GameData.texture(str(data.get("crop", "")))
				if tex == null:
					tex = crop
				if tex:
					_sprite(tex, centre, width, sin(_time * 3.0 + plot) * 0.03, 1.0, white)
				if crop:   # the crop bobs over it: ready to collect
					var bob := sin(_time * 4.0 + plot) * 8.0
					var s2 := cell * 0.5
					var at := centre + Vector2(0, -width * 0.62 + bob)
					draw_circle(at, s2 * 0.56, Color(1, 1, 1, 0.9 * alpha))
					draw_arc(at, s2 * 0.56, 0, TAU, 24, Color(0.95, 0.75, 0.25, alpha), 4.0)
					draw_texture_rect(crop, Rect2(at - Vector2(s2, s2) / 2.0, Vector2(s2, s2)), false, white)

	func _draw_stand(kind: String, centre: Vector2, width: float, alpha: float, scale: float) -> void:
		var white := Color(1, 1, 1, alpha)
		var decor := _art(kind, "decor")
		if decor:   # the barn or coop behind its crate
			_sprite(decor, centre + Vector2(-width * 0.1, -width * ISO * 0.12), width * 1.05, 0.0, scale, white)
		var stock := GameState.land_stock(kind)
		var cap := maxi(1, GameState.stock_cap(kind))
		var full := float(stock) / float(cap)
		var crate := FarmLandScript.art_texture("farm/crate_full" if stock > 0 else "farm/crate_empty")
		var shake := 0.0
		for f in _floats:
			if f["kind"] == kind:
				shake = sin(float(f["t"]) * 40.0) * 4.0 * maxf(0.0, 1.0 - float(f["t"]) * 3.0)
		var crate_at := centre + (Vector2(width * 0.2, width * ISO * 0.12) if decor else Vector2.ZERO) + Vector2(shake, 0)
		if crate:
			_sprite(crate, crate_at, width * (0.6 if decor else 0.85), 0.0, scale, white)
		# which crop it holds, on a disc, and how full it is
		var crop := GameData.texture(str(GameState.land_data(kind).get("crop", "")))
		var disc := centre + Vector2(width * 0.3, -width * 0.55)
		draw_circle(disc, cell * 0.26, Color(1, 0.97, 0.92, alpha))
		draw_arc(disc, cell * 0.26, 0, TAU, 24, Color(0.9, 0.66, 0.23, alpha), 4.0)
		if crop:
			var cs := cell * 0.4
			draw_texture_rect(crop, Rect2(disc - Vector2(cs, cs) / 2.0, Vector2(cs, cs)), false, white)
		var bar := Rect2(centre + Vector2(-width * 0.3, width * ISO * 0.36), Vector2(width * 0.6, 16))
		draw_rect(bar.grow(3), Color(0.25, 0.15, 0.08, 0.75 * alpha))
		var fill := Color("4fae6a") if full >= 0.5 else (Color("f3b63f") if full > 0.0 else Color("c9584a"))
		fill.a = alpha
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * full, bar.size.y)), fill)
		# a truck drives off down-left with what sold
		var truck := FarmLandScript.art_texture("farm/truck")
		if truck:
			for f in _floats:
				if f["kind"] != kind:
					continue
				var t := float(f["t"]) / 1.4
				var tw := cell * 1.1
				var p := centre + Vector2(-width * 0.3, width * ISO * 0.3) + Vector2(-cell * 2.0, cell_h() * 2.0) * t * t
				draw_texture_rect(truck, Rect2(p - Vector2(tw / 2.0, tw * 0.8), Vector2(tw, tw)), false, Color(1, 1, 1, alpha * (1.0 - t)))
