class_name ScreenshotLogs
extends RefCounted
## Screenshot-Zustände für Polter und Abholer (M5.10 Teil B5),
## gereicht über `--hand=logs:<art>` an [ScreenshotHand]:
## - `front`       Front-Polter mit Träger (Träger beladen auf dem Weg zum Händler),
## - `hand`        Hand-Polter am Waldrand (ein Keil, Stämme aus `good_log`),
## - `carrier`     Träger kurz vor dem Händlerstand, Stämme auf der Waage, Münzen,
## - `cart`        Träger mit Karre („Karre für Träger“), beladen unterwegs,
## - `forwarder`   Rückezug lädt am Front-Polter,
## - `load`        Rückezug mit voller Ladung unterwegs,
## - `bays`        fünf Rückezüge am Holzankauf: drei in den Abladebuchten, zwei warten dahinter,
## - `trucks`      Lkw-Kolonne auf der Hauptstraße (angeheuerte Lkw),
## - `slide`       Hand-Fällung: der Stamm rutscht zum Polter (Mitte des Rückens),

## Rückstand (Stämme) und angeheuerte Abholer für die Bilder.
const BACKLOG: float = 420.0


## Spielstand vor dem Start: Rückstand, Abholer und je nach Zustand Hand-Polter.
static func prepare_state(arg: String, st: GameState) -> void:
	var piles: LogPiles = st.progress.piles
	var kind: String = arg.get_slice(":", 0)
	st.capital = maxf(st.capital, 5000.0)
	match kind:
		"front", "carrier", "cart", "forwarder", "bays", "load", "trucks":
			piles.backlog_st = BACKLOG
			piles.backlog_value = BACKLOG * 0.3
			piles.crews = {"carrier": 6, "forwarder": 5 if kind == "bays" else 3, "truck": 4}
			if kind == "cart" and not st.upgrades.has("carrier_cart"):
				st.upgrades["carrier_cart"] = true
		"hand", "slide":
			piles.crews = {"carrier": 2}
			_hand_piles(st)


## Hand-Polter nahe beim Händler: einer mit 22 Stämmen, einer mit 9, einer mit 14.
static func _hand_piles(st: GameState) -> void:
	var piles: LogPiles = st.progress.piles
	var h: DefsProgress.HaulersDef = GameManager.defs.progress.haulers
	var spots: Array[Array] = [
		[-18.0, 26.0, 22, "hand"], [-30.0, 44.0, 9, "hand"], [-8.0, 52.0, 14, "hand"]
	]
	for sp: Array in spots:
		for k: int in sp[2] as int:
			var code: int = HandLogs.code(k % 3, false)
			piles.add_hand_log(
				code,
				HandLogs.to_cm((sp[0] as float) + float(k % 3) * 0.2),
				HandLogs.to_cm(sp[1] as float),
				sp[3] as String,
				st.sim_tick,
				h
			)


## Welt nach dem Laden einrichten. false bei einem Fehler.
static func setup(arg: String, world: GameWorld) -> bool:
	world.auto_logs = false
	var kind: String = arg.get_slice(":", 0)
	match kind:
		"front", "carrier", "cart", "forwarder", "bays", "load", "trucks":
			return _front(world, kind)
		"hand", "slide":
			return _hand(world, kind)
	push_error("SCREENSHOT: unbekanntes --hand=logs:%s" % arg)
	return false


