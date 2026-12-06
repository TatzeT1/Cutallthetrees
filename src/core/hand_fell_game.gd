class_name HandFellGame
extends RefCounted
## Minigame „Fallkerb + Fällschnitt“ (Hand-Fällen, Entscheidung 2026-12-06) als reine,
## deterministische Logik. Ablauf in vier Phasen:
## 1. [constant Phase.DIRECTION]: Fallrichtung wählen ([method turn], [method set_dir]),
##    dann [method confirm].
## 2. [constant Phase.NOTCH]: Fallkerb auf der Fallseite. Werkzeuge mit Einzelhieben (`tap`): eine
##    Markierung wandert über den Stammquerschnitt, [method hit_notch] im Fenster schlägt Späne
##    (perfekter Treffer mehr, Fehlschlag nichts und kurzes Stolpern). Motorsäge (`hold`): [method
##    hold_notch] und die Schnittlinie mit [method set_guide] führen.
## 3. [constant Phase.CUT]: Fällschnitt von der Gegenseite, [method saw] halten. Die Bruchleiste
##    ([method hinge], Anteil des Durchmessers) schrumpft. Loslassen in der grünen Zone:
##    kontrollierter Fall; zu früh: Baum steht, nachsetzen; zu weit gesägt (Leiste reißt): Bruch,
##    Fall unkontrolliert.
## 4. [constant Phase.DONE]: [member outcome] (`clean`, `rough`, `snap`), [member quality] 0..1.
## Gleiche Saat und gleiche Eingaben ergeben denselben Lauf. Das Ergebnis geht als Befehl `fell`
## an den Core ([method command_args], [HandFellRules]).

enum Phase { DIRECTION, NOTCH, CUT, DONE }

const GRADE_MISS: int = 0
const GRADE_HIT: int = 1
const GRADE_PERFECT: int = 2
## Perfekt-Zone als Anteil des Fensters, Späne-Faktor perfekter Treffer, Wertung je Güte.
const PERFECT_SHARE: float = 0.35
const PERFECT_CHIP: float = 1.5
const SCORE_HIT: float = 0.6
## Stolpern nach einem Fehlschlag (s).
const STUMBLE_S: float = 0.35
## Tempo der Kerbe neben der Linie (Anteil) beim Sägen der Motorsäge.
const OFF_LINE_RATE: float = 0.25
## Gewicht von Kerbe und Schnitt in der Güte; Abzug je Nachsetzen.
const NOTCH_WEIGHT: float = 0.4
const CUT_WEIGHT: float = 0.6
const STUCK_PENALTY: float = 0.05
## Ereignisse für Ton und Anzeige.
const EV_HIT: String = "hit"
const EV_PERFECT: String = "perfect"
const EV_MISS: String = "miss"
const EV_NOTCHED: String = "notched"
const EV_STUCK: String = "stuck"
const EV_SNAP: String = "snap"
const EV_FALL: String = "fall"

var def: DefsHandFell.HandFellDef = null
var tool: DefsHandFell.ToolDef = null
var cell: Vector2i = Vector2i.ZERO
var phase: Phase = Phase.DIRECTION
## Gewählte Fallrichtung (rad, Welt: x = cos, z = sin).
var dir: float = 0.0
var elapsed: float = 0.0
## Kerbtiefe (Anteil des Durchmessers).
var depth: float = 0.0
## Markierung (0..1) und Mitte des Trefferfensters bzw. der Schnittlinie.
var marker: float = 0.0
var target_c: float = 0.5
var guide: float = 0.5
var stumble: float = 0.0
var grades: PackedInt32Array = PackedInt32Array()
## Gesägte Tiefe (Anteil des Durchmessers von der Gegenseite) und ob gerade gesägt wird.
var cut: float = 0.0
var sawing: bool = false
var notching: bool = false
var stuck: int = 0
## Ergebnis: `clean`, `rough`, `snap`; Güte 0..1.
var outcome: String = ""
var quality: float = 0.0
var events: Array[String] = []

var _marker_dir: float = 1.0
var _hold_time: float = 0.0
var _on_time: float = 0.0
var _cut_q: float = 0.0
var _phase_t: float = 0.0
var _wave: Vector2 = Vector2.ONE
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func create(
	g: DefsHandFell.HandFellDef,
	td: DefsHandFell.ToolDef,
	seed_value: int,
	start_dir: float = 0.0,
	p_cell: Vector2i = Vector2i.ZERO
) -> HandFellGame:
	var h: HandFellGame = HandFellGame.new()
	h.def = g
	h.tool = td
	h.cell = p_cell
	h.dir = start_dir
	h._rng.seed = seed_value
	h._wave = Vector2(h._rng.randf_range(0.0, TAU), h._rng.randf_range(0.0, TAU))
	h._new_target()
	return h


## Fallrichtung drehen (rad); nur in der Richtungs-Phase.
func turn(delta: float) -> void:
	if phase == Phase.DIRECTION:
		dir = wrapf(dir + delta, -PI, PI)


func set_dir(angle: float) -> void:
	if phase == Phase.DIRECTION:
		dir = wrapf(angle, -PI, PI)


## Richtung bestätigen: weiter zum Fallkerb.
func confirm() -> bool:
	if phase != Phase.DIRECTION:
		return false
	phase = Phase.NOTCH
	_phase_t = 0.0
	return true


## Zeit vergeht um [param dt] Sekunden.
func advance(dt: float) -> void:
	if phase == Phase.DONE or dt <= 0.0:
		return
	elapsed += dt
	_phase_t += dt
	match phase:
		Phase.NOTCH:
			if tool.is_hold():
				_advance_hold(dt)
			else:
				_advance_marker(dt)
		Phase.CUT:
			if sawing:
				cut += (1.0 - def.notch_depth - def.hinge_center) / tool.cut_s * dt
				if hinge() < def.hinge_center - tool.hinge_tol:
					_end_cut(true)


