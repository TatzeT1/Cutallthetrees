extends GutTest
## Kasino (Raum `casino` der Basis): Daten, Roulette-Auszahlungen, Blackjack-Regeln, Determinismus,
## Einsatzgrenzen, Zugang (Raum, Ort, Geld) und Spielstand-Rundlauf.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(capital: float = 1.0e7) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	var s: GameSession = GameSession.new(defs, st, 5)
	st.base.rooms.append("casino")
	_stand_in_casino(s)
	return s


func _stand_in_casino(s: GameSession) -> void:
	var room: DefsBase.RoomDef = defs.base.room("casino")
	var r: Rect2 = FactoryWorks.rect_world(
		room.rect.position.x, room.rect.position.y, room.rect.size
	)
	var p: PlayerState = s.state.player(s.state.host_player)
	p.x = r.get_center().x
	p.z = r.get_center().y


func _s(d: Dictionary, key: String) -> String:
	var v: String = d.get(key, "")
	return v


func _f(d: Dictionary, key: String) -> float:
	var v: float = d.get(key, 0.0)
	return v


func _i(d: Dictionary, key: String) -> int:
	var v: int = d.get(key, 0)
	return v


func _b(d: Dictionary, key: String) -> bool:
	var v: bool = d.get(key, false)
	return v


func _a(d: Dictionary, key: String) -> Array:
	var v: Array = d.get(key, [])
	return v


func _bet(kind: String, arg: int, stake: float) -> Dictionary:
	return {"kind": kind, "arg": arg, "stake": stake}


# --- Daten ----------------------------------------------------------------------------------


func test_defs_load_and_casino_room_exists() -> void:
	assert_eq(defs.errors.size(), 0, str(defs.errors))
	var c: DefsCasino.CasinoDef = defs.base.casino
	assert_true(c.enabled)
	assert_eq(c.pay_number, 35)
	assert_eq(c.pay_dozen, 2)
	assert_eq(c.pay_even, 1)
	assert_eq(c.dealer_stand, 17)
	assert_eq(c.pay_num * 2, c.pay_den * 3, "Blackjack 3:2")
	assert_not_null(defs.base.room("casino"))
	assert_true(BaseFixed.fixed_rect(defs.base, "roulette_table").has_area())
	assert_true(BaseFixed.fixed_rect(defs.base, "blackjack_table").has_area())


func test_validator_rejects_bad_casino_values() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	(data["casino"] as Dictionary)["min_bet"] = 0
	(data["casino"] as Dictionary)["room"] = "nope"
	var d: Defs = Defs.from_dict(data)
	assert_true(str(d.errors).contains("casino.min_bet"), str(d.errors))
	assert_true(str(d.errors).contains("casino.room"), str(d.errors))


func test_casino_room_cannot_be_built_on() -> void:
	var room: DefsBase.RoomDef = defs.base.room("casino")
	var rooms: PackedStringArray = PackedStringArray(["hall_a", "hall_b", "casino"])
	assert_false(
		BaseRooms.buildable(defs.base, rooms, room.rect.position.x + 1, room.rect.position.y + 1)
	)


func test_max_bet_follows_capital_and_cap() -> void:
	var c: DefsCasino.CasinoDef = defs.base.casino
	assert_eq(c.max_bet(0.0), c.min_bet, "nie unter dem Mindesteinsatz")
	assert_eq(c.max_bet(1.0e6), 1.0e5)
	assert_eq(c.max_bet(1.0e15), c.max_bet_cap)


# --- Roulette -------------------------------------------------------------------------------


