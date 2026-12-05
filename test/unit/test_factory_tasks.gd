extends GutTest
## Aufgabenliste der ersten Kette (Fabrik-Umbau Paket B, [FactoryTasks]): jede der neun Stufen aus
## einem konstruierten Werk, Verbindung statt Bestand, Stau mit Teilname, Pfeilziel auf Bauland,
## Zähler „verkauft“ im Spielstand.

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(level: int = 1) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e5
	st.refinement_level = level
	st.last_saved_unix = T0
	return GameSession.new(defs, st, 5)


func _run(s: GameSession, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(0.5)
		t += 0.5


func _eval(s: GameSession, seen: bool = true) -> FactoryTasks.Result:
	return FactoryTasks.evaluate(s, s.state.works, seen)


func test_hidden_before_lumber_is_bought() -> void:
	var s: GameSession = _session(0)
	var r: FactoryTasks.Result = _eval(s)
	assert_false(r.visible, "ohne Bauholz keine Liste")
	assert_eq(r.target.kind, FactoryTasks.TARGET_NONE)


func test_step_1_is_the_build_mode_hint() -> void:
	var s: GameSession = _session()
	var r: FactoryTasks.Result = _eval(s, false)
	assert_true(r.visible)
	assert_false(r.done[FactoryTasks.Step.BUILD_MODE])
	assert_eq(r.current, FactoryTasks.Step.BUILD_MODE)
	assert_eq(r.count_done(), 0)
	r = _eval(s, true)
	assert_true(r.done[FactoryTasks.Step.BUILD_MODE], "Bau-Modus war offen")
	assert_eq(r.current, FactoryTasks.Step.INTAKE)
	assert_eq(r.target.kind, FactoryTasks.TARGET_CELL)
	assert_eq(r.target.type, FactoryTasks.INTAKE)
	# Eine Annahme setzt Schritt 1 auch ohne den Merker (Spielstand geladen).
	FactoryChain.place(s, "intake", CX, CZ)
	r = _eval(s, false)
	assert_true(r.done[FactoryTasks.Step.BUILD_MODE])
	assert_true(r.done[FactoryTasks.Step.INTAKE])


func test_sawmill_must_be_connected_to_the_intake() -> void:
	var s: GameSession = _session()
	var intake: int = FactoryChain.place(s, "intake", CX, CZ)
	assert_eq(_eval(s).current, FactoryTasks.Step.SAWMILL)
	assert_eq(_eval(s).target.kind, FactoryTasks.TARGET_CELL, "Sägewerk-Vorschlag")
	assert_eq(_eval(s).target.type, FactoryTasks.SAWMILL)
	var saw: int = FactoryChain.place(s, "sawmill", CX + 10, CZ + 8, 0, "saw")
	var r: FactoryTasks.Result = _eval(s)
	assert_false(r.done[FactoryTasks.Step.SAWMILL], "steht, aber nicht verbunden")
	assert_eq(r.current, FactoryTasks.Step.SAWMILL)
	assert_eq(r.target.kind, FactoryTasks.TARGET_PART, "Pfeil auf das Sägewerk")
	assert_eq(r.target.part_id, saw)
	assert_eq(FactoryChain.link(s, intake, "out_main", saw, "in"), "", "Band mit Ecke gelegt")
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.SAWMILL], "Kurvenbänder zählen")
	assert_eq(r.current, FactoryTasks.Step.STORAGE)


func test_storage_must_be_connected_to_the_sawmill() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_eq(line.error, "")
	var r: FactoryTasks.Result = _eval(s)
	assert_true(r.done[FactoryTasks.Step.STORAGE])
	assert_eq(r.current, FactoryTasks.Step.STEMS, "Kette steht, es fehlen Stämme")
	assert_eq(r.target.part_id, line.intake, "Pfeil auf die Annahme")
	s.apply(GameCommand.f3_remove(line.store))
	var lone: int = FactoryChain.place(s, "storage_s", CX + 12, CZ + 12)
	r = _eval(s)
	assert_false(r.done[FactoryTasks.Step.STORAGE], "frei stehendes Lager zählt nicht")
	assert_eq(r.target.part_id, lone)


