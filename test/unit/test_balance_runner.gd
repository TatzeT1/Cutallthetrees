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
	# M5.8 (FORTSCHRITT 12.2): idle fällt bis zum ersten Tagelöhner von Hand, danach nur bei Besuchen.
	assert_true(i.hand_until_p1, "idle klickt nur bis zum ersten Tagelöhner")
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
	# M5.8: der erste Tagelöhner kommt nach ≈ 31 min, die Startrate 60 s danach.
	var r: BalanceRunner.Result = _short("aktiv", 2400.0)
	# M5.6b: Start mit dem Zahnstocher und 0 $: erster Baum nach rund einer Minute, das erste
	# Werkzeug-Upgrade ist der erste Kauf und nach höchstens zwei Bäumen bezahlbar.
	assert_between(r.first_tree_s, 40.0, 90.0, "erster Baum")
	assert_between(r.upgrade_affordable_trees, 0.0, 2.0, "Upgrade nach <= 2 Bäumen bezahlbar")
	assert_between(r.first_purchase_s, 0.0, 180.0, "erster Kauf")
	assert_eq(r.first_tool_s, r.first_purchase_s, "das erste Werkzeug ist der erste Kauf")
	assert_true(r.tool_buy_s.has("craft_scissors"), "Kaufzeit je Werkzeug")
	assert_almost_eq(r.total_s, 2400.0, 1.0, "bis zur Zeitgrenze gespielt")
	assert_false(r.finished)
	assert_eq(
		r.rows[0].size(),
		BalanceRunner.CSV_HEADER.size() + BalanceLogistics.CSV_COLUMNS.size(),
		"Spalten wie Kopfzeile"
	)
	for k: int in range(1, r.rows.size()):
		assert_true(r.rows[k][0] > r.rows[k - 1][0], "Zeit steigt")
		assert_true(r.rows[k][2] >= r.rows[k - 1][2], "gefällt steigt")
	assert_true(r.start_rate > 0.0, "Startrate gemessen")


func test_idle_clicks_only_until_first_worker_then_buys() -> void:
	var r: BalanceRunner.Result = _short("idle", 1800.0)
	# M5.6b (Startkapital 0): Handstart bis zum ersten Tagelöhner, danach nie mehr geklickt.
	assert_gt(r.clicks, 0, "fällt anfangs von Hand")
	assert_gt(r.first_producer_s, 0.0, "kauft den ersten Tagelöhner")
	var clicks_then: int = r.clicks
	var r2: BalanceRunner.Result = _short("idle", 3600.0)
	assert_eq(r2.clicks, clicks_then, "nach dem ersten Produzenten keine Klicks mehr")
	assert_eq(r.inspector_clicks, 0)
	assert_gt(r.purchases, 1)


func test_clumsy_ignores_some_upgrades() -> void:
	var r: BalanceRunner.Result = _short("ungeschickt", 1800.0)
	assert_gt(r.purchases, 0)
	assert_gt(r.clicks, 0)


func test_haulers_are_hired_and_clock_advances() -> void:
	# M5.8 B2: Crews zahlen nur über Abholer; der Simulator heuert sie an und führt den Takt.
	var r: BalanceRunner.Result = _short("normal", 3600.0)
	assert_gt(r.haul.hires, 0, "Abholer angeheuert")
	assert_true(r.haul.first_buy_s.has("carrier"), "erster Träger")
	assert_gt(r.haul.haul_spent, 0.0)
	assert_gt(r.haul.backlog_time_s, 0.0, "Rückstand wird beobachtet")
