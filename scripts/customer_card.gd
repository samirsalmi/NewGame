extends Control
## One customer at the counter: the person, big, standing at the left of a
## white order card, with the item they want and what they pay beside them.
## Takes the item it asked for. Pictures come from assets/customers/
## (guest_<n>_full.png, cut by tools/cut_portraits.py); until that art exists a
## plain stand-in shows.

signal order_tapped(id: String)

const SERVE_SIZE := 124.0   # the bell over a ready order: big enough for a thumb

const UiKit := preload("res://scripts/ui_kit.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")
const CARD_TOP := 78.0       # the person's head rises above the card
const FIGURE_WIDTH := 212.0   # a little smaller than before, so a double order fits beside the person
const ICON := 100.0
const TAP_DISTANCE := 24.0
const TAG_SIZE := Vector2(150, 61)
const BROWN := Color("4a2c1a")

static var _figures: Array = []   # whole-figure pictures found in assets/customers/

var seat := 0
var _order := ""
var _body: Control
var _card: PanelContainer
var _slide: Tween
var _figure: Control
var _figure_texture: Texture2D
var _icon: TextureRect
var _pay: Label
var _price: Control
var _xp_row: PanelContainer
var _xp: Label
var _order_box: PanelContainer
var _order_box2: PanelContainer   # the dessert or drink of a double order
var _icon2: TextureRect
var _boxes: HBoxContainer
var _serve: TextureButton
var _got_marks: Array = []        # a tick on each box whose item the customer already has
var _waiting: Control      # a clock while the next guest is on the way
var _send_away: TextureButton
var _ready_tick: Control     # glowing tick: the wanted item is on the board
var _press_position := Vector2.ZERO
var _time := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(500, 412)
	mouse_filter = Control.MOUSE_FILTER_PASS   # lets the row scroll when dragged


