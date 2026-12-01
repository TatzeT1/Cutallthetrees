extends GutTest
## SaveCodec: Serialisieren/Deserialisieren, Float-Genauigkeit, Versionen, Migration,
## kaputtes JSON und fehlende Felder (ohne Datei-Zugriff).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const NOW: float = 1_795_000_000.0

## Künstlicher Spielstand im Vorab-Format v0 (ohne Feld "version").
const V0_SAVE: Dictionary = {
	"money": 1234.5,
	"trees": 12345.0,
	"units": {"p1": 12, "p2": 3},
	"upgrades_bought": {"p1_m1": true, "price": true, "global": false},
	"tool": 1,
	"playtime": 99.5,
	"saved_at": 1_790_000_000,
}


func _state() -> GameState:
	var s: GameState = GameState.new()
	s.capital = 987_654_321_012_345.6
	s.total_earned = 1.2345678901234567e15
	s.felled = 389_999_999_999.75
	s.play_time_s = 9_123.456789
	s.clicks = 31_337
	s.tool_level = 2
	s.refinement_level = 1
	s.bought = {"p1": 120, "p2": 7}
	s.produced = {"p2": 1.0 / 3.0}
	s.upgrades = {"p1_m1": true, "price": true, "c1_a": true}
	s.inspector_bonus_s = 0.1
	s.resistance_kind = "court"
	s.inspector_next_s = 33.3
	s.inspector_visible_s = 2.25
	s.resistance_next_s = 450.125
	return s


func test_round_trip_keeps_every_field() -> void:
	var a: GameState = _state()
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(SaveCodec.serialize(a, NOW))
	assert_true(r.ok, r.error)
	var expected: Dictionary = a.to_dict()
	expected["last_saved_unix"] = NOW
	assert_eq(r.state.to_dict(), expected)
	assert_eq(r.from_version, GameState.SAVE_VERSION)
	assert_false(r.migrated)


func test_round_trip_float_precision_of_large_numbers() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261128
	for i: int in range(2000):
		var s: GameState = GameState.new()
		s.capital = pow(10.0, rng.randf_range(-3.0, 15.5)) * (1.0 + rng.randf())
		s.total_earned = s.capital * (1.0 + rng.randf() * 1e3)
		s.felled = minf(pow(10.0, rng.randf_range(0.0, 11.6)), 3.9e11) + rng.randf()
		s.produced = {"p7": pow(10.0, rng.randf_range(0.0, 12.0)) / 7.0}
		var r: SaveCodec.DecodeResult = SaveCodec.deserialize(SaveCodec.serialize(s, NOW))
		assert_true(r.ok)
		assert_eq(r.state.capital, s.capital, "Kapital bitgenau")
		assert_eq(r.state.total_earned, s.total_earned, "Gesamtverdienst bitgenau")
		assert_eq(r.state.felled, s.felled, "gefällt bitgenau")
		assert_eq(r.state.get_produced("p7"), s.get_produced("p7"), "erzeugt bitgenau")
		if is_failing():
			return


func test_extreme_values_survive() -> void:
	var s: GameState = GameState.new()
	s.capital = 1.7976931348623157e308
	s.felled = 5e-324
	s.total_earned = 0.1 + 0.2
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(SaveCodec.serialize(s, NOW))
	assert_true(r.ok)
	assert_eq(r.state.capital, s.capital)
	assert_eq(r.state.felled, s.felled)
	assert_eq(r.state.total_earned, 0.30000000000000004)


func test_exact_bits_are_written_for_every_float() -> void:
	var d: Dictionary = SaveCodec.encode(_state(), NOW)
	var bits: Dictionary = _d(_g(d, SaveCodec.EXACT_KEY))
	for key: String in ["capital", "total_earned", "felled", "last_saved_unix", "produced/p2"]:
		assert_true(bits.has(key), "Hex-Wert für %s" % key)
	assert_false(bits.has("clicks"), "ganze Zahlen brauchen keinen Hex-Wert")
	assert_false(bits.has("bought/p1"))


