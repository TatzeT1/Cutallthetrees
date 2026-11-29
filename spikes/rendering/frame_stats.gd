class_name SpikeFrameStats
extends RefCounted
## Reine Logik: sammelt Frame-Zeiten (ms) und berechnet min/avg/max/Perzentile.

var _samples: PackedFloat32Array = PackedFloat32Array()
var _sum: float = 0.0
var _min: float = INF
var _max: float = 0.0


func add(frame_ms: float) -> void:
	_samples.append(frame_ms)
	_sum += frame_ms
	_min = minf(_min, frame_ms)
	_max = maxf(_max, frame_ms)


func clear() -> void:
	_samples.clear()
	_sum = 0.0
	_min = INF
	_max = 0.0


func count() -> int:
	return _samples.size()


func min_ms() -> float:
	return 0.0 if _samples.is_empty() else _min


func max_ms() -> float:
	return _max


func avg_ms() -> float:
	return 0.0 if _samples.is_empty() else _sum / _samples.size()


## Summe aller Frame-Zeiten in Sekunden.
func total_s() -> float:
	return _sum / 1000.0


## Durchschnittliche fps = Frames / gemessene Zeit.
func avg_fps() -> float:
	return 0.0 if _sum <= 0.0 else _samples.size() * 1000.0 / _sum


## Perzentil nach Nearest-Rank (p in 0..100). p99 = 99 % der Frames sind schneller.
func percentile(p: float) -> float:
	if _samples.is_empty():
		return 0.0
	var sorted: PackedFloat32Array = _samples.duplicate()
	sorted.sort()
	var idx: int = clampi(
		ceili(clampf(p, 0.0, 100.0) / 100.0 * sorted.size()) - 1, 0, sorted.size() - 1
	)
	return sorted[idx]


func summary() -> Dictionary:
	return {
		"frames": count(),
		"avg_fps": avg_fps(),
		"avg_ms": avg_ms(),
		"min_ms": min_ms(),
		"max_ms": max_ms(),
		"p50_ms": percentile(50.0),
		"p95_ms": percentile(95.0),
		"p99_ms": percentile(99.0),
	}