func test_roulette_payout_ratios() -> void:
	var c: DefsCasino.CasinoDef = defs.base.casino
	assert_eq(
		CasinoRoulette.returned(c, [_bet("number", 17, 100.0)], 17), 3600.0, "35:1 plus Einsatz"
	)
	assert_eq(CasinoRoulette.returned(c, [_bet("number", 17, 100.0)], 18), 0.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("red", 0, 100.0)], 1), 200.0, "1:1")
	assert_eq(CasinoRoulette.returned(c, [_bet("black", 0, 100.0)], 2), 200.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("even", 0, 100.0)], 12), 200.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("odd", 0, 100.0)], 11), 200.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("low", 0, 100.0)], 18), 200.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("high", 0, 100.0)], 19), 200.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("dozen", 2, 100.0)], 13), 300.0, "2:1 plus Einsatz")
	assert_eq(CasinoRoulette.returned(c, [_bet("dozen", 2, 100.0)], 12), 0.0)


func test_roulette_zero_loses_outside_bets() -> void:
	var c: DefsCasino.CasinoDef = defs.base.casino
	for kind: String in ["red", "black", "even", "odd", "low", "high"]:
		assert_eq(CasinoRoulette.returned(c, [_bet(kind, 0, 100.0)], 0), 0.0, kind)
	assert_eq(CasinoRoulette.returned(c, [_bet("dozen", 1, 100.0)], 0), 0.0)
	assert_eq(CasinoRoulette.returned(c, [_bet("number", 0, 100.0)], 0), 3600.0)


func test_roulette_colors_cover_all_numbers() -> void:
	var reds: int = 0
	for n: int in range(1, 37):
		reds += int(CasinoRoulette.is_red(n))
	assert_eq(reds, 18)
	var covered: int = 0
	for n: int in 37:
		for d: int in [1, 2, 3]:
			covered += int(CasinoRoulette.wins("dozen", d, n))
	assert_eq(covered, 36, "jede Zahl 1..36 in genau einem Dutzend")


func test_roulette_command_books_capital_and_is_deterministic() -> void:
	var a: GameSession = _session()
	var b: GameSession = _session()
	var seq_a: Array[int] = []
	var seq_b: Array[int] = []
	for i: int in 12:
		var bets: Array = [_bet("red", 0, 1000.0), _bet("number", i, 1000.0)]
		var ra: CommandResult = a.apply(GameCommand.casino_bet_roulette(bets))
		var rb: CommandResult = b.apply(GameCommand.casino_bet_roulette(bets))
		assert_true(ra.ok, ra.reason)
		seq_a.append(int(_i(ra.data, "number")))
		seq_b.append(int(_i(rb.data, "number")))
		assert_eq(a.state.capital, b.state.capital)
	assert_eq(seq_a, seq_b, "gleicher Zustand, gleiche Zahlen")
	assert_eq(a.state.casino.spins, 12)
	assert_eq(a.state.casino.history.size(), 12)
	var expect: float = 1.0e7 + a.state.casino.net
	assert_almost_eq(a.state.capital, expect, 0.01, "Kapital = Start + Nettogewinn")


func test_roulette_stake_limits_and_no_bet_without_money() -> void:
	var s: GameSession = _session(1.0e6)
	var r: CommandResult = s.apply(GameCommand.casino_bet_roulette([_bet("red", 0, 500.0)]))
	assert_eq(r.reason, CasinoCommands.BET_LOW)
	r = s.apply(GameCommand.casino_bet_roulette([_bet("red", 0, 200000.0)]))
	assert_eq(r.reason, CasinoCommands.BET_HIGH, "Höchsteinsatz = 10 % des Kapitals")
	assert_eq(s.state.capital, 1.0e6, "abgelehnt bucht nichts")
	assert_eq(s.state.casino.spins, 0)
	var poor: GameSession = _session(0.0)
	r = poor.apply(GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0)]))
	assert_false(r.ok, "ohne Geld kein Einsatz")
	assert_eq(poor.state.capital, 0.0)
	r = poor.apply(GameCommand.casino_bj_deal(1000.0))
	assert_false(r.ok)
	var broke: GameSession = _session(1500.0)
	r = broke.apply(
		GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0), _bet("black", 0, 1000.0)])
	)
	assert_eq(r.reason, CasinoCommands.TOO_POOR, "Summe der Wetten übersteigt das Kapital")


