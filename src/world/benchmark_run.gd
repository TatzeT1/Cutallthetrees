class_name BenchmarkRun
extends RefCounted
## Reine Logik des Ego-Benchmarks (M2 Schritt 3, Plan 3.4 „neu messen“): Szenarien,
## Aufwärm- und Messphasen, Kennzahlen (fps, Frame-Zeiten, sichtbare Dreiecke, Draw-Calls)
## und die Ausgabe als CSV/Text. Keine Nodes; [EgoBenchmark] treibt sie Bild für Bild an.

const CSV_HEADER: String = (
	"scenario,frames,avg_fps,low1_fps,avg_ms,p95_ms,p99_ms,max_ms,avg_visible_triangles,"
	+ "max_visible_triangles,avg_draw_calls,standing_trees,avg_shadow_triangles,"
	+ "avg_stream_ms,max_skeletons"
)
## Standorte der Gelände-Szenarien (Weltmeter, kompakte Welt seit M5.5b Teil 3; siehe
## tools/terrain_stats.gd): Südufer des Sees, Blick von Süden auf den Tafelberg.
const LAKE_SHORE: Vector2 = Vector2(-559.0, -215.0)
const MESA_VIEW: Vector2 = Vector2(560.0, 980.0)
## Fahrzeug-Szenarien (M5.5 Teil 6): ID, Fahrzeug, gefällt, Augenhöhe über Grund (m), Neigung.
## Bodenfahrzeuge stehen an der Front, Flieger auf ihrer Gipfelhöhe (balance.json).
const VEHICLE_SCENARIOS: Array[Array] = [
	["dozer_front", "bulldozer", 2.0e5, 1.7, -6.0],
	["harvester_front", "harvester", 2.0e6, 1.7, -6.0],
	["heli_top", "helicopter", 6.0e5, 800.0, -19.0],
	["plane_top", "small_plane", 8.0e7, 5000.0, -21.0],
	["jet_top", "cargo_jet", 1.0e9, 20000.0, -22.0],
	["glider_top", "space_glider", 1.2e10, 120000.0, -27.0],
	["orbit", "orbital_ferry", 1.5e11, 450000.0, -32.0],
]


## Ein Messszenario.
class Scenario:
	extends RefCounted
	var id: String = ""
	## Übersetzungs-Key des Namens (Banner).
	var name_key: String = ""
	## Gefällte Bäume (bestimmt die Rodung).
	var felled: float = 0.0
	## Augenhöhe über Grund (m); über 1,7 m im Debug-Freiflug (M5.5: keine Standorte mehr).
	var height: float = 1.7
	## Laufen geradeaus (m/s) statt Drehen, z. B. Streaming beim Gehen.
	var speed: float = 0.0
	## Aufstieg im Freiflug: Endhöhe (m, 0 = kein Aufstieg) und Dauer (s) ab der Starthöhe.
	var climb_to: float = 0.0
	var climb_s: float = 5.0
	## Blick nach oben/unten (Grad).
	var pitch_deg: float = 0.0
	## Drehung um die Hochachse (Grad pro Sekunde Messzeit).
	var spin_deg_per_s: float = 36.0
	var lod: bool = true
	## Fäll-Effekte laufen dauernd mit (fallende Bäume, Späne, Tiere; M3 Teil C).
	var effects: bool = false
	## Standort in Weltmetern (M5.5 Teil 2: Gelände-Szenarien), sonst das Basislager.
	var wx: float = 0.0
	var wz: float = 0.0
	## Fahrzeug, in dem gemessen wird (M5.5 Teil 3; "" = zu Fuß bzw. Freiflug).
	var vehicle: String = ""
	## Alle Fahrzeuge besitzen (sie stehen am Basislager).
	var fleet_all: bool = false
	## An der Rodungsfront stehen, die Crews arbeiten lassen (M5.5 Teil 4).
	var front: bool = false
	## Grafik-Stufe ([GraphicsQuality], M5.5 Teil 6); sonst „Hoch“.
	var quality: String = GraphicsQuality.HIGH
	## Werk (M5.7 Teil 3, 9.6): "p9" = Musterwerke bis Stufe 9, "max" = Belastungstest
	## ([method DebugTools.factory_stress]); der Standort ist dann die Mitte des Werks.
	var factory: String = ""
	## Himmel (M5.13 Punkt 4): "" = Mittag, klar; "night" = nachts mit allen Lichtern; "rain" =
	## Tropenregen; "storm" = Gewitter bei Nacht ([method EgoBenchmark._apply_sky]).
	var sky: String = ""

	static func make(
		p_id: String, p_felled: float, p_pitch: float, p_lod: bool = true, p_height: float = 1.7
	) -> Scenario:
		var s: Scenario = Scenario.new()
		s.id = p_id
		s.name_key = "BENCH_SCN_" + p_id.to_upper()
		s.felled = p_felled
		s.pitch_deg = p_pitch
		s.lod = p_lod
		s.height = p_height
		return s

	## Szenario, das geradeaus läuft (keine Drehung).
	static func walking(p_id: String, p_felled: float, p_speed: float) -> Scenario:
		var s: Scenario = make(p_id, p_felled, -4.0)
		s.speed = p_speed
		s.spin_deg_per_s = 0.0
		return s


