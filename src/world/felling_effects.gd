class_name FellingEffects
extends Node3D
## Effekte beim Fällen (M3 Schritt 4): umkippende Bäume mit Squash & Stretch
## ([FallMotion]), Späne beim Treffer und Staub beim Aufprall bzw. beim Roden eines
## Waldstücks ab Stufe 3 (Plan 3.4: „Späne, Rauch, Zahl“).
##
## Treffer (Änderungslog 2026-11-30, „Treffer-Effekte“): dünne, spitze Splitter, die in
## Flugrichtung zeigen, eine weiche Staubflocke und ein sehr kurzer additiver Ring am
## Treffpunkt; Menge, Größe und Tempo je Werkzeug aus [HitFx]. Meshes und Materialien gibt es
## nur einmal, alle Pool-Plätze teilen sie.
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
const DUST_POOL: int = 8
const CHIP_COLORS: PackedColorArray = [
	Color(0.93, 0.8, 0.56), Color(0.8, 0.6, 0.36), Color(0.56, 0.37, 0.22)
]
## Sägemehl (Fuchsschwanz, Kettensäge): heller und gleichmäßiger.
const SAWDUST_COLORS: PackedColorArray = [
	Color(0.96, 0.88, 0.68), Color(0.9, 0.78, 0.55), Color(0.78, 0.62, 0.42)
]
const PUFF_COLOR: Color = Color(0.72, 0.64, 0.5, 0.4)
const FLASH_COLOR: Color = Color(1.0, 0.96, 0.85, 0.9)
## Splitter-Form: Breite und Dicke relativ zur Länge (dünn und länglich, keine Kiste).
const SHARD_WIDTH: float = 0.2
const SHARD_THICKNESS: float = 0.07
const SHARD_LIFETIME: float = 0.9
const PUFF_LIFETIME: float = 0.55
const FLASH_LIFETIME: float = 0.12
const DUST_COLOR: Color = Color(0.82, 0.74, 0.6, 0.8)
const SMOKE_COLOR: Color = Color(0.62, 0.6, 0.56, 0.75)

var _falling: Array[Falling] = []
var _chips: Array[Hit] = []
var _dust: Array[CPUParticles3D] = []
var _shard_ramp: Gradient
var _sawdust_ramp: Gradient
var _shard_mesh: Mesh
var _puff_mesh: Mesh
var _flash_mesh: Mesh
var _next_chip: int = 0
var _next_dust: int = 0


## Ein Pool-Platz für Treffer: Splitter, Staubflocken und Blitz.
class Hit:
	extends RefCounted
	var shards: CPUParticles3D
	var puff: CPUParticles3D
	var flash: CPUParticles3D

	func all() -> Array[CPUParticles3D]:
		return [shards, puff, flash]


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
	_shard_ramp = _ramp(CHIP_COLORS)
	_sawdust_ramp = _ramp(SAWDUST_COLORS)
	_shard_mesh = shard_mesh()
	var shard_mat: StandardMaterial3D = _vertex_color_material(false)
	shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Unbeleuchtet: helles Holz bleibt auch im Schatten des Stamms lesbar (Farben gedämpft).
	shard_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shard_mesh.surface_set_material(0, shard_mat)
	_puff_mesh = _soft_quad(_soft_texture(false), false)
	_flash_mesh = _soft_quad(_soft_texture(true), true)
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
## [param scale_factor] vergrößert alles (Waldstücke aus der Höhe). Wie ein Axthieb.
func chips(pos: Vector3, toward: Vector3, scale_factor: float = 1.0) -> void:
	hit(pos, toward, HitFx.profile(ToolSwing.Style.AXE), scale_factor)


