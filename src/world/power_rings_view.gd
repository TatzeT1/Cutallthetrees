class_name PowerRingsView
extends Node3D
## Versorgungskreise der Kraftwerke und Verteilerkästen im Bau-Modus (M5.11 Teil 2;
## `docs/HOLZWIRTSCHAFT.md` 6.1: „Der Bau-Modus zeigt die Kreise, Netzfarbe je Netz“): je Kreis ein
## Ring auf dem Gelände und ein durchscheinender Vorhang darüber. Die Farbe nennt das Netz;
## überlastete Netze (φ < 1) leuchten orange, Netze ohne Brennstoff bei Bedarf rot. Ein Kreis
## ist beim Setzen eines Kraftwerks auch am Ghost zu sehen. Ein Mesh für alle Kreise, nur neu
## gebaut, wenn sich Werk, Netzzustand, Ghost, Ursprung oder die Kamerazelle ändern. Reine Ansicht.

## Farben der Netze (der Index des Netzes wählt, Reihenfolge deutlich unterscheidbar).
const NET_COLORS: Array[Color] = [
	Color(0.3, 0.85, 1.0),
	Color(0.7, 0.55, 1.0),
	Color(0.45, 0.95, 0.5),
	Color(1.0, 0.85, 0.3),
	Color(1.0, 0.5, 0.8),
	Color(0.6, 0.9, 0.9),
]
const COLOR_OVERLOAD: Color = Color(1.0, 0.55, 0.05)
const COLOR_NO_FUEL: Color = Color(0.95, 0.2, 0.15)
const COLOR_GHOST_OK: Color = Color(0.25, 0.9, 0.4)
const COLOR_GHOST_BAD: Color = Color(1.0, 0.36, 0.3)
## Kreise, deren nächster Punkt weiter als dies vom Auge liegt, entfallen (m).
const MAX_EYE_M: float = 150.0
## Ringstücke blenden ab dieser Entfernung vom Auge über FADE_M aus (kein Linienstapel am Hang).
const FADE_START_M: float = 60.0
const FADE_M: float = 90.0
## Höhe des Rings über dem Gelände (m) und Alpha von Ring und Vorhang.
const LIFT: float = 0.18
const RING_ALPHA: float = 0.95
const CURTAIN_ALPHA: float = 0.22

var origin: WorldOrigin = WorldOrigin.new()
var ground: Callable = Callable()
var fd: DefsFactory3.Factory3Def = null
## Gezeichnete Kreise (Tests und Screenshots).
var rings_shown: int = 0

var _mi: MeshInstance3D = null
var _mat: StandardMaterial3D = null
var _key: int = -1


func _init() -> void:
	name = "PowerRings"
	visible = false
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.vertex_color_use_as_albedo = true
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.disable_fog = true
	_mat.render_priority = 7
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.material_override = _mat
	_mi.extra_cull_margin = 4000.0
	add_child(_mi)


func setup(p_origin: WorldOrigin, p_ground: Callable, p_fd: DefsFactory3.Factory3Def) -> void:
	origin = p_origin
	ground = p_ground
	fd = p_fd


## Zeigt die Kreise der Karte [param map] mit den Netzen [param power] aus Sicht von [param eye]
## (Weltmeter x, z); [param ghost] = {} oder {x, y, radius, ok} (Kreis des Teils, das gesetzt
## werden soll).
func show_works(map: FactoryMap, power: FactoryPower, eye: Vector2, ghost: Dictionary = {}) -> void:
	if map == null or power == null or fd == null or not ground.is_valid():
		hide_all()
		return
	var circles: Array[FactoryPowerReport.Circle] = FactoryPowerReport.circles(map, power, fd)
	var states: PackedStringArray = []
	var h: int = hash(
		[map.rev, roundi(eye.x / 20.0), roundi(eye.y / 20.0), ghost, origin.x, origin.z]
	)
	for c: FactoryPowerReport.Circle in circles:
		var info: FactoryPowerReport.NetInfo = FactoryPowerReport.net_info(power, c.net)
		var st: String = info.state if info != null else FactoryPowerReport.ST_IDLE
		states.append(st)
		h = hash([h, c.net, st])
	if h == _key and visible:
		return
	_key = h
	_rebuild(circles, states, eye, ghost)


func hide_all() -> void:
	visible = false
	rings_shown = 0
	_key = -1


