class_name HaulerView
extends Node3D
## Sichtbare Abholer (M5.10 B5, `docs/FORTSCHRITT.md` 6.4): Träger und Rückezüge laufen bzw. fahren
## wirklich den Weg Polter ↔ Händler (Träger, Stämme auf dem Rücken oder in der Karre) bzw. Polter
## ↔ Holzankauf (Rückezug) und zurück – Schritt für Schritt, ohne Teleport. Anzahl = angeheuert,
## je Art höchstens [constant MAX_SHOWN] Figuren; den Rest rechnet allein der Kern. Die Lkw
## fahren als Crew-Holz-Lkw der [CrewView] auf den Hauptstraßen (nur, wenn Lkw angeheuert sind).
##
## Nur Darstellung. Zustand je Einheit: Phase, Strecke auf ihrem Weg, Zeit; der Takt folgt
## `2 · Weg / Tempo + Handhabung` aus [DefsProgress.HaulerKind].

## HR-Tafel ([HrBoard]): Jede Einheit hat ein Ziel (Holzankauf, Annahme des Werks oder Lager);
## die Rückezüge halten in einer Abladebucht am Ziel, die Träger bringen ihre Stämme dorthin.
## APPROACH/LEAVE: nur Rückezüge, Einfahrt in bzw. Ausfahrt aus der Abladebucht am Ziel.
enum Phase { TO_PILE, LOAD, TO_DEPOT, UNLOAD, APPROACH, LEAVE }

## Höchstzahl gezeichneter Figuren je Art.
const MAX_SHOWN: int = 12
## Reichweiten (m) der Darstellung: Figuren bzw. Maschinen jenseits davon werden nicht gezeichnet.
const RANGE_FIGURE: float = 320.0
const RANGE_MACHINE: float = 700.0
## Bis hierher (m) laufen die Animationen jedes Bild, weiter weg nur jedes vierte.
const NEAR_ANIM_M: float = 70.0
## Abstand (m), den ein Träger vor dem Händlerstand stehen bleibt; der Rückezug hält weiter
## davor am Holzankauf (Fabrik-Umbau Paket C: das Holzlager als Ziel ist weg).
const STAND_OFF_M: float = 2.4
## (Wartepunkt der Rückezüge vor den Abladebuchten, [HaulTraffic].)
const FORWARDER_OFF_M: float = 18.0
## Rückezug: Laden am Polter und Abladen in der Bucht (s, nur Darstellung; der Kern rechnet
## seinen eigenen Takt) und Tempo der Buchteneinfahrt (m/s).
const FORWARDER_LOAD_S: float = 9.0
const FORWARDER_UNLOAD_S: float = 3.0
const BAY_SPEED_MPS: float = 3.0
## Abstand der Ausfahrpunkte der Buchten auf der Gegenspur (m).
const EXIT_STEP_M: float = 12.0
## Natürliche Tempi der Animationen (m/s), aus `character/manifest.json`.
const WALK_MPS: float = 1.4
const CARRY_MPS: float = 1.1
const CART_MPS: float = 1.2
## Stämme auf dem Rücken bzw. in der Karre (sichtbar, höchstens).
const BACK_LOGS: int = 6
const CART_LOGS: int = 12
const CARRIER_MODEL: String = "res://assets/models/yard/back_carrier.glb"
const CART_MODEL: String = "res://assets/models/yard/hand_cart.glb"
const FORWARDER_MODEL: String = "res://assets/models/vehicles/forwarder.glb"
## Münzen beim Abladen (Geld): Anzahl, Steigzeit (s).
const COINS: int = 4
const COIN_S: float = 1.3


## Eine sichtbare Einheit.
class Unit:
	extends RefCounted
	var kind: String = "carrier"
	var index: int = 0
	var node: Node3D = null
	var anim: AnimationPlayer = null
	var logs: Array[MeshInstance3D] = []
	var cart: Node3D = null
	var cart_logs: Array[MeshInstance3D] = []
	var route: PackedVector2Array = PackedVector2Array()
	var length: float = 0.0
	var phase: Phase = Phase.TO_PILE
	## Strecke vom Polter (0) aus entlang des Wegs, Restzeit der Handhabung, Fahrten.
	var s: float = 0.0
	var timer: float = 0.0
	var trips: int = 0
	var site: int = -1
	var carrying: int = 0
	var started: bool = false
	var frame: int = 0
	var carry_dt: float = 0.0
	var current_anim: String = ""
	## Rückezug: Lage und Fahrtrichtung (Welt x/z) für die Verkehrsregeln, Wartezeit, Bucht und
	## Strecke der Ein-/Ausfahrt (von, nach, Anteil).
	var pos: Vector2 = Vector2(INF, INF)
	var heading: Vector2 = Vector2.ZERO
	var wait: float = 0.0
	var waiting: bool = false
	var pushing: bool = false
	var bay: int = -1
	var leg_from: Vector2 = Vector2.ZERO
	var leg_to: Vector2 = Vector2.ZERO
	var leg_t: float = 0.0
	var load_node: Node3D = null
	## Ohne Polter unterwegs zur Wartestelle an der Front (B1) statt am Händler zu stehen.
	var standby: bool = false
	## Ziel nach der HR-Tafel: [constant HrBoard.TRADER], eine Annahme ("intake:<id>") oder
	## [constant HrBoard.STORE] (Bereitschaft).
	var dest: String = ""


