extends Control
## The first-sale guide: walks a new player through one whole sale. They buy
## from the Fruit stall, merge, swipe sideways to the Vegetable stall, cut the
## apple and carrot on the cutting board, make the salad in the salad bowl
## with a lemon and serve it to the first customer.
##
## It lies over the game screen. Everything is dimmed except the places the
## current step is about, which are lit up and are the only places that take a
## tap or a drop. A speech card says what to do in a short sentence; a bouncing arrow or a moving
## ghost of the item shows where. The guide's customer is an extra one at the
## front of the row, so the waiting customers keep their orders. The stall taps
## cost the usual coins and energy and the sale pays as usual; a player short of
## coins or energy gets a practice round instead, where the guide pays for the
## taps and the sale earns nothing (and a skipped practice takes its items back).
## Skip ends it at any step; Menu > Play the guide starts it again.

signal finished(completed: bool, practice: bool)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const Picto := preload("res://scripts/picto.gd")

const DISH := "carrot_and_apple_salad"
const STICKS := "carrot_and_apple_sticks"
const FRUIT := "fruit_stall"
const VEG := "vegetable_stall"
const BOARD := "cutting_board"
const BOWL := "salad_bowl"
const BROWN := Color("4a2c1a")
const HONEY := Color("c98a4b")
const SOFT := Color("8a6a4f")
const DIM := Color(0.17, 0.08, 0.03, 0.72)
const GOLD := Color("ffcf3a")
const HOLE_PAD := 12.0
const HOLE_RADIUS := 30.0
const MAX_HOLES := 6
const CARD_WIDTH := 900.0
const ARROW_ROOM := 150.0   # space kept free above a tap target for the arrow

var main: Control                # the game screen
var steps: Array = []
var step := -1
var _holes: Array = []           # [{"rect": Rect2, "live": bool}], in this control's space
var _guide_cells: Dictionary = {}  # board cells the guide's items landed in
var _served := false
var _time := 0.0
var _hint := ""                  # "tap", "drag", "swipe" or ""
var _hint_from := Vector2.ZERO
var _hint_to := Vector2.ZERO

var _dim: ColorRect
var _deco: Control               # glow rings, arrow, touch point
var _ghost: TextureRect          # the item sliding along a drag
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_pictures: VBoxContainer
var _shown_pictures: Array = []
var _next: Button
var _skip: Button
var _card_ribbon: PanelContainer
var _placed_for := -1
var practice := false            # the guide pays for the taps; the sale earns nothing


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 45   # over the board and dock, under panels (50), coins (55) and toasts (60)

	_dim = ColorRect.new()
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = _dim_shader()
	_dim.material = material
	add_child(_dim)

	_deco = Control.new()
	_deco.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deco.draw.connect(_draw_deco)
	add_child(_deco)

	_ghost = TextureRect.new()
	_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ghost.size = Vector2(130, 130)
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.visible = false
	add_child(_ghost)

	_build_card()


func _ready() -> void:
	practice = GameState.guide_practice
	GameState.item_added.connect(_on_item_added)
	GameState.served.connect(_on_served)
	_build_steps()
	_go(0)


# --- Steps -------------------------------------------------------------------

