class_name BaseFixed
extends RefCounted
## Feste Raumteile des Werks (Paket B8, `docs/PLAN_BASIS.md` 4.3/4.4): Der Schacht (Teil
## `chute`, Quelle der Röhre [Tube]) steht von Anfang an im Startraum auf seinem festen Rechteck
## ([DefsBase.FixedDef] mit der ID "chute"); die Röhre ist damit immer „an“. Das Teil lässt sich
## nicht abreißen ([member FactoryMap.fixed_ids]). Reine Logik.

const CHUTE: String = "chute"
const FIXED: String = "fixed"


## Festes Rechteck mit der ID [param id] in einem Raum der Basis (leer, wenn es keins gibt).
static func fixed_rect(def: DefsBase.BaseDef, id: String) -> Rect2i:
	for r: DefsBase.RoomDef in def.rooms:
		for f: DefsBase.FixedDef in r.fixed:
			if f.id == id:
				return f.rect
	return Rect2i()


## Linke obere Ecke (Felder) des Schacht-Teils: erste Zeile des festen Rechtecks (das Modell
## ragt 4 m tief in die Fläche).
static func chute_cell(defs: Defs) -> Vector2i:
	var r: Rect2i = fixed_rect(defs.base, CHUTE)
	var pd: DefsFactory3.PartDef = defs.factory3.part(CHUTE)
	if not r.has_area() or pd == null:
		return Vector2i(-1, -1)
	return r.position


## Schacht anlegen (falls noch keiner fest steht) und alle festen Teile in der Karte merken.
## Ohne Röhren-Daten, Raumzwang oder Schacht-Teil passiert nichts.
static func ensure(defs: Defs, state: GameState) -> void:
	if not (defs.base.enforce_rooms and defs.tube.enabled and FactoryPricing.f3(defs)):
		return
	var at: Vector2i = chute_cell(defs)
	if at.x < 0:
		return
	var w: FactoryWorks = FactoryWorks.ensure(defs, state)
	var found: FactoryMap.Part = w.map.part_at(at.x, at.y, 0)
	if found == null or found.type != CHUTE:
		var id: int = w.map.add(FactoryMap.Part.make(CHUTE, at.x, at.y))
		if id < 0:
			return
		found = w.map.part(id)
		# Netz und Simulation kennen den Schacht ab der ersten Sekunde (Speichern/Laden stimmt).
		w.changed(PackedInt32Array([id]))
	w.map.fixed_ids[found.id] = true
