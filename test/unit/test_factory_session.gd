extends GutTest
## Fabrik F3 in der Partie (M5.9 Paket D): Werks-Befehle, 10-Hz-Takt, Erlös, Zulauf der Abholer
## an die Annahmen, Waren tragen und verkaufen, Speichern/Laden (W8), Offline (W12).

const T0: float = 1_795_000_000.0
## Feld im Betriebsgelände (immer Bauland).
const CX: int = 60
const CZ: int = -20

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(p_seed: int = 5, capital: float = 1.0e6) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(defs, st, p_seed)


func _line(s: GameSession, dx: int = 0) -> FactoryChain.Line:
	var ids: FactoryChain.Line = FactoryChain.saw_line(s, CX + dx, CZ)
	assert_eq(ids.error, "", "Säge-Zeile gebaut")
	assert_eq(FactoryChain.ignite(s, ids.plant), "", "Heizwerk angeheizt")
	return ids


func _run(s: GameSession, seconds: float, step: float = 0.1) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(step)
		t += step


# --- Daten und Schalter --------------------------------------------------------------------


func test_f3_is_default_and_old_path_is_off() -> void:
	assert_true(Factory.f3(defs))
	assert_false(Factory.enabled(defs), "alter Werkspfad aus")
	assert_gt(defs.factory3.unlock_stage.size(), 20)
	assert_eq(defs.factory3.stage_of("lumber"), 1)
	var s: GameSession = _session()
	# Händlerpreis ist der Rohholzpreis mit Fremdvergabe (kein u_k).
	var raw: float = Factory.price_raw(defs, 1) * s.eco.modifiers(s.state).price_mult
	assert_almost_eq(s.eco.price_per_tree(s.state), raw, 1e-12)


# --- Befehle -------------------------------------------------------------------------------


func test_place_pays_and_remove_refunds() -> void:
	var s: GameSession = _session()
	var before: float = s.state.capital
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	assert_not_null(w)
	assert_eq(w.map.count_type("intake"), 1)
	var paid: float = before - s.state.capital
	assert_gt(paid, 56.0, "Säge, Lager und Kraftwerk kosten Geld")
	assert_almost_eq(w.spent, paid, 1e-9)
	assert_almost_eq(w.next_price("intake"), 250.0, 1e-9, "zweite Annahme (erste gratis)")
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.f3_remove(ids.saw))
	assert_true(r.ok)
	assert_almost_eq(s.state.capital - cap, 56.0, 1e-9, "Erstattung = zuletzt gezahlter Preis")
	assert_null(w.map.part(ids.saw))
	assert_false(s.apply(GameCommand.f3_remove(ids.saw)).ok, "zweimal abreißen geht nicht")


func test_rejects_locked_occupied_land_and_money() -> void:
	var s: GameSession = _session()
	var r: CommandResult = s.apply(GameCommand.f3_place("debarker", CX, CZ))
	assert_eq(r.reason, FactoryMap.LOCKED, "Entrinder erst ab Stufe 2")
	assert_true(s.apply(GameCommand.f3_place("storage_s", CX, CZ)).ok)
	assert_eq(
		s.apply(GameCommand.f3_place("storage_s", CX, CZ)).reason, FactoryMap.OCCUPIED, "belegt"
	)
	# Im dichten Wald (weit vom Betriebsgelände) ist kein Bauland.
	assert_eq(
		s.apply(GameCommand.f3_place("storage_s", -200, 120)).reason, FactoryMap.NO_LAND, "Wald"
	)
	var poor: GameSession = _session(5, 3.0)
	assert_eq(
		poor.apply(GameCommand.f3_place("sawmill", CX, CZ)).reason,
		FactoryMap.TOO_EXPENSIVE,
		"zu teuer"
	)
	assert_eq(poor.state.works.map.count(), 0, "nichts gebaut")
	assert_true(poor.state.works.is_empty(), "leeres Werk steht nicht im Spielstand")
	assert_false(poor.state.to_dict().has("maps"))


func test_belt_is_all_or_nothing_and_config_changes_recipe() -> void:
	var s: GameSession = _session()
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.f3_belt(CX, CZ, CX + 6, CZ + 3, 0, 1))
	assert_true(r.ok, str(r.reason))
	assert_eq(s.state.works.map.count(), 10, "L-Pfad: 7 + 3 Felder")
	assert_almost_eq(cap - s.state.capital, 10 * 0.25, 1e-9, "Band 0,25 $ je Feld (Geldskala)")
	# Ein Pfad quer über belegte Felder wird ganz abgelehnt.
	var n: int = s.state.works.map.count()
	var bad: CommandResult = s.apply(GameCommand.f3_belt(CX + 3, CZ - 2, CX + 3, CZ + 2, 0, 1))
	assert_false(bad.ok)
	assert_eq(s.state.works.map.count(), n, "nichts gesetzt")
	var saw: int = FactoryChain.place(s, "sawmill", CX + 20, CZ + 10)
	assert_gt(saw, 0)
	assert_false(s.apply(GameCommand.f3_config(saw, "debark")).ok, "Rezept gesperrt")
	assert_eq(s.apply(GameCommand.f3_config(saw, "saw")).reason, FactoryWorks.NOTHING)
	assert_true(s.apply(GameCommand.f3_config(saw, "", 150)).ok, "Schicht 150 %")
	assert_eq(s.state.works.map.part(saw).shift, 150)