func _build_steps() -> void:
	steps = [
		{
			"title": "Welcome!",
			"text": "Customers come to buy fresh food. Let's make your first sale!",
			"practice_text": "Let's make a practice sale! You're low on coins or energy, so the guide pays. This sale earns nothing.",
			"next": "Let's go",
		},
		{
			"title": "A customer",
			"text": "This customer wants a carrot and apple salad. The tag shows what they pay.",
			"holes": func(): return [_hole(_card_of_guest(), false)],
			"next": "Next",
		},
		{
			"title": "Buy fruit",
			"text": "Tap the Fruit stall three times. Each tap costs %d coins and 1 energy." % GameData.shop_tap_price(FRUIT),
			"practice_text": "Tap the Fruit stall three times. The guide pays for these taps.",
			"start": func():
				_show_stall(FRUIT)
				GameState.guide_give(FRUIT, ["lemon", "lemon", "lemon"]),
			"update": func():
				if _stall_queue(FRUIT) == 2:
					_set_text("Two more taps!")
				elif _stall_queue(FRUIT) == 1:
					_set_text("One more tap!"),
			"holes": func(): return [_hole(main._stall_dock, true)],
			"hint": "tap",
			"hint_at": func(): return [_centre(main._stall_dock)],
			"done": func(): return _stall_queue(FRUIT) == 0,
		},
		{
			"title": "Merge",
			"text": "Drag one lemon onto another to make an apple.",
			"holes": func(): return _cell_holes(["lemon"]),
			"hint": "drag",
			"hint_at": func():
				var cells := _guide_cells_with(["lemon"])
				return [_cell_centre(cells[0]), _cell_centre(cells[1])] if cells.size() >= 2 else [],
			"ghost": ["lemon"],
			"done": func(): return not _guide_cells_with(["apple"]).is_empty(),
		},
		{
			"title": "Next stall",
			"text": "Swipe the stall sideways to see the Vegetable stall.",
			"start": func(): main._stall_dock.locked = false,
			"holes": func(): return [_hole(main._stall_dock, true)],
			"hint": "swipe",
			"hint_at": func(): return [_centre(main._stall_dock)],
			"done": func(): return main._stall_dock.current_kind() == VEG,
		},
		{
			"title": "Buy vegetables",
			"text": "Tap the Vegetable stall for a carrot.",
			"start": func():
				_show_stall(VEG)
				GameState.guide_give(VEG, ["carrot"]),
			"holes": func(): return [_hole(main._stall_dock, true)],
			"hint": "tap",
			"hint_at": func(): return [_centre(main._stall_dock)],
			"done": func(): return _stall_queue(VEG) == 0,
		},
		{
			"title": "Stations",
			"text": "Stations cook for you. The cutting board cuts the apple and carrot, then the salad bowl makes the salad.",
			"pictures": [["apple", "+", "carrot", ">", "station:" + BOARD, ">", STICKS],
					[STICKS, "+", "lemon", ">", "station:" + BOWL, ">", DISH]],
			"holes": func(): return [_hole(_tile(BOARD), false), _hole(_tile(BOWL), false)],
			"next": "Next",
		},
		{
			"title": "Cut",
			"text": "Drag the apple and the carrot onto the cutting board.",
			"update": func():
				var held: Array = _machine(BOARD).get("contents", [])
				if held.has("apple") and not held.has("carrot"):
					_set_text("Now the carrot.")
				elif held.has("carrot") and not held.has("apple"):
					_set_text("Now the apple."),
			"holes": func():
				var list := _cell_holes(["apple", "carrot"])
				list.append(_hole(_tile(BOARD), true))
				return list,
			"hint": "drag",
			"hint_at": func():
				var cells := _guide_cells_with(["apple", "carrot"])
				return [_cell_centre(cells[0]), _centre(_tile(BOARD))] if not cells.is_empty() else [],
			"ghost": ["apple", "carrot"],
			"done": func(): return _machine(BOARD).get("contents", []).size() >= 2,
		},
		{
			"title": "Start it",
			"text": "Tap the cutting board's green play button to start.",
			"holes": func(): return [_hole(_tile(BOARD), true)],
			"hint": "tap",
			"hint_at": func(): return [_centre(_tile(BOARD))],
			"done": func(): return _machine(BOARD).get("recipe", "") != "",
		},
		{
			"title": "Wait a moment",
			"text": "Each station works on its own timer. This takes a few seconds.",
			"update": func():
				if GameState.machine_done(_machine(BOARD)):
					_set_text("Ready! Tap the cutting board to collect the plate."),
			"holes": func(): return [_hole(_tile(BOARD), true)],
			"hint": "tap",
			"hint_at": func(): return [_centre(_tile(BOARD))] if GameState.machine_done(_machine(BOARD)) else [],
			"done": func(): return not _guide_cells_with([STICKS]).is_empty(),
		},
		{
			"title": "Make the salad",
			"text": "Drag the plate and the lemon onto the salad bowl.",
			"update": func():
				var held: Array = _machine(BOWL).get("contents", [])
				if held.has(STICKS) and not held.has("lemon"):
					_set_text("Now the lemon.")
				elif held.has("lemon") and not held.has(STICKS):
					_set_text("Now the plate."),
			"holes": func():
				var list := _cell_holes([STICKS, "lemon"])
				list.append(_hole(_tile(BOWL), true))
				return list,
			"hint": "drag",
			"hint_at": func():
				var cells := _guide_cells_with([STICKS, "lemon"])
				return [_cell_centre(cells[0]), _centre(_tile(BOWL))] if not cells.is_empty() else [],
			"ghost": [STICKS, "lemon"],
			"done": func(): return _machine(BOWL).get("contents", []).size() >= 2,
		},
		{
			"title": "Start it",
			"text": "Tap the salad bowl's play button. Then tap it again when the salad is ready.",
			"update": func():
				if GameState.machine_done(_machine(BOWL)):
					_set_text("Ready! Tap the salad bowl to collect the salad."),
			"holes": func(): return [_hole(_tile(BOWL), true)],
			"hint": "tap",
			"hint_at": func():
				var m := _machine(BOWL)
				return [] if GameState.machine_running(m) else [_centre(_tile(BOWL))],
			"done": func(): return not _guide_cells_with([DISH]).is_empty(),
		},
		{
			"title": "Serve it",
			"text": "Drag the salad onto the customer to sell it.",
			"holes": func():
				var list := _cell_holes([DISH])
				list.append(_hole(_card_of_guest(), true))
				return list,
			"hint": "drag",
			"hint_at": func():
				var cells := _guide_cells_with([DISH])
				return [_cell_centre(cells[0]), _centre(_card_of_guest())] if not cells.is_empty() else [],
			"ghost": [DISH],
			"done": func(): return _served,
		},
	]


