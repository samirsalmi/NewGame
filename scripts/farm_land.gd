extends Control
## One land of the farm, drawn: its ground with a row of plots on the left and
## the stock crate on the right. Tap an empty plot to plant it, a ripe one to
## harvest it. Growing plants sway and grow, harvests fly into the crate, and
## sales float up from the crate as cash. Drawn stand-ins until the farm's art
## sheets arrive (crops with growth pictures use them already).

signal pressed_plot(plot: int)

const Juice := preload("res://scripts/juice.gd")
const UiKit := preload("res://scripts/ui_kit.gd")

const HEIGHT := 300.0
const CRATE_WIDTH := 190.0

var kind := ""
var _data: Dictionary = {}
var _crop: Texture2D
var _empty: Texture2D            # an empty plot
var _grow: Array = []            # pictures while it grows, first to last
var _ripe: Texture2D             # a ripe plot
var _ripe_item := false          # a ripe plot also shows the crop over its picture (eggs, milk, fish)
var _decor: Texture2D            # a building or a scarecrow by the fence
var _crate_empty: Texture2D
var _crate_full: Texture2D
var _truck: Texture2D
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
	var art: Dictionary = _data.get("art_old", _data.get("art", {}))   # this panel keeps the side-view farm pictures
	_empty = art_texture(str(art.get("empty", "")))
	for path in art.get("grow", []):
		var tex := art_texture(str(path))
		if tex:
			_grow.append(tex)
	_ripe = art_texture(str(art.get("ripe", "")))
	_ripe_item = bool(art.get("ripe_item", false))
	_decor = art_texture(str(art.get("decor", "")))
	_crate_empty = art_texture("farm/crate_empty")
	_crate_full = art_texture("farm/crate_full")
	_truck = art_texture("farm/truck")
	GameState.farm_harvested.connect(_on_harvested)
	GameState.farm_planted.connect(_on_planted)
	GameState.farm_sold.connect(_on_sold)


## A picture under assets/ by its path without ".png", or null.
static var _art_cache := {}   # kept loaded, so a picture drawn every frame isn't reloaded each time


static func art_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _art_cache.has(path):
		var full := "res://assets/%s.png" % path
		_art_cache[path] = load(full) if ResourceLoader.exists(full) else null
	return _art_cache[path]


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
	var plots := GameState.plot_count(kind)
	for i in GameState.farm_max_plots():
		if i < plots:
			_draw_plot(i)
		else:
			_draw_locked(i)
	if _decor:   # by the fence, over the plots' corner
		var side := 120.0
		draw_texture_rect(_decor, Rect2(field.end.x - side * 0.7, -26.0, side, side), false)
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
		"soil":   # a tilled field: grass with darker furrows
			draw_rect(r, Color("8fc95c"))
			var y := r.position.y + 26.0
			while y < r.end.y - 10.0:
				draw_line(Vector2(r.position.x + 10, y), Vector2(r.end.x - 10, y), Color(0.42, 0.6, 0.27, 0.5), 4.0)
				y += 34.0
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
	var centre := r.get_center()
	var pop := 1.0
	if _pops.has(i):
		var t: float = _pops[i] / 0.5
		pop = 0.4 + 0.6 * (1.0 + sin(t * PI) * 0.25) * minf(1.0, t * 2.0)
	# Each picture stands on the bottom of its plot, a little bigger than the plot is tall
	var side := r.size.y * 1.25
	var stand := Vector2(centre.x, r.end.y + 6.0)
	match state:
		"empty":
			if _empty:
				_picture(_empty, stand, side, 0.0, 1.0, Color(1, 1, 1, 0.75 if str(_data.get("ground", "")) == "water" else 1.0))
			else:
				draw_rect(r, Color("6b4528"))
			# a plus and the seed price: tap to plant
			draw_circle(centre + Vector2(0, -4), 22.0, Color(1, 1, 1, 0.55))
			draw_line(centre + Vector2(-12, -4), centre + Vector2(12, -4), Color("4a2c1a"), 5.0)
			draw_line(centre + Vector2(0, -16), centre + Vector2(0, 8), Color("4a2c1a"), 5.0)
			_draw_cash(r.position + Vector2(4, r.size.y - 26), 22.0)
			draw_string(_font, r.position + Vector2(40, r.size.y - 6), str(GameState.seed_price(kind)), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("4a2c1a"))
		"growing":
			var p := GameState.field_progress(kind, i)
			var tex: Texture2D = null
			if not _grow.is_empty():
				tex = _grow[mini(_grow.size() - 1, int(p * _grow.size()))]
			var sway := sin(_time * 2.2 + i) * 0.05
			if tex:
				_picture(tex, stand, side * (0.85 + 0.15 * p), sway, pop)
			# progress bar under the plot
			var bar := Rect2(r.position.x + 12, r.end.y - 6, r.size.x - 24, 9)
			draw_rect(bar, Color(0, 0, 0, 0.4))
			draw_rect(Rect2(bar.position, Vector2(bar.size.x * p, bar.size.y)), Color("f3c13a"))
		"ripe":
			draw_circle(centre, r.size.y * 0.55, Color(1.0, 0.92, 0.5, 0.25 + 0.12 * sin(_time * 3.0)))
			var tex: Texture2D = _ripe if _ripe else _crop
			if tex:
				_picture(tex, stand, side, sin(_time * 3.0 + i) * 0.04, 1.0)
			if _ripe_item and _crop:
				var bob := sin(_time * 4.0 + i) * 6.0
				var s2 := r.size.y * 0.6
				draw_texture_rect(_crop, Rect2(Vector2(r.end.x - s2 * 0.8, r.position.y - s2 * 0.35 + bob), Vector2(s2, s2)), false)


