extends Node3D
## M0.5-Rendering-Spike (Wegwerf-Code). Baut Wald, Kamera, Licht und HUD,
## misst Frame-Zeiten, schreibt das Frame-Time-Log und fährt den Benchmark.
##
## Startargumente (nach "--"):
##   --benchmark            Benchmark sofort starten
##   --bench-seconds=10     Messzeit pro Szenario
##   --quit-when-done       nach dem Benchmark beenden
##   --trees=50000          Anzahl Bäume (Gitter, aufgerundet auf Quadratzahl)
##   --chunk=16             Bäume pro Chunk-Kante
##   --lod=110              Distanz (m), ab der das Fern-LOD greift
##   --out=DIR              Ausgabeordner für Logs/Ergebnisse (Default user://)
##   --no-log               kein Frame-Time-Log
##   --shots=PREFIX         Screenshot-Modus (verify.sh), danach beenden

const VERSION: String = "0.5.0"
const SEED: int = 4711
const SPACING: float = 2.0
const DEFAULT_TREES: int = 50000
const DEFAULT_CHUNK: int = 16
const DEFAULT_LOD: float = 110.0
const ZOOM_DIST: Array[float] = [70.0, 560.0]
const ZOOM_PITCH: Array[float] = [-42.0, -62.0]
const ZOOM_NAMES: Array[String] = ["1 (nah)", "2 (fern)"]
const ZOOM_FLIGHT_S: float = 1.6
const ZOOM_FLIP_EVERY_S: float = 2.0
const AUTO_RATE: float = 0.05  # Anteil des Waldes pro Sekunde
const ORBIT_DEG_PER_S: float = 12.0
const START_YAW: float = 35.0
const WINDOW_S: float = 1.0

var layout: SpikeForestLayout
var clearing: SpikeClearingState
var renderer: SpikeForestRenderer
var hud: SpikeHud
var camera: Camera3D
var sun: DirectionalLight3D
var bench: SpikeBenchmark
var frame_log: SpikeFrameLog = SpikeFrameLog.new()
var _trees: int = DEFAULT_TREES
var _chunk: int = DEFAULT_CHUNK
var _lod: float = DEFAULT_LOD
var _out_dir: String = "user://"
var _bench_seconds: float = 10.0
var _bench_on_start: bool = false
var _quit_when_done: bool = false
var _logging: bool = true
var _shots_prefix: String = ""
var _yaw: float = START_YAW
var _zoom_blend: float = 0.0
var _zoom_target: int = 0
var _zoom_tween: Tween
var _auto: bool = false
var _auto_fraction: float = 0.0
var _visible_tris: int = 0
var _last_usec: int = 0
var _start_usec: int = 0
var _frame_ms: float = 0.0
var _window: SpikeFrameStats = SpikeFrameStats.new()
var _window_start_usec: int = 0
var _window_summary: Dictionary = {}
var _hud_timer: float = 0.0
var _last_bench_text: String = ""


func _ready() -> void:
	_parse_args()
	get_window().title = "KAHLSCHLAG Rendering-Spike %s" % VERSION
	_build_world()
	var t0: int = Time.get_ticks_msec()
	layout = SpikeForestLayout.new()
	layout.build(SpikeForestLayout.side_for(_trees), _chunk, SPACING, SEED)
	clearing = SpikeClearingState.new(layout)
	renderer = SpikeForestRenderer.new()
	renderer.name = "Forest"
	renderer.lod_distance = _lod
	add_child(renderer)
	renderer.setup(layout, clearing)
	print(
		(
			"SPIKE: %d Bäume, %d Chunks, Nah %d / Fern %d Dreiecke, Aufbau %d ms"
			% [
				layout.tree_count,
				layout.chunk_count(),
				renderer.near_triangles,
				renderer.far_triangles,
				Time.get_ticks_msec() - t0,
			]
		)
	)
	_build_hud()
	_apply_camera()
	if _logging:
		var path: String = _out_dir.path_join("logs/frametimes_%s.csv" % _stamp())
		if frame_log.open(path):
			print("SPIKE_LOG: %s" % ProjectSettings.globalize_path(path))
	_last_usec = Time.get_ticks_usec()
	_start_usec = _last_usec
	_window_start_usec = _last_usec
	if not _shots_prefix.is_empty():
		_run_shots.call_deferred()
	elif _bench_on_start:
		start_benchmark.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if frame_log != null:
			frame_log.close()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	_frame_ms = (now - _last_usec) / 1000.0
	_last_usec = now
	# Alle Pässe inkl. Schatten; das Budget aus Plan 3.4 gilt nur für den sichtbaren Pass.
	var tris: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	_visible_tris = get_viewport().get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var draws: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var objects: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME
	)
	_window.add(_frame_ms)
	if now - _window_start_usec >= int(WINDOW_S * 1e6):
		_window_summary = _window.summary()
		_window.clear()
		_window_start_usec = now
	var dt: float = _frame_ms / 1000.0
	if bench != null and bench.is_running():
		_drive_benchmark(tris, draws)
	else:
		_manual_controls(dt)
	_apply_camera()
	_log_frame(now, tris, draws, objects)
	_hud_timer -= dt
	if _hud_timer <= 0.0:
		_hud_timer = 0.25
		hud.set_stats_text(_stats_text(tris, draws, objects))