func _go(index: int) -> void:
	step = index
	if step >= steps.size():
		_finish(true)
		return
	var s: Dictionary = steps[step]
	main._stall_dock.locked = true
	main._grid.locked = true
	if s.has("start"):
		s["start"].call()
	_card_title.text = s["title"]
	_set_text(s.get("practice_text", s.get("text", "")) if practice else s.get("text", ""))
	_next.visible = s.has("next")
	if s.has("next"):
		_next.text = s["next"]
	_skip.text = "Skip guide"
	_shown_pictures = [null]   # never equal, so the new step always rebuilds the rows
	_set_pictures(s.get("pictures", []))
	_hint = s.get("hint", "")
	_placed_for = -1
	_card.modulate.a = 0.0
	_card.create_tween().tween_property(_card, "modulate:a", 1.0, 0.25)


func _set_text(text: String) -> void:
	_card_text.visible = text != ""
	if _card_text.text != text:
		_card_text.text = text
		_placed_for = -1


## The speech card's picture rows (see picto.gd); rebuilt only when they change.
func _set_pictures(lines: Array) -> void:
	if lines == _shown_pictures:
		return
	_shown_pictures = lines
	for child in _card_pictures.get_children():
		child.queue_free()
	_card_pictures.visible = not lines.is_empty()
	for line in lines:
		_card_pictures.add_child(Picto.row(line, Picto.fit_side(line, CARD_WIDTH - 100.0, 110.0), BROWN))
	_placed_for = -1


func _process(delta: float) -> void:
	if step < 0 or step >= steps.size():
		return
	_time += delta
	var s: Dictionary = steps[step]
	if s.has("update"):
		s["update"].call()
	_holes = s["holes"].call() if s.has("holes") else []
	_holes = _holes.filter(func(h): return h != null)
	_update_dim()
	_update_hint(s)
	_place_card()
	_deco.queue_redraw()
	if s.has("done") and s["done"].call():
		_go(step + 1)


## Taps and drops reach the game only inside a lit place that takes them.
func _has_point(point: Vector2) -> bool:
	for hole in _holes:
		if hole["live"] and hole["rect"].has_point(point):
			return false
	return true


func skip() -> void:
	_finish(false)


func next() -> void:
	if step >= 0 and step < steps.size() and steps[step].has("next"):
		_go(step + 1)


func _finish(completed: bool) -> void:
	if step < 0:
		return
	step = -1
	main._stall_dock.locked = false
	main._grid.locked = false
	if practice and not completed:
		_take_back_practice_items()
	GameState.guide_end()
	finished.emit(completed, practice)
	queue_free()