var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null
var view: HandLogView = null
## Warteweg ohne Polter ([member PileView.wait_route]): Händler → Front, Index 0 = Front.
var wait_route: PackedVector2Array = PackedVector2Array()
## Tempo und Ladung je Art (aus den Daten), Karren-Faktor der Träger.
var cart_mult: float = 1.0
var units: Array[Unit] = []
## Hält Bewegung und Münzen an (Screenshots, Tests).
var paused: bool = false
## Wie oft ein wartender Rückezug die Geduld verloren hat (Tests).
var pushes: int = 0

var _sites: Array[PilePlan.Site] = []
var _player: Vector2 = Vector2.ZERO
var _hired: Dictionary[String, int] = {}
var _clock: float = 0.0
var _coins: Array[Dictionary] = []
var _coin_mesh: CylinderMesh = null
var _coin_mat: StandardMaterial3D = null
## Besitzer (Index des Rückezugs, −1 = frei) und Lage der Abladebuchten je Ziel, dazu Lage des
## Ziels (Schlüssel wie [member Unit.dest]); Fahrzeuge und Menschen des letzten Bildes für die
## Verkehrsregeln.
var _bay_owner: Dictionary[String, PackedInt32Array] = {}
var _bay_points: Dictionary[String, PackedVector2Array] = {}
var _dest_at: Dictionary[String, Vector2] = {}
var _intakes: PackedInt32Array = PackedInt32Array()
var _vehicles: Array[Dictionary] = []
var _persons: PackedVector2Array = PackedVector2Array()


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain, p_view: HandLogView) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	view = p_view
	name = "Haulers"


## Zahl der Einheiten einer Art (Tests).
func count(kind: String) -> int:
	var n: int = 0
	for u: Unit in units:
		if u.kind == kind:
			n += 1
	return n


## Zahl der gerade sichtbaren Einheiten (Tests).
func visible_count() -> int:
	var n: int = 0
	for u: Unit in units:
		if u.node != null and u.node.visible:
			n += 1
	return n


## Hält die Einheiten auf dem Stand des Spielstands ([param piles] liefert die Polter-Wege).
func sync(state: GameState, piles: PileView, player: Vector2) -> void:
	if defs == null or not defs.progress.haulers.enabled:
		return
	_player = player
	var crews: Dictionary = state.progress.piles.crews
	_hired["carrier"] = mini(crews.get("carrier", 0) as int, MAX_SHOWN)
	_hired["forwarder"] = mini(crews.get("forwarder", 0) as int, MAX_SHOWN)
	cart_mult = 1.0
	if GameManager.is_running():
		cart_mult = GameManager.session.eco.modifiers(state).haul.carrier_load_mult
	wait_route = piles.wait_route
	_sites.clear()
	for s: PilePlan.Site in piles.front_sites:
		_sites.append(s)
	for s: PilePlan.Site in piles.hand_sites:
		_sites.append(s)
	for kind: String in ["carrier", "forwarder"]:
		_resize(kind, _hired[kind])
	_sync_dests(state)


