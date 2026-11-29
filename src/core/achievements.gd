class_name Achievements
extends RefCounted
## Wahrzeichen-Erfolge (Plan 2.4/2.6): Jedes Wahrzeichen schaltet beim Erreichen einen
## Erfolg frei. Gespeichert wird in [member GameState.landmark_times] (ID -> Spielzeit), damit
## jeder Erfolg genau einmal gemeldet wird, auch über Speichern und Laden hinweg.
## Reine Logik ohne Nodes.

## Spielzeit für still nachgetragene Erfolge (Spielstand von vor M4, Checkpoints): Der
## echte Zeitpunkt ist unbekannt, die Endstatistik zeigt dann keine Zeit.
const UNKNOWN_TIME: float = -1.0


## Trägt alle neu erreichten Wahrzeichen mit der aktuellen Spielzeit ein und gibt sie in
## aufsteigender Reihenfolge zurück (leer, wenn keins dazugekommen ist).
static func collect_new(defs: Defs, state: GameState) -> Array[Defs.LandmarkDef]:
	return _collect(defs, state, state.play_time_s)


## Trägt bereits erreichte Wahrzeichen ein, ohne sie zu melden (Spielstand von vor M4,
## Checkpoints), mit [constant UNKNOWN_TIME] statt einer erfundenen Zeit. Gibt die Anzahl
## der nachgetragenen zurück.
static func mark_reached_silently(defs: Defs, state: GameState) -> int:
	return _collect(defs, state, UNKNOWN_TIME).size()


## true, wenn für den Erfolg ein echter Zeitpunkt bekannt ist.
static func is_time_known(time_s: float) -> bool:
	return time_s >= 0.0


static func _collect(defs: Defs, state: GameState, time_s: float) -> Array[Defs.LandmarkDef]:
	var out: Array[Defs.LandmarkDef] = []
	for lm: Defs.LandmarkDef in defs.landmarks:
		if lm.trees > state.felled:
			break
		if not state.landmark_times.has(lm.id):
			state.landmark_times[lm.id] = time_s
			out.append(lm)
	return out


## Freigeschaltete Erfolge in der Reihenfolge der Wahrzeichen.
static func unlocked(defs: Defs, state: GameState) -> Array[Defs.LandmarkDef]:
	var out: Array[Defs.LandmarkDef] = []
	for lm: Defs.LandmarkDef in defs.landmarks:
		if state.landmark_times.has(lm.id):
			out.append(lm)
	return out


## Anzahl freigeschalteter Erfolge.
static func unlocked_count(defs: Defs, state: GameState) -> int:
	return unlocked(defs, state).size()
