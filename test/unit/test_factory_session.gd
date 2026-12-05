extends GutTest
## Fabrik F3 in der Partie (M5.9 Paket D): Werks-Befehle, 10-Hz-Takt, Erlös, Zulauf der Abholer
## an die Annahmen, Waren tragen und verkaufen, Speichern/Laden (W8), Offline (W12).

const T0: float = 1_795_000_000.0
## Feld im Betriebsgelände (immer Bauland; Welt-z = −y, Gelände ab z 46).
const CX: int = 60
const CZ: int = -38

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
	assert_true(defs.is_valid(), str(defs.errors))
	assert_true(FactoryPricing.f3(defs))
	assert_false(Factory.enabled(defs), "alter Werkspfad aus")
	assert_gt(defs.factory3.unlock_stage.size(), 20)
	assert_eq(defs.factory3.stage_of("lumber"), 1, "Tabelle nur noch für Bestandsschutz und Bot")
	var s: GameSession = _session()
	# Händlerpreis ist der Rohholzpreis mit Fremdvergabe (kein u_k).
	var raw: float = FactoryPricing.price_raw(defs, 1) * s.eco.modifiers(s.state).price_mult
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
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	assert_true(s.apply(GameCommand.teleport(at.x, at.y + 4.0, 0.0)).ok)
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


