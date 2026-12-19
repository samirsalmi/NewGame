extends RefCounted
## "Visual juice": the generated UI art in assets/ui/juice/ and the small
## effects made from it (glossy items, sparkle bursts, bouncing badges).
## Use it with preload("res://scripts/juice.gd").

const UiKit := preload("res://scripts/ui_kit.gd")
const SHINE := preload("res://shaders/shine.gdshader")

## Nine-patch margins [left, top, right, bottom] for the stretchable art.
const MARGINS := {
	"pill": [84, 30, 46, 30],
	"order_frame": [50, 50, 50, 50],
	"tile_stone": [0, 0, 0, 0],   # tiles stretch whole over the cell
	"tile_grass": [0, 0, 0, 0],
	"tile_wood": [0, 0, 0, 0],
	"reward_banner": [50, 14, 50, 14],
	"info_ribbon": [84, 0, 84, 0],
	"panel_frame": [135, 132, 135, 102],
}


static func texture(name: String) -> Texture2D:
	return load("res://assets/ui/juice/%s.png" % name)


## A stretchable box from one of the juice pictures, scaled by `scale_by`.
static func box(name: String, horizontal := 0.0, vertical := 0.0, scale_by := 1.0) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	var tex := texture(name)
	b.texture = tex
	var m: Array = MARGINS[name]
	b.texture_margin_left = m[0]
	b.texture_margin_top = m[1]
	b.texture_margin_right = m[2]
	b.texture_margin_bottom = m[3]
	b.content_margin_left = horizontal
	b.content_margin_right = horizontal
	b.content_margin_top = vertical
	b.content_margin_bottom = vertical
	return b


## A glossy look for an item picture: more colour, a highlight and a glint.
static func shine_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHINE
	return m


## Sweeps the glint across a picture that has a shine material.
static func glint(node: CanvasItem, seconds := 0.6) -> void:
	var m := node.material as ShaderMaterial
	if m == null:
		return
	m.set_shader_parameter("glint_pos", -0.4)
	node.create_tween().tween_method(func(v: float): m.set_shader_parameter("glint_pos", v),
			-0.4, 1.8, seconds).set_trans(Tween.TRANS_SINE)


## A picture of one of the juice textures, not taking clicks.
static func picture(name: String, side: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # before the size, or it snaps to the texture's
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture = texture(name)
	r.custom_minimum_size = side
	r.size = side
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Golden sparkles burst out from `centre` inside `parent`, spinning and fading.
static func sparkle_burst(parent: Control, centre: Vector2, count := 8, reach := 120.0, side := 64.0) -> void:
	var tex := texture("fx_sparkle")
	for k in count:
		var s := TextureRect.new()
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		s.texture = tex
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sz := side * randf_range(0.6, 1.2)
		s.size = Vector2(sz, sz)
		s.pivot_offset = s.size / 2.0
		s.position = centre - s.size / 2.0
		s.scale = Vector2(0.2, 0.2)
		s.z_index = 10
		parent.add_child(s)
		var direction := Vector2.RIGHT.rotated(TAU * k / count + randf() * 0.5)
		var t := s.create_tween().set_parallel()
		t.tween_property(s, "position", s.position + direction * reach * randf_range(0.6, 1.0), 0.5) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(s, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(s, "rotation", randf_range(-1.5, 1.5), 0.5)
		t.tween_property(s, "modulate:a", 0.0, 0.3).set_delay(0.3)
		t.chain().tween_callback(s.queue_free)


## A bouncing red notification badge with a number or "!". Put it on a corner
## of a control that is not a container (containers resize their children);
## set_text("") hides it.
class Badge extends Control:
	var _label: Label
	var _time := 0.0
	var _base := Vector2.ZERO

	func _init(side := 52.0) -> void:
		custom_minimum_size = Vector2(side, side)
		size = Vector2(side, side)
		pivot_offset = size / 2.0
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 20
		var art := TextureRect.new()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.texture = load("res://assets/ui/juice/badge_red.png")
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
		_label = UiKit.label("", int(side * 0.56), Color.WHITE, true)
		_label.add_theme_constant_override("outline_size", 6)
		_label.add_theme_color_override("font_outline_color", Color("8a1620"))
		_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_label.offset_top = -2
		_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(_label)
		visible = false

	func set_text(text: String) -> void:
		var was := visible
		visible = text != ""
		_label.text = text
		if visible and not was:
			scale = Vector2(0.2, 0.2)
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.3) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func place(at: Vector2) -> void:
		_base = at
		position = at

	func _process(delta: float) -> void:
		if not visible:
			return
		_time += delta
		# a hop every two seconds
		var phase := fmod(_time, 2.0)
		var hop := 0.0
		if phase < 0.4:
			hop = sin(phase / 0.4 * PI) * size.y * 0.22
		position = _base - Vector2(0, hop)
