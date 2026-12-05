class_name ScreenshotGym
extends RefCounted
## Screenshot-Zustände der Betriebssport-Halle (M5.10 Teil B4), gereicht über `--hand=gym:<art>`
## an [ScreenshotHand]:
## - `outside`        Halle von der Straße, Blick auf Front und Tür,
## - `door`          4,5 m vor der offenen Tür, Blick hinein,
## - `inside`         von der hinteren Ecke durch die Halle zur Tür (Hallen-Übersicht),
## - `cutaway`        Schnitt-Ansicht von oben (Front und Dach aus), alle sechs Geräte,
## - `use:<gerät>`    Training am Gerät (`bench`, `dumbbells`, `treadmill`, `pullup`,
##                    `punching_bag`, `chop_stump`): Kamera `camera_use`, Figur bei der Übung,
##                    Minigame mitten im Spiel, Runden-Anzeige und XP-Leisten im HUD,
## - `play:<gerät>`   dasselbe mit Treffern, Serie und Treffer-Zahlen (Minigame mitten im Spiel),
## - `result:<gerät>` Ende der Runde: Karte „Leistungsbeurteilung“ mit Stempel und XP,
## - `pass`           vor dem Gerät ohne Gym-Abo (Hinweis „Abo erforderlich“).

## Pose-Zeit der Figur (s seit Übungsbeginn).
const SHOW_ELAPSED: float = 41.0

## Winkel der Kreis-Bewegung beim Vorspielen (Kreisen).
static var _angle: float = 0.0


## Spielstand vor dem Start: Gym-Abo (außer bei `pass`) und etwas XP, damit die Leisten gefüllt
## sind.
static func prepare_state(arg: String, st: GameState) -> void:
	var me: PlayerState = st.host()
	if arg != "pass" and not st.progress.owned.has("gym_pass"):
		st.progress.owned.append("gym_pass")
	me.xp = PackedFloat64Array([460.0, 180.0, 240.0])
	st.capital = maxf(st.capital, 50.0)


static func setup(arg: String, world: GameWorld) -> bool:
	world.auto_logs = false
	var kind: String = arg.get_slice(":", 0)
	var what: String = arg.get_slice(":", 1) if arg.contains(":") else ""
	var b: Array = ScreenshotInterior.building(world, "Gym")
	if b.is_empty() or world.fleet_view.settlement.gym == null:
		push_error("SCREENSHOT: --hand=gym: Halle fehlt")
		return false
	world.sync(true)
	match kind:
		"outside":
			return _outside(world, b)
		"door":
			return _door(world, b)
		"inside":
			return _inside(world, b)
		"cutaway":
			return _cutaway(world, b)
		"use", "play", "result":
			return _use(world, what, kind)
		"pass":
			return _pass(world)
	push_error("SCREENSHOT: unbekanntes --hand=gym:%s" % arg)
	return false


## Welt-Ort (x, z) in Hallen-Koordinaten (Halle an der Lage [param b]).
static func _world(b: Array, local: Vector2) -> Vector2:
	return InteriorLayout.to_world(local, ScreenshotInterior.at_of(b), ScreenshotInterior.yaw_of(b))


static func _outside(world: GameWorld, b: Array) -> bool:
	# 15 m vor der Tür (Hallen-Süd = −z), etwas seitlich, Blick auf die Tür.
	var door: Vector2 = Vector2(3.5, -3.94)
	var from: Vector2 = _world(b, door + Vector2(-5.0, -15.0))
	var look: Vector2 = _world(b, Vector2(1.0, -4.0))
	world.teleport(from.x, from.y, 0.0)
	_aim(world, look, base(b) + 1.6)
	return true


static func _door(world: GameWorld, b: Array) -> bool:
	var from: Vector2 = _world(b, Vector2(3.5, -3.94 - 4.5))
	var look: Vector2 = _world(b, Vector2(3.5, 0.0))
	world.teleport(from.x, from.y, 0.0)
	_aim(world, look, base(b) + 1.4)
	return true