## Messergebnis eines Szenarios.
class Result:
	extends RefCounted
	var id: String = ""
	var frames: int = 0
	var avg_fps: float = 0.0
	## Mittel der langsamsten 1 % der Bilder, als fps.
	var low1_fps: float = 0.0
	var avg_ms: float = 0.0
	## 95. Perzentil der Bildzeit (M5.5 Teil 6, Konzept 11).
	var p95_ms: float = 0.0
	var p99_ms: float = 0.0
	var max_ms: float = 0.0
	var avg_tris: float = 0.0
	var max_tris: int = 0
	var avg_draws: float = 0.0
	var standing: int = 0
	## Dreiecke im Schattenpass (M3 Teil D; 0, wenn der Renderer sie nicht meldet).
	var avg_shadow_tris: float = 0.0
	## Streaming-Arbeit im Hauptthread je Bild (ms, Übernahme fertiger Chunks; M5.5 Teil 6).
	var avg_stream_ms: float = 0.0
	## Höchstzahl gleichzeitig animierter Skelette (Crews, M5.5 Teil 6).
	var max_skeletons: int = 0


var scenarios: Array[Scenario] = []
var warmup_s: float = 1.0
var measure_s: float = 10.0
var results: Array[Result] = []

var _index: int = -1
var _time: float = 0.0
var _frame_ms: PackedFloat32Array = PackedFloat32Array()
var _tris_sum: float = 0.0
var _tris_max: int = 0
var _draws_sum: float = 0.0
var _shadow_sum: float = 0.0
var _standing: int = 0
var _stream_sum: float = 0.0
var _skeletons_max: int = 0


func _init(p_measure_s: float = 10.0, p_scenarios: Array[Scenario] = []) -> void:
	measure_s = maxf(p_measure_s, 0.05)
	warmup_s = minf(1.0, measure_s)
	scenarios = p_scenarios if not p_scenarios.is_empty() else default_scenarios()


## Standard-Szenarien, auf die IDs [param ids] beschränkt (leer oder ohne Treffer = alle).
static func filtered(ids: PackedStringArray) -> Array[Scenario]:
	var all: Array[Scenario] = default_scenarios()
	var out: Array[Scenario] = []
	for sc: Scenario in all:
		if ids.has(sc.id):
			out.append(sc)
	return out if not out.is_empty() else all


