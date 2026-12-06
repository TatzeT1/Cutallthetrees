class_name FactoryPartsView
extends Node3D
## Bauteile des Werks in der Welt (M5.9 Teil 2, Paket E; `docs/HOLZWIRTSCHAFT.md` 10.2): alle Teile
## einer [FactoryMap] als MultiMesh je Modell (eine Fläche je Material, [FactoryMeshes]), nach
## Chunks der Karte geführt und je Teil in Nah oder Fern einsortiert: Teile weiter als
## [constant FAR_M] vom Spieler stehen im `_far`-MultiMesh (fehlt es, im Nah-Modell ohne
## Schatten). Neu einsortiert wird alle [constant SORT_S] s, wenn sich der Spieler mehr als
## [constant SORT_MOVE] m bewegt hat; ganze Chunks (≤ 64 m) wandern ohne Einzelprüfung.
## Bandstufen zeigen farbige Streifen an den Seitenschienen (Mk1 gelb … Mk4 rot, nah, ein
## MultiMesh mit Instanzfarben). Fehlende Modelle erscheinen als Ersatz-Quader (Blender-Liste 14).
## Reine Ansicht: liest nur Karte und Simulation; Kinder tragen Weltkoordinaten.

## Entfernung (m), ab der ein Teil das Fern-Modell zeigt.
const FAR_M: float = 150.0
## Stützen unter Etagen (rein optisch) und die Schürzen-Platte am Hang.
const SUPPORT_MODEL: String = "build/foundation_support"
const SKIRT_MODEL: String = "build/foundation_4x4_skirt"
## Halbe Stützen-Dicke: so weit rückt eine Stütze am Plattenrand nach innen.
const SUPPORT_INSET: float = 0.5
## Ab dieser Unebenheit (m) steht ein Fundament der Ebene 1 auf der Schürze.
const SKIRT_RELIEF_M: float = 0.15
const SORT_S: float = 0.5
const SORT_MOVE: float = 16.0
## Streifen der Bandstufen nur bis zu dieser Entfernung (m).
const STRIPE_M: float = 60.0
const STRIPE_LEN: float = 1.0
const STRIPE_OFFSET: float = 0.5
const STRIPE_COLORS: Array[Color] = [
	Color(0.95, 0.78, 0.15),
	Color(0.25, 0.75, 0.3),
	Color(0.25, 0.5, 0.95),
	Color(0.9, 0.22, 0.2),
]
## Einheiten je Meter (240 E = 2 m); Band-Gummi läuft mit dieser Umrechnung.
const U_PER_M: float = 120.0
## Das Gummi-UV läuft ein Mal je [constant UV_M] Meter.
const UV_M: float = 2.0
## Typen ohne Schatten (flach oder klein): Bänder und Verteiler.
const NO_SHADOW_KINDS: PackedStringArray = ["belt", "splitter", "overflow", "sorter", "merger"]
const KIND_COLORS: Dictionary[String, Color] = {
	"storage": Color(0.55, 0.45, 0.32),
	"station": Color(0.45, 0.5, 0.6),
	"foundation": Color(0.62, 0.62, 0.6),
	"machine": Color(0.5, 0.52, 0.55),
	"plant": Color(0.55, 0.4, 0.35),
	"tank": Color(0.7, 0.55, 0.3),
	"node": Color(0.4, 0.45, 0.5),
	"intake": Color(0.5, 0.4, 0.3),
}
## Bandleuchte (LED-Streifen) an jedem so-und-so-vielten Band, kühlweiß.
const BELT_LAMP_EVERY: int = 3
const BELT_LAMP: Color = Color(0.72, 0.95, 1.0)
## Lampenfarbe je Teilart (nachts Lichtpunkte, [NightLights]).
const LAMP_COLORS: Dictionary[String, Color] = {
	"machine": Color(1.0, 0.82, 0.5),
	"plant": Color(1.0, 0.6, 0.3),
	"station": Color(0.6, 0.9, 1.0),
	"intake": Color(1.0, 0.85, 0.6),
	"storage": Color(1.0, 0.9, 0.7),
}
const KIND_HEIGHTS: Dictionary[String, float] = {
	"storage": 1.6,
	"station": 2.4,
	"foundation": 1.0,
	"machine": 3.0,
	"plant": 6.0,
	"tank": 2.0,
	"node": 2.5,
	"intake": 2.5,
}

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var sim: FactorySim = null
## Geländehöhe (x, z) → m; ungültig: 0.
var ground: Callable = Callable()
## Ausbaustufe der Basis (B15): Schacht-Modell je Stufe (S1/S2 `wood_chute_s1`, S3/S4 `_s3`).
var base_stage: int = 1

