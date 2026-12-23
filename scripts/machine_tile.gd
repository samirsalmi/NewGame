extends Control
## One slot of the station grid. Empty, it is a faint frame; with a machine
## it shows the machine, its level on a small shield and what is in it. When
## the ingredients make a recipe a green play button appears: tap to start.
## While it cooks a ring fills round it with the time left; when it is done
## the result sits on top of it: tap to send it to the board. Tap it any other
## time (or press and hold) to open its panel. Drag a machine onto another
## slot to move it there; drag board items onto it to load it.

signal opened(uid: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")
const Picto := preload("res://scripts/picto.gd")
const TAP_DISTANCE := 24.0
const LONG_PRESS := 0.5
const HOLD_TO_PICK := 0.3     # press and hold this long to pick a station up (a quick swipe scrolls the rows)
const BROWN := Color("4a2c1a")
const GREEN := Color("4caf3a")
## Dock art for a machine, when there is some, instead of its sheet picture.
const DOCK_ART := {"cutting_board": "station_board"}
## Mr.Salmi's station pictures from the reference sheets, where there is one
const REF_ART := {}   # the reference's empty boards and bowls are out: the stations keep their filled pictures (Mr.Salmi)

var slot := 0
var uid := -1                  # the machine in this slot, or -1
var _picture: TextureRect
var _result: TextureRect       # what a finished machine made
var _contents: Control
var _level: Control
var _play: Control
var _time_label: Label
var _card_art: Texture2D = load("res://assets/ui/workshop/station_card.png") if ResourceLoader.exists("res://assets/ui/workshop/station_card.png") else null
var _card_glow: Texture2D = load("res://assets/ui/workshop/station_card_glow.png") if ResourceLoader.exists("res://assets/ui/workshop/station_card_glow.png") else null
var _name_label: Label         # the station's name, while nothing is in it (its items show instead)
var _press_position := Vector2.ZERO
var _pressed_at := -1.0
var _held_ms := -1             # when the press began (ticks), while the finger is down
var _hovering := false
var _time := 0.0
var _state := ""               # "", "idle", "ready", "running", "done"


func _init() -> void:
	custom_minimum_size = Vector2(112, 176)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_contents = Control.new()
	_contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_contents)
	_result = TextureRect.new()
	_result.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_result.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.material = Juice.shine_material()
	add_child(_result)
	_level = Picto.level_shield("1", 48.0)
	_rosette(_level)
	add_child(_level)
	_play = Control.new()   # a round green button with a white play triangle
	_play.size = Vector2(66, 66)
	_play.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play.draw.connect(func():
		var c := _play.size / 2.0
		_play.draw_circle(c + Vector2(0, 3), c.x, Color("2e7d1e"))
		_play.draw_circle(c, c.x, GREEN)
		_play.draw_arc(c, c.x, 0, TAU, 32, BROWN, 2.5, true))
	var triangle := GlyphScript.new("play", 42.0, Color.WHITE)
	triangle.position = Vector2(15, 12)
	_play.add_child(triangle)
	add_child(_play)
	_name_label = UiKit.label("", 25, Color("5a3214"))
	_name_label.add_theme_font_override("font", UiKit.FONT_BOLD)
	_name_label.add_theme_color_override("font_outline_color", Color("fff3d6"))   # a soft cream edge, so the name stands out
	_name_label.add_theme_constant_override("outline_size", 6)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_name_label.add_theme_constant_override("line_spacing", -6)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_name_label)
	_time_label = UiKit.label("", 27, Color.WHITE, true)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_time_label)
	resized.connect(_place)


