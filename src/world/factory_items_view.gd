class_name FactoryItemsView
extends Node3D
## Teile auf den Bändern (M5.9 Teil 2, Paket E; `docs/HOLZWIRTSCHAFT.md` 10.1): die Positionen
## kommen aus den Segmenten der [FactorySim] ([method FactorySegments.positions]) und werden
## auf den Bandweg ([FactoryGeo.Path]) abgebildet. Zwischen zwei 10-Hz-Takten wird interpoliert:
## Die Ansicht merkt sich den Stand des vorigen Takts und ordnet die Teile über die Abstände zu
## (Teile verlassen nur den Kopf; der Mindestabstand 60 E ist größer als jedes Tempo, daher ist
## die Zuordnung eindeutig). Gestaute Teile haben denselben Ort in beiden Ständen und stehen.
##
## Instanz-LOD: bis [constant FULL_M] das volle Modell (MultiMesh je Gut, jedes Bild), bis
## [constant BOX_M] ein Ersatz-Quader (ein MultiMesh mit Instanzfarben, nur mit dem Takt), weiter
## weg nichts. Höchstens [constant MAX_FULL] volle und [constant MAX_BOX] Quader. Reine Ansicht.

const FULL_M: float = 25.0
const BOX_M: float = 70.0
const MAX_FULL: int = 2500
const MAX_BOX: int = 6000
## Maßstab der Güter (0,95-m-Gut ≈ 0,43 m) und größte Breite quer zum Band (m).
const ITEM_SCALE: float = 0.45
const FIT_M: float = 0.8
## Pfade, die je Takt höchstens neu gebaut werden.
const PATH_BUDGET: int = 120
const LOG_RANK_LIMITS: PackedFloat64Array = [10.0, 100.0, 1000.0, 100000.0]
const ROLE_COLORS: Dictionary[String, Color] = {
	"raw": Color(0.45, 0.3, 0.18),
	"intermediate": Color(0.7, 0.6, 0.4),
	"fuel": Color(0.25, 0.25, 0.28),
	"sale": Color(0.8, 0.65, 0.35),
	"finance": Color(0.85, 0.8, 0.3),
}

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var sim: FactorySim = null
var ground: Callable = Callable()
## Steuert die Interpolation von außen (Tests): ≥ 0 setzt α fest, < 0 aus der Zeit.
var fixed_alpha: float = -1.0

var _rev: int = -1
var _tick: int = -1
var _since: float = 0.0
var _paths: Dictionary[int, FactoryGeo.Path] = {}
var _cur: Dictionary[int, PackedInt32Array] = {}
var _prev: Dictionary[int, PackedInt32Array] = {}
var _codes: Dictionary[int, PackedInt32Array] = {}
var _tier: Dictionary[int, int] = {}
var _full: Dictionary[String, ItemMm] = {}
var _box: MultiMeshInstance3D = null
var _box_buf: PackedFloat32Array = PackedFloat32Array()
var _box_n: int = 0
var _kinds: Dictionary[String, Kind] = {}
var _eye: Vector3 = Vector3.ZERO
var _full_n: int = 0
var _hint: int = 0


## Ein Gut (bzw. Los-Rang) mit Modell, Maßstab und Farbe.
class Kind:
	extends RefCounted
	var mesh: Mesh = null
	var scale: float = ITEM_SCALE
	var size: Vector3 = Vector3.ONE
	var color: Color = Color.WHITE


## MultiMesh eines Guts für das volle Modell.
class ItemMm:
	extends RefCounted
	var inst: MultiMeshInstance3D = null
	var buf: PackedFloat32Array = PackedFloat32Array()
	var n: int = 0


func bind(p_map: FactoryMap, p_sim: FactorySim, p_fd: DefsFactory3.Factory3Def) -> void:
	map = p_map
	sim = p_sim
	fd = p_fd
	_rev = map.rev
	_tick = -1
	_paths.clear()
	_cur.clear()
	_prev.clear()
	_codes.clear()
	_tier.clear()
	if _box == null:
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3.ONE
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.9
		box.material = mat
		_box = FactoryMm.make(box, 256, true, false, "Boxes")
		add_child(_box)


## Pro Frame: [param eye] Weltposition des Spielers.
func update(dt: float, eye: Vector3) -> void:
	if sim == null or map == null:
		return
	_eye = eye
	if map.rev != _rev:
		_rev = map.rev
		_paths.clear()
		_cur.clear()
		_prev.clear()
		_tier.clear()
	_since += dt
	if sim.tick_no != _tick:
		_on_tick()
	_draw()


