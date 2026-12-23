extends Control
## A small icon drawn in code, so the UI needs no extra art:
## menu, close, sparkle, ring, and the symbols of the picture hints
## (plus, equals, arrow, up, down, back, no, tap, clock, grid, play, thumb). Coin, energy, star, check and lock use the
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
		"check": "juice/icon_tick", "lock": "icon_lock", "gem": "juice/icon_gem", "bolt": "juice/icon_bolt"}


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
		"plus":
			var d := s * 0.32
			for pass_k in 2:
				var w := s * (0.24 if pass_k == 0 else 0.14)
				var col := Color(1, 1, 1, 0.9) if pass_k == 0 else tint
				draw_line(c + Vector2(-d, 0), c + Vector2(d, 0), col, w, true)
				draw_line(c + Vector2(0, -d), c + Vector2(0, d), col, w, true)
		"equals":
			var d := s * 0.32
			for pass_k in 2:
				var w := s * (0.2 if pass_k == 0 else 0.11)
				var col := Color(1, 1, 1, 0.9) if pass_k == 0 else tint
				for y in [-s * 0.13, s * 0.13]:
					draw_line(c + Vector2(-d, y), c + Vector2(d, y), col, w, true)
		"arrow", "up", "down":
			var turn := {"arrow": 0.0, "up": -PI / 2.0, "down": PI / 2.0}[kind] as float
			var pts := PackedVector2Array([Vector2(-0.38, -0.1), Vector2(0.06, -0.1), Vector2(0.06, -0.3),
					Vector2(0.42, 0.0), Vector2(0.06, 0.3), Vector2(0.06, 0.1), Vector2(-0.38, 0.1)])
			var shape := PackedVector2Array()
			for p in pts:
				shape.append(c + (p * s).rotated(turn))
			draw_colored_polygon(shape, tint)
			draw_polyline(shape + PackedVector2Array([shape[0]]), Color(1, 1, 1, 0.9), s * 0.05, true)
		"back":
			# A curved arrow turning back: put it back where it came from
			draw_arc(c + Vector2(s * 0.04, s * 0.06), s * 0.26, -PI * 0.9, PI * 0.55, 24, Color.WHITE, s * 0.2, true)
			draw_arc(c + Vector2(s * 0.04, s * 0.06), s * 0.26, -PI * 0.9, PI * 0.55, 24, tint, s * 0.11, true)
			var tip := c + Vector2(s * 0.04, s * 0.06) + Vector2.RIGHT.rotated(-PI * 0.9) * s * 0.26
			var head := PackedVector2Array([tip + Vector2(-s * 0.2, s * 0.02), tip + Vector2(s * 0.12, -s * 0.12),
					tip + Vector2(s * 0.1, s * 0.2)])
			draw_colored_polygon(head, tint)
		"no":
			_disc(c + Vector2(0, s * 0.04), s * 0.44, Color("9a1f26"))
			_disc(c, s * 0.44, Color("e2453f"))
			var d := s * 0.17
			draw_line(c + Vector2(-d, -d), c + Vector2(d, d), Color.WHITE, s * 0.12, true)
			draw_line(c + Vector2(d, -d), c + Vector2(-d, d), Color.WHITE, s * 0.12, true)
		"tap":
			# A pointing hand: index finger up, the other fingers curled, the
			# thumb out to the side, and two tap ripples above the fingertip
			var ink := Color("4a2c1a")
			var skin := Color("ffe2c4")
			var tip := c + Vector2(-s * 0.02, -s * 0.36)
			draw_arc(tip, s * 0.13, PI * 1.05, PI * 1.95, 16, Color(ink, 0.85), s * 0.05, true)
			draw_arc(tip, s * 0.22, PI * 1.1, PI * 1.9, 20, Color(ink, 0.5), s * 0.05, true)
			var parts := [
				[Rect2(c.x - s * 0.1, c.y - s * 0.36, s * 0.17, s * 0.5), s * 0.085],    # index finger
				[Rect2(c.x - s * 0.17, c.y - s * 0.04, s * 0.45, s * 0.42), s * 0.13],   # palm
				[Rect2(c.x + s * 0.05, c.y - s * 0.08, s * 0.12, s * 0.2), s * 0.06],    # curled fingers
				[Rect2(c.x + s * 0.15, c.y - s * 0.04, s * 0.12, s * 0.2), s * 0.06],
				[Rect2(c.x - s * 0.3, c.y + s * 0.02, s * 0.22, s * 0.13), s * 0.065],   # thumb
			]
			for pass_k in 2:
				for part in parts:
					var box := StyleBoxFlat.new()
					box.bg_color = ink if pass_k == 0 else skin
					box.set_corner_radius_all(int(part[1] + (s * 0.035 if pass_k == 0 else 0.0)))
					box.anti_aliasing = true
					draw_style_box(box, (part[0] as Rect2).grow(s * 0.035 if pass_k == 0 else 0.0))
		"clock":
			_disc(c + Vector2(0, s * 0.04), s * 0.44, Color("4a2c1a"))
			_disc(c, s * 0.44, Color("4a2c1a"))
			_disc(c, s * 0.37, Color("fff8ec"))
			draw_line(c, c + Vector2(0, -s * 0.25), Color("4a2c1a"), s * 0.07, true)
			draw_line(c, c + Vector2(s * 0.18, s * 0.06), Color("4a2c1a"), s * 0.07, true)
			_disc(c, s * 0.05, Color("e2453f"))
		"timer":
			# The kitchen timer: a gold stopwatch with a lightning flash
			var ink := Color("4a2c1a")
			draw_rect(Rect2(c + Vector2(-s * 0.08, -s * 0.5), Vector2(s * 0.16, s * 0.12)), ink)
			_disc(c + Vector2(0, s * 0.08), s * 0.4, ink)
			_disc(c + Vector2(0, s * 0.05), s * 0.4, ink)
			_disc(c + Vector2(0, s * 0.05), s * 0.34, UiKit.SUN)
			_disc(c + Vector2(0, s * 0.05), s * 0.26, Color("fff8ec"))
			var bolt := PackedVector2Array([c + Vector2(s * 0.05, -s * 0.17), c + Vector2(-s * 0.12, s * 0.09),
					c + Vector2(0, s * 0.09), c + Vector2(-s * 0.05, s * 0.27), c + Vector2(s * 0.12, 0.0),
					c + Vector2(0, 0.0)])
			draw_colored_polygon(bolt, Color("e2453f"))
		"restock", "small_restock":
			# The restock crate: a wooden crate with a green arrow up (a small
			# crate: a lighter crate with a blue arrow)
			var ink := Color("4a2c1a")
			var box := Rect2(c + Vector2(-s * 0.42, -s * 0.1), Vector2(s * 0.84, s * 0.52))
			draw_rect(box.grow(s * 0.035), ink)
			draw_rect(box, Color("c98a4b") if kind == "restock" else Color("e3b57a"))
			for k in 3:
				var y := box.position.y + box.size.y * (0.33 * k + 0.16)
				draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color("8a5a2b"), s * 0.03, true)
			draw_line(box.position, box.end, Color("8a5a2b"), s * 0.05, true)
			var arrow := PackedVector2Array([c + Vector2(0, -s * 0.5), c + Vector2(s * 0.24, -s * 0.22),
					c + Vector2(s * 0.1, -s * 0.22), c + Vector2(s * 0.1, s * 0.02), c + Vector2(-s * 0.1, s * 0.02),
					c + Vector2(-s * 0.1, -s * 0.22), c + Vector2(-s * 0.24, -s * 0.22)])
			var outline := arrow.duplicate()
			outline.append(arrow[0])
			draw_colored_polygon(arrow, Color("4caf50") if kind == "restock" else Color("3d8fd6"))
			draw_polyline(outline, ink, s * 0.035, true)
		"grid":
			# A full board: three rows of tiles, every one taken
			var t := s * 0.26
			var gap := s * 0.04
			var start := c - Vector2(t * 1.5 + gap, t * 1.5 + gap)
			for k in 9:
				var pos := start + Vector2((k % 3) * (t + gap), (k / 3) * (t + gap))
				draw_rect(Rect2(pos, Vector2(t, t)), Color("c98a4b"))
				_disc(pos + Vector2(t, t) / 2.0, t * 0.3, Color("e2453f") if k % 2 == 0 else Color("8fd14f"))
		"play":
			var tri := PackedVector2Array([c + Vector2(-s * 0.2, -s * 0.3), c + Vector2(s * 0.32, 0),
					c + Vector2(-s * 0.2, s * 0.3)])
			draw_colored_polygon(tri, tint)
		"thumb":
			# A white thumbs-up on a green disc, for a happy customer
			_disc(c + Vector2(0, s * 0.04), s * 0.47, Color("2e7d3a"))
			_disc(c, s * 0.47, Color("4cb85a"))
			draw_arc(c, s * 0.47, 0, TAU, 48, Color(1, 1, 1, 0.8), s * 0.04, true)
			var ink := Color("2a5a2e")
			var parts := [
				[Rect2(c.x - s * 0.04, c.y - s * 0.34, s * 0.15, s * 0.36), s * 0.075],   # thumb
				[Rect2(c.x - s * 0.13, c.y - s * 0.06, s * 0.36, s * 0.33), s * 0.08],    # curled fingers
				[Rect2(c.x - s * 0.29, c.y - s * 0.06, s * 0.13, s * 0.34), s * 0.03],    # cuff
			]
			for pass_k in 2:
				for part in parts:
					var box := StyleBoxFlat.new()
					box.bg_color = ink if pass_k == 0 else Color.WHITE
					box.set_corner_radius_all(int(part[1] + (s * 0.03 if pass_k == 0 else 0.0)))
					box.anti_aliasing = true
					draw_style_box(box, (part[0] as Rect2).grow(s * 0.03 if pass_k == 0 else 0.0))
			for k in 3:
				var y := c.y + s * (0.03 + k * 0.08)
				draw_line(Vector2(c.x + s * 0.04, y), Vector2(c.x + s * 0.2, y), Color(ink, 0.6), s * 0.025, true)
