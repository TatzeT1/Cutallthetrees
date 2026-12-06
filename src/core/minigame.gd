class_name Minigame
extends RefCounted
## Baukasten der Hand-Minigames (Paket B10, `docs/PLAN_BASIS.md` 2.3): ein Arbeitsgang an einer
## Hand-Station als reine, deterministische Logik. Die fünf Grundtypen ([constant
## DefsHandStations.MINIGAMES]) sind Zeitfenster-Spiele auf einer normierten Zeitachse u = 0 … 1
## (ein Durchlauf dauert [member cycle_s], bei der Station die Mindestdauer des Gangs):
## - `takt`      ein Zeiger läuft über die Leiste, ein Druck im Fenster,
## - `ring`      ein Ring schließt sich, ein Druck, wenn er die Marke trifft,
## - `kreisen`   die Kurbel dreht eine Runde, zwei Drücke an den beiden Marken,
## - `halten`    Taste halten, der Balken füllt sich, Loslassen im Fenster,
## - `haemmern`  `param` Schläge im Takt (Klicks an den Taktmarken).
## Das Ergebnis ist [constant RESULT_PERFECT] (alle Treffer in der Perfekt-Zone), [constant
## RESULT_NORMAL] (alle im äußeren Fenster) oder [constant RESULT_MISS] (Lauf verfehlt, die Station
## läuft neu an, es geht nie Material verloren). Es wird nie von selbst ein Gang daraus: ohne
## Eingabe endet der Lauf als Fehlschlag (keine Auto-Einstellung, Entscheidung 7.7). Die Breite
## der Perfekt-Zone [member zone] kommt aus [method HandStations.perfect_zone] (Tempo verbreitert
## sie), das äußere Fenster ist [constant OUTER_MULT]-mal so breit. Die Gym-Minigames
## ([GymGame]) behalten ihre eigene Rundenlogik mit Wertung; beide teilen sich die
## Zonen-Idee (Zone, Perfekt-Anteil), nicht den Code.
## Gleiche Saat und gleiche Eingaben ergeben denselben Lauf (Tests).

## Ein Druck ist bewertet: Güte ([constant GRADE_MISS], [constant GRADE_HIT], [constant
## GRADE_PERFECT]) und Ort auf der Zeitachse (0 … 1).
signal graded(grade: int, at: float)
## Der Lauf ist zu Ende ([param result] ist RESULT_*).
signal finished(result: int)

const TAKT: String = "takt"
const HALTEN: String = "halten"
const HAEMMERN: String = "haemmern"
const KREISEN: String = "kreisen"
const RING: String = "ring"

const GRADE_MISS: int = 0
const GRADE_HIT: int = 1
const GRADE_PERFECT: int = 2

const RESULT_MISS: int = -1
const RESULT_NORMAL: int = 0
const RESULT_PERFECT: int = 1

## Das äußere Fenster ist so viel breiter als die Perfekt-Zone.
const OUTER_MULT: float = 2.5
## Nachlauf (Anteil des Durchlaufs) nach u = 1, bis ein Lauf ohne Treffer als Fehlschlag endet.
const TAIL: float = 0.15
## Lage der ersten Marke (u) liegt zufällig in diesem Bereich: nie so früh, dass der Gang vor der
## Mindestdauer fertig wäre, nie hinter dem Ende.
const MARK_MIN: float = 0.6
const MARK_MAX: float = 0.88
## Abstand der beiden Kurbel-Marken (u).
const CRANK_GAP: float = 0.32
## Schläge beim Hämmern, wenn `param` fehlt.
const DEFAULT_BEATS: int = 4
## Frühester Schlag (u) beim Hämmern.
const BEAT_START: float = 0.18
## Ein Schlag zählt für diese Marke, wenn er näher als dieser Anteil des Taktabstands liegt.
const BEAT_REACH: float = 0.5

var kind: String = TAKT
## Breite der Perfekt-Zone (Anteil der Zeitachse; beim Hämmern des Taktabstands).
var zone: float = 0.2
var param: float = 0.0
var cycle_s: float = 2.0
var elapsed: float = 0.0
var done: bool = false
var result: int = RESULT_MISS
## Marken (u), die getroffen werden müssen, und welche schon getroffen sind.
var marks: PackedFloat64Array = []
var matched: Array[bool] = []
var grades: PackedInt32Array = []
## Ein Druck gilt gerade (Halten).
var holding: bool = false

var _hold_t0: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Neuer Lauf des Typs [param p_kind] mit Perfekt-Zone [param p_zone], Typ-Parameter [param p_param]
## und Dauer [param p_cycle_s]. Unbekannte Typen laufen als `takt`.
static func create(
	p_kind: String, p_zone: float, p_param: float, p_cycle_s: float, seed_value: int
) -> Minigame:
	var m: Minigame = Minigame.new()
	m.kind = p_kind if DefsHandStations.MINIGAMES.has(p_kind) else TAKT
	m.zone = clampf(p_zone, 0.02, 0.9)
	m.param = p_param
	m.cycle_s = maxf(p_cycle_s, 0.2)
	m._rng.seed = seed_value
	m._setup()
	return m