func _unhandled_input(event: InputEvent) -> void:
	if bench != null and bench.is_running():
		if event is InputEventKey and (event as InputEventKey).pressed:
			if (event as InputEventKey).keycode == KEY_ESCAPE:
				_abort_benchmark()
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		pick_at_screen(mb.position)
		return
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	_handle_key(key)


## Strahl von der Kamera durch den Bildschirmpunkt, Gitter-Lookup entlang des
## Strahls gegen die Kronenkugeln (erster stehender Baum). Trifft der Strahl keine
## Krone (z. B. Klick auf einen Stamm), Rückfall auf Bodenebene + Gitter-Lookup.
## Rodet den Baum. Gibt seine ID oder -1.
func pick_at_screen(screen_pos: Vector2) -> int:
	var from: Vector3 = camera.project_ray_origin(screen_pos)
	var dir: Vector3 = camera.project_ray_normal(screen_pos)
	var id: int = clearing.pick_ray(from, dir)
	if id < 0:
		var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
		if hit == null:
			return -1
		id = clearing.pick(hit as Vector3)
	if id < 0:
		return -1
	var c: int = clearing.clear_tree(id)
	if c >= 0:
		renderer.rebuild_chunk(c)
		renderer.update_visible_counts()
		renderer.show_marker(layout.positions[id])
	return id


func set_forest_remaining(fraction: float) -> void:
	_auto_fraction = clampf(1.0 - fraction, 0.0, 1.0)
	clearing.set_cleared_fraction(_auto_fraction)
	renderer.update_visible_counts()
	if hud != null:
		hud.set_forest_value(fraction)


func reset_forest() -> void:
	_auto = false
	for c: int in clearing.reset_manual():
		renderer.rebuild_chunk(c)
	renderer.hide_marker()
	set_forest_remaining(1.0)


func toggle_zoom() -> void:
	fly_to_zoom(1 - _zoom_target)


func fly_to_zoom(target: int) -> void:
	_zoom_target = target
	if _zoom_tween != null:
		_zoom_tween.kill()
	_zoom_tween = create_tween()
	(
		_zoom_tween
		. tween_property(self, "_zoom_blend", float(target), ZOOM_FLIGHT_S)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)


func set_zoom_instant(target: int) -> void:
	if _zoom_tween != null:
		_zoom_tween.kill()
		_zoom_tween = null
	_zoom_target = target
	_zoom_blend = float(target)
	_apply_camera()


func start_benchmark() -> void:
	if bench != null and bench.is_running():
		return
	hud.hide_result()
	_auto = false
	hud.set_controls_enabled(false)
	bench = SpikeBenchmark.new(_bench_seconds)
	bench.start()
	print("SPIKE_BENCH: Start, %.1f s pro Szenario" % _bench_seconds)
	print("SPIKE_BENCH_SCENARIOS: %d" % SpikeBenchmark.SCENARIOS.size())
	_apply_scenario()


