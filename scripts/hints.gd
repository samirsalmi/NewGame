extends Control
## Light help for a new player's first minutes, after the first-sale guide.
##
## Once the guide is done, a small "Your turn" card asks the player to make an
## order on their own (the "own_order" lesson, finished by their next sale).
## Until level 3, whenever nobody has touched the screen for a while, a
## bouncing arrow or a sliding fingertip shows one useful next move: serve a
## customer whose order is on the board, collect or start a station, put an
## item into the station its recipe needs, merge two items into one an order
## needs, or tap (or swipe to) the stall that sells it. Nothing is dimmed and
## every tap goes through; the hint goes away on the next touch.
## "No hints" on the card turns this off for good.

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")

const BROWN := Color("4a2c1a")
const HONEY := Color("c98a4b")
const SOFT := Color("8a6a4f")
const GOLD := Color("ffcf3a")
const IDLE_SECONDS := 10.0
const LAST_LEVEL := 2            # hints run at levels 1 and 2

var main: Control
var idle := 0.0
var hint := {}                   # {"kind": "tap"|"drag"|"swipe", "from": Control or int, "to": ...}
var _time := 0.0
var _card: PanelContainer
var _card_shown := false         # the Your turn card shows once a session at most
var _ribbon: PanelContainer


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 44   # under the guide (45) and panels (50)


func _ready() -> void:
	GameState.served.connect(_on_served)


## Whether hints may show now.
func active() -> bool:
	return GameState.guide_done and GameState.level <= LAST_LEVEL \
			and not GameState.lesson_done("hints_off")


## Whether the game screen is free: no guide, no panel, no farm or other screen on top.
func _screen_free() -> bool:
	return not is_instance_valid(main._guide) and main._overlay == null and main.is_visible_in_tree() \
			and main.screen_free_for_hints()


func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		idle = 0.0
		if not hint.is_empty():
			hint = {}
			queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if not active() or not _screen_free():
		idle = 0.0
		if not hint.is_empty():
			hint = {}
			queue_redraw()
		return
	if not GameState.lesson_done("own_order") and not _card_shown:
		_show_card()
	if _card:
		idle = 0.0
		_place_card()
		return
	idle += delta
	if hint.is_empty() and idle >= IDLE_SECONDS:
		hint = pick_hint()
		if hint.is_empty():
			idle = IDLE_SECONDS * 0.5   # look again in a few seconds
	if not hint.is_empty():
		queue_redraw()


func _on_served(_seat: int, _coins: int, _xp: int) -> void:
	if GameState.guide_done and not GameState.lesson_done("own_order") and not is_instance_valid(main._guide):
		GameState.finish_lesson("own_order")
		main.show_toast("Nice! You made that one on your own.")


# --- What to show ----------------------------------------------------------------

## The most useful next move, or {} when there is none.
func pick_hint() -> Dictionary:
	# A customer whose whole order is on the board: tap their card to sell
	for seat in GameState.seats.size():
		if GameState.seat_ready(seat) and seat < main._cards.size() and _on_screen(main._cards[seat]):
			return {"kind": "tap", "from": main._cards[seat]}
	# A station that finished, or one holding a whole recipe
	for m in GameState.machines:
		if GameState.machine_done(m) or not GameState.machine_ready_recipe(m).is_empty():
			var tile := _tile(m)
			if tile:
				return {"kind": "tap", "from": tile}
	# An item on the board that goes into a recipe an order needs: drag it to its station
	var steps := GameState.order_steps()
	var wanted := GameState.wanted_ids()
	for index in GameState.board.size():
		var id: String = GameState.board[index]
		if id == "" or wanted.has(id) or not steps.has(id):
			continue
		var into: String = steps[id]
		if not GameData.is_recipe(into):
			continue
		var m := _station_for(into, id)
		if not m.is_empty():
			var tile := _tile(m)
			if tile:
				return {"kind": "drag", "from": index, "to": tile}
	# Two of an item whose next tier an order needs: merge them
	var need := GameState.needed_items()
	for id in need:
		var below := GameData.prev_item(id)
		if below == "":
			continue
		var cells: Array = []
		for index in GameState.board.size():
			if GameState.board[index] == below:
				cells.append(index)
		if cells.size() >= 2:
			return {"kind": "drag", "from": cells[0], "to": cells[1]}
	# Otherwise the stall that sells something an order needs
	# (the one showing if it sells any of it, or else a swipe to another).
	var dock: Control = main._stall_dock
	var sellers: Array = []
	for id in need:
		var chain: String = GameData.items[id]["chain"] if GameData.items.has(id) else ""
		for kind in GameState.stall_kinds():
			if GameData.shops.has(kind) and GameData.shops[kind].get("chains", []).has(chain) and not sellers.has(kind):
				sellers.append(kind)
	if sellers.has(dock.current_kind()):
		return {"kind": "tap", "from": dock}
	if not sellers.is_empty():
		return {"kind": "swipe", "from": dock}
	return {}


