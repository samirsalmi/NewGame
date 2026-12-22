extends Node
## The game's sound: the relaxing music loop and the short effects, all made
## by tools/make_sounds.py (no samples, so no licences). Music and Sounds each
## switch on or off in the menu; the choice is kept in user://sound.cfg.

const SOUNDS := ["pop", "merge", "drop", "start", "ding", "collect", "coins", "half",
		"level_up", "tick", "win", "button", "swish", "plop",
		"flip", "energy", "bolts", "spend", "no", "place", "shuffle", "compost_bag", "crate", "catch",
		# One for each station, played when it starts cooking
		"cook_cutting_board", "cook_salad_bowl", "cook_stove", "cook_grill", "cook_juicer",
		"cook_mixing_bowl", "cook_fryer", "cook_oven", "cook_coffee_machine", "cook_ice_cream_maker",
		"cook_wok", "cook_pasta_maker", "cook_smoker", "cook_steamer"]
const GAIN_GAP := 0.28      # seconds between the sounds of gifts that come together
const CONFIG := "user://sound.cfg"
const MUSIC_DB := -9.0
const SOUNDS_DB := -3.0
const VOICES := 8           # effects that can ring at once
const QUIET := {"button": -6.0, "swish": -8.0, "tick": -4.0}   # softer than the rest

var music_on := true
var sounds_on := true
var last_played := ""       # for the tests
var _streams := {}
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0
var _music: AudioStreamPlayer
var _done_uids := {}        # stations already finished, so each ding plays once
var _check_in := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	for name in SOUNDS:
		var path := "res://assets/audio/%s.wav" % name
		if ResourceLoader.exists(path):
			_streams[name] = load(path)
	for k in VOICES:
		var voice := AudioStreamPlayer.new()
		voice.volume_db = SOUNDS_DB
		add_child(voice)
		_voices.append(voice)
	_music = AudioStreamPlayer.new()
	_music.volume_db = MUSIC_DB
	if ResourceLoader.exists("res://assets/audio/music.ogg"):
		var track: AudioStream = load("res://assets/audio/music.ogg")
		if track is AudioStreamOggVorbis:
			track.loop = true
		_music.stream = track
	add_child(_music)
	if music_on and _music.stream:
		_music.play()
	GameState.sound.connect(play)
	GameState.merged.connect(_on_merged)
	GameState.served.connect(func(_seat: int, _coins: int, _xp: int): play("coins"))
	GameState.served_part.connect(func(_seat: int): play("half"))
	GameState.leveled_up.connect(func(_level: int, _unlocks: Array, _c: int, _e: int, _b: int): play("level_up"))
	GameState.composted.connect(_on_composted)
	GameState.gained.connect(_on_gained)
	GameState.compost_sold.connect(func(_bags: int, _coins: int): play("coins"))
	GameState.built.connect(func(_what: String): play("collect"))
	get_tree().node_added.connect(_on_node_added)
	_note_finished_stations()


## Plays one effect; `pitch` above 1 is higher.
func play(name: String, pitch := 1.0) -> void:
	if name.begins_with("cook_") and not _streams.has(name):
		name = "start"   # a new station without its own sound yet
	last_played = name
	if not sounds_on or not _streams.has(name):
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % VOICES
	voice.stream = _streams[name]
	voice.pitch_scale = pitch
	voice.volume_db = SOUNDS_DB + float(QUIET.get(name, 0.0))
	voice.play()


func set_music(on: bool) -> void:
	music_on = on
	if on and _music.stream and not _music.playing:
		_music.play()
	elif not on:
		_music.stop()
	_save_settings()


func set_sounds(on: bool) -> void:
	sounds_on = on
	if not on:
		for voice in _voices:
			voice.stop()
	_save_settings()


func music_playing() -> bool:
	return _music.playing


## Plays one effect a moment from now.
func play_later(name: String, delay: float, pitch := 1.0) -> void:
	if delay <= 0.0:
		play(name, pitch)
		return
	get_tree().create_timer(delay).timeout.connect(func(): play(name, pitch))


## The bin plops higher the fuller it gets; a full bag has its own sound.
func _on_composted(bags: int) -> void:
	if bags > 0:
		play("compost_bag")
		return
	var full := float(GameState.compost_fill) / maxf(1.0, float(GameState.compost_capacity()))
	play("plop", 0.85 + 0.45 * clampf(full, 0.0, 1.0))


## Gifts ring one after the other: coins, energy, bolts, then new things.
func _on_gained(kinds: Array) -> void:
	var delay := 0.12
	for kind in ["coins", "energy", "bolts"]:
		if kinds.has(kind):
			play_later(kind, delay)
			delay += GAIN_GAP
	if kinds.has("stall") or kinds.has("part"):
		play_later("collect", delay)


## A merge chimes higher the higher the tier it made.
func _on_merged(index: int) -> void:
	var id: String = GameState.board[index] if index >= 0 and index < GameState.board.size() else ""
	var tier := GameData.tier(id) if id != "" and GameData.is_item(id) else 2
	play("merge", pow(2.0, float(clampi(tier - 2, 0, 9)) * 2.0 / 12.0))


## Every button taps softly when pressed.
func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		node.pressed.connect(func(): play("button"))


## A station that has just finished cooking dings once.
func _process(delta: float) -> void:
	_check_in -= delta
	if _check_in > 0.0:
		return
	_check_in = 0.5
	var now_done := {}
	for m in GameState.machines:
		if m["recipe"] != "" and GameState.machine_done(m):
			now_done[m["uid"]] = true
			if not _done_uids.has(m["uid"]):
				play("ding")
	_done_uids = now_done


func _note_finished_stations() -> void:
	for m in GameState.machines:
		if m["recipe"] != "" and GameState.machine_done(m):
			_done_uids[m["uid"]] = true


func _load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(CONFIG) == OK:
		music_on = bool(config.get_value("sound", "music", true))
		sounds_on = bool(config.get_value("sound", "sounds", true))


func _save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("sound", "music", music_on)
	config.set_value("sound", "sounds", sounds_on)
	config.save(CONFIG)