func test_hand_edited_number_wins_over_stale_bits() -> void:
	var text: String = SaveCodec.serialize(_state(), NOW)
	var d: Dictionary = JSON.parse_string(text)
	d["capital"] = 5.0
	var r: SaveCodec.DecodeResult = SaveCodec.decode(d)
	assert_eq(r.state.capital, 5.0, "von Hand geänderte Zahl gilt")
	assert_eq(r.state.felled, _state().felled, "übrige Werte weiter bitgenau")


func test_broken_exact_bits_are_ignored() -> void:
	var base: Dictionary = {"version": 1, "capital": 2.5, "felled": 7.0}
	var cases: Array = [
		"kaputt",
		[],
		{"capital": "zz"},
		{"capital": "00"},
		{"capital": 12},
		{"felled/x/y": "000000000000f03f"},
		{"capital/x": "000000000000f03f"},
		{"fehlt": "000000000000f03f"},
	]
	for bits: Variant in cases:
		var d: Dictionary = base.duplicate()
		d[SaveCodec.EXACT_KEY] = bits
		var r: SaveCodec.DecodeResult = SaveCodec.decode(d)
		assert_true(r.ok, "bits = %s" % [bits])
		assert_eq(r.state.capital, 2.5, "bits = %s" % [bits])
		assert_eq(r.state.felled, 7.0, "bits = %s" % [bits])


func test_without_exact_bits_readable_numbers_are_close() -> void:
	# Fallback (z. B. von Hand gebauter Stand): Godots Parser weicht höchstens minimal ab.
	var s: GameState = _state()
	var d: Dictionary = SaveCodec.encode(s, NOW)
	d.erase(SaveCodec.EXACT_KEY)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(JSON.stringify(d, "", true, true))
	assert_almost_eq(r.state.capital, s.capital, s.capital * SaveCodec.EXACT_TOLERANCE)
	assert_almost_eq(r.state.felled, s.felled, s.felled * SaveCodec.EXACT_TOLERANCE)


func test_serialize_sets_version_and_time_without_mutating() -> void:
	var s: GameState = _state()
	s.version = 0
	var text: String = SaveCodec.serialize(s, NOW)
	var parsed: Dictionary = JSON.parse_string(text)
	assert_eq(_i(_g(parsed, "version")), GameState.SAVE_VERSION)
	assert_eq(_f(_g(parsed, "last_saved_unix")), NOW)
	assert_eq(s.last_saved_unix, 0.0, "Zustand bleibt unverändert")
	assert_eq(s.version, 0)


func test_serialize_ignores_invalid_time() -> void:
	var s: GameState = _state()
	s.last_saved_unix = 42.0
	assert_eq(_f(_g(SaveCodec.encode(s, -1.0), "last_saved_unix")), 42.0)
	assert_eq(_f(_g(SaveCodec.encode(s, NAN), "last_saved_unix")), 42.0)


func test_serialize_is_plain_json() -> void:
	var text: String = SaveCodec.serialize(_state(), NOW)
	assert_true(text.begins_with("{"))
	assert_false(text.contains("Object("), "keine Objekte")
	assert_false(text.contains("Resource"), "keine Ressourcen")
	assert_eq(typeof(JSON.parse_string(text)), TYPE_DICTIONARY)


func test_empty_text() -> void:
	for text: String in ["", "   \n\t"]:
		var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text)
		assert_false(r.ok)
		assert_eq(r.problem, SaveCodec.Problem.EMPTY)
		assert_null(r.state)


func test_broken_json() -> void:
	var good: String = SaveCodec.serialize(_state(), NOW)
	var cases: PackedStringArray = [
		good.substr(0, good.length() >> 1),
		'{"version": 1,',
		"{version: 1}",
		"garbage{}",
		good.replace(":", ";"),
	]
	for text: String in cases:
		var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text)
		assert_false(r.ok, "kaputt: %s" % text.left(30))
		assert_eq(r.problem, SaveCodec.Problem.JSON)
		assert_string_contains(r.error, "Zeile")