## Ziele nach der HR-Tafel: Lage des Holzankaufs und der Annahmen des Werks, dann je Einheit das
## Ziel. Von den (höchstens [constant MAX_SHOWN]) gezeichneten Einheiten steht jede für einen
## gleichmäßig gewählten Kopf der ganzen Gruppe, damit die Anteile der Tafel sichtbar bleiben.
func _sync_dests(state: GameState) -> void:
	var trader: Vector2 = view.trader_at if view != null else Vector2.ZERO
	_dest_at.clear()
	_dest_at[HrBoard.TRADER] = trader
	_intakes = PackedInt32Array()
	var works: FactoryWorks = state.works
	if works != null:
		for id: int in works.intake_ids():
			var c: Vector2 = works.part_center(id)
			if c.x != INF:
				_intakes.append(id)
				_dest_at[HrBoard.intake_target(id)] = c
	for k: String in _bay_points.keys():
		if not _dest_at.has(k):
			_bay_points.erase(k)
			_bay_owner.erase(k)
	var board: HrBoard = state.progress.hr
	for u: Unit in units:
		var total: int = state.progress.piles.crews.get(u.kind, 0) as int
		var shown: int = maxi(mini(total, MAX_SHOWN), 1)
		var virt: int = int((float(u.index) + 0.5) * float(total) / float(shown))
		_set_dest(u, _resolve(u, board.target_for(u.kind, virt, total, _intakes)))


## Ziel der Tafel in einen Schlüssel von [member _dest_at] (oder [constant HrBoard.STORE]):
## Standard = Annahmen reihum, ohne Annahme der Holzankauf.
func _resolve(u: Unit, target: String) -> String:
	if target == HrBoard.STORE:
		return HrBoard.STORE
	if target == HrBoard.AUTO:
		if _intakes.is_empty():
			return HrBoard.TRADER
		return HrBoard.intake_target(_intakes[u.index % _intakes.size()])
	return target if _dest_at.has(target) else HrBoard.TRADER


## Lage des Ziels [param dest]; unbekannt oder leer = Holzankauf.
func _dest_pos(dest: String) -> Vector2:
	if _dest_at.has(dest):
		return _dest_at[dest]
	return view.trader_at if view != null else Vector2.ZERO


func _set_dest(u: Unit, key: String) -> void:
	if u.dest == key:
		return
	_release_bay(u)
	u.dest = key
	u.route = PackedVector2Array()
	u.phase = Phase.TO_PILE
	u.carrying = 0
	u.waiting = false
	u.started = false


func _resize(kind: String, want: int) -> void:
	var have: int = count(kind)
	for i: int in range(have, want):
		var u: Unit = Unit.new()
		u.kind = kind
		u.index = i
		units.append(u)
	for i: int in range(units.size() - 1, -1, -1):
		var u2: Unit = units[i]
		if u2.kind == kind and u2.index >= want:
			_release_bay(u2)
			if u2.node != null:
				u2.node.queue_free()
			units.remove_at(i)


func _process(delta: float) -> void:
	if paused or (units.is_empty() and _coins.is_empty()):
		return
	var dt: float = minf(delta, 0.1)
	_clock += dt
	_snapshot_traffic()
	for u: Unit in units:
		_step(u, dt)
	_update_coins(dt)


# --- Ablauf -------------------------------------------------------------------------------


func _kind_def(kind: String) -> DefsProgress.HaulerKind:
	return defs.progress.haulers.kind(kind)


func _handle_s(u: Unit) -> float:
	return _kind_def(u.kind).handle_s * 0.5


## Wählt Polter und Weg der nächsten Fahrt; false ohne Polter.
func _plan(u: Unit) -> bool:
	if _sites.is_empty():
		u.route = PackedVector2Array()
		u.length = 0.0
		u.site = -1
		return false
	var pick: int = posmod(u.index * 5 + u.trips, _sites.size())
	var site: PilePlan.Site = _sites[pick]
	u.site = site.id
	u.route = _route_for(u, site)
	u.length = PilePlan.route_length(u.route)
	return u.length > 0.5


## Ohne Polter: Träger ziehen vom Händler zur Wartestelle an der Front (Weg [member wait_route]),
## statt mit leerem Karren am Stand zu warten. false, wenn es keinen Weg gibt.
func _start_standby(u: Unit) -> bool:
	if u.kind != "carrier" or wait_route.size() < 2:
		return false
	var site: PilePlan.Site = PilePlan.Site.new()
	site.id = -2
	site.route = wait_route
	u.route = _route_for(u, site)
	u.length = PilePlan.route_length(u.route)
	if u.length <= 0.5:
		u.route = PackedVector2Array()
		return false
	u.site = -2
	u.standby = true
	u.phase = Phase.TO_PILE
	u.s = u.length
	return true


## Wartestelle der Träger: gestaffelt entlang der Straße, damit sie nicht ineinander stehen.
func _standby_stop(u: Unit) -> float:
	return minf(float(u.index % 8) * 1.4, u.length * 0.5)


