extends Control
## The station grid in the middle of the dock: machines in 5 columns, one
## row (page) at a time. More rows are bought in the market; swipe up or down
## anywhere on the grid to change row (press and hold a station to pick it up). A page's dot shines
## when a machine on it has finished.

signal opened(uid: int)

const MachineTileScript := preload("res://scripts/machine_tile.gd")
const SWIPE_DISTANCE := 40.0
const RAIL := 30.0
const SLIDE_TIME := 0.22
const EDGE := 34.0          # how close to the top or bottom edge a carried station turns the rows
const EDGE_WAIT := 0.55     # how long it rests there first

var page := 0
var tiles: Array = []          # MachineTile for each slot of the page showing
var locked := false            # no page swiping (the first-sale guide)

var _grid: GridContainer
var _rail: Control
var _press_at := Vector2.ZERO
var _pressing := false
var _swiped := false
var _edge_wait := 0.0
var _time := 0.0


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_PASS
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	add_child(_grid)
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.draw.connect(_draw_rail)
	add_child(_rail)


func _ready() -> void:
	_grid.columns = int(GameState.rule("grid_columns", 5))
	for k in GameState.slots_per_page():
		var tile := MachineTileScript.new()
		tile.opened.connect(func(uid: int): opened.emit(uid))
		_grid.add_child(tile)
		tiles.append(tile)
	show_page(page, 0, false)