func test_chain_progress_to_sold() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var r: FactoryTasks.Result = _eval(s)
	assert_false(r.done[FactoryTasks.Step.STEMS])
	assert_eq(FactoryChain.feed(s, line.intake, 3), "")
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.STEMS], "Stämme in der Annahme (angefangenes Los zählt)")
	assert_eq(FactoryChain.feed(s, line.intake, 9), "", "zwölf Stämme = ein Los")
	_run(s, 6.0)
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.RUNNING], "Säge läuft ohne Heizwerk")
	assert_ne(s.state.works.sim.status_of(line.saw), "no_power")
	_run(s, 20.0)
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.PLANK], "erstes Brett im Lager")
	assert_false(r.done[FactoryTasks.Step.SELL_POINT])
	assert_eq(r.current, FactoryTasks.Step.SELL_POINT, "neun Schritte: erst die Verkaufsstelle")
	assert_eq(r.target.kind, FactoryTasks.TARGET_CELL, "Pfeil auf einen Bauplatz am Lager")
	assert_eq(r.target.type, FactoryTasks.SELL_TYPE)
	var dock: int = FactoryChain.add_sell_point(s, line.store)
	assert_gt(dock, 0, "Verkaufsstelle ans Lager gebaut")
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.SELL_POINT])
	assert_false(r.done[FactoryTasks.Step.SOLD])
	assert_eq(r.current, FactoryTasks.Step.SOLD)
	assert_eq(r.target.kind, FactoryTasks.TARGET_PART, "Pfeil auf die Verkaufsstelle")
	assert_eq(r.target.part_id, dock)
	_run(s, 30.0)
	r = _eval(s)
	assert_true(r.done[FactoryTasks.Step.SOLD], "Brett über die Verkaufsstelle verkauft")
	assert_true(r.is_done())
	assert_true(r.upgrade_hint, "ohne Heizwerk: einmaliger Ausbau-Hinweis")
	assert_eq(r.target.kind, FactoryTasks.TARGET_NONE)


func test_sell_point_is_no_store_and_needs_an_edge_from_the_chain() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var lone: int = -1
	for off: Vector2i in [
		Vector2i(14, 14), Vector2i(-14, 14), Vector2i(14, -14), Vector2i(-14, -14)
	]:
		lone = FactoryChain.place(s, "sell_point", CX + off.x, CZ + off.y)
		if lone > 0:
			break
	assert_gt(lone, 0)
	var r: FactoryTasks.Result = _eval(s)
	assert_true(
		r.done[FactoryTasks.Step.STORAGE], "Lager bleibt das Lager, nicht die Verkaufsstelle"
	)
	assert_false(r.done[FactoryTasks.Step.SELL_POINT], "frei stehend zählt nicht")
	assert_eq(r.target.part_id if r.current == FactoryTasks.Step.STEMS else -1, line.intake)
	s.apply(GameCommand.f3_remove(line.store))
	r = _eval(s)
	assert_false(r.done[FactoryTasks.Step.STORAGE], "Verkaufsstelle zählt nicht als Lager")


func test_hand_sale_does_not_skip_the_sell_point_step() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_eq(FactoryChain.feed(s, line.intake, 12), "")
	_run(s, 26.0)
	var store: FactoryMap.Part = s.state.works.map.part(line.store)
	var c: Vector2i = FactoryMap.center_m(defs.factory3.part("storage_s"), store)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	s.apply(GameCommand.teleport(at.x, at.y + 4.0, 0.0))
	assert_true(s.apply(GameCommand.factory_take(line.store, "planks", 2)).ok)
	var shop: Vector2 = defs.hand_logs.trader
	s.apply(GameCommand.teleport(shop.x, shop.y, 0.0))
	assert_true(s.apply(GameCommand.shop_sell()).ok)
	assert_gt(s.state.works.hand_sold, 0, "Zähler im Werk")
	var r: FactoryTasks.Result = _eval(s)
	assert_true(r.done[FactoryTasks.Step.SOLD])
	assert_false(r.done[FactoryTasks.Step.SELL_POINT], "Verkaufsstelle fehlt weiterhin")
	assert_eq(r.current, FactoryTasks.Step.SELL_POINT)
	assert_eq(FactoryTasks.STEP_COUNT, 9)
	for i: int in FactoryTasks.STEP_COUNT:
		assert_ne(tr(FactoryTasks.step_key(i)), FactoryTasks.step_key(i), "Text Schritt %d" % i)
		assert_ne(tr(FactoryTasks.how_key(i)), FactoryTasks.how_key(i), "Wie-Zeile %d" % i)


