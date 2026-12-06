class_name RoomDoorPicker
extends RefCounted
## Blickprüfung der Raumtüren: liefert für jede geschlossene Tür (genau eine Seite offen), auf
## die der Strahl trifft, ein Ziel für [Interaction]. Gilt für alle Türen aus [DefsBase].

## Querschnitt der Tür für die Blickprüfung (m): Höhe und Rand.
const DOOR_H: float = 3.0
const DOOR_PAD: float = 0.4


static func targets(
	def: DefsBase.BaseDef, state: GameState, from: Vector3, dir: Vector3, reach: float
) -> Array[Interaction.Target]:
	var out: Array[Interaction.Target] = []
	for o: DefsBase.DoorDef in def.doors:
		var room: DefsBase.RoomDef = RoomDoors.closed_room(def, state, o)
		var r: Rect2 = RoomDoors.rect(o)
		if room == null or not r.has_area():
			continue
		var box: AABB = AABB(
			Vector3(r.position.x - DOOR_PAD, 0.0, r.position.y - DOOR_PAD),
			Vector3(r.size.x + 2.0 * DOOR_PAD, DOOR_H, r.size.y + 2.0 * DOOR_PAD)
		)
		var hit: Variant = box.intersects_ray(from, dir)
		if hit == null:
			continue
		var t: float = (hit as Vector3).distance_to(from)
		if t > reach:
			continue
		var c: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, t)
		c.id = o.id
		c.name_key = room.name_key
		out.append(c)
	return out
