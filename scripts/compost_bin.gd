extends PanelContainer
## The compost bin in the dock below the board. Drag items you don't need onto
## it: each fills the bar, higher tiers more, and a full bar makes a bag of
## compost, which goes to the farm to speed up crops. The bin
## shows empty art while it holds nothing and full art otherwise.

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const TAP_DISTANCE := 24.0

var _picture: TextureRect
var _bar: ProgressBar
var _bar_text: Label
var _hint: Label
var _badge: Control
var _empty_tex: Texture2D
var _full_tex: Texture2D
var _press_position := Vector2.ZERO
var _hovering := false


func _init() -> void:
	# An icon with the other buttons beside the stations: the bin, a thin fill
	# bar under it, and a badge with the bags to sell. No words.
	custom_minimum_size = Vector2(100, 132)
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_empty_tex = Juice.texture("compost_empty")
	_full_tex = Juice.texture("compost_full")

	# Under the stall: the bin's picture on the left, its bar and hint beside it.
	var across := VBoxContainer.new()
	across.add_theme_constant_override("separation", 2)
	across.alignment = BoxContainer.ALIGNMENT_CENTER
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(across)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(88, 82)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(_picture)
	across.add_child(stack)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(62, 10)   # small, so it sits inside the square's frame
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.add_theme_stylebox_override("background", UiKit.box(Color(0.25, 0.15, 0.08, 0.45), 5, 0, 0, Color.TRANSPARENT))
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_theme_stylebox_override("fill", _bar_fill())
	stack.add_child(_bar)
	_bar_text = UiKit.label("", 22, Color.WHITE, true)
	_bar_text.visible = false
	_bar_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_bar.add_child(_bar_text)
	_hint = UiKit.label("", 22, UiKit.PLUM_SOFT)
	_hint.visible = false
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_hint)

	_badge = Juice.Badge.new(46.0)
	_picture.add_child(_badge)


func _ready() -> void:
	_picture.resized.connect(func(): _badge.place(Vector2(_picture.size.x - 12, -6)))
	_picture.pivot_offset = _picture.custom_minimum_size / 2.0
	GameState.composted.connect(_on_composted)
	refresh()


static func _bar_fill() -> StyleBox:
	# A brown-green compost bar, so it reads differently from the XP bar
	var b := UiKit.box(Color("7a9a3a"), 5, 0, 2, Color("4e6a1e"))
	return b


func refresh() -> void:
	var cap := GameState.compost_capacity()
	_bar.max_value = cap
	_bar.value = GameState.compost_fill
	_bar_text.text = "%d / %d" % [GameState.compost_fill, cap]
	var holding := GameState.compost_fill > 0 or GameState.compost_bags > 0
	_picture.texture = _full_tex if holding else _empty_tex
	_badge.set_text(str(GameState.compost_bags) if GameState.compost_bags > 0 else "")
	_hint.text = "For the farm" if GameState.compost_bags > 0 else "Drop items here"


func _on_composted(_bags_made: int) -> void:
	_picture.pivot_offset = _picture.size / 2.0
	_picture.scale = Vector2(1.18, 0.86)
	var t := create_tween()
	t.tween_property(_picture, "scale", Vector2(0.95, 1.06), 0.1)
	t.tween_property(_picture, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
	Juice.sparkle_burst(self, _picture.position + _picture.size / 2.0, 5, 90.0, 44.0)


func _process(_delta: float) -> void:
	# Glow while an item is dragged over the bin
	var over := get_viewport().gui_is_dragging() and get_global_rect().has_point(get_global_mouse_position())
	if over != _hovering:
		_hovering = over
		modulate = Color(1.12, 1.1, 0.95) if over else Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_DISTANCE:
			GameState.tap_compost_bin()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.compost(int(data["index"]))
