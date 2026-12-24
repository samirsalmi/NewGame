extends Control
## The one game screen: top bar, customers, board, shop and station, plus the
## panels that slide over it. Built in code so it follows the data files.

const CellScript := preload("res://scripts/cell.gd")
const CustomerCardScript := preload("res://scripts/customer_card.gd")
const StallDockScript := preload("res://scripts/stall_dock.gd")
const StationGridScript := preload("res://scripts/station_grid.gd")
const BackdropScript := preload("res://scripts/backdrop.gd")
const GlyphScript := preload("res://scripts/glyph.gd")
const WSkin := preload("res://scripts/workshop_skin.gd")
const UiKit := preload("res://scripts/ui_kit.gd")
const Juice := preload("res://scripts/juice.gd")
const CompostBinScript := preload("res://scripts/compost_bin.gd")
const InfoStripScript := preload("res://scripts/info_strip.gd")
const MenuButtonScript := preload("res://scripts/menu_button.gd")
const GuideScript := preload("res://scripts/guide.gd")
const HintsScript := preload("res://scripts/hints.gd")
const FarmLessonScript := preload("res://scripts/farm_lesson.gd")
const Picto := preload("res://scripts/picto.gd")
const MarketScreenScript := preload("res://scripts/market_screen.gd")
const EventCardScript := preload("res://scripts/event_card.gd")
const FarmLandScript := preload("res://scripts/farm_land.gd")
const RenovationScreenScript := preload("res://scripts/renovation_screen.gd")
const FarmMapScript := preload("res://scripts/farm_map_screen.gd")

const CELL_SIZE := 142
const CELL_HEIGHT := 132   # a little less than the width, so the helper strip fits under the board
const STRIP_HEIGHT := 110.0   # the taller info ribbon (Dec 22: bigger pictures and text)
const MAX_SEATS := 7   # 6 customers, plus the guide's extra one while it runs
const INK := Color("1f3a56")
const BROWN := Color("4a2c1a")       # the dark brown outline and text of the glossy look
const HONEY := Color("c98a4b")
const CREAM := Color("fff4dc")
const REF := "res://assets/ui/ref/"   # pieces cut from Mr.Salmi's reference sheets (Dec 23)
const PILL_HEIGHT := 96.0            # the button; the slim pill itself is drawn 64 tall inside it
const PILL_KNOB := Vector2(46, 48)   # centre of the big icon that overlaps the pill's left end
const PILL_ICON := 90.0
const PANEL_WIDTH := 1050.0
const CLOSE_SIDE := 104.0
const TILE_SIDE := 196.0
const DOCK_HEIGHT := 370.0   # stations keep their old height; the rest makes the five squares bigger
const SQUARE_SIDE := 150.0
const STALL_HEIGHT := 352.0   # the stall keeps its old height
const SQUARE_BUTTON := 132.0
const SIDE_BUTTON := 92.0
const MARKET_CARD := Vector2(272, 390)    # one card in the market's rows of three              # the big tiles in item, dish and station panels
const CLIP_SIZE := Vector2(66, 205)   # the frame's red side clip, at its own size
const SOFT := Color("8a6a4f")        # quieter brown text in panels
const GOLD := Color("a5650f")        # prices and gifts in panels