func _route_for(u: Unit, site: PilePlan.Site) -> PackedVector2Array:
	var r: PackedVector2Array = site.route.duplicate()
	if r.size() < 2:
		return r
	# Träger: vor dem Stand stehen bleiben; der Rückezug hält weiter davor am Holzankauf.
	# Der Weg endet am Ziel der HR-Tafel (Holzankauf oder Annahme).
	r[r.size() - 1] = _dest_pos(u.dest)
	var last: Vector2 = r[r.size() - 1]
	var prev: Vector2 = r[r.size() - 2]
	var dir: Vector2 = (last - prev).normalized()
	var off: float = FORWARDER_OFF_M if u.kind == "forwarder" else STAND_OFF_M
	r[r.size() - 1] = last - dir * off
	return r


func _speed(u: Unit) -> float:
	return _kind_def(u.kind).speed_mps


func _step(u: Unit, dt: float) -> void:
	if not u.started:
		u.started = true
		_first_pose(u)
	var near: bool = _near(u)
	if u.dest == HrBoard.STORE:
		u.route = PackedVector2Array()
		u.carrying = 0
		_idle(u, near, dt)
		return
	var resume: float = -1.0
	if u.standby and not _sites.is_empty():
		# Es gibt wieder einen Polter: von der Wartestelle aus dorthin (kein Sprung zum Händler).
		resume = u.s / maxf(u.length, 0.1)
		u.standby = false
		u.route = PackedVector2Array()
	if u.route.size() < 2:
		if not _plan(u):
			if not _start_standby(u):
				_idle(u, near, dt)
				return
		elif resume >= 0.0:
			u.s = u.length * resume
			u.phase = Phase.TO_PILE
	if u.standby:
		u.s = maxf(u.s - _speed(u) * dt, _standby_stop(u))
		u.carrying = 0
		_show(u, near, dt)
		return
	if u.kind == "forwarder":
		_step_forwarder(u, near, dt)
		return
	match u.phase:
		Phase.TO_PILE:
			u.s -= _speed(u) * dt
			u.carrying = 0
			if u.s <= 0.0:
				u.s = 0.0
				u.phase = Phase.LOAD
				u.timer = _handle_s(u)
		Phase.LOAD:
			u.timer -= dt
			u.carrying = 0
			if u.timer <= 0.0:
				u.carrying = _load_of(u)
				u.phase = Phase.TO_DEPOT
		Phase.TO_DEPOT:
			u.s += _speed(u) * dt
			if u.s >= u.length:
				u.s = u.length
				u.phase = Phase.UNLOAD
				u.timer = _handle_s(u)
				_on_arrived(u)
		Phase.UNLOAD:
			u.timer -= dt
			if u.timer <= 0.0:
				u.carrying = 0
				u.trips += 1
				u.route = PackedVector2Array()
				u.phase = Phase.TO_PILE
				if _plan(u):
					u.s = u.length
	_show(u, near, dt)


# --- Rückezüge: Verkehrsregeln und Abladebuchten ([HaulTraffic]) ---------------------------


## Lage und Richtung aller Rückezüge und aller Menschen vom letzten Bild (unabhängig von der
## Reihenfolge der Einheiten, damit jedes Bild gleich ausfällt).
func _snapshot_traffic() -> void:
	_vehicles.clear()
	_persons = PackedVector2Array([_player])
	for u: Unit in units:
		if u.pos.x == INF:
			continue
		if u.kind == "forwarder":
			_vehicles.append({"index": u.index, "pos": u.pos, "dir": u.heading})
		else:
			_persons.append(u.pos)


## Hält der Rückezug [param u] an (Fahrzeug oder Mensch voraus)? Nach [constant
## HaulTraffic.PATIENCE_S] fährt er trotzdem kurz weiter, damit nichts verklemmt.
func _hold(u: Unit, dt: float) -> bool:
	if u.pos.x == INF or not HaulTraffic.blocked(u.index, u.pos, u.heading, _vehicles, _persons):
		u.wait = 0.0
		u.waiting = false
		u.pushing = false
		return false
	u.wait += dt
	u.waiting = true
	if u.wait <= HaulTraffic.PATIENCE_S:
		return true
	# Geduld zu Ende: zwei Sekunden lang trotzdem fahren, dann wieder die Regeln.
	if not u.pushing:
		u.pushing = true
		pushes += 1
	if u.wait > HaulTraffic.PATIENCE_S + 2.0:
		u.wait = 0.0
		u.pushing = false
	return false


## Abladebuchten am Ziel [param dest] (die erste zeigt zur Spielfeldmitte).
func _bays(dest: String) -> PackedVector2Array:
	if not _bay_points.has(dest):
		var at: Vector2 = _dest_pos(dest)
		_bay_points[dest] = HaulTraffic.bay_points(at, (-at).normalized())
		_bay_owner[dest] = PackedInt32Array([-1, -1, -1])
	return _bay_points[dest]


