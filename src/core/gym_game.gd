class_name GymGame
extends RefCounted
## Basis der Gym-Minigames (User-Wunsch 2026-12-05): eine Runde als reine, deterministische Logik.
## Die Runde läuft mit [method advance] (Zeit) und den Eingaben der Unterklassen; jeder Versuch
## landet als Güte ([constant GymTraining.GRADE_MISS] …) in [member grades]. Daraus rechnet
## [GymTraining] Wertung und XP, der Core schreibt sie über den Befehl `gym_result` gut. Gleiche
## Zufalls-Saat und gleiche Eingaben ergeben dieselbe Runde (Tests).

## Ein Versuch ist bewertet: Güte, Serie danach, Ort (0…1 bzw. Feld-Koordinaten, nur zur Anzeige).
signal graded(grade: int, combo: int, at: Vector2)
## Die Runde ist zu Ende.
signal finished

var def: GymGameDef
var grades: PackedInt32Array = []
var elapsed: float = 0.0
var duration: float = 15.0
## Serie aufeinanderfolgender Treffer und die längste der Runde.
var combo: int = 0
var best_combo: int = 0
var hits: int = 0
var perfects: int = 0
var done: bool = false

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Spiel [param id] ([constant GymGameDef.GAMES]) mit Saat [param seed_value]; unbekannt = Timing.
static func create(id: String, p_def: GymGameDef, seed_value: int) -> GymGame:
	var g: GymGame
	if id == GymGameDef.GAME_TARGETS:
		g = GymTargetsGame.new()
	else:
		g = GymTimingGame.new()
	g.def = p_def
	g._rng.seed = seed_value
	g._setup()
	return g


func _setup() -> void:
	pass


## Zeit vergeht um [param dt] Sekunden.
func advance(_dt: float) -> void:
	pass


## Versuche, die eine volle Runde hätte (Nenner der Wertung, siehe [method GymTraining.target_of]).
func target() -> float:
	return 1.0


## Wertung 0…1 der bisherigen Treffer-Liste.
func rating() -> float:
	return GymTraining.rating(def, grades, target())


## Ziel-ID des Spiels ([constant GymGameDef.GAME_TIMING] …).
func kind() -> String:
	return GymGameDef.GAME_TIMING


## Verbleibende Zeit (s).
func time_left() -> float:
	return maxf(duration - elapsed, 0.0)


func _record(grade: int, at: Vector2) -> void:
	grades.append(grade)
	if grade == GymTraining.GRADE_MISS:
		combo = 0
	else:
		combo += 1
		hits += 1
		best_combo = maxi(best_combo, combo)
		if grade == GymTraining.GRADE_PERFECT:
			perfects += 1
	graded.emit(grade, combo, at)


func _finish() -> void:
	if done:
		return
	done = true
	finished.emit()
