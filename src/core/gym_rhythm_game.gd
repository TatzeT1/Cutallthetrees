class_name GymRhythmGame
extends GymGame
## Rhythmus (Laufband): Schritte laufen auf eine Linie zu, [method press_dir] (Links/Rechts, A/D)
## im Takt trifft sie. Der Takt wird mit jedem Schritt schneller (`rhythm.beat_gain`). Treffer in
## den ersten `rhythm.perfect_frac` des Fensters sind „Perfekt“; falsche Seite, verpasste Schritte
## und Tasten ohne Schritt in Reichweite sind Fehlschläge. Die Folge der Schritte steht beim
## Start fest (Saat), [method note_count] gibt ihre Länge für die Wertung.


## Ein Schritt: Zeitpunkt auf der Linie, Seite (DIR_LEFT / DIR_RIGHT) und ob er erledigt ist.
class Note:
	extends RefCounted
	var t: float = 0.0
	var dir: int = 0
	var done: bool = false
	var grade: int = -1


var notes: Array[Note] = []
## Index des ersten offenen Schritts.
var first: int = 0


## Zeitpunkte aller Schritte einer Runde (s), aufsteigend.
static func schedule(p_def: GymGameDef) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	var t: float = p_def.r_first_s
	var gap: float = p_def.r_beat_s
	var last: float = p_def.r_duration_s - p_def.r_window_s - 0.05
	while t <= last and out.size() < GymTraining.MAX_GRADES:
		out.append(t)
		t += gap
		gap = maxf(gap * p_def.r_beat_gain, p_def.r_beat_min_s)
	return out


## Zahl der Schritte einer vollen Runde (Nenner der Wertung).
static func note_count(p_def: GymGameDef) -> int:
	return schedule(p_def).size()


func _setup() -> void:
	duration = def.r_duration_s
	var run: int = 0
	var prev: int = -1
	for t: float in schedule(def):
		var n: Note = Note.new()
		n.t = t
		n.dir = _rng.randi() % 2
		# Höchstens drei gleiche Seiten hintereinander.
		if n.dir == prev:
			run += 1
			if run >= 3:
				n.dir = 1 - n.dir
				run = 0
		else:
			run = 0
		prev = n.dir
		notes.append(n)


func kind() -> String:
	return GymGameDef.GAME_RHYTHM


func uses_keys() -> bool:
	return true


func target() -> float:
	return float(notes.size())


func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	_expire()
	if elapsed >= duration:
		_finish()


## Seite gedrückt: wertet den ältesten offenen Schritt, falls er in Reichweite ist.
func press_dir(dir: int) -> int:
	if done:
		return -1
	if dir != DIR_LEFT and dir != DIR_RIGHT:
		return -1
	_expire()
	if first >= notes.size() or notes[first].t - elapsed > def.r_window_s:
		_record(GymTraining.GRADE_MISS, Vector2(float(dir), 0.0))
		return GymTraining.GRADE_MISS
	var n: Note = notes[first]
	var grade: int = GymTraining.GRADE_MISS
	if n.dir == dir:
		var off: float = absf(elapsed - n.t)
		grade = (
			GymTraining.GRADE_PERFECT
			if off <= def.r_window_s * def.r_perfect_frac
			else GymTraining.GRADE_HIT
		)
	_resolve(n, grade)
	return grade


## Abstand (s) bis der Schritt [param n] die Linie erreicht (negativ: schon vorbei).
func until(n: Note) -> float:
	return n.t - elapsed


func _resolve(n: Note, grade: int) -> void:
	n.done = true
	n.grade = grade
	first += 1
	_record(grade, Vector2(float(n.dir), 0.0))


## Schritte, die das Fenster verlassen haben, sind verpasst.
func _expire() -> void:
	while first < notes.size() and elapsed - notes[first].t > def.r_window_s:
		_resolve(notes[first], GymTraining.GRADE_MISS)
