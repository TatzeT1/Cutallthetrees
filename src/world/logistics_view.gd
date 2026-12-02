class_name LogisticsView
extends Node3D
## Logistik des Werks in der Welt (M5.11 Teil 1; `docs/HOLZWIRTSCHAFT.md` 4.3, 4.4, 5.1): Pisten
## der Lkw-Routen (Band aus Dreiecken über dem Gelände), die Händler-Bucht am Basislager und der
## Überseekai mit Kran und Frachtschiff am Fluss (erst mit dem Knoten `harbor`). Das Schiff folgt
## dem Zustand [FactoryHarbor.Ship] aus dem Kern (Anlegen, Beladen, Ablegen); zwischen den
## Takten wird mit der Zeit seit dem letzten Takt verfeinert. Reine Ansicht ohne Wirkung auf den
## Spielstand; Kinder tragen Weltkoordinaten (Wurzel folgt dem Render-Ursprung, siehe
## [FactoryWorld]).

## Breite der Piste und der Fahrspuren (m), Höhe über dem Gelände (m).
const ROAD_HALF_M: float = 2.4
const RUT_HALF_M: float = 0.32
const RUT_OFFSET_M: float = 0.95
const ROAD_LIFT_M: float = 0.1
const STEP_M: float = 3.0
## Geländestück zwischen Station und Piste: schmaler Pfad.
const TRAIL_HALF_M: float = 1.1
## Wasserlinie bis Oberkante Kai (m) und Abstand der Schiffsmitte zur Uferlinie (m).
const QUAY_RISE_M: float = 1.0
const BERTH_M: float = 9.55
## Schiff: Weg zum Anleger und Wiegen (m, rad).
const SAIL_M: float = 70.0
const BOB_M: float = 0.06
## Kran: Dauer eines Spiels und Hubhöhe (s, m).
const CRANE_CYCLE_S: float = 8.0
const HOOK_DROP_MAX: float = 6.2
## Container je Schiffsplatz (Teile) und am Kai.
const BOX_ITEMS: int = 48

const COL_ROAD: Color = Color(0.62, 0.5, 0.34)
const COL_RUT: Color = Color(0.46, 0.35, 0.24)
const COL_TRAIL: Color = Color(0.6, 0.52, 0.38)

var terrain: Terrain = null
var lg: DefsLogistics.LogisticsDef = null
var seed_value: int = 0
## Zeit der Animation (s); Screenshots setzen sie, damit der Kran an einer Stelle steht.
var clock: float = 0.0
var ship: FactoryHarbor.Ship = FactoryHarbor.Ship.new()
var tick_hz: int = 10
## false: Zeit der Animation bleibt stehen (Screenshots).
var running: bool = true

var _roads: MeshInstance3D = null
var _road_key: String = ""
var _bay: MeshInstance3D = null
var _quay: Node3D = null
var _ship_node: Node3D = null
var _ship_boxes: Array[MeshInstance3D] = []
var _boom: Node3D = null
var _hook: Node3D = null
var _hook_load: MeshInstance3D = null
var _cable: MeshInstance3D = null
var _yard_boxes: Array[MeshInstance3D] = []
var _berth: Vector3 = Vector3.ZERO
var _along: Vector2 = Vector2.RIGHT
var _water_y: float = 0.0
var _harbor_open: bool = false
var _since: float = 0.0
var _last_ship: Array = []


## Terrain und Daten setzen; baut die Händler-Bucht.
func setup(
	p_terrain: Terrain, p_lg: DefsLogistics.LogisticsDef, p_seed: int, p_tick_hz: int
) -> void:
	name = "Logistics"
	_clear()
	terrain = p_terrain
	lg = p_lg
	seed_value = p_seed
	tick_hz = p_tick_hz
	_build_bay()


func _clear() -> void:
	for n: Node in [_bay, _quay, _ship_node, _roads]:
		if n != null:
			n.queue_free()
	_bay = null
	_quay = null
	_ship_node = null
	_roads = null
	_road_key = ""
	_ship_boxes.clear()
	_yard_boxes.clear()
	_harbor_open = false


