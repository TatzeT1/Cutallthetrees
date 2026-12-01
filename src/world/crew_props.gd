class_name CrewProps
extends RefCounted
## Bausteine der Belegschafts-Darstellung (M5.5 Teil 4, [CrewView]): MultiMesh-Container,
## Kerbe, Flammen, Nanobot-Glitzern, Blockade-Kulisse und Strahlen. Alles prozedural (CC0,
## eigene Werke) bzw. aus den vorhandenen Paket-Rollen.


## Strahl von [param a] nach [param b] (lokal) als Transformation des Einheitszylinders.
static func beam(a: Vector3, b: Vector3, width: float) -> Transform3D:
	var d: Vector3 = b - a
	var length: float = maxf(d.length(), 0.01)
	var up: Vector3 = d / length
	var side: Vector3 = (
		up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	)
	var fwd: Vector3 = side.cross(up).normalized()
	return Transform3D(Basis(side * width, up * length, fwd * width), a)


static func make_mm(parent: Node, node_name: String, mesh: Mesh, cap: int) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = maxi(cap, 1)
	for i: int in mm.instance_count:
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color.WHITE)
	mm.visible_instance_count = 0
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.visible = false
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Die Instanzen wandern mit der Kamera: großzügiger Hüllquader statt Neuberechnung.
	mmi.custom_aabb = AABB(Vector3(-4000, -3000, -4000), Vector3(8000, 9000, 8000))
	parent.add_child(mmi)
	return mmi


## Flammengruppe der Brandrodung (Einheit ~2 m): Glutbett, flackernde Zungen, Funken
## ([FireFx]; Paket Q, M4 – vorher drei starre Kegel, alle gleich).
static func flame_mesh() -> ArrayMesh:
	return FireFx.flame_mesh()


## Glitzernder Nanobot-Schwarm (P10) über der Front einer Stelle: kleine, additiv leuchtende
## Funken mit Strahlenkranz, die funkeln (Größe pulsiert über die Lebenszeit), wirbeln und
## verlöschen (Paket Q, M4: vorher halbtransparente Quadrate).
static func glitter(parent: Node, i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Nanobots%d" % i
	p.amount = 220
	p.lifetime = 2.2
	p.emitting = false
	p.visible = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18.0, 4.0, 18.0)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.0, 0.15, 0.0)
	p.tangential_accel_min = 0.6
	p.tangential_accel_max = 1.8
	p.damping_min = 0.3
	p.damping_max = 0.8
	p.scale_amount_min = 0.18
	p.scale_amount_max = 0.42
	var twinkle: Curve = Curve.new()
	for k: int in 9:
		var x: float = float(k) / 8.0
		twinkle.add_point(Vector2(x, 0.25 if k % 2 == 0 else 1.0))
	p.scale_amount_curve = twinkle
	p.preprocess = 1.5
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.6, 0.6)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	# Direkt vor der Kamera ausblenden (ein naher Funke wäre sonst ein großer heller Fleck).
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 2.0
	mat.distance_fade_max_distance = 7.0
	mat.albedo_texture = FireFx.sparkle_texture()
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.mesh = quad
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(0.55, 0.95, 1.0, 0.0))
	ramp.set_color(1, Color(0.75, 0.85, 1.0, 0.0))
	ramp.add_point(0.15, Color(0.75, 1.0, 1.0, 1.0))
	ramp.add_point(0.7, Color(0.6, 0.9, 1.0, 0.85))
	p.color_ramp = ramp
	parent.add_child(p)
	return p


## Blockade (Widerstand „blockade“): Absperrgitter und quergestellte Fahrzeuge auf der
## Hauptstraße nächst dem Spieler; gesichtslos (Ton-Regel: keine Figuren).
static func blockade(parent: Node) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Blockade"
	root.visible = false
	var m: ToonMesh = ToonMesh.new()
	for k: int in 4:
		var x: float = (float(k) - 1.5) * 2.4
		for s: int in 5:
			var col: Color = Color(0.95, 0.28, 0.22) if s % 2 == 0 else Color(0.97, 0.95, 0.9)
			m.box(Vector3(x - 0.9 + s * 0.45, 0.85, 0.0), Vector3(0.45, 0.3, 0.12), col)
		m.box(Vector3(x - 1.0, 0.45, 0.0), Vector3(0.1, 0.9, 0.5), Color(0.3, 0.32, 0.38))
		m.box(Vector3(x + 1.0, 0.45, 0.0), Vector3(0.1, 0.9, 0.5), Color(0.3, 0.32, 0.38))
	var bars: MeshInstance3D = MeshInstance3D.new()
	bars.mesh = m.commit()
	bars.material_override = ToonMesh.material()
	root.add_child(bars)
	var car_mesh: Mesh = AssetMeshes.mesh_for("extra_pickup")
	for k: int in 2:
		var car: MeshInstance3D = MeshInstance3D.new()
		car.mesh = car_mesh
		car.position = Vector3((float(k) - 0.5) * 7.0, 0.0, 3.5)
		car.rotation.y = PI * 0.5 + float(k) * 0.3
		root.add_child(car)
	parent.add_child(root)
	return root
