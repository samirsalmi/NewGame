extends Control
## One stall kind's area in the local market: a strip of ground with a row of
## spots. Placed stalls stand on their spots, open spots show a dashed outline,
## and spots the area hasn't reached yet show a padlock. The ground gets nicer
## with every upgrade (dirt, planks, stone, then bunting and lamps). These are
## drawn stand-ins until the market's art sheets arrive.

signal stall_pressed(uid: int)

const PictoScript := preload("res://scripts/picto.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const Juice := preload("res://scripts/juice.gd")

const HEIGHT := 250.0
const STALL_SIDE := 104.0

var kind := ""
var fresh: Array = []        # uids that drop onto their spot with a bounce
var spots: Array = []        # one holder Control per spot, left to right
var _area_level := 1


func setup(stall_kind: String, width: float, dropping: Array = []) -> void:
	kind = stall_kind
	fresh = dropping
	custom_minimum_size = Vector2(width, HEIGHT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	rebuild()


func rebuild() -> void:
	for child in get_children():
		child.queue_free()
	spots = []
	_area_level = GameState.market_level(kind)
	var total := int(GameState.rule("market_base_spots", 2)) + GameState.market_max_level() - 1
	var open := GameState.market_spots(kind)
	var placed := GameState.placed_of(kind)
	placed.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
	var width := custom_minimum_size.x
	var step := width / float(total)
	for i in total:
		var holder := Control.new()
		holder.position = Vector2(step * i, 70)
		holder.size = Vector2(step, HEIGHT - 80)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(holder)
		spots.append(holder)
		if i < placed.size():
			_add_stall(holder, placed[i])
		elif i >= open:
			var padlock := GlyphScript.new("lock", 46.0, Color(0.45, 0.33, 0.2, 0.55))
			padlock.position = (holder.size - padlock.size) / 2.0 + Vector2(0, 10)
			padlock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			holder.add_child(padlock)
	queue_redraw()


func _add_stall(holder: Control, s: Dictionary) -> void:
	var uid := int(s["uid"])
	var button := Button.new()
	button.flat = true
	button.focus_mode = Control.FOCUS_NONE
	button.size = holder.size
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, empty)
	button.name = "Stall%d" % uid
	button.pressed.connect(func(): stall_pressed.emit(uid))
	holder.add_child(button)
	var pic := PictoScript.make("stalllevel:%s:%d" % [kind, int(s["level"])], STALL_SIDE)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in pic.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(pic)
	var rest := Vector2((holder.size.x - STALL_SIDE * 1.05) / 2.0, holder.size.y - STALL_SIDE - 22)
	pic.position = rest
	if fresh.has(uid):
		fresh.erase(uid)
		pic.position = rest - Vector2(0, 220)
		pic.modulate.a = 0.0
		var tween := create_tween()
		tween.tween_interval(0.15)
		tween.tween_property(pic, "modulate:a", 1.0, 0.12)
		tween.parallel().tween_property(pic, "position", rest, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func():
			if is_inside_tree():
				Juice.sparkle_burst(self, holder.position + rest + Vector2(STALL_SIDE * 0.5, STALL_SIDE), 6, 70.0, 40.0))


## A short glow over the area after an upgrade.
func celebrate() -> void:
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.95, 0.6, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tween := create_tween()
	tween.tween_property(flash, "color:a", 0.55, 0.15)
	tween.tween_property(flash, "color:a", 0.0, 0.5)
	tween.tween_callback(flash.queue_free)
	Juice.sparkle_burst(self, size / 2.0, 12, 260.0, 56.0)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var ground := Rect2(0, 60, w, h - 60)
	# Back wall / sky strip above the ground
	draw_rect(Rect2(0, 0, w, 64), Color("f3e2c2") if _area_level >= 3 else Color("e6d3b0"))
	match _area_level:
		1:   # bare dirt with cracks
			draw_rect(ground, Color("b58c5c"))
			for i in 9:
				var x := w * (0.06 + i * 0.11)
				var y := 90.0 + float((i * 37) % 120)
				draw_polyline(PackedVector2Array([Vector2(x, y), Vector2(x + 14, y + 10), Vector2(x + 6, y + 22), Vector2(x + 20, y + 30)]),
						Color("8a6640"), 3.0)
			# a couple of stones
			draw_circle(Vector2(w * 0.32, h - 24), 9, Color("8e7a62"))
			draw_circle(Vector2(w * 0.78, h - 30), 7, Color("8e7a62"))
		2:   # wooden planks
			draw_rect(ground, Color("c99a62"))
			var y := ground.position.y
			while y < h:
				draw_line(Vector2(0, y), Vector2(w, y), Color("9c6f3e"), 3.0)
				y += 30.0
		_:   # stone, then cream stone
			draw_rect(ground, Color("d8ccb4") if _area_level == 3 else Color("e9dfc9"))
			var row := 0
			var y := ground.position.y + 6
			while y < h - 10:
				var x := -20.0 if row % 2 == 0 else 20.0
				while x < w:
					draw_rect(Rect2(x + 4, y, 76, 26), Color("c4b79c") if _area_level == 3 else Color("d9ccb0"), false, 2.0)
					x += 80.0
				y += 30.0
				row += 1
	if _area_level >= 4:   # bunting along the top
		var colours := [Color("e2574c"), Color("f3b63f"), Color("4fae6a"), Color("4a90d9")]
		draw_line(Vector2(0, 10), Vector2(w, 10), Color("7a5634"), 2.0)
		var n := int(w / 40.0)
		for i in n:
			var x := i * 40.0 + 4
			draw_colored_polygon(PackedVector2Array([Vector2(x, 11), Vector2(x + 30, 11), Vector2(x + 15, 40)]), colours[i % colours.size()])
	if _area_level >= 5:   # lamps on both ends and flower pots
		for x in [18.0, w - 18.0]:
			draw_line(Vector2(x, 44), Vector2(x, h - 8), Color("3f3a36"), 6.0)
			draw_circle(Vector2(x, 44), 14, Color("ffe38a"))
			draw_circle(Vector2(x, 44), 22, Color(1.0, 0.9, 0.5, 0.25))
	# Spot outlines
	var total := spots.size()
	if total == 0:
		return
	var open := GameState.market_spots(kind)
	var step := w / float(total)
	for i in total:
		if i >= open:
			continue
		var r := Rect2(step * i + 8, h - 70, step - 16, 50)
		var colour := Color(0.3, 0.2, 0.1, 0.35)
		# dashed outline of the spot's footprint
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for k in 4:
			var a: Vector2 = corners[k]
			var b: Vector2 = corners[(k + 1) % 4]
			var length := a.distance_to(b)
			var d := 0.0
			while d < length:
				draw_line(a.lerp(b, d / length), a.lerp(b, minf(d + 10.0, length) / length), colour, 3.0)
				d += 18.0