## Stellt den Spieler 12 m vor den Front-Polter mit den meisten Stämmen (auf der Straßenseite).
static func _front(world: GameWorld, kind: String) -> bool:
	world.teleport(0.0, 0.0, 0.0)
	world.sync(true)
	var sites: Array[PilePlan.Site] = world.logs.piles.front_sites
	if sites.is_empty():
		push_error("SCREENSHOT: --hand=logs:%s: keine Front-Polter" % kind)
		return false
	var site: PilePlan.Site = sites[0]
	var axis: Vector2 = Vector2(sin(site.yaw), cos(site.yaw))
	# Von der Straße (Stirnseite) auf den Polter schauen, etwas seitlich.
	var from: Vector2 = Vector2(site.x, site.z) + axis * 15.0 + Vector2(-axis.y, axis.x) * 3.0
	world.teleport(from.x, from.y, 0.0)
	world.sync(true)
	look(world, Vector2(site.x, site.z), 1.1)
	var hv: HaulerView = world.logs.haulers
	hv.paused = true
	var ok: bool = true
	match kind:
		"front":
			hv.pose_unit("carrier", 0, HaulerView.Phase.TO_DEPOT, 0.0)
			hv.pose_unit("carrier", 1, HaulerView.Phase.TO_DEPOT, 0.012)
			hv.pose_unit("carrier", 2, HaulerView.Phase.TO_PILE, 0.02)
		"cart":
			hv.pose_unit("carrier", 0, HaulerView.Phase.TO_DEPOT, 0.01)
			hv.pose_unit("carrier", 1, HaulerView.Phase.TO_PILE, 0.02)
			var cart_at: Vector2 = HaulerPoses.position_of(hv, "carrier", 0)
			var cam: Vector2 = cart_at + Vector2(axis.y, -axis.x) * 3.2 + axis * 3.0
			world.teleport(cam.x, cam.y, 0.0)
			look(world, cart_at, 0.9)
		"forwarder":
			ok = hv.pose_unit("forwarder", 0, HaulerView.Phase.LOAD, 0.0)
			var at: Vector2 = HaulerPoses.position_of(hv, "forwarder", 0)
			look(world, at, 2.2)
		"load":
			ok = hv.pose_unit("forwarder", 0, HaulerView.Phase.TO_DEPOT, 0.04)
			var fw: Vector2 = HaulerPoses.position_of(hv, "forwarder", 0)
			var cam_f: Vector2 = fw + Vector2(-axis.y, axis.x) * 12.0 + axis * 9.0
			world.teleport(cam_f.x, cam_f.y, 0.0)
			look(world, fw, 1.6)
		"bays":
			var buyer: Vector2 = world.logs.trader_at
			ok = hv.pose_unit("forwarder", 0, HaulerView.Phase.UNLOAD, 1.0)
			ok = hv.pose_unit("forwarder", 1, HaulerView.Phase.APPROACH, 0.5) and ok
			ok = hv.pose_unit("forwarder", 2, HaulerView.Phase.LEAVE, 0.4) and ok
			ok = hv.pose_unit("forwarder", 3, HaulerView.Phase.TO_DEPOT, 1.0) and ok
			ok = hv.pose_unit("forwarder", 4, HaulerView.Phase.TO_DEPOT, 0.97) and ok
			var out: Vector2 = (-buyer).normalized()
			var cam_b: Vector2 = buyer + out * 24.0 + Vector2(out.y, -out.x) * 14.0
			world.teleport(cam_b.x, cam_b.y, 0.0)
			look(world, buyer + out * 9.0, 1.2)
		"trucks":
			world.crews.fast_forward(8.0)
			var bodies: PackedVector3Array = world.crews._road.near_bodies
			if bodies.is_empty():
				push_error("SCREENSHOT: --hand=logs:trucks: keine Lkw auf der Straße")
				return false
			var truck: Vector2 = Vector2(bodies[0].x, bodies[0].y)
			var cam3: Vector2 = truck + Vector2(14.0, 9.0)
			world.teleport(cam3.x, cam3.y, 0.0)
			world.sync(true)
			# Die Lkw fahren 11 m/s: nach dem Umsetzen neu stellen, Ziel neu lesen und die Crews
			# anhalten, damit der Lkw bis zum Bild an seiner Stelle bleibt.
			world.crews.fast_forward(0.05)
			var now: PackedVector3Array = world.crews._road.near_bodies
			if not now.is_empty():
				truck = Vector2(now[0].x, now[0].y)
			look(world, truck, 1.8)
			world.crews.running = false
		"carrier":
			return _carrier(world)
	if not ok:
		push_error("SCREENSHOT: --hand=logs:%s: Einheit fehlt" % kind)
	return ok


## Träger kurz vor dem Händlerstand: abladen, Stämme auf der Waage, Münzen.
static func _carrier(world: GameWorld) -> bool:
	var trader: Vector2 = world.logs.trader_at
	var toward: Vector2 = (-trader).normalized()
	var from: Vector2 = trader + toward * 3.6 + Vector2(-toward.y, toward.x) * 0.8
	world.teleport(from.x, from.y, 0.0)
	world.sync(true)
	var hv: HaulerView = world.logs.haulers
	hv.paused = true
	if not hv.pose_unit("carrier", 0, HaulerView.Phase.UNLOAD, 1.0):
		push_error("SCREENSHOT: --hand=logs:carrier: kein Träger")
		return false
	world.logs.hold_weigh(0.5)
	for k: int in 4:
		hv._spawn_coin(k)
	hv._update_coins(1.0)
	var sg: Vector3 = world.logs.scale_global()
	var cam: Vector3 = world.rig.camera().global_position
	var d: Vector3 = sg + Vector3(0.0, 0.3, 0.0) - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	return true


## Hand-Polter: vor den großen Polter, Blick auf die Stirnseite; `slide`: mitten im Rücken.
static func _hand(world: GameWorld, kind: String) -> bool:
	var pile: Vector2 = Vector2(-18.0, 26.0)
	var from: Vector2 = Vector2(-18.0, 12.0)
	world.teleport(from.x, from.y, 0.0)
	world.sync(true)
	look(world, pile, 0.9)
	if kind == "hand":
		return world.logs.piles.shown_hand() > 0
	return _slide(world, pile)


static func _slide(world: GameWorld, pile: Vector2) -> bool:
	var stump: Vector2 = pile + Vector2(7.0, -9.0)
	var pv: PileView = world.logs.piles
	var tree: ForestCells.TreeInfo = ForestCells.TreeInfo.new()
	tree.wx = stump.x
	tree.wz = stump.y
	var arr: Array[ForestCells.TreeInfo] = [tree]
	pv.note_felled(arr)
	var st: GameState = GameManager.session.state
	var h: DefsProgress.HaulersDef = GameManager.defs.progress.haulers
	st.progress.piles.add_hand_log(
		HandLogs.code(1, false),
		HandLogs.to_cm(pile.x),
		HandLogs.to_cm(pile.y),
		"hand",
		st.sim_tick,
		h
	)
	world.sync(true)
	pv._process(PileView.SLIDE_DELAY_S + PileView.SLIDE_S * 0.5)
	look(world, (pile + stump) * 0.5, 0.6)
	return pv.sliding() > 0


static func look(world: GameWorld, at: Vector2, lift: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var target: Vector3 = world.origin.to_local(at.x, 0.0, at.y)
	target.y = world.renderer.ground_y(target) + lift
	var d: Vector3 = target - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
