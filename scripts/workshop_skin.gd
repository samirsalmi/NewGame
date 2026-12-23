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
const GlyphScript := preload("res://scripts/glyph.gd")
const SECTION_BG := Color("f7eedc")
const SECTION_EDGE := Color("e3cfa9")
const CARD_BG := Color("fffcf5")
const BLUE_TINT := Color(0.62, 0.86, 1.25)   # turns the grey button art a calm sky blue

static var _text_font: FontVariation
const REGULAR_FONT := preload("res://assets/fonts/Fredoka-Regular.tres")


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
	var pill: String = {"green": "pill_green", "blue": "pill_blue", "wood": "pill_brown", "red": "pill_red"}.get(colour, "")
	if pill != "" and ResourceLoader.exists(REF + pill + ".png"):
		# The reference's gold-rimmed pills
		normal = _ref_pill(pill, h, 1.0)
		pressed = _ref_pill(pill, h, 0.9)
	pressed.content_margin_bottom = 14
	var hover: StyleBoxTexture = normal.duplicate()
	hover.modulate_color = Color(1.06, 1.06, 1.06)
	var off := box("ws_button_grey", [62, 34, 62, 44], h, 10)
	off.content_margin_bottom = 20
	if pill != "" and ResourceLoader.exists(REF + pill + ".png"):
		off = _ref_pill(pill, h, 0.86)
		off.modulate_color = Color(0.86, 0.86, 0.86, 0.9)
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
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, 102)   # the pill art needs this height to keep its round ends


static func _ref_pill(name: String, h: float, shade: float) -> StyleBoxTexture:
	var p := StyleBoxTexture.new()
	p.texture = load(REF + name + ".png")
	p.texture_margin_left = 56
	p.texture_margin_right = 56
	p.texture_margin_top = 40
	p.texture_margin_bottom = 46
	p.content_margin_left = h
	p.content_margin_right = h
	p.content_margin_top = 10
	p.content_margin_bottom = 16
	p.modulate_color = Color(shade, shade, shade)
	return p


## A tab, each in its own colour with its icon: green Stalls, blue Stations,
## wooden Inventory. The open one is bright; the others are a little faded.
static func tab(b: Button, id: String, on: bool) -> void:
	var colour: String = {"stalls": "green", "machines": "blue", "inventory": "wood"}.get(id, "green")
	button(b, colour, 38, 30)
	b.custom_minimum_size = Vector2(250, 100)
	var art := REF + "tab_%s.png" % {"stalls": "stalls", "machines": "stations", "inventory": "inventory"}.get(id, id)
	if ResourceLoader.exists(art):
		# The reference tab, its word and icon drawn in; the label stays for reading, unseen
		var face := StyleBoxTexture.new()
		face.texture = load(art)
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			b.add_theme_stylebox_override(s, face)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(c, Color(1, 1, 1, 0))
		b.add_theme_constant_override("outline_size", 0)
		b.custom_minimum_size = Vector2(250, 94)
	else:
		add_icon(b, {"stalls": "leaf", "machines": "tools", "inventory": "crate"}.get(id, ""), 52.0)
	if not on:
		b.modulate = Color(0.86, 0.86, 0.86, 0.92)


## Puts a small icon at the left end of a button, inside its edge.
static func add_icon(b: Button, name: String, side := 48.0) -> void:
	var t := find(name)
	if t == null:
		return
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var st: StyleBox = b.get_theme_stylebox(state)
		st.content_margin_left += side - 6.0
	var r := TextureRect.new()
	r.texture = t
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.size = Vector2(side, side)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(r)
	b.resized.connect(func(): r.position = Vector2(22, (b.size.y - side) / 2.0 - 5))


## A texture by name: the workshop's own pieces first, then the game's icons,
## or null when there is none yet (a piece still to be drawn).
const REF := "res://assets/ui/ref/"
## The reference sheets' piece for each of the workshop's icon names
const REF_NAMES := {"lock": "lock_grey", "timer": "icon_timer", "stopwatch": "icon_timer", "coin": "icon_coin_ws",
		"star": "icon_star_ws", "down_arrow": "icon_down", "arrow": "icon_arrow", "plus": "icon_plus"}


