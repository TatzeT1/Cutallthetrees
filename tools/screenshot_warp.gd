extends Node
## Screenshots der Basis-Szene und des Warps (Basis-Umbau B7), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/screenshot_warp.tscn
## Zustände (DE, 1280x720, nach `build/screenshots/`): `basis_graubox` (Raum mit Teleporter),
## `teleport_warp_mitte` (Overlay in der Mitte des Warps), `teleport_warp_aufbau` (Materialisieren, Szene halb
## aufgebaut), `basis_welt_nach_warp` (Welt nach der Ankunft). Dazu Draw-Calls und Dreiecke je Bild in der Ausgabe.

const OUT_DIR: String = "build/screenshots"
const SIZE: Vector2i = Vector2i(1280, 720)
const WARMUP_FRAMES: int = 8
const STEP_S: float = 1.0 / 30.0

var _main: Node = null
var _host: SceneHost = null


func _ready() -> void:
	AudioManager.enabled = false
	SceneHost.prewarmed = true
	TranslationServer.set_locale("de")
	get_window().size = SIZE
	get_window().content_scale_size = Vector2i(1600, 900)
	GameManager.start_new(false)
	GameManager.frozen = true
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	_main.set("start_in_base", true)
	add_child(_main)
	_host = _main.get("scene_host") as SceneHost
	_host.set_process(false)
	for _i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	await _shot("basis_graubox")
	_host.go_world()
	var steps: int = 0
	while _host.warp_progress() < 1.1 and steps < 100:
		_host.advance(STEP_S)
		steps += 1
		await get_tree().process_frame
	await _shot("teleport_warp_mitte")
	var fx: TravelFx = _main.get("travel_fx") as TravelFx
	while fx.reveal < 0.45 and steps < 300:
		_host.advance(STEP_S)
		steps += 1
		await get_tree().process_frame
	await _shot("teleport_warp_aufbau")
	while _host.busy() and steps < 400:
		_host.advance(STEP_S)
		steps += 1
		await get_tree().process_frame
	for _i: int in WARMUP_FRAMES:
		await get_tree().process_frame
	await _shot("basis_welt_nach_warp")
	print("SCREENSHOT: Warp %.2f s, Szenentausch %d ms" % [_host.last_warp_s, _host.last_swap_ms])
	AudioManager.quit_tree(0)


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
