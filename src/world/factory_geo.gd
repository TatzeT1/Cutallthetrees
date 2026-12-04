class_name FactoryGeo
extends RefCounted
## Geometrie des Werks in der Welt (M5.9 Teil 2, Paket E; `docs/HOLZWIRTSCHAFT.md` 10): Lage und
## Drehung der Bauteile aus der [FactoryMap] und die Bandwege (Polylinien) der Segmente der
## [FactorySim]. Reine Rechnung ohne Nodes, damit sie sich testen lässt.
##
## Kartenrahmen (Kern): Feld (cx, cy), Front +Y eines Teils, Drehung rot in 90°-Schritten gegen
## den Uhrzeigersinn in x/y ([method FactoryMap.rotate]). Weltabbildung: Welt-x = x, Welt-z = −y
## ([method FactoryWorks.to_world]); dadurch ist die Front −z wie im Blender-Import und die
## Modelle brauchen keine Spiegelung (Schrift bleibt lesbar). Gedreht wird um rot · π/2 um die
## Hochachse. Linkskurven verwenden das gespiegelte Modell der Rechtskurve (Mesh-Variante
## "mirror"), Rampen/Lifte abwärts das Modell der aufwärts um 180° gedreht.

## Höhe der Bandoberfläche über der Bauebene (m), Port-Höhe des Kits.
const BELT_Y: float = 0.8
## Kantenlänge eines Felds (m).
const CELL_M: float = 2.0
## Stützpunkte eines Viertelkreises.
const ARC_STEPS: int = 6
## Typen, deren Modell gespiegelt wird (Linkskurve nutzt das Modell der Rechtskurve).
const MIRRORED: PackedStringArray = ["belt_curve_l"]
## Typen, deren Modell um 180° gedreht steht (abwärts = aufwärts rückwärts).
const TURNED: PackedStringArray = ["belt_ramp_down", "belt_lift_down"]


## Eine Polylinie mit Entfernungswerten: [member pts] in Welt-Metern, [member u] die zugehörigen
## Segmentpositionen in Einheiten (E vom Segmentanfang).
class Path:
	extends RefCounted
	var pts: PackedVector3Array = []
	var u: PackedFloat32Array = []
	var lo: Vector3 = Vector3.ZERO
	var hi: Vector3 = Vector3.ZERO

	## Punkt, Richtung (normiert, waagerecht), Index und Steigung bei Position [param pos] (E);
	## [param hint] ist der zuletzt benutzte Stützpunkt-Index (Teile werden Kopf → Ende sortiert
	## abgefragt).
	func sample(pos: float, hint: int = 0) -> Array:
		var n: int = pts.size()
		if n == 0:
			return [Vector3.ZERO, Vector3(0.0, 0.0, 1.0), 0, 0.0]
		var i: int = clampi(hint, 0, n - 2)
		while i > 0 and u[i] > pos:
			i -= 1
		while i < n - 2 and u[i + 1] < pos:
			i += 1
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[mini(i + 1, n - 1)]
		var span: float = u[mini(i + 1, n - 1)] - u[i]
		var t: float = clampf((pos - u[i]) / span, 0.0, 1.0) if span > 0.0001 else 0.0
		var d: Vector3 = b - a
		var flat: Vector3 = Vector3(d.x, 0.0, d.z)
		if flat.length() < 0.0001:
			flat = Vector3(0.0, 0.0, 1.0)
			if i > 0:
				var p: Vector3 = pts[i] - pts[i - 1]
				if Vector2(p.x, p.z).length() > 0.0001:
					flat = Vector3(p.x, 0.0, p.z)
		var run: float = flat.length()
		var slope: float = d.y / run if run > 0.0001 else 0.0
		return [a.lerp(b, t), flat.normalized(), i, slope]


## Drehung um die Hochachse für die Drehung [param rot] (Modell im Kartenrahmen).
static func yaw_of(type: String, rot: int) -> float:
	var y: float = float(posmod(rot, 4)) * PI * 0.5
	return y + PI if TURNED.has(type) else y


## true, wenn das Modell des Typs gespiegelt werden muss (Mesh-Variante "mirror").
static func mirrored(type: String) -> bool:
	return MIRRORED.has(type)


## Welt-Transformation des Modells von [param p]: Mitte der Grundfläche, Höhe [param base_y].
static func model_xf(
	fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, base_y: float
) -> Transform3D:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var c: Vector2i = FactoryMap.center_m(def, p)
	if def.piece == DefsFactory3.PIECE_RAILING:
		# Das Modell sitzt auf der Kante: einen Meter aus dem Streifen hinaus.
		c += FactoryMap.rotate(Vector2i(0, 1), p.rot)
	return Transform3D(Basis(Vector3.UP, yaw_of(p.type, p.rot)), Vector3(c.x, base_y, -c.y))


## Höhe (m) des Modellfußes von [param p]: Gelände unter der Mitte ([param ground]: (x, z) → m,
## ungültig 0) plus Bauebene; Fundamente stehen 1 m tiefer (Platte oben bündig). Gemeinsam für
## die Darstellung und den Ghost des Bau-Modus.
static func foot_y(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, ground: Callable) -> float:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var c: Vector2i = FactoryMap.center_m(def, p)
	if def.kind == DefsFactory3.KIND_PIECE and p.lvl >= 1:
		# Geländer und Etagentreppen stehen auf der Platte des Fundaments darunter.
		c = FactoryFloors.block_center_m(p.cx, p.cz)
	var gy: float = 0.0
	if ground.is_valid():
		gy = ground.call(float(c.x), -float(c.y))
	var y: float = gy + float(fd.level_height_cm(p.lvl) + FactoryStack.step_cm(fd, p)) * 0.01
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		y -= 1.0
	return y


