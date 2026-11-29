class_name SpikeBenchmark
extends RefCounted
## Reine Logik: fährt feste Szenarien nacheinander ab (je Aufwärmzeit + Messzeit)
## und sammelt pro Szenario Frame-Zeiten, Dreiecke und Draw-Calls.
## Dreiecke: "visible" = nur der sichtbare Pass (das zählt fürs 3-Mio.-Budget aus Plan 3.4),
## "total" = alle Pässe inkl. Schatten.
## Die Szene liest current() und scenario_time() und stellt Kamera/Wald ein.

enum Mode { ORBIT, ZOOM_FLIP, AUTO_CLEAR }

const SCENARIOS: Array[Dictionary] = [
	{
		"id": "1_nah_100",
		"label": "Nah, 100 % Wald",
		"zoom": 0,
		"forest": 1.0,
		"mode": Mode.ORBIT,
		"lod": true,
	},
	{
		"id": "2_fern_100",
		"label": "Fern, 100 % Wald",
		"zoom": 1,
		"forest": 1.0,
		"mode": Mode.ORBIT,
		"lod": true,
	},
	{
		"id": "3_zoomwechsel",
		"label": "Zoomwechsel (Kamerafahrten), 100 % Wald",
		"zoom": 0,
		"forest": 1.0,
		"mode": Mode.ZOOM_FLIP,
		"lod": true,
	},
	{
		"id": "4_fern_50",
		"label": "Fern, 50 % Wald",
		"zoom": 1,
		"forest": 0.5,
		"mode": Mode.ORBIT,
		"lod": true,
	},
	{
		"id": "5_fern_0",
		"label": "Fern, 0 % Wald",
		"zoom": 1,
		"forest": 0.0,
		"mode": Mode.ORBIT,
		"lod": true,
	},
	{
		"id": "6_auto_rodung",
		"label": "Fern, Auto-Rodung 100 -> 0 %",
		"zoom": 1,
		"forest": 1.0,
		"mode": Mode.AUTO_CLEAR,
		"lod": true,
	},
	{
		"id": "7_stress_ohne_lod",
		"label": "Stress: fern, 100 %, ohne LOD",
		"zoom": 1,
		"forest": 1.0,
		"mode": Mode.ORBIT,
		"lod": false,
	},
]
## Mindestens so viele gemessene Frames pro Szenario (sehr langsame GPUs).
const MIN_FRAMES: int = 3
const CSV_HEADER: String = (
	"scenario,label,frames,seconds,avg_fps,avg_ms,min_ms,max_ms,p50_ms,p95_ms,p99_ms,"
	+ "avg_visible_triangles,max_visible_triangles,avg_triangles,max_triangles,"
	+ "avg_draw_calls,max_draw_calls"
)

var measure_s: float = 10.0
var warmup_s: float = 1.5
var results: Array[Dictionary] = []
var _index: int = -1
var _time: float = 0.0
var _stats: SpikeFrameStats = SpikeFrameStats.new()
var _tri_sum: float = 0.0
var _tri_max: int = 0
var _vis_sum: float = 0.0
var _vis_max: int = 0
var _draw_sum: float = 0.0
var _draw_max: int = 0


func _init(p_measure_s: float = 10.0) -> void:
	measure_s = maxf(0.05, p_measure_s)
	warmup_s = minf(1.5, measure_s * 0.25)


func start() -> void:
	results.clear()
	_index = 0
	_begin_scenario()


func is_running() -> bool:
	return _index >= 0 and _index < SCENARIOS.size()


func is_done() -> bool:
	return _index >= SCENARIOS.size()


func index() -> int:
	return _index


func current() -> Dictionary:
	return SCENARIOS[_index] if is_running() else {}


## Zeit seit Beginn des aktuellen Szenarios (inkl. Aufwärmen), in Sekunden.
func scenario_time() -> float:
	return _time


## Fortschritt der Messphase (0..1), 0 während des Aufwärmens.
func measure_progress() -> float:
	return clampf((_time - warmup_s) / measure_s, 0.0, 1.0)


func is_warming_up() -> bool:
	return _time < warmup_s


