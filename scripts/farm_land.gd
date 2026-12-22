extends Control
## One land of the farm, drawn: its ground with a row of plots on the left and
## the stock crate on the right. Tap an empty plot to plant it, a ripe one to
## harvest it. Growing plants sway and grow, harvests fly into the crate, and
## sales float up from the crate as cash. Drawn stand-ins until the farm's art
## sheets arrive (crops with growth pictures use them already).

signal pressed_plot(plot: int)

const Juice := preload("res://scripts/juice.gd")
const UiKit := preload("res://scripts/ui_kit.gd")

const HEIGHT := 270.0
const CRATE_WIDTH := 190.0

var kind := ""
var _data: Dictionary = {}
var _crop: Texture2D
var _stages: Array = []          # growth pictures (seeds, sprout, growing, ripe), if the crop has them
var _building: Texture2D
var _flyers: Array = []          # {"from": Vector2, "t": seconds}
var _floats: Array = []          # {"text": String, "t": seconds}
var _pops: Dictionary = {}       # plot -> seconds since it was planted
var _time := 0.0
var _press_at := Vector2.ZERO
var _font: Font


func setup(land_kind: String, width: float) -> void:
	kind = land_kind
	_data = GameState.land_data(kind)
	custom_minimum_size = Vector2(width, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_crop = GameData.texture(str(_data.get("crop", "")))
	var stages := str(_data.get("stages", ""))
	if stages != "":
		for name in ["1_seeds", "2_sprout", "3_growing", "4_ripe"]:
			var path := "res://assets/farm/crops/%s/%s.png" % [stages, name]
			if ResourceLoader.exists(path):
				_stages.append(load(path))
		if _stages.size() < 4:
			_stages = []
	var building := str(_data.get("building", ""))
	if building != "" and ResourceLoader.exists("res://assets/farm/buildings/%s.png" % building):
		_building = load("res://assets/farm/buildings/%s.png" % building)
	GameState.farm_harvested.connect(_on_harvested)
	GameState.farm_planted.connect(_on_planted)
	GameState.farm_sold.connect(_on_sold)


func _exit_tree() -> void:
	for pair in [[GameState.farm_harvested, _on_harvested], [GameState.farm_planted, _on_planted], [GameState.farm_sold, _on_sold]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


## Where plot `i` sits: up to 6 plots in two rows of three on the field.
func plot_rect(i: int) -> Rect2:
	var field_w := size.x - CRATE_WIDTH - 20.0
	var cols := 3
	var w := (field_w - 30.0) / cols
	var h := (HEIGHT - 40.0) / 2.0
	return Rect2(16.0 + (i % cols) * w + 6.0, 22.0 + (i / cols) * h + 4.0, w - 12.0, h - 10.0)


func crate_rect() -> Rect2:
	return Rect2(size.x - CRATE_WIDTH, 30.0, CRATE_WIDTH - 12.0, HEIGHT - 50.0)


## The tap on a plot, as a finger would make it (also used by the tests).
func press_plot(i: int) -> void:
	pressed_plot.emit(i)
	match GameState.field_state(kind, i):
		"empty":
			GameState.plant(kind, i)
		"ripe":
			GameState.harvest(kind, i)
		"growing":
			GameState.toast.emit("Ready in %s." % GameState.time_text(GameState.field_left(kind, i)))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_at = event.position
		elif event.position.distance_to(_press_at) < 24.0:
			for i in GameState.plot_count(kind):
				if plot_rect(i).grow(6.0).has_point(event.position):
					press_plot(i)
					return


func _on_harvested(land: String, plot: int, _amount: int) -> void:
	if land == kind:
		for k in 4:
			_flyers.append({"from": plot_rect(plot).get_center() + Vector2(randf_range(-20, 20), randf_range(-14, 14)), "t": -k * 0.07})
		Juice.sparkle_burst(self, plot_rect(plot).get_center(), 6, 60.0, 36.0)


func _on_planted(land: String, plot: int) -> void:
	if land == kind:
		_pops[plot] = 0.0


func _on_sold(land: String, _units: int, earned: int) -> void:
	if land == kind and is_visible_in_tree():
		_floats.append({"text": "+%d" % earned, "t": 0.0})


func _process(delta: float) -> void:
	_time += delta
	for f in _flyers:
		f["t"] += delta
	_flyers = _flyers.filter(func(f): return f["t"] < 0.6)
	for f in _floats:
		f["t"] += delta
	_floats = _floats.filter(func(f): return f["t"] < 1.2)
	for p in _pops.keys():
		_pops[p] += delta
		if _pops[p] > 0.5:
			_pops.erase(p)
	queue_redraw()


func _draw() -> void:
	if _font == null:
		_font = get_theme_default_font()
	var field := Rect2(0, 0, size.x - CRATE_WIDTH - 8.0, HEIGHT)
	_draw_ground(field)
	if _building:
		var side := 130.0
		draw_texture_rect(_building, Rect2(field.end.x - side * 0.62, -18.0, side, side), false, Color(1, 1, 1, 0.9))
	var plots := GameState.plot_count(kind)
	for i in GameState.farm_max_plots():
		if i < plots:
			_draw_plot(i)
		else:
			_draw_locked(i)
	_draw_crate()
	for f in _flyers:
		var t := clampf(float(f["t"]) / 0.6, 0.0, 1.0)
		if f["t"] < 0.0:
			continue
		var target := crate_rect().get_center() + Vector2(0, -20)
		var p: Vector2 = f["from"].lerp(target, t) - Vector2(0, sin(t * PI) * 60.0)
		var side := 54.0 * (1.0 - t * 0.4)
		if _crop:
			draw_texture_rect(_crop, Rect2(p - Vector2(side, side) / 2.0, Vector2(side, side)), false)
	for f in _floats:
		var t := float(f["t"]) / 1.2
		var at := crate_rect().position + Vector2(40, -6 - t * 50.0)
		_draw_cash(at + Vector2(-34, -26), 26.0, Color(1, 1, 1, 1.0 - t))
		draw_string(_font, at, f["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.15, 0.5, 0.2, 1.0 - t))


func _draw_ground(r: Rect2) -> void:
	match str(_data.get("ground", "grass")):
		"soil":
			draw_rect(r, Color("8fbf5a"))
			draw_rect(r.grow(-8), Color("7a5232"))
			var y := r.position.y + 20.0
			while y < r.end.y - 10.0:
				draw_line(Vector2(r.position.x + 14, y), Vector2(r.end.x - 14, y), Color("5e3d22"), 3.0)
				y += 28.0
		"water":
			draw_rect(r, Color("8fbf5a"))
			draw_rect(r.grow(-10), Color("5aa9d6"))
			for k in 6:
				var x := r.position.x + 40.0 + k * (r.size.x - 80.0) / 5.0
				var y := r.position.y + 40.0 + float((k * 53) % 170) + sin(_time * 1.5 + k) * 4.0
				draw_arc(Vector2(x, y), 14.0, PI * 1.1, PI * 1.9, 10, Color(1, 1, 1, 0.55), 3.0)
		_:
			draw_rect(r, Color("8fc95c"))
			for k in 18:
				var x := r.position.x + float((k * 97) % int(maxf(r.size.x, 1.0)))
				var y := r.position.y + float((k * 61) % int(maxf(r.size.y, 1.0)))
				draw_line(Vector2(x, y), Vector2(x + 4, y - 10), Color("6aa843"), 3.0)
				draw_line(Vector2(x + 6, y), Vector2(x + 8, y - 8), Color("6aa843"), 3.0)
	# a little fence along the top
	draw_line(Vector2(r.position.x, 10), Vector2(r.end.x, 10), Color("a77b4f"), 4.0)
	var x := r.position.x + 6.0
	while x < r.end.x:
		draw_rect(Rect2(x, 2, 6, 18), Color("b88a5a"))
		x += 40.0


func _draw_plot(i: int) -> void:
	var r := plot_rect(i)
	var state := GameState.field_state(kind, i)
	var bed := Color("6b4528") if str(_data.get("ground", "")) != "water" else Color("3f86b5")
	draw_rect(r, bed)
	draw_rect(r, Color(0, 0, 0, 0.25), false, 3.0)
	var centre := r.get_center()
	var pop := 1.0
	if _pops.has(i):
		var t: float = _pops[i] / 0.5
		pop = 0.4 + 0.6 * (1.0 + sin(t * PI) * 0.25) * minf(1.0, t * 2.0)
	match state:
		"empty":
			# a seed and a plus: tap to plant
			draw_circle(centre, 22.0, Color(1, 1, 1, 0.18))
			draw_line(centre - Vector2(12, 0), centre + Vector2(12, 0), Color(1, 1, 1, 0.75), 5.0)
			draw_line(centre - Vector2(0, 12), centre + Vector2(0, 12), Color(1, 1, 1, 0.75), 5.0)
			_draw_cash(r.position + Vector2(6, r.size.y - 30), 22.0, Color(1, 1, 1, 0.85))
			draw_string(_font, r.position + Vector2(34, r.size.y - 10), str(GameState.seed_price(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1, 1, 1, 0.9))
		"growing":
			var p := GameState.field_progress(kind, i)
			var sway := sin(_time * 2.2 + i) * 0.08
			draw_set_transform(centre + Vector2(0, r.size.y * 0.3), sway, Vector2.ONE * pop)
			if not _stages.is_empty():
				var tex: Texture2D = _stages[mini(2, int(p * 3.0))]
				var side := r.size.y * (0.55 + 0.3 * p)
				draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side), Vector2(side, side)), false)
			else:
				var h := 18.0 + 40.0 * p
				draw_line(Vector2.ZERO, Vector2(0, -h), Color("3f8a2f"), 5.0)
				draw_circle(Vector2(-9, -h * 0.7), 7.0 + 5.0 * p, Color("5cb33f"))
				draw_circle(Vector2(9, -h * 0.85), 7.0 + 5.0 * p, Color("5cb33f"))
				if p > 0.5 and _crop:
					var side := 40.0 * (p - 0.3)
					draw_texture_rect(_crop, Rect2(Vector2(-side / 2.0, -h - side * 0.6), Vector2(side, side)), false, Color(1, 1, 1, 0.8))
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			# progress bar along the bottom of the bed
			var bar := Rect2(r.position.x + 8, r.end.y - 12, r.size.x - 16, 7)
			draw_rect(bar, Color(0, 0, 0, 0.35))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * p, bar.size.y)), Color("f3c13a"))
		"ripe":
			var bob := sin(_time * 4.0 + i) * 4.0
			draw_circle(centre, r.size.y * 0.45, Color(1.0, 0.92, 0.5, 0.25 + 0.12 * sin(_time * 3.0)))
			var tex: Texture2D = _stages[3] if not _stages.is_empty() else _crop
			var side := r.size.y * 0.8
			if tex:
				draw_set_transform(centre + Vector2(0, bob), sin(_time * 3.0 + i) * 0.06, Vector2.ONE)
				draw_texture_rect(tex, Rect2(-Vector2(side, side) / 2.0, Vector2(side, side)), false)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_locked(i: int) -> void:
	var r := plot_rect(i)
	draw_rect(r, Color(0, 0, 0, 0.12))
	draw_rect(r, Color(0.25, 0.18, 0.1, 0.35), false, 2.0)
	# a small padlock
	var c := r.get_center()
	draw_arc(c - Vector2(0, 8), 10.0, PI, TAU, 12, Color(0.3, 0.22, 0.12, 0.6), 4.0)
	draw_rect(Rect2(c + Vector2(-13, -8), Vector2(26, 20)), Color(0.3, 0.22, 0.12, 0.6))


