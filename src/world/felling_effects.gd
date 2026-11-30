class_name FellingEffects
extends Node3D
## Effekte beim Fällen (M3 Schritt 4): umkippende Bäume mit Squash & Stretch
## ([FallMotion]), Späne beim Treffer und Staub beim Aufprall bzw. beim Roden eines
## Waldstücks ab Stufe 3 (Plan 3.4: „Späne, Rauch, Zahl“).
##
## Der Renderer blendet einen gefällten Baum sofort aus und zeigt den Stumpf; hier fällt eine
## Kopie (eigenes MultiMesh mit einer Instanz, damit Laub-Shader und Instanzfarbe gleich
## bleiben) und verschwindet nach dem Aufprall. Höchstens [constant MAX_FALLING] Bäume
## fallen gleichzeitig; Partikel kommen aus kleinen Pools (CPUParticles3D, läuft im
## Compatibility-Renderer).

## Ein Baum schlägt auf: Position (Mitte des liegenden Stamms) und Stärke 0..1.
signal impact(world_pos: Vector3, strength: float)

const MAX_FALLING: int = 12
## Aufprallpunkt der Krone als Anteil der Baumhöhe (vom Fuß in Fallrichtung).
const IMPACT_REACH: float = 0.55
const CHIP_POOL: int = 6
const DUST_POOL: int = 6
const CHIP_COLORS: PackedColorArray = [
	Color(0.91, 0.77, 0.52), Color(0.82, 0.62, 0.38), Color(0.55, 0.36, 0.22)
]
const DUST_COLOR: Color = Color(0.82, 0.74, 0.6, 0.8)
const SMOKE_COLOR: Color = Color(0.62, 0.6, 0.56, 0.75)

var _falling: Array[Falling] = []
var _chips: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _next_chip: int = 0
var _next_dust: int = 0


## Ein fallender Baum.
class Falling:
	extends RefCounted
	var pivot: Node3D
	var t: float = 0.0
	var axis: Vector3 = Vector3.RIGHT
	var direction: Vector3 = Vector3.FORWARD
	var base: Vector3 = Vector3.ZERO
	var size: float = 1.0
	var height: float = 12.0


func _init() -> void:
	name = "FellingEffects"
	for i: int in CHIP_POOL:
		_chips.append(_make_chips(i))
	for i: int in DUST_POOL:
		_dust.append(_make_dust(i))


## Lässt einen Baum fallen: [param mesh] Modell, [param tint] Laubfarbe, [param base] Fuß,
## [param tree_basis] Drehung/Skalierung der Instanz, [param direction] Fallrichtung
## (waagerecht), [param height] Baumhöhe (m). false, wenn schon zu viele fallen.
func fall_tree(
	mesh: Mesh, tint: Color, base: Vector3, tree_basis: Basis, direction: Vector3, height: float
) -> bool:
	if mesh == null or _falling.size() >= MAX_FALLING:
		return false
	var dir: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if dir.length_squared() < 1e-6:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var f: Falling = Falling.new()
	f.direction = dir
	f.axis = Vector3.UP.cross(dir).normalized()
	f.base = base
	f.height = height
	f.size = tree_basis.get_scale().x
	f.pivot = Node3D.new()
	f.pivot.name = "Falling%d" % get_child_count()
	f.pivot.position = base
	var mmi: MultiMeshInstance3D = tree_instance(mesh, tint, tree_basis)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Der Baum liegt am Ende bis zur vollen Höhe neben dem Fuß.
	mmi.custom_aabb = AABB(
		Vector3(-height, -1.0, -height), Vector3(2.0 * height, height + 2.0, 2.0 * height)
	)
	f.pivot.add_child(mmi)
	add_child(f.pivot)
	_falling.append(f)
	_pose(f)
	return true


## Ein einzelner Baum als MultiMesh mit einer Instanz (Laub-Shader und Instanzfarbe wie im
## Wald), Fuß im Ursprung; auch für die Bäume, die eine Crew bearbeitet ([CrewView]).
static func tree_instance(mesh: Mesh, tint: Color, tree_basis: Basis) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 1
	# Puffer direkt setzen (wie im Renderer): 3x4-Matrix zeilenweise, Farbe, Custom.
	var b: Basis = tree_basis
	mm.buffer = PackedFloat32Array(
		[
			b.x.x,
			b.y.x,
			b.z.x,
			0.0,
			b.x.y,
			b.y.y,
			b.z.y,
			0.0,
			b.x.z,
			b.y.z,
			b.z.z,
			0.0,
			1.0,
			1.0,
			1.0,
			1.0,
			tint.r,
			tint.g,
			tint.b,
			1.0,
		]
	)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var h: float = ForestCells.TREE_HEIGHT * ForestCells.MAX_SCALE * ForestCells.MAX_STRETCH
	mmi.custom_aabb = AABB(Vector3(-8.0, -1.0, -8.0), Vector3(16.0, h + 2.0, 16.0))
	return mmi


