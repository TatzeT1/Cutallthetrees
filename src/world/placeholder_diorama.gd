class_name PlaceholderDiorama
extends Node3D
## M0-Platzhalter: prozeduraler Boden und ein kleines Raster aus Low-Poly-Bäumen.
## Wird in M2/M3 durch den echten ForestRenderer ersetzt.

const GRID: int = 24
const SPACING: float = 1.6
const SEED: int = 1337

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = SEED
	_build_ground()
	_build_trees()


func _build_ground() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(GRID * SPACING + 8.0, GRID * SPACING + 8.0)
	ground.mesh = plane
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.55, 0.24)
	mat.roughness = 1.0
	ground.material_override = mat
	ground.name = "Ground"
	add_child(ground)


func _build_trees() -> void:
	var trunk_mesh: CylinderMesh = CylinderMesh.new()
	trunk_mesh.top_radius = 0.08
	trunk_mesh.bottom_radius = 0.12
	trunk_mesh.height = 0.7
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1
	var trunk_mat: StandardMaterial3D = StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.45, 0.29, 0.16)
	trunk_mesh.material = trunk_mat

	var crown_mesh: SphereMesh = SphereMesh.new()
	crown_mesh.radius = 0.55
	crown_mesh.height = 0.9
	crown_mesh.radial_segments = 8
	crown_mesh.rings = 4
	var crown_mat: StandardMaterial3D = StandardMaterial3D.new()
	crown_mat.albedo_color = Color(0.16, 0.5, 0.2)
	crown_mesh.material = crown_mat

	var trunks: MultiMesh = _make_multimesh(trunk_mesh)
	var crowns: MultiMesh = _make_multimesh(crown_mesh)
	var half: float = (GRID - 1) * SPACING * 0.5
	var i: int = 0
	for gx: int in GRID:
		for gz: int in GRID:
			var jitter: Vector3 = Vector3(
				_rng.randf_range(-0.4, 0.4), 0.0, _rng.randf_range(-0.4, 0.4)
			)
			var pos: Vector3 = Vector3(gx * SPACING - half, 0.0, gz * SPACING - half) + jitter
			var s: float = _rng.randf_range(0.8, 1.3)
			var xform_basis: Basis = Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
			trunks.set_instance_transform(
				i, Transform3D(xform_basis, pos + Vector3(0.0, 0.35 * s, 0.0))
			)
			crowns.set_instance_transform(
				i, Transform3D(xform_basis, pos + Vector3(0.0, 1.05 * s, 0.0))
			)
			i += 1
	_add_multimesh("Trunks", trunks)
	_add_multimesh("Crowns", crowns)


func _make_multimesh(mesh: Mesh) -> MultiMesh:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = GRID * GRID
	return mm


func _add_multimesh(node_name: String, mm: MultiMesh) -> void:
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.name = node_name
	add_child(inst)