func test_json_that_is_not_an_object() -> void:
	for text: String in ["[1, 2, 3]", '"spielstand"', "42", "null", "true"]:
		var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text)
		assert_false(r.ok, text)
		assert_eq(r.problem, SaveCodec.Problem.NOT_OBJECT, text)


func test_too_large_text() -> void:
	var text: String = " ".repeat(SaveCodec.MAX_TEXT_BYTES) + "{}"
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text)
	assert_eq(r.problem, SaveCodec.Problem.TOO_LARGE)


func test_invalid_versions() -> void:
	for v: Variant in ["1", -1, 1.5, [], {}, true, 1e9]:
		var r: SaveCodec.DecodeResult = SaveCodec.decode({"version": v, "capital": 5.0})
		assert_false(r.ok, "version = %s" % [v])
		assert_eq(r.problem, SaveCodec.Problem.BAD_VERSION, "version = %s" % [v])


func test_future_version_is_refused() -> void:
	var text: String = '{"version": %d, "capital": 5}' % (GameState.SAVE_VERSION + 1)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text)
	assert_false(r.ok)
	assert_eq(r.problem, SaveCodec.Problem.FUTURE_VERSION)
	assert_eq(r.from_version, GameState.SAVE_VERSION + 1)


func test_detect_version() -> void:
	assert_eq(SaveCodec.detect_version({}), 0, "ohne Feld = Vorab-Format v0")
	assert_eq(SaveCodec.detect_version({"version": 1}), 1)
	assert_eq(SaveCodec.detect_version({"version": 1.0}), 1, "JSON liefert floats")
	assert_eq(SaveCodec.detect_version({"version": "x"}), -1)
	assert_eq(SaveCodec.detect_version({"version": -2}), -1)


func test_missing_fields_get_new_game_defaults() -> void:
	# Teil B: Ohne Ereignis-Timer im Stand käme das erste Ereignis sofort.
	var defs: Defs = Fixture.minimal_defs()
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize('{"version": 1, "felled": 50}', defs)
	assert_true(r.ok, r.error)
	assert_eq(r.state.felled, 50.0)
	assert_eq(r.state.capital, defs.start_capital, "fehlendes Kapital = Startkapital")
	assert_eq(r.state.inspector_next_s, defs.inspector.interval_min_s)
	assert_eq(r.state.resistance_next_s, defs.resistance.first_after_s)
	assert_eq(r.state.tool_level, 0)
	assert_true(r.state.bought.is_empty())


func test_missing_fields_without_defs_fall_back_to_zero() -> void:
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize("{}")
	assert_true(r.ok, "leeres Objekt ist ein (leerer) v0-Stand")
	assert_eq(r.state.capital, 0.0)
	assert_eq(r.state.inspector_next_s, 0.0)
	assert_eq(r.state.version, GameState.SAVE_VERSION)


func test_missing_save_time_counts_as_just_saved() -> void:
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize('{"version": 1}', null, NOW)
	assert_eq(r.state.last_saved_unix, NOW, "keine geschenkte Offline-Zeit")
	var r2: SaveCodec.DecodeResult = SaveCodec.deserialize(
		'{"version": 1, "last_saved_unix": 1000}', null, NOW
	)
	assert_eq(r2.state.last_saved_unix, 1000.0, "vorhandene Zeit bleibt")


func test_wrong_field_types_are_tolerated() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var text: String = (
		'{"version": 1, "capital": "viel", "bought": [1, 2], "upgrades": {"a": 1},'
		+ ' "felled": -5, "clicks": 1e300, "choices": "c1", "resistance_kind": 7}'
	)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs)
	assert_true(r.ok, r.error)
	assert_eq(r.state.capital, 0.0)
	assert_eq(r.state.felled, 0.0)
	assert_eq(r.state.clicks, GameState.MAX_COUNT)
	assert_true(r.state.bought.is_empty())
	assert_true(r.state.upgrades.is_empty())
	assert_false(r.state.upgrades.has("c1"), "frühere Weiche als Text: keine Option")
	assert_eq(r.state.resistance_kind, "")


