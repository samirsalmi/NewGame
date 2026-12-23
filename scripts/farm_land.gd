extends Control
## Farm helpers shared by the farm map and the kitchen: farm art by path and the
## green banknote of the farm's cash.

## A picture under assets/ by its path without ".png", or null.
static var _art_cache := {}   # kept loaded, so a picture drawn every frame isn't reloaded each time


static func art_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _art_cache.has(path):
		var full := "res://assets/%s.png" % path
		_art_cache[path] = load(full) if ResourceLoader.exists(full) else null
	return _art_cache[path]


static func draw_cash(canvas: CanvasItem, at: Vector2, side: float, tint := Color.WHITE) -> void:
	var r := Rect2(at, Vector2(side * 1.5, side))
	var note := art_texture("ui/cash")
	if note:
		var w := side * 1.5
		canvas.draw_texture_rect(note, Rect2(at + Vector2(0, (side - w) / 2.0), Vector2(w, w)), false, tint)
		return
	canvas.draw_rect(r, Color(0.36, 0.68, 0.36, tint.a))
	canvas.draw_rect(r.grow(-side * 0.12), Color(0.55, 0.82, 0.5, tint.a), false, maxf(1.5, side * 0.08))
	canvas.draw_circle(r.get_center(), side * 0.26, Color(0.85, 0.95, 0.75, tint.a))
	canvas.draw_rect(r, Color(0.18, 0.4, 0.2, tint.a), false, maxf(1.5, side * 0.07))


## A Control that shows the banknote, for rows of pictures and pills.
class CashNote extends Control:
	var side := 40.0

	func _init(note_side := 40.0) -> void:
		side = note_side
		custom_minimum_size = Vector2(side * 1.5, side)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var script: GDScript = load("res://scripts/farm_land.gd")
		script.draw_cash(self, Vector2.ZERO, side)