var _rev: int = -1
var _sets: Dictionary[String, ModelSet] = {}
var _chunks: Array[Chunk] = []
var _xf: Dictionary[int, Transform3D] = {}
var _top: Dictionary[int, float] = {}
var _mirror: Dictionary[int, bool] = {}
var _stripe_at: PackedVector2Array = []
var _stripe_xf: Array[Transform3D] = []
var _stripe_col: PackedColorArray = []
var _stripes: MultiMeshInstance3D = null
## Lampen-Orte (M5.13 Punkt 4): über Maschinen, Kraftwerken, Stationen, Annahmen und Lagern
## (Weltkoordinaten dieser Ansicht) und die Mitten der Bänder (Regen-Spritzer).
var _lamp_at: PackedVector3Array = []
var _lamp_col: PackedColorArray = []
var _belt_at: PackedVector3Array = []
var _since: float = 0.0
var _sort_eye: Vector3 = Vector3(1.0e9, 0.0, 0.0)
var _dirty: bool = true
var _sup: Dictionary = {}
## Stützen bis zum Boden unter hängenden Platten und Rampen (Paket W1):
## Ecke -> [Richtung, Unterkante, Teil].
var _posts: Dictionary = {}
var _eye: Vector3 = Vector3.ZERO
## Teil → [Chunk, Modell-Schlüssel, Index] und die ausgeblendeten Teile (Betriebsanimation, K3)
## mit ihren Original-Transformationen.
var _where: Dictionary[int, Array] = {}
var _hidden: Dictionary[int, PackedFloat32Array] = {}


## Ein Modell mit seinen beiden Stufen.
class ModelSet:
	extends RefCounted
	var key: String = ""
	var near_mesh: Mesh = null
	var far_mesh: Mesh = null
	var shadows: bool = true
	var near: MultiMeshInstance3D = null
	var far: MultiMeshInstance3D = null
	var count: int = 0


## Teile eines Chunks je Modell: 12 Floats je Teil und die Mitten.
class Chunk:
	extends RefCounted
	var lo: Vector2 = Vector2.ZERO
	var hi: Vector2 = Vector2.ZERO
	var xf: Dictionary[String, PackedFloat32Array] = {}
	var at: Dictionary[String, PackedVector2Array] = {}


## Verbindet die Ansicht mit Karte und Simulation (beide dürfen sich ändern; [member map] wird
## über seine Revision beobachtet).
func bind(p_map: FactoryMap, p_sim: FactorySim, p_fd: DefsFactory3.Factory3Def) -> void:
	map = p_map
	sim = p_sim
	fd = p_fd
	_rev = -1
	_dirty = true


## Setzt die Basis-Stufe; ein Wechsel des Schacht-Modells baut die Teile neu auf.
func set_base_stage(stage: int) -> void:
	if stage == base_stage:
		return
	base_stage = stage
	_rev = -1


## Schacht-Modell der Stufe: ab Stufe 3 die saubere Fabrik-Variante.
static func chute_model(model: String, stage: int) -> String:
	if model == "base/wood_chute_s1" and stage >= 3:
		return "base/wood_chute_s3"
	return model


## Pro Frame: [param eye] Weltposition des Spielers (x, y, z).
func update(dt: float, eye: Vector3) -> void:
	if map == null or fd == null:
		return
	_eye = eye
	if map.rev != _rev:
		_rebuild()
		_dirty = true
	_since += dt
	if _dirty or (_since >= SORT_S and eye.distance_to(_sort_eye) > SORT_MOVE):
		resort(eye)


## Lampen-Orte und -Farben (Weltkoordinaten dieser Ansicht; [NightLights]).
func lamp_data() -> Array:
	return [_lamp_at, _lamp_col]


## Mitten der Bänder (Weltkoordinaten dieser Ansicht, knapp über dem Gummi) für Regen-Spritzer.
func belt_spots() -> PackedVector3Array:
	return _belt_at


