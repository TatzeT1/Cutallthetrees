extends GutTest
## Werkzeug-Leiter von ganz unten (M5.6b, M5.8): Werkzeug k setzt nur Werkzeug k−1 voraus und
## wird beim Händler gekauft ([ShopCatalog]); kein Produzent als Gate (`docs/FORTSCHRITT.md` 2).

const Fixture := preload("res://test/helpers/defs_fixture.gd")


func test_every_tool_is_buyable_at_any_time_only_price_counts() -> void:
	var d: Defs = Fixture.minimal_defs()
	var e: Economy = Economy.new(d)
	var st: GameState = GameState.new_game(d)
	st.capital = 1e9
	assert_true(e.is_tool_available(st), "k2 ohne Voraussetzung")
	assert_true(ShopCatalog.is_unlocked(d, st, st.host(), "k3"), "k3 ohne k2 freigeschaltet")
	assert_eq(ShopCatalog.req_of(d, st, "k3"), "", "kein Vorgänger")
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k3"), "")
	assert_eq(st.tool_level, 2, "Kauf macht das Werkzeug aktiv")
	assert_true(ToolKit.owns(st, 2))
	assert_false(ToolKit.owns(st, 1), "k2 übersprungen, nicht geschenkt")
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k3"), ShopCatalog.OWNED)
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k2"), "", "k2 jetzt nachkaufen")
	assert_eq(st.tool_level, 1, "Kauf von k2 macht k2 aktiv")
	assert_eq(ToolKit.owned_list(st), [0, 1, 2] as Array[int])
	assert_eq(ToolKit.best(st), 2)
	assert_false(e.is_tool_available(st), "Leiter für Simulator zu Ende")


func test_equip_switches_between_owned_tools_only() -> void:
	var d: Defs = Fixture.minimal_defs()
	var st: GameState = GameState.new_game(d)
	st.capital = 1e9
	ShopCatalog.buy(d, st, st.host(), "k3")
	assert_eq(ToolKit.equip_id(d, st, "k1"), "")
	assert_eq(st.tool_level, 0)
	var e: Economy = Economy.new(d)
	assert_eq(e.tool_h(st), d.tools[0].trees_per_click, "es wirkt das aktive, nicht das beste")
	assert_eq(ToolKit.equip_id(d, st, "k2"), ToolKit.NOT_OWNED)
	assert_eq(ToolKit.equip_id(d, st, "gibt_es_nicht"), CommandResult.BAD_COMMAND)
	assert_eq(st.tool_level, 0, "Ablehnung ändert nichts")
	assert_eq(ToolKit.equip_id(d, st, "k3"), "")
	assert_eq(e.tool_h(st), d.tools[2].trees_per_click)


func test_tool_equip_command_goes_through_the_session() -> void:
	var d: Defs = Fixture.minimal_defs()
	var s: GameSession = GameSession.new(d, GameState.new_game(d))
	var st: GameState = s.state
	st.capital = 1e9
	ShopCatalog.buy(d, st, st.host(), "k2")
	assert_eq(GameCommand.check(GameCommand.tool_equip("k1")), "")
	var bad: Dictionary = GameCommand.tool_equip("k1")
	(bad["args"] as Dictionary)["tool"] = 5
	assert_ne(GameCommand.check(bad), "", "ID muss Text sein")
	var r: CommandResult = s.apply(GameCommand.tool_equip("k1"))
	assert_true(r.ok)
	assert_eq(st.tool_level, 0)
	assert_false(s.apply(GameCommand.tool_equip("k3")).ok, "nicht gekauft")


func test_owned_set_round_trips_and_old_ladder_state_migrates() -> void:
	var d: Defs = Fixture.minimal_defs()
	var st: GameState = GameState.new_game(d)
	st.capital = 1e9
	ShopCatalog.buy(d, st, st.host(), "k3")
	ToolKit.equip_id(d, st, "k1")
	var back: SaveCodec.DecodeResult = SaveCodec.decode(SaveCodec.encode(st, 0.0), d, 0.0)
	assert_true(back.ok)
	assert_eq(ToolKit.owned_list(back.state), [0, 2] as Array[int], "Menge bleibt")
	assert_eq(back.state.tool_level, 0, "aktives Werkzeug bleibt")
	# v10: Leiter bis tool_level 2, kein Feld owned_tools.
	var old: Dictionary = SaveCodec.encode(GameState.new_game(d), 0.0)
	old["version"] = 10
	var company: Dictionary = old["company"]
	company.erase("owned_tools")
	company["tool_level"] = 2
	var r: SaveCodec.DecodeResult = SaveCodec.decode(old, d, 0.0)
	assert_true(r.ok, "v10 wird migriert statt abgelehnt")
	assert_eq(r.state.version, GameState.SAVE_VERSION)
	assert_eq(ToolKit.owned_list(r.state), [0, 1, 2] as Array[int], "alter Stand: 0 bis n")
	assert_eq(r.state.tool_level, 2, "aktiv = n")


func test_sanitize_repairs_owned_set() -> void:
	var d: Defs = Fixture.minimal_defs()
	var st: GameState = GameState.new_game(d)
	st.company.owned_tools = [7, 2, 2, -1]
	st.company.tool_level = 1
	st.sanitize(d)
	assert_eq(
		ToolKit.owned_list(st), [0, 1, 2] as Array[int], "ungültige raus, K1 und aktives dazu"
	)


func test_tool_too_expensive() -> void:
	var d: Defs = Fixture.minimal_defs()
	var e: Economy = Economy.new(d)
	var st: GameState = GameState.new_game(d)
	st.capital = 19.0
	assert_false(e.buy_next_tool(st))
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k2"), ShopCatalog.NO_MONEY)
	assert_eq(st.tool_level, 0)
	assert_eq(st.capital, 19.0)
