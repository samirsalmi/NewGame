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


## Mr.Salmi's wooden kitchen wall fills the bottom of the screen, behind the stalls and stations.
var wall_top := -1.0      # set by the main screen: where the kitchen starts
var _wall: Texture2D = load("res://assets/ui/ref/kitchen_wall.jpg") if ResourceLoader.exists("res://assets/ui/ref/kitchen_wall.jpg") else null


func _draw() -> void:
	var scale_by := maxf(size.x / _picture.get_width(), size.y / _picture.get_height())
	var drawn := Vector2(_picture.get_width(), _picture.get_height()) * scale_by
	draw_texture_rect(_picture, Rect2(Vector2((size.x - drawn.x) / 2.0, (size.y - drawn.y) / 2.0), drawn), false)
	if _wall and wall_top >= 0.0:
		var h := size.y - wall_top
		var w := maxf(size.x, h * _wall.get_width() / float(_wall.get_height()))
		draw_texture_rect(_wall, Rect2(Vector2((size.x - w) / 2.0, wall_top), Vector2(w, h)), false)