## Standard-Szenarien (M5.5 Teil 1, freie Welt): zu Fuß an der Start-Lichtung, Laufen durch
## den Wald (Streaming), Belastung ohne LOD, Fäll-Effekte und der Blick aus den Höhen der
## bisherigen Standorte im Debug-Freiflug (60 m … 400 km, Fortschritt jeweils in der Mitte
## der passenden Stufe, Neigung wie bisher).
static func default_scenarios() -> Array[Scenario]:
	var out: Array[Scenario] = []
	out.append(Scenario.make("foot_start", 0.0, 0.0))
	out.append(Scenario.make("foot_canopy", 0.0, 35.0))
	out.append(Scenario.make("foot_clearing", 600.0, -5.0))
	out.append(Scenario.make("foot_no_lod", 0.0, 0.0, false))
	var felling: Scenario = Scenario.make("foot_felling", 600.0, 4.0)
	felling.effects = true
	felling.spin_deg_per_s = 0.0
	out.append(felling)
	# Laufen im Sprint durch dichten Wald und 2 km in 10 s (Streaming-Last wie ein Fahrzeug).
	out.append(Scenario.walking("walk_forest", 0.0, PlayerMotion.SPRINT_SPEED))
	out.append(Scenario.walking("stream_2km", 0.0, 200.0))
	out.append(Scenario.make("fly_60m", 5.0e4, -17.5, true, 60.0))
	out.append(Scenario.make("fly_60m_no_lod", 5.0e4, -12.0, false, 60.0))
	out.append(Scenario.make("fly_300m", 6.0e5, -19.0, true, 300.0))
	# Aufstieg vom Boden auf 300 m in 5 s (Perf-Runde: Standbilder beim Hochfliegen).
	var climb: Scenario = Scenario.make("climb_300m", 6.0e5, -19.0, true, 1.7)
	climb.climb_to = 300.0
	climb.spin_deg_per_s = 0.0
	out.append(climb)
	out.append(Scenario.make("fly_1500m", 7.0e6, -21.0, true, 1500.0))
	out.append(Scenario.make("fly_5km", 8.0e7, -21.0, true, 5000.0))
	out.append(Scenario.make("fly_20km", 1.0e9, -22.0, true, 20000.0))
	out.append(Scenario.make("fly_100km", 1.2e10, -27.0, true, 100000.0))
	out.append(Scenario.make("fly_400km", 1.5e11, -32.0, true, 400000.0))
	# Gelände (M5.5 Teil 2, Seed 20261128): am Seeufer zu Fuß (Wasser, Ufer, Gras) und vor dem
	# nächsten Tafelberg in 300 m Höhe (Clipmap-Ringe mit Steilwand).
	var lake: Scenario = Scenario.make("lake_shore", 0.0, -4.0)
	lake.wx = LAKE_SHORE.x
	lake.wz = LAKE_SHORE.y
	out.append(lake)
	var mesa: Scenario = Scenario.make("mesa_view", 6.0e5, -8.0, true, 300.0)
	mesa.wx = MESA_VIEW.x
	mesa.wz = MESA_VIEW.y
	out.append(mesa)
	# Fuhrpark (M5.5 Teil 3): Pick-up mit 30 m/s durch die Rodung zur Front, Hubschrauber im
	# Tiefflug über der Front und das Basislager mit allen abgestellten Fahrzeugen.
	var drive: Scenario = Scenario.walking("drive_road", 2.0e5, 30.0)
	drive.vehicle = "pickup"
	out.append(drive)
	var heli: Scenario = Scenario.make("heli_low", 2.0e6, -10.0, true, 40.0)
	heli.vehicle = "helicopter"
	heli.wx = 600.0
	out.append(heli)
	var base: Scenario = Scenario.make("base_fleet", 3.0e5, -6.0)
	base.fleet_all = true
	base.wz = 70.0
	out.append(base)
	# Belegschaft (M5.5 Teil 4, Konzept 11): stehend an der Front, jede Crew-Art an ihrer
	# Obergrenze (P1–P9 je 1.000 Einheiten), einmal früh (Rodung 1,5 km) und bei P8-Fortschritt.
	var crews: Scenario = Scenario.make("front_crews", 2.0e6, -4.0)
	crews.front = true
	crews.spin_deg_per_s = 18.0
	out.append(crews)
	var crews_late: Scenario = Scenario.make("front_crews_p8", 1.2e10, -4.0)
	crews_late.front = true
	crews_late.spin_deg_per_s = 18.0
	out.append(crews_late)
	# Abnahme (M5.5 Teil 6, Konzept 0b.3 und 11): P10-Fortschritt zu Fuß an der Front, die Front
	# bei P5/P8/P10 aus dem Hubschrauber (120 m über der Front), jedes übrige Fahrzeug einmal am
	# Boden bzw. auf seiner Gipfelhöhe (Fortschritt der passenden Stufe).
	var crews_end: Scenario = Scenario.make("front_crews_p10", 3.0e11, -4.0)
	crews_end.front = true
	crews_end.spin_deg_per_s = 18.0
	out.append(crews_end)
	# Grafik „Niedrig“ im teuersten Fall zu Fuß (Start im dichten Wald) und an der Front.
	var low: Scenario = Scenario.make("foot_start_low", 0.0, 0.0)
	low.quality = GraphicsQuality.LOW
	out.append(low)
	var low_front: Scenario = Scenario.make("front_crews_low", 2.0e6, -4.0)
	low_front.front = true
	low_front.spin_deg_per_s = 18.0
	low_front.quality = GraphicsQuality.LOW
	out.append(low_front)
	# Werk (M5.7 Teil 3, HOLZWIRTSCHAFT 9.6): durch den Vollausbau P9 gehen, im Belastungstest
	# (1.000 Zellen, 600 Lose) stehen und sich umsehen.
	var walk: Scenario = Scenario.walking("factory_walk", 1.2e10, PlayerMotion.WALK_SPEED)
	walk.factory = "p9"
	out.append(walk)
	var fmax: Scenario = Scenario.make("factory_max", 1.2e10, -6.0)
	fmax.factory = "max"
	out.append(fmax)
	# Nacht, Regen und Gewitter (M5.13 Punkt 4): Wald, Laufen im Regen und das Werk mit allen
	# Lichtern; Grenzen wie tagsüber (≤ 3 Mio. Dreiecke inkl. Schatten, ≤ 400 Draw-Calls).
	var night: Scenario = Scenario.make("foot_night", 0.0, 0.0)
	night.sky = "night"
	out.append(night)
	var rain: Scenario = Scenario.walking("walk_rain", 0.0, PlayerMotion.SPRINT_SPEED)
	rain.sky = "rain"
	out.append(rain)
	var storm: Scenario = Scenario.make("foot_storm", 6.0e5, -4.0)
	storm.sky = "storm"
	out.append(storm)
	var fnight: Scenario = Scenario.walking("factory_night", 1.2e10, PlayerMotion.WALK_SPEED)
	fnight.factory = "p9"
	fnight.sky = "night"
	out.append(fnight)
	# Holzlogistik (M5.10 B5): an der Front bei P5 mit Rückstand, Abholern und Hand-Poltern; mitten
	# in einer vollen Plantage (alle Kahlflächen-Chunks, 20 min alt, mit Personal).
	var front_p5: Scenario = Scenario.make(BenchmarkLogistics.FRONT_P5, 1.0e7, -4.0)
	front_p5.front = true
	front_p5.spin_deg_per_s = 18.0
	out.append(front_p5)
	var plant_max: Scenario = Scenario.make(BenchmarkLogistics.PLANTATION_MAX, 1.0e9, -3.0)
	plant_max.spin_deg_per_s = 18.0
	out.append(plant_max)
	for pair: Array in [
		["heli_front_p5", 1.0e7], ["heli_front_p8", 1.2e10], ["heli_front_p10", 3.0e11]
	]:
		var hf: Scenario = Scenario.make(pair[0] as String, pair[1] as float, -14.0, true, 120.0)
		hf.front = true
		hf.vehicle = "helicopter"
		hf.spin_deg_per_s = 18.0
		out.append(hf)
	for v: Array in VEHICLE_SCENARIOS:
		var vs: Scenario = Scenario.make(
			v[0] as String, v[2] as float, v[4] as float, true, v[3] as float
		)
		vs.vehicle = v[1] as String
		vs.front = (v[3] as float) <= ViewEnvelope.EYE_HEIGHT + 0.01
		out.append(vs)
	return out


