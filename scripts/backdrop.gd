extends Control
## The scene behind the game: a fruit market at sunset. A striped awning along
## the top, a warm sky with a low sun, bunting that sways, drifting sparkles
## and a wooden counter under the shop. All drawn in code, so it fits any
## screen shape.

const UiKit := preload("res://scripts/ui_kit.gd")

const SKY := [
	[0.00, Color("ffc982")],
	[0.22, Color("ffa877")],
	[0.48, Color("f47f7c")],
	[0.78, Color("c95a7f")],
	[1.00, Color("7e3468")],
]
const AWNING_STRIPE := 96.0
const AWNING_DEPTH := 92.0

var _time := 0.0
var _motes: Array = []   # [x fraction, y fraction, radius, speed, phase]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 28:
		_motes.append([rng.randf(), rng.randf(), rng.randf_range(3.0, 8.0),
				rng.randf_range(0.006, 0.02), rng.randf() * TAU])


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	_draw_sky(w, h)
	_draw_sun(Vector2(w * 0.74, h * 0.15), minf(w, h) * 0.17)
	_draw_hills(w, h)
	_draw_motes(w, h)
	_draw_counter(w, h)
	_draw_bunting(w, h * 0.105)
	_draw_awning(w)


func _draw_sky(w: float, h: float) -> void:
	for k in SKY.size() - 1:
		var y0: float = SKY[k][0] * h
		var y1: float = SKY[k + 1][0] * h
		var c0: Color = SKY[k][1]
		var c1: Color = SKY[k + 1][1]
		draw_polygon(PackedVector2Array([Vector2(0, y0), Vector2(w, y0), Vector2(w, y1), Vector2(0, y1)]),
				PackedColorArray([c0, c0, c1, c1]))


func _draw_sun(centre: Vector2, radius: float) -> void:
	# Slowly turning rays
	for k in 14:
		var angle := _time * 0.05 + TAU * k / 14.0
		var a := centre + Vector2(cos(angle - 0.07), sin(angle - 0.07)) * radius * 1.15
		var b := centre + Vector2(cos(angle + 0.07), sin(angle + 0.07)) * radius * 1.15
		var tip := centre + Vector2(cos(angle), sin(angle)) * radius * 2.6
		draw_colored_polygon(PackedVector2Array([a, tip, b]), Color(1, 0.97, 0.8, 0.13))
	for k in 3:
		draw_circle(centre, radius * (1.55 - k * 0.17), Color(1, 0.92, 0.7, 0.12 + k * 0.05))
	draw_circle(centre, radius, Color("ffe58a"))
	draw_circle(centre + Vector2(-radius * 0.12, -radius * 0.12), radius * 0.8, Color("fff2b8"))


func _wave(w: float, base: float, amplitude: float, length: float, shift: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var steps := 48
	for k in steps + 1:
		var x := w * k / steps
		points.append(Vector2(x, base + sin(x / length + shift) * amplitude))
	return points


func _draw_hills(w: float, h: float) -> void:
	var layers := [[0.30, Color("e98a7a"), 26.0, 140.0, 0.0], [0.33, Color("d8697c"), 34.0, 110.0, 2.0]]
	for layer in layers:
		var top := _wave(w, h * float(layer[0]), layer[2], layer[3], layer[4])
		top.append(Vector2(w, h))
		top.append(Vector2(0, h))
		draw_colored_polygon(top, layer[1])


func _draw_motes(w: float, h: float) -> void:
	for mote in _motes:
		var y := fposmod(float(mote[1]) - _time * float(mote[3]), 1.0) * h
		var x := float(mote[0]) * w + sin(_time * 0.6 + float(mote[4])) * 18.0
		var glow := 0.25 + 0.2 * sin(_time * 1.5 + float(mote[4]))
		draw_circle(Vector2(x, y), float(mote[2]) * 2.2, Color(1, 0.95, 0.75, glow * 0.35))
		draw_circle(Vector2(x, y), float(mote[2]), Color(1, 0.97, 0.85, glow))


## Wooden counter with a scalloped cloth, under the shop and the station.
func _draw_counter(w: float, h: float) -> void:
	var top := h - 430.0
	draw_rect(Rect2(0, top, w, h - top), Color("a8572f"))
	var plank := 64.0
	var y := top + 70.0
	while y < h:
		draw_rect(Rect2(0, y, w, 5), Color("8c4424"))
		draw_rect(Rect2(0, y + 5, w, 3), Color(1, 0.8, 0.6, 0.12))
		y += plank
	# Cloth edge
	draw_rect(Rect2(0, top, w, 34), UiKit.CREAM)
	var r := 22.0
	var x := r
	while x < w + r:
		draw_circle(Vector2(x, top + 34), r, UiKit.CREAM)
		x += r * 2.0
	draw_rect(Rect2(0, top + 12, w, 8), Color(UiKit.CORAL, 0.8))


func _draw_bunting(w: float, y: float) -> void:
	var sag := 60.0
	var count := 11
	var string := PackedVector2Array()
	for k in 33:
		var t := k / 32.0
		string.append(Vector2(w * t, y + sag * 4.0 * t * (1.0 - t)))
	draw_polyline(string, UiKit.PLUM, 4.0, true)
	for k in count:
		var t := (k + 0.5) / count
		var anchor := Vector2(w * t, y + sag * 4.0 * t * (1.0 - t))
		var swing := sin(_time * 1.6 + k * 0.9) * 0.12
		var half := 30.0
		var tip := anchor + Vector2(0, 64).rotated(swing)
		var flag := PackedVector2Array([anchor + Vector2(-half, 0), anchor + Vector2(half, 0), tip])
		var colour: Color = UiKit.FESTIVE[k % 7]
		draw_colored_polygon(flag, colour)
		draw_polyline(flag + PackedVector2Array([flag[0]]), Color(UiKit.PLUM, 0.5), 2.0, true)


func _draw_awning(w: float) -> void:
	var count := int(ceil(w / AWNING_STRIPE))
	# Shadow under the scallops first
	for k in count:
		draw_circle(Vector2(k * AWNING_STRIPE + AWNING_STRIPE / 2.0, AWNING_DEPTH + 8), AWNING_STRIPE / 2.0, Color(UiKit.PLUM, 0.22))
	for k in count:
		var x := k * AWNING_STRIPE
		var colour := UiKit.TEAL if k % 2 == 0 else UiKit.CREAM
		draw_rect(Rect2(x, 0, AWNING_STRIPE, AWNING_DEPTH), colour)
		draw_circle(Vector2(x + AWNING_STRIPE / 2.0, AWNING_DEPTH), AWNING_STRIPE / 2.0, colour)
