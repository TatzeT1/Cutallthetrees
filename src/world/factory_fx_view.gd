class_name FactoryFxView
extends Node3D
## Leuchten, Füllstände und Rauch des Werks in der Welt (M5.9 Teil 2, Paket E;
## `docs/HOLZWIRTSCHAFT.md` 10.1, 10.2): Statusleuchten an Maschinen und Kraftwerken (Farbe nach
## [FactorySim.m_stat], ein MultiMesh mit Instanzfarben), Füllstand der Lager (Quader auf dem
## Lager in der Farbe des häufigsten Guts), Stammstapel hinter der Annahme, Rauch und Fackel
## (höchstens [constant MAX_SMOKE] Partikelsysteme, die nächsten zuerst, weit weg nur Großblock
## und Kohle). Alles wird alle [constant REFRESH_S] s aus der Simulation gelesen. Reine Ansicht.

const REFRESH_S: float = 0.25
const MAX_SMOKE: int = 12
const SMOKE_M: float = 300.0
const SMOKE_FAR_TYPES: PackedStringArray = ["power_megablock", "power_coal"]
const SMOKE_TYPES: PackedStringArray = [
	"power_wood",
	"power_coal",
	"power_oil",
	"power_diesel",
	"power_gas",
	"power_megablock",
	"charcoal_kiln",
	"pulp",
	"glue_kitchen",
	"pyrolysis_plant",
]
## Höhe (m) der Leuchte über dem Boden und Größe.
const LAMP_Y: float = 2.4
const LAMP_SIZE: float = 0.26
const POST_COLOR: Color = Color(0.18, 0.18, 0.2)
## Farben je Maschinenzustand ([constant FactorySim.ST_IDLE] …).
const STATUS_COLORS: Array[Color] = [
	Color(0.35, 0.4, 0.48),
	Color(0.2, 0.95, 0.35),
	Color(1.0, 0.88, 0.1),
	Color(1.0, 0.5, 0.08),
	Color(0.95, 0.2, 0.55),
	Color(0.3, 0.7, 1.0),
	Color(0.95, 0.12, 0.1),
]
const OFF_COLOR: Color = Color(0.3, 0.3, 0.33)
## Handbetrieb (Paket K3): Die Leuchte blinkt grün (läuft) statt blau (Strommangel); Blinktempo
## (rad/s) und Helligkeit des dunklen Moments.
const HAND_BLINK: float = 6.0
const HAND_DIM: float = 0.55
## Sägemehl an der Ausgabe laufender Sägewerke (Paket K3): Typen, Empty im Modell, höchstens so
## viele Partikelquellen (zählen nicht gegen [constant MAX_SMOKE]) und Reichweite (m).
const DUST_TYPES: PackedStringArray = ["sawmill"]
const DUST_EMPTY: String = "out_main"
const MAX_DUST: int = 4
const DUST_M: float = 90.0
const DUST_COLOR: Color = Color(0.9, 0.75, 0.5)
## Kraftwerk in Überlast: das Netz drosselt (Drosselung sichtbar, `docs/HOLZWIRTSCHAFT.md` 6.1).
const OVERLOAD_COLOR: Color = Color(1.0, 0.55, 0.05)
## Füllstand: größte Höhe (m) über dem Lager bzw. des Stammstapels.
const FILL_H: float = 1.1
const LOG_PILE_H: float = 1.5
const LOG_COLOR: Color = Color(0.5, 0.33, 0.2)

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var sim: FactorySim = null
var parts: FactoryPartsView = null
## false: Rauch steht still (Screenshots).
var running: bool = true

var _rev: int = -1
var _since: float = REFRESH_S
var _eye: Vector3 = Vector3.ZERO
var _lamp_ids: PackedInt32Array = []
var _lamp_xf: Array[Transform3D] = []
var _post_xf: Array[Transform3D] = []
var _lamps: MultiMeshInstance3D = null
var _fill_ids: PackedInt32Array = []
var _fills: MultiMeshInstance3D = null
var _smoke: Array[CPUParticles3D] = []
var _src_part: PackedInt32Array = []
var _src_at: PackedVector3Array = []
var _src_flare: PackedByteArray = []
var _src_far: PackedByteArray = []
var _smoke_ramp: Gradient = null
var _flare_ramp: Gradient = null
var _color_cache: Dictionary[int, Color] = {}
var _active_smoke: int = 0
var _blink: float = 0.0
var _dust: Array[CPUParticles3D] = []
var _dust_part: PackedInt32Array = []
var _dust_at: PackedVector3Array = []
var _active_dust: int = 0