func test_roulette_rejects_bad_bets() -> void:
	var s: GameSession = _session()
	assert_false(s.apply(GameCommand.casino_bet_roulette([])).ok)
	assert_false(s.apply(GameCommand.casino_bet_roulette([_bet("zebra", 0, 1000.0)])).ok)
	assert_false(s.apply(GameCommand.casino_bet_roulette([_bet("number", 37, 1000.0)])).ok)
	assert_false(s.apply(GameCommand.casino_bet_roulette([_bet("dozen", 4, 1000.0)])).ok)
	assert_eq(GameCommand.check(GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0)])), "")
	var bad: Dictionary = GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0)])
	(bad["args"] as Dictionary)["s0"] = -5.0
	assert_ne(GameCommand.check(bad), "")


func test_access_needs_open_room_base_and_position() -> void:
	var s: GameSession = _session()
	var bet: Dictionary = GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0)])
	s.state.base.rooms.remove_at(s.state.base.rooms.find("casino"))
	assert_eq(s.apply(bet).reason, CasinoCommands.ROOM_CLOSED)
	s.state.base.rooms.append("casino")
	var p: PlayerState = s.state.player(s.state.host_player)
	p.x = 0.0
	p.z = 0.0
	assert_eq(s.apply(bet).reason, CasinoCommands.NOT_IN_ROOM)
	_stand_in_casino(s)
	assert_true(s.apply(bet).ok)
	p.move_to(PlayerState.world_loc("amazon"))
	assert_eq(s.apply(bet).reason, CasinoCommands.NOT_IN_BASE)


# --- Blackjack ------------------------------------------------------------------------------


func test_hand_values() -> void:
	# Karte = Rang + 13 * Farbe: 0 = Ass, 1 = 2, ..., 9 = 10, 10..12 = Bube, Dame, König.
	assert_eq(CasinoBlackjack.value([0, 12]), 21, "Ass + König")
	assert_true(CasinoBlackjack.is_blackjack([0, 12]))
	assert_eq(CasinoBlackjack.value([0, 0]), 12, "zwei Asse: 11 + 1")
	assert_eq(CasinoBlackjack.value([0, 5, 9]), 17, "Ass wird zu 1")
	assert_eq(CasinoBlackjack.value([9, 10, 5]), 26)
	assert_false(CasinoBlackjack.is_blackjack([0, 5, 4]), "21 mit drei Karten ist kein Blackjack")


func test_shuffle_is_deterministic_permutation() -> void:
	var r1: RandomNumberGenerator = RandomNumberGenerator.new()
	var r2: RandomNumberGenerator = RandomNumberGenerator.new()
	r1.seed = 99
	r2.seed = 99
	var d1: Array = CasinoBlackjack.shuffled(r1)
	assert_eq(d1, CasinoBlackjack.shuffled(r2))
	var sorted: Array = d1.duplicate()
	sorted.sort()
	assert_eq(sorted.size(), 52)
	var lo: int = sorted[0]
	var hi: int = sorted[51]
	assert_eq(lo, 0)
	assert_eq(hi, 51)


## Setzt eine feste Hand: Spielerkarten, Geberkarten, Rest des Stapels (gezogen wird von hinten).
func _rig(s: GameSession, stake: float, player: Array, dealer: Array, deck: Array) -> void:
	s.state.capital -= stake
	s.state.casino.bj = {
		"stake": stake,
		"player": player,
		"dealer": dealer,
		"deck": deck,
		"doubled": false,
		"done": false,
		"outcome": "",
		"returned": 0.0,
	}


