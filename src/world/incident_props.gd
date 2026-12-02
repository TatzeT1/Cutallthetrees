class_name IncidentProps
extends RefCounted
## Bausteine der Störungs-Darstellung (M6 Teil 2, [IncidentView]): umgestürzter Baum, Protest
## ([ProtestSet]: ruhige Zivilfiguren, Symbol-Schilder, Konzern-Zaun), Affen mit Kiste, Tiere
## auf der Zufahrt, Brand (Flammen, Rauch, Licht) und Funken. Alles prozedural aus [ToonMesh]
## (CC0, eigene Werke) bzw. den vorhandenen Tiermodellen und [FireFx]; ein Knoten je Störung,
## Ankerpunkt am Boden.

const BARK: Color = Color(0.4, 0.27, 0.17)
const CUT: Color = Color(0.86, 0.72, 0.46)
const LEAF: Color = Color(0.2, 0.5, 0.22)
const MONKEY_FUR: Color = Color(0.46, 0.3, 0.17)
const MONKEY_FACE: Color = Color(0.9, 0.76, 0.6)
const CRATE: Color = Color(0.7, 0.52, 0.3)
const POLE: Color = Color(0.3, 0.32, 0.38)
const MARKER_COLOR: Color = Color(1.0, 0.8, 0.2)
## Rauchsäulen je Brand: Obergrenze (Budget); Flammen: [constant FireLayout.FRONT_MAX].
const SMOKE_MAX: int = 3
## Höhe des Hinweis-Pfeils über dem Boden (m).
const MARKER_H: float = 3.2


static func _mesh(m: ToonMesh) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = m.commit()
	mi.material_override = ToonMesh.material()
	return mi


static func _hash(seed_v: int, k: int) -> float:
	return float(ForestCells.hash32(seed_v * 131 + k) % 10000) / 10000.0