func _advance_marker(dt: float) -> void:
	stumble = maxf(stumble - dt, 0.0)
	marker += _marker_dir * dt / tool.marker_s
	if marker >= 1.0:
		marker = 1.0 - (marker - 1.0)
		_marker_dir = -1.0
	elif marker <= 0.0:
		marker = -marker
		_marker_dir = 1.0
	marker = clampf(marker, 0.0, 1.0)


func _advance_hold(dt: float) -> void:
	var t: float = _phase_t
	target_c = clampf(0.5 + 0.28 * sin(t * 2.1 + _wave.x) + 0.12 * sin(t * 3.7 + _wave.y), 0.1, 0.9)
	if not notching:
		return
	var on: bool = absf(guide - target_c) <= tool.window
	_hold_time += dt
	if on:
		_on_time += dt
	depth += def.notch_depth / tool.notch_s * (1.0 if on else OFF_LINE_RATE) * dt
	if depth >= def.notch_depth - 1e-9:
		_finish_notch()


## Einzelhieb in der Kerb-Phase (tap): Güte oder −1, wenn nichts zählt.
func hit_notch() -> int:
	if phase != Phase.NOTCH or tool.is_hold() or stumble > 0.0:
		return -1
	var off: float = absf(marker - target_c)
	var grade: int = GRADE_MISS
	if off <= tool.window:
		grade = GRADE_PERFECT if off <= tool.window * PERFECT_SHARE else GRADE_HIT
	grades.append(grade)
	if grade == GRADE_MISS:
		stumble = STUMBLE_S
		events.append(EV_MISS)
		return grade
	var chip: float = def.notch_depth / float(maxi(tool.notch_hits, 1))
	depth += chip * (PERFECT_CHIP if grade == GRADE_PERFECT else 1.0)
	events.append(EV_PERFECT if grade == GRADE_PERFECT else EV_HIT)
	_new_target()
	if depth >= def.notch_depth - 1e-9:
		_finish_notch()
	return grade


## Motorsäge: Taste für die Kerbe halten bzw. loslassen.
func hold_notch(on: bool) -> void:
	if phase == Phase.NOTCH and tool.is_hold():
		notching = on


## Lage des Mauszeigers quer zum Stamm (0..1) für die Schnittlinie.
func set_guide(v: float) -> void:
	guide = clampf(v, 0.0, 1.0)


## Taste für den Fällschnitt halten ([param on] = true) bzw. loslassen.
func saw(on: bool) -> void:
	if phase != Phase.CUT:
		return
	if on:
		sawing = true
		return
	if not sawing:
		return
	sawing = false
	var h: float = hinge()
	if h > def.hinge_center + tool.hinge_tol:
		stuck += 1
		events.append(EV_STUCK)
		return
	_cut_q = 1.0 - 0.5 * absf(h - def.hinge_center) / maxf(tool.hinge_tol, 1e-6)
	_end_cut(false)


## Restliche Bruchleiste (Anteil des Durchmessers).
func hinge() -> float:
	return 1.0 - depth - cut


## true, wenn die Bruchleiste in der grünen Zone liegt.
func in_green() -> bool:
	return absf(hinge() - def.hinge_center) <= tool.hinge_tol


## Anteil der Kerbe bis zum Ziel (0..1).
func notch_progress() -> float:
	return clampf(depth / maxf(def.notch_depth, 1e-6), 0.0, 1.0)


## Wertung der Kerbe 0..1 (Treffer bzw. Zeit auf der Linie).
func notch_quality() -> float:
	if tool.is_hold():
		return _on_time / _hold_time if _hold_time > 0.0 else 0.0
	if grades.is_empty():
		return 0.0
	var sum: float = 0.0
	for g: int in grades:
		sum += 1.0 if g == GRADE_PERFECT else (SCORE_HIT if g == GRADE_HIT else 0.0)
	return sum / float(grades.size())


## Ereignisse seit dem letzten Aufruf (für Ton und Anzeige).
func take_events() -> Array[String]:
	var out: Array[String] = events
	events = []
	return out


## Tatsächliche Fallrichtung (rad) nach Streuung bei Pfusch ([HandFellRules]).
func fall_dir() -> float:
	return HandFellRules.actual_dir(def, dir, outcome, quality, cell)


## Argumente des Befehls `fell` ([method GameCommand.fell]).
func command_args() -> Dictionary:
	return {
		"gx": cell.x,
		"gz": cell.y,
		"dir": snappedf(rad_to_deg(dir), 0.1),
		"outcome": outcome,
		"quality": snappedf(quality, 0.001),
		"secs": snappedf(elapsed, 0.1),
	}


func _new_target() -> void:
	# Fenster so wählen, dass es ganz im Querschnitt liegt.
	var lo: float = tool.window + 0.05
	target_c = _rng.randf_range(lo, 1.0 - lo)


func _finish_notch() -> void:
	depth = def.notch_depth
	phase = Phase.CUT
	_phase_t = 0.0
	notching = false
	events.append(EV_NOTCHED)


func _end_cut(broke: bool) -> void:
	sawing = false
	phase = Phase.DONE
	if broke:
		_cut_q = 0.0
		outcome = HandFellRules.OUT_SNAP
		events.append(EV_SNAP)
	quality = clampf(
		NOTCH_WEIGHT * notch_quality() + CUT_WEIGHT * _cut_q - STUCK_PENALTY * float(stuck),
		0.0,
		1.0
	)
	if not broke:
		outcome = (
			HandFellRules.OUT_CLEAN if quality >= def.clean_quality else HandFellRules.OUT_ROUGH
		)
		events.append(EV_FALL)
