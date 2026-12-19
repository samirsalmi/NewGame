extends Control
## A customer's face, drawn in code from a number ("look"), so every guest at
## the counter looks a little different until real character art exists.

const UiKit := preload("res://scripts/ui_kit.gd")

const SKIN := [Color("ffd9b8"), Color("f2b98f"), Color("d99a6c"), Color("a86b45"), Color("7a4a2e")]
const HAIR := [Color("3a1e3b"), Color("6b3b22"), Color("c9772f"), Color("f2c14e"), Color("d9d2c5"), Color("b8457a")]
const BACKS := [Color("ffd27a"), Color("a8e6cf"), Color("ffb3ba"), Color("bde0fe"), Color("d7c4f2"), Color("ffe5a5")]

var look := 0


func set_look(value: int) -> void:
	look = value
	queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _roll(salt: int, sides: int) -> int:
	return absi(hash(look * 31 + salt * 977)) % sides


func _pick(list: Array, salt: int) -> Variant:
	return list[_roll(salt, list.size())]


func _ellipse(centre: Vector2, radii: Vector2, colour: Color, from := 0.0, to := TAU) -> void:
	var points := PackedVector2Array()
	var steps := 32
	for k in steps + 1:
		var a := lerpf(from, to, float(k) / steps)
		points.append(centre + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(points, colour)


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := Vector2(size.x / 2.0, size.y / 2.0)
	var skin: Color = _pick(SKIN, 1)
	var hair: Color = _pick(HAIR, 2)
	var outfit: Color = _pick(UiKit.FESTIVE, 3)
	if outfit == Color.WHITE:
		outfit = UiKit.TEAL
	var style := _roll(5, 5)

	# Round frame
	draw_circle(c, s * 0.5, UiKit.CREAM)
	draw_circle(c, s * 0.45, _pick(BACKS, 4))

	# Shoulders
	_ellipse(c + Vector2(0, s * 0.44), Vector2(s * 0.27, s * 0.2), outfit, PI, TAU)

	var head := c + Vector2(0, -s * 0.01)
	var r := s * 0.255
	# Hair behind the head
	if style == 1:
		draw_circle(head + Vector2(0, -r * 1.05), r * 0.5, hair)  # bun
	elif style == 2:
		for k in 9:
			var a := PI + PI * k / 8.0
			draw_circle(head + Vector2(cos(a), sin(a)) * r * 1.02, r * 0.38, hair)  # curls
	elif style == 4:
		_ellipse(head + Vector2(0, r * 0.25), Vector2(r * 1.15, r * 1.25), hair)  # long

	draw_circle(head, r, skin)
	# Ears
	draw_circle(head + Vector2(-r * 0.98, r * 0.1), r * 0.2, skin)
	draw_circle(head + Vector2(r * 0.98, r * 0.1), r * 0.2, skin)

	# Hair on top
	match style:
		0:
			_ellipse(head + Vector2(0, -r * 0.35), Vector2(r * 1.02, r * 0.7), hair, PI, TAU)
		1, 4:
			_ellipse(head + Vector2(0, -r * 0.3), Vector2(r * 1.0, r * 0.72), hair, PI, TAU)
			_ellipse(head + Vector2(r * 0.35, -r * 0.42), Vector2(r * 0.55, r * 0.32), hair)
		2:
			_ellipse(head + Vector2(0, -r * 0.4), Vector2(r * 0.95, r * 0.6), hair, PI, TAU)
		3:
			# Chef's cap in the outfit colour
			_ellipse(head + Vector2(0, -r * 0.35), Vector2(r * 1.02, r * 0.62), hair, PI, TAU)
			draw_rect(Rect2(head.x - r * 0.85, head.y - r * 1.05, r * 1.7, r * 0.35), Color.WHITE)
			draw_circle(head + Vector2(-r * 0.45, -r * 1.25), r * 0.42, Color.WHITE)
			draw_circle(head + Vector2(r * 0.45, -r * 1.25), r * 0.42, Color.WHITE)
			draw_circle(head + Vector2(0, -r * 1.45), r * 0.48, Color.WHITE)

	# Face
	var eye_y := head.y + r * 0.08
	for side in [-1, 1]:
		_ellipse(Vector2(head.x + side * r * 0.38, eye_y), Vector2(r * 0.11, r * 0.15), UiKit.PLUM)
		draw_circle(Vector2(head.x + side * r * 0.38 + r * 0.04, eye_y - r * 0.05), r * 0.04, Color.WHITE)
		draw_circle(Vector2(head.x + side * r * 0.58, head.y + r * 0.38), r * 0.14, Color(1, 0.45, 0.5, 0.45))
	draw_arc(head + Vector2(0, r * 0.32), r * 0.25, 0.2, PI - 0.2, 16, UiKit.PLUM, r * 0.09, true)

	# Accessories
	var extra := _roll(6, 4)
	if extra == 1:
		for side in [-1, 1]:
			draw_arc(Vector2(head.x + side * r * 0.38, eye_y), r * 0.24, 0, TAU, 20, UiKit.PLUM, r * 0.07, true)
		draw_line(Vector2(head.x - r * 0.14, eye_y), Vector2(head.x + r * 0.14, eye_y), UiKit.PLUM, r * 0.07)
	elif extra == 2 and style != 3:
		var flower := head + Vector2(-r * 0.75, -r * 0.6)
		for k in 5:
			var a := TAU * k / 5.0
			draw_circle(flower + Vector2(cos(a), sin(a)) * r * 0.18, r * 0.14, Color.WHITE)
		draw_circle(flower, r * 0.1, UiKit.SUN)

	# Frame ring on top, so nothing pokes out of the circle
	draw_arc(c, s * 0.475, 0, TAU, 64, UiKit.CREAM, s * 0.055, true)
	draw_arc(c, s * 0.448, 0, TAU, 64, Color(UiKit.PLUM, 0.18), s * 0.012, true)