## A station of the recipe's kind that `id` can go into now: idle, and what's
## in it so far fits the recipe.
func _station_for(recipe_id: String, id: String) -> Dictionary:
	var recipe := GameData.entry(recipe_id)
	if not GameState.can_make(recipe):
		return {}
	for m in GameState.machines_of(str(recipe.get("machine", ""))):
		if m["recipe"] != "" or int(m["level"]) < int(recipe.get("machine_level", 1)):
			continue
		var held: Array = m["contents"].duplicate()
		held.append(id)
		if _covers(recipe["ingredients"], held):
			return m
	return {}


static func _covers(whole: Array, part: Array) -> bool:
	var left := whole.duplicate()
	for x in part:
		var i := left.find(x)
		if i < 0:
			return false
		left.remove_at(i)
	return true


func _tile(m: Dictionary) -> Control:
	var tile: Control = main._grid.tile_of(int(m["uid"]))
	if tile and tile.is_visible_in_tree() and _on_screen(tile):
		return tile
	return null


func _on_screen(control: Control) -> bool:
	return control.is_visible_in_tree() and get_viewport_rect().intersects(control.get_global_rect())


func _point(target: Variant) -> Vector2:
	var control: Control = main._cells[target] if target is int else target
	return (get_global_transform().affine_inverse() * control.get_global_rect()).get_center()


func _half_height(target: Variant) -> float:
	var control: Control = main._cells[target] if target is int else target
	return control.get_global_rect().size.y / 2.0


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	if hint.is_empty():
		return
	var from: Variant = hint["from"]
	if from is Object and not is_instance_valid(from):
		return
	var at := _point(from)
	match str(hint["kind"]):
		"tap":
			var bob := 18.0 * absf(sin(_time * 3.2))
			# The tip rests on the target's upper half, so it never leaves the screen
			_draw_arrow(at + Vector2(0, -_half_height(from) * 0.35 - bob))
		"drag":
			var to: Variant = hint["to"]
			if to is Object and not is_instance_valid(to):
				return
			var t := fmod(_time, 2.0)
			var p := ease(clampf((t - 0.3) / 1.1, 0.0, 1.0), -2.0)
			var a := clampf(t / 0.3, 0.0, 1.0) * clampf((2.0 - t) / 0.3, 0.0, 1.0)
			var id: String = GameState.board[from] if from is int else ""
			var spot := at.lerp(_point(to), p)
			if id != "":
				var tex := GameData.texture(id)
				if tex:
					draw_texture_rect(tex, Rect2(spot - Vector2(60, 80), Vector2(120, 120)), false, Color(1, 1, 1, 0.8 * a))
			_draw_touch(spot, a)
		"swipe":
			var t := fmod(_time, 1.4) / 1.4
			var a := clampf(t / 0.2, 0.0, 1.0) * clampf((1.0 - t) / 0.2, 0.0, 1.0)
			_draw_touch(at + Vector2(60.0 - 140.0 * ease(t, -2.0), 0), a)
			for k in 3:
				_draw_chevron(at + Vector2(-40.0 - 34.0 * k, -90.0), a * (1.0 - k * 0.25))