## Pisten der Routen: je Route die vier Knoten des Straßengraphen (Weltmeter, [method
## FactoryLand.route_graph]); baut nur bei geänderter Lage neu.
func set_routes(polylines: Array) -> void:
	var key: String = str(polylines)
	if key == _road_key:
		return
	_road_key = key
	if _roads != null:
		_roads.queue_free()
		_roads = null
	if polylines.is_empty():
		return
	var t: ToonMesh = ToonMesh.new()
	for pl: Variant in polylines:
		_ribbon(t, pl as PackedVector2Array)
	_roads = MeshInstance3D.new()
	_roads.name = "Roads"
	_roads.mesh = t.commit()
	_roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_roads)


## Hafen mit Kai und Schiff zeigen oder verbergen (baut den Kai beim ersten Mal).
func set_harbor(open: bool) -> void:
	if open == _harbor_open and (_quay != null or not open):
		return
	_harbor_open = open
	if open and _quay == null:
		_build_quay()
	if _quay != null:
		_quay.visible = open
	if _ship_node != null and not open:
		_ship_node.visible = false


## Schiff aus dem Kern übernehmen (Phase, Rest-Takte, Ladung); setzt den Takt-Zwischenstand
## zurück, sobald sich der Zustand geändert hat.
func set_ship(p_ship: FactoryHarbor.Ship) -> void:
	ship = p_ship
	var now: Array = ship.to_array()
	if now != _last_ship:
		_last_ship = now
		_since = 0.0


## Ein Bild: Zeit voranschreiten lassen, Schiff und Kran stellen.
func update(dt: float) -> void:
	if running:
		clock += dt
	_since += dt
	if _quay == null or not _quay.visible:
		return
	_update_ship()
	_update_crane()


## Lage des Schiffs (Weltmeter, y = Wasserlinie) und Phase, für Tests und Kameras.
func ship_position() -> Vector3:
	return _ship_node.global_position if _ship_node != null else Vector3.INF


func quay_node() -> Node3D:
	return _quay


func bay_node() -> MeshInstance3D:
	return _bay


## Mitte des Liegeplatzes am Kai (Weltmeter, y = Wasserlinie); [constant Vector3.INF] ohne Kai.
func berth() -> Vector3:
	return _berth if _quay != null else Vector3.INF


# --- Bucht ---------------------------------------------------------------------------------------


func _build_bay() -> void:
	var d: Vector2 = Vector2.from_angle(deg_to_rad(lg.bay_yaw_deg))
	var z_local: Vector2 = Vector2(-d.y, d.x)
	var center: Vector2 = lg.bay - z_local * 3.4
	_bay = MeshInstance3D.new()
	_bay.name = "TraderBay"
	_bay.mesh = LogisticsModels.bay()
	_bay.position = Vector3(center.x, terrain.height(center.x, center.y), center.y)
	_bay.rotation.y = atan2(-d.y, d.x)
	add_child(_bay)


# --- Kai und Schiff ------------------------------------------------------------------------------


