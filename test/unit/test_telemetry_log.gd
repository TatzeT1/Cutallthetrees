extends GutTest
## Lokale Telemetrie-CSV (M2 Teil D, src/core/telemetry_log.gd).

const DIR: String = "user://test_telemetry_log"

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func after_each() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)


func test_file_name_is_sortable() -> void:
	var dt: Dictionary = {"year": 2026, "month": 3, "day": 4, "hour": 5, "minute": 6, "second": 7}
	assert_eq(TelemetryLog.file_name_for(dt), "telemetry_20260304_050607.csv")
	assert_eq(TelemetryLog.file_name_for({}), "telemetry_00000000_000000.csv")


func test_sample_clock() -> void:
	var t: TelemetryLog = TelemetryLog.new(DIR.path_join("a.csv"))
	assert_false(t.advance(TelemetryLog.SAMPLE_INTERVAL_S - 1.0))
	assert_true(t.advance(1.5), "nach 30 s fällig")
	assert_false(t.advance(1.0), "Uhr beginnt neu")
	assert_false(t.advance(-3.0))
	assert_false(t.advance(NAN))


func test_escape() -> void:
	assert_eq(TelemetryLog.escape("producer:p1"), "producer:p1")
	assert_eq(TelemetryLog.escape("a,b"), '"a,b"')
	assert_eq(TelemetryLog.escape('sag "hi"'), '"sag ""hi"""')


func test_format_row_has_all_columns_with_dot_decimals() -> void:
	var s: GameSession = GameSession.new(defs, GameState.new_game(defs), 1)
	s.state.bought["p1"] = 3
	s.state.bought["p2"] = 1
	s.state.felled = 1234.5
	s.state.capital = 0.25
	var row: String = TelemetryLog.format_row(1.8e9, s, "purchase", "producer:p2", 1.0)
	var cells: PackedStringArray = row.split(",")
	assert_eq(cells.size(), TelemetryLog.HEADER.size(), "eine Zelle je Spalte")
	assert_eq(cells[0], "1800000000")
	assert_eq(cells[2], "purchase")
	assert_eq(cells[3], "producer:p2")
	assert_eq(cells[5], "0.25", "Punkt als Dezimaltrenner")
	assert_eq(cells[6], "1234.5")
	assert_eq(cells[TelemetryLog.HEADER.find("tier")], "2")
	assert_eq(cells[TelemetryLog.HEADER.find("stage")], "2", "1.234 Bäume = Aufstiegsstufe 2")


func test_append_writes_header_once() -> void:
	var path: String = DIR.path_join("b.csv")
	var t: TelemetryLog = TelemetryLog.new(path)
	var s: GameSession = GameSession.new(defs, GameState.new_game(defs), 1)
	assert_eq(t.log_event(1.0, s, TelemetryLog.EV_START, "new"), OK)
	assert_eq(t.log_event(2.0, s, TelemetryLog.EV_SAMPLE), OK)
	var t2: TelemetryLog = TelemetryLog.new(path)
	assert_eq(t2.append("x"), OK, "weiterschreiben in bestehende Datei")
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).strip_edges().split("\n")
	assert_eq(lines.size(), 4)
	assert_eq(lines[0], ",".join(TelemetryLog.HEADER))
	assert_true(lines[1].contains(",session_start,new,"))
	assert_eq(lines[3], "x")
	assert_eq(t.rows_written, 2)


func test_prune_keeps_newest() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for i: int in 5:
		var f: FileAccess = FileAccess.open(
			DIR.path_join("telemetry_2026010%d_000000.csv" % i), FileAccess.WRITE
		)
		f.store_line("x")
		f.close()
	var other: FileAccess = FileAccess.open(DIR.path_join("notiz.txt"), FileAccess.WRITE)
	other.close()
	assert_eq(TelemetryLog.prune(DIR, 2), 3)
	var left: PackedStringArray = DirAccess.get_files_at(DIR)
	assert_true(left.has("telemetry_20260104_000000.csv"))
	assert_true(left.has("telemetry_20260103_000000.csv"))
	assert_false(left.has("telemetry_20260100_000000.csv"))
	assert_true(left.has("notiz.txt"), "fremde Dateien bleiben")
	assert_eq(TelemetryLog.prune(DIR.path_join("fehlt"), 1), 0)