## Lauf für die Station [param sd] des Spielers [param p]: Zone aus Tempo-Stufe, Dauer aus
## Mindestdauer, Kraft und Bonus-Tempo des letzten Gangs ([method HandStations.gap_ticks]).
static func for_station(
	defs: Defs,
	state: GameState,
	p: PlayerState,
	sd: DefsHandStations.StationDef,
	rec: Dictionary,
	seed_value: int
) -> Minigame:
	var cycle: float = float(HandStations.gap_ticks(defs, state, p, sd, rec)) / 10.0
	var zone_w: float = HandStations.perfect_zone(defs, state, p, sd)
	return create(sd.minigame_type, zone_w, sd.minigame_param, cycle, seed_value)


func _setup() -> void:
	marks = PackedFloat64Array()
	var c: float = _rng.randf_range(MARK_MIN, MARK_MAX)
	match kind:
		KREISEN:
			marks.append(c - CRANK_GAP)
			marks.append(c)
		HAEMMERN:
			var n: int = maxi(roundi(param) if param >= 1.0 else DEFAULT_BEATS, 2)
			for i: int in n:
				marks.append(lerpf(BEAT_START, MARK_MAX, float(i) / float(n - 1)))
		_:
			marks.append(c)
	matched.clear()
	for _i: int in marks.size():
		matched.append(false)


## Abstand der Marken (u), an dem die Fensterbreiten gemessen werden: 1 bei einer Marke, sonst der
## Abstand zur nächsten (Hämmern, Kurbel), mindestens eine Taktlänge.
func spacing() -> float:
	if marks.size() < 2:
		return 1.0
	if kind == HAEMMERN:
		return (marks[1] - marks[0]) * OUTER_MULT
	return 1.0


## Halbe Breite (u) der Perfekt-Zone und des äußeren Fensters.
func inner_half() -> float:
	return zone * 0.5 * spacing()


func outer_half() -> float:
	return inner_half() * OUTER_MULT


## Aktuelle Lage auf der Zeitachse u (0 … 1 und danach im Nachlauf bis 1 + TAIL); beim Halten die
## Füllung des Balkens.
func progress() -> float:
	if kind == HALTEN:
		return clampf((elapsed - _hold_t0) / cycle_s, 0.0, 1.0 + TAIL) if holding else 0.0
	return minf(elapsed / cycle_s, 1.0 + TAIL)


## Zeit vergeht um [param dt] Sekunden.
func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	if kind == HALTEN:
		if holding and (elapsed - _hold_t0) / cycle_s >= 1.0 + TAIL:
			release()
		elif elapsed / cycle_s >= 2.0 + TAIL:
			_end()
		return
	if elapsed / cycle_s >= 1.0 + TAIL:
		_end()


## Druck der Taste bzw. Klick. Gibt die Güte zurück (GRADE_*), −1 nach dem Ende.
func press() -> int:
	if done:
		return -1
	if kind == HALTEN:
		if not holding:
			holding = true
			_hold_t0 = elapsed
		return GRADE_MISS
	return _judge(elapsed / cycle_s)


## Taste losgelassen (nur Halten wertet): Güte oder −1.
func release() -> int:
	if done or kind != HALTEN or not holding:
		return -1
	holding = false
	return _judge((elapsed - _hold_t0) / cycle_s)


## Bewertet einen Druck auf der Zeitachse bei [param x]: die nächste freie Marke entscheidet.
func _judge(x: float) -> int:
	var best: int = -1
	var best_off: float = INF
	for i: int in marks.size():
		if matched[i]:
			continue
		var off: float = absf(x - marks[i])
		if off < best_off:
			best_off = off
			best = i
	var grade: int = GRADE_MISS
	if best >= 0 and best_off <= outer_half():
		grade = GRADE_PERFECT if best_off <= inner_half() else GRADE_HIT
		matched[best] = true
	grades.append(grade)
	graded.emit(grade, x)
	# Ein Fehldruck beendet Läufe mit einer Marke und die Kurbel; beim Hämmern wird er verziehen.
	if grade == GRADE_MISS and (marks.size() == 1 or kind == KREISEN):
		_end()
	elif not matched.has(false):
		_end()
	return grade


## Lauf abschließen: alle Marken getroffen = Gang (perfekt, wenn jeder Treffer es war), sonst nicht.
func _end() -> void:
	if done:
		return
	done = true
	holding = false
	if matched.has(false):
		result = RESULT_MISS
	else:
		var perfect: bool = true
		for g: int in grades:
			if g == GRADE_HIT:
				perfect = false
		result = RESULT_PERFECT if perfect else RESULT_NORMAL
	finished.emit(result)


## Wert für [constant GameCommand.HAND_WORK]: 1 = perfekt, 0 = normal (nur sinnvoll bei einem
## Ergebnis ohne Fehlschlag).
func command_grade() -> int:
	return 1 if result == RESULT_PERFECT else 0


## true, wenn der Lauf gelungen ist (Gang zählt).
func succeeded() -> bool:
	return done and result != RESULT_MISS
