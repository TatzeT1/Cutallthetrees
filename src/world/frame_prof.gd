class_name FrameProf
extends RefCounted
## Zeitmarken je Bild (Perf-Runde, Ruckler-Zuordnung): Abschnitte des Hauptthreads sammeln ihre
## Mikrosekunden unter einem Namen, der Benchmark liest und leert sie nach jedem Bild und gibt
## sie bei einem Ruckler aus. Aus (Standard) kostet ein Aufruf nur den Vergleich.

static var enabled: bool = false
static var _usec: Dictionary[String, int] = {}


## Startmarke (0, wenn aus).
static func begin() -> int:
	return Time.get_ticks_usec() if enabled else 0


## Bucht die Zeit seit [param t0] auf [param label].
static func end(label: String, t0: int) -> void:
	if enabled:
		_usec[label] = _usec.get(label, 0) + Time.get_ticks_usec() - t0


## Gibt die Abschnitte dieses Bildes (nur ≥ [param min_ms], größte zuerst) als Text zurück und
## leert den Speicher.
static func take(min_ms: float = 1.0) -> String:
	var keys: Array = _usec.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return _usec[a] > _usec[b])
	var parts: PackedStringArray = []
	for k: String in keys:
		var ms: float = float(_usec[k]) / 1000.0
		if ms >= min_ms:
			parts.append("%s=%.1f" % [k, ms])
	_usec.clear()
	return " ".join(parts)
