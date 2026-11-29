class_name ForestRenderer
extends Node3D
## Rendert den Ego-Wald (Plan 3.4, M2 Schritt 3): pro Chunk ein Nah-MultiMesh, ein
## Fern-LOD-MultiMesh (umgeschaltet über visibility_range) und ein Stumpf-MultiMesh, je mit
## custom_aabb. instance_count bleibt fest; die Rodung setzt nur visible_instance_count,
## weil die Instanzen nach Rodungsrang sortiert sind ([ForestClearing]).
##
## Dazu der Boden (Shader: Rodungsfläche hell, Waldboden dunkel) und für den Horizont ein
## Fern-Ring aus Kronen-Silhouetten mit anschließendem Kronendach, das im Nebel verschwindet.
##
## Abbildung Fortschritt -> gefällte Instanzen über [ForestMapping]: Die Bäume stehen in
## realer Dichte (1 Instanz = 1 Baum). Die Zoomstufen 1–2 (bis 12.000 Bäume) liegen ganz im
## gerenderten Kreis und werden genau gezeigt; ab Stufe 3 weicht der Waldrand bis M3 (höhere
## Standorte, Gruppen-Meshes) stetig weiter zurück, ohne dass der Kreis vor dem Spielende
## leer wird ([method ForestMapping.rendered_felled_instances]).

## Ergebnis eines Picking-Strahls.
enum PickKind { NONE, TREE, GROUND }

## Radius des gerenderten Waldes (m). Bei realer Dichte ~28.000 Bäume.
const FOREST_RADIUS: float = 360.0
## Baumfreie Start-Lichtung um den Spieler (m).
const CLEARING_RADIUS: float = 8.0
const LAYOUT_SEED: int = 20261128
## Ab dieser Entfernung (m) wird statt des Nah-Meshes der Fern-LOD gezeichnet.
const LOD_DISTANCE: float = 75.0
## Stümpfe nur im Nahbereich.
const STUMP_RANGE: float = 160.0
## Bodenpunkt-Picking: so nah (m) muss ein stehender Baum am Treffpunkt sein.
const GROUND_SNAP: float = 3.0
const GROUND_SIZE: float = 9000.0
const RING_SEGMENTS: int = 180
## Kronendach hinter dem Ring reicht bis zum Vielfachen des Ring-Radius.
const CANOPY_EXTENT: float = 14.0
const FLOATS_TREE: int = 16  # 12 Transform + 4 Farbe
const FLOATS_STUMP: int = 12

const GROUND_SHADER: String = """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform vec3 floor_color : source_color = vec3(0.22, 0.31, 0.15);
uniform vec3 dirt_color : source_color = vec3(0.47, 0.39, 0.26);
uniform float clearing_radius = 8.0;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float d = length(world_pos.xz);
	float n = sin(world_pos.x * 0.37) * sin(world_pos.z * 0.29) * 1.6;
	float t = smoothstep(clearing_radius - 2.5, clearing_radius + 1.5, d + n);
	ALBEDO = mix(dirt_color, floor_color, t);
	ROUGHNESS = 1.0;
}
"""

var layout: ForestLayout
var clearing: ForestClearing
var lod_enabled: bool = true
var near_triangles: int = 0
var far_triangles: int = 0
var stump_triangles: int = 0
## Zuletzt gesetzter Fortschritt (Bäume laut Spielstand).
var felled_trees: float = 0.0

var _near: Array[MultiMeshInstance3D] = []
var _far: Array[MultiMeshInstance3D] = []
var _stumps: Array[MultiMeshInstance3D] = []
var _ground_mat: ShaderMaterial
var _ring: MeshInstance3D
var _ring_radius: float = 0.0
var _built: bool = false


## Ergebnis von [method pick].
class Pick:
	extends RefCounted
	var kind: PickKind = PickKind.NONE
	## Baum-ID bei [constant PickKind.TREE], sonst -1.
	var tree: int = -1
	## Treffpunkt in Weltkoordinaten.
	var point: Vector3 = Vector3.ZERO
	var distance: float = INF


func _ready() -> void:
	if not _built:
		build()


## Baut Layout, Boden, Chunks und Horizont (einmalig; [method _ready] ruft es automatisch).
func build(radius: float = FOREST_RADIUS, seed_value: int = LAYOUT_SEED) -> void:
	if _built:
		return
	_built = true
	layout = ForestLayout.new()
	layout.build(radius, CLEARING_RADIUS, seed_value)
	clearing = ForestClearing.new(layout)
	_build_ground()
	_build_chunks()
	_build_horizon()
	_update_counts()
	_update_surroundings()


## Setzt den Rodungszustand aus dem Fortschritt (siehe Klassenbeschreibung).
## [param thresholds] = Stufengrenzen C_s ([method Defs.zoom_thresholds]).
func set_felled_trees(felled: float, thresholds: PackedFloat64Array) -> void:
	felled_trees = felled if felled > 0.0 and is_finite(felled) else 0.0
	var n: int = ForestMapping.rendered_felled_instances(
		felled_trees, thresholds, layout.tree_count
	)
	if clearing.set_felled(n):
		_update_counts()
	_update_surroundings()


