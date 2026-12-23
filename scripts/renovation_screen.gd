extends Control
## A restaurant's renovation, on its own screen. The room fills the screen; the
## next task waits as a round icon on the spot it changes. Tap it, a card offers
## the task for its coins, and once bought the room changes right there: that
## part of the next picture pops in with a puff of dust, then the whole picture
## settles. Every state is one whole picture of the room, made by editing the
## finished picture one thing at a time (tools/renovation_diff.py), so nothing
## ever floats or stands in the wrong place.

signal closed

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")

const TOP := 170.0           # height of the bar with the back button and coins
const ICON_SIDE := 132.0
const POP_TIME := 0.55
const SETTLE_TIME := 0.35

var restaurant := ""
var _states: Array = []      # Texture2D per state, dirtiest first
var _backs: Array = []       # tiny copy of each state, stretched into a soft blur behind the room
var _from_back: Texture2D
var _boxes: Array = []       # per step (1-based state index - 1): Rect2 in fractions
var _icons: Array = []       # per step: Texture2D or null
var _anim := -1.0            # seconds into the change, or -1
var _from: Texture2D
var _changed := Rect2()      # box of the step being shown, in fractions
var _task_buttons: Array = []
var _popup: Control
var _coins_label: Label
var _progress_label: Label
var _time := 0.0