func _place() -> void:
	var side := minf(size.x, size.y - 40.0)
	_picture.size = Vector2(side, side) * 0.82
	# Centred in the space above the ingredients, so a tall slot looks full
	_picture.position = Vector2((size.x - _picture.size.x) / 2.0, maxf(4.0, (size.y - 56.0 - _picture.size.y) / 2.0))
	_result.size = Vector2(side, side) * 0.66
	_result.position = Vector2((size.x - _result.size.x) / 2.0, _picture.position.y - 2.0)
	_contents.position = Vector2(0, size.y - 52)
	_contents.size = Vector2(size.x, 50)
	_lay_contents()
	_level.position = Vector2(-4, -4)
	_play.position = Vector2(size.x - _play.size.x + 4, -6)
	_name_label.size = Vector2(size.x - 12, 54)
	_name_label.position = Vector2(6, size.y - 60)
	_time_label.size = Vector2(size.x, 34)
	_time_label.position = Vector2(0, size.y - 40)
	queue_redraw()


func machine() -> Dictionary:
	return GameState.machine(uid) if uid >= 0 else {}


func refresh() -> void:
	var m := GameState.machine_at(slot)
	uid = int(m["uid"]) if not m.is_empty() else -1
	var state := ""
	if not m.is_empty():
		if GameState.machine_done(m):
			state = "done"
		elif GameState.machine_running(m):
			state = "running"
		elif not GameState.machine_ready_recipe(m).is_empty():
			state = "ready"
		else:
			state = "idle"
	if state == "done" and _state == "running":
		Juice.sparkle_burst(self, size / 2.0, 8, size.x * 0.7, 40.0)
	_state = state
	_picture.visible = state != ""
	_level.visible = state != ""
	_play.visible = state == "ready"
	_result.visible = state == "done"
	_time_label.visible = state == "running"
	if state != "":
		var kind: String = m["kind"]
		_picture.texture = Juice.texture(DOCK_ART[kind]) if DOCK_ART.has(kind) else GameData.texture(kind)
		if REF_ART.has(kind) and ResourceLoader.exists(REF_ART[kind]):
			_picture.texture = load(REF_ART[kind])
		_picture.modulate = Color(0.8, 0.8, 0.8) if state == "running" else Color.WHITE
		_level.get_child(0).text = str(int(m["level"]))
		if state == "done":
			_result.texture = GameData.texture(m["recipe"])
	_show_contents(m if state in ["idle", "ready"] else {})
	# Empty: the station's name sits where its items would be
	_name_label.visible = state == "idle" and (m["contents"] as Array).is_empty()
	if _name_label.visible:
		_name_label.text = str(GameData.machines[m["kind"]]["name"]).capitalize()
	_update_time()
	queue_redraw()


func _show_contents(m: Dictionary) -> void:
	for child in _contents.get_children():
		child.queue_free()
	if m.is_empty():
		return
	for id in m["contents"]:
		var icon := UiKit.picture(GameData.texture(id), 40.0)
		icon.material = Juice.shine_material()
		_contents.add_child(icon)
	_lay_contents()


## Lines the ingredients up across the bottom of the tile, overlapping when
## there are many.
func _lay_contents() -> void:
	var icons := _contents.get_children().filter(func(c): return not c.is_queued_for_deletion())
	if icons.is_empty():
		return
	var side := 48.0
	var step := minf(side - 4.0, (size.x - 8.0 - side) / maxf(1.0, icons.size() - 1.0))
	var width := side + step * (icons.size() - 1)
	for k in icons.size():
		icons[k].size = Vector2(side, side)
		icons[k].position = Vector2((size.x - width) / 2.0 + step * k, 0)


func _update_time() -> void:
	var m := machine()
	if _state == "running":
		_time_label.text = GameState.time_text(GameState.machine_seconds_left(m))


