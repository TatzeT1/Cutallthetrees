class_name CrewRoad
extends RefCounted
## Holz-Lkw (P4) und Kolonnen (P6) der [CrewView] auf der Hauptstraße nächst dem Spieler, und
## die Blockade (ausgelagert in Playtest-Runde 2, A2, Dateigrenze). Die Strecke der Holz-Lkw
## führt von der Holzannahme gerade hinaus, dann um Maschinen, Zaun und Gebäude herum zum
## Werkstor und weiter zur Straße ([method CrewPlan.truck_route] mit [CrewNav]); sie wird nur neu
## gesucht, wenn sich Werk, Straße oder Rodungsradius merklich ändern. Die nächsten Lkw liegen
## mit allen Rädern auf dem Gelände ([method CrewPose.vehicle]).

## Rodungsradius-Stufe (m), ab der die Strecke neu gesucht wird.
const RHO_STEP: float = 40.0
## Bis zu dieser Entfernung (m) vom Spieler liegen Lkw mit Neigung auf dem Gelände.
const TILT_RANGE: float = 400.0
## Achsabstand und Spurweite (m) der Lkw für die Lage am Hang.
const TRUCK_AXLES: Vector2 = Vector2(9.5, 2.2)
## Lkw bis zu dieser Entfernung (m) vom Spieler zählen als feste Körper für die Crews
## ([CrewSpread], Paket Q, H12).
const BODY_RANGE: float = 300.0

## Lage (x, z, Kurs) der nahen Lkw und Kolonnen-Fahrzeuge im letzten Bild (Welt) und die Strecke,
## deren Fahrspur die Crews für ihre Standplätze freihalten (leer = keine Lkw).
var near_bodies: PackedVector3Array = PackedVector3Array()
var lane_route: PackedVector2Array = PackedVector2Array()

## Umlaufphase (Umläufe seit Start) der Holz-Lkw bzw. Kolonnen. Sie wächst mit der Zeit und nicht
## aus der absoluten Zeit geteilt durch die Streckenlänge: Die Strecke wächst mit dem Rodungsradius,
## und ein Teilen der Gesamtzeit hätte alle Lkw bei jeder Längenänderung über die Karte springen
## lassen („Lkw buggen“, Paket P).
var _cycle_trucks: float = 0.0
var _cycle_convoy: float = 0.0
var _key: String = ""
var _route: PackedVector2Array = PackedVector2Array()
var _plain_key: String = ""
var _plain: PackedVector2Array = PackedVector2Array()


## Lkw und Kolonnen der Ansicht [param v] für das aktuelle Bild setzen.
func update(v: CrewView, dt: float) -> void:
	var nt: int = 0
	var nc: int = 0
	for u: CrewPlan.Unit in v.units:
		if u.kind == CrewPlan.Kind.TRUCK:
			nt += 1
		elif u.kind == CrewPlan.Kind.CONVOY:
			nc += 1
	near_bodies = PackedVector3Array()
	lane_route = PackedVector2Array()
	var loaded: Array[bool] = []
	var trucks: Array[Transform3D] = _transforms(v, nt, 0.0, loaded, dt)
	# Die nächsten Lkw als animierte Szenen (Räder, Ladung auf dem Rückweg), der Rest als
	# MultiMesh (M5.5b).
	var shown: int = v._trucks.show(trucks, loaded, dt)
	v._fill_mm(v._truck_mm, trucks.slice(shown))
	v._fill_mm(v._convoy_mm, _transforms(v, nc, 0.37, [], dt))


## Strecke der Holz-Lkw (Welt-x/z); zwischengespeichert.
func route(v: CrewView, spoke: float) -> PackedVector2Array:
	var key: String = (
		"%.5f|%d|%s|%s|%s"
		% [spoke, floori(v.rho / RHO_STEP), v.truck_depots, v.truck_exits, v.truck_gate]
	)
	if key != _key:
		_key = key
		var check: Callable = Callable()
		if not v.truck_depots.is_empty():
			check = _checker(v, spoke)
		_route = CrewPlan.truck_route(
			spoke, v.rho, v.truck_depots, v.truck_gate, v.truck_exits, check, _limit(v, spoke)
		)
	# Das Ende an der Front folgt dem Rodungsradius genau (die Suche nur in Stufen).
	var r0: float = maxf(v.rho * CrewPlan.ROAD_FROM, CrewPlan.ROAD_MIN_M)
	var r1: float = minf(
		maxf(minf(v.rho * CrewPlan.ROAD_TO, r0 + CrewPlan.ROAD_MAX_SPAN_M), r0 + 10.0),
		_limit(v, spoke)
	)
	_route[_route.size() - 1] = Vector2(cos(spoke), sin(spoke)) * r1
	return _route