func _release_bay(u: Unit) -> void:
	var owners: PackedInt32Array = _bay_owner.get(u.dest, PackedInt32Array())
	if u.bay >= 0 and u.bay < owners.size() and owners[u.bay] == u.index:
		owners[u.bay] = -1
		_bay_owner[u.dest] = owners
	u.bay = -1


## Punkt auf dem Weg bei Strecke [param s] in der Fahrspur (rechts der Fahrtrichtung);
## [param inbound]: Fahrt zum Holzankauf.
func _lane_pos(u: Unit, s: float, inbound: bool) -> Vector2:
	var at: Array[Vector2] = PilePlan.route_at(u.route, s)
	var travel: Vector2 = at[1] if inbound else -at[1]
	return at[0] + HaulTraffic.right_of(travel) * HaulTraffic.LANE_M * HaulTraffic.lane_factor(s)


func _step_forwarder(u: Unit, near: bool, dt: float) -> void:
	match u.phase:
		Phase.TO_PILE:
			if not _hold(u, dt):
				u.s -= _speed(u) * dt
			u.carrying = 0
			if u.s <= 0.0:
				u.s = 0.0
				u.phase = Phase.LOAD
				u.timer = FORWARDER_LOAD_S
		Phase.LOAD:
			u.timer -= dt
			u.carrying = 0
			u.waiting = false
			if u.timer <= 0.0:
				u.carrying = _load_of(u)
				u.phase = Phase.TO_DEPOT
		Phase.TO_DEPOT:
			if u.s < u.length and not _hold(u, dt):
				u.s += _speed(u) * dt
			if u.s >= u.length:
				u.s = u.length
				_enter_bay(u)
		Phase.APPROACH:
			if not _hold(u, dt):
				_advance_leg(u, dt)
			if u.leg_t >= 1.0:
				u.phase = Phase.UNLOAD
				u.timer = FORWARDER_UNLOAD_S
		Phase.UNLOAD:
			u.timer -= dt
			u.waiting = false
			if u.timer <= 0.0:
				_leave_bay(u)
		Phase.LEAVE:
			if not _hold(u, dt):
				_advance_leg(u, dt)
			if u.leg_t > 0.5:
				_release_bay(u)
			if u.leg_t >= 1.0:
				_release_bay(u)
				u.phase = Phase.TO_PILE
	_show(u, near, dt)


## Am Wartepunkt vor dem Holzankauf: nächste freie Bucht belegen und einfahren, sonst warten
## (in der Fahrspur; Nachfolger halten hinter ihm).
func _enter_bay(u: Unit) -> void:
	var bays: PackedVector2Array = _bays(u.dest)
	var owners: PackedInt32Array = _bay_owner[u.dest]
	var k: int = HaulTraffic.nearest_free_bay(bays, owners, u.pos) if not bays.is_empty() else -1
	if k < 0:
		u.waiting = true
		return
	owners[k] = u.index
	_bay_owner[u.dest] = owners
	u.bay = k
	u.leg_from = _lane_pos(u, u.length, true)
	u.leg_to = bays[k]
	u.leg_t = 0.0
	u.waiting = false
	u.phase = Phase.APPROACH


## Abgeladen: neuen Weg planen und aus der Bucht auf die Gegenspur fahren.
func _leave_bay(u: Unit) -> void:
	u.carrying = 0
	u.trips += 1
	var from: Vector2 = u.leg_to
	u.route = PackedVector2Array()
	u.phase = Phase.TO_PILE
	if not _plan(u):
		_release_bay(u)
		return
	# Jede Bucht hat ihren eigenen Ausfahrpunkt (12 m Staffelung), sodass zwei Fahrzeuge nicht
	# an derselben Stelle auf die Gegenspur treffen.
	u.s = maxf(u.length - EXIT_STEP_M * float(maxi(u.bay, 0)), 0.0)
	u.leg_from = from
	u.leg_to = _lane_pos(u, u.s, false)
	u.leg_t = 0.0
	u.phase = Phase.LEAVE


func _advance_leg(u: Unit, dt: float) -> void:
	var span: float = maxf(u.leg_from.distance_to(u.leg_to), 0.1)
	u.leg_t = minf(u.leg_t + BAY_SPEED_MPS * dt / span, 1.0)


## Beladung dieser Fahrt (Stämme), mit dem Karren-Faktor bei den Trägern.
func _load_of(u: Unit) -> int:
	var k: DefsProgress.HaulerKind = _kind_def(u.kind)
	return maxi(roundi(k.load_of(cart_mult)), 1)


