extends Control
## The teal ribbon under the board that tells you about the selected item:
## its name, level and what two of them merge into. Tap it for the full card.

signal info_requested(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const TEAL_DARK := Color("1c7d75")
const INK := Color("4a2c1a")
const BAND_TOP := 6.0
const BAND_HEIGHT := 60.0

var _id := ""
var _picture: TextureRect
var _text: Label
var _ribbon: StyleBox


func _init() -> void:
	custom_minimum_size = Vector2(0, 104)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	_ribbon = Juice.box("info_ribbon")
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.material = Juice.shine_material()
	add_child(_picture)
	_text = UiKit.label("", 24, Color.WHITE, true)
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
	return Rect2(Vector2(70, BAND_TOP), Vector2(size.x - 140, BAND_HEIGHT))


func _place() -> void:
	var band := _band()
	_picture.position = Vector2(band.position.x + 58, band.position.y - 8)
	_picture.size = Vector2(band.size.y + 14, band.size.y + 14)
	var left := band.position.x + 62 + (_picture.size.x + 4 if _id != "" else 0.0)
	_text.position = Vector2(left, band.position.y)
	# Width first, then height: a wrapped label sized while it was narrow keeps
	# that tall height otherwise, and its text sinks far below the ribbon.
	_text.size = Vector2(band.end.x - left - 6, 0)
	_text.update_minimum_size()
	_text.size = Vector2(band.end.x - left - 6, band.size.y)
	queue_redraw()


## Shows what the item or dish is, or a hint when nothing is selected.
func show_item(id: String) -> void:
	_id = id
	_picture.visible = id != ""
	if id == "":
		_text.text = "Tap an item to see what it makes"
	else:
		_picture.texture = GameData.texture(id)
		var name := GameData.display_name(id)
		if GameData.is_item(id):
			var next := GameData.next_item(id)
			var line := "%s  Lv. %d" % [name, GameData.tier(id)]
			if next != "":
				line += "\nMerge two to get: %s" % GameData.display_name(next)
			else:
				line += "\nTop of its chain"
			_text.text = line
		else:
			_text.text = "%s  (dish)\nServe it to a customer who wants it" % name
		Juice.glint(_picture)
	_place()


func _draw() -> void:
	draw_style_box(_ribbon, Rect2(Vector2.ZERO, Vector2(size.x, 104)))
	# the "i" disc at the left of the band
	var band := _band()
	var c := Vector2(band.position.x + 30, band.position.y + band.size.y / 2.0)
	draw_circle(c + Vector2(0, 3), 24, Color(0, 0, 0, 0.2))
	draw_circle(c, 24, Color.WHITE)
	draw_arc(c, 24, 0, TAU, 40, INK, 3.0, true)
	draw_string(UiKit.FONT_BOLD, c + Vector2(-6, 12), "i", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, TEAL_DARK)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and not event.pressed and _id != "":
		info_requested.emit(_id)