## Befahrbarkeit für Lkw zwischen Werk und Straße: eigene [CrewNav] mit den Wänden um Werk,
## Basislager und Siedlung.
func _checker(v: CrewView, spoke: float) -> Callable:
	var nav: CrewNav = CrewNav.new(v.pattern, v.terrain)
	nav.felled = v.streamer.front_eff if v.streamer != null else 0.0
	var r0: float = maxf(v.rho * CrewPlan.ROAD_FROM, CrewPlan.ROAD_MIN_M)
	var road: Vector2 = Vector2(cos(spoke), sin(spoke)) * r0
	var a: Vector2 = v.truck_gate
	var c: Vector2 = (a + road) * 0.5
	for d: Vector2 in v.truck_depots:
		c = (c + d) * 0.5
	var reach: float = a.distance_to(road) * 0.5 + 180.0
	if v.wall_source.is_valid():
		var local: PackedFloat32Array = v.wall_source.call(v._local(c.x, 0.0, c.y), reach)
		nav.set_walls(CrewNav.shifted(local, v.origin.x, v.origin.z))
	return nav.checker(CrewNav.profile_for(CrewPlan.Kind.TRUCK))


## Straßen-Fahrzeuge nach Entfernung zum Spieler (nächste zuerst); [param loaded] bekommt je
## Eintrag, ob der Lkw auf dem Rückweg ist (beladen).
func _transforms(
	v: CrewView, n: int, phase0: float, loaded: Array[bool], dt: float
) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if n <= 0 or v.pattern == null or v.pattern.spoke_angles.is_empty():
		return out
	if not (v.rho > 0.0) or is_inf(v.rho):
		return out
	var dists: Array[float] = []
	var spoke: float = CrewPlan.nearest_spoke(v.pattern, v._player_w.x, v._player_w.y)
	# Holz-Lkw (nicht die Kolonnen) fahren zur Holzannahme, sobald das Werk eine hat.
	var rt: PackedVector2Array = route(v, spoke) if phase0 == 0.0 else _plain_route(v, spoke)
	var ground: Callable = v._ground_fn()
	# Paket Q (H12): Rechtsverkehr je Fahrtrichtung (vorher teilten sich Hin- und Rückweg je nach
	# Nummer eine Spur und fuhren ineinander), Phasen ohne Spiegelpaare (keine zwei Lkw zugleich
	# am Wendepunkt) und höchstens so viele Lkw, dass auf einer Spur [constant
	# CrewSpacing.ROAD_GAP] Abstand bleibt.
	var total: float = maxf(CrewRoute.route_length(rt), 1.0)
	var count: int = CrewSpacing.road_capacity(total, n)
	# Nur die Holz-Lkw halten ihre Spur frei (ohne Lkw bleiben die Standplätze an der Spitze).
	if lane_route.is_empty() and count > 0 and phase0 == 0.0:
		lane_route = rt
	var period: float = 2.0 * total / CrewPlan.TRUCK_SPEED
	var cycle: float = 0.0
	if phase0 == 0.0:
		_cycle_trucks += dt / period
		cycle = _cycle_trucks
	else:
		_cycle_convoy += dt / period
		cycle = _cycle_convoy
	var clock: float = cycle * period
	for i: int in count:
		var phase: float = CrewSpacing.road_phase(i, count, phase0)
		var pose: Vector3 = CrewPlan.route_pose(rt, clock, phase, true)
		var w: Vector2 = Vector2(pose.x, pose.y)
		var dd: float = w.distance_to(v._player_w)
		if dd > CrewPlan.MACHINE_RANGE:
			continue
		if dd < BODY_RANGE:
			near_bodies.append(Vector3(w.x, w.y, pose.z))
		var returning: bool = fposmod(cycle + phase, 1.0) >= 0.5
		var xf: Transform3D = Transform3D(
			Basis(Vector3.UP, pose.z), v._local(w.x, v._ground(w), w.y)
		)
		if dd < TILT_RANGE:
			var lie: Vector3 = CrewPose.vehicle(ground, w, pose.z, TRUCK_AXLES.x, TRUCK_AXLES.y)
			xf = Transform3D(
				VehiclePose.basis(pose.z, Vector2(lie.y, lie.z)), v._local(w.x, lie.x, w.y)
			)
		var k: int = 0
		while k < dists.size() and dists[k] <= dd:
			k += 1
		dists.insert(k, dd)
		out.insert(k, xf)
		# Auf dem Rückweg von der Front zur Annahme beladen.
		loaded.insert(k, returning)
	return out


## Länge der Straße [param spoke] (m): sie endet vor Fluss, Lagune und Berg (INF ohne Karte).
func _limit(v: CrewView, spoke: float) -> float:
	return v.pattern.road_length(spoke) if v.pattern != null else INF


func _plain_route(v: CrewView, spoke: float) -> PackedVector2Array:
	var key: String = "%.5f|%d" % [spoke, floori(v.rho)]
	if key != _plain_key:
		_plain_key = key
		_plain = CrewPlan.truck_route(
			spoke,
			v.rho,
			PackedVector2Array(),
			Vector2.ZERO,
			PackedVector2Array(),
			Callable(),
			_limit(v, spoke)
		)
	return _plain


## Blockade auf die Hauptstraße stellen (jedes Bild, billig).
static func place_blockade(v: CrewView) -> void:
	var spoke: float = CrewPlan.nearest_spoke(v.pattern, v._player_w.x, v._player_w.y)
	var r: float = clampf(v._player_w.length(), v.rho * 0.35, v.rho * 1.1)
	if v.pattern != null:
		r = minf(r, v.pattern.road_length(spoke))
	var w: Vector2 = Vector2(cos(spoke), sin(spoke)) * r
	v._blockade_node.position = v._local(w.x, v._ground(w), w.y)
	v._blockade_node.rotation.y = atan2(-cos(spoke), -sin(spoke))