static func find(name: String) -> Texture2D:
	if REF_NAMES.has(name) and ResourceLoader.exists(REF + REF_NAMES[name] + ".png"):
		return load(REF + REF_NAMES[name] + ".png") as Texture2D
	for path in [DIR + name + ".png", "res://assets/ui/icon_%s.png" % name, "res://assets/ui/juice/icon_%s.png" % name]:
		if ResourceLoader.exists(path):
			return load(path) as Texture2D
	return null


## A cream section with a heading between leaf ornaments, holding white cards.
static func section(words: String, children: Array) -> Control:
	var panel := PanelContainer.new()
	var st: StyleBox
	if ResourceLoader.exists(DIR + "section_panel.png"):
		st = box("section_panel", [60, 60, 60, 60], 22, 18)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = SECTION_BG
		flat.set_corner_radius_all(30)
		flat.set_border_width_all(3)
		flat.border_color = SECTION_EDGE
		flat.content_margin_left = 20
		flat.content_margin_right = 20
		flat.content_margin_top = 16
		flat.content_margin_bottom = 22
		st = flat
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	col.add_child(heading(words))
	for child in children:
		if child is PanelContainer:
			col.add_child(child)
		else:
			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", row_style(false))
			card.add_child(child)
			col.add_child(card)
	panel.add_child(col)
	return panel


## A section heading: capitals between a line and a leaf on each side.
static func heading(text: String) -> Control:
	var label := title(text.to_upper(), 44, INK)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if ResourceLoader.exists(DIR + "section_line_left.png"):
		# The user's leaf lines either side of the word, a small star under it
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", -6)
		var line_row := HBoxContainer.new()
		line_row.alignment = BoxContainer.ALIGNMENT_CENTER
		line_row.add_theme_constant_override("separation", 10)
		line_row.add_child(icon("section_line_left", 40.0))
		line_row.add_child(label)
		line_row.add_child(icon("section_line_right", 40.0))
		col.add_child(line_row)
		var star := icon("section_star", 20.0)
		star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(star)
		return col
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	for side in [0, 1]:
		var line := Control.new()
		line.custom_minimum_size = Vector2(110, 40)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var right: bool = side == 1
		line.draw.connect(func():
			var y := line.size.y / 2.0
			line.draw_line(Vector2(0, y), Vector2(line.size.x, y), Color(SOFT_INK, 0.55), 3.0, true)
			var tip: Vector2 = Vector2(line.size.x - 6.0, y) if not right else Vector2(6.0, y)
			var dir: float = -1.0 if not right else 1.0
			for k in [0, 1]:
				var c := tip + Vector2(dir * (10.0 + 14.0 * k), -7.0)
				line.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, 0), c + Vector2(0, -5), c + Vector2(8, 0), c + Vector2(0, 5)]), Color("b8893f"))
				var c2 := tip + Vector2(dir * (10.0 + 14.0 * k), 7.0)
				line.draw_colored_polygon(PackedVector2Array([c2 + Vector2(-8, 0), c2 + Vector2(0, -5), c2 + Vector2(8, 0), c2 + Vector2(0, 5)]), Color("b8893f")))
		if side == 0:
			row.add_child(line)
			row.add_child(label)
		else:
			row.add_child(line)
	return row


