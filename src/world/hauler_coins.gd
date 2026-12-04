class_name HaulerCoins
extends RefCounted
## Münzen beim Abladen der Träger am Holzankauf ([HaulerView]): steigen auf und verschwinden.
## Nur Darstellung.

## Steigzeit (s).
const COIN_S: float = 1.3

var _coins: Array[Dictionary] = []
var _mesh: CylinderMesh = null
var _mat: StandardMaterial3D = null


func is_empty() -> bool:
	return _coins.is_empty()


## Neue Münze Nr. [param k] über [param at] (lokal zu [param parent]).
func spawn(parent: Node3D, at: Vector3, k: int) -> void:
	if _mesh == null:
		_mesh = CylinderMesh.new()
		_mesh.top_radius = 0.17
		_mesh.bottom_radius = 0.17
		_mesh.height = 0.05
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(1.0, 0.82, 0.2)
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.7, 0.1)
		_mat.emission_energy_multiplier = 0.6
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = _mesh
	node.material_override = _mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var base: Vector3 = at + Vector3(0.0, 0.25, 0.0)
	_coins.append(
		{"node": node, "t": -0.18 * float(k), "base": base + Vector3(0.12 * k - 0.2, 0.0, 0.0)}
	)


func update(dt: float) -> void:
	for i: int in range(_coins.size() - 1, -1, -1):
		var c: Dictionary = _coins[i]
		var node: MeshInstance3D = c["node"] as MeshInstance3D
		var t: float = (c["t"] as float) + dt
		c["t"] = t
		if t < 0.0:
			node.visible = false
			continue
		node.visible = true
		var u: float = t / COIN_S
		var base: Vector3 = c["base"] as Vector3
		node.position = base + Vector3(0.0, u * 0.9, 0.0)
		node.rotation.x = u * 9.0
		if u >= 1.0:
			node.queue_free()
			_coins.remove_at(i)
