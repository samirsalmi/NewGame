extends RefCounted
## Picture hints: short "sentences" made of pictures and symbols, so the game
## explains itself without reading. A hint is a list of tokens, laid out left
## to right:
##   an item or dish id         its picture ("carrot", "carrot_and_apple_salad")
##   "+", "=", ">"              plus, equals, arrow
##   "up", "down", "back"       arrows: swipe up, drop here, put back
##   "no", "check", "lock"      red X, green tick, padlock
##   "tap", "clock", "grid"     finger tap, clock, a full board
##   "star", "play"
##   "coin:N", "energy:N", "bolt:N"  the icon with a number ("coin:39", "energy:+20")
##   "level:N"                  the blue level shield with N on it
##   "station:<kind>"           a machine's picture ("station:cutting_board")
##   "machine:<kind>:<level>"   a machine with its level on a small shield
##   "stall:<kind>"             a stall's picture (the first item it sells on a badge)
##   "stalllevel:<kind>:<level>" a stall with its level on a small shield
##   a part id ("planks")        a workshop part's picture
##   "have:<id>", "need:<id>"   an ingredient you have (tick) or still need (faded)
##   "dim:<id>"                 a faded picture
##   "shadow:<token>"           a dark shape of any picture: found next, not had yet
##   "unknown"                  a locked tile with a padlock: not reached yet
##   "guest", "bin", "tile", "book", "menu", "market", "workshop"   other game pictures
##   "t:<text>"                 a few characters of text (numbers, "4h", "x2")
## Use it with preload("res://scripts/picto.gd").

const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const GlyphScript := preload("res://scripts/glyph.gd")

const INK := Color("4a2c1a")
const SYMBOLS := {"+": "plus", "=": "equals", ">": "arrow", "up": "up", "down": "down", "back": "back",
		"no": "no", "check": "check", "lock": "lock", "tap": "tap", "clock": "clock", "grid": "grid",
		"star": "star", "play": "play", "coin": "coin", "energy": "energy", "bolt": "bolt",
		"timer": "timer", "restock": "restock", "small_restock": "small_restock"}
const PICTURES := {"bin": "compost_full", "book": "recipe_book", "menu": "button_menu", "market": "button_market", "workshop": "button_workshop",
		"tile": "tile_stone", "station_art:cutting_board": "station_board"}
const STALL_ART := "shop_stall"


## A row of pictures for `tokens`, each picture `side` pixels tall.
## `colour` is for symbols and numbers; `outlined` gives white numbers with a
## dark edge, for hints on colour.
static func row(tokens: Array, side := 72.0, colour := INK, outlined := false) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", int(side * 0.1))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for token in tokens:
		var piece := make(str(token), side, colour, outlined)
		if piece:
			piece.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			box.add_child(piece)
	return box


## Rows stacked under each other: `lines` is a list of token lists.
static func rows(lines: Array, side := 72.0, colour := INK, gap := 14) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for line in lines:
		column.add_child(row(line, side, colour))
	return column


## One picture for one token.
static func make(token: String, side := 72.0, colour := INK, outlined := false) -> Control:
	if SYMBOLS.has(token):
		var small := token in ["+", "=", ">", "up", "down", "back"]
		return GlyphScript.new(SYMBOLS[token], side * (0.55 if small else 0.8), colour)
	var kind := token.get_slice(":", 0)
	var rest := token.substr(kind.length() + 1) if token.contains(":") else ""
	match kind:
		"shadow":
			var shape := make(rest, side, colour, outlined)
			shape.material = null
			shape.modulate = Color(0.16, 0.1, 0.07, 0.55)
			for child in shape.get_children():
				if child is CanvasItem:
					child.visible = false
			return shape
		"unknown":
			return unknown(side)
		"coin", "energy", "bolt":
			return _with_number(GlyphScript.new(kind, side * 0.7), rest, side, colour, outlined)
		"timer", "restock", "small_restock":
			return _with_number(GlyphScript.new(kind, side * 0.8), rest, side, colour, outlined)
		"t":
			return _number(rest, side, colour, outlined)
		"level":
			return level_shield(rest, side)
		"station":
			var art := "station_art:" + rest
			return _art(Juice.texture(PICTURES[art]) if PICTURES.has(art) else GameData.texture(rest), side * 1.15, side)
		"stall":
			return stall(rest, side)
		"machine":
			var m_kind := rest.get_slice(":", 0)
			return with_level(make("station:" + m_kind, side, colour), rest.get_slice(":", 1), side)
		"stalllevel":
			return with_level(stall(rest.get_slice(":", 0), side), rest.get_slice(":", 1), side)
		"have", "need", "dim":
			var pic := _art(GameData.texture(rest), side, side)
			if kind != "have":
				pic.modulate = Color(1, 1, 1, 0.42)
			if kind == "have":
				var tick := GlyphScript.new("check", side * 0.42)
				tick.position = Vector2(side * 0.62, side * 0.6)
				pic.add_child(tick)
			return pic
		"guest":
			return _art(load("res://assets/customers/guest_1.png"), side, side)
	if token == "unknown":
		return unknown(side)
	if PICTURES.has(token):
		var tex: Texture2D = Juice.texture(PICTURES[token])
		var wide := 1.0 if tex == null else clampf(tex.get_width() / float(tex.get_height()), 0.6, 1.6)
		return _art(tex, side * wide, side)
	if GameData.parts.has(token):
		return _art(GameData.texture(token), side, side)
	if GameData.is_item(token) or GameData.is_recipe(token):
		var pic := _art(GameData.texture(token), side, side)
		pic.material = Juice.shine_material()
		return pic
	return _number(token, side, colour, outlined)


