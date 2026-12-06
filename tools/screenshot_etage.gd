extends Node
## Screenshots des 1. Obergeschosses (Vorstandsetage), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/screenshot_etage.tscn [-- --only=<zustand>,...]
## Zustände (DE, 1280x720, nach `build/screenshots/`): `etage_treppe_gesperrt` (Absperrband am
## Fuß), `etage_treppe` (offene Treppe), `etage_lounge`, `etage_buero`, `etage_balkon` (Blick vom
## Balkon), `etage_balkon_unten` (Blick vom Geländer nach unten auf Hang und Büsche),
## `etage_balkon_schild` (Schild Frischluftzone), `etage_balkon_zurueck` (zurück zur Glastür),
## `etage_grundriss` (Draufsicht ohne
## Decke), `etage_fahrstuhl` (Platzhalterschacht).

const OUT_DIR: String = "build/screenshots"
const SIZE: Vector2i = Vector2i(1280, 720)
const WARMUP_FRAMES: int = 12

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
	st.base.rooms.append("hall_a")
	st.base.rooms.append("hall_b")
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
	await _shots()
	AudioManager.quit_tree(0)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _want(state: String) -> bool:
	return _only.is_empty() or _only.has(state)


func _look(at: Vector3, target: Vector3, fov: float = 75.0) -> void:
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = fov
	_cam.make_current()
	_cam.global_position = at
	_cam.look_at(target, Vector3.UP)


func _shots() -> void:
	if _want("etage_treppe_gesperrt"):
		_look(Vector3(39.2, 1.7, 12.2), Vector3(42.0, 1.4, 8.6))
		await _frames(WARMUP_FRAMES)
		await _shot("etage_treppe_gesperrt")
	var res: CommandResult = GameManager.submit(GameCommand.room_unlock("upper"))
	print("SCREENSHOT: Obergeschoss freischalten: %s" % ("ok" if res.ok else res.reason))
	await _frames(WARMUP_FRAMES * 3)
	await get_tree().create_timer(0.6).timeout
	var shots: Array = [
		["etage_treppe", Vector3(39.2, 1.7, 12.2), Vector3(42.0, 2.4, 8.4), 75.0],
		["etage_lounge", Vector3(39.4, 5.4, 8.0), Vector3(46.0, 4.9, 11.5), 78.0],
		["etage_buero", Vector3(44.0, 5.4, 15.8), Vector3(42.0, 4.8, 22.5), 78.0],
		["etage_balkon", Vector3(49.6, 5.4, 10.0), Vector3(60.0, 4.5, 10.0), 80.0],
		["etage_balkon_unten", Vector3(50.9, 5.4, 10.0), Vector3(57.0, -1.5, 9.0), 80.0],
		["etage_balkon_schild", Vector3(49.9, 5.3, 11.8), Vector3(49.9, 4.5, 6.9), 75.0],
		["etage_balkon_zurueck", Vector3(50.6, 5.2, 12.2), Vector3(44.0, 4.9, 9.0), 80.0],
		["etage_balkon_seite", Vector3(50.6, 5.4, 12.4), Vector3(56.0, 4.6, 22.0), 80.0],
		["etage_fahrstuhl", Vector3(44.0, 5.2, 18.5), Vector3(45.6, 4.8, 24.0), 75.0],
	]
	for sh: Array in shots:
		if _want(sh[0] as String):
			_look(sh[1] as Vector3, sh[2] as Vector3, sh[3] as float)
			await get_tree().create_timer(0.5).timeout
			await _frames(WARMUP_FRAMES)
			await _shot(sh[0] as String)
	if _want("etage_grundriss"):
		var ceil_node: Node = _base.upper.get_node_or_null("Shell/Ceiling")
		if ceil_node != null:
			(ceil_node as Node3D).visible = false
		_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		_cam.size = 30.0
		_cam.make_current()
		_cam.global_position = Vector3(45.0, 100.0, 14.0)
		_cam.look_at(Vector3(45.0, 0.0, 14.0), Vector3(0.0, 0.0, -1.0))
		await _frames(WARMUP_FRAMES)
		await _shot("etage_grundriss")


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
