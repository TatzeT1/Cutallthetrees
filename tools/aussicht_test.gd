extends Node3D
## Testszene der Fensteraussicht (`OutsideView`): eine Wand mit großem Fensterband und ein Anker
## `outside_anchor` an der Außenseite. Screenshots (DE, 1280x720, Forward+/Vulkan):
##   godot --rendering-driver vulkan res://tools/aussicht_test.tscn [-- --only=<zustand>,...]
## Zustände (nach `build/screenshots/`): `aussicht_nah` (Blick frontal aus dem Raum),
## `aussicht_seitlich` (andere Kameraposition: Parallaxe zwischen Nähe und Ferne),
## `aussicht_abend` (Stimmung Abend), `aussicht_gewitter` (Stimmung Gewitter).
## Dazu Draw-Calls, Dreiecke und Bildzeit je Bild in der Ausgabe.

const OUT_DIR: String = "build/screenshots"
const SIZE: Vector2i = Vector2i(1280, 720)
const WARMUP_FRAMES: int = 6
const WINDOW_W: float = 14.0
const WINDOW_BOTTOM: float = 0.9
const WINDOW_TOP: float = 3.4
const WALL_H: float = 4.0
const ROOM_W: float = 22.0
const ROOM_D: float = 9.0

var view: OutsideView = null
var anchor: Node3D = null
var _cam: Camera3D = null
var _only: PackedStringArray = PackedStringArray()


func _ready() -> void:
	AudioManager.enabled = false
	TranslationServer.set_locale("de")
	get_window().size = SIZE
	get_window().content_scale_size = SIZE
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	_build_room()
	anchor = Node3D.new()
	anchor.name = "outside_anchor"
	add_child(anchor)
	view = OutsideView.attach(anchor, &"morgen", ROOM_W)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.far = 400.0
	add_child(_cam)
	await _frames(WARMUP_FRAMES)
	if _want("aussicht_nah"):
		view.set_mood(&"morgen")
		_look(Vector3(0.0, 1.7, 3.5), Vector3(0.0, 2.0, -12.0))
		await _shot("aussicht_nah")
	if _want("aussicht_seitlich"):
		view.set_mood(&"morgen")
		_look(Vector3(-6.0, 1.7, 3.5), Vector3(2.0, 2.0, -12.0))
		await _shot("aussicht_seitlich")
	if _want("aussicht_abend"):
		view.set_mood(&"abend")
		_look(Vector3(0.0, 1.7, 3.5), Vector3(0.0, 2.0, -12.0))
		await _shot("aussicht_abend")
	if _want("aussicht_gewitter"):
		view.set_mood(&"gewitter")
		_look(Vector3(0.0, 1.7, 3.5), Vector3(0.0, 2.0, -12.0))
		await _shot("aussicht_gewitter")
	# Variante B: Panoramen des Users auf einem Zylinder-Segment vor der Blender-Kugel.
	view.set_variant(&"b")
	view.set_mood(&"morgen")
	if _want("aussicht_nah_b"):
		_look(Vector3(0.0, 1.7, 3.5), Vector3(0.0, 2.0, -12.0))
		await _shot("aussicht_nah_b")
	if _want("aussicht_seitlich_b"):
		_look(Vector3(-6.0, 1.7, 3.5), Vector3(2.0, 2.0, -12.0))
		await _shot("aussicht_seitlich_b")
	if _want("aussicht_abend_b"):
		view.set_mood(&"abend")
		_look(Vector3(0.0, 1.7, 3.5), Vector3(0.0, 2.0, -12.0))
		await _shot("aussicht_abend_b")
	view.set_variant(&"a")
	print(
		(
			"AUSSICHT: Baeume=%d Pflanzen=%d Lianen=%d Fern=%d Dreiecke=%d"
			% [
				view.tree_count(),
				view.plant_count(),
				view.liana_count(),
				view.mid_count(),
				view.triangle_count()
			]
		)
	)
	get_tree().quit()


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _want(state: String) -> bool:
	return _only.is_empty() or _only.has(state)


func _look(at: Vector3, target: Vector3) -> void:
	_cam.make_current()
	_cam.global_position = at
	_cam.look_at(target, Vector3.UP)


## Raum mit Fensterwand bei z = 0 (Außenseite zeigt nach -Z).
func _build_room() -> void:
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.4, 0.5, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.78)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 30.0, 0.0)
	sun.light_energy = 1.1
	add_child(sun)
	var wall: StandardMaterial3D = StandardMaterial3D.new()
	wall.albedo_color = Color(0.62, 0.6, 0.56)
	var floor_mat: StandardMaterial3D = StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.32, 0.3, 0.28)
	var half: float = ROOM_W * 0.5
	var win_half: float = WINDOW_W * 0.5
	var side_w: float = half - win_half
	# Wand bei z = 0: links und rechts vom Fensterband, darüber und darunter.
	_box(
		"WandL",
		Vector3(-half + side_w * 0.5, WALL_H * 0.5, 0.0),
		Vector3(side_w, WALL_H, 0.3),
		wall
	)
	_box(
		"WandR", Vector3(half - side_w * 0.5, WALL_H * 0.5, 0.0), Vector3(side_w, WALL_H, 0.3), wall
	)
	_box(
		"Brüstung",
		Vector3(0.0, WINDOW_BOTTOM * 0.5, 0.0),
		Vector3(WINDOW_W, WINDOW_BOTTOM, 0.3),
		wall
	)
	_box(
		"Sturz",
		Vector3(0.0, (WINDOW_TOP + WALL_H) * 0.5, 0.0),
		Vector3(WINDOW_W, WALL_H - WINDOW_TOP, 0.3),
		wall
	)
	_box("Boden", Vector3(0.0, -0.1, ROOM_D * 0.5), Vector3(ROOM_W, 0.2, ROOM_D), floor_mat)
	_box("Decke", Vector3(0.0, WALL_H + 0.1, ROOM_D * 0.5), Vector3(ROOM_W, 0.2, ROOM_D), wall)
	_box("Seite L", Vector3(-half, WALL_H * 0.5, ROOM_D * 0.5), Vector3(0.3, WALL_H, ROOM_D), wall)
	_box("Seite R", Vector3(half, WALL_H * 0.5, ROOM_D * 0.5), Vector3(0.3, WALL_H, ROOM_D), wall)
	_box("Rückwand", Vector3(0.0, WALL_H * 0.5, ROOM_D), Vector3(ROOM_W, WALL_H, 0.3), wall)
	# Fensterpfosten
	for i: int in 5:
		var x: float = -win_half + WINDOW_W * float(i) / 4.0
		_box(
			"Pfosten%d" % i,
			Vector3(x, (WINDOW_BOTTOM + WINDOW_TOP) * 0.5, 0.0),
			Vector3(0.18, WINDOW_TOP - WINDOW_BOTTOM, 0.3),
			wall
		)
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = Vector3(0.0, 3.4, 4.5)
	lamp.omni_range = 12.0
	lamp.light_energy = 0.6
	add_child(lamp)


func _box(n: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var m: MeshInstance3D = MeshInstance3D.new()
	var b: BoxMesh = BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.name = n
	m.position = pos
	add_child(m)


func _shot(state: String) -> void:
	await _frames(WARMUP_FRAMES)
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
