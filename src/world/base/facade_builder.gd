class_name FacadeBuilder
extends Node3D
## Außenhaut der Basis (`docs/PLAN_BASIS.md` Abschnitt 10, Bausatz `assets/models/base/fassade/`,
## Referenzen `docs/art/ref/fassade/`): baut aus den Raum-Rechtecken (Erdgeschoss und Obergeschoss)
## Sockel mit Warnstreifen, Beton und türkises Wellblech, Fensterbänder mit warmem Innenlicht, Eck-
## pfeiler, Dachkante mit Rinne, Fallrohre, Rohrtrassen, Klimageräte, Lüftungsgitter, Wandleuchten
## und Dachaufbauten. [method plan] ist reine Logik (Liste von Platzierungen, deterministisch nach
## Seed); [method refresh] baut daraus je Modul ein MultiMesh (statisch, ein Draw-Call je Modul).
## Gezeichnet wird nur, wenn ein Außenblick besteht: Kamera außerhalb der Räume (Balkon, freie
## Kamera) oder nahe einem Fenster.
##
## Maße: Die Kit-Wand liegt mittig auf der Raumkante, ihre Außenfläche [constant WALL_PLANE] m
## davor. Wandmodule sind 2 m breit und hoch und werden je Feld (2 m) mit leichter Streckung
## ([member Dictionary] "s") eingepasst. Kanten gegen Türfelder und gegen den Spalt zwischen zwei
## Räumen ([constant KIND_SLIT]) bleiben frei.

const DIR: String = "res://assets/models/base/fassade/"
const M_BETON: String = "fassade_beton_2m"
const M_WELL: String = "fassade_wellblech_2m"
const M_PANEEL: String = "fassade_paneel_dunkel_2m"
const M_FENSTER: String = "fassade_fenster_2m"
const M_GLAS: String = "fassade_glas_2m"
const M_PFEILER: String = "fassade_eckpfeiler_2m"
const M_DACH: String = "fassade_dachkante_2m"
const M_FALLROHR: String = "fassade_fallrohr_2m"
const M_ROHRE: String = "fassade_rohre_2m"
const M_SOCKEL: String = "fassade_sockel_warn_2m"
const M_KLIMA: String = "fassade_klima"
const M_LUEFT: String = "fassade_lueftung"
const M_LAMPE: String = "fassade_wandlampe"
const M_ANTENNE: String = "fassade_antenne"
const M_SCHUESSEL: String = "fassade_schuessel"
const M_KUEBEL: String = "fassade_pflanzkuebel"
const MODULES: PackedStringArray = [
	M_BETON,
	M_WELL,
	M_PANEEL,
	M_FENSTER,
	M_GLAS,
	M_PFEILER,
	M_DACH,
	M_FALLROHR,
	M_ROHRE,
	M_SOCKEL,
	M_KLIMA,
	M_LUEFT,
	M_LAMPE,
	M_ANTENNE,
	M_SCHUESSEL,
	M_KUEBEL,
]

const KIND_EXT: String = "ext"
const KIND_DOOR: String = "door"
const KIND_SLIT: String = "slit"
## Seed der Prop-Verteilung (fest, damit alle Spieler dieselbe Fassade sehen).
const SEED: int = 20261206
## Abstand der Außenfläche der Kit-Wand von der Raumkante (m).
const WALL_PLANE: float = 0.2
const MODULE_M: float = 2.0
const SOCKEL_H: float = 0.5
const PARAPET_H: float = 0.48
const PILLAR_M: float = 0.5
## Betonband über dem Sockel (m) und Wandhöhe (m), ab der die oberste Reihe wieder Beton ist.
const BAND_H: float = 1.2
const HIGH_WALL_M: float = 8.0
## Abstand der Zwischenpfeiler (Felder) in langen Wänden.
const PILLAR_STEP: int = 4
## Kleinste Wandspanne (m), für die noch ein Modul gesetzt wird.
const MIN_SPAN_M: float = 0.45
## Fenster der Hallen (nur Kulisse): Brüstung, Oberkante, Breite, Rastermaß und Rand (m).
const DECOR_SILL: float = 1.2
const DECOR_TOP: float = 2.9
const DECOR_W: float = 8.0
const DECOR_STEP: float = 12.0
const DECOR_PAD: float = 2.0
## Obergeschoss: Fenster-Brüstung und -Oberkante (m über Boden) wie [UpperFloorView].
const UP_SILL: float = 0.9
const UP_TOP: float = 2.9
## Obergeschoss: Fensterband Ost (Lounge, z von bis) bleibt frei (Balkon, Glastür).
const UP_EAST_BAND: Vector2 = Vector2(6.5, 14.5)
## Dach über der Decke (m), wie [RoomLook].
const ROOF_Y: float = 0.03
## Dachfläche: Rand (m) und Fläche je Klimagerät (m²).
const ROOF_MARGIN: float = 1.5
const AC_AREA_M2: float = 120.0
## Sichtprüfung: Takt (s) und Abstand (m) zu einem Fenster, bis zu dem die Fassade zeichnet.
const CHECK_S: float = 0.25
const NEAR_WINDOW_M: float = 6.0
## Vorderseite der Module: Kamera-Entfernung, ab der nichts mehr gezeichnet wird (m).
const DRAW_RANGE_M: float = 160.0