func _ready() -> void:
	if _figures.is_empty():
		for k in range(1, 41):
			var path := "res://assets/customers/guest_%d_full.png" % k
			if ResourceLoader.exists(path):
				_figures.append(load(path))
	# Everything sits on one body, so the whole card can slide sideways
	_body = Control.new()
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	# A honey-wood frame with brass corners around a parchment card
	_card = PanelContainer.new()
	_card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card.offset_top = CARD_TOP
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override("panel", Juice.box("order_frame", 22, 20))
	if ResourceLoader.exists("res://assets/ui/workshop/order_card.png"):
		# Mr.Salmi's honey-wood order card, with its gold star and bunting
		var frame := StyleBoxTexture.new()
		frame.texture = load("res://assets/ui/workshop/order_card.png")
		frame.texture_margin_left = 56
		frame.texture_margin_right = 56
		frame.texture_margin_top = 56
		frame.texture_margin_bottom = 56
		frame.content_margin_left = 22
		frame.content_margin_right = 22
		frame.content_margin_top = 20
		frame.content_margin_bottom = 20
		_card.add_theme_stylebox_override("panel", frame)
	if ResourceLoader.exists("res://assets/ui/ref/order_card_ref.png"):
		# The reference card: carved crest with the star built in
		var ref := StyleBoxTexture.new()
		ref.texture = load("res://assets/ui/ref/order_card_ref.png")
		ref.texture_margin_left = 70
		ref.texture_margin_right = 70
		ref.texture_margin_top = 92
		ref.texture_margin_bottom = 52
		ref.content_margin_left = 22
		ref.content_margin_right = 22
		ref.content_margin_top = 64
		ref.content_margin_bottom = 42   # the coin pill sits inside the frame, clear of its bottom edge
		_card.add_theme_stylebox_override("panel", ref)
	_body.add_child(_card)
	if false:   # the coloured bunting is gone (Mr.Salmi, Dec 23)
		var flags := TextureRect.new()
		flags.texture = load("res://assets/ui/workshop/bunting.png")
		flags.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flags.stretch_mode = TextureRect.STRETCH_SCALE
		flags.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(flags)
		flags.anchor_left = 0.5
		flags.anchor_right = 0.97
		flags.offset_top = CARD_TOP + 8.0
		flags.offset_bottom = CARD_TOP + 62.0
	if ResourceLoader.exists("res://assets/ui/workshop/order_star.png") and not ResourceLoader.exists("res://assets/ui/ref/order_card_ref.png"):
		var star := TextureRect.new()
		star.texture = load("res://assets/ui/workshop/order_star.png")
		star.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		star.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_body.add_child(star)
		star.anchor_left = 0.5
		star.anchor_right = 0.5
		star.offset_left = 4.0
		star.offset_right = 72.0
		star.offset_top = CARD_TOP - 8.0
		star.offset_bottom = CARD_TOP + 58.0

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 0)
	_card.add_child(row)
	var room := Control.new()   # where the person stands
	room.custom_minimum_size = Vector2(FIGURE_WIDTH - 14, 0)
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(room)

	# The order: the wanted item on a light tile, the price under it
	var order := VBoxContainer.new()
	order.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	order.add_theme_constant_override("separation", 6)
	order.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(order)
	var top_gap := Control.new()   # room for the send-away button
	top_gap.custom_minimum_size = Vector2(0, 22)
	top_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order.add_child(top_gap)
	# One box per wanted item: two for a double order (a dish with a dessert
	# or a drink), side by side
	_boxes = HBoxContainer.new()
	_boxes.alignment = BoxContainer.ALIGNMENT_CENTER
	_boxes.add_theme_constant_override("separation", 8)
	_boxes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order.add_child(_boxes)
	_order_box = _make_box()
	_icon = _order_box.get_child(0)
	_order_box2 = _make_box()
	_icon2 = _order_box2.get_child(0)
	# The reward on a small cream pill, the coin sitting in its round knob
	var tag := TextureRect.new()
	tag.texture = Juice.texture("pill")
	tag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tag.stretch_mode = TextureRect.STRETCH_SCALE
	tag.custom_minimum_size = TAG_SIZE
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	order.add_child(tag)
	# A flat beige pill, no inset (Mr.Salmi, Dec 23)
	tag.texture = null
	var flat := Panel.new()
	flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flat.show_behind_parent = true
	flat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flat.offset_top = 4
	flat.offset_bottom = -4
	flat.add_theme_stylebox_override("panel", UiKit.box(Color("efdcb6"), 26))
	tag.add_child(flat)
	var knob := Vector2(51, 50) * (TAG_SIZE.y / 104.0)
	var coin := GlyphScript.new("coin", TAG_SIZE.y * 0.78)
	coin.position = knob - coin.size / 2.0
	tag.add_child(coin)
	_pay = UiKit.label("", 34, BROWN)
	_pay.add_theme_font_override("font", UiKit.FONT_BOLD)
	_pay.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pay.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pay.position = Vector2(knob.x * 2.0 - 4, 0)
	_pay.size = Vector2(TAG_SIZE.x - knob.x * 2.0 - 4, TAG_SIZE.y - 6)
	tag.add_child(_pay)
	_price = tag
	# This level's orders show the XP they give on a small badge over the
	# picture's top-left corner (customers outside the set pay coins only)
	_xp_row = PanelContainer.new()
	_xp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge := UiKit.box(Color("2f6fb0"), 18, 0, 3, Color("f4e3c0"))
	badge.content_margin_left = 8
	badge.content_margin_right = 6
	badge.content_margin_top = 2
	badge.content_margin_bottom = 2
	_xp_row.add_theme_stylebox_override("panel", badge)
	_xp_row.position = Vector2(-22, -20)
	_xp_row.z_index = 2
	var xp_line := HBoxContainer.new()
	xp_line.add_theme_constant_override("separation", 2)
	xp_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_line.add_child(GlyphScript.new("star", 30.0))
	_xp = UiKit.label("", 26, Color.WHITE)
	_xp.add_theme_font_override("font", UiKit.FONT_BOLD)
	xp_line.add_child(_xp)
	_xp_row.add_child(xp_line)
	_icon.add_child(_xp_row)

	# The Serve button: a see-through green button over the order boxes once
	# the board holds everything; a tap sells (dragging still works too)
	_serve = TextureButton.new()
	var serve_art := "res://assets/ui/serve_button.png"
	_serve.texture_normal = load(serve_art)
	_serve.ignore_texture_size = true
	_serve.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_serve.size = Vector2(SERVE_SIZE, SERVE_SIZE)
	_serve.modulate = Color(1, 1, 1, 0.92)
	_serve.visible = false
	_serve.z_index = 4
	_serve.pressed.connect(func(): GameState.serve_all(seat))
	_body.add_child(_serve)
	_waiting = CenterContainer.new()
	_waiting.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_waiting.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_waiting.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var clock := GlyphScript.new("clock", 90.0)
	clock.modulate = Color(1, 1, 1, 0.75)
	_waiting.add_child(clock)
	order.add_child(_waiting)

	_ready_tick = GlyphScript.new("check", 54.0)
	_ready_tick.visible = false
	_ready_tick.z_index = 3
	_body.add_child(_ready_tick)

	# The person, standing over the left of the card
	_figure = Control.new()
	_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure.draw.connect(_draw_figure)
	_body.add_child(_figure)

	_send_away = TextureButton.new()
	_send_away.texture_normal = Juice.texture("button_close")
	_send_away.ignore_texture_size = true
	_send_away.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_send_away.size = Vector2(64, 64)
	_send_away.pressed.connect(func(): GameState.dismiss(seat))
	_body.add_child(_send_away)

	resized.connect(_place)
	_place()
	refresh()