## Hinten links in der Halle: Weg über die Tür und an der Ostseite entlang (frei von Geräten).
static func _inside(world: GameWorld, b: Array) -> bool:
	var start: Vector2 = _world(b, Vector2(3.5, -4.6))
	world.teleport(start.x, start.y, 0.0)
	for local: Vector2 in [Vector2(3.5, -2.8), Vector2(3.0, 2.6), Vector2(-4.0, 2.6)]:
		if not ScreenshotInterior.walk_to(world, _world(b, local), 600):
			push_error("SCREENSHOT: --hand=gym:inside: Wegpunkt %s nicht erreicht" % local)
			return false
	_aim(world, _world(b, Vector2(2.5, -1.8)), base(b) + 1.2)
	return true


static func _cutaway(world: GameWorld, b: Array) -> bool:
	var h: GymHall = world.fleet_view.settlement.gym
	h.set_cutaway(true)
	var from: Vector2 = _world(b, Vector2(0.0, -9.0))
	world.rig.set_flying(true)
	world.teleport(from.x, from.y, 0.0)
	world.rig.set_height(base(b) + 11.0)
	var look: Vector2 = _world(b, Vector2(0.0, 0.0))
	_aim(world, look, base(b) + 0.5)
	return true


static func base(b: Array) -> float:
	return ScreenshotInterior.base_of(b)


## Spieler am Gerät [param id]: Training beginnen; die Kamera des Geräts übernimmt.
static func _use(world: GameWorld, id: String, kind: String = "use") -> bool:
	var h: GymHall = world.fleet_view.settlement.gym
	var g: DefsProgress.GymDef = GameManager.session.defs.progress.gym_device(id)
	if g == null:
		push_error("SCREENSHOT: --hand=gym:use: unbekanntes Gerät %s" % id)
		return false
	var pose: Dictionary = h.use_pose(g.model.get_file().get_basename())
	var stand: Vector3 = pose["stand"]
	world.teleport(world.origin.world_x(stand), world.origin.world_z(stand), 0.0)
	world.sync(true)
	if not world.gym.start(id):
		push_error("SCREENSHOT: --hand=gym:use: Training an %s nicht möglich" % id)
		return false
	world.gym.elapsed = SHOW_ELAPSED
	_drive(world.gym, kind)
	print("SCREENSHOT: --hand=gym:use:%s Kamera %s" % [id, world.gym.camera().global_position])
	return true


static func _pass(world: GameWorld) -> bool:
	var h: GymHall = world.fleet_view.settlement.gym
	var pose: Dictionary = h.use_pose("gym_bench_press")
	var stand: Vector3 = pose["stand"]
	# 2,2 m vor der Hantelbank (Fußende), Blick auf die Bank.
	var dev: Vector3 = pose["device"]
	var from: Vector3 = stand + dev * 2.4
	world.teleport(world.origin.world_x(from), world.origin.world_z(from), 0.0)
	world.sync(true)
	pose = h.use_pose("gym_bench_press")
	var spot: Vector3 = pose["spot"]
	var d: Vector3 = spot - world.rig.camera().global_position
	world.rig.set_look(atan2(-d.x, -d.z), deg_to_rad(-24.0))
	return true


