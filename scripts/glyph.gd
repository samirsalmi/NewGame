extends Control
## A small icon drawn in code, so the UI needs no extra art:
## menu, close, sparkle, ring. Coin, energy, star, check and lock use the
## pictures from tools/make_ui_art.py.

const UiKit := preload("res://scripts/ui_kit.gd")

var kind := "coin"
var tint := Color.WHITE   # used by "sparkle" and "ring"
var _picture: Texture2D   # kept here, so it lives until the frame is drawn


func _init(glyph_kind := "coin", side := 48.0, colour := Color.WHITE) -> void:
	kind = glyph_kind
	tint = colour
	custom_minimum_size = Vector2(side, side)
	size = Vector2(side, side)
	pivot_offset = size / 2.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	resized.connect(func(): pivot_offset = size / 2.0)


## A filled circle with a smoothed edge.
func _disc(centre: Vector2, radius: float, colour: Color) -> void:
	draw_circle(centre, radius, colour)
	draw_arc(centre, radius - 0.5, 0, TAU, maxi(24, int(radius)), colour, 1.5, true)


func _star_points(centre: Vector2, outer: float, inner: float, points := 5) -> PackedVector2Array:
	var result := PackedVector2Array()
	for k in points * 2:
		var r := outer if k % 2 == 0 else inner
		var angle := -PI / 2.0 + PI * k / points
		result.append(centre + Vector2(cos(angle), sin(angle)) * r)
	return result


const TEXTURED := {"coin": "juice/icon_coin", "energy": "juice/icon_energy", "star": "icon_star",
		"check": "juice/icon_tick", "lock": "icon_lock", "gem": "juice/icon_gem"}


func _draw() -> void:
	var s := minf(size.x, size.y)
	var c := size / 2.0
	if kind in TEXTURED:
		if _picture == null:
			_picture = UiKit.texture(TEXTURED[kind])
		draw_texture_rect(_picture, Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false)
		return
	match kind:
		"coin":
			_disc(c + Vector2(0, s * 0.05), s * 0.46, Color("d98a0b"))
			_disc(c, s * 0.46, UiKit.SUN)
			_disc(c, s * 0.33, Color("ffe07a"))
			draw_arc(c, s * 0.33, 0, TAU, 40, Color("e8a21a"), s * 0.06, true)
			var leaf := PackedVector2Array([c + Vector2(0, -s * 0.17), c + Vector2(s * 0.12, 0),
					c + Vector2(0, s * 0.17), c + Vector2(-s * 0.12, 0)])
			draw_colored_polygon(leaf, Color("e8a21a"))
			_disc(c + Vector2(-s * 0.2, -s * 0.2), s * 0.06, Color(1, 1, 1, 0.85))
		"energy":
			_disc(c + Vector2(0, s * 0.05), s * 0.46, UiKit.TEAL_DEEP)
			_disc(c, s * 0.46, UiKit.TEAL)
			var bolt := PackedVector2Array([
				c + Vector2(s * 0.06, -s * 0.34), c + Vector2(-s * 0.2, s * 0.05),
				c + Vector2(-s * 0.01, s * 0.05), c + Vector2(-s * 0.08, s * 0.34),
				c + Vector2(s * 0.2, -s * 0.06), c + Vector2(s * 0.01, -s * 0.06)])
			draw_colored_polygon(bolt, Color("fff27a"))
			draw_polyline(bolt + PackedVector2Array([bolt[0]]), UiKit.PLUM, s * 0.035, true)
		"star":
			draw_colored_polygon(_star_points(c + Vector2(0, s * 0.05), s * 0.5, s * 0.25), Color("c2303f"))
			draw_colored_polygon(_star_points(c, s * 0.5, s * 0.25), UiKit.CORAL)
			draw_colored_polygon(_star_points(c, s * 0.38, s * 0.19), Color("ff7f8a"))
		"lock":
			var body := Rect2(c.x - s * 0.24, c.y - s * 0.04, s * 0.48, s * 0.38)
			draw_arc(c + Vector2(0, -s * 0.06), s * 0.16, PI, TAU, 20, tint, s * 0.08, true)
			draw_rect(body, tint)
			_disc(c + Vector2(0, s * 0.13), s * 0.05, Color(UiKit.TEAL_DEEP, 0.9))
		"check":
			_disc(c + Vector2(0, s * 0.05), s * 0.46, Color("4e9a2c"))
			_disc(c, s * 0.46, UiKit.LIME)
			draw_polyline(PackedVector2Array([c + Vector2(-s * 0.22, 0), c + Vector2(-s * 0.05, s * 0.17),
					c + Vector2(s * 0.24, -s * 0.16)]), Color.WHITE, s * 0.12, true)
		"menu":
			for k in 3:
				var y := c.y + (k - 1) * s * 0.26
				draw_line(Vector2(c.x - s * 0.3, y), Vector2(c.x + s * 0.3, y), Color.WHITE, s * 0.13, true)
		"close":
			var d := s * 0.22
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color.WHITE, s * 0.16, true)
			draw_line(c + Vector2(d, -d), c + Vector2(-d, d), Color.WHITE, s * 0.16, true)
		"organize":
			# Four tiles, with an arrow gathering them
			var t := s * 0.2
			for k in 4:
				var pos := Vector2(s * 0.1 + (k % 2) * (t + s * 0.06), s * 0.25 + (k / 2) * (t + s * 0.06))
				draw_rect(Rect2(pos, Vector2(t, t)), Color.WHITE)
			draw_line(Vector2(s * 0.62, s * 0.5), Vector2(s * 0.9, s * 0.5), Color.WHITE, s * 0.08, true)
			draw_colored_polygon(PackedVector2Array([Vector2(s * 0.95, s * 0.5), Vector2(s * 0.8, s * 0.38),
					Vector2(s * 0.8, s * 0.62)]), Color.WHITE)
		"sparkle":
			draw_colored_polygon(_star_points(c, s * 0.5, s * 0.16, 4), tint)
		"ring":
			draw_arc(c, s * 0.42, 0, TAU, 48, tint, s * 0.08, true)
