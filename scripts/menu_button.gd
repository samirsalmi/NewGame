extends BaseButton
## The menu button in the top bar: the generated honey-wood button with three
## cream bars (assets/ui/juice/button_menu.png). It sinks a little while pressed.

const SIDE := 92.0

var _art: Texture2D


func _init() -> void:
	custom_minimum_size = Vector2(SIDE, SIDE)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	focus_mode = Control.FOCUS_NONE
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)


func _draw() -> void:
	# The generated honey-wood button, keeping its shape; it sinks while pressed.
	if _art == null:
		var ref := "res://assets/ui/ref/menu_button.png"
		_art = load(ref) if ResourceLoader.exists(ref) else load("res://assets/ui/juice/button_menu.png")
	var tex_size := _art.get_size()
	var fit := minf(size.x / tex_size.x, size.y / tex_size.y)
	var drawn := tex_size * fit
	var at := (size - drawn) / 2.0
	var tint := Color.WHITE
	if is_pressed():
		at.y += 3.0
		tint = Color(0.9, 0.88, 0.85)
	draw_texture_rect(_art, Rect2(at, drawn), false, tint)
