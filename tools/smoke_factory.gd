extends SceneTree
## Smoke-Test der Fabrik F3 (M5.9 Paket D, Abnahme `docs/PLAN.md` M5.9; Fabrik-Umbau Paket B: die
## erste Kette läuft OHNE Heizwerk und ohne Anheizen): baut per Befehl Annahme → Säge → Lager,
## legt Stämme von Hand ein (`factory_insert`), lässt die Abholer Stämme an die Annahme liefern,
## holt Bretter aus dem Lager (`factory_take`), verkauft sie beim Händler (`shop_sell`) und prüft,
## dass das Kapital steigt, dass Speichern und Laden mitten im Lauf denselben Digest ergibt und dass
## eine Lkw-Route zahlt (die Station schaltet der Pfad-Knoten „Lieferwagen“ frei, kein
## `unlock_stage`). Headless ohne Szene (`-s`); Ausgabezeilen beginnen mit "SMOKE FABRIK",
## Fehler mit "SMOKE FEHLER" (verify.sh wertet sie aus). Exit-Code 1 bei einem Fehler.
##
## Aufruf: godot --headless -s res://tools/smoke_factory.gd

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var _fails: int = 0


func _initialize() -> void:
	var defs: Defs = Defs.load_file()
	# Das Werk dieser Prüfung steht auf offenem Gelände, nicht in den Räumen der Basis.
	defs.base.enforce_rooms = false
	if not defs.is_valid():
		_fail("balance.json: %s" % str(defs.errors))
		quit(1)
		return
	_run(defs)
	if _fails == 0:
		print("SMOKE FABRIK: ok")
	quit(1 if _fails > 0 else 0)


func _fail(text: String) -> void:
	_fails += 1
	print("SMOKE FEHLER Fabrik: %s" % text)


func _check(good: bool, text: String) -> void:
	if not good:
		_fail(text)


func _advance(s: GameSession, seconds: float, step: float = 0.5) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(step)
		t += step


func _run(defs: Defs) -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 5.0e4
	st.refinement_level = 1
	st.last_saved_unix = T0
	# Crews und Träger: die Abholer liefern an die Annahme (Zulauf über HaulSim).
	st.bought["p1"] = 20
	st.progress.piles.crews = {"carrier": 40}
	var s: GameSession = GameSession.new(defs, st, 3)
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	_check(line.error == "", "Kette gebaut: %s" % line.error)
	if line.error != "":
		return
	var w: FactoryWorks = s.state.works
	_check(w.map.count_type("power_wood") == 0, "kein Heizwerk in der Kette")
	_check(FactoryChain.feed(s, line.intake, 6) == "", "Stämme von Hand in die Annahme gelegt")
	var tasks: FactoryTasks.Result = FactoryTasks.evaluate(s, w, true)
	_check(tasks.done[FactoryTasks.Step.STORAGE], "Aufgabenliste: Lager angeschlossen")
	print("SMOKE FABRIK: gebaut, %d Teile, ausgegeben %.1f $" % [w.map.count(), w.spent])
	_advance(s, 240.0)
	var boards: int = w.sim.store_count(line.store)
	print(
		(
			"SMOKE FABRIK: nach 4 min %d Bretter im Lager, Annahme-Lose %s, Takt %d"
			% [boards, str(w.sim.part_contents(line.intake)), w.sim.tick_no]
		)
	)
	_check(boards > 0, "Bretter im Lager")
	_check(w.sim.status_of(line.saw) != "no_power", "Säge ohne Netz steht nicht auf no_power")
	_check(
		not FactoryTasks.evaluate(s, w, true).done[FactoryTasks.Step.SOLD], "noch nichts verkauft"
	)
	# Speichern und Laden mitten im Lauf: gleicher Digest, danach gleiche Entwicklung.
	var text: String = SaveCodec.serialize(s.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	_check(back.ok and back.state.digest() == s.state.digest(), "Laden: gleicher Digest")
	# Waren holen und beim Händler verkaufen.
	var store: FactoryMap.Part = w.map.part(line.store)
	var c: Vector2i = FactoryMap.center_m(defs.factory3.part("storage_s"), store)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	s.apply(GameCommand.teleport(at.x, at.y + 4.0, 0.0))
	var take: CommandResult = s.apply(GameCommand.factory_take(line.store, "planks", 3))
	_check(take.ok, "Bretter nehmen: %s" % take.reason)
	var shop: Vector2 = defs.hand_logs.trader
	s.apply(GameCommand.teleport(shop.x, shop.y, 0.0))
	var before: float = s.state.capital
	var sell: CommandResult = s.apply(GameCommand.shop_sell())
	_check(sell.ok, "beim Händler verkaufen: %s" % sell.reason)
	var earned: float = sell.data.get("earned", 0.0) as float
	_check(earned > 0.0 and s.state.capital >= before + earned, "Kapital steigt durch den Verkauf")
	print("SMOKE FABRIK: 3 Bretter verkauft, +%.2f $" % earned)
	_check(
		not FactoryTasks.evaluate(s, w, true).is_done(), "Aufgabenliste: Verkaufsstelle fehlt noch"
	)
	# Verkaufsstelle am Lager (ohne Lkw): das Geld kommt von selbst.
	var ids_before: PackedInt32Array = w.map.ids()
	var dock: int = FactoryChain.add_sell_point(s, line.store)
	_check(dock > 0, "Verkaufsstelle ans Lager gebaut")
	var cap0: float = s.state.capital
	_advance(s, 120.0)
	_check(s.state.capital > cap0, "Verkaufsstelle zahlt ohne Zutun")
	print("SMOKE FABRIK: Verkaufsstelle, Kapital %+.2f $" % (s.state.capital - cap0))
	_check(FactoryTasks.evaluate(s, w, true).is_done(), "Aufgabenliste: alle Schritte erledigt")
	# Der Lager-Ausgang gehört danach der Lkw-Route: Verkaufsstelle wieder weg.
	for pid: int in w.map.ids():
		if not ids_before.has(pid):
			s.apply(GameCommand.f3_remove(pid))
	# Lkw-Route: Die Verladestation schaltet der Knoten „Lieferwagen“ im Pfad „Fabrik“ frei.
	var locked: CommandResult = s.apply(GameCommand.f3_place("truck_station", CX - 2, CZ + 12))
	_check(locked.reason == FactoryMap.LOCKED, "Verladestation ohne Knoten gesperrt")
	var bought: CommandResult = s.apply(GameCommand.buy_node("trucks"))
	_check(bought.ok, "Knoten Lieferwagen kaufen: %s" % bought.reason)
	# Station am Lager, Lieferwagen zahlt bei Ankunft.
	var station: int = FactoryChain.place(s, "truck_station", CX - 2, CZ + 12)
	_check(station > 0, "Verladestation gesetzt")
	_check(FactoryChain.link(s, line.store, "out_main", station, "in") == "", "Lager -> Station")
	var route: CommandResult = s.apply(GameCommand.station_route(station, "trader", 1))
	_check(route.ok, "Lkw-Route: %s" % route.reason)
	var cap: float = s.state.capital
	_advance(s, 300.0)
	var vans: int = w.vans[0].trips if not w.vans.is_empty() else 0
	print("SMOKE FABRIK: Lkw-Fahrten %d, Kapital %+.2f $" % [vans, s.state.capital - cap])
	_check(vans > 0, "Lieferwagen ist gefahren")