## Gefällter Baum quer über dem Band: Stamm mit Schnittfläche, Krone mit Ästen am anderen Ende.
static func trunk(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "FallenTree"
	var m: ToonMesh = ToonMesh.new()
	var length: float = 4.6 + _hash(seed_v, 1) * 1.2
	var y: float = 0.85
	var a: Vector3 = Vector3(-length * 0.5, y, 0.0)
	var b: Vector3 = Vector3(length * 0.5, y + 0.25, 0.1)
	m.tube(a, b, 0.62, 0.38, 10, BARK, false)
	m.disc(a, Vector3.LEFT, 0.62, CUT, 10)
	m.disc(a + Vector3(0.02, 0.0, 0.0), Vector3.LEFT, 0.3, CUT.darkened(0.18), 10)
	for k: int in 4:
		var t: float = 0.35 + 0.17 * float(k)
		var base: Vector3 = a.lerp(b, t)
		var dir: Vector3 = Vector3(
			0.45, 0.55 + _hash(seed_v, 10 + k) * 0.5, (float(k % 2) - 0.5) * 1.8
		)
		m.tube(base, base + dir.normalized() * (1.6 + _hash(seed_v, 20 + k)), 0.14, 0.06, 6, BARK)
	for k: int in 5:
		var at: Vector3 = (
			b
			+ Vector3(
				0.2 + _hash(seed_v, 30 + k) * 1.1,
				0.1 + _hash(seed_v, 40 + k) * 0.7,
				(_hash(seed_v, 50 + k) - 0.5) * 2.0
			)
		)
		var shade: float = _hash(seed_v, 60 + k) * 0.12
		m.sphere(
			at,
			0.6 + _hash(seed_v, 70 + k) * 0.4,
			LEAF.lightened(shade),
			8,
			5,
			Vector3(1.0, 0.75, 1.0)
		)
	root.add_child(_mesh(m))
	return root


## Protest vor der Anlage: Figuren mit Symbol-Schildern, Konzern-Zaun, PR-Pavillon ([ProtestSet]).
static func banners(seed_v: int) -> Node3D:
	return ProtestSet.build(seed_v)


## Ein Affe: Körper, Kopf mit hellem Gesicht, Ohren, Arme, Beine, Schwanz; [param crate] trägt
## eine Kiste vor dem Bauch.
static func monkey(seed_v: int, crate: bool) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Monkey"
	var m: ToonMesh = ToonMesh.new()
	var fur: Color = MONKEY_FUR.lightened((_hash(seed_v, 3) - 0.5) * 0.2)
	m.sphere(Vector3(0.0, 0.5, 0.0), 0.3, fur, 8, 6, Vector3(0.9, 1.1, 0.8))
	m.sphere(Vector3(0.0, 0.92, 0.12), 0.19, fur, 8, 6)
	m.sphere(Vector3(0.0, 0.9, 0.27), 0.12, MONKEY_FACE, 8, 5, Vector3(1.0, 0.9, 0.7))
	m.sphere(Vector3(-0.2, 0.96, 0.1), 0.07, MONKEY_FACE, 6, 4)
	m.sphere(Vector3(0.2, 0.96, 0.1), 0.07, MONKEY_FACE, 6, 4)
	m.sphere(Vector3(-0.05, 0.95, 0.35), 0.025, Color(0.08, 0.06, 0.05), 5, 3)
	m.sphere(Vector3(0.05, 0.95, 0.35), 0.025, Color(0.08, 0.06, 0.05), 5, 3)
	m.tube(Vector3(-0.22, 0.62, 0.0), Vector3(-0.28, 0.42, 0.3), 0.06, 0.05, 6, fur)
	m.tube(Vector3(0.22, 0.62, 0.0), Vector3(0.28, 0.42, 0.3), 0.06, 0.05, 6, fur)
	m.tube(Vector3(-0.14, 0.32, 0.0), Vector3(-0.17, 0.05, 0.14), 0.07, 0.06, 6, fur)
	m.tube(Vector3(0.14, 0.32, 0.0), Vector3(0.17, 0.05, 0.14), 0.07, 0.06, 6, fur)
	var tail: Array[Vector3] = [
		Vector3(0.0, 0.35, -0.22),
		Vector3(0.0, 0.3, -0.5),
		Vector3(0.05, 0.55, -0.72),
		Vector3(0.1, 0.85, -0.7),
		Vector3(0.0, 1.05, -0.55)
	]
	m.path(tail, 0.035, 6, fur.darkened(0.1))
	if crate:
		m.box(Vector3(0.0, 0.5, 0.42), Vector3(0.4, 0.26, 0.3), CRATE)
		m.box(Vector3(0.0, 0.64, 0.42), Vector3(0.42, 0.05, 0.32), CRATE.darkened(0.2))
	root.add_child(_mesh(m))
	return root


## Eine Gruppe Affen mit Kiste vor dem Lager.
static func monkeys(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "MonkeyTroop"
	for k: int in 3:
		var mk: Node3D = monkey(seed_v * 7 + k, k != 1)
		mk.name = "Monkey%d" % k
		var ang: float = TAU * float(k) / 3.0 + _hash(seed_v, k) * 0.8
		mk.position = Vector3(cos(ang), 0.0, sin(ang)) * (1.3 + _hash(seed_v, 5 + k) * 0.6)
		mk.rotation.y = -ang + PI * 0.5
		mk.scale = Vector3.ONE * (1.2 + _hash(seed_v, 9 + k) * 0.3)
		root.add_child(mk)
	return root


## Tiere quer auf der Zufahrt (Modell „Biber“ größer gezeigt; Ersatz aus Klötzen, wenn es fehlt).
static func animals(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "RoadAnimals"
	for k: int in 3:
		var a: Node3D = CrewFigures.animal(CrewPlan.Kind.BEAVER)
		if a == null:
			var m: ToonMesh = ToonMesh.new()
			m.sphere(Vector3(0.0, 0.45, 0.0), 0.5, MONKEY_FUR, 8, 6, Vector3(0.8, 0.7, 1.2))
			a = _mesh(m)
		else:
			a.scale *= 1.7
			CrewFigures.play(a, "idle")
		a.name = "Animal%d" % k
		a.position = Vector3((float(k) - 1.0) * 1.6, 0.0, (_hash(seed_v, k) - 0.5) * 0.8)
		a.rotation.y = PI * 0.5 + (_hash(seed_v, 4 + k) - 0.5) * 0.8
		root.add_child(a)
	return root


## Brand: Flammen-Mesh (Front und Inneres), verkohlte Fläche mit Stümpfen, Rauch, Licht. Die
## Kinder heißen `Flames`, `Char`, `Stumps`, `Smoke*`, `Haze`, `Glow`. [param ground] gibt für
## lokales (x, z) die Höhe über dem Anker.
static func fire(seed_v: int, r_m: float, ground: Callable) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Wildfire"
	var glow: OmniLight3D = OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = Color(1.0, 0.55, 0.2)
	glow.shadow_enabled = false
	root.add_child(glow)
	var smoke: ArrayMesh = FireFx.smoke_only_mesh(14, false)
	for k: int in SMOKE_MAX:
		root.add_child(_fx_node("Smoke%d" % k, smoke, float(k) * 2.1))
	root.add_child(_fx_node("Haze", FireFx.smoke_only_mesh(16, true), 0.7))
	root.add_child(_fx_node("Flames", null, 0.0))
	root.add_child(_fx_node("Char", null, 0.0))
	var st: MeshInstance3D = MeshInstance3D.new()
	st.name = "Stumps"
	st.material_override = ToonMesh.material()
	root.add_child(st)
	resize_fire(root, seed_v, r_m, ground)
	return root


static func _fx_node(node_name: String, mesh: ArrayMesh, yaw: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.y = yaw
	return mi


## Baut Flammen, Brandfläche und Stümpfe für den Radius neu und setzt Rauch und Licht.
static func resize_fire(root: Node3D, seed_v: int, r_m: float, ground: Callable) -> void:
	(root.get_node("Flames") as MeshInstance3D).mesh = FireLayout.flames(seed_v, r_m, ground)
	(root.get_node("Char") as MeshInstance3D).mesh = FireFx.char_mesh(r_m, ground)
	(root.get_node("Stumps") as MeshInstance3D).mesh = FireLayout.stumps(seed_v, r_m, ground)
	var scale_s: float = clampf(0.35 + r_m * 0.07, 0.4, 1.4)
	for k: int in SMOKE_MAX:
		var s: Node3D = root.get_node_or_null("Smoke%d" % k) as Node3D
		if s != null:
			var ang: float = float(k) * 2.1 + 0.5
			s.position = Vector3(cos(ang), 0.0, sin(ang)) * r_m * 0.6
			s.scale = Vector3.ONE * scale_s * (1.0 - 0.18 * float(k))
	var haze: Node3D = root.get_node_or_null("Haze") as Node3D
	if haze != null:
		haze.scale = Vector3.ONE * clampf(0.3 + r_m * 0.09, 0.4, 1.6)
	var glow: OmniLight3D = root.get_node_or_null("Glow") as OmniLight3D
	if glow != null:
		glow.position = Vector3(0.0, 2.5, 0.0)
		glow.omni_range = 8.0 + r_m * 2.6
		glow.set_meta("base", 2.2 + r_m * 0.12)


## Funken eines ausgefallenen Netzes: kleine Teilchen, die aus dem Gehäuse sprühen, dazu ein
## dünner Rauchfaden.
static func sparks() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Sparks"
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "SparkBurst"
	p.amount = 90
	p.lifetime = 0.8
	p.explosiveness = 0.15
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0.0, -9.0, 0.0)
	p.position = Vector3(0.0, 2.4, 0.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.7
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)
	var glow: OmniLight3D = OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = Color(0.7, 0.85, 1.0)
	glow.omni_range = 9.0
	glow.position = Vector3(0.0, 2.6, 0.0)
	glow.shadow_enabled = false
	glow.set_meta("base", 2.5)
	root.add_child(glow)
	var beacon: MeshInstance3D = MeshInstance3D.new()
	beacon.name = "Beacon"
	var sph: SphereMesh = SphereMesh.new()
	sph.radius = 0.28
	sph.height = 0.56
	beacon.mesh = sph
	var bm: StandardMaterial3D = StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.0, 0.25, 0.12)
	beacon.material_override = bm
	beacon.position = Vector3(0.0, 4.4, 0.0)
	var mast: ToonMesh = ToonMesh.new()
	mast.tube(Vector3(0.0, 3.2, 0.0), Vector3(0.0, 4.2, 0.0), 0.05, 0.05, 6, POLE)
	mast.box(Vector3(0.0, 4.2, 0.0), Vector3(0.3, 0.08, 0.3), POLE)
	var mast_node: MeshInstance3D = _mesh(mast)
	mast_node.name = "Mast"
	root.add_child(mast_node)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beacon)
	return root


## Schwebender Hinweis-Pfeil über einer behebbaren Störung (wie beim Umweltprüfer).
static func marker() -> MeshInstance3D:
	var prism: PrismMesh = PrismMesh.new()
	prism.size = Vector3(0.45, 0.5, 0.12)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Marker"
	mi.mesh = prism
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = MARKER_COLOR
	mi.material_override = mat
	mi.rotation = Vector3(PI, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