var _cells: Array = []
var _cards: Array = []
var _bin: Control
var _stall_dock: Control         # one stall at a time; swipe sideways for the kind, up or down for copies
var _grid: Control               # the station grid of machines
var _shop_button: Control   # the square under the stations that opens the shop
var _rewards_button: TextureButton
var _rewards_count: Label
var _workshop_button: Control
var _fun_button: Control
var _fun_badge: Control
var _workshop_badge: Control   # a ! on the workshop button when something can be merged or built
var _info: Control
var _selected := -1             # the board cell whose item is selected, or -1
var _level_number: Label
var _level_badge: TextureRect
var _badge_holder: Control
var _music_switch: Button
var _sounds_switch: Button
var _badge_tier := -1
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_button: Button
var _energy_button: Button
var _energy_timer: Label          # the refill countdown under the energy pill
var _bolts_button: Button
var _workshop_tab := "stalls"
var _toast: PanelContainer
var _toast_label: Label
var _toast_tween: Tween
var _overlay: Control
var _backdrop: Control
var _fx: Control                # flying coins, floating text, confetti
var _panel_queue: Array = []   # Callables that build the next panel to show
var _nav_stack: Array = []     # panels to go back to (Callables), newest last
var _current_panel := Callable()  # rebuilds the open panel, for going back to it
var _pending_panel := Callable()
var _navigating := false
var _level_panel_marker := Callable()   # the level panel waiting in the queue, if any
var _clock := 0.0
var _guide: Control             # the first-sale guide, while it runs
var _hints: Control             # the "Your turn" card and idle hints for the first levels
var _market_fresh: Array = []   # stalls placed since the market was last open: they drop in
var _market_screen: Control   # the market square while it is open
var _events: Array = []               # the farm, market and renovation cards left of the orders
var _events_tab: Control              # the gold tab that brings the events into view
# The orders row is two pages, the orders and the events. Each scrolls freely
# inside itself and stops hard at its edge (the first order, or the divider).
# Only a swipe that starts while resting at that edge can pull past it, and a
# firm one (or a quick flick) moves to the other page; anything less springs
# back. The row never rests between the two. The row drags by our own code:
# the ScrollContainer ignores the pointer, its holder takes the drags.
const ROW_PULL := 150.0        # how far the row gives at its edge, at most
const ROW_SWITCH := 130.0      # finger distance past the edge that changes page
const ROW_FLICK := 900.0       # or a release this fast toward the other page
const ROW_DRAG_START := 12.0   # finger movement before a press becomes a drag
var _row_zone := "orders"
var _row_down := false         # a finger or button is down on the row
var _row_dragging := false
var _row_press_x := 0.0
var _row_press_value := 0.0
var _row_at_edge := false      # the drag started resting at the edge toward the other page
var _row_over := 0.0           # finger distance past the edge
var _row_samples: Array = []   # [time, x] of the last moments of the drag
var _row_fling := 0.0          # glide speed after a release, pixels a second
var _row_tween: Tween
var _farm_cash_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.make_theme()

	var backdrop := BackdropScript.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_backdrop = backdrop

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	margin.add_theme_constant_override("margin_top", 76)  # clear of the phone's status bar
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	column.add_child(_build_top_bar())
	# Taller phones get more sky and bunting between the top bar and the guests.
	var sky := Control.new()
	sky.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(sky)
	column.add_child(_build_customers())
	column.add_child(_build_board())
	# The helper strip: the recipe the selected item goes into, in pictures
	var strip_slot := Control.new()
	strip_slot.custom_minimum_size = Vector2(0, STRIP_HEIGHT)
	strip_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(strip_slot)
	_info = InfoStripScript.new()
	_info.info_requested.connect(_show_item)
	strip_slot.add_child(_info)
	_info.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_info.offset_top = -10
	column.add_child(_build_dock())

	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.z_index = 55   # confetti and flying coins pass over open panels
	add_child(_fx)
	add_child(_sunlight())
	_build_toast()

	GameState.changed.connect(_refresh)
	GameState.layout_changed.connect(_rebuild_dock)
	GameState.built.connect(_on_built)
	GameState.stall_placed.connect(func(uid: int): _market_fresh.append(uid))
	GameState.toast.connect(show_toast)
	GameState.merged.connect(func(i: int):
		_cells[i].squash()
		_select(i))
	GameState.item_added.connect(func(i: int): _cells[i].pop())
	GameState.served.connect(_on_served)
	GameState.seat_left.connect(_shift_cards)
	GameState.seat_moved.connect(_bring_card_forward)
	GameState.served_part.connect(func(seat: int):
		if seat < _cards.size():
			_say_yum(_cards[seat], false))
	GameState.leveled_up.connect(_on_leveled_up)
	_rebuild_dock()
	_refresh()
	_hints = HintsScript.new()
	_hints.main = self
	add_child(_hints)
	if not GameState.guide_done:
		# A new player: walk them through a first sale once the screen is laid out.
		get_tree().process_frame.connect(func():
			get_tree().process_frame.connect(start_guide, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


func _process(delta: float) -> void:
	if _row_fling != 0.0:
		_row_glide(delta)
	_clock += delta
	if _clock >= 1.0:
		_clock = 0.0
		GameState.catch_up()
		_refresh_top_bar()
		_stall_dock.refresh()
		_refresh_fun_button()


# --- Building the screen ---------------------------------------------------

func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER

	# Level: the gold shield with the number sits on the left end of the XP
	# bar, and the bar stops short of the coins so the two don't touch.
	var level := Control.new()
	level.custom_minimum_size = Vector2(170, 104)
	level.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar = ProgressBar.new()
	_xp_bar.show_percentage = false
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_xp_bar.anchor_right = 1.0
	_xp_bar.anchor_top = 0.5
	_xp_bar.anchor_bottom = 0.5
	_xp_bar.offset_left = 56   # starts behind the badge, so the bar comes out of it
	_xp_bar.offset_right = -12
	_xp_bar.offset_top = -26
	_xp_bar.offset_bottom = 26
	if ResourceLoader.exists(REF + "xp_track.png"):
		var track := StyleBoxTexture.new()
		track.texture = load(REF + "xp_track.png")
		track.texture_margin_left = 40
		track.texture_margin_right = 40
		track.texture_margin_top = 30
		track.texture_margin_bottom = 30
		var fill := StyleBoxTexture.new()
		fill.texture = load(REF + "xp_fill.png")
		fill.texture_margin_left = 26
		fill.texture_margin_right = 26
		fill.texture_margin_top = 20
		fill.texture_margin_bottom = 20
		fill.expand_margin_top = -7
		fill.expand_margin_bottom = -7
		fill.expand_margin_left = -6
		fill.expand_margin_right = -6   # the green stays inside the wooden track
		_xp_bar.add_theme_stylebox_override("background", track)
		_xp_bar.add_theme_stylebox_override("fill", fill)
	_xp_text = UiKit.label("", 22, Color.WHITE, true)
	_xp_text.clip_text = true
	_xp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_xp_text.offset_left = 80   # centred in the part the badge doesn't cover
	_xp_text.offset_right = -12
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_xp_bar.add_child(_xp_text)
	level.add_child(_xp_bar)
	# The badge is bigger than the bar is tall, so it stands out over its end.
	# The badge pictures have empty space around them, so the picture is
	# drawn larger than the holder: the shield itself fills BADGE_SIZE, and
	# wings or crowns on later badges reach past it.
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size = BADGE_SIZE
	holder.position = Vector2(2, (104.0 - BADGE_SIZE.y) / 2.0)
	holder.pivot_offset = BADGE_SIZE / 2.0
	holder.scale = BADGE_SCALE   # the reference's shield is a little smaller than the bar's height suggests
	_badge_holder = holder
	var art_side := BADGE_ART / BADGE_SHIELD.y * BADGE_SIZE.y
	var badge := TextureRect.new()
	badge.texture = Juice.texture("level_shield")
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_SCALE
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size = Vector2(art_side, art_side)
	badge.position = (BADGE_SIZE - badge.size) / 2.0
	var leaves_art := "res://assets/ui/workshop/level_leaves.png"
	if ResourceLoader.exists(leaves_art):
		# A ring of leaves behind the level shield (Mr.Salmi's restyle)
		var leaves := TextureRect.new()
		leaves.texture = load(leaves_art)
		leaves.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		leaves.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		leaves.mouse_filter = Control.MOUSE_FILTER_IGNORE
		leaves.size = BADGE_SIZE * 1.3
		leaves.position = (BADGE_SIZE - leaves.size) / 2.0 + Vector2(0, 4)
		holder.add_child(leaves)
	holder.add_child(badge)
	_level_badge = badge
	_level_number = UiKit.label("1", 42, Color.WHITE, true)
	_level_number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_level_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_number.offset_top = 4
	_level_number.add_theme_color_override("font_outline_color", Color("1d4f80"))
	holder.add_child(_level_number)
	level.add_child(holder)
	# Level-up rewards wait behind a gift on the level badge, with how many
	_rewards_button = TextureButton.new()
	_rewards_button.texture_normal = Juice.texture("gift_box")
	_rewards_button.ignore_texture_size = true
	_rewards_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	_rewards_button.size = Vector2(78, 78)
	_rewards_button.position = Vector2(84, 48)
	_rewards_button.pressed.connect(func(): _show_rewards())
	var count_disc := Panel.new()
	count_disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	count_disc.add_theme_stylebox_override("panel", UiKit.box(Color("e2402f"), 20, 0, 3, Color.WHITE))
	count_disc.size = Vector2(40, 40)
	count_disc.position = Vector2(50, -8)
	_rewards_count = UiKit.label("", 26, Color.WHITE, true)
	_rewards_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rewards_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rewards_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count_disc.add_child(_rewards_count)
	_rewards_button.add_child(count_disc)
	level.add_child(_rewards_button)
	bar.add_child(level)

	_coins_button = _resource_pill("coin")
	_coins_button.pressed.connect(_show_shop)
	bar.add_child(_coins_button)
	_energy_button = _resource_pill("energy")
	_energy_timer = UiKit.label("", 22, Color.WHITE, true)
	_energy_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_energy_timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_energy_button.add_child(_energy_timer)
	_energy_button.resized.connect(func():
		_energy_timer.size = Vector2(_energy_button.size.x - PILL_KNOB.x, 30)
		_energy_timer.position = Vector2(PILL_KNOB.x, PILL_KNOB.y + 30))
	_energy_button.pressed.connect(_show_shop)
	bar.add_child(_energy_button)
	_bolts_button = _resource_pill("bolt", false)
	_bolts_button.pressed.connect(_show_shop)
	bar.add_child(_bolts_button)

	var menu := MenuButtonScript.new()
	menu.pressed.connect(_show_menu)
	bar.add_child(menu)
	return bar


## A thick cream pill for coins, energy or bolts: the icon sits in the round
## knob at its left end and a green plus at the right opens the shop. The
## pill keeps the art's own height, so the knob stays round.
func _resource_pill(kind: String, with_plus := true) -> Button:
	var pill := Button.new()
	# A fixed width, so a changing count or timer never moves the top bar (Mr.Salmi, Dec 23)
	pill.custom_minimum_size = Vector2({"coin": 215.0, "energy": 195.0, "bolt": 155.0}.get(kind, 200.0), PILL_HEIGHT)
	pill.clip_text = true
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var face := Juice.box("pill", 0, 0)
		if ResourceLoader.exists(REF + "res_pill_plain.png"):
			# As in the reference: a slim cream pill (drawn behind, below), the big icon overlapping its left end
			face.texture = null
			face.texture_margin_left = 52
			face.texture_margin_right = 52
			face.texture_margin_top = 30
			face.texture_margin_bottom = 30
		face.content_margin_left = 92
		face.content_margin_right = 44 if with_plus else 20
		face.content_margin_top = 2
		face.content_margin_bottom = 6
		if state.begins_with("hover") or state == "pressed":
			face.modulate_color = Color(0.94, 0.94, 0.9)
		pill.add_theme_stylebox_override(state, face)
	pill.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	pill.add_theme_font_override("font", UiKit.FONT_BOLD)
	pill.add_theme_font_size_override("font_size", 31)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		pill.add_theme_color_override(state, BROWN)
	pill.add_theme_constant_override("outline_size", 0)
	if ResourceLoader.exists(REF + "res_pill_plain.png"):
		var slim := NinePatchRect.new()
		slim.texture = load(REF + "res_pill_plain.png")
		slim.patch_margin_left = 34
		slim.patch_margin_right = 34
		slim.patch_margin_top = 20
		slim.patch_margin_bottom = 20
		slim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slim.show_behind_parent = true
		pill.add_child(slim)
		pill.resized.connect(func():
			slim.position = Vector2(PILL_KNOB.x, PILL_KNOB.y - 32)
			slim.size = Vector2(pill.size.x - PILL_KNOB.x, 64))
	var icon_art: String = {"coin": "icon_coin_star", "energy": "icon_bolt", "bolt": "icon_gem_coin"}.get(kind, "")
	if ResourceLoader.exists(REF + icon_art + ".png"):
		var art := TextureRect.new()
		art.texture = load(REF + icon_art + ".png")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.size = Vector2(PILL_ICON, PILL_ICON) * 1.02
		art.position = PILL_KNOB - art.size / 2.0
		pill.add_child(art)
	else:
		var icon := GlyphScript.new(kind, PILL_ICON)
		icon.position = PILL_KNOB - icon.size / 2.0
		pill.add_child(icon)
	var plus := Control.new()
	plus.size = Vector2(40, 40)
	plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus.draw.connect(func():
		var c := Vector2(20, 20)
		plus.draw_circle(c + Vector2(0, 2), 19, Color("2e7d1e"))
		plus.draw_circle(c, 19, Color("6cc24a"))
		plus.draw_circle(c + Vector2(-5, -6), 6, Color(1, 1, 1, 0.45))
		plus.draw_arc(c, 19, 0, TAU, 32, BROWN, 2.5, true)
		plus.draw_line(c - Vector2(10, 0), c + Vector2(10, 0), Color.WHITE, 6.0, true)
		plus.draw_line(c - Vector2(0, 10), c + Vector2(0, 10), Color.WHITE, 6.0, true))
	plus.visible = with_plus
	if ResourceLoader.exists(REF + "plus_button.png"):
		plus.draw.disconnect(plus.draw.get_connections()[0]["callable"])
		var plus_art := TextureRect.new()
		plus_art.texture = load(REF + "plus_button.png")
		plus_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plus_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		plus_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plus_art.position = Vector2(-2, -2)
		plus_art.size = Vector2(46, 46)
		plus.add_child(plus_art)
	pill.add_child(plus)
	pill.resized.connect(func():
		plus.position = Vector2(pill.size.x - 48, PILL_KNOB.y - 22))
	return pill


func _build_customers() -> Control:
	# The special events (farm, market, renovation) first, then a divider and
	# six orders; the row opens on the first order and drags sideways.
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 378)
	holder.mouse_filter = Control.MOUSE_FILTER_PASS
	var scroll := ScrollContainer.new()
	scroll.name = "OrdersScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = false
	holder.add_child(scroll)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	scroll.add_child(row)
	_events = []
	for kind in ["farm", "market", "renovation"]:
		var event := EventCardScript.new(kind)
		event.opened.connect(_open_event)
		row.add_child(event)
		_events.append(event)
	row.add_child(_events_divider())
	for seat in MAX_SEATS:
		var card := CustomerCardScript.new()
		card.seat = seat
		card.order_tapped.connect(_show_item)
		row.add_child(card)
		_cards.append(card)
	_events_tab = _make_events_tab(scroll)
	holder.add_child(_events_tab)
	scroll.get_h_scroll_bar().value_changed.connect(func(_v): _refresh_events_tab())
	scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the holder drags the row
	holder.gui_input.connect(_on_row_input)
	# Once laid out, show the first order, with the events just off to the left.
	var home := func(): _try_home_orders.call_deferred()
	scroll.get_h_scroll_bar().changed.connect(home)
	scroll.sort_children.connect(home)
	row.sort_children.connect(home)
	return holder


## A thin gold post with a star between the events and the orders.
func _events_divider() -> Control:
	var post := Control.new()
	post.custom_minimum_size = Vector2(26, 372)
	post.mouse_filter = Control.MOUSE_FILTER_PASS
	post.draw.connect(func():
		var x := post.size.x / 2.0
		post.draw_line(Vector2(x, 70), Vector2(x, post.size.y - 20), Color(BROWN, 0.35), 8.0, true)
		post.draw_line(Vector2(x, 70), Vector2(x, post.size.y - 20), Color("f2b632"), 4.0, true)
		post.draw_circle(Vector2(x, 62), 11.0, Color("f2b632"))
		post.draw_circle(Vector2(x, 62), 5.0, Color("fff4c2")))
	return post


## The gold tab at the row's left edge while the orders are in view: a tap
## slides the events in. It hides once they show.
func _make_events_tab(scroll: ScrollContainer) -> Control:
	var tab := Button.new()
	tab.name = "EventsTab"
	tab.flat = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.size = Vector2(62, 170)
	tab.position = Vector2(-14, 120)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		tab.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var time := [0.0]
	tab.draw.connect(func():
		var r := Rect2(Vector2(0, 0), tab.size)
		var style := UiKit.box(Color("f2b632"), 0, 0, 3, Color("8a5a14"))
		style.corner_radius_top_right = 26
		style.corner_radius_bottom_right = 26
		style.shadow_color = Color(BROWN, 0.35)
		style.shadow_size = 4
		style.shadow_offset = Vector2(2, 3)
		tab.draw_style_box(style, r)
		# Three little dots for the three events, and an arrow pointing left
		var cx := 34.0
		var nudge := sin(Time.get_ticks_msec() / 260.0) * 3.0
		tab.draw_colored_polygon(PackedVector2Array([Vector2(cx + 8 + nudge, 26), Vector2(cx - 10 + nudge, 40), Vector2(cx + 8 + nudge, 54)]), Color.WHITE)
		for i in 3:
			tab.draw_circle(Vector2(cx, 82 + i * 26), 9.0, [Color("6cc24a"), Color("e8483b"), Color("3aa6dd")][i])
			tab.draw_arc(Vector2(cx, 82 + i * 26), 9.0, 0, TAU, 20, Color.WHITE, 2.0, true))
	tab.pressed.connect(func(): row_go("events"))
	var badge := Juice.Badge.new(40.0)
	badge.name = "TabBadge"
	tab.add_child(badge)
	badge.place(Vector2(30, -16))
	var timer := Timer.new()   # the arrow nudges now and then
	timer.wait_time = 0.05
	timer.autostart = true
	timer.timeout.connect(tab.queue_redraw)
	tab.add_child(timer)
	return tab


## The first time the row is laid out, it scrolls to the first order.
func _try_home_orders() -> void:
	if _cards.is_empty():
		return
	var scroll := _customers_scroll()
	if scroll.has_meta("homed") or _cards[0].position.x <= 0.0 \
			or scroll.get_h_scroll_bar().max_value < _orders_start() + scroll.size.x:
		return
	scroll.set_meta("homed", true)
	_row_zone = "orders"
	_set_row(_orders_start())
	_refresh_events_tab()


# --- The orders row's two pages ---------------------------------------------------

## The row's range on its current page: the orders from the first order to
## the last; the events from the first event to the divider.
func _row_bounds() -> Vector2:
	var scroll := _customers_scroll()
	var start := _orders_start()
	if _row_zone == "orders":
		var bar := scroll.get_h_scroll_bar()
		return Vector2(start, maxf(start, bar.max_value - scroll.size.x))
	return Vector2(0.0, maxf(0.0, start - scroll.size.x))


func _set_row(value: float) -> void:
	_customers_scroll().scroll_horizontal = int(round(value))


## How far the row shows a pull of `over` past its edge: less and less.
func _row_pull(over: float) -> float:
	return ROW_PULL * (1.0 - exp(-over / (ROW_PULL * 1.4)))


func _on_row_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_row_press(event.position.x)
				else:
					_row_release()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				if event.pressed:
					_row_nudge(-140.0)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				if event.pressed:
					_row_nudge(140.0)
	elif event is InputEventMouseMotion and _row_down:
		_row_drag(event.position.x)


## The mouse wheel scrolls inside the page and never changes page.
func _row_nudge(by: float) -> void:
	var b := _row_bounds()
	_row_stop()
	_set_row(clampf(_customers_scroll().scroll_horizontal + by, b.x, b.y))


func _row_stop() -> void:
	_row_fling = 0.0
	if _row_tween:
		_row_tween.kill()


func _row_press(x: float) -> void:
	_row_stop()
	_row_down = true
	_row_dragging = false
	_row_press_x = x
	var b := _row_bounds()
	_row_press_value = clampf(float(_customers_scroll().scroll_horizontal), b.x, b.y)
	_row_at_edge = absf(_row_press_value - (b.x if _row_zone == "orders" else b.y)) <= 2.0
	_row_over = 0.0
	_row_samples = [[Time.get_ticks_msec() / 1000.0, x]]


func _row_drag(x: float) -> void:
	if not _row_dragging:
		if absf(x - _row_press_x) < ROW_DRAG_START:
			return
		_row_dragging = true
		_row_press_x = x   # no jump when the drag starts
	_row_samples.append([Time.get_ticks_msec() / 1000.0, x])
	while _row_samples.size() > 6:
		_row_samples.pop_front()
	var b := _row_bounds()
	var want := _row_press_value - (x - _row_press_x)
	_row_over = 0.0
	if _row_zone == "orders" and want < b.x:
		_row_over = b.x - want
		_set_row(b.x - (_row_pull(_row_over) if _row_at_edge else 0.0))
	elif _row_zone == "events" and want > b.y:
		_row_over = want - b.y
		_set_row(b.y + (_row_pull(_row_over) if _row_at_edge else 0.0))
	else:
		_set_row(clampf(want, b.x, b.y))
	if not _row_at_edge:
		_row_over = 0.0   # a swipe that only reached the edge stops there


## How fast the finger was moving at the end, in pixels a second (+ is right).
func _row_speed() -> float:
	if _row_samples.size() < 2:
		return 0.0
	var a: Array = _row_samples[0]
	var z: Array = _row_samples[-1]
	var dt: float = z[0] - a[0]
	return 0.0 if dt <= 0.0 else (z[1] - a[1]) / dt


func _row_release() -> void:
	if not _row_down:
		return
	_row_down = false
	if not _row_dragging:
		return
	_row_dragging = false
	var finger := _row_speed()
	# the finger moves right to bring in the events on the left
	var toward_other := finger > 0.0 if _row_zone == "orders" else finger < 0.0
	if _row_over >= ROW_SWITCH or (_row_over > 20.0 and toward_other and absf(finger) >= ROW_FLICK):
		row_go("events" if _row_zone == "orders" else "orders")
	elif _row_over > 0.0:
		var b := _row_bounds()
		_row_slide_to(b.x if _row_zone == "orders" else b.y, 0.22)
	else:
		_row_fling = -finger   # a glide inside the page
	_row_over = 0.0


## Slides the row to a page: "orders" (the first order) or "events".
func row_go(zone: String) -> void:
	_row_zone = zone
	_row_slide_to(_orders_start() if zone == "orders" else 0.0, 0.4)


func _row_slide_to(value: float, seconds: float) -> void:
	_row_stop()
	var scroll := _customers_scroll()
	_row_tween = scroll.create_tween()
	_row_tween.tween_method(func(x: float): _set_row(x), float(scroll.scroll_horizontal), value, seconds) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_row_tween.tween_callback(func(): _refresh_events_tab())


## The glide after a quick release, slowing down and stopping hard at the page's edges.
func _row_glide(delta: float) -> void:
	if absf(_row_fling) < 30.0 or _row_down:
		_row_fling = 0.0
		return
	var b := _row_bounds()
	var next := float(_customers_scroll().scroll_horizontal) + _row_fling * delta
	if next <= b.x or next >= b.y:
		next = clampf(next, b.x, b.y)
		_row_fling = 0.0
	_set_row(next)
	_row_fling *= exp(-4.0 * delta)


## Where the first order starts in the row: the row's home position.
func _orders_start() -> float:
	if _cards.is_empty():
		return 0.0
	return maxf(0.0, _cards[0].position.x - 14.0)


func _refresh_events_tab() -> void:
	if not is_instance_valid(_events_tab):
		return
	var scroll := _customers_scroll()
	_events_tab.visible = scroll.scroll_horizontal > _orders_start() * 0.5
	var waiting := 0
	for event in _events:
		if event._badge.visible:
			waiting += 1
	_events_tab.get_node("TabBadge").set_text(str(waiting) if waiting > 0 else "")


## A tap on an event card: its own screen or panel opens.
func _open_event(kind: String) -> void:
	match kind:
		"farm": _open_farm_map()
		"market": _show_local_market()
		"renovation": _show_world()


func _build_board() -> Control:
	var centre := CenterContainer.new()
	# A teal crate frame around the tiles
	var frame := PanelContainer.new()
	# A light honey-wood frame, warm cream lines between the tiles (Mr.Salmi's restyle)
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color("d9b57f")      # the thin warm lines between tiles
	frame_style.set_corner_radius_all(20)
	frame_style.set_border_width_all(4)
	frame_style.border_color = Color("e9cf9f")   # a thin light rim, as in the reference
	frame_style.shadow_color = Color(0.3, 0.15, 0.0, 0.28)
	frame_style.shadow_size = 8
	frame_style.shadow_offset = Vector2(0, 4)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		frame_style.set_content_margin(side, 8)
	frame.add_theme_stylebox_override("panel", frame_style)
	centre.add_child(frame)
	var grid := GridContainer.new()
	grid.columns = GameState.columns()
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	frame.add_child(grid)
	for i in GameState.cell_count():
		var cell := CellScript.new()
		cell.index = i
		cell.custom_minimum_size = Vector2(CELL_SIZE, CELL_HEIGHT)
		cell.tapped.connect(_on_cell_tapped)
		grid.add_child(cell)
		_cells.append(cell)
	if ResourceLoader.exists("res://assets/ui/workshop/board_flower_0.png"):
		# Daisy sprigs on the board's corners (Mr.Salmi's restyle), on a plain
		# layer so the frame doesn't stretch them
		var deco := Control.new()
		deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
		deco.z_index = 2
		frame.add_child(deco)
		# and smaller sprigs part way down each side, as in the reference
		for k in 4:
			var small := TextureRect.new()
			small.texture = load("res://assets/ui/workshop/board_flower_%d.png" % [0, 1, 2, 3][k])
			small.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			small.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			small.mouse_filter = Control.MOUSE_FILTER_IGNORE
			small.size = Vector2(54, 54)
			deco.add_child(small)
			var on_right := k % 2 == 1
			var at: float = [0.3, 0.3, 0.62, 0.62][k]
			deco.resized.connect(func():
				small.position = Vector2(deco.size.x - 40.0 if on_right else -30.0, deco.size.y * at))
	return centre


func _build_dock() -> Control:
	# One stall (swipe sideways for the kind, up or down for copies), the
	# station grid of machines, then the compost bin.
	# The stall sits over the compost bin on the left; the station grid takes
	# the rest of the width, so its slots are big enough for a thumb.
	# The stall on the left; beside it the stations in one row of five, and
	# under them the market, Organize, workshop and compost bin as big squares.
	var dock := HBoxContainer.new()
	dock.add_theme_constant_override("separation", 10)
	dock.custom_minimum_size = Vector2(0, DOCK_HEIGHT)
	_stall_dock = StallDockScript.new()
	_stall_dock.info_target = _show_shop_info
	_stall_dock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_stall_dock.custom_minimum_size.y = STALL_HEIGHT
	dock.add_child(_stall_dock)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock.add_child(right)
	_grid = StationGridScript.new()
	_grid.opened.connect(_show_machine)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_grid)
	right.add_child(_build_side_buttons())
	dock.item_rect_changed.connect(func():   # on a move as well as a resize, so the wall follows the dock
		if _backdrop and is_instance_valid(_backdrop):
			_backdrop.wall_top = dock.get_global_rect().position.y - 60.0
			_backdrop.queue_redraw())
	if ResourceLoader.exists(REF + "shelf.png"):
		# The stations stand on Mr.Salmi's carved wooden shelf
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(0, DOCK_HEIGHT)
		var shelf := TextureRect.new()
		shelf.texture = load(REF + "shelf.png")
		shelf.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shelf.stretch_mode = TextureRect.STRETCH_SCALE
		shelf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(shelf)
		dock.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.add_child(dock)
		holder.item_rect_changed.connect(func():   # the kitchen wall starts just above the dock, wherever it lands
			if _backdrop and is_instance_valid(_backdrop):
				_backdrop.wall_top = holder.get_global_rect().position.y - 60.0
				_backdrop.queue_redraw())
		holder.resized.connect(func():
			shelf.position = Vector2(_stall_dock.size.x - 6.0, _grid.position.y + _grid.size.y * 0.42)
			shelf.size = Vector2(holder.size.x - _stall_dock.size.x + 12.0, _grid.size.y * 0.72))
		return holder
	return dock


func _build_side_buttons() -> Control:
	var column := HBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_shop_button = _shop_square()
	var organize := _square_button("res://assets/ui/v2/reorder_icon.png", func():
		_select(-1)
		GameState.organize())
	column.add_child(organize)
	column.add_child(_shop_button)   # reorder first, then the shop
	_workshop_button = _square_button("button_workshop", func(): _show_workshop())
	# Drop a held station on the workshop button to put it in the inventory
	_workshop_button.set_drag_forwarding(Callable(),
			func(_at: Vector2, data: Variant) -> bool: return data is Dictionary and data.get("type") == "machine",
			func(_at: Vector2, data: Variant) -> void:
				if GameState.store_machine(int(data["uid"])):
					show_toast("Stored. Find it in the workshop's Inventory tab."))
	_workshop_badge = Juice.Badge.new(48.0)
	_workshop_button.add_child(_workshop_badge)
	_workshop_button.resized.connect(func(): _workshop_badge.place(Vector2(_workshop_button.size.x - 40, -12)))
	column.add_child(_workshop_button)
	_fun_button = _square_button("fun/task_board", func(): _show_fun())
	_fun_badge = Juice.Badge.new(48.0)
	_fun_button.add_child(_fun_badge)
	_fun_button.resized.connect(func(): _fun_badge.place(Vector2(_fun_button.size.x - 40, -12)))
	column.add_child(_fun_button)
	_bin = CompostBinScript.new()
	_bin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bin.add_theme_stylebox_override("panel", _ref_square_style() if ResourceLoader.exists(REF + "dock_square.png") else _square_style())
	column.add_child(_bin)
	_refresh_rewards_button()
	GameState.changed.connect(_refresh_rewards_button)
	# Five equal squares; each picture is sized to fit its square (Mr.Salmi)
	for b in column.get_children():
		if b is Control:
			b.custom_minimum_size = Vector2(SQUARE_SIDE, SQUARE_SIDE)
			b.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return column


