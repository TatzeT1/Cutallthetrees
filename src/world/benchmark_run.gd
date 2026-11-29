class_name BenchmarkRun
extends RefCounted
## Reine Logik des Ego-Benchmarks (M2 Schritt 3, Plan 3.4 „neu messen“): Szenarien,
## Aufwärm- und Messphasen, Kennzahlen (fps, Frame-Zeiten, sichtbare Dreiecke, Draw-Calls)
## und die Ausgabe als CSV/Text. Keine Nodes; [EgoBenchmark] treibt sie Bild für Bild an.

const CSV_HEADER: String = (
	"scenario,frames,avg_fps,low1_fps,avg_ms,p99_ms,max_ms,avg_visible_triangles,"
	+ "max_visible_triangles,avg_draw_calls,standing_trees,avg_shadow_triangles"
)
## Standorte der Gelände-Szenarien (Weltmeter, Seed 20261128; siehe tools/terrain_stats.gd).
const LAKE_SHORE: Vector2 = Vector2(1201.0, -303.0)
const MESA_VIEW: Vector2 = Vector2(14177.0, 16895.0)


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
	var p99_ms: float = 0.0
	var max_ms: float = 0.0
	var avg_tris: float = 0.0
	var max_tris: int = 0
	var avg_draws: float = 0.0
	var standing: int = 0
	## Dreiecke im Schattenpass (M3 Teil D; 0, wenn der Renderer sie nicht meldet).
	var avg_shadow_tris: float = 0.0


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


func _init(p_measure_s: float = 10.0, p_scenarios: Array[Scenario] = []) -> void:
	measure_s = maxf(p_measure_s, 0.05)
	warmup_s = minf(1.0, measure_s)
	scenarios = p_scenarios if not p_scenarios.is_empty() else default_scenarios()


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
	heli.wx = 2600.0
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
## [param shadow_tris]: Dreiecke im Schattenpass dieses Bildes.
func advance(frame_ms: float, tris: int, draws: int, standing: int, shadow_tris: int = 0) -> bool:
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
				"%s,%d,%.1f,%.1f,%.2f,%.2f,%.2f,%.0f,%d,%.1f,%d,%.0f"
				% [
					r.id,
					r.frames,
					r.avg_fps,
					r.low1_fps,
					r.avg_ms,
					r.p99_ms,
					r.max_ms,
					r.avg_tris,
					r.max_tris,
					r.avg_draws,
					r.standing,
					r.avg_shadow_tris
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
			"%-14s %8s %8s %8s %12s %8s %12s"
			% ["scenario", "avg_fps", "1%_low", "p99_ms", "vis_tris", "draws", "shadow_tris"]
		)
	)
	for r: Result in results:
		lines.append(
			(
				"%-14s %8.1f %8.1f %8.2f %12.0f %8.1f %12.0f"
				% [
					r.id,
					r.avg_fps,
					r.low1_fps,
					r.p99_ms,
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
	return r