func _draw_arrow(tip: Vector2) -> void:
	var w := 46.0
	var points := PackedVector2Array([
		tip, tip + Vector2(-w, -w), tip + Vector2(-w * 0.45, -w),
		tip + Vector2(-w * 0.45, -w * 2.2), tip + Vector2(w * 0.45, -w * 2.2),
		tip + Vector2(w * 0.45, -w), tip + Vector2(w, -w),
	])
	var shadow := PackedVector2Array()
	for p in points:
		shadow.append(p + Vector2(0, 6))
	draw_colored_polygon(shadow, Color(0.2, 0.1, 0.04, 0.35))
	draw_colored_polygon(points, Color("ffb52e"))
	var outline := points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, BROWN, 5.0, true)


func _draw_touch(at: Vector2, alpha: float) -> void:
	draw_circle(at, 44.0, Color(1, 1, 1, 0.25 * alpha))
	draw_circle(at, 28.0, Color(1, 1, 1, 0.75 * alpha))
	draw_arc(at, 28.0, 0.0, TAU, 40, Color(BROWN, 0.6 * alpha), 4.0, true)


func _draw_chevron(at: Vector2, alpha: float) -> void:
	var line := PackedVector2Array([at + Vector2(14, -26), at, at + Vector2(14, 26)])
	draw_polyline(line, Color(BROWN, 0.5 * alpha), 14.0, true)
	draw_polyline(line, Color(GOLD, alpha), 9.0, true)


# --- The "Your turn" card --------------------------------------------------------

func _show_card() -> void:
	_card_shown = true
	_card = PanelContainer.new()
	_card.name = "YourTurn"
	var style := UiKit.box(Color("fffaee"), 34, 0, 5, HONEY)
	style.shadow_color = Color(0.2, 0.1, 0.04, 0.35)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	UiKit.margins(style, 40, 30)
	style.content_margin_top = 64
	_card.add_theme_stylebox_override("panel", style)
	_card.custom_minimum_size = Vector2(900, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	_card.add_child(column)
	var text := Label.new()
	text.text = "Now make an order on your own. If you get stuck, I'll point the way."
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 36)
	text.add_theme_color_override("font_color", BROWN)
	column.add_child(text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	var off := Button.new()
	off.name = "NoHints"
	off.text = "No hints"
	off.flat = true
	off.add_theme_font_override("font", UiKit.FONT_BOLD)
	off.add_theme_font_size_override("font_size", 30)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		off.add_theme_color_override(state, SOFT)
	off.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	off.pressed.connect(func():
		GameState.finish_lesson("own_order")
		GameState.finish_lesson("hints_off")
		_close_card())
	buttons.add_child(off)
	var ok := Button.new()
	ok.name = "Okay"
	ok.text = "Okay"
	UiKit.style_button(ok, "green", 36, 44)
	ok.custom_minimum_size = Vector2(260, 0)
	ok.pressed.connect(_close_card)
	buttons.add_child(ok)
	_ribbon = PanelContainer.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 70, 6))
	var title := UiKit.label("Your turn", 40, Color.WHITE, true)
	title.add_theme_color_override("font_outline_color", Color("7a1a14"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ribbon.add_child(title)
	add_child(_ribbon)
	_card.modulate.a = 0.0
	_card.create_tween().tween_property(_card, "modulate:a", 1.0, 0.25)


## Okay keeps the lesson open (it ends with their next sale); the card goes.
func _close_card() -> void:
	if _card:
		_card.queue_free()
		_ribbon.queue_free()
	_card = null
	_ribbon = null
	idle = 0.0


func _place_card() -> void:
	_card.reset_size()
	var card_size := _card.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, 900.0)
	_card.size = card_size
	# Over the board's middle, clear of the orders row and the dock
	_card.position = Vector2((size.x - card_size.x) / 2.0, size.y * 0.42 - card_size.y / 2.0)
	var ribbon_size := _ribbon.get_combined_minimum_size()
	ribbon_size.x = maxf(ribbon_size.x, 420.0)
	_ribbon.size = ribbon_size
	_ribbon.position = _card.position + Vector2((card_size.x - ribbon_size.x) / 2.0, -ribbon_size.y * 0.45)
	_ribbon.modulate.a = _card.modulate.a
