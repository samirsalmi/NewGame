extends Panel
## One board cell. Shows its item, starts drags, takes drops, and reports taps.

signal tapped(index: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")
const TAP_DISTANCE := 24.0
const GOLD := Color("ffd23f")

var index := 0
var _item_id := ""
var _icon: TextureRect
var _label: Label
var _tick: Control
var _lock: Control
var _press_position := Vector2.ZERO
var _style_light: StyleBox
var _style_dark: StyleBox
var _style_locked: StyleBox
var _brackets: Control          # glowing gold corners when selected
var selected := false
var _bracket_art: Texture2D
var _time := 0.0
var _next_glint := 0.0
var _helpful := false         # an order needs this item (for a recipe on the way): light green behind it
var _helpful_style: StyleBox


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	# Warm stone and honey-wood tiles in a checker, and green garden ones with a padlock when locked.
	_style_light = Juice.box("tile_stone")
	_style_dark = Juice.box("tile_wood")
	if ResourceLoader.exists("res://assets/ui/ref/tile_sand.png"):
		_style_light.texture = load("res://assets/ui/ref/tile_sand.png")   # Mr.Salmi's sand tile
	_style_locked = Juice.box("tile_grass")
	_style_locked.modulate_color = Color(0.9, 0.95, 0.88)
	if ResourceLoader.exists("res://assets/ui/ref/tile_grass_ref.png"):
		_style_locked.texture = load("res://assets/ui/ref/tile_grass_ref.png")
		_style_locked.modulate_color = Color.WHITE
	elif ResourceLoader.exists("res://assets/ui/workshop/tile_grass_leafy.png"):
		# Mr.Salmi's leafy garden tile
		_style_locked.texture = load("res://assets/ui/workshop/tile_grass_leafy.png")
		_style_locked.modulate_color = Color(0.86, 0.9, 0.74)   # the softer, deeper green of the reference
	_next_glint = randf_range(2.0, 9.0)
	_helpful_style = UiKit.box(Color(0.56, 0.86, 0.42, 0.5), 18, 0, 3, Color(0.42, 0.74, 0.3, 0.55))

	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon.offset_left = 3
	_icon.offset_top = 2
	_icon.offset_right = -3
	_icon.offset_bottom = -6
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.material = Juice.shine_material()   # glossy fruit and vegetables
	add_child(_icon)

	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", UiKit.PLUM)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	# Green tick: a customer wants this item.
	_tick = GlyphScript.new("check", 44.0)
	_tick.position = Vector2(2, 2)
	add_child(_tick)

	_lock = GlyphScript.new("lock", 84.0)
	add_child(_lock)

	_brackets = Control.new()
	_brackets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_brackets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brackets.z_index = 4
	_brackets.visible = false
	_brackets.draw.connect(_draw_brackets)
	add_child(_brackets)


func _ready() -> void:
	resized.connect(func():
		_icon.pivot_offset = _icon.size / 2.0
		_lock.position = (size - _lock.size) / 2.0)


static func _box(color: Color) -> StyleBoxFlat:
	return UiKit.box(color, 24)


func _draw() -> void:
	if _helpful:
		draw_style_box(_helpful_style, Rect2(Vector2(6, 6), size - Vector2(12, 12)))
	# A soft drop shadow under the item, offset away from the sun, so it sits on the tile.
	if _item_id != "" and _icon.visible:
		var centre := Vector2(size.x * 0.53, size.y * 0.85)
		for layer in 3:
			var grow := 1.0 + layer * 0.16
			var points := PackedVector2Array()
			for k in 28:
				var a := TAU * k / 28.0
				points.append(centre + Vector2(cos(a) * size.x * 0.3 * grow, sin(a) * size.y * 0.075 * grow))
			draw_colored_polygon(points, Color(0.29, 0.17, 0.1, 0.13 - layer * 0.035))


## The glowing gold corner brackets (art), breathing while the item is selected.
func _draw_brackets() -> void:
	if _bracket_art == null:
		_bracket_art = Juice.texture("select_brackets")
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	var side := size.x * (1.16 + 0.06 * pulse)
	var r := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
	_brackets.draw_texture_rect(_bracket_art, r, false, Color(1, 1, 1, 0.8 + 0.2 * pulse))


func set_selected(on: bool) -> void:
	if on == selected:
		return
	selected = on
	_brackets.visible = on
	if on:
		Juice.sparkle_burst(self, size / 2.0, 5, size.x * 0.55, 34.0)
		Juice.glint(_icon, 0.5)


func _process(delta: float) -> void:
	_time += delta
	if selected:
		_brackets.queue_redraw()
	if _item_id != "" and GameData.is_item(_item_id):
		_next_glint -= delta
		if _next_glint <= 0.0:
			_next_glint = randf_range(5.0, 11.0)
			Juice.glint(_icon)


var _star: TextureRect   # Mr.Salmi's blue star with the item's step on its chain


func _make_star() -> void:
	var art := "res://assets/ui/ref/item_star_badge.png"
	if not ResourceLoader.exists(art):
		return
	_star = TextureRect.new()
	_star.texture = load(art)
	_star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star.size = Vector2(40, 40)
	_star.position = Vector2(2, 2)
	_star.z_index = 2
	var n := UiKit.label("1", 19, Color.WHITE)
	n.add_theme_font_override("font", UiKit.FONT_BOLD)
	n.add_theme_color_override("font_outline_color", Color("1d4f80"))
	n.add_theme_constant_override("outline_size", 5)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	n.offset_top = 2
	_star.add_child(n)
	add_child(_star)


func refresh(wanted: Dictionary, helpful := {}) -> void:
	pass   # (blue star badges removed at Mr.Salmi's request)
	var open := GameState.is_open(index)
	_item_id = GameState.board[index] if open else ""
	var dark := (index % GameState.columns() + index / GameState.columns()) % 2 == 1
	add_theme_stylebox_override("panel", (_style_dark if dark else _style_light) if open else _style_locked)
	_lock.visible = not open
	_lock.position = (size - _lock.size) / 2.0
	_icon.visible = _item_id != ""
	_icon.modulate = Color.WHITE
	_label.visible = false
	_tick.visible = _item_id != "" and wanted.has(_item_id)
	_helpful = _item_id != "" and not _tick.visible and helpful.has(_item_id)
	if _star:
		var tier := GameData.tier(_item_id) if _item_id != "" else 0
		_star.visible = tier > 0
		_star.get_child(0).text = str(tier)
	if _item_id != "":
		_icon.texture = GameData.texture(_item_id)
		if not GameData.has_art(_item_id):
			_label.text = GameData.display_name(_item_id)
			_label.visible = true
	queue_redraw()


func is_helpful() -> bool:
	return _helpful


func pop() -> void:
	_icon.pivot_offset = _icon.size / 2.0
	_icon.scale = Vector2(0.2, 0.2)
	create_tween().tween_property(_icon, "scale", Vector2.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func squash() -> void:
	_icon.pivot_offset = _icon.size / 2.0
	_icon.scale = Vector2(1.35, 0.75)
	var tween := create_tween()
	tween.tween_property(_icon, "scale", Vector2(0.9, 1.15), 0.08)
	tween.tween_property(_icon, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
	_sparkle()


func _sparkle() -> void:
	# A flash, an expanding ring and a burst of coloured stars.
	var flash := Panel.new()
	flash.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.9)))
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	move_child(flash, 0)
	var fade := create_tween()
	fade.tween_property(flash, "modulate:a", 0.0, 0.3)
	fade.tween_callback(flash.queue_free)

	var ring := GlyphScript.new("ring", size.x, UiKit.SUN)
	ring.position = Vector2.ZERO
	ring.scale = Vector2(0.4, 0.4)
	ring.z_index = 5
	add_child(ring)
	var grow := create_tween().set_parallel()
	grow.tween_property(ring, "scale", Vector2(1.5, 1.5), 0.4).set_ease(Tween.EASE_OUT)
	grow.tween_property(ring, "modulate:a", 0.0, 0.4)
	grow.chain().tween_callback(ring.queue_free)

	Juice.sparkle_burst(self, size / 2.0, 9, size.x * 0.85, 60.0)
	for k in 6:   # a few small coloured stars too
		var colour: Color = UiKit.FESTIVE[k % UiKit.FESTIVE.size()]
		var star := GlyphScript.new("sparkle", randf_range(18.0, 28.0), colour)
		star.position = size / 2.0 - star.size / 2.0
		star.z_index = 5
		add_child(star)
		var direction := Vector2.RIGHT.rotated(TAU * k / 6.0 + randf() * 0.6)
		var tween := create_tween().set_parallel()
		tween.tween_property(star, "position", star.position + direction * size.x * randf_range(0.45, 0.7), 0.45) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(star, "rotation", randf_range(-3.0, 3.0), 0.45)
		tween.tween_property(star, "modulate:a", 0.0, 0.45).set_delay(0.15)
		tween.chain().tween_callback(star.queue_free)
	Juice.glint(_icon, 0.45)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_DISTANCE:
			tapped.emit(index)


func _get_drag_data(_at_position: Vector2) -> Variant:
	if not GameState.is_open(index) or _item_id == "":
		return null
	var preview := Control.new()
	var picture := TextureRect.new()
	picture.texture = _icon.texture
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size = size * 1.15
	picture.position = -picture.size / 2.0
	preview.add_child(picture)
	set_drag_preview(preview)
	_icon.modulate = Color(1, 1, 1, 0.3)
	return {"type": "board_item", "index": index}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "board_item" \
			and data["index"] != index and GameState.is_open(index)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.move_item(int(data["index"]), index)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_icon.modulate = Color.WHITE