## A skipped practice round: what the guide paid for leaves the board and the
## cutting board, so it gives nothing.
func _take_back_practice_items() -> void:
	var ids := ["lemon", "apple", "carrot", STICKS, DISH]
	for index in _guide_cells:
		if index < GameState.board.size() and ids.has(GameState.board[index]):
			GameState.board[index] = ""
	for kind in [BOARD, BOWL]:
		var m := _machine(kind)   # it was emptied when the guide started
		if not m.is_empty():
			m["contents"] = []
			m["recipe"] = ""


func _on_item_added(index: int) -> void:
	_guide_cells[index] = true


func _on_served(seat: int, _coins: int, _xp: int) -> void:
	if seat == GameState.guide_seat:
		_served = true
		if step >= 0:
			_go(steps.size())


# --- Where things are ----------------------------------------------------------

func _to_local(rect: Rect2) -> Rect2:
	return get_global_transform().affine_inverse() * rect


func _hole(control: Control, live: bool) -> Variant:
	if control == null or not control.is_visible_in_tree():
		return null
	return {"rect": _to_local(control.get_global_rect()).grow(HOLE_PAD), "live": live}


func _centre(control: Control) -> Vector2:
	return _to_local(control.get_global_rect()).get_center() if control else Vector2.ZERO


func _cell_centre(index: int) -> Vector2:
	return _centre(main._cells[index])


func _card_of_guest() -> Control:
	var seat := maxi(GameState.guide_seat, 0)
	return main._cards[seat] if seat < main._cards.size() else null


## Board cells the guide filled that now hold one of these items. Items can be
## swapped between those cells, so they are looked up again every frame.
func _guide_cells_with(ids: Array) -> Array:
	var found: Array = []
	for index in _guide_cells:
		if index < GameState.board.size() and ids.has(GameState.board[index]):
			found.append(index)
	found.sort()
	return found


func _cell_holes(ids: Array) -> Array:
	var list: Array = []
	for index in _guide_cells_with(ids):
		list.append(_hole(main._cells[index], true))
	return list


func _stall_queue(shop: String) -> int:
	return GameState.guide_drops.get(shop, []).size()


func _show_stall(shop: String) -> void:
	if main._stall_dock.current_kind() != shop:
		main._stall_dock.show_kind_id(shop)


## The machine of a kind the guide uses, and its tile in the station grid.
func _machine(kind: String) -> Dictionary:
	return GameState.guide_machine(kind)


func _tile(kind: String) -> Control:
	var m := _machine(kind)
	if m.is_empty():
		return null
	main._grid.show_machine(int(m["uid"]))
	return main._grid.tile_of(int(m["uid"]))


# --- Drawing -------------------------------------------------------------------

func _dim_shader() -> Shader:
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
uniform vec2 area = vec2(1080.0, 2400.0);
uniform vec4 holes[%d];
uniform int count = 0;
uniform float radius = %.1f;
uniform vec4 tint = vec4(0.17, 0.08, 0.03, 0.66);