func _rebuild(
	circles: Array[FactoryPowerReport.Circle],
	states: PackedStringArray,
	eye: Vector2,
	ghost: Dictionary
) -> void:
	var verts: PackedVector3Array = []
	var cols: PackedColorArray = []
	var idx: PackedInt32Array = []
	rings_shown = 0
	for i: int in circles.size():
		var c: FactoryPowerReport.Circle = circles[i]
		var mid: Vector2 = FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
		if mid.distance_to(eye) - float(c.radius) > MAX_EYE_M:
			continue
		var inner: Array[Vector3] = []
		for j: int in circles.size():
			var o: FactoryPowerReport.Circle = circles[j]
			if j != i and c.net >= 0 and o.net == c.net:
				var om: Vector2 = FactoryWorks.to_world(Vector2(float(o.x), float(o.y)))
				inner.append(Vector3(om.x, om.y, float(o.radius)))
		_ring(verts, cols, idx, mid, float(c.radius), _color_of(c, states[i]), eye, inner)
		rings_shown += 1
	if not ghost.is_empty():
		var gx: int = ghost["x"]
		var gy: int = ghost["y"]
		var gr: int = ghost["radius"]
		var ok: bool = ghost.get("ok", true)
		var gm: Vector2 = FactoryWorks.to_world(Vector2(float(gx), float(gy)))
		_ring(verts, cols, idx, gm, float(gr), COLOR_GHOST_OK if ok else COLOR_GHOST_BAD, eye, [])
		rings_shown += 1
	if verts.is_empty() or idx.is_empty():
		_mi.mesh = null
		visible = false
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mi.mesh = mesh
	visible = true


func _color_of(c: FactoryPowerReport.Circle, state: String) -> Color:
	match state:
		FactoryPowerReport.ST_THROTTLED:
			return COLOR_OVERLOAD
		FactoryPowerReport.ST_NO_FUEL:
			return COLOR_NO_FUEL
	return NET_COLORS[maxi(c.net, 0) % NET_COLORS.size()]


## Hängt Ring (Streifen auf dem Gelände) und Vorhang (senkrecht, nach oben verblassend) an.
func _ring(
	verts: PackedVector3Array,
	cols: PackedColorArray,
	idx: PackedInt32Array,
	mid: Vector2,
	r: float,
	color: Color,
	eye: Vector2,
	inner: Array[Vector3]
) -> void:
	var segs: int = clampi(roundi(r * 1.3), 40, 360)
	var half_w: float = maxf(0.1, r * 0.0025)
	var curtain: float = clampf(0.6 + r * 0.02, 0.9, 5.0)
	var base: int = verts.size()
	var fades: PackedFloat32Array = []
	var ring_c: Color = Color(color, RING_ALPHA)
	var low_c: Color = Color(color, CURTAIN_ALPHA * clampf(1.6 - r / 150.0, 0.4, 1.0))
	var top_c: Color = Color(color, 0.0)
	for k: int in segs + 1:
		var a: float = TAU * float(k % segs) / float(segs)
		var dx: float = cos(a)
		var dz: float = sin(a)
		var x_in: float = mid.x + dx * (r - half_w)
		var z_in: float = mid.y + dz * (r - half_w)
		var x_out: float = mid.x + dx * (r + half_w)
		var z_out: float = mid.y + dz * (r + half_w)
		var x_m: float = mid.x + dx * r
		var z_m: float = mid.y + dz * r
		var y_m: float = _height(x_m, z_m) + LIFT
		var y_in: float = _height(x_in, z_in) + LIFT
		var y_out: float = _height(x_out, z_out) + LIFT
		var d: float = Vector2(x_m, z_m).distance_to(eye)
		var f: float = clampf(1.0 - (d - FADE_START_M) / FADE_M, 0.0, 1.0)
		# Nur der äußere Rand des Netzes: was im Kreis eines Netz-Nachbarn liegt, entfällt.
		for o: Vector3 in inner:
			if Vector2(x_m, z_m).distance_to(Vector2(o.x, o.y)) < o.z - 0.5:
				f = 0.0
				break
		fades.append(f)
		verts.append(origin.to_local(x_in, y_in, z_in))
		verts.append(origin.to_local(x_out, y_out, z_out))
		verts.append(origin.to_local(x_m, y_m, z_m))
		verts.append(origin.to_local(x_m, y_m + curtain, z_m))
		cols.append(Color(ring_c, ring_c.a * f))
		cols.append(Color(ring_c, ring_c.a * f))
		cols.append(Color(low_c, low_c.a * f))
		cols.append(top_c)
	for k: int in segs:
		if fades[k] <= 0.0 and fades[k + 1] <= 0.0:
			continue
		var a0: int = base + k * 4
		var a1: int = base + (k + 1) * 4
		# Ring: innen/außen, Vorhang: unten/oben.
		idx.append_array(PackedInt32Array([a0, a0 + 1, a1, a1, a0 + 1, a1 + 1]))
		idx.append_array(PackedInt32Array([a0 + 2, a0 + 3, a1 + 2, a1 + 2, a0 + 3, a1 + 3]))


func _height(wx: float, wz: float) -> float:
	var h: float = ground.call(wx, wz)
	return h
