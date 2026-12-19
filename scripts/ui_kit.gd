extends RefCounted
## The "Sunset market" look: a fruit stall at golden hour. Colours, fonts and
## the boxes and buttons every screen piece is made from, so the whole game
## stays one style. Use it with preload("res://scripts/ui_kit.gd").

# Palette
const PLUM := Color("3a1e3b")        # ink for text and outlines
const PLUM_SOFT := Color("7a5873")   # quieter text
const CREAM := Color("fff4de")       # cards and panels
const PEACH := Color("ffe0bd")       # insets and the second board tile
const TANGERINE := Color("ff8a3d")   # main buttons
const CORAL := Color("ff5e6c")       # level badge, close and send away
const SUN := Color("ffcf3a")         # coins
const LIME := Color("8fd14f")        # energy, XP and "ready"
const TEAL := Color("1fa39a")        # board frame, panel trims
const TEAL_DEEP := Color("12706b")
const BERRY := Color("b8457a")       # evening sky at the bottom

const FONT := preload("res://assets/fonts/Fredoka-SemiBold.ttf")
const FONT_BOLD := preload("res://assets/fonts/Fredoka-Bold.ttf")

## Bright, friendly colours for confetti, sparkles and customer outfits.
const FESTIVE := [Color("ff5e6c"), Color("ff8a3d"), Color("ffcf3a"), Color("8fd14f"),
		Color("1fa39a"), Color("5bc0eb"), Color("b8457a"), Color("ffffff")]


## A rounded box. `lip` adds a darker bottom edge so it looks raised.
static func box(color: Color, radius := 24, shadow := 0, lip := 0, border := 0,
		border_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.anti_aliasing = true
	if border > 0:
		b.set_border_width_all(border)
		b.border_color = border_color
	if lip > 0:
		b.border_width_bottom = lip + border
		if border == 0:
			b.border_color = color.darkened(0.25)
	if shadow > 0:
		b.shadow_color = Color(PLUM, 0.28)
		b.shadow_size = shadow
		b.shadow_offset = Vector2(0, shadow * 0.5)
	return b


static func margins(b: StyleBox, horizontal: float, vertical: float) -> StyleBox:
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = vertical
	b.content_margin_bottom = vertical
	return b


## Chunky button: coloured face, darker lip, white text with a plum outline.
## Pressing pushes it down onto its lip.
static func style_button(button: Button, face: Color, font_size := 0, radius := 26) -> void:
	var lip := 9
	var normal := margins(box(face, radius, 4, lip), 24, 10)
	var hover := margins(box(face.lightened(0.1), radius, 4, lip), 24, 10)
	var pressed := margins(box(face.darkened(0.06), radius, 2, 3), 24, 10)
	pressed.content_margin_top += lip - 3
	var disabled := margins(box(Color("d9cbbb"), radius, 0, lip), 24, 10)
	var focus := StyleBoxEmpty.new()
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.85))
	button.add_theme_color_override("font_outline_color", PLUM)
	button.add_theme_constant_override("outline_size", 9)
	button.add_theme_font_override("font", FONT_BOLD)
	if font_size > 0:
		button.add_theme_font_size_override("font_size", font_size)


## A label in the game's style. `outlined` gives white text with a plum edge,
## for text that sits on colour or on the sky.
static func label(text: String, font_size := 30, color := PLUM, outlined := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	if outlined:
		l.add_theme_font_override("font", FONT_BOLD)
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", PLUM)
		l.add_theme_constant_override("outline_size", maxi(6, font_size / 4))
	else:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The game-wide theme: fonts, default buttons, panels, the XP bar.
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 32
	t.set_color("font_color", "Label", PLUM)

	var probe := Button.new()
	style_button(probe, TANGERINE)
	for name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(name, "Button", probe.get_theme_stylebox(name))
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color", "font_outline_color"]:
		t.set_color(name, "Button", probe.get_theme_color(name))
	t.set_constant("outline_size", "Button", 9)
	t.set_font("font", "Button", FONT_BOLD)
	probe.free()

	var panel := margins(box(CREAM, 40, 18, 0, 6, TEAL), 34, 30)
	t.set_stylebox("panel", "PanelContainer", panel)

	var track := box(Color(PLUM, 0.55), 14)
	var fill := box(LIME, 14, 0, 0, 3, Color(PLUM, 0.55))
	t.set_stylebox("background", "ProgressBar", track)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t
