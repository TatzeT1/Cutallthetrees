extends GutTest
## HudModel (M5.5 Teil 5, Konzept 8.2): Kontext-Hinweise nach Priorität, Kompass-Marken,
## Hochzählen/Hüpfen, höchstens sechs Dauer-Elemente, Quartalsbericht von selbst.


func test_at_most_six_permanent_elements() -> void:
	assert_lte(HudModel.PERMANENT.size(), HudModel.MAX_PERMANENT)
	assert_eq(HudModel.MAX_PERMANENT, 6)


func test_context_hint_priority() -> void:
	var s: HudModel.Situation = HudModel.Situation.new()
	assert_true(HudModel.context_hint(s).is_empty(), "ohne Anlass kein Hinweis")
	s.report_pending = true
	assert_eq(HudModel.context_hint(s).cap, "J")
	s.control_mode = "wing"
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_BAIL", "im Flugzeug: Absprung")
	s.control_mode = "hover"
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_EXIT")
	s.inspector_visible = true
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_RADIO", "Prüfer per Funk")
	s.resistance_affordable = true
	assert_eq(HudModel.context_hint(s).cap, "F")
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_SETTLE")
	s.control_mode = ""
	s.inspector_in_reach = true
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_BRIBE", "zu Fuß bestechen")
	s.near_vehicle_key = "VEH_PICKUP_NAME"
	var h: HudModel.Hint = HudModel.context_hint(s)
	assert_eq(h.cap, "E")
	assert_eq(h.arg_key, "VEH_PICKUP_NAME")
	assert_true(h.same_as(HudModel.context_hint(s)))
	assert_false(h.same_as(null))


func test_build_hint_only_before_first_build_mode() -> void:
	var s: HudModel.Situation = HudModel.Situation.new()
	assert_true(HudModel.context_hint(s).is_empty(), "ohne Kauf kein Hinweis")
	s.build_hint = true
	var h: HudModel.Hint = HudModel.context_hint(s)
	assert_eq(h.cap, "B")
	assert_eq(h.key, "HINT_BUILD_MODE")
	s.control_mode = "drive"
	assert_ne(HudModel.context_hint(s).key, "HINT_BUILD_MODE", "nur zu Fuß")
	s.control_mode = ""
	s.stand_placeable = true
	h = HudModel.context_hint(s)
	assert_eq(h.key, "HINT_PLACE_STAND", "der Stand geht vor")
	assert_eq(h.cap, "K", "der Stand liegt auf K, nicht auf B")
	s.build_hint = false
	s.stand_placeable = false
	assert_true(HudModel.context_hint(s).is_empty(), "nach dem ersten Bau-Modus weg")


func test_compass_markers() -> void:
	var targets: Dictionary[String, Vector2] = {
		HudModel.MARK_BASE: Vector2(0, -100),
		HudModel.MARK_OFFICE: Vector2(NAN, NAN),
		HudModel.MARK_FRONT: Vector2(100, 0),
		HudModel.MARK_VEHICLE: Vector2(0, 20),
	}
	var m: Array[HudModel.Marker] = HudModel.compass_markers(Vector2.ZERO, 0.0, targets, 42.0)
	assert_eq(m.size(), 3, "Büro ohne Ort fehlt")
	assert_eq(m[0].id, HudModel.MARK_FRONT)
	assert_eq(m[0].distance, 42.0, "Front zeigt die Front-Entfernung")
	assert_true(m[0].pinned, "Front im Osten, Blick nach Norden: am rechten Rand")
	assert_eq(m[0].x, 1.0)
	assert_eq(m[1].id, HudModel.MARK_BASE)
	assert_almost_eq(m[1].x, 0.0, 1e-6, "Basis geradeaus")
	assert_eq(m[1].distance, 100.0)
	assert_eq(m[2].id, HudModel.MARK_VEHICLE)
	assert_eq(m[2].distance, -1.0, "nahes Fahrzeug ohne Entfernung")
	assert_true(m[2].pinned, "Fahrzeug hinter dem Spieler")


func test_count_and_bump() -> void:
	assert_true(HudModel.wants_bump(100.0, 120.0))
	assert_false(HudModel.wants_bump(100.0, 105.0))
	assert_true(HudModel.wants_bump(0.0, 1.0))
	assert_eq(HudModel.count_value(10.0, 20.0, 0.5), 15.0)
	assert_eq(HudModel.count_value(10.0, 20.0, 2.0), 20.0)
	assert_almost_eq(HudModel.count_value(1.0, 1.0e6, 0.5), 1000.0, 1e-6, "geometrisch")


func test_report_auto_open() -> void:
	assert_true(HudModel.report_auto_open(true, 6.0))
	assert_false(HudModel.report_auto_open(false, 60.0), "nie im Fahrzeug")
	assert_false(HudModel.report_auto_open(true, 2.0))
	assert_false(HudModel.report_auto_open(true, 60.0, true), "nie im Bau-Modus")


## M5.5 Teil 6: kurze Einführung in den ersten zwei Minuten (laufen, fällen, Tab).
func test_intro_hints_in_order_and_only_early() -> void:
	var s: HudModel.Situation = HudModel.Situation.new()
	s.play_time_s = 5.0
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_INTRO_WALK")
	assert_eq(HudModel.context_hint(s).cap, "WASD")
	s.walked_m = HudModel.INTRO_WALK_M + 1.0
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_INTRO_FIND", "ohne Ziel: hingehen")
	assert_eq(HudModel.context_hint(s).cap, "")
	s.target_in_reach = true
	# Playtest-Runde 2: „Linksklick – Fällen“ steht am Fadenkreuz, unten nur der Zusatz.
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_INTRO_HOLD")
	assert_eq(HudModel.context_hint(s).cap, "")
	s.strikes = 1
	assert_eq(HudModel.context_hint(s).key, "HINT_CAP_INTRO_TREE")
	assert_eq(HudModel.context_hint(s).cap, "Tab")
	s.tree_opened = true
	assert_true(HudModel.context_hint(s).is_empty(), "alles befolgt")
	# Wer gleich fällt, muss nicht erst laufen.
	var t: HudModel.Situation = HudModel.Situation.new()
	t.play_time_s = 10.0
	t.strikes = 3
	assert_eq(HudModel.context_hint(t).key, "HINT_CAP_INTRO_TREE")
	# Andere Hinweise gehen vor; im Fahrzeug und nach zwei Minuten keine Einführung.
	t.report_pending = true
	assert_eq(HudModel.context_hint(t).key, "HINT_CAP_REPORT")
	t.report_pending = false
	t.control_mode = "drive"
	assert_eq(HudModel.context_hint(t).key, "HINT_CAP_EXIT")
	t.control_mode = ""
	t.play_time_s = HudModel.INTRO_SECONDS
	assert_true(HudModel.context_hint(t).is_empty(), "nach zwei Minuten Schluss")