## Paket K1: Annahme → Säge → Lager → Verkaufsstelle ohne Heizwerk und ohne Lkw: das Geld kommt
## von selbst; Bretter, die der Spieler am Lager eingelegt hat, werden an der Verkaufsstelle sofort
## abgerechnet.
func test_sell_point_pays_without_plant_or_truck() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_eq(line.error, "")
	var dock: int = FactoryChain.add_sell_point(s, line.store)
	assert_gt(dock, 0, "Verkaufsstelle am Lager")
	assert_eq(s.state.works.map.count_type("power_wood"), 0, "kein Heizwerk")
	assert_eq(s.state.works.map.count_type("truck_station"), 0, "keine Verladestation")
	var c0: float = s.state.capital
	assert_eq(FactoryChain.feed(s, line.intake, 12), "")
	_run(s, 120.0)
	assert_gt(s.state.capital, c0, "Geld ohne Zutun")
	assert_eq(s.state.works.sim.store_count(dock), 0)
	assert_gt(
		s.state.works.sim.st_tot[s.state.works.sim.gcount + defs.factory3.item_index("planks")], 0
	)
	# Waren per Befehl an der Verkaufsstelle einlegen: sofort Geld.
	var host: PlayerState = s.state.host()
	host.goods = {"planks": [4, 4.0]}
	var part: FactoryMap.Part = s.state.works.map.part(dock)
	var c: Vector2i = FactoryMap.center_m(defs.factory3.part("sell_point"), part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	assert_true(s.apply(GameCommand.teleport(at.x, at.y + 3.0, 0.0)).ok)
	var before: float = s.state.capital
	assert_true(s.apply(GameCommand.factory_insert(dock, 1)).ok)
	assert_true(host.goods.is_empty())
	_run(s, 0.5)
	assert_gt(s.state.capital, before, "Einlage verkauft")


## Paket K1 (F5): Lieferung der Abholer und Handeinlage werden je Annahme gezählt (Karte, Meldung).
func test_intake_feed_counters_and_report() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var w: FactoryWorks = s.state.works
	assert_eq(w.fed_ago_s(line.intake), -1.0, "noch keine Lieferung")
	assert_eq(w.offer(30.0, 60.0), 1.0)
	assert_almost_eq(w.fed_per_min(line.intake), 30.0, 0.05)
	assert_gte(w.fed_ago_s(line.intake), 0.0)
	var fed: Dictionary[int, int] = w.take_unreported(5)
	assert_eq(fed.get(line.intake, 0) as int, 30, "Meldung mit der Menge")
	assert_true(w.take_unreported(5).is_empty(), "nur einmal gemeldet")
	assert_eq(FactoryChain.feed(s, line.intake, 4), "")
	assert_eq(w.fed_hand.get(line.intake, 0) as int, 4, "von Hand eingelegt")


## Fabrik-Umbau Paket B: Kaltstart ohne Anheizen und ohne Heizwerk (Handbetrieb 50 %); mit
## Heizwerk, das die Späne der Säge verbrennt, läuft die Säge ohne weiteren Handgriff doppelt so
## schnell.
func test_cold_start_without_ignite_and_double_speed_with_plant() -> void:
	var cold: GameSession = _session()
	var basic: FactoryChain.Line = FactoryChain.basic_line(cold, CX, CZ)
	assert_eq(basic.error, "")
	assert_eq(cold.state.works.map.count_type("power_wood"), 0, "kein Heizwerk")
	assert_eq(FactoryChain.feed(cold, basic.intake, 600), "", "Stämme von der Trage eingelegt")
	_run(cold, 60.0)
	assert_gte(cold.state.works.sim.store_count(basic.store), 2, "nach 60 s mindestens 2 Bretter")
	assert_ne(cold.state.works.sim.status_of(basic.saw), "no_power")
	var warm: GameSession = _session()
	var plant_line: FactoryChain.Line = FactoryChain.saw_line(warm, CX, CZ)
	assert_eq(plant_line.error, "")
	assert_eq(FactoryChain.feed(warm, plant_line.intake, 600), "")
	# Anlauf: das Heizwerk braucht die ersten Späne; danach läuft die Säge mit Strom.
	_run(warm, 40.0)
	var before: int = warm.state.works.sim.store_count(plant_line.store)
	_run(warm, 20.0)
	var fast: int = warm.state.works.sim.store_count(plant_line.store) - before
	var cold2: GameSession = _session()
	var basic2: FactoryChain.Line = FactoryChain.basic_line(cold2, CX, CZ)
	FactoryChain.feed(cold2, basic2.intake, 600)
	_run(cold2, 40.0)
	var before2: int = cold2.state.works.sim.store_count(basic2.store)
	_run(cold2, 20.0)
	var slow: int = cold2.state.works.sim.store_count(basic2.store) - before2
	assert_gt(slow, 0)
	assert_gt(float(fast), float(slow) * 1.7, "mit Heizwerk und Spänen etwa doppelt so schnell")
	assert_lt(float(fast), float(slow) * 2.3)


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
	assert_eq(
		s.apply(GameCommand.f3_place("truck_station", CX - 2, CZ + 12)).reason,
		FactoryMap.LOCKED,
		"ohne Knoten Lieferwagen gesperrt"
	)
	assert_true(s.apply(GameCommand.buy_node("trucks")).ok, "Knoten Lieferwagen")
	var st: int = FactoryChain.place(s, "truck_station", CX - 2, CZ + 12)
	assert_gt(st, 0, "Verladestation (Knoten Lieferwagen)")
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
	# Beide Annahmen brauchen einen Abnehmer (Lager mit Platz), sonst nehmen sie nichts an.
	var a: int = FactoryChain.basic_line(s, CX, CZ).intake
	var b: int = FactoryChain.basic_line(s, CX + 10, CZ).intake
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
		# Mit Lager hinter der Annahme: nur eine Annahme mit Abnehmer nimmt an.
		assert_gt(FactoryChain.basic_line(s, CX, CZ).intake, 0)
	return s


func test_hauler_delivery_goes_to_intake_then_overflows_to_trader() -> void:
	var with_works: GameSession = _hauler_state(true)
	var without: GameSession = _hauler_state(false)
	_run(with_works, 60.0, 0.5)
	_run(without, 60.0, 0.5)
	var w: FactoryWorks = with_works.state.works
	assert_gte(w.fed_ago_s(w.intake_ids()[0]), 0.0, "Abholer haben an die Annahme geliefert")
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


# --- Freischaltung über den Pfad „Fabrik“ ----------------------------------------------------


func test_gate_follows_fabrik_nodes_not_the_stage() -> void:
	var s: GameSession = _session()
	assert_eq(FactoryUnlocks.of(defs, s.state), PackedStringArray(["lumber"]), "nur die Linie")
	assert_eq(s.apply(GameCommand.f3_place("truck_station", CX, CZ)).reason, FactoryMap.LOCKED)
	assert_eq(
		s.apply(GameCommand.f3_place("sawmill", CX, CZ + 6, 0, "saw_round")).reason,
		FactoryMap.LOCKED,
		"Rezept der zweiten Linie"
	)
	# Chipper hängt am Knoten Palmöl (Linie 3), nicht mehr an Stufe 1.
	assert_eq(s.apply(GameCommand.f3_place("chipper", CX, CZ)).reason, FactoryMap.LOCKED)
	assert_false(s.apply(GameCommand.buy_node("chipper")).ok, "Vorgänger Palmöl fehlt")
	s.state.refinement_level = 3
	assert_true(s.apply(GameCommand.buy_node("chipper")).ok)
	assert_true(s.apply(GameCommand.f3_place("chipper", CX, CZ)).ok)
	var ctx: FactoryPlanContext = FactoryUnlocks.plan_context(defs, s.state)
	assert_false(ctx.all_unlocked)
	assert_true(ctx.is_unlocked("chipper"))
	assert_true(ctx.is_unlocked("palmoil"))
	assert_false(ctx.is_unlocked("belt_mk2"))
	assert_eq(FactoryUnlocks.best_belt_mk(defs, s.state), 1)
	assert_true(s.apply(GameCommand.buy_node("belt_mk2")).ok)
	assert_eq(FactoryUnlocks.best_belt_mk(defs, s.state), 2)
	# Ohne Knoten Etagenbau: nur Ebene 1; Band ohne Stufenangabe nimmt die höchste freie.
	assert_eq(FactoryUnlocks.max_level(defs, s.state), 1)
	var r: CommandResult = s.apply(GameCommand.f3_belt(CX + 6, CZ + 8, CX + 9, CZ + 8))
	assert_true(r.ok, str(r.reason))
	assert_eq(s.state.works.map.part_at(CX + 6, CZ + 8).mk, 2)


func test_old_saves_get_the_nodes_of_their_stage() -> void:
	var s: GameSession = _session()
	s.state.refinement_level = 3
	var d: Dictionary = s.state.to_dict()
	d["version"] = 7
	(d["progress"] as Dictionary).erase("fab_grant")
	var r: SaveCodec.DecodeResult = SaveCodec.decode(d, defs, T0)
	assert_true(r.ok)
	assert_true(r.migrated)
	var open: PackedStringArray = FactoryUnlocks.of(defs, r.state)
	for id: String in ["trucks", "foundation", "belt_mk2", "belt_mk3", "storage_l", "chipper"]:
		assert_true(open.has(id), id)
	assert_false(open.has("belt_mk4"), "Stufe 5")
	assert_false(open.has("blueprints"), "nie freigegeben")
	assert_false(r.state.progress.fab_grant, "Marke erledigt")
	# Wieder speichern und laden: nichts kommt dazu, der Hash bleibt.
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(
		SaveCodec.serialize(r.state, T0), defs, T0
	)
	assert_eq(back.state.digest(), r.state.digest())
	# Ein neues Spiel auf Stufe 3 bekommt nichts geschenkt.
	var fresh: SaveCodec.DecodeResult = SaveCodec.deserialize(
		SaveCodec.serialize(s.state, T0), defs, T0
	)
	assert_eq(
		FactoryUnlocks.of(defs, fresh.state), PackedStringArray(["lumber", "tropical", "palmoil"])
	)


# --- Bau-Modus: Rampen, Lifte, Brücken, Reihen, Blaupausen, Undo ------------------------------


func _sig(w: FactoryWorks) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: FactoryMap.Part in w.map.parts_sorted():
		var row: Array = p.to_array()
		row.remove_at(0)
		out.append(str(row))
	out.sort()
	return out


func _types(w: FactoryWorks) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: FactoryMap.Part in w.map.parts_sorted():
		out.append(p.type)
	return out


func test_ramp_lift_bridge_by_command_and_exact_undo() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	# Zwei Platten auf Ebene 1, Rampe vom Boden hinauf.
	assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ + 4, 0, "", 1, 1)).ok)
	assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ + 6, 0, "", 1, 1)).ok)
	var base_sig: PackedStringArray = _sig(w)
	var cap: float = s.state.capital
	var up: CommandResult = s.apply(GameCommand.f3_belt(CX, CZ, CX, CZ + 6, 0, 1, 0, -1, -1, 1))
	assert_true(up.ok, str(up.reason))
	assert_true(_types(w).has("belt_ramp"), "Rampe")
	assert_almost_eq(cap - s.state.capital, up.data["spent"] as float, 1e-9)
	assert_gt(up.data["placed"] as int, 3)
	# Undo: Teile und Geld exakt wie vorher.
	var undo: CommandResult = s.apply(GameCommand.factory_undo())
	assert_true(undo.ok, str(undo.reason))
	assert_eq(_sig(w), base_sig, "Teile wie vorher")
	assert_almost_eq(s.state.capital, cap, 1e-9, "Geld wie vorher")
	assert_eq(s.apply(GameCommand.factory_undo(5)).data["undone"] as int, 2, "zwei Platten")
	assert_eq(w.map.count(), 0)
	assert_eq(s.apply(GameCommand.factory_undo()).reason, FactoryWorks.NOTHING)
	# Lift: Platten auf Ebene 1 und 2 (Etagenbau fehlt: Ebene 2 gesperrt, bis der Knoten da ist).
	for z: int in [0, 2]:
		assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ + z, 0, "", 1, 1)).ok)
	assert_eq(
		s.apply(GameCommand.f3_place("foundation", CX, CZ + 2, 0, "", 1, 2)).reason,
		FactoryMap.LOCKED,
		"Etagenbau fehlt"
	)
	s.state.capital = 1.0e7
	assert_true(s.apply(GameCommand.buy_node("floors")).ok)
	assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ + 2, 0, "", 1, 2)).ok)
	var lift: CommandResult = s.apply(GameCommand.f3_belt(CX, CZ, CX, CZ + 3, 0, 1, 1, -1, -1, 2))
	assert_true(lift.ok, str(lift.reason))
	assert_true(_types(w).has("belt_lift"), "Lift")
	# Brücke: ein Band quer über ein bestehendes.
	var column: CommandResult = s.apply(GameCommand.f3_belt(CX + 15, CZ, CX + 15, CZ + 4, 0, 1))
	assert_true(column.ok, str(column.reason))
	var before: int = w.map.count()
	var cross: CommandResult = s.apply(GameCommand.f3_belt(CX + 10, CZ + 2, CX + 20, CZ + 2, 0, 1))
	assert_true(cross.ok, str(cross.reason))
	assert_true(_types(w).has("bridge"), "Brücke")
	assert_gt(w.map.count(), before)
	var sig_cross: PackedStringArray = _sig(w)
	assert_true(s.apply(GameCommand.factory_undo()).ok)
	assert_eq(w.map.count(), before, "Brücke zurück: gekreuztes Band wieder da")
	assert_ne(_sig(w), sig_cross)


