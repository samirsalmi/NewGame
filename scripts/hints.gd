extends Control
## Light help for a new player's first minutes, after the first-sale guide.
##
## Once the guide is done, a small "Your turn" card asks the player to make an
## order on their own (the "own_order" lesson, finished by their next sale).
## Until level 3, whenever the player has made no progress toward an order for a
## while (no merge, no item into or out of a station, nothing served, no stall
## tap that brought something an order needs), a bouncing arrow or a sliding
## fingertip shows one useful next move: serve a customer whose order is on the
## board, start or collect a station, put an item into the station its recipe
## needs, merge toward an item an order needs (down the chain if need be), or
## tap (or swipe to) the stall that sells it. On a full board it makes room
## first: merge a pair or drop an unneeded item in the compost bin, and never
## asks for something that needs a free cell. Nothing is dimmed and every tap
## goes through; a touch hides the hint, which comes back a few seconds after
## the last touch if there is still no progress.
## "No hints" on the card turns this off for good.
##
## Once the farm opens (level 3), a "The farm is open!" card offers to go there,
## where the first-harvest lesson (farm_lesson.gd) walks through one crop.

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")

const BROWN := Color("4a2c1a")
const HONEY := Color("c98a4b")
const SOFT := Color("8a6a4f")
const GOLD := Color("ffcf3a")
const IDLE_SECONDS := 10.0       # seconds with no progress before a hint
const TOUCH_QUIET := 4.0         # a hidden hint stays away this long after a touch
const LAST_LEVEL := 2            # hints run at levels 1 and 2

var main: Control
var idle := 0.0                  # seconds since the last progress toward an order
var quiet := 0.0                 # seconds left before a hint may show after a touch
var _last_state := ""            # what the stations hold and do, to see progress
var _last_need := -1             # how many items the orders still need
var _check_in := 0.0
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
	GameState.served.connect(func(_s, _c, _x): progress())
	GameState.served_part.connect(func(_s): progress())
	GameState.merged.connect(func(_i): progress())


## Whether hints may show now.
func active() -> bool:
	return GameState.guide_done and GameState.level <= LAST_LEVEL \
			and not GameState.lesson_done("hints_off")


## Whether the game screen is free: no guide, no panel, no farm or other screen on top.
func _screen_free() -> bool:
	return not is_instance_valid(main._guide) and main._overlay == null and main.is_visible_in_tree() \
			and main.screen_free_for_hints()


## The player moved an order forward: the wait for a hint starts again.
func progress() -> void:
	idle = 0.0
	_clear_hint()