func test_later_steps_pull_the_earlier_ones() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_eq(line.error, "")
	s.state.works.hand_sold = 1
	var r: FactoryTasks.Result = _eval(s)
	for i: int in [FactoryTasks.Step.STEMS, FactoryTasks.Step.RUNNING, FactoryTasks.Step.PLANK]:
		assert_true(r.done[i], "Schritt %d folgt aus dem Verkauf" % i)
	assert_eq(r.current, FactoryTasks.Step.SELL_POINT)
	assert_false(r.is_done(), "ohne Verkaufsstelle nicht fertig")
	FactoryChain.add_sell_point(s, line.store)
	r = _eval(s)
	assert_true(r.is_done())


func test_jam_names_the_part_and_aims_at_it() -> void:
	var s: GameSession = _session()
	var intake: int = FactoryChain.place(s, "intake", CX, CZ)
	var saw: int = FactoryChain.place(s, "sawmill", CX, CZ + 2, 0, "saw")
	assert_gt(intake, 0)
	assert_eq(FactoryChain.feed(s, intake, 120), "")
	_run(s, 80.0)
	var r: FactoryTasks.Result = _eval(s)
	assert_eq(r.jam_id, saw, "Stau am Sägewerk")
	assert_eq(r.jam_type, "sawmill")
	assert_eq(r.jam_no, 1)
	assert_false(r.jam_linked, "noch kein Band am Ausgang")
	assert_eq(r.target.kind, FactoryTasks.TARGET_PART)
	assert_eq(r.target.part_id, saw, "Pfeil auf das verstopfte Teil")


func test_suggested_cell_is_placeable_land() -> void:
	var s: GameSession = _session()
	var c: Vector2i = FactoryTasks.suggest_cell(
		s, null, FactoryTasks.INTAKE, FactoryTasks.START_CELL
	)
	var w: FactoryWorks = FactoryWorks.new(defs.factory3)
	var why: String = w.map.can_place(
		defs.factory3, FactoryMap.Part.make("intake", c.x, c.y), FactoryLand.ctx(s, w)
	)
	assert_eq(why, "", "Vorschlag auf geprüftem Bauland")
	assert_lte(
		maxi(absi(c.x - FactoryTasks.START_CELL.x), absi(c.y - FactoryTasks.START_CELL.y)), 10
	)
	# Belegtes Feld: der Vorschlag weicht aus.
	FactoryChain.place(s, "intake", c.x, c.y)
	var next: Vector2i = FactoryTasks.suggest_cell(
		s, s.state.works, FactoryTasks.INTAKE, FactoryTasks.START_CELL
	)
	assert_ne(next, c, "belegtes Feld wird übersprungen")


func test_hand_sold_survives_save_and_old_saves_migrate() -> void:
	var s: GameSession = _session()
	FactoryChain.basic_line(s, CX, CZ)
	s.state.works.hand_sold = 7
	var text: String = SaveCodec.serialize(s.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(back.ok)
	assert_eq(back.state.works.hand_sold, 7, "Zähler im Block `hsold`")
	# Altes Format (v8): ein Werk mit Teilen gilt als eingearbeitet, ein leeres nicht.
	var raw: Dictionary = JSON.parse_string(text)
	var block: Dictionary = (raw["maps"] as Dictionary)[FactoryWorks.MAP_KEY]["factory"]
	block.erase("hsold")
	raw["version"] = 8
	var old: SaveCodec.DecodeResult = SaveCodec.deserialize(JSON.stringify(raw), defs, T0)
	assert_true(old.ok and old.migrated)
	assert_eq(old.state.works.hand_sold, 1, "Bestandsschutz: Werk mit Teilen")
	var s2: GameSession = GameSession.new(defs, old.state, 5)
	assert_true(FactoryTasks.evaluate(s2, old.state.works, true).done[FactoryTasks.Step.SOLD])


## R2-11: Säge direkt an der Verkaufsstelle (ohne Lager) erledigt den Lager-Schritt.
func test_direct_sale_without_store_completes_storage_step() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	assert_true(s.apply(GameCommand.f3_remove(line.store)).ok)
	assert_false(_eval(s).done[FactoryTasks.Step.STORAGE])
	assert_gt(FactoryChain.add_sell_point(s, line.saw), 0, "Verkaufsstelle direkt an der Säge")
	var r: FactoryTasks.Result = _eval(s)
	assert_true(r.done[FactoryTasks.Step.STORAGE], "Direktvertrieb ersetzt das Lager")
	assert_true(r.done[FactoryTasks.Step.SELL_POINT])
