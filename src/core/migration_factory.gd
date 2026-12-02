class_name MigrationFactory
extends RefCounted
## Werk F2 → Fabrik F3 beim Laden (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 9.7). Aufgerufen aus
## [method GameState.sanitize], wenn die Spieldaten die Fabrik F3 aktivieren
## ([method Factory.f3]). Reine Logik ohne Nodes.
##
## 1. Der Block `maps.<karte>.factory` wird zum [FactoryWorks] (verworfene Teile erstattet).
## 2. Hat der Spielstand noch ein altes Werk (Bauteile, Ausgaben oder Bestandsschutz-Marke), wird
##    es **zurückgebaut**: Erstattung bis zu den Ausgaben (`spent`, Geschenke zählen nicht) plus
##    10 % Bau-Gutschrift, dazu eine gratis Annahme mit gratis Lager an der alten Annahme-Stelle
##    (Feld = 44 + x, 18 − y für die kleinste Zelle der 2 × 2 großen Annahme, Werksgelände-Ursprung
##    Welt (88, 40), Front +y nach −z). Gekaufte Veredelungen bleiben (`refinement_level`).
##    Die Partie meldet es einmal im Ticker ([member FactoryLayout.f3_migrated]).
## Ohne altes Werk passiert nichts (neue Spiele bekommen die erste Annahme gratis beim Bauen).

## Bau-Gutschrift als Anteil der Erstattung.
const CREDIT_SHARE: float = 0.1
## Standard-Stelle der Annahme ohne altes Werk (kleinste Zelle, Drehung): am Werksgelände.
const DEFAULT_CELL: Vector2i = Vector2i(44, 18)
const DEFAULT_ROT: int = 2
## Alte Annahme-Teile.
const OLD_INTAKE: String = "intake"


static func sanitize(defs: Defs, state: GameState) -> void:
	if not Factory.f3(defs):
		return
	if state.progress.fab_grant:
		FactoryUnlocks.grant_legacy(defs, state)
		state.progress.fab_grant = false
	if state.works == null:
		var raw: Variant = state.maps_raw.get(FactoryWorks.MAP_KEY, {})
		if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).has("factory"):
			var w: FactoryWorks = FactoryWorks.from_block(
				defs.factory3, (raw as Dictionary)["factory"]
			)
			state.capital += w.dropped_refund
			w.dropped_refund = 0.0
			state.works = w
			state.maps_raw.erase(FactoryWorks.MAP_KEY)
	if legacy(state.factory) and (state.works == null or state.works.is_empty()):
		migrate(defs, state)


## true, wenn das alte Werk etwas enthält (Bauteile, Ausgaben, Bestandsschutz-Marke).
static func legacy(fl: FactoryLayout) -> bool:
	return not fl.entities.is_empty() or fl.spent > 0.0 or fl.grant


## Baut das alte Werk zurück und legt Annahme und Lager an; gibt die gebuchte Erstattung zurück
## (inklusive Gutschrift).
static func migrate(defs: Defs, state: GameState) -> float:
	var fl: FactoryLayout = state.factory
	var cell: Vector2i = DEFAULT_CELL
	var rot: int = DEFAULT_ROT
	for e: FactoryLayout.Entity in fl.sorted_entities():
		if e.type == OLD_INTAKE:
			cell = Vector2i(44 + e.x, 18 - e.y)
			rot = posmod(2 - e.rot, 4)
			break
	var refund: float = maxf(fl.spent, 0.0)
	var back: float = refund * (1.0 + CREDIT_SHARE)
	state.capital += back
	state.works = null
	var w: FactoryWorks = FactoryWorks.ensure(defs, state)
	var ids: PackedInt32Array = PackedInt32Array()
	var intake: FactoryMap.Part = FactoryMap.Part.make("intake", cell.x, cell.y, 0, rot)
	ids.append(w.map.add(intake))
	var step: Vector2i = FactoryMap.rotate(Vector2i(0, 2), rot)
	var store: FactoryMap.Part = FactoryMap.Part.make(
		"storage_s", cell.x + step.x, cell.y + step.y, 0, rot
	)
	ids.append(w.map.add(store))
	var kept: PackedInt32Array = PackedInt32Array()
	for id: int in ids:
		if id > 0:
			kept.append(id)
	w.free = {}
	for id: int in kept:
		var t: String = w.map.part(id).type
		w.free[t] = w.free.get(t, 0) + 1
	w.changed(kept)
	fl.clear()
	fl.spent = 0.0
	fl.free = {}
	fl.grant = false
	fl.f3_migrated = true
	return back
