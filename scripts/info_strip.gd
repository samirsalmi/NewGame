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
	_ribbon = Juice.box("info_ribbon")
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.material = Juice.shine_material()
	add_child(_picture)
	_text = UiKit.label("", 32, Color.WHITE, true)
	_text.add_theme_color_override("font_outline_color", TEAL_DARK)
	_text.add_theme_constant_override("outline_size", 7)
	_text.add_theme_color_override("font_shadow_color", Color(TEAL_DARK, 0.6))
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	_text.visible = false
	if _hint:
		var left := band.position.x + 72
		_hint.reset_size()
		var hint_size := _hint.get_combined_minimum_size()
		var room := band.end.x - left - 6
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
	tokens = ["tap", "t:?"]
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
	_hint = Picto.row(tokens, 80.0, Color.WHITE, true)
	add_child(_hint)
	if id != "":
		for child in _hint.get_children():
			if child is TextureRect and child.material:
				Juice.glint(child)
				break
	_place()


func _draw() -> void:
	draw_style_box(_ribbon, Rect2(Vector2.ZERO, Vector2(size.x, RIBBON_HEIGHT)))
	# the "i" disc at the left of the band
	var band := _band()
	var c := Vector2(band.position.x + 34, band.position.y + band.size.y / 2.0)
	draw_circle(c + Vector2(0, 3), 30, Color(0, 0, 0, 0.2))
	draw_circle(c, 30, Color.WHITE)
	draw_arc(c, 30, 0, TAU, 40, INK, 3.0, true)
	draw_string(UiKit.FONT_BOLD, c + Vector2(-8, 15), "i", HORIZONTAL_ALIGNMENT_LEFT, -1, 44, TEAL_DARK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and _id != "":
		info_requested.emit(_id)
