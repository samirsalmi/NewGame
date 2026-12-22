extends Control
## The stall slot in the dock: one stall shown at a time. Swipe it left or
## right to change the kind of stall (fruit, vegetables, dairy ...), and up or
## down to move between your copies of that kind. Dots under it show the
## kinds, and dots on its right side the copies of the kind showing.

signal page_changed

const ShopTileScript := preload("res://scripts/shop_tile.gd")
const SWIPE_DISTANCE := 36.0   # how far a press must travel to count as a swipe
const TAP_SLOP := 14.0         # a press that moves further than this is never a tap
const RAIL := 34.0             # width of the copy dots beside the stall
const STRIP := 46.0            # height of the kind dots under the stall (tap its arrows too)
const SLIDE_TIME := 0.22

var tiles: Array = []          # every ShopTile, in GameState.placed_stalls() order
var kinds: Array = []          # stall kinds, in order
var kind_index := 0
var copy_index: Dictionary = {}  # kind -> which copy is showing
var locked := false            # no swiping (the first-sale guide keeps one stall showing)
var info_target: Callable      # called with a stall uid on a long press

var _rail: Control
var _strip: Control
var _press_at := Vector2.ZERO
var _pressing := false
var _swiped := false
var _moved := false
var _sliding := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.draw.connect(_draw_rail)
	add_child(_rail)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.draw.connect(_draw_strip)
	add_child(_strip)


## Builds a tile for every stall the player owns, keeping the kind and copy
## that were showing where they still exist.
func rebuild() -> void:
	var showing := current_uid()
	for tile in tiles:
		tile.queue_free()
	tiles = []
	kinds = GameState.stall_kinds()
	for s in GameState.placed_stalls():
		var tile := ShopTileScript.new()
		tile.setup(int(s["uid"]))
		if info_target.is_valid():
			tile.info_requested.connect(info_target)
		add_child(tile)
		tiles.append(tile)
	move_child(_rail, -1)
	move_child(_strip, -1)
	kind_index = clampi(kind_index, 0, maxi(0, kinds.size() - 1))
	for kind in copy_index.keys():
		if not kinds.has(kind):
			copy_index.erase(kind)
	if showing >= 0:
		show_uid(showing, false)
	_layout()
	update_minimum_size()


func copies(kind: String) -> Array:
	return tiles.filter(func(t): return t.kind == kind)


func current_kind() -> String:
	return kinds[kind_index] if kind_index < kinds.size() else ""


func current_tile() -> Control:
	var list := copies(current_kind())
	if list.is_empty():
		return null
	return list[clampi(int(copy_index.get(current_kind(), 0)), 0, list.size() - 1)]


func current_uid() -> int:
	var tile := current_tile()
	return tile.uid if tile else -1


func refresh() -> void:
	for tile in tiles:
		tile.refresh()


func _get_minimum_size() -> Vector2:
	var need := Vector2(236, 288)
	for tile in tiles:
		var m: Vector2 = tile.get_combined_minimum_size()
		need = need.max(m)
	return need + Vector2(RAIL, STRIP)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _page_rect() -> Rect2:
	return Rect2(Vector2.ZERO, Vector2(size.x - RAIL, size.y - STRIP))


func _layout() -> void:
	var r := _page_rect()
	var showing := current_tile()
	for tile in tiles:
		tile.size = r.size
		if not _sliding:
			tile.position = r.position
			tile.visible = tile == showing
	_rail.position = Vector2(r.end.x, 0)
	_rail.size = Vector2(RAIL, r.size.y)
	_strip.position = Vector2(0, r.end.y)
	_strip.size = Vector2(r.size.x, STRIP)
	_rail.queue_redraw()
	_strip.queue_redraw()


func _draw_rail() -> void:
	var count := copies(current_kind()).size()
	if count < 2:
		return
	var gap := 26.0
	var top := _rail.size.y / 2.0 - gap * (count - 1) / 2.0
	var x := RAIL / 2.0 + 3.0
	var pill_top := top - 52.0
	var pill_h := gap * (count - 1) + 104.0
	var shade := Color(0.23, 0.12, 0.23, 0.45)
	_rail.draw_rect(Rect2(x - 12.0, pill_top + 12.0, 24.0, pill_h - 24.0), shade)
	_rail.draw_circle(Vector2(x, pill_top + 12.0), 12.0, shade)
	_rail.draw_circle(Vector2(x, pill_top + pill_h - 12.0), 12.0, shade)
	var up := top - 32.0
	var down := top + gap * (count - 1) + 32.0
	var chevron := Color(1, 1, 1, 0.9)
	_rail.draw_polyline(PackedVector2Array([Vector2(x - 7, up + 4), Vector2(x, up - 3), Vector2(x + 7, up + 4)]), chevron, 4.0, true)
	_rail.draw_polyline(PackedVector2Array([Vector2(x - 7, down - 4), Vector2(x, down + 3), Vector2(x + 7, down - 4)]), chevron, 4.0, true)
	var current := int(copy_index.get(current_kind(), 0))
	for k in count:
		_rail.draw_circle(Vector2(x, top + gap * k), 8.0 if k == current else 6.0, Color.WHITE if k == current else Color(1, 1, 1, 0.5))


