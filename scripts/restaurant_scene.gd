extends Control
## A restaurant's room, drawn: the room picture (shabby until the first step,
## fresh after), every piece the player has paid for, and the next step's
## pieces as faint shadows. A new piece pops in with a puff of dust. Pieces
## without art yet are drawn as simple labelled shapes.

const Juice := preload("res://scripts/juice.gd")

var restaurant := ""
var _pops: Dictionary = {}       # step index -> seconds since it was bought
var _font: Font
static var _art_cache := {}


func setup(id: String, width: float, popping := -1) -> void:
	restaurant = id
	custom_minimum_size = Vector2(width, width)
	mouse_filter = Control.MOUSE_FILTER_PASS
	GameState.renovated.connect(_on_renovated)
	if popping >= 0:   # the step just bought pops in once the scene is on screen
		ready.connect(func(): _on_renovated.call_deferred(id, popping), CONNECT_ONE_SHOT)


func _exit_tree() -> void:
	if GameState.renovated.is_connected(_on_renovated):
		GameState.renovated.disconnect(_on_renovated)


static func art(path: String) -> Texture2D:
	if path == "":
		return null
	if not _art_cache.has(path):
		var full := "res://assets/%s.png" % path
		_art_cache[path] = load(full) if ResourceLoader.exists(full) else null
	return _art_cache[path]


func _on_renovated(id: String, step: int) -> void:
	if id == restaurant:
		_pops[step] = 0.0
		var steps := GameState.restaurant_steps(id)
		for p in steps[step].get("pieces", []):
			Juice.sparkle_burst(self, _piece_rect(p).get_center(), 8, 90.0, 44.0)


func _process(delta: float) -> void:
	for k in _pops.keys():
		_pops[k] += delta
		if _pops[k] > 0.9:
			_pops.erase(k)
	if not _pops.is_empty():
		queue_redraw()


func _piece_rect(p: Dictionary) -> Rect2:
	var side := float(p.get("size", 0.2)) * size.x
	var foot := Vector2(float(p.get("x", 0.5)) * size.x, float(p.get("y", 0.9)) * size.y)
	return Rect2(foot - Vector2(side / 2.0, side), Vector2(side, side))


func _draw() -> void:
	if _font == null:
		_font = get_theme_default_font()
	var data := GameState.restaurant_data(restaurant)
	var steps := GameState.restaurant_steps(restaurant)
	var done := GameState.steps_done(restaurant)
	var fresh := done >= 1 and not steps.is_empty() and bool(steps[0].get("room", false))
	var room := art(str(data.get("room_after" if fresh else "room_before", "")))
	var whole := Rect2(Vector2.ZERO, size)
	if room:
		# the room picture is square, framed at 86% of its canvas: grow it to fill the scene
		var side := size.x / 0.86
		draw_texture_rect(room, Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side)), false)
	else:
		_draw_room(whole, fresh)
	# Pieces, lowest z first; the next step's pieces as shadows
	var list: Array = []
	for i in steps.size():
		if i > done:
			break
		for p in steps[i].get("pieces", []):
			list.append({"p": p, "step": i, "ghost": i == done})
	list.sort_custom(func(a, b): return int(a["p"].get("z", 0)) < int(b["p"].get("z", 0)))
	for entry in list:
		var p: Dictionary = entry["p"]
		var r := _piece_rect(p)
		var tint := Color(0.15, 0.1, 0.08, 0.28) if entry["ghost"] else Color.WHITE
		var scale_by := 1.0
		var step: int = entry["step"]
		if _pops.has(step):
			var t: float = _pops[step] / 0.9
			scale_by = minf(1.0, t * 3.0) * (1.0 + 0.15 * sin(minf(1.0, t * 1.5) * PI))
			# a puff of dust around its foot
			for k in 6:
				var a := k * TAU / 6.0
				var d := r.size.x * (0.3 + 0.5 * t)
				draw_circle(Vector2(r.get_center().x, r.end.y) + Vector2(cos(a) * d, sin(a) * d * 0.35 - 10.0),
						r.size.x * 0.12 * (1.0 - t), Color(0.85, 0.8, 0.72, 0.7 * (1.0 - t)))
		var foot := Vector2(r.get_center().x, r.end.y)
		draw_set_transform(foot, 0.0, Vector2.ONE * scale_by)
		var local := Rect2(Vector2(-r.size.x / 2.0, -r.size.y), r.size)
		var tex := art(str(p.get("art", "")))
		if tex:
			draw_texture_rect(tex, local, false, tint)
		else:
			_draw_stand_in(local, str(p.get("art", "")).get_file(), tint)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_room(r: Rect2, fresh: bool) -> void:
	var floor_y := r.size.y * 0.62
	draw_rect(Rect2(0, 0, r.size.x, floor_y), Color("f4ead8") if fresh else Color("cdbb9c"))
	draw_rect(Rect2(0, floor_y, r.size.x, r.size.y - floor_y), Color("6fa0c8") if fresh else Color("9a8a72"))
	var tile := 60.0
	var y := floor_y
	while y < r.size.y:
		var x := 0.0
		while x < r.size.x:
			draw_rect(Rect2(x, y, tile, tile * 0.5), Color(1, 1, 1, 0.18 if fresh else 0.08), false, 2.0)
			x += tile
		y += tile * 0.5
	if not fresh:
		for k in 5:
			var x := r.size.x * (0.12 + k * 0.19)
			var yy := 60.0 + float((k * 47) % 160)
			draw_polyline(PackedVector2Array([Vector2(x, yy), Vector2(x + 16, yy + 18), Vector2(x + 6, yy + 34), Vector2(x + 22, yy + 50)]),
					Color("7d6a52"), 3.0)
		# boarded-up window
		var w := Rect2(r.size.x * 0.12, r.size.y * 0.2, r.size.x * 0.24, r.size.y * 0.24)
		draw_rect(w, Color("5d4a36"))
		for k in 3:
			draw_line(w.position + Vector2(0, 14 + k * w.size.y / 3.0), Vector2(w.end.x, w.position.y + 30 + k * w.size.y / 3.0), Color("b48a58"), 10.0)


func _draw_stand_in(r: Rect2, name: String, tint: Color) -> void:
	var box := r.grow(-r.size.x * 0.1)
	draw_rect(box, Color(0.85, 0.65, 0.42, tint.a))
	draw_rect(box, Color(0.4, 0.26, 0.14, tint.a), false, 3.0)
	if _font and tint.a > 0.5:
		draw_string(_font, Vector2(box.position.x, box.get_center().y + 8), name.replace("_", " "),
				HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 22, Color(0.3, 0.18, 0.08))
