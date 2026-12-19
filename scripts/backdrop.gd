extends Control
## The scene behind the game: a fruit market at dusk, out of focus, with
## string lights and a wooden counter (assets/ui/backdrop.jpg, drawn by
## tools/make_ui_art.py). Soft lights drift and twinkle over it.

const UiKit := preload("res://scripts/ui_kit.gd")

var _picture: Texture2D
var _time := 0.0
var _motes: Array = []   # [x fraction, y fraction, radius, speed, phase]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = load("res://assets/ui/backdrop.jpg")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 22:
		_motes.append([rng.randf(), rng.randf_range(0.0, 0.8), rng.randf_range(4.0, 10.0),
				rng.randf_range(0.004, 0.012), rng.randf() * TAU])


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	# Fill the screen, keeping the picture's shape and its bottom (the counter) in view.
	var scale_by := maxf(size.x / _picture.get_width(), size.y / _picture.get_height())
	var drawn := Vector2(_picture.get_width(), _picture.get_height()) * scale_by
	draw_texture_rect(_picture, Rect2(Vector2((size.x - drawn.x) / 2.0, size.y - drawn.y), drawn), false)
	for mote in _motes:
		var y := fposmod(float(mote[1]) - _time * float(mote[3]), 0.8) * size.y
		var x := float(mote[0]) * size.x + sin(_time * 0.5 + float(mote[4])) * 20.0
		var glow := 0.5 + 0.5 * sin(_time * 1.3 + float(mote[4]))
		var r := float(mote[2])
		draw_circle(Vector2(x, y), r * 2.6, Color(1, 0.85, 0.55, 0.06 + glow * 0.06))
		draw_circle(Vector2(x, y), r, Color(1, 0.95, 0.8, 0.2 + glow * 0.35))