func sysinfo() -> Dictionary:
	var win: Window = get_window()
	return {
		"Datum": Time.get_datetime_string_from_system(false, true),
		"Spike": VERSION,
		"System": "%s %s" % [OS.get_name(), OS.get_version()],
		"CPU": "%s (%d Threads)" % [OS.get_processor_name(), OS.get_processor_count()],
		"GPU": RenderingServer.get_video_adapter_name(),
		"GPU-Hersteller": RenderingServer.get_video_adapter_vendor(),
		"Grafik-API": RenderingServer.get_video_adapter_api_version(),
		"Treiber": RenderingServer.get_current_rendering_driver_name(),
		"Auflösung": "%dx%d" % [win.size.x, win.size.y],
		"Fenster": _window_mode_name(),
		"VSync": _vsync_name(),
		"Bäume": "%s in %d Chunks" % [_fmt_int(layout.tree_count), layout.chunk_count()],
		"Mesh": "nah %d / fern %d Dreiecke" % [renderer.near_triangles, renderer.far_triangles],
	}


func _parse_args() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for arg: String in args:
		var value: String = arg.get_slice("=", 1) if arg.contains("=") else ""
		if arg == "--benchmark":
			_bench_on_start = true
		elif arg == "--quit-when-done":
			_quit_when_done = true
		elif arg == "--no-log":
			_logging = false
		elif arg.begins_with("--bench-seconds="):
			_bench_seconds = maxf(0.05, value.to_float())
		elif arg.begins_with("--trees="):
			_trees = clampi(value.to_int(), 1, SpikeForestLayout.MAX_TREES)
		elif arg.begins_with("--chunk="):
			_chunk = maxi(1, value.to_int())
		elif arg.begins_with("--lod="):
			_lod = maxf(1.0, value.to_float())
		elif arg.begins_with("--out="):
			_out_dir = value
		elif arg.begins_with("--shots="):
			_shots_prefix = value


func _build_world() -> void:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.42, 0.62, 0.85)
	sky_mat.sky_horizon_color = Color(0.78, 0.85, 0.9)
	sky_mat.ground_horizon_color = Color(0.78, 0.85, 0.9)
	sky_mat.ground_bottom_color = Color(0.2, 0.32, 0.18)
	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	var world_env: WorldEnvironment = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 55.0
	camera.near = 0.5
	camera.far = 3000.0
	add_child(camera)
	camera.make_current()


func _build_hud() -> void:
	hud = SpikeHud.new()
	add_child(hud)
	# Während des Benchmarks sind die Bedienelemente gesperrt (Messung nicht verfälschen).
	hud.forest_changed.connect(_on_hud_forest)
	hud.zoom_pressed.connect(_unless_benchmark.bind(toggle_zoom))
	hud.auto_pressed.connect(_unless_benchmark.bind(_toggle_auto))
	hud.benchmark_pressed.connect(start_benchmark)
	hud.folder_pressed.connect(_open_folder)
	hud.reset_pressed.connect(_unless_benchmark.bind(reset_forest))


func _benchmark_running() -> bool:
	return bench != null and bench.is_running()


func _unless_benchmark(action: Callable) -> void:
	if not _benchmark_running():
		action.call()


func _on_hud_forest(fraction: float) -> void:
	if _benchmark_running():
		hud.set_forest_value(1.0 - clearing.cleared_fraction())
		return
	set_forest_remaining(fraction)


func _handle_key(key: InputEventKey) -> void:
	match key.keycode:
		KEY_Z:
			toggle_zoom()
		KEY_SPACE:
			set_forest_remaining(1.0 - clearing.cleared_fraction() - 0.01)
		KEY_PLUS, KEY_KP_ADD, KEY_EQUAL:
			set_forest_remaining(1.0 - clearing.cleared_fraction() + 0.05)
		KEY_MINUS, KEY_KP_SUBTRACT:
			set_forest_remaining(1.0 - clearing.cleared_fraction() - 0.05)
		KEY_A:
			_toggle_auto()
		KEY_R:
			reset_forest()
		KEY_B:
			start_benchmark()
		KEY_V:
			var on: bool = DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
			DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_DISABLED if on else DisplayServer.VSYNC_ENABLED
			)
		KEY_F11:
			var fs: bool = get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if fs else Window.MODE_FULLSCREEN
		KEY_L:
			renderer.set_lod_enabled(not renderer.lod_enabled)
		KEY_S:
			renderer.set_shadows_enabled(not renderer.shadows_enabled)
			sun.shadow_enabled = renderer.shadows_enabled
		KEY_O:
			_open_folder()
		KEY_F1:
			hud.toggle_overlay()
		KEY_ESCAPE:
			hud.hide_result()