## Platzierungen des aktuellen Standes (siehe [method plan]).
var placements: Array[Dictionary] = []
## Anzahl gezeichneter Dreiecke (alle Instanzen) und Instanzen.
var tris: int = 0
var instances: int = 0

var _defs: Defs = null
var _key: String = ""
var _rects: Array[Rect2] = []
var _windows: Array[Vector3] = []
var _check_t: float = 0.0
var _mesh_cache: Dictionary[String, Mesh] = {}
var _forced: int = -1


## Daten merken ([param defs]); gebaut wird beim ersten [method refresh].
func setup(defs: Defs) -> void:
	name = "Facade"
	_defs = defs
	visible = false


## Gleicht mit dem Spielstand ab: baut neu, wenn sich die freigeschalteten Räume ändern.
func refresh(state: GameState) -> void:
	if _defs == null:
		return
	var key: String = ",".join(state.base.rooms)
	if key == _key:
		return
	_key = key
	rebuild(state.base.rooms)


## Baut die Fassade für die Raumliste [param unlocked] neu.
func rebuild(unlocked: PackedStringArray) -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	placements = plan(_defs, unlocked, SEED)
	_rects.clear()
	_windows.clear()
	for r: DefsBase.RoomDef in _defs.base.rooms:
		if unlocked.has(r.id):
			_rects.append(BaseRoomsView.room_rect(r))
	var groups: Dictionary[String, Array] = {}
	for p: Dictionary in placements:
		var m: String = p["m"] as String
		if not groups.has(m):
			groups[m] = []
		(groups[m] as Array).append(p)
		if p["kind"] == "window" and p["real"] as bool:
			_windows.append(p["p"] as Vector3)
	tris = 0
	instances = 0
	for m: String in groups:
		_add_multi(m, groups[m] as Array)
	_extras(unlocked)
	_check_t = 0.0
	_apply_visibility()


## Gerade Sichtbarkeit (-1 = automatisch, 0 aus, 1 an); für Screenshots und Tests.
func force_visible(mode: int) -> void:
	_forced = mode
	_apply_visibility()


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t > 0.0:
		return
	_check_t = CHECK_S
	_apply_visibility()


## Außenblick: Kamera außerhalb aller Räume oder nahe einem Fenster.
func _apply_visibility() -> void:
	if _forced >= 0:
		visible = _forced == 1
		return
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or placements.is_empty():
		visible = false
		return
	visible = outside_view(cam.global_position, _rects, _windows)


## Gilt für den Kamerapunkt [param at] ein Außenblick? Außerhalb aller [param rects] (Weltrechtecke
## der freigeschalteten Räume, mit Wandstärke) oder höchstens [constant NEAR_WINDOW_M] von einem der
## Fenster ([param windows], Weltpunkte).
static func outside_view(at: Vector3, rects: Array[Rect2], windows: Array[Vector3]) -> bool:
	var p: Vector2 = Vector2(at.x, at.z)
	var inside: bool = false
	for r: Rect2 in rects:
		if r.grow(WALL_PLANE).has_point(p):
			inside = true
			break
	if not inside:
		return true
	for w: Vector3 in windows:
		if at.distance_to(w) <= NEAR_WINDOW_M:
			return true
	return false


# --- Bau aus der Planung ----------------------------------------------------------------------


