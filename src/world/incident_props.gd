class_name IncidentProps
extends RefCounted
## Bausteine der Störungs-Darstellung (M6 Teil 2, [IncidentView]): umgestürzter Baum, Transparente
## mit Absperrung (gesichtslos, wie die Blockade: Ton-Regel „keine Figuren“), Affen mit Kiste, Tiere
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
## Flammen-Gruppen und Rauchsäulen je Brand: Obergrenzen (Budget).
const FLAMES_MAX: int = 18
const SMOKE_MAX: int = 3
## Ein Brand bekommt je so viele Meter Radius eine Flammengruppe.
const FLAME_PER_M: float = 0.75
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


## Transparente, Absperrgitter und Hütchen vor der Anlage (gesichtslos). Kinder `Cloth0..2` pendeln.
static func banners(seed_v: int) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ProtestSet"
	var m: ToonMesh = ToonMesh.new()
	for k: int in 4:
		var x: float = (float(k) - 1.5) * 2.2
		for s: int in 5:
			var col: Color = Color(0.95, 0.28, 0.22) if s % 2 == 0 else Color(0.97, 0.95, 0.9)
			m.box(Vector3(x - 0.8 + float(s) * 0.4, 0.8, 0.0), Vector3(0.4, 0.28, 0.1), col)
		m.box(Vector3(x - 0.95, 0.42, 0.0), Vector3(0.09, 0.84, 0.45), POLE)
		m.box(Vector3(x + 0.95, 0.42, 0.0), Vector3(0.09, 0.84, 0.45), POLE)
	for k: int in 5:
		var cx: float = (float(k) - 2.0) * 1.9 + (_hash(seed_v, k) - 0.5) * 0.5
		var cz: float = 1.6 + _hash(seed_v, 8 + k) * 0.9
		m.prism(
			[
				Vector3(cx - 0.17, 0.0, cz - 0.17),
				Vector3(cx + 0.17, 0.0, cz - 0.17),
				Vector3(cx + 0.17, 0.0, cz + 0.17),
				Vector3(cx - 0.17, 0.0, cz + 0.17)
			],
			Vector3(0.0, 0.62, 0.0),
			0.3,
			Color(1.0, 0.5, 0.15)
		)
	root.add_child(_mesh(m))
	var colors: Array[Color] = [
		Color(0.95, 0.85, 0.3), Color(0.35, 0.65, 0.4), Color(0.9, 0.9, 0.86)
	]
	for k: int in 3:
		var pole: Node3D = Node3D.new()
		pole.name = "Cloth%d" % k
		pole.position = Vector3((float(k) - 1.0) * 3.2, 0.0, 2.4 + float(k % 2) * 0.8)
		var bm: ToonMesh = ToonMesh.new()
		bm.tube(Vector3(0.0, 0.0, 0.0), Vector3(0.0, 3.1, 0.0), 0.04, 0.04, 6, POLE)
		bm.box(Vector3(0.0, 2.55, 0.0), Vector3(1.9, 0.95, 0.04), colors[k])
		bm.box(Vector3(0.0, 2.55, 0.03), Vector3(1.9, 0.12, 0.02), colors[k].darkened(0.4))
		bm.box(Vector3(0.0, 2.25, 0.03), Vector3(1.4, 0.1, 0.02), colors[k].darkened(0.3))
		pole.add_child(_mesh(bm))
		pole.rotation.y = (float(k) - 1.0) * 0.18
		root.add_child(pole)
	return root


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
		mk.position = Vector3(cos(ang), 0.0, sin(ang)) * (0.9 + _hash(seed_v, 5 + k) * 0.5)
		mk.rotation.y = -ang + PI * 0.5
		mk.scale = Vector3.ONE * (0.85 + _hash(seed_v, 9 + k) * 0.35)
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


## Brand: [param flames] Flammengruppen im Kreis (Radius [param r_m]), Rauchsäulen, Licht. Die
## Kinder heißen `Flame*`, `Smoke*`, `Glow`.
static func fire(seed_v: int, r_m: float) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Wildfire"
	var glow: OmniLight3D = OmniLight3D.new()
	glow.name = "Glow"
	glow.light_color = Color(1.0, 0.55, 0.2)
	glow.shadow_enabled = false
	root.add_child(glow)
	var smoke: ArrayMesh = FireFx.smoke_mesh()
	for k: int in SMOKE_MAX:
		var s: MeshInstance3D = MeshInstance3D.new()
		s.name = "Smoke%d" % k
		s.mesh = smoke
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.rotation.y = float(k) * 2.1
		root.add_child(s)
	resize_fire(root, seed_v, r_m)
	return root


## Passt Zahl, Lage und Größe der Flammen sowie Rauch und Licht an den Radius an.
static func resize_fire(root: Node3D, seed_v: int, r_m: float) -> void:
	var want: int = clampi(ceili(r_m * FLAME_PER_M), 2, FLAMES_MAX)
	var flame_mesh: ArrayMesh = FireFx.flame_mesh()
	var have: Array[Node] = []
	for c: Node in root.get_children():
		if c.name.begins_with("Flame"):
			have.append(c)
	for k: int in range(have.size(), want):
		var f: MeshInstance3D = MeshInstance3D.new()
		f.name = "Flame%d" % k
		f.mesh = flame_mesh
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(f)
		have.append(f)
	for k: int in have.size():
		var f: Node3D = have[k] as Node3D
		f.visible = k < want
		var ang: float = _hash(seed_v, k) * TAU
		var rr: float = sqrt(_hash(seed_v, 100 + k)) * r_m * 0.9
		f.position = Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
		f.scale = Vector3.ONE * (1.0 + _hash(seed_v, 200 + k) * 1.4 + minf(r_m * 0.06, 1.2))
		f.rotation.y = _hash(seed_v, 300 + k) * TAU
	var scale_s: float = clampf(0.35 + r_m * 0.07, 0.4, 1.4)
	for k: int in SMOKE_MAX:
		var s: Node3D = root.get_node_or_null("Smoke%d" % k) as Node3D
		if s != null:
			var ang: float = float(k) * 2.1 + 0.5
			s.position = Vector3(cos(ang), 0.0, sin(ang)) * r_m * 0.35
			s.scale = Vector3.ONE * scale_s * (1.0 - 0.18 * float(k))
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
