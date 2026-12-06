class_name HandInteract
extends RefCounted
## Hinweise und Befehle an den Hand-Stationen der Basis (Paket B10), ausgelagert aus
## [Interaction]. Gekaufte Station: E = arbeiten (Minigame), F = umrüsten; Richtplatz der
## nächsten Stufe: E = kaufen. Eine automatisierte Station zeigt nur Namen und Zustand. Reine
## Logik ohne Nodes.


## Hinweis zum Kandidaten [param t] (Kind HAND_STATION oder HAND_SPOT).
static func prompt(
	defs: Defs, state: GameState, _p: PlayerState, t: Interaction.Target, out: Interaction.Prompt
) -> Interaction.Prompt:
	var sd: DefsHandStations.StationDef = defs.base.hand.station(t.id)
	if sd == null:
		return out
	out.name_key = sd.name_key
	if t.kind == Interaction.Kind.HAND_SPOT:
		if HandStations.available_problem(defs, state, sd.id) != "":
			return out
		out.money = sd.price
		var act: Interaction.Action = Interaction.Action.HAND_BUY
		return Interaction._with(out, act, Interaction.CAP_E, "INTERACT_HAND_BUY")
	if HandStations.is_automated(state, sd.id):
		out.status_key = "HAND_STATUS_AUTO"
		return Interaction._with(out, Interaction.Action.INFO, "", "INTERACT_STATUS")
	var rec: Dictionary = HandStations.record(state, sd.id)
	if rec.is_empty():
		return out
	var key: String = "INTERACT_HAND_WORK_SELL" if sd.sell else "INTERACT_HAND_WORK"
	Interaction._with(out, Interaction.Action.HAND_WORK, Interaction.CAP_E, key)
	if HandStations.upgrade_problem(defs, state, sd.id) in ["", HandStations.TOO_EXPENSIVE]:
		out.alt_action = Interaction.Action.HAND_UPGRADE
		out.alt_key = "INTERACT_HAND_UPGRADE"
		out.money = sd.upgrade_price
	return out


## Befehl „Station kaufen“ für den Richtplatz [param t]: Feld in [member Interaction.Target.at].
static func buy_command(t: Interaction.Target) -> Dictionary:
	return GameCommand.station_place(t.id, roundi(t.at.x), roundi(t.at.y), 0)