func test_row_and_blueprint_by_command() -> void:
	var s: GameSession = _session()
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var row: CommandResult = s.apply(GameCommand.f3_row("storage_s", CX, CZ, 0, 0, 4, 0))
	assert_true(row.ok, str(row.reason))
	assert_eq(w.map.count_type("storage_s"), 4)
	assert_eq((row.data["ids"] as Array).size(), 4)
	assert_true(s.apply(GameCommand.factory_undo()).ok)
	assert_eq(w.map.count(), 0)
	# Blaupausen brauchen den Knoten im Pfad „Fabrik“ (Vorgänger Tropenholz).
	assert_eq(
		s.apply(GameCommand.blueprint_save(CX, CZ, CX + 4, CZ + 6, 0, 0, "Straße")).reason,
		FactoryMap.LOCKED
	)
	s.state.refinement_level = 2
	assert_true(s.apply(GameCommand.buy_node("blueprints")).ok)
	var ids: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	assert_eq(ids.error, "")
	var n: int = w.map.count()
	var save: CommandResult = s.apply(
		GameCommand.blueprint_save(CX - 4, CZ - 4, CX + 27, CZ + 27, 0, 3, "Sägestraße")
	)
	assert_true(save.ok, str(save.reason))
	var book: FactoryBlueprint = w.book.get_slot(3)
	assert_not_null(book)
	assert_eq(book.rows.size(), n)
	assert_eq(
		s.apply(GameCommand.blueprint_paste(40, CX, CZ, 0, 0)).reason, FactoryBlueprint.BAD_SLOT
	)
	# Ein Stück weiter einsetzen (die zweite Annahme kostet, die erste war gratis).
	var cap: float = s.state.capital
	var paste: CommandResult = s.apply(GameCommand.blueprint_paste(3, CX, CZ - 34, 0, 0))
	assert_true(paste.ok, str(paste.reason))
	assert_eq(w.map.count(), 2 * n)
	assert_almost_eq(cap - s.state.capital, paste.data["spent"] as float, 1e-9)
	# Ganz oder gar nicht: zu wenig Geld ändert nichts.
	s.state.capital = 1.0
	var sig: PackedStringArray = _sig(w)
	var poor: CommandResult = s.apply(GameCommand.blueprint_paste(3, CX + 30, CZ, 0, 0))
	assert_eq(poor.reason, FactoryMap.TOO_EXPENSIVE)
	assert_eq(_sig(w), sig)
	# Speichern und Laden: Buch und Werk gleich, gleicher Hash.
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(
		SaveCodec.serialize(s.state, T0), defs, T0
	)
	assert_true(back.ok)
	assert_eq(back.state.digest(), s.state.digest())
	var again: FactoryBlueprint = back.state.works.book.get_slot(3)
	assert_not_null(again)
	assert_eq(again.rows, book.rows)
	assert_eq(again.bp_name, "Sägestraße")
	assert_null(back.state.works.book.get_slot(0))


