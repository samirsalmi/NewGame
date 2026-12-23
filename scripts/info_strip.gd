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
	_text = UiKit.label("", 34, INK)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.clip_text = true
	_text.add_theme_constant_override("line_spacing", -8)
	add_child(_text)


const BADGE_ART := preload("res://assets/ui/v2/badge_exclaim.png")
var _discs: Array = []         # the wooden "!" discs at the bar's ends (Mr.Salmi's reference art)
var _hand: TextureRect


func _make_discs() -> void:
	for k in 2:
		var disc := TextureRect.new()
		disc.texture = BADGE_ART
		disc.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		disc.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		disc.size = Vector2(92, 92)
		var mark := UiKit.label("!", 52, Color("fff3dc"))
		mark.add_theme_font_override("font", UiKit.FONT_BOLD)
		mark.add_theme_color_override("font_outline_color", Color("6e3d17"))
		mark.add_theme_constant_override("outline_size", 8)
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		disc.add_child(mark)
		add_child(disc)
		_discs.append(disc)
	var hand_art := "res://assets/ui/ref/hand_point.png"
	if ResourceLoader.exists(hand_art):
		_hand = TextureRect.new()
		_hand.texture = load(hand_art)
		_hand.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_hand.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_hand.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hand.size = Vector2(64, 70)
		add_child(_hand)


func _ready() -> void:
	_make_discs()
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
	if not _discs.is_empty():
		# The "!" sits on the bar's own round wooden ends, so there is one style only
		var h := band.size.y + 34.0
		var k := h / 112.0
		var mid := band.position.y + band.size.y / 2.0 + 2.0
		for d in _discs:
			d.texture = null
			d.size = Vector2(80, 80) * k
		# Mr.Salmi's round wooden "!" badge on the left end; its own "!" replaces the label
		_discs[0].texture = BADGE_ART
		_discs[0].size = Vector2(72, 72) * k   # sits inside the bar's round end
		for child in _discs[0].get_children():
			child.visible = false
		_discs[0].position = Vector2(46.0 * k, mid) - _discs[0].size / 2.0
		_discs[1].position = Vector2(size.x - 46.0 * k, mid) - _discs[1].size / 2.0
		_discs[1].visible = false   # only the left "!" stays (Mr.Salmi, Dec 23)
	if _hand:
		_hand.visible = _id == ""
		_hand.position = Vector2(size.x - 190.0, band.position.y + 30)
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
	var ref_bar := "res://assets/ui/ref/tip_bar_ref.png"
	if ResourceLoader.exists(ref_bar):
		art = ref_bar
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
	var ref_bar := "res://assets/ui/ref/tip_bar_ref.png"
	if ResourceLoader.exists(ref_bar):
		art = ref_bar
	if ResourceLoader.exists(art):
		# The user's scroll banner, drawn in three parts so its rolled ends
		# and leaves keep their shape while the middle stretches
		var t: Texture2D = load(art)
		var h := band.size.y + (34.0 if art == ref_bar else 70.0)
		var k := h / float(t.get_height())
		var cap := 135.0 if art == ref_bar else 250.0
		var top := band.position.y + band.size.y / 2.0 - h / 2.0 + 2.0
		var left := 0.0
		var right := size.x
		draw_texture_rect_region(t, Rect2(left, top, cap * k, h), Rect2(0, 0, cap, t.get_height()))
		draw_texture_rect_region(t, Rect2(left + cap * k, top, right - left - 2.0 * cap * k, h), Rect2(cap, 0, t.get_width() - 2.0 * cap, t.get_height()))
		draw_texture_rect_region(t, Rect2(right - cap * k, top, cap * k, h), Rect2(t.get_width() - cap, 0, cap, t.get_height()))
	else:
		draw_style_box(_ribbon, Rect2(Vector2(band.position.x - 30, band.position.y - 4), Vector2(band.size.x + 60, band.size.y + 8)))
	# a "!" on a round wooden disc at each end of the bar (decoration only)
	if _discs.is_empty():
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
