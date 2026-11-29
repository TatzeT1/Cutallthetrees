class_name CockpitFrames
extends RefCounted
## Platzhalter-Rahmen je Ego-Standort (M3 Teil A): Werkzeug, Harvester-Kabine,
## Hubsteiger-Gondel, Hubschrauber-Kanzel, Kleinflugzeug, Frachtflugzeug-Heckrampe,
## Ballonkorb, Kapsel-Bullauge und Stations-Kuppel.
##
## Regeln: dezent (gedeckte Farben, dünne Streben), die Bildmitte bleibt frei; der Rahmen
## sitzt am Rand des Blickfelds bei der Grundneigung des Standorts. Koordinaten in Metern
## relativ zum Auge (−Z = vorn, +Y = oben), gebaut für die Nahebene
## [constant VantagePoint.FRAME_BASE_NEAR]; das Rig skaliert sie mit
## [method VantagePoint.frame_scale]. Kein Schattenwurf, kein Nebel. Echte Modelle: M5.

const GRAPHITE: Color = Color(0.19, 0.2, 0.22)
const PANEL: Color = Color(0.13, 0.14, 0.15)
const OCHRE: Color = Color(0.82, 0.6, 0.2)
const ORANGE: Color = Color(0.86, 0.48, 0.2)
const SLATE: Color = Color(0.2, 0.25, 0.3)
const OFFWHITE: Color = Color(0.83, 0.84, 0.81)
const OLIVE: Color = Color(0.34, 0.36, 0.31)
const WICKER: Color = Color(0.56, 0.4, 0.22)
const ROPE: Color = Color(0.78, 0.72, 0.58)
const ENVELOPE: Color = Color(0.86, 0.5, 0.38)
const ENVELOPE_LIGHT: Color = Color(0.93, 0.86, 0.74)
const SOLAR: Color = Color(0.2, 0.3, 0.46)
const HAZARD: Color = Color(0.78, 0.66, 0.24)
const CAPSULE_SHELL: Color = Color(0.26, 0.28, 0.32)
const STATION_SHELL: Color = Color(0.78, 0.8, 0.83)
## Teile aus dem Ultimate Space Kit (Quaternius, CC0, docs/CREDITS.md): Rollen der
## Asset-Schicht (data/asset_map.json).
const SPACE_SOLAR: String = "station_solar"
const SPACE_ANTENNA: String = "station_antenna"


## Baut den Rahmen [param frame] (ein Node3D mit Teilen). [constant VantagePoint.Frame.TOOL]
## liefert das Werkzeug ([HeldTool]), das das Rig an die Kamera hängt.
static func build(frame: VantagePoint.Frame) -> Node3D:
	match frame:
		VantagePoint.Frame.TOOL:
			return _tool()
		VantagePoint.Frame.CABIN:
			return _cabin()
		VantagePoint.Frame.PLATFORM:
			return _platform()
		VantagePoint.Frame.HELICOPTER:
			return _helicopter()
		VantagePoint.Frame.PLANE:
			return _plane()
		VantagePoint.Frame.CARGO:
			return _cargo()
		VantagePoint.Frame.BALLOON:
			return _balloon()
		VantagePoint.Frame.CAPSULE:
			return _capsule()
		_:
			return _station()


## Werkzeug unten rechts im Bild (hängt an der Kamera): [HeldTool] mit den Modellen aus
## [ToolModels] (M3 Teil C).
static func _tool() -> Node3D:
	return HeldTool.new()


## Harvester-Kabine: schlanke Säulen, Dach, flaches Armaturenbrett, Fahrgestell darunter
## (endet knapp vor der Kabine, damit es nur den unteren Bildrand streift).
static func _cabin() -> Node3D:
	var r: Node3D = _root("Cabin")
	var w: float = 1.0
	var front: float = -0.95
	var back: float = 0.9
	for x: float in [-w, w]:
		for z: float in [front, back]:
			box(r, Vector3(0.07, 1.7, 0.07), Vector3(x, -0.22, z), OCHRE)
	box(r, Vector3(2.2, 0.08, 2.05), Vector3(0.0, 0.62, -0.02), OCHRE)
	box(r, Vector3(2.0, 0.3, 0.4), Vector3(0.0, -0.86, front + 0.2), PANEL)
	box(r, Vector3(2.1, 0.05, 0.05), Vector3(0.0, -0.64, front), OCHRE)
	box(r, Vector3(2.1, 0.1, 2.0), Vector3(0.0, -1.05, 0.0), PANEL)
	box(r, Vector3(2.8, 2.4, 6.0), Vector3(0.0, -2.3, 1.7), OCHRE.darkened(0.15))
	return r


