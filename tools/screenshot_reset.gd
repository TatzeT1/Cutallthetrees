class_name ScreenshotReset
extends RefCounted
## Screenshot-Zustände des Welt-Resets (Paket B12), gereicht über `--hand=reset:<art>` an
## [ScreenshotHand]:
## - `angebot` Dialog „Konzession erneuern“ vor dem Reset (Schwelle erreicht, Annahmen stehen),
## - `dialog`  Dialog „Neue Konzession“ nach dem Reset mit „Besetzung wie letzte Konzession“,
## - `wald`    nach dem Reset: der Wald steht wieder, Blick vom Startplatz hinein.

const WORLD: String = "amazon"


## Spielstand vor dem Start: weit gerodet, Crews, Annahmen, Geld.
static func prepare_state(_arg: String, st: GameState) -> void:
	var d: Defs = GameManager.defs
	st.bought = {"p1": 40, "p2": 20, "p3": 6}
	st.progress.piles.crews = {"carrier": 12}
	st.capital = 4.0e6
	st.run().intakes = [
		{"id": 1, "x": 20.0, "z": -14.0, "level": 0}, {"id": 2, "x": -22.0, "z": 12.0, "level": 0}
	]
	var c: Concession = WorldReset.conc_of(d, st, WORLD)
	st.felled = c.stat_felled(c.total_world() * 0.62)
	st.play_time_s = 5400.0


static func setup(arg: String, world: GameWorld) -> bool:
	var dialog: ConcessionDialog = (
		world.get_tree().root.find_child("ConcessionDialog", true, false) as ConcessionDialog
	)
	if dialog == null:
		push_error("SCREENSHOT: --hand=reset: ConcessionDialog fehlt")
		return false
	world.sync(true)
	match arg:
		"angebot":
			dialog.show_offer(WORLD)
			return true
		"dialog":
			return _reset(dialog)
		"wald":
			if not _reset(dialog):
				return false
			dialog.close()
			world.teleport(0.0, 0.0, 0.0)
			world.rig.set_look(0.6, deg_to_rad(4.0))
			return true
	push_error("SCREENSHOT: unbekanntes --hand=reset:%s" % arg)
	return false


static func _reset(dialog: ConcessionDialog) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.world_reset(WORLD))
	if not r.ok:
		push_error("SCREENSHOT: world_reset abgelehnt: %s" % r.reason)
		return false
	return dialog.is_done_view()
