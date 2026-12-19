extends Control
## A dock slot that shows one page at a time (one shop, or one station).
## Swipe up or down on it to bring the next or previous page in; dots on the
## right show how many there are and which one is showing. With one page it is
## just that page, with no dots and no swiping.

signal page_changed(index: int)

const SWIPE_DISTANCE := 40.0   # how far a press must travel up or down to count as a swipe
const RAIL := 30.0             # width of the dot rail beside the pages
const SLIDE_TIME := 0.22

var pages: Array = []
var current := 0
var expand := false            # stations fill the spare width; shops keep their own width
var locked := false            # no swiping (the first-sale guide keeps one page showing)

var _rail: Control
var _press_at := Vector2.ZERO
var _pressing := false
var _swiped := false
var _sliding := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	_rail = Control.new()
	_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rail.draw.connect(_draw_rail)
	add_child(_rail)


func add_page(page: Control) -> void:
	pages.append(page)
	add_child(page)
	move_child(_rail, -1)
	page.visible = pages.size() - 1 == current
	if expand:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	update_minimum_size()
	_layout()


func _get_minimum_size() -> Vector2:
	var need := Vector2.ZERO
	for page in pages:
		var m: Vector2 = page.get_combined_minimum_size()
		need.x = maxf(need.x, m.x)
		need.y = maxf(need.y, m.y)
	if pages.size() > 1:
		need.x += RAIL
	return need


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _page_rect() -> Rect2:
	var width := size.x - (RAIL if pages.size() > 1 else 0.0)
	return Rect2(Vector2.ZERO, Vector2(width, size.y))


func _layout() -> void:
	var r := _page_rect()
	for page in pages:
		page.size = r.size
		if not _sliding:
			page.position = r.position
	_rail.position = Vector2(r.end.x, 0)
	_rail.size = Vector2(RAIL if pages.size() > 1 else 0.0, size.y)
	_rail.visible = pages.size() > 1
	_rail.queue_redraw()


func _draw_rail() -> void:
	var gap := 26.0
	var top := size.y / 2.0 - gap * (pages.size() - 1) / 2.0
	var x := RAIL / 2.0 + 3.0
	# A soft dark pill behind the dots so they read on the stones.
	var pill_top := top - 52.0
	var pill_h := gap * (pages.size() - 1) + 104.0
	_rail.draw_rect(Rect2(x - 12.0, pill_top + 12.0, 24.0, pill_h - 24.0), Color(0.23, 0.12, 0.23, 0.45))
	_rail.draw_circle(Vector2(x, pill_top + 12.0), 12.0, Color(0.23, 0.12, 0.23, 0.45))
	_rail.draw_circle(Vector2(x, pill_top + pill_h - 12.0), 12.0, Color(0.23, 0.12, 0.23, 0.45))
	# Small chevrons above and below say "swipe up or down".
	var up := top - 32.0
	var down := top + gap * (pages.size() - 1) + 32.0
	var chevron := Color(1, 1, 1, 0.9)
	_rail.draw_polyline(PackedVector2Array([Vector2(x - 7, up + 4), Vector2(x, up - 3), Vector2(x + 7, up + 4)]), chevron, 4.0, true)
	_rail.draw_polyline(PackedVector2Array([Vector2(x - 7, down - 4), Vector2(x, down + 3), Vector2(x + 7, down - 4)]), chevron, 4.0, true)
	for k in pages.size():
		var at := Vector2(x, top + gap * k)
		_rail.draw_circle(at, 8.0 if k == current else 6.0, Color.WHITE if k == current else Color(1, 1, 1, 0.5))


## Shows page index. dir 1 slides the new page in from below, -1 from above.
func show_page(index: int, dir := 1, animate := true) -> void:
	if pages.is_empty():
		return
	index = posmod(index, pages.size())
	if index == current:
		return
	var old: Control = pages[current]
	var new: Control = pages[index]
	current = index
	if old.has_method("cancel_press"):
		old.cancel_press()
	var r := _page_rect()
	new.visible = true
	if animate and is_inside_tree():
		_sliding = true
		clip_contents = true   # only while sliding, so badges can stick out the rest of the time
		new.position = r.position + Vector2(0, r.size.y * dir)
		var tween := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(old, "position", r.position - Vector2(0, r.size.y * dir), SLIDE_TIME)
		tween.tween_property(new, "position", r.position, SLIDE_TIME)
		tween.chain().tween_callback(func():
			_sliding = false
			clip_contents = false
			if pages[current] != old:
				old.visible = false
			_layout())
	else:
		old.visible = false
		new.position = r.position
	_rail.queue_redraw()
	page_changed.emit(current)


## Watches presses that start on this slot. Once one travels far enough up or
## down it becomes a swipe: the page changes and the rest of that press is kept
## from the page, so it is not also taken as a tap.
func _input(event: InputEvent) -> void:
	if pages.size() < 2 or locked or not is_visible_in_tree():
		_pressing = false
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressing = get_global_rect().has_point(event.position)
			_swiped = false
			_press_at = event.position
		elif _pressing:
			_pressing = false
			if _swiped:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _pressing:
		if _swiped:
			get_viewport().set_input_as_handled()
			return
		var moved: Vector2 = event.position - _press_at
		if absf(moved.y) >= SWIPE_DISTANCE and absf(moved.y) > absf(moved.x):
			_swiped = true
			# Swiping up brings the next page up from below.
			var dir := 1 if moved.y < 0.0 else -1
			show_page(current + dir, dir)
			get_viewport().set_input_as_handled()