## Baut alle fehlenden Pfade sofort (Tests, Screenshots).
func prepare_all() -> void:
	for s: int in sim.segs.seg_id.size():
		_path(s)


## Zahl der Teile, die gerade gezeichnet werden: Vector2i(voll, Quader).
func shown() -> Vector2i:
	return Vector2i(_full_n, _box_n)


## Kennzahlen wie [method FactoryPartsView.stats].
func stats() -> Dictionary:
	var tris: int = 0
	var draws: int = 0
	var inst: int = 0
	var all: Array[MultiMeshInstance3D] = [_box]
	for k: String in _full:
		all.append(_full[k].inst)
	for m: MultiMeshInstance3D in all:
		if m == null or not m.visible:
			continue
		tris += FactoryMm.tris_of(m)
		draws += m.multimesh.mesh.get_surface_count()
		inst += m.multimesh.visible_instance_count
	return {"tris": tris, "draws": draws, "instances": inst}


## Weltposition des Teils [param index] (Kopf zuerst) auf Segment-Slot [param slot] bei Anteil
## [param alpha] zwischen den letzten beiden Takten (Tests); Vector3.INF, wenn unbekannt.
func item_position(slot: int, index: int, alpha: float) -> Vector3:
	var path: FactoryGeo.Path = _path(slot)
	if path == null or not _cur.has(slot) or index >= _cur[slot].size():
		return Vector3.INF
	var pos: float = _pos_at(slot, index, alpha)
	var s: Array = path.sample(pos)
	return s[0]


# --- Takt ------------------------------------------------------------------------------------


func _on_tick() -> void:
	_tick = sim.tick_no
	_since = 0.0
	_prev = _cur
	_cur = {}
	_codes = {}
	_tier.clear()
	var built: int = 0
	var segs: FactorySegments = sim.segs
	var e2: Vector3 = _eye
	for s: int in segs.seg_id.size():
		if segs.items[s].is_empty() or segs.belts[s].is_empty():
			continue
		if not _paths.has(s):
			if built >= PATH_BUDGET:
				continue
			built += 1
		var path: FactoryGeo.Path = _path(s)
		if path == null or path.pts.is_empty():
			continue
		var d: float = FactoryGeo.path_distance(path, e2)
		if d >= BOX_M:
			continue
		_cur[s] = segs.positions(s)
		_codes[s] = segs.items[s].duplicate()
		_tier[s] = 0 if d < FULL_M else 1
	_build_box()


func _path(slot: int) -> FactoryGeo.Path:
	var segs: FactorySegments = sim.segs
	if slot < 0 or slot >= segs.seg_id.size():
		return null
	if _paths.has(slot):
		return _paths[slot]
	if segs.belts[slot].is_empty():
		return null
	var p: FactoryGeo.Path = FactoryGeo.segment_path(
		fd, map, segs.belts[slot], segs.belt_len[slot], segs.belt_lane[slot], ground
	)
	_paths[slot] = p
	return p


## Vorigen Index des Teils [param i] der Folge [param cur] in [param prv] (Teile verlassen nur den
## Kopf) oder −1: kleinster Versatz, bei dem alle Teile um 0 … [param v] E vorangekommen sind.
static func align(prv: PackedInt32Array, cur: PackedInt32Array, v: int) -> int:
	var np: int = prv.size()
	var nc: int = cur.size()
	for r: int in np + 1:
		var m: int = mini(np - r, nc)
		var ok: bool = true
		for i: int in m:
			var d: int = cur[i] - prv[i + r]
			if d < 0 or d > v:
				ok = false
				break
		if ok:
			return r
	return -1


func _pos_at(slot: int, i: int, alpha: float) -> float:
	var cur: PackedInt32Array = _cur[slot]
	var p1: float = float(cur[i])
	if not _prev.has(slot):
		return p1
	var prv: PackedInt32Array = _prev[slot]
	var v: int = sim.segs.speed[slot]
	var r: int = align(prv, cur, v)
	if r < 0:
		return p1
	var j: int = i + r
	var p0: float = float(prv[j]) if j < prv.size() else maxf(p1 - float(v), 0.0)
	return lerpf(p0, p1, alpha)


# --- Zeichnen --------------------------------------------------------------------------------


func _alpha() -> float:
	if fixed_alpha >= 0.0:
		return fixed_alpha
	return clampf(_since * float(fd.tick_hz), 0.0, 1.0)