## Stalls or machines were added, merged or moved: the dock follows.
func _rebuild_dock() -> void:
	if _stall_dock == null:
		return
	if _stall_dock.tiles.size() != GameState.placed_stalls().size() or _dock_uids() != _stall_uids():
		_stall_dock.rebuild()
	_grid.refresh()


func _dock_uids() -> Array:
	return _stall_dock.tiles.map(func(t): return t.uid)


func _stall_uids() -> Array:
	return GameState.placed_stalls().map(func(s): return int(s["uid"]))


## The gift button shows only while level-up rewards wait, with how many.
func _refresh_rewards_button() -> void:
	if not is_instance_valid(_rewards_button):
		return
	var n := GameState.rewards.size()
	_rewards_button.visible = n > 0
	_rewards_count.text = str(n)


## A big square button under the stations, with its picture in the middle.
const REF_DOCK := {"button_market": "dock_market",
		"button_workshop": "dock_tools"}


func _square_button(art: String, on_press: Callable) -> Button:
	if REF_DOCK.has(art) and ResourceLoader.exists(REF + REF_DOCK[art] + ".png"):
		return _ref_square_button(REF + REF_DOCK[art] + ".png", on_press)
	var button := Button.new()
	var framed := ResourceLoader.exists(REF + "dock_square.png")
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, SQUARE_BUTTON)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, _ref_square_style(state == "pressed" or state == "hover_pressed") if framed else _square_style(state == "pressed" or state == "hover_pressed"))
	var pic: TextureRect
	if art.begins_with("res://"):
		pic = UiKit.picture(load(art), SQUARE_SIDE * 0.72)
		pic.size = Vector2(SQUARE_SIDE, SQUARE_SIDE) * 0.72
	else:
		pic = Juice.picture(art, Vector2(SQUARE_SIDE * 0.72, SQUARE_SIDE * 0.72))
	if art.begins_with("fun/"):
		pic.texture = load("res://assets/ui/%s.png" % art)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(pic)
	button.resized.connect(func(): pic.position = (button.size - pic.size) / 2.0)
	button.pressed.connect(func():
		button.pivot_offset = button.size / 2.0
		button.scale = Vector2(0.9, 0.9)
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		on_press.call())
	return button


