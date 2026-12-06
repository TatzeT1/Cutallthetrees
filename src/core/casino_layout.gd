class_name CasinoLayout
extends RefCounted
## Lage von Kasino-Raum, Tischen und Tür in Basis-Koordinaten (Meter): aus den festen Teilen
## `roulette_table` und `blackjack_table` des Raums `casino` und der Tür `door_b_casino` in
## `balance.json`. Beantwortet auch die Nähe-Frage des Kerns für Hinweise. Reine Logik.

const ROULETTE: String = "roulette_table"
const BLACKJACK: String = "blackjack_table"
const DOOR: String = "casino_door"
const TABLES: PackedStringArray = [ROULETTE, BLACKJACK]
const DOOR_ID: String = "door_b_casino"


## Fläche des Tischs [param id] (x, z in Metern); leer, wenn es ihn nicht gibt.
static func table_rect(def: DefsBase.BaseDef, id: String) -> Rect2:
	var r: Rect2i = BaseFixed.fixed_rect(def, id)
	if not r.has_area():
		return Rect2()
	return FactoryWorks.rect_world(r.position.x, r.position.y, r.size)


## Weltrechteck des Kasino-Raums; leer ohne Raum.
static func room_rect(def: DefsBase.BaseDef) -> Rect2:
	var room: DefsBase.RoomDef = def.room(def.casino.room)
	if room == null:
		return Rect2()
	return FactoryWorks.rect_world(room.rect.position.x, room.rect.position.y, room.rect.size)


## Weltrechteck der Türfelder zum Kasino (bündig an der Wand); leer ohne Tür.
static func door_rect(def: DefsBase.BaseDef) -> Rect2:
	for o: DefsBase.DoorDef in def.doors:
		if o.id != DOOR_ID or o.cells.is_empty():
			continue
		var out: Rect2 = Rect2()
		var first: bool = true
		for c: Vector2i in o.cells:
			var cell: Rect2 = FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1))
			out = cell if first else out.merge(cell)
			first = false
		return out
	return Rect2()


## Abstand (m) von [param at] zum Rechteck [param r] (0 innerhalb).
static func distance(r: Rect2, at: Vector2) -> float:
	if not r.has_area():
		return INF
	return (
		Vector2(
			maxf(maxf(r.position.x - at.x, 0.0), at.x - r.end.x),
			maxf(maxf(r.position.y - at.y, 0.0), at.y - r.end.y)
		)
		. length()
	)


## Steht [param at] nah genug am Tisch [param id] ([member DefsBase.BaseDef.station_reach_m])?
static func near_table(def: DefsBase.BaseDef, id: String, at: Vector2) -> bool:
	return distance(table_rect(def, id), at) <= def.station_reach_m


## Steht [param at] nah genug an der Kasino-Tür?
static func near_door(def: DefsBase.BaseDef, at: Vector2) -> bool:
	return distance(door_rect(def), at) <= def.station_reach_m + 1.0
