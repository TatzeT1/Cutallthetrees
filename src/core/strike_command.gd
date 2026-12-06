class_name StrikeCommand
extends RefCounted
## Befehl `strike` (Schlag gegen einen Baum der Welt, M5.6/M5.7 Teil 2), ausgelagert aus
## [GameSession] wegen der Dateigrenze (M5.7 Teil 3, Muster wie [HandLogCommands] und
## [FactoryCommands]). Verhalten und Reihenfolge der Ereignisse sind unverändert: Die Partie
## meldet die gesammelten Ereignisse danach in derselben Reihenfolge und heizt im Finale an.


## Führt den Schlag aus; Ereignisse kommen als [Typ, Nutzlast] in [param events] zurück.
static func run(
	s: GameSession, cmd: Dictionary, p: PlayerState, r: CommandResult, events: Array[Array]
) -> void:
	var state: GameState = s.state
	var defs: Defs = s.defs
	var eco: Economy = s.eco
	if r.reason != "":  # Vorprüfung des Hand-Fällens ([HandFellCommand.prepare]) hat abgelehnt.
		return
	if s.is_finished():
		r.reason = CommandResult.FINISHED
		return
	var fs: ForestState = s.forest()
	var cells: ForestCells = fs.cells()
	var t: ForestCells.TreeInfo = cells.tree_at(
		GameCommand.arg_int(cmd, "gx"), GameCommand.arg_int(cmd, "gz")
	)
	if not fs.is_standing(state, t):
		r.reason = CommandResult.NO_TREE
		return
	var ref: Vector2 = Vector2(p.x, p.z)
	var v: VehicleInstance = state.vehicle(p.vehicle)
	if v != null:
		ref = Vector2(v.x, v.z)
	if ref.distance_to(Vector2(t.wx, t.wz)) > s.strike_range(p):
		r.reason = CommandResult.OUT_OF_RANGE
		return
	var capital_before: float = state.capital
	var cls: int = fs.class_of(state, t)
	var standing: Callable = fs.standing_check(state)
	var ranks: Callable = fs.rank_check(state)
	var weights: Callable = fs.weight_check(state)
	var w0: float = weights.call(t)
	var k: Concession = s.concession()
	# Handholz (M5.7 Teil 2, M5.8 B2): das Holz geht in einen Hand-Polter, bezahlt wird bei der
	# Abholung bzw. beim Händler.
	var m: Economy.Modifiers = eco.modifiers(state)
	# Eigenleistung (M5.8, `docs/FORTSCHRITT.md` 3.5): h des Werkzeugs bzw. Fahrzeugs, m des
	# Charakters; zu Fuß kostet der Hieb Ausdauer und bringt Kraft-XP.
	var cm: Character.Mods = Character.mods(defs, state, p)
	var hit: float = Character.hit_mult(defs, p, cm)
	var h: float = s.hit_h(p)
	# Hand-Fällen (Befehl `fell`) bringt mehrere Hiebe auf einmal und kostet so viel Ausdauer.
	var hits: int = clampi(GameCommand.arg_int(cmd, "hits", 1), 1, HandFellCommand.MAX_HITS)
	var effort: int = clampi(GameCommand.arg_int(cmd, "effort", 1), 1, HandFellCommand.MAX_HITS)
	var full0: float = eco.click_trees(state, m, hit, h) * float(hits)
	var pay0: float = eco.click_income(state, m, hit, h) * float(hits)
	var hold: bool = HandLogCommands.deferred(defs, full0 / k.factor(state.felled))
	var trees: float = eco.click_many(state, hits, m, not hold, hit, h)
	if trees <= 0.0:
		r.reason = CommandResult.NOT_POSSIBLE
		return
	var tired: bool = false
	for _i: int in effort:
		tired = tired or Character.on_strike(defs, state, p, cm) & Character.EXHAUSTED_NOW != 0
	if tired:
		events.append([GameEvent.CHARACTER, {"player": p.id, "what": "exhausted", "item": ""}])
	# Konzernstatistik (Konzept 0d.2): ein Schlag ist trees / N Weltbäume wert (Ä).
	var eq: float = trees / k.factor(state.felled)
	var n0: float = p.notch
	var strike: HandFelled.Strike = state.hand.strike(
		cells, t, eq, standing, ranks, weights, p, cmd.has("fell")
	)
	p.strikes += 1
	# Domino-Fällen (nur Hand-Fällen mit Lizenz): Mitgefallene gehören zum selben Schlag.
	var dom: DominoFall.Result = _domino(s, cmd, p, strike, t, ranks, weights, standing)
	var all_felled: Array = strike.felled.duplicate()
	var all_weights: PackedFloat64Array = strike.weights.duplicate()
	if dom != null and dom.count() > 0:
		all_felled.append_array(dom.felled)
		all_weights.append_array(dom.weights)
		strike.deltas = dom.deltas
	var keys: Array = []
	var fm: float = 0.0
	var wood: float = 0.0
	# Edelholz (Palme, Blüte): Aufschlag je gefallenem Baum nach dessen eigener Klasse (Rang
	# vor dem Schlag); die Klasse des Ziels zählt nur für das Ziel.
	var premium: float = 0.0
	var label: int = cls
	var log_classes: PackedInt32Array = []
	for i: int in all_felled.size():
		var ft: ForestCells.TreeInfo = all_felled[i]
		var ci: int = ft.cls
		if ci != cls:
			label = -1
		if strike.swath == null:
			keys.append([ft.gx, ft.gz])
			p.felled += 1.0
			premium += (k.price_factor(ci) - 1.0) * all_weights[i]
			log_classes.append(ci)
		fm += all_weights[i] * k.mean_volume
		wood += all_weights[i]
	var swath: Array = []
	if strike.swath != null:
		swath = [strike.swath.wx, strike.swath.wz, strike.swath.radius]
		p.felled += wood
		if hold:  # Schneise trotz Handholz (Grenzfall): zahlt wie ein Klick (am Waldrest anteilig).
			HandLogCommands.credit(state, pay0 * trees / maxf(full0, 1e-9))
	elif hold:  # Verfallene Kerbe (Zielwechsel, gekappter Rest) wird kein Stamm: gleich bezahlen.
		var lost: float = HandLogCommands.lost_notch(n0, eq, strike, p)
		HandLogCommands.credit(state, lost * HandLogCommands.unit(eco, k, state, m))
	elif premium > 0.0:
		HandLogCommands.credit(state, premium * HandLogCommands.unit(eco, k, state, m))
	if dom != null and dom.count() > 0 and not hold:  # Mitgefallene zahlen wie ein Schlag.
		HandLogCommands.credit(state, dom.total_weight() * HandLogCommands.unit(eco, k, state, m))
	HandLogCommands.spawn(defs, state, all_felled, log_classes)
	r.ok = true
	r.data = {
		"trees": trees,
		"earned": state.capital - capital_before,
		"cells": keys,
		"swath": swath,
		"notch": strike.notch,
		"per_hit": eq / maxf(w0, 1e-9),
		"fm": fm,
		# Klasse der gefallenen Bäume ("" bei gemischter Kette oder ohne Fällung).
		"class":
		(
			k.world.tree_classes[label].id
			if label >= 0 and label < k.world.tree_classes.size() and wood > 0.0
			else ""
		),
		"deltas": strike.deltas,
		# Domino-Fällen: Zahl der mitgerissenen Bäume (ohne das Ziel).
		"domino": dom.count() if dom != null else 0,
		# Handholz: abgelegte Stämme (inkl. Überlauf) und ob der Schlag auf den Händler wartet.
		"logs": log_classes.size() if defs.hand_logs.enabled else 0,
		"deferred": hold,
	}
	events.append([GameEvent.CLICKED, {"player": p.id, "trees": trees, "earned": r.data["earned"]}])
	if cmd.has("fell"):
		HandFellCommand.finish(s, cmd["fell"] as HandFellRules.Plan, p, r, hits, events)
	if not keys.is_empty() or not swath.is_empty():
		events.append(
			[
				GameEvent.FELLED,
				{"player": p.id, "cells": keys, "swath": swath, "fm": fm, "deltas": strike.deltas}
			]
		)


