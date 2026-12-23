extends Control
## Catch the fruit: a 15-second round. Fruit falls from the top; drag the
## basket left and right to catch it. Each catch is a point; the round ends
## with finished(points).

signal finished(points: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const SECONDS := 15.0
const BASKET := Vector2(220, 170)
const FRUIT := 104.0

var _items: Array = []
var _time := SECONDS
var _points := 0
var _spawn := 0.4
var _done := false
var _basket: TextureRect
var _fruit: Array = []         # [TextureRect, speed]
var _clock: Label
var _score: Label
var _rng := RandomNumberGenerator.new()


func _init(items: Array) -> void:
	_items = items
	custom_minimum_size = Vector2(820, 980)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()


func _ready() -> void:
	var sky := ColorRect.new()
	sky.color = Color("f6e3bb")
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	_basket = TextureRect.new()
	_basket.texture = load("res://assets/ui/fun/basket_catch.png")
	_basket.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_basket.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_basket.size = BASKET
	_basket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_basket)
	_clock = UiKit.label("15", 46, Color.WHITE, true)
	_clock.position = Vector2(24, 16)
	add_child(_clock)
	_score = UiKit.label("0", 46, Color.WHITE, true)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_score)
	resized.connect(_place)
	_place()


var _placed := false


func _place() -> void:
	if not _placed and size.x > BASKET.x:
		_placed = true
		_basket.position.x = (size.x - BASKET.x) / 2.0
	_basket.position = Vector2(clampf(_basket.position.x, 0.0, size.x - BASKET.x), size.y - BASKET.y - 10.0)
	_score.position = Vector2(size.x - 160.0, 16)
	_score.size = Vector2(136, 60)


func points() -> int:
	return _points


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or (event is InputEventMouseButton and event.pressed):
		_basket.position.x = clampf(event.position.x - BASKET.x / 2.0, 0.0, size.x - BASKET.x)


func _process(delta: float) -> void:
	if _done:
		return
	_time -= delta
	_clock.text = str(maxi(0, int(ceil(_time))))
	_spawn -= delta
	if _spawn <= 0.0 and _time > 0.6:
		_spawn = _rng.randf_range(0.45, 0.8)
		var f := TextureRect.new()
		f.texture = GameData.texture(_items[_rng.randi_range(0, _items.size() - 1)])
		f.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		f.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		f.size = Vector2(FRUIT, FRUIT)
		f.position = Vector2(_rng.randf_range(0.0, size.x - FRUIT), -FRUIT)
		f.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(f)
		move_child(f, 1)
		_fruit.append([f, _rng.randf_range(380.0, 560.0)])
	var catch_line := _basket.position.y + 30.0
	for pair in _fruit.duplicate():
		var f: TextureRect = pair[0]
		f.position.y += float(pair[1]) * delta
		var centre := f.position.x + FRUIT / 2.0
		if f.position.y + FRUIT >= catch_line and f.position.y + FRUIT <= catch_line + 60.0 \
				and centre >= _basket.position.x and centre <= _basket.position.x + BASKET.x:
			_points += 1
			Sfx.play("catch", minf(1.0 + 0.03 * _points, 1.6))
			_score.text = str(_points)
			_fruit.erase(pair)
			f.queue_free()
		elif f.position.y > size.y:
			_fruit.erase(pair)
			f.queue_free()
	if _time <= 0.0:
		_done = true
		finished.emit(_points)
