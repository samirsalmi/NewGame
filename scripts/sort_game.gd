extends Control
## Sort the basket: a 20-second round. An ingredient shows in the middle; tap
## the basket of its chain (each basket shows its chain's first item). A right
## basket is a point, a wrong one shakes. The round ends with finished(points).

signal finished(points: int)

const UiKit := preload("res://scripts/ui_kit.gd")
const SECONDS := 20.0
const BASKETS := ["basket_red", "basket_green", "basket_yellow"]

var _chains: Array = []        # three chain ids, one a basket
var _time := SECONDS
var _points := 0
var _done := false
var _current := ""
var _item: TextureRect
var _clock: Label
var _score: Label
var _buttons: Array = []
var _rng := RandomNumberGenerator.new()


func _init(chains: Array) -> void:
	_chains = chains
	custom_minimum_size = Vector2(820, 860)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_rng.randomize()


func _ready() -> void:
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.add_theme_constant_override("separation", 20)
	add_child(column)
	var top := HBoxContainer.new()
	_clock = UiKit.label("20", 46, Color("4a2c1a"), false)
	_clock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_clock)
	_score = UiKit.label("0", 46, Color("4a2c1a"), false)
	top.add_child(_score)
	column.add_child(top)
	_item = TextureRect.new()
	_item.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item.custom_minimum_size = Vector2(300, 300)
	_item.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_item)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	column.add_child(row)
	for k in _chains.size():
		var b := TextureButton.new()
		b.texture_normal = load("res://assets/ui/fun/%s.png" % BASKETS[k % BASKETS.size()])
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(240, 220)
		var tag := TextureRect.new()
		tag.texture = GameData.texture(GameData.chain_items[_chains[k]][0])
		tag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tag.size = Vector2(100, 100)
		tag.position = Vector2(70, 10)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(tag)
		var chain: String = _chains[k]
		b.pressed.connect(func(): choose(chain, b))
		row.add_child(b)
		_buttons.append(b)
	_next()


func points() -> int:
	return _points


func current() -> String:
	return _current


## The player put the item in the basket of `chain`.
func choose(chain: String, button: Control = null) -> void:
	if _done or _current == "":
		return
	if GameData.items[_current]["chain"] == chain:
		_points += 1
		_score.text = str(_points)
		Sfx.play("catch", minf(1.0 + 0.03 * _points, 1.6))
	elif button:
		Sfx.play("no")
		var start := button.position
		var t := button.create_tween()
		for dx in [-14.0, 14.0, -8.0, 0.0]:
			t.tween_property(button, "position:x", start.x + dx, 0.05)
	_next()


func _next() -> void:
	var chain: String = _chains[_rng.randi_range(0, _chains.size() - 1)]
	var list: Array = GameData.chain_items[chain]
	_current = list[_rng.randi_range(0, mini(3, list.size() - 1))]
	_item.texture = GameData.texture(_current)
	_item.pivot_offset = _item.custom_minimum_size / 2.0
	_item.scale = Vector2(0.7, 0.7)
	_item.create_tween().tween_property(_item, "scale", Vector2.ONE, 0.15)


func _process(delta: float) -> void:
	if _done:
		return
	_time -= delta
	_clock.text = str(maxi(0, int(ceil(_time))))
	if _time <= 0.0:
		_done = true
		for b in _buttons:
			b.disabled = true
		finished.emit(_points)
