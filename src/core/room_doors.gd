class_name RoomDoors
extends RefCounted
## Raumtüren der Basis ([DefsBase.DoorDef]): Lage in der Wand und die Frage, welcher Raum hinter
## einer geschlossenen Tür liegt. Gilt für alle Räume aus `balance.json`; E an der geschlossenen
## Tür schaltet den Raum dahinter frei (Befehl `room_unlock`). Reine Logik.


## Tür [param id] oder null.
static func find(def: DefsBase.BaseDef, id: String) -> DefsBase.DoorDef:
	for o: DefsBase.DoorDef in def.doors:
		if o.id == id:
			return o
	return null


## Weltrechteck der Türfelder (x, z in m, bündig an der Wand); leer ohne Felder.
static func rect(door: DefsBase.DoorDef) -> Rect2:
	var out: Rect2 = Rect2()
	var first: bool = true
	for c: Vector2i in door.cells:
		var cell: Rect2 = FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1))
		out = cell if first else out.merge(cell)
		first = false
	return out


## Der geschlossene Raum hinter der Tür, wenn genau eine Seite offen ist; sonst null.
static func closed_room(
	def: DefsBase.BaseDef, state: GameState, door: DefsBase.DoorDef
) -> DefsBase.RoomDef:
	var a: bool = state.base.rooms.has(door.room_a)
	var b: bool = state.base.rooms.has(door.room_b)
	if a == b:
		return null
	return def.room(door.room_b if a else door.room_a)


## Abstand (m) von [param at] zu den Türfeldern (0 innerhalb); INF ohne Felder.
static func distance(door: DefsBase.DoorDef, at: Vector2) -> float:
	var r: Rect2 = rect(door)
	if not r.has_area():
		return INF
	return (
		Vector2(
			maxf(maxf(r.position.x - at.x, 0.0), at.x - r.end.x),
			maxf(maxf(r.position.y - at.y, 0.0), at.y - r.end.y)
		)
		. length()
	)


## Steht [param at] nah genug an der Tür ([member DefsBase.BaseDef.station_reach_m] plus Wand)?
static func near(def: DefsBase.BaseDef, door: DefsBase.DoorDef, at: Vector2) -> bool:
	return distance(door, at) <= def.station_reach_m + 1.0
