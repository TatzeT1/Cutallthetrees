extends GutTest
## Eingecheckte Checkpoint-Spielstände P3, P5 und P10 (M2 Teil D, seit M4 auch der Beginn des
## Nanobot-Finales; data/checkpoints/): laden,
## passen zur Stufe, lassen sich weiterspielen und stimmen mit dem Simulator überein
## (sonst tools/make_checkpoints.gd ausführen).

const MakeCheckpoints := preload("res://tools/make_checkpoints.gd")
## Erwartete Stufe je Checkpoint: diese Stufe gekauft, die nächste noch nicht.
## Der letzte Wert ist die Obergrenze des Fortschritts (P10: 2–10 % laut Plan 2.3).
const EXPECT: Dictionary[String, Array] = {
	"p3": ["p3", "p4", 0.01], "p5": ["p5", "p6", 0.01], "p10": ["p10", "", 0.1]
}

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func test_builtin_checkpoints_load() -> void:
	assert_eq(DebugTools.BUILTIN.size(), 3)
	for id: String in DebugTools.BUILTIN:
		var path: String = DebugTools.BUILTIN[id]
		var st: GameState = DebugTools.load_checkpoint(path, defs)
		assert_not_null(st, "%s lädt" % path)
		if st == null:
			continue
		var have: String = EXPECT[id][0]
		var next: String = EXPECT[id][1]
		var max_progress: float = EXPECT[id][2]
		assert_gte(st.get_bought(have), 1, "%s: %s gekauft" % [id, have])
		if next != "":
			assert_eq(st.get_bought(next), 0, "%s: %s noch nicht" % [id, next])
		assert_gt(st.play_time_s, 600.0, "%s: mitten im Spiel" % id)
		assert_gt(st.felled, 1000.0)
		assert_lt(st.felled, defs.target_trees * max_progress)
		var meta: Dictionary = DebugTools.checkpoint_meta(path)
		assert_eq(str(meta.get("tier", "")), id)
		assert_eq(str(meta.get("source", "")), "tools/make_checkpoints.gd")


func test_checkpoint_is_playable() -> void:
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p3"], defs)
	var s: GameSession = GameSession.new(defs, st, 3)
	var before: float = st.felled
	s.advance(10.0)
	assert_gt(st.felled, before, "produziert weiter")
	assert_false(s.is_finished())
	var bot: PlaythroughBot = PlaythroughBot.new(s)
	bot.max_time_s = st.play_time_s + 3600.0
	assert_true(bot.play_until_bought("p4"), "von P3 aus geht es weiter bis P4")


func test_finale_checkpoint_plays_to_the_end() -> void:
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p10"], defs)
	var s: GameSession = GameSession.new(defs, st, 3)
	assert_true(s.finale().active, "Finale läuft")
	assert_gte(st.finale_start_s, 0.0)
	var bot: PlaythroughBot = PlaythroughBot.new(s)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	bot.max_time_s = st.play_time_s + 600.0
	assert_true(bot.play_until_finished(), "Finale endet in höchstens 10 min")
	assert_gt(bot.overclock_clicks, 0, "der Bot übertaktet")


func test_checkpoints_match_simulator() -> void:
	for id: String in DebugTools.BUILTIN:
		var expected: String = MakeCheckpoints.build_text(defs, id)
		var current: String = FileAccess.get_file_as_string(DebugTools.BUILTIN[id])
		assert_eq(
			current.strip_edges(),
			expected.strip_edges(),
			"%s veraltet: godot --headless -s res://tools/make_checkpoints.gd" % id
		)