## Treffer am Stamm: Splitter, Staubflocke und Blitz an [param pos] nach dem Profil
## [param fx] ([HitFx]); die Splitter fliegen schräg nach oben Richtung [param toward];
## [param scale_factor] wie bei [method chips]. Ohne [param with_flash] kein Blitz (Crews).
func hit(
	pos: Vector3,
	toward: Vector3,
	fx: HitFx.Profile,
	scale_factor: float = 1.0,
	with_flash: bool = true
) -> void:
	var h: Hit = _chips[_next_chip]
	_next_chip = (_next_chip + 1) % _chips.size()
	var flat: Vector3 = Vector3(toward.x, 0.0, toward.z)
	flat = flat.normalized() if flat.length_squared() > 1e-6 else Vector3.BACK
	var s: float = maxf(scale_factor, 0.01)
	# Strahl (Säge) flacher und gebündelt, Hiebe schräg nach oben.
	var dir: Vector3 = (flat + Vector3.UP * (0.35 if fx.stream else 0.8)).normalized()
	var p: CPUParticles3D = h.shards
	_set_amount(p, clampi(fx.shards, 1, HitFx.MAX_SHARDS))
	p.global_position = pos
	p.direction = dir
	p.spread = fx.spread
	p.explosiveness = 0.35 if fx.stream else 0.95
	p.initial_velocity_min = fx.speed * 0.5 * s
	p.initial_velocity_max = fx.speed * s
	p.gravity = Vector3(0.0, -9.8 * s, 0.0)
	p.scale_amount_min = fx.length * 0.6 * s
	p.scale_amount_max = fx.length * 1.25 * s
	p.color_initial_ramp = _sawdust_ramp if fx.stream else _shard_ramp
	p.restart()
	p.emitting = true
	var puff: CPUParticles3D = h.puff
	_set_amount(puff, clampi(fx.puffs, 1, HitFx.MAX_PUFFS))
	puff.global_position = pos + flat * 0.04
	puff.direction = (flat + Vector3.UP * 0.3).normalized()
	puff.initial_velocity_min = 0.15 * s
	puff.initial_velocity_max = 0.5 * s
	puff.scale_amount_min = fx.puff_size * 0.7 * s
	puff.scale_amount_max = fx.puff_size * 1.2 * s
	puff.emission_sphere_radius = fx.puff_size * 0.25 * s
	puff.restart()
	puff.emitting = true
	if with_flash:
		var f: CPUParticles3D = h.flash
		f.global_position = pos + flat * 0.06
		f.scale_amount_min = fx.flash_size * s
		f.scale_amount_max = fx.flash_size * s
		f.restart()
		f.emitting = true


## Hält die laufenden Treffer bei [param t] s an (Screenshots): Die Partikel werden so weit
## vorgerechnet und bleiben dann stehen, solange dieser Node nicht verarbeitet wird.
func seek_hits(t: float) -> void:
	# Ein einziger Schritt mit der letzten Bildzeit; das Tempo macht daraus genau [param t]
	# (der Vorlauf „preprocess“ rechnet in festen 1/30-s-Schritten über das Ziel hinaus, dann
	# wäre der kurze Blitz schon erloschen).
	var delta: float = maxf(get_process_delta_time(), 1e-3)
	for h: Hit in _chips:
		for p: CPUParticles3D in h.all():
			if not p.emitting:
				continue
			p.speed_scale = maxf(t, 0.0) / delta
			p.restart()
			p.propagate_notification(NOTIFICATION_INTERNAL_PROCESS)
			p.speed_scale = 1.0


## Spitzer, länglicher Splitter (Doppelpyramide mit flachem Dreiecksquerschnitt, 6 Dreiecke)
## der Länge 1 entlang Y; die Partikel richten Y nach der Flugrichtung aus.
static func shard_mesh() -> ArrayMesh:
	var w: float = SHARD_WIDTH * 0.5
	var d: float = SHARD_THICKNESS
	var top: Vector3 = Vector3(0.0, 0.62, 0.0)
	var bottom: Vector3 = Vector3(0.0, -0.38, 0.0)
	var ring: Array[Vector3] = [
		Vector3(-w, 0.0, -d * 0.5), Vector3(w, 0.0, -d * 0.5), Vector3(0.0, 0.0, d)
	]
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in 3:
		var a: Vector3 = ring[i]
		var b: Vector3 = ring[(i + 1) % 3]
		for v: Vector3 in [top, b, a, bottom, a, b]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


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
	for h: Hit in _chips:
		for p: CPUParticles3D in h.all():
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
		if FallMotion.crosses_vanish(t0, f.t):
			# Paket Q (N2): Zerlegen statt bloßem Schrumpfen, Staub entlang des Stamms.
			var puff: float = clampf(f.height / 16.0, 0.6, 1.3)
			for k: float in FallMotion.CUT_POINTS:
				dust(f.base + f.direction * f.height * k + Vector3.UP * 0.4, puff)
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