func test_demolition_moves_contents_to_nearest_storage_or_writes_off() -> void:
	var s: GameSession = _session()
	var a: int = FactoryChain.place(s, "storage_s", CX, CZ)
	var b: int = FactoryChain.place(s, "storage_s", CX + 8, CZ)
	assert_gt(a, 0)
	assert_gt(b, 0)
	var w: FactoryWorks = s.state.works
	assert_eq(w.sim.store_add(a, "planks", 6, 100), 6)
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.f3_remove(a))
	assert_true(r.ok, str(r.reason))
	assert_eq(r.data["moved"] as int, 6, "ins nächste Lager")
	assert_eq(r.data["written_off"] as int, 0)
	assert_eq(w.sim.store_count(b), 6)
	assert_gt(s.state.capital, cap, "Erstattung")
	# Das letzte Lager: der Inhalt wird abgeschrieben, Ticker-Ereignis folgt.
	assert_true(w.sim.store_add(b, "planks", 0, 100) == 0)
	var events: Array[Array] = SessionFactory.command(
		s, GameCommand.FACTORY_REMOVE, GameCommand.f3_remove(b), s.state.host(), CommandResult.new()
	)
	assert_eq(w.map.count_type("storage_s"), 0)
	var seen: bool = false
	for e: Array in events:
		if (e[1] as Dictionary).get("what", "") == SessionFactory.WRITEOFF:
			seen = true
			assert_eq((e[1] as Dictionary)["qty"] as int, 6)
	assert_true(seen, "Bestandsbereinigung gemeldet")