func _manual_controls(dt: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		_yaw += 60.0 * dt
	if Input.is_key_pressed(KEY_E):
		_yaw -= 60.0 * dt
	if _auto:
		# Float-Akkumulator: unabhängig von der Framerate (kein Runden pro Frame).
		var f: float = minf(1.0, _auto_fraction + AUTO_RATE * dt)
		if f >= 1.0:
			_auto = false
		set_forest_remaining(1.0 - f)


func _toggle_auto() -> void:
	_auto = not _auto
	if _auto and clearing.cleared_fraction() >= 1.0:
		set_forest_remaining(1.0)
	_auto_fraction = clearing.cleared_fraction()


func _apply_camera() -> void:
	var t: float = clampf(_zoom_blend, 0.0, 1.0)
	var dist: float = exp(lerpf(log(ZOOM_DIST[0]), log(ZOOM_DIST[1]), t))
	var pitch: float = lerpf(ZOOM_PITCH[0], ZOOM_PITCH[1], t)
	var b: Basis = Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(_yaw), 0.0))
	camera.transform = Transform3D(b, b.z * dist)


func _apply_scenario() -> void:
	var sc: Dictionary = bench.current()
	for c: int in clearing.reset_manual():
		renderer.rebuild_chunk(c)
	renderer.hide_marker()
	renderer.set_lod_enabled(sc["lod"] as bool)
	_yaw = START_YAW
	set_zoom_instant(sc["zoom"] as int)
	set_forest_remaining(sc["forest"] as float)


func _drive_benchmark(tris: int, draws: int) -> void:
	if bench.advance(_frame_ms, tris, draws, _visible_tris):
		_apply_scenario()
	if bench.is_done():
		_finish_benchmark()
		return
	var sc: Dictionary = bench.current()
	var t: float = bench.scenario_time()
	match sc["mode"] as int:
		SpikeBenchmark.Mode.ORBIT:
			_yaw = START_YAW + t * ORBIT_DEG_PER_S
		SpikeBenchmark.Mode.ZOOM_FLIP:
			var target: int = 1 - (floori(t / ZOOM_FLIP_EVERY_S) % 2)
			if target != _zoom_target:
				fly_to_zoom(target)
		SpikeBenchmark.Mode.AUTO_CLEAR:
			set_forest_remaining(1.0 - bench.measure_progress())
	var phase: String = "Aufwärmen" if bench.is_warming_up() else "Messung"
	(
		hud
		. set_benchmark_banner(
			(
				"Benchmark %d/%d: %s  –  %s %.0f %%  (Esc bricht ab)"
				% [
					bench.index() + 1,
					SpikeBenchmark.SCENARIOS.size(),
					str(sc["label"]),
					phase,
					bench.measure_progress() * 100.0,
				]
			)
		)
	)


func _finish_benchmark() -> void:
	hud.set_benchmark_banner("")
	hud.set_controls_enabled(true)
	renderer.set_lod_enabled(true)
	set_zoom_instant(0)
	set_forest_remaining(1.0)
	var info: Dictionary = sysinfo()
	var stamp: String = _stamp()
	var csv_path: String = _out_dir.path_join("benchmark_%s.csv" % stamp)
	var txt_path: String = _out_dir.path_join("benchmark_%s.txt" % stamp)
	var text: String = bench.results_text(info)
	var csv: String = bench.results_csv()
	_write_file(csv_path, csv)
	_write_file(txt_path, text)
	_write_file(_out_dir.path_join("benchmark_latest.txt"), text)
	_write_file(_out_dir.path_join("benchmark_latest.csv"), csv)
	for r: Dictionary in bench.results:
		print(
			(
				"SPIKE_BENCH: %-18s fps=%.1f p99=%.2fms frames=%d tris=%d/%d draws=%d"
				% [
					str(r["id"]),
					r["avg_fps"] as float,
					r["p99_ms"] as float,
					r["frames"] as int,
					r["avg_visible_triangles"] as int,
					r["avg_triangles"] as int,
					r["avg_draw_calls"] as int,
				]
			)
		)
	print("SPIKE_BENCH_FILE: %s" % ProjectSettings.globalize_path(txt_path))
	_last_bench_text = (
		text + "\nGespeichert in:\n" + ProjectSettings.globalize_path(txt_path) + "\n(+ .csv)"
	)
	hud.show_result(_last_bench_text)
	if _quit_when_done:
		get_tree().quit(0)