## A square under the stations drawn whole from Mr.Salmi's framed icon art.
func _ref_square_button(path: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(0, SQUARE_BUTTON)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var pic := TextureRect.new()
	pic.texture = load(path)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(pic)
	button.pressed.connect(func():
		button.pivot_offset = button.size / 2.0
		button.scale = Vector2(0.9, 0.9)
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		on_press.call())
	return button


## The reference's framed square (dark honey wood, cream inside), for a square
## whose picture is drawn on top: the tasks board and the compost bin.
func _ref_square_style(pressed := false) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = load(REF + "dock_square.png")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		b.set_texture_margin(side, 44)
		b.set_content_margin(side, 16)
	if pressed:
		b.modulate_color = Color(0.92, 0.88, 0.82)
	return b


## The shop's square under the stations: the striped shop awning.
func _shop_square() -> Button:
	var button := _square_button("button_market", func(): _go(_show_shop))
	button.name = "ShopSquare"
	return button


## The cream, honey-edged square behind the buttons under the stations: the
## user's wooden frame when it's there.
func _square_style(pressed := false) -> StyleBox:
	if ResourceLoader.exists("res://assets/ui/workshop/dock_button.png"):
		var frame := WSkin.box("dock_button", [56, 56, 56, 60], 10, 10)
		if pressed:
			frame.modulate_color = Color(0.92, 0.88, 0.82)
		return frame
	var style := UiKit.box(Color("f3dfb4") if pressed else Color("fff4dc"), 24, 0, 3, Color(HONEY, 0.9))
	style.shadow_color = Color(BROWN, 0.25)
	style.shadow_size = 0 if pressed else 4
	style.shadow_offset = Vector2(0, 4)
	return style


## A round honey-wood picture button (the market and the workshop).
func _round_button(art: String, on_press: Callable) -> TextureButton:
	var button := TextureButton.new()
	button.texture_normal = Juice.texture(art)
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	button.custom_minimum_size = Vector2(SIDE_BUTTON, SIDE_BUTTON - 6)
	button.pressed.connect(func():
		button.pivot_offset = button.size / 2.0
		button.scale = Vector2(0.85, 0.85)
		button.create_tween().tween_property(button, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		on_press.call())
	return button


## Golden late-morning light from the upper left, laid over the whole screen.
func _sunlight() -> Control:
	var light := ColorRect.new()
	light.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	light.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
render_mode blend_add;
void fragment() {
	float sun = smoothstep(1.0, 0.0, distance(UV * vec2(0.6, 1.0), vec2(0.0, 0.0)));
	COLOR = vec4(vec3(1.0, 0.78, 0.4) * sun * 0.10, 1.0);
}"""
	m.shader = sh
	light.material = m
	return light


func _build_toast() -> void:
	_toast = PanelContainer.new()
	var style := UiKit.box(Color(INK, 0.92), 30, 10, 4, UiKit.SUN)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		style.set_content_margin(side, 28)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, 16)
	_toast.add_theme_stylebox_override("panel", style)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.position.y = 380
	_toast_label = UiKit.label("", 32, Color.WHITE)
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast_label.custom_minimum_size = Vector2(760, 0)
	_toast.add_child(_toast_label)
	_toast.modulate.a = 0.0
	_toast.z_index = 60
	_toast.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			hide_toast())
	add_child(_toast)


# --- Keeping it up to date -------------------------------------------------

func _refresh() -> void:
	_refresh_top_bar()
	for event in _events:
		event.refresh()
	_refresh_events_tab()
	if is_instance_valid(_farm_cash_label):
		_farm_cash_label.text = str(GameState.cash)
	var wanted := GameState.wanted_ids()
	var helpful := GameState.order_steps()
	for cell in _cells:
		cell.refresh(wanted, helpful)
	for card in _cards:
		card.visible = card.seat < GameState.seats.size()
		if card.visible:
			card.refresh()
	_stall_dock.refresh()
	_grid.refresh()
	_bin.refresh()
	if _selected >= 0 and (not GameState.is_open(_selected) or GameState.board[_selected] == ""):
		_select(-1)
	elif _selected >= 0:
		_info.show_item(GameState.board[_selected])


## Selects a board cell: golden brackets on it and its details in the info strip.
func _select(index: int) -> void:
	if _selected >= 0 and _selected < _cells.size():
		_cells[_selected].set_selected(false)
	_selected = index
	if index >= 0 and GameState.board[index] != "":
		_cells[index].set_selected(true)
		_info.show_item(GameState.board[index])
	else:
		_selected = -1
		_info.show_item("")


## 1816 as "1,816", as in the reference top bar.
static func _grouped(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out


func _refresh_top_bar() -> void:
	_level_number.text = str(GameState.level)
	# Two digits fit the shield's face at full size; three get a little smaller
	_level_number.add_theme_font_size_override("font_size", 42 if GameState.level < 100 else 34)
	_level_number.visible = not GameState.at_max_level()   # the max-level crest shows without a number
	_refresh_level_badge()
	if ResourceLoader.exists(REF + "level_shield_wood.png"):
		# Mr.Salmi's wooden shield with leaves, the same at every level
		_level_badge.texture = load(REF + "level_shield_wood.png")
		_level_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_level_badge.size = BADGE_SIZE * 1.55
		_level_badge.position = (BADGE_SIZE - _level_badge.size) / 2.0 + Vector2(0, 2)
		for child in _badge_holder.get_children():
			if child is TextureRect and child != _level_badge:
				child.visible = false   # the shield art has its own leaves
		_level_number.visible = true
		_level_number.add_theme_color_override("font_outline_color", Color("5a3214"))
	if GameState.at_max_level():
		_xp_text.text = "MAX"
		_xp_bar.max_value = 1
		_xp_bar.value = 1
	else:
		_xp_text.text = "%d / %d XP" % [GameState.xp, GameState.xp_needed()]
		_xp_bar.max_value = GameState.xp_needed()
	if not GameState.at_max_level():
		_xp_bar.value = GameState.xp
	_coins_button.text = _grouped(GameState.coins)
	_energy_button.text = str(GameState.energy)
	# The refill timer sits in a small tag under the pill, so the pill never changes size
	var timer_text := ""
	if GameState.energy < GameState.energy_cap():
		var wait := GameState.seconds_to_next_energy()
		timer_text = "%d:%02d" % [wait / 60, wait % 60]
	if _energy_timer:
		_energy_timer.text = timer_text
		_energy_timer.visible = timer_text != ""
	_bolts_button.text = str(GameState.bolts)


## The level badge changes look at each milestone, from a wooden shield at
## level 1 to the golden crest at the max level (assets/ui/levels/badge_<n>.png,
## cut from source_sheets/ui_level_badges.jpg, plainest first).
const BADGE_SCALE := Vector2(0.88, 0.88)   # drawn a little smaller, as in the reference
const BADGE_SIZE := Vector2(112, 132)   # the shield of the level badge, drawn over the XP bar's left end
const BADGE_ART := 512.0                # the badge pictures are this square...
const BADGE_SHIELD := Vector2(292, 345) # ...with the plain shield this big in the middle
const BADGE_TIERS := [1, 3, 6, 10, 16, 25, 38, 55, 80, 115, 165, 250]
const BADGE_OUTLINES := [Color("5a3518"), Color("1f4f55"), Color("7a4a3a"), Color("8a5a00"), Color("1d3f80"),
		Color("1d3f80"), Color("2a2266"), Color("16653a"), Color("1f6b8a"), Color("7a1020"), Color("5a1f6b"), Color("8a5a00")]


static func badge_tier(at_level: int) -> int:
	var tier := 0
	for k in BADGE_TIERS.size():
		if at_level >= int(BADGE_TIERS[k]):
			tier = k
	return tier


func _refresh_level_badge() -> void:
	if _level_badge == null:
		return
	var tier := badge_tier(GameState.level)
	if tier == _badge_tier:
		return
	var first := _badge_tier < 0
	_badge_tier = tier
	var path := "res://assets/ui/levels/badge_%d.png" % (tier + 1)
	_level_badge.texture = load(path) if ResourceLoader.exists(path) else Juice.texture("level_shield")
	_level_number.add_theme_color_override("font_outline_color", BADGE_OUTLINES[tier])
	if not first:
		# A new milestone: the badge pops and sparkles
		_badge_holder.pivot_offset = _badge_holder.size / 2.0
		_badge_holder.scale = BADGE_SCALE * 1.5
		_badge_holder.create_tween().tween_property(_badge_holder, "scale", BADGE_SCALE, 0.5) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		Juice.sparkle_burst(_fx, _badge_holder.get_global_rect().get_center(), 14, 160.0, 60.0)


func show_toast(text: String) -> void:
	if _toast.modulate.a > 0.05 and _toast_label.text == text:
		return   # the same message is already up: tapping again doesn't restart it
	_toast.mouse_filter = Control.MOUSE_FILTER_STOP   # a tap on it closes it
	move_child(_toast, get_child_count() - 1)          # over any screen opened since, also for taps
	_toast_label.text = text
	_toast.reset_size()
	_toast.position.x = (size.x - _toast.size.x) / 2.0
	# Over an open window, the message sits low, so it doesn't cover the window's top
	_toast.position.y = 380.0 if _overlay == null else size.y - _toast.size.y - 24.0
	if _toast_tween:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	_toast.pivot_offset = _toast.size / 2.0
	_toast.scale = Vector2(0.8, 0.8)
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_interval(2.0)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func(): _toast.mouse_filter = Control.MOUSE_FILTER_IGNORE)


## Closes the message ribbon at once (a tap on it does this).
func hide_toast() -> void:
	if _toast_tween:
		_toast_tween.kill()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.12)


func _on_served(seat: int, coins: int, _xp: int) -> void:
	if seat >= _cards.size():
		return
	var card: Control = _cards[seat]
	card.celebrate()
	var at := card.get_global_rect().get_center()
	_say_yum(card, true)
	if coins > 0:   # a practice sale in the guide pays nothing
		_fly_coins(at, clampi(2 + coins / 8, 3, 8))


const YUM_WORDS := ["Yum!", "Delicious!", "Thank you!", "Lovely!", "So tasty!"]
const HALF_WORDS := ["Mmm!", "Nice!", "One more!"]

## A served customer says something happy in a cream speech bubble by their
## face, with a sparkle burst; it pops in, floats up a little and fades.
## `whole` is a finished order; a half-served double order gets a shorter word.
func _say_yum(card: Control, whole: bool) -> void:
	var words: Array = YUM_WORDS if whole else HALF_WORDS
	var bubble := Control.new()
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font_size := 40 if whole else 34
	var said: String = words[randi() % words.size()]
	var text := UiKit.label(said, font_size, BROWN)
	text.add_theme_font_override("font", UiKit.FONT_BOLD)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var words_size := UiKit.FONT_BOLD.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var box := Vector2(maxf(words_size.x + 48.0, 130.0), words_size.y + 24.0)
	text.position = Vector2.ZERO
	text.size = box
	bubble.size = box + Vector2(0, 26)
	bubble.draw.connect(func():
		var r := Rect2(Vector2.ZERO, box)
		var tail := PackedVector2Array([Vector2(30, box.y - 4), Vector2(62, box.y - 4), Vector2(18, box.y + 24)])
		var shadow := UiKit.box(Color(0, 0, 0, 0.18), 26)
		bubble.draw_style_box(shadow, Rect2(r.position + Vector2(0, 5), r.size))
		bubble.draw_colored_polygon(tail, BROWN)
		var face := UiKit.box(Color("fff7e6"), 26, 0, 4, BROWN)
		bubble.draw_style_box(face, r)
		bubble.draw_colored_polygon(PackedVector2Array([Vector2(34, box.y - 6), Vector2(57, box.y - 6), Vector2(24, box.y + 16)]), Color("fff7e6")))
	bubble.add_child(text)
	var mouth: Vector2 = card.mouth_point()
	bubble.position = mouth - Vector2(18, bubble.size.y)
	bubble.position.x = clampf(bubble.position.x, 8.0, size.x - box.x - 8.0)
	bubble.pivot_offset = Vector2(18, bubble.size.y)
	bubble.scale = Vector2(0.2, 0.2)
	_fx.add_child(bubble)
	Juice.sparkle_burst(_fx, card.order_centre(), 8 if whole else 5, 130.0, 56.0)
	var tween := bubble.create_tween()
	tween.tween_property(bubble, "scale", Vector2(1.1, 1.1), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(bubble, "scale", Vector2.ONE, 0.1)
	tween.tween_interval(0.7 if whole else 0.5)
	tween.tween_property(bubble, "position:y", bubble.position.y - 40.0, 0.35).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(bubble, "modulate:a", 0.0, 0.35)
	tween.tween_callback(bubble.queue_free)


## A customer left `seat`: the cards from there on slide in from the right, so
## the row looks as if everyone moved one place left.
func _shift_cards(seat: int) -> void:
	var step: float = _cards[0].size.x + float(_cards[0].get_parent().get_theme_constant("separation"))
	for card in _cards:
		if card.seat >= seat:
			card.slide_in(step, 0.04 * (card.seat - seat))


## A customer whose order is ready moved to the front: their card slides in
## from where they stood, the ones they passed step one place right, and the
## row scrolls back to its start so they're in view.
func _bring_card_forward(from: int) -> void:
	if _cards.is_empty():
		return
	var step: float = _cards[0].size.x + float(_cards[0].get_parent().get_theme_constant("separation"))
	var scroll := _customers_scroll()
	var front := 0
	while front < from and GameState.seat_ready(front):
		front += 1
	front = maxi(0, front - 1)
	for card in _cards:
		if card.seat == front:
			card.slide_in(step * (from - front))
		elif card.seat > front and card.seat <= from:
			card.slide_in(-step)
	if scroll and _row_zone == "orders":
		_row_slide_to(_orders_start(), 0.35)


# --- Effects ---------------------------------------------------------------

## Coins burst out of a point, hang for a moment, then arc to the coin counter,
## which bounces as they land.
func _fly_coins(from: Vector2, count: int) -> void:
	var target := _coins_button.get_global_rect().position + PILL_KNOB
	Juice.sparkle_burst(_fx, from, 6, 150.0, 70.0)
	for k in count:
		var coin := GlyphScript.new("coin", 64.0)
		var centre := from - coin.size / 2.0
		var start := centre + Vector2.RIGHT.rotated(TAU * k / count + randf() * 0.5) * randf_range(70, 140)
		var end := target - coin.size / 2.0
		var bend := (start + end) / 2.0 + Vector2(randf_range(-180, 180), -160)
		coin.position = centre
		coin.scale = Vector2.ZERO
		_fx.add_child(coin)
		var tween := coin.create_tween()
		tween.tween_property(coin, "scale", Vector2(1.15, 1.15), 0.14)
		tween.parallel().tween_property(coin, "position", start, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(coin, "scale", Vector2.ONE, 0.1)
		tween.tween_interval(0.08 + k * 0.05)
		tween.tween_method(func(t: float):
			coin.position = start.lerp(bend, t).lerp(bend.lerp(end, t), t), 0.0, 1.0, 0.55) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tween.tween_callback(func():
			coin.queue_free()
			_bump(_coins_button))


func _bump(control: Control) -> void:
	control.pivot_offset = control.size / 2.0
	control.scale = Vector2(1.14, 1.14)
	control.create_tween().tween_property(control, "scale", Vector2.ONE, 0.18)


func _float_text(text: String, at: Vector2, colour: Color, delay := 0.0) -> void:
	var label := UiKit.label(text, 52, colour, true)
	label.add_theme_color_override("font_color", colour)
	_fx.add_child(label)
	label.reset_size()
	label.position = at - label.size / 2.0
	label.modulate.a = 0.0
	var tween := label.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(label, "modulate:a", 1.0, 0.08)
	tween.parallel().tween_property(label, "position:y", label.position.y - 130, 0.9) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(label.queue_free)


## Confetti falls over the whole screen.
func _confetti() -> void:
	for k in 80:
		var bit := ColorRect.new()
		bit.color = UiKit.FESTIVE[k % UiKit.FESTIVE.size()]
		bit.size = Vector2(randf_range(14, 24), randf_range(22, 36))
		bit.pivot_offset = bit.size / 2.0
		bit.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bit.position = Vector2(randf() * size.x, randf_range(-300, -20))
		bit.rotation = randf() * TAU
		_fx.add_child(bit)
		var fall := randf_range(1.4, 2.4)
		var tween := bit.create_tween().set_parallel()
		tween.tween_property(bit, "position", bit.position + Vector2(randf_range(-160, 160), size.y + 400), fall) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(bit, "rotation", bit.rotation + randf_range(-9.0, 9.0), fall)
		tween.chain().tween_callback(bit.queue_free)


## First tap selects an item (details in the info strip); a second tap on it
## opens its full card.
func _on_cell_tapped(index: int) -> void:
	if GameState.is_open(index):
		if GameState.board[index] == "":
			_select(-1)
		elif _selected == index:
			_show_item(GameState.board[index])
		else:
			_select(index)
	elif GameState.cells_for_sale():
		_show_buy_cell()
	else:
		show_toast("Board cells go on sale at level %d." % int(GameState.rule("cells_for_sale_level", 5)))


# --- Panels ----------------------------------------------------------------

## Shows a panel over the screen, in the glossy look: a honey-wood frame round
## a cream card, the title on a red ribbon across its top edge and a round red
## X on its top-right corner. A tap outside it, or the X, closes it.
func _open_panel(title: String, body: Control) -> void:
	if _overlay == null:
		Sfx.play("swish")
	_close_panel(false)
	if not _navigating:
		_nav_stack.clear()
	_current_panel = _pending_panel
	_pending_panel = Callable()
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.z_index = 50   # over the bouncing badges and ready ticks
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.17, 0.08, 0.03, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and not event.pressed:
			_nav_stack.clear()
			_close_panel())
	_overlay.add_child(dim)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(centre)
	# A plain holder, so the ribbon and the X can stick out past the frame
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(holder)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	var frame := Juice.box("panel_frame", 100, 50)
	if ResourceLoader.exists(REF + "window_frame.png"):
		# Mr.Salmi's wooden window with gold corners and leaves
		frame.texture = load(REF + "window_frame.png")
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			frame.set_texture_margin(side, 124)
	frame.content_margin_left = 100    # inside the cream, clear of the wood
	frame.content_margin_right = 100
	frame.content_margin_top = 112       # room under the title ribbon
	frame.content_margin_bottom = 96
	if frame is StyleBoxTexture:
		frame.modulate_color = Color(1.1, 1.07, 1.03)   # the wood a touch lighter (Mr.Salmi, Dec 23)
	panel.add_theme_stylebox_override("panel", frame)
	holder.add_child(panel)
	# Red clips on the middle of each side, when the panel is tall enough
	var clips: Array = []
	for flip in ([] if ResourceLoader.exists(REF + "window_frame.png") else [false, true]):   # the reference frame has no clips
		var clip := Juice.picture("panel_clip", CLIP_SIZE)
		clip.flip_h = flip
		holder.add_child(clip)
		clips.append(clip)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 120)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_presses(body)
	scroll.add_child(body)
	panel.add_child(scroll)

	# Title on a glossy red ribbon across the top edge
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.add_theme_stylebox_override("panel", Juice.box("reward_banner", 86, 10))
	var heading := UiKit.label(title, 46, Color.WHITE, true)
	heading.add_theme_color_override("font_outline_color", Color("7a1a14"))
	heading.add_theme_color_override("font_shadow_color", Color(0.3, 0.05, 0.02, 0.5))
	if true:
		# Every window's title on the carved plaque, in capitals (Mr.Salmi's restyle)
		ribbon.add_theme_stylebox_override("panel", WSkin.plaque())
		heading.uppercase = true   # shown in capitals, the text stays as written
		heading.add_theme_font_override("font", WSkin.TITLE_FONT)
		heading.add_theme_font_size_override("font_size", 50 if title.length() <= 14 else (42 if title.length() <= 22 else 34))
		heading.add_theme_color_override("font_color", Color("fff3dc"))
		heading.add_theme_color_override("font_outline_color", Color("5a3214"))
		heading.add_theme_constant_override("outline_size", 8)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.offset_top = -4
	ribbon.add_child(heading)
	holder.add_child(ribbon)

	var close := TextureButton.new()
	close.texture_normal = load(REF + "close_red.png") if ResourceLoader.exists(REF + "close_red.png") else Juice.texture("button_close")
	close.ignore_texture_size = true
	close.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	close.size = Vector2(CLOSE_SIDE, CLOSE_SIDE)
	close.pressed.connect(func():
		_nav_stack.clear()
		_close_panel())
	close.button_down.connect(func():
		close.pivot_offset = close.size / 2.0
		close.scale = Vector2(0.88, 0.88))
	close.button_up.connect(func(): close.scale = Vector2.ONE)
	holder.add_child(close)
	if not _nav_stack.is_empty():
		# Back to the panel this one was opened from (an item, a dish, a station)
		var back := Button.new()
		back.name = "Back"
		UiKit.style_button(back, "blue", 30, 14)
		back.custom_minimum_size = Vector2(CLOSE_SIDE, CLOSE_SIDE - 12)
		var arrow := GlyphScript.new("back", 56.0, Color.WHITE)
		arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(arrow)
		back.resized.connect(func(): arrow.position = (back.size - arrow.size) / 2.0 - Vector2(0, 4))
		back.pressed.connect(_go_back)
		back.position = Vector2(-22, -30)
		holder.add_child(back)

	holder.modulate.a = 0.0
	get_tree().process_frame.connect(_fit_panel.bind(holder, panel, scroll, body, ribbon, close, clips), CONNECT_ONE_SHOT)


## Lets presses on a panel's cards, rows and pictures through to the scroll
## area, so a long panel scrolls with a finger drag. Buttons and slots that
## take taps still get them.
static func pass_presses(node: Node) -> void:
	if node is Control and not node is BaseButton and node.mouse_filter == Control.MOUSE_FILTER_STOP:
		node.mouse_filter = Control.MOUSE_FILTER_PASS
	for child in node.get_children():
		pass_presses(child)


## Sizes the scroll area to its content once the layout has run, places the
## ribbon and the X on the frame, then pops the panel in.
func _fit_panel(holder: Variant, panel: Variant, scroll: Variant, body: Variant, ribbon: Variant, close: Variant, clips: Array) -> void:
	if not is_instance_valid(holder) or not holder.is_inside_tree():
		return
	var room := int(size.y) - 640    # keeps the frame and its title plaque clear of the screen's edges
	scroll.custom_minimum_size.y = clampi(int(body.get_combined_minimum_size().y) + 10, 120, maxi(400, room))
	panel.reset_size()
	var panel_size: Vector2 = panel.get_combined_minimum_size()
	panel.size = panel_size
	holder.custom_minimum_size = panel_size
	var ribbon_size: Vector2 = ribbon.get_combined_minimum_size()
	ribbon_size.x = clampf(maxf(ribbon_size.x, 460.0), 0.0, panel_size.x - 2.0 * CLOSE_SIDE)
	ribbon.size = ribbon_size
	ribbon.position = Vector2((panel_size.x - ribbon_size.x) / 2.0, -ribbon_size.y / 2.0 + 18)
	if ribbon.get_theme_stylebox("panel") is StyleBoxTexture and (ribbon.get_theme_stylebox("panel") as StyleBoxTexture).texture_margin_top == 0:
		# The carved plaque: the title shrinks until it fits on the plank, the plaque
		# keeps its own height, and it sits over the window's top edge
		var heading: Label = ribbon.get_child(0)
		var title_room := panel_size.x - 2.0 * CLOSE_SIDE - 300.0
		var font_size := heading.get_theme_font_size("font_size")
		while font_size > 26 and heading.get_theme_font("font").get_string_size(heading.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > title_room:
			font_size -= 2
		heading.add_theme_font_size_override("font_size", font_size)
		var text_w := heading.get_theme_font("font").get_string_size(heading.text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		ribbon_size = Vector2(maxf(text_w + 340.0, 560.0), 182.0)
		ribbon.size = ribbon_size
		heading.custom_minimum_size.y = 182.0 - 24.0 - 96.0
		ribbon.position = Vector2((panel_size.x - ribbon_size.x) / 2.0, -96.0)
	close.position = Vector2(panel_size.x - CLOSE_SIDE + 22, -30)
	for k in clips.size():
		var clip: Control = clips[k]
		clip.visible = panel_size.y >= CLIP_SIZE.y + 260.0   # clear of the corner caps
		clip.position = Vector2(0.0 if k == 0 else panel_size.x - CLIP_SIZE.x, (panel_size.y - CLIP_SIZE.y) / 2.0)
	holder.pivot_offset = panel_size / 2.0
	holder.scale = Vector2(0.85, 0.85)
	var tween: Tween = holder.create_tween().set_parallel()
	tween.tween_property(holder, "modulate:a", 1.0, 0.15)
	tween.tween_property(holder, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Remembers how to rebuild the panel about to open, so a linked panel can
## come back to it.
func _remember(rebuild: Callable) -> void:
	_pending_panel = rebuild


## Opens a linked panel (a tap on an item, a dish or a station inside a panel),
## keeping the one open now to go back to.
func _go(open: Callable) -> void:
	if _overlay and _current_panel.is_valid():
		_nav_stack.append(_current_panel)
	_navigating = true
	open.call()
	_navigating = false


func _go_back() -> void:
	if _nav_stack.is_empty():
		_close_panel()
		return
	var previous: Callable = _nav_stack.pop_back()
	_navigating = true
	previous.call()
	_navigating = false


func _close_panel(show_next := true) -> void:
	if _overlay:
		_overlay.queue_free()
		_overlay = null
	if show_next and not _panel_queue.is_empty():
		var next: Callable = _panel_queue.pop_front()
		next.call()


func _label(text: String, font_size := 32, color := BROWN) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _title(text: String, font_size := 36, color := BROWN, wrap := true) -> Label:
	var label := _label(text, font_size, color)
	label.add_theme_font_override("font", UiKit.FONT_BOLD)
	if not wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
	return label


## A soft cream card with a honey edge, for one row or section of a panel.
func _card(content: Control, padding := 20) -> PanelContainer:
	var card := PanelContainer.new()
	var style := _indent_style()
	UiKit.margins(style, padding, padding * 0.8)
	card.add_theme_stylebox_override("panel", style)
	card.add_child(content)
	return card


## A box pressed into the panel: darker than the cream around it, with a
## shaded top edge and a light lip at the bottom.
func _indent_style() -> StyleBox:
	return WSkin.row_style(false)   # white rounded cards everywhere (Mr.Salmi's restyle)


## A small sunken slot for an item picture in a panel.
func _slot(id: String, side: int, dim := false) -> PanelContainer:
	var slot := PanelContainer.new()
	var style := UiKit.box(Color("f3e2bf"), 18, 0, 2, Color(HONEY, 0.6))
	UiKit.margins(style, 4, 4)
	slot.add_theme_stylebox_override("panel", style)
	var picture := _picture(id, side)
	if id != "":
		picture.material = Juice.shine_material()
	if dim:
		picture.modulate = Color(1, 1, 1, 0.4)
	slot.add_child(picture)
	return slot


## A slot for an item as far as the player knows it: its picture once found,
## a dark shape for the next one, a padlock for the rest.
func _seen_slot(id: String, side: int) -> PanelContainer:
	var token := Picto.seen(id)
	var slot := PanelContainer.new()
	var style := UiKit.box(Color("f3e2bf"), 18, 0, 2, Color(HONEY, 0.6))
	UiKit.margins(style, 4, 4)
	slot.add_theme_stylebox_override("panel", style)
	slot.add_child(Picto.make(token, float(side), BROWN))
	return slot


func _picture(id: String, side: int) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = GameData.texture(id) if id != "" else null
	picture.custom_minimum_size = Vector2(side, side)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return picture


func _show_item(id: String) -> void:
	_remember(func(): _show_item(id))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var photo := _picture(id, 260)
	photo.material = Juice.shine_material()
	var photo_card := _card(photo, 18)
	photo_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(photo_card)
	if GameData.is_item(id):
		# What two of it make, then the chain so far, where it is sold and
		# what it goes into
		var merge := Picto.merge(id)
		body.add_child(_card(Picto.row(merge, Picto.fit_side(merge, 780.0, 120.0), BROWN), 18))
		body.add_child(_section_title("Chain"))
		var chain: String = GameData.items[id]["chain"]
		var tiles: Array = []
		for other in GameData.chain_items[chain]:
			var state := GameState.seen_state(other)
			var tap := _link_to_item(other) if state == "found" and other != id else Callable()
			tiles.append(_link_tile(Picto.seen(other), tap, other == id))
		body.add_child(_tile_grid(tiles))
		var shop: String = GameData.chains[chain]["shop"]
		body.add_child(_section_title("Sold at"))
		var owned := GameState.placed_of(shop)
		var stall_tap := _link_to_stall(int(owned[0]["uid"])) if not owned.is_empty() else Callable()
		var stall_tile := _link_tile("stall:" + shop if not owned.is_empty() else "shadow:stall:" + shop, stall_tap)
		var stall_row := HBoxContainer.new()
		stall_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stall_row.add_theme_constant_override("separation", 20)
		stall_row.add_child(stall_tile)
		stall_row.add_child(_title(str(GameData.shops[shop]["name"]), 36, BROWN, false))
		body.add_child(stall_row)
	else:
		body.add_child(_section_title("How to make"))
		body.add_child(_how_to_make(id))
	_add_used_in(body, id)
	_open_panel(GameData.display_name(id), body)


## A dish or prep item's recipe: its ingredients as tiles (tap one to see
## it), then the station, the cooking time and the result.
func _how_to_make(id: String) -> Control:
	var r: Dictionary = GameData.entry(id)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 20)
	var counts := GameState.holdings()
	var tiles: Array = []
	for ingredient in r["ingredients"]:
		var tile := _link_tile(ingredient, _link_to_item(ingredient))
		if counts.get(ingredient, 0) > 0:
			var tick := GlyphScript.new("check", 46.0)
			tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var pic_side: Vector2 = tile.get_child(0).custom_minimum_size
			tick.position = Vector2(-16, pic_side.y - 30)
			tile.get_child(0).add_child(tick)
		tiles.append(tile)
	column.add_child(_tile_grid(tiles))
	var kind: String = r["machine"]
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 18)
	line.add_child(_link_tile("machine:%s:%d" % [kind, int(r["machine_level"])], _link_to_station(kind)))
	var timing := VBoxContainer.new()
	timing.alignment = BoxContainer.ALIGNMENT_CENTER
	timing.add_child(Picto.row(["clock", "t:" + GameState.time_text(GameData.recipe_seconds(id, 1))], 52.0, BROWN))
	timing.add_child(Picto.row([">"], 80.0, Color("4aa82a")))
	line.add_child(timing)
	var result := _link_tile(id, Callable(), true)
	line.add_child(result)
	column.add_child(_card(line, 20))
	if GameData.is_dish(id):
		column.add_child(Picto.row(["coin:%d" % int(r["price"])], 70.0, GOLD))
	return _card(column, 20)


## "Used in": the dishes and prep items the player knows that take `id`.
func _add_used_in(body: VBoxContainer, id: String) -> void:
	var tiles: Array = []
	for recipe_id in GameData.used_in(id):
		if GameState.recipe_known(GameData.entry(recipe_id)):
			tiles.append(_link_tile(recipe_id, _link_to_item(recipe_id)))
	if tiles.is_empty():
		return
	body.add_child(_section_title("Used in"))
	body.add_child(_tile_grid(tiles))


## A big square tile with a picture. With `on_tap`, a small blue "i" shows on
## its corner and a tap (not a scroll) opens what it links to.
func _link_tile(token: String, on_tap: Callable, highlight := false, side := TILE_SIDE) -> PanelContainer:
	var tile := PanelContainer.new()
	var style := UiKit.box(Color("fbf0da") if not highlight else Color("fff3c4"), 26, 0, 4 if highlight else 2,
			Color("e0a526") if highlight else Color(HONEY, 0.55))
	style.shadow_color = Color(BROWN, 0.18)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 3)
	UiKit.margins(style, 14, 14)
	tile.add_theme_stylebox_override("panel", style)
	tile.custom_minimum_size = Vector2(side, side)
	var pic := Picto.make(token, side - 52.0, BROWN)
	pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tile.add_child(pic)
	if on_tap.is_valid():
		var dot := Panel.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.add_theme_stylebox_override("panel", UiKit.box(Color("2f9be8"), 24, 0, 3, Color.WHITE))
		dot.size = Vector2(48, 48)
		var letter := UiKit.label("i", 32, Color.WHITE, true)
		letter.add_theme_color_override("font_outline_color", Color("15528a"))
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		letter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dot.add_child(letter)
		# On the picture, not the tile: the tile would stretch it over everything
		pic.add_child(dot)
		dot.position = Vector2(maxf(pic.custom_minimum_size.x, pic.size.x) - 22, -30)
		pic.resized.connect(func(): dot.position = Vector2(maxf(pic.custom_minimum_size.x, pic.size.x) - 22, -30))
		var pressed_at := [Vector2.INF]
		tile.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				if event.pressed:
					pressed_at[0] = event.global_position
				elif pressed_at[0] != Vector2.INF and event.global_position.distance_to(pressed_at[0]) < 24.0:
					pressed_at[0] = Vector2.INF
					on_tap.call())
	return tile


func _link_to_item(id: String) -> Callable:
	return func(): _go(func(): _show_item(id))


func _link_to_station(kind: String) -> Callable:
	return func(): _go(func(): _show_station(kind))


func _link_to_stall(uid: int) -> Callable:
	return func(): _go(func(): _show_shop_info(uid))


## Tiles in rows of four, centred.
func _tile_grid(tiles: Array, columns := 4) -> Control:
	var centre := CenterContainer.new()
	var grid := GridContainer.new()
	grid.columns = mini(columns, maxi(1, tiles.size()))
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	for tile in tiles:
		grid.add_child(tile)
	centre.add_child(grid)
	return centre


## A station by kind: the player's first one if they have it, otherwise its
## levels and what it makes.
func _show_station(kind: String) -> void:
	var owned := GameState.machines_of(kind)
	if not owned.is_empty():
		_show_machine(int(owned[0]["uid"]))
		return
	_remember(func(): _show_station(kind))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var head := Picto.make("station:" + kind, 180.0, BROWN)
	head.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(head)
	_add_station_book(body, kind, 0)
	_open_panel(str(GameData.machines[kind]["name"]), body)


## A station's levels (the ones reached, the next as a shadow, the rest
## locked) and what it makes (recipes the player knows; the rest locked).
func _add_station_book(body: VBoxContainer, kind: String, reached: int) -> void:
	body.add_child(_section_title("Levels"))
	var levels: Array = []
	for lv in range(1, GameData.max_machine_level() + 1):
		var token := "machine:%s:%d" % [kind, lv]
		if lv > reached + 1:
			token = "unknown"
		elif lv == reached + 1:
			token = "shadow:" + token
		levels.append(_link_tile(token, Callable(), lv == reached, 150.0))
	body.add_child(_tile_grid(levels, 5))
	body.add_child(_section_title("Use it to make"))
	var tiles: Array = []
	for recipe in GameData.recipes_for(kind):
		var rid: String = recipe["id"]
		if GameState.recipe_known(recipe):
			tiles.append(_link_tile(rid, _link_to_item(rid)))
		else:
			tiles.append(_link_tile("unknown", Callable()))
	body.add_child(_tile_grid(tiles))


## A machine opened: what is in it (tap one to put it back on the board), what
## it is doing, and its recipe book.
func _show_machine(uid: int) -> void:
	var m := GameState.machine(uid)
	if m.is_empty():
		return
	var kind: String = m["kind"]
	_remember(func(): _show_machine(uid))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	# The machine with its level, and how fast that level is
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 20)
	head.add_child(Picto.make("machine:%s:%d" % [kind, int(m["level"])], 170.0, BROWN))
	var speeds: Array = GameState.rule("machine_speed", [1.0])
	head.add_child(Picto.row(["clock", "t:x%s" % _speed_text(float(speeds[int(m["level"]) - 1]))], 60.0, BROWN))
	body.add_child(head)
	if GameState.machine_running(m) or GameState.machine_done(m):
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 18)
		var tokens: Array = Picto.recipe(m["recipe"], false, false)
		line.add_child(Picto.row(tokens, Picto.fit_side(tokens, 700.0, 100.0), BROWN))
		body.add_child(_card(line, 22))
		var action := Button.new()
		action.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if GameState.machine_done(m):
			action.text = "Collect"
			UiKit.style_button(action, "green", 34, 40)
			action.pressed.connect(func():
				GameState.machine_collect(uid)
				_close_panel())
		else:
			action.text = "Stop  " + GameState.time_text(GameState.machine_seconds_left(m))
			UiKit.style_button(action, "red", 34, 40)
			action.pressed.connect(func():
				GameState.machine_stop(uid)
				_show_machine(uid))
		if GameState.machine_running(m):
			var buttons := HBoxContainer.new()
			buttons.alignment = BoxContainer.ALIGNMENT_CENTER
			buttons.add_theme_constant_override("separation", 24)
			buttons.add_child(action)
			buttons.add_child(_speedup_button("timer", GameState.timers, "Finish now", func():
				if GameState.use_timer(uid):
					_close_panel()))
			body.add_child(buttons)
		else:
			body.add_child(action)
	else:
		# The ingredients in it, each with a put-back arrow, and empty slots
		var slots := HBoxContainer.new()
		slots.alignment = BoxContainer.ALIGNMENT_CENTER
		slots.add_theme_constant_override("separation", 18)
		var contents: Array = m["contents"]
		for k in maxi(2, contents.size() + (1 if contents.size() < 5 else 0)):
			var id: String = contents[k] if k < contents.size() else ""
			var slot := _slot(id, 120)
			if id != "":
				slot.mouse_filter = Control.MOUSE_FILTER_STOP
				var index := k
				slot.gui_input.connect(func(event: InputEvent):
					if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
						GameState.machine_take_back(uid, index)
						_show_machine(uid))
				var back := GlyphScript.new("back", 50.0, Color("1c7d75"))
				back.position = Vector2(80, -16)
				slot.get_child(0).add_child(back)
			slots.add_child(slot)
		body.add_child(_card(slots, 22))
		var ready := GameState.machine_ready_recipe(m)
		if not ready.is_empty():
			var start := Button.new()
			start.text = "Start  " + GameState.time_text(GameData.recipe_seconds(ready["id"], int(m["level"])))
			UiKit.style_button(start, "green", 34, 40)
			start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			start.pressed.connect(func():
				GameState.machine_start(uid)
				_close_panel())
			body.add_child(start)
	var best := 0
	for other in GameState.machines_of(kind):
		best = maxi(best, int(other["level"]))
	_add_station_book(body, kind, best)
	_open_panel(str(GameData.machines[kind]["name"]), body)


func _speed_text(speed: float) -> String:
	return str(speed).trim_suffix(".0")


## The recipe book, as a picture button.
func _book_button(on_press: Callable) -> Button:
	var recipes := Button.new()
	recipes.name = "Recipes"
	UiKit.style_button(recipes, "blue", 34, 30)
	recipes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	recipes.custom_minimum_size = Vector2(220, 110)
	var book := Juice.picture("recipe_book", Vector2(96, 96))
	book.set_anchors_preset(Control.PRESET_CENTER)
	book.offset_left = -48
	book.offset_right = 48
	book.offset_top = -56
	book.offset_bottom = 40
	recipes.add_child(book)
	recipes.pressed.connect(on_press)
	return recipes


## A machine's recipes: ingredients = result, with its price or time, or the
## lock: the level shield for the player level, the machine with a level on
## it for the machine level it needs.
func _show_recipes(kind: String, machine_level := 1) -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	for recipe in GameData.recipes_for(kind):
		var level_ok := GameState.recipe_unlocked(recipe)
		var machine_ok := machine_level >= int(recipe["machine_level"])
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var known := level_ok and machine_ok and GameState.recipe_known(recipe)
		var tokens: Array
		if known:
			tokens = Picto.recipe(recipe["id"], false, false)
		else:
			# Not reached yet: no pictures, only how many ingredients
			for k in recipe["ingredients"].size():
				if k > 0:
					tokens.append("+")
				tokens.append("unknown")
			tokens.append_array(["=", "unknown"])
		var line := Picto.row(tokens, Picto.fit_side(tokens, 760.0, 124.0), BROWN)
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(line)
		var tail_tokens: Array
		if not level_ok:
			tail_tokens = ["lock", "level:%d" % int(recipe["unlock_level"])]
		elif not machine_ok:
			tail_tokens = ["lock", "machine:%s:%d" % [kind, int(recipe["machine_level"])]]
		elif not known:
			tail_tokens = ["lock"]
		elif GameData.is_dish(recipe["id"]):
			tail_tokens = ["coin:%d" % int(recipe["price"])]
		else:
			tail_tokens = ["clock", "t:" + GameState.time_text(GameData.recipe_seconds(recipe["id"], machine_level))]
		var tail := Picto.row(tail_tokens, 76.0, GOLD)
		tail.alignment = BoxContainer.ALIGNMENT_END
		row.add_child(tail)
		body.add_child(_card(row, 18))
	_open_panel("Recipes", body)


## A stall's info (long press): its level, stock and refill time, what a tap
## costs, and every item of its two chains with the chance of each.
func _show_shop_info(uid: int) -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	var kind: String = s["kind"]
	_remember(func(): _show_shop_info(uid))
	var shop: Dictionary = GameData.shops[kind]
	var stall_level := int(s["level"])
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	var costs := VBoxContainer.new()
	costs.add_theme_constant_override("separation", 14)
	var tap_price := GameData.shop_tap_price(kind, stall_level)
	var tap_cost: Array = ["energy:1"] if tap_price == 0 else ["coin:%d" % tap_price, "energy:1"]
	costs.add_child(Picto.row(["stalllevel:%s:%d" % [kind, stall_level], "tap", "="] + tap_cost, 76.0, BROWN))
	costs.add_child(Picto.row(["t:%d/%d" % [int(s["stock"]), GameState.stall_stock_cap()], "clock", "t:%ds" % int(GameState.stall_refill_seconds(s)), ">", "t:+1"], 64.0, BROWN))
	costs.add_child(Picto.row(["clock", "t:%dh" % int(GameState.rule("free_tap_hours", 4)), ">", "tap", "=", "coin:0"], 64.0, BROWN))
	body.add_child(_card(costs))
	if int(s["stock"]) < GameState.stall_stock_cap():
		var refills := HBoxContainer.new()
		refills.alignment = BoxContainer.ALIGNMENT_CENTER
		refills.add_theme_constant_override("separation", 24)
		if GameState.small_restocks > 0:
			refills.add_child(_speedup_button("small_restock", GameState.small_restocks, "+%d" % GameState.small_restock_amount(), func():
				if GameState.use_small_restock(uid):
					_show_shop_info(uid)))
		refills.add_child(_speedup_button("restock", GameState.restocks, "Refill now", func():
			if GameState.use_restock(uid):
				_show_shop_info(uid)))
		body.add_child(refills)
	for side in [false, true]:
		var chain: String = shop["side_chain" if side else "main_chain"]
		var share := GameData.side_share() if side else 1.0 - GameData.side_share()
		var odds := GameData.drop_odds(chain, stall_level, side)
		var row := HFlowContainer.new()
		row.alignment = FlowContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("h_separation", 12)
		row.add_theme_constant_override("v_separation", 12)
		var list: Array = GameData.chain_items[chain]
		for k in list.size():
			var part := VBoxContainer.new()
			part.add_theme_constant_override("separation", 2)
			var chance := float(odds[k]) * share
			var item: String = list[k]
			var tap := _link_to_item(item) if GameState.seen_state(item) == "found" else Callable()
			part.add_child(_link_tile(Picto.seen(item), tap))
			var mark := _title("%d%%" % maxi(1, int(round(chance * 100.0))) if chance > 0.0 else " ", 30, GOLD, false)
			mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			part.add_child(mark)
			row.add_child(part)
		body.add_child(_card(row))
	_open_panel(str(shop["name"]), body)


# --- The workshop's inventory ------------------------------------------------------

## The workshop's Inventory tab: stored stations, each with a button to put it
## back on the grid.
func _workshop_inventory(body: VBoxContainer) -> void:
	# Every stall in the market: a tap opens its menu (restock, upgrade, what it sells)
	var placed: Array = GameState.placed_stalls()
	if not placed.is_empty():
		body.add_child(_section_title("Your stalls"))
		var open_cards: Array = []
		for s in placed:
			open_cards.append(_inventory_card("stalllevel:%s:%d" % [s["kind"], int(s["level"])],
					str(GameData.shops[s["kind"]]["name"]), "Open", _show_shop_info.bind(int(s["uid"])), "OpenStall"))
		body.add_child(_tile_grid(open_cards, 3))
	var waiting: Array = GameState.stored_stalls()
	if not waiting.is_empty():
		body.add_child(_section_title("Stalls to place"))
		var stall_cards: Array = []
		for s in waiting:
			var column := VBoxContainer.new()
			column.add_theme_constant_override("separation", 8)
			var pic := Picto.row(["stalllevel:%s:%d" % [s["kind"], int(s["level"])]], 110.0, BROWN)
			pic.custom_minimum_size = Vector2(0, 120)
			column.add_child(pic)
			column.add_child(_inventory_name(str(GameData.shops[s["kind"]]["name"])))
			var uid := int(s["uid"])
			var place := _merge_button(func():
				GameState.place_stall(uid)
				_rebuild_workshop(), "Place")
			place.disabled = GameState.free_spots(str(s["kind"])) <= 0
			place.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			column.add_child(place)
			stall_cards.append(_card(column, 18))
		body.add_child(_tile_grid(stall_cards, 3))
		body.add_child(_section_title("Stations"))
	var stored: Array = GameState.stored_machines()
	if stored.is_empty():
		var hint := _title("Hold a station and drop it on the workshop button to store it here.", 32, BROWN, true)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.custom_minimum_size = Vector2(PANEL_WIDTH - 260, 0)
		body.add_child(_card(hint))
		return
	var cards: Array = []
	for m in stored:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		var pic := Picto.row(["machine:%s:%d" % [m["kind"], int(m["level"])]], 110.0, BROWN)
		pic.custom_minimum_size = Vector2(0, 120)
		column.add_child(pic)
		column.add_child(_inventory_name(str(GameData.machines[m["kind"]]["name"])))
		var uid := int(m["uid"])
		var place := _merge_button(func():
			GameState.place_machine(uid)
			_rebuild_workshop(), "Place")
		place.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(place)
		cards.append(_card(column, 18))
	body.add_child(_tile_grid(cards, 3))


## A card's name in the inventory: fixed width, wraps instead of widening the window.
func _inventory_name(text: String) -> Label:
	var name := _title(text, 26, BROWN, true)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.custom_minimum_size = Vector2(INVENTORY_CARD, 0)
	return name


## One inventory card: picture, name and a button.
func _inventory_card(picture: String, text: String, label: String, on_press: Callable, button_name := "") -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	var pic := Picto.row([picture], 110.0, BROWN)
	pic.custom_minimum_size = Vector2(0, 120)
	column.add_child(pic)
	column.add_child(_inventory_name(text))
	var button := _merge_button(on_press, label)
	if button_name != "":
		button.name = button_name
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(button)
	return _card(column, 14)


const INVENTORY_CARD := 190.0


# --- The local market ------------------------------------------------------------

## The local market: every stall placed in the dock stands on a spot here, in
## its kind's area. Each area opens with its stall kind and starts with a few
## spots; coins upgrade it for one more spot and a nicer look. Stalls without a
## spot wait in storage. Tap a stall to move it to storage.
func _show_local_market(celebrate := "") -> void:
	GameState.catch_up()
	_nav_stack.clear()
	_close_panel(false)
	if is_instance_valid(_market_screen):
		_market_screen.queue_free()
	var screen := MarketScreenScript.new()
	screen.name = "MarketSquare"
	screen.fresh = _market_fresh.duplicate()
	_market_fresh = []
	add_child(screen)
	_market_screen = screen
	_hide_game_under(screen)
	if celebrate != "":
		screen.rebuild(celebrate)


# --- The farm ------------------------------------------------------------------

## The farm's small panel: its cash, and the way to the farm map (or when the farm opens).
func _show_farm() -> void:
	GameState.catch_up()
	_remember(func(): _show_farm())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UiKit.margins(UiKit.box(Color("e3f2d6"), 30, 0, 3, Color("6aa843")), 22, 10))
	var cash_row := HBoxContainer.new()
	cash_row.add_theme_constant_override("separation", 10)
	cash_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cash_row.add_child(FarmLandScript.CashNote.new(40.0))
	_farm_cash_label = _title(str(GameState.cash), 38, Color("2f6b2f"), false)
	_farm_cash_label.name = "CashLabel"
	cash_row.add_child(_farm_cash_label)
	pill.add_child(cash_row)
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	top.add_child(pill)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(gap)
	if GameState.farm_open():
		var map := _merge_button(func(): _open_farm_map(), "Map")
		map.name = "MapButton"
		top.add_child(map)
	body.add_child(top)
	if not GameState.farm_open():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 20)
		row.add_child(_title("Farm", 36, SOFT, false))
		row.add_child(Picto.row(["lock", "level:%d" % int(GameState.rule("farm_unlock_level", 3))], 64.0, SOFT))
		body.add_child(_card(row, 24))
	_open_panel("Farm", body)


func _rebuild_farm() -> void:
	var scroll := _panel_scroll()
	var at := scroll.scroll_vertical if scroll else 0
	_show_farm()
	_restore_scroll(at)


## A glossy green button showing a price in farm cash.
func _cash_button(price: int, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = str(price)
	UiKit.style_button(button, "green", 38, 30)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.get_theme_stylebox(state).content_margin_left = 86
	button.custom_minimum_size = Vector2(210, 102)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var note := FarmLandScript.CashNote.new(44.0)
	button.add_child(note)
	button.resized.connect(func(): note.position = Vector2(18, (button.size.y - UiKit.BUTTON_LIP - note.size.y) / 2.0 - 6.0))
	button.disabled = GameState.cash < price
	button.pressed.connect(on_press)
	return button


# --- World renovations -----------------------------------------------------------

## The world: restaurants to renovate with coins, one after another.
func _show_world() -> void:
	_remember(func(): _show_world())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	for id in GameState.restaurant_ids():
		body.add_child(_restaurant_card(id))
	_open_panel("World", body)


func _restaurant_card(id: String) -> Control:
	var data := GameState.restaurant_data(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var pic := TextureRect.new()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(170, 170)
	var outside := "res://assets/%s.png" % str(data.get("outside", ""))
	pic.texture = load(outside) if ResourceLoader.exists(outside) else null
	var open := GameState.restaurant_open(id)
	if not open and not GameState.restaurant_finished(id):
		pic.modulate = Color(0.2, 0.16, 0.12, 0.6)
	if pic.texture == null:
		var stand_in := ColorRect.new()
		stand_in.color = Color("d9b98c") if open else Color(0.3, 0.25, 0.2, 0.4)
		stand_in.custom_minimum_size = Vector2(170, 170)
		row.add_child(stand_in)
	else:
		row.add_child(pic)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 8)
	info.add_child(_title(str(data["name"]), 36, BROWN, false))
	var steps := GameState.restaurant_steps(id)
	if GameState.restaurant_finished(id):
		info.add_child(Picto.row(["check", "t:%d/%d" % [steps.size(), steps.size()]], 52.0, Color("2f6b2f")))
	elif open:
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(300, 26)
		bar.max_value = steps.size()
		bar.value = GameState.steps_done(id)
		info.add_child(bar)
		info.add_child(_title("%d/%d" % [GameState.steps_done(id), steps.size()], 30, SOFT, false))
	elif steps.is_empty():
		info.add_child(_title("Coming soon", 30, SOFT, false))
	else:
		info.add_child(Picto.row(["lock", "level:%d" % int(data.get("unlock_level", 1))], 56.0, SOFT))
	row.add_child(info)
	if open or GameState.restaurant_finished(id):
		var go := _merge_button(func(): _open_renovation(id), "Open")
		go.name = "Open_" + id
		row.add_child(go)
	return _card(row, 20)


var _renovation: Control   # the renovation screen while it is open
var _farm_map: Control     # the farm map while it is open


## The farm map on its own screen. Before the farm opens, the farm panel shows when it does.
func _open_farm_map() -> void:
	if not GameState.farm_open():
		_show_farm()
		return
	GameState.catch_up()
	_nav_stack.clear()
	_close_panel(false)
	if is_instance_valid(_farm_map):
		_farm_map.queue_free()
	var screen := FarmMapScript.new()
	screen.name = "FarmMap"
	add_child(screen)
	_farm_map = screen
	_hide_game_under(screen)
	if GameState.guide_done and not GameState.lesson_done("first_harvest"):
		# The first visit: the first-harvest lesson walks through one crop
		var lesson := FarmLessonScript.new()
		lesson.screen = screen
		screen.add_child(lesson)


## Hides the kitchen under a screen that covers it, so the phone doesn't draw both;
## the toast stays, raised over the screen. Everything comes back when the last
## covering screen closes.
var _covers := 0
var _cover_hidden: Array = []


func _hide_game_under(screen: Control) -> void:
	if _covers == 0:
		_cover_hidden = []
		for child in get_children():
			if child == screen or child == _toast or not child is CanvasItem or not child.visible:
				continue
			if child == _farm_map or child == _renovation or child == _market_screen:
				continue
			child.visible = false
			_cover_hidden.append(child)
		_toast.z_index = 70
	_covers += 1
	screen.tree_exiting.connect(func():
		_covers -= 1
		if _covers == 0:
			for child in _cover_hidden:
				if is_instance_valid(child):
					child.visible = true
			_cover_hidden = []
			_toast.z_index = 60)


## A restaurant's renovation on its own screen, over the whole game. Back
## returns to the world list.
func _open_renovation(id: String) -> void:
	_nav_stack.clear()
	_close_panel(false)
	if is_instance_valid(_renovation):
		_renovation.queue_free()
	var screen := RenovationScreenScript.new()
	screen.name = "Renovation"
	screen.setup(id)
	screen.closed.connect(func(): _show_world())
	add_child(screen)
	_renovation = screen
	_hide_game_under(screen)


# --- The shop ------------------------------------------------------------------

## The shop: energy, board cells and station grid pages; wood planks and
## machines' first parts for coins; stall frames, machines' second parts and
## ready-built stalls and machines for bolts.
func _show_shop() -> void:
	GameState.catch_up()
	_remember(func(): _show_shop())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var cards: Array = []
	var pack_price := GameState.energy_pack_price()
	cards.append(_store_row(["energy:+%d" % GameState.energy_pack_amount()],
			[], pack_price, func(): GameState.buy_energy_pack(), true, "Energy"))
	if GameState.cells_for_sale():
		cards.append(_store_row(["tile"], ["lock", "t:x%d" % GameState.locked_cells_left()],
				int(GameState.rule("cell_price", 100)), func(): GameState.buy_cell(), false, "Board cell"))
	elif GameState.locked_cells_left() > 0:
		cards.append(_locked_card(["tile"], int(GameState.rule("cells_for_sale_level", 5)), "Board cell"))
	if GameState.page_price() >= 0:
		cards.append(_store_row(["grid"], ["t:%d/%d" % [GameState.pages, GameState.rule("grid_page_prices", []).size()]],
				GameState.page_price(), func(): GameState.buy_page(), false, "Station page"))
	body.add_child(_tile_grid(cards, 3))
	body.add_child(_section_title("Speed-ups"))
	cards = []
	cards.append(_store_row(["timer"], ["t:x%d" % GameState.timers], GameState.timer_price(),
			func(): GameState.buy_timer(), true, "Kitchen timer"))
	cards.append(_store_row(["restock"], ["t:x%d" % GameState.restocks], GameState.restock_price(),
			func(): GameState.buy_restock(), true, "Restock crate"))
	body.add_child(_tile_grid(cards, 3))
	body.add_child(_section_title("Stalls"))
	cards = []
	cards.append(_store_row([GameData.PLANKS], ["t:x%d" % GameState.part_count(GameData.PLANKS)],
			GameState.plank_price(), func(): GameState.buy_plank(), false, "Wood planks"))
	cards.append(_store_row([GameData.FRAME], ["t:x%d" % GameState.part_count(GameData.FRAME)],
			int(GameState.rule("frame_bolts", 3)), func(): GameState.buy_frame(), true, "Stall frame"))
	for kind in GameData.shop_order:
		if GameState.stall_kind_unlocked(kind):
			cards.append(_store_row(["stalllevel:%s:1" % kind], ["t:x%d" % GameState.stalls_of(kind).size()],
					int(GameState.rule("ready_stall_bolts", 5)), func(): GameState.buy_ready_stall(kind), true,
					str(GameData.shops[kind]["name"])))
	body.add_child(_tile_grid(cards, 3))
	body.add_child(_section_title("Stations"))
	cards = []
	for kind in GameData.machine_order:
		var machine: Dictionary = GameData.machines[kind]
		if not GameState.machine_kind_unlocked(kind):
			cards.append(_locked_card(["shadow:station:" + kind], int(machine["unlock_level"]), "?"))
			break   # only the next station to unlock is shown, as a shadow
		var first := GameData.machine_part(kind, 1)
		var second := GameData.machine_part(kind, 2)
		cards.append(_store_row([first], ["t:x%d" % GameState.part_count(first), ">", "station:" + kind],
				GameState.part_price(kind), func(): GameState.buy_part(kind), false, GameData.display_name(first)))
		cards.append(_store_row([second], ["t:x%d" % GameState.part_count(second), ">", "station:" + kind],
				int(machine["parts"][1]["bolts"]), func(): GameState.buy_second_part(kind), true, GameData.display_name(second)))
		cards.append(_store_row(["machine:%s:1" % kind], ["t:x%d" % GameState.machines_of(kind).size()],
				int(machine["ready_bolts"]), func(): GameState.buy_ready_machine(kind), true, str(machine["name"])))
	body.add_child(_tile_grid(cards, 3))
	_open_panel("Shop", body)


## A shop card for something not open yet: its shadow and the level it opens.
func _locked_card(what: Array, at_level: int, name: String) -> Control:
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(MARKET_CARD.x - 36, MARKET_CARD.y - 30)
	column.add_child(Picto.row(what, 120.0, BROWN))
	column.add_child(_title(name, 30, SOFT, false))
	column.add_child(Picto.row(["lock", "level:%d" % at_level], 64.0, SOFT))
	for label in column.find_children("*", "Label", true, false):
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return _card(column, 18)


## The store from before the shop; the coins and energy pills open the shop.
func _show_store() -> void:
	_show_shop()


func _section_title(text: String) -> Control:
	return WSkin.heading(text)   # capitals between leaf lines (Mr.Salmi's restyle)


## A shop card: the picture, its name, how many you have, and the price
## button that buys one.
func _store_row(what: Array, detail: Array, price: int, buy: Callable, bolts := false, name := "") -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.custom_minimum_size = Vector2(MARKET_CARD.x - 36, MARKET_CARD.y - 30)
	var pic := Picto.row(what, 120.0, BROWN)
	pic.custom_minimum_size = Vector2(0, 132)
	column.add_child(pic)
	if name != "":
		var title := _title(name, 30, BROWN, true)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.custom_minimum_size = Vector2(MARKET_CARD.x - 40, 0)
		column.add_child(title)
	var small := Picto.row(detail, 46.0, SOFT)
	small.modulate = Color(1, 1, 1, 0.8)
	column.add_child(small)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(spacer)
	var on_press := func():
		if not bolts and GameState.spend_leaves_short(price):
			_confirm_spend(price, func():
				buy.call()
				_show_shop())
			return
		buy.call()
		var scroll := _panel_scroll()
		var at := scroll.scroll_vertical if scroll else 0
		_show_shop()
		_restore_scroll(at)
	var button := _bolt_button(price, on_press) if bolts else _price_button(price, on_press)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(button)
	return _card(column, 18)


## The open panel's scroll area, to keep its place when the panel is rebuilt.
func _panel_scroll() -> ScrollContainer:
	if _overlay == null:
		return null
	var found := _overlay.find_children("*", "ScrollContainer", true, false)
	return found[0] if not found.is_empty() else null


func _restore_scroll(at: int) -> void:
	get_tree().process_frame.connect(func():
		get_tree().process_frame.connect(func():
			var scroll := _panel_scroll()
			if scroll:
				scroll.scroll_vertical = at, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


## A glossy green button showing a price with a coin.
func _price_button(price: int, on_press: Callable) -> Button:
	return _cost_button(price, "coin", GameState.coins >= price, on_press)


## A glossy blue button showing a price in bolts.
func _bolt_button(price: int, on_press: Callable) -> Button:
	return _cost_button(price, "bolt", GameState.bolts >= price, on_press)


func _cost_button(price: int, icon: String, affordable: bool, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = str(price)
	UiKit.style_button(button, "green" if icon == "coin" else "blue", 38, 30)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		button.get_theme_stylebox(state).content_margin_left = 76
	button.custom_minimum_size = Vector2(210, 102)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var glyph := GlyphScript.new(icon, 60.0)
	button.add_child(glyph)
	button.resized.connect(func(): glyph.position = Vector2(16, (button.size.y - UiKit.BUTTON_LIP - glyph.size.y) / 2.0))
	button.disabled = not affordable
	button.pressed.connect(on_press)
	return button


# --- The workshop ------------------------------------------------------------------

## The workshop: every stall and station the player owns, grouped by kind
## and level, with the parts that build them. Two of the same make the next
## one up, with a button for each pair. Two tabs: stalls and stations.
func _show_workshop(tab := "") -> void:
	if tab != "":
		_workshop_tab = tab
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 16)
	for t in [["stalls", "Stalls"], ["machines", "Stations"], ["inventory", "Inventory"]]:
		var b := Button.new()
		b.text = t[1]
		WSkin.tab(b, t[0], _workshop_tab == t[0])
		var id: String = t[0]
		b.pressed.connect(func(): _rebuild_workshop(id))
		tabs.add_child(b)
	body.add_child(tabs)
	if _workshop_tab == "stalls":
		_workshop_stalls(body)
	elif _workshop_tab == "inventory":
		_workshop_inventory(body)
	else:
		_workshop_machines(body)
	_open_panel("Workshop", body)


func _rebuild_workshop(tab := "") -> void:
	var scroll := _panel_scroll()
	var at := scroll.scroll_vertical if scroll and tab == "" else 0
	_show_workshop(tab)
	_restore_scroll(at)


## One row of the workshop: a picture, its name and a line of pictures under
## the name (what it makes), and a button on the right.
func _workshop_row(picture: Array, name: String, hint: Array, button: Control = null) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var pic := Picto.row(picture, 100.0, BROWN)
	pic.custom_minimum_size = Vector2(124, 0)
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 2)
	info.add_child(_title(name, 34, BROWN, false))
	if not hint.is_empty():
		var line := Picto.row(hint, 56.0, SOFT)
		line.alignment = BoxContainer.ALIGNMENT_BEGIN
		info.add_child(line)
	row.add_child(info)
	if button:
		row.add_child(button)
	return _card(row, 16)


func _workshop_stalls(body: VBoxContainer) -> void:
	# Building a new stall: planks make a frame, two frames make a stall
	var planks := GameState.part_count(GameData.PLANKS)
	var frames := GameState.part_count(GameData.FRAME)
	var build_box := VBoxContainer.new()
	build_box.add_theme_constant_override("separation", 14)
	var recipe := HBoxContainer.new()
	recipe.alignment = BoxContainer.ALIGNMENT_CENTER
	recipe.add_theme_constant_override("separation", 6)
	for piece in ["planks", "+", "planks", ">", "frame", "+", "frame", ">", "stall"]:
		if piece == ">":
			# A drawn arrow: the web build has no arrow character in its fonts
			var arrow: Control = WSkin.icon("arrow", 40.0) if WSkin.find("arrow") else GlyphScript.new("arrow", 40.0, WSkin.INK)
			arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			recipe.add_child(arrow)
		elif piece == "+" and WSkin.find("plus"):
			recipe.add_child(WSkin.icon("plus", 40.0))
		elif piece == "+":
			var sign := WSkin.title("+", 40, WSkin.INK)
			sign.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			recipe.add_child(sign)
		else:
			recipe.add_child(WSkin.icon(piece, 84.0))
	build_box.add_child(recipe)
	var have := WSkin.text("Own: %d Planks • %d Frames" % [planks, frames], 35, Color("8a7a6a"), true)
	have.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	build_box.add_child(have)
	var build_buttons := HBoxContainer.new()
	build_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	build_buttons.add_theme_constant_override("separation", 22)
	var make_frame := _ws_button(func():
		GameState.merge_parts(GameData.PLANKS)
		_rebuild_workshop(), "Make Frame", "blue", "planks")
	make_frame.name = "MakeFrame"
	make_frame.disabled = planks < 2
	build_buttons.add_child(make_frame)
	var build := _ws_button(func(): _choose_stall_kind(), "Build Stall", "green", "stall")
	build.name = "BuildStall"
	build.disabled = frames < 2
	build_buttons.add_child(build)
	build_box.add_child(build_buttons)
	body.add_child(WSkin.section("Build a new stall", [build_box]))
	# Your stalls: one row per kind, the ones ready to upgrade first
	var ready: Array = []
	var waiting: Array = []
	for kind in GameData.shop_order:
		if GameState.stalls_of(kind).is_empty():
			continue
		if _stall_upgrade_level(kind) > 0:
			ready.append(kind)
		else:
			waiting.append(kind)
	var rows: Array = []
	for kind in ready + waiting:
		rows.append(_stall_card(kind))
	if not rows.is_empty():
		body.add_child(WSkin.section("Upgrade stalls", rows))


## The lowest level of a stall kind with two stalls that can join now, or 0.
func _stall_upgrade_level(kind: String) -> int:
	var seen := {}
	for st in GameState.stalls_of(kind):
		seen[int(st["level"])] = true
	var keys := seen.keys()
	keys.sort()
	for lv in keys:
		if not GameState.stall_pair(kind, lv).is_empty():
			return lv
	return 0


func _level_ribbon(lv: int, side := 56.0) -> Control:
	return WSkin.level_badge(lv, side)


## One stall kind in the workshop, as one white card: the stall with a medal of
## its best level and its name, then an Upgrade button and the level it makes,
## or why it can't upgrade yet. A stall that can upgrade shows what upgrading
## gives on a pill; a stall above level 1 offers to go down a level.
func _stall_card(kind: String) -> Control:
	var owned := GameState.stalls_of(kind)
	var levels := {}
	for st in owned:
		levels[int(st["level"])] = levels.get(int(st["level"]), 0) + 1
	var keys := levels.keys()
	keys.sort()
	var top_lv: int = keys[-1]
	var upgrade_lv := _stall_upgrade_level(kind)
	var locked_lv := 0
	for lv in keys:
		if levels[lv] >= 2 and GameState.stall_level_opens(lv + 1) > 0:
			locked_lv = lv
			break
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	# The stall with its best level on a medal
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(128, 116)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(Picto.make("stall:" + kind, 112.0, BROWN))
	var medal := _level_ribbon(top_lv, 60.0)
	medal.position = Vector2(70, 52)
	pic.add_child(medal)
	row.add_child(pic)
	var name_box := VBoxContainer.new()
	name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_box.alignment = BoxContainer.ALIGNMENT_CENTER
	name_box.add_theme_constant_override("separation", 2)
	var title := WSkin.title(str(GameData.shops[kind]["name"]).capitalize(), 48, Color("4a2c1a"))
	title.add_theme_font_override("font", WSkin.text_font())
	name_box.add_child(title)
	if false:
		# (the reference shows no count line under the name)
		var counts: Array = []
		for lv in keys:
			counts.append("Lv. %d x%d" % [lv, levels[lv]])
		name_box.add_child(WSkin.text(" • ".join(counts), 24))
	row.add_child(name_box)
	if upgrade_lv > 0:
		var pair := GameState.stall_pair(kind, upgrade_lv)
		var button := _ws_button(func():
			GameState.merge_stalls(pair[0], pair[1])
			_rebuild_workshop(), "Upgrade", "green", "upgrade")
		button.name = "Upgrade_" + kind
		row.add_child(button)
		var to := WSkin.title("Lv. %d" % (upgrade_lv + 1), 40, Color("4a2c1a"))
		to.add_theme_font_override("font", WSkin.text_font())
		to.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(to)
	elif locked_lv > 0:
		row.add_child(WSkin.tag("Opens at Lv. %d" % GameState.stall_level_opens(locked_lv + 1)))
		row.add_child(WSkin.icon("lock", 46.0))
	elif top_lv < GameData.max_stall_level():
		row.add_child(WSkin.tag("Needs 2 alike"))
		row.add_child(WSkin.icon("lock", 46.0))
	else:
		row.add_child(WSkin.tag("Top level"))
	box.add_child(row)
	if upgrade_lv > 0:
		var to_lv := upgrade_lv + 1
		box.add_child(WSkin.stat_pill([
				["timer", "%ds (was %ds)" % [int(GameData.stall_refill_seconds(to_lv)), int(GameData.stall_refill_seconds(upgrade_lv))]],
				["coin", "%d coins" % GameData.shop_tap_price(kind, to_lv) if GameData.shop_tap_price(kind, to_lv) != 1 else "1 coin"],
				["star", "Better drops"]]))
	if top_lv > 1:
		var one: Dictionary = owned.filter(func(st): return int(st["level"]) == top_lv)[0]
		var down := Button.new()
		down.name = "LevelDown_" + kind
		down.text = "Downgrade to Lv. %d" % (top_lv - 1)
		var down_arrow: Control = WSkin.icon("down_arrow", 30.0) if WSkin.find("down_arrow") else GlyphScript.new("down", 30.0, WSkin.SOFT_INK)
		down_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		down.add_child(down_arrow)
		down.add_theme_constant_override("h_separation", 0)
		var flat := StyleBoxEmpty.new()
		flat.content_margin_left = 40
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			down.add_theme_stylebox_override(st, flat)
		down.resized.connect(func(): down_arrow.position = Vector2(4, (down.size.y - 30.0) / 2.0))
		down.flat = true
		down.add_theme_font_override("font", WSkin.REGULAR_FONT)
		down.add_theme_font_size_override("font_size", 34)
		down.add_theme_constant_override("outline_size", 0)
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			down.add_theme_color_override(st, Color("8a7a6a"))
		down.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		down.pressed.connect(func(): _confirm_level_down(int(one["uid"])))
		box.add_child(down)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", WSkin.row_style(upgrade_lv > 0))
	card.add_child(box)
	return card


## Asks before taking a stall down a level, saying what is lost.
func _confirm_level_down(uid: int) -> void:
	var s := GameState.stall(uid)
	if s.is_empty():
		return
	var kind: String = s["kind"]
	var lv := int(s["level"])
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var pics := HBoxContainer.new()
	pics.alignment = BoxContainer.ALIGNMENT_CENTER
	pics.add_theme_constant_override("separation", 18)
	for step in [lv, -1, lv - 1]:
		if step < 0:
			pics.add_child(WSkin.icon("level_down", 84.0))
			continue
		var pic := Control.new()
		pic.custom_minimum_size = Vector2(130, 120)
		pic.add_child(Picto.make("stall:" + kind, 110.0, BROWN))
		var badge := WSkin.level_badge(step, 62.0)
		badge.position = Vector2(76, 58)
		pic.add_child(badge)
		pics.add_child(pic)
	body.add_child(pics)
	var free_note := " Level 1 fruit and vegetable stalls tap for free." if lv - 1 == 1 and kind in GameState.rule("free_tap_stalls", []) else ""
	var words := WSkin.text("Your level %d %s becomes level %d. The level %d stall that went into it is gone for good, and you can't undo this. It costs no coins.%s" % [
			lv, str(GameData.shops[kind]["name"]).to_lower(), lv - 1, lv - 1, free_note], 30)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var yes := Button.new()
	yes.name = "ConfirmLevelDown"
	yes.text = "Take it down"
	WSkin.button(yes, "red", 34, 34)
	yes.pressed.connect(func():
		GameState.drop_stall_level(uid)
		_show_workshop("stalls"))
	buttons.add_child(yes)
	var no := Button.new()
	no.name = "KeepLevel"
	no.text = "Keep it"
	WSkin.button(no, "green", 34, 34)
	no.pressed.connect(func(): _show_workshop("stalls"))
	buttons.add_child(no)
	body.add_child(buttons)
	_open_panel("Take a stall down a level?", body)


func _workshop_machines(body: VBoxContainer) -> void:
	var shown := 0
	for kind in GameData.machine_order:
		var owned := GameState.machines_of(kind)
		var first := GameData.machine_part(kind, 1)
		var second := GameData.machine_part(kind, 2)
		if owned.is_empty() and GameState.part_count(first) == 0 and GameState.part_count(second) == 0:
			continue
		shown += 1
		body.add_child(_section_title(str(GameData.machines[kind]["name"])))
		var levels := {}
		for m in owned:
			levels[int(m["level"])] = levels.get(int(m["level"]), []) + [m]
		var keys := levels.keys()
		keys.sort()
		for lv in keys:
			var list: Array = levels[lv]
			var pair := GameState.machine_pair(kind, lv)
			var spare := list.filter(func(m): return int(m["slot"]) < 0)
			var hint: Array = []
			var buttons := HBoxContainer.new()
			buttons.add_theme_constant_override("separation", 10)
			if not spare.is_empty():
				var place := _merge_button(func():
					GameState.place_machine(int(spare[0]["uid"]))
					_rebuild_workshop(), "Place")
				buttons.add_child(place)
			if not pair.is_empty():
				hint = ["machine:%s:%d" % [kind, lv], "+", "machine:%s:%d" % [kind, lv], "=", "machine:%s:%d" % [kind, lv + 1]]
				buttons.add_child(_merge_button(func(): _merge_machines(pair[0], pair[1])))
			body.add_child(_workshop_row(["machine:%s:%d" % [kind, lv]], "Level %d  x%d" % [lv, list.size()], hint,
					buttons if buttons.get_child_count() > 0 else null))
		if GameState.part_count(first) > 0 or GameState.part_count(second) > 0:
			body.add_child(_part_row(first))
			body.add_child(_part_row(second))
	if shown == 0:
		body.add_child(_label("Buy parts in the shop to build stations.", 30, SOFT))


## A part, how many the player has, what two of them make, and a merge button.
func _part_row(part: String) -> Control:
	var count := GameState.part_count(part)
	var makes := GameData.part_makes(part)
	var result := "station:" + makes.trim_prefix("machine:") if makes.begins_with("machine:") else makes
	var merge := _merge_button(func():
		GameState.merge_parts(part)
		_rebuild_workshop())
	merge.disabled = count < 2
	return _workshop_row([part], "%s x%d" % [GameData.display_name(part), count], [part, "+", part, "=", result], merge)


## A button that uses a speed-up: its picture, how many the player has, and
## what it does. With none left it says where to get one.
func _speedup_button(kind: String, have: int, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.text = "%s  (x%d)" % [text, have] if have > 0 else "Get more in the shop"
	UiKit.style_button(button, "green" if have > 0 else "blue", 32, 30)
	button.icon = null
	var pic := GlyphScript.new(kind, 56.0)
	pic.position = Vector2(-28, -18)
	button.add_child(pic)
	button.custom_minimum_size = Vector2(0, 102)
	if have > 0:
		button.pressed.connect(on_press)
	else:
		button.pressed.connect(func(): _show_shop())
	return button


## Asks before a coin purchase that would leave fewer coins than 20 stall
## taps: "This leaves you 30 coins, about 8 stall taps. Spend anyway?"
func _confirm_spend(price: int, on_yes: Callable) -> void:
	var left := GameState.coins - price
	var per_tap := maxi(1, GameState.tap_reserve() / maxi(1, int(GameState.rule("spend_warning_taps", 20))))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 24)
	var words := _label("This leaves you %d coins, about %d stall taps. Spend anyway?" % [left, left / per_tap], 32, SOFT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var yes := Button.new()
	yes.text = "Spend %d" % price
	UiKit.style_button(yes, "red", 32, 30)
	yes.pressed.connect(func():
		_close_panel()
		on_yes.call())
	buttons.add_child(yes)
	var no := Button.new()
	no.text = "Keep my coins"
	UiKit.style_button(no, "green", 32, 30)
	no.pressed.connect(func(): _close_panel())
	buttons.add_child(no)
	body.add_child(buttons)
	_open_panel("Keep coins for stalls?", body)


## A green merge button.
func _merge_button(on_press: Callable, text := "Merge") -> Button:
	var button := Button.new()
	button.text = text
	UiKit.style_button(button, "green", 36, 30)
	button.custom_minimum_size = Vector2(0, 102)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_press)
	return button


## A workshop button in the workshop's own art and font.
func _ws_button(on_press: Callable, text: String, colour := "green", icon := "") -> Button:
	var button := Button.new()
	button.text = text
	WSkin.button(button, colour, 42, 36)
	button.custom_minimum_size.y = 110
	if icon != "":
		WSkin.add_icon(button, icon)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(on_press)
	return button


## Two stall frames merge: the player picks which unlocked kind of stall to build.
func _choose_stall_kind() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	for kind in GameData.shop_order:
		if not GameState.stall_kind_unlocked(kind):
			continue
		var b := Button.new()
		UiKit.style_button(b, "blue", 26, 10)
		b.custom_minimum_size = Vector2(240, 230)
		var pic := Picto.stall(kind, 150.0)
		pic.position = Vector2(45, 10)
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var name_label := _title(str(GameData.shops[kind]["name"]), 26, Color.WHITE, false)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.position = Vector2(0, 170)
		name_label.size = Vector2(240, 40)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(name_label)
		b.pressed.connect(func():
			GameState.build_stall(kind)
			var newest: Dictionary = GameState.stalls_of(kind)[-1]
			if newest.get("placed", true):
				_stall_dock.show_uid(int(newest["uid"]))
			_show_workshop("stalls"))
		grid.add_child(b)
	body.add_child(grid)
	_open_panel("Build a stall", body)


## Merges two machines. If what they hold has no room on the board, the player
## chooses: put it in the compost bin, or cancel.
func _merge_machines(uid_a: int, uid_b: int) -> void:
	if GameState.merge_machines(uid_a, uid_b):
		_rebuild_workshop()
		return
	var leftovers := GameState.merge_leftovers(uid_a, uid_b)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	var tokens: Array = leftovers.duplicate()
	tokens.append_array([">", "bin"])
	body.add_child(_card(Picto.row(tokens, Picto.fit_side(tokens, 760.0, 96.0), BROWN)))
	var words := _label("These ingredients have no room on the board. Put them in the compost bin?", 30, SOFT)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(words)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	var yes := Button.new()
	yes.text = "Compost them"
	UiKit.style_button(yes, "red", 32, 30)
	yes.pressed.connect(func():
		GameState.merge_machines(uid_a, uid_b, true)
		_show_workshop("machines"))
	buttons.add_child(yes)
	var no := Button.new()
	no.text = "Cancel"
	UiKit.style_button(no, "blue", 32, 30)
	no.pressed.connect(func(): _show_workshop("machines"))
	buttons.add_child(no)
	body.add_child(buttons)
	_open_panel("No room", body)


## Something new came out of the workshop or the shop: a little sparkle on
## the workshop button.
func _on_built(_what: String) -> void:
	if _workshop_button:
		Juice.sparkle_burst(_fx, _workshop_button.get_global_rect().get_center(), 8, 120.0, 50.0)


func _show_buy_cell() -> void:
	var price := int(GameState.rule("cell_price", 100))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	body.add_child(Picto.row(["lock", ">", "tile"], 110.0, BROWN))
	var buy := _price_button(price, func():
		GameState.buy_cell()
		_close_panel())
	buy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(buy)
	_open_panel("Board cell", body)


func _on_leveled_up(level: int, unlocks: Array, _gift_coins: int, _gift_energy: int, _gift_bolts := 0) -> void:
	_confetti()
	_refresh_rewards_button()
	var build := func():
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 18)
		var news := VBoxContainer.new()
		news.add_theme_constant_override("separation", 8)
		for line in unlocks:
			if line is Array:
				news.add_child(Picto.row(line, Picto.fit_side(line, 780.0, 90.0), BROWN))
			else:
				news.add_child(_label(str(line), 32))
		if not unlocks.is_empty():
			body.add_child(_card(news))
		var tip := GameState.level == 2 and not GameState.lesson_done("rewards") and not GameState.rewards.is_empty()
		if tip:
			body.add_child(_rewards_tip())
		_add_rewards_row(body)
		if tip:
			_pulse_claim(body)
		_open_panel("Level %d!" % GameState.level, body)
	if _overlay:
		# A second level-up while a panel shows: one level panel covers both
		if not _panel_queue.has(_level_panel_marker):
			_panel_queue.append(build)
			_level_panel_marker = build
	else:
		build.call()


## The level 2 lesson: one card on what level-up gifts are, above the gifts.
func _rewards_tip() -> Control:
	var words := _label("New levels bring gifts and refill your energy. The clock skips a station's wait, and the crate refills a stall. Tap Claim!", 30)
	words.name = "RewardsTip"
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return _card(words, 20)


## The Claim button gently grows and shrinks until it is pressed; pressing it
## finishes the rewards lesson.
func _pulse_claim(body: Control) -> void:
	var claim := body.find_child("ClaimRewards", true, false) as Button
	if claim == null:
		return
	claim.resized.connect(func(): claim.pivot_offset = claim.size / 2.0)
	var tween := claim.create_tween().set_loops()
	tween.tween_property(claim, "scale", Vector2(1.08, 1.08), 0.45).set_trans(Tween.TRANS_SINE)
	tween.tween_property(claim, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE)
	claim.pressed.connect(func(): GameState.finish_lesson("rewards"))


## Every waiting reward in one row, the same kinds added together, and one
## Claim button that takes them all.
func _add_rewards_row(body: VBoxContainer) -> void:
	var gifts := GameState.merged_rewards()
	if gifts.is_empty():
		return
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 28)
	flow.add_theme_constant_override("v_separation", 16)
	for r in gifts:
		flow.add_child(Picto.row(GameState.reward_tokens(r), 96.0, GOLD))
	body.add_child(_card(flow, 22))
	var claim := Button.new()
	claim.name = "ClaimRewards"
	claim.text = "Claim"
	UiKit.style_button(claim, "green", 44, 60)
	claim.custom_minimum_size = Vector2(320, 112)
	claim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	claim.pressed.connect(func():
		_sparkle_at(claim.get_global_rect().get_center())
		GameState.claim_all_rewards()
		_refresh_rewards_button()
		_close_panel())
	body.add_child(claim)


## The rewards panel behind the gift on the level badge: the waiting rewards
## in one row and one Claim button.
func _show_rewards() -> void:
	if GameState.rewards.is_empty():
		_close_panel()
		return
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	_add_rewards_row(body)
	_open_panel("Rewards", body)


func _sparkle_at(at: Vector2) -> void:
	Juice.sparkle_burst(_fx, at, 10, 140.0, 50.0)


# --- Small energy tasks and the wheel --------------------------------------------

const CatchGameScript := preload("res://scripts/catch_game.gd")
const SortGameScript := preload("res://scripts/sort_game.gd")
const FUN_ICON := {"request": "request_note", "crates": "crate_closed", "catch": "basket_catch", "sort": "basket_red"}
const FUN_NAME := {"request": "Neighbour", "crates": "Lucky crates", "catch": "Catch the fruit", "sort": "Sort the basket"}


func _fun_picture(name: String, side: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = load("res://assets/ui/fun/%s.png" % name)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(side, side)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


## The fun button shows a "!" while a task or a spin is ready, and the workshop button
## while something there can be merged or built.
func _refresh_fun_button() -> void:
	if _fun_badge:
		_fun_badge.set_text("!" if GameState.fun_ready() or GameState.wheel_ready() else "")
	if _workshop_badge:
		_workshop_badge.set_text("!" if GameState.workshop_ready() else "")


## The fun panel: the wheel and the small task, each ready or with its wait.
func _show_fun() -> void:
	_remember(func(): _show_fun())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var prizes: Array = GameState.wheel_prizes()
	body.add_child(_fun_row(_fun_picture("wheel", 130), "Wheel", ["energy:%d-%d" % [prizes.min(), prizes.max()]], GameState.wheel_ready(),
			GameState.wheel_seconds_left(), "Spin", func(): _go(func(): _show_wheel())))
	var kind := GameState.fun_kind()
	var gift: Array = ["energy:+%d" % int(GameState.rule("request_energy", 35))] if kind == "request" else \
			(_crate_gift() if kind == "crates" else ["energy:+%d" % GameState.round_energy(999)])
	body.add_child(_fun_row(_fun_picture(FUN_ICON[kind], 130), FUN_NAME[kind], gift, GameState.fun_ready(),
			GameState.fun_seconds_left(), "Play", func(): _go(func(): _start_fun())))
	_open_panel("Fun", body)


## What the crates can hold, as "energy:+10-30" and "coin:+10-20".
func _crate_gift() -> Array:
	var ranges := {}
	for prize in GameState.rule("crate_prizes", []):
		var bits := str(prize).split(":")
		if bits.size() == 2:
			var n := int(bits[1])
			var r: Array = ranges.get(bits[0], [n, n])
			ranges[bits[0]] = [mini(r[0], n), maxi(r[1], n)]
	var out: Array = []
	for kind in ["energy", "coins"]:
		if ranges.has(kind):
			out.append("%s:+%d-%d" % [kind.trim_suffix("s"), ranges[kind][0], ranges[kind][1]])
	return out


func _fun_row(pic: Control, name: String, gift: Array, ready: bool, wait: int, verb: String, play: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.add_child(pic)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_child(_title(name, 36, BROWN, false))
	var line := Picto.row(gift, 54.0, GOLD)
	line.alignment = BoxContainer.ALIGNMENT_BEGIN
	info.add_child(line)
	row.add_child(info)
	if ready:
		var button := _merge_button(play, verb)
		button.custom_minimum_size = Vector2(190, 100)
		row.add_child(button)
	else:
		row.add_child(Picto.row(["clock", "t:" + GameState.time_text(wait)], 56.0, SOFT))
	return _card(row, 20)


func _start_fun() -> void:
	match GameState.fun_kind():
		"request":
			_show_request()
		"crates":
			_show_crates()
		"catch":
			_play_catch()
		"sort":
			_play_sort()


## The spinning wheel: tap Spin, it turns and stops on a wedge, and its
## energy is yours. One free spin every few hours.
func _show_wheel() -> void:
	_remember(func(): _show_wheel())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(620, 700)
	stage.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var stand := _fun_picture("wheel_stand", 520)
	stand.position = Vector2(50, 200)
	stage.add_child(stand)
	var wheel := _fun_picture("wheel", 560)
	wheel.position = Vector2(30, 40)
	wheel.pivot_offset = Vector2(280, 280)
	stage.add_child(wheel)
	var prizes := GameState.wheel_prizes()
	for k in prizes.size():
		var angle := deg_to_rad(60.0 * k)
		var at := Vector2(280, 280) + Vector2(sin(angle), -cos(angle)) * 168.0
		var mark: Control
		if int(prizes[k]) == 0:
			mark = _fun_picture("dust_puff", 104)
		else:
			mark = Picto.row(["energy:%d" % int(prizes[k])], 74.0, BROWN, true)
		mark.position = at - Vector2(48, 40)
		mark.pivot_offset = Vector2(48, 40)
		mark.rotation = angle
		wheel.add_child(mark)
	var hub := _fun_picture("wheel_hub", 120)
	hub.position = Vector2(30 + 280 - 60, 40 + 280 - 60)
	stage.add_child(hub)
	var pointer := _fun_picture("wheel_pointer", 130)
	pointer.position = Vector2(30 + 280 - 65, -40)
	stage.add_child(pointer)
	body.add_child(stage)
	var bottom := CenterContainer.new()
	if GameState.wheel_ready():
		var spin := _merge_button(func(): pass, "Spin")
		spin.custom_minimum_size = Vector2(280, 110)
		spin.pressed.connect(func():
			spin.disabled = true
			var pick := GameState.spin_wheel()
			if pick < 0:
				return
			var target := TAU * 5.0 + deg_to_rad(fposmod(-60.0 * pick, 360.0))
			var t := wheel.create_tween()
			var slice := [0]   # a tick each time a slice passes the pointer
			t.tween_method(func(angle: float):
				wheel.rotation = angle
				var passed := int(angle / (PI / 3.0))
				if passed != slice[0]:
					slice[0] = passed
					Sfx.play("tick"), wheel.rotation, target, 3.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.tween_callback(func():
				var won := int(prizes[pick])
				if won > 0:
					Sfx.play("win")
					Sfx.play_later("energy", 0.45)
					Juice.sparkle_burst(_fx, pointer.get_global_rect().get_center(), 12, 160.0, 60.0)
					show_toast("+%d energy" % won)
				else:
					show_toast("Nothing this time. The next spin is in %s." % GameState.time_text(GameState.wheel_seconds_left()))
				_refresh_top_bar()
				_refresh_fun_button()))
		bottom.add_child(spin)
	else:
		bottom.add_child(Picto.row(["clock", "t:" + GameState.time_text(GameState.wheel_seconds_left())], 64.0, SOFT))
	body.add_child(bottom)
	_open_panel("Wheel", body)


## The neighbour asks for a few ingredients from the board.
func _show_request() -> void:
	_remember(func(): _show_request())
	var wanted := GameState.start_request()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	var note := _fun_picture("request_note", 200)
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(note)
	var counts := GameState.holdings()
	var tiles: Array = []
	for id in wanted:
		var tile := _link_tile(id, _link_to_item(id))
		if counts.get(id, 0) > 0:
			var tick := GlyphScript.new("check", 46.0)
			tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tick.position = Vector2(-16, tile.get_child(0).custom_minimum_size.y - 30)
			tile.get_child(0).add_child(tick)
		tiles.append(tile)
	body.add_child(_card(_tile_grid(tiles, 3), 20))
	body.add_child(Picto.row(["=", "energy:+%d" % int(GameState.rule("request_energy", 35))], 70.0, GOLD))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	var give := _merge_button(func():
		if GameState.give_request():
			show_toast("+%d energy" % int(GameState.rule("request_energy", 35)))
			_nav_stack.clear()
			_close_panel(), "Give")
	give.custom_minimum_size = Vector2(220, 100)
	give.disabled = not GameState.request_filled()
	buttons.add_child(give)
	var skip := Button.new()
	skip.text = "Skip"
	UiKit.style_button(skip, "blue", 34, 30)
	skip.custom_minimum_size = Vector2(180, 100)
	skip.pressed.connect(func():
		GameState.skip_fun()
		_show_fun())
	buttons.add_child(skip)
	body.add_child(buttons)
	_open_panel(FUN_NAME["request"], body)


## Lucky crates: open 3 of the 9 for what is inside.
func _show_crates() -> void:
	_remember(func(): _show_crates())
	var prizes := GameState.start_crates()
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.add_child(Picto.row(["tap", "t:x%d" % maxi(0, GameState.crate_picks_left())], 70.0, BROWN))
	var tiles: Array = []
	for k in prizes.size():
		var tile := PanelContainer.new()
		var style := _indent_style()
		UiKit.margins(style, 10, 10)
		tile.add_theme_stylebox_override("panel", style)
		tile.custom_minimum_size = Vector2(230, 230)
		var opened: bool = GameState.crates_opened.has(k)
		var shown := opened or GameState.crate_picks_left() <= 0
		var prize := str(prizes[k])
		var box := VBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_CENTER
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var art := "crate_closed"
		if shown:
			art = "crate_open" if prize == "none" or prize.begins_with("coins") else "crate_bolts"
		var pic := _fun_picture(art, 150)
		pic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		if shown and not opened:
			pic.modulate = Color(1, 1, 1, 0.45)
		box.add_child(pic)
		if shown:
			var token := "dust" if prize == "none" else prize.replace("coins:", "coin:+").replace("energy:", "energy:+")
			box.add_child(Picto.row(["no"] if token == "dust" else [token], 44.0, GOLD))
		tile.add_child(box)
		if not shown:
			var index := k
			tile.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
					var got := GameState.open_crate(index)
					if got != "":
						Juice.sparkle_burst(_fx, tile.get_global_rect().get_center(), 8, 120.0, 50.0)
						_show_crates())
		tiles.append(tile)
	body.add_child(_tile_grid(tiles, 3))
	if GameState.crate_picks_left() <= 0:
		var done := _merge_button(func():
			GameState.finish_crates()
			_nav_stack.clear()
			_close_panel(), "Done")
		done.custom_minimum_size = Vector2(240, 100)
		done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		body.add_child(done)
	_open_panel(FUN_NAME["crates"], body)


## The ingredients that fall in catch the fruit: the low tiers of the
## player's stalls' main chains.
func _catch_items() -> Array:
	var list: Array = []
	for kind in GameState.stall_kinds():
		var chain: String = GameData.shops[kind]["main_chain"]
		for id in GameData.chain_items[chain].slice(0, 3):
			list.append(id)
	return list


func _play_catch() -> void:
	var body := VBoxContainer.new()
	var game := CatchGameScript.new(_catch_items())
	game.finished.connect(func(points: int): _end_round(points, "catch"))
	body.add_child(game)
	_open_panel(FUN_NAME["catch"], body)


func _play_sort() -> void:
	var body := VBoxContainer.new()
	var game := SortGameScript.new(["fruit", "vegetables", "herbs"])
	game.finished.connect(func(points: int): _end_round(points, "sort"))
	body.add_child(game)
	_open_panel(FUN_NAME["sort"], body)


## A timed round ended: its energy, then the panel closes.
func _end_round(points: int, kind: String) -> void:
	if GameState.fun_kind() != kind:
		return
	var gift := GameState.round_energy(points)
	GameState.finish_fun(gift)
	show_toast("%d caught: +%d energy" % [points, gift] if kind == "catch" else "%d sorted: +%d energy" % [points, gift])
	_refresh_top_bar()
	_refresh_fun_button()
	_nav_stack.clear()
	_close_panel()


# --- The first-sale guide ------------------------------------------------------

## Starts the guided first sale (on a new game, or from the menu). Says so
## instead when the board has no room for the guide's items.
func start_guide() -> bool:
	if is_instance_valid(_guide) or not is_inside_tree():
		return false
	if not GameState.guide_start():
		var missing := GameState.guide_room_missing()
		show_toast("Free %d more %s on the board first." % [missing, "space" if missing == 1 else "spaces"])
		return false
	_select(-1)
	_row_zone = "orders"
	_set_row(_orders_start())
	_guide = GuideScript.new()
	_guide.main = self
	_guide.finished.connect(_on_guide_finished)
	add_child(_guide)
	return true


## Whether the kitchen screen shows with nothing full-screen on top (the farm
## map or a renovation), so the first levels' hints may point at it.
func screen_free_for_hints() -> bool:
	return not is_instance_valid(_farm_map) and not is_instance_valid(_renovation) and not is_instance_valid(_market_screen)


func _customers_scroll() -> ScrollContainer:
	return _cards[0].get_parent().get_parent()


func _on_guide_finished(completed: bool, practice := false) -> void:
	_guide = null
	if not completed:
		show_toast("You can play the guide again from the menu.")
		return
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var dish := _picture("carrot_and_apple_salad", 200)
	dish.material = Juice.shine_material()
	dish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	body.add_child(dish)
	if not practice:
		var paid := GameData.order_price("carrot_and_apple_salad")
		body.add_child(Picto.row(["coin:+%d" % paid], 96.0, GOLD))
	var words := _label("A practice sale, so it earns nothing. That's the game: buy, merge, cook and serve." if practice
			else "Your first sale! That's the game: buy, merge, cook and serve.", 32)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(words)
	# The whole game in one line: buy, merge, cook, serve
	var loop: Array = ["stall:fruit_stall", ">", "lemon", "+", "lemon", ">", "station:cutting_board", ">", "station:salad_bowl", ">", "guest"]
	body.add_child(_card(Picto.row(loop, Picto.fit_side(loop, 780.0, 90.0), BROWN), 24))
	var play := Button.new()
	play.text = "Let's play!"
	UiKit.style_button(play, "green", 38, 50)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(_close_panel)
	body.add_child(play)
	_confetti()
	_open_panel("Well done!" if practice else "First sale!", body)


func _show_menu() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	var guide := Button.new()
	guide.text = "Play the guide"
	UiKit.style_button(guide, "blue", 34, 40)
	guide.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	guide.pressed.connect(func():
		_panel_queue.clear()
		_close_panel()
		start_guide())
	body.add_child(guide)
	var reset := Button.new()
	reset.text = "Start a new game"
	UiKit.style_button(reset, "red", 34, 40)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(_confirm_new_game)
	body.add_child(reset)
	# Music and Sounds, each on or off
	var sound_row := HBoxContainer.new()
	sound_row.alignment = BoxContainer.ALIGNMENT_CENTER
	sound_row.add_theme_constant_override("separation", 20)
	_music_switch = _sound_switch("Music", Sfx.music_on, func(on: bool): Sfx.set_music(on))
	_sounds_switch = _sound_switch("Sounds", Sfx.sounds_on, func(on: bool): Sfx.set_sounds(on))
	sound_row.add_child(_music_switch)
	sound_row.add_child(_sounds_switch)
	body.add_child(sound_row)
	_open_panel("Menu", body)


## A menu button that turns Music or Sounds on and off; green when on.
func _sound_switch(what: String, on: bool, apply: Callable) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(250, 0)
	var state := [on]
	var show := func():
		button.text = "%s: %s" % [what, "On" if state[0] else "Off"]
		UiKit.style_button(button, "green" if state[0] else "red", 34, 40)
	show.call()
	button.pressed.connect(func():
		state[0] = not state[0]
		apply.call(state[0])
		show.call())
	return button


func _confirm_new_game() -> void:
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	# Your level, coins and board all go
	body.add_child(Picto.row(["level:%d" % GameState.level, "coin:%d" % GameState.coins, "grid", ">", "no"], 84.0, BROWN))
	var question := _label("This wipes your coins, level and board. Start again?", 30, SOFT)
	question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(question)
	var yes := Button.new()
	yes.text = "Yes, start a new game"
	UiKit.style_button(yes, "red", 34, 40)
	yes.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	yes.pressed.connect(_new_game)
	body.add_child(yes)
	_open_panel("New game", body)


func _new_game() -> void:
	_panel_queue.clear()
	_close_panel()
	if is_instance_valid(_guide):
		_guide.finished.disconnect(_on_guide_finished)
		_guide.skip()
		_guide = null
	GameState.reset()
	start_guide.call_deferred()   # a new game starts with the guide again
