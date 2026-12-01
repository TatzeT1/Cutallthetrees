extends GutTest
## Werkzeug-Leiter von ganz unten (M5.6b, M5.8): Werkzeug k setzt nur Werkzeug k−1 voraus und
## wird beim Händler gekauft ([ShopCatalog]); kein Produzent als Gate (`docs/FORTSCHRITT.md` 2).

const Fixture := preload("res://test/helpers/defs_fixture.gd")


func test_tool_ladder_is_predecessor_plus_price() -> void:
	var d: Defs = Fixture.minimal_defs()
	var e: Economy = Economy.new(d)
	var st: GameState = GameState.new_game(d)
	st.capital = 1e9
	assert_true(e.is_tool_available(st), "k2 ohne Voraussetzung")
	assert_false(ShopCatalog.is_unlocked(d, st, st.host(), "k3"), "k3 erst nach k2")
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k3"), ShopCatalog.LOCKED)
	assert_true(e.buy_next_tool(st))
	assert_true(ShopCatalog.is_unlocked(d, st, st.host(), "k3"), "kein Produzent nötig")
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k3"), "")
	assert_eq(st.tool_level, 2)
	assert_false(e.is_tool_available(st), "Leiter zu Ende")
	assert_false(e.buy_next_tool(st))


func test_tool_too_expensive() -> void:
	var d: Defs = Fixture.minimal_defs()
	var e: Economy = Economy.new(d)
	var st: GameState = GameState.new_game(d)
	st.capital = 19.0
	assert_false(e.buy_next_tool(st))
	assert_eq(ShopCatalog.buy(d, st, st.host(), "k2"), ShopCatalog.NO_MONEY)
	assert_eq(st.tool_level, 0)
	assert_eq(st.capital, 19.0)