## Draws `tex` standing on `foot` (its bottom middle), `side` px square, swaying
## by `angle` and scaled by `scale_by` from its foot.
func _picture(tex: Texture2D, foot: Vector2, side: float, angle := 0.0, scale_by := 1.0, tint := Color.WHITE) -> void:
	draw_set_transform(foot, angle, Vector2.ONE * scale_by)
	draw_texture_rect(tex, Rect2(Vector2(-side / 2.0, -side), Vector2(side, side)), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_locked(i: int) -> void:
	var r := plot_rect(i)
	if _empty:   # a faint plot not bought yet
		_picture(_empty, Vector2(r.get_center().x, r.end.y + 6.0), r.size.y * 1.25, 0.0, 1.0, Color(0.55, 0.5, 0.45, 0.45))
	else:
		draw_rect(r, Color(0, 0, 0, 0.12))
	# a small padlock
	var c := r.get_center()
	draw_arc(c - Vector2(0, 8), 10.0, PI, TAU, 12, Color(0.3, 0.22, 0.12, 0.6), 4.0)
	draw_rect(Rect2(c + Vector2(-13, -8), Vector2(26, 20)), Color(0.3, 0.22, 0.12, 0.6))


func _draw_crate() -> void:
	var r := crate_rect()
	var stock := GameState.land_stock(kind)
	var cap := maxi(1, GameState.stock_cap(kind))
	var full := float(stock) / float(cap)
	var tex := _crate_full if stock > 0 else _crate_empty
	var box := Rect2(r.position + Vector2(4, 0), Vector2(r.size.x - 8, r.size.x - 8))
	if tex:
		var shake := 0.0
		if not _floats.is_empty():
			shake = sin(float(_floats[-1]["t"]) * 40.0) * 3.0 * maxf(0.0, 1.0 - float(_floats[-1]["t"]) * 3.0)
		draw_texture_rect(tex, Rect2(box.position + Vector2(shake, 0), box.size), false)
	else:
		draw_rect(box.grow(-20), Color("c08a52"))
	# which crop it holds, on a little disc on its corner
	if _crop:
		draw_circle(box.position + Vector2(box.size.x - 22, 26), 26.0, Color("fff8ec"))
		draw_arc(box.position + Vector2(box.size.x - 22, 26), 26.0, 0, TAU, 24, Color("e7a93a"), 3.0)
		draw_texture_rect(_crop, Rect2(box.position + Vector2(box.size.x - 42, 6), Vector2(40, 40)), false)
	# a truck drives by when some of it sells
	if _truck and not _floats.is_empty():
		var t := float(_floats[-1]["t"]) / 1.2
		var tw := 120.0
		var x := lerpf(size.x + 10.0, size.x - CRATE_WIDTH - tw * 0.5, minf(1.0, t * 2.5)) if t < 0.6 else lerpf(size.x - CRATE_WIDTH - tw * 0.5, -tw - 40.0, (t - 0.6) / 0.4 * 0.35)
		draw_texture_rect(_truck, Rect2(Vector2(x, r.end.y - tw * 0.78), Vector2(tw, tw)), false)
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
