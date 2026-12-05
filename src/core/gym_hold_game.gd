class_name GymHoldGame
extends GymGame
## Halten (Klimmzugstange): Solange die Halte-Taste ([method set_hold]: Leertaste oder linke
## Maustaste) gedrückt ist, zieht der Spieler sich hoch. Der Balken wackelt von selbst
## ([method wobble], die Störung wächst im Lauf der Runde); die Maus ([method pointer], Feld-x)
## schiebt ihn zurück: Balken = Maus + Störung. Zeit im Zielbereich (halbe Breite `hold.zone`,
## Feld-Einheiten) zählt. Alle `hold.tick_s` Sekunden gibt es eine Güte nach dem Anteil der Zeit im
## Ziel (`hit_frac`, `perfect_frac`).

## Balken in Feld-Einheiten (0 = Mitte) und Mausort.
var bar: float = 0.0
var pointer_x: float = 0.0
var holding: bool = false
## Gesamtzeit im Zielbereich (s), Zeit davon im laufenden Abschnitt und dessen Länge bisher.
var zone_s: float = 0.0
var tick_in: float = 0.0
var tick_t: float = 0.0

var _phase_a: float = 0.0
var _phase_b: float = 0.0


## Zahl der Abschnitte einer vollen Runde (Nenner der Wertung).
static func tick_count(p_def: GymGameDef) -> int:
	return int(floorf(p_def.h_duration_s / p_def.h_tick_s + 1e-6))


func _setup() -> void:
	duration = def.h_duration_s
	_phase_a = _rng.randf() * TAU
	_phase_b = _rng.randf() * TAU
	bar = wobble(0.0)


func kind() -> String:
	return GymGameDef.GAME_HOLD


func target() -> float:
	return float(tick_count(def))


## Störung des Balkens zur Zeit [param t] (Feld-Einheiten): zwei Wellen, Ausschlag wächst.
func wobble(t: float) -> float:
	var f: float = clampf(t / maxf(duration, 0.01), 0.0, 1.0)
	var amp: float = lerpf(def.h_amp_start, def.h_amp_end, f)
	return amp * (0.62 * sin(1.3 * t + _phase_a) + 0.38 * sin(2.9 * t + _phase_b))


func pointer(p: Vector2) -> void:
	pointer_x = clampf(p.x, -1.0, 1.0)


func set_hold(on: bool) -> void:
	holding = on and not done


## true, wenn der Balken jetzt im Zielbereich liegt.
func in_zone() -> bool:
	return absf(bar) <= def.h_zone


func advance(dt: float) -> void:
	var left: float = dt
	while left > 1e-9 and not done:
		var s: float = minf(left, 0.05)
		left -= s
		_step(s)


func _step(s: float) -> void:
	elapsed += s
	bar = clampf(pointer_x + wobble(elapsed), -1.4, 1.4)
	tick_t += s
	if holding and in_zone():
		tick_in += s
		zone_s += s
	if tick_t >= def.h_tick_s - 1e-6:
		var frac: float = tick_in / maxf(tick_t, 1e-6)
		var grade: int = GymTraining.GRADE_MISS
		if frac >= def.h_perfect_frac:
			grade = GymTraining.GRADE_PERFECT
		elif frac >= def.h_hit_frac:
			grade = GymTraining.GRADE_HIT
		_record(grade, Vector2(bar, 0.0))
		tick_t = 0.0
		tick_in = 0.0
	if elapsed >= duration - 1e-6:
		_finish()