func _draw_crate() -> void:
	var r := crate_rect()
	var stock := GameState.land_stock(kind)
	var cap := maxi(1, GameState.stock_cap(kind))
	var full := float(stock) / float(cap)
	# wooden crate
	var box := Rect2(r.position + Vector2(10, 40), Vector2(r.size.x - 20, r.size.y - 90))
	draw_rect(box, Color("c08a52"))
	for k in 3:
		var y := box.position.y + box.size.y * (k + 0.5) / 3.0
		draw_line(Vector2(box.position.x, y), Vector2(box.end.x, y), Color("8e5f33"), 3.0)
	draw_rect(box, Color("6e4523"), false, 4.0)
	# produce heaped on top, more when fuller
	if _crop and stock > 0:
		var heap := clampi(int(ceil(full * 5.0)), 1, 5)
		for k in heap:
			var side := 46.0
			var x := box.position.x + 6.0 + k * (box.size.x - side - 12.0) / 4.0
			draw_texture_rect(_crop, Rect2(Vector2(x, box.position.y - side * 0.7 - (k % 2) * 8.0), Vector2(side, side)), false)
	# fill bar and count
	var bar := Rect2(r.position.x + 8, r.end.y - 38, r.size.x - 16, 16)
	draw_rect(bar, Color(0, 0, 0, 0.3))
	var fill := Color("4fae6a") if full >= 0.5 else (Color("f3b63f") if full > 0.0 else Color("c9584a"))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * full, bar.size.y)), fill)
	draw_string(_font, Vector2(r.position.x + 8, r.end.y - 2), "%d/%d" % [stock, cap], HORIZONTAL_ALIGNMENT_CENTER, r.size.x - 16, 28, Color("4a2c1a"))


## A small green banknote: the farm's cash.
func _draw_cash(at: Vector2, side: float, tint := Color.WHITE) -> void:
	draw_cash(self, at, side, tint)


static func draw_cash(canvas: CanvasItem, at: Vector2, side: float, tint := Color.WHITE) -> void:
	var r := Rect2(at, Vector2(side * 1.5, side))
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
