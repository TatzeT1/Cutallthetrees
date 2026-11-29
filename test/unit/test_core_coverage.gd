extends GutTest
## Abnahme M1: Mindestens 90 % der öffentlichen Core-Funktionen haben Tests.
##
## Heuristik: Eine öffentliche Funktion (Name ohne "_" am Anfang, auch in inneren Klassen)
## aus src/core/*.gd gilt als getestet, wenn ihr Name als Aufruf "name(" in einer Datei
## unter test/ vorkommt. Die Liste steht auch in docs/BALANCING.md (Anhang).

const CORE_DIR: String = "res://src/core"
const TEST_DIRS: PackedStringArray = ["res://test/unit", "res://test/helpers"]
const MIN_COVERAGE: float = 0.9


func test_public_core_functions_are_tested() -> void:
	var funcs: PackedStringArray = _public_functions()
	var tests: String = _test_sources()
	var missing: PackedStringArray = []
	var call_re: RegEx = RegEx.new()
	for entry: String in funcs:
		var fname: String = entry.get_slice(":", 1)
		call_re.compile("[^A-Za-z0-9_]" + fname + "\\(")
		if call_re.search(tests) == null:
			missing.append(entry)
	var coverage: float = 1.0 - float(missing.size()) / float(maxi(funcs.size(), 1))
	gut.p(
		(
			"Core-Abdeckung: %d von %d öffentlichen Funktionen getestet (%.1f %%), ohne Test: %s"
			% [funcs.size() - missing.size(), funcs.size(), coverage * 100.0, ", ".join(missing)]
		)
	)
	assert_gt(funcs.size(), 50, "Core-Funktionen gefunden")
	assert_true(coverage >= MIN_COVERAGE, "mindestens 90 %% getestet, fehlend: %s" % [missing])


func _public_functions() -> PackedStringArray:
	var out: PackedStringArray = []
	var re: RegEx = RegEx.create_from_string(
		"(?m)^\\s*(?:static\\s+)?func\\s+([a-z][A-Za-z0-9_]*)\\("
	)
	for f: String in DirAccess.get_files_at(CORE_DIR):
		if not f.ends_with(".gd"):
			continue
		var text: String = FileAccess.get_file_as_string(CORE_DIR.path_join(f))
		for m: RegExMatch in re.search_all(text):
			out.append("%s:%s" % [f.get_basename(), m.get_string(1)])
	return out


func _test_sources() -> String:
	var all: String = ""
	for dir: String in TEST_DIRS:
		for f: String in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "test_core_coverage.gd":
				all += FileAccess.get_file_as_string(dir.path_join(f)) + "\n"
	return all
