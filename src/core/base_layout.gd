class_name BaseLayout
extends RefCounted
## Lage der festen Stationen in der Basis (Paket B9, `docs/PLAN_BASIS.md` 5.1 B9): Kartentisch,
## Werkzeugstand, Gym und Teleporter sind feste Teile des Start-Raums (`base.rooms[].fixed` in
## `balance.json`, Felder im 2-m-Raster). Diese Klasse rechnet sie in Basis-Koordinaten (Meter,
## Rahmen des Werks, siehe [method origin_m]) um und beantwortet die Nähe-Frage des Kerns: Käufe am
## Werkzeugstand ([ShopAccess]) und Hinweise brauchen keine Szene. Reine Logik ohne Nodes.

const MAP_TABLE: String = "map_table"
const TOOL_STAND: String = "tool_stand"
const GYM: String = "gym"
const TELEPORTER: String = "teleporter"
const STATIONS: PackedStringArray = [MAP_TABLE, TOOL_STAND, GYM, TELEPORTER]


## Ursprung der Basis-Koordinaten: der des Werks (Meter, Feld (cx, cz) liegt bei x = 2 · cx,
## z = −2 · cz, siehe [method FactoryWorks.rect_world]); keine Verschiebung.
static func origin_m(_def: DefsBase.BaseDef) -> Vector2:
	return Vector2.ZERO


## Karten-Meter des Werks (x, z der Karte) in Basis-Koordinaten.
static func from_map(map_m: Vector2) -> Vector2:
	return FactoryWorks.to_world(map_m)


## Mitte des Start-Raums in Basis-Koordinaten (Blickziel der Stationen).
static func room_center(def: DefsBase.BaseDef) -> Vector2:
	var r: DefsBase.RoomDef = def.room(def.start_room)
	if r == null:
		return Vector2.ZERO
	return FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size).get_center()


## Größe des Start-Raums in Metern (Breite x, Tiefe z); (0, 0) ohne Raum.
static func room_size_m(def: DefsBase.BaseDef) -> Vector2:
	var r: DefsBase.RoomDef = def.room(def.start_room)
	return Vector2(r.rect.size) * DefsFactory3.CELL_M if r != null else Vector2.ZERO


## Raum, in dem das feste Teil [param id] steht (null ohne Teil).
static func room_of(def: DefsBase.BaseDef, id: String) -> DefsBase.RoomDef:
	for r: DefsBase.RoomDef in def.rooms:
		for f: DefsBase.FixedDef in r.fixed:
			if f.id == id:
				return r
	return null


## Mitte des Raums, in dem die Station [param id] steht (Blickziel für ihre Drehung); ohne
## Station die Mitte des Start-Raums.
static func station_room_center(def: DefsBase.BaseDef, id: String) -> Vector2:
	var r: DefsBase.RoomDef = room_of(def, id)
	if r == null:
		return room_center(def)
	return FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size).get_center()


## Mitte des Hand-Raums (Werkstatt) in Basis-Koordinaten.
static func hand_room_center(def: DefsBase.BaseDef) -> Vector2:
	var r: DefsBase.RoomDef = def.hand_room_def()
	if r == null:
		return Vector2.ZERO
	return FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size).get_center()


## Fläche der Station [param id] in Basis-Koordinaten (x, z in Metern); leer, wenn es sie nicht
## gibt. Die Station steht in irgendeinem Raum der Basis.
static func rect_m(def: DefsBase.BaseDef, id: String) -> Rect2:
	for r: DefsBase.RoomDef in def.rooms:
		for f: DefsBase.FixedDef in r.fixed:
			if f.id == id:
				return FactoryWorks.rect_world(f.rect.position.x, f.rect.position.y, f.rect.size)
	return Rect2()


## true, wenn die Station [param id] in einem Raum der Basis steht.
static func has(def: DefsBase.BaseDef, id: String) -> bool:
	return rect_m(def, id).has_area()


## Mitte der Station [param id] in Basis-Koordinaten; (INF, INF) ohne Station.
static func center(def: DefsBase.BaseDef, id: String) -> Vector2:
	var r: Rect2 = rect_m(def, id)
	return r.get_center() if r.has_area() else Vector2.INF


## Abstand (m) von [param at] zur Fläche der Station (0 innerhalb); INF ohne Station.
static func distance(def: DefsBase.BaseDef, id: String, at: Vector2) -> float:
	var r: Rect2 = rect_m(def, id)
	if not r.has_area():
		return INF
	var d: Vector2 = Vector2(
		maxf(maxf(r.position.x - at.x, 0.0), at.x - r.end.x),
		maxf(maxf(r.position.y - at.y, 0.0), at.y - r.end.y)
	)
	return d.length()


## Steht [param at] nah genug an der Station [param id] ([member DefsBase.BaseDef.station_reach_m])?
static func near(def: DefsBase.BaseDef, id: String, at: Vector2) -> bool:
	return distance(def, id, at) <= def.station_reach_m


## Die nächste Station in Reichweite von [param at] ("" = keine).
static func station_at(def: DefsBase.BaseDef, at: Vector2) -> String:
	var best: String = ""
	var best_d: float = def.station_reach_m
	for id: String in STATIONS:
		var d: float = distance(def, id, at)
		if d <= best_d:
			best = id
			best_d = d
	return best