func _build_quay() -> void:
	var q: FactoryHarbor.Quay = FactoryHarbor.quay(seed_value, lg)
	var probe: Vector2 = q.shore + q.dir * 8.0
	_water_y = terrain.height(probe.x, probe.y) + terrain.water_depth(probe.x, probe.y)
	var y0: float = _water_y + QUAY_RISE_M
	_quay = Node3D.new()
	_quay.name = "Quay"
	_quay.position = Vector3(q.shore.x, y0, q.shore.y)
	_quay.rotation.y = atan2(q.dir.x, q.dir.y)
	add_child(_quay)
	var pile: float = clampf(y0 - terrain.height(probe.x, probe.y) + 1.0, 3.0, 12.0)
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = LogisticsModels.quay(pile)
	_quay.add_child(body)
	# Kran: Ausleger dreht sich um den Turm, Seil und Haken hängen daran.
	_boom = Node3D.new()
	_boom.name = "Boom"
	_boom.position = LogisticsModels.CRANE_AT
	var bm: MeshInstance3D = MeshInstance3D.new()
	bm.mesh = LogisticsModels.crane_boom()
	_boom.add_child(bm)
	_quay.add_child(_boom)
	_cable = MeshInstance3D.new()
	_cable.name = "Cable"
	_cable.mesh = LogisticsModels.crane_cable()
	_quay.add_child(_cable)
	_hook = Node3D.new()
	_hook.name = "Hook"
	var hm: MeshInstance3D = MeshInstance3D.new()
	hm.mesh = LogisticsModels.crane_hook(false)
	_hook.add_child(hm)
	_hook_load = MeshInstance3D.new()
	_hook_load.mesh = LogisticsModels.crane_hook(true)
	_hook.add_child(_hook_load)
	_quay.add_child(_hook)
	# Kisten am Kai (warten aufs Schiff), Wasserlinie und Schiffsachse.
	for i: int in 3:
		var yb: MeshInstance3D = MeshInstance3D.new()
		yb.mesh = LogisticsModels.ship_box(i + 1)
		yb.position = Vector3(-1.6 + 2.5 * float(i), 0.0, 1.6)
		_quay.add_child(yb)
		_yard_boxes.append(yb)
	_along = q.along()
	_berth = Vector3(q.shore.x + q.dir.x * BERTH_M, _water_y, q.shore.y + q.dir.y * BERTH_M)
	_ship_node = Node3D.new()
	_ship_node.name = "Ship"
	var hull: MeshInstance3D = MeshInstance3D.new()
	hull.mesh = LogisticsModels.ship()
	_ship_node.add_child(hull)
	for i: int in LogisticsModels.SHIP_SLOTS.size():
		var sb: MeshInstance3D = MeshInstance3D.new()
		sb.mesh = LogisticsModels.ship_box(i)
		var sl: Vector2 = LogisticsModels.SHIP_SLOTS[i]
		sb.position = Vector3(sl.x, LogisticsModels.DECK_Y + 0.3, sl.y)
		sb.scale = Vector3(0.45, 0.8, 0.55)
		_ship_node.add_child(sb)
		_ship_boxes.append(sb)
	_ship_node.visible = false
	add_child(_ship_node)


## Schiff nach Phase einsetzen: Anfahrt von [constant SAIL_M] vor dem Liegeplatz, Liegen,
## Abfahrt ebenso weit hinaus.
func _update_ship() -> void:
	var frac: float = clampf(_since * float(tick_hz), 0.0, 1.0)
	var off: float = 0.0
	var shown: bool = true
	match ship.phase:
		FactoryHarbor.AWAY:
			shown = false
		FactoryHarbor.DOCKING:
			var p: float = clampf(_progress(frac, lg.ship_dock_ticks), 0.0, 1.0)
			off = -SAIL_M * pow(1.0 - p, 2.0)
		FactoryHarbor.DEPARTING:
			var p2: float = clampf(_progress(frac, lg.ship_depart_ticks), 0.0, 1.0)
			off = SAIL_M * p2 * p2
	_ship_node.visible = shown
	if not shown:
		return
	var t: float = clock
	var bob: float = sin(t * 1.3) * BOB_M
	var yaw: float = atan2(-_along.y, _along.x)
	var at: Vector3 = _berth + Vector3(_along.x, 0.0, _along.y) * off
	at.y += bob
	_ship_node.position = at
	_ship_node.rotation = Vector3(sin(t * 0.9) * 0.012, yaw, sin(t * 1.1) * 0.016)
	var per: int = maxi(BOX_ITEMS, 1)
	var cargo: int = ship.loaded
	var n: int = clampi(ceili(float(cargo) / float(per)), 0, _ship_boxes.size())
	for i: int in _ship_boxes.size():
		_ship_boxes[i].visible = i < n


## Fortschritt der Anfahrt bzw. Abfahrt aus Rest-Takten, verfeinert um den Takt-Bruchteil.
func _progress(frac: float, total: int) -> float:
	return 1.0 - (float(ship.rest) - frac) / float(maxi(total, 1))


