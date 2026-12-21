extends Control
## The storage crate beside the station grid. Drop a station on it to put it
## away (it has to be empty and not cooking); tap it to see the stored
## stations and put one back on the grid. A red badge counts what's inside.

signal opened

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const CLOSED := "res://assets/ui/storage/crate_closed.png"
const OPEN := "res://assets/ui/storage/crate_open.png"
const TAP_DISTANCE := 24.0

var _picture: TextureRect
var _badge: Control
var _closed: Texture2D
var _open: Texture2D
var _press_at := Vector2.ZERO
var _hovering := false


func _init() -> void:
	custom_minimum_size = Vector2(96, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	_closed = load(CLOSED) if ResourceLoader.exists(CLOSED) else Juice.texture("button_workshop")
	_open = load(OPEN) if ResourceLoader.exists(OPEN) else _closed
	_picture = TextureRect.new()
	_picture.texture = _closed
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_badge = Juice.Badge.new(40.0)
	add_child(_badge)
	resized.connect(_place)
	GameState.changed.connect(refresh)
	_place()
	refresh()


func _place() -> void:
	var side := minf(size.x - 8.0, size.y - 8.0)
	_picture.size = Vector2(side, side)
	_picture.position = (size - _picture.size) / 2.0
	_badge.place(Vector2(size.x - 36, _picture.position.y - 8))


func refresh() -> void:
	var n := GameState.stored_machines().size()
	_badge.set_text(str(n) if n > 0 else "")


func _process(_delta: float) -> void:
	var over := get_viewport().gui_is_dragging() and get_global_rect().has_point(get_global_mouse_position()) \
			and _carrying_station()
	if over != _hovering:
		_hovering = over
		_picture.texture = _open if over else _closed
		queue_redraw()


func _carrying_station() -> bool:
	var data: Variant = get_viewport().gui_get_drag_data()
	return data is Dictionary and data.get("type") == "machine"


func _draw() -> void:
	var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	draw_style_box(UiKit.box(Color(1, 0.97, 0.88, 0.55 if not _hovering else 0.95), 18, 0, 3,
			Color("c98a4b") if not _hovering else UiKit.SUN), r)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
		elif event.position.distance_to(_press_at) < TAP_DISTANCE:
			pivot_offset = size / 2.0
			scale = Vector2(0.92, 0.92)
			create_tween().tween_property(self, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK)
			opened.emit()


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "machine"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.store_machine(int(data["uid"]))