func _process(delta: float) -> void:
	_time += delta
	if uid >= 0:
		var m := machine()
		if _state == "running" and not GameState.machine_running(m):
			refresh()
		elif _state == "running":
			_update_time()
			queue_redraw()
	if _play.visible:
		_play.pivot_offset = _play.size / 2.0
		_play.scale = Vector2.ONE * (1.0 + 0.08 * sin(_time * 6.0))
	if _result.visible:
		_result.position.y = 2.0 - 6.0 * absf(sin(_time * 3.0))
		queue_redraw()   # the gold blink
	# Lifts a little once held long enough to pick up
	var lift := 1.08 if uid >= 0 and held_to_pick() and not get_viewport().gui_is_dragging() else 1.0
	if absf(_picture.scale.x - lift) > 0.001:
		_picture.pivot_offset = _picture.size / 2.0
		_picture.scale = _picture.scale.lerp(Vector2.ONE * lift, minf(1.0, delta * 14.0))
	var over := get_viewport().gui_is_dragging() and get_global_rect().has_point(get_global_mouse_position())
	if over != _hovering:
		_hovering = over
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	if uid < 0:
		# An empty slot: a soft frame with a faint dashed edge, so a free spot shows
		draw_style_box(UiKit.box(Color(1, 1, 1, 0.16 if not _hovering else 0.35), 18), r)
		var dash := Color(1, 1, 1, 0.5)
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4:
			var a: Vector2 = corners[k]
			var b: Vector2 = corners[(k + 1) % 4]
			var steps := 6
			for s in steps:
				if s % 2 == 0:
					draw_line(a.lerp(b, float(s) / steps), a.lerp(b, float(s + 1) / steps), dash, 2.0, true)
		return
	if true:
		# The reference's light card, gold-edged while hovered
		var st := StyleBoxFlat.new()
		st.bg_color = Color("fffaf0")
		st.set_corner_radius_all(16)
		st.set_border_width_all(6)   # a honey-wood edge: there, but thinner than the old wooden card
		st.border_color = Color("b47c43") if not _hovering else UiKit.SUN
		st.shadow_color = Color(0.3, 0.15, 0.0, 0.25)
		st.shadow_size = 4
		st.shadow_offset = Vector2(0, 3)
		if _state == "done":
			# A dish is ready: a warm gold glow round the card, as in the reference
			var glow_pulse := 0.5 + 0.5 * sin(_time * 4.0)
			st.border_color = Color("f5c242")
			st.shadow_color = Color(1.0, 0.82, 0.25, 0.55 + 0.3 * glow_pulse)
			st.shadow_size = 18
			st.shadow_offset = Vector2.ZERO
		draw_style_box(st, r)
	elif _card_art:
		# Mr.Salmi's wooden station card; the glowing one while hovered or done
		var st := StyleBoxTexture.new()
		st.texture = _card_glow if (_hovering or _state == "done") and _card_glow else _card_art
		st.texture_margin_left = 54
		st.texture_margin_right = 54
		st.texture_margin_top = 54
		st.texture_margin_bottom = 54
		draw_style_box(st, Rect2(Vector2(-4, -4), size + Vector2(8, 8)))
	else:
		draw_style_box(UiKit.box(Color(1, 0.97, 0.88, 0.9 if not _hovering else 1.0), 18, 0, 3,
				Color("c98a4b") if not _hovering else UiKit.SUN), r)
	if _state == "running":
		var m := machine()
		var total := float(GameData.recipe_seconds(m["recipe"], int(m["level"])))
		var done := clampf(1.0 - GameState.machine_seconds_left(m) / maxf(total, 1.0), 0.0, 1.0)
		var c := Vector2(size.x / 2.0, _picture.position.y + _picture.size.y / 2.0)
		var radius := _picture.size.x * 0.46
		draw_arc(c, radius, 0, TAU, 48, Color(0, 0, 0, 0.25), 9.0, true)
		draw_arc(c, radius, -PI / 2.0, -PI / 2.0 + TAU * done, 48, GREEN, 9.0, true)
		draw_style_box(UiKit.box(Color(0.1, 0.2, 0.3, 0.7), 12), Rect2(6, size.y - 32, size.x - 12, 28))
	elif _state == "done":
		# Finished: the whole tile blinks with a gold edge until the dish is
		# taken out to the board (the order card waits until then).
		var pulse := 0.5 + 0.5 * sin(_time * 5.0)
		draw_style_box(UiKit.box(Color(1, 0.85, 0.25, 0.18 + 0.22 * pulse), 18, 0, 6,
				Color(1, 0.78, 0.1, 0.55 + 0.45 * pulse)), r)
		draw_circle(_result.position + _result.size / 2.0, _result.size.x * 0.55, Color(1, 0.9, 0.4, 0.35 + 0.3 * pulse))
		# Little gold twinkles round the edge
		var spots := [Vector2(0.08, 0.12), Vector2(0.9, 0.2), Vector2(0.14, 0.78), Vector2(0.86, 0.86), Vector2(0.5, 0.04)]
		for k in spots.size():
			var t := 0.5 + 0.5 * sin(_time * 3.0 + k * 1.7)
			var at: Vector2 = spots[k] * size
			var arm := 6.0 + 8.0 * t
			var col := Color(1.0, 0.93, 0.55, 0.35 + 0.65 * t)
			draw_line(at - Vector2(arm, 0), at + Vector2(arm, 0), col, 3.0, true)
			draw_line(at - Vector2(0, arm), at + Vector2(0, arm), col, 3.0, true)
			draw_circle(at, 3.0 + 2.0 * t, col)