func test_blackjack_deal_books_stake_and_blocks_second_hand() -> void:
	var s: GameSession = _session()
	var r: CommandResult = s.apply(GameCommand.casino_bj_deal(10000.0))
	assert_true(r.ok, r.reason)
	if not _b(r.data, "done"):
		assert_eq(s.state.capital, 1.0e7 - 10000.0)
		assert_eq(s.apply(GameCommand.casino_bj_deal(10000.0)).reason, CasinoCommands.HAND_ACTIVE)
	assert_eq((_a(r.data, "player") as Array).size(), 2)
	assert_eq((_a(r.data, "dealer") as Array).size(), 2)


func test_blackjack_stand_win_pays_one_to_one() -> void:
	var s: GameSession = _session()
	# Spieler 10 + 9 = 19; Geber 10 + 7 = 17 steht.
	_rig(s, 10000.0, [9, 8], [22, 19], [])
	var r: CommandResult = s.apply(GameCommand.make(GameCommand.CASINO_BJ_STAND))
	assert_true(r.ok, r.reason)
	assert_eq(_s(r.data, "outcome"), CasinoBlackjack.WIN)
	assert_eq(s.state.capital, 1.0e7 + 10000.0)


func test_dealer_stands_on_soft_17_and_draws_to_16() -> void:
	var c: DefsCasino.CasinoDef = defs.base.casino
	var st: CasinoState = CasinoState.new()
	# Geber Ass + 6 = weiche 17: steht. Spieler 18 gewinnt.
	st.bj = {"stake": 100.0, "player": [9, 7], "dealer": [0, 5], "deck": [1], "doubled": false}
	st.bj["done"] = false
	CasinoBlackjack.stand(st, c)
	assert_eq(_a(st.bj, "dealer").size(), 2, "weiche 17: keine Karte")
	assert_eq(_s(st.bj, "outcome"), CasinoBlackjack.WIN)
	# Geber 10 + 6 = 16: zieht (Rest 3 -> 19) und gewinnt gegen 18.
	st.bj = {"stake": 100.0, "player": [9, 7], "dealer": [9, 5], "deck": [2], "doubled": false}
	st.bj["done"] = false
	CasinoBlackjack.stand(st, c)
	assert_eq(_a(st.bj, "dealer").size(), 3)
	assert_eq(_s(st.bj, "outcome"), CasinoBlackjack.LOSE)


func test_blackjack_natural_pays_three_to_two_and_push() -> void:
	var s: GameSession = _session()
	# Spieler Ass + König, Geber 10 + 9: sofort Blackjack-Auszahlung bei deal ist nur über deal
	# prüfbar; hier der Kern mit fester Hand.
	var c: DefsCasino.CasinoDef = defs.base.casino
	var st: CasinoState = CasinoState.new()
	st.bj = {"stake": 10000.0, "player": [0, 12], "dealer": [9, 8], "deck": [], "doubled": false}
	st.bj["done"] = false
	CasinoBlackjack.stand(st, c)
	assert_eq(_s(st.bj, "outcome"), CasinoBlackjack.BLACKJACK)
	assert_eq(_f(st.bj, "returned"), 25000.0, "Einsatz plus 3:2")
	st.bj = {"stake": 10000.0, "player": [0, 12], "dealer": [13, 25], "deck": [], "doubled": false}
	st.bj["done"] = false
	CasinoBlackjack.stand(st, c)
	assert_eq(_s(st.bj, "outcome"), CasinoBlackjack.PUSH, "beide Blackjack")
	assert_eq(_f(st.bj, "returned"), 10000.0)
	assert_not_null(s)


func test_blackjack_hit_bust_loses_stake() -> void:
	var s: GameSession = _session()
	# Spieler 10 + 6 = 16, zieht 10 (Karte 9) -> 26.
	_rig(s, 10000.0, [9, 5], [8, 7], [9])
	var r: CommandResult = s.apply(GameCommand.make(GameCommand.CASINO_BJ_HIT))
	assert_true(r.ok, r.reason)
	assert_eq(_s(r.data, "outcome"), CasinoBlackjack.BUST)
	assert_eq(s.state.capital, 1.0e7 - 10000.0)
	assert_false(s.state.casino.hand_active())
	assert_eq(s.apply(GameCommand.make(GameCommand.CASINO_BJ_HIT)).reason, CasinoCommands.NO_HAND)


