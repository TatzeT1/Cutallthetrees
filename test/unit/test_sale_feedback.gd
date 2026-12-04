extends GutTest
## Playtest B5: Verkaufsstelle meldet Verkäufe gebündelt („+X für N Teile“) und merkt den letzten.

var defs: Defs
var w: FactoryWorks


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	w = FactoryWorks.new(defs.factory3)


func test_sales_are_bundled_and_reported_once_per_window() -> void:
	var window: int = 30
	assert_eq(w.sale_ago_s(7), -1.0, "noch kein Verkauf")
	w.note_sale(7, 3, 12.0)
	w.note_sale(7, 2, 4.0)
	var first: Dictionary[int, Vector2] = w.take_sales_unreported(window)
	assert_eq(first.size(), 1)
	assert_eq(first[7], Vector2(5.0, 16.0), "Summe der Verkäufe")
	w.note_sale(7, 1, 2.0)
	assert_true(w.take_sales_unreported(window).is_empty(), "im Fenster nicht noch einmal")
	w.sim.tick_no += window
	var second: Dictionary[int, Vector2] = w.take_sales_unreported(window)
	assert_eq(second[7], Vector2(1.0, 2.0), "nur der Rest seit der letzten Meldung")
	assert_eq(w.sale_last[7], Vector2(1.0, 2.0), "letzter Verkauf")
	assert_almost_eq(w.sale_ago_s(7), 3.0, 1e-6)
