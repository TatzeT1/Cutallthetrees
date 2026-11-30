extends GutTest
## Werkzeug-Leiter von ganz unten (M5.6b): Voraussetzungen der Werkzeuge in der Wirtschaft
## (Fixture-Daten mit Voraussetzung am dritten Werkzeug).

const Fixture := preload("res://test/helpers/defs_fixture.gd")


## M5.6b: Werkzeuge mit Voraussetzung (Kettensäge erst im Mid-Game) sind erst danach kaufbar.
func test_tool_requirement_gates_purchase() -> void:
	var d: Dictionary = Fixture.minimal_dict()
	(d["tools"] as Array)[2]["req_producer"] = "p2"
	(d["tools"] as Array)[2]["req_count"] = 2
	var gated: Defs = Defs.from_dict(d)
	assert_eq(gated.errors, PackedStringArray())
	var e: Economy = Economy.new(gated)
	var st: GameState = GameState.new_game(gated)
	st.capital = 1e9
	assert_true(e.is_tool_available(st), "k2 ohne Voraussetzung")
	assert_true(e.buy_next_tool(st))
	assert_false(e.is_tool_available(st), "k3 braucht 2 × P2")
	assert_false(e.buy_next_tool(st))
	assert_eq(st.tool_level, 1)
	st.bought["p2"] = 2
	assert_true(e.is_tool_available(st))
	assert_true(e.buy_next_tool(st))
	assert_false(e.is_tool_available(st), "Leiter zu Ende")