func test_blackjack_double_takes_one_card_and_doubles_stake() -> void:
	var s: GameSession = _session()
	# Spieler 5 + 6 = 11, Double zieht 10 -> 21; Geber 10 + 8 = 18 steht: Gewinn 2 x Einsatz.
	_rig(s, 10000.0, [4, 5], [9, 7], [9])
	var r: CommandResult = s.apply(GameCommand.make(GameCommand.CASINO_BJ_DOUBLE))
	assert_true(r.ok, r.reason)
	assert_eq(_s(r.data, "outcome"), CasinoBlackjack.WIN)
	assert_eq(_f(r.data, "stake"), 20000.0)
	assert_eq(s.state.capital, 1.0e7 + 20000.0)
	assert_eq(
		s.apply(GameCommand.make(GameCommand.CASINO_BJ_DOUBLE)).reason, CasinoCommands.NO_HAND
	)


func test_blackjack_double_needs_two_cards_and_money() -> void:
	var s: GameSession = _session()
	_rig(s, 10000.0, [1, 2, 3], [9, 7], [9])
	assert_eq(
		s.apply(GameCommand.make(GameCommand.CASINO_BJ_DOUBLE)).reason, CasinoCommands.NO_DOUBLE
	)
	var poor: GameSession = _session(0.0)
	_rig(poor, 10000.0, [4, 5], [9, 7], [9])
	poor.state.capital = 0.0
	assert_eq(
		poor.apply(GameCommand.make(GameCommand.CASINO_BJ_DOUBLE)).reason, CasinoCommands.TOO_POOR
	)


func test_blackjack_session_is_deterministic() -> void:
	var outcomes: Array[String] = []
	for _run: int in 2:
		var s: GameSession = _session()
		var trace: String = ""
		for i: int in 8:
			var r: CommandResult = s.apply(GameCommand.casino_bj_deal(1000.0))
			assert_true(r.ok, r.reason)
			while s.state.casino.hand_active():
				var v: int = CasinoBlackjack.value(s.state.casino.bj["player"] as Array)
				var t: String = GameCommand.CASINO_BJ_HIT if v < 15 else GameCommand.CASINO_BJ_STAND
				assert_true(s.apply(GameCommand.make(t)).ok)
			trace += "%s|%s;" % [s.state.casino.bj["outcome"], str(s.state.capital)]
		outcomes.append(trace)
	assert_eq(outcomes[0], outcomes[1])


# --- Spielstand -----------------------------------------------------------------------------


func test_save_roundtrip_keeps_rng_hand_and_counters() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.casino_bet_roulette([_bet("red", 0, 1000.0)])).ok)
	var deal: CommandResult = s.apply(GameCommand.casino_bj_deal(1000.0))
	assert_true(deal.ok)
	var text: String = SaveCodec.serialize(s.state, 1.0)
	var dec: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs)
	assert_true(dec.ok, dec.error)
	var a: CasinoState = s.state.casino
	var b: CasinoState = dec.state.casino
	assert_eq(b.spins, a.spins)
	assert_eq(b.hands, a.hands)
	assert_eq(b.history, a.history)
	assert_eq(b.bj_b("done"), a.bj_b("done"))
	assert_eq(b.bj_cards("player"), a.bj_cards("player"))
	assert_eq(b.rng.state, a.rng.state, "Zufall setzt an derselben Stelle fort")
	# Weiterspielen nach dem Laden ergibt dieselbe nächste Zahl.
	var next_a: int = CasinoRoulette.spin(a)
	var next_b: int = CasinoRoulette.spin(b)
	assert_eq(next_a, next_b)