func _draw_strip() -> void:
	if kinds.size() < 2:
		return
	var gap := 24.0
	var y := STRIP / 2.0 + 2.0
	var left := _strip.size.x / 2.0 - gap * (kinds.size() - 1) / 2.0
	var shade := Color(0.23, 0.12, 0.23, 0.45)
	var width := maxf(gap * (kinds.size() - 1) + 110.0, _strip.size.x - 8.0)
	var start := _strip.size.x / 2.0 - width / 2.0
	_strip.draw_rect(Rect2(start + 17.0, y - 17.0, width - 34.0, 34.0), shade)
	_strip.draw_circle(Vector2(start + 17.0, y), 17.0, shade)
	_strip.draw_circle(Vector2(start + width - 17.0, y), 17.0, shade)
	var chevron := Color(1, 1, 1, 0.95)
	var l := start + 22.0
	var r := start + width - 22.0
	_strip.draw_polyline(PackedVector2Array([Vector2(l + 7, y - 11), Vector2(l - 3, y), Vector2(l + 7, y + 11)]), chevron, 5.0, true)
	_strip.draw_polyline(PackedVector2Array([Vector2(r - 7, y - 11), Vector2(r + 3, y), Vector2(r - 7, y + 11)]), chevron, 5.0, true)
	for k in kinds.size():
		_strip.draw_circle(Vector2(left + gap * k, y), 7.0 if k == kind_index else 5.0, Color.WHITE if k == kind_index else Color(1, 1, 1, 0.5))


## A tap on the arrows under the stall moves to the next or last kind.
func _tap_strip(at: Vector2) -> void:
	if kinds.size() < 2:
		return
	var local := at - _strip.get_global_rect().position
	if local.y < 0.0 or local.y > STRIP or local.x < 0.0 or local.x > _strip.size.x:
		return
	if local.x < _strip.size.x * 0.4:
		show_kind(kind_index - 1, -1)
	elif local.x > _strip.size.x * 0.6:
		show_kind(kind_index + 1, 1)


## Shows another kind of stall: dir 1 slides it in from the right, -1 from the left.
func show_kind(index: int, dir := 1, animate := true) -> void:
	if kinds.is_empty():
		return
	index = posmod(index, kinds.size())
	if index == kind_index:
		return
	var old := current_tile()
	kind_index = index
	if animate:
		Sfx.play("flip", 1.0 if dir > 0 else 0.93)
	_slide(old, current_tile(), Vector2(dir, 0), animate)


## Shows another copy of the kind showing: dir 1 slides it up from below.
func show_copy(index: int, dir := 1, animate := true) -> void:
	var list := copies(current_kind())
	if list.size() < 2:
		return
	index = posmod(index, list.size())
	if index == int(copy_index.get(current_kind(), 0)):
		return
	var old := current_tile()
	copy_index[current_kind()] = index
	if animate:
		Sfx.play("flip", 1.18 if dir > 0 else 1.1)   # up and down sit a little higher than sideways
	_slide(old, current_tile(), Vector2(0, dir), animate)


## Shows a stall by its uid, at once.
func show_uid(uid: int, animate := false) -> void:
	for tile in tiles:
		if tile.uid == uid:
			var old := current_tile()
			kind_index = kinds.find(tile.kind)
			copy_index[tile.kind] = copies(tile.kind).find(tile)
			_slide(old, tile, Vector2(1, 0), animate)
			return


## Shows the first stall of a kind, at once.
func show_kind_id(kind: String) -> void:
	var at := kinds.find(kind)
	if at >= 0 and at != kind_index:
		show_kind(at, 1, false)


func _slide(old: Control, new: Control, dir: Vector2, animate: bool) -> void:
	_rail.queue_redraw()
	_strip.queue_redraw()
	page_changed.emit()
	if new == null or old == new:
		_layout()
		return
	if old and old.has_method("cancel_press"):
		old.cancel_press()
	var r := _page_rect()
	new.visible = true
	if animate and is_inside_tree() and old:
		_sliding = true
		clip_contents = true   # only while sliding, so badges can stick out the rest of the time
		new.position = r.position + r.size * dir
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(old, "position", r.position - r.size * dir, SLIDE_TIME)
		tween.tween_property(new, "position", r.position, SLIDE_TIME)
		tween.chain().tween_callback(func():
			_sliding = false
			clip_contents = false
			_layout())
	else:
		_layout()


## Watches presses that start on the stall. Once one travels far enough it
## becomes a swipe: sideways for the kind, up or down for the copy, and the
## rest of that press is kept from the stall, so it is not also taken as a tap.
func _input(event: InputEvent) -> void:
	if locked or not is_visible_in_tree():
		_pressing = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = get_global_rect().has_point(event.position)
			_swiped = false
			_moved = false
			_press_at = event.position
		elif _pressing:
			_pressing = false
			if _swiped or _moved:
				get_viewport().set_input_as_handled()
			if not _swiped and not _moved:
				_tap_strip(event.position)
	elif event is InputEventMouseMotion and _pressing:
		if _swiped:
			get_viewport().set_input_as_handled()
			return
		var moved: Vector2 = event.position - _press_at
		if moved.length() > TAP_SLOP and not _moved:
			# Moving at all means a swipe was meant: never take an item out.
			_moved = true
			for tile in tiles:
				tile.cancel_press()
		if absf(moved.x) >= SWIPE_DISTANCE and absf(moved.x) > absf(moved.y) and kinds.size() > 1:
			_swiped = true
			# Swiping left brings the next kind in from the right.
			var dir := 1 if moved.x < 0.0 else -1
			show_kind(kind_index + dir, dir)
			get_viewport().set_input_as_handled()
		elif absf(moved.y) >= SWIPE_DISTANCE and absf(moved.y) > absf(moved.x) and copies(current_kind()).size() > 1:
			_swiped = true
			var dir := 1 if moved.y < 0.0 else -1
			show_copy(int(copy_index.get(current_kind(), 0)) + dir, dir)
			get_viewport().set_input_as_handled()
