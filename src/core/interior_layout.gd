class_name InteriorLayout
extends RefCounted
## Begehbare Gebäude (Playtest-Runde 2, Paket W1). Reine Logik ohne Nodes.
##
## Liest das Manifest des Interior-Kits (`assets/models/interiors/manifest.json`, erzeugt von
## `scripts/blender/interior_kit.py`): je Modell blockierende Quader (`col`, Wände, Möbel,
## Geländer), begehbare Rechtecke (`walk`, Böden, Podeste, Stufen, Rampen bzw. Treppenläufe),
## Decke, Tür und Lampen. [method place] rechnet sie mit der Lage eines Gebäudes (Welt-x/y/z,
## Drehung wie `rotation.y`) in [WallBoxes]-Listen um: Wände mit Höhenangabe und begehbare
## Flächen für den Spieler ([PlayerMotion]), dazu ein grober Grundriss ([method footprint])
## für Crews, Fahrzeuge und Bäume, die die Innenräume meiden.
##
## Treppen: Das Manifest führt jeden Lauf zweimal – als Einzelstufen (`col_ramp_*`) und als
## durchgehende Rampe (`ramp_*`). Für die Bewegung zählt die Rampe (ruhige Kamera); die
## Einzelstufen entfallen. Flächen, deren tiefste Oberkante höchstens [constant PLINTH_MAX] über
## dem Gebäudefuß liegt, sind massive Sockel (Podeste, Stufen, unterster Lauf), höhere sind
## Platten ([constant SLAB]).

const MANIFEST: String = "res://assets/models/interiors/manifest.json"
## Flächen bis zu dieser Höhe über dem Fuß (m) sind massiv bis zum Boden.
const PLINTH_MAX: float = 1.6
## Dicke höher liegender Flächen (Podeste, Treppenläufe, Plattform; m).
const SLAB: float = 0.25
## Dicke der Decke über den Innenräumen (m).
const CEILING_SLAB: float = 0.3
## Innenraum für gedämpftes Himmelslicht: so weit über die Bodenfläche hinaus (m; Wände 0,2 m).
const INNER_PAD: float = 0.12
## Quader, die nicht blockieren: das Hallentor (steht offen, sobald die Halle erscheint).
const SKIP_COLS: PackedStringArray = ["col_gate"]
## Ergänzungen je Modell (Name, Mitte x/y/z, halbe Kanten x/y/z, Drehung), Godot-Achsen des
## Modells: Geländer zwischen den beiden Treppenläufen des Wachturms (im Modell gelbe Handläufe,
## im Manifest fehlt der Quader; ohne ihn fiele man durch die 10-cm-Fuge zwischen den Läufen).
const EXTRA_COLS: Dictionary[String, Array] = {
	"watchtower_climb": [["col_stair_divider", 0.0, 5.155, -4.5, 0.03, 5.155, 1.3, 0.0]],
}

static var _shared: InteriorLayout = null

var models: Dictionary[String, Model] = {}


## Ein Modell des Kits in seinen eigenen Godot-Achsen (Fuß bei y = 0, Front nach −z).
class Model:
	extends RefCounted
	var name: String = ""
	## Je Quader: (cx, cy, cz, hx, hy, hz, yaw) und Name.
	var cols: Array[PackedFloat32Array] = []
	var col_names: PackedStringArray = []
	## Je Fläche: (cx, cz, hx, hz, yaw, z0, z1, rise_x, rise_z) und Name.
	var walks: Array[PackedFloat32Array] = []
	var walk_names: PackedStringArray = []
	var floor_y: float = 0.0
	## Deckenhöhe innen (m; ≤ 0 = keine Decke, z. B. Turm).
	var ceiling_y: float = 0.0
	## Tür: Mitte (x, y, z) und Breite (m); Breite 0 = keine Tür.
	var door: Vector3 = Vector3.ZERO
	var door_width: float = 0.0
	## Lampen (Godot-Achsen des Modells).
	var lights: PackedVector3Array = []
	## Benannte Punkte (entrance, spawn_inside, spawn_outside, top_spawn …).
	var points: Dictionary[String, Vector3] = {}
	## Hüllquader im Grundriss: x von min.x bis max.x, z von min.y bis max.y.
	var box_min: Vector2 = Vector2.ZERO
	var box_max: Vector2 = Vector2.ZERO
	var file: String = ""
	var far_file: String = ""
	## Ordner der Dateien ("" = Interior-Kit; die Gym-Halle liegt in `assets/models/gym/`).
	var dir: String = ""


## Gemeinsame Instanz aus [constant MANIFEST] (einmal geladen).
static func shared() -> InteriorLayout:
	if _shared == null:
		_shared = InteriorLayout.new()
		var f: FileAccess = FileAccess.open(MANIFEST, FileAccess.READ)
		if f == null:
			# Ohne Manifest wären alle Gebäude wieder nicht begehbar (Export-Filter prüfen).
			push_error("InteriorLayout: %s fehlt" % MANIFEST)
			return _shared
		var data: Variant = JSON.parse_string(f.get_as_text())
		if data is Dictionary:
			_shared.load_manifest(data as Dictionary)
		else:
			push_error("InteriorLayout: %s ist kein gültiges JSON-Objekt" % MANIFEST)
		if _shared.models.is_empty():
			push_error("InteriorLayout: %s enthält keine Modelle" % MANIFEST)
		# Die Gym-Halle (M5.10 Teil B4) hat ein eigenes Manifest.
		GymLayout.register(_shared)
	return _shared


