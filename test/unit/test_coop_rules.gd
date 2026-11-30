extends GutTest
## Quelltext-Tests für die Koop-Regeln (M5.6, `docs/PLAN.md` 3.2 Regeln 1 und 2,
## `docs/MULTIPLAYER.md` R1/R2/R5): Der Core greift auf keine Autoloads, keine Uhr, kein Input
## und keinen freien Zufall zu; `src/world/` und `src/ui/` (samt `src/main.gd`) schreiben nie
## direkt in den Spielstand und rufen keine verändernden Methoden der Partie auf. Kommentare
## zählen nicht. Werkzeuge (`tools/`) spielen Host und sind ausgenommen (MULTIPLAYER 3, Punkt 18).

## Erlaubnisliste für Regel 2: "Datei|Muster" – darf nur schrumpfen. Leer seit M5.6.
const ALLOWED: PackedStringArray = []

const CORE_FORBIDDEN: Array[String] = [
	"\\bGameManager\\b",
	"\\bSaveManager\\b",
	"\\bAudioManager\\b",
	"\\bInput\\.",
	"\\bTime\\.",
	"\\bOS\\.",
	"Engine\\.get_main_loop",
	"(^|[^.\\w])(randf|randi|randf_range|randi_range|randfn|randomize)\\(",
	"^extends\\s+Node",
	"get_tree\\(",
]
## Typen, deren Instanzen zum Spielstand gehören (Felder dürfen außerhalb des Cores nur gelesen
## werden).
const STATE_TYPES: String = "GameState|PlayerState|VehicleInstance|HandFelled|FactoryLayout"
## Verändernde Methoden mit eindeutigem Namen (auf jedem Empfänger verboten).
const MUTATORS: String = (
	"click_inspector|start_resistance|buy_producer|buy_producer_max|buy_upgrade|"
	+ "buy_upgrade_row|buy_choice|buy_next_tool|buy_next_refinement|add_tree|pattern_felled|"
	+ "integrate_offline|apply_offline|ensure_instances|ensure_host|reseed|receive_events|"
	+ "bribe_inspector|pay_resistance|overclock|strike|mark_finale|cycle_buy_mode"
)
## Allgemeine Namen, verboten auf den Objekten der Partie.
const SESSION_RECEIVERS: String = "session|sim|eco|shop|tree|hand|_hand|ticker"
const SESSION_MUTATORS: String = "tick|advance|apply|click|buy|choose|sanitize|refresh|push"
const CONTAINER_MUTATORS: String = (
	"append|append_array|erase|clear|remove_at|push_back|push_front|pop_back|pop_front|"
	+ "insert|merge|fill|sort|reverse|resize|assign"
)


