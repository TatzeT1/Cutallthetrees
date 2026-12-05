class_name GymTimingGame
extends GymGame
## Timing-Klick (Hantelbank und vorerst alle Geräte ohne eigenes Spiel): Ein Zeiger pendelt über
## einer Leiste 0…1, [method press] im grünen Bereich ist eine Wiederholung, in der Mitte der Zone
## „Perfekt“. Jeder Treffer macht den Zeiger schneller und die Zone schmaler; ein Fehlklick beendet
## die Runde nicht, er bringt nur Minuspunkte. Ende nach `timing.reps` Treffern oder nach der Zeit.

## Zeigerort 0…1 und Richtung (+1 / −1), Tempo (Leistenlängen je Sekunde).
var pos: float = 0.0
var dir: float = 1.0
var speed: float = 0.5
## Mitte und halbe Breite der Zone.
var zone_center: float = 0.5
var zone_half: float = 0.12


func _setup() -> void:
	duration = def.t_duration_s
	speed = def.t_speed
	zone_half = def.t_zone * 0.5
	pos = 0.0
	_next_zone()


func kind() -> String:
	return GymGameDef.GAME_TIMING


func target() -> float:
	return float(def.t_reps)


## Zeiger weiterbewegen (Pendel: am Rand umkehren); Ende nach der Zeit.
func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	pos += dir * speed * dt
	while pos > 1.0 or pos < 0.0:
		if pos > 1.0:
			pos = 2.0 - pos
			dir = -1.0
		else:
			pos = -pos
			dir = 1.0
	if elapsed >= duration:
		_finish()


## Klick bzw. Leertaste: wertet die Lage des Zeigers. Gibt die Güte zurück (−1 nach dem Ende).
func press() -> int:
	if done:
		return -1
	var off: float = absf(pos - zone_center)
	var grade: int = GymTraining.GRADE_MISS
	if off <= zone_half:
		grade = (
			GymTraining.GRADE_PERFECT
			if off <= zone_half * def.t_perfect_frac
			else GymTraining.GRADE_HIT
		)
	_record(grade, Vector2(pos, 0.0))
	if grade != GymTraining.GRADE_MISS:
		speed *= def.t_speed_gain
		zone_half = maxf(zone_half * def.t_zone_shrink, def.t_zone_min * 0.5)
		_next_zone()
		if hits >= def.t_reps:
			_finish()
	return grade


## Neue Zone: zufällig, ganz auf der Leiste und deutlich neben der alten.
func _next_zone() -> void:
	var lo: float = zone_half + 0.02
	var hi: float = 1.0 - zone_half - 0.02
	var c: float = _rng.randf_range(lo, hi)
	for _i: int in 6:
		if absf(c - zone_center) >= 0.18:
			break
		c = _rng.randf_range(lo, hi)
	zone_center = c
