class_name ToolModels
extends RefCounted
## Werkzeuge für die Hand (M3 Teil C) im Low-Poly-Stil der Quaternius-Pakete: kräftige
## Formen, flache Schattierung, wenige satte Farben. Die Pakete enthalten keine Axt (auch
## das Medieval-Kit nicht, siehe docs/CREDITS.md), deshalb prozedural als Vertex-Farben-Mesh.
##
## Eine Stufe je Klick-Werkzeug aus balance.json (Plan 2.2):
## 0 Stumpfe Axt: matter, schartiger Kopf, Griff mit Klebeband geflickt (der Kopf wackelt,
##   siehe [HeldTool]) · 1 Rostige Axt · 2 Stahlaxt: blanker Kopf, rot lackierter Griff ·
## 3 Motorsäge: orangefarbenes Gehäuse, Schwert mit Kette.
##
## Koordinaten (m): Griff entlang +Y (Fuß bei y ≈ −0,33), Schneide zeigt nach +X, Dicke
## entlang Z. Der Kopf ist ein eigenes Mesh ([method axe_head]), damit er wackeln kann.

const WOOD: Color = Color(0.66, 0.42, 0.22)
const WOOD_DARK: Color = Color(0.47, 0.28, 0.15)
const TAPE: Color = Color(0.78, 0.78, 0.74)
const STEEL_DULL: Color = Color(0.5, 0.5, 0.5)
const STEEL_RUST: Color = Color(0.62, 0.36, 0.2)
const RUST_SPOT: Color = Color(0.48, 0.24, 0.13)
const STEEL: Color = Color(0.72, 0.78, 0.84)
const EDGE_BRIGHT: Color = Color(0.93, 0.95, 0.97)
const PAINT_RED: Color = Color(0.82, 0.2, 0.16)
const GRIP_BLACK: Color = Color(0.13, 0.13, 0.14)
const SAW_ORANGE: Color = Color(0.96, 0.52, 0.12)
const SAW_DARK: Color = Color(0.17, 0.18, 0.2)
const SAW_BAR: Color = Color(0.62, 0.65, 0.68)
## Höhe des Kopfes am Griff (m).
const HEAD_Y: float = 0.25
const LEVELS: int = 4


## Material für alle Werkzeuge (Vertex-Farben, kein Nebel, keine Schatten).
static func material() -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.55
	mat.metallic_specular = 0.45
	mat.disable_fog = true
	# Wie ein Viewmodel: kein Baumschatten auf dem Werkzeug (sonst im Wald fast schwarz).
	mat.disable_receive_shadows = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## true, wenn die Stufe eine Motorsäge ist (sonst Axt).
static func is_saw(level: int) -> bool:
	return clampi(level, 0, LEVELS - 1) == LEVELS - 1


## Griff der Axt für [param level] (0..2).
static func axe_handle(level: int) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var l: int = clampi(level, 0, 2)
	var wood: Color = WOOD if l < 2 else PAINT_RED
	# Leicht geschwungener Stiel aus Segmenten, unten mit Knauf.
	var pts: Array[Vector3] = []
	for i: int in 7:
		var u: float = float(i) / 6.0
		pts.append(Vector3(sin(u * PI) * 0.012 - u * 0.008, lerpf(-0.33, HEAD_Y + 0.05, u), 0.0))
	for i: int in pts.size() - 1:
		var r0: float = lerpf(0.021, 0.017, float(i) / 6.0)
		var r1: float = lerpf(0.021, 0.017, float(i + 1) / 6.0)
		_tube(st, pts[i], pts[i + 1], r0, r1, 7, wood if i % 2 == 0 else wood.darkened(0.04))
	_tube(st, pts[0] + Vector3(0, -0.025, 0), pts[0], 0.028, 0.024, 7, WOOD_DARK)
	match l:
		0:
			# Geflickt: Klebeband in der Mitte, schief gewickelt.
			_tube(st, Vector3(0.008, 0.0, 0.0), Vector3(0.011, 0.06, 0.0), 0.024, 0.024, 7, TAPE)
		2:
			_tube(st, pts[0], pts[0] + Vector3(0.002, 0.16, 0.0), 0.025, 0.023, 7, GRIP_BLACK)
		_:
			pass
	return _commit(st)


## Kopf der Axt für [param level] (0..2), Ursprung im Auge (auf dem Griff bei
## [constant HEAD_Y]).
static func axe_head(level: int) -> ArrayMesh:
	var st: SurfaceTool = _begin()
	var l: int = clampi(level, 0, 2)
	var body: Color = [STEEL_DULL, STEEL_RUST, STEEL][l]
	var edge: Color = [STEEL_DULL.lightened(0.15), STEEL_RUST.lightened(0.25), EDGE_BRIGHT][l]
	# Auge (um den Griff) und Nacken.
	_box(st, Vector3(-0.005, 0.0, 0.0), Vector3(0.075, 0.085, 0.05), body.darkened(0.08))
	_box(st, Vector3(-0.055, 0.0, 0.0), Vector3(0.035, 0.07, 0.044), body.darkened(0.15))
	# Blatt: verjüngt sich zur Schneide, die nach oben und unten ausschwingt (Bart).
	var x0: float = 0.03
	var x1: float = 0.15
	var x2: float = 0.185
	var notch: float = 0.012 if l == 0 else 0.0
	_blade(st, x0, x1, Vector2(-0.034, 0.034), Vector2(-0.07, 0.055), 0.021, 0.006, body)
	_blade(st, x1, x2, Vector2(-0.07, 0.055), Vector2(-0.082, 0.064), 0.006, 0.0015, edge)
	if l == 0:
		# Scharten in der Schneide: dunkle Kerben.
		for y: float in [-0.04, 0.01, 0.045]:
			_box(
				st,
				Vector3(x2 - notch * 0.5, y, 0.0),
				Vector3(notch, 0.012, 0.008),
				body.darkened(0.35)
			)
	elif l == 1:
		# Rostflecken.
		for p: Vector3 in [
			Vector3(0.07, 0.02, 0.0), Vector3(0.11, -0.035, 0.0), Vector3(0.05, -0.02, 0.0)
		]:
			_box(st, p, Vector3(0.026, 0.018, 0.0225), RUST_SPOT)
	# Keil oben im Auge.
	_box(st, Vector3(-0.005, 0.047, 0.0), Vector3(0.05, 0.012, 0.012), WOOD_DARK)
	return _commit(st)


