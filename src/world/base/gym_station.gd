class_name GymStation
extends Node3D
## Gym-Ecke der Basis (Paket B9, `docs/PLAN_BASIS.md` 3.4/5.3): die sechs Geräte der Betriebssport-
## Halle ([GymHall], Kit `assets/models/gym/`) stehen an ihren Stellplätzen im Rechteck „gym“ des
## Start-Raums; dazu Deko der Stufe (Matte, Regal, Gewichte, Spiegel bzw. Kurzhanteln, Poster).
## Die Minigames laufen unverändert über [GymControl]; nur der Ort wechselte (aus der Siedlung in
## die Basis). Die Halle selbst (Wände, Dach) bleibt in der Welt, hier gibt es nur die Geräte.

## Deko je Optik: [Modell, x, z, Drehung in Grad] in Hallen-Koordinaten (Mitte der Gym-Fläche).
const DECO: Dictionary[String, Array] = {
	"s1":
	[
		["base_gym_s1_mat", 0.0, 0.6, 0.0],
		["base_gym_s1_shelf", 5.4, -2.6, -90.0],
		["base_gym_s1_weights", 5.2, -1.2, -90.0],
		["base_gym_s1_mirror", 2.4, 3.3, 0.0],
	],
	"s4":
	[
		["base_gym_s4_mat", 0.0, 0.6, 0.0],
		["base_gym_s4_shelf", 5.4, -2.6, -90.0],
		["base_gym_s4_dumbbells", 5.2, -1.2, -90.0],
		["base_gym_s4_posters", 2.4, 3.9, 0.0],
	],
}
## Deko, die nicht im Weg steht (Matte, Spiegel, Poster): kein Hindernis.
const WALKABLE: PackedStringArray = [
	"base_gym_s1_mat", "base_gym_s4_mat", "base_gym_s1_mirror", "base_gym_s4_posters"
]
## Freier Rand (m) um Gerätequader als Hindernis.
const DEVICE_MARGIN: float = 0.05

var hall: GymHall = null
var control: GymControl = null
## Fläche der Gym-Ecke in Basis-Koordinaten.
var area: Rect2 = Rect2()


## Baut die Ecke auf [param p_area] (Basis-Koordinaten). [param walls] bekommt die Hindernisse;
## [param stage] ist der Elternknoten der Übungskamera, [param rig] die Spielfigur und
## [param report] meldet ihre Lage an den Kern.
func build(
	p_area: Rect2,
	look: String,
	walls: PackedFloat32Array,
	stage: Node3D,
	rig: PlayerRig,
	report: Callable
) -> void:
	name = "GymStation"
	area = p_area
	position = Vector3(p_area.get_center().x, 0.0, p_area.get_center().y)
	hall = GymHall.new()
	add_child(hall)
	hall.build(GymLayout.shared(), null)
	for key: String in hall.devices:
		var d: GymLayout.Device = hall.layout.by_model[key]
		var n: Node3D = hall.devices[key]
		_add_device_collider(walls, n, d.box)
	for e: Array in DECO.get(look, DECO["s1"]) as Array:
		_add_deco(e, walls)
	control = GymControl.new()
	add_child(control)
	control.setup(stage, rig, hall, report)


func _add_device_collider(walls: PackedFloat32Array, n: Node3D, box: AABB) -> void:
	var c: Vector3 = box.get_center().rotated(Vector3.UP, n.rotation.y)
	var at: Vector3 = position + n.position + c
	var half: Vector3 = box.size * 0.5
	WallBoxes.add(walls, at.x, at.z, half.x + DEVICE_MARGIN, half.z + DEVICE_MARGIN, n.rotation.y)


func _add_deco(e: Array, walls: PackedFloat32Array) -> void:
	var model: String = e[0]
	var n: Node3D = BaseModels.instance(model)
	if n == null:
		return
	n.position = Vector3(e[1] as float, 0.0, e[2] as float)
	n.rotation.y = deg_to_rad(e[3] as float)
	add_child(n)
	if WALKABLE.has(model):
		return
	var box: AABB = BaseModels.bounds(n)
	var c: Vector3 = n.position + box.get_center().rotated(Vector3.UP, n.rotation.y)
	var at: Vector3 = position + c
	WallBoxes.add(walls, at.x, at.z, box.size.x * 0.5, box.size.z * 0.5, n.rotation.y)
