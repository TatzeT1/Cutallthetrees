class_name LogCleanup
extends RefCounted
## „Aufräumen“ der liegenden Stämme (Konzept Freie Welt 0c.8, M5.5-Fix-Runde). Reine Logik.
##
## Stämme liegen nach dem Fall nur [member keep_s] Sekunden (Abtransport durch die Lkw-Crews,
## Darstellung: sie verschwinden). Weil der Wald eine Funktion von `gefällt` ist, merkt sich die
## Klasse den Verlauf (Zeit, gefällt) und liefert die **Schwelle**: Stämme von Bäumen mit
## kleinerem Rang als [method cutoff] sind abtransportiert.
##
## Beim Start (Laden, Sprung) gelten alle Stämme bis auf die letzten [member start_keep] Bäume
## als abgeholt – ein geladener Spielstand zeigt keine stundenalten Stammfelder.

const DEFAULT_KEEP_S: float = 180.0
const DEFAULT_START_KEEP: float = 400.0
## Höchstens so viele Stützstellen; ältere werden ausgedünnt.
const MAX_SAMPLES: int = 256
## Abstand der Stützstellen (s).
const SAMPLE_STEP_S: float = 2.0

var keep_s: float = DEFAULT_KEEP_S
var start_keep: float = DEFAULT_START_KEEP
## Stützstellen: Zeit (s) und gefällt.
var _times: PackedFloat64Array = PackedFloat64Array()
var _values: PackedFloat64Array = PackedFloat64Array()
var _floor: float = -INF


func _init(p_keep_s: float = DEFAULT_KEEP_S, p_start_keep: float = DEFAULT_START_KEEP) -> void:
	keep_s = maxf(p_keep_s, 0.0)
	start_keep = maxf(p_start_keep, 0.0)


## Neubeginn bei [param felled] (Laden, Sprung): ältere Stämme gelten als abgeholt.
func reset(t: float, felled: float) -> void:
	_times = PackedFloat64Array([t])
	_values = PackedFloat64Array([felled])
	_floor = felled - start_keep


## Neuer Stand zur Zeit [param t] (s, monoton). Nimmt höchstens alle [constant SAMPLE_STEP_S]
## eine Stützstelle auf.
func record(t: float, felled: float) -> void:
	if _times.is_empty():
		reset(t, felled)
		return
	if t < _times[_times.size() - 1]:
		reset(t, felled)
		return
	if t - _times[_times.size() - 1] < SAMPLE_STEP_S:
		_values[_values.size() - 1] = maxf(_values[_values.size() - 1], felled)
		return
	_times.append(t)
	_values.append(felled)
	# Alles, was älter als keep_s ist, bis auf die jüngste dieser Stützstellen verwerfen.
	var drop: int = 0
	while drop + 1 < _times.size() and _times[drop + 1] <= t - keep_s:
		drop += 1
	if drop > 0:
		_floor = maxf(_floor, _values[drop])
		_times = _times.slice(drop)
		_values = _values.slice(drop)
	while _times.size() > MAX_SAMPLES:
		_times.remove_at(1)
		_values.remove_at(1)


## Rang-Schwelle zur Zeit [param t]: Stämme von Bäumen mit Rang darunter sind weg.
func cutoff(t: float) -> float:
	var c: float = _floor
	for i: int in _times.size():
		if _times[i] <= t - keep_s:
			c = maxf(c, _values[i])
		else:
			break
	return c
