class_name NightLights
extends Node3D
## Lichter bei Nacht, Regen und Gewitter (M5.13 Punkt 4, `docs/HOLZWIRTSCHAFT.md` 17.5) mit
## strengem Budget:
## - **Leuchtpunkte** (ein MultiMesh, additiv, ein Draw-Call) an allen Lampen in
##   [constant GLOW_M] um die Kamera: Maschinen, Kraftwerke, Stationen, Annahmen, Lager des Werks,
##   Scheinwerfer geparkter Fahrzeuge, Händlerladen und Verkaufsstand, Gebäude der Siedlung.
## - **Echte Lichter** nur für die nächsten [member GraphicsQuality.LAMPS_HIGH] Lampen (Rundum-
##   Lichter ohne Schatten, Forward+-Cluster) und zwei Scheinwerfer am eigenen Fahrzeug.
## Die Auswahl läuft alle [constant REFRESH_S] s; Lichter blenden mit [constant FADE_RATE] ein und
## aus, damit beim Wechsel nichts aufspringt. Reine Ansicht; liest nur Knoten und Werks-Ansicht.

const REFRESH_S: float = 0.2
## Lampen weiter als dies bekommen keinen Leuchtpunkt, weiter als [constant LIGHT_M] kein Licht.
const GLOW_M: float = 220.0
const LIGHT_M: float = 90.0
const GLOW_MAX: int = 160
## Leuchtpunkt: Groesse, Deckkraft und Warmton (dezent, kein weisser Ball).
const GLOW_SCALE: float = 0.5
const GLOW_ALPHA: float = 0.32
const WARM: Color = Color(1.0, 0.72, 0.4)
## Einblend-Geschwindigkeit (Anteil der Energie je Sekunde).
const FADE_RATE: float = 2.5
const LAMP_COLOR: Color = Color(1.0, 0.86, 0.6)
const HEAD_COLOR: Color = Color(1.0, 0.94, 0.8)
## Höhe der Gebäudelampe über dem Gebäudenullpunkt (m).
const BUILDING_LAMP_Y: float = 4.4
const SHOP_LAMP_Y: float = 3.4
const SPOT_RANGE: float = 38.0
const SPOT_ANGLE: float = 26.0
const SPOT_ENERGY: float = 5.5
## Lampen-Art -> [range m, Energie, Größe des Leuchtpunkts m].
const KIND_FACTORY: Vector3 = Vector3(9.0, 0.85, 1.5)
const KIND_VEHICLE: Vector3 = Vector3(9.0, 1.1, 1.0)
const KIND_BUILDING: Vector3 = Vector3(11.0, 1.0, 1.8)
const KIND_SHOP: Vector3 = Vector3(10.0, 1.3, 2.0)

var omni: Array[OmniLight3D] = []
var spots: Array[SpotLight3D] = []
var glow: MultiMeshInstance3D = null
## Zahl der gerade hellen Rundum-Lichter und Leuchtpunkte (Tests, Benchmark).
var lit_lights: int = 0
var glow_count: int = 0
## Stufe/Einstellung: höchstens so viele Rundum-Lichter.
var budget: int = GraphicsQuality.LAMPS_HIGH

var _world: GameWorld = null
var _acc: float = REFRESH_S
var _level: float = 0.0
var _eye: Vector3 = Vector3.ZERO
## Kandidaten des letzten Durchlaufs.
var _pos: PackedVector3Array = []
var _col: PackedColorArray = []
var _kind: PackedVector3Array = []
var _d2: PackedFloat32Array = []
var _slot_key: Array[Vector3i] = []
var _slot_energy: PackedFloat32Array = []
var _slot_target: PackedFloat32Array = []
var _spot_on: float = 0.0