func test_sanitize_runs_with_defs() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var text: String = (
		'{"version": 1, "bought": {"p1": 3, "p99": 5}, "upgrades": ["p1_m1", "weg"],'
		+ ' "felled": 1e30, "tool_level": 99}'
	)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs)
	assert_eq(r.state.bought.keys(), ["p1"], "unbekannter Produzent entfernt")
	assert_eq(r.state.get_bought("p1"), 3)
	assert_eq(r.state.upgrades.keys(), ["p1_m1"], "unbekanntes Upgrade entfernt")
	assert_eq(r.state.felled, defs.target_trees)
	assert_eq(r.state.tool_level, defs.tools.size() - 1)


func test_migrations_are_gap_free() -> void:
	var steps: Dictionary[int, Callable] = SaveCodec.migrations()
	for v: int in range(GameState.SAVE_VERSION):
		assert_true(steps.has(v), "Migration v%d -> v%d fehlt" % [v, v + 1])
	for v: int in steps:
		assert_lt(v, GameState.SAVE_VERSION, "keine Migration über die aktuelle Version hinaus")


func test_migrate_v0_to_current() -> void:
	var m: Dictionary = SaveCodec.migrate(V0_SAVE)
	assert_eq(_i(_g(m, "version")), GameState.SAVE_VERSION)
	assert_eq(_f(_g(m, "capital")), 1234.5)
	assert_eq(_f(_g(m, "total_earned")), 1234.5, "v0 ohne Statistik: Kapital als Untergrenze")
	assert_eq(_f(_g(m, "felled")), 12345.0)
	assert_eq(_d(_g(m, "bought")), {"p1": 12, "p2": 3})
	assert_eq(_a(_g(m, "upgrades")), ["p1_m1", "price"], "nur gekaufte, sortiert")
	assert_eq(_i(_g(m, "tool_level")), 1 + SaveCodec.TOOL_LADDER_SHIFT_V5, "v5: Leiter verlängert")
	assert_eq(_f(_g(m, "play_time_s")), 99.5)
	assert_eq(_f(_g(m, "last_saved_unix")), 1_790_000_000.0)
	for old: String in ["money", "trees", "units", "upgrades_bought", "tool", "playtime"]:
		assert_false(m.has(old), "altes Feld %s entfernt" % old)
	assert_false(V0_SAVE.has("version"), "Original unverändert")


## M5.6b: Alte Stände behalten ihr Werkzeug (rostige Axt bleibt rostige Axt usw.).
func test_migrate_v4_to_v5_keeps_the_tool() -> void:
	var defs: Defs = Defs.load_file()
	var names: PackedStringArray = ["rusty_axe", "axe", "splitting_axe", "chainsaw"]
	for old: int in 4:
		var m: Dictionary = SaveCodec.migrate({"version": 4, "tool_level": old, "felled": 9.0})
		assert_eq(_i(_g(m, "version")), GameState.SAVE_VERSION)
		var lvl: int = _i(_g(m, "tool_level"))
		assert_eq(defs.tools[lvl].id, names[old], "alte Stufe %d" % old)
	for pair: Array in [
		[-1, "rusty_axe"], [-5.5, "rusty_axe"], [99, "chainsaw"], [1e12, "chainsaw"]
	]:
		var mm: Dictionary = SaveCodec.migrate({"version": 4, "tool_level": pair[0]})
		assert_eq(defs.tools[_i(_g(mm, "tool_level"))].id, pair[1] as String, str(pair[0]))
	var none: Dictionary = SaveCodec.migrate({"version": 4, "felled": 9.0})
	assert_false(none.has("tool_level"), "fehlt weiter: Neues-Spiel-Wert")
	var junk: Dictionary = SaveCodec.migrate({"version": 4, "tool_level": "Axt"})
	assert_eq(str(junk["tool_level"]), "Axt", "Unsinn bleibt (GameState fällt auf 0 zurück)")
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(
		'{"version": 4, "tool_level": 3, "felled": 10}', defs
	)
	assert_true(r.ok, r.error)
	assert_true(r.migrated)
	assert_eq(defs.tools[r.state.tool_level].id, "chainsaw", "Motorsäge wird Kettensäge")
	var fresh: GameState = GameState.new_game(defs)
	assert_eq(fresh.tool_level, 0, "neues Spiel mit dem Zahnstocher")
	assert_eq(fresh.capital, 0.0, "und ohne Startkapital")