## Domino-Fällen ([DominoFall]) nach einem Hand-Fällen ([param cmd] mit Plan `fell`): würfelt die
## Mitgefallenen, trägt sie ein und rechnet sie in den Fällstand (Muster bleibt stimmig: Summe der
## Einträge und gefällt wachsen gleich). null, wenn der Befehl kein Domino-Fällen auslöst.
static func _domino(
	s: GameSession,
	cmd: Dictionary,
	p: PlayerState,
	strike: HandFelled.Strike,
	target: ForestCells.TreeInfo,
	ranks: Callable,
	weights: Callable,
	standing: Callable
) -> DominoFall.Result:
	if not cmd.has("fell") or strike.felled.size() != 1:
		return null
	var plan: HandFellRules.Plan = cmd["fell"] as HandFellRules.Plan
	if not DominoFall.counts(plan, GameCommand.arg_bool(cmd, "quick")):
		return null
	var odds: float = DominoFall.chance(s.defs, s.state, p)
	if odds <= 0.0:
		return null
	var fs: ForestState = s.forest()
	var hand: HandFelled = s.state.hand
	var out: DominoFall.Result = DominoFall.run(
		s.defs.felling.domino,
		hand,
		fs.cells(),
		target,
		hand.rank_of(target.key()),
		strike.weights[0],
		plan.dir,
		odds,
		fs.seed_value,
		p.strikes,
		standing,
		ranks,
		weights
	)
	if out.count() > 0:
		s.state.felled = minf(s.state.felled + out.total_weight(), float(s.defs.target_trees))
	return out