## A tile with a padlock on it: something the player hasn't reached yet.
static func unknown(side := 72.0) -> Control:
	var tile := Panel.new()
	tile.custom_minimum_size = Vector2(side, side)
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_theme_stylebox_override("panel", UiKit.box(Color("d9c29a"), int(side * 0.2), 0, 2, Color("b8955e")))
	var padlock := GlyphScript.new("lock", side * 0.5, Color("8a6a45"))
	padlock.position = Vector2(side * 0.25, side * 0.22)
	tile.add_child(padlock)
	return tile


## The token to show for an item, prep item or dish: its picture once found,
## a shadow for the next one, a padlock for the rest.
static func seen(id: String) -> String:
	match GameState.seen_state(id):
		"found":
			return id
		"next":
			return "shadow:" + id
	return "unknown"


## A picture with a small level shield on its bottom-right corner.
static func with_level(pic: Control, number: String, side := 72.0) -> Control:
	var shield := level_shield(number, side * 0.48)
	shield.position = Vector2(pic.custom_minimum_size.x - side * 0.36, side * 0.56)
	pic.add_child(shield)
	return pic


## The blue level shield with a number on it.
static func level_shield(number: String, side := 72.0) -> Control:
	var shield := _art(Juice.texture("level_shield"), side * 0.88, side)
	var label := UiKit.label(number, int(side * 0.42), Color.WHITE, true)
	label.add_theme_color_override("font_outline_color", Color("1d4f80"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_top = -side * 0.06
	shield.add_child(label)
	return shield


## A stall's picture with a round badge of the first item it sells, so the
## Fruit and Vegetable stalls (same art) can be told apart.
static func stall(shop_id: String, side := 72.0) -> Control:
	var pic := _art(GameData.texture(shop_id), side * 1.05, side)
	var chains: Array = GameData.shops.get(shop_id, {}).get("chains", [])
	if shop_id in ["fruit_stall", "vegetable_stall"] and GameData.chain_items.has(chains[0]):
		var disc := Panel.new()
		var d := side * 0.46
		disc.size = Vector2(d, d)
		disc.position = Vector2(side * 1.05 - d * 0.8, side - d * 0.85)
		disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var style := StyleBoxFlat.new()
		style.bg_color = Color("fff8ec")
		style.border_color = Color("e7a93a")
		style.set_border_width_all(maxi(2, int(side * 0.04)))
		style.set_corner_radius_all(int(d / 2.0))
		disc.add_theme_stylebox_override("panel", style)
		var icon := _art(GameData.texture(GameData.chain_items[chains[0]][0]), d * 0.72, d * 0.72)
		icon.position = Vector2(d * 0.14, d * 0.14)
		icon.size = Vector2(d * 0.72, d * 0.72)
		disc.add_child(icon)
		pic.add_child(disc)
	return pic


static func _art(tex: Texture2D, width: float, height: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(width, height)
	r.size = Vector2(width, height)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func _number(text: String, side: float, colour: Color, outlined: bool) -> Label:
	var label := UiKit.label(text, int(side * 0.5), colour, outlined)
	label.add_theme_font_override("font", UiKit.FONT_BOLD)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


static func _with_number(icon: Control, number: String, side: float, colour: Color, outlined: bool) -> Control:
	if number == "":
		return icon
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", int(side * 0.06))
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pair.add_child(icon)
	pair.add_child(_number(number, side, colour, outlined))
	return pair


## The recipe of a prep item or dish as pictures, in full: ingredients, the
## machine, the result. (Only chains hide what the player hasn't reached.) With `marks`, each ingredient shows whether you have it now.
static func recipe(dish_id: String, marks := false, with_station := true) -> Array:
	var dish: Dictionary = GameData.entry(dish_id)
	var counts: Dictionary = GameState.holdings() if marks else {}
	var tokens: Array = []
	for ingredient in dish["ingredients"]:
		if not tokens.is_empty():
			tokens.append("+")
		if marks:
			tokens.append(("have:" if counts.get(ingredient, 0) > 0 else "need:") + ingredient)
		else:
			tokens.append(ingredient)
	if with_station:
		tokens.append_array([">", "station:" + str(dish["machine"]), ">"])
	else:
		tokens.append("=")
	tokens.append(dish_id)
	return tokens


## What merging two of an item makes, as pictures: item + item = next
## (or item + item, crossed out, at the top of its chain).
static func merge(item_id: String) -> Array:
	var next := GameData.next_item(item_id)
	if next == "":
		return [item_id, "+", item_id, "no"]
	return [item_id, "+", item_id, "=", seen(next)]


## The biggest picture size, up to `largest`, at which `tokens` fit in `width`.
static func fit_side(tokens: Array, width: float, largest := 92.0) -> float:
	var units := 0.0
	for token in tokens:
		var t := str(token)
		if t in ["+", "=", ">", "up", "down", "back"]:
			units += 0.55
		elif t.begins_with("station:") or t.begins_with("machine:") or t.begins_with("coin:") or t.begins_with("energy:") or t.begins_with("bolt:"):
			units += 1.5
		else:
			units += 1.0
		units += 0.1
	return minf(largest, width / maxf(units, 1.0))
