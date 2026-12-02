class_name FactoryStairsMesh
extends RefCounted
## Modell der Etagentreppe (`proc/stairs_tall`, M5.11 Teil 3), prozedural: zwei gegenläufige
## Stahltreppen mit Podest, Stringern, gelben Handläufen und Stützen. Maße aus [FactoryStairs]
## (Modellrahmen: Front −z, Fuß y = 0, 4 × 4 m, 5 m hoch); [FactoryFloors] baut die begehbaren
## Flächen mit denselben Zahlen. Eine Fläche je Farbe, rund 1.100 Dreiecke. Reine Darstellung.

const STEEL: Color = Color(0.3, 0.32, 0.35)
const TREAD: Color = Color(0.58, 0.58, 0.54)
const RAIL: Color = Color(0.96, 0.74, 0.12)
## Maße (m).
const WIDTH: float = 1.9
const X_IN: float = 0.05
const TREAD_T: float = 0.06
const RISER_T: float = 0.04
const RAIL_H: float = 1.0
const POST_STEP: int = 3

static var _mesh: ArrayMesh = null
## Ausgangsmaterialien (die Toon-Materialien merken sich nur ihre ID).
static var _keep: Array[StandardMaterial3D] = []


## Das Modell (einmal gebaut, geteilt).
static func build() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var tools: Dictionary[int, SurfaceTool] = {}
	var colors: Array[Color] = [STEEL, TREAD, RAIL]
	for i: int in colors.size():
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[i] = st
	var s_steel: SurfaceTool = tools[0]
	var s_tread: SurfaceTool = tools[1]
	var s_rail: SurfaceTool = tools[2]
	var n: int = FactoryStairs.STEPS
	var run: float = FactoryStairs.RUN_END - FactoryStairs.RUN_START
	var d: float = run / float(n)
	var rise: float = FactoryStairs.FLIGHT_RISE / float(n)
	# Lauf A (links, steigt nach hinten) und Lauf B (rechts, steigt nach vorn).
	for side: int in 2:
		var x0: float = -WIDTH - X_IN if side == 0 else X_IN
		var x1: float = x0 + WIDTH
		var base: float = 0.0 if side == 0 else FactoryStairs.FLIGHT_RISE
		for i: int in n:
			var top: float = base + float(i + 1) * rise
			var za: float = (
				FactoryStairs.RUN_START + float(i) * d
				if side == 0
				else (FactoryStairs.RUN_END - float(i + 1) * d)
			)
			_box(s_tread, Vector3(x0, top - TREAD_T, za), Vector3(x1, top, za + d))
			if side == 0:
				_box(s_steel, Vector3(x0, top - rise, za), Vector3(x1, top - TREAD_T, za + RISER_T))
			else:
				_box(
					s_steel,
					Vector3(x0, top - rise, za + d - RISER_T),
					Vector3(x1, top - TREAD_T, za + d)
				)
		var z_lo: float = FactoryStairs.RUN_START
		var z_hi: float = FactoryStairs.RUN_END
		var ya: float = base
		var yb: float = base + FactoryStairs.FLIGHT_RISE
		if side == 1:
			ya = base + FactoryStairs.FLIGHT_RISE
			yb = base
		# Stringer (Stahlträger) unter beiden Kanten des Laufs.
		for x: float in [x0 + 0.06, x1 - 0.06]:
			_beam(s_steel, Vector3(x, ya - 0.12, z_lo), Vector3(x, yb - 0.12, z_hi), 0.08, 0.24)
		# Handläufe außen und an der Mittelwand.
		for xr: float in [x0, x1]:
			_beam(
				s_rail, Vector3(xr, ya + RAIL_H, z_lo), Vector3(xr, yb + RAIL_H, z_hi), 0.06, 0.06
			)
			_beam(
				s_rail,
				Vector3(xr, ya + RAIL_H * 0.5, z_lo),
				Vector3(xr, yb + RAIL_H * 0.5, z_hi),
				0.04,
				0.04
			)
			for i: int in range(0, n + 1, POST_STEP):
				var t: float = float(i) / float(n)
				var z: float = lerpf(z_lo, z_hi, t)
				var yy: float = lerpf(ya, yb, t)
				_box(
					s_rail,
					Vector3(xr - 0.03, yy - 0.05, z - 0.03),
					Vector3(xr + 0.03, yy + RAIL_H, z + 0.03)
				)
	# Podest mit Geländer an der Rückseite.
	var lz0: float = FactoryStairs.RUN_END
	var ly: float = FactoryStairs.FLIGHT_RISE
	_box(s_tread, Vector3(-2.0, ly - TREAD_T, lz0), Vector3(2.0, ly, 2.0))
	_box(s_steel, Vector3(-2.0, ly - 0.2, lz0), Vector3(2.0, ly - TREAD_T, 2.0))
	_beam(s_rail, Vector3(-2.0, ly + RAIL_H, 1.97), Vector3(2.0, ly + RAIL_H, 1.97), 0.06, 0.06)
	for x: float in [-1.97, -1.0, 0.0, 1.0, 1.97]:
		_box(s_rail, Vector3(x - 0.03, ly, 1.94), Vector3(x + 0.03, ly + RAIL_H, 2.0))
	# Stützen: Podest-Ecken und unter dem rechten Lauf.
	for x: float in [-1.9, 0.0, 1.9]:
		_box(s_steel, Vector3(x - 0.07, 0.0, 1.86), Vector3(x + 0.07, ly - 0.2, 2.0 - 0.0))
	for z: float in [-1.9, -0.4, 1.1]:
		var t: float = (
			(z - FactoryStairs.RUN_START) / (FactoryStairs.RUN_END - FactoryStairs.RUN_START)
		)
		var h: float = lerpf(FactoryStairs.FLIGHT_RISE * 2.0, FactoryStairs.FLIGHT_RISE, t) - 0.3
		for x: float in [X_IN + 0.08, X_IN + WIDTH - 0.08]:
			_box(s_steel, Vector3(x - 0.07, 0.0, z - 0.07), Vector3(x + 0.07, h, z + 0.07))
	# Fußplatten.
	for x: float in [-1.9, 1.9]:
		_box(s_steel, Vector3(x - 0.2, 0.0, FactoryStairs.RUN_START), Vector3(x + 0.2, 0.03, -1.6))
	var out: ArrayMesh = ArrayMesh.new()
	for i: int in colors.size():
		var st: SurfaceTool = tools[i]
		var arr: Array = st.commit_to_arrays()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = colors[i]
		out.surface_set_material(i, AssetMeshes.toon_scene_material(mat))
		_keep.append(mat)
	_mesh = out
	return out


## Achsenparalleler Quader von [param lo] bis [param hi].
static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3) -> void:
	var c: Vector3 = (lo + hi) * 0.5
	var h: Vector3 = (hi - lo) * 0.5
	_oriented(st, c, h, Basis.IDENTITY)


## Balken von [param a] nach [param b] (Querschnitt [param w] breit in x, [param t] hoch).
static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, w: float, t: float) -> void:
	var f: Vector3 = b - a
	var length: float = f.length()
	if length < 0.001:
		return
	f = f / length
	var r: Vector3 = Vector3.RIGHT
	var u: Vector3 = f.cross(r).normalized()
	_oriented(st, (a + b) * 0.5, Vector3(w * 0.5, t * 0.5, length * 0.5), Basis(r, u, f))


## Quader mit halben Kanten [param half] (in Basis-Achsen) um [param c].
static func _oriented(st: SurfaceTool, c: Vector3, half: Vector3, basis: Basis) -> void:
	var ax: Vector3 = basis.x * half.x
	var ay: Vector3 = basis.y * half.y
	var az: Vector3 = basis.z * half.z
	var faces: Array[Array] = [
		[basis.x, ax, ay, az],
		[-basis.x, -ax, az, ay],
		[basis.y, ay, az, ax],
		[-basis.y, -ay, ax, az],
		[basis.z, az, ax, ay],
		[-basis.z, -az, ay, ax],
	]
	for f: Array in faces:
		var n: Vector3 = f[0]
		var o: Vector3 = c + (f[1] as Vector3)
		var u: Vector3 = f[2]
		var v: Vector3 = f[3]
		var q: Array[Vector3] = [o - u - v, o + u - v, o + u + v, o - u + v]
		var order: Array[int] = [0, 1, 2, 0, 2, 3]
		# Godot: Vorderseiten laufen im Uhrzeigersinn, von außen gesehen.
		var tn: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if tn.dot(n) > 0.0:
			order = [0, 2, 1, 0, 3, 2]
		for k: int in order:
			st.set_normal(n)
			st.add_vertex(q[k])
