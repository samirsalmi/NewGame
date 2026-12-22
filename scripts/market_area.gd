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

const HEIGHT := 300.0
const STALL_SIDE := 104.0

var kind := ""
var fresh: Array = []        # uids that drop onto their spot with a bounce
var spots: Array = []        # one holder Control per spot, left to right
var _area_level := 1
var scene := false           # on the market screen: the street's cobbles show through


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
		holder.position = Vector2(step * i, 96)
		holder.size = Vector2(step, HEIGHT - 100)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(holder)
		spots.append(holder)
		if i < placed.size():
			_add_stall(holder, placed[i])
		elif i >= open:
			var padlock := GlyphScript.new("lock", 40.0, Color(0.45, 0.33, 0.2, 0.8))
			padlock.position = Vector2((holder.size.x - padlock.size.x) / 2.0, 6)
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
	var rest := Vector2((holder.size.x - STALL_SIDE * 1.05) / 2.0, holder.size.y - STALL_SIDE - 46)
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


const TILE_BY_LEVEL := ["market/tiles/dirt", "market/tiles/planks", "market/tiles/cobble", "market/tiles/stone", "market/tiles/stone"]


static var _art_cache := {}   # kept loaded, so a picture drawn every frame isn't reloaded each time


static func _art(path: String) -> Texture2D:
	if path == "":
		return null
	if not _art_cache.has(path):
		var full := "res://assets/%s.png" % path
		_art_cache[path] = load(full) if ResourceLoader.exists(full) else null
	return _art_cache[path]


func _put(path: String, foot: Vector2, side: float, tint := Color.WHITE) -> void:
	var tex := _art(path)
	if tex:
		draw_texture_rect(tex, Rect2(foot - Vector2(side / 2.0, side), Vector2(side, side)), false, tint)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var poor := _area_level <= 2
	# The street behind: a row of shop fronts, dull while the area is poor
	if not scene:
		draw_rect(Rect2(0, 0, w, h), Color("cdb894") if poor else Color("e9dcc0"))
	var front := _art("market/shop_front")
	if front:
		var fw := 150.0
		var x := -20.0
		var tint := Color(0.78, 0.72, 0.66) if poor else Color.WHITE
		while x < w:
			draw_texture_rect(front, Rect2(Vector2(x, -18), Vector2(fw, fw)), false, tint)
			x += fw - 24.0
	# the ground band
	var ground := Rect2(0, 112, w, h - 112)
	var ground_colour: Color = [Color("b58c5c"), Color("c99a62"), Color("bdb5a4"), Color("e2d7c0"), Color("e9dfc9")][_area_level - 1]
	if not scene:
		draw_rect(ground, ground_colour)
	elif poor:   # a poor street is still dirt over the cobbles
		ground_colour.a = 0.9
		draw_rect(ground, ground_colour)
	# Decorations by level
	if _area_level == 1:
		_put("market/crate_broken", Vector2(40, 124), 70)
		_put("market/rubble", Vector2(w - 50, 126), 70)
	if _area_level == 2:
		_put("market/crate_stack", Vector2(36, 126), 72)
		_put("market/barrel", Vector2(w - 40, 124), 60)
	if _area_level >= 3:
		_put("market/handcart", Vector2(54, 128), 84)
		_put("market/basket", Vector2(w - 44, 124), 60)
	if _area_level == 3:
		_put("market/lamp_old", Vector2(w * 0.5, 126), 110)
	if _area_level >= 4:
		var flags := _art("market/bunting")
		if flags:
			var fw := 140.0
			var x := 0.0
			while x < w:
				draw_texture_rect(flags, Rect2(Vector2(x, -20), Vector2(fw, fw * 0.6)), false)
				x += fw - 10.0
		_put("market/planter", Vector2(w * 0.5, 128), 78)
	if _area_level >= 5:
		_put("market/lamp_fancy", Vector2(w * 0.33, 128), 110)
		_put("market/lamp_fancy", Vector2(w * 0.67, 128), 110)
		_put("market/olive_tree", Vector2(w - 120, 128), 86)
	# Spots: each stands on a ground block; open ones show a chalk outline, locked ones are fenced off
	var total := spots.size()
	if total == 0:
		return
	var open := GameState.market_spots(kind)
	var step := w / float(total)
	var tile_path: String = TILE_BY_LEVEL[clampi(_area_level - 1, 0, TILE_BY_LEVEL.size() - 1)]
	for i in total:
		var foot := Vector2(step * (i + 0.5), h - 6)
		var side := minf(step + 6.0, 140.0)
		if i < open:
			var placed := i < GameState.placed_of(kind).size()
			_put(tile_path if placed else "market/spot_empty", foot, side)
		else:
			_put("market/rubble" if poor else "market/fence_locked", foot, side * 0.85, Color(1, 1, 1, 0.9))