func _abort_benchmark() -> void:
	bench = null
	hud.set_benchmark_banner("")
	hud.set_controls_enabled(true)
	renderer.set_lod_enabled(true)
	set_zoom_instant(0)
	set_forest_remaining(1.0)
	print("SPIKE_BENCH: abgebrochen")


func _log_frame(now: int, tris: int, draws: int, objects: int) -> void:
	if not frame_log.is_open():
		return
	var scenario: String = "-"
	if bench != null and bench.is_running():
		scenario = str(bench.current()["id"])
	(
		frame_log
		. log_frame(
			PackedStringArray(
				[
					"%.4f" % ((now - _start_usec) / 1e6),
					"%.3f" % _frame_ms,
					"%.1f" % Engine.get_frames_per_second(),
					str(_visible_tris),
					str(tris),
					str(draws),
					str(objects),
					str(renderer.total_visible()),
					"%.2f" % (clearing.cleared_fraction() * 100.0),
					"%.2f" % _zoom_blend,
					"1" if renderer.lod_enabled else "0",
					scenario,
				]
			)
		)
	)


func _stats_text(tris: int, draws: int, objects: int) -> String:
	var w: Dictionary = _window_summary
	var win: Window = get_window()
	var lines: PackedStringArray = [
		"KAHLSCHLAG Rendering-Spike %s (M0.5)" % VERSION,
		"fps         %.0f   (VSync %s)" % [Engine.get_frames_per_second(), _vsync_name()],
		(
			"Frame ms    avg %.2f  min %.2f  max %.2f  p99 %.2f  (letzte %.0f s)"
			% [
				w.get("avg_ms", 0.0) as float,
				w.get("min_ms", 0.0) as float,
				w.get("max_ms", 0.0) as float,
				w.get("p99_ms", 0.0) as float,
				WINDOW_S,
			]
		),
		(
			"Dreiecke    %s sichtbar (Budget 3.000.000)  |  %s inkl. Schatten"
			% [_fmt_int(_visible_tris), _fmt_int(tris)]
		),
		"Draw-Calls  %d   Objekte %d" % [draws, objects],
		(
			"Bäume       %s gesamt | %s sichtbar | %.1f %% gerodet | %d angeklickt"
			% [
				_fmt_int(layout.tree_count),
				_fmt_int(renderer.total_visible()),
				clearing.cleared_fraction() * 100.0,
				clearing.manual_count(),
			]
		),
		(
			"Zoomstufe   %s   LOD %s (%.0f m)   Schatten %s   Auto-Rodung %s"
			% [
				ZOOM_NAMES[_zoom_target],
				"an" if renderer.lod_enabled else "AUS",
				renderer.lod_distance,
				"an" if renderer.shadows_enabled else "aus",
				"an" if _auto else "aus",
			]
		),
		(
			"Mesh        nah %d / fern %d Dreiecke, %d Chunks à %dx%d"
			% [
				renderer.near_triangles,
				renderer.far_triangles,
				layout.chunk_count(),
				layout.chunk_side,
				layout.chunk_side,
			]
		),
		(
			"GPU         %s  (%s, %s)"
			% [
				RenderingServer.get_video_adapter_name(),
				RenderingServer.get_current_rendering_driver_name(),
				RenderingServer.get_video_adapter_api_version(),
			]
		),
		"CPU         %s" % OS.get_processor_name(),
		"Auflösung   %dx%d  %s" % [win.size.x, win.size.y, _window_mode_name()],
	]
	if frame_log.is_open():
		lines.append(
			(
				"Log         %s (%s Zeilen)"
				% [
					ProjectSettings.globalize_path(frame_log.path),
					_fmt_int(frame_log.lines_written)
				]
			)
		)
	return "\n".join(lines)


