class_name GymLayout
extends RefCounted
## Gym-Halle und ihre Geräte (M5.10 Teil B4, `docs/FORTSCHRITT.md` 3.3). Reine Logik ohne Nodes.
##
## Liest das Manifest `assets/models/gym/manifest.json` (erzeugt von `scripts/blender/gym_kit.py`,
## Godot-Achsen, Front der Modelle = −Z): die Halle samt Stellplätzen (`slot_*`), Tür, Boden und
## Kollisionsquadern, dazu je Gerät `use_spot`, `camera_use`, Griff- und Fußpunkte, Quader und
## Actions. [method register] übersetzt die Halle in das Format des Interior-Kits
## ([InteriorLayout]); die Quader der sechs Geräte wandern dabei an ihre Stellplätze, damit
## Wände, Möbel und Geräte denselben Weg über [WallBoxes] nehmen wie jedes begehbare Gebäude.
## [method devices] liefert die Lage jedes Geräts in Hallen-Koordinaten.

const MANIFEST: String = "res://assets/models/gym/manifest.json"
const DIR: String = "res://assets/models/gym/"
const HALL: String = "gym_hall"
const HALL_FAR: String = "gym_hall_far"
## Deckenhöhe innen (m über dem Gebäudefuß, Oberkante der Wandquader).
const CEILING_Y: float = 3.2
## Lampen unter der Decke (Hallen-Koordinaten): vier Leuchtbänder.
const LIGHTS: Array[Vector3] = [
	Vector3(-3.0, 3.1, -1.6),
	Vector3(3.0, 3.1, -1.6),
	Vector3(-3.0, 3.1, 1.8),
	Vector3(3.0, 3.1, 1.8),
]

## Name-Key und Zustands-Key der Deko (Hinweis neben dem Fadenkreuz).
const DECO_KEYS: Dictionary[String, Array] = {
	"vending": ["GYM_VENDING_NAME", "GYM_VENDING_STATUS"],
	"ashtray": ["GYM_ASHTRAY_NAME", "GYM_ASHTRAY_STATUS"],
}

static var _shared: GymLayout = null

## Geräte nach Modellname (z. B. `gym_bench_press`).
var by_model: Dictionary[String, Device] = {}
## Stellplatz-Namen (`slot_<gerät>`) der Halle -> Lage in Hallen-Koordinaten.
var hall_points: Dictionary[String, Vector3] = {}
var hall_forward: Dictionary[String, Vector3] = {}
## Deko der Halle (`vending`, `ashtray`): Hüllquader in Hallen-Koordinaten.
var deco: Dictionary[String, AABB] = {}


## Ein Gerät an seinem Stellplatz (Hallen-Koordinaten).
class Device:
	extends RefCounted
	var model: String = ""
	## Stellplatz (Boden) und Drehung um die Hochachse (rad, wie `rotation.y`).
	var slot: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	## Benannte Punkte des Geräts, schon in Hallen-Koordinaten (`use_spot`, `camera_use`, `grip_l` …).
	var points: Dictionary[String, Vector3] = {}
	## Blickrichtung der Kamera `camera_use` (Hallen-Koordinaten, normiert).
	var camera_forward: Vector3 = Vector3(0.0, 0.0, 1.0)
	## Blickrichtung des Spielers am `use_spot` (Hallen-Koordinaten, normiert).
	var use_forward: Vector3 = Vector3(0.0, 0.0, -1.0)
	## Hüllquader im Koordinatensystem des Geräts (aus dem Manifest, Boden y = 0).
	var box: AABB = AABB()
	var actions: PackedStringArray = []
	## Treffer-Frame der Action `chop_training` (0 = keiner).
	var impact_frame: int = 0

	func point(key: String) -> Vector3:
		return points.get(key, Vector3.INF)

	## Punkt des Geräts (Geräte-Koordinaten) in Hallen-Koordinaten.
	func to_hall(local: Vector3) -> Vector3:
		return slot + local.rotated(Vector3.UP, yaw)