func start() -> void:
	results.clear()
	_begin(0)


func is_running() -> bool:
	return _index >= 0 and _index < scenarios.size()


func is_done() -> bool:
	return _index >= scenarios.size()


func index() -> int:
	return _index


func current() -> Scenario:
	return scenarios[_index] if is_running() else null


func is_warming_up() -> bool:
	return _time < warmup_s


## Sekunden seit Beginn des aktuellen Szenarios.
func scenario_time() -> float:
	return _time


## Fortschritt der Messphase 0..1.
func measure_progress() -> float:
	return clampf((_time - warmup_s) / measure_s, 0.0, 1.0)


## Ein Bild verbuchen. true, wenn danach ein neues Szenario beginnt (oder alles fertig ist).
## [param shadow_tris]: Dreiecke im Schattenpass dieses Bildes, [param stream_ms]: Streaming-
## Arbeit im Hauptthread in diesem Bild, [param skeletons]: animierte Skelette.
func advance(
	frame_ms: float,
	tris: int,
	draws: int,
	standing: int,
	shadow_tris: int = 0,
	stream_ms: float = 0.0,
	skeletons: int = 0
) -> bool:
	if not is_running():
		return false
	var dt: float = maxf(frame_ms, 0.0) / 1000.0
	var measuring: bool = _time >= warmup_s
	_time += dt
	if measuring:
		_frame_ms.append(frame_ms)
		_tris_sum += tris
		_tris_max = maxi(_tris_max, tris)
		_draws_sum += draws
		_shadow_sum += shadow_tris
		_standing = standing
		_stream_sum += maxf(stream_ms, 0.0)
		_skeletons_max = maxi(_skeletons_max, skeletons)
	# Mindestens ein gemessenes Bild (ein langes erstes Bild, z. B. Aufbau, endet sonst leer).
	if _time >= warmup_s + measure_s and not _frame_ms.is_empty():
		results.append(_finish())
		_begin(_index + 1)
		return true
	return false