func bind(
	p_map: FactoryMap, p_sim: FactorySim, p_fd: DefsFactory3.Factory3Def, p_parts: FactoryPartsView
) -> void:
	map = p_map
	sim = p_sim
	fd = p_fd
	parts = p_parts
	_rev = -1
	if _lamps == null:
		_lamps = FactoryMm.make(_unlit_box(), 64, true, false, "Lamps")
		_fills = FactoryMm.make(_lit_box(), 64, true, false, "Fills")
		add_child(_lamps)
		add_child(_fills)
		_smoke_ramp = _ramp(Color(0.5, 0.5, 0.53, 0.0), Color(0.86, 0.86, 0.88, 0.0))
		_smoke_ramp.add_point(0.08, Color(0.5, 0.5, 0.53, 0.9))
		_smoke_ramp.add_point(0.55, Color(0.72, 0.72, 0.75, 0.6))
		_flare_ramp = _ramp(Color(1.0, 0.6, 0.15, 0.95), Color(0.9, 0.25, 0.05, 0.0))
		for i: int in MAX_SMOKE:
			_smoke.append(_make_smoke(i))
		for i: int in MAX_DUST:
			_dust.append(_make_dust(i))


func update(dt: float, eye: Vector3) -> void:
	if map == null or parts == null:
		return
	_eye = eye
	if running:
		_blink += dt
	if map.rev != _rev:
		_rebuild()
		_since = REFRESH_S
	_since += dt
	if _since >= REFRESH_S:
		_since = 0.0
		refresh()


## Anzahl der Rauchsysteme, die gerade qualmen (Tests).
func smoking() -> int:
	return _active_smoke


## Anzahl der Sägemehl-Quellen, die gerade stäuben (Tests).
func dusting() -> int:
	return _active_dust


## Farbe der Leuchte von Teil [param id] (Tests); OFF_COLOR, wenn keine.
func lamp_color(id: int) -> Color:
	var i: int = _lamp_ids.find(id)
	if i < 0:
		return OFF_COLOR
	return _status_color(id)


# --- Aufbau ----------------------------------------------------------------------------------


func _rebuild() -> void:
	_rev = map.rev
	_lamp_ids = PackedInt32Array()
	_lamp_xf.clear()
	_post_xf.clear()
	_fill_ids = PackedInt32Array()
	_src_part = PackedInt32Array()
	_src_at = PackedVector3Array()
	_src_flare = PackedByteArray()
	_src_far = PackedByteArray()
	_dust_part = PackedInt32Array()
	_dust_at = PackedVector3Array()
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null:
			continue
		var xf: Transform3D = parts.xf_of(p.id)
		if def.is_machine() or (def.is_plant() and not def.solar):
			_add_lamp(p, def, xf)
		if (
			def.kind == DefsFactory3.KIND_STORAGE
			or def.kind == DefsFactory3.KIND_STATION
			or def.kind == DefsFactory3.KIND_INTAKE
		):
			_fill_ids.append(p.id)
		if DUST_TYPES.has(p.type) and FactoryMeshes.exists(def.model):
			var out: Dictionary[String, Vector3] = FactoryMeshes.empties(def.model)
			if out.has(DUST_EMPTY):
				_dust_part.append(p.id)
				_dust_at.append(
					FactoryGeo.empty_world(xf, out[DUST_EMPTY], parts.is_mirrored(p.id))
				)
		if SMOKE_TYPES.has(p.type) and FactoryMeshes.exists(def.model):
			var emp: Dictionary[String, Vector3] = FactoryMeshes.empties(def.model)
			for k: String in emp:
				var flare: bool = k == "fx"
				if not (k.begins_with("smoke") or k.begins_with("steam") or flare):
					continue
				_src_part.append(p.id)
				_src_at.append(FactoryGeo.empty_world(xf, emp[k], parts.is_mirrored(p.id)))
				_src_flare.append(1 if flare else 0)
				_src_far.append(1 if SMOKE_FAR_TYPES.has(p.type) else 0)


func _add_lamp(p: FactoryMap.Part, def: DefsFactory3.PartDef, xf: Transform3D) -> void:
	var local: Vector2 = Vector2(float(def.size.x) - 0.25, float(def.size.y) + 0.25)
	var w: Vector2i = FactoryMap.rotate(
		Vector2i(roundi(local.x * 4.0), roundi(local.y * 4.0)), p.rot
	)
	var o: Vector3 = xf.origin + Vector3(float(w.x) * 0.25, 0.0, -float(w.y) * 0.25)
	_lamp_ids.append(p.id)
	_lamp_xf.append(
		Transform3D(Basis.from_scale(Vector3.ONE * LAMP_SIZE), o + Vector3(0.0, LAMP_Y, 0.0))
	)
	_post_xf.append(
		Transform3D(
			Basis.from_scale(Vector3(0.07, LAMP_Y, 0.07)), o + Vector3(0.0, LAMP_Y * 0.5, 0.0)
		)
	)


static func _unlit_box() -> BoxMesh:
	var box: BoxMesh = BoxMesh.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	box.material = mat
	return box


