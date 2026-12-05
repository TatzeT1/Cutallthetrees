class_name IntakeCommands
extends RefCounted
## Befehle an den Annahmestellen der Welt (Paket B11, `docs/PLAN_BASIS.md` 3.4, 4.3): `intake_place`
## stellt eine weitere Annahme auf gerodeten Boden ([method WorldIntakes.place_problem]),
## `intake_hand_in` gibt die Stämme der Trage ab (Röhre, Überlauf als Rohverkauf, [method
## WorldIntakes.deliver_carried]) und `intake_sell` verkauft sie sofort roh. Der Rohverkauf zahlt
## den Wert des Stamms mal [member DefsTube.TubeDef.raw_factor], ohne Händler-Aufschlag. Reine
## Logik ohne Nodes.

const NOT_IN_WORLD: String = "not_in_world"
const TOO_EXPENSIVE: String = "too_expensive"
const TOO_FAR_AWAY: String = "too_far"
const NOTHING: String = "nothing"
## Wie weit (m) der Spieler von einer Annahme höchstens stehen darf.
const REACH_M: float = 9.0
## Raster (m), auf das die Koordinaten einer neuen Annahme gerundet werden.
const SNAP_M: float = 0.05


## Führt `intake_place`, `intake_hand_in` oder `intake_sell` aus; "" oder der Grund. [param out]
## bekommt die Nutzdaten für das Ereignis.
static func run(
	defs: Defs,
	eco: Economy,
	conc: Concession,
	state: GameState,
	type: String,
	cmd: Dictionary,
	p: PlayerState,
	out: Dictionary
) -> String:
	if p.in_base() or p.vehicle != "":
		return NOT_IN_WORLD
	if type == GameCommand.INTAKE_PLACE:
		var at: Vector2 = Vector2(
			snappedf(GameCommand.arg_float(cmd, "x"), SNAP_M),
			snappedf(GameCommand.arg_float(cmd, "z"), SNAP_M)
		)
		return place(defs, state, conc, p, at, out)
	var id: int = GameCommand.arg_int(cmd, "id", WorldIntakes.MAIN_ID)
	if not WorldIntakes.ids(state).has(id):
		return CommandResult.NOT_POSSIBLE
	if WorldIntakes.position(defs, state, id).distance_to(Vector2(p.x, p.z)) > REACH_M:
		return TOO_FAR_AWAY
	if p.logs.is_empty():
		return NOTHING
	var unit: float = HandLogCommands.unit(eco, conc, state, eco.modifiers(state))
	out["intake"] = id
	if type == GameCommand.INTAKE_SELL:
		return _sell(defs, conc, state, p, unit, out)
	return _hand_in(defs, conc, state, p, unit, out)


## Kauft eine weitere Annahme und stellt sie an [param at].
static func place(
	defs: Defs, state: GameState, conc: Concession, p: PlayerState, at: Vector2, out: Dictionary
) -> String:
	var why: String = WorldIntakes.place_problem(defs, state, conc, at)
	if why != "":
		return why
	if Vector2(p.x, p.z).distance_to(at) > REACH_M * 2.0:
		return TOO_FAR_AWAY
	var cost: float = WorldIntakes.place_cost(defs, state)
	if state.capital < cost:
		return TOO_EXPENSIVE
	var id: int = 1
	for e: int in WorldIntakes.ids(state):
		id = maxi(id, e + 1)
	state.capital -= cost
	state.run().intakes.append({"id": id, "x": at.x, "z": at.y, "level": 0})
	out["id"] = id
	out["x"] = at.x
	out["z"] = at.y
	out["cost"] = cost
	return ""


## Abgabe an die Röhre; ohne Röhre (kein Schacht) geht alles als Rohverkauf weg.
static func _hand_in(
	defs: Defs, conc: Concession, state: GameState, p: PlayerState, unit: float, out: Dictionary
) -> String:
	if not WorldIntakes.active(defs, state):
		return _sell(defs, conc, state, p, unit, out)
	var drop: WorldIntakes.Delivery = WorldIntakes.deliver_carried(defs, state, p, conc, unit)
	if drop.tube + drop.raw == 0:
		return NOTHING
	HandLogCommands.credit(state, drop.money)
	out["what"] = "intake"
	out["count"] = drop.tube + drop.raw
	out["tube"] = drop.tube
	out["raw"] = drop.raw
	out["earned"] = drop.money
	out["carried"] = p.logs.size()
	return ""


## Rohverkauf der ganzen Trage: Wert mal raw_factor, sofort bezahlt.
static func _sell(
	defs: Defs, conc: Concession, state: GameState, p: PlayerState, unit: float, out: Dictionary
) -> String:
	var before: int = p.logs.size()
	var money: float = raw_money(defs, conc, p, unit)
	p.logs = PackedInt32Array()
	HandLogCommands.credit(state, money)
	out["what"] = "sell" if out.get("intake", -1) == WorldIntakes.MAIN_ID else "intake"
	out["count"] = before
	out["tube"] = 0
	out["raw"] = before
	out["from_carry"] = before
	out["from_truck"] = 0
	out["earned"] = money
	out["carried"] = 0
	return ""


## Erlös ($) eines Rohverkaufs der Trage von [param p] ([param unit] = Geld je Statistik-Baum).
static func raw_money(defs: Defs, conc: Concession, p: PlayerState, unit: float) -> float:
	return HandLogs.value_of(conc, p.logs, unit, 1.0) * defs.tube.raw_factor
