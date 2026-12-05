class_name RoomBuildArea
extends BuildArea
## Bauland der Basis (Paket B4): freigeschaltete Räume ([BaseRooms]), flacher Boden, Decke und
## Türen. Außerhalb der freigeschalteten Räume und in der Wand gibt es kein Bauland.

var _def: DefsBase.BaseDef
var _rooms: PackedStringArray


func _init(def: DefsBase.BaseDef, rooms: PackedStringArray) -> void:
	_def = def
	_rooms = rooms


func is_clear(cx: int, cz: int) -> bool:
	return BaseRooms.buildable(_def, _rooms, cx, cz)


func ceiling_cm(cx: int, cz: int) -> int:
	return BaseRooms.ceiling_cm(_def, cx, cz)


func door_axis(cx: int, cz: int) -> Vector2i:
	return BaseRooms.door_axis(_def, _rooms, cx, cz)