## Späne an [param pos], fliegen in Richtung [param toward] (z. B. zur Kamera);
## [param scale_factor] vergrößert alles (Waldstücke aus der Höhe).
func chips(pos: Vector3, toward: Vector3, scale_factor: float = 1.0) -> void:
	var p: CPUParticles3D = _chips[_next_chip]
	_next_chip = (_next_chip + 1) % _chips.size()
	var dir: Vector3 = Vector3(toward.x, 0.0, toward.z).normalized() + Vector3.UP * 0.9
	p.global_position = pos
	p.direction = dir.normalized()
	var s: float = maxf(scale_factor, 0.01)
	p.initial_velocity_min = 2.2 * s
	p.initial_velocity_max = 4.6 * s
	p.gravity = Vector3(0.0, -9.8 * s, 0.0)
	p.scale_amount_min = 0.7 * s
	p.scale_amount_max = 1.3 * s
	p.restart()
	p.emitting = true


## Staubwolke an [param pos] (Aufprall) bzw. Rauch beim Roden ([param smoke] = true);
## [param scale_factor] wie bei [method chips].
func dust(pos: Vector3, scale_factor: float = 1.0, smoke: bool = false) -> void:
	var p: CPUParticles3D = _dust[_next_dust]
	_next_dust = (_next_dust + 1) % _dust.size()
	var s: float = maxf(scale_factor, 0.01)
	p.global_position = pos
	p.initial_velocity_min = 0.6 * s
	p.initial_velocity_max = 1.8 * s
	p.gravity = Vector3(0.0, 0.25 * s, 0.0)
	p.scale_amount_min = 0.8 * s
	p.scale_amount_max = 1.5 * s
	p.emission_sphere_radius = 0.6 * s
	p.color = SMOKE_COLOR if smoke else DUST_COLOR
	p.restart()
	p.emitting = true


## Zahl gerade fallender Bäume.
func falling_count() -> int:
	return _falling.size()


## Zeit seit dem Fällen des ältesten fallenden Baums (s; −1 ohne), für Tests/Screenshots.
func oldest_fall_time() -> float:
	return _falling[0].t if not _falling.is_empty() else -1.0


## Spult alle fallenden Bäume auf [param t] s (Screenshots, Tests).
func seek(t: float) -> void:
	for f: Falling in _falling:
		f.t = maxf(t, 0.0)
		_pose(f)


## Alles sofort beenden (Standortwechsel, Sprung).
func clear() -> void:
	for f: Falling in _falling:
		f.pivot.queue_free()
	_falling.clear()
	for p: CPUParticles3D in _chips:
		p.emitting = false
	for p: CPUParticles3D in _dust:
		p.emitting = false


func _process(delta: float) -> void:
	if _falling.is_empty():
		return
	var done: Array[Falling] = []
	for f: Falling in _falling:
		var t0: float = f.t
		f.t += delta
		if FallMotion.crosses_impact(t0, f.t):
			# height enthält die Instanzskalierung schon (ForestLayout.height_scale).
			var mid: Vector3 = f.base + f.direction * f.height * IMPACT_REACH
			dust(mid, clampf(f.height / 10.0, 0.6, 1.6))
			impact.emit(mid, clampf(f.height / 14.0, 0.3, 1.0))
		if FallMotion.is_done(f.t):
			done.append(f)
		else:
			_pose(f)
	for f: Falling in done:
		f.pivot.queue_free()
		_falling.erase(f)


func _pose(f: Falling) -> void:
	var p: FallMotion.Pose = FallMotion.pose(f.t)
	var squash: Basis = Basis.from_scale(Vector3(p.across, p.along, p.across) * p.size)
	f.pivot.basis = Basis(f.axis, p.tilt) * squash
	f.pivot.position = f.base + Vector3.UP * p.lift * f.size
	f.pivot.visible = p.size > 0.001


func _make_chips(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Chips%d" % i
	p.emitting = false
	p.one_shot = true
	p.amount = 18
	p.lifetime = 1.1
	p.explosiveness = 0.95
	p.local_coords = false
	p.spread = 55.0
	p.angular_velocity_min = -720.0
	p.angular_velocity_max = 720.0
	p.particle_flag_rotate_y = true
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.09, 0.03, 0.06)
	box.material = _vertex_color_material(false)
	p.mesh = box
	var ramp: Gradient = Gradient.new()
	ramp.colors = CHIP_COLORS
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	p.color_initial_ramp = ramp
	var shrink: Curve = Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.75, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _make_dust(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Dust%d" % i
	p.emitting = false
	p.one_shot = true
	p.amount = 12
	p.lifetime = 1.4
	p.explosiveness = 0.9
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	p.direction = Vector3.UP
	p.spread = 80.0
	p.damping_min = 1.0
	p.damping_max = 2.0
	var puff: SphereMesh = SphereMesh.new()
	puff.radius = 0.5
	puff.height = 0.9
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = _vertex_color_material(true)
	p.mesh = puff
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(0.4, 1.0))
	grow.add_point(Vector2(1.0, 1.3))
	p.scale_amount_curve = grow
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


static func _vertex_color_material(transparent: bool) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat
