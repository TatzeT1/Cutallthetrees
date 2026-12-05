class_name ScreenshotLogs
extends RefCounted
## Screenshot-Zustände für Polter, Abholer, Stumpf-Verrottung und Pflanzen (M5.10 Teil B5),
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
## - `rot`         Front mit Stümpfen in allen Stufen (frisch, morsch, zerfällt; hinten weg),
## - `bare`        Kahlfläche hinter der Front: Stümpfe weg, Boden ohne Nachwuchs,
## - `plant:<min>` Plantage mit Bäumen im Alter <min> Minuten (4, 12, 20),
## - `plant_far`   Plantage (20 min) aus 300 m,
## - `plant_hand` Hand-Pflanzung: Schaufel und Setzlingstopf in der Hand, frische Setzlinge vor dir,
## - `staff:<art>` Gärtner (`gardener`), Raupen-Kolonne (`crawler`), Erntetrupp (`harvest`).

## Rückstand (Stämme) und angeheuerte Abholer für die Bilder.
const BACKLOG: float = 420.0
const FRONT_FELLED: float = 6.0e5
## Band (m) je Verrottungsstufe in der Front-Aufnahme.
const BAND_M: float = 22.0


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
		"plant_hand":
			var me: PlayerState = st.host()
			if not st.progress.owned.has("shovel"):
				st.progress.owned.append("shovel")
			me.inv["sapling"] = 30
		"staff":
			st.progress.plantation.staff = {"gardener": 8, "crawler": 3, "harvest": 3}