## Kran: Ausleger schwenkt zwischen Stapel und Schiff; nur während des Beladens in Bewegung.
func _update_crane() -> void:
	var loading: bool = ship.phase == FactoryHarbor.LOADING and _ship_node.visible
	var yard_n: int = clampi(ceili(float(ship.pending) / float(BOX_ITEMS)), 0, _yard_boxes.size())
	for i: int in _yard_boxes.size():
		_yard_boxes[i].visible = _harbor_open and i < yard_n
	var swing: float = deg_to_rad(95.0)
	var drop: float = 0.8
	var with_load: bool = false
	if loading:
		# Spielphasen: 0–0,2 am Stapel absenken, 0,2–0,4 heben, 0,4–0,7 zum Schiff, 0,7–0,85
		# absenken, 0,85–1 zurück schwenken.
		var u: float = fposmod(clock / CRANE_CYCLE_S, 1.0)
		var yard: float = deg_to_rad(205.0)
		var hatch: float = deg_to_rad(12.0)
		if u < 0.2:
			swing = yard
			drop = lerpf(1.0, HOOK_DROP_MAX - 2.4, _ease(u / 0.2))
		elif u < 0.4:
			swing = yard
			drop = lerpf(HOOK_DROP_MAX - 2.4, 1.0, _ease((u - 0.2) / 0.2))
			with_load = true
		elif u < 0.7:
			swing = lerpf(yard, hatch, _ease((u - 0.4) / 0.3))
			drop = 1.0
			with_load = true
		elif u < 0.85:
			swing = hatch
			drop = lerpf(1.0, HOOK_DROP_MAX - 3.4, _ease((u - 0.7) / 0.15))
			with_load = u < 0.8
		else:
			swing = lerpf(hatch, deg_to_rad(95.0), _ease((u - 0.85) / 0.15))
			drop = lerpf(HOOK_DROP_MAX - 3.4, 0.8, _ease((u - 0.85) / 0.15))
	_boom.rotation.y = swing
	var tip: Vector3 = (
		LogisticsModels.CRANE_AT
		+ Basis(Vector3.UP, swing) * Vector3(0.0, -0.1, LogisticsModels.CRANE_REACH)
	)
	_hook.position = tip + Vector3(0.0, -drop, 0.0)
	_hook_load.visible = with_load
	_cable.position = tip
	_cable.scale = Vector3(1.0, drop, 1.0)


static func _ease(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


# --- Pisten --------------------------------------------------------------------------------------


## Band über dem Gelände entlang [param pl] (Knoten 0 → 1 Pfad, 1 → 2 → 3 Piste mit Fahrspuren).
func _ribbon(t: ToonMesh, pl: PackedVector2Array) -> void:
	for i: int in range(pl.size() - 1):
		var trail: bool = i == 0
		_strip(
			t,
			pl[i],
			pl[i + 1],
			TRAIL_HALF_M if trail else ROAD_HALF_M,
			COL_TRAIL if trail else COL_ROAD,
			0.0
		)
		if not trail:
			for side: float in [-1.0, 1.0]:
				_strip(t, pl[i], pl[i + 1], RUT_HALF_M, COL_RUT, side * RUT_OFFSET_M)


## Streifen von [param a] nach [param b] mit halber Breite [param half] und seitlichem Versatz.
func _strip(t: ToonMesh, a: Vector2, b: Vector2, half: float, col: Color, lateral: float) -> void:
	var dir: Vector2 = (b - a).normalized()
	var side: Vector2 = Vector2(-dir.y, dir.x)
	var seg_len: float = a.distance_to(b)
	var steps: int = maxi(ceili(seg_len / STEP_M), 1)
	var lift: float = ROAD_LIFT_M + (0.012 if lateral != 0.0 else 0.0)
	var prev_l: Vector3 = Vector3.ZERO
	var prev_r: Vector3 = Vector3.ZERO
	for i: int in steps + 1:
		var c: Vector2 = a.lerp(b, float(i) / float(steps)) + side * lateral
		var l: Vector2 = c - side * half
		var r: Vector2 = c + side * half
		var pl: Vector3 = Vector3(l.x, terrain.height(l.x, l.y) + lift, l.y)
		var pr: Vector3 = Vector3(r.x, terrain.height(r.x, r.y) + lift, r.y)
		if i > 0:
			t.quad(prev_l, prev_r, pr, pl, col, Vector3.UP)
		prev_l = pl
		prev_r = pr
