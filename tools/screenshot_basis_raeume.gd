extends Node
## Screenshots der Starträume der Basis (Flur, Annahme, Werkstatt, Gym, Fenster, Grundriss):
##   godot --rendering-driver vulkan res://tools/screenshot_basis_raeume.tscn [-- --only=<name>,...]
## Zustände (DE, 1280x720): `basis_flur`, `basis_annahme`, `basis_werkstatt`, `basis_gym`,
## `basis_fenster` (`_gewitter`, `_abend`), `basis_annahme_fenster`, `basis_werkstatt_fenster`,
## `basis_grundriss` (Draufsicht).

const OUT_DIR: String = "build/screenshots"
const SIZE: Vector2i = Vector2i(1280, 720)
const WARMUP_FRAMES: int = 10
const EYE_M: float = 1.7

var _main: Node = null
var _base: BaseWorld = null
var _cam: Camera3D = null
var _only: PackedStringArray = PackedStringArray()


func _ready() -> void:
	AudioManager.enabled = false
	SceneHost.prewarmed = true
	TranslationServer.set_locale("de")
	get_window().size = SIZE
	get_window().content_scale_size = Vector2i(1600, 900)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 5.0e7
	st.refinement_level = 1
	GameManager.start_with_state(st, false)
	GameManager.frozen = true
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	_main.set("start_in_base", true)
	add_child(_main)
	var host: SceneHost = _main.get("scene_host") as SceneHost
	host.set_process(false)
	await _frames(WARMUP_FRAMES)
	_base = host.base
	_base.rig.set_tool_hidden(true)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_base.add_child(_cam)
	for c: Node in _main.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
	await _room_shots()
	AudioManager.quit_tree(0)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _want(state: String) -> bool:
	return _only.is_empty() or _only.has(state)


## Kamera auf [param at] mit Blick auf [param target].
func _look(at: Vector3, target: Vector3) -> void:
	_cam.make_current()
	_cam.global_position = at
	_cam.look_at(target, Vector3.UP)


func _set_stage(n: int) -> void:
	GameManager.session.state.base.stage = n
	await _frames(WARMUP_FRAMES)


func _room_shots() -> void:
	var shots: Array = [
		["basis_flur", Vector3(38.7, 1.7, 13.0), Vector3(46.5, 1.2, 7.5)],
		["basis_annahme", Vector3(35.2, 1.8, 7.4), Vector3(28.5, 1.3, 14.0)],
		["basis_werkstatt", Vector3(16.0, 1.9, 12.6), Vector3(4.0, 1.5, 16.5)],
		["basis_annahme_fenster", Vector3(31.0, 1.7, 15.6), Vector3(31.0, 1.8, 6.0)],
		["basis_werkstatt_fenster", Vector3(14.0, 1.8, 9.0), Vector3(0.0, 1.9, 10.0)],
		["basis_gym", Vector3(46.0, 1.8, 18.3), Vector3(41.0, 1.4, 24.0)],
		["basis_fenster", Vector3(43.0, 1.6, 10.8), Vector3(48.0, 1.7, 12.0)],
	]
	for sh: Array in shots:
		if sh[0] == "basis_werkstatt" and _want("basis_werkstatt"):
			_place_stations()
			await _frames(WARMUP_FRAMES)
		if _want(sh[0] as String):
			_look(sh[1] as Vector3, sh[2] as Vector3)
			await _frames(WARMUP_FRAMES)
			await _shot(sh[0] as String)
	if _want("basis_fenster_gewitter"):
		WindowPane.apply_all(get_tree(), PackedFloat32Array([0.0, 1.0, 0.0]), 0.85)
		await _frames(4)
		await _shot("basis_fenster_gewitter")
	if _want("basis_fenster_abend"):
		WindowPane.apply_all(get_tree(), PackedFloat32Array([0.0, 0.0, 1.0]), 1.0)
		await _frames(4)
		await _shot("basis_fenster_abend")
	if _want("basis_grundriss"):
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = 64.0
		_cam.make_current()
		_cam.global_position = Vector3(26.0, 100.0, 12.0)
		_cam.look_at(Vector3(26.0, 0.0, 12.0), Vector3(0.0, 0.0, -1.0))
		await _frames(WARMUP_FRAMES)
		await _shot("basis_grundriss")


## Kauft die ersten Hand-Stationen an ihren Richtplätzen (zeigt die Werkstatt im Betrieb).
func _place_stations() -> void:
	var sess: GameSession = GameManager.session
	var room: DefsBase.RoomDef = sess.defs.base.hand_room_def()
	for sd: DefsHandStations.StationDef in sess.defs.base.hand.stations:
		var at: Vector2i = HandSpots.anchor(sd.step) + room.rect.position
		sess.apply(GameCommand.station_place(sd.id, at.x, at.y))


func _shot(state: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var file: String = "%s/%s_de_%dx%d.png" % [OUT_DIR, state, SIZE.x, SIZE.y]
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://").path_join(OUT_DIR)
	)
	img.save_png(ProjectSettings.globalize_path("res://").path_join(file))
	print(
		(
			"SCREENSHOT: %s (%dx%d) [%d Draw-Calls, %d Dreiecke]"
			% [
				file,
				img.get_width(),
				img.get_height(),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			]
		)
	)
