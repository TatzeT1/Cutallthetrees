class_name BaseProp
extends Node3D
## Feste Station der Basis aus einem Modell (Paket B9): Kartentisch und Werkzeugstand. Stellt das
## Modell an einen Ort, trägt seinen Grundriss als Hindernis ein und beantwortet die Blickprüfung
## ([method ray_hit]). Fehlt das Modell, steht ein Quader als Platzhalter (Graubox) da.

## Stations-ID ([BaseLayout]).
var id: String = ""
var model: Node3D = null
## Hüllquader im Koordinatensystem der Station.
var box: AABB = AABB()


## Baut die Station [param p_id] aus [param model_name] an [param at] (x, z in Basis-Koordinaten)
## mit Drehung [param yaw]; [param fallback] ist die Größe des Platzhalters. Der Grundriss geht
## in [param walls].
func build(
	p_id: String,
	model_name: String,
	at: Vector2,
	yaw: float,
	fallback: Vector3,
	walls: PackedFloat32Array
) -> void:
	id = p_id
	name = "Station_" + p_id
	position = Vector3(at.x, 0.0, at.y)
	rotation.y = yaw
	model = BaseModels.instance(model_name)
	if model != null:
		add_child(model)
		box = BaseModels.bounds(model)
	else:
		box = AABB(Vector3(-fallback.x * 0.5, 0.0, -fallback.z * 0.5), fallback)
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = fallback
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = Color(0.5, 0.42, 0.3)
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.name = "Placeholder"
		mi.mesh = mesh
		mi.material_override = m
		mi.position = Vector3(0.0, fallback.y * 0.5, 0.0)
		add_child(mi)
	BaseModels.add_collider(walls, self, box)


## Abstand (m) auf dem Blickstrahl, an dem er die Station trifft; −1 ohne Treffer ([method
## BaseModels.ray_box]).
func ray_hit(from: Vector3, dir: Vector3, max_t: float) -> float:
	return BaseModels.ray_box(self, box, from, dir, max_t)