## Ergebnistabelle als CSV.
func results_csv() -> String:
	var lines: PackedStringArray = [CSV_HEADER]
	for r: Result in results:
		lines.append(
			(
				"%s,%d,%.1f,%.1f,%.2f,%.2f,%.2f,%.2f,%.0f,%d,%.1f,%d,%.0f,%.3f,%d"
				% [
					r.id,
					r.frames,
					r.avg_fps,
					r.low1_fps,
					r.avg_ms,
					r.p95_ms,
					r.p99_ms,
					r.max_ms,
					r.avg_tris,
					r.max_tris,
					r.avg_draws,
					r.standing,
					r.avg_shadow_tris,
					r.avg_stream_ms,
					r.max_skeletons
				]
			)
		)
	return "\n".join(lines) + "\n"


## Ergebnis als lesbarer Text (technische Daten, keine UI-Texte) mit Kopfzeilen [param info].
func results_text(info: PackedStringArray) -> String:
	var lines: PackedStringArray = info.duplicate()
	lines.append("")
	lines.append(
		(
			"%-16s %8s %8s %8s %8s %8s %12s %8s %12s"
			% [
				"scenario",
				"avg_fps",
				"1%_low",
				"p95_ms",
				"p99_ms",
				"max_ms",
				"vis_tris",
				"draws",
				"shadow_tris"
			]
		)
	)
	for r: Result in results:
		lines.append(
			(
				"%-16s %8.1f %8.1f %8.2f %8.2f %8.2f %12.0f %8.1f %12.0f"
				% [
					r.id,
					r.avg_fps,
					r.low1_fps,
					r.p95_ms,
					r.p99_ms,
					r.max_ms,
					r.avg_tris,
					r.avg_draws,
					r.avg_shadow_tris
				]
			)
		)
	return "\n".join(lines) + "\n"


func _begin(i: int) -> void:
	_index = i
	_time = 0.0
	_frame_ms = PackedFloat32Array()
	_tris_sum = 0.0
	_tris_max = 0
	_draws_sum = 0.0
	_shadow_sum = 0.0
	_standing = 0
	_stream_sum = 0.0
	_skeletons_max = 0


func _finish() -> Result:
	var r: Result = Result.new()
	r.id = scenarios[_index].id
	r.frames = _frame_ms.size()
	r.standing = _standing
	if r.frames == 0:
		return r
	var total_ms: float = 0.0
	for ms: float in _frame_ms:
		total_ms += ms
	r.avg_ms = total_ms / r.frames
	r.avg_fps = 1000.0 / r.avg_ms if r.avg_ms > 0.0 else 0.0
	var sorted: PackedFloat32Array = _frame_ms.duplicate()
	sorted.sort()
	r.max_ms = sorted[r.frames - 1]
	r.p95_ms = sorted[clampi(ceili(r.frames * 0.95) - 1, 0, r.frames - 1)]
	r.p99_ms = sorted[clampi(ceili(r.frames * 0.99) - 1, 0, r.frames - 1)]
	var worst: int = maxi(1, ceili(r.frames * 0.01))
	var worst_ms: float = 0.0
	for k: int in worst:
		worst_ms += sorted[r.frames - 1 - k]
	worst_ms /= worst
	r.low1_fps = 1000.0 / worst_ms if worst_ms > 0.0 else 0.0
	r.avg_tris = _tris_sum / r.frames
	r.max_tris = _tris_max
	r.avg_draws = _draws_sum / r.frames
	r.avg_shadow_tris = _shadow_sum / r.frames
	r.avg_stream_ms = _stream_sum / r.frames
	r.max_skeletons = _skeletons_max
	return r