func _add_multi(module: String, list: Array) -> void:
	var mesh: Mesh = module_mesh(module)
	if mesh == null:
		return
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i: int in list.size():
		var p: Dictionary = list[i] as Dictionary
		var rot: Basis = Basis(Vector3.UP, p["yaw"] as float) * Basis.from_scale(p["s"] as Vector3)
		mm.set_instance_transform(i, Transform3D(rot, p["p"] as Vector3))
	var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
	node.name = module
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = DRAW_RANGE_M
	add_child(node)
	tris += AssetMeshes.triangle_count(mesh) * list.size()
	instances += list.size()


## Mesh des Moduls: Toon-Material für Flächen, Innenlicht-Flächen (Slot "emit") unbeleuchtet.
func module_mesh(module: String) -> Mesh:
	if _mesh_cache.has(module):
		return _mesh_cache[module]
	var path: String = DIR + module + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path) as PackedScene
	var root: Node = scene.instantiate() if scene != null else null
	if root == null:
		return null
	var mesh: Mesh = null
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null:
			mesh = mi.mesh.duplicate() as Mesh
			break
	root.free()
	if mesh == null:
		return null
	for s: int in mesh.get_surface_count():
		var src: StandardMaterial3D = mesh.surface_get_material(s) as StandardMaterial3D
		if src == null:
			continue
		if src.emission_enabled or src.resource_name.contains("emit"):
			var lit: StandardMaterial3D = src.duplicate() as StandardMaterial3D
			lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lit.emission_enabled = false
			mesh.surface_set_material(s, lit)
		else:
			mesh.surface_set_material(s, AssetMeshes.toon_scene_material(src))
	_mesh_cache[module] = mesh
	return mesh


## Holz-Untersicht mit Spots unter dem Balkon (Referenz: auskragende Platte mit warmen Spots).
func _extras(unlocked: PackedStringArray) -> void:
	if not UpperFloor.enabled(_defs) or not unlocked.has(_defs.base.upper.room):
		return
	var plat: Rect2 = UpperFloor.platform(_defs)
	var y0: float = UpperFloor.level_m(_defs) - UpperFloor.BALCONY_SLAB_M - 0.012
	var b: RoomBatch = RoomBatch.new()
	b.slab(RoomMats.tiled("plywood", 3), plat, y0, false)
	var lamp: Material = RoomMats.glow(Color(1.0, 0.86, 0.6), 2.0)
	for k: int in 3:
		var z: float = plat.position.y + plat.size.y * (float(k) + 0.5) / 3.0
		b.box(lamp, Vector3(plat.end.x - 0.5, y0 - 0.01, z), Vector3(0.16, 0.02, 0.16))
	b.flush(self, "BalconyUnderside")


# --- Planung (reine Logik) ---------------------------------------------------------------------