float rounded_box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	vec2 p = UV * area;
	float d = 100000.0;
	for (int i = 0; i < %d; i++) {
		if (i >= count) {
			break;
		}
		vec4 h = holes[i];
		d = min(d, rounded_box(p - (h.xy + h.zw * 0.5), h.zw * 0.5, radius));
	}
	COLOR = vec4(tint.rgb, tint.a * smoothstep(-1.5, 4.0, d));
}""" % [MAX_HOLES, HOLE_RADIUS, MAX_HOLES]
	return shader


func _update_dim() -> void:
	var list: Array = []
	for k in MAX_HOLES:
		if k < _holes.size():
			var r: Rect2 = _holes[k]["rect"]
			list.append(Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
		else:
			list.append(Vector4.ZERO)
	var material: ShaderMaterial = _dim.material
	material.set_shader_parameter("area", size)
	material.set_shader_parameter("holes", list)
	material.set_shader_parameter("count", mini(_holes.size(), MAX_HOLES))
	material.set_shader_parameter("tint", Vector4(DIM.r, DIM.g, DIM.b, DIM.a))


func _update_hint(s: Dictionary) -> void:
	var at: Array = s["hint_at"].call() if s.has("hint_at") else []
	_ghost.visible = false
	if at.is_empty():
		_hint = ""
		return
	_hint = s.get("hint", "")
	_hint_from = at[0]
	_hint_to = at[1] if at.size() > 1 else at[0]
	if _hint == "drag":
		var cells := _guide_cells_with(s.get("ghost", []))
		var id: String = GameState.board[cells[0]] if not cells.is_empty() else ""
		if id != "":
			_ghost.texture = GameData.texture(id)
			_ghost.visible = true
			var t := _drag_progress()
			_ghost.position = _hint_from.lerp(_hint_to, t) - _ghost.size / 2.0 + Vector2(0, -20)
			_ghost.modulate.a = 0.8 * _fade()


## 0 to 1 along a drag hint: a short wait, the slide, then a pause at the end.
func _drag_progress() -> float:
	var t := fmod(_time, 2.0)
	return ease(clampf((t - 0.3) / 1.1, 0.0, 1.0), -2.0)


func _fade() -> float:
	var t := fmod(_time, 2.0)
	return clampf(t / 0.3, 0.0, 1.0) * clampf((2.0 - t) / 0.3, 0.0, 1.0)


func _draw_deco() -> void:
	# A breathing gold ring round every lit place
	var pulse := 0.5 + 0.5 * sin(_time * 4.5)
	for hole in _holes:
		var ring := StyleBoxFlat.new()
		ring.draw_center = false
		ring.set_corner_radius_all(int(HOLE_RADIUS + 4))
		ring.set_border_width_all(6)
		ring.border_color = Color(GOLD, 0.55 + 0.45 * pulse) if hole["live"] else Color(1, 1, 1, 0.45)
		ring.anti_aliasing = true
		_deco.draw_style_box(ring, hole["rect"].grow(4.0 + 4.0 * pulse))
	match _hint:
		"tap":
			var bob := 18.0 * absf(sin(_time * 3.2))
			_draw_arrow(_hint_from + Vector2(0, -_hole_half_height() - 40.0 - bob))
		"drag":
			var at := _hint_from.lerp(_hint_to, _drag_progress())
			_draw_touch(at, _fade())
		"swipe":
			var t := fmod(_time, 1.4) / 1.4
			var at := _hint_from + Vector2(60.0 - 140.0 * ease(t, -2.0), 0)
			var a := clampf(t / 0.2, 0.0, 1.0) * clampf((1.0 - t) / 0.2, 0.0, 1.0)
			_draw_touch(at, a)
			for k in 3:
				_draw_chevron(_hint_from + Vector2(-40.0 - 34.0 * k, -90.0), a * (1.0 - k * 0.25))


func _hole_half_height() -> float:
	for hole in _holes:
		if hole["rect"].has_point(_hint_from):
			return hole["rect"].size.y / 2.0
	return 60.0


## A fat glossy gold arrow pointing down, its tip at `tip`.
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
	_deco.draw_colored_polygon(shadow, Color(0.2, 0.1, 0.04, 0.35))
	_deco.draw_colored_polygon(points, Color("ffb52e"))
	var shine := PackedVector2Array([
		tip + Vector2(-w * 0.3, -w * 1.05), tip + Vector2(-w * 0.3, -w * 2.05),
		tip + Vector2(-w * 0.05, -w * 2.05), tip + Vector2(-w * 0.05, -w * 1.05)])
	_deco.draw_colored_polygon(shine, Color(1, 0.95, 0.7, 0.7))
	var outline := points.duplicate()
	outline.append(points[0])
	_deco.draw_polyline(outline, BROWN, 5.0, true)


## A soft white fingertip, where a drag or swipe hint is.
func _draw_touch(at: Vector2, alpha: float) -> void:
	_deco.draw_circle(at, 44.0, Color(1, 1, 1, 0.25 * alpha))
	_deco.draw_circle(at, 28.0, Color(1, 1, 1, 0.75 * alpha))
	_deco.draw_arc(at, 28.0, 0.0, TAU, 40, Color(BROWN, 0.6 * alpha), 4.0, true)


## A gold chevron pointing left: swipe this way.
func _draw_chevron(at: Vector2, alpha: float) -> void:
	var line := PackedVector2Array([at + Vector2(14, -26), at, at + Vector2(14, 26)])
	_deco.draw_polyline(line, Color(BROWN, 0.5 * alpha), 14.0, true)
	_deco.draw_polyline(line, Color(GOLD, alpha), 9.0, true)


# --- The speech card -----------------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	var style := UiKit.box(Color("fffaee"), 34, 0, 5, HONEY)
	style.shadow_color = Color(0.2, 0.1, 0.04, 0.35)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	UiKit.margins(style, 40, 30)
	style.content_margin_top = 64   # room under the title ribbon
	_card.add_theme_stylebox_override("panel", style)
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	_card.add_child(column)
	_card_text = Label.new()
	_card_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_text.add_theme_font_size_override("font_size", 36)
	_card_text.add_theme_color_override("font_color", BROWN)
	_card_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_card_text)
	_card_pictures = VBoxContainer.new()
	_card_pictures.add_theme_constant_override("separation", 22)
	_card_pictures.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_card_pictures)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 30)
	column.add_child(buttons)
	_skip = Button.new()
	_skip.flat = true
	_skip.add_theme_font_override("font", UiKit.FONT_BOLD)
	_skip.add_theme_font_size_override("font_size", 30)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_skip.add_theme_color_override(state, SOFT)
	_skip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_skip.pressed.connect(skip)
	buttons.add_child(_skip)
	_next = Button.new()
	UiKit.style_button(_next, "green", 36, 44)
	_next.custom_minimum_size = Vector2(260, 0)
	_next.pressed.connect(next)
	buttons.add_child(_next)

	# The title on the red ribbon across the card's top edge, as on panels
	_card_ribbon = PanelContainer.new()
	_card_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 70, 6))
	_card_title = UiKit.label("", 40, Color.WHITE, true)
	_card_title.add_theme_color_override("font_outline_color", Color("7a1a14"))
	_card_title.add_theme_color_override("font_shadow_color", Color(0.3, 0.05, 0.02, 0.5))
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card_ribbon.add_child(_card_title)
	add_child(_card_ribbon)


## Puts the speech card in the biggest free band of the screen, clear of the
## lit places (and of the arrow above a tap target).
func _place_card() -> void:
	_card.reset_size()
	var card_size := _card.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, CARD_WIDTH)
	_card.size = card_size
	var top_room := 200.0     # under the top bar
	var bottom := size.y - 30.0
	var taken: Array = []
	for hole in _holes:
		var r: Rect2 = hole["rect"]
		var above := ARROW_ROOM if _hint == "tap" else 30.0
		taken.append(Vector2(r.position.y - above, r.end.y + 30.0))
	taken.sort_custom(func(a, b): return a.x < b.x)
	var best := Vector2(top_room, bottom)
	if not taken.is_empty():
		var gaps: Array = []
		var from := top_room
		for band in taken:
			if band.x > from:
				gaps.append(Vector2(from, band.x))
			from = maxf(from, band.y)
		if bottom > from:
			gaps.append(Vector2(from, bottom))
		best = Vector2(top_room, top_room + card_size.y)
		var best_size := -1.0
		for gap in gaps:
			if gap.y - gap.x > best_size:
				best_size = gap.y - gap.x
				best = gap
	var y := clampf((best.x + best.y - card_size.y) / 2.0, top_room, maxf(top_room, bottom - card_size.y))
	var target := Vector2((size.x - card_size.x) / 2.0, y)
	if _placed_for != step:
		_card.position = target
		_placed_for = step
	else:
		_card.position = _card.position.lerp(target, 0.25)
	var ribbon_size := _card_ribbon.get_combined_minimum_size()
	ribbon_size.x = maxf(ribbon_size.x, 420.0)
	_card_ribbon.size = ribbon_size
	_card_ribbon.position = _card.position + Vector2((card_size.x - ribbon_size.x) / 2.0, -ribbon_size.y * 0.45)
	_card_ribbon.modulate.a = _card.modulate.a