func test_state_without_casino_block_loads_with_defaults() -> void:
	var s: CasinoState = CasinoState.from_dict({})
	assert_eq(s.spins, 0)
	assert_true(s.bj.is_empty())
	assert_false(s.hand_active())
	var broken: CasinoState = CasinoState.from_dict(
		{"bj": {"player": [99, 1], "dealer": [1, 2], "deck": []}, "history": [1, 99, "x"]}
	)
	assert_true(broken.bj.is_empty(), "kaputte Hand entfällt")
	assert_eq(broken.history, [1, 36] as Array[int])


func test_apply_events_and_offline_never_play() -> void:
	var s: GameSession = _session()
	var before: float = s.state.capital
	s.advance(600.0)
	assert_eq(s.state.casino.spins, 0)
	assert_eq(s.state.casino.hands, 0)
	assert_true(s.state.capital >= before, "ohne Befehl keine Wette")


# --- Hilfsfunktionen (Kern-Abdeckung) ----------------------------------------------------------


func test_helpers_agree_with_the_commands() -> void:
	var s: GameSession = _session()
	var c: DefsCasino.CasinoDef = defs.base.casino
	var p: PlayerState = s.state.player(s.state.host_player)
	assert_eq(CasinoCommands.access_problem(defs, s.state, p), "")
	assert_eq(CasinoCommands.stake_problem(c, s.state, c.min_bet), "")
	assert_eq(CasinoCommands.stake_problem(c, s.state, 1.0), CasinoCommands.BET_LOW)
	var bets: Array = [_bet("red", 0, 2000.0), _bet("number", 7, 1000.0)]
	var args: Dictionary = CasinoCommands.args_from_bets(bets)
	var back: Array = CasinoCommands.bets_from_cmd(GameCommand.make("x", args))
	assert_eq(back.size(), 2)
	var b0: Dictionary = bets[0]
	var b1: Dictionary = bets[1]
	assert_eq(CasinoRoulette.stake_of(b0), 2000.0)
	assert_eq(CasinoRoulette.arg_of(b1), 7)
	assert_eq(CasinoRoulette.staked(bets), 3000.0)
	assert_eq(CasinoRoulette.ratio(c, CasinoRoulette.NUMBER), 35)
	assert_eq(CasinoRoulette.ratio(c, CasinoRoulette.DOZEN), 2)
	assert_eq(CasinoRoulette.ratio(c, CasinoRoulette.RED), 1)


func test_layout_helpers_find_the_tables() -> void:
	var b: DefsBase.BaseDef = defs.base
	for id: String in [CasinoLayout.ROULETTE, CasinoLayout.BLACKJACK]:
		var r: Rect2 = CasinoLayout.table_rect(b, id)
		assert_true(CasinoLayout.room_rect(b).encloses(r), "Tisch %s im Raum" % id)
		assert_true(CasinoLayout.near_table(b, id, r.get_center()))
		assert_false(CasinoLayout.near_table(b, id, r.get_center() + Vector2(200.0, 0.0)))
	var door: DefsBase.DoorDef = RoomDoors.find(b, "door_b_casino")
	var d: Rect2 = RoomDoors.rect(door)
	assert_true(RoomDoors.near(b, door, d.get_center()))
	assert_false(RoomDoors.near(b, door, d.get_center() + Vector2(200.0, 0.0)))


func test_blackjack_helpers_and_pristine() -> void:
	var s: GameSession = _session()
	var c: DefsCasino.CasinoDef = defs.base.casino
	var st: CasinoState = s.state.casino
	assert_true(st.is_pristine())
	assert_eq(CasinoBlackjack.card_value(12), 10)
	CasinoBlackjack.deal(st, c, c.min_bet)
	assert_false(st.is_pristine())
	if CasinoBlackjack.can_double(st, c):
		CasinoBlackjack.double_down(st, c)
	assert_eq(st.bj_f("stake") >= 0.0, true)
	assert_false(GameCommand.casino_bj(GameCommand.CASINO_BJ_HIT).is_empty())
