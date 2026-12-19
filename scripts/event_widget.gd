extends Control
## A small floating event widget above the customers (Daily Deal, Harvest
## Festival, Lucky Spin). For now they are decoration: they bob, show a
## countdown, and a tap says the event is coming soon.

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")

var title := ""
var _art: TextureRect
var _timer: Label
var _badge: Control
var _time := 0.0
var _ends_at := 0.0   # unix time the stand-in countdown reaches zero
var _press := Vector2.ZERO


func setup(art: String, caption: String, ends_at: float, badge := "") -> void:
	title = caption
	_ends_at = ends_at
	custom_minimum_size = Vector2(124, 104)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = caption
	_art = Juice.picture(art, Vector2(108, 108))
	_art.position = Vector2(8, -10)
	_art.pivot_offset = Vector2(54, 66)
	add_child(_art)
	_timer = UiKit.label("", 20, Color.WHITE, true)
	_timer.add_theme_constant_override("outline_size", 6)
	_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer.position = Vector2(0, 78)
	_timer.size = Vector2(124, 30)
	add_child(_timer)
	_badge = Juice.Badge.new(38.0)
	_badge.place(Vector2(88, -10))
	add_child(_badge)
	_badge.set_text(badge)
	_time = randf() * 3.0


func _process(delta: float) -> void:
	_time += delta
	_art.rotation = sin(_time * 1.7) * 0.07
	_art.position.y = -10 + sin(_time * 2.3) * 3.0
	var left := int(maxf(0.0, _ends_at - Time.get_unix_time_from_system()))
	if _ends_at <= 0.0:
		_timer.text = "Spin!"
	elif left >= 86400:
		_timer.text = "%dd %dh" % [left / 86400, (left % 86400) / 3600]
	else:
		_timer.text = "%d:%02d:%02d" % [left / 3600, (left % 3600) / 60, left % 60]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press = event.position
		elif event.position.distance_to(_press) < 24.0:
			_art.scale = Vector2(1.2, 1.2)
			create_tween().tween_property(_art, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
			GameState.toast.emit("%s is coming soon." % title)
