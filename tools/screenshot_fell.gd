class_name ScreenshotFell
extends RefCounted
## Screenshot-Zustände des Hand-Fäll-Minigames (Entscheidung 2026-12-06), gereicht über
## `--hand=faellen:<phase>` an [ScreenshotHand]: `richtung` (Pfeil in der Draufsicht), `kerb`
## (Kerbe halb fertig, Markierung im Fenster), `schnitt` (Sägeblatt kurz vor der grünen Zone),
## `fall` (der Baum kippt in die gewählte Richtung). Das Spiel wird für das Bild angehalten.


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