func _get_minimum_size() -> Vector2:
	return _grid.get_combined_minimum_size() + Vector2(_rail_width(), 0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _rail_width() -> float:
	return RAIL if GameState.pages > 1 else 0.0


func _layout() -> void:
	_grid.position = Vector2.ZERO
	_grid.size = Vector2(size.x - _rail_width(), size.y)
	_rail.position = Vector2(size.x - _rail_width(), 0)
	_rail.size = Vector2(_rail_width(), size.y)
	_rail.queue_redraw()


## The tile showing a machine, or null when it is on another page or spare.
func tile_of(uid: int) -> Control:
	for tile in tiles:
		if tile.uid == uid:
			return tile
	return null


## Shows the page that holds a machine.
func show_machine(uid: int) -> void:
	var m := GameState.machine(uid)
	if not m.is_empty() and int(m["slot"]) >= 0:
		show_page(int(m["slot"]) / GameState.slots_per_page(), 0, false)


func show_page(index: int, dir := 1, animate := true) -> void:
	index = clampi(index, 0, GameState.pages - 1)
	var changed := index != page
	page = index
	for k in tiles.size():
		tiles[k].slot = page * GameState.slots_per_page() + k
	refresh()
	if changed and animate and is_inside_tree():
		Sfx.play("flip", 0.8 if dir > 0 else 0.74)   # heavier than the stalls
		_grid.position = Vector2(0, size.y * dir)
		create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
				.tween_property(_grid, "position", Vector2.ZERO, SLIDE_TIME)


func refresh() -> void:
	if _rail.size.x != _rail_width():
		_layout()
	if page >= GameState.pages:
		show_page(GameState.pages - 1, 0, false)
		return
	for tile in tiles:
		tile.refresh()
	_rail.queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	# A dish waiting in a station on another row makes the rail pulse, so it
	# redraws every frame then.
	if GameState.pages > 1 and (_done_elsewhere() or Engine.get_process_frames() % 30 == 0):
		_rail.queue_redraw()
	# A carried station resting on an edge turns the rows after a moment.
	var dir := _edge_dir() if GameState.pages > 1 and get_viewport().gui_is_dragging() else 0
	if dir == 0:
		_edge_wait = 0.0
		return
	_edge_wait += delta
	if _edge_wait >= EDGE_WAIT:
		_edge_wait = 0.0
		show_page(posmod(page + dir, GameState.pages), dir)


func _draw_rail() -> void:
	var count := GameState.pages
	if count < 2:
		return
	var gap := 26.0
	var top := _rail.size.y / 2.0 - gap * (count - 1) / 2.0
	var x := RAIL / 2.0
	var shade := Color(0.23, 0.12, 0.23, 0.45)
	var pill_top := top - 52.0
	var pill_h := gap * (count - 1) + 104.0
	_rail.draw_rect(Rect2(x - 12.0, pill_top + 12.0, 24.0, pill_h - 24.0), shade)
	_rail.draw_circle(Vector2(x, pill_top + 12.0), 12.0, shade)
	_rail.draw_circle(Vector2(x, pill_top + pill_h - 12.0), 12.0, shade)
	var up := top - 32.0
	var down := top + gap * (count - 1) + 32.0
	var chevron := Color(1, 1, 1, 0.9)
	# A finished dish on another row: the arrow pointing to it blinks gold and
	# grows, and that row's dot pulses with a glow.
	var pulse := 0.5 + 0.5 * sin(_time * 6.0)
	var toward := _done_direction()
	var gold := Color("ffcf3a")
	for d in [-1, 1]:
		var y: float = up if d < 0 else down
		var lit: bool = toward == d
		var w := 7.0 + (3.0 * pulse if lit else 0.0)
		if lit:
			_rail.draw_circle(Vector2(x, y), 14.0 + 3.0 * pulse, Color(gold, 0.35 + 0.35 * pulse))
		var tip := -3.0 - (2.0 * pulse if lit else 0.0)
		var pts := PackedVector2Array([Vector2(x - w, y - d * 4.0), Vector2(x, y - d * tip), Vector2(x + w, y - d * 4.0)]) if d > 0 \
				else PackedVector2Array([Vector2(x - w, y + 4.0), Vector2(x, y + tip), Vector2(x + w, y + 4.0)])
		_rail.draw_polyline(pts, gold.lerp(Color.WHITE, 1.0 - pulse) if lit else chevron, 4.0 if not lit else 5.0, true)
	for k in count:
		var at := Vector2(x, top + gap * k)
		var colour := Color.WHITE if k == page else Color(1, 1, 1, 0.5)
		var radius := 8.0 if k == page else 6.0
		if k != page and _page_done(k):
			colour = gold
			radius = 7.0 + 3.0 * pulse
			_rail.draw_circle(at, radius + 5.0, Color(gold, 0.3 * pulse))
		_rail.draw_circle(at, radius, colour)


## Whether a station on a row not showing holds a finished dish.
func _done_elsewhere() -> bool:
	for k in GameState.pages:
		if k != page and _page_done(k):
			return true
	return false


## Which way (-1 up, 1 down, 0 none) the nearest row with a finished dish lies;
## the rows wrap round, so the shorter way.
func _done_direction() -> int:
	var count := GameState.pages
	for step in range(1, count):
		if _page_done(posmod(page + step, count)):
			return 1
		if _page_done(posmod(page - step, count)):
			return -1
	return 0


func _page_done(index: int) -> bool:
	var per := GameState.slots_per_page()
	for m in GameState.machines:
		if int(m["slot"]) / per == index and int(m["slot"]) >= 0 and GameState.machine_done(m):
			return true
	return false


## A quick press anywhere on the grid that travels up or down changes the
## row, also over a station (holding a station first picks it up instead).
## While a station is carried, resting it on the grid's top or bottom edge,
## or on the dots, turns to the next row so it can be dropped there.
func _input(event: InputEvent) -> void:
	if GameState.pages < 2 or locked or not is_visible_in_tree():
		_pressing = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = get_global_rect().has_point(event.position) and not _picking_up()
			_swiped = false
			_press_at = event.position
		elif _pressing:
			_pressing = false
			if _swiped:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pressing:
		if _swiped:
			return
		if _picking_up() or get_viewport().gui_is_dragging():
			_pressing = false
			return
		var moved: Vector2 = event.position - _press_at
		if absf(moved.y) >= SWIPE_DISTANCE and absf(moved.y) > absf(moved.x):
			_swiped = true
			for tile in tiles:
				tile.cancel_hold()
			var dir := 1 if moved.y < 0.0 else -1
			show_page(posmod(page + dir, GameState.pages), dir)
			get_viewport().set_input_as_handled()


## A station is being held long enough to pick it up.
func _picking_up() -> bool:
	for tile in tiles:
		if tile.uid >= 0 and tile.held_to_pick():
			return true
	return false


## Which way a carried station asks to turn the rows: -1 up, 1 down, 0 none.
func _edge_dir() -> int:
	var data: Variant = get_viewport().gui_get_drag_data()
	if not (data is Dictionary and data.get("type") == "machine"):
		return 0
	var at := get_global_mouse_position()
	var r := get_global_rect()
	if at.x < r.position.x or at.x > r.end.x or at.y < r.position.y - EDGE or at.y > r.end.y + EDGE:
		return 0
	var on_rail := at.x >= r.end.x - _rail_width()
	if at.y < r.position.y + EDGE or (on_rail and at.y < r.position.y + r.size.y / 2.0):
		return -1
	if at.y > r.end.y - EDGE or on_rail:
		return 1
	return 0


func _on_machine(point: Vector2) -> bool:
	for tile in tiles:
		if tile.uid >= 0 and tile.get_global_rect().has_point(point):
			return true
	return false
