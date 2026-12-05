class_name EgoBenchmark
extends Node
## Benchmark-Szenario der bodennahen Ego-Sicht (M2 Schritt 3, Plan 3.4 „neu messen“).
## Start: `kahlschlag.exe -- --benchmark` (die Argumente stehen nach `--`, weil Godot selbst
## eine Option --benchmark hat). Optionen:
##   --bench-seconds=5    Messzeit je Szenario (Standard 5 s, plus 1 s Aufwärmen; 15 Szenarien
##                        dauern damit gut 1,5 Minuten)
##   --bench-out=<ordner> Zielordner (Standard user://benchmark)
##   --quit-when-done     danach beenden
##   --bench-only=a,b     nur diese Szenario-IDs (M5.5 Teil 6)
## Läuft auf einem neuen Spiel ohne Speichern (der Spielstand wird nie berührt), dreht die
## Kamera je Szenario einmal im Kreis (oder läuft geradeaus, M5.5: Streaming) und schreibt
## CSV + Text (benchmark_<zeit>.* und
## benchmark_latest.*). fps unter llvmpipe/Xvfb sind bedeutungslos (Plan 1.4).

const DEFAULT_OUT: String = "user://benchmark"
## Bestand je Produzent P1–P9 im Benchmark: genug, damit jede Statisten-Art ihre
## Höchstzahl erreicht (P10 bleibt aus, sonst begänne das Kettenzug-Finale).
const EXTRAS_STOCK: int = 1000
const EXTRAS_PRODUCERS: int = 9
## Bildzeit (ms), ab der ein Ruckler protokolliert wird, und Höchstzahl je Szenario.
const HITCH_MS: float = 33.0
const HITCH_BIG_MS: float = 60.0
const HITCH_LOG_MAX: int = 12

var world: GameWorld
var banner: Label
var measure_s: float = 5.0
var out_dir: String = DEFAULT_OUT
var quit_when_done: bool = false
## Nur diese Szenario-IDs messen (leer = alle).
var only: PackedStringArray = []

var _run: BenchmarkRun
var _last_usec: int = 0
var _finished: bool = false
var _stream_prev: float = 0.0
var _hitches: Dictionary[String, int] = {}
## Je Szenario: Bilder über [constant HITCH_MS] und über [constant HITCH_BIG_MS] (Messzeit).
var _over33: Dictionary[String, int] = {}
var _over60: Dictionary[String, int] = {}


## Liest die Optionen aus den Startargumenten (nach `--`).
func configure(args: PackedStringArray) -> void:
	for arg: String in args:
		if arg.begins_with("--bench-seconds="):
			measure_s = maxf(arg.get_slice("=", 1).to_float(), 0.05)
		elif arg.begins_with("--bench-out="):
			out_dir = arg.get_slice("=", 1)
		elif arg == "--quit-when-done":
			quit_when_done = true
		elif arg.begins_with("--bench-only="):
			only = arg.get_slice("=", 1).split(",", false)


## true, wenn die Startargumente den Benchmark verlangen.
static func requested(args: PackedStringArray) -> bool:
	return args.has("--benchmark")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	FrameProf.enabled = true
	# Die Spielzeit steht, damit der Produzentenbestand der Statisten (M5) den Fortschritt
	# nicht verschiebt.
	GameManager.frozen = true
	# R4-06: Im Benchmark laufen die Szenarien vor start_new; die Defs müssen vorher geladen sein.
	GameManager.ensure_defs()
	_run = BenchmarkRun.new(measure_s, BenchmarkRun.filtered(only))
	_run.start()
	print("BENCH_SCENARIOS: %d" % _run.scenarios.size())
	print("BENCH: Start, %.1f s pro Szenario" % measure_s)
	_apply(_run.current())
	_last_usec = Time.get_ticks_usec()


## Ruckler-Zuordnung (Paket P): Bilder über [constant HITCH_MS] (höchstens [constant
## HITCH_LOG_MAX] je Szenario) mit Skriptzeit des Vorbilds und Streaming-Anteil. Liegt die
## Skriptzeit weit unter der Bildzeit, wartet das Bild auf die GPU bzw. den Treiber (z. B.
## Shader-Kompilierung); liegt sie darüber, ist es CPU-Arbeit im Hauptthread.
func _log_hitch(frame_ms: float, stream_ms: float, prof: String) -> void:
	if frame_ms < HITCH_MS or _run == null or not _run.is_running() or _run.is_warming_up():
		return
	var key: String = _run.current().id
	_over33[key] = _over33.get(key, 0) + 1
	if frame_ms >= HITCH_BIG_MS:
		_over60[key] = _over60.get(key, 0) + 1
	var n: int = _hitches.get(key, 0)
	if n >= HITCH_LOG_MAX:
		return
	_hitches[key] = n + 1
	print(
		(
			"BENCH_HITCH: %s t=%.2f frame_ms=%.1f script_ms=%.1f stream_ms=%.1f | %s"
			% [
				key,
				_run.scenario_time(),
				frame_ms,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				stream_ms,
				prof
			]
		)
	)


