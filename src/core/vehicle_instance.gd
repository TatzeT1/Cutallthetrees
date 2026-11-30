class_name VehicleInstance
extends RefCounted
## Ein Fahrzeug in der Welt (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md` R3, Entscheidung 7):
## Der Konzern besitzt Modelle ([member GameState.fleet_owned]); jeder Spieler hat von jedem
## besessenen Modell seine eigene Instanz ([member owner]). Ort in Weltmetern, Kurs in rad.
## Im Spielstand als Liste `[id, Modell, x, z, Kurs, besetzt von, Besitzer]`.

const FIELDS: int = 7

## Stabile Instanz-ID („v1“, „v2“ …, vergeben über [member GameState.next_vehicle]).
var id: String = ""
## Fahrzeugmodell ([member DefsVehicles.VehicleDef.id]).
var model: String = ""
var x: float = 0.0
var z: float = 0.0
var yaw: float = 0.0
## Spieler-ID des Fahrers ("" = abgestellt).
var occupant: String = ""
## Spieler-ID, für den die Instanz bereitsteht.
var owner: String = ""


func pose() -> PackedFloat64Array:
	return PackedFloat64Array([x, z, yaw])


func set_pose(px: float, pz: float, pyaw: float) -> void:
	x = clampf(px, -GameState.MAX_COORD, GameState.MAX_COORD) if is_finite(px) else 0.0
	z = clampf(pz, -GameState.MAX_COORD, GameState.MAX_COORD) if is_finite(pz) else 0.0
	yaw = wrapf(pyaw, -PI, PI) if is_finite(pyaw) else 0.0


func to_array() -> Array:
	return [id, model, x, z, yaw, occupant, owner]


## Liest einen Eintrag aus [method to_array] oder null, wenn er kaputt ist.
static func from_array(e: Variant) -> VehicleInstance:
	if typeof(e) != TYPE_ARRAY:
		return null
	var a: Array = e
	if a.size() < FIELDS:
		return null
	for i: int in [0, 1, 5, 6]:
		if typeof(a[i]) != TYPE_STRING:
			return null
	var nums: PackedFloat64Array = HandFelled.numbers(a.slice(2, 5), 3)
	if nums.is_empty():
		return null
	var v: VehicleInstance = VehicleInstance.new()
	v.id = a[0]
	v.model = a[1]
	v.set_pose(nums[0], nums[1], nums[2])
	v.occupant = a[5]
	v.owner = a[6]
	if v.id == "" or v.model == "":
		return null
	return v
