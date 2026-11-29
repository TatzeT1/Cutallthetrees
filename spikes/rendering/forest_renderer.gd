class_name SpikeForestRenderer
extends Node3D
## Rendert den Wald: pro Chunk zwei MultiMeshInstance3D (Nah-Mesh und Fern-LOD,
## umgeschaltet über visibility_range), custom_aabb pro Chunk. instance_count
## bleibt fest; Rodung setzt nur visible_instance_count.

const FLOATS_PER_INSTANCE: int = 16  # 12 Transform + 4 Farbe
const DEFAULT_LOD_DISTANCE: float = 110.0

var layout: SpikeForestLayout
var clearing: SpikeClearingState
var lod_enabled: bool = true
var shadows_enabled: bool = true
var lod_distance: float = DEFAULT_LOD_DISTANCE
var near_triangles: int = 0
var far_triangles: int = 0
var _near: Array[MultiMeshInstance3D] = []
var _far: Array[MultiMeshInstance3D] = []
var _visible: PackedInt32Array = PackedInt32Array()
var _total_visible: int = 0
var _ground: MeshInstance3D
var _marker: MeshInstance3D


func setup(p_layout: SpikeForestLayout, p_clearing: SpikeClearingState) -> void:
	layout = p_layout
	clearing = p_clearing
	var near_mesh: ArrayMesh = SpikeTreeMeshes.near_mesh()
	var far_mesh: ArrayMesh = SpikeTreeMeshes.far_mesh()
	near_triangles = SpikeTreeMeshes.triangle_count(near_mesh)
	far_triangles = SpikeTreeMeshes.triangle_count(far_mesh)
	_build_ground()
	_visible.resize(layout.chunk_count())
	_visible.fill(-1)
	for c: int in layout.chunk_count():
		var n: int = layout.chunk_trees[c].size()
		var aabb: AABB = layout.chunk_aabb(
			c, SpikeTreeMeshes.TREE_RADIUS, SpikeTreeMeshes.TREE_HEIGHT
		)
		_near.append(_make_instance("ChunkNear%d" % c, near_mesh, n, c, aabb, true))
		_far.append(_make_instance("ChunkFar%d" % c, far_mesh, n, c, aabb, false))
		rebuild_chunk(c)
	_marker = MeshInstance3D.new()
	_marker.name = "PickMarker"
	_marker.mesh = SpikeTreeMeshes.stump_mesh()
	_marker.visible = false
	add_child(_marker)
	_apply_lod()
	update_visible_counts()


## Schreibt den Instanz-Puffer eines Chunks in Slot-Reihenfolge neu.
func rebuild_chunk(c: int) -> void:
	var order: PackedInt32Array = clearing.chunk_order(c)
	var center: Vector3 = layout.chunk_center(c)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(order.size() * FLOATS_PER_INSTANCE)
	var o: int = 0
	for id: int in order:
		var s: float = layout.scales[id]
		var b: Basis = Basis(Vector3.UP, layout.yaws[id]).scaled(Vector3(s, s, s))
		var p: Vector3 = layout.positions[id] - center
		var t: Color = layout.tints[id]
		# Zeilenweise 3x4-Matrix (Godot-MultiMesh-Pufferformat), dann RGBA.
		buf[o] = b.x.x
		buf[o + 1] = b.y.x
		buf[o + 2] = b.z.x
		buf[o + 3] = p.x
		buf[o + 4] = b.x.y
		buf[o + 5] = b.y.y
		buf[o + 6] = b.z.y
		buf[o + 7] = p.y
		buf[o + 8] = b.x.z
		buf[o + 9] = b.y.z
		buf[o + 10] = b.z.z
		buf[o + 11] = p.z
		buf[o + 12] = t.r
		buf[o + 13] = t.g
		buf[o + 14] = t.b
		buf[o + 15] = 1.0
		o += FLOATS_PER_INSTANCE
	_near[c].multimesh.buffer = buf
	_far[c].multimesh.buffer = buf
	_visible[c] = -1


## Setzt visible_instance_count aller Chunks gemäß Rodungszustand.
func update_visible_counts() -> void:
	_total_visible = 0
	for c: int in layout.chunk_count():
		var v: int = clearing.visible_count(c)
		_total_visible += v
		if v == _visible[c]:
			continue
		_visible[c] = v
		_near[c].multimesh.visible_instance_count = v
		_far[c].multimesh.visible_instance_count = v
		_near[c].visible = v > 0
		_far[c].visible = v > 0 and lod_enabled


func total_visible() -> int:
	return _total_visible


func set_lod_enabled(enabled: bool) -> void:
	lod_enabled = enabled
	_apply_lod()


func set_shadows_enabled(enabled: bool) -> void:
	shadows_enabled = enabled
	for inst: MultiMeshInstance3D in _near:
		inst.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if enabled
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)


## Theoretische Dreiecke aller sichtbaren Bäume, wenn alles im Nah-Mesh wäre.
func worst_case_triangles() -> int:
	return _total_visible * near_triangles


func show_marker(world_pos: Vector3) -> void:
	_marker.position = world_pos
	_marker.visible = true


func hide_marker() -> void:
	_marker.visible = false


func _apply_lod() -> void:
	for c: int in _near.size():
		var near: MultiMeshInstance3D = _near[c]
		var far: MultiMeshInstance3D = _far[c]
		near.visibility_range_end = lod_distance if lod_enabled else 0.0
		far.visibility_range_begin = lod_distance
		far.visible = lod_enabled and _visible[c] != 0


func _make_instance(
	node_name: String, mesh: Mesh, count: int, c: int, aabb: AABB, casts_shadow: bool
) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.custom_aabb = aabb
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.position = layout.chunk_center(c)
	inst.custom_aabb = aabb
	# Schatten nur im Nahbereich (Plan 3.4): nur das Nah-Mesh wirft welche.
	inst.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if casts_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(inst)
	return inst


func _build_ground() -> void:
	_ground = MeshInstance3D.new()
	_ground.name = "Ground"
	var plane: PlaneMesh = PlaneMesh.new()
	var extent: float = layout.side * layout.spacing + 40.0
	plane.size = Vector2(extent, extent)
	_ground.mesh = plane
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.6, 0.48, 0.32)
	mat.roughness = 1.0
	_ground.material_override = mat
	add_child(_ground)
	# Umland: der restliche (nicht simulierte) Wald als dunkelgrüne Fläche.
	var outer: MeshInstance3D = MeshInstance3D.new()
	outer.name = "Surroundings"
	var outer_plane: PlaneMesh = PlaneMesh.new()
	outer_plane.size = Vector2(8000.0, 8000.0)
	outer.mesh = outer_plane
	outer.position.y = -0.4
	var outer_mat: StandardMaterial3D = StandardMaterial3D.new()
	outer_mat.albedo_color = Color(0.17, 0.33, 0.15)
	outer_mat.roughness = 1.0
	outer.material_override = outer_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)