func _process(_delta: float) -> void:
	if _finished or world == null:
		return
	var prof_prev: String = FrameProf.take(1.0)
	var now: int = Time.get_ticks_usec()
	var frame_ms: float = float(now - _last_usec) / 1000.0
	_last_usec = now
	var vp: Viewport = get_viewport()
	var tris: int = vp.get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var draws: int = vp.get_render_info(
		Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME
	)
	var shadow_tris: int = vp.get_render_info(
		Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME
	)
	var stream_total: float = world.renderer.streamer.build_ms_main
	var stream_ms: float = maxf(stream_total - _stream_prev, 0.0)
	_stream_prev = stream_total
	var skeletons: int = world.crews.skeletons_visible if world.crews != null else 0
	_log_hitch(frame_ms, stream_ms, prof_prev)
	if _run.advance(
		frame_ms, tris, draws, world.renderer.standing_count(), shadow_tris, stream_ms, skeletons
	):
		if _run.is_done():
			_finish()
			return
		_apply(_run.current())
	var sc: BenchmarkRun.Scenario = _run.current()
	if sc.effects:
		DemoFelling.run(world)
	var t: float = maxf(_run.scenario_time() - _run.warmup_s, 0.0)
	if sc.speed > 0.0 and world.rig.in_vehicle():
		# Im Fahrzeug geradeaus nach Osten (+x), feste Bahn.
		var vm: VehicleMotion = world.rig.vehicle
		vm.park(vm.pos.x + sc.speed * frame_ms / 1000.0, vm.pos.z, -PI * 0.5)
		world.rig.place_vehicle()
	elif sc.speed > 0.0:
		# Geradeaus nach Osten (+x) durch den Wald, ohne Kollision (feste Bahn).
		var p: Vector3 = world.rig.motion.pos + Vector3(sc.speed * frame_ms / 1000.0, 0.0, 0.0)
		world.rig.place(p, -PI * 0.5, deg_to_rad(sc.pitch_deg))
	else:
		world.rig.set_look(deg_to_rad(sc.spin_deg_per_s * t), deg_to_rad(sc.pitch_deg))
	if sc.climb_to > 0.0:
		var k: float = clampf(t / sc.climb_s, 0.0, 1.0)
		world.rig.set_height(lerpf(sc.height, sc.climb_to, k))
	if banner != null:
		banner.text = (
			tr("BENCH_RUNNING")
			% [str(_run.index() + 1), str(_run.scenarios.size()), tr(sc.name_key)]
		)


func is_finished() -> bool:
	return _finished


func _apply(sc: BenchmarkRun.Scenario) -> void:
	if sc == null or not GameManager.is_running():
		return
	GameManager.submit(GameCommand.debug("set_felled", sc.felled))
	# Schlimmster Fall der Maschinen-Statisten (M5 Teil B): jede Art bei ihrer Höchstzahl.
	GameManager.submit(
		GameCommand.debug("stock_producers", float(EXTRAS_STOCK), str(EXTRAS_PRODUCERS))
	)
	world.apply_quality(GraphicsQuality.of(sc.quality))
	world.rig.set_flying(sc.height > ViewEnvelope.EYE_HEIGHT + 0.01 or sc.climb_to > 0.0)
	world.teleport(sc.wx, sc.wz, 0.0)
	world.rig.set_height(sc.height)
	world.renderer.set_lod_enabled(sc.lod)
	if sc.fleet_all:
		GameManager.submit(GameCommand.debug("give_vehicles"))
	_apply_factory(sc)
	_apply_sky(sc)
	world.sync(true)
	if BenchmarkLogistics.handles(sc.id):
		print("BENCH_LOGISTICS: %s" % BenchmarkLogistics.apply(world, sc.id))
		world.sync(true)
	if sc.front:
		var f: PackedFloat64Array = world.front_position()
		world.teleport(f[0], f[1], f[2])
		world.sync(true)
		world.crews.fast_forward(6.0)
		print(
			(
				"BENCH_CREWS: %s Skelette %d, Crews %d, Dreiecke %d"
				% [
					sc.id,
					world.crews.skeletons_visible,
					world.crews.member_count(),
					world.crews.visible_triangles()
				]
			)
		)
	world.rig.set_look(0.0 if sc.speed <= 0.0 else -PI * 0.5, deg_to_rad(sc.pitch_deg))
	if sc.vehicle != "":
		world.fleet.board_at_pose(sc.vehicle, sc.height)
	world.renderer.flush()


