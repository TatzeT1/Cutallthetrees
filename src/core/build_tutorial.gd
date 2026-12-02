class_name BuildTutorial
extends RefCounted
## Tutorial des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.8): drei kurze Schritte
## nach dem Kauf „Bauholz“ mit einem Marker in der Welt. Der Schritt ergibt sich aus dem, was
## im Werk steht (kein eigener Spielstand-Eintrag, kein Zähler): fehlt die Holzannahme, ist es
## Schritt 1; steht sie, aber noch kein Sägewerk mit Band und Heizwerk, Schritt 2; fehlt das
## Lager, Schritt 3; mit Lager ist das Tutorial fertig. Dazu der Hinweis „Optimierungspotenzial“
## beim ersten Stau. Reine Logik ohne Nodes.

const STEP_NONE: int = 0
const STEP_INTAKE: int = 1
const STEP_SAWMILL: int = 2
const STEP_STORAGE: int = 3
const STEP_DONE: int = 4
## Feld des Markers in Schritt 1: am Westrand des Betriebsgeländes (Welt 101/79, Karte M5.13).
const START_CELL: Vector2i = Vector2i(50, -40)
## Abstand (Felder) von Annahme zu Sägewerk zu Lager (die Ports der Spalte stoßen aneinander).
const COLUMN_STEP: int = 2


## Schritt für den Spielstand (STEP_NONE vor dem Kauf „Bauholz“, STEP_DONE am Ende).
static func step(s: GameSession, w: FactoryWorks) -> int:
	if not FactoryUnlocks.of(s.defs, s.state).has("lumber"):
		return STEP_NONE
	var m: FactoryMap = w.map
	if m.count_type("storage_s") + m.count_type("storage_l") > 0:
		return STEP_DONE
	if m.count_type("intake") == 0:
		return STEP_INTAKE
	var sawn: bool = m.count_type("sawmill") > 0 and m.count_type("belt") > 0
	if not (sawn and m.count_type("power_wood") > 0):
		return STEP_SAWMILL
	return STEP_STORAGE


## Marker (Feld, Ebene 0, vorgeschlagener Typ) für den Schritt; Typ "" = kein Marker.
static func marker(s: GameSession, w: FactoryWorks) -> Dictionary:
	var out: Dictionary = {"cell": START_CELL, "type": ""}
	var st: int = step(s, w)
	if st == STEP_INTAKE:
		out["type"] = "intake"
		return out
	var intake: FactoryMap.Part = _first(w.map, "intake")
	if intake == null:
		return out
	var base: Vector2i = Vector2i(intake.cx, intake.cz)
	match st:
		STEP_SAWMILL:
			out["type"] = "sawmill" if w.map.count_type("sawmill") == 0 else "power_wood"
			out["cell"] = (
				base + Vector2i(0, COLUMN_STEP)
				if out["type"] == "sawmill"
				else base + Vector2i(6, COLUMN_STEP)
			)
		STEP_STORAGE:
			out["type"] = "storage_s"
			out["cell"] = base + Vector2i(0, 2 * COLUMN_STEP)
	return out


static func _first(m: FactoryMap, type: String) -> FactoryMap.Part:
	for id: int in m.ids():
		var p: FactoryMap.Part = m.part(id)
		if p.type == type:
			return p
	return null


## true, wenn eine Maschine mit vollem Ausgang steht (erster Stau: „Optimierungspotenzial“).
static func has_jam(w: FactoryWorks) -> bool:
	for id: int in w.map.ids():
		if w.sim.status_of(id) == "out_full":
			return true
	return false


## Key des Hinweistexts zum Schritt.
static func text_key(st: int) -> String:
	return "BUILD_TUT_%d" % st
