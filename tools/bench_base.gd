extends Node
## Benchmark der Basis je Ausbaustufe (Paket B13, Szenarien `base_s1_full` bis `base_s4_full`;
## `base_s3_full` ist das Abnahme-Szenario aus B8): alle Räume freigeschaltet, die Hallen mit
## Sägewerken gefüllt, drei Blickpunkte (Halle A, Halle B, große Halle). Misst im echten Fenster
## sichtbare Dreiecke, Schatten-Dreiecke, Draw-Calls und die Bildzeit. Grenzen (PLAN_BASIS B8):
## ≤ 3 Mio. Dreiecke inklusive Schatten, ≤ 400 Draw-Calls.
##   godot --rendering-driver vulkan res://tools/bench_base.tscn
## Ausgabe: `BENCH_BASE: <szenario> <blick> tris=… shadow=… total=… draws=… ms=…` und eine
## Zusammenfassung `BENCH_BASE_RESULT: ok|FAIL`.

const MAX_TRIS: int = 3_000_000
const MAX_DRAWS: int = 400
const WARMUP_FRAMES: int = 20
const MEASURE_FRAMES: int = 30
## Blickpunkte: Name, Standort, Ziel.
const VIEWS: Array[Array] = [
	["halle_a", Vector3(44.0, 1.7, -29.0), Vector3(10.0, 1.5, -14.0)],
	["halle_b", Vector3(50.0, 1.7, -4.0), Vector3(80.0, 2.0, -20.0)],
	["grosse_halle", Vector3(52.0, 1.7, -70.0), Vector3(80.0, 3.0, -90.0)],
]

var _main: Node = null
var _base: BaseWorld = null
var _cam: Camera3D = null
var _fail: bool = false


func _ready() -> void:
	AudioManager.enabled = false
	TranslationServer.set_locale("de")
	get_window().size = Vector2i(1280, 720)
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 5.0e9
	st.refinement_level = 1
	GameManager.start_with_state(st, false)
	GameManager.frozen = true
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.set("start_in_base", true)
	add_child(_main)
	var host: SceneHost = _main.get("scene_host") as SceneHost
	host.set_process(false)
	await _frames(10)
	_base = host.base
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_base.add_child(_cam)
	_fill()
	for stage: int in [1, 2, 3, 4]:
		GameManager.session.state.base.stage = stage
		await _frames(WARMUP_FRAMES)
		for v: Array in VIEWS:
			await _measure("base_s%d_full" % stage, v)
	print("BENCH_BASE_RESULT: %s" % ("FAIL" if _fail else "ok"))
	AudioManager.quit_tree(1 if _fail else 0)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


## Alle Räume auf, Werk mit Sägewerken und Bändern in den Hallen A und B.
func _fill() -> void:
	var st: GameState = GameManager.session.state
	st.upgrades["foundations"] = true
	var all: PackedStringArray = PackedStringArray()
	# BENCH_NO_UPPER=1: ohne Obergeschoss messen (Vergleich der Treppe und des Dachs allein).
	var skip_upper: bool = OS.get_environment("BENCH_NO_UPPER") != ""
	for r: DefsBase.RoomDef in GameManager.defs.base.rooms:
		if not (skip_upper and r.storey > 0):
			all.append(r.id)
	st.base.rooms = all
	var placed: int = 0
	for ox: int in [0, 25]:
		for i: int in 3:
			for j: int in 3:
				var r: CommandResult = GameManager.submit(
					GameCommand.f3_place("sawmill", ox + 4 + i * 6, 2 + j * 5)
				)
				placed += 1 if r.ok else 0
		for row: int in 3:
			GameManager.submit(GameCommand.f3_belt(ox + 1, 4 + row * 5, ox + 22, 4 + row * 5))
	print("BENCH_BASE: %d Saegewerke gesetzt" % placed)


func _measure(id: String, v: Array) -> void:
	_cam.make_current()
	_cam.global_position = v[1] as Vector3
	_cam.look_at(v[2] as Vector3, Vector3.UP)
	await _frames(6)
	var vp: Viewport = get_viewport()
	var tris: float = 0.0
	var shadow: float = 0.0
	var draws: float = 0.0
	var all_tris: float = 0.0
	var all_draws: float = 0.0
	var t0: int = Time.get_ticks_usec()
	for _i: int in MEASURE_FRAMES:
		await get_tree().process_frame
		tris += vp.get_render_info(
			Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
		)
		shadow += vp.get_render_info(
			Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
		)
		draws += vp.get_render_info(
			Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
		# Gesamtzähler der Render-Engine (alle Durchgänge samt UI), strengere Messung.
		all_tris += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		all_draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0 / float(MEASURE_FRAMES)
	var n: float = float(MEASURE_FRAMES)
	var total: float = maxf((tris + shadow) / n, all_tris / n)
	var draw_n: float = maxf(draws, all_draws) / n
	var ok: bool = total <= MAX_TRIS and draw_n <= MAX_DRAWS
	_fail = _fail or not ok
	print(
		(
			"BENCH_BASE: %s %s tris=%.0f shadow=%.0f total=%.0f draws=%.0f ms=%.1f %s"
			% [id, v[0], tris / n, shadow / n, total, draw_n, ms, "ok" if ok else "FAIL"]
		)
	)