# --- Takt, Erlös, Waren ---------------------------------------------------------------------


func test_chain_runs_and_player_sells_boards() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	assert_eq(w.offer(120.0, 120.0 * 2.0), 1.0, "Annahme nimmt zehn Lose")
	_run(s, 40.0)
	assert_gt(w.sim.store_count(ids.store), 4, "Bretter im Lager")
	assert_true(s.state.works.sim.tick_no >= 300)
	# Waren holen (am Lager), beim Händler verkaufen.
	var store: FactoryMap.Part = w.map.part(ids.store)
	var c: Vector2i = FactoryMap.center_m(defs.factory3.part("storage_s"), store)
	assert_true(s.apply(GameCommand.teleport(float(c.x), float(c.y) - 4.0, 0.0)).ok)
	var tk: CommandResult = s.apply(GameCommand.factory_take(ids.store, "planks", 5))
	assert_true(tk.ok, str(tk.reason))
	assert_eq(tk.data["qty"] as int, 3, "Trage fasst 3")
	assert_eq(FactoryCarry.count(s.state.host()), 3)
	assert_false(s.apply(GameCommand.shop_sell()).ok, "fern vom Händler")
	var shop: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.teleport(shop.x, shop.y, 0.0)).ok)
	var cap: float = s.state.capital
	var sold: CommandResult = s.apply(GameCommand.shop_sell())
	assert_true(sold.ok, str(sold.reason))
	assert_gt(s.state.capital, cap, "Kapital steigt")
	assert_eq(FactoryCarry.count(s.state.host()), 0)
	# Wert: 3 Bretter à V 1,4 × B(Etikett) × Geld je P₀-Einheit.
	var per: float = FactoryWorks.money_per_unit(defs, 1.0)
	assert_gt(sold.data["earned"] as float, 3.0 * 1.4 * per * 0.9)


func test_market_station_sells_by_event() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	w.sim.set_market(ids.store, "trader")
	w.offer(12.0, 12.0)
	var cap: float = s.state.capital
	var events: int = 0
	var t: float = 0.0
	while t < 20.0:
		var r: GameSession.AdvanceResult = s.advance(0.1)
		for e: Dictionary in r.events:
			if GameEvent.type_of(e) == GameEvent.FACTORY and GameEvent.text(e, "what") == "sale":
				events += 1
		t += 0.1
	assert_gt(s.state.capital, cap, "Verkaufsereignis bucht Erlös")
	assert_gt(events, 0)
	assert_almost_eq(s.state.total_earned, s.state.capital - cap, 1e-6)


func test_truck_route_pays_on_arrival() -> void:
	var s: GameSession = _session()
	_line(s)
	var w: FactoryWorks = s.state.works
	# Verladestation hinter das Lager hängen: Lager.out_main → Station.in.
	var st: int = FactoryChain.place(s, "truck_station", CX - 2, CZ + 12)
	assert_gt(st, 0, "Verladestation (ab Bauholz)")
	var ids: FactoryChain.Line = FactoryChain.Line.new()
	ids.store = w.map.part_at(CX, CZ + 4).id
	assert_eq(FactoryChain.link(s, ids.store, "out_main", st, "in"), "", "Lager → Station")
	assert_eq(
		s.apply(GameCommand.station_route(st, "harbor", 1)).reason, FactoryLogistics.ROUTE_NO_MARKET
	)
	var r: CommandResult = s.apply(GameCommand.station_route(st, "trader", 1))
	assert_true(r.ok, str(r.reason))
	assert_eq(w.van_count(), 1)
	assert_gt(w.spent, 0.0)
	w.offer(240.0, 240.0)
	var cap: float = s.state.capital
	_run(s, 120.0, 0.5)
	assert_gt(s.state.capital, cap, "Lieferwagen zahlt bei Ankunft")
	assert_gt(w.vans[0].trips, 0)


# --- Zulauf --------------------------------------------------------------------------------


func test_offer_is_proportional_to_free_room_and_exact() -> void:
	var s: GameSession = _session()
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	assert_false(w.active())
	assert_eq(w.offer(10.0, 10.0), 0.0, "ohne Annahme nichts")
	var a: int = FactoryChain.place(s, "intake", CX, CZ)
	var b: int = FactoryChain.place(s, "intake", CX + 10, CZ)
	assert_true(w.active())
	# Annahme a fast voll: 199 Lose.
	w.sim.intake_offer(a, 199 * 12000, 199 * 12 * 100)
	var fa: int = w.sim.intake_free(a)
	var fb: int = w.sim.intake_free(b)
	assert_eq(fa, 12000)
	assert_eq(fb, 200 * 12000)
	var acc: float = w.offer(100.0, 100.0)
	assert_eq(acc, 1.0)
	assert_eq(w.sim.intake_free(a), fa - roundi(100000.0 * float(fa) / float(fa + fb)))
	# Mehr als Platz: der Rest bleibt draußen.
	var rest: float = w.offer(1.0e6, 1.0e6)
	var left: int = w.sim.intake_free(a) + w.sim.intake_free(b)
	assert_eq(left, 0, "alles voll")
	assert_lt(rest, 0.01)
	assert_eq(w.offer(5.0, 5.0), 0.0, "voll: alles an den Händler")


