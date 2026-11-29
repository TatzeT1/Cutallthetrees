class_name StreamGrid
extends RefCounted
## Welche Chunks eines quadratischen Gitters um die Kamera geladen sein sollen (M5.5 Teil 1,
## Konzept 1.3). Reine Logik, für Einzelbäume und Baumgruppen-Kacheln derselbe Code.
##
## Ein Chunk (Schlüssel (cx, cz), Kante [member chunk_size]) wird geladen, sobald sein
## nächster Punkt näher als der Lade-Radius an der Kamera liegt, und erst entladen, wenn er
## weiter als Lade-Radius + [member hysteresis] Chunks weg ist (kein Flackern an der Grenze).
## [method update] liefert die Mengen „laden“ (nach Entfernung sortiert, nächste zuerst) und
## „entladen“; „behalten“ ist der Rest von [member loaded].

var chunk_size: float = 60.48
## Zusätzliche Chunks vor dem Entladen (Hysterese).
var hysteresis: float = 1.0
## Aktuell geladene Chunks.
var loaded: Dictionary[Vector2i, bool] = {}


## Ergebnis von [method update].
class Delta:
	extends RefCounted
	var loads: Array[Vector2i] = []
	var unload: Array[Vector2i] = []


func _init(p_chunk_size: float = 60.48, p_hysteresis: float = 1.0) -> void:
	chunk_size = maxf(p_chunk_size, 1e-3)
	hysteresis = maxf(p_hysteresis, 0.0)


## Chunk, in dem die Weltkoordinate (wx, wz) liegt.
func chunk_of(wx: float, wz: float) -> Vector2i:
	return Vector2i(floori(wx / chunk_size), floori(wz / chunk_size))


## Abstand der Kamera (wx, wz) zum nächsten Punkt des Chunks [param key] (0 innen).
func distance_to(key: Vector2i, wx: float, wz: float) -> float:
	var x0: float = key.x * chunk_size
	var z0: float = key.y * chunk_size
	var dx: float = maxf(maxf(x0 - wx, wx - (x0 + chunk_size)), 0.0)
	var dz: float = maxf(maxf(z0 - wz, wz - (z0 + chunk_size)), 0.0)
	return sqrt(dx * dx + dz * dz)


## Alle Chunks, die bei Kamera (wx, wz) und [param radius] geladen sein sollen, nach
## Entfernung sortiert.
func wanted(wx: float, wz: float, radius: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if radius <= 0.0:
		return out
	var c: Vector2i = chunk_of(wx, wz)
	var n: int = ceili(radius / chunk_size) + 1
	var dist: Dictionary[Vector2i, float] = {}
	for dz: int in range(-n, n + 1):
		for dx: int in range(-n, n + 1):
			var key: Vector2i = Vector2i(c.x + dx, c.y + dz)
			var d: float = distance_to(key, wx, wz)
			if d < radius:
				out.append(key)
				dist[key] = d
	out.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			if dist[a] != dist[b]:
				return dist[a] < dist[b]
			return a.x < b.x if a.x != b.x else a.y < b.y
	)
	return out


## Neue Kameraposition: berechnet „laden“ und „entladen“ und übernimmt sie in [member loaded].
func update(wx: float, wz: float, radius: float) -> Delta:
	var d: Delta = Delta.new()
	for key: Vector2i in wanted(wx, wz, radius):
		if not loaded.has(key):
			d.loads.append(key)
			loaded[key] = true
	var keep_r: float = radius + hysteresis * chunk_size if radius > 0.0 else 0.0
	for key: Vector2i in loaded.keys():
		if distance_to(key, wx, wz) >= keep_r and not d.loads.has(key):
			d.unload.append(key)
	for key: Vector2i in d.unload:
		loaded.erase(key)
	d.unload.sort()
	return d


## Vergisst alles (z. B. nach einem Teleport); die Aufrufer entladen selbst.
func clear() -> void:
	loaded.clear()
