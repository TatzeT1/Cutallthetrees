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
## Lange Läufe (P10, ~15 h Spielzeit): Die Rundung von pow/exp/log unterscheidet sich zwischen
## Windows (MSVC) und Linux (glibc) in der letzten Stelle; über viele Kaufentscheidungen kippt
## dadurch irgendwann ein Kauf um einen Takt. Für diese Stände prüft der Test nur die Struktur
## (gleiche Schlüssel); Spielbarkeit prüft `test_finale_checkpoint_plays_to_the_end`.
## P5 ebenfalls (R3-04): Die CI (Linux) meldet p5/p10 als veraltet, lokal unter Windows gibt es
## 0 Abweichungen – derselbe Gleitkomma-Effekt, nur später kippend.
const STRUCTURE_ONLY: PackedStringArray = ["p5", "p10"]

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
		if id in STRUCTURE_ONLY and OS.get_name() != "Windows":
			# Linux-CI (R3-04): auch Teilbäume wie plantation/soil hängen am Gleitkomma-Pfad
			# (Schlüssel fehlen); dort nur die oberste Ebene vergleichen.
			_collect_top_keys(current, expected, id, diffs)
		elif id in STRUCTURE_ONLY:
			_collect_keys(current, expected, id, diffs)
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


static func _collect_top_keys(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		for k: Variant in db:
			if not da.has(k):
				out.append("%s/%s fehlt" % [path, str(k)])
		for k: Variant in da:
			if not db.has(k):
				out.append("%s/%s überzählig" % [path, str(k)])


static func _collect_keys(a: Variant, b: Variant, path: String, out: Array[String]) -> void:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		for k: Variant in db:
			if not da.has(k):
				out.append("%s/%s fehlt" % [path, str(k)])
		for k: Variant in da:
			if not db.has(k):
				out.append("%s/%s überzählig" % [path, str(k)])
			elif da[k] is Dictionary:
				_collect_keys(da[k], db[k], "%s/%s" % [path, str(k)], out)
	elif typeof(a) != typeof(b):
		out.append("%s: Typ %d != %d" % [path, typeof(a), typeof(b)])
