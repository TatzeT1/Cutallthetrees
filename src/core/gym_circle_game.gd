class_name GymCircleGame
extends GymGame
## Kreisen (Hantelständer): Mit der Maus ([method pointer], Feld-Koordinaten um die Mitte)
## gleichmäßig Kreise ziehen. Alle `circle.tick_s` Sekunden wird das Tempo (Umdrehungen je s) mit
## dem Bezugstempo verglichen: Der erste gültige Abschnitt legt es fest (Einlaufen, ohne Wertung),
## danach zählt die Abweichung (`perfect_tol`, `hit_tol` als Anteil des Bezugstempos); das
## Bezugstempo folgt langsam (`adapt`). Zu langsam, zu schnell, zu nah an der Mitte und
## Richtungswechsel sind Fehlschläge.

## Länge der Spur der letzten Mausorte (für die Anzeige).
const TRAIL_MAX: int = 40

## Spur der letzten Mausorte (Feld-Koordinaten).
var trail: Array[Vector2] = []
## Geglättetes Tempo (Umdrehungen je s), Bezugstempo (0 = noch offen), Abweichung des letzten
## Abschnitts, Drehrichtung (+1 / −1, 0 = offen).
var tempo: float = 0.0
var ref_tempo: float = 0.0
var last_err: float = 0.0
var dir: float = 0.0

var _last_ang: float = 0.0
var _has_last: bool = false
var _last_p: Vector2 = Vector2.ZERO
var _acc: float = 0.0
var _frame_acc: float = 0.0
var _samples: int = 0
var _tick_t: float = 0.0


## Zahl der gewerteten Abschnitte einer vollen Runde (einer läuft ein).
static func tick_count(p_def: GymGameDef) -> int:
	return maxi(int(floorf(p_def.k_duration_s / p_def.k_tick_s + 1e-6)) - 1, 1)


func _setup() -> void:
	duration = def.k_duration_s


func kind() -> String:
	return GymGameDef.GAME_CIRCLE


func target() -> float:
	return float(tick_count(def))


func pointer(p: Vector2) -> void:
	if done:
		return
	trail.append(p)
	if trail.size() > TRAIL_MAX:
		trail.remove_at(0)
	if p.length() < def.k_min_radius:
		_has_last = false
		return
	var ang: float = atan2(p.y, p.x)
	if _has_last:
		var d: float = wrapf(ang - _last_ang, -PI, PI)
		_acc += d
		_frame_acc += d
		_samples += 1
	_last_ang = ang
	_last_p = p
	_has_last = true


func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	var inst: float = absf(_frame_acc) / maxf(dt, 1e-3) / TAU
	tempo = lerpf(tempo, inst, clampf(dt * 8.0, 0.0, 1.0))
	_frame_acc = 0.0
	_tick_t += dt
	while _tick_t >= def.k_tick_s - 1e-6:
		_tick_t -= def.k_tick_s
		_eval_tick()
	if elapsed >= duration - 1e-6:
		_finish()


func _eval_tick() -> void:
	var rev: float = absf(_acc) / TAU / def.k_tick_s
	if dir == 0.0 and absf(_acc) > 0.3:
		dir = signf(_acc)
	var reversed: bool = dir != 0.0 and signf(_acc) != dir and absf(_acc) > 0.3
	var valid: bool = (
		_samples >= 2 and not reversed and rev >= def.k_rev_min and rev <= def.k_rev_max
	)
	_acc = 0.0
	_samples = 0
	if ref_tempo <= 0.0 and valid:
		ref_tempo = rev
		last_err = 0.0
		return
	var grade: int = GymTraining.GRADE_MISS
	last_err = 9.0
	if valid and ref_tempo > 0.0:
		last_err = absf(rev - ref_tempo) / ref_tempo
		if last_err <= def.k_perfect_tol:
			grade = GymTraining.GRADE_PERFECT
		elif last_err <= def.k_hit_tol:
			grade = GymTraining.GRADE_HIT
		ref_tempo = lerpf(ref_tempo, rev, def.k_adapt)
	_record(grade, _last_p)
