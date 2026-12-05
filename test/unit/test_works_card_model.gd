extends GutTest
## Werks-Karte (Fabrik-Umbau Paket B, [WorksCardModel]): braucht/liefert, Eingang, Stillstandsgrund
## mit Anweisung, Puffer, Handbetrieb.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e5
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(defs, st, 5)


func _run(s: GameSession, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(0.5)
		t += 0.5


func _card(s: GameSession, id: int) -> WorksCardModel:
	return WorksCardModel.build(s, s.state.works, id, null)


func test_machine_spec_lists_needs_and_makes_per_minute() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var c: WorksCardModel = _card(s, line.saw)
	assert_eq(c.spec_in.size(), 1)
	assert_eq(c.spec_in[0].good, "log")
	assert_almost_eq(c.spec_in[0].soll, 30.0, 1e-6, "Zyklus 2 s: 30 Stämme/min")
	var goods: PackedStringArray = []
	for r: WorksCardModel.Rate in c.spec_out:
		goods.append(r.good)
	assert_true(goods.has("planks") and goods.has("chips"), "Brett und Späne")
	assert_eq(c.hand_pct, 50)
	assert_eq(c.inputs.size(), 1, "Eingangs-Zeile")


func test_hand_mode_is_named_instead_of_no_power() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	FactoryChain.feed(s, line.intake, 24)
	_run(s, 3.0)
	var c: WorksCardModel = _card(s, line.saw)
	assert_true(c.off_grid)
	assert_ne(c.status, "no_power")
	assert_eq(c.why_key, "CARD_WHY_HAND")
	assert_eq(c.why_args, [50])


func test_waiting_for_logs_points_at_the_intake() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	_run(s, 2.0)
	var c: WorksCardModel = _card(s, line.saw)
	assert_eq(c.status, "missing")
	assert_eq(c.why_key, "CARD_WHY_INTAKE_EMPTY", "Annahme leer: Stämme einlegen")
	var lone: int = FactoryChain.place(s, "sawmill", CX + 12, CZ + 12, 0, "saw")
	_run(s, 2.0)
	c = _card(s, lone)
	assert_eq(c.why_key, "CARD_WHY_NO_INPUT", "kein Band am Eingang")


func test_jam_without_store_says_connect_a_store() -> void:
	var s: GameSession = _session()
	var intake: int = FactoryChain.place(s, "intake", CX, CZ)
	var saw: int = FactoryChain.place(s, "sawmill", CX, CZ + 2, 0, "saw")
	FactoryChain.feed(s, intake, 120)
	_run(s, 80.0)
	var c: WorksCardModel = _card(s, saw)
	assert_eq(c.status, "out_full")
	assert_eq(c.why_key, "CARD_WHY_OUT_OPEN", "Lager anschließen")
	# Mit Lager: Grund ändert sich, sobald ein Band am Ausgang hängt und trotzdem voll ist.
	var store: int = FactoryChain.place(s, "storage_s", CX, CZ + 4)
	assert_gt(store, 0)
	_run(s, 4.0)
	assert_ne(_card(s, saw).why_key, "CARD_WHY_OUT_OPEN")


func test_zero_percent_machine_names_the_plant_radius() -> void:
	var s: GameSession = _session()
	s.state.upgrades["chipper"] = true
	var chip: int = FactoryChain.place(s, "chipper", CX, CZ, 0, "chip")
	assert_gt(chip, 0, "Hacker gesetzt")
	var intake: int = FactoryChain.place(s, "intake", CX, CZ - 2)
	FactoryChain.link(s, intake, "out_main", chip, "in")
	FactoryChain.feed(s, intake, 24)
	_run(s, 6.0)
	var c: WorksCardModel = _card(s, chip)
	assert_eq(c.hand_pct, 0)
	assert_eq(c.status, "no_power")
	assert_eq(c.why_key, "CARD_WHY_NO_POWER")
	assert_eq(c.why_args, [defs.factory3.part("power_wood").radius_m])


func test_intake_and_storage_show_buffer_and_io() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var ci: WorksCardModel = _card(s, line.intake)
	assert_eq(ci.io_key, "CARD_IO_INTAKE")
	assert_eq(ci.buffer_cap, defs.factory3.part("intake").buffer)
	var cs: WorksCardModel = _card(s, line.store)
	assert_eq(cs.io_key, "CARD_IO_STORAGE")
	assert_gt(cs.buffer_cap, 0)
	assert_eq(cs.buffer_used, 0)
	var lone: int = FactoryChain.place(s, "intake", CX + 12, CZ + 12)
	assert_eq(_card(s, lone).why_key, "CARD_WHY_INTAKE_OPEN", "Ausgang nicht verbunden")


func test_card_fields_reset_between_parts() -> void:
	assert_true(GameManager.start_new(false))
	GameManager.defs.base.enforce_rooms = false
	var s: GameSession = GameManager.session
	s.state.capital = 1.0e5
	s.state.refinement_level = 1
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_eq(line.error, "")
	FactoryChain.feed(s, line.intake, 24)
	_run(s, 3.0)
	var card: WorksCard = WorksCard.new()
	add_child_autofree(card)
	assert_true(card.open(line.saw))
	assert_ne(card.status_text, "", "Sägewerk: Status")
	assert_ne(card.why_text, "", "Sägewerk: Handbetrieb benannt")
	assert_ne(card.spec_text, "", "braucht/liefert")
	card.close()
	assert_true(card.open(line.store))
	assert_eq(card.status_text, "", "Lager erbt den Status des Sägewerks nicht")
	assert_eq(card.rates_text, "")
	assert_eq(card.why_text, "")
	card.close()
	GameManager.stop()


## Paket K1 (F5): Karte der Annahme erklärt den Zulauf: ohne Abholer der Hinweis „selbst tragen“,
## mit Abholern Rate und Zeitpunkt der letzten Lieferung, dazu die Handeinlage.
func test_intake_card_explains_the_feed() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var c: WorksCardModel = _card(s, line.intake)
	assert_eq(c.feed_lines.size(), 1)
	assert_eq(str(c.feed_lines[0][0]), "CARD_FEED_NO_HAULERS", "ohne Abholer: selbst tragen")
	assert_eq(FactoryChain.feed(s, line.intake, 3), "")
	c = _card(s, line.intake)
	var keys: PackedStringArray = []
	for ln: Array in c.feed_lines:
		keys.append(ln[0] as String)
	assert_true(keys.has("CARD_FEED_HAND"), "von Hand eingelegt")
	s.state.progress.piles.crews = {"p1": 2}
	c = _card(s, line.intake)
	assert_eq(str(c.feed_lines[0][0]), "CARD_FEED_HAUL_NONE", "Abholer da, noch keine Lieferung")
	s.state.works.offer(24.0, 48.0)
	c = _card(s, line.intake)
	assert_eq(str(c.feed_lines[0][0]), "CARD_FEED_HAUL")
	assert_almost_eq(c.feed_lines[0][1][0] as float, 24.0, 0.05)
	assert_eq(str(c.feed_lines[1][0]), "CARD_FEED_HINT")


func test_sell_point_card_names_the_market() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var dock: int = FactoryChain.add_sell_point(s, line.store)
	assert_gt(dock, 0)
	var c: WorksCardModel = _card(s, dock)
	assert_true(c.sell_point)
	assert_eq(c.io_key, "CARD_IO_SELL_POINT")


## R2-01: Ein angefangenes Los ist kein „leer“: Karte der Annahme und der Säge zeigen Los x/12.
func test_partial_lot_is_shown_instead_of_empty() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	_run(s, 1.0)
	assert_eq(_card(s, line.saw).why_key, "CARD_WHY_INTAKE_EMPTY", "ohne Stämme: leer")
	assert_eq(FactoryChain.feed(s, line.intake, 5), "")
	_run(s, 1.0)
	var lot: int = defs.factory3.lot_stems
	var saw: WorksCardModel = _card(s, line.saw)
	assert_eq(saw.why_key, "CARD_WHY_INTAKE_LOT")
	assert_eq(saw.why_args, [5, lot])
	var intake: WorksCardModel = _card(s, line.intake)
	assert_eq(intake.why_key, "CARD_WHY_INTAKE_LOT")
	assert_eq(intake.why_args, [5, lot])


## R2-02: Eine Annahme ohne Abnehmer nimmt nichts an (Holz geht an den Händler), die Karte sagt es.
func test_intake_without_buyer_refuses_and_card_says_so() -> void:
	var s: GameSession = _session()
	var w: FactoryWorks
	var id: int = FactoryChain.place(s, "intake", CX, CZ)
	assert_gt(id, 0)
	w = s.state.works
	assert_false(w.has_buyer(id))
	assert_eq(w.offer(10.0, 20.0), 0.0, "Standard-Lieferung abgelehnt")
	assert_eq(w.offer_to(id, 10.0, 20.0), 0.0, "gezielte Lieferung abgelehnt")
	assert_almost_eq(w.haul_quota(), 0.0, 1e-9, "Quote: alles geht zum Händler")
	var c: WorksCardModel = _card(s, id)
	var keys: PackedStringArray = []
	for ln: Array in c.feed_lines:
		keys.append(ln[0] as String)
	assert_true(keys.has("CARD_FEED_NO_BUYER"))
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX + 20, CZ)
	assert_true(w.has_buyer(line.intake), "Lager mit Platz ist ein Abnehmer")
	assert_gt(w.offer_to(line.intake, 10.0, 20.0), 0.9)
	var ok: WorksCardModel = _card(s, line.intake)
	for ln: Array in ok.feed_lines:
		assert_ne(ln[0] as String, "CARD_FEED_NO_BUYER")


## R2-05: Die Rate „bis zu … Stämme/min“ enthält den Abholer-Faktor wie HaulSim.capacity_at.
func test_deliverer_rate_includes_hauler_mult() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	s.state.progress.piles.crews = {"carrier": 2}
	var base: float = 0.0
	for ln: Array in _card(s, line.intake).feed_lines:
		if ln[0] == "CARD_FEED_WHO":
			base = ln[1][3] as float
	assert_gt(base, 0.0)
	s.state.upgrades["dispatch_1"] = true
	var boosted: float = 0.0
	for ln: Array in _card(s, line.intake).feed_lines:
		if ln[0] == "CARD_FEED_WHO":
			boosted = ln[1][3] as float
	assert_almost_eq(boosted / base, 1.25, 1e-6, "dispatch_1: Faktor 1,25")
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	assert_almost_eq(boosted, s.sim.haul.capacity_at(s.state, m, 0.0, s.state.felled) * 60.0, 1e-6)