## Hand-Polter nahe beim Händler: einer mit 22 Stämmen, einer mit 9, einer mit Plantagenholz.
static func _hand_piles(st: GameState) -> void:
	var piles: LogPiles = st.progress.piles
	var h: DefsProgress.HaulersDef = GameManager.defs.progress.haulers
	var spots: Array[Array] = [
		[-18.0, 26.0, 22, "hand"], [-30.0, 44.0, 9, "hand"], [-8.0, 52.0, 14, "plantation"]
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
		"rot", "bare":
			return _rot(world, kind)
		"plant_hand":
			return _plant_hand(world)
		"staff":
			return _staff(world, arg.get_slice(":", 1))
		"plant", "plant_far", "plant_max":
			return _plant(
				world, kind, arg.get_slice(":", 1).to_float() if arg.contains(":") else 20.0
			)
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


## Front-Zeitleiste für die Stufen frisch/morsch/zerfällt: der Rodungsradius wuchs in den letzten
## 16 Minuten gleichmäßig um 4 Bänder je 4 min. `rot` steht an der Front und
## schaut nach innen (frisch vorn, dahinter morsch, zerfällt, weg); `bare` steht weit innen.
static func _rot(world: GameWorld, kind: String) -> bool:
	var st: GameState = GameManager.session.state
	var pattern: ClearingPattern = world.renderer.pattern
	var start: float = world.renderer.start_trees()
	var c_now: float = world.renderer.conc.world_felled(st.felled)
	var theta: float = pattern.spoke_angles[1] + 0.3
	var dir: Vector2 = Vector2(cos(theta), sin(theta))
	# Rang-Unterschied je Band (BAND_M Meter) an der Stelle der Front in dieser Richtung.
	var front: Vector2 = _rank_point(pattern, dir, c_now + start)
	var band_c: float = maxf(pattern.rank(front) - pattern.rank(front - dir * BAND_M), 50.0)
	st.sim_tick = maxi(st.sim_tick, 20000)
	var buf: Array = []
	for i: int in FrontLog.MAX_ENTRIES:
		var back: int = FrontLog.MAX_ENTRIES - 1 - i
		buf.append(
			[st.sim_tick - back * FrontLog.INTERVAL_TICKS, c_now - float(back) * band_c / 16.0]
		)
	st.progress.front_log = buf
	var depth: float = 0.2 if kind == "rot" else 5.5
	var at: Vector2 = front - dir * (depth * BAND_M)
	world.teleport(at.x, at.y, 0.0)
	world.sync(true)
	world.rig.set_look(atan2(dir.x, dir.y), deg_to_rad(-4.0))
	return true


## Punkt auf dem Strahl [param dir] vom Ursprung, der beim absoluten Rang [param rank] fällt.
static func _rank_point(pattern: ClearingPattern, dir: Vector2, rank: float) -> Vector2:
	var lo: float = 1.0
	var hi: float = 6000.0
	for _i: int in 40:
		var mid: float = (lo + hi) * 0.5
		if pattern.rank(dir * mid) < rank:
			lo = mid
		else:
			hi = mid
	return dir * lo


## Plantage: Kahlflächen-Chunks nahe dem Betriebsgelände bepflanzen (Alter [param minutes]).
static func _plant(world: GameWorld, kind: String, minutes: float) -> bool:
	var st: GameState = GameManager.session.state
	var pattern: ClearingPattern = world.renderer.pattern
	var start: float = world.renderer.start_trees()
	var c_now: float = world.renderer.conc.world_felled(st.felled)
	var ring: Array[Vector2i] = PlantLayout.ring_chunks(
		pattern.clear_radius(world.renderer.conc.keep + start), pattern.clear_radius(c_now + start)
	)
	if ring.size() < 8:
		push_error("SCREENSHOT: --hand=logs:%s: zu wenig Kahlflächen (%d)" % [kind, ring.size()])
		return false
	st.sim_tick = maxi(st.sim_tick, 40000)
	var born: int = st.sim_tick - roundi(minutes * 600.0)
	var count: int = 6 if kind == "plant" else (40 if kind == "plant_far" else 4096)
	count = mini(count, ring.size())
	var plant: Plantation = st.progress.plantation
	plant.lots.clear()
	var full: String = Plantation.bits_empty()
	for slot: int in Plantation.SLOTS:
		full = Plantation.bits_set(full, slot, true)
	for k: int in count:
		plant.lots.append([ring[k].x, ring[k].y, born, "hand", full])
	var size: float = ForestCells.CHUNK_SIZE
	var c0: Vector2 = Vector2((ring[0].x + 0.5) * size, (ring[0].y + 0.5) * size)
	var out: Vector2 = c0.normalized()
	var cam: Vector2 = c0 + out * (size * 0.9)
	var focus: Vector2 = c0 - out * 20.0
	if kind == "plant_far":
		cam = c0 - out * 300.0
		focus = c0
	elif kind == "plant_max":
		cam = c0 + out * 40.0
		focus = c0 - out * 120.0
	world.teleport(cam.x, cam.y, 0.0)
	world.logs.force_plantation = true
	world.sync(true)
	look(world, focus, 2.0)
	return world.logs.plantation.shown() > 0


## Hand-Pflanzung: auf Kahlfläche stehen, Schaufel und Topf in den Händen, vier Setzlinge
## gepflanzt (über den echten Befehl `plant`), Blick auf die Reihe.
static func _plant_hand(world: GameWorld) -> bool:
	var st: GameState = GameManager.session.state
	var pattern: ClearingPattern = world.renderer.pattern
	var start: float = world.renderer.start_trees()
	var c_now: float = world.renderer.conc.world_felled(st.felled)
	var ring: Array[Vector2i] = PlantLayout.ring_chunks(
		pattern.clear_radius(world.renderer.conc.keep + start), pattern.clear_radius(c_now + start)
	)
	if ring.is_empty():
		return false
	st.sim_tick = maxi(st.sim_tick, 40000)
	# Alle Stümpfe sind älter als die Zeitleiste (weg): die Kahlfläche ist bepflanzbar.
	st.progress.front_log = [[st.sim_tick - 150, c_now], [st.sim_tick, c_now]]
	var f: DefsProgress.ForestryDef = GameManager.defs.progress.forestry
	var c: Vector2i = ring[0]
	var pc: PlantControl = world.plant
	var first: Vector2 = LogCommands.slot_pos(f, c.x, c.y, 7 + 15 * 7)
	world.teleport(first.x, first.y - 2.4, 0.0)
	world.sync(true)
	var planted: int = 0
	for k: int in 4:
		var spot: Vector2 = LogCommands.slot_pos(f, c.x, c.y, 7 + 15 * 7 + k)
		GameManager.session.state.host().x = spot.x
		GameManager.session.state.host().z = spot.y - 1.2
		var slot: Vector3i = LogCommands.slot_at(f, spot.x, spot.y)
		var r: CommandResult = GameManager.submit(GameCommand.plant(slot.x, slot.y, slot.z))
		if r.ok:
			planted += 1
		else:
			push_warning("SCREENSHOT: plant: %s" % r.reason)
		st.sim_tick += 40
	world.logs.force_plantation = true
	world.sync(true)
	pc.held = true
	pc._set_active(true)
	pc.freeze(0.35)
	look(world, first + Vector2(1.5, 0.5), 0.2)
	return planted > 0


## Personal auf einer jungen Plantage: Gärtner, Raupen, Trupps arbeiten im Chunk nahe der Kamera.
static func _staff(world: GameWorld, what: String) -> bool:
	var st: GameState = GameManager.session.state
	st.progress.plantation.staff = {"gardener": 8, "crawler": 4, "harvest": 3}
	if not _plant(world, "plant", 14.0):
		return false
	var sv: PlantStaffView = world.logs.staff
	sv.paused = true
	var size: float = ForestCells.CHUNK_SIZE
	var chunks: Array[Vector2i] = world.logs.plantation.lot_chunks(st.progress.plantation)
	var c: Vector2i = chunks[chunks.size() - 1] if what != "harvest" else chunks[0]
	var centre: Vector2 = Vector2((c.x + 0.5) * size, (c.y + 0.5) * size)
	var out: Vector2 = centre.normalized()
	var cam: Vector2 = centre + out * 24.0
	world.teleport(cam.x, cam.y, 0.0)
	world.sync(true)
	for u: PlantStaffView.Unit in sv.units:
		u.placed = true
		u.chunk = c
		u.goal = centre
		u.pos = (
			centre
			+ Vector2(float(u.index % 4) * 4.0 - 6.0, float(floori(u.index / 4.0)) * 4.0 - 4.0)
		)
		u.pause = 5.0
		u.yaw = 0.4
		sv._show(u, "walk" if u.index % 2 == 0 else "idle")
	look(world, centre, 1.5)
	if what == "crawler":
		for u3: PlantStaffView.Unit in sv.units:
			if u3.kind == "crawler":
				var cam2: Vector2 = u3.pos + Vector2(0.0, 11.0).rotated(0.5)
				world.teleport(cam2.x, cam2.y, 0.0)
				world.sync(true)
				sv._show(u3, "walk")
				look(world, u3.pos, 1.6)
				break
	return sv.visible_count() > 0


static func look(world: GameWorld, at: Vector2, lift: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var target: Vector3 = world.origin.to_local(at.x, 0.0, at.y)
	target.y = world.renderer.ground_y(target) + lift
	var d: Vector3 = target - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