func test_decode_v0_save_text() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(JSON.stringify(V0_SAVE), defs, NOW)
	assert_true(r.ok, r.error)
	assert_true(r.migrated)
	assert_eq(r.from_version, 0)
	var s: GameState = r.state
	assert_eq(s.version, GameState.SAVE_VERSION)
	assert_eq(s.capital, 1234.5)
	assert_eq(s.felled, 12345.0)
	assert_eq(s.get_bought("p1"), 12)
	assert_eq(s.get_bought("p2"), 3)
	assert_true(s.has_upgrade("p1_m1"))
	assert_true(s.has_upgrade("price"))
	assert_false(s.has_upgrade("global"))
	assert_eq(s.tool_level, defs.tools.size() - 1, "verschoben und auf die Leiter begrenzt")
	assert_eq(s.last_saved_unix, 1_790_000_000.0, "Speicherzeit aus v0 übernommen")
	assert_eq(s.inspector_next_s, defs.inspector.interval_min_s, "v0 kannte keine Ereignisse")
	assert_eq(s.resistance_next_s, defs.resistance.first_after_s)
	# Ein migrierter Stand speichert als aktuelle Version und lädt ohne erneute Migration.
	var again: SaveCodec.DecodeResult = SaveCodec.deserialize(SaveCodec.serialize(s, NOW), defs)
	assert_false(again.migrated)
	assert_eq(again.state.get_bought("p1"), 12)


func test_v0_migration_does_not_override_new_fields() -> void:
	var m: Dictionary = SaveCodec.migrate({"money": 1.0, "capital": 2.0, "upgrades_bought": 3})
	assert_eq(_f(_g(m, "capital")), 2.0, "vorhandenes neues Feld gewinnt")
	assert_false(m.has("money"))
	assert_false(m.has("upgrades_bought"), "kaputtes Altfeld verworfen")
	assert_false(m.has("upgrades"))


func test_v0_upgrades_with_non_bool_values_are_ignored() -> void:
	# Von Hand geänderter v0-Stand: Zahl oder Text statt true darf keinen Skriptfehler
	# auslösen (== zwischen float/String und bool) und übernimmt kein Upgrade.
	var text: String = '{"money": 1.0, "upgrades_bought": {"p1_m1": 1, "price": "ja"}}'
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, Fixture.minimal_defs(), NOW)
	assert_true(r.ok, r.error)
	assert_true(r.state.upgrades.is_empty(), "keine Upgrades übernommen")
	assert_eq(r.state.capital, 1.0)


func test_migrate_current_version_is_identity() -> void:
	var d: Dictionary = _state().to_dict()
	assert_eq(SaveCodec.migrate(d), d)


func _g(d: Dictionary, key: String) -> Variant:
	return d[key]


func _i(v: Variant) -> int:
	var f: float = v
	return int(f)


func _f(v: Variant) -> float:
	var f: float = v
	return f


func _d(v: Variant) -> Dictionary:
	var d: Dictionary = v
	return d


func _a(v: Variant) -> Array:
	var a: Array = v
	return a


func test_apply_exact_bits_leaves_input_untouched() -> void:
	var d: Dictionary = SaveCodec.encode(_state(), NOW)
	var out: Dictionary = SaveCodec.apply_exact_bits(d)
	assert_true(d.has(SaveCodec.EXACT_KEY), "Original behält das Feld")
	assert_false(out.has(SaveCodec.EXACT_KEY), "Ergebnis ohne Feld")
	assert_eq(_f(_g(out, "capital")), _state().capital)


func test_decode_result_fail_sets_problem_and_error() -> void:
	var r: SaveCodec.DecodeResult = SaveCodec.DecodeResult.fail(SaveCodec.Problem.EMPTY, "leer")
	assert_eq(r.problem, SaveCodec.Problem.EMPTY)
	assert_eq(r.error, "leer")
	assert_null(r.state, "kein Spielstand bei Fehler")
	assert_false(r.migrated)