## Erste Lage: auf dem Weg verteilt (Einheiten starten nicht alle am Händler), mit Phase.
func _first_pose(u: Unit) -> void:
	if not _plan(u):
		return
	var h: float = float(posmod(u.index * 7919 + 104729, 1000)) / 1000.0
	u.s = u.length * h
	u.phase = Phase.TO_DEPOT if posmod(u.index, 2) == 0 else Phase.TO_PILE
	u.carrying = _load_of(u) if u.phase == Phase.TO_DEPOT else 0


## Ankunft am Ziel: bei den Trägern legt der Stamm auf die Waage, Münzen steigen auf.
func _on_arrived(u: Unit) -> void:
	if u.kind != "carrier" or view == null or view.stand == null or u.dest != HrBoard.TRADER:
		return
	if Vector2(view.trader_at).distance_to(_player) > RANGE_FIGURE:
		return
	view.weigh()
	for k: int in COINS:
		_spawn_coin(k)


# --- Darstellung --------------------------------------------------------------------------


func _near(u: Unit) -> bool:
	if u.route.size() < 2:
		return _player.distance_to(view.trader_at if view != null else Vector2.ZERO) < RANGE_FIGURE
	var at: Array[Vector2] = PilePlan.route_at(u.route, u.s)
	var lim: float = RANGE_FIGURE if u.kind == "carrier" else RANGE_MACHINE
	return at[0].distance_to(_player) <= lim


func _idle(u: Unit, near: bool, dt: float) -> void:
	if view == null:
		return
	var at: Vector2 = view.trader_at + Vector2(2.0 + float(u.index % 6) * 0.9, -STAND_OFF_M - 1.0)
	if u.kind == "forwarder":
		# Geparkt in zwei Reihen mit Platz für jeden (kein Überlappen).
		var row: float = floorf(float(u.index) / 6.0)
		at = view.trader_at + Vector2(14.0 + row * 8.0, float(u.index % 6) * 8.0 - 20.0)
	u.pos = at
	u.heading = Vector2(0.0, -1.0)
	_place(u, near, at, Vector2(0.0, -1.0), "Idle" if u.kind == "forwarder" else "idle", 1.0, dt)
	_show_fw_load(u)


## Darstellung eines Rückezugs: Fahrspur, Ein-/Ausfahrt der Bucht, volle Ladung.
func _show_forwarder(u: Unit, near: bool, dt: float) -> void:
	var at: Vector2 = Vector2.ZERO
	var dir: Vector2 = Vector2(0.0, -1.0)
	var anim: String = "Drive"
	match u.phase:
		Phase.APPROACH, Phase.LEAVE:
			at = u.leg_from.lerp(u.leg_to, clampf(u.leg_t, 0.0, 1.0))
			dir = (u.leg_to - u.leg_from).normalized()
		Phase.UNLOAD:
			at = u.leg_to
			dir = (_dest_pos(u.dest) - at).normalized()
			anim = "Load"
		_:
			var r: Array[Vector2] = PilePlan.route_at(u.route, u.s)
			at = _lane_pos(u, u.s, u.phase != Phase.TO_PILE)
			dir = -r[1] if u.phase == Phase.TO_PILE else r[1]
			if u.phase == Phase.LOAD:
				anim = "Load"
	if u.waiting and anim == "Drive":
		anim = "Idle"
	if dir == Vector2.ZERO:
		dir = Vector2(0.0, -1.0)
	u.pos = at
	u.heading = dir
	_place(u, near, at, dir, anim, 1.0, dt)
	_show_fw_load(u)


## Die volle Ladung (`load` im Modell) ist beim Beladen zuletzt, beim Fahren und zu Beginn des
## Abladens da.
func _show_fw_load(u: Unit) -> void:
	if u.load_node == null:
		return
	var full: bool = u.carrying > 0
	if u.phase == Phase.LOAD:
		full = u.timer < FORWARDER_LOAD_S * 0.4
	elif u.phase == Phase.UNLOAD:
		full = u.timer > FORWARDER_UNLOAD_S * 0.35
	u.load_node.visible = full