static func _lit_box() -> BoxMesh:
	var box: BoxMesh = BoxMesh.new()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	box.material = mat
	return box


# --- Aktualisierung --------------------------------------------------------------------------


## Liest Zustände aus der Simulation und schreibt Leuchten, Füllstände und Rauch.
func refresh() -> void:
	_write_lamps()
	_write_fills()
	_update_smoke()
	_update_dust()


func _status_color(id: int) -> Color:
	var s: int = sim.slot_of.get(id, -1)
	if s < 0:
		return OFF_COLOR
	if sim.n_kind[s] == FactorySim.K_MACHINE:
		if sim.m_stat[s] == FactorySim.ST_THROTTLED and _by_hand(s):
			return _hand_color()
		return STATUS_COLORS[clampi(sim.m_stat[s], 0, STATUS_COLORS.size() - 1)]
	if sim.n_kind[s] == FactorySim.K_PLANT:
		return _plant_color(id)
	return OFF_COLOR


## true, wenn die Handkraft die gedrosselte Maschine [param s] (Slot) antreibt, nicht das Netz.
func _by_hand(s: int) -> bool:
	var net: int = sim.m_net[s]
	return FactoryAnimPick.by_hand(sim.m_hand[s], sim.phi[net] if net >= 0 else 0)


## Grünes Blinken des Handbetriebs.
func _hand_color() -> Color:
	var k: float = HAND_DIM + (1.0 - HAND_DIM) * (0.5 + 0.5 * sin(_blink * HAND_BLINK))
	var c: Color = STATUS_COLORS[FactorySim.ST_RUN]
	return Color(c.r * k, c.g * k, c.b * k)


## Leuchte eines Kraftwerks: grün läuft, orange Überlast (das Netz drosselt), rot ohne Brennstoff
## bei Bedarf, grau ohne Bedarf (Form der Leuchte bleibt gleich, Farbe und Text im Netz-Chip).
func _plant_color(id: int) -> Color:
	match FactoryPowerReport.plant_state(sim.power, id):
		FactoryPowerReport.ST_OK:
			return STATUS_COLORS[FactorySim.ST_RUN]
		FactoryPowerReport.ST_THROTTLED:
			return OVERLOAD_COLOR
		FactoryPowerReport.ST_NO_FUEL:
			return STATUS_COLORS[FactorySim.ST_NO_POWER]
	return STATUS_COLORS[FactorySim.ST_IDLE]


func _burning(id: int) -> bool:
	var pi: int = sim.power.plant_index(id)
	return pi >= 0 and sim.power.pl_pool[pi] > 0


func _write_lamps() -> void:
	var n: int = _lamp_ids.size()
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(maxi(n * 2, 1) * FactoryMm.XFC)
	for i: int in n:
		FactoryMm.put_color(buf, i * 2, _post_xf[i], POST_COLOR)
		FactoryMm.put_color(buf, i * 2 + 1, _lamp_xf[i], _status_color(_lamp_ids[i]))
	FactoryMm.commit(_lamps, buf, n * 2)


func _good_color(g: int) -> Color:
	if _color_cache.has(g):
		return _color_cache[g]
	var c: Color = FactoryMeshes.color_of(fd.items[g].model)
	_color_cache[g] = c
	return c


func _write_fills() -> void:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(maxi(_fill_ids.size(), 1) * FactoryMm.XFC)
	var n: int = 0
	for id: int in _fill_ids:
		var s: int = sim.slot_of.get(id, -1)
		if s < 0:
			continue
		var p: FactoryMap.Part = map.part(id)
		var def: DefsFactory3.PartDef = fd.part(p.type)
		var xf: Transform3D = parts.xf_of(id)
		if sim.n_kind[s] == FactorySim.K_INTAKE:
			var it: FactoryNodes.Intake = sim.n_obj[s] as FactoryNodes.Intake
			if it == null or it.lots.is_empty():
				continue
			var h: float = 0.15 + LOG_PILE_H * float(it.lots.size()) / float(maxi(it.buffer, 1))
			var behind: Vector2i = FactoryMap.rotate(Vector2i(0, -1), p.rot)
			var off: float = float(def.size.y) + 1.0
			var o: Vector3 = (
				xf.origin + Vector3(float(behind.x) * off, h * 0.5, -float(behind.y) * off)
			)
			var sx: float = float(def.size.x) * 2.0 * 0.7
			var sz: float = 1.6
			var rot_x: bool = posmod(p.rot, 2) == 1
			var sc: Vector3 = Vector3(sz, h, sx) if rot_x else Vector3(sx, h, sz)
			FactoryMm.put_color(buf, n, Transform3D(Basis.from_scale(sc), o), LOG_COLOR)
			n += 1
		elif sim.n_kind[s] == FactorySim.K_STORE:
			var st: FactoryNodes.Store = sim.n_obj[s] as FactoryNodes.Store
			if st == null or st.count <= 0:
				continue
			var cap: int = maxi(st.stacks * st.stack_size, 1)
			var best: int = 0
			var best_n: int = -1
			for i: int in st.good.size():
				if st.cnt[i] > best_n:
					best_n = st.cnt[i]
					best = st.good[i]
			var h2: float = 0.1 + FILL_H * float(st.count) / float(cap)
			var o2: Vector3 = xf.origin + Vector3(0.0, parts.top_of(id) + h2 * 0.5, 0.0)
			var sc2: Vector3 = Vector3(
				float(def.size.x) * 2.0 - 0.8, h2, float(def.size.y) * 2.0 - 0.8
			)
			if posmod(p.rot, 2) == 1:
				sc2 = Vector3(sc2.z, sc2.y, sc2.x)
			FactoryMm.put_color(buf, n, Transform3D(Basis.from_scale(sc2), o2), _good_color(best))
			n += 1
	FactoryMm.commit(_fills, buf, n)


