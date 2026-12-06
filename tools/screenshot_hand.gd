class_name ScreenshotHand
extends RefCounted
## Screenshot-Zustände für Handholz und Kollision (M5.7 Holzwirtschaft Teil 2b), ausgelagert aus
## `tools/screenshot.gd` (Dateigrenze). Argument `--hand=<art>[:<zahl>]`:
## - `stump`     den nächsten Baum vor der Kamera fällen, Blick auf Stumpf und Stamm,
## - `carry:<n>`  n Stämme auf der Trage (n > 3 kauft den Tragegurt), Blick leicht nach unten,
## - `cart:<n>`   Handkarren mit n Stämmen (kauft Tragegurt und Handkarren), Blick über die
##   Schulter auf die Karre hinter dem Spieler,
## - `trader`     vor dem Händlerstand, die Waage wiegt gerade (angehalten),
## - `truck:<n>`  eigener Pick-up mit n Stämmen auf der Pritsche, Blick von schräg hinten,
## - `wall:<gebäude>`  vor einem Gebäude der Siedlung (z. B. Admin) zwei Sekunden auf die Wand
##   zu laufen; die Aufnahme zeigt, dass der Spieler davor stehen bleibt.
## - `inside:<gebäude>`, `door:<gebäude>`, `tower:stairs|top`  begehbare Gebäude und Wachturm
##   (Playtest-Runde 2, Paket W, [ScreenshotInterior]).
## - `trade:<art>` Laden, Holzankauf, Tab-Sperre, erschöpftes HUD, Mobiler Stand (M5.10 Teil B3,
##   [ScreenshotTrade]).
## - Gym-Zustände: seit Paket B9 in der Basis, siehe `tools/screenshot_base.gd`.
## - `welt:<art>` Landepad, Welt-Annahme, Rohverkauf, Siedlung als Kulisse (Paket B11,
##   [ScreenshotWelt]).
## - `reset:<art>` Welt-Reset: Angebot, Dialog, Wald danach (Paket B12, [ScreenshotReset]).
## - `pause:<art>` Bier, Zigarette und Flachmann in der Ego-Hand, Nebenwirkungen (M6 Teil 1,
##   [ScreenshotPause]).
## - `werk:<art>`  Werk in der Welt ([ScreenshotWerk]; Argument `--werk=<art>`).
## - `logs:<art>`  Polter und Abholer (M5.10 Teil B5, [ScreenshotLogs]).
## - `bau:<art>`   Bau-Modus: Ghost, Band, Hotbar, Abriss, Werks-Karte, Tutorial (M5.9 Paket UI,
##   [ScreenshotBuild]).
## Interaktion per Blick und Taste (Playtest-Runde 2, Paket A, Teil 3; die Aufnahme prüft den
## Hinweis neben dem Fadenkreuz):
## - `look_tree`       vor dem nächsten Baum, Fadenkreuz auf dem Stamm („Linksklick – Fällen“),
## - `look_log`        einen Baum fällen, 1,6 m vor dem Stamm, Blick darauf („E – Aufheben“),
## - `look_trader:<n>` n Stämme auf der Trage, vor dem Händlerstand („E – Stämme verkaufen“),
## - `handover:<n>`    wie `look_trader`, E gedrückt, Übergabe angehalten mitten im Flug,
## - `look_vehicle:<n>` vor dem eigenen Pick-up („E – Einsteigen“, mit n Stämmen „E – Umladen“).
## Aufnahme und Abgabe ohne Taste sind in Screenshots immer aus ([member GameWorld.auto_logs]).


