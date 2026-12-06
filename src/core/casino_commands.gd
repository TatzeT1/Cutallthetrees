class_name CasinoCommands
extends RefCounted
## Befehle des Kasinos (Raum `casino` der Basis, [DefsCasino]): `casino_bet_roulette` (Wetten in
## den Argumenten k0/a0/s0 ... k4/a4/s4 = Art, Zahl, Einsatz), `casino_bj_deal` (`stake`),
## `casino_bj_hit`, `casino_bj_stand`, `casino_bj_double`. Jeder Befehl bucht sofort ins Kapital
## ([member GameState.capital]) und zieht den Zufall aus [member GameState.casino]. Gespielt wird
## nur in der Basis, im freigeschalteten Raum, nie offline und nie vom Simulator oder Bot.
##
## Gründe der Ablehnung: [constant NO_CASINO], [constant ROOM_CLOSED], [constant NOT_IN_BASE],
## [constant NOT_IN_ROOM], [constant BAD_BET], [constant BET_LOW], [constant BET_HIGH],
## [constant TOO_POOR], [constant HAND_ACTIVE], [constant NO_HAND], [constant NO_DOUBLE].

const NO_CASINO: String = "no_casino"
const ROOM_CLOSED: String = "room_closed"
const NOT_IN_BASE: String = "not_in_base"
const NOT_IN_ROOM: String = "not_in_room"
const BAD_BET: String = "bad_bet"
const BET_LOW: String = "bet_too_low"
const BET_HIGH: String = "bet_too_high"
const TOO_POOR: String = "too_poor"
const HAND_ACTIVE: String = "hand_active"
const NO_HAND: String = "no_hand"
const NO_DOUBLE: String = "no_double"
const MAX_BET_ARGS: int = 5
## Wie weit (m) neben dem Raum der Spieler noch als „im Kasino“ gilt.
const ROOM_MARGIN_M: float = 1.0


## Führt den Befehl [param type] für [param p] aus; "" bei Erfolg, sonst der Grund. [param out]
## bekommt die Nutzdaten (Ergebnis des Drehs bzw. der Hand).
static func run(
	defs: Defs, state: GameState, type: String, cmd: Dictionary, p: PlayerState, out: Dictionary
) -> String:
	var why: String = access_problem(defs, state, p)
	if why != "":
		return why
	var c: DefsCasino.CasinoDef = defs.base.casino
	match type:
		GameCommand.CASINO_BET_ROULETTE:
			return _roulette(c, state, bets_from_cmd(cmd), out)
		GameCommand.CASINO_BJ_DEAL:
			return _deal(c, state, GameCommand.arg_float(cmd, "stake"), out)
		GameCommand.CASINO_BJ_HIT, GameCommand.CASINO_BJ_STAND, GameCommand.CASINO_BJ_DOUBLE:
			return _play(c, state, type, out)
	return BAD_BET


## Darf [param p] jetzt im Kasino spielen? "" = ja, sonst der Grund.
static func access_problem(defs: Defs, state: GameState, p: PlayerState) -> String:
	var c: DefsCasino.CasinoDef = defs.base.casino
	if not c.enabled:
		return NO_CASINO
	if not state.base.rooms.has(c.room):
		return ROOM_CLOSED
	if not p.in_base():
		return NOT_IN_BASE
	var room: DefsBase.RoomDef = defs.base.room(c.room)
	var r: Rect2 = FactoryWorks.rect_world(
		room.rect.position.x, room.rect.position.y, room.rect.size
	)
	if not r.grow(ROOM_MARGIN_M).has_point(Vector2(p.x, p.z)):
		return NOT_IN_ROOM
	return ""


## Wetten aus den Argumenten k0/a0/s0 ... des Befehls.
static func bets_from_cmd(cmd: Dictionary) -> Array:
	var bets: Array = []
	for i: int in MAX_BET_ARGS:
		var kind: String = GameCommand.arg_str(cmd, "k%d" % i)
		if kind == "":
			continue
		(
			bets
			. append(
				{
					"kind": kind,
					"arg": GameCommand.arg_int(cmd, "a%d" % i),
					"stake": floorf(GameCommand.arg_float(cmd, "s%d" % i)),
				}
			)
		)
	return bets


## Argumente eines Befehls aus einer Wettenliste (Gegenstück zu [method bets_from_cmd]).
static func args_from_bets(bets: Array) -> Dictionary:
	var args: Dictionary = {}
	for i: int in mini(bets.size(), MAX_BET_ARGS):
		var b: Dictionary = bets[i]
		args["k%d" % i] = CasinoRoulette.kind_of(b)
		args["a%d" % i] = CasinoRoulette.arg_of(b)
		args["s%d" % i] = CasinoRoulette.stake_of(b)
	return args


## Einsatzprüfung ([param stake] zwischen Mindest- und Höchsteinsatz, gedeckt vom Kapital).
static func stake_problem(c: DefsCasino.CasinoDef, state: GameState, stake: float) -> String:
	if not is_finite(stake) or stake <= 0.0:
		return BAD_BET
	if stake < c.min_bet:
		return BET_LOW
	if stake > c.max_bet(state.capital):
		return BET_HIGH
	return ""


static func _roulette(
	c: DefsCasino.CasinoDef, state: GameState, bets: Array, out: Dictionary
) -> String:
	if bets.is_empty() or bets.size() > c.max_bets:
		return BAD_BET
	var total: float = 0.0
	for b: Dictionary in bets:
		if CasinoRoulette.problem(b) != "":
			return BAD_BET
		var why: String = stake_problem(c, state, CasinoRoulette.stake_of(b))
		if why != "":
			return why
		total += CasinoRoulette.stake_of(b)
	if total > state.capital:
		return TOO_POOR
	var st: CasinoState = state.casino
	var n: int = CasinoRoulette.spin(st)
	var back: float = CasinoRoulette.returned(c, bets, n)
	state.capital += back - total
	st.spins += 1
	st.net += back - total
	st.history.append(n)
	if st.history.size() > CasinoState.HISTORY_MAX:
		st.history.pop_front()
	out["number"] = n
	out["bets"] = bets
	out["staked"] = total
	out["returned"] = back
	out["net"] = back - total
	return ""


static func _deal(
	c: DefsCasino.CasinoDef, state: GameState, stake: float, out: Dictionary
) -> String:
	var st: CasinoState = state.casino
	if st.hand_active():
		return HAND_ACTIVE
	stake = floorf(stake)
	var why: String = stake_problem(c, state, stake)
	if why != "":
		return why
	if stake > state.capital:
		return TOO_POOR
	state.capital -= stake
	CasinoBlackjack.deal(st, c, stake)
	_book(st, state, out)
	return ""


static func _play(
	c: DefsCasino.CasinoDef, state: GameState, type: String, out: Dictionary
) -> String:
	var st: CasinoState = state.casino
	if not st.hand_active():
		return NO_HAND
	match type:
		GameCommand.CASINO_BJ_HIT:
			CasinoBlackjack.hit(st, c)
		GameCommand.CASINO_BJ_STAND:
			CasinoBlackjack.stand(st, c)
		GameCommand.CASINO_BJ_DOUBLE:
			if not CasinoBlackjack.can_double(st, c):
				return NO_DOUBLE
			var extra: float = st.bj_f("stake")
			if extra > state.capital:
				return TOO_POOR
			state.capital -= extra
			CasinoBlackjack.double_down(st, c)
	_book(st, state, out)
	return ""


## Nach jedem Schritt: Nutzdaten für die Anzeige; ist die Hand entschieden, wird abgerechnet.
static func _book(st: CasinoState, state: GameState, out: Dictionary) -> void:
	var done: bool = st.bj_b("done")
	if done:
		var back: float = st.bj_f("returned")
		state.capital += back
		st.hands += 1
		st.net += back - st.bj_f("stake")
	out["done"] = done
	out["outcome"] = st.bj["outcome"]
	out["stake"] = st.bj["stake"]
	out["returned"] = st.bj["returned"]
	out["net"] = st.bj_f("returned") - st.bj_f("stake") if done else 0.0
	out["player"] = (st.bj["player"] as Array).duplicate()
	out["dealer"] = (st.bj["dealer"] as Array).duplicate()
