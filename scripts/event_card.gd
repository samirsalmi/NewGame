extends Control
## A special event at the start of the orders row, left of the first customer:
## the farm, the market or the restaurant renovations. Each has its own little
## scene (a sky, a ground, a big picture), a ribbon with its name, a line on
## what waits there, a red badge when something is ready, twinkles and a shine
## that sweeps across now and then. Locked events show grey with their level.

signal opened(kind: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")

const WIDTH := 390.0
const TOP := 40.0           # the picture rises a little above the frame
const RADIUS := 30.0
const TAP_DISTANCE := 24.0

## Each event's look: its ribbon colour and its scene picture (assets/events/,
## made from the 3D-style pictures in assets/source_sheets/events/). The sky
## and ground colours are only for a missing picture.
const LOOKS := {
	"farm": {"title": "Farm", "sky": ["7cc8f2", "d6f1ff"], "ground": ["7cc04a", "4f9a2c"],
			"ribbon": "3f8f2a", "picture": "res://assets/events/farm.jpg"},
	"market": {"title": "Market", "sky": ["ffb36b", "ffe2a8"], "ground": ["d9b27c", "b88954"],
			"ribbon": "c8372d", "picture": "res://assets/events/market.jpg"},
	"renovation": {"title": "Renovation", "sky": ["5b4a9e", "f39a6b"], "ground": ["c9a27a", "9a7552"],
			"ribbon": "2f6fb0", "picture": "res://assets/events/renovation.jpg"},
}

var kind := "farm"
var _locked := false
var _line: Label
const PLAQUE: Texture2D = preload("res://assets/ui/workshop/workshop_plaque.png")
var _ribbon_label: Label
var _picture: Texture2D
var _pill: PanelContainer
var _badge: Control
var _lock_row: HBoxContainer
var _lock_label: Label
var _progress := -1.0       # 0..1 for a progress bar under the line, or -1 for none
var _time := 0.0
var _press_position := Vector2.ZERO


func _init(event_kind := "farm") -> void:
	kind = event_kind
	name = "Event_" + kind
	custom_minimum_size = Vector2(WIDTH, 350)
	mouse_filter = Control.MOUSE_FILTER_PASS   # lets the row scroll when dragged


func _ready() -> void:
	var look: Dictionary = LOOKS[kind]
	if ResourceLoader.exists(str(look["picture"])):
		_picture = load(str(look["picture"]))

	_ribbon_label = UiKit.label(str(look["title"]), 40, UiKit.PLUM, true)
	_ribbon_label.add_theme_color_override("font_outline_color", Color(str(look["ribbon"])).darkened(0.45))
	if PLAQUE:
		_ribbon_label.uppercase = true
		_ribbon_label.add_theme_font_size_override("font_size", 36)
		_ribbon_label.add_theme_color_override("font_color", Color("fff3dc"))
		_ribbon_label.add_theme_color_override("font_outline_color", Color("5a3214"))
	_ribbon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_ribbon_label)

	_pill = PanelContainer.new()
	var pill_style := UiKit.box(Color(1, 1, 1, 0.92), 22, 0, 3, Color(str(look["ribbon"])).darkened(0.2))
	_pill.add_theme_stylebox_override("panel", UiKit.margins(pill_style, 16, 4))
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pill)
	_line = UiKit.label("", 28, UiKit.PLUM)
	_line.add_theme_font_override("font", UiKit.FONT_BOLD)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.name = "Line"
	_pill.add_child(_line)

	_lock_row = HBoxContainer.new()
	_lock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_lock_row.add_theme_constant_override("separation", 8)
	_lock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lock := _texture_rect("res://assets/ui/icon_lock.png", Vector2(64, 64))
	_lock_row.add_child(lock)
	_lock_label = UiKit.label("", 34, UiKit.PLUM, true)
	_lock_row.add_child(_lock_label)
	add_child(_lock_row)

	_badge = Juice.Badge.new(56.0)
	add_child(_badge)
	resized.connect(_place)
	_place()
	refresh()