static func _aim(world: GameWorld, target: Vector2, y: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, y, target.y)
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Spielt die Runde bis zum gewünschten Bild: `use` kurz nach dem Start, `play` mit einigen
## Treffern, `result` bis zum Stempel. Danach steht die Runde still (Screenshot).
static func _drive(gc: GymControl, kind: String) -> void:
	gc.step(GymControl.READY_S + 0.01)
	var view: GymGameView = gc.view()
	view.hold_pops = true
	var hits: int = 2 if kind == "use" else 6
	if kind == "result":
		hits = 99
	if not (gc.game is GymTimingGame or gc.game is GymTargetsGame):
		_drive_new(gc, kind, hits)
		view.keep_last_pops(2 if kind != "result" else 0)
		gc.paused = true
		return
	for _i: int in 6000:
		if gc.phase != GymControl.PHASE_PLAY:
			break
		var made: int = gc.game.grades.size()
		if made >= hits and kind != "result":
			break
		if gc.game is GymTimingGame:
			var tg: GymTimingGame = gc.game as GymTimingGame
			tg.pos = tg.zone_center + (tg.zone_half * 0.9 if made % 3 == 2 else 0.0)
			if kind == "result" and made % 5 == 4:
				tg.pos = clampf(tg.zone_center + 0.4, 0.0, 1.0)
			gc.click_at(Vector2.ZERO)
			gc.step(0.25)
		elif gc.game is GymTargetsGame:
			var gt: GymTargetsGame = gc.game as GymTargetsGame
			for m: GymTargetsGame.Marker in gt.alive.duplicate():
				if made < hits - 2 or kind == "result":
					gc.click_at(m.pos)
			if kind == "result" and made % 7 == 6:
				gc.click_at(Vector2(0.95, 0.9))
			gc.step(0.04)
			if kind != "result" and gt.alive.size() >= 2 and gt.grades.size() >= hits - 2:
				break
	if kind == "result":
		gc.phase_t = 1.6
	elif gc.game is GymTimingGame:
		var tm: GymTimingGame = gc.game as GymTimingGame
		tm.pos = clampf(tm.zone_center - 0.25, 0.02, 0.98)
		tm.dir = 1.0
	view.keep_last_pops(2 if kind != "result" else 0)
	gc.paused = true


## Rhythmus, Halten, Kombos, Kreisen: spielt bis [param hits] Versuche gewertet sind (`result`: bis
## zum Ende, mit einigen Patzern) und zeigt dann ein Bild mitten im Spiel bzw. den Stempel.
static func _drive_new(gc: GymControl, kind: String, hits: int) -> void:
	var g: GymGame = gc.game
	var sloppy: bool = kind == "result"
	var made: int = 0
	for i: int in 6000:
		if gc.phase != GymControl.PHASE_PLAY:
			break
		made = g.grades.size()
		if made >= hits and not sloppy:
			break
		match g.kind():
			GymGameDef.GAME_RHYTHM:
				_step_rhythm(gc, g as GymRhythmGame, sloppy and i % 5 == 4)
			GymGameDef.GAME_HOLD:
				_step_hold(gc, g as GymHoldGame, sloppy and (i % 120) >= 80)
			GymGameDef.GAME_COMBO:
				_step_combo(gc, g as GymComboGame, sloppy and i % 4 == 3)
			GymGameDef.GAME_CIRCLE:
				_step_circle(gc, sloppy and (i % 75) >= 50, i)
	if sloppy:
		gc.phase_t = 1.6
		return
	# Bild mitten im Spiel: Rhythmus mit Schritten im Anflug, Kombo mit halb gedrückter Folge.
	if g is GymRhythmGame:
		gc.step(0.25)
	elif g is GymComboGame:
		var cg: GymComboGame = g as GymComboGame
		for k: int in cg.seq.slice(0, 2):
			gc.key_dir(k)


static func _step_rhythm(gc: GymControl, g: GymRhythmGame, wrong: bool) -> void:
	if g.first >= g.notes.size():
		gc.step(0.1)
		return
	var n: GymRhythmGame.Note = g.notes[g.first]
	gc.step(maxf(n.t - g.elapsed, 0.001))
	gc.key_dir(1 - n.dir if wrong else n.dir)


static func _step_hold(gc: GymControl, g: GymHoldGame, drift: bool) -> void:
	gc.hold(true)
	gc.pointer_at(Vector2(-g.wobble(g.elapsed + 0.05) * (0.1 if drift else 0.9), 0.0))
	gc.step(0.05)


static func _step_combo(gc: GymControl, g: GymComboGame, wrong: bool) -> void:
	gc.step(0.3)
	if gc.phase != GymControl.PHASE_PLAY:
		return
	if wrong:
		gc.key_dir((g.seq[0] + 1) % GymGame.DIR_COUNT)
	for k: int in g.seq.duplicate():
		gc.key_dir(k)


static func _step_circle(gc: GymControl, wobbly: bool, i: int) -> void:
	var rev: float = 1.3 + (0.9 * sin(float(i) * 0.3) if wobbly else 0.0)
	_angle = 0.0 if i == 0 else _angle + TAU * rev * 0.02
	gc.pointer_at(Vector2(cos(_angle), sin(_angle)) * 0.75)
	gc.step(0.02)