## Gemeinsame Instanz aus [constant MANIFEST] (einmal geladen).
static func shared() -> GymLayout:
	if _shared == null:
		_shared = GymLayout.new()
		var data: Dictionary = read_manifest()
		if data.is_empty():
			push_error("GymLayout: %s fehlt oder ist ungültig" % MANIFEST)
		else:
			_shared.load_manifest(data)
	return _shared


static func read_manifest() -> Dictionary:
	var f: FileAccess = FileAccess.open(MANIFEST, FileAccess.READ)
	if f == null:
		return {}
	var data: Variant = JSON.parse_string(f.get_as_text())
	return data as Dictionary if data is Dictionary else {}


## Hängt die Halle an die Gebäude des Interior-Kits ([param layout]) an (Aufruf aus
## [method InteriorLayout.shared]).
static func register(layout: InteriorLayout) -> void:
	var data: Dictionary = read_manifest()
	if data.is_empty():
		return
	layout.load_manifest(interior_manifest(data))


## Drehung (rad, wie `rotation.y`) eines Modells, dessen Front (−Z) nach [param forward] zeigt.
static func yaw_of(forward: Vector3) -> float:
	return atan2(-forward.x, -forward.z)


static func _v(a: Variant) -> Vector3:
	var l: Array = a as Array if a is Array else [0, 0, 0]
	if l.size() < 3:
		return Vector3.ZERO
	return Vector3(_n(l[0]), _n(l[1]), _n(l[2]))


static func _n(v: Variant) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var x: float = v
	return x