func _open_folder() -> void:
	var dir: String = ProjectSettings.globalize_path(_out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	OS.shell_show_in_file_manager(dir, true)


func _write_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("SPIKE: Datei nicht schreibbar: %s" % path)
		return
	f.store_string(text)
	f.close()


func _window_mode_name() -> String:
	match get_window().mode:
		Window.MODE_FULLSCREEN:
			return "Vollbild"
		Window.MODE_EXCLUSIVE_FULLSCREEN:
			return "Vollbild (exklusiv)"
		Window.MODE_MAXIMIZED:
			return "Fenster (maximiert)"
		_:
			return "Fenster"


func _vsync_name() -> String:
	return "aus" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "an"


func _stamp() -> String:
	return Time.get_datetime_string_from_system(false, false).replace(":", "-").replace("T", "_")


static func _fmt_int(n: int) -> String:
	var s: String = str(absi(n))
	var out: String = ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# --- Screenshot-Modus (verify.sh) -------------------------------------------


func _run_shots() -> void:
	var ok: bool = true
	await _settle(15)
	set_zoom_instant(0)
	ok = await _shot("nah_100") and ok
	# Klick auf die sichtbare Krone eines Baums nahe der Bildmitte: genau dieser
	# Baum muss gerodet werden (nicht einer dahinter).
	var target: int = _tall_tree_near_center()
	var s: float = layout.scales[target] if target >= 0 else 1.0
	var aim: Vector3 = Vector3.ZERO
	if target >= 0:
		aim = layout.positions[target] + Vector3(0.0, 3.2 * s, 0.0)
	var id: int = pick_at_screen(camera.unproject_position(aim))
	var picked_ok: bool = (
		target >= 0 and id == target and clearing.is_manual(id) and clearing.manual_count() == 1
	)
	print("SPIKE_PICK: %s (Ziel %d, gerodet %d)" % ["ok" if picked_ok else "FEHLER", target, id])
	ok = ok and picked_ok
	ok = await _shot("nah_100_pick") and ok
	set_zoom_instant(1)
	ok = await _shot("fern_100") and ok
	set_forest_remaining(0.5)
	ok = await _shot("fern_50") and ok
	_quit_when_done = false
	start_benchmark()
	while bench.is_running():
		await get_tree().process_frame
	ok = await _shot("benchmark") and ok
	frame_log.close()
	get_tree().quit(0 if ok else 1)


## Stehender Baum mit der größten Skalierung im Umkreis von 6 m um den
## Bodenpunkt in der Bildmitte (hohe Krone, wird von Vordermännern nicht verdeckt).
func _tall_tree_near_center() -> int:
	var center: Vector2 = Vector2(get_viewport().get_visible_rect().size) * 0.5
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(
		camera.project_ray_origin(center), camera.project_ray_normal(center)
	)
	if hit == null:
		return -1
	var cell: Vector2i = layout.cell_of(hit as Vector3)
	var best: int = -1
	for dz: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var gx: int = cell.x + dx
			var gz: int = cell.y + dz
			if gx < 0 or gz < 0 or gx >= layout.side or gz >= layout.side:
				continue
			var id: int = gz * layout.side + gx
			if clearing.is_cleared(id):
				continue
			if best < 0 or layout.scales[id] > layout.scales[best]:
				best = id
	return best


func _settle(frames: int) -> void:
	for _i: int in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _shot(name_suffix: String) -> bool:
	await _settle(6)
	var img: Image = get_viewport().get_texture().get_image()
	var path: String = "%s%s.png" % [_shots_prefix, name_suffix]
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	img.save_png(path)
	var blank: bool = _is_blank(img)
	print(
		(
			"SCREENSHOT: %s (%dx%d)%s"
			% [path, img.get_width(), img.get_height(), " LEER!" if blank else ""]
		)
	)
	return not blank


func _is_blank(img: Image) -> bool:
	if img.is_empty():
		return true
	var first: Color = img.get_pixel(0, 0)
	var step_x: int = maxi(1, floori(img.get_width() / 32.0))
	var step_y: int = maxi(1, floori(img.get_height() / 32.0))
	for y: int in range(0, img.get_height(), step_y):
		for x: int in range(0, img.get_width(), step_x):
			if not img.get_pixel(x, y).is_equal_approx(first):
				return false
	return true
