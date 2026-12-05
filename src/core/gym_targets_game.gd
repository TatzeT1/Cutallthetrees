class_name GymTargetsGame
extends GymGame
## Ziele anklicken (Hackstumpf): Auf dem Holzklotz leuchten Markierungen auf, [method click]
## trifft eine davon, bevor sie verblasst. Ein Treffer in den ersten `targets.perfect_frac` der
## Lebensdauer ist „Perfekt“; eine verblasste Markierung und ein Fehlklick zählen als Fehlschlag.
## Orte liegen im Feld (Einheitskreis um die Mitte des Klotzes, y nach unten wie am Bildschirm);
## die Anzeige legt das Feld auf den Stumpf.


## Eine leuchtende Markierung.
class Marker:
	extends RefCounted
	var pos: Vector2 = Vector2.ZERO
	var age: float = 0.0
	var life: float = 1.0
	var id: int = 0

	## Verbleibender Anteil der Lebensdauer 1 … 0.
	func left() -> float:
		return clampf(1.0 - age / life, 0.0, 1.0)


## Abstand zu den Rändern des Feldes, in dem Markierungen erscheinen (Einheitskreis).
const FIELD_USE: float = 0.78
## Mindestabstand zweier Markierungen im Feld.
const MIN_GAP: float = 0.42

## Markierungen, die gerade leuchten, und wie viele es bisher gab.
var alive: Array[Marker] = []
var spawned: int = 0

var _next_spawn: float = 0.3


func _setup() -> void:
	duration = def.g_duration_s


func kind() -> String:
	return GymGameDef.GAME_TARGETS


func target() -> float:
	return maxf(float(grades.size()), 1.0)


## Markierungen altern und erscheinen; Ende, wenn die Zeit um und nichts mehr aktiv ist.
func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	var keep: Array[Marker] = []
	for m: Marker in alive:
		m.age += dt
		if m.age >= m.life:
			_record(GymTraining.GRADE_MISS, m.pos)
		else:
			keep.append(m)
	alive = keep
	var stop_at: float = duration - def.g_life_s
	if elapsed >= _next_spawn and elapsed < stop_at and alive.size() < def.g_max_alive:
		_spawn()
		var f: float = clampf(elapsed / maxf(stop_at, 0.001), 0.0, 1.0)
		_next_spawn = elapsed + lerpf(def.g_spawn_s, def.g_spawn_end_s, f)
	if elapsed >= duration and alive.is_empty():
		_finish()


## Klick an [param at] (Feld-Koordinaten): nächste Markierung im Trefferradius, sonst Fehlklick.
## Gibt die Güte zurück (−1 nach dem Ende).
func click(at: Vector2) -> int:
	if done:
		return -1
	var best: Marker = null
	var best_d: float = def.g_radius * 1.25
	for m: Marker in alive:
		var d: float = m.pos.distance_to(at)
		if d <= best_d:
			best = m
			best_d = d
	if best == null:
		_record(GymTraining.GRADE_MISS, at)
		return GymTraining.GRADE_MISS
	var fresh: bool = best.age / best.life <= def.g_perfect_frac
	alive.erase(best)
	var grade: int = GymTraining.GRADE_PERFECT if fresh else GymTraining.GRADE_HIT
	_record(grade, best.pos)
	if elapsed >= duration and alive.is_empty():
		_finish()
	return grade


func _spawn() -> void:
	var m: Marker = Marker.new()
	m.life = def.g_life_s
	m.id = spawned
	spawned += 1
	var p: Vector2 = Vector2.ZERO
	for _i: int in 10:
		var ang: float = _rng.randf() * TAU
		var r: float = sqrt(_rng.randf()) * FIELD_USE
		p = Vector2(cos(ang), sin(ang)) * r
		var free: bool = true
		for o: Marker in alive:
			if o.pos.distance_to(p) < MIN_GAP:
				free = false
		if free:
			break
	m.pos = p
	alive.append(m)