func _make_chips(i: int) -> Hit:
	var h: Hit = Hit.new()
	var p: CPUParticles3D = _emitter("Chips%d" % i, 8, SHARD_LIFETIME, _shard_mesh)
	p.angular_velocity_min = -900.0
	p.angular_velocity_max = 900.0
	# Splitter zeigen in Flugrichtung und drehen sich um ihre Längsachse.
	p.particle_flag_align_y = true
	p.particle_flag_rotate_y = true
	p.color_initial_ramp = _shard_ramp
	p.scale_amount_curve = _curve([Vector2(0.0, 1.0), Vector2(0.7, 1.0), Vector2(1.0, 0.0)])
	h.shards = p
	var puff: CPUParticles3D = _emitter("ChipDust%d" % i, 3, PUFF_LIFETIME, _puff_mesh)
	puff.explosiveness = 0.9
	puff.spread = 70.0
	puff.gravity = Vector3(0.0, 0.15, 0.0)
	puff.damping_min = 1.0
	puff.damping_max = 2.0
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	puff.angle_min = 0.0
	puff.angle_max = 360.0
	puff.color = PUFF_COLOR
	puff.color_ramp = _fade([0.0, 0.15, 1.0], [0.0, 1.0, 0.0])
	puff.scale_amount_curve = _curve([Vector2(0.0, 0.5), Vector2(1.0, 1.4)])
	h.puff = puff
	var f: CPUParticles3D = _emitter("ChipFlash%d" % i, 1, FLASH_LIFETIME, _flash_mesh)
	f.explosiveness = 1.0
	f.spread = 0.0
	f.gravity = Vector3.ZERO
	f.color = FLASH_COLOR
	f.color_ramp = _fade([0.0, 0.3, 1.0], [1.0, 0.8, 0.0])
	f.scale_amount_curve = _curve([Vector2(0.0, 0.35), Vector2(1.0, 1.0)])
	h.flash = f
	return h


## Ein Einmal-Emitter mit gemeinsamem [param mesh] (kein eigenes Material je Platz).
func _emitter(node_name: String, n: int, life: float, mesh: Mesh) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = node_name
	p.emitting = false
	p.one_shot = true
	p.amount = n
	p.lifetime = life
	p.explosiveness = 0.95
	p.local_coords = false
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


## Partikelzahl nur ändern, wenn nötig (jede Änderung legt die Puffer neu an).
static func _set_amount(p: CPUParticles3D, n: int) -> void:
	if p.amount != n:
		p.amount = n


static func _curve(points: Array[Vector2]) -> Curve:
	var c: Curve = Curve.new()
	c.max_value = 2.0
	for pt: Vector2 in points:
		c.add_point(pt)
	return c


static func _ramp(colors: PackedColorArray) -> Gradient:
	var g: Gradient = Gradient.new()
	g.colors = colors
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	return g


## Weiß mit Alpha-Verlauf (Ausblenden über die Lebenszeit).
static func _fade(offsets: Array[float], alphas: Array[float]) -> Gradient:
	var g: Gradient = Gradient.new()
	var cols: PackedColorArray = []
	for a: float in alphas:
		cols.append(Color(1.0, 1.0, 1.0, a))
	g.offsets = PackedFloat32Array(offsets)
	g.colors = cols
	return g


## Weiche runde Flocke bzw. Ring (Blitz) als Verlaufs-Textur, ohne Bilddatei.
static func _soft_texture(ring: bool) -> GradientTexture2D:
	var g: Gradient = Gradient.new()
	if ring:
		# Heller Kern, dann ein Ring.
		g.offsets = PackedFloat32Array([0.0, 0.22, 0.45, 0.68, 0.9, 1.0])
		g.colors = PackedColorArray(
			[
				Color(1, 1, 1, 1.0),
				Color(1, 1, 1, 0.15),
				Color(1, 1, 1, 0.0),
				Color(1, 1, 1, 1.0),
				Color(1, 1, 1, 0.0),
				Color(1, 1, 1, 0.0)
			]
		)
	else:
		g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


## Quad (Kantenlänge 1) zur Kamera gedreht, unbeleuchtet, transparent; additiv für den Blitz.
static func _soft_quad(tex: Texture2D, additive: bool) -> QuadMesh:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = (BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Sonst ignoriert der Billboard-Shader die Partikelgröße (jede Flocke wäre 1 m groß).
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture = tex
	mat.disable_receive_shadows = true
	if additive:
		mat.render_priority = 1
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2.ONE
	q.material = mat
	return q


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
