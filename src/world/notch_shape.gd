class_name NotchShape
extends RefCounted
## Fällkerbe am Stamm (Änderungslog 2026-11-30, „Treffer-Effekte“): statt eines hellen Keils,
## der aus der Rinde ragte und aus 1–2 m wie ein Kasten aussah, eine flache V-Kerbe, die der
## sichtbaren Rinde folgt: dunkle Öffnung (Schatten im Schnitt), unten ein schmaler Rand aus
## hellem Splintholz (die waagerechte Schnittfläche), oben eine feine helle Kante. Breite, Höhe
## und Splintholz-Rand wachsen mit dem Fortschritt; die Kerbe sitzt auf der Seite des Treffers.
##
## Die Rinde ist das Nah-Modell selbst: Je Mesh wird einmal ein Radius-Profil (Winkel × Höhe)
## per Strahl gegen die Dreiecke des unteren Stamms abgetastet ([method radius_at]) und
## gecacht; danach kostet eine Kerbe nur das Neubauen von ein paar Dutzend Dreiecken.

## Profil-Raster: Winkel rund um den Stamm und Höhen (m im Mesh) bis [constant PROFILE_TOP].
const PROFILE_ANGLES: int = 32
const PROFILE_HEIGHTS: int = 10
const PROFILE_TOP: float = 2.7
## Abstand der Kerbe vor der Rinde (m), damit sie nicht flackert.
const LIFT: float = 0.012
## Spalten über die Breite der Kerbe.
const COLUMNS: int = 9
## Unbeleuchtet (das grünliche Waldlicht färbte die Schnittflächen grau), daher gedämpft.
const COLOR_DARK: Color = Color(0.11, 0.065, 0.04)
const COLOR_SAP: Color = Color(0.66, 0.5, 0.31)
const COLOR_EDGE: Color = Color(0.5, 0.36, 0.22)

static var _profiles: Dictionary[Mesh, PackedFloat32Array] = {}
static var _material: StandardMaterial3D = null


## Gemeinsames Material: Vertex-Farbe, unbeleuchtet, beidseitig, mit Nebel wie der Wald.
static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material


## Kerben-Mesh im Raum des Baum-Fußes (wie die Instanz mit [param tree_basis]): Mitte in
## Richtung [param toward] (waagerecht, zum Schlagenden), Unterkante auf [param height],
## [param progress] 0..1; [param fallback_radius], falls das Mesh keine Rinde liefert.
static func build(
	mesh: Mesh,
	tree_basis: Basis,
	toward: Vector3,
	height: float,
	progress: float,
	fallback_radius: float
) -> ArrayMesh:
	var dir: Vector3 = Vector3(toward.x, 0.0, toward.z)
	dir = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.BACK
	var p: float = clampf(progress, 0.0, 1.0)
	var r_mid: float = surface_radius(mesh, tree_basis, dir, height, fallback_radius)
	var half: float = deg_to_rad(lerpf(16.0, 46.0, p))
	var tall: float = clampf(r_mid * lerpf(0.35, 0.8, p), 0.05, 0.55)
	var sap: float = lerpf(0.12, 0.3, p)
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: Array[Vector3] = []
	for i: int in COLUMNS:
		var u: float = float(i) / float(COLUMNS - 1) * 2.0 - 1.0
		var d: Vector3 = dir.rotated(Vector3.UP, u * half)
		# Augenform: in der Mitte am höchsten, zu den Seiten läuft die Kerbe aus.
		var h: float = tall * (1.0 - u * u)
		var rows: PackedFloat32Array = [0.0, h * sap, h * 0.9, h]
		var col: Array[Vector3] = []
		for y: float in rows:
			var r: float = surface_radius(mesh, tree_basis, d, height + y, fallback_radius)
			col.append(d * (r + LIFT) + Vector3.UP * (height + y))
		if not prev.is_empty():
			var colors: Array[Color] = [COLOR_SAP, COLOR_DARK, COLOR_EDGE]
			for k: int in 3:
				_quad(st, prev[k], col[k], col[k + 1], prev[k + 1], colors[k])
		prev = col
	st.generate_normals()
	var out: ArrayMesh = st.commit()
	out.surface_set_material(0, material())
	return out


## Abstand der sichtbaren Rinde von der Stammachse (m) in Richtung [param dir] auf Höhe
## [param height] über dem Fuß, für ein Modell [param mesh] mit [param tree_basis].
static func surface_radius(
	mesh: Mesh, tree_basis: Basis, dir: Vector3, height: float, fallback_radius: float
) -> float:
	if mesh == null:
		return fallback_radius
	var sx: float = tree_basis.x.length()
	var sy: float = tree_basis.y.length()
	if sx < 1e-6 or sy < 1e-6:
		return fallback_radius
	var local_dir: Vector3 = tree_basis.orthonormalized().inverse() * dir
	var r: float = radius_at(mesh, atan2(local_dir.x, local_dir.z), height / sy)
	return r * sx if r > 0.0 else fallback_radius


## Radius des Modells (Mesh-Raum) bei Winkel [param angle] (rad, um Y, 0 = +Z) und Höhe
## [param y]; 0 ohne Treffer. Bilinear aus dem gecachten Profil.
static func radius_at(mesh: Mesh, angle: float, y: float) -> float:
	var prof: PackedFloat32Array = _profile(mesh)
	var a: float = fposmod(angle, TAU) / TAU * PROFILE_ANGLES
	var h: float = clampf(y / PROFILE_TOP * (PROFILE_HEIGHTS - 1), 0.0, PROFILE_HEIGHTS - 1.0)
	var a0: int = floori(a) % PROFILE_ANGLES
	var a1: int = (a0 + 1) % PROFILE_ANGLES
	var h0: int = mini(floori(h), PROFILE_HEIGHTS - 2)
	var fa: float = a - floorf(a)
	var fh: float = h - h0
	var v00: float = prof[h0 * PROFILE_ANGLES + a0]
	var v01: float = prof[h0 * PROFILE_ANGLES + a1]
	var v10: float = prof[(h0 + 1) * PROFILE_ANGLES + a0]
	var v11: float = prof[(h0 + 1) * PROFILE_ANGLES + a1]
	if v00 <= 0.0 or v01 <= 0.0 or v10 <= 0.0 or v11 <= 0.0:
		return maxf(maxf(v00, v01), maxf(v10, v11))
	return lerpf(lerpf(v00, v01, fa), lerpf(v10, v11, fa), fh)


## Radius-Profil eines Modells: je Höhe und Winkel ein waagerechter Strahl von außen zur
## Achse, erster Treffer auf einem Dreieck des unteren Stamms.
static func _profile(mesh: Mesh) -> PackedFloat32Array:
	if _profiles.has(mesh):
		return _profiles[mesh]
	var faces: PackedVector3Array = mesh.get_faces()
	var lows: PackedVector3Array = []
	for i: int in range(0, faces.size() - 2, 3):
		var lo: float = minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y))
		if lo <= PROFILE_TOP + 0.1:
			lows.append_array([faces[i], faces[i + 1], faces[i + 2]])
	var prof: PackedFloat32Array = []
	prof.resize(PROFILE_ANGLES * PROFILE_HEIGHTS)
	for hi: int in PROFILE_HEIGHTS:
		var y: float = PROFILE_TOP * hi / (PROFILE_HEIGHTS - 1.0)
		# Nur Dreiecke, die diese Höhe schneiden.
		var band: PackedVector3Array = []
		for i: int in range(0, lows.size() - 2, 3):
			var lo: float = minf(lows[i].y, minf(lows[i + 1].y, lows[i + 2].y))
			var top: float = maxf(lows[i].y, maxf(lows[i + 1].y, lows[i + 2].y))
			if lo <= y and top >= y:
				band.append_array([lows[i], lows[i + 1], lows[i + 2]])
		for ai: int in PROFILE_ANGLES:
			var ang: float = TAU * ai / PROFILE_ANGLES
			var d: Vector3 = Vector3(sin(ang), 0.0, cos(ang))
			var from: Vector3 = d * 20.0 + Vector3.UP * y
			var best: float = INF
			for i: int in range(0, band.size() - 2, 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(
					from, -d, band[i], band[i + 1], band[i + 2]
				)
				if hit != null:
					best = minf(best, from.distance_to(hit as Vector3))
			prof[hi * PROFILE_ANGLES + ai] = 20.0 - best if best < 20.0 else 0.0
	_profiles[mesh] = prof
	return prof


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color
) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		st.set_color(col)
		st.add_vertex(v)