func setup(id: String) -> void:
	restaurant = id
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var scene := str(GameState.restaurant_data(id).get("scene", ""))
	var k := 0
	while true:
		var path := "res://assets/%s/state_%02d.jpg" % [scene, k]
		if not ResourceLoader.exists(path):
			break
		_states.append(load(path))
		var back := "res://assets/%s/bg_%02d.jpg" % [scene, k]
		_backs.append(load(back) if ResourceLoader.exists(back) else null)
		k += 1
	var layout: Dictionary = {}
	var json_path := "res://data/renovation_%s.json" % id
	if FileAccess.file_exists(json_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
		if parsed is Dictionary:
			layout = parsed
	var steps: Array = layout.get("steps", [])
	for i in steps.size():
		var b: Array = steps[i].get("box", [0.4, 0.4, 0.6, 0.6])
		_boxes.append(Rect2(float(b[0]), float(b[1]), float(b[2]) - float(b[0]), float(b[3]) - float(b[1])))
		var icon_path := "res://assets/%s/icon_%02d.png" % [scene, i + 1]
		_icons.append(load(icon_path) if ResourceLoader.exists(icon_path) else null)
	_build_bar()
	_refresh_tasks()


func _ready() -> void:
	resized.connect(_refresh_tasks)
	_refresh_tasks.call_deferred()   # the screen has its real size by then


## How many renovation pictures this restaurant has (states).
func state_count() -> int:
	return _states.size()


func _state_now() -> int:
	return clampi(GameState.steps_done(restaurant), 0, maxi(0, _states.size() - 1))


## Where the room picture sits on screen: the whole room shows under the bar, as wide as
## the screen allows (a sliver of the side walls may be cut on tall phones), centred
## a little below the middle so the task card has room above it.
func room_rect() -> Rect2:
	var area := Rect2(0, TOP, size.x, size.y - TOP)
	if _states.is_empty():
		return area
	var tex: Texture2D = _states[0]
	var fit := minf(area.size.x / tex.get_width(), area.size.y / tex.get_height())
	var scale := fit * 1.08
	var s := Vector2(tex.get_width(), tex.get_height()) * scale
	var gap := maxf(0.0, area.size.y - s.y)
	return Rect2(Vector2(area.position.x + (area.size.x - s.x) / 2.0, area.position.y + gap * 0.55), s)


## The soft backdrop fills the screen behind the room.
func _back_rect() -> Rect2:
	var area := Rect2(0, TOP, size.x, size.y - TOP)
	var tex: Texture2D = _states[0] if not _states.is_empty() else null
	if tex == null:
		return area
	var scale := maxf(area.size.x / tex.get_width(), area.size.y / tex.get_height()) * 1.05
	var s := Vector2(tex.get_width(), tex.get_height()) * scale
	return Rect2(area.position + (area.size - s) / 2.0, s)


func _to_screen(box: Rect2) -> Rect2:
	var r := room_rect()
	return Rect2(r.position + box.position * r.size, box.size * r.size)


# --- The bar ---------------------------------------------------------------------

func _build_bar() -> void:
	var bar := PanelContainer.new()
	# A cream bar with a honey-wood edge (Mr.Salmi's restyle)
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color("fff8ea")
	bar_style.border_width_bottom = 8
	bar_style.border_color = Color("c8925a")
	bar_style.corner_radius_bottom_left = 36
	bar_style.corner_radius_bottom_right = 36
	bar_style.shadow_color = Color(0.3, 0.15, 0.0, 0.3)
	bar_style.shadow_size = 8
	bar_style.shadow_offset = Vector2(0, 4)
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.position = Vector2.ZERO
	bar.size = Vector2(0, TOP)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_bottom = TOP
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	bar.add_child(row)
	var back := Button.new()
	back.name = "BackButton"
	UiKit.style_button(back, "blue", 30, 14)
	back.custom_minimum_size = Vector2(120, 110)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var arrow := GlyphScript.new("back", 60.0, Color.WHITE)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(arrow)
	back.resized.connect(func(): arrow.position = (back.size - arrow.size) / 2.0 - Vector2(0, 4))
	back.pressed.connect(close)
	row.add_child(back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	var place := UiKit.label(str(GameState.restaurant_data(restaurant).get("name", "")), 46, Color("5a3214"))
	place.add_theme_font_override("font", UiKit.FONT_BOLD)
	titles.add_child(place)
	_progress_label = UiKit.label("", 32, Color("7a5534"), false)
	titles.add_child(_progress_label)
	row.add_child(titles)
	var coins := HBoxContainer.new()
	coins.add_theme_constant_override("separation", 10)
	coins.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coins.add_child(GlyphScript.new("coin", 64.0))
	_coins_label = UiKit.label("", 42, Color("5a3214"))
	_coins_label.add_theme_font_override("font", UiKit.FONT_BOLD)
	coins.add_child(_coins_label)
	row.add_child(coins)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(12, 0)
	row.add_child(pad)
	for side in ["left", "right"]:
		bar.add_theme_constant_override("margin_" + side, 20)


func _refresh_bar() -> void:
	if _coins_label:
		_coins_label.text = str(GameState.renovation_money())   # what renovation can spend
	if _progress_label:
		var total := GameState.restaurant_steps(restaurant).size()
		_progress_label.text = "%d/%d" % [mini(GameState.steps_done(restaurant), total), total]


# --- Task icons -------------------------------------------------------------------

## The next task as a round icon on its spot; the two after it dim and locked.
func _refresh_tasks() -> void:
	for b in _task_buttons:
		remove_child(b)   # so the new icons can take the same names
		b.queue_free()
	_task_buttons = []
	_refresh_bar()
	var steps := GameState.restaurant_steps(restaurant)
	var done := GameState.steps_done(restaurant)
	for k in 3:
		var step := done + k
		if step >= steps.size() or step >= _boxes.size():
			break
		var icon := _TaskIcon.new()
		icon.name = "Task%d" % step
		icon.picture = _icons[step]
		icon.active = k == 0
		icon.size = Vector2(ICON_SIDE, ICON_SIDE) * (1.0 if k == 0 else 0.72)
		var box := _to_screen(_boxes[step])
		var at := box.get_center() - icon.size / 2.0
		at.x = clampf(at.x, 8.0, size.x - icon.size.x - 8.0)
		at.y = clampf(at.y, TOP + 8.0, size.y - icon.size.y - 8.0)
		icon.position = at
		if k == 0:
			icon.pressed.connect(func(): open_task())
		add_child(icon)
		_task_buttons.append(icon)


## The card for the next task: what it is, its picture and its price.
func open_task() -> void:
	var step := GameState.next_renovation(restaurant)
	if step.is_empty() or _anim >= 0.0:
		return
	_close_popup()
	var index := GameState.steps_done(restaurant)
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.05, 0.02, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and not e.pressed:
			_close_popup())
	add_child(dim)
	_popup = dim
	var card := PanelContainer.new()
	card.name = "TaskCard"
	card.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("fff6e6"), 40, 10, 6, Color("c98a3c")), 40, 34))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(column)
	var title := UiKit.label(str(step["name"]), 44, Color("4a2c1a"), false)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	if index < _icons.size() and _icons[index]:
		var pic := TextureRect.new()
		pic.texture = _icons[index]
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(300, 300)
		column.add_child(pic)
	var price := int(step["coins"])
	var buy := Button.new()
	buy.name = "BuyButton"
	buy.text = "%d" % price
	UiKit.style_button(buy, "green", 44, 40)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		buy.get_theme_stylebox(state).content_margin_left = 96
	buy.custom_minimum_size = Vector2(300, 110)
	buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var coin := GlyphScript.new("coin", 66.0)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy.add_child(coin)
	buy.resized.connect(func(): coin.position = Vector2(20, (buy.size.y - UiKit.BUTTON_LIP - coin.size.y) / 2.0))
	buy.disabled = GameState.renovation_money() < price
	buy.pressed.connect(buy_task)
	column.add_child(buy)
	# Renovation only spends the coins above what is kept for the stalls
	var note := UiKit.label("Renovation money: %d (coins above %d)" % [GameState.renovation_money(), GameState.stall_reserve()], 26, Color("6b4a2e"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	dim.add_child(card)
	card.resized.connect(func(): card.position = (size - card.size) / 2.0)
	card.position = (size - card.get_combined_minimum_size()) / 2.0
	card.pivot_offset = card.get_combined_minimum_size() / 2.0
	card.scale = Vector2(0.85, 0.85)
	card.create_tween().tween_property(card, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _close_popup() -> void:
	if is_instance_valid(_popup):
		_popup.queue_free()
	_popup = null


## Pays for the next task and plays the change.
func buy_task() -> void:
	var index := GameState.steps_done(restaurant)
	var before := _state_now()
	if not GameState.renovate(restaurant):
		return
	_close_popup()
	_refresh_tasks()
	if index < _boxes.size() and before < _states.size():
		_from = _states[before]
		_from_back = _backs[before] if before < _backs.size() else null
		_changed = _boxes[index]
		_anim = 0.0
		var box := _to_screen(_changed)
		Juice.sparkle_burst(self, box.get_center(), 12, maxf(box.size.x, 120.0) * 0.7, 54.0)
	if GameState.restaurant_finished(restaurant):
		_celebrate()


func _celebrate() -> void:
	var banner := VBoxContainer.new()
	banner.name = "Finished"
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var medal := TextureRect.new()
	medal.texture = load("res://assets/ui/medal.png") if ResourceLoader.exists("res://assets/ui/medal.png") else null
	medal.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	medal.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	medal.custom_minimum_size = Vector2(260, 260)
	banner.add_child(medal)
	var words := UiKit.label("Renovated!", 72, Color.WHITE, true)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_child(words)
	add_child(banner)
	banner.position = Vector2(0, size.y * 0.3)
	banner.size = Vector2(size.x, 400)
	banner.modulate.a = 0.0
	var tween := banner.create_tween()
	tween.tween_interval(POP_TIME + SETTLE_TIME)
	tween.tween_property(banner, "modulate:a", 1.0, 0.3)
	tween.tween_interval(2.2)
	tween.tween_property(banner, "modulate:a", 0.0, 0.5)
	tween.tween_callback(banner.queue_free)


func close() -> void:
	closed.emit()
	queue_free()


# --- Drawing ----------------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	if _anim >= 0.0:
		_anim += delta
		if _anim > POP_TIME + SETTLE_TIME:
			_anim = -1.0
	queue_redraw()
	if _coins_label and _coins_label.text != str(GameState.renovation_money()):
		_refresh_bar()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("2b1a0e"))
	if _states.is_empty():
		return
	var r := room_rect()
	var now: Texture2D = _states[_state_now()]
	var animating := _anim >= 0.0 and _from != null
	_draw_back(_from_back if animating else _back_now(), 1.0)
	if animating and _anim > POP_TIME:
		_draw_back(_back_now(), clampf((_anim - POP_TIME) / SETTLE_TIME, 0.0, 1.0))
	_draw_room_shadow(r)
	if not animating:
		draw_texture_rect(now, r, false)
		return
	# The old room, the changed part of the new room popping in, then the new room settling over it
	draw_texture_rect(_from, r, false)
	var t := clampf(_anim / POP_TIME, 0.0, 1.0)
	var grow := 0.6 + 0.4 * t + 0.12 * sin(t * PI)
	var src := Rect2(_changed.position * Vector2(now.get_width(), now.get_height()), _changed.size * Vector2(now.get_width(), now.get_height()))
	var dest := _to_screen(_changed)
	var centre := Vector2(dest.get_center().x, dest.end.y)
	var scaled := Rect2(centre - Vector2(dest.size.x * grow / 2.0, dest.size.y * grow), dest.size * grow)
	draw_texture_rect_region(now, scaled, src, Color(1, 1, 1, minf(1.0, t * 2.5)))
	# a puff of dust along the bottom of the change
	for k in 8:
		var a := k * TAU / 8.0
		var d := dest.size.x * (0.25 + 0.45 * t)
		draw_circle(centre + Vector2(cos(a) * d, sin(a) * d * 0.3 - 12.0), maxf(4.0, dest.size.x * 0.07) * (1.0 - t),
				Color(0.9, 0.85, 0.76, 0.75 * (1.0 - t)))
	if _anim > POP_TIME:
		var s := clampf((_anim - POP_TIME) / SETTLE_TIME, 0.0, 1.0)
		draw_texture_rect(now, r, false, Color(1, 1, 1, s))


func _back_now() -> Texture2D:
	var i := _state_now()
	return _backs[i] if i < _backs.size() else null


func _draw_back(tex: Texture2D, alpha: float) -> void:
	if tex == null or alpha <= 0.0:
		return
	draw_texture_rect(tex, _back_rect(), false, Color(0.55, 0.47, 0.4, alpha))


## A soft dark edge under the room so it sits on the backdrop like a doll's house.
func _draw_room_shadow(r: Rect2) -> void:
	for k in 6:
		var g := 6.0 + k * 7.0
		draw_rect(Rect2(r.position + Vector2(-g, -g * 0.6), r.size + Vector2(g * 2.0, g * 1.8)), Color(0.08, 0.05, 0.02, 0.07))


## A round task icon: what the task brings, in a white disc with a gold ring.
class _TaskIcon extends Control:
	signal pressed
	var picture: Texture2D
	var active := true
	var _time := 0.0
	var _down := Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
		pivot_offset = size / 2.0

	func _gui_input(event: InputEvent) -> void:
		if not active or not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
			return
		if event.pressed:
			_down = event.position
			scale = Vector2(0.9, 0.9)
		else:
			scale = Vector2.ONE
			if event.position.distance_to(_down) < 30.0:
				pressed.emit()

	func _process(delta: float) -> void:
		_time += delta
		queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		var radius := size.x / 2.0
		var hop := sin(_time * 3.0) * 4.0 if active else 0.0
		c.y -= hop
		if active:
			draw_circle(c, radius + 10.0 + 4.0 * sin(_time * 4.0), Color(1.0, 0.9, 0.4, 0.35))
		draw_circle(c + Vector2(0, 6), radius, Color(0, 0, 0, 0.25))
		draw_circle(c, radius, Color("fff8ec") if active else Color(0.85, 0.82, 0.78, 0.8))
		draw_arc(c, radius - 3.0, 0, TAU, 48, Color("e7a93a") if active else Color(0.6, 0.55, 0.5), 6.0)
		if picture:
			var side := radius * 1.3
			var tint := Color.WHITE if active else Color(0.5, 0.48, 0.45, 0.7)
			draw_texture_rect(picture, Rect2(c - Vector2(side, side) / 2.0, Vector2(side, side)), false, tint)
		if not active:
			var lc := c + Vector2(radius * 0.55, radius * 0.55)
			draw_circle(lc, radius * 0.3, Color(0.35, 0.27, 0.18))
			draw_rect(Rect2(lc - Vector2(radius * 0.13, radius * 0.06), Vector2(radius * 0.26, radius * 0.18)), Color("f3c13a"))
			draw_arc(lc - Vector2(0, radius * 0.08), radius * 0.09, PI, TAU, 10, Color("f3c13a"), 3.0)