func _hauler_state(extra_intake: bool) -> GameSession:
	var s: GameSession = _session(9, 1.0e4)
	s.state.bought["p1"] = 20
	s.state.progress.piles.crews = {"carrier": 40}
	if extra_intake:
		assert_gt(FactoryChain.place(s, "intake", CX, CZ), 0)
	return s


func test_hauler_delivery_goes_to_intake_then_overflows_to_trader() -> void:
	var with_works: GameSession = _hauler_state(true)
	var without: GameSession = _hauler_state(false)
	_run(with_works, 60.0, 0.5)
	_run(without, 60.0, 0.5)
	var w: FactoryWorks = with_works.state.works
	var lots: int = w.sim.part_contents(w.intake_ids()[0]).get("log", 0) as int
	assert_gt(lots, 0, "Lose in der Annahme")
	assert_lt(
		with_works.state.total_earned, without.state.total_earned, "Stämme zahlen nicht sofort"
	)
	# Der Überlauf geht als Rohholz an den Händler: füllen wir die Annahme, zahlt es wieder.
	w.sim.intake_offer(w.intake_ids()[0], 200 * 12000, 0)
	var before: float = with_works.state.total_earned
	_run(with_works, 30.0, 0.5)
	assert_gt(with_works.state.total_earned, before, "voll: Rohholz an den Händler")


func test_without_works_the_haul_path_is_bit_identical() -> void:
	# Kein Werk, leeres Werk, Werk ohne Annahme: derselbe Verlauf wie vor Paket D.
	var a: GameSession = _hauler_state(false)
	var b: GameSession = _hauler_state(false)
	FactoryWorks.ensure(defs, b.state)
	var c: GameSession = _hauler_state(false)
	FactoryChain.place(c, "storage_s", CX, CZ)
	for i: int in 400:
		a.advance(0.3)
		b.advance(0.3)
		c.advance(0.3)
	assert_eq(a.state.capital, b.state.capital)
	assert_eq(a.state.total_earned, b.state.total_earned)
	assert_eq(a.state.capital, c.state.capital + c.state.works.spent)
	assert_eq(a.state.progress.piles.backlog_st, c.state.progress.piles.backlog_st)


# --- Spielstand ----------------------------------------------------------------------------


func test_block_roundtrip_and_digest_stable_without_works() -> void:
	var plain: GameState = GameState.new_game(defs)
	assert_false(plain.to_dict().has("maps"), "ohne Werk kein Block")
	var s: GameSession = _session()
	_line(s)
	s.state.works.offer(36.0, 36.0)
	_run(s, 10.0)
	var d: Dictionary = s.state.to_dict()
	assert_true(d.has("maps"))
	var text: String = SaveCodec.serialize(s.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(back.ok)
	assert_eq(back.state.digest(), s.state.digest(), "Laden: gleicher Digest")
	assert_eq(back.state.works.sim.digest(), s.state.works.sim.digest())


func test_save_midway_then_continue_gives_same_digest_twice() -> void:
	var digests: PackedStringArray = []
	for _round: int in 2:
		var a: GameSession = _session(11)
		var ids: FactoryChain.Line = _line(a)
		a.state.works.offer(120.0, 120.0 * 3.0)
		_run(a, 15.0)
		var text: String = SaveCodec.serialize(a.state, T0)
		var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
		var b: GameSession = GameSession.new(defs, back.state, 11)
		b.state.last_saved_unix = T0
		_run(a, 20.0)
		_run(b, 20.0)
		assert_eq(
			a.state.digest(), b.state.digest(), "gespeichert und weitergelaufen = durchgelaufen"
		)
		assert_gt(a.state.works.sim.store_count(ids.store), 0)
		digests.append(a.state.digest())
	assert_eq(digests[0], digests[1], "zweimal gleich")


func test_offline_works_stand_still_but_intake_fills() -> void:
	var s: GameSession = _hauler_state(true)
	var w: FactoryWorks = s.state.works
	_run(s, 20.0, 0.5)
	var tick: int = w.sim.tick_no
	var before: int = w.sim.part_contents(w.intake_ids()[0]).get("log", 0)
	var off: GameSession.AdvanceResult = s.advance(0.0, 1.0, 3600.0)
	assert_not_null(off.offline)
	assert_eq(w.sim.tick_no, tick + 600, "nur die ersten 60 s laufen live, der Rest ist offline")
	var after: int = w.sim.part_contents(w.intake_ids()[0]).get("log", 0)
	assert_gt(after, before, "Abholer liefern offline weiter an die Annahme")
	assert_lte(after, 200)
