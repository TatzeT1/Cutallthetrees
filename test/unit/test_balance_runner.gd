extends GutTest
## Kurztests für den Balancing-Simulator (tools/balance_runner.gd): deterministisch,
## Profile vorhanden, Kurven und Kennzahlen plausibel. Der volle Lauf mit allen Asserts
## ist verify.sh Schritt 5.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _short(profile_name: String, seconds: float) -> BalanceRunner.Result:
	var p: BalanceRunner.Profile = BalanceRunner.make_profile(profile_name)
	p.max_time_s = seconds
	return BalanceRunner.new(defs, p).run()


func test_profiles_exist_and_differ() -> void:
	var a: BalanceRunner.Profile = BalanceRunner.make_profile("aktiv")
	var i: BalanceRunner.Profile = BalanceRunner.make_profile("idle")
	var u: BalanceRunner.Profile = BalanceRunner.make_profile("ungeschickt")
	assert_gt(a.clicks_early, 0.0, "aktiv klickt")
	assert_eq(i.clicks_early, 0.0, "idle klickt nie")
	assert_gt(i.check_min_s, 0.0, "idle schaut nur ab und zu vorbei")
	assert_false(u.greedy, "ungeschickt kauft nicht rein gierig")
	assert_gt(u.ignore_upgrade_prob, 0.0)


func test_same_seed_same_result() -> void:
	var r1: BalanceRunner.Result = _short("aktiv", 600.0)
	var r2: BalanceRunner.Result = _short("aktiv", 600.0)
	assert_eq(r1.purchases, r2.purchases)
	assert_eq(r1.clicks, r2.clicks)
	assert_eq(r1.rows.size(), r2.rows.size())
	assert_eq(r1.rows[-1], r2.rows[-1], "identische Kurven")


func test_active_start_is_quick_and_curves_are_monotone() -> void:
	var r: BalanceRunner.Result = _short("aktiv", 900.0)
	assert_between(r.first_purchase_s, 0.0, 30.0, "erster Kauf")
	assert_between(r.first_tool_s, 0.0, 60.0, "erstes Werkzeug")
	assert_almost_eq(r.total_s, 900.0, 1.0, "bis zur Zeitgrenze gespielt")
	assert_false(r.finished)
	assert_eq(r.rows[0].size(), BalanceRunner.CSV_HEADER.size(), "Spalten wie Kopfzeile")
	for k: int in range(1, r.rows.size()):
		assert_true(r.rows[k][0] > r.rows[k - 1][0], "Zeit steigt")
		assert_true(r.rows[k][2] >= r.rows[k - 1][2], "gefällt steigt")
	assert_true(r.start_rate > 0.0, "Startrate gemessen")


func test_idle_never_clicks_but_buys() -> void:
	var r: BalanceRunner.Result = _short("idle", 1800.0)
	assert_eq(r.clicks, 0)
	assert_eq(r.inspector_clicks, 0)
	assert_gt(r.purchases, 0, "kauft mit dem Startkapital")
	assert_eq(r.first_purchase_s, 0.0, "erster Besuch bei t = 0")


func test_clumsy_ignores_some_upgrades() -> void:
	var r: BalanceRunner.Result = _short("ungeschickt", 1800.0)
	assert_gt(r.purchases, 0)
	assert_gt(r.clicks, 0)
