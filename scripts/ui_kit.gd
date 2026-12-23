extends RefCounted
## The "Village market" look: a sunny market square, white cards, light blue
## panels and glossy buttons. Colours, fonts and the boxes every screen piece is made from, so
## the whole game stays one style. Use it with preload("res://scripts/ui_kit.gd").
## The art itself comes from tools/make_ui_art.py (assets/ui/).

const UiArt := preload("res://scripts/ui_art.gd")

# Palette: a sunny village market by day
const PLUM := Color("1f3a56")        # ink: deep navy for text and outlines
const PLUM_SOFT := Color("5a7488")   # quieter text
const CREAM := Color("ffffff")
const PEACH := Color("e3ecf0")
const TANGERINE := Color("f2a93b")
const CORAL := Color("ff5e6c")
const SUN := Color("ffcf3a")
const LIME := Color("33b06a")
const TEAL := Color("3d9db3")
const TEAL_DEEP := Color("367480")
const GOLD_TEXT := Color("1f3a56")
## Order card borders, by seat
const CARD_COLOURS := ["teal", "lavender", "blue"]

const FONT := preload("res://assets/fonts/Fredoka-SemiBold.tres")   # text (Mr.Salmi's restyle, Dec 23)
const FONT_BOLD := preload("res://assets/fonts/LilitaOne-Regular.ttf")  # titles, numbers, buttons

## Bright colours for confetti and sparkles.
const FESTIVE := [Color("e8574f"), Color("f2a93b"), Color("f4d35e"), Color("7cc46b"),
		Color("4cb3c9"), Color("5a8fd8"), Color("e86f9a"), Color("ffffff")]

const BUTTON_LIP := 8


static func texture(name: String) -> Texture2D:
	return load("res://assets/ui/%s.png" % name)


## A stretchable box made from one of the UI art pictures. Content margins are
## measured from the control's edge; the art's shadow reaches outside it.
static func art_box(name: String, horizontal := 20.0, vertical := 12.0) -> StyleBoxTexture:
	var info: Dictionary = UiArt.ART[name]
	var b := StyleBoxTexture.new()
	b.texture = texture(name)
	var m: Array = info["margins"]
	b.texture_margin_left = m[0]
	b.texture_margin_top = m[1]
	b.texture_margin_right = m[2]
	b.texture_margin_bottom = m[3]
	var pad := float(info["pad"])
	b.expand_margin_left = pad
	b.expand_margin_top = pad
	b.expand_margin_right = pad
	b.expand_margin_bottom = pad
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = vertical
	b.content_margin_bottom = vertical
	return b