## Blendet genau die Teile [param ids] im Nah-/Fern-MultiMesh aus (Null-Skalierung); eine
## animierte Szene zeigt sie stattdessen ([FactoryAnimView]). Nicht genannte erscheinen wieder.
func set_hidden(ids: PackedInt32Array) -> void:
	var want: Dictionary[int, bool] = {}
	for id: int in ids:
		want[id] = true
	var changed: bool = false
	for id: int in _hidden.keys():
		if not want.has(id):
			_write_floats(id, _hidden[id])
			_hidden.erase(id)
			changed = true
	for id: int in want:
		if _hidden.has(id) or not _where.has(id):
			continue
		var w: Array = _where[id]
		var xs: PackedFloat32Array = (w[0] as Chunk).xf[w[1] as String]
		var o: int = (w[2] as int) * FactoryMm.XF
		var orig: PackedFloat32Array = xs.slice(o, o + FactoryMm.XF)
		var flat: PackedFloat32Array = orig.duplicate()
		for k: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
			flat[k] = 0.0
		_hidden[id] = orig
		_write_floats(id, flat)
		changed = true
	if changed:
		_dirty = true


## true, wenn Teil [param id] gerade ausgeblendet ist (Tests).
func is_hidden(id: int) -> bool:
	return _hidden.has(id)


func _write_floats(id: int, floats: PackedFloat32Array) -> void:
	var w: Array = _where.get(id, [])
	if w.is_empty():
		return
	var chunk: Chunk = w[0]
	var xs: PackedFloat32Array = chunk.xf[w[1] as String]
	var o: int = (w[2] as int) * FactoryMm.XF
	for k: int in FactoryMm.XF:
		xs[o + k] = floats[k]
	chunk.xf[w[1] as String] = xs


## Welt-Transformation (ohne Spiegelung) des Modells von Teil [param id].
func xf_of(id: int) -> Transform3D:
	return _xf.get(id, Transform3D.IDENTITY)


## Höhe (m) der Oberkante des Modells über seinem Fuß.
func top_of(id: int) -> float:
	return _top.get(id, 2.0)


func is_mirrored(id: int) -> bool:
	return _mirror.get(id, true)


## Zahl der Teile je Stufe: [Nah, Fern] über alle Modelle (Tests).
func tier_counts() -> Vector2i:
	var n: int = 0
	var f: int = 0
	for key: String in _sets:
		var s: ModelSet = _sets[key]
		n += s.near.multimesh.visible_instance_count
		f += s.far.multimesh.visible_instance_count
	return Vector2i(n, f)


## Kennzahlen: `tris` (sichtbare Dreiecke), `shadow` (Dreiecke mit Schatten), `draws`
## (Flächen), `instances`.
func stats() -> Dictionary:
	var tris: int = 0
	var shadow: int = 0
	var draws: int = 0
	var inst: int = 0
	var all: Array[MultiMeshInstance3D] = []
	for key: String in _sets:
		all.append(_sets[key].near)
		all.append(_sets[key].far)
	if _stripes != null:
		all.append(_stripes)
	for m: MultiMeshInstance3D in all:
		if not m.visible:
			continue
		var t: int = FactoryMm.tris_of(m)
		tris += t
		if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow += t
		draws += m.multimesh.mesh.get_surface_count()
		inst += m.multimesh.visible_instance_count
	return {"tris": tris, "shadow": shadow, "draws": draws, "instances": inst}


# --- Aufbau ----------------------------------------------------------------------------------