## Motorsäge: Gehäuse, Bügelgriff, Schwert mit Kette; Griff unten am Ursprung.
static func chainsaw() -> ArrayMesh:
	var st: SurfaceTool = _begin()
	_box(st, Vector3(0.0, 0.02, 0.0), Vector3(0.2, 0.13, 0.11), SAW_ORANGE)
	_box(st, Vector3(-0.01, 0.1, 0.0), Vector3(0.15, 0.035, 0.09), SAW_ORANGE.darkened(0.12))
	_box(st, Vector3(-0.07, -0.02, 0.0), Vector3(0.07, 0.06, 0.115), SAW_DARK)
	# Bügelgriff oben.
	_tube(st, Vector3(-0.06, 0.12, 0.0), Vector3(-0.03, 0.2, 0.0), 0.014, 0.014, 6, SAW_DARK)
	_tube(st, Vector3(-0.03, 0.2, 0.0), Vector3(0.06, 0.2, 0.0), 0.014, 0.014, 6, SAW_DARK)
	_tube(st, Vector3(0.06, 0.2, 0.0), Vector3(0.08, 0.12, 0.0), 0.014, 0.014, 6, SAW_DARK)
	# Hinterer Griff.
	_box(st, Vector3(-0.15, 0.0, 0.0), Vector3(0.1, 0.035, 0.035), SAW_DARK)
	# Schwert mit Kette (nach +X).
	_box(st, Vector3(0.27, 0.0, 0.0), Vector3(0.36, 0.06, 0.012), SAW_BAR)
	_box(st, Vector3(0.27, 0.0, 0.0), Vector3(0.37, 0.075, 0.006), SAW_DARK)
	_box(st, Vector3(0.46, 0.0, 0.0), Vector3(0.03, 0.05, 0.012), SAW_BAR)
	return _commit(st)


# --- Bausteine -----------------------------------------------------------------


static func _begin() -> SurfaceTool:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	return st


static func _commit(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material())
	return mesh


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)


static func _quad(
	st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color
) -> void:
	_tri(st, a, b, c, col)
	_tri(st, a, c, d, col)


## Quader um [param center] mit Kantenlängen [param size].
static func _box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for i: int in 8:
		c.append(
			center + Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
		)
	_quad(st, c[4], c[5], c[7], c[6], col)  # +Z
	_quad(st, c[1], c[0], c[2], c[3], col)  # −Z
	_quad(st, c[5], c[1], c[3], c[7], col)  # +X
	_quad(st, c[0], c[4], c[6], c[2], col)  # −X
	_quad(st, c[6], c[7], c[3], c[2], col.lightened(0.06))  # +Y
	_quad(st, c[0], c[1], c[5], c[4], col.darkened(0.06))  # −Y


## Rohrstück von [param a] nach [param b] mit Radien [param r0], [param r1].
static func _tube(
	st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color
) -> void:
	var axis: Vector3 = (b - a).normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var u: Vector3 = axis.cross(ref).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	for i: int in sides:
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var d0: Vector3 = u * cos(a0) + v * sin(a0)
		var d1: Vector3 = u * cos(a1) + v * sin(a1)
		_quad(st, a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, col)
		_tri(st, b, b + d0 * r1, b + d1 * r1, col.lightened(0.05))
		_tri(st, a, a + d1 * r0, a + d0 * r0, col.darkened(0.05))


## Blattstück zwischen [param xa] und [param xb]: Höhe (unten, oben) [param ya] bzw.
## [param yb], halbe Dicke [param za] bzw. [param zb].
static func _blade(
	st: SurfaceTool,
	xa: float,
	xb: float,
	ya: Vector2,
	yb: Vector2,
	za: float,
	zb: float,
	col: Color
) -> void:
	var a_lo_f: Vector3 = Vector3(xa, ya.x, za)
	var a_hi_f: Vector3 = Vector3(xa, ya.y, za)
	var b_lo_f: Vector3 = Vector3(xb, yb.x, zb)
	var b_hi_f: Vector3 = Vector3(xb, yb.y, zb)
	var a_lo_b: Vector3 = Vector3(xa, ya.x, -za)
	var a_hi_b: Vector3 = Vector3(xa, ya.y, -za)
	var b_lo_b: Vector3 = Vector3(xb, yb.x, -zb)
	var b_hi_b: Vector3 = Vector3(xb, yb.y, -zb)
	_quad(st, a_lo_f, b_lo_f, b_hi_f, a_hi_f, col)
	_quad(st, b_lo_b, a_lo_b, a_hi_b, b_hi_b, col.darkened(0.04))
	_quad(st, a_hi_f, b_hi_f, b_hi_b, a_hi_b, col.lightened(0.06))
	_quad(st, b_lo_f, a_lo_f, a_lo_b, b_lo_b, col.darkened(0.08))
	_quad(st, b_lo_f, b_lo_b, b_hi_b, b_hi_f, col.lightened(0.1))
