extends GutTest
## Kurztests für den Balancing-Simulator (tools/balance_runner.gd): deterministisch,
## Profile vorhanden, Kurven und Kennzahlen plausibel. Der volle Lauf mit allen Asserts
## ist verify.sh Schritt 5.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


## Die Kurztests laufen auf dem alten Werkspfad (wie bis Paket D); die Fabrik F3 schalten nur
## ihre eigenen Tests ein.
func before_each() -> void:
	defs.factory3.active = false


func after_each() -> void:
	defs.factory3.active = false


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


# --- Fabrik F3 im Simulator (M5.9 Teil 1, Paket C) -------------------------------------------


func _f3() -> BalanceFactory3:
	return BalanceFactory3.new(BalanceRunner.new(defs, BalanceRunner.make_profile("normal")))


func test_f3_unit_tree_and_machine_counts() -> void:
	var f: BalanceFactory3 = _f3()
	var t1: BalanceFactory3.Need = f.unit_tree(1)
	assert_almost_eq(t1.logs, 0.5, 1e-9, "1 Säge-Zyklus = 1 Los = 2 Bretter")
	assert_almost_eq(t1.cycles["saw"], 0.5, 1e-9)
	assert_almost_eq(t1.value / t1.logs, 3.3, 1e-6, "Wert je Los: Bretter und Späne")
	var t3: BalanceFactory3.Need = f.unit_tree(3)
	assert_true(t3.cycles.has("lease") and t3.cycles.has("paper") and t3.cycles.has("chip"))
	assert_gt(t3.logs, 0.9, "Lose je Pacht inkl. Brennstoffkette")
	assert_gt(t3.power_mw, 0.0)
	var t8: BalanceFactory3.Need = f.unit_tree(8)
	assert_true(t8.cycles.has("future") and t8.cycles.has("species") and t8.cycles.has("seedling"))
	assert_gt(t8.logs, 7.0, "7,8 Holzanteil je Future")
	var counts: Dictionary[String, int] = f.target_machines(t1, 4.0)
	assert_gt(counts["saw"], 0)
	assert_gte(
		f.capacity(t1, counts), 4.0 * 0.85 - 1e-9, "Kapazität mindestens Ziel mal Verhältnis"
	)
	assert_gt(f.plant_count(1, 30.0), 1)
	assert_eq(f.plant_count(1, 0.0), 1)


func test_f3_prices_scale_non_anchor_parts() -> void:
	var f: BalanceFactory3 = _f3()
	assert_almost_eq(f.unit_price("sawmill", 0), 56.0, 1e-9, "Maschinen am Anker unverändert")
	assert_almost_eq(f.unit_price("intake", 0), 0.0, 1e-9, "erste Annahme gratis")
	assert_almost_eq(f.unit_price("intake", 1), 250.0, 1e-9, "Geldskala steht in den Daten")
	assert_almost_eq(f.unit_price("storage_s", 0), 10.0, 1e-9)


func test_sim_modules_cells_and_saw_street() -> void:
	var cells: Array[Dictionary] = SimModules.cells(defs.factory3)
	assert_eq(cells.size(), defs.factory3.recipes.size())
	var first: Dictionary = cells[0]
	var recipe: String = first["recipe"]
	var ins: Dictionary = first["in"]
	var log_in: float = ins["log"]
	assert_eq(recipe, "saw")
	assert_almost_eq(log_in, 0.5, 1e-9)
	assert_eq(SimModules.rot_of(Vector2i(1, 0)), 3)
	assert_eq(SimModules.rot_of(Vector2i(0, 1)), 0)
	var bad: PackedStringArray = SimModules.check_saw_street(defs.factory3)
	assert_eq(bad.size(), 0, "Sägestraße: %s" % ", ".join(bad))
	var ids: PackedInt32Array = []
	var map: FactoryMap = SimModules.saw_street(defs.factory3, ids)
	assert_eq(ids.size(), 5)
	var net: FactoryNet = FactoryNet.build(defs.factory3, map)
	assert_gt(net.segments.size(), 6)
	var on_disk: String = FileAccess.get_file_as_string("res://tools/data/sim_modules.json")
	var same: bool = on_disk.replace("\r\n", "\n") == SimModules.file_text(defs.factory3)
	assert_true(same, "JSON aktuell")
	var again: FactoryMap = SimModules.saw_street(defs.factory3, PackedInt32Array())
	assert_eq(again.to_dict(), map.to_dict(), "deterministisch")


