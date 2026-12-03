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

enum Phase { TO_PILE, LOAD, TO_DEPOT, UNLOAD }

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
const FORWARDER_OFF_M: float = 6.0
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


var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null
var view: HandLogView = null
## Tempo und Ladung je Art (aus den Daten), Karren-Faktor der Träger.
var cart_mult: float = 1.0
var units: Array[Unit] = []
## Hält Bewegung und Münzen an (Screenshots, Tests).
var paused: bool = false

var _sites: Array[PilePlan.Site] = []
var _player: Vector2 = Vector2.ZERO
var _hired: Dictionary[String, int] = {}
var _clock: float = 0.0
var _coins: Array[Dictionary] = []
var _coin_mesh: CylinderMesh = null
var _coin_mat: StandardMaterial3D = null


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
	_sites.clear()
	for s: PilePlan.Site in piles.front_sites:
		_sites.append(s)
	for s: PilePlan.Site in piles.hand_sites:
		_sites.append(s)
	for kind: String in ["carrier", "forwarder"]:
		_resize(kind, _hired[kind])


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
			if u2.node != null:
				u2.node.queue_free()
			units.remove_at(i)


func _process(delta: float) -> void:
	if paused or (units.is_empty() and _coins.is_empty()):
		return
	var dt: float = minf(delta, 0.1)
	_clock += dt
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


func _route_for(u: Unit, site: PilePlan.Site) -> PackedVector2Array:
	var r: PackedVector2Array = site.route.duplicate()
	if r.size() < 2:
		return r
	# Träger: vor dem Stand stehen bleiben; der Rückezug hält weiter davor am Holzankauf.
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
	if u.route.size() < 2:
		if not _plan(u):
			_idle(u, near, dt)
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
	if u.kind != "carrier" or view == null or view.stand == null:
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
	_place(u, near, at, Vector2(0.0, -1.0), "idle", 1.0, dt)


func _show(u: Unit, near: bool, dt: float) -> void:
	var at: Array[Vector2] = PilePlan.route_at(u.route, u.s)
	var dir: Vector2 = at[1]
	var moving: bool = u.phase == Phase.TO_PILE or u.phase == Phase.TO_DEPOT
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
		_show(u, true, 0.0)
		return true
	return false


## Lage (Welt-x/z) einer Einheit oder (INF, INF).
func position_of(kind: String, index: int) -> Vector2:
	for u: Unit in units:
		if u.kind == kind and u.index == index and u.node != null:
			return Vector2(u.node.position.x, u.node.position.z)
	return Vector2(INF, INF)
