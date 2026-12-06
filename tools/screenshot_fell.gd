class_name ScreenshotFell
extends RefCounted
## Screenshot-Zustände des Hand-Fäll-Minigames (Entscheidung 2026-12-06), gereicht über
## `--hand=faellen:<phase>` an [ScreenshotHand]: `richtung` (Pfeil in der Draufsicht), `kerb`
## (Kerbe halb fertig, Markierung im Fenster), `schnitt` (Sägeblatt kurz vor der grünen Zone),
## `fall` (der Baum kippt in die gewählte Richtung), `domino` (Domino-Fällen: Kette fällt mit,
## Chance für das Bild auf 100 %). Das Spiel wird für das Bild angehalten.


## Startet das Minigame am nächsten Baum vor der Kamera und stellt die Phase [param phase] ein.
static func setup(phase: String, world: GameWorld) -> bool:
	var tree: ForestCells.TreeInfo = ScreenshotHand.nearest_tree_any_side(world)
	if tree == null:
		push_error("SCREENSHOT: --hand=faellen: kein Baum in der Nähe")
		return false
	world.step_to(tree, 1.6)
	world.aim_at(tree, 1.4)
	world.sync(true)
	GameManager.session.defs.felling.hand.enabled = true  # alte Zustände schalten es ab
	if phase == "domino":
		return _domino(tree, world)
	if not world.fell.use(tree):
		push_error("SCREENSHOT: --hand=faellen: Minigame startet nicht")
		return false
	var fc: HandFellControl = world.fell
	var g: HandFellGame = fc.game
	var td: DefsHandFell.ToolDef = g.tool
	g.set_dir(g.dir + deg_to_rad(35.0))
	match phase:
		"richtung":
			pass
		"kerb":
			g.confirm()
			g.depth = g.def.notch_depth * 0.55
			g.marker = g.target_c
		"schnitt", "fall":
			g.confirm()
			g.depth = g.def.notch_depth
			g.phase = HandFellGame.Phase.CUT
			var travel: float = 1.0 - g.def.notch_depth - g.def.hinge_center
			g.cut = travel * 0.78
			g.sawing = true
			if phase == "fall":
				g.cut = travel
				g.sawing = true
				g.saw(false)
		_:
			push_error("SCREENSHOT: --hand=faellen:%s unbekannt" % phase)
			return false
	if td == null:
		return false
	if phase != "fall":
		# Anzeige und Baum einmal nachführen, dann das Spiel anhalten.
		fc._orbit()
		fc._pose_tree()
		fc._refresh_view(true)
		fc.view.hold_flash = true
		fc.set_process(false)
		return true
	fc.view.hold_flash = true
	fc._process(0.0)
	world.effects.seek(0.5)
	world.effects.process_mode = Node.PROCESS_MODE_DISABLED
	fc.set_process(false)
	return true


## Domino-Fällen: Lizenz Stufe 3 mit Chance 100 %, der Baum fällt von der Kamera weg, die
## Mitgefallenen kippen mit kleinem Versatz hinterher; angehalten mitten im Fall.
static func _domino(tree: ForestCells.TreeInfo, world: GameWorld) -> bool:
	var s: GameSession = GameManager.session
	var p: PlayerState = s.state.host()
	for id: String in ["domino_1", "domino_2", "domino_3"]:
		p.gear.append(id)
	s.defs.progress.shop_item("domino_1").effects[0].value = 1.0
	# Richtung mit den meisten Nachbarn im Kegel, nicht auf die Kamera zu; quer zum Blick bevorzugt.
	var fw: Vector3 = world.rig.forward()
	var fs: ForestState = s.forest()
	var g: DefsDomino.DominoDef = s.defs.felling.domino
	var near: Array[ForestCells.TreeInfo] = fs.cells().trees_in_radius(
		tree.wx, tree.wz, g.reach_m, fs.standing_check(s.state)
	)
	var dir: float = atan2(fw.z, fw.x)
	var best: float = -1.0
	for k: int in 24:
		var a: float = TAU * float(k) / 24.0
		var heading: Vector2 = Vector2.from_angle(a)
		var along: float = heading.dot(Vector2(fw.x, fw.z))
		if along < -0.2:
			continue
		var n: int = 0
		for t: ForestCells.TreeInfo in near:
			var v: Vector2 = Vector2(t.wx - tree.wx, t.wz - tree.wz)
			if v.length() > 0.01 and absf(v.angle_to(heading)) <= deg_to_rad(g.cone_deg) * 0.5:
				n += 1
		var score: float = float(n) - 0.1 * absf(along)
		if score > best:
			best = score
			dir = a
	var res: CommandResult = (
		GameManager
		. submit(
			(
				GameCommand
				. fell(
					{
						"gx": tree.gx,
						"gz": tree.gz,
						"dir": rad_to_deg(dir),
						"outcome": HandFellRules.OUT_CLEAN,
						"quality": 1.0,
						"secs": 999.0,
						"px": p.x,
						"pz": p.z,
					}
				)
			)
		)
	)
	if not res.ok:
		push_error("SCREENSHOT: --hand=faellen:domino: Befehl abgelehnt (%s)" % res.reason)
		return false
	world.fell._present(res, tree, dir)
	# Für das Bild zurücktreten, damit Ziel und Kette ins Bild passen.
	world.step_to(tree, 15.0)
	world.aim_at(tree, 5.0)
	world.sync(true)
	world.effects.seek(0.75)
	world.effects.process_mode = Node.PROCESS_MODE_DISABLED
	world.fell.set_process(false)
	print("SCREENSHOT: domino mitgefallen=", int(res.number("domino")))
	return true