## Hubsteiger-Gondel: Geländer (oben knapp am unteren Bildrand), Pfosten, Bedienpult und
## der Ausleger, der schräg nach hinten unten führt.
static func _platform() -> Node3D:
	var r: Node3D = _root("Platform")
	var hx: float = 0.75
	var hz: float = 0.62
	for y: float in [-0.62, -1.1]:
		box(r, Vector3(hx * 2.0, 0.04, 0.04), Vector3(0.0, y, -hz), ORANGE)
		box(r, Vector3(hx * 2.0, 0.04, 0.04), Vector3(0.0, y, hz), ORANGE)
		box(r, Vector3(0.04, 0.04, hz * 2.0), Vector3(-hx, y, 0.0), ORANGE)
		box(r, Vector3(0.04, 0.04, hz * 2.0), Vector3(hx, y, 0.0), ORANGE)
	for x: float in [-hx, hx]:
		for z: float in [-hz, hz]:
			box(r, Vector3(0.05, 1.1, 0.05), Vector3(x, -1.15, z), ORANGE)
	box(r, Vector3(hx * 2.0, 0.06, hz * 2.0), Vector3(0.0, -1.72, 0.0), GRAPHITE)
	box(r, Vector3(0.28, 0.2, 0.16), Vector3(0.5, -0.72, -0.48), PANEL)
	strut(r, Vector3(0.0, -1.9, 0.5), Vector3(0.0, -40.0, 34.0), 0.28, ORANGE.darkened(0.1))
	return r


## Hubschrauber-Kanzel: gebogene Seitenstreben, Dachholm, Kufen unten.
static func _helicopter() -> Node3D:
	var r: Node3D = _root("Helicopter")
	for sx: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = [
			Vector3(0.62 * sx, -0.85, -0.7),
			Vector3(0.68 * sx, -0.25, -0.8),
			Vector3(0.6 * sx, 0.25, -0.62),
			Vector3(0.42 * sx, 0.52, -0.2),
		]
		polyline(r, pts, 0.016, SLATE)
		strut(r, Vector3(1.05 * sx, -1.75, -1.1), Vector3(1.05 * sx, -1.75, 1.4), 0.05, GRAPHITE)
		strut(r, Vector3(1.05 * sx, -1.75, -0.5), Vector3(0.6 * sx, -1.2, -0.4), 0.035, GRAPHITE)
		strut(r, Vector3(1.05 * sx, -1.75, 0.8), Vector3(0.6 * sx, -1.2, 0.7), 0.035, GRAPHITE)
	strut(r, Vector3(-0.42, 0.52, -0.2), Vector3(0.42, 0.52, -0.2), 0.03, SLATE)
	box(r, Vector3(1.3, 0.12, 0.3), Vector3(0.0, -0.95, -0.6), PANEL)
	box(r, Vector3(1.6, 0.06, 1.6), Vector3(0.0, -1.25, 0.1), GRAPHITE)
	return r


## Kleinflugzeug (Hochdecker): Frontscheiben-Holme, Blendschutz, Tragfläche oben,
## schräge Flügelstreben links und rechts.
static func _plane() -> Node3D:
	var r: Node3D = _root("Plane")
	for sx: float in [-1.0, 1.0]:
		strut(r, Vector3(0.56 * sx, -0.66, -0.72), Vector3(0.46 * sx, 0.36, -0.42), 0.022, OFFWHITE)
		box(r, Vector3(5.6, 0.1, 1.3), Vector3(3.4 * sx, 0.6, 0.0), OFFWHITE)
		strut(r, Vector3(0.95 * sx, -1.0, 0.05), Vector3(3.6 * sx, 0.55, -0.05), 0.04, OFFWHITE)
	box(r, Vector3(1.4, 0.06, 1.3), Vector3(0.0, 0.62, 0.0), OFFWHITE.darkened(0.1))
	box(r, Vector3(1.2, 0.08, 0.26), Vector3(0.0, -0.7, -0.64), PANEL)
	return r


## Frachtflugzeug, Blick aus der offenen Heckrampe: Seitenwände mit Spanten, flache
## Decke als schmales Band oben, Rampenkante mit gedecktem Warnstreifen ganz unten.
static func _cargo() -> Node3D:
	var r: Node3D = _root("Cargo")
	var hx: float = 1.55
	var edge: float = -1.75
	for sx: float in [-1.0, 1.0]:
		box(r, Vector3(0.05, 1.9, 4.0), Vector3(hx * sx, -0.7, edge + 2.0), OLIVE)
		box(r, Vector3(0.12, 1.9, 0.12), Vector3(hx * sx, -0.7, edge), GRAPHITE)
		for k: int in 3:
			var z: float = edge + 0.9 + 1.0 * k
			box(r, Vector3(0.1, 1.9, 0.08), Vector3((hx - 0.04) * sx, -0.7, z), GRAPHITE)
	box(r, Vector3(hx * 2.0, 0.06, 4.0), Vector3(0.0, 0.26, edge + 2.0), OLIVE.darkened(0.1))
	box(r, Vector3(hx * 2.0 + 0.1, 0.12, 0.12), Vector3(0.0, 0.22, edge), GRAPHITE)
	box(r, Vector3(hx * 2.0, 0.06, 4.0), Vector3(0.0, -1.66, edge + 2.0), GRAPHITE)
	box(r, Vector3(hx * 2.0, 0.07, 0.1), Vector3(0.0, -1.62, edge + 0.05), HAZARD)
	return r