## Alle Platzierungen der Außenhaut für die freigeschalteten Räume [param unlocked], deterministisch
## nach [param seed_value]. Je Eintrag: `m` (Modul), `p` (Position, unten Mitte), `yaw`, `s`
## (Skalierung), `kind` (`wall`, `window`, `pillar`, `sockel`, `roof`, `prop`, `pot`), `real`
## (Fenster mit echtem Gegenstück im Raum), `room`, `side` (`N`, `S`, `E`, `W` Außenwand, `C` Ecke,
## `R` Dach), `a0`, `a1` (Spanne entlang der Wand in m) und `foot` (Grundriss, Weltrechteck).
static func plan(defs: Defs, unlocked: PackedStringArray, seed_value: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var upper: Rect2 = Rect2()
	var floor_m: float = 0.0
	if UpperFloor.enabled(defs) and unlocked.has(defs.base.upper.room):
		upper = UpperFloor.shell(defs)
		floor_m = UpperFloor.level_m(defs)
	for r: DefsBase.RoomDef in defs.base.rooms:
		if r.storey == 0 and unlocked.has(r.id):
			_room(out, defs, unlocked, r, upper, floor_m, seed_value)
	if upper.has_area():
		_upper(out, defs, upper, floor_m)
	return out


## Seiten eines Rechtecks: id, nach außen zeigende Richtung, Linie, Beginn, Feldzahl, Lauf in x?
static func sides(rect: Rect2) -> Array[Dictionary]:
	var nx: int = roundi(rect.size.x / MODULE_M)
	var nz: int = roundi(rect.size.y / MODULE_M)
	return [
		{
			"id": "S",
			"n": Vector2(0, -1),
			"line": rect.position.y,
			"a0": rect.position.x,
			"count": nx,
			"ax": true
		},
		{
			"id": "N",
			"n": Vector2(0, 1),
			"line": rect.end.y,
			"a0": rect.position.x,
			"count": nx,
			"ax": true
		},
		{
			"id": "W",
			"n": Vector2(-1, 0),
			"line": rect.position.x,
			"a0": rect.position.y,
			"count": nz,
			"ax": false
		},
		{
			"id": "E",
			"n": Vector2(1, 0),
			"line": rect.end.x,
			"a0": rect.position.y,
			"count": nz,
			"ax": false
		},
	]


## Weltpunkt auf einer Seite: [param a] entlang der Kante, [param off] m nach außen.
static func edge_point(sd: Dictionary, a: float, off: float) -> Vector2:
	var n: Vector2 = sd["n"] as Vector2
	var line: float = sd["line"] as float
	if sd["ax"] as bool:
		return Vector2(a, line + n.y * off)
	return Vector2(line + n.x * off, a)


## Art des Kantenfelds [param i] einer Seite: [constant KIND_DOOR] (Türfeld in der Wandspalte),
## [constant KIND_SLIT] (gegenüber liegt ein offener Raum, Spalt) oder [constant KIND_EXT].
static func field_kind(defs: Defs, unlocked: PackedStringArray, sd: Dictionary, i: int) -> String:
	var a: float = (sd["a0"] as float) + MODULE_M * (float(i) + 0.5)
	var gap: Vector2 = edge_point(sd, a, 1.0)
	var far: Vector2 = edge_point(sd, a, 3.0)
	var gc: Vector2i = FactoryWorks.cell_at(gap.x, gap.y)
	if BaseRooms.door_at(defs.base, gc.x, gc.y) != null:
		return KIND_DOOR
	var fc: Vector2i = FactoryWorks.cell_at(far.x, far.y)
	if BaseRooms.open_room_at(defs.base, unlocked, fc.x, fc.y) != null:
		return KIND_SLIT
	return KIND_EXT


## Alle Kantenfelder der Außenhaut des Raums [param r]: {side, i, kind, a0, a1, under}.
static func edge_fields(
	defs: Defs, unlocked: PackedStringArray, r: DefsBase.RoomDef, upper: Rect2
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for sd: Dictionary in sides(BaseRoomsView.room_rect(r)):
		for i: int in sd["count"] as int:
			var a0: float = (sd["a0"] as float) + MODULE_M * float(i)
			var mid: Vector2 = edge_point(sd, a0 + MODULE_M * 0.5, -1.0)
			(
				out
				. append(
					{
						"side": sd["id"],
						"i": i,
						"kind": field_kind(defs, unlocked, sd, i),
						"a0": a0,
						"a1": a0 + MODULE_M,
						"under": upper.has_area() and upper.grow(0.1).has_point(mid),
					}
				)
			)
	return out


static func _room(
	out: Array[Dictionary],
	defs: Defs,
	unlocked: PackedStringArray,
	r: DefsBase.RoomDef,
	upper: Rect2,
	floor_m: float,
	seed_value: int
) -> void:
	var rect: Rect2 = BaseRoomsView.room_rect(r)
	var h: float = float(r.height_cm) * 0.01
	var fields: Array[Dictionary] = edge_fields(defs, unlocked, r, upper)
	var windows: Array[Dictionary] = []
	if r.look != "":
		windows = RoomProps.windows(r.look, rect, h)
	for sd: Dictionary in sides(rect):
		var sid: String = sd["id"] as String
		var mine: Array[Dictionary] = []
		for f: Dictionary in fields:
			if f["side"] == sid:
				mine.append(f)
		_runs(out, sd, mine, windows, r, h, floor_m, seed_value)
	_corners(out, rect, fields, r, h, floor_m, upper)
	_roof(out, defs, r, rect, h, upper, seed_value)


## Läufe zusammenhängender Außenfelder gleicher Höhe einer Seite, in Wand- und Fenstersäulen.
static func _runs(
	out: Array[Dictionary],
	sd: Dictionary,
	fields: Array[Dictionary],
	windows: Array[Dictionary],
	r: DefsBase.RoomDef,
	h: float,
	floor_m: float,
	seed_value: int
) -> void:
	var i: int = 0
	while i < fields.size():
		var f: Dictionary = fields[i]
		if f["kind"] != KIND_EXT:
			i += 1
			continue
		var j: int = i
		while (
			j + 1 < fields.size()
			and fields[j + 1]["kind"] == KIND_EXT
			and fields[j + 1]["under"] == f["under"]
		):
			j += 1
		var under: bool = f["under"] as bool
		var ctx: Dictionary = {
			"sd": sd,
			"room": r.id,
			"top": floor_m if under else h,
			"dach": not under,
			"base": 0.0,
			"mode": "eg",
			"seed": seed_value,
			"real": r.look != "",
		}
		var lo: float = f["a0"] as float
		var hi: float = fields[j]["a1"] as float
		_run(out, ctx, lo, hi, _run_windows(sd, windows, lo, hi, r, ctx["top"] as float))
		i = j + 1


## Fensterspannen im Lauf [param lo]..[param hi]: echte Fenster (Raum mit Look), sonst Kulisse.
static func _run_windows(
	sd: Dictionary,
	windows: Array[Dictionary],
	lo: float,
	hi: float,
	r: DefsBase.RoomDef,
	top: float
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if r.look != "":
		for w: Dictionary in windows:
			if w["wall"] != sd["id"]:
				continue
			var a: float = maxf(lo, (w["mid"] as float) - (w["w"] as float) * 0.5)
			var z: float = minf(hi, (w["mid"] as float) + (w["w"] as float) * 0.5)
			if z - a >= MIN_SPAN_M:
				out.append(
					{"lo": a, "hi": z, "wins": [Vector2(w["sill"] as float, w["top"] as float)]}
				)
		return out
	if top < 3.2:
		return out
	var rows: Array[Vector2] = [Vector2(DECOR_SILL, DECOR_TOP)]
	if top >= 8.0:
		rows.append(Vector2(4.4, 6.1))
	var a0: float = lo + DECOR_PAD
	while a0 + DECOR_W <= hi - 1.0:
		out.append({"lo": a0, "hi": a0 + DECOR_W, "wins": rows})
		a0 += DECOR_STEP
	return out


## Ein Lauf: Säulen (Wand oder Fenster) lückenlos von [param lo] bis [param hi].
static func _run(
	out: Array[Dictionary], ctx: Dictionary, lo: float, hi: float, wins: Array[Dictionary]
) -> void:
	var cuts: Array[Dictionary] = []
	var cur: float = lo
	wins.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return (a["lo"] as float) < (b["lo"] as float)
	)
	for w: Dictionary in wins:
		if (w["lo"] as float) - cur >= MIN_SPAN_M:
			cuts.append({"lo": cur, "hi": w["lo"], "wins": []})
		cuts.append(w)
		cur = w["hi"] as float
	if hi - cur >= MIN_SPAN_M:
		cuts.append({"lo": cur, "hi": hi, "wins": []})
	for c: Dictionary in cuts:
		_column(out, ctx, c["lo"] as float, c["hi"] as float, c["wins"] as Array)


## Eine Säule [param lo]..[param hi] in Feldern zu etwa 2 m: Sockel, Wandreihen, Fenster,
## Dachkante, Props.
static func _column(
	out: Array[Dictionary], ctx: Dictionary, lo: float, hi: float, wins: Array
) -> void:
	var n: int = maxi(roundi((hi - lo) / MODULE_M), 1)
	var w: float = (hi - lo) / float(n)
	var top: float = ctx["top"] as float
	var base: float = ctx["base"] as float
	var eg: bool = ctx["mode"] == "eg"
	var dach: bool = ctx["dach"] as bool
	var parapet: float = PARAPET_H if dach else 0.0
	for k: int in n:
		var c: float = lo + w * (float(k) + 0.5)
		var y: float = base
		if eg:
			_put(out, ctx, M_SOCKEL, c, w, y, SOCKEL_H / 0.5, "sockel", 0.0)
			y += SOCKEL_H
		var first: bool = eg
		if eg and wins.is_empty() and top - y > BAND_H + 0.6:
			_rows(out, ctx, c, w, y, y + BAND_H, true, false)
			y += BAND_H
			first = false
		for win: Variant in wins:
			var v: Vector2 = win as Vector2
			var sill: float = base + v.x
			var tp: float = base + v.y
			_rows(out, ctx, c, w, y, sill, first, false)
			first = false
			var glass: bool = ctx["mode"] == "og"
			_put(
				out,
				ctx,
				M_GLAS if glass else M_FENSTER,
				c,
				w,
				sill,
				(tp - sill) / MODULE_M,
				"window",
				0.0
			)
			y = tp
		_rows(out, ctx, c, w, y, top, first, top >= HIGH_WALL_M)
		if dach:
			_put(out, ctx, M_DACH, c, w, top, 1.0, "wall", 0.0)
		if wins.is_empty() and eg:
			_props(out, ctx, c, w, k, base + SOCKEL_H, top)
		if wins.is_empty() and k > 0 and k % PILLAR_STEP == 0:
			_pillar(out, ctx, lo + w * float(k), top - base + parapet)


## Wandreihen von [param y0] bis [param y1]: unten Beton (wenn [param bottom]), darüber Wellblech;
## im Obergeschoss dunkle Paneele.
static func _rows(
	out: Array[Dictionary],
	ctx: Dictionary,
	c: float,
	w: float,
	y0: float,
	y1: float,
	bottom: bool,
	cap: bool
) -> void:
	var span: float = y1 - y0
	if span < 0.25:
		return
	var rows: int = maxi(roundi(span / MODULE_M), 1)
	var rh: float = span / float(rows)
	for j: int in rows:
		var m: String = M_PANEEL
		if ctx["mode"] == "eg":
			m = M_BETON if (j == 0 and bottom) or (cap and rows >= 2 and j == rows - 1) else M_WELL
		_put(out, ctx, m, c, w, y0 + rh * float(j), rh / MODULE_M, "wall", 0.0)


## Wandprop je nach Würfel (deterministisch je Seite und Feld).
static func _props(
	out: Array[Dictionary], ctx: Dictionary, c: float, w: float, k: int, y: float, top: float
) -> void:
	if top - y < 2.4 or w < 1.4:
		return
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var sd: Dictionary = ctx["sd"] as Dictionary
	rng.seed = hash([ctx["seed"], ctx["room"], sd["id"], roundi(c * 2.0), k])
	var roll: float = rng.randf()
	if roll < 0.14:
		_pipe(out, ctx, M_FALLROHR, c + rng.randf_range(-0.5, 0.5), y, top - 0.2)
	elif roll < 0.22:
		_pipe(out, ctx, M_ROHRE, c, y, top - 0.2)
	elif roll < 0.34 and top >= 3.4:
		_put(out, ctx, M_KLIMA, c, 1.0, 1.3, 1.0, "prop", 0.1, 1.0)
	elif roll < 0.46:
		_put(out, ctx, M_LUEFT, c, 1.0, y + 0.3, 1.0, "prop", 0.06, 1.0)
	elif roll < 0.60:
		_put(out, ctx, M_LAMPE, c, 1.0, minf(top - 0.7, y + 2.2), 1.0, "prop", 0.0, 1.0)


static func _pipe(
	out: Array[Dictionary], ctx: Dictionary, m: String, c: float, y0: float, y1: float
) -> void:
	var span: float = y1 - y0
	var rows: int = maxi(roundi(span / MODULE_M), 1)
	var rh: float = span / float(rows)
	for j: int in rows:
		_put(out, ctx, m, c, 1.0, y0 + rh * float(j), rh / MODULE_M, "prop", 0.0, 1.0)


## Zwischenpfeiler an der Wand: Mitte [param a] entlang der Kante, Höhe [param height].
static func _pillar(out: Array[Dictionary], ctx: Dictionary, a: float, height: float) -> void:
	var sd: Dictionary = ctx["sd"] as Dictionary
	var base: float = ctx["base"] as float
	var rows: int = maxi(roundi(height / MODULE_M), 1)
	var rh: float = height / float(rows)
	var p2: Vector2 = edge_point(sd, a, PILLAR_M * 0.5)
	for j: int in rows:
		(
			out
			. append(
				{
					"m": M_PFEILER,
					"p": Vector3(p2.x, base + rh * float(j), p2.y),
					"yaw": _yaw(sd["n"] as Vector2),
					"s": Vector3(1.0, rh / MODULE_M, 1.0),
					"kind": "pillar",
					"room": ctx["room"],
					"side": sd["id"],
					"a0": a - PILLAR_M * 0.5,
					"a1": a + PILLAR_M * 0.5,
					"foot": _foot(sd, a - PILLAR_M * 0.5, a + PILLAR_M * 0.5, 0.0, PILLAR_M),
				}
			)
		)


## Gierwinkel, der die Modulfront (−z) in Richtung [param n] (x/z) dreht.
static func _yaw(n: Vector2) -> float:
	return atan2(-n.x, -n.y)


## Grundrissrechteck zwischen den Entlang-Werten [param a0], [param a1] und den Abständen
## [param o0], [param o1] nach außen (von der Raumkante aus).
static func _foot(sd: Dictionary, a0: float, a1: float, o0: float, o1: float) -> Rect2:
	var p: Vector2 = edge_point(sd, a0, o0)
	var q: Vector2 = edge_point(sd, a1, o1)
	return Rect2(p, Vector2.ZERO).expand(q)


## Platziert ein Modul: Mitte [param c] entlang der Kante, Breite [param w], Höhe [param y],
## [param sy] in y, Tiefe [param depth] (nur Grundriss); [param sx_fixed] > 0 hält die Breite.
static func _put(
	out: Array[Dictionary],
	ctx: Dictionary,
	m: String,
	c: float,
	w: float,
	y: float,
	sy: float,
	kind: String,
	depth: float,
	sx_fixed: float = 0.0
) -> void:
	var sd: Dictionary = ctx["sd"] as Dictionary
	var n: Vector2 = sd["n"] as Vector2
	var wide: float = sx_fixed if sx_fixed > 0.0 else w
	var p2: Vector2 = edge_point(sd, c, WALL_PLANE)
	var sx: float = 1.0 if sx_fixed > 0.0 else w / MODULE_M
	var d: float = maxf(depth, 0.18) + WALL_PLANE
	(
		out
		. append(
			{
				"m": m,
				"p": Vector3(p2.x, y, p2.y),
				"yaw": _yaw(n),
				"s": Vector3(sx, sy, 1.0),
				"kind": kind,
				"real": ctx.get("real", false),
				"room": ctx["room"],
				"side": sd["id"],
				"a0": c - wide * 0.5,
				"a1": c + wide * 0.5,
				"foot":
				_foot(sd, c - wide * 0.5, c + wide * 0.5, 0.0, d + (0.55 if m == M_KLIMA else 0.0)),
			}
		)
	)


## Eckpfeiler an den Ecken des Raums, an denen mindestens ein angrenzendes Endfeld Außenfeld ist.
static func _corners(
	out: Array[Dictionary],
	rect: Rect2,
	fields: Array[Dictionary],
	r: DefsBase.RoomDef,
	h: float,
	floor_m: float,
	upper: Rect2
) -> void:
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var corner: Vector2 = Vector2(
				rect.end.x if sx > 0 else rect.position.x, rect.end.y if sz > 0 else rect.position.y
			)
			var ext: bool = (
				_end_ext(fields, "N" if sz > 0 else "S", sx > 0)
				or _end_ext(fields, "E" if sx > 0 else "W", sz > 0)
			)
			if not ext:
				continue
			var inner: Vector2 = corner - Vector2(float(sx), float(sz))
			var under: bool = upper.has_area() and upper.grow(0.1).has_point(inner)
			var top: float = floor_m if under else h + PARAPET_H
			_corner_stack(out, corner, Vector2(float(sx), float(sz)), 0.0, top, r.id)


## Ist das Endfeld ([param last] = hinteres Ende) der Seite [param sid] ein Außenfeld?
static func _end_ext(fields: Array[Dictionary], sid: String, last: bool) -> bool:
	var pick: Dictionary = {}
	for f: Dictionary in fields:
		if f["side"] != sid:
			continue
		if pick.is_empty() or ((f["i"] as int) > (pick["i"] as int)) == last:
			pick = f
	return not pick.is_empty() and pick["kind"] == KIND_EXT


## Pfeilerstapel auf der Ecke [param corner], nach außen in Richtung [param dir] (±1, ±1).
static func _corner_stack(
	out: Array[Dictionary], corner: Vector2, dir: Vector2, y0: float, y1: float, room: String
) -> void:
	var rows: int = maxi(roundi((y1 - y0) / MODULE_M), 1)
	var rh: float = (y1 - y0) / float(rows)
	var c: Vector2 = corner + dir * PILLAR_M * 0.5
	for j: int in rows:
		(
			out
			. append(
				{
					"m": M_PFEILER,
					"p": Vector3(c.x, y0 + rh * float(j), c.y),
					"yaw": 0.0,
					"s": Vector3(1.0, rh / MODULE_M, 1.0),
					"kind": "pillar",
					"room": room,
					"side": "C",
					"a0": corner.x,
					"a1": corner.y,
					"foot": Rect2(corner, Vector2.ZERO).expand(corner + dir * PILLAR_M),
				}
			)
		)


## Dachaufbauten: Klimageräte (nach Fläche), Antenne und Schüssel auf Hallen bzw. nach Würfel.
static func _roof(
	out: Array[Dictionary],
	defs: Defs,
	r: DefsBase.RoomDef,
	rect: Rect2,
	h: float,
	upper: Rect2,
	seed_value: int
) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([seed_value, r.id, "roof"])
	var area: Rect2 = rect.grow(-ROOF_MARGIN)
	var avoid: Array[Rect2] = [r.ceiling_hole.grow(0.6)]
	if upper.has_area():
		avoid.append(upper.grow(1.2))
	for d: DefsBase.DoorDef in defs.base.doors:
		for c: Vector2i in d.cells:
			avoid.append(FactoryWorks.rect_world(c.x, c.y, Vector2i(1, 1)))
	var wants: Array[String] = []
	for _i: int in clampi(floori(rect.get_area() / AC_AREA_M2), 0, 4):
		wants.append(M_KLIMA)
	if h >= 8.0 and rng.randf() < 0.7:
		wants.append(M_ANTENNE)
	if rng.randf() < 0.4:
		wants.append(M_SCHUESSEL)
	for m: String in wants:
		for _try: int in 12:
			var at: Vector2 = Vector2(
				rng.randf_range(area.position.x, area.end.x),
				rng.randf_range(area.position.y, area.end.y)
			)
			var foot: Rect2 = Rect2(at - Vector2(0.9, 0.9), Vector2(1.8, 1.8))
			var ok: bool = area.has_area()
			for a: Rect2 in avoid:
				if a.intersects(foot):
					ok = false
			if not ok:
				continue
			(
				out
				. append(
					{
						"m": m,
						"p": Vector3(at.x, h + ROOF_Y, at.y),
						"yaw": float(rng.randi_range(0, 3)) * PI * 0.5,
						"s": Vector3.ONE,
						"kind": "roof",
						"room": r.id,
						"side": "R",
						"a0": at.x,
						"a1": at.y,
						"foot": foot,
					}
				)
			)
			avoid.append(foot)
			break


## Obergeschoss: Außenhaut aus dunklen Paneelen, Glasfront im Büro (Nord), Dachkante, Eckpfeiler und
## Pflanzkübel auf dem Balkon. Das Fensterband Ost (Lounge, Balkontür) bleibt frei.
static func _upper(out: Array[Dictionary], defs: Defs, sh: Rect2, floor_m: float) -> void:
	var h: float = UpperFloor.height_m(defs)
	var rid: String = defs.base.upper.room
	for sd: Dictionary in sides(sh):
		var sid: String = sd["id"] as String
		var ctx: Dictionary = {
			"sd": sd,
			"room": rid,
			"top": floor_m + h,
			"dach": true,
			"base": floor_m,
			"mode": "og",
			"seed": SEED,
		}
		var lo: float = sd["a0"] as float
		var hi: float = lo + float(sd["count"] as int) * MODULE_M
		if sid == "E":
			_run(out, ctx, lo, UP_EAST_BAND.x, [])
			_run(out, ctx, UP_EAST_BAND.y, hi, [])
		elif sid == "N":
			var win: Array[Vector2] = [Vector2(UP_SILL, UP_TOP)]
			_run(out, ctx, lo, hi, [{"lo": lo + 0.8, "hi": hi - 0.8, "wins": win}])
		else:
			_run(out, ctx, lo, hi, [])
	for sx: int in [-1, 1]:
		for sz: int in [-1, 1]:
			var corner: Vector2 = Vector2(
				sh.end.x if sx > 0 else sh.position.x, sh.end.y if sz > 0 else sh.position.y
			)
			_corner_stack(
				out, corner, Vector2(float(sx), float(sz)), floor_m, floor_m + h + PARAPET_H, rid
			)
	# Pflanzkübel an der Wand des Balkons, links und rechts der Glastür.
	var plat: Rect2 = UpperFloor.platform(defs)
	for z: float in [plat.position.y + 0.55, plat.end.y - 0.55]:
		(
			out
			. append(
				{
					"m": M_KUEBEL,
					"p": Vector3(plat.position.x + 0.75, floor_m, z),
					"yaw": 0.0,
					"s": Vector3.ONE,
					"kind": "pot",
					"room": rid,
					"side": "E",
					"a0": z,
					"a1": z,
					"foot": Rect2(Vector2(plat.position.x + 0.45, z - 0.3), Vector2(0.6, 0.6)),
				}
			)
		)