func _kind(code: int) -> Kind:
	var g: int = code & FactoryNodes.GOOD_MASK
	var item: DefsFactory3.ItemDef = fd.items[g]
	var key: String = _kind_key(code)
	var model: String = (
		"goods/lot_" + key.replace("log", "rank") if key.begins_with("log") else item.model
	)
	if _kinds.has(key):
		return _kinds[key]
	var k: Kind = Kind.new()
	if FactoryMeshes.exists(model):
		k.mesh = FactoryMeshes.mesh(model)
		k.color = FactoryMeshes.color_of(model)
	else:
		k.color = ROLE_COLORS.get(item.role, Color(0.7, 0.6, 0.4))
		k.mesh = FactoryMeshes.placeholder("item_" + item.id, Vector3(0.9, 0.7, 0.9), k.color)
	var box: AABB = k.mesh.get_aabb()
	k.size = box.size
	k.scale = minf(ITEM_SCALE, FIT_M / maxf(maxf(box.size.x, box.size.z), 0.01))
	_kinds[key] = k
	return k


func _mm_of(key: String, k: Kind) -> ItemMm:
	if _full.has(key):
		return _full[key]
	var m: ItemMm = ItemMm.new()
	m.inst = FactoryMm.make(k.mesh, 64, false, false, "Item_" + key)
	add_child(m.inst)
	_full[key] = m
	return m


## Transformation eines Teils bei Pfadposition [param pos].
func _xf(path: FactoryGeo.Path, pos: float, k: Kind) -> Transform3D:
	var s: Array = path.sample(pos, _hint)
	_hint = s[2]
	var t: Vector3 = s[1]
	var yaw: float = atan2(-t.z, t.x)
	var slope: float = s[3]
	var bs: Basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, atan(slope))
	bs = bs.scaled(Vector3.ONE * k.scale)
	var o: Vector3 = s[0]
	return Transform3D(bs, o)


func _draw() -> void:
	var alpha: float = _alpha()
	for key: String in _full:
		_full[key].n = 0
	_full_n = 0
	for s: int in _cur:
		if _tier.get(s, 1) != 0:
			continue
		var path: FactoryGeo.Path = _paths[s]
		var codes: PackedInt32Array = _codes[s]
		_hint = 0
		var cur: PackedInt32Array = _cur[s]
		for i: int in range(cur.size() - 1, -1, -1):
			if _full_n >= MAX_FULL:
				break
			var code: int = codes[i]
			var k: Kind = _kind(code)
			var key: String = _kind_key(code)
			var m: ItemMm = _mm_of(key, k)
			if m.buf.size() < (m.n + 1) * FactoryMm.XF:
				m.buf.resize((m.n * 2 + 32) * FactoryMm.XF)
			FactoryMm.put(m.buf, m.n, _xf(path, _pos_at(s, i, alpha), k))
			m.n += 1
			_full_n += 1
	for key: String in _full:
		var m: ItemMm = _full[key]
		FactoryMm.commit(m.inst, m.buf, m.n)


func _kind_key(code: int) -> String:
	var g: int = code & FactoryNodes.GOOD_MASK
	var item: DefsFactory3.ItemDef = fd.items[g]
	if item.id != "log":
		return item.id
	var trees: float = float(FactoryNodes.tag_value_h(code >> 12)) * 0.01
	var rank: int = 1
	for lim: float in LOG_RANK_LIMITS:
		if trees >= lim:
			rank += 1
	return "log%d" % rank


## Quader der mittleren Stufe (nur mit dem Takt, Stand des letzten Takts).
func _build_box() -> void:
	_box_n = 0
	var n: int = 0
	for s: int in _cur:
		if _tier.get(s, 1) != 1:
			continue
		var path: FactoryGeo.Path = _paths[s]
		var codes: PackedInt32Array = _codes[s]
		var cur: PackedInt32Array = _cur[s]
		_hint = 0
		for i: int in range(cur.size() - 1, -1, -1):
			if n >= MAX_BOX:
				break
			var k: Kind = _kind(codes[i])
			var xf: Transform3D = _xf(path, float(cur[i]), k)
			var sz: Vector3 = k.size * k.scale
			xf.basis = xf.basis.scaled_local(Vector3(sz.x, sz.y, sz.z) / k.scale)
			xf.origin.y += sz.y * 0.5
			if _box_buf.size() < (n + 1) * FactoryMm.XFC:
				_box_buf.resize((n * 2 + 64) * FactoryMm.XFC)
			FactoryMm.put_color(_box_buf, n, xf, k.color)
			n += 1
	_box_n = n
	FactoryMm.commit(_box, _box_buf, n)