## Ballonkorb: Korbrand am unteren Bildrand, Seile zum Brennerring, Hülle darüber.
static func _balloon() -> Node3D:
	var r: Node3D = _root("Balloon")
	var h: float = 0.8
	var rim_y: float = -0.78
	box(r, Vector3(h * 2.0, 0.09, 0.09), Vector3(0.0, rim_y, -h), WICKER)
	box(r, Vector3(h * 2.0, 0.09, 0.09), Vector3(0.0, rim_y, h), WICKER)
	box(r, Vector3(0.09, 0.09, h * 2.0), Vector3(-h, rim_y, 0.0), WICKER)
	box(r, Vector3(0.09, 0.09, h * 2.0), Vector3(h, rim_y, 0.0), WICKER)
	box(r, Vector3(h * 2.0, 0.9, h * 2.0), Vector3(0.0, rim_y - 0.5, 0.0), WICKER.darkened(0.25))
	var ring_y: float = 2.4
	for x: float in [-h, h]:
		for z: float in [-h, h]:
			strut(r, Vector3(x, rim_y, z), Vector3(x * 0.45, ring_y, z * 0.45), 0.012, ROPE)
	var ring: MeshInstance3D = torus(r, 0.32, 0.38, Vector3(0.0, ring_y, 0.0), GRAPHITE)
	ring.name = "BurnerRing"
	var env: MeshInstance3D = sphere(r, 7.5, Vector3(0.0, ring_y + 8.0, 0.0), ENVELOPE)
	env.name = "Envelope"
	var band: MeshInstance3D = torus(r, 7.2, 7.7, Vector3(0.0, ring_y + 7.0, 0.0), ENVELOPE_LIGHT)
	band.name = "EnvelopeBand"
	return r


## Suborbital-Kapsel: rundes Bullauge in Blickrichtung der Grundneigung. Die Platte mit
## Loch deckt nur die Bildecken ab (Innenradius knapp unter der halben Bildbreite bei 16:9),
## dazu ein heller Ring mit Schrauben und ein schmales Instrumentenband unten.
static func _capsule() -> Node3D:
	var r: Node3D = _root("Capsule")
	var pivot: Node3D = Node3D.new()
	pivot.name = "Window"
	pivot.rotation = Vector3(deg_to_rad(-27.0), 0.0, 0.0)
	r.add_child(pivot)
	var dist: float = 0.6
	var r_in: float = 0.5
	var plate: MeshInstance3D = _add(
		pivot, window_plate(r_in, 2.5, 48), Vector3(0.0, 0.0, -dist), CAPSULE_SHELL
	)
	plate.name = "Plate"
	var rim: MeshInstance3D = torus(pivot, r_in, r_in + 0.035, Vector3(0.0, 0.0, -dist), OFFWHITE)
	rim.name = "Rim"
	rim.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	for k: int in 12:
		var a: float = TAU * float(k) / 12.0
		var bolt: Vector3 = Vector3(cos(a), sin(a), 0.0) * (r_in + 0.06)
		sphere(pivot, 0.012, bolt + Vector3(0.0, 0.0, -dist + 0.01), GRAPHITE)
	return r


