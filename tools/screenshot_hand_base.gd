extends Node
## Screenshot-Zustände der Hand-Interaktionen in der Basis (Paket B10). Eigener Lauf (die Basis
## ist keine Welt-Szene), Aufruf:
##   godot res://tools/screenshot_hand_base.tscn -- --states=<z1>,<z2> \
##     --out=build/screenshots/basis [--size=1280x720] [--locale=de]
## Zustände:
## - `hand_saegen`   Sägebock mit Minigame-Overlay neben dem Fadenkreuz, Perfekt-Treffer, Akkord,
## - `hand_blick`    Blick auf den Sägebock mit Hinweis „E Arbeiten, F Umrüsten“,
## - `hand_richtplatz` Marke der nächsten Station mit Kaufhinweis,
## - `hand_minigames` alle Minigame-Typen untereinander (Montage in einem Bild je Typ),
## - `umruesten`     Umrüst-Kamerafahrt mitten in der Verwandlung (Maschine mit Statuslampe),
## - `modell_<id>`  alle Stationen gekauft, Blick auf die Station <id> (Modellprüfung),
## - `leiter`        Aufgabenliste mit der Leiter Hand -> Automatisierung.
## Datei: <out>_<zustand>_<sprache>_<breite>x<hoehe>.png

const WARMUP_FRAMES: int = 8
const ALL: PackedStringArray = [
	"hand_saegen", "hand_blick", "hand_richtplatz", "hand_minigames", "umruesten", "leiter"
]
const TYPES: PackedStringArray = ["takt", "ring", "kreisen", "halten", "haemmern"]

var _states: PackedStringArray = ALL
var _out: String = "build/screenshots/basis"
var _size: Vector2i = Vector2i(1280, 720)
var _locale: String = "de"


func _ready() -> void:
	AudioManager.enabled = false
	SceneHost.prewarmed = true
	_parse(OS.get_cmdline_user_args())
	var ok: bool = true
	for state: String in _states:
		if not await _shoot(state):
			ok = false
	AudioManager.quit_tree(0 if ok else 1)


func _parse(args: PackedStringArray) -> void:
	for a: String in args:
		if a.begins_with("--states="):
			_states = a.trim_prefix("--states=").split(",", false)
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--locale="):
			_locale = a.trim_prefix("--locale=")
		elif a.begins_with("--size="):
			var p: PackedStringArray = a.trim_prefix("--size=").split("x")
			if p.size() == 2:
				_size = Vector2i(int(p[0]), int(p[1]))


func _shoot(state: String) -> bool:
	TranslationServer.set_locale(_locale)
	get_window().size = _size
	get_window().content_scale_size = Vector2i(1600, 900)
	GameManager.start_new(false)
	GameManager.defs.base.enforce_rooms = true
	_prepare_state(state)
	GameManager.frozen = true
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set("start_in_base", true)
	add_child(main)
	for _i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var host: SceneHost = main.get("scene_host") as SceneHost
	if host == null or host.base == null or host.base.stations == null:
		push_error("SCREENSHOT: %s: Basis nicht aktiv" % state)
		main.queue_free()
		return false
	if not _setup_view(state, host.base):
		main.queue_free()
		return false
	for _i: int in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var file: String = "%s_%s_%s_%dx%d.png" % [_out, state, _locale, _size.x, _size.y]
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://").path_join(file.get_base_dir())
	)
	img.save_png(ProjectSettings.globalize_path("res://").path_join(file))
	print("SCREENSHOT: %s (%dx%d)" % [file, img.get_width(), img.get_height()])
	main.queue_free()
	await get_tree().process_frame
	return not img.is_empty()


func _buy(id: String) -> void:
	var s: GameSession = GameManager.session
	var at: Vector2i = HandSpots.suggest(s, id)
	var r: CommandResult = s.apply(GameCommand.station_place(id, at.x, at.y))
	if not r.ok:
		push_error("SCREENSHOT: Kauf %s abgelehnt: %s" % [id, r.reason])


## Spielstand vor dem Start des Bildes.
func _prepare_state(state: String) -> void:
	var st: GameState = GameManager.session.state
	st.capital = 5.0e6
	st.refinement_level = 1
	if state.begins_with("modell_"):
		st.capital = 1.0e9
		var ids: PackedStringArray = []
		for sd: DefsHandStations.StationDef in GameManager.defs.base.hand.stations:
			_buy(sd.id)
			ids.append(sd.id)
			HandStations.record(st, sd.id)["auto"] = 1
		for id: String in ids:
			HandStations.record(st, id)["auto"] = 0
		return
	match state:
		"hand_saegen", "hand_blick", "umruesten":
			_buy("saw_bench")
			var p: PlayerState = st.host()
			for _i: int in 3:
				p.logs.append(HandLogs.code(1, false))
		"leiter":
			_buy("saw_bench")
			var rec: Dictionary = HandStations.record(st, "saw_bench")
			rec["auto"] = 1
			_buy("sell_hatch")
		"hand_minigames":
			_buy("saw_bench")


func _setup_view(state: String, base: BaseWorld) -> bool:
	var st: BaseStations = base.stations
	var s: GameSession = GameManager.session
	match state:
		"hand_saegen", "hand_blick", "umruesten":
			_stand_at(base, "saw_bench", 2.6)
		"hand_richtplatz":
			var g: Vector2 = st.hand.ghost_center()
			if not g.is_finite():
				push_error("SCREENSHOT: kein Richtplatz")
				return false
			_look_from(base, g + Vector2(0.0, 4.0), g, 0.3)
		"leiter":
			_look_from(base, Vector2(14.0, -16.0), Vector2(30.0, -16.0), 1.4)
		"hand_minigames":
			_stand_at(base, "saw_bench", 2.6)
		_:
			if state.begins_with("modell_"):
				_stand_at(base, state.trim_prefix("modell_"), 3.4)
	base.report_body()
	match state:
		"hand_saegen":
			if not st.work.start("saw_bench"):
				push_error("SCREENSHOT: Arbeit abgelehnt")
				return false
			st.work.paused = true
			var m: Minigame = st.work.game
			m.advance(m.cycle_s * m.marks[0] * 0.97)
			var pressed: int = m.press()
			st.work.overlay.show_grade(pressed)
			st.work.overlay.hold_flash = true
			st.work.overlay.game = Minigame.create("takt", 0.22, 0.0, m.cycle_s, 3)
			st.work.overlay.game.advance(m.cycle_s * 0.45)
			st.work.overlay.streak = 2
		"hand_blick":
			st.probe()
		"umruesten":
			var r: CommandResult = s.apply(GameCommand.station_upgrade("saw_bench"))
			if not r.ok:
				push_error("SCREENSHOT: Umrüsten abgelehnt: %s" % r.reason)
				return false
			st.cinematic.set_process(false)
			if not st.cinematic.play("saw_bench"):
				push_error("SCREENSHOT: Kamerafahrt startet nicht")
				return false
			st.cinematic.step(UpgradeCinematic.PIECE_AT_S + 0.35)
			st.hand.nodes["saw_bench"].skip_morph()
		"hand_minigames":
			return _montage(base)
	st.probe()
	return true


## Alle Typen nebeneinander: je ein Overlay, verschoben auf eigene Plätze.
func _montage(base: BaseWorld) -> bool:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 20
	base.add_child(layer)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.25, 0.3, 0.32)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	for i: int in TYPES.size():
		var o: MinigameOverlay = MinigameOverlay.new()
		o.visible = true
		o.title = TYPES[i]
		o.hold_flash = true
		var m: Minigame = Minigame.create(TYPES[i], 0.22, 6.0, 2.0, 11 + i)
		m.advance(0.9 + 0.08 * float(i))
		o.game = m
		o.streak = i % 4
		layer.add_child(o)
		o.set_anchors_preset(Control.PRESET_TOP_LEFT)
		o.size = Vector2(1600.0, 900.0)
		var col: int = i % 3
		@warning_ignore("integer_division")
		var row: int = i / 3
		var want: Vector2 = Vector2(330.0 + 340.0 * float(col), 200.0 + 190.0 * float(row))
		o.position = want - (o.size * 0.5 + MinigameOverlay.OFFSET)
	return true


## Spieler steht [param dist] Meter vor der Station (zum Raum hin) und schaut sie an.
func _stand_at(base: BaseWorld, id: String, dist: float) -> void:
	var s: GameSession = GameManager.session
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	var c: Vector2 = HandStations.center_world(s.defs, HandStations.record(s.state, id), sd)
	var dir: Vector2 = (-c).normalized() if c.length() > 0.1 else Vector2(0.0, 1.0)
	_look_from(base, c + dir * dist, c, 0.8)


func _look_from(base: BaseWorld, from: Vector2, target: Vector2, look_y: float) -> void:
	var d: Vector2 = target - from
	var yaw: float = atan2(-d.x, -d.y)
	var pitch: float = atan2(look_y - 1.7, d.length())
	base.rig.place(Vector3(from.x, 0.0, from.y), yaw, pitch)