## One light order box with its picture (and a hidden tick for an item handed over).
func _make_box() -> PanelContainer:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bare := StyleBoxEmpty.new()   # the reference shows the dish on the card itself, with no box
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		bare.set_content_margin(side, 6)
	box.add_theme_stylebox_override("panel", bare)
	var icon := UiKit.picture(null, ICON)
	icon.material = Juice.shine_material()
	box.add_child(icon)
	var got := GlyphScript.new("check", 44.0)
	got.position = Vector2(ICON - 40, ICON - 40)
	got.visible = false
	got.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(got)
	_got_marks.append(got)
	_boxes.add_child(box)
	return box


func _place() -> void:
	_figure.position = Vector2(8, 0)
	_figure.size = Vector2(FIGURE_WIDTH, size.y - 10)
	_send_away.position = Vector2(size.x - 60, CARD_TOP - 24)
	_figure.queue_redraw()


func _draw_figure() -> void:
	var area := _figure.size
	if _figure_texture:
		var tex_size := _figure_texture.get_size()
		var scale_by := minf(area.y / tex_size.y, area.x / tex_size.x * 1.15) * 0.86   # sized as in the reference
		var drawn := tex_size * scale_by
		# Bottom-aligned, so the person stands on the card's bottom edge
		_figure.draw_texture_rect(_figure_texture, Rect2(Vector2((area.x - drawn.x) / 2.0, area.y - drawn.y), drawn), false)
	else:
		var c := Vector2(area.x / 2.0, area.y * 0.32)
		var tint := Color("aac6d6")
		_figure.draw_circle(c, area.x * 0.2, tint)
		var body := PackedVector2Array()
		for k in 17:
			var a := PI + PI * k / 16.0
			body.append(Vector2(area.x / 2.0 + cos(a) * area.x * 0.38, area.y + sin(a) * area.y * 0.42))
		_figure.draw_colored_polygon(body, tint)


func refresh() -> void:
	if _card == null:
		return
	_order = GameState.order_of(seat)
	var has_order := _order != ""
	_order_box.visible = has_order
	var second := GameState.order2_of(seat) if has_order else ""
	_order_box2.visible = second != ""
	_price.visible = has_order
	# Only customers who pay coins only can be sent away; this level's orders stay
	_send_away.visible = has_order and not GameState.seats[seat].has("batch") and seat != GameState.guide_seat
	_figure.visible = has_order
	_waiting.visible = not has_order
	_card.modulate.a = 1.0 if has_order else 0.6
	if has_order:
		var look := int(GameState.seats[seat].get("look", 0))
		_figure_texture = _figures[look % _figures.size()] if not _figures.is_empty() else null
		_figure.queue_redraw()
		_icon.texture = GameData.texture(_order)
		if second != "":
			_icon2.texture = GameData.texture(second)
		_pay.text = str(GameState.seat_price(seat))
	_got_marks[0].visible = has_order and GameState.seat_got(seat, _order)
	_got_marks[1].visible = second != "" and GameState.seat_got(seat, second)
	_icon.modulate.a = 0.55 if _got_marks[0].visible else 1.0
	_icon2.modulate.a = 0.55 if _got_marks[1].visible else 1.0
	var gives := GameState.seat_xp(seat) if has_order else 0
	_xp_row.visible = gives > 0
	_xp.text = "%d XP " % gives
	_xp_row.reset_size()
	var ready := has_order and GameState.seat_ready(seat)
	if ready and not _serve.visible:
		_serve.visible = true
		_serve.scale = Vector2(0.3, 0.3)
		_serve.pivot_offset = _serve.size / 2.0
		_serve.create_tween().tween_property(_serve, "scale", Vector2.ONE, 0.3) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_serve.visible = ready
	ready = false   # the Serve button now does the green tick's job
	if ready and not _ready_tick.visible:
		_ready_tick.scale = Vector2(0.2, 0.2)
		_ready_tick.create_tween().tween_property(_ready_tick, "scale", Vector2.ONE, 0.3) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_ready_tick.visible = ready