## Ort eines Modell-Empties (Godot-Koordinaten des Imports) in der Welt.
static func empty_world(xf: Transform3D, local: Vector3, mirror: bool) -> Vector3:
	return xf * (Vector3(-local.x, local.y, local.z) if mirror else local)


## Weltlage eines Ports (x, z in m) für Tests und Anschlüsse.
static func port_world(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, port: String) -> Vector2:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var c: Vector2i = FactoryMap.center_m(def, p)
	var local: Vector2i = def.ports.get(port, Vector2i.ZERO)
	var w: Vector2i = FactoryMap.rotate(local, p.rot)
	return FactoryWorks.to_world(Vector2(c.x + w.x, c.y + w.y))


## Weg eines Bandteils (Spur [param lane]) als Punkte in Welt-Metern (Höhe über Boden:
## [param base_y] + Port-Höhen); leer, wenn das Teil kein Band ist.
static func belt_points(
	fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, lane: int, base_y: float
) -> PackedVector3Array:
	var out: PackedVector3Array = []
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null or not def.is_belt() or lane < 0 or lane >= def.lanes.size():
		return out
	var pi: String = def.lanes[lane][0]
	var po: String = def.lanes[lane][1]
	var c: Vector2i = FactoryMap.center_m(def, p)
	var a: Vector2 = Vector2(FactoryMap.rotate(def.ports[pi], p.rot))
	var b: Vector2 = Vector2(FactoryMap.rotate(def.ports[po], p.rot))
	var cen: Vector2 = Vector2(c)
	var ya: float = base_y + BELT_Y + float(def.port_dh(pi)) * 0.01
	var yb: float = base_y + BELT_Y + float(def.port_dh(po)) * 0.01
	if p.type.begins_with("belt_curve"):
		# Viertelkreis um die Ecke (Eingang auf der Rückseite, Ausgang seitlich).
		var corner: Vector2 = Vector2(b.x, a.y) if absf(a.x) < 0.01 else Vector2(a.x, b.y)
		var ra: Vector2 = a - corner
		var rb: Vector2 = b - corner
		for k: int in ARC_STEPS + 1:
			var t: float = float(k) / float(ARC_STEPS)
			var q: Vector2 = cen + corner + ra * cos(t * PI * 0.5) + rb * sin(t * PI * 0.5)
			out.append(Vector3(q.x, ya, -q.y))
	elif p.type.begins_with("belt_lift"):
		# waagerecht zur Mitte, senkrecht nach oben bzw. unten, waagerecht hinaus
		out.append(Vector3(cen.x + a.x, ya, -(cen.y + a.y)))
		out.append(Vector3(cen.x, ya, -cen.y))
		out.append(Vector3(cen.x, yb, -cen.y))
		out.append(Vector3(cen.x + b.x, yb, -(cen.y + b.y)))
	else:
		out.append(Vector3(cen.x + a.x, ya, -(cen.y + a.y)))
		out.append(Vector3(cen.x + b.x, yb, -(cen.y + b.y)))
	return out


## Weg eines Segments aus den Bandteilen [param belts] (Teil-IDs), ihren Längen [param lens] und
## Spuren [param lanes] (E); [param ground] liefert die Geländehöhe (x, z) → m (leer: 0).
static func segment_path(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	belts: PackedInt32Array,
	lens: PackedInt32Array,
	lanes: PackedInt32Array,
	ground: Callable
) -> Path:
	var path: Path = Path.new()
	var u0: float = 0.0
	for k: int in belts.size():
		var p: FactoryMap.Part = map.part(belts[k])
		if p == null:
			u0 += float(lens[k])
			continue
		var def: DefsFactory3.PartDef = fd.part(p.type)
		var c: Vector2i = FactoryMap.center_m(def, p)
		var gy: float = 0.0
		if ground.is_valid():
			gy = ground.call(float(c.x), -float(c.y))
		var base_y: float = gy + float(map.base_height_cm(p)) * 0.01
		var pts: PackedVector3Array = belt_points(
			fd, p, lanes[k] if k < lanes.size() else 0, base_y
		)
		var total: float = 0.0
		for i: int in range(1, pts.size()):
			total += pts[i].distance_to(pts[i - 1])
		var run: float = 0.0
		for i: int in pts.size():
			if i > 0:
				run += pts[i].distance_to(pts[i - 1])
			if not path.pts.is_empty() and i == 0:
				continue
			path.pts.append(pts[i])
			path.u.append(u0 + float(lens[k]) * (run / total if total > 0.0 else 0.0))
		u0 += float(lens[k])
	if path.pts.is_empty():
		return path
	path.lo = path.pts[0]
	path.hi = path.pts[0]
	for q: Vector3 in path.pts:
		path.lo = Vector3(minf(path.lo.x, q.x), minf(path.lo.y, q.y), minf(path.lo.z, q.z))
		path.hi = Vector3(maxf(path.hi.x, q.x), maxf(path.hi.y, q.y), maxf(path.hi.z, q.z))
	return path


## Abstand des Punkts [param eye] (x, z) von der Hülle von [param path] (waagerecht, m).
static func path_distance(path: Path, eye: Vector3) -> float:
	var dx: float = maxf(maxf(path.lo.x - eye.x, eye.x - path.hi.x), 0.0)
	var dz: float = maxf(maxf(path.lo.z - eye.z, eye.z - path.hi.z), 0.0)
	return sqrt(dx * dx + dz * dz)
