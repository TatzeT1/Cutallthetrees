class_name HandFellCommand
extends RefCounted
## Befehl `fell` (Ergebnis des Hand-Fäll-Minigames, Entscheidung 2026-12-06), Hilfsklasse neben
## [StrikeCommand]: [method prepare] prüft den Baum und rechnet das Ergebnis des Spiels
## ([HandFellRules.plan]) in einen Schlag mit mehreren Hieben um, den [StrikeCommand] wie jeden
## Schlag ausführt (Kerbe, Kette oder Schneise, Handholz, Wirtschaft unverändert). [method finish]
## hängt die Bewertung (Richtung, Güte) an das Ergebnis und bucht Strafen.
## Der Core vertraut dem Spiel nur begrenzt: Güte und Dauer sind geklemmt, zu kurze Spiele zählen
## anteilig, der Zielbaum fällt immer (Mindest-Hiebe), mehr als die Durchschnittsleistung gibt es
## nur über Güte und Richtung ([member DefsHandFell.HandFellDef.yield_max], `pickup_mult`).

## Obergrenze der Hiebe eines Befehls (Schutz vor absurden Werten).
const MAX_HITS: int = 100000


## Wandelt einen Befehl `fell` in einen Schlag (`hits`, `effort`) um; bei Fehlern steht der Grund
## in [param r] (dann führt [StrikeCommand] nichts aus). Andere Befehle bleiben unverändert.
static func prepare(
	s: GameSession, cmd: Dictionary, p: PlayerState, r: CommandResult
) -> Dictionary:
	if cmd.get("type") != GameCommand.FELL:
		return cmd
	var defs: Defs = s.defs
	var state: GameState = s.state
	if s.is_finished() or not HandFellRules.enabled(defs) or p.vehicle != "":
		r.reason = CommandResult.NOT_POSSIBLE
		return cmd
	var fs: ForestState = s.forest()
	var cells: ForestCells = fs.cells()
	var t: ForestCells.TreeInfo = cells.tree_at(
		GameCommand.arg_int(cmd, "gx"), GameCommand.arg_int(cmd, "gz")
	)
	if not fs.is_standing(state, t):
		r.reason = CommandResult.NO_TREE
		return cmd
	if Vector2(p.x, p.z).distance_to(Vector2(t.wx, t.wz)) > s.strike_range(p):
		r.reason = CommandResult.OUT_OF_RANGE
		return cmd
	var quick: bool = GameCommand.arg_bool(cmd, "quick")
	if quick and not HandFellRules.quick_unlocked(defs, state, p):
		r.reason = CommandResult.NOT_POSSIBLE
		return cmd
	# Während des Minigames umrundet der Spieler den Stamm; für die Gefahr zählt, wo er stand.
	var at: Vector2 = Vector2(p.x, p.z)
	var home: Vector2 = Vector2(
		GameCommand.arg_float(cmd, "px", at.x), GameCommand.arg_float(cmd, "pz", at.y)
	)
	if home.distance_to(Vector2(t.wx, t.wz)) <= s.strike_range(p) + 2.0:
		at = home
	var plan: HandFellRules.Plan = HandFellRules.plan(
		defs,
		state,
		cells,
		fs.standing_check(state),
		t,
		at,
		deg_to_rad(GameCommand.arg_float(cmd, "dir")),
		GameCommand.arg_str(cmd, "outcome"),
		GameCommand.arg_float(cmd, "quality"),
		GameCommand.arg_float(cmd, "secs"),
		quick
	)
	var cm: Character.Mods = Character.mods(defs, state, p)
	var one: float = (
		s.eco.click_trees(state, null, Character.hit_mult(defs, p, cm), s.hit_h(p))
		/ s.concession().factor(state.felled)
	)
	if not (one > 0.0):
		r.reason = CommandResult.NOT_POSSIBLE
		return cmd
	var td: DefsHandFell.ToolDef = HandFellRules.tool_of(defs, state)
	var base: float = float(HandFellRules.base_hits(defs.felling.hand, td))
	# Der Zielbaum fällt immer: mindestens so viele Hiebe, wie sein Gewicht braucht.
	var w0: float = fs.weight_check(state).call(t)
	var need: int = ceili(w0 / one - 1e-6)
	var hits: int = clampi(maxi(ceili(base * plan.mult - 1e-6), need), 1, MAX_HITS)
	var args: Dictionary = (cmd.get("args", {}) as Dictionary).duplicate()
	args["hits"] = hits
	args["effort"] = plan.effort
	var out: Dictionary = cmd.duplicate()
	out["type"] = GameCommand.STRIKE
	out["args"] = args
	out["fell"] = plan
	return out


## Hängt die Bewertung an das Ergebnis [param r] und zieht Strafen ab (Fall auf den Spieler).
static func finish(
	s: GameSession,
	plan: HandFellRules.Plan,
	p: PlayerState,
	r: CommandResult,
	hits: int,
	events: Array[Array]
) -> void:
	var cm: Character.Mods = Character.mods(s.defs, s.state, p)
	if plan.sp_penalty > 0.0:
		var flags: int = Character.spend(s.defs, p, cm, plan.sp_penalty, s.state.sim_tick)
		if flags & Character.EXHAUSTED_NOW:
			events.append([GameEvent.CHARACTER, {"player": p.id, "what": "exhausted", "item": ""}])
	r.data["fell"] = {
		"dir": snappedf(rad_to_deg(plan.dir), 0.1),
		"tag": plan.tag,
		"outcome": plan.outcome,
		"hits": hits,
		"mult": snappedf(plan.mult, 0.001),
		"hung": [plan.hung_on.x, plan.hung_on.y],
	}