func _process(delta: float) -> void:
	# The wanted item bobs gently.
	_time += delta
	if _icon and _icon.visible:
		_icon.pivot_offset = _icon.size / 2.0
		_icon.scale = Vector2.ONE * (1.0 + 0.04 * sin(_time * 2.6 + seat))
	if _serve and _serve.visible:
		var area := _boxes.get_global_rect()
		_serve.global_position = area.get_center() - _serve.size / 2.0 + Vector2(0, -6.0 * absf(sin(_time * 3.0)))
		# Fades right down between pulses, so the order behind it shows through
		_serve.modulate.a = 0.5 + 0.42 * sin(_time * 3.2)
	if _icon2 and _icon2.visible:
		_icon2.pivot_offset = _icon2.size / 2.0
		_icon2.scale = Vector2.ONE * (1.0 + 0.04 * sin(_time * 2.6 + seat + 1.3))
	if _ready_tick and _ready_tick.visible and _order_box:
		var box := _order_box.get_global_rect()
		_ready_tick.global_position = Vector2(box.end.x - 34, box.position.y - 18)
		_ready_tick.modulate = Color(1, 1, 1).lerp(Color(1.25, 1.3, 1.15), 0.5 + 0.5 * sin(_time * 4.0))


## Starts the card `dx` pixels to the right and slides it into place, so the
## customers look as if they move along after one leaves.
func slide_in(dx: float, delay := 0.0) -> void:
	if _body == null:
		return
	if _slide:
		_slide.kill()
	_body.position.x = dx
	_slide = create_tween()
	_slide.tween_interval(delay)
	_slide.tween_property(_body, "position:x", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The middle of the order boxes, on screen.
func order_centre() -> Vector2:
	return _boxes.get_global_rect().get_center()


## Where a speech bubble points from: beside the person's face.
func mouth_point() -> Vector2:
	return _figure.global_position + Vector2(_figure.size.x * 0.72, 70.0)


func celebrate() -> void:
	Juice.sparkle_burst(self, _boxes.position + _card.position + _boxes.size / 2.0 + Vector2(0, 20), 10, 170.0, 64.0)
	pivot_offset = size / 2.0
	scale = Vector2(1.1, 1.1)
	var tween := create_tween()
	tween.tween_property(self, "scale", Vector2(0.97, 0.97), 0.12)
	tween.tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif _order != "" and event.position.distance_to(_press_position) < TAP_DISTANCE:
			# A ready order is served by a tap anywhere on its card
			if GameState.seat_ready(seat):
				GameState.serve_all(seat)
			else:
				var tapped := _tapped_order(event.global_position)
				GameState.set_focus(tapped)
				order_tapped.emit(tapped)


## The order a tap at `at` (on screen) means: the second plate of a double
## order when the tap lands on it (or nearer it than the first), else the first.
func _tapped_order(at: Vector2) -> String:
	var second := GameState.order2_of(seat)
	if second == "" or not _order_box2.visible:
		return _order
	var box2 := _order_box2.get_global_rect()
	if box2.grow(12).has_point(at):
		return second
	var box1 := _order_box.get_global_rect()
	if box1.grow(12).has_point(at):
		return _order
	return second if at.distance_to(box2.get_center()) < at.distance_to(box1.get_center()) else _order


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return _order != "" and data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.serve(seat, int(data["index"]))
