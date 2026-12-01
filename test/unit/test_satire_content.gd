extends GutTest
## Satire-Inhalt (M4 Teil B): Wahrzeichen als Flächenvergleiche, je ein Erfolg und eine
## Ticker-Meldung, Ticker, Quartalsberichte und Baumarten-Zähler in balance.json samt
## Validator; DE-Texte vollständig und ohne Doppel.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const CSV_PATH: String = "res://data/i18n/strings.csv"

var defs: Defs
var de: Dictionary[String, String] = {}


func before_all() -> void:
	defs = Defs.load_file()
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() >= 2:
			de[line[0]] = line[1]


## Fixture plus zusätzliche Abschnitte.
func _defs_extra(extra: Dictionary) -> Defs:
	var d: Dictionary = Fixture.minimal_dict()
	d.merge(extra, true)
	return Defs.from_dict(d)


func _assert_error(d: Defs, fragment: String) -> void:
	assert_false(d.is_valid(), "Fehler erwartet: %s" % fragment)
	var found: bool = false
	for e: String in d.errors:
		found = found or e.contains(fragment)
	assert_true(found, "Meldung '%s' nicht in %s" % [fragment, str(d.errors)])


# --- Wahrzeichen ---------------------------------------------------------------------------


func test_landmarks_count_and_end() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	var n: int = defs.landmarks.size()
	assert_true(n >= 25 and n <= 30, "~25–30 Wahrzeichen (Plan 2.4), sind %d" % n)
	assert_eq(defs.landmarks[0].id, "football", "beginnt beim Fußballfeld")
	assert_eq(defs.landmarks[n - 1].id, "amazon")
	assert_eq(defs.landmarks[n - 1].trees, defs.target_trees, "endet mit dem ganzen Amazonas")


func test_landmarks_are_logarithmically_spread() -> void:
	# Jede Stufe mindestens ×1,25 und höchstens ×30 über der vorigen: nie zwei fast gleich
	# große Flächen hintereinander, nie eine riesige Lücke.
	for i: int in range(1, defs.landmarks.size()):
		var ratio: float = defs.landmarks[i].trees / defs.landmarks[i - 1].trees
		assert_true(
			ratio >= 1.25 and ratio <= 30.0,
			"%s -> %s ×%.2f" % [defs.landmarks[i - 1].id, defs.landmarks[i].id, ratio]
		)


func test_landmarks_are_whole_tree_counts_of_real_areas() -> void:
	# Schwellen = Fläche in km² × 70.000 Bäume/km², gerundet auf ganze Bäume.
	for lm: Defs.LandmarkDef in defs.landmarks:
		assert_eq(lm.trees, roundf(lm.trees), "%s: ganze Bäume" % lm.id)
		var km2: float = Reporting.area_km2(defs, lm.trees)
		assert_true(km2 > 0.005 and km2 < 6.0e6, "%s: %.4f km² plausibel" % [lm.id, km2])
	assert_almost_eq(Reporting.area_km2(defs, defs.landmarks[0].trees), 0.00714, 1e-5)


func test_every_landmark_has_achievement_and_ticker_text() -> void:
	var titles: Dictionary[String, String] = {}
	for lm: Defs.LandmarkDef in defs.landmarks:
		for key: String in [lm.name_key, lm.achievement_key, lm.ticker_key]:
			assert_ne(key, "", "%s: Key gesetzt" % lm.id)
			assert_true(de.has(key) and de[key].strip_edges() != "", "DE-Text für %s" % key)
		var title: String = de.get(lm.achievement_key, "") as String
		assert_false(titles.has(title), "Erfolg „%s“ doppelt" % title)
		titles[title] = lm.id
		var ticker: String = de.get(lm.ticker_key, "") as String
		assert_true(ticker.ends_with("."), "%s: ganzer Satz" % lm.ticker_key)


func test_no_real_companies_in_satire_texts() -> void:
	# Ton-Regeln (CLAUDE.md): keine realen Firmen oder Marken. Stichprobe typischer Namen.
	var banned: PackedStringArray = [
		"GmbH", " AG", "Inc.", "Ltd", "BASF", "RWE", "Amazon.com", "Tesla", "IKEA"
	]
	var keys: PackedStringArray = defs.referenced_keys()
	for k: String in keys:
		# Konzernstufen (M5.8, `docs/FORTSCHRITT.md` 13) sind nackte Rechtsformen als Titel
		# („GmbH in Gründung“), kein Firmenname.
		if k.begins_with("RANK_K"):
			continue
		var text: String = de.get(k, "") as String
		for b: String in banned:
			assert_false(text.contains(b), "%s enthält „%s“" % [k, b])


