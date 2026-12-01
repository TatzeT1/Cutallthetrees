extends GutTest
## Abnahme M2 „spielbar ab 100 %“: Eine neue Partie läuft über die echte Spiellogik
## (GameSession-Takt, Klicks, Shop-Modell, Ereignisse) ohne Festhängen in die Mitte des
## Spiels. Der Smoke-Test spielt zusätzlich bis P4 (tools/smoke_test.gd).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func test_new_game_reaches_p3() -> void:
	var s: GameSession = GameSession.start(defs, null, 1.8e9, 7)
	var bot: PlaythroughBot = PlaythroughBot.new(s)
	# M5.8 (`docs/FORTSCHRITT.md` 1.2, Durchlauf ≈ 20 h): P1 nach ≈ 30 min, P3 nach 3–4 h.
	bot.step_s = 5.0
	bot.max_time_s = 5.0 * 3600.0
	assert_true(bot.play_until_bought("p3"), "P3 in 5 h Spielzeit")
	assert_true(bot.unlock_times.has("p2"))
	assert_lt(bot.unlock_times["p2"], 100.0 * 60.0, "P2 in den ersten 100 min")
	assert_lt(bot.longest_gap_s, 20.0 * 60.0, "nie länger als 20 min ohne Kauf")
	assert_gt(bot.inspector_bribes, 0, "Umweltprüfer taucht auf und ist bestechbar")
	assert_gt(s.state.tool_level, 0, "Werkzeug verbessert")
	assert_gt(s.eco.progress(s.state), 0.0)
	assert_false(s.is_finished())