## Übernimmt die Modelle aus einem geparsten Manifest (Tests geben eigene Daten).
func load_manifest(data: Dictionary) -> void:
	var list: Dictionary = data.get("models", {}) as Dictionary
	for key: Variant in list:
		var m: Dictionary = list[key] as Dictionary
		models[str(key)] = _model(str(key), m)


func has(model_name: String) -> bool:
	return models.has(model_name)


func model(model_name: String) -> Model:
	return models.get(model_name, null) as Model


func _model(model_name: String, m: Dictionary) -> Model:
	var out: Model = Model.new()
	out.name = model_name
	out.file = str(m.get("file", ""))
	out.far_file = str(m.get("far_glb", ""))
	out.dir = str(m.get("dir", ""))
	out.floor_y = _f(m.get("floor_z", 0.0))
	out.ceiling_y = _f(m.get("ceiling_z", 0.0))
	for c: Variant in m.get("col", []) as Array:
		var d: Dictionary = c as Dictionary
		var cname: String = str(d.get("name", ""))
		if SKIP_COLS.has(cname):
			continue
		var ce: Array = d.get("center", [0, 0, 0]) as Array
		var ha: Array = d.get("half", [0, 0, 0]) as Array
		out.col_names.append(cname)
		out.cols.append(
			PackedFloat32Array(
				[
					_f(ce[0]),
					_f(ce[1]),
					_f(ce[2]),
					_f(ha[0]),
					_f(ha[1]),
					_f(ha[2]),
					_f(d.get("yaw", 0.0))
				]
			)
		)
	for e: Array in EXTRA_COLS.get(model_name, []) as Array:
		out.col_names.append(str(e[0]))
		var row: PackedFloat32Array = []
		for k: int in range(1, e.size()):
			row.append(_f(e[k]))
		out.cols.append(row)
	for w: Variant in m.get("walk", []) as Array:
		var d: Dictionary = w as Dictionary
		var wname: String = str(d.get("name", ""))
		# Einzelstufen der Treppenläufe: die durchgehende Rampe gleichen Namens zählt.
		if wname.begins_with("col_ramp_"):
			continue
		var ce: Array = d.get("center", [0, 0, 0]) as Array
		var ha: Array = d.get("half", [0, 0]) as Array
		var rise: Array = d.get("rise_dir", [0, 0]) as Array
		out.walk_names.append(wname)
		out.walks.append(
			PackedFloat32Array(
				[
					_f(ce[0]),
					_f(ce[2]),
					_f(ha[0]),
					_f(ha[1]),
					_f(d.get("yaw", 0.0)),
					_f(d.get("z0", 0.0)),
					_f(d.get("z1", 0.0)),
					_f(rise[0]),
					_f(rise[1])
				]
			)
		)
	var door: Dictionary = m.get("door", {}) as Dictionary
	if not door.is_empty():
		var dc: Array = door.get("center", [0, 0, 0]) as Array
		out.door = Vector3(_f(dc[0]), _f(dc[1]), _f(dc[2]))
		out.door_width = _f(door.get("width", 0.0))
	var pts: Dictionary = m.get("empties_godot", {}) as Dictionary
	var light_names: Array = []
	for k: Variant in pts:
		var a: Array = pts[k] as Array
		var v: Vector3 = Vector3(_f(a[0]), _f(a[1]), _f(a[2]))
		out.points[str(k)] = v
		if str(k).begins_with("light_"):
			light_names.append(str(k))
	light_names.sort()
	for k: Variant in light_names:
		out.lights.append(out.points[str(k)])
	# Hüllquader: Manifest in Blender-Achsen (x, y, z oben) → Godot x = x, z = −y.
	var mn: Array = m.get("min_xyz", [0, 0, 0]) as Array
	var mx: Array = m.get("max_xyz", [0, 0, 0]) as Array
	out.box_min = Vector2(_f(mn[0]), -_f(mx[1]))
	out.box_max = Vector2(_f(mx[0]), -_f(mn[1]))
	return out


## Innenraum des Modells (Modell-Achsen): Hauptfläche `walk_floor` bis knapp über die Decke,
## knapp über die Innenseiten der Wände hinaus (nicht bis zur Außenseite). Leer ohne Decke.
func inner_box(model_name: String) -> AABB:
	var m: Model = model(model_name)
	if m == null or m.ceiling_y <= 0.0:
		return AABB()
	var main: int = m.walk_names.find("walk_floor")
	if main < 0:
		return AABB()
	var w: PackedFloat32Array = m.walks[main]
	var pad: float = INNER_PAD
	return AABB(
		Vector3(w[0] - w[2] - pad, -0.05, w[1] - w[3] - pad),
		Vector3(2.0 * (w[2] + pad), m.ceiling_y + 0.1, 2.0 * (w[3] + pad))
	)


