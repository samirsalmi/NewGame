## The workshop window's own art and fonts (Mr.Salmi's art pass, Dec 23):
## wooden tabs, a red section ribbon, parchment rows, glossy buttons, medal
## level badges and icons, with Lilita One for titles and buttons and
## Fredoka for sentences.
extends RefCounted

const DIR := "res://assets/ui/workshop/"
const TITLE_FONT := preload("res://assets/fonts/LilitaOne-Regular.ttf")
const TEXT_SOURCE := preload("res://assets/fonts/Fredoka-Variable.ttf")
const INK := Color("5a3214")       # dark brown for words on parchment
const SOFT_INK := Color("7a5534")
const BLUE_TINT := Color(0.62, 0.86, 1.25)   # turns the grey button art a calm sky blue

static var _text_font: FontVariation


static func text_font() -> FontVariation:
	if _text_font == null:
		_text_font = FontVariation.new()
		_text_font.base_font = TEXT_SOURCE
		_text_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 600}
	return _text_font


static func tex(name: String) -> Texture2D:
	return load(DIR + name + ".png") as Texture2D


## A stretchable box from one of the workshop pieces.
static func box(name: String, margins: Array, h := 20.0, v := 12.0) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = tex(name)
	b.texture_margin_left = margins[0]
	b.texture_margin_top = margins[1]
	b.texture_margin_right = margins[2]
	b.texture_margin_bottom = margins[3]
	b.content_margin_left = h
	b.content_margin_right = h
	b.content_margin_top = v
	b.content_margin_bottom = v
	return b


## A glossy button: green, red, wood, or grey (grey is also how any is drawn when it's off).
static func button(b: Button, colour := "green", font_size := 34, h := 30.0) -> void:
	var art := "grey" if colour == "blue" else colour
	var normal := box("ws_button_" + art, [62, 34, 62, 44], h, 10)
	normal.content_margin_bottom = 20
	var pressed := box("ws_button_%s_pressed" % art, [62, 32, 62, 40], h, 14)
	if colour == "blue":
		normal.modulate_color = BLUE_TINT
		pressed.modulate_color = BLUE_TINT
	pressed.content_margin_bottom = 14
	var hover: StyleBoxTexture = normal.duplicate()
	hover.modulate_color = Color(1.06, 1.06, 1.06)
	var off := box("ws_button_grey", [62, 34, 62, 44], h, 10)
	off.content_margin_bottom = 20
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("hover_pressed", pressed)
	b.add_theme_stylebox_override("disabled", off)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var edge := {"blue": Color("1d4f80"), "green": Color("1e5a12"), "red": Color("7a1a14"), "wood": Color("4a2a10"), "grey": Color("3d3d3d")}
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.85))
	b.add_theme_color_override("font_outline_color", edge.get(colour, Color("3d3d3d")))
	b.add_theme_constant_override("outline_size", 8)
	b.add_theme_font_override("font", TITLE_FONT)
	b.add_theme_font_size_override("font_size", font_size)
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, 96)


## A tab: a green pill when it's the open one, a soft blue pill otherwise.
static func tab(b: Button, on: bool) -> void:
	button(b, "green" if on else "blue", 34, 30)
	b.custom_minimum_size = Vector2(210, 88)
	if not on:
		b.modulate = Color(1, 1, 1, 0.9)


## A heading on the red cloth ribbon.
static func section(text: String) -> Control:
	var holder := PanelContainer.new()
	var cloth := box("section_banner", [150, 40, 150, 60], 150, 10)
	cloth.content_margin_top = 30
	cloth.content_margin_bottom = 52
	holder.add_theme_stylebox_override("panel", cloth)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := title(text, 34, Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color("8a1f18"))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(l)
	return holder


## The card behind one stall or the build card: light cream with rounded
## corners and a soft shadow; a gold edge and glow when it's ready.
static func row_style(ready := false) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color("fffaf0")
	st.set_corner_radius_all(28)
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 24
	st.content_margin_bottom = 24
	st.shadow_color = Color(0.35, 0.2, 0.05, 0.18)
	st.shadow_size = 10
	st.shadow_offset = Vector2(0, 5)
	if ready:
		st.bg_color = Color("fff6dc")
		st.set_border_width_all(5)
		st.border_color = Color("f2b632")
		st.shadow_color = Color(1.0, 0.75, 0.2, 0.45)
		st.shadow_size = 18
		st.shadow_offset = Vector2.ZERO
	else:
		st.set_border_width_all(2)
		st.border_color = Color("ecdcc0")
	return st


static func title(text: String, size := 34, colour := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TITLE_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


static func text(words: String, size := 28, colour := SOFT_INK) -> Label:
	var l := Label.new()
	l.text = words
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", text_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


## One of the icons (upgrade, level_down, lock, tools, planks, frame, stall), `side` tall.
static func icon(name: String, side := 64.0) -> TextureRect:
	var t := tex(name)
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var w := side * float(t.get_width()) / float(t.get_height()) if t else side
	r.custom_minimum_size = Vector2(w, side)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## A medal with the level number on it, bronze at 1 to gold at 5.
static func level_badge(lv: int, side := 56.0) -> Control:
	var medal := icon("level_ribbon_%d" % clampi(lv, 1, 5), side)
	var n := title(str(lv), int(side * 0.42), Color.WHITE)
	var edges := [Color("6e3d17"), Color("4f5a64"), Color("8a6a10"), Color("8a4a00"), Color("9a6a0f")]
	n.add_theme_color_override("font_outline_color", edges[clampi(lv - 1, 0, 4)])
	n.add_theme_constant_override("outline_size", int(maxf(4.0, side * 0.1)))
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.anchor_right = 1.0
	n.anchor_bottom = 0.72   # the round part, above the ribbon tails
	medal.add_child(n)
	return medal
