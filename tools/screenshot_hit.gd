class_name ScreenshotHit
extends RefCounted
## Screenshot-Zustand „Treffer“ (Änderungslog 2026-11-30, „Treffer-Effekte“), ausgelagert aus
## `tools/screenshot.gd` (Dateigrenze). Argument `--hit=<s>`: einmal auf den nächsten Baum vor
## der Kamera schlagen (mit dem Werkzeug aus `--tool`) und Splitter, Staubflocke und Blitz
## [param t] Sekunden nach dem Treffer anhalten; das Werkzeug steht im Treffmoment.


## Schlägt einmal zu und hält den Effekt an. false bei einem Fehler (Meldung per push_error).
static func setup(world: GameWorld, t: float, tree: ForestCells.TreeInfo) -> bool:
	if tree == null:
		push_error("SCREENSHOT: --hit: kein Baum vor der Kamera")
		return false
	world.step_to(tree, 1.6)
	world.aim_at(tree, 0.85)
	if not world.use_tool():
		push_error("SCREENSHOT: --hit: Schlag ging ins Leere")
		return false
	world.effects.seek_hits(t)
	world.effects.process_mode = Node.PROCESS_MODE_DISABLED
	var style: ToolSwing.Style = world.rig.tool_style()
	var at: float = ToolSwing.duration(style) * ToolSwing.HIT_FRACTIONS.get(style, 0.5)
	if style == ToolSwing.Style.AXE:
		at = ToolSwing.AXE_HIT
	world.rig.seek_tool_swing(at + t)
	return true