func test_satire_texts_are_unique() -> void:
	var seen: Dictionary[String, String] = {}
	var keys: PackedStringArray = []
	for m: Defs.TierTextDef in defs.ticker.messages:
		keys.append(m.key)
	for n: Defs.TierTextDef in defs.quarterly.notes:
		keys.append(n.key)
	for h: Defs.HeadlineDef in defs.quarterly.headlines:
		keys.append(h.key)
	for lm: Defs.LandmarkDef in defs.landmarks:
		keys.append(lm.ticker_key)
	for k: String in keys:
		var text: String = de.get(k, "") as String
		assert_ne(text, "", "DE-Text für %s" % k)
		assert_false(seen.has(text), "%s und %s gleich" % [k, seen.get(text, "")])
		seen[text] = k


# --- Ticker, Quartalsberichte, Baumarten ------------------------------------------------


func test_reporting_constants_from_plan() -> void:
	assert_eq(defs.reporting.species_total, 16000, "~16.000 Baumarten (Plan 1.3)")
	assert_eq(defs.reporting.trees_per_km2, 70000.0, "70.000 Bäume/km² (Plan 1.3)")
	assert_true(defs.reporting.species_notices.size() >= 4)


func test_quarterly_has_headline_for_every_kind_and_outlook_for_every_tier() -> void:
	assert_eq(defs.quarterly.interval_s, 900.0, "etwa alle 15 min (Plan 2.5)")
	assert_ne(defs.quarterly.ticker_key, "")
	for kind: String in Defs.QuarterlyDef.KINDS:
		var n: int = 0
		for h: Defs.HeadlineDef in defs.quarterly.headlines:
			n += 1 if h.kind == kind else 0
		assert_true(n >= 1, "Schlagzeile für %s" % kind)
	for tier: int in defs.producers.size() + 1:
		var notes: int = 0
		for t: Defs.TierTextDef in defs.quarterly.notes:
			notes += 1 if t.covers(tier) else 0
		assert_true(notes >= 2, "Stufe %d: mindestens zwei Anmerkungen" % tier)


func test_validator_rejects_bad_satire_sections() -> void:
	var heads: Array = [
		{"key": "H_A", "kind": "first"},
		{"key": "H_B", "kind": "record"},
		{"key": "H_C", "kind": "growth"},
		{"key": "H_D", "kind": "flat"},
	]
	_assert_error(
		_defs_extra({"ticker": {"messages": [{"key": "T_A", "tier_min": 2, "tier_max": 1}]}}),
		"ticker.messages[0].tier_max"
	)
	_assert_error(
		_defs_extra({"ticker": {"messages": [{"key": "T_A", "tier_min": 0, "tier_max": 99}]}}),
		"ticker.messages[0].tier_max"
	)
	_assert_error(
		_defs_extra(
			{
				"quarterly":
				{
					"interval_s": 900.0,
					"headlines": [{"key": "H_A", "kind": "bombastisch"}],
					"outlooks": [{"key": "O_A", "tier_min": 0, "tier_max": 3}],
				}
			}
		),
		"unbekannte Lage"
	)
	_assert_error(
		_defs_extra(
			{
				"quarterly":
				{
					"interval_s": 900.0,
					"headlines": heads,
					"outlooks": [{"key": "O_A", "tier_min": 0, "tier_max": 1}],
				}
			}
		),
		"kein Ausblick für Stufe 2"
	)
	_assert_error(
		_defs_extra({"quarterly": {"interval_s": 900.0, "headlines": [], "outlooks": []}}),
		"keine Schlagzeile"
	)
	_assert_error(
		_defs_extra(
			{
				"reporting":
				{
					"species_total": 100,
					"species_notices": [{"count": 50, "key": "S_A"}, {"count": 10, "key": "S_B"}],
				}
			}
		),
		"Anzahlen müssen aufsteigen"
	)
	_assert_error(
		_defs_extra({"reporting": {"species_loss_exponent": 0.0}}), "species_loss_exponent"
	)
	_assert_error(_defs_extra({"ticker": {"tippfehler": 1}}), "ticker.tippfehler: unbekanntes Feld")


func test_valid_satire_sections_in_fixture() -> void:
	var d: Defs = _defs_extra(
		{
			"reporting": {"species_total": 100, "species_notices": [{"count": 1, "key": "S"}]},
			"ticker":
			{"recent_memory": 0, "messages": [{"key": "T", "tier_min": 0, "tier_max": 3}]},
		}
	)
	assert_true(d.is_valid(), str(d.errors))
	assert_eq(d.reporting.species_notices[0].key, "S")
	assert_true("T" in d.referenced_keys())