## Spielstand vor dem Start: Trage, Upgrades, Pritsche.
static func prepare_state(spec: String, st: GameState) -> void:
	var kind: String = spec.get_slice(":", 0)
	var n: int = spec.get_slice(":", 1).to_int() if spec.contains(":") else 0
	var me: PlayerState = st.host()
	# Werks-Zustände der Welt (Säge-Kette, Bau-Modus, Aufgaben) bauen auf offenem Gelände,
	# nicht in den Räumen der Basis.
	if kind in ["anim", "aufgabe", "bau", "info", "logistik", "werk"]:
		GameManager.defs.base.enforce_rooms = false
	match kind:
		"werk":
			pass
		"pause":
			ScreenshotPause.prepare_state(spec.substr(6), st)
		"trade":
			ScreenshotTrade.prepare_state(spec.substr(6), st)
		"welt":
			ScreenshotWelt.prepare_state(spec.substr(5), st)
		"reset":
			ScreenshotReset.prepare_state(spec.substr(6), st)
		"platz":
			ScreenshotPlace.prepare_state(spec.substr(6), st)
		"anim":
			ScreenshotAnim.prepare_state(spec.substr(5), st)
		"logs":
			ScreenshotLogs.prepare_state(spec.substr(5), st)
		"gegenwind":
			ScreenshotGegenwind.prepare_state(spec.substr(10), st)
		"bau":
			ScreenshotBuild.prepare_state(spec.get_slice(":", 1), st)
		"aufgabe":
			ScreenshotTasks.prepare_state(spec.get_slice(":", 1), st)
		"carry", "look_trader", "handover", "look_vehicle":
			if n > 3:
				_own(st, "strap")
			me.logs = _codes(n)
		"cart":
			_own(st, "strap")
			_own(st, "hand_cart")
			me.logs = _codes(n)
		"truck":
			me.truck_logs = _codes(n)


## Händler-Artikel [param id] gehört dem Konzern (Trage-Stufen).
static func _own(st: GameState, id: String) -> void:
	if not st.progress.owned.has(id):
		st.progress.owned.append(id)


