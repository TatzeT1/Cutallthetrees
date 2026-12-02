class_name CrewProps
extends RefCounted
## Bausteine der Belegschafts-Darstellung (M5.5 Teil 4, [CrewView]): MultiMesh-Container,
## Kerbe, Flammen und Blockade-Kulisse. Alles prozedural (CC0,
## eigene Werke) bzw. aus den vorhandenen Paket-Rollen.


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