func test_f3_short_run_builds_and_reports() -> void:
	defs.factory3.active = true
	var r: BalanceRunner.Result = _short("aktiv", 3.0 * 3600.0)
	defs.factory3.active = false
	assert_false(r.f3.is_empty(), "Kennzahlen der Fabrik")
	var spent: float = r.f3["spend"]
	assert_gt(spent, 0.0, "Der Bot hat gebaut")
	assert_gt((r.f3["build_times"] as PackedFloat64Array).size(), 0)
	assert_gt(r.factory_spend, 0.0)
	var old: BalanceRunner.Result = _short("aktiv", 600.0)
	assert_true(old.f3.is_empty(), "alter Werkspfad: keine F3-Kennzahlen")


func test_f3_checks_w_report_warnings_only() -> void:
	var c: BalanceChecks = BalanceChecks.new(defs)
	var r: BalanceRunner.Result = BalanceRunner.Result.new()
	r.profile = "normal"
	r.total_s = 72000.0
	r.f3 = {
		"build_total_s": 100.0,
		"build_times": PackedFloat64Array([1000.0, 20000.0]),
		"level_s": PackedFloat64Array([0.0, 100.0, 200.0, 300.0, 400.0, 500.0]),
		"share_log": [PackedFloat64Array([9000.0, 5.0, 0.1])],
	}
	BalanceChecksW.check(c, r)
	assert_eq(c.fails, 0, "W-Asserts sind zunächst Warnungen")
	assert_gt(c.warns, 0)
	r.profile = "aktiv"
	r.f3["overflow_share"] = 0.5
	BalanceChecksW.check(c, r)
	assert_eq(c.fails, 0)
	BalanceChecksW.check(c, BalanceRunner.Result.new())


func test_f3_bot_buys_the_nodes_of_the_fabrik_path_with_the_build() -> void:
	var f: BalanceFactory3 = _f3()
	f.runner.state = GameState.new_game(defs)
	var st: GameState = f.runner.state
	var level1: Array[Defs.UpgradeDef] = f.missing_nodes(1, f.unit_tree(1))
	var ids1: PackedStringArray = []
	for u: Defs.UpgradeDef in level1:
		ids1.append(u.id)
	assert_eq(ids1, PackedStringArray(["trucks"]), "Säge-Linie braucht nur die Verladestation")
	var level3: Array[Defs.UpgradeDef] = f.missing_nodes(3, f.unit_tree(3))
	var pos: Dictionary[String, int] = {}
	for i: int in level3.size():
		pos[level3[i].id] = i
	assert_true(pos.has("chipper"), "Hackschnitzel-Rezept der Palmöl-Linie")
	assert_false(pos.has("belt_mk4"), "Bänder II+ nutzt der Bot nicht")
	assert_false(pos.has("blueprints"), "nur das Profil aktiv")
	var level5: Array[Defs.UpgradeDef] = f.missing_nodes(5, f.unit_tree(5))
	var ids5: PackedStringArray = []
	for u: Defs.UpgradeDef in level5:
		ids5.append(u.id)
	assert_true(ids5.has("harbor") and ids5.has("co2") == false, "Hafen ab Stufe 4")
	assert_true(ids5.find("briquettes") < ids5.find("pyrolysis"), "Vorgänger zuerst")
	st.upgrades["trucks"] = true
	assert_eq(f.missing_nodes(1, f.unit_tree(1)).size(), 0, "Gekauftes zählt nicht mehr")