func _show(u: Unit, near: bool, dt: float) -> void:
	if u.kind == "forwarder":
		_show_forwarder(u, near, dt)
		return
	var at: Array[Vector2] = PilePlan.route_at(u.route, u.s)
	u.pos = at[0]
	var dir: Vector2 = at[1]
	var moving: bool = u.phase == Phase.TO_PILE or u.phase == Phase.TO_DEPOT
	if u.standby and u.s <= _standby_stop(u) + 0.01:
		moving = false
	if u.phase == Phase.TO_PILE:
		dir = -dir
	if dir == Vector2.ZERO:
		dir = Vector2(0.0, -1.0)
	var anim: String = "idle"
	var speed: float = 1.0
	if u.kind == "carrier":
		if moving:
			var loaded: bool = u.carrying > 0
			if loaded and cart_mult > 1.0:
				anim = "push_cart"
				speed = _speed(u) / CART_MPS
			elif loaded:
				anim = "carry_logs"
				speed = _speed(u) / CARRY_MPS
			else:
				anim = "walk"
				speed = _speed(u) / WALK_MPS
	else:
		anim = "Drive" if moving else "Load"
	_place(u, near, at[0], dir, anim, speed, dt)


func _place(
	u: Unit, near: bool, at: Vector2, dir: Vector2, anim: String, speed: float, dt: float
) -> void:
	if not near:
		if u.node != null:
			u.node.visible = false
		return
	if u.node == null:
		_make_node(u)
	if u.node == null:
		return
	u.node.visible = true
	var y: float = terrain.height(at.x, at.y) if terrain != null else 0.0
	u.node.position = Vector3(at.x, y, at.y)
	u.node.rotation.y = atan2(-dir.x, -dir.y)
	if u.kind == "carrier":
		_show_loads(u)
	_play(u, anim, speed, dt, at.distance_to(_player) <= NEAR_ANIM_M)


func _play(u: Unit, anim: String, speed: float, dt: float, near_anim: bool) -> void:
	if u.anim == null:
		return
	if anim != u.current_anim and u.anim.has_animation(anim):
		u.current_anim = anim
		u.anim.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		u.anim.play(anim)
	u.anim.speed_scale = speed
	# Fern: der Player läuft nur jedes vierte Bild (Skelett-Budget).
	u.frame += 1
	u.anim.active = near_anim or u.frame % 4 == 0
	u.carry_dt = dt


func _show_loads(u: Unit) -> void:
	var cart_on: bool = cart_mult > 1.0 and u.carrying > 0
	var n: int = u.carrying
	for k: int in u.logs.size():
		u.logs[k].visible = not cart_on and k < n
	if u.cart != null:
		u.cart.visible = cart_mult > 1.0
	for k: int in u.cart_logs.size():
		u.cart_logs[k].visible = cart_on and k < n


func _make_node(u: Unit) -> void:
	if u.kind == "forwarder":
		if not ResourceLoader.exists(FORWARDER_MODEL):
			return
		u.node = CrewFigures.machine(FORWARDER_MODEL)
		if u.node == null:
			return
		u.node.name = "Forwarder%d" % u.index
		add_child(u.node)
		u.anim = VehicleModels.player_of(u.node)
		u.load_node = u.node.find_child("load", true, false) as Node3D
		return
	var fig: Node3D = VehicleModels.character(0)
	if fig == null:
		return
	fig.name = "Carrier%d" % u.index
	add_child(fig)
	u.node = fig
	u.anim = VehicleModels.player_of(fig)
	_attach_gear(u, fig)


## Trage auf dem Rücken (Empty `back`) mit Stämmen, dazu die Karre vor der Figur.
func _attach_gear(u: Unit, fig: Node3D) -> void:
	var log_mesh: ArrayMesh = HandLogView.log_mesh()
	var back: Node3D = fig.find_child("back", true, false) as Node3D
	if back != null and ResourceLoader.exists(CARRIER_MODEL):
		var frame: Node3D = (load(CARRIER_MODEL) as PackedScene).instantiate() as Node3D
		AssetMeshes.toonify(frame)
		back.add_child(frame)
		for k: int in BACK_LOGS:
			var slot: Node3D = frame.find_child("log_%d" % (k % 3 + 1), true, false) as Node3D
			var mi: MeshInstance3D = _log_instance(log_mesh, 0.4)
			mi.rotation.y = PI * 0.5
			var at: Vector3 = slot.position if slot != null else Vector3(0.0, -0.4, 0.0)
			mi.position = at + Vector3(0.0, -0.08, 0.2 * floorf(k / 3.0))
			frame.add_child(mi)
			u.logs.append(mi)
	if ResourceLoader.exists(CART_MODEL):
		var cart: Node3D = (load(CART_MODEL) as PackedScene).instantiate() as Node3D
		CartModel.fix(cart)
		AssetMeshes.toonify(cart)
		# Der Griff (Modell −Z) liegt an der Figur, der Kasten vor ihr.
		cart.rotation.y = PI
		cart.position = Vector3(0.0, 0.0, -1.55)
		cart.visible = false
		fig.add_child(cart)
		u.cart = cart
		var load_node: Node3D = cart.find_child("load", true, false) as Node3D
		var base: Vector3 = load_node.position if load_node != null else Vector3(0.0, 0.65, 0.0)
		for k: int in CART_LOGS:
			var mi2: MeshInstance3D = _log_instance(log_mesh, 0.4)
			var layer: int = floori(float(k) / 4.0)
			var col: int = k % 4
			mi2.position = base + Vector3((float(col) - 1.5) * 0.22, float(layer) * 0.2 - 0.12, 0.0)
			cart.add_child(mi2)
			u.cart_logs.append(mi2)
	_show_loads(u)


