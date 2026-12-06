class_name BaseCommands
extends RefCounted
## Basis-Befehle der Partie, aus [GameSession] ausgelagert (Zeilenlimit): Raum freischalten
## (`room_unlock`), Ausbaustufe kaufen (`base_stage_up`, [BaseRooms]), Leuchtmittel tauschen
## (`base_bulb`, [BaseLight]), die Balkon-Pause (`balcony_break`, [BalconyBreak]) und die
## Kasino-Befehle ([CasinoCommands]). Bei Erfolg meldet die Partie das Ereignis `factory` mit
## `what` = Befehl.


## Führt [param type] für [param p] aus und füllt [param r] (ok, Grund, Nutzdaten, Ereignis).
static func run(
	s: GameSession, type: String, cmd: Dictionary, p: PlayerState, r: CommandResult
) -> void:
	match type:
		GameCommand.ROOM_UNLOCK:
			r.reason = BaseRooms.unlock(s.defs, s.state, GameCommand.arg_str(cmd, "room"), r.data)
		GameCommand.BASE_STAGE_UP:
			r.reason = BaseRooms.stage_up(s.defs, s.state, r.data)
		GameCommand.BASE_BULB:
			r.reason = BaseLight.buy(s.defs, s.state, r.data)
		GameCommand.BALCONY_BREAK:
			r.reason = BalconyBreak.run(s.defs, s.state, p, r.data)
		GameCommand.TUBE_UPGRADE:
			r.reason = TubeUpgrade.run(s.defs, s.state, r.data)
		_:
			r.reason = CasinoCommands.run(s.defs, s.state, type, cmd, p, r.data)
	r.ok = r.reason == ""
	if r.ok:
		s._emit(GameEvent.FACTORY, r.data.merged({"player": p.id, "what": type}))