## Strahl gegen den Wald: erst Kronen und Stämme, sonst der Boden (mit dem nächsten
## stehenden Baum in [constant GROUND_SNAP] m als Treffer).
func pick(from: Vector3, dir: Vector3, reach: float) -> Pick:
	var p: Pick = Pick.new()
	var d: Vector3 = dir.normalized()
	var hit: ForestLayout.Hit = layout.ray_tree(from, d, reach, clearing.is_standing)
	if hit.tree >= 0:
		p.kind = PickKind.TREE
		p.tree = hit.tree
		p.point = hit.point
		p.distance = hit.distance
		return p
	if d.y >= -1e-6:
		return p
	var t: float = from.y / -d.y
	if t > reach:
		return p
	p.point = from + d * t
	p.distance = t
	var near: int = layout.nearest_tree(p.point, GROUND_SNAP, clearing.is_standing)
	if near >= 0:
		p.kind = PickKind.TREE
		p.tree = near
	else:
		p.kind = PickKind.GROUND
	return p


## Macht [param tree] zum nächsten Baum, der fällt (angeklickt), und schreibt die
## betroffenen Chunks neu.
func promote(tree: int) -> void:
	var touched: PackedInt32Array = clearing.promote(tree)
	for c: int in touched:
		_write_chunk(c)
	if not touched.is_empty():
		_update_counts()


## Position für die schwebende Zahl eines Baums (über der Krone).
func feedback_position(tree: int) -> Vector3:
	return layout.crown_top(tree)


## Größter Radius (m), in dem man zwischen Stümpfen läuft, ohne durch Stämme zu gehen.
func walk_radius() -> float:
	return maxf(layout.edge_distance(clearing.felled_count) - 1.2, CLEARING_RADIUS - 1.5)


func standing_count() -> int:
	return clearing.standing_count()


func tree_count() -> int:
	return layout.tree_count


func ring_radius() -> float:
	return _ring_radius


## Fern-LOD an/aus (Benchmark: Stress-Szenario ohne LOD).
func set_lod_enabled(enabled: bool) -> void:
	lod_enabled = enabled
	for c: int in _near.size():
		_near[c].visibility_range_end = LOD_DISTANCE if enabled else 0.0
		_far[c].visible = enabled and _near[c].visible


## Theoretische Dreiecke aller stehenden Bäume, wenn alles im Nah-Mesh wäre.
func worst_case_triangles() -> int:
	return clearing.standing_count() * near_triangles


func _update_counts() -> void:
	for c: int in _near.size():
		var v: int = clearing.visible_trees(c)
		var s: int = clearing.visible_stumps(c)
		_near[c].multimesh.visible_instance_count = v
		_far[c].multimesh.visible_instance_count = v
		_stumps[c].multimesh.visible_instance_count = s
		_near[c].visible = v > 0
		_far[c].visible = v > 0 and lod_enabled
		_stumps[c].visible = s > 0


func _update_surroundings() -> void:
	# Boden und Fern-Ring folgen der sichtbaren Rodung, nicht dem Zählerstand.
	var r: float = layout.clearing_radius_for(float(clearing.felled_count))
	_ground_mat.set_shader_parameter("clearing_radius", r)
	var ring_r: float = maxf(layout.radius_max + layout.spacing, r + layout.spacing * 2.0)
	if absf(ring_r - _ring_radius) > 0.5:
		_ring_radius = ring_r
		_ring.scale = Vector3(ring_r, 1.0, ring_r)


func _build_chunks() -> void:
	var near_mesh: ArrayMesh = TreeMeshes.near_mesh()
	var far_mesh: ArrayMesh = TreeMeshes.far_mesh()
	var stump_mesh: ArrayMesh = TreeMeshes.stump_mesh()
	near_triangles = TreeMeshes.triangle_count(near_mesh)
	far_triangles = TreeMeshes.triangle_count(far_mesh)
	stump_triangles = TreeMeshes.triangle_count(stump_mesh)
	for c: int in layout.chunk_count():
		var n: int = layout.chunk_trees[c].size()
		var aabb: AABB = layout.chunk_aabb(c)
		var near: MultiMeshInstance3D = _make_instance("Near%d" % c, near_mesh, n, c, aabb, true)
		var far: MultiMeshInstance3D = _make_instance("Far%d" % c, far_mesh, n, c, aabb, true)
		var stump: MultiMeshInstance3D = _make_instance(
			"Stumps%d" % c, stump_mesh, n, c, aabb, false
		)
		near.visibility_range_end = LOD_DISTANCE
		far.visibility_range_begin = LOD_DISTANCE
		# Schatten nur im Nahbereich (Plan 3.4): der Fern-LOD wirft keine.
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stump.visibility_range_end = STUMP_RANGE
		_near.append(near)
		_far.append(far)
		_stumps.append(stump)
		_write_chunk(c)