func _gui_input(event: InputEvent) -> void:
	if uid < 0:
		return
	if event is InputEventMouseMotion and _held_ms >= 0 and not held_to_pick() \
			and event.position.distance_to(_press_position) >= TAP_DISTANCE:
		_held_ms = -1   # moved before holding: a swipe through the rows
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			_held_ms = -1
		if event.pressed:
			_press_position = event.position
			_pressed_at = GameState.now()
			_held_ms = Time.get_ticks_msec()
		elif _pressed_at >= 0.0 and event.position.distance_to(_press_position) < TAP_DISTANCE:
			var held := GameState.now() - _pressed_at
			_pressed_at = -1.0
			pivot_offset = size / 2.0
			scale = Vector2(0.92, 0.92)
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
			if held >= LONG_PRESS:
				opened.emit(uid)
			elif _state == "done":
				GameState.machine_collect(uid)
			elif _state == "ready":
				GameState.machine_start(uid)
			else:
				opened.emit(uid)


## Forgets a press (the grid took it as a swipe through the rows).
func cancel_hold() -> void:
	_held_ms = -1
	_pressed_at = -1.0


## Whether the finger has stayed down long enough to pick the station up.
func held_to_pick() -> bool:
	return _held_ms >= 0 and Time.get_ticks_msec() - _held_ms >= int(HOLD_TO_PICK * 1000.0)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if uid < 0 or not held_to_pick():
		return null   # a quick move is a swipe through the rows, not a pick-up
	_held_ms = -1
	var preview := Control.new()
	var picture := TextureRect.new()
	picture.texture = _picture.texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size = _picture.size * 1.1
	picture.position = -picture.size / 2.0
	preview.add_child(picture)
	set_drag_preview(preview)
	return {"type": "machine", "uid": uid}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.get("type") == "board_item":
		return uid >= 0
	return data.get("type") == "machine" and int(data["uid"]) != uid


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if data.get("type") == "board_item":
		GameState.machine_drop(uid, int(data["index"]))
	else:
		GameState.move_machine(int(data["uid"]), slot)


## Swaps the blue shield for Mr.Salmi's blue rosette, keeping its number.
static func _rosette(shield: Control) -> void:
	var art := "res://assets/ui/ref/rosette_blue.png"
	if not ResourceLoader.exists(art) or not shield is TextureRect:
		return
	shield.texture = load(art)
	shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shield.size = Vector2(shield.size.x * 1.1, shield.size.y * 1.15)
	var number: Label = shield.get_child(0)
	number.offset_bottom = -shield.size.y * 0.3
	number.add_theme_color_override("font_outline_color", Color("1d4f80"))