func _texture_rect(path: String, side: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.texture = load(path)
	r.custom_minimum_size = side
	r.size = side
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _place() -> void:
	var w := size.x
	var h := size.y
	_ribbon_label.size = Vector2(w - 60, 52)
	_ribbon_label.position = Vector2(30, TOP + 6)
	_pill.reset_size()
	_pill.position = Vector2((w - _pill.size.x) / 2.0, h - 62)
	_lock_row.reset_size()
	_lock_row.position = Vector2((w - _lock_row.size.x) / 2.0, h - 66)
	_badge.place(Vector2(w - 50, TOP - 18))


## Reads the game and shows what waits at this event.
func refresh() -> void:
	if _line == null:
		return
	var line := ""
	var badge := ""
	var lock_level := 0
	_progress = -1.0
	match kind:
		"farm":
			if not GameState.farm_open():
				lock_level = int(GameState.rule("farm_unlock_level", 3))
			else:
				var ripe := GameState.ripe_count()
				if ripe > 0:
					line = "%d ready to harvest" % ripe
					badge = str(ripe)
				else:
					line = "Plant and harvest"
		"market":
			var cheapest := -1
			var can := 0
			for k in GameData.shop_order:
				if not GameState.market_area_open(k):
					continue
				var price := GameState.market_upgrade_price(k)
				if price < 0:
					continue
				if cheapest < 0 or price < cheapest:
					cheapest = price
				if GameState.coins >= price:
					can += 1
			if can > 0:
				line = "+1 spot ready"
				badge = str(can)
			elif cheapest > 0:
				line = "Next spot %d" % cheapest
			else:
				line = "Every spot built"
		"renovation":
			var current := ""
			var next_level := 0
			for id in GameState.restaurant_ids():
				if GameState.restaurant_finished(id):
					continue
				if GameState.restaurant_open(id):
					current = id
				elif not GameState.restaurant_steps(id).is_empty():
					next_level = int(GameState.restaurant_data(id).get("unlock_level", 1))
				break
			if current != "":
				var steps := GameState.restaurant_steps(current)
				var done := GameState.steps_done(current)
				var step := GameState.next_renovation(current)
				_progress = float(done) / float(maxi(1, steps.size()))
				line = "%s  %d/%d" % [str(GameState.restaurant_data(current).get("short_name", GameState.restaurant_data(current).get("name", ""))), done, steps.size()]
				if GameState.renovation_money() >= int(step.get("coins", 0)):
					badge = "!"
			elif next_level > GameState.level:
				lock_level = next_level
			elif not GameState.renovation_unlocked and not GameState.restaurant_steps(GameState.restaurant_ids()[0]).is_empty():
				# Past its level: renovation opens once the player saves the coins
				line = "Save %d coins" % GameState.renovation_unlock_coins()
			else:
				line = "Coming soon"
	_locked = lock_level > 0
	_line.text = line
	_pill.visible = not _locked and line != ""
	_lock_row.visible = _locked
	_lock_label.text = "Level %d" % lock_level
	_badge.set_text("" if _locked else badge)
	_place()
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	if is_visible_in_tree():
		queue_redraw()


# --- Drawing -------------------------------------------------------------------

func _frame_rect() -> Rect2:
	return Rect2(Vector2(4, TOP), Vector2(size.x - 8, size.y - TOP - 4))


## The rounded frame as a closed list of points, clockwise from the top left.
static func rounded(r: Rect2, radius: float, steps := 8) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [
		[r.position + Vector2(radius, radius), PI],
		[Vector2(r.end.x - radius, r.position.y + radius), PI * 1.5],
		[r.end - Vector2(radius, radius), 0.0],
		[Vector2(r.position.x + radius, r.end.y - radius), PI * 0.5]]
	for c in corners:
		for i in steps + 1:
			var a: float = c[1] + PI * 0.5 * float(i) / float(steps)
			pts.append(c[0] + Vector2(cos(a), sin(a)) * radius)
	return pts


func _shade(points: PackedVector2Array, top: Color, bottom: Color, from_y: float, to_y: float) -> PackedColorArray:
	var colours := PackedColorArray()
	for p in points:
		colours.append(top.lerp(bottom, clampf((p.y - from_y) / maxf(1.0, to_y - from_y), 0.0, 1.0)))
	return colours


func _grey(c: Color) -> Color:
	if not _locked:
		return c
	var v := c.get_luminance()
	return Color(v, v, v * 1.04).lerp(c, 0.15)


func _draw() -> void:
	var look: Dictionary = LOOKS[kind]
	var r := _frame_rect()
	var shape := rounded(r, RADIUS)
	# A soft shadow under the frame
	var shadow := PackedVector2Array()
	for p in shape:
		shadow.append(p + Vector2(0, 7))
	draw_colored_polygon(shadow, Color(0.18, 0.1, 0.05, 0.35))
	if _picture:
		_draw_picture(r, shape)
	else:
		_draw_plain_scene(r, shape, look)
	# A shine that sweeps across every few seconds
	var t := fmod(_time, 4.5) / 1.1
	if t < 1.0 and not _locked:
		var x := lerpf(r.position.x - 160, r.end.x + 60, t)
		var band := PackedVector2Array([Vector2(x, r.end.y), Vector2(x + 60, r.end.y),
				Vector2(x + 160, r.position.y), Vector2(x + 100, r.position.y)])
		for piece in Geometry2D.intersect_polygons(band, shape):
			draw_colored_polygon(piece, Color(1, 1, 1, 0.22))
	# The frame: a dark edge, then gold, then a light inner line
	var closed := shape.duplicate()
	closed.append(shape[0])
	draw_polyline(closed, Color("6e3d17"), 14.0, true)
	draw_polyline(closed, _grey(Color("c8925a")), 9.0, true)   # honey wood (Mr.Salmi's restyle)
	draw_polyline(closed, _grey(Color("f2c25a")), 2.5, true)
	var inner := rounded(r.grow(-6), RADIUS - 6)
	inner.append(inner[0])
	draw_polyline(inner, Color(1, 1, 1, 0.55), 2.5, true)
	_draw_ribbon(r, look)
	if _progress >= 0.0 and not _locked:
		var bar := Rect2(Vector2(r.position.x + 40, r.end.y - 18), Vector2(r.size.x - 80, 12))
		draw_style_box(UiKit.box(Color(0, 0, 0, 0.3), 6), bar)
		var fill := bar
		fill.size.x = maxf(12.0, bar.size.x * _progress)
		draw_style_box(UiKit.box(Color("ffd34d"), 6), fill)
	_draw_twinkles(r)


## The scene picture filling the rounded frame (cover fit, a little more of
## the bottom kept), greyed for a locked event, with a soft darkening at the
## bottom so the white line stands out.
func _draw_picture(r: Rect2, shape: PackedVector2Array) -> void:
	var tex := Vector2(_picture.get_size())
	var scale_by := maxf(r.size.x / tex.x, r.size.y / tex.y)
	var shown := r.size / scale_by                     # the part of the picture that fits
	var from := Vector2((tex.x - shown.x) / 2.0, (tex.y - shown.y) * 0.6)
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var tint := Color(0.5, 0.5, 0.56) if _locked else Color.WHITE
	for p in shape:
		uvs.append((from + (p - r.position) / scale_by) / tex)
		colours.append(tint)
	draw_polygon(shape, colours, uvs, _picture)
	if _locked:
		draw_colored_polygon(shape, Color(0.55, 0.57, 0.62, 0.45))
	# darker at the very bottom, under the line
	var low := PackedVector2Array()
	for p in shape:
		low.append(p)
	var fade := r.end.y - 90.0
	var c := PackedColorArray()
	for p in low:
		c.append(Color(0.1, 0.05, 0.02, clampf((p.y - fade) / 90.0, 0.0, 1.0) * 0.45))
	draw_polygon(low, c)


func _draw_plain_scene(r: Rect2, shape: PackedVector2Array, look: Dictionary) -> void:
	var sky_top := _grey(Color(str(look["sky"][0])))
	var sky_bottom := _grey(Color(str(look["sky"][1])))
	draw_polygon(shape, _shade(shape, sky_top, sky_bottom, r.position.y, r.end.y - 90))
	var g := PackedVector2Array()
	for p in shape:
		g.append(Vector2(p.x, maxf(p.y, r.end.y - 100.0)))
	draw_polygon(g, _shade(g, _grey(Color(str(look["ground"][0]))), _grey(Color(str(look["ground"][1]))), r.end.y - 100.0, r.end.y))


func _draw_ribbon(r: Rect2, look: Dictionary) -> void:
	if PLAQUE:
		# The title on the carved plaque, like every window
		var w := r.size.x - 20.0
		var h := w * float(PLAQUE.get_height()) / float(PLAQUE.get_width())
		draw_texture_rect(PLAQUE, Rect2(Vector2(r.position.x + 10.0, r.position.y - 6.0), Vector2(w, h)), false,
				Color.WHITE if not _locked else Color(0.75, 0.75, 0.78))
		return
	var c := _grey(Color(str(look["ribbon"])))
	var y := r.position.y + 8
	var left := r.position.x + 26
	var right := r.end.x - 26
	var h := 52.0
	# Tails behind the band
	for side in [-1, 1]:
		var x: float = left if side < 0 else right
		var tail := PackedVector2Array([Vector2(x, y + 12), Vector2(x - 22 * side, y + 12),
				Vector2(x - 12 * side, y + h / 2 + 12), Vector2(x - 22 * side, y + h + 12), Vector2(x, y + h + 12)])
		draw_colored_polygon(tail, c.darkened(0.35))
	var band := PackedVector2Array([Vector2(left, y), Vector2(right, y), Vector2(right - 6, y + h), Vector2(left + 6, y + h)])
	draw_colored_polygon(band, c)
	draw_colored_polygon(PackedVector2Array([Vector2(left, y), Vector2(right, y), Vector2(right - 2, y + 14), Vector2(left + 2, y + 14)]),
			Color(1, 1, 1, 0.22))
	var edge := band.duplicate()
	edge.append(band[0])
	draw_polyline(edge, c.darkened(0.5), 3.0, true)


func _star(at: Vector2, radius: float, colour: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := PI / 4.0 * i - PI / 2.0
		var d := radius if i % 2 == 0 else radius * 0.32
		pts.append(at + Vector2(cos(a), sin(a)) * d)
	draw_colored_polygon(pts, colour)


func _draw_twinkles(r: Rect2) -> void:
	if _locked or _picture:   # the pictures carry their own sparkle
		return
	var spots := [Vector2(0.16, 0.34), Vector2(0.84, 0.3), Vector2(0.9, 0.62), Vector2(0.1, 0.6)]
	for i in spots.size():
		var a := 0.5 + 0.5 * sin(_time * 2.4 + i * 1.7)
		var p: Vector2 = r.position + r.size * spots[i]
		_star(p, 9.0 + 6.0 * a, Color(1, 0.97, 0.75, 0.35 + 0.6 * a))


# --- Taps ------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press_position = event.position
		elif event.position.distance_to(_press_position) < TAP_DISTANCE:
			press()


## A tap: a little squash, then the event opens (a locked one only bounces).
func press() -> void:
	pivot_offset = size / 2.0
	scale = Vector2(0.92, 0.92)
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	opened.emit(kind)