static func _arr(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


## Namen der Geräte-Modelle (alles mit Stellplatz `slot_<name ohne gym_>` in der Halle).
static func device_models(data: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var models: Dictionary = data.get("models", {}) as Dictionary
	var hall: Dictionary = models.get(HALL, {}) as Dictionary
	var empties: Dictionary = hall.get("empties", {}) as Dictionary
	for key: Variant in models:
		var k: String = str(key)
		if k == HALL or k == HALL_FAR:
			continue
		if empties.has("slot_" + k.trim_prefix("gym_")):
			out.append(k)
	out.sort()
	return out


## Das Manifest der Halle im Format des Interior-Kits (`{"models": {"gym_hall": …}}`): Wände und
## Möbel der Halle plus die Quader der Geräte an ihren Stellplätzen, Hauptfläche `walk_floor`,
## Tür, Spawn und Lampen. Leer, wenn die Halle fehlt.
static func interior_manifest(data: Dictionary) -> Dictionary:
	var models: Dictionary = data.get("models", {}) as Dictionary
	var hall: Dictionary = models.get(HALL, {}) as Dictionary
	if hall.is_empty():
		return {}
	var empties: Dictionary = hall.get("empties", {}) as Dictionary
	var cols: Array = []
	for c: Variant in hall.get("col", []) as Array:
		cols.append(c)
	for key: String in device_models(data):
		var slot: Dictionary = empties.get("slot_" + key.trim_prefix("gym_"), {}) as Dictionary
		var at: Vector3 = _v(slot.get("pos"))
		var yaw: float = yaw_of(_v(slot.get("forward")))
		var dev: Dictionary = models[key] as Dictionary
		for c: Variant in dev.get("col", []) as Array:
			var d: Dictionary = c as Dictionary
			var center: Vector3 = at + _v(d.get("center")).rotated(Vector3.UP, yaw)
			(
				cols
				. append(
					{
						"name": "%s/%s" % [key, str(d.get("name", ""))],
						"center": _arr(center),
						"half": d.get("half", [0, 0, 0]),
						"yaw": yaw + _n(d.get("yaw", 0.0)),
					}
				)
			)
	var walks: Array = []
	for w: Variant in hall.get("walk", []) as Array:
		var d: Dictionary = w as Dictionary
		var wname: String = str(d.get("name", ""))
		(
			walks
			. append(
				{
					"name": "walk_floor" if wname == "floor" else wname,
					"center": d.get("center", [0, 0, 0]),
					"half": d.get("half", [0, 0]),
					"yaw": d.get("yaw", 0.0),
					"z0": d.get("y0", 0.0),
					"z1": d.get("y1", 0.0),
					"rise_dir": [0, 0],
				}
			)
		)
	var godot: Dictionary = {}
	for k: Variant in empties:
		godot[k] = (empties[k] as Dictionary).get("pos", [0, 0, 0])
	for i: int in LIGHTS.size():
		godot["light_%d" % (i + 1)] = _arr(LIGHTS[i])
	var door: Dictionary = {}
	for d: Variant in hall.get("doors", []) as Array:
		door = {"center": (d as Dictionary).get("center"), "width": (d as Dictionary).get("width")}
		break
	var lo: Vector3 = _v(hall.get("aabb_min"))
	var hi: Vector3 = _v(hall.get("aabb_max"))
	var floor_y: float = 0.0
	for w: Variant in hall.get("walk", []) as Array:
		if str((w as Dictionary).get("name", "")) == "floor":
			floor_y = _n((w as Dictionary).get("y0", 0.0))
	var model: Dictionary = {
		"file": HALL + ".glb",
		"far_glb": HALL_FAR + ".glb",
		"dir": DIR,
		"floor_z": floor_y,
		"ceiling_z": CEILING_Y,
		"col": cols,
		"walk": walks,
		"door": door,
		"empties_godot": godot,
		# Hüllquader in Blender-Achsen (x, y = −z, z oben).
		"min_xyz": [lo.x, -hi.z, lo.y],
		"max_xyz": [hi.x, -lo.z, hi.y],
	}
	return {"models": {HALL: model}}


## Lage der Geräte und Hallen-Punkte aus dem geparsten Manifest.
func load_manifest(data: Dictionary) -> void:
	var models: Dictionary = data.get("models", {}) as Dictionary
	var hall: Dictionary = models.get(HALL, {}) as Dictionary
	var empties: Dictionary = hall.get("empties", {}) as Dictionary
	for k: Variant in empties:
		var e: Dictionary = empties[k] as Dictionary
		hall_points[str(k)] = _v(e.get("pos"))
		hall_forward[str(k)] = _v(e.get("forward"))
	for c: Variant in hall.get("col", []) as Array:
		var cd: Dictionary = c as Dictionary
		var cname: String = str(cd.get("name", "")).trim_prefix("col_")
		if DECO_KEYS.has(cname):
			var half: Vector3 = _v(cd.get("half"))
			deco[cname] = AABB(_v(cd.get("center")) - half, half * 2.0)
	for key: String in device_models(data):
		var m: Dictionary = models[key] as Dictionary
		var d: Device = Device.new()
		d.model = key
		var slot_name: String = "slot_" + key.trim_prefix("gym_")
		var fwd: Vector3 = hall_forward.get(slot_name, Vector3(0.0, 0.0, -1.0))
		d.slot = hall_points.get(slot_name, Vector3.ZERO)
		d.yaw = yaw_of(fwd)
		var dev_empties: Dictionary = m.get("empties", {}) as Dictionary
		for k: Variant in dev_empties:
			var e: Dictionary = dev_empties[k] as Dictionary
			d.points[str(k)] = d.to_hall(_v(e.get("pos")))
		var cam: Dictionary = dev_empties.get("camera_use", {}) as Dictionary
		d.camera_forward = _v(cam.get("forward")).rotated(Vector3.UP, d.yaw).normalized()
		var use: Dictionary = dev_empties.get("use_spot", {}) as Dictionary
		d.use_forward = _v(use.get("forward")).rotated(Vector3.UP, d.yaw).normalized()
		var lo: Vector3 = _v(m.get("aabb_min"))
		var hi: Vector3 = _v(m.get("aabb_max"))
		d.box = AABB(lo, hi - lo)
		for a: Variant in m.get("actions", []) as Array:
			d.actions.append(str((a as Dictionary).get("name", "")))
		d.impact_frame = int(_n(m.get("impact_frame", 0)))
		by_model[key] = d


## Gerät zum Modell-Pfad aus `balance.json` (`gym/gym_bench_press` oder `gym_bench_press`).
func device_for(model: String) -> Device:
	return by_model.get(model.get_file().get_basename(), null) as Device


## Anzahl der Geräte.
func device_count() -> int:
	return by_model.size()