func _rebuild() -> void:
	_rev = map.rev
	for c: Node in get_children():
		c.queue_free()
	_sets.clear()
	_chunks.clear()
	_xf.clear()
	_top.clear()
	_mirror.clear()
	_where.clear()
	_hidden.clear()
	_stripe_at = PackedVector2Array()
	_stripe_xf.clear()
	_stripe_col = PackedColorArray()
	_lamp_at = PackedVector3Array()
	_lamp_col = PackedColorArray()
	_belt_at = PackedVector3Array()
	var by_chunk: Dictionary[Vector2i, Chunk] = {}
	var counts: Dictionary[String, int] = {}
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null:
			continue
		var c: Vector2i = FactoryMap.center_m(def, p)
		var base_y: float = FactoryGeo.foot_y(fd, p, ground)
		var key: String = _ensure_set(def, p)
		var ms: ModelSet = _sets[key]
		var xf: Transform3D = FactoryGeo.model_xf(fd, p, base_y)
		_xf[p.id] = xf
		_mirror[p.id] = FactoryGeo.mirrored(p.type)
		_top[p.id] = ms.near_mesh.get_aabb().end.y if ms.near_mesh != null else 2.0
		if LAMP_COLORS.has(def.kind):
			_lamp_at.append(xf.origin + Vector3(0.0, _top[p.id] + 0.4, 0.0))
			_lamp_col.append(LAMP_COLORS[def.kind])
		_push(by_chunk, counts, p, key, xf, Vector2(c.x, c.y))
		if def.kind == DefsFactory3.KIND_FOUNDATION and p.lvl >= 2:
			if map.floor_at(p.cx, p.cz, p.lvl - 1) != null:
				_collect_supports(p, xf, c)
			else:
				_collect_posts(p, xf, c)
		elif FactoryStack.is_ramp(def) and p.lvl >= 1:
			if p.mk > 1 or map.floor_at(p.cx, p.cz, p.lvl) == null:
				_collect_posts(p, xf, c)
		if def.is_belt():
			_add_stripes(p, def, base_y)
	_flush_supports(by_chunk, counts)
	_flush_posts(by_chunk, counts)
	for key: String in _sets:
		var s: ModelSet = _sets[key]
		s.count = counts.get(key, 0)
		s.near = FactoryMm.make(s.near_mesh, s.count, false, s.shadows, "Near_" + key)
		s.far = FactoryMm.make(s.far_mesh, s.count, false, false, "Far_" + key)
		add_child(s.near)
		add_child(s.far)
	var box: BoxMesh = BoxMesh.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	box.material = mat
	_stripes = FactoryMm.make(box, 64, true, false, "Stripes")
	add_child(_stripes)


## Trägt eine Instanz in den Chunk des Teils [param p] ein.
func _push(
	by_chunk: Dictionary[Vector2i, Chunk],
	counts: Dictionary[String, int],
	p: FactoryMap.Part,
	key: String,
	xf: Transform3D,
	at_m: Vector2
) -> void:
	counts[key] = counts.get(key, 0) + 1
	var ck: Vector2i = FactoryMap.chunk_of(p.cx, p.cz, fd.chunk_cells)
	if not by_chunk.has(ck):
		var ch: Chunk = Chunk.new()
		var span: float = float(fd.chunk_cells) * FactoryGeo.CELL_M
		# Weltrahmen: z = −y, der Block liegt gespiegelt.
		ch.lo = Vector2(float(ck.x) * span, -float(ck.y + 1) * span)
		ch.hi = ch.lo + Vector2(span, span)
		by_chunk[ck] = ch
		_chunks.append(ch)
	var chunk: Chunk = by_chunk[ck]
	if not chunk.xf.has(key):
		chunk.xf[key] = PackedFloat32Array()
		chunk.at[key] = PackedVector2Array()
	var arr: PackedFloat32Array = chunk.xf[key]
	arr.append_array(FactoryMm.floats(xf))
	chunk.xf[key] = arr
	var at: PackedVector2Array = chunk.at[key]
	if not _where.has(p.id):
		_where[p.id] = [chunk, key, at.size()]
	at.append(at_m)
	chunk.at[key] = at


## Merkt die Eckpunkte einer Etagen-Platte für die Stützen (rein optisch, keine Statik): jeder
## Eckpunkt des 4-m-Gitters bekommt eine Stütze, auch wenn mehrere Platten ihn teilen.
func _collect_supports(p: FactoryMap.Part, xf: Transform3D, c: Vector2i) -> void:
	for sx: int in [-2, 2]:
		for sz: int in [-2, 2]:
			var key: Vector3i = Vector3i(c.x + sx, c.y + sz, p.lvl)
			var row: Array = _sup.get(key, [Vector2.ZERO, xf.origin.y, p])
			row[0] = (row[0] as Vector2) + Vector2(-signf(sx), -signf(sz))
			_sup[key] = row


## Merkt die Ecken einer hängenden Platte oder Rampe für Stützen bis zum Boden (rein optisch).
func _collect_posts(p: FactoryMap.Part, xf: Transform3D, c: Vector2i) -> void:
	for sx: int in [-2, 2]:
		for sz: int in [-2, 2]:
			var key: Vector2i = Vector2i(c.x + sx, c.y + sz)
			var row: Array = _posts.get(key, [Vector2.ZERO, xf.origin.y, p])
			row[0] = (row[0] as Vector2) + Vector2(-signf(sx), -signf(sz))
			row[1] = maxf(row[1] as float, xf.origin.y)
			_posts[key] = row


## Setzt die Bodenstützen der hängenden Teile: eine Stütze je Ecke, gestreckt bis zum Gelände.
func _flush_posts(by_chunk: Dictionary[Vector2i, Chunk], counts: Dictionary[String, int]) -> void:
	if _posts.is_empty():
		return
	var key: String = _ensure_model_set(SUPPORT_MODEL)
	var keys: Array = _posts.keys()
	keys.sort()
	for k: Vector2i in keys:
		var row: Array = _posts[k]
		var dir: Vector2 = row[0]
		var inset: Vector2 = Vector2(signf(dir.x), signf(dir.y)) * SUPPORT_INSET
		var wx: float = float(k.x) + inset.x
		var wz: float = -(float(k.y) + inset.y)
		var gy: float = ground.call(wx, wz) if ground.is_valid() else 0.0
		var holder: FactoryMap.Part = row[2]
		gy = maxf(gy, _post_stop_y(holder, k, dir, row[1] as float))
		var len_m: float = (row[1] as float) - gy
		if len_m < 0.2:
			continue
		var xf: Transform3D = Transform3D(
			Basis.from_scale(Vector3(1.0, len_m / (fd.storey_cm * 0.01), 1.0)), Vector3(wx, gy, wz)
		)
		_push(by_chunk, counts, holder, key, xf, Vector2(k.x, k.y))
	_posts.clear()


## Höhe (m), auf der die Bodenstütze an der Ecke [param k] (Meter im Kartenrahmen, gerade) von
## [param holder] endet: Oberkante des ersten Teils darunter (Platte, Maschine, Rampe) auf den
## Feldern an der Ecke, sonst −∞ (Gelände). [param dir] zeigt in das Teil hinein, [param top_y] ist
## die Höhe des Stützenkopfs (Befund R1-21).
func _post_stop_y(holder: FactoryMap.Part, k: Vector2i, dir: Vector2, top_y: float) -> float:
	var best: float = -INF
	var is_slab: bool = fd.part(holder.type).kind == DefsFactory3.KIND_FOUNDATION
	for cx: int in _corner_cells(k.x, dir.x):
		for cz: int in _corner_cells(k.y, dir.y):
			for l: int in range(holder.lvl, -1, -1):
				var q: FactoryMap.Part = map.part_at(cx, cz, l)
				var f: FactoryMap.Part = map.floor_at(cx, cz, l) if l >= 1 else null
				if f != null and not (is_slab and l == holder.lvl) and _xf.has(f.id):
					var fy: float = (_xf[f.id] as Transform3D).origin.y + 1.0
					if fy <= top_y + 0.05:
						best = maxf(best, fy)
				if q != null and q.id != holder.id and _xf.has(q.id):
					var qy: float = (_xf[q.id] as Transform3D).origin.y + _top.get(q.id, 1.0)
					if qy <= top_y + 0.05:
						best = maxf(best, qy)
	return best


## Felder (eine Achse) am Eckpunkt [param v] (m): das Feld, in das [param d] zeigt, sonst beide.
static func _corner_cells(v: int, d: float) -> Array[int]:
	var h: int = floori(float(v) / 2.0)
	if d > 0.0:
		return [h]
	if d < 0.0:
		return [h - 1]
	return [h - 1, h]


## Setzt die gemerkten Stützen: 5 m hoch, der untere Meter steckt in der Platte darunter; an
## Plattenrändern rücken sie bündig nach innen.
func _flush_supports(
	by_chunk: Dictionary[Vector2i, Chunk], counts: Dictionary[String, int]
) -> void:
	if _sup.is_empty():
		return
	var key: String = _ensure_model_set(SUPPORT_MODEL)
	var keys: Array = _sup.keys()
	keys.sort()
	for k: Vector3i in keys:
		var row: Array = _sup[k]
		var dir: Vector2 = row[0]
		var inset: Vector2 = Vector2(signf(dir.x), signf(dir.y)) * SUPPORT_INSET
		var o: Vector3 = Vector3(
			float(k.x) + inset.x, (row[1] as float) - fd.storey_cm * 0.01, -(float(k.y) + inset.y)
		)
		var holder: FactoryMap.Part = row[2]
		_push(by_chunk, counts, holder, key, Transform3D(Basis.IDENTITY, o), Vector2(k.x, k.y))
	_sup.clear()


## Gelände-Unebenheit (m) unter der Platte [param p] (Mitte und Ecken).
func _relief(p: FactoryMap.Part, def: DefsFactory3.PartDef) -> float:
	if not ground.is_valid():
		return 0.0
	var c: Vector2i = FactoryMap.center_m(def, p)
	var lo: float = INF
	var hi: float = -INF
	for o: Vector2i in [
		Vector2i(0, 0), Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)
	]:
		var y: float = ground.call(float(c.x + o.x), -float(c.y + o.y))
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return hi - lo


## Legt das Modell für Teil [param p] an (einmal je Schlüssel) und gibt den Schlüssel zurück.
func _ensure_set(def: DefsFactory3.PartDef, p: FactoryMap.Part) -> String:
	var mirror: bool = FactoryGeo.mirrored(p.type)
	var model: String = def.model if def.model != "" else p.type
	model = chute_model(model, base_stage)
	if def.kind == DefsFactory3.KIND_FOUNDATION and p.lvl == 1 and _relief(p, def) > SKIRT_RELIEF_M:
		model = SKIRT_MODEL
	var key: String = "%s|%s|%d" % [model, mirror, p.mk if def.is_belt() else 0]
	if _sets.has(key):
		return key
	var s: ModelSet = ModelSet.new()
	s.key = key.replace("/", "_").replace("|", "_")
	var scroll: float = 0.0
	if def.is_belt():
		var b: DefsFactory3.BeltDef = fd.belts[clampi(p.mk, 1, fd.belts.size()) - 1]
		scroll = float(b.speed_u * fd.tick_hz) / U_PER_M / UV_M
	var nv: String = "mirror" if mirror else ""
	var fv: String = "far_mirror" if mirror else "far"
	if model != "" and FactoryMeshes.exists(model):
		s.near_mesh = FactoryMeshes.mesh(model, nv, scroll)
		s.far_mesh = (
			FactoryMeshes.mesh(model, fv, scroll) if FactoryMeshes.exists(model, true) else null
		)
	if s.near_mesh == null:
		var h: float = KIND_HEIGHTS.get(def.kind, 2.0)
		var size: Vector3 = Vector3(float(def.size.x) * 2.0 - 0.1, h, float(def.size.y) * 2.0 - 0.1)
		var col: Color = KIND_COLORS.get(def.kind, Color(0.55, 0.55, 0.55))
		s.near_mesh = FactoryMeshes.placeholder(p.type, size, col)
	if s.far_mesh == null:
		s.far_mesh = s.near_mesh
	s.shadows = not NO_SHADOW_KINDS.has(def.kind)
	s.key = key.replace("/", "_").replace("|", "_")
	_sets[key] = s
	return key


## Menge für Modelle ohne Bauteil-Definition (Stützen): Schlüssel des Satzes.
func _ensure_model_set(model: String) -> String:
	var key: String = "%s|false|0" % model
	if _sets.has(key):
		return key
	var s: ModelSet = ModelSet.new()
	s.key = key.replace("/", "_").replace("|", "_")
	s.near_mesh = FactoryMeshes.mesh(model)
	if s.near_mesh == null:
		s.near_mesh = FactoryMeshes.placeholder(model, Vector3(1.0, 5.0, 1.0), Color(0.5, 0.5, 0.5))
	s.far_mesh = (
		FactoryMeshes.mesh(model, "far") if FactoryMeshes.exists(model, true) else s.near_mesh
	)
	_sets[key] = s
	return key


func _add_stripes(p: FactoryMap.Part, def: DefsFactory3.PartDef, base_y: float) -> void:
	if p.type.begins_with("belt_lift") or def.lanes.is_empty():
		return
	var pts: PackedVector3Array = FactoryGeo.belt_points(fd, p, 0, base_y)
	if pts.size() < 2:
		return
	var m: int = pts.size() >> 1
	var a: Vector3 = pts[m - 1] if pts.size() > 2 else pts[0]
	var b: Vector3 = pts[m + 1] if pts.size() > 2 else pts[1]
	var mid: Vector3 = pts[m] if pts.size() > 2 else (pts[0] + pts[1]) * 0.5
	var z: Vector3 = (b - a).normalized()
	var x: Vector3 = Vector3.UP.cross(z).normalized()
	var y: Vector3 = z.cross(x)
	_belt_at.append(mid + y * 0.06)
	if _belt_at.size() % BELT_LAMP_EVERY == 0:
		_lamp_at.append(mid + x * 0.62 + y * 0.45)
		_lamp_col.append(BELT_LAMP)
	var bs: Basis = Basis(x * 0.06, y * 0.04, z * STRIPE_LEN)
	var col: Color = STRIPE_COLORS[clampi(p.mk, 1, STRIPE_COLORS.size()) - 1]
	for side: float in [-1.0, 1.0]:
		var o: Vector3 = mid + x * STRIPE_OFFSET * side + y * 0.05
		_stripe_xf.append(Transform3D(bs, o))
		_stripe_col.append(col)
		_stripe_at.append(Vector2(mid.x, mid.z))


# --- Nah/Fern --------------------------------------------------------------------------------


## Ordnet alle Teile neu in Nah und Fern ein und schreibt die Puffer.
func resort(eye: Vector3) -> void:
	_dirty = false
	_since = 0.0
	_sort_eye = eye
	var e2: Vector2 = Vector2(eye.x, eye.z)
	var nb: Dictionary[String, PackedFloat32Array] = {}
	var fb: Dictionary[String, PackedFloat32Array] = {}
	for key: String in _sets:
		nb[key] = PackedFloat32Array()
		fb[key] = PackedFloat32Array()
	for ch: Chunk in _chunks:
		var dx: float = maxf(maxf(ch.lo.x - e2.x, e2.x - ch.hi.x), 0.0)
		var dy: float = maxf(maxf(ch.lo.y - e2.y, e2.y - ch.hi.y), 0.0)
		var dmin: float = sqrt(dx * dx + dy * dy)
		var fx: float = maxf(absf(ch.lo.x - e2.x), absf(ch.hi.x - e2.x))
		var fy: float = maxf(absf(ch.lo.y - e2.y), absf(ch.hi.y - e2.y))
		var dmax: float = sqrt(fx * fx + fy * fy)
		for key: String in ch.xf:
			var xs: PackedFloat32Array = ch.xf[key]
			if dmax <= FAR_M:
				_add(nb, key, xs)
			elif dmin > FAR_M:
				_add(fb, key, xs)
			else:
				var at: PackedVector2Array = ch.at[key]
				for i: int in at.size():
					var part: PackedFloat32Array = xs.slice(
						i * FactoryMm.XF, (i + 1) * FactoryMm.XF
					)
					if at[i].distance_to(e2) <= FAR_M:
						_add(nb, key, part)
					else:
						_add(fb, key, part)
	for key: String in _sets:
		var s: ModelSet = _sets[key]
		FactoryMm.commit(s.near, nb[key], FactoryNodes.idiv(nb[key].size(), FactoryMm.XF))
		FactoryMm.commit(s.far, fb[key], FactoryNodes.idiv(fb[key].size(), FactoryMm.XF))
	_write_stripes(e2)


func _add(d: Dictionary[String, PackedFloat32Array], key: String, xs: PackedFloat32Array) -> void:
	var a: PackedFloat32Array = d[key]
	a.append_array(xs)
	d[key] = a


func _write_stripes(e2: Vector2) -> void:
	var n: int = 0
	var cap: int = _stripes.multimesh.instance_count
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(maxi(cap, 1) * FactoryMm.XFC)
	for i: int in _stripe_xf.size():
		if _stripe_at[i].distance_to(e2) > STRIPE_M:
			continue
		if n >= cap:
			cap = n + (n >> 1) + 16
			buf.resize(cap * FactoryMm.XFC)
		FactoryMm.put_color(buf, n, _stripe_xf[i], _stripe_col[i])
		n += 1
	FactoryMm.commit(_stripes, buf, n)