func setup(w: GameWorld) -> void:
	_world = w
	top_level = true
	for i: int in GraphicsQuality.LAMPS_HIGH:
		var l: OmniLight3D = OmniLight3D.new()
		l.name = "Lamp%d" % i
		l.shadow_enabled = false
		l.light_specular = 0.15
		l.omni_attenuation = 1.4
		l.visible = false
		l.light_energy = 0.0
		add_child(l)
		omni.append(l)
		_slot_key.append(Vector3i(1 << 30, 0, 0))
		_slot_energy.append(0.0)
		_slot_target.append(0.0)
	for i: int in GraphicsQuality.SPOTS:
		var s: SpotLight3D = SpotLight3D.new()
		s.name = "Headlight%d" % i
		s.shadow_enabled = false
		s.light_specular = 0.3
		s.spot_range = SPOT_RANGE
		s.spot_angle = SPOT_ANGLE
		s.spot_attenuation = 1.1
		s.light_color = HEAD_COLOR
		s.visible = false
		s.top_level = true
		add_child(s)
		spots.append(s)
	_build_glow()


func apply_quality(q: GraphicsQuality) -> void:
	budget = clampi(q.lamp_budget(), 0, omni.size())


## Ein Bild: [param lamp_level] 0..1 (Nacht, Gewitter, Nebel), [param eye] Kamera (global).
func update(delta: float, eye: Vector3, lamp_level: float) -> void:
	_level = lamp_level
	_eye = eye
	_acc += delta
	if _acc >= REFRESH_S:
		_acc = 0.0
		_refresh()
	_fade(delta)
	_update_spots(delta)


# --- Auswahl --------------------------------------------------------------------------------


func _refresh() -> void:
	if _level < 0.02:
		_clear_targets()
		_set_glow(0)
		return
	_pos = PackedVector3Array()
	_col = PackedColorArray()
	_kind = PackedVector3Array()
	_d2 = PackedFloat32Array()
	_gather_factory()
	_gather_vehicles()
	_gather_buildings()
	var cand: Array[int] = []
	for i: int in _pos.size():
		_d2.append(_eye.distance_squared_to(_pos[i]))
		if _d2[i] < GLOW_M * GLOW_M:
			cand.append(i)
	cand.sort_custom(func(a: int, b: int) -> bool: return _d2[a] < _d2[b])
	_assign_lights(cand)
	_write_glow(cand)


func _add(p: Vector3, c: Color, k: Vector3) -> void:
	_pos.append(p)
	_col.append(c)
	_kind.append(k)


func _gather_factory() -> void:
	for view: FactoryWorld in SkyView.factory_views(_world):
		var d: Array = view.parts.lamp_data()
		var at: PackedVector3Array = d[0]
		var cols: PackedColorArray = d[1]
		var xf: Transform3D = view.global_transform
		for i: int in at.size():
			var g: Vector3 = xf * at[i]
			if Vector2(g.x - _eye.x, g.z - _eye.z).length_squared() < GLOW_M * GLOW_M:
				_add(g, cols[i], KIND_FACTORY)


func _gather_vehicles() -> void:
	var fv: FleetView = _world.fleet_view
	if fv == null:
		return
	for n: Node3D in fv.lamp_nodes():
		var length: float = n.get_meta("length", 4.0)
		var xf: Transform3D = n.global_transform
		var head: Vector3 = xf * Vector3(0.0, 0.9, -(length * 0.5 + 0.5))
		_add(head, HEAD_COLOR, KIND_VEHICLE)


func _gather_buildings() -> void:
	var fv: FleetView = _world.fleet_view
	if fv != null:
		if fv.buildings != null:
			for nm: String in fv.buildings.names():
				_add_node(fv.buildings.node_of(nm), BUILDING_LAMP_Y, KIND_BUILDING)
		if fv.settlement != null:
			for nm: String in fv.settlement.building_names():
				_add_node(fv.settlement.node_of(nm), BUILDING_LAMP_Y, KIND_BUILDING)
	var trade: TradeSite = _world.logs.trade if _world.logs != null else null
	if trade != null:
		_add_node(trade.shop, SHOP_LAMP_Y, KIND_SHOP)
		_add_node(trade.stand, SHOP_LAMP_Y - 0.8, KIND_SHOP)


func _add_node(n: Node3D, lift: float, k: Vector3) -> void:
	if n == null or not n.is_inside_tree() or not n.visible:
		return
	_add(n.global_position + Vector3(0.0, lift, 0.0), LAMP_COLOR, k)


