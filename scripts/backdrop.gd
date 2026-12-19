extends Control
## The scene behind the game: a sunny harbour market street
## (assets/ui/backdrop_village.jpg). It fills the screen, keeping the market
## stalls at the top in view.

var _picture: Texture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture = load("res://assets/ui/backdrop_village.jpg")
	# warmer, more colourful, with golden light from the upper left
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sunny.gdshader")
	material = m
	resized.connect(queue_redraw)


func _draw() -> void:
	var scale_by := maxf(size.x / _picture.get_width(), size.y / _picture.get_height())
	var drawn := Vector2(_picture.get_width(), _picture.get_height()) * scale_by
	draw_texture_rect(_picture, Rect2(Vector2((size.x - drawn.x) / 2.0, (size.y - drawn.y) / 2.0), drawn), false)