## M5.5 Teil 1: Version 2 mit Spielerposition und von Hand gefällten Bäumen.
func test_v1_migrates_to_current_at_base_camp() -> void:
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(
		'{"version": 1, "capital": 5, "felled": 1234}', null, 100.0
	)
	assert_true(r.ok, r.error)
	assert_true(r.migrated)
	assert_eq(r.state.version, GameState.SAVE_VERSION)
	assert_eq(r.state.host().x, 0.0, "alte Stände starten am Basislager")
	assert_eq(r.state.host().z, 0.0)
	assert_true(r.state.hand.is_empty())
	assert_eq(r.state.felled, 1234.0)


func test_v2_roundtrip_player_and_hand_felled() -> void:
	var s: GameState = GameState.new()
	s.felled = 99.0
	s.host().x = -123456.75
	s.host().z = 987654.5
	s.host().yaw = -2.5
	s.hand.add_tree(ForestCells.cell_key(-4, 9), 500.0)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(SaveCodec.serialize(s, 1.0), null, 1.0)
	assert_true(r.ok, r.error)
	assert_eq(r.state.host().x, -123456.75, "negative Koordinaten bleiben")
	assert_eq(r.state.host().z, 987654.5)
	assert_almost_eq(r.state.host().yaw, -2.5, 1e-12)
	# Seit v4 (kompakte Welt): Bitset je Chunk, roh bis zum Auflösen gegen die Welt.
	assert_eq(r.state.hand.tree_count(), 1, "Bit im Chunk-Bitset")
	assert_eq(JSON.stringify(r.state.hand.to_dict()), JSON.stringify(s.hand.to_dict()))
	var bad: GameState = GameState.from_dict(
		{"players": {"p-host": {"x": "a", "z": INF, "yaw": 1e9}}, "hand_felled": [1, 2]}
	)
	assert_eq(bad.host().x, 0.0)
	assert_eq(bad.host().z, 0.0)
	assert_between(bad.host().yaw, -PI, PI)
	assert_true(bad.hand.is_empty())
	var copy: GameState = s.copy()
	assert_eq(copy.hand.tree_count(), 1, "Kopie ist tief")
	assert_ne(copy.hand, s.hand)


func test_v3_migrates_to_compact_world() -> void:
	# v3 -> v4 (M5.5b Teil 3): andere, kleine Welt; Hand-Fällungen, Kerben, Positionen und
	# Feldbüro der alten Welt entfallen, die Wirtschaft bleibt.
	var text: String = (
		JSON
		. stringify(
			{
				"version": 3,
				"capital": 77.0,
				"felled": 5.0e6,
				"host_player": "p-host",
				"players":
				{"p-host": {"x": 250000.0, "z": -9000.0, "notch": [3, 4, 0.5], "vehicle": "v1"}},
				"vehicles": [["v1", "pickup", 250000.0, -9000.0, 0.0, "p-host", "p-host"]],
				"hand_felled":
				{"trees": [[1, 2, 300.0]], "swaths": [[5.0, 6.0, 30.0, 400.0, 200.0]]},
				"fleet": {"owned": ["pickup"], "office_rho": 33000.0},
				"world": {"seed": 20261128},
			}
		)
	)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, Defs.load_file(), 1.0)
	assert_true(r.ok, r.error)
	assert_eq(r.from_version, 3)
	assert_true(r.migrated)
	var st: GameState = r.state
	assert_eq(st.capital, 77.0, "Wirtschaft bleibt")
	assert_eq(st.felled, 5.0e6)
	assert_true(st.hand.is_empty(), "Hand-Fällungen der alten Welt entfallen")
	assert_eq(st.host().x, 0.0, "am Basislager")
	assert_eq(st.host().notch, 0.0, "keine Kerbe")
	assert_eq(st.host().vehicle, "", "zu Fuß")
	assert_eq(st.field_office_rho, 0.0, "Feldbüro wird neu platziert")
	assert_eq(st.concession_expansions, 0)