## A plain rounded box, for flashes and overlays.
static func box(color: Color, radius := 24, shadow := 0, border := 0,
		border_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.anti_aliasing = true
	if border > 0:
		b.set_border_width_all(border)
		b.border_color = border_color
	if shadow > 0:
		b.shadow_color = Color(PLUM, 0.3)
		b.shadow_size = shadow
		b.shadow_offset = Vector2(0, shadow * 0.5)
	return b


static func margins(b: StyleBox, horizontal: float, vertical: float) -> StyleBox:
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = vertical
	b.content_margin_bottom = vertical
	return b


## Glossy button in one of the colours "green", "blue", "red".
## Pressing pushes the face down onto its lip.
static func style_button(button: Button, colour := "green", font_size := 0, horizontal := 26.0) -> void:
	if colour in ["green", "blue", "red"] and ResourceLoader.exists("res://assets/ui/ref/pill_%s.png" % colour):
		# Every pill button is drawn exactly like the workshop's (Mr.Salmi, Dec 23)
		load("res://scripts/workshop_skin.gd").button(button, colour, maxi(font_size if font_size > 0 else 34, 34), maxf(horizontal, 30.0))
		button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, 180.0)
		return
	var normal := art_box("button_" + colour, horizontal, 8)
	normal.content_margin_bottom = 8 + BUTTON_LIP
	var pressed := art_box("button_%s_pressed" % colour, horizontal, 8 + BUTTON_LIP - 3)
	pressed.content_margin_bottom = 11
	var disabled: StyleBoxTexture = normal.duplicate()
	disabled.modulate_color = Color(0.72, 0.66, 0.66)
	if colour in ["green", "blue", "red"] and ResourceLoader.exists("res://assets/ui/ref/pill_%s.png" % colour):
		# The reference's gold-rimmed pills (Mr.Salmi, Dec 23)
		normal = _ref_pill("pill_" + colour, horizontal, 8, 8 + BUTTON_LIP, 1.0)
		pressed = _ref_pill("pill_" + colour, horizontal, 8 + BUTTON_LIP - 3, 11, 0.9)
		disabled = _ref_pill("pill_" + colour, horizontal, 8, 8 + BUTTON_LIP, 0.7)
	elif colour in RESTYLE_BUTTONS:
		# Mr.Salmi's glossy pills; blue is the grey pill tinted sky blue
		var art: String = RESTYLE_BUTTONS[colour]
		normal = _pill_box("btn_" + art, horizontal, 8, 8 + BUTTON_LIP)
		pressed = _pill_box("btn_%s_pressed" % art, horizontal, 8 + BUTTON_LIP - 3, 11)
		disabled = _pill_box("btn_grey", horizontal, 8, 8 + BUTTON_LIP)
		if colour == "blue":
			normal.modulate_color = Color(0.62, 0.86, 1.25)
			pressed.modulate_color = Color(0.62, 0.86, 1.25)
	var hover: StyleBoxTexture = normal.duplicate()
	hover.modulate_color = normal.modulate_color * Color(1.06, 1.06, 1.06)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.8))
	var edges := {"green": Color("1e5a12"), "red": Color("7a1a14"), "blue": Color("1d4f80")}
	button.add_theme_color_override("font_outline_color", edges.get(colour, Color(0, 0.1, 0.2, 0.35)))
	button.add_theme_constant_override("outline_size", 7 if colour in edges else 6)
	button.add_theme_font_override("font", FONT_BOLD)
	if font_size > 0:
		button.add_theme_font_size_override("font_size", font_size)
	if colour in ["green", "blue", "red"] and ResourceLoader.exists("res://assets/ui/ref/pill_%s.png" % colour):
		# Like the workshop's tabs: never thinner than the pill art, so it keeps its shape
		button.custom_minimum_size.y = maxf(button.custom_minimum_size.y, 92.0)
		button.custom_minimum_size.x = maxf(button.custom_minimum_size.x, 180.0)
		button.add_theme_font_size_override("font_size", maxi(font_size if font_size > 0 else 32, 32))


const RESTYLE_BUTTONS := {"green": "green", "red": "red", "blue": "grey"}


static func _ref_pill(name: String, horizontal: float, top: float, bottom: float, shade: float) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = load("res://assets/ui/ref/%s.png" % name)
	b.texture_margin_left = 44
	b.texture_margin_right = 44
	b.texture_margin_top = 30
	b.texture_margin_bottom = 36
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = top
	b.content_margin_bottom = bottom
	b.modulate_color = Color(shade, shade, shade)
	return b


static func _pill_box(name: String, horizontal: float, top: float, bottom: float) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = load("res://assets/ui/workshop/%s.png" % name)
	b.texture_margin_left = 38
	b.texture_margin_right = 38
	b.texture_margin_top = 20
	b.texture_margin_bottom = 27
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = top
	b.content_margin_bottom = bottom
	return b


## A label in the game's style. `outlined` gives white title-font text with a
## plum edge, for text on colour or on the background.
static func label(text: String, font_size := 30, color := PLUM, outlined := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	if outlined:
		l.add_theme_font_override("font", FONT_BOLD)
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", PLUM)
		l.add_theme_constant_override("outline_size", maxi(6, font_size / 4))
		l.add_theme_color_override("font_shadow_color", Color(PLUM, 0.5))
		l.add_theme_constant_override("shadow_offset_y", 3)
		l.add_theme_constant_override("shadow_offset_x", 0)
	else:
		l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A picture that fills its box and keeps its shape.
static func picture(tex: Texture2D, side: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(side, side)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## The game-wide theme: fonts, default buttons, panels, the XP bar.
static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 32
	t.set_color("font_color", "Label", PLUM)

	var probe := Button.new()
	style_button(probe, "green")
	for name in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		t.set_stylebox(name, "Button", probe.get_theme_stylebox(name))
	for name in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color", "font_outline_color"]:
		t.set_color(name, "Button", probe.get_theme_color(name))
	t.set_constant("outline_size", "Button", 6)
	t.set_font("font", "Button", FONT_BOLD)
	probe.free()

	t.set_stylebox("panel", "PanelContainer", art_box("panel", 38, 34))
	t.set_stylebox("background", "ProgressBar", art_box("bar_track", 0, 0))
	t.set_stylebox("fill", "ProgressBar", art_box("bar_fill", 0, 0))
	return t
