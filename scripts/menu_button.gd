extends BaseButton
## The menu button in the top bar, drawn in code in the glossy look: a honey
## wood tile with a dark brown edge, a shine across its top and three cream
## bars. It sinks a little while pressed.

const SIDE := 92.0
const BROWN := Color("4a2c1a")
const HONEY := Color("c98a4b")
const HONEY_LIGHT := Color("e9b46e")
const HONEY_DARK := Color("9a5c2a")
const CREAM := Color("fff4dc")


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _rounded(rect: Rect2, colour: Color, radius: int) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = colour
	b.set_corner_radius_all(radius)
	b.anti_aliasing = true
	draw_style_box(b, rect)


func _bar(from: Vector2, to: Vector2, width: float, colour: Color) -> void:
	draw_line(from, to, colour, width, true)
	draw_circle(from, width / 2.0, colour)
	draw_circle(to, width / 2.0, colour)


func _draw() -> void:
	var sink := 4.0 if is_pressed() else 0.0
	var s := minf(size.x, size.y)
	var r := Rect2(Vector2((size.x - s) / 2.0, (size.y - s) / 2.0), Vector2(s, s - 6))
	# Shadow, then the dark edge and the darker lip under the face
	_rounded(Rect2(r.position + Vector2(0, 6), r.size), Color(BROWN, 0.35), 26)
	r.position.y += sink
	_rounded(r, BROWN, 26)
	_rounded(r.grow(-4), HONEY_DARK, 22)
	var face := r.grow(-4)
	face.size.y -= 7 - sink * 0.75
	_rounded(face, HONEY, 22)
	# Lighter wood on the top half, then the gloss
	var top := Rect2(face.position + Vector2(3, 3), Vector2(face.size.x - 6, face.size.y * 0.55))
	_rounded(top, HONEY_LIGHT, 19)
	_rounded(Rect2(top.position + Vector2(8, 3), Vector2(top.size.x - 16, top.size.y * 0.42)), Color(1, 1, 1, 0.38), 12)
	# Three cream bars with a brown edge
	var c := face.get_center() + Vector2(0, 2)
	var half := face.size.x * 0.22
	for k in 3:
		var y := c.y + (k - 1) * face.size.y * 0.25
		_bar(Vector2(c.x - half, y), Vector2(c.x + half, y), 11.0, BROWN)
	for k in 3:
		var y := c.y + (k - 1) * face.size.y * 0.25
		_bar(Vector2(c.x - half, y), Vector2(c.x + half, y), 5.5, CREAM)