## Die nächsten [member budget] Lampen im Radius [constant LIGHT_M] bekommen Rundum-Lichter;
## wer schon eins hat, behält es (kein Springen beim Neuordnen).
func _assign_lights(cand: Array[int]) -> void:
	var want: Dictionary[Vector3i, int] = {}
	for i: int in cand:
		if want.size() >= budget or _d2[i] > LIGHT_M * LIGHT_M:
			break
		want[_key(_pos[i])] = i
	var free: Array[int] = []
	for s: int in omni.size():
		if s >= budget:
			_slot_target[s] = 0.0
		elif not want.has(_slot_key[s]):
			free.append(s)
			_slot_target[s] = 0.0
		else:
			_apply_spot(s, want[_slot_key[s]])
			want.erase(_slot_key[s])
	for k: Vector3i in want:
		if free.is_empty():
			break
		var s: int = free.pop_front()
		_slot_key[s] = k
		_slot_energy[s] = 0.0
		omni[s].light_energy = 0.0
		_apply_spot(s, want[k])


func _apply_spot(s: int, i: int) -> void:
	var l: OmniLight3D = omni[s]
	l.position = _pos[i]
	l.light_color = _col[i]
	l.omni_range = _kind[i].x
	_slot_target[s] = _kind[i].y


func _clear_targets() -> void:
	for s: int in omni.size():
		_slot_target[s] = 0.0


static func _key(p: Vector3) -> Vector3i:
	return Vector3i(roundi(p.x * 4.0), roundi(p.y * 4.0), roundi(p.z * 4.0))


func _fade(delta: float) -> void:
	var lit: int = 0
	for s: int in omni.size():
		var tgt: float = _slot_target[s] * _level
		_slot_energy[s] = move_toward(_slot_energy[s], tgt, FADE_RATE * maxf(tgt, 0.8) * delta)
		var l: OmniLight3D = omni[s]
		l.light_energy = _slot_energy[s]
		l.visible = _slot_energy[s] > 0.01
		if l.visible:
			lit += 1
	lit_lights = lit


# --- Scheinwerfer am eigenen Fahrzeug --------------------------------------------------------


func _update_spots(delta: float) -> void:
	var drv: DrivenVehicle = _world.rig.driven if _world.rig.in_vehicle() else null
	var want: float = _level if drv != null and drv.is_inside_tree() else 0.0
	_spot_on = move_toward(_spot_on, want, FADE_RATE * delta)
	for i: int in spots.size():
		var s: SpotLight3D = spots[i]
		s.visible = _spot_on > 0.02 and drv != null
		if not s.visible:
			continue
		var xf: Transform3D = drv.global_transform
		var length: float = drv.size().x
		var side: float = -0.7 if i == 0 else 0.7
		var at: Vector3 = xf * Vector3(side, 0.95, -(length * 0.5 + 0.2))
		var b: Basis = xf.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(-5.0))
		s.global_transform = Transform3D(b, at)
		s.light_energy = SPOT_ENERGY * _spot_on


# --- Leuchtpunkte ----------------------------------------------------------------------------


func _build_glow() -> void:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	var g: Gradient = Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.12, 0.45, 1.0])
	g.colors = PackedColorArray(
		[Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.08), Color(1, 1, 1, 0)]
	)
	var tex: GradientTexture2D = GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = m
	mm.mesh = quad
	mm.instance_count = GLOW_MAX
	mm.visible_instance_count = 0
	glow = MultiMeshInstance3D.new()
	glow.name = "Glow"
	glow.multimesh = mm
	glow.top_level = true
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.extra_cull_margin = 4000.0
	add_child(glow)


func _write_glow(cand: Array[int]) -> void:
	var mm: MultiMesh = glow.multimesh
	var n: int = mini(cand.size(), GLOW_MAX)
	for k: int in n:
		var i: int = cand[k]
		var dist: float = sqrt(_d2[i])
		var fade: float = 1.0 - smoothstep(GLOW_M * 0.55, GLOW_M, dist)
		var size: float = _kind[i].z * GLOW_SCALE * (1.0 + dist * 0.003)
		mm.set_instance_transform(
			k, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), _pos[i])
		)
		var c: Color = _col[i].lerp(WARM, 0.55)
		mm.set_instance_color(k, Color(c.r, c.g, c.b, GLOW_ALPHA * fade * _level))
	_set_glow(n)


func _set_glow(n: int) -> void:
	glow_count = n
	glow.multimesh.visible_instance_count = n
	glow.visible = n > 0