static func _codes(n: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for i: int in n:
		out.append(HandLogs.code(i % 3, false))
	return out


## Welt nach dem Laden einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	world.auto_logs = false
	if spec == "":
		return true
	var kind: String = spec.get_slice(":", 0)
	var arg: String = spec.get_slice(":", 1) if spec.contains(":") else ""
	match kind:
		"carry", "cart":
			world.sync(true)
			if kind == "cart" and not world.rig.carry_view.cart_shown():
				push_error("SCREENSHOT: --hand=cart: Karren nicht sichtbar")
				return false
			if kind == "cart":
				# Die Karre hängt hinter dem Spieler: Blick über die Schulter nach hinten unten.
				world.rig.carry_view.snap_behind()
				world.rig.set_look(world.rig.yaw + PI * 0.9, deg_to_rad(-28.0))
			if kind == "carry" and not world.rig.carry_view.carrier_shown():
				push_error("SCREENSHOT: --hand=carry: Trage nicht sichtbar")
				return false
		"stump":
			return _setup_stump(world)
		"trader":
			var t: Vector2 = world.logs.trader_at
			var front: Vector2 = (-t).normalized() if t.length() > 0.1 else Vector2(0.0, 1.0)
			var at: Vector2 = t + front * 4.2 + Vector2(-front.y, front.x) * 1.2
			world.teleport(at.x, at.y, 0.0)
			_look_at(world, t.x, 1.4, t.y)
			world.logs.hold_weigh(0.35)
		"truck":
			return _setup_truck(world)
		"wall":
			return _setup_wall(world, arg)
		"werk":
			return ScreenshotWerk.setup(arg, world)
		"bau":
			return ScreenshotBuild.setup(arg, world)
		"aufgabe":
			return ScreenshotTasks.setup(arg, world)
		"inside", "door", "tower":
			return ScreenshotInterior.setup(kind, arg, world)
		"pause":
			return ScreenshotPause.setup(spec.substr(6), world)
		"trade":
			return ScreenshotTrade.setup(spec.substr(6), world)
		"welt":
			return ScreenshotWelt.setup(spec.substr(5), world)
		"reset":
			return ScreenshotReset.setup(spec.substr(6), world)
		"platz":
			return ScreenshotPlace.setup(spec.substr(6), world)
		"anim":
			return ScreenshotAnim.setup(spec.substr(5), world)
		"logs":
			return ScreenshotLogs.setup(spec.substr(5), world)
		"faellen":
			return ScreenshotFell.setup(arg, world)
		"gegenwind":
			return ScreenshotGegenwind.setup(spec.substr(10), world)
		"look_tree":
			return _setup_look_tree(world)
		"look_log":
			if not _setup_stump(world):
				return false
			return _setup_look_log(world)
		"look_trader", "handover":
			return _setup_look_trader(world, kind == "handover")
		"look_vehicle":
			return _setup_look_vehicle(world, arg.to_int())
		_:
			push_error("SCREENSHOT: unbekanntes --hand=%s" % spec)
			return false
	return true


## Fällt den nächsten Baum vor der Kamera und schaut aus 3,5 m auf Stumpf und Stamm.
static func _setup_stump(world: GameWorld) -> bool:
	var best: ForestCells.TreeInfo = _tree_ahead(world)
	if best == null:
		push_error("SCREENSHOT: --hand=stump: kein Baum vor der Kamera")
		return false
	world.step_to(best, 1.6)
	GameManager.session.defs.felling.hand.enabled = false  # alter Hieb statt Minigame
	for _i: int in 2000:
		world.use_tool()
		if not world.renderer.streamer.is_standing(best):
			break
	world.effects.clear()
	var base: Vector3 = world.renderer.streamer.local_of(best)
	var away: Vector3 = (world.rig.motion.pos - base).normalized()
	var stand: Vector3 = base + away.rotated(Vector3.UP, 0.5) * 3.5
	world.rig.place(Vector3(stand.x, 0.0, stand.z), world.rig.yaw, world.rig.pitch)
	world.aim_at(best, 0.15)
	world.sync(true)
	if world.logs.shown_logs() <= 0:
		push_error("SCREENSHOT: --hand=stump: kein Stamm am Stumpf")
		return false
	return true


static func _setup_truck(world: GameWorld) -> bool:
	var st: GameState = GameManager.session.state
	if not st.fleet_owned.has("pickup"):
		GameManager.submit(GameCommand.debug("give_vehicle", 0.0, "pickup"))
	var pw: PackedFloat64Array = world.player_world()
	var tx: float = pw[0]
	var tz: float = pw[1] - 6.0
	if not GameManager.submit(GameCommand.place("pickup", tx, tz, PI * 0.5)).ok:
		push_error("SCREENSHOT: --hand=truck: Pick-up nicht abstellbar")
		return false
	world.sync(true)
	# Ladefläche liegt hinten (Modell +Z); bei Kurs 90° zeigt das Heck nach +X.
	var bed: Vector2 = Vector2(tx + 1.6, tz)
	world.teleport(bed.x + 4.6, bed.y + 3.4, 0.0)
	_look_at(world, bed.x, 1.2, bed.y)
	var n: Node3D = world.fleet_view.node_of("pickup")
	if n == null or FleetView.bed_logs(n) <= 0:
		push_error("SCREENSHOT: --hand=truck: keine Stämme auf der Pritsche")
		return false
	return true


static func _setup_wall(world: GameWorld, building: String) -> bool:
	# Seit Paket W sind die Gebäude begehbar: Der Spieler läuft neben der Tür auf die Wand zu.
	var b: Array = ScreenshotInterior.building(world, building)
	if b.is_empty():
		push_error("SCREENSHOT: --hand=wall: Gebäude %s fehlt" % building)
		return false
	var m: InteriorLayout.Model = InteriorLayout.shared().model(str(b[1]))
	var at: Vector2 = ScreenshotInterior.at_of(b)
	var yaw: float = ScreenshotInterior.yaw_of(b)
	var side: float = m.door.x + m.door_width * 0.5 + 2.5
	var start: Vector2 = InteriorLayout.to_world(Vector2(side, m.door.z - 4.0), at, yaw)
	var goal: Vector2 = InteriorLayout.to_world(Vector2(side, m.door.z + 3.0), at, yaw)
	world.teleport(start.x, start.y, 0.0)
	ScreenshotInterior.walk_to(world, goal, 150)
	var pw: PackedFloat64Array = world.player_world()
	var lz: float = InteriorLayout.to_model(Vector2(pw[0], pw[1]), at, yaw).y
	print("SCREENSHOT: --hand=wall: %.2f m vor der Wandflucht" % (m.door.z - lz))
	if lz > m.door.z - 0.2:
		push_error("SCREENSHOT: --hand=wall: Spieler steckt im Gebäude %s" % building)
		return false
	# Für das Bild einen Schritt zurück, Blick senkrecht auf die Wand mit der offenen Tür daneben.
	var back: Vector2 = InteriorLayout.to_world(Vector2(side - 1.2, m.door.z - 2.2), at, yaw)
	ScreenshotInterior.walk_to(world, back, 200)
	var d: Vector2 = InteriorLayout.to_world(Vector2(0.0, 1.0), Vector2.ZERO, yaw)
	world.rig.set_look(atan2(-d.x, -d.y) + 0.25, deg_to_rad(2.0))
	return true


## Blick der Kamera auf den Weltpunkt (x, y über Grund, z).
static func _look_at(world: GameWorld, wx: float, lift: float, wz: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var target: Vector3 = world.origin.to_local(wx, 0.0, wz)
	target.y = world.renderer.ground_y(target) + lift
	var d: Vector3 = target - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Vor dem nächsten Baum vor der Kamera, Fadenkreuz auf dem Stamm.
static func _setup_look_tree(world: GameWorld) -> bool:
	var best: ForestCells.TreeInfo = _tree_ahead(world)
	if best == null:
		push_error("SCREENSHOT: --hand=look_tree: kein Baum vor der Kamera")
		return false
	world.step_to(best, 1.9)
	world.aim_at(best, 1.3)
	return _expect(world, Interaction.Action.FELL, "look_tree")


## Nach `stump`: 1,6 m vor den Stamm treten und ihn anschauen.
static func _setup_look_log(world: GameWorld) -> bool:
	var st: GameState = GameManager.session.state
	var pw: PackedFloat64Array = world.player_world()
	var near: int = LogCommands.nearest_pile(st.progress.piles, Vector2(pw[0], pw[1]), 8.0)
	var at: Vector2 = LogCommands.pile_pos(st.progress.piles, near)
	if not at.is_finite():
		push_error("SCREENSHOT: --hand=look_log: kein Polter")
		return false
	var away: Vector2 = (Vector2(pw[0], pw[1]) - at).normalized()
	var stand: Vector2 = at + away * 1.6
	world.teleport(stand.x, stand.y, world.rig.yaw)
	var c: Vector3 = world.interact.log_point(at)
	var d: Vector3 = c - world.rig.camera().global_position
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	world.sync(true)
	return _expect(world, Interaction.Action.PICKUP, "look_log")


## Vor dem Händlerstand (3 m, leicht seitlich), Blick auf die Waage; [param sell] = E drücken
## und die Übergabe mitten im Flug anhalten.
static func _setup_look_trader(world: GameWorld, sell: bool) -> bool:
	var t: Vector2 = world.logs.trader_at
	var front: Vector2 = (-t).normalized() if t.length() > 0.1 else Vector2(0.0, 1.0)
	var at: Vector2 = t + front * 3.2 + Vector2(-front.y, front.x) * 0.9
	world.teleport(at.x, at.y, 0.0)
	world.sync(true)
	_look_at(world, t.x, 0.9, t.y)
	if not _expect(world, Interaction.Action.INTAKE_HAND_IN, "look_trader"):
		return false
	if not sell:
		return true
	if not world.interact.press():
		push_error("SCREENSHOT: --hand=handover: E verkauft nicht")
		return false
	var ho: SaleHandoverView = world.interact.handover
	if ho.plan == null:
		push_error("SCREENSHOT: --hand=handover: keine Übergabe")
		return false
	# Einen Schritt zurück, damit die ganze Kette im Bild ist, dann anhalten: der erste Stamm fast
	# auf der Waage, der letzte gerade von der Trage.
	var back: Vector2 = t + front * 4.4 + Vector2(-front.y, front.x) * 1.4
	world.teleport(back.x, back.y, 0.0)
	_look_at(world, t.x, 1.1, t.y)
	ho.freeze_at(ho.plan.depart_at(2) + SaleHandover.FLIGHT_S * 0.15)
	if ho.flying_count() < 1:
		push_error("SCREENSHOT: --hand=handover: kein Stamm im Flug")
		return false
	return true


## Eigener Pick-up knapp 4 m vor dem Spieler (quer), Blick auf die Pritsche.
static func _setup_look_vehicle(world: GameWorld, n: int) -> bool:
	var st: GameState = GameManager.session.state
	if not st.fleet_owned.has("pickup"):
		GameManager.submit(GameCommand.debug("give_vehicle", 0.0, "pickup"))
	var pw: PackedFloat64Array = world.player_world()
	var tx: float = pw[0] - 1.8
	var tz: float = pw[1] - 3.4
	if not GameManager.submit(GameCommand.place("pickup", tx, tz, PI * 0.5)).ok:
		push_error("SCREENSHOT: --hand=look_vehicle: Pick-up nicht abstellbar")
		return false
	world.sync(true)
	_look_at(world, tx + 1.2, 0.9, tz)
	var want: Interaction.Action = (
		Interaction.Action.LOAD_TRUCK if n > 0 else Interaction.Action.BOARD
	)
	return _expect(world, want, "look_vehicle")


## Nächster Baum vor der Kamera (mehr als 3 m entfernt) oder null.
static func _tree_ahead(world: GameWorld) -> ForestCells.TreeInfo:
	var eye: Vector3 = world.rig.camera().global_position
	var best: ForestCells.TreeInfo = null
	var best_d: float = INF
	for t: ForestCells.TreeInfo in world.renderer.streamer.standing_near(eye, 30.0, 300):
		var d: Vector3 = world.renderer.streamer.local_of(t) - eye
		var flat: float = Vector2(d.x, d.z).length()
		if (
			flat > 3.0
			and flat < best_d
			and Vector3(d.x, 0.0, d.z).normalized().dot(world.rig.forward()) > 0.8
		):
			best_d = flat
			best = t
	if best == null:
		best = nearest_tree_any_side(world)
	return best


## Fallback, wenn kein Baum im Blickfeld steht: nächster stehender Baum ringsum (3–40 m), die
## Kamera schaut dorthin. null nur, wenn im Umkreis gar keiner steht.
static func nearest_tree_any_side(world: GameWorld) -> ForestCells.TreeInfo:
	var eye: Vector3 = world.rig.camera().global_position
	for t: ForestCells.TreeInfo in world.renderer.streamer.standing_near(eye, 40.0, 300):
		var d: Vector3 = world.renderer.streamer.local_of(t) - eye
		if Vector2(d.x, d.z).length() > 3.0:
			world.aim_at(t, 1.5)
			return t
	return null


## Prüft den Hinweis neben dem Fadenkreuz (Aktion [param want]).
static func _expect(world: GameWorld, want: Interaction.Action, what: String) -> bool:
	world.interact.probe()
	var got: Interaction.Prompt = world.interact.prompt
	print("SCREENSHOT: --hand=%s: Hinweis %s" % [what, Interaction.Action.keys()[got.action]])
	if got.action != want:
		push_error(
			(
				"SCREENSHOT: --hand=%s: Hinweis %s statt %s"
				% [what, Interaction.Action.keys()[got.action], Interaction.Action.keys()[want]]
			)
		)
		return false
	return true
