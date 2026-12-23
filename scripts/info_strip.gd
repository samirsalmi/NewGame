extends Control
## The teal ribbon under the board that tells you about the selected item in
## pictures: what two of them merge into (item + item = next), or for a dish
## its recipe (ingredients > station > dish). Tap it for the full card.

signal info_requested(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const Picto := preload("res://scripts/picto.gd")
const TEAL_DARK := Color("1c7d75")
const INK := Color("4a2c1a")
const BAND_TOP := 6.0
const BAND_HEIGHT := 84.0
const RIBBON_HEIGHT := 128.0   # the band and the tails that hang below it

var _id := ""
var tokens: Array = []           # what the strip shows now, as picture tokens
var _picture: TextureRect
var _text: Label
var _hint: HBoxContainer         # the picture hint on the band
var _ribbon: StyleBox


func _init() -> void:
	custom_minimum_size = Vector2(0, RIBBON_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ribbon = _bar_style()
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.material = Juice.shine_material()
	add_child(_picture)
	_text = UiKit.label("", 32, INK)
	_text.add_theme_font_override("font", UiKit.FONT_BOLD)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.clip_text = true
	_text.add_theme_constant_override("line_spacing", -8)
	add_child(_text)


func _ready() -> void:
	resized.connect(_place)
	show_item("")


## The band of the ribbon art, where text goes (the tails hang below it).
func _band() -> Rect2:
	return Rect2(Vector2(62, BAND_TOP), Vector2(size.x - 124, BAND_HEIGHT))


func _place() -> void:
	var band := _band()
	_picture.position = Vector2(band.position.x + 58, band.position.y - 8)
	_picture.size = Vector2(band.size.y + 14, band.size.y + 14)
	_text.visible = _id == ""
	_text.position = Vector2(band.position.x + 72, band.position.y)
	_text.size = Vector2(band.size.x - 144, band.size.y)
	if _hint:
		var left := band.position.x + 72
		_hint.reset_size()
		var hint_size := _hint.get_combined_minimum_size()
		var room := band.end.x - left - 72
		_hint.scale = Vector2.ONE * minf(1.0, room / maxf(hint_size.x, 1.0))
		_hint.size = hint_size
		_hint.position = Vector2(left + (room - hint_size.x * _hint.scale.x) / 2.0,
				band.position.y + (band.size.y - hint_size.y * _hint.scale.y) / 2.0)
	queue_redraw()


## Shows, in pictures, the recipe an order needs the item for (what you're
## cooking), or else what two of it merge into; a tap hint when nothing is
## selected.
func show_item(id: String) -> void:
	_id = id
	_picture.visible = false
	tokens = []
	_text.text = "Tip: Combine items to complete orders!"
	var into: String = GameState.order_steps().get(id, "") if id != "" else ""
	if into != "" and GameData.is_recipe(into):
		# An order needs it: the recipe it goes into, with what's on hand marked
		tokens = Picto.recipe(into, true)
	elif id != "" and GameData.is_item(id):
		tokens = Picto.merge(id)
	elif id != "":
		tokens = Picto.recipe(id)
	if _hint:
		_hint.queue_free()
	_hint = Picto.row(tokens, 80.0, INK)
	add_child(_hint)
	if id != "":
		for child in _hint.get_children():
			if child is TextureRect and child.material:
				Juice.glint(child)
				break
	_place()


## The cream tip bar with a light wooden rim (Mr.Salmi's restyle); the
## user's tip_bar art from assets/ui/workshop/ when it's there.
static func _bar_style() -> StyleBox:
	var art := "res://assets/ui/workshop/tip_bar.png"
	if ResourceLoader.exists(art):
		var b := StyleBoxTexture.new()
		b.texture = load(art)
		b.texture_margin_left = 120
		b.texture_margin_right = 120
		b.texture_margin_top = 40
		b.texture_margin_bottom = 40
		return b
	var st := StyleBoxFlat.new()
	st.bg_color = Color("fff8ea")
	st.set_corner_radius_all(44)
	st.set_border_width_all(6)
	st.border_color = Color("c8925a")
	st.shadow_color = Color(0.3, 0.15, 0.0, 0.3)
	st.shadow_size = 6
	st.shadow_offset = Vector2(0, 4)
	return st


func _draw() -> void:
	var band := _band()
	var art := "res://assets/ui/workshop/tip_bar.png"
	if ResourceLoader.exists(art):
		# The user's scroll banner, drawn in three parts so its rolled ends
		# and leaves keep their shape while the middle stretches
		var t: Texture2D = load(art)
		var h := band.size.y + 70.0
		var k := h / float(t.get_height())
		var cap := 250.0
		var top := band.position.y + band.size.y / 2.0 - h / 2.0 + 2.0
		var left := 0.0
		var right := size.x
		draw_texture_rect_region(t, Rect2(left, top, cap * k, h), Rect2(0, 0, cap, t.get_height()))
		draw_texture_rect_region(t, Rect2(left + cap * k, top, right - left - 2.0 * cap * k, h), Rect2(cap, 0, t.get_width() - 2.0 * cap, t.get_height()))
		draw_texture_rect_region(t, Rect2(right - cap * k, top, cap * k, h), Rect2(t.get_width() - cap, 0, cap, t.get_height()))
	else:
		draw_style_box(_ribbon, Rect2(Vector2(band.position.x - 30, band.position.y - 4), Vector2(band.size.x + 60, band.size.y + 8)))
	# a "!" on a round wooden disc at each end of the bar (decoration only)
	for c in [Vector2(band.position.x + 22, band.position.y + band.size.y / 2.0),
			Vector2(band.end.x - 22, band.position.y + band.size.y / 2.0)]:
		draw_circle(c + Vector2(0, 4), 40, Color(0, 0, 0, 0.2))
		draw_circle(c, 40, Color("c8925a"))
		draw_circle(c, 33, Color("e3b47a"))
		draw_arc(c, 40, 0, TAU, 40, Color("6e3d17"), 3.0, true)
		draw_string(UiKit.FONT_BOLD, c + Vector2(-7, 16), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color.WHITE)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and _id != "":
		info_requested.emit(_id)