func _files(dir: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var d: DirAccess = DirAccess.open(dir)
	assert_not_null(d, dir)
	if d == null:
		return out
	for f: String in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for sub: String in d.get_directories():
		out.append_array(_files(dir.path_join(sub)))
	return out


## Quelltext ohne Kommentare und ohne Zeichenketten-Inhalte, Zeile für Zeile.
func _code_lines(path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var text: String = FileAccess.get_file_as_string(path)
	var strings: RegEx = RegEx.create_from_string('"(?:[^"\\\\]|\\\\.)*"')
	for raw: String in text.split("\n"):
		var line: String = strings.sub(raw, '""', true)
		var cut: int = line.find("#")
		if cut >= 0:
			line = line.left(cut)
		out.append(line)
	return out


func _violations(paths: PackedStringArray, patterns: Array[RegEx]) -> PackedStringArray:
	var out: PackedStringArray = []
	for path: String in paths:
		var lines: PackedStringArray = _code_lines(path)
		for i: int in lines.size():
			for re: RegEx in patterns:
				if re.search(lines[i]) != null:
					var entry: String = "%s:%d: %s" % [path, i + 1, lines[i].strip_edges()]
					if not _allowed(path, lines[i]):
						out.append(entry)
					break
	return out


func _allowed(path: String, line: String) -> bool:
	for a: String in ALLOWED:
		var parts: PackedStringArray = a.split("|", true, 1)
		if parts.size() == 2 and path.ends_with(parts[0]) and line.contains(parts[1]):
			return true
	return false


func _regexes(list: Array[String]) -> Array[RegEx]:
	var out: Array[RegEx] = []
	for p: String in list:
		var re: RegEx = RegEx.create_from_string(p)
		assert_true(re.is_valid(), p)
		out.append(re)
	return out


func test_r1_core_has_no_autoloads_clock_input_or_free_random() -> void:
	var bad: PackedStringArray = _violations(_files("res://src/core"), _regexes(CORE_FORBIDDEN))
	assert_eq(bad, PackedStringArray(), "Core rein (Regel 1):\n" + "\n".join(bad))


func test_r1_check_finds_planted_violation() -> void:
	# Die Prüfung selbst: ein eingeschmuggelter Zugriff wird gefunden, ein Kommentar nicht.
	var path: String = "user://coop_rule_probe.gd"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(
		'var a: float = randf()  # Time.get_ticks_msec()\n## GameManager\nvar s := "OS."\n'
	)
	f.close()
	var bad: PackedStringArray = _violations(PackedStringArray([path]), _regexes(CORE_FORBIDDEN))
	assert_eq(bad.size(), 1, "\n".join(bad))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Namen, die in der Datei als Spielstand-Typ deklariert sind (Variablen und Parameter).
func _state_names(lines: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = ["state"]
	var re: RegEx = RegEx.create_from_string("\\b(\\w+)\\s*:\\s*(" + STATE_TYPES + ")\\b")
	for line: String in lines:
		for m: RegExMatch in re.search_all(line):
			if not out.has(m.get_string(1)):
				out.append(m.get_string(1))
	return out


func _presentation_files() -> PackedStringArray:
	var files: PackedStringArray = _files("res://src/world")
	files.append_array(_files("res://src/ui"))
	files.append("res://src/main.gd")
	return files


func _r2_violations(files: PackedStringArray) -> PackedStringArray:
	var bad: PackedStringArray = []
	var calls: Array[RegEx] = _regexes(
		[
			"(?<!GameCommand)\\.(" + MUTATORS + ")\\(",
			"\\b(" + SESSION_RECEIVERS + ")\\.(" + SESSION_MUTATORS + ")\\(",
			"\\bFleet\\.buy\\(",
			"\\bDebugTools\\.(?!checkpoint_meta|BUILTIN|USER_SLOT_PATH)\\w+\\(",
			"\\.hand\\.\\w+\\s*(\\+|-|\\*|/)?=(?!=)",
		]
	)
	bad.append_array(_violations(files, calls))
	for path: String in files:
		var lines: PackedStringArray = _code_lines(path)
		var names: String = "|".join(_state_names(lines))
		var writes: Array[RegEx] = _regexes(
			[
				"\\b(" + names + ")(\\.\\w+)+(\\[[^\\]]*\\])?\\s*(\\+|-|\\*|/)?=(?!=)",
				"\\b(" + names + ")(\\.\\w+)+\\.(" + CONTAINER_MUTATORS + ")\\(",
				"\\.state(\\.\\w+)+(\\[[^\\]]*\\])?\\s*(\\+|-|\\*|/)?=(?!=)",
				"\\.state(\\.\\w+)+\\.(" + CONTAINER_MUTATORS + ")\\(",
			]
		)
		bad.append_array(_violations(PackedStringArray([path]), writes))
	return bad


func test_r2_world_and_ui_never_write_game_state() -> void:
	var bad: PackedStringArray = _r2_violations(_presentation_files())
	assert_eq(
		bad, PackedStringArray(), "Welt/UI schreiben den Zustand (Regel 2):\n" + "\n".join(bad)
	)


func test_r2_check_finds_planted_violations() -> void:
	var path: String = "user://coop_rule_probe_world.gd"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	(
		f
		. store_string(
			(
				"\n"
				. join(
					[
						"func a(st: GameState, p: PlayerState) -> void:",
						"\tst.capital = 5.0",
						'\tst.bought["p1"] += 1',
						'\tst.fleet_owned.append("x")',
						"\tp.x = 1.0",
						"\tGameManager.session.state.felled = 3.0",
						'\tGameManager.session.tree.buy("n")',
						'\tGameManager.session.ticker.push("K")',
						"\tGameManager.session.click()",
						'\tFleet.buy(d, st, "pickup")',
						"\tif st.capital == 3.0:",
						"\t\tvar ok: bool = st.felled >= 1.0  # st.felled = 2.0",
						"\tGameManager.submit(GameCommand.click())",
					]
				)
			)
		)
	)
	f.close()
	var bad: PackedStringArray = _r2_violations(PackedStringArray([path]))
	assert_eq(bad.size(), 9, "neun Verstöße, Lesen und Befehle erlaubt:\n" + "\n".join(bad))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_allowlist_is_empty() -> void:
	assert_eq(ALLOWED.size(), 0, "Erlaubnisliste darf nur schrumpfen (seit M5.6 leer)")