## Zahl aus dem Manifest (fehlend oder kein Zahlwert = 0).
static func _f(v: Variant) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var x: float = v
	return x


## Modell-Achsen → Welt (Drehung wie `rotation.y`): x' = x·cos + z·sin, z' = −x·sin + z·cos.
static func to_world(local: Vector2, at: Vector2, yaw: float) -> Vector2:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return at + Vector2(local.x * c + local.y * s, -local.x * s + local.y * c)


## Welt → Modell-Achsen (Umkehrung von [method to_world]).
static func to_model(world: Vector2, at: Vector2, yaw: float) -> Vector2:
	var d: Vector2 = world - at
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector2(d.x * c - d.y * s, d.x * s + d.y * c)


## Rechnet Modell [param model_name] an der Lage ([param wx], [param wy], [param wz]) mit
## Drehung [param yaw] (rad) in Wände ([param walls], [constant WallBoxes.STRIDE]) und begehbare
## Flächen ([param floors], [constant WallBoxes.FLOOR_STRIDE]) um. false, wenn das Modell fehlt.
func place(
	model_name: String,
	wx: float,
	wy: float,
	wz: float,
	yaw: float,
	walls: PackedFloat32Array,
	floors: PackedFloat32Array
) -> bool:
	var m: Model = model(model_name)
	if m == null:
		return false
	var at: Vector2 = Vector2(wx, wz)
	for c: PackedFloat32Array in m.cols:
		var p: Vector2 = to_world(Vector2(c[0], c[2]), at, yaw)
		WallBoxes.add(walls, p.x, p.y, c[3], c[5], yaw + c[6], wy + c[1] - c[4], wy + c[1] + c[4])
	for w: PackedFloat32Array in m.walks:
		_place_walk(w, at, wy, yaw, floors)
	# Decke über dem Hauptraum (Sprung im Innenraum stößt an).
	var main: int = m.walk_names.find("walk_floor")
	if m.ceiling_y > 0.0 and main >= 0:
		var w: PackedFloat32Array = m.walks[main]
		var p: Vector2 = to_world(Vector2(w[0], w[1]), at, yaw)
		var y0: float = wy + m.ceiling_y
		WallBoxes.add(walls, p.x, p.y, w[2], w[3], yaw + w[4], y0, y0 + CEILING_SLAB)
	return true


func _place_walk(
	w: PackedFloat32Array, at: Vector2, wy: float, yaw: float, floors: PackedFloat32Array
) -> void:
	var p: Vector2 = to_world(Vector2(w[0], w[1]), at, yaw)
	var hx: float = w[2]
	var hz: float = w[3]
	var z0: float = w[5]
	var z1: float = w[6]
	var top_c: float = wy + (z0 + z1) * 0.5
	var gx: float = 0.0
	var gz: float = 0.0
	var rise: Vector2 = Vector2(w[7], w[8])
	if absf(z1 - z0) > 1e-4 and rise != Vector2.ZERO:
		# Steigung entlang der Laufrichtung (Achse des Rechtecks, Modell-Achsen; das Rechteck
		# selbst ist im Manifest ungedreht).
		rise = rise.normalized()
		var length: float = 2.0 * (absf(rise.x) * hx + absf(rise.y) * hz)
		# `rise_dir` zeigt bergauf; z0/z1 sind im Manifest nicht immer Anfang/Ende (die Läufe 2
		# und 4 des Wachturms tragen die obere Höhe in z0), daher Höhenunterschied als Betrag.
		var g: float = absf(z1 - z0) / maxf(length, 1e-3)
		gx = rise.x * g
		gz = rise.y * g
	var low: float = minf(z0, z1)
	var slab: float = 0.0 if low <= PLINTH_MAX else SLAB
	WallBoxes.add_ramp(floors, p.x, p.y, hx, hz, yaw + w[4], top_c, gx, gz, wy, slab)


## Grober Grundriss (Hüllquader) des Modells an der Lage als [WallBoxes]-Rechteck (ohne Höhe):
## Crews, Fahrzeuge und Bäume halten sich aus dem ganzen Gebäude heraus.
func footprint(model_name: String, wx: float, wz: float, yaw: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	var m: Model = model(model_name)
	if m == null:
		return out
	var c: Vector2 = to_world((m.box_min + m.box_max) * 0.5, Vector2(wx, wz), yaw)
	var half: Vector2 = (m.box_max - m.box_min) * 0.5
	WallBoxes.add(out, c.x, c.y, half.x, half.y, yaw)
	return out


## Benannter Punkt (z. B. `spawn_inside`, `top_spawn`) in Weltkoordinaten (x, y, z) oder
## Vector3.INF.
func point(model_name: String, key: String, wx: float, wy: float, wz: float, yaw: float) -> Vector3:
	var m: Model = model(model_name)
	if m == null or not m.points.has(key):
		return Vector3.INF
	var v: Vector3 = m.points[key]
	var p: Vector2 = to_world(Vector2(v.x, v.z), Vector2(wx, wz), yaw)
	return Vector3(p.x, wy + v.y, p.y)