## Himmel des Szenarios (M5.13 Punkt 4): Tageszeit und Wetter über die Debug-Befehle, der Regen
## fällt sofort in voller Stärke.
func _apply_sky(sc: BenchmarkRun.Scenario) -> void:
	var defs: Defs = GameManager.defs if GameManager.defs != null else Defs.load_file()
	var sk: DefsSky.SkyDef = defs.sky
	var noon: float = SkyCycle.phase_at_solar(sk, 0.5)
	var phase: float = SkyCycle.phase_at_solar(sk, 0.0) if sc.sky in ["night", "storm"] else noon
	GameManager.submit(GameCommand.debug("sky_phase", phase))
	var kind: String = {"rain": "rain", "storm": "storm"}.get(sc.sky, "clear")
	GameManager.submit(GameCommand.debug("sky_weather", -1.0, kind))
	GameManager.submit(GameCommand.debug("sky_mist", 0.0))
	world.sky_view.snap = true


## Werk-Szenarien (M5.7 Teil 3): Werk setzen, in die Mitte (Laufen: ans Westtor) stellen und
## die Kennzahlen der Werksansicht ausgeben (der Dummy-Renderer zählt keine Dreiecke).
func _apply_factory(sc: BenchmarkRun.Scenario) -> void:
	GameManager.submit(GameCommand.debug("factory_clear"))
	if sc.factory == "":
		FactoryBench.clear(world)
		return
	var kind: String = "max" if sc.factory == "max" else "walk"
	var c: Vector2 = FactoryBench.attach(world, kind, sc.speed > 0.0)
	world.teleport(c.x, c.y, 0.0)
	world.sync(true)
	FactoryBench.report(world, sc.id)


func _finish() -> void:
	_finished = true
	if world.rig.in_vehicle():
		world.fleet.leave_vehicle()
	world.renderer.set_lod_enabled(true)
	world.apply_quality(GraphicsQuality.new())
	world.rig.set_flying(false)
	# Die Dateien sind technisch und sprachneutral (englische Feldnamen wie die CSV); auf
	# dem Bildschirm erscheinen nur übersetzte Zeilen (siehe [method banner_text]).
	var info: PackedStringArray = [
		"KAHLSCHLAG ego benchmark",
		"godot: %s" % Engine.get_version_info().get("string", ""),
		"adapter: %s" % RenderingServer.get_video_adapter_name(),
		"vendor: %s" % RenderingServer.get_video_adapter_vendor(),
		"window: %s" % str(get_viewport().get_visible_rect().size),
		"measure_s: %.1f" % measure_s,
		"trees_rendered: %d" % world.renderer.tree_count(),
	]
	var abs_dir: String = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var text: String = _run.results_text(info)
	var csv: String = _run.results_csv()
	_write(abs_dir.path_join("benchmark_%s.csv" % stamp), csv)
	_write(abs_dir.path_join("benchmark_%s.txt" % stamp), text)
	_write(abs_dir.path_join("benchmark_latest.csv"), csv)
	_write(abs_dir.path_join("benchmark_latest.txt"), text)
	for r: BenchmarkRun.Result in _run.results:
		print(
			(
				"BENCH_OVER: %s over33=%d over60=%d"
				% [r.id, _over33.get(r.id, 0), _over60.get(r.id, 0)]
			)
		)
		print(
			(
				(
					"BENCH: %s avg_fps=%.1f low1=%.1f p95_ms=%.2f p99_ms=%.2f max_ms=%.2f"
					+ " vis_tris=%.0f draws=%.1f shadow_tris=%.0f stream_ms=%.3f skel=%d"
				)
				% [
					r.id,
					r.avg_fps,
					r.low1_fps,
					r.p95_ms,
					r.p99_ms,
					r.max_ms,
					r.avg_tris,
					r.avg_draws,
					r.avg_shadow_tris,
					r.avg_stream_ms,
					r.max_skeletons
				]
			)
		)
	print("BENCH_FILE: %s" % abs_dir.path_join("benchmark_latest.txt"))
	if banner != null:
		banner.text = banner_text(abs_dir)
	if quit_when_done:
		AudioManager.quit_tree(0)


## Bildschirmtext nach dem Lauf: Speicherort und je Szenario eine übersetzte Zeile.
func banner_text(abs_dir: String) -> String:
	var lines: PackedStringArray = [tr("BENCH_DONE") % abs_dir, ""]
	for i: int in mini(_run.results.size(), _run.scenarios.size()):
		var r: BenchmarkRun.Result = _run.results[i]
		(
			lines
			. append(
				(
					tr("BENCH_RESULT_LINE")
					% [
						tr(_run.scenarios[i].name_key),
						"%.0f" % r.avg_fps,
						"%.0f" % r.low1_fps,
						"%.1f" % r.p99_ms,
					]
				)
			)
		)
	return "\n".join(lines)


func _write(path: String, content: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("BENCH: konnte %s nicht schreiben" % path)
		return
	f.store_string(content)
