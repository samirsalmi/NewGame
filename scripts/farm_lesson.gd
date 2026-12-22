extends Control
## The first-harvest lesson, on the farm screen the first time it opens: tap a
## soil tile, pick carrots, watch them grow (the lesson's first crop is ready in
## a few seconds), tap to harvest, then a word on what harvests do and on the
## Algiers café waiting in the kitchen. A card at the top says each step and a
## bouncing arrow shows where; nothing is dimmed and every tap goes through.
## Skip ends it at any step. Finishing or skipping it marks "first_harvest" done.

signal finished(completed: bool)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")

const BROWN := Color("4a2c1a")
const HONEY := Color("c98a4b")
const SOFT := Color("8a6a4f")
const CROP := "carrot"
const FAST_SECONDS := 6.0        # the lesson's first crop grows this fast

var screen: Control              # the farm map screen
var step := ""                   # "plant", "grow", "harvest" or "done"
var cell := Vector2i(-1, -1)     # the tile the lesson is about
var _time := 0.0
var _card: PanelContainer
var _ribbon: PanelContainer
var _title: Label
var _text: Label
var _skip: Button
var _next: Button


func _init() -> void:
	name = "FarmLesson"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1   # over the farm screen's windows, so the arrow shows on the seeds list


func _ready() -> void:
	_build_card()
	GameState.farm_planted.connect(_on_planted)
	GameState.farm_harvested.connect(_on_harvested)
	# Start where the farm is: empty soil to plant, or a crop already in the ground
	var empty := _first_tile("empty")
	if empty != Vector2i(-1, -1):
		cell = empty
		_go("plant")
	elif _first_tile("ripe") != Vector2i(-1, -1):
		cell = _first_tile("ripe")
		_go("harvest")
	elif _first_tile("growing") != Vector2i(-1, -1):
		cell = _first_tile("growing")
		_hurry(cell)
		_go("grow")
	else:
		_go("done")