func _update_smoke() -> void:
	var cands: Array[Array] = []
	var e: Vector3 = _eye
	for i: int in _src_part.size():
		var id: int = _src_part[i]
		var d: float = _src_at[i].distance_to(e)
		if d > SMOKE_M and _src_far[i] == 0:
			continue
		var s: int = sim.slot_of.get(id, -1)
		if s < 0:
			continue
		var on: bool = false
		if sim.n_kind[s] == FactorySim.K_PLANT:
			on = _burning(id)
		elif sim.n_kind[s] == FactorySim.K_MACHINE:
			on = FactoryAnimPick.is_running(sim.m_stat[s])
		if on:
			cands.append([d, i])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	_active_smoke = mini(cands.size(), _smoke.size())
	for k: int in _smoke.size():
		var pt: CPUParticles3D = _smoke[k]
		if k >= cands.size():
			pt.emitting = false
			pt.visible = false
			continue
		var i2: int = cands[k][1]
		var flare: bool = _src_flare[i2] == 1
		pt.position = _src_at[i2]
		pt.color_ramp = _flare_ramp if flare else _smoke_ramp
		pt.lifetime = 0.9 if flare else 7.0
		pt.initial_velocity_min = 1.0 if flare else 1.8
		pt.initial_velocity_max = 2.0 if flare else 2.8
		pt.scale_amount_min = 0.8 if flare else 14.0
		pt.scale_amount_max = 1.2 if flare else 24.0
		pt.visible = true
		pt.emitting = true
		pt.speed_scale = 1.0 if running else 0.0


## Sägemehl an der Ausgabe der nächsten laufenden Sägewerke (Paket K3); steht die Maschine, still.
func _update_dust() -> void:
	var cands: Array[Array] = []
	for i: int in _dust_part.size():
		var d: float = _dust_at[i].distance_to(_eye)
		var s: int = sim.slot_of.get(_dust_part[i], -1)
		if d > DUST_M or s < 0 or sim.n_kind[s] != FactorySim.K_MACHINE:
			continue
		if FactoryAnimPick.is_running(sim.m_stat[s]):
			cands.append([d, i])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	_active_dust = mini(cands.size(), _dust.size())
	for k: int in _dust.size():
		var pt: CPUParticles3D = _dust[k]
		var on: bool = k < cands.size()
		pt.emitting = on
		pt.visible = on
		if on:
			pt.position = _dust_at[cands[k][1] as int]
			pt.speed_scale = 1.0 if running else 0.0


func _make_dust(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Dust%d" % i
	p.amount = 28
	p.lifetime = 1.1
	p.emitting = false
	p.visible = false
	p.direction = Vector3(0.0, 0.7, 0.6)
	p.spread = 38.0
	p.gravity = Vector3(0.0, -3.0, 0.0)
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.4
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.3
	p.damping_min = 0.3
	p.damping_max = 0.6
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.preprocess = 1.0
	p.color_ramp = _ramp(Color(DUST_COLOR, 0.9), Color(DUST_COLOR, 0.0))
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = FireFx.puff_texture()
	quad.material = mat
	p.mesh = quad
	add_child(p)
	return p


func _make_smoke(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Smoke%d" % i
	p.amount = 30
	p.lifetime = 7.0
	p.emitting = false
	p.visible = false
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0.6, 0.35, 0.0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 14.0
	p.scale_amount_max = 24.0
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -12.0
	p.angular_velocity_max = 12.0
	p.damping_min = 0.1
	p.damping_max = 0.25
	p.preprocess = 6.0
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = FireFx.puff_texture()
	quad.material = mat
	p.mesh = quad
	p.color_ramp = _smoke_ramp
	add_child(p)
	return p


static func _ramp(a: Color, b: Color) -> Gradient:
	var g: Gradient = Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g