func _log_instance(mesh: ArrayMesh, s: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# --- Münzen (Geld beim Abladen) -----------------------------------------------------------


func _spawn_coin(k: int) -> void:
	if view == null:
		return
	if _coin_mesh == null:
		_coin_mesh = CylinderMesh.new()
		_coin_mesh.top_radius = 0.17
		_coin_mesh.bottom_radius = 0.17
		_coin_mesh.height = 0.05
		_coin_mat = StandardMaterial3D.new()
		_coin_mat.albedo_color = Color(1.0, 0.82, 0.2)
		_coin_mat.emission_enabled = true
		_coin_mat.emission = Color(1.0, 0.7, 0.1)
		_coin_mat.emission_energy_multiplier = 0.6
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = _coin_mesh
	node.material_override = _coin_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var base: Vector3 = to_local(view.scale_global()) + Vector3(0.0, 0.25, 0.0)
	_coins.append(
		{"node": node, "t": -0.18 * float(k), "base": base + Vector3(0.12 * k - 0.2, 0.0, 0.0)}
	)


func _update_coins(dt: float) -> void:
	for i: int in range(_coins.size() - 1, -1, -1):
		var c: Dictionary = _coins[i]
		var node: MeshInstance3D = c["node"] as MeshInstance3D
		var t: float = (c["t"] as float) + dt
		c["t"] = t
		if t < 0.0:
			node.visible = false
			continue
		node.visible = true
		var u: float = t / COIN_S
		var base: Vector3 = c["base"] as Vector3
		node.position = base + Vector3(0.0, u * 0.9, 0.0)
		node.rotation.x = u * 9.0
		if u >= 1.0:
			node.queue_free()
			_coins.remove_at(i)


# --- Hilfen für Tests und Screenshots ------------------------------------------------------


## Setzt die Einheit [param index] der Art [param kind] auf [param phase] bei Anteil
## [param frac] (0..1) ihres Wegs, beladen wie die Phase es verlangt (Screenshots, Tests).
func pose_unit(kind: String, index: int, p_phase: Phase, frac: float) -> bool:
	for u: Unit in units:
		if u.kind != kind or u.index != index:
			continue
		u.started = true
		if not _plan(u):
			return false
		u.phase = p_phase
		u.s = u.length * clampf(frac, 0.0, 1.0)
		u.carrying = _load_of(u) if p_phase != Phase.TO_PILE and p_phase != Phase.LOAD else 0
		if kind == "forwarder" and p_phase in [Phase.APPROACH, Phase.UNLOAD, Phase.LEAVE]:
			var bays: PackedVector2Array = _bays(u.dest)
			_release_bay(u)
			u.bay = index % maxi(bays.size(), 1)
			var owners: PackedInt32Array = _bay_owner[u.dest]
			owners[u.bay] = u.index
			_bay_owner[u.dest] = owners
			u.leg_from = _lane_pos(u, u.length, p_phase != Phase.LEAVE)
			u.leg_to = bays[u.bay]
			u.leg_t = 1.0 if p_phase == Phase.UNLOAD else clampf(frac, 0.0, 1.0)
			u.timer = FORWARDER_UNLOAD_S * 0.8
			if p_phase == Phase.LEAVE:
				u.carrying = 0
				var tmp: Vector2 = u.leg_from
				u.leg_from = u.leg_to
				u.leg_to = tmp
		_show(u, true, 0.0)
		return true
	return false


## Lage (Welt-x/z) einer Einheit oder (INF, INF).
func position_of(kind: String, index: int) -> Vector2:
	for u: Unit in units:
		if u.kind == kind and u.index == index and u.node != null:
			return Vector2(u.node.position.x, u.node.position.z)
	return Vector2(INF, INF)
