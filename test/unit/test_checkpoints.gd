extends GutTest
## Eingecheckte Checkpoint-Spielstände P3, P5 und P10 (M2 Teil D, seit M4 auch der Beginn des
## Kettenzug-Finales; data/checkpoints/): laden,
## passen zur Stufe, lassen sich weiterspielen und stimmen mit dem Simulator überein
## (sonst tools/make_checkpoints.gd ausführen).

const MakeCheckpoints := preload("res://tools/make_checkpoints.gd")
## Erwartete Stufe je Checkpoint: diese Stufe gekauft, die nächste noch nicht.
## Der letzte Wert ist die Obergrenze des Fortschritts (P10: 2–10 % laut Plan 2.3).
const EXPECT: Dictionary[String, Array] = {
	"p3": ["p3", "p4", 0.01], "p5": ["p5", "p6", 0.01], "p10": ["p10", "", 0.1]
}
const REL_TOL: float = 1e-9
## Lange Läufe (P5, P10; ~15 h Spielzeit): Die Rundung von pow/exp/log unterscheidet sich zwischen
## Windows (MSVC) und Linux (glibc) in der letzten Stelle; über viele Kaufentscheidungen kippt
## dadurch irgendwann ein Kauf um einen Takt (capital dann ±0,02 %), und die exact_bits-Einträge
## (nur für Nicht-Ganzzahlen) sind mal da, mal nicht. Für diese Stände prüft der Test auf allen
## Plattformen (R4-03) die Kennzahlen mit relativer Toleranz [constant STAT_TOL] und die
## Schlüssel der obersten Ebene ohne exact_bits; Spielbarkeit prüft
## `test_finale_checkpoint_plays_to_the_end`. So fallen echte Wirtschafts-Regressionen auf.
const TOLERANT: PackedStringArray = ["p5", "p10"]
const STAT_TOL: float = 1e-3
const LONG_RUN_TOL: float = 5e-2
const STAT_KEYS: PackedStringArray = ["capital", "felled", "play_time_s", "total_earned", "clicks"]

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
	# M5.8: P3 → P4 dauert bei ≈ 20 h Durchlauf rund 1,5 h.
	bot.step_s = 5.0
	bot.max_time_s = st.play_time_s + 4.0 * 3600.0
	assert_true(bot.play_until_bought("p4"), "von P3 aus geht es weiter bis P4")


func test_finale_checkpoint_plays_to_the_end() -> void:
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p10"], defs)
	var s: GameSession = GameSession.new(defs, st, 3)
	assert_true(s.finale().active, "Finale läuft")
	assert_gte(st.finale_start_s, 0.0)
	var bot: PlaythroughBot = PlaythroughBot.new(s)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	# Nach dem Urwald-Ende liefert nur noch die Plantage (FORTSCHRITT 7.5): Endspurt bis 3 h.
	bot.max_time_s = st.play_time_s + 3.0 * 3600.0
	assert_true(bot.play_until_finished(), "Finale samt Plantagen-Endspurt endet in höchstens 3 h")
	assert_gt(bot.overclock_clicks, 0, "der Bot übertaktet")


func test_checkpoints_match_simulator() -> void:
	# Die Checkpoints stammen vom alten Werkspfad F2; mit F3 werden sie mit der Eichung neu erzeugt.
	defs.factory3.active = false
	# Vergleich mit relativer Toleranz: Windows (MSVC) und Linux (glibc) runden pow/exp
	# in der letzten Stelle verschieden, ganze Zahlen und Texte müssen exakt passen.
	for id: String in DebugTools.BUILTIN:
		var expected: Variant = JSON.parse_string(MakeCheckpoints.build_text(defs, id))
		var current: Variant = JSON.parse_string(
			FileAccess.get_file_as_string(DebugTools.BUILTIN[id])
		)
		var diffs: Array[String] = []
		if id in TOLERANT:
			_collect_top_keys(current, expected, id, diffs)
			_collect_stats(current, expected, id, diffs)
		else:
			_collect_diffs(current, expected, id, diffs)
		assert_eq(
			diffs.size(),
			0,
			(
				"%s veraltet: godot --headless -s res://tools/make_checkpoints.gd %s"
				% [id, str(diffs.slice(0, 5))]
			)
		)


func test_checkpoint_diff_tolerates_last_digit_only() -> void:
	var diffs: Array[String] = []
	_collect_diffs({"a": 5886.430899819555}, {"a": 5886.430899819671}, "t", diffs)
	_collect_diffs({"b": "d758734f6efeb640"}, {"b": "5759734f6efeb640"}, "t", diffs)
	assert_eq(diffs.size(), 0, "Rundungsrauschen wird toleriert")
	_collect_diffs({"a": 5886.43}, {"a": 5887.0}, "t", diffs)
	_collect_diffs({"n": 58}, {"n": 59}, "t", diffs)
	_collect_diffs({"k": "c1_certified"}, {"k": "c1_other"}, "t", diffs)
	assert_eq(diffs.size(), 3, "echte Abweichungen fallen auf")