## A soft cream tag with short words, like "Needs 2 alike".
static func tag(words: String) -> Control:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("f3e6cf")
	st.set_corner_radius_all(14)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	p.add_theme_stylebox_override("panel", st)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := text(words, 33, Color("8a7a6a"), true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	p.add_child(l)
	return p


## A light pill of facts with an icon each, separated by dots.
static func stat_pill(items: Array) -> Control:
	var p := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color("f6eedf")
	st.set_corner_radius_all(18)
	st.set_border_width_all(2)
	st.border_color = Color("eadcc2")
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	for k in items.size():
		if k > 0:
			var dot := text("•", 26)
			dot.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(dot)
		var name: String = items[k][0]
		var t := find("stopwatch" if name == "timer" else name)
		if t:
			var r := TextureRect.new()
			r.texture = t
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r.custom_minimum_size = Vector2(34, 34)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(r)
		else:
			var g := GlyphScript.new(name, 34.0, SOFT_INK)
			g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(g)
		var l := text(str(items[k][1]), 34, Color("6b5a4a"), true)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(l)
	p.add_child(row)
	return p


## The card behind one stall or the build card: light cream with rounded
## corners and a soft shadow; a gold edge and glow when it's ready.
static func row_style(ready := false) -> StyleBox:
	if not ready and ResourceLoader.exists("res://assets/ui/v2/paper_card.png"):
		# Mr.Salmi's paper texture in place of the plain white (Dec 23)
		var paper := StyleBoxTexture.new()
		paper.texture = load("res://assets/ui/v2/paper_card.png")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			paper.set_texture_margin(side, 40)
			paper.set_expand_margin(side, 8)   # the soft shadow baked round the card
		paper.content_margin_left = 30
		paper.content_margin_right = 30
		paper.content_margin_top = 24
		paper.content_margin_bottom = 24
		return paper
	var st := StyleBoxFlat.new()
	st.bg_color = CARD_BG
	st.set_corner_radius_all(28)
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 24
	st.content_margin_bottom = 24
	st.shadow_color = Color(0.35, 0.2, 0.05, 0.12)
	st.shadow_size = 6
	st.shadow_offset = Vector2(0, 3)
	if ready:
		st.bg_color = Color("fffaf0")
		st.set_border_width_all(5)
		st.border_color = Color("f2b632")
		st.shadow_color = Color(1.0, 0.75, 0.2, 0.45)
		st.shadow_size = 18
		st.shadow_offset = Vector2.ZERO
	else:
		st.set_border_width_all(2)
		st.border_color = Color("eadcc4")
	return st


static func title(text: String, size := 34, colour := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", TITLE_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


static func text(words: String, size := 28, colour := SOFT_INK, regular := false) -> Label:
	var l := Label.new()
	l.text = words
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", REGULAR_FONT if regular else text_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	return l


## One of the icons (upgrade, level_down, lock, tools, planks, frame, stall), `side` tall.
static func icon(name: String, side := 64.0) -> TextureRect:
	var t := find(name)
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


## The workshop's title plaque: the user's art when it's there, a honey-wood
## plate with a gold rim until then.
static func plaque() -> StyleBox:
	if ResourceLoader.exists(REF + "plaque_blank.png"):
		# The reference ribbon plaque with leaves
		var p := StyleBoxTexture.new()
		p.texture = load(REF + "plaque_blank.png")
		# Stretched only across the middle of the plank, never up or down, so the
		# ribbon ends and the plank's edges keep their shape
		p.texture_margin_left = 130
		p.texture_margin_right = 130
		p.texture_margin_top = 0
		p.texture_margin_bottom = 0
		p.content_margin_left = 150
		p.content_margin_right = 150
		p.content_margin_top = 24
		p.content_margin_bottom = 96
		return p
	if ResourceLoader.exists(DIR + "workshop_plaque.png"):
		var b := box("workshop_plaque", [190, 70, 190, 70], 190, 0)
		b.content_margin_top = 62
		b.content_margin_bottom = 72
		return b
	var st := StyleBoxFlat.new()
	st.bg_color = Color("b9773e")
	st.set_corner_radius_all(40)
	st.set_border_width_all(6)
	st.border_color = Color("e8b54a")
	st.shadow_color = Color(0.3, 0.15, 0.0, 0.35)
	st.shadow_size = 8
	st.shadow_offset = Vector2(0, 5)
	st.content_margin_left = 70
	st.content_margin_right = 70
	st.content_margin_top = 10
	st.content_margin_bottom = 14
	return st
