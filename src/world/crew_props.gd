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


## Keilförmige Kerbe (helles Holz), Einheitsgröße; Spitze nach innen (−Z), Öffnung nach +Z.
static func notch_mesh() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var a: Vector3 = Vector3(-0.5, 0.0, 0.5)
	var b: Vector3 = Vector3(0.5, 0.0, 0.5)
	var c: Vector3 = Vector3(0.5, 0.0, -0.5)
	var d: Vector3 = Vector3(-0.5, 0.0, -0.5)
	var top_a: Vector3 = Vector3(-0.5, 0.6, 0.5)
	var top_b: Vector3 = Vector3(0.5, 0.6, 0.5)
	m.quad(a, b, c, d, CrewView.BARK_CUT)
	m.quad(top_a, top_b, c, d, CrewView.BARK_CUT.darkened(0.12))
	m.tri(a, top_a, d, CrewView.BARK_CUT.darkened(0.2))
	m.tri(b, c, top_b, CrewView.BARK_CUT.darkened(0.2))
	return m.commit()


## Flamme im Cartoon-Stil (Einheit ~2 m): drei Zungen, innen gelb, außen orange; unbeleuchtet.
static func flame_mesh() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var outer: Color = Color(1.0, 0.45, 0.12)
	var inner: Color = Color(1.0, 0.86, 0.3)
	m.tube(Vector3.ZERO, Vector3(0.0, 2.2, 0.0), 0.8, 0.0, 7, outer)
	m.tube(Vector3(0.45, 0.0, 0.2), Vector3(0.6, 1.5, 0.3), 0.5, 0.0, 6, outer)
	m.tube(Vector3(-0.4, 0.0, -0.2), Vector3(-0.55, 1.6, -0.3), 0.5, 0.0, 6, outer)
	m.tube(Vector3(0.0, 0.0, 0.25), Vector3(0.0, 1.3, 0.3), 0.45, 0.0, 6, inner)
	var mesh: ArrayMesh = m.commit()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mesh.surface_set_material(0, mat)
	return mesh


## Glitzernder Nanobot-Schwarm (P10) über der Front einer Stelle.
static func glitter(parent: Node, i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Nanobots%d" % i
	p.amount = 140
	p.lifetime = 1.6
	p.emitting = false
	p.visible = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(18.0, 4.0, 18.0)
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0.0, -0.4, 0.0)
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.3
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.5, 0.5)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	# Partikel-Billboard behält die Partikel-Größe (BILLBOARD_ENABLED zeichnete jedes Teilchen als
	# halbmetergroßes Quadrat, vor der Kamera als hellblaue Kachel; M5.5 Teil 6), Alpha blendet aus.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.82, 0.95, 1.0)
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	p.mesh = quad
	var ramp: Gradient = Gradient.new()
	ramp.set_color(0, Color(0.7, 0.95, 1.0, 1.0))
	ramp.set_color(1, Color(0.85, 0.85, 0.9, 0.0))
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