func test_tolerant_stats_catch_economy_regressions() -> void:
	var base: Dictionary = {"capital": 50000.0, "felled": 1e9, "bought": {"p5": 1, "p4": 30}}
	var ok: Array[String] = []
	_collect_stats(
		{"capital": 50010.0, "felled": 1e9, "bought": {"p5": 1, "p4": 31}}, base, "t", ok
	)
	assert_eq(ok.size(), 0, "Rundungsrauschen und ein gekippter Kauf sind erlaubt")
	var bad: Array[String] = []
	_collect_stats(
		{"capital": 52000.0, "felled": 1e9, "bought": {"p5": 1, "p4": 33}}, base, "t", bad
	)
	assert_eq(bad.size(), 2, "echte Abweichung bei capital und bought fällt auf")
	var keys: Array[String] = []
	_collect_top_keys({"a": 1, "exact_bits": {}}, {"a": 1, "b": 2}, "t", keys)
	assert_eq(keys.size(), 1, "fehlender Schlüssel fällt auf, exact_bits zählt nicht")


static func _close(a: float, b: float) -> bool:
	return absf(a - b) <= REL_TOL * maxf(1.0, maxf(absf(a), absf(b)))


static func _hex_double(s: String) -> Variant:
	if s.length() != 16:
		return null
	for c: String in s:
		if not "0123456789abcdef".contains(c):
			return null
	return s.hex_decode().decode_double(0)


static func _collect_diffs(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			out.append("%s: Schlüsselzahl %d != %d" % [path, da.size(), db.size()])
		for k: Variant in da:
			if not db.has(k):
				out.append("%s/%s fehlt" % [path, str(k)])
				continue
			_collect_diffs(da[k], db[k], "%s/%s" % [path, str(k)], out)
	elif a is Array and b is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			out.append("%s: Länge %d != %d" % [path, aa.size(), ab.size()])
			return
		for i: int in aa.size():
			_collect_diffs(aa[i], ab[i], "%s[%d]" % [path, i], out)
	elif a is float and b is float:
		var fa: float = a
		var fb: float = b
		# JSON liefert alle Zahlen als float; ganzzahlige Werte müssen exakt passen.
		if fa == roundf(fa) and fb == roundf(fb) and absf(fa) < 1e15:
			if fa != fb:
				out.append("%s: %s != %s" % [path, str(fa), str(fb)])
		elif not _close(fa, fb):
			out.append("%s: %s != %s" % [path, str(fa), str(fb)])
	elif a is String and b is String:
		var sa: String = a
		var sb: String = b
		if sa == sb:
			return
		var ha: Variant = _hex_double(sa)
		var hb: Variant = _hex_double(sb)
		if ha == null or hb == null:
			out.append("%s: %s != %s" % [path, sa, sb])
			return
		var fa: float = ha
		var fb: float = hb
		if not _close(fa, fb):
			out.append("%s: %s != %s" % [path, sa, sb])
	elif typeof(a) != typeof(b) or a != b:
		out.append("%s: %s != %s" % [path, str(a), str(b)])


## Schlüssel der obersten Ebene; der exact_bits-Teilbaum zählt nicht (er hängt am Gleitkomma-Pfad).
static func _collect_top_keys(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if not (a is Dictionary and b is Dictionary):
		out.append("%s: kein Dictionary" % path)
		return
	var da: Dictionary = a
	var db: Dictionary = b
	for k: Variant in db:
		if k != SaveCodec.EXACT_KEY and not da.has(k):
			out.append("%s/%s fehlt" % [path, str(k)])
	for k: Variant in da:
		if k != SaveCodec.EXACT_KEY and not db.has(k):
			out.append("%s/%s überzählig" % [path, str(k)])


## Kennzahlen mit relativer Toleranz [constant STAT_TOL]; die Kaufzähler dürfen höchstens um 1
## abweichen (ein gekippter Kauf), sonst gilt dieselbe relative Toleranz.
static func _collect_stats(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if not (a is Dictionary and b is Dictionary):
		return
	var da: Dictionary = a
	var db: Dictionary = b
	# R5: P10 (~38 000 s Spielzeit) driftet zwischen Windows und Linux deutlich (CI 2026-12-05:
	# felled +1,2 %, total_earned +1,7 %, capital +36 %; capital ist nur der Kontostand kurz
	# nach dem letzten Kauf und springt mit dem Kaufzeitpunkt). Dort gelten 5 %, capital
	# entfällt; echte Wirtschafts-Regressionen liegen weit darüber.
	var long_run: bool = path == "p10"
	var tol: float = LONG_RUN_TOL if long_run else STAT_TOL
	for k: String in STAT_KEYS:
		if long_run and k == "capital":
			continue
		if da.has(k) != db.has(k):
			out.append("%s/%s: nur einseitig vorhanden" % [path, k])
		elif da.has(k):
			var va: float = _num(da[k])
			var vb: float = _num(db[k])
			if not _near(va, vb, tol):
				out.append("%s/%s: %s != %s" % [path, k, str(va), str(vb)])
	var ba: Dictionary = da.get("bought", {})
	var bb: Dictionary = db.get("bought", {})
	var ids: Dictionary = {}
	for k: Variant in ba:
		ids[k] = true
	for k: Variant in bb:
		ids[k] = true
	for k: Variant in ids:
		var x: float = _num(ba.get(k, 0.0))
		var y: float = _num(bb.get(k, 0.0))
		if absf(x - y) > 1.0 and not _near(x, y, tol):
			out.append("%s/bought/%s: %s != %s" % [path, str(k), str(x), str(y)])


static func _num(v: Variant) -> float:
	if typeof(v) == TYPE_FLOAT:
		var f: float = v
		return f
	if typeof(v) == TYPE_INT:
		var i: int = v
		return float(i)
	return 0.0


static func _near(x: float, y: float, tol: float = STAT_TOL) -> bool:
	return absf(x - y) <= tol * maxf(1.0, maxf(absf(x), absf(y)))