## Stations filled, started or emptied, or fewer items still needed (a stall
## tap that brought one): progress the signals don't cover.
func _check_progress(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = 0.25   # a few looks a second is plenty
	var state := ""
	for m in GameState.machines:
		state += "%d:%s:%s:%s;" % [int(m["uid"]), str(m["contents"]), str(m["recipe"]), GameState.machine_done(m)]
	var need := GameState.needed_items().size()
	if (_last_state != "" and state != _last_state) or (_last_need >= 0 and need < _last_need):
		progress()
	_last_state = state
	_last_need = need


## A touch hides the hint but isn't progress: it comes back a little after the
## last touch if nothing moved forward.
func _input(event: InputEvent) -> void:
	if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
		quiet = TOUCH_QUIET
		_clear_hint()


func _process(delta: float) -> void:
	_time += delta
	var free := _screen_free()
	if _card:
		# A card waits, out of sight, while something covers the kitchen
		_card.visible = free
		_ribbon.visible = free
		if free:
			_place_card()
		idle = 0.0
		_clear_hint()
		return
	if not free:
		idle = 0.0
		_clear_hint()
		return
	if _farm_card_due():
		_show_farm_card()
		return
	if not active():
		_clear_hint()
		return
	if not GameState.lesson_done("own_order") and not _card_shown:
		_show_turn_card()
		return
	_check_progress(delta)
	idle += delta
	quiet = maxf(0.0, quiet - delta)
	if hint.is_empty() and idle >= IDLE_SECONDS and quiet <= 0.0:
		hint = pick_hint()
		if hint.is_empty():
			quiet = TOUCH_QUIET   # look again in a few seconds
	if not hint.is_empty():
		queue_redraw()


func _clear_hint() -> void:
	if not hint.is_empty():
		hint = {}
		queue_redraw()


func _on_served(_seat: int, _coins: int, _xp: int) -> void:
	if GameState.guide_done and not GameState.lesson_done("own_order") and not is_instance_valid(main._guide):
		GameState.finish_lesson("own_order")
		main.show_toast("Nice! You made that one on your own.")


# --- What to show ----------------------------------------------------------------

## The most useful next move, or {} when there is none.
func pick_hint() -> Dictionary:
	var room := GameState.empty_cells() > 0
	# A customer whose whole order is on the board: tap their card to sell
	for seat in GameState.seats.size():
		if GameState.seat_ready(seat) and seat < main._cards.size() and _on_screen(main._cards[seat]):
			return {"kind": "tap", "from": main._cards[seat]}
	# A station holding a whole recipe: start it. One that finished: collect it,
	# when the board has a free cell for what it made.
	for m in GameState.machines:
		if not GameState.machine_ready_recipe(m).is_empty() or (room and GameState.machine_done(m)):
			var tile := _tile(m)
			if tile:
				return {"kind": "tap", "from": tile}
	# An item on the board that goes into a recipe an order needs: drag it to its station
	var steps := GameState.order_steps()
	var wanted := GameState.wanted_ids()
	for index in GameState.board.size():
		if not GameState.is_open(index):
			continue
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
	# A merge toward an item an order needs, before buying more
	var need := GameState.needed_items()
	for id in need:
		var pair := merge_toward(id)
		if not pair.is_empty():
			return {"kind": "drag", "from": pair[0], "to": pair[1]}
	if not room:
		return _make_room(steps, wanted, need)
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


## Two cells to merge on the way to `id`: two of the item one tier down, or if
## there's only one of those, a merge further down that makes a second one.
## [] when merging can't get there (buy instead).
func merge_toward(id: String, depth := 0) -> Array:
	var below := GameData.prev_item(id)
	if below == "" or depth > 8:
		return []
	var cells := _cells_with(below)
	if cells.size() >= 2:
		return [cells[0], cells[1]]
	return merge_toward(below, depth + 1)


## A full board: merge any pair, or drop something no order needs in the compost bin.
func _make_room(steps: Dictionary, wanted: Dictionary, need: Dictionary) -> Dictionary:
	var seen := {}
	for index in GameState.open_cells:
		var id: String = GameState.board[index]
		if id == "" or not GameData.can_merge(id) or seen.has(id):
			continue
		seen[id] = true
		var cells := _cells_with(id)
		if cells.size() >= 2:
			return {"kind": "drag", "from": cells[0], "to": cells[1]}
	var bin: Control = main._bin
	if bin == null or not _on_screen(bin):
		return {}
	# The lowest-value item that no order wants, goes into, or merges toward
	var best := -1
	for index in GameState.open_cells:
		var id: String = GameState.board[index]
		if id == "" or wanted.has(id) or steps.has(id) or _leads_to_need(id, need):
			continue
		if best < 0 or GameData.value(id) < GameData.value(GameState.board[best]):
			best = index
	return {"kind": "drag", "from": best, "to": bin} if best >= 0 else {}


## Whether merging `id` up its chain reaches an item an order needs.
func _leads_to_need(id: String, need: Dictionary) -> bool:
	var up := GameData.next_item(id)
	while up != "":
		if need.has(up):
			return true
		up = GameData.next_item(up)
	return false


func _cells_with(id: String) -> Array:
	var cells: Array = []
	for index in GameState.open_cells:
		if GameState.board[index] == id:
			cells.append(index)
	return cells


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

func _show_turn_card() -> void:
	_card_shown = true
	_show_card("YourTurn", "Your turn", "Now make an order on your own. If you get stuck, I'll point the way.",
			["NoHints", "No hints", func():
				GameState.finish_lesson("own_order")
				GameState.finish_lesson("hints_off")],
			["Okay", "Okay", func(): pass])


# --- The "farm is open" card -------------------------------------------------------

var _farm_card_shown := false


func _farm_card_due() -> bool:
	return GameState.guide_done and GameState.farm_open() and not GameState.lesson_done("first_harvest") \
			and not _farm_card_shown


func _show_farm_card() -> void:
	_farm_card_shown = true
	_show_card("FarmOpen", "The farm is open!", "Grow crops on your farm to keep your stalls stocked. Let's plant your first one.",
			["SkipFarm", "Skip", func(): GameState.finish_lesson("first_harvest")],
			["GoFarm", "Go to the farm", func(): main._open_farm_map.call_deferred()])


## A speech card in the guide's look over the board: a title on a red ribbon, a
## sentence, a quiet button and a green one ([name, text, action] each). Either
## button closes the card after its action.
func _show_card(card_name: String, title_text: String, words: String, quiet: Array, main_button: Array) -> void:
	_card = PanelContainer.new()
	_card.name = card_name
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
	text.text = words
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
	off.name = quiet[0]
	off.text = quiet[1]
	off.flat = true
	off.add_theme_font_override("font", UiKit.FONT_BOLD)
	off.add_theme_font_size_override("font_size", 30)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		off.add_theme_color_override(state, SOFT)
	off.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	off.pressed.connect(func():
		quiet[2].call()
		_close_card())
	buttons.add_child(off)
	var ok := Button.new()
	ok.name = main_button[0]
	ok.text = main_button[1]
	UiKit.style_button(ok, "green", 36, 44)
	ok.custom_minimum_size = Vector2(260, 0)
	ok.pressed.connect(func():
		_close_card()
		main_button[2].call())
	buttons.add_child(ok)
	_ribbon = PanelContainer.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 70, 6))
	var title := UiKit.label(title_text, 40, Color.WHITE, true)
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
