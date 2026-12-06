extends Node
## Screenshots der Basis-Fassade (Modulbausatz `assets/models/base/fassade/`), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/screenshot_fassade.tscn [-- --only=<zustand>,...]
## Zustände (DE, 1280x720, nach `build/screenshots/`): `fassade_aussen` (freie Kamera außerhalb,
## 3/4-Ansicht auf den Block mit Balkon, Referenz gesamt_aussen), `fassade_aussen_halle` (Blick an
## der Hallenwand entlang), `fassade_module` (alle Module nebeneinander) und `etage_balkon` (Blick
## vom Balkon an der Fassade entlang, Referenz blick_balkon).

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
	var res: CommandResult = GameManager.submit(GameCommand.room_unlock("upper"))
	print("SCREENSHOT: Obergeschoss freischalten: %s" % ("ok" if res.ok else res.reason))
	await _frames(WARMUP_FRAMES * 3)
	await get_tree().create_timer(0.6).timeout
	var shots: Array = [
		["etage_balkon", Vector3(49.8, 5.4, 11.8), Vector3(55.0, 4.6, 0.0), 80.0, false],
		["fassade_aussen", Vector3(68.0, 9.0, 34.0), Vector3(46.0, 4.5, 12.0), 62.0, true],
		["fassade_aussen_halle", Vector3(60.0, 4.0, 12.0), Vector3(66.0, 4.0, -2.0), 70.0, true],
	]
	for sh: Array in shots:
		if _want(sh[0] as String):
			_base.facade.force_visible(1 if (sh[4] as bool) else -1)
			_look(sh[1] as Vector3, sh[2] as Vector3, sh[3] as float)
			await get_tree().create_timer(0.5).timeout
			await _frames(WARMUP_FRAMES)
			await _shot(sh[0] as String)
	if _want("fassade_module"):
		_base.facade.force_visible(1)
		_module_sheet()
		await _frames(WARMUP_FRAMES)
		await _shot("fassade_module")


## Alle Module nebeneinander auf einer grauen Tafel weit außerhalb der Basis.
func _module_sheet() -> void:
	var root: Node3D = Node3D.new()
	root.name = "ModuleSheet"
	_base.add_child(root)
	var at: Vector3 = Vector3(200.0, 0.0, 200.0)
	root.position = at
	var back: MeshInstance3D = MeshInstance3D.new()
	var quad: BoxMesh = BoxMesh.new()
	quad.size = Vector3(30.0, 12.0, 0.2)
	var grey: StandardMaterial3D = StandardMaterial3D.new()
	grey.albedo_color = Color(0.45, 0.46, 0.48)
	grey.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	quad.material = grey
	back.mesh = quad
	back.position = Vector3(0.0, 4.6, -0.6)
	root.add_child(back)
	var light: DirectionalLight3D = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35.0, 20.0, 0.0)
	light.light_energy = 1.2
	root.add_child(light)
	var order: PackedStringArray = [
		FacadeBuilder.M_BETON,
		FacadeBuilder.M_WELL,
		FacadeBuilder.M_FENSTER,
		FacadeBuilder.M_GLAS,
		FacadeBuilder.M_PANEEL,
		FacadeBuilder.M_PFEILER,
		FacadeBuilder.M_DACH,
		FacadeBuilder.M_SOCKEL,
		FacadeBuilder.M_FALLROHR,
		FacadeBuilder.M_ROHRE,
		FacadeBuilder.M_KLIMA,
		FacadeBuilder.M_LUEFT,
		FacadeBuilder.M_LAMPE,
		FacadeBuilder.M_KUEBEL,
		FacadeBuilder.M_SCHUESSEL,
		FacadeBuilder.M_ANTENNE,
	]
	var fb: FacadeBuilder = _base.facade
	var cols: int = 8
	for i: int in order.size():
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = fb.module_mesh(order[i])
		var col: int = i % cols
		var row: int = floori(float(i) / float(cols))
		mi.position = Vector3(-12.6 + 3.6 * float(col), 6.8 - 5.2 * float(row), 0.0)
		mi.rotation.y = PI
		root.add_child(mi)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_cam.fov = 40.0
	_cam.make_current()
	_cam.global_position = at + Vector3(0.0, 4.6, 25.0)
	_cam.look_at(at + Vector3(0.0, 4.6, 0.0), Vector3.UP)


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