## Orbitalstation: achteckiges Kuppelfenster nach unten geneigt (deckt nur die Bildecken),
## draußen ein Solarflügel und eine Antenne aus dem Space-Kit (Quaternius, CC0) am Rand
## des Blickfelds; beim Umsehen kommen sie ganz ins Bild.
static func _station() -> Node3D:
	var r: Node3D = _root("Station")
	var pivot: Node3D = Node3D.new()
	pivot.name = "Window"
	pivot.rotation = Vector3(deg_to_rad(-32.0), 0.0, 0.0)
	r.add_child(pivot)
	var dist: float = 0.6
	var r_in: float = 0.48
	var plate: MeshInstance3D = _add(
		pivot, window_plate(r_in, 2.5, 8), Vector3(0.0, 0.0, -dist), STATION_SHELL
	)
	plate.name = "Plate"
	for k: int in 8:
		var a0: float = TAU * float(k) / 8.0
		var a1: float = TAU * float(k + 1) / 8.0
		var c: float = r_in / cos(PI / 8.0)
		var p0: Vector3 = Vector3(cos(a0), sin(a0), 0.0) * c + Vector3(0.0, 0.0, -dist + 0.005)
		var p1: Vector3 = Vector3(cos(a1), sin(a1), 0.0) * c + Vector3(0.0, 0.0, -dist + 0.005)
		strut(pivot, p0, p1, 0.012, OFFWHITE)
	_model(r, SPACE_SOLAR, Vector3(4.6, -2.6, -6.5), Vector3(0.0, -25.0, 10.0), 0.7)
	_model(r, SPACE_ANTENNA, Vector3(-3.4, -4.4, -4.6), Vector3(0.0, 0.0, -12.0), 0.4)
	return r


## Hängt das Modell der Rolle [param role_name] ([AssetMap], glTF-Szene) an
## [param parent]; fehlt es, bleibt der Rahmen ohne das Teil (das Rig funktioniert weiter).
static func _model(
	parent: Node3D, role_name: String, pos: Vector3, rot_deg: Vector3, scale_factor: float
) -> Node3D:
	var role: AssetMap.Role = AssetMap.shared().role(role_name)
	var path: String = role.model if role != null else ""
	var packed: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("CockpitFrames: Modell fehlt: %s" % path)
		return null
	var n: Node3D = packed.instantiate() as Node3D
	if n == null:
		return null
	n.name = path.get_file().get_basename()
	n.position = pos
	n.rotation = Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	n.scale = Vector3.ONE * scale_factor
	for mi: Node in n.find_children("*", "GeometryInstance3D", true, false):
		(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


static func _root(node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	return n


## Quader mit Mittelpunkt [param pos].
static func box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _add(parent, mesh, pos, color)


## Zylindrische Strebe von [param a] nach [param b].
static func strut(
	parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color
) -> MeshInstance3D:
	var mesh: CylinderMesh = CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = maxf(a.distance_to(b), 1e-3)
	mesh.radial_segments = 8
	mesh.rings = 1
	var inst: MeshInstance3D = _add(parent, mesh, (a + b) * 0.5, color)
	var up: Vector3 = (b - a).normalized()
	if up.length_squared() > 0.5:
		var ref: Vector3 = Vector3.FORWARD if absf(up.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var x: Vector3 = up.cross(ref).normalized()
		var z: Vector3 = x.cross(up).normalized()
		inst.basis = Basis(x, up, z)
	return inst


## Mehrere Streben entlang der Punkte.
static func polyline(parent: Node3D, pts: Array[Vector3], radius: float, color: Color) -> void:
	for i: int in pts.size() - 1:
		strut(parent, pts[i], pts[i + 1], radius, color)


## Ring (liegend, Achse = Y) mit Innen- und Außenradius.
static func torus(
	parent: Node3D, inner: float, outer: float, pos: Vector3, color: Color
) -> MeshInstance3D:
	var mesh: TorusMesh = TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 32
	mesh.ring_segments = 8
	return _add(parent, mesh, pos, color)


static func sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	return _add(parent, mesh, pos, color)


## Flache Platte (Ebene z = 0, Normale +Z) mit Loch: außen ein Quadrat der halben
## Kantenlänge [param half], innen ein regelmäßiges Vieleck mit [param segments] Ecken und
## dem Inkreis-Radius [param r_in] (bei vielen Ecken praktisch ein Kreis).
static func window_plate(r_in: float, half: float, segments: int) -> ArrayMesh:
	var n: int = maxi(segments, 3)
	var circum: float = r_in / cos(PI / float(n))
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var i0: Vector3 = Vector3(cos(a0), sin(a0), 0.0) * circum
		var i1: Vector3 = Vector3(cos(a1), sin(a1), 0.0) * circum
		var o0: Vector3 = _to_square(a0, half)
		var o1: Vector3 = _to_square(a1, half)
		verts.append_array(PackedVector3Array([i0, o0, o1, i0, o1, i1]))
	for _k: int in verts.size():
		normals.append(Vector3.BACK)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Punkt auf dem Rand eines Quadrats (halbe Kantenlänge [param half]) in Richtung [param a].
static func _to_square(a: float, half: float) -> Vector3:
	var d: Vector2 = Vector2(cos(a), sin(a))
	var k: float = half / maxf(absf(d.x), absf(d.y))
	return Vector3(d.x * k, d.y * k, 0.0)


static func _add(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	mat.metallic_specular = 0.15
	mat.disable_fog = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = mat
	inst.position = pos
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst
