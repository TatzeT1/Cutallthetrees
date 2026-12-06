extends Node
## Screenshot-Zustände der Basis (Paket B9): Kartentisch-Fenster, Werkzeugstand, Gym-Ecke,
## Teleporter-Station. Eigener Lauf (die Basis ist keine Welt-Szene), Aufruf:
##   godot res://tools/screenshot_base.tscn -- --states=<z1>,<z2> --out=build/screenshots/basis \
##     [--size=1280x720] [--locale=de]
## Zustände: `kartentisch` (Fenster mit offener Welt und gesperrten Einträgen), `kartentisch_reset`
## (Konzession zu 60 % gerodet: Reset-Knopf frei), `kartentisch_roehre` (Röhren-Karte mit
## Ausbaustufe 2 unter den Welten), `werkzeugstand` (Laden-Fenster am Stand),
## `werkzeugstand_blick` (Blick auf den Stand mit Hinweis), `kartentisch_blick` (der Tisch mit
## Hinweis), `gym` (Gym-Ecke mit allen Geräten),
## `gym_training` (Einheit an der Hantelbank mit Minigame), `gym_spiel_<gerät>` (Minigame am Gerät
## `bench`, `dumbbells`, `treadmill`, `pullup`, `punching_bag`, `chop_stump`), `teleporter`
## (Station mit Hinweis und Ziel), `tutorial` (Spielstart: Einführungs-Liste, B15),
## `uebersicht` (Halle von oben), `licht_vorher` / `licht_nachher` (Sicherungskasten mit Hinweis,
## Leuchtmittel fehlt bzw. getauscht).
## Datei: <out>_<zustand>_<sprache>_<breite>x<hoehe>.png

const WARMUP_FRAMES: int = 8
const ALL: PackedStringArray = [
	"kartentisch",
	"kartentisch_reset",
	"kartentisch_roehre",
	"kartentisch_blick",
	"werkzeugstand",
	"werkzeugstand_blick",
	"gym",
	"gym_training",
	"gym_spiel_bench",
	"gym_spiel_dumbbells",
	"gym_spiel_treadmill",
	"gym_spiel_pullup",
	"gym_spiel_punching_bag",
	"gym_spiel_chop_stump",
	"teleporter",
	"tutorial",
	"uebersicht",
	"licht_vorher",
	"licht_nachher",
]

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
	_prepare_state(state)
	GameManager.frozen = true
	var main: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	main.set("start_in_base", true)
	add_child(main)
	for _i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	var host: SceneHost = main.get("scene_host") as SceneHost
	if host == null or host.base == null:
		push_error("SCREENSHOT: %s: Basis nicht aktiv" % state)
		main.queue_free()
		return false
	if not _setup_view(state, main, host.base):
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


## Spielstand vor dem Start des Bildes.
func _prepare_state(state: String) -> void:
	var st: GameState = GameManager.session.state
	st.capital = 4200.0
	st.base.bulb = state == "licht_nachher"
	if state.begins_with("gym"):
		if not st.progress.owned.has("gym_pass"):
			st.progress.owned.append("gym_pass")
		st.host().xp = PackedFloat64Array([460.0, 180.0, 240.0])
	if state == "kartentisch_roehre":
		st.base.tube.level = 2
	if state == "kartentisch_reset":
		var w: DefsWorlds.WorldEntry = GameManager.defs.get_world("amazon")
		var c: Concession = w.concession(GameManager.defs)
		st.world_run("amazon").felled = c.stat_felled(c.total_world() * 0.6)


## Spieler und Kamera setzen, Fenster öffnen; false bei Fehler.
func _setup_view(state: String, main: Node, base: BaseWorld) -> bool:
	var st: BaseStations = base.stations
	if st == null:
		push_error("SCREENSHOT: %s: keine Stationen" % state)
		return false
	if state.begins_with("gym_spiel_"):
		if not st.gym.control.start(state.trim_prefix("gym_spiel_")):
			push_error("SCREENSHOT: %s: Start abgelehnt" % state)
			return false
		st.gym.control.step(GymControl.READY_S + 0.6)
		st.gym.control.paused = true
	match state:
		"kartentisch", "kartentisch_reset", "kartentisch_roehre":
			_stand_at(base, BaseLayout.MAP_TABLE, 3.0)
			(main.get("base_ui") as BaseUi).map.open()
		"kartentisch_blick":
			_stand_at(base, BaseLayout.MAP_TABLE, 2.6)
		"werkzeugstand", "werkzeugstand_blick":
			_stand_at(base, BaseLayout.TOOL_STAND, 3.4)
			if state == "werkzeugstand":
				(main.get("shop_overlay") as ShopOverlay).open()
		"gym":
			_look_from(base, Vector2(30.0, -16.0), BaseLayout.center(st.def, BaseLayout.GYM), 0.8)
		"gym_training":
			var pose: Dictionary = st.gym.hall.use_pose("gym_bench_press")
			var stand: Vector3 = pose["stand"]
			base.rig.place(stand, 0.0)
			base.report_body()
			if not st.gym.control.start("bench"):
				push_error("SCREENSHOT: gym_training: Start abgelehnt")
				return false
			st.gym.control.step(GymControl.READY_S + 0.01)
			st.gym.control.paused = true
		"teleporter", "tutorial":
			var c: Vector2 = BaseLayout.center(st.def, BaseLayout.TELEPORTER)
			_look_from(base, st.arrival_pos, c, 1.5)
		"uebersicht":
			_overview(base)
		"licht_vorher", "licht_nachher":
			var fc: Vector2 = BaseLight.fuse_rect(st.def).get_center()
			_look_from(base, fc + Vector2(2.0, -3.2), fc, BaseLight.FUSE_Y)
	base.report_body()
	st.probe()
	return true


## Spieler steht [param dist] Meter vor der Station (auf der Seite ihrer Front, zum Raum hin) und
## schaut sie an.
func _stand_at(base: BaseWorld, id: String, dist: float) -> void:
	var c: Vector2 = BaseLayout.center(base.stations.def, id)
	var rot: float = 0.0
	if id == BaseLayout.MAP_TABLE:
		rot = base.stations.map_table.rotation.y
	elif id == BaseLayout.TOOL_STAND:
		rot = base.stations.tool_stand.rotation.y
	var at: Vector2 = c + Vector2(-sin(rot), -cos(rot)) * dist
	_look_from(base, at, c, 1.0)


func _look_from(base: BaseWorld, from: Vector2, target: Vector2, look_y: float) -> void:
	var d: Vector2 = target - from
	var yaw: float = atan2(-d.x, -d.y)
	var pitch: float = atan2(look_y - 1.7, d.length())
	base.rig.place(Vector3(from.x, 0.0, from.y), yaw, pitch)


func _overview(base: BaseWorld) -> void:
	var cam: Camera3D = Camera3D.new()
	cam.name = "OverviewCamera"
	cam.fov = 70.0
	base.add_child(cam)
	cam.position = Vector3(3.0, 6.5, -30.0)
	cam.look_at(Vector3(30.0, 0.0, -10.0), Vector3.UP)
	cam.make_current()