func _exit_tree() -> void:
	for pair in [[GameState.farm_planted, _on_planted], [GameState.farm_harvested, _on_harvested]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


func _first_tile(state: String) -> Vector2i:
	var cells: Array = GameState.farm_tiles.keys()
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	for c in cells:
		if GameState.tile_state(c) == state:
			return c
	return Vector2i(-1, -1)


func _go(next_step: String) -> void:
	step = next_step
	match step:
		"plant":
			_say("Plant a crop", "Tap a soil tile to plant something.")
		"grow":
			_say("Growing", "Your first crop grows fast. Watch it!")
		"harvest":
			_say("Harvest", "Ripe! Tap the crop to harvest it.")
		"done":
			_say("Well done!", "Harvests fill your stalls' stock, so they refill faster. Back in the kitchen, the Algiers café is waiting for a makeover too.")
	_next.visible = step == "done"
	_skip.visible = step != "done"
	_card.modulate.a = 0.0
	_card.create_tween().tween_property(_card, "modulate:a", 1.0, 0.25)


func _say(title: String, words: String) -> void:
	_title.text = title
	_text.text = words


## The lesson's crop is ready in a few seconds.
func _hurry(c: Vector2i) -> void:
	var t: Dictionary = GameState.farm_tiles.get(c, {})
	if t.get("crop", "") != "" and float(t.get("end", 0.0)) > GameState.now() + FAST_SECONDS:
		t["end"] = GameState.now() + FAST_SECONDS
		GameState.farm_tile_changed.emit(c)


func _on_planted(c: Vector2i) -> void:
	if step == "plant":
		cell = c
		_hurry(c)
		_go("grow")


func _on_harvested(c: Vector2i, _amount: int) -> void:
	if step == "harvest" or step == "grow":
		cell = c
		_go("done")


func _process(delta: float) -> void:
	_time += delta
	if step == "grow" and GameState.tile_state(cell) == "ripe":
		_go("harvest")
	elif step == "plant" and GameState.tile_state(cell) != "empty":
		var other := _first_tile("empty")
		if other == Vector2i(-1, -1):
			_finish(false)
			return
		cell = other
	if step == "plant":
		var plant: Control = screen.find_child("Plant_" + CROP, true, false)
		_text.text = "Pick carrots. Your first crop grows fast." if plant and plant.is_visible_in_tree() \
				else "Tap a soil tile to plant something."
	_place_card()
	queue_redraw()


## Where the arrow points now (in this control's space), or null for nowhere.
func target() -> Variant:
	if step == "plant":
		var plant: Control = screen.find_child("Plant_" + CROP, true, false)
		if plant and plant.is_visible_in_tree():
			return _local(plant.get_global_rect().get_center())
		if is_instance_valid(screen._popup):
			return null   # another window is open
		return _cell_point(cell)
	if step == "grow" or step == "harvest":
		return _cell_point(cell)
	return null


func _cell_point(c: Vector2i) -> Vector2:
	var view: Control = screen.view
	var at: Vector2 = view.to_view(Vector2(c) + Vector2(0.5, 0.5))
	return _local(view.get_global_transform() * at)


func _local(global_point: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_point


func skip() -> void:
	_finish(false)


func _finish(completed: bool) -> void:
	GameState.finish_lesson("first_harvest")
	finished.emit(completed)
	queue_free()


# --- Drawing -------------------------------------------------------------------

func _draw() -> void:
	var at: Variant = target()
	if at == null:
		return
	var bob := 18.0 * absf(sin(_time * 3.2))
	var tip: Vector2 = at + Vector2(0, -12.0 - bob)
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


# --- The card ------------------------------------------------------------------

func _build_card() -> void:
	_card = PanelContainer.new()
	var style := UiKit.box(Color("fffaee"), 34, 0, 5, HONEY)
	style.shadow_color = Color(0.2, 0.1, 0.04, 0.35)
	style.shadow_size = 14
	style.shadow_offset = Vector2(0, 8)
	UiKit.margins(style, 36, 24)
	style.content_margin_top = 60
	_card.add_theme_stylebox_override("panel", style)
	_card.custom_minimum_size = Vector2(900, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	_card.add_child(column)
	_text = Label.new()
	_text.name = "LessonText"
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", 34)
	_text.add_theme_color_override("font_color", BROWN)
	column.add_child(_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(buttons)
	_skip = Button.new()
	_skip.name = "SkipLesson"
	_skip.text = "Skip"
	_skip.flat = true
	_skip.add_theme_font_override("font", UiKit.FONT_BOLD)
	_skip.add_theme_font_size_override("font_size", 28)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		_skip.add_theme_color_override(state, SOFT)
	_skip.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_skip.pressed.connect(skip)
	buttons.add_child(_skip)
	_next = Button.new()
	_next.name = "GotIt"
	_next.text = "Got it"
	UiKit.style_button(_next, "green", 34, 40)
	_next.custom_minimum_size = Vector2(240, 0)
	_next.pressed.connect(func(): _finish(true))
	buttons.add_child(_next)
	_ribbon = PanelContainer.new()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 70, 6))
	_title = UiKit.label("", 38, Color.WHITE, true)
	_title.add_theme_color_override("font_outline_color", Color("7a1a14"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ribbon.add_child(_title)
	add_child(_ribbon)


## The card sits under the farm's top bar, clear of the windows in the middle.
func _place_card() -> void:
	_card.reset_size()
	var card_size := _card.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, 900.0)
	_card.size = card_size
	_card.position = Vector2((size.x - card_size.x) / 2.0, 230.0)
	var ribbon_size := _ribbon.get_combined_minimum_size()
	ribbon_size.x = maxf(ribbon_size.x, 380.0)
	_ribbon.size = ribbon_size
	_ribbon.position = _card.position + Vector2((card_size.x - ribbon_size.x) / 2.0, -ribbon_size.y * 0.45)
	_ribbon.modulate.a = _card.modulate.a
