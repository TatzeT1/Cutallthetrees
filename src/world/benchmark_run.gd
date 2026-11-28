class_name BenchmarkRun
extends RefCounted
## Reine Logik des Ego-Benchmarks (M2 Schritt 3, Plan 3.4 „neu messen“): Szenarien,
## Aufwärm- und Messphasen, Kennzahlen (fps, Frame-Zeiten, sichtbare Dreiecke, Draw-Calls)
## und die Ausgabe als CSV/Text. Keine Nodes; [EgoBenchmark] treibt sie Bild für Bild an.

const CSV_HEADER: String = (
	"scenario,frames,avg_fps,low1_fps,avg_ms,p99_ms,max_ms,avg_visible_triangles,"
	+ "max_visible_triangles,avg_draw_calls,standing_trees"
)


## Ein Messszenario.
class Scenario:
	extends RefCounted
	var id: String = ""
	## Übersetzungs-Key des Namens (Banner).
	var name_key: String = ""
	## Gefällte Bäume (bestimmt Standort und Lichtung).
	var felled: float = 0.0
	## Blick nach oben/unten (Grad).
	var pitch_deg: float = 0.0
	## Drehung um die Hochachse (Grad pro Sekunde Messzeit).
	var spin_deg_per_s: float = 36.0
	var lod: bool = true

	static func make(p_id: String, p_felled: float, p_pitch: float, p_lod: bool = true) -> Scenario:
		var s: Scenario = Scenario.new()
		s.id = p_id
		s.name_key = "BENCH_SCN_" + p_id.to_upper()
		s.felled = p_felled
		s.pitch_deg = p_pitch
		s.lod = p_lod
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
var _standing: int = 0


func _init(p_measure_s: float = 10.0, p_scenarios: Array[Scenario] = []) -> void:
	measure_s = maxf(p_measure_s, 0.05)
	warmup_s = minf(1.0, measure_s)
	scenarios = p_scenarios if not p_scenarios.is_empty() else default_scenarios()


## Standard-Szenarien der bodennahen Ego-Sicht (Stufe 1 zu Fuß, Stufe 2 Kabine).
static func default_scenarios() -> Array[Scenario]:
	var out: Array[Scenario] = []
	out.append(Scenario.make("foot_start", 0.0, 0.0))
	out.append(Scenario.make("foot_canopy", 0.0, 35.0))
	out.append(Scenario.make("foot_clearing", 600.0, -5.0))
	out.append(Scenario.make("cabin_mid", 6000.0, -8.0))
	out.append(Scenario.make("cabin_edge", 11500.0, -4.0))
	out.append(Scenario.make("foot_no_lod", 0.0, 0.0, false))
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
func advance(frame_ms: float, tris: int, draws: int, standing: int) -> bool:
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
		_standing = standing
	if _time >= warmup_s + measure_s:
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
				"%s,%d,%.1f,%.1f,%.2f,%.2f,%.2f,%.0f,%d,%.1f,%d"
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
					r.standing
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
			"%-14s %8s %8s %8s %12s %8s"
			% ["scenario", "avg_fps", "1%_low", "p99_ms", "vis_tris", "draws"]
		)
	)
	for r: Result in results:
		lines.append(
			(
				"%-14s %8.1f %8.1f %8.2f %12.0f %8.1f"
				% [r.id, r.avg_fps, r.low1_fps, r.p99_ms, r.avg_tris, r.avg_draws]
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
	return r