## Schreibt die Instanz-Puffer eines Chunks in Slot-Reihenfolge neu.
func _write_chunk(c: int) -> void:
	var center: Vector3 = layout.chunk_center(c)
	var order: PackedInt32Array = clearing.tree_order(c)
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(order.size() * FLOATS_TREE)
	var o: int = 0
	for id: int in order:
		_put_transform(buf, o, id, center)
		var t: Color = layout.tints[id]
		buf[o + 12] = t.r
		buf[o + 13] = t.g
		buf[o + 14] = t.b
		buf[o + 15] = 1.0
		o += FLOATS_TREE
	_near[c].multimesh.buffer = buf
	_far[c].multimesh.buffer = buf
	var stumps: PackedInt32Array = clearing.stump_order(c)
	var sbuf: PackedFloat32Array = PackedFloat32Array()
	sbuf.resize(stumps.size() * FLOATS_STUMP)
	o = 0
	for id: int in stumps:
		_put_transform(sbuf, o, id, center)
		o += FLOATS_STUMP
	_stumps[c].multimesh.buffer = sbuf


## Zeilenweise 3x4-Matrix (Godot-MultiMesh-Pufferformat).
func _put_transform(buf: PackedFloat32Array, o: int, id: int, center: Vector3) -> void:
	var s: float = layout.scales[id]
	var b: Basis = Basis(Vector3.UP, layout.yaws[id]).scaled(Vector3(s, s, s))
	var p: Vector3 = layout.positions[id] - center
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


func _make_instance(
	node_name: String, mesh: Mesh, count: int, c: int, aabb: AABB, colored: bool
) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colored
	mm.mesh = mesh
	mm.instance_count = count
	mm.custom_aabb = aabb
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.position = layout.chunk_center(c)
	inst.custom_aabb = aabb
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(inst)
	return inst


func _build_ground() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "Ground"
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE, GROUND_SIZE)
	ground.mesh = plane
	var shader: Shader = Shader.new()
	shader.code = GROUND_SHADER
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = shader
	ground.material_override = _ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


## Fern-Ring: Band aus Kronen-Silhouetten (Innenseite, Radius 1, per Skalierung auf den
## Ring-Radius gebracht) und dahinter ein Kronendach bis [constant CANOPY_EXTENT].
func _build_horizon() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 7
	var verts: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var heights: PackedFloat32Array = PackedFloat32Array()
	for i: int in RING_SEGMENTS:
		heights.append(rng.randf_range(8.5, 13.5))
	var dark: Color = TreeMeshes.CROWN_DARK
	var light: Color = TreeMeshes.CROWN_COLOR.darkened(0.15)
	for i: int in RING_SEGMENTS:
		var a0: float = TAU * i / RING_SEGMENTS
		var a1: float = TAU * (i + 1) / RING_SEGMENTS
		var h0: float = heights[i]
		var h1: float = heights[(i + 1) % RING_SEGMENTS]
		var hm: float = maxf(h0, h1) + rng.randf_range(0.5, 2.5)
		var p0: Vector3 = Vector3(cos(a0), 0.0, sin(a0))
		var p1: Vector3 = Vector3(cos(a1), 0.0, sin(a1))
		var pm: Vector3 = (p0 + p1) * 0.5
		# Band (Innenseite), oben mit Kronen-Spitze in der Mitte des Segments.
		_quad(verts, colors, p0, p1, h0, h1, dark, light)
		_tri(verts, p0 + Vector3(0, h0, 0), p1 + Vector3(0, h1, 0), pm + Vector3(0, hm, 0))
		colors.append_array(PackedColorArray([light, light, light.lightened(0.1)]))
		# Kronendach nach außen (flach auf der Ring-Höhe, verschwindet im Nebel).
		var q0: Vector3 = p0 * CANOPY_EXTENT
		var q1: Vector3 = p1 * CANOPY_EXTENT
		_tri(verts, p0 + Vector3(0, h0, 0), q0 + Vector3(0, 11, 0), p1 + Vector3(0, h1, 0))
		_tri(verts, p1 + Vector3(0, h1, 0), q0 + Vector3(0, 11, 0), q1 + Vector3(0, 11, 0))
		colors.append_array(PackedColorArray([light, dark, light, light, dark, dark]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	_ring = MeshInstance3D.new()
	_ring.name = "HorizonRing"
	_ring.mesh = mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)


static func _quad(
	verts: PackedVector3Array,
	colors: PackedColorArray,
	p0: Vector3,
	p1: Vector3,
	h0: float,
	h1: float,
	bottom: Color,
	top: Color
) -> void:
	var a: Vector3 = p0
	var b: Vector3 = p1
	var c: Vector3 = p1 + Vector3(0, h1, 0)
	var d: Vector3 = p0 + Vector3(0, h0, 0)
	verts.append_array(PackedVector3Array([a, b, c, a, c, d]))
	colors.append_array(PackedColorArray([bottom, bottom, top, bottom, top, top]))


static func _tri(verts: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	verts.append_array(PackedVector3Array([a, b, c]))