## Pro Frame aufrufen. Gibt true zurück, wenn ein neues Szenario begonnen hat
## (dann muss die Szene Kamera, Wald und LOD neu einstellen).
## triangles = alle Pässe inkl. Schatten, visible_triangles = nur sichtbarer Pass.
func advance(frame_ms: float, triangles: int, draw_calls: int, visible_triangles: int) -> bool:
	if not is_running():
		return false
	if not is_warming_up():
		_stats.add(frame_ms)
		_vis_sum += visible_triangles
		_vis_max = maxi(_vis_max, visible_triangles)
		_tri_sum += triangles
		_tri_max = maxi(_tri_max, triangles)
		_draw_sum += draw_calls
		_draw_max = maxi(_draw_max, draw_calls)
	_time += frame_ms / 1000.0
	if _time < warmup_s + measure_s or _stats.count() < MIN_FRAMES:
		return false
	_finish_scenario()
	_index += 1
	if is_running():
		_begin_scenario()
		return true
	return false


func results_csv() -> String:
	var lines: PackedStringArray = [CSV_HEADER]
	for r: Dictionary in results:
		var row: PackedStringArray = [
			str(r["id"]),
			'"%s"' % str(r["label"]),
			str(r["frames"]),
			"%.2f" % (r["seconds"] as float),
			"%.1f" % (r["avg_fps"] as float),
			"%.2f" % (r["avg_ms"] as float),
			"%.2f" % (r["min_ms"] as float),
			"%.2f" % (r["max_ms"] as float),
			"%.2f" % (r["p50_ms"] as float),
			"%.2f" % (r["p95_ms"] as float),
			"%.2f" % (r["p99_ms"] as float),
			str(r["avg_visible_triangles"]),
			str(r["max_visible_triangles"]),
			str(r["avg_triangles"]),
			str(r["max_triangles"]),
			str(r["avg_draw_calls"]),
			str(r["max_draw_calls"]),
		]
		lines.append(",".join(row))
	return "\n".join(lines) + "\n"


## Lesbare Zusammenfassung (zum Zurückmelden). sysinfo: Schlüssel -> Wert.
func results_text(sysinfo: Dictionary) -> String:
	var out: PackedStringArray = ["KAHLSCHLAG Rendering-Spike – Benchmark", ""]
	for key: String in sysinfo:
		out.append("%-16s %s" % [key + ":", str(sysinfo[key])])
	out.append("")
	out.append(
		(
			"%-20s %8s %10s %10s %14s %14s %7s"
			% ["Szenario", "avg fps", "p99 ms", "max ms", "Dr. sichtbar", "Dr. inkl.Sch.", "Draws"]
		)
	)
	for r: Dictionary in results:
		(
			out
			. append(
				(
					"%-20s %8.1f %10.2f %10.2f %14d %14d %7d"
					% [
						str(r["id"]),
						r["avg_fps"] as float,
						r["p99_ms"] as float,
						r["max_ms"] as float,
						r["avg_visible_triangles"] as int,
						r["avg_triangles"] as int,
						r["avg_draw_calls"] as int,
					]
				)
			)
		)
	out.append("")
	out.append("Dr. sichtbar = Dreiecke nur des sichtbaren Passes (Budget laut Plan: <= 3 Mio.).")
	out.append("Dr. inkl.Sch. = alle Pässe inklusive Schattenpass.")
	return "\n".join(out) + "\n"


func _begin_scenario() -> void:
	_time = 0.0
	_stats.clear()
	_tri_sum = 0.0
	_tri_max = 0
	_vis_sum = 0.0
	_vis_max = 0
	_draw_sum = 0.0
	_draw_max = 0


func _finish_scenario() -> void:
	var sc: Dictionary = SCENARIOS[_index]
	var r: Dictionary = _stats.summary()
	var n: int = maxi(1, _stats.count())
	r["id"] = sc["id"]
	r["label"] = sc["label"]
	r["seconds"] = _stats.total_s()
	r["avg_visible_triangles"] = roundi(_vis_sum / n)
	r["max_visible_triangles"] = _vis_max
	r["avg_triangles"] = roundi(_tri_sum / n)
	r["max_triangles"] = _tri_max
	r["avg_draw_calls"] = roundi(_draw_sum / n)
	r["max_draw_calls"] = _draw_max
	results.append(r)
