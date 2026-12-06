class_name ChuteTake
extends RefCounted
## Stämme am Schacht der Basis (Fehlerbehebung 2026-12-06, `docs/PLAN_BASIS.md` 4.3: „Stapel neben
## dem Schacht, Spieler nimmt mit E“). Der Vorrat am Schacht besteht aus dem Rest der Röhre
## ([Tube], auch das angefangene Los) und den Losen, die schon im Schacht-Teil liegen. E am Schacht
## ([method take], Befehl `factory_take` mit Gut `log`) holt ganze Stämme auf die Trage. Reine Logik
## ohne Nodes.


## Ganze Stämme am Schacht (Röhre plus Lose im Schacht-Teil); 0 ohne Werk oder Schacht.
static func stock(defs: Defs, state: GameState) -> int:
	var n: int = state.base.tube.stems(defs.factory3.lot_stems)
	var w: FactoryWorks = state.works
	if w != null:
		for id: int in w.chute_ids():
			n += w.sim.intake_stems(id)
	return n


## Holt bis zu [param qty] Stämme aus dem Schacht [param id] auf die Trage von [param p]; "" oder
## der Grund. `out["qty"]` = Zahl der Stämme.
static func take(s: GameSession, p: PlayerState, id: int, qty: int, out: Dictionary) -> String:
	var w: FactoryWorks = s.state.works
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var room: int = (
		HandLogCommands.capacity(s.defs, m, s.state, p) - p.logs.size() - FactoryCarry.count(p)
	)
	var n: int = mini(qty, room)
	if n <= 0:
		return CommandResult.NOT_POSSIBLE
	var lot_stems: int = s.defs.factory3.lot_stems
	var tube: Tube = s.state.base.tube
	var conc: Concession = s.concession()
	var unit_stat: float = conc.factor(s.state.felled)
	var plain: float = HandLogs.value(conc, HandLogs.code(0, false), unit_stat, 1.0)
	var slot: int = w.sim.slot_of.get(id, -1)
	var intake: FactoryNodes.Intake = (
		w.sim.n_obj[slot] as FactoryNodes.Intake if slot >= 0 else null
	)
	var got: int = 0
	while got < n:
		var v: int = tube.take_stem(lot_stems)
		if v < 0:
			var tag: int = intake.take_lot() if intake != null else -1
			if tag < 0:
				break
			tube.acc_stems += lot_stems * 1000
			tube.acc_value += FactoryNodes.tag_value_h(tag)
			continue
		var factor: float = (float(v) * 0.01) / plain if plain > 0.0 else 1.0
		p.logs.append(HandLogs.code_scaled(0, factor))
		got += 1
	if got <= 0:
		return FactoryWorks.NOTHING
	out["good"] = "log"
	out["qty"] = got
	out["carried"] = p.logs.size()
	return ""
