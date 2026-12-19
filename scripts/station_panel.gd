extends PanelContainer
## A cooking station under the board: one slot per chain its recipes use.
## Drop ingredients on it; tap a filled slot to take that ingredient back.

signal recipes_requested(station_id: String)

const UiKit := preload("res://scripts/ui_kit.gd")

var station_id := ""
var _slots: Dictionary = {}   # chain id -> {"panel": Panel, "icon": TextureRect, "label": Label}


func setup(id: String) -> void:
	station_id = id
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 300)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := UiKit.margins(UiKit.box(UiKit.CREAM, 30, 12, 0, 5, UiKit.TEAL), 14, 12)
	add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(left)
	var picture := TextureRect.new()
	picture.texture = GameData.texture(id)
	picture.custom_minimum_size = Vector2(170, 150)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(picture)
	var title := Label.new()
	title.text = str(GameData.stations[id]["name"])
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_font_override("font", UiKit.FONT_BOLD)
	title.add_theme_color_override("font_color", UiKit.PLUM)
	left.add_child(title)
	var recipes := Button.new()
	recipes.text = "Recipes"
	UiKit.style_button(recipes, UiKit.TEAL, 24)
	recipes.pressed.connect(func(): recipes_requested.emit(station_id))
	left.add_child(recipes)

	for chain in GameData.station_chains(id):
		if not _sold_in_owned_shop(chain):
			continue
		var slot := Panel.new()
		slot.custom_minimum_size = Vector2(150, 0)
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		var box := UiKit.box(UiKit.PEACH, 22, 0, 0, 4, Color(UiKit.TANGERINE, 0.55))
		slot.add_theme_stylebox_override("panel", box)
		var icon := TextureRect.new()
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.offset_left = 10
		icon.offset_right = -10
		icon.offset_top = 10
		icon.offset_bottom = -44
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)
		var label := Label.new()
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -40
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 22)
		label.add_theme_color_override("font_color", UiKit.PLUM_SOFT)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(label)
		var chain_id: String = chain
		slot.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
					and not event.pressed:
				GameState.station_take_back(station_id, chain_id))
		row.add_child(slot)
		_slots[chain] = {"icon": icon, "label": label}
	refresh()


## Only chains the player can buy get a slot, so recipes from later shops
## (herbs, olive oil) don't crowd the station before they matter.
func _sold_in_owned_shop(chain: String) -> bool:
	for shop in GameState.owned_shops:
		if GameData.shops[shop]["chains"].has(chain):
			return true
	return false


func refresh() -> void:
	var filled: Dictionary = GameState.station_slots.get(station_id, {})
	for chain in _slots:
		var icon: TextureRect = _slots[chain]["icon"]
		var label: Label = _slots[chain]["label"]
		if filled.has(chain):
			icon.texture = GameData.texture(filled[chain])
			icon.modulate = Color.WHITE
			label.text = GameData.display_name(filled[chain])
		else:
			icon.texture = null
			label.text = str(GameData.chains[chain]["name"])


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return data is Dictionary and data.get("type") == "board_item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	GameState.station_drop(station_id, int(data["index"]))
