extends GutTest
## ProgressTrack: Log-Leiste (1 Baum -> Ziel), nächstes Wahrzeichen, Wahrzeichen-Balken,
## Skalenstriche. Fixture-Daten (Ziel 1e6, Wahrzeichen 500 und 1e6) und echte balance.json.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const EPS: float = 1e-12
const TARGET: float = 3.9e11

var defs: Defs


func before_each() -> void:
	defs = Fixture.minimal_defs()
	assert_eq(defs.errors, PackedStringArray(), "Fixture gültig")


func _lm(trees: Array[float]) -> Array[Defs.LandmarkDef]:
	var out: Array[Defs.LandmarkDef] = []
	for i: int in trees.size():
		var l: Defs.LandmarkDef = Defs.LandmarkDef.new()
		l.id = "l%d" % i
		l.name_key = "LM_%d" % i
		l.trees = trees[i]
		out.append(l)
	return out


# --- Log-Leiste ----------------------------------------------------------------------------


func test_log_fraction_endpoints() -> void:
	assert_eq(ProgressTrack.log_fraction(0.0, TARGET), 0.0, "0 Bäume = 0")
	assert_eq(ProgressTrack.log_fraction(TARGET, TARGET), 1.0, "Ziel = genau 1")
	assert_eq(ProgressTrack.log_fraction(TARGET * 2.0, TARGET), 1.0, "über dem Ziel gekappt")
	var one: float = ProgressTrack.log_fraction(1.0, TARGET)
	assert_gt(one, 0.0, "ein Baum ist sichtbar mehr als nichts")
	assert_almost_eq(one, log(2.0) / log(1.0 + TARGET), EPS, "Formel ln(1+f)/ln(1+Ziel)")


func test_log_fraction_invalid_inputs() -> void:
	assert_eq(ProgressTrack.log_fraction(-5.0, TARGET), 0.0, "negativ = 0")
	assert_eq(ProgressTrack.log_fraction(NAN, TARGET), 0.0, "NaN = 0")
	assert_eq(ProgressTrack.log_fraction(INF, TARGET), 1.0, "unendlich = voll")
	assert_eq(ProgressTrack.log_fraction(10.0, 0.0), 0.0, "Ziel 0")
	assert_eq(ProgressTrack.log_fraction(10.0, -1.0), 0.0, "Ziel negativ")
	assert_eq(ProgressTrack.log_fraction(10.0, INF), 0.0, "Ziel unendlich")


func test_log_fraction_is_monotonic_and_decades_equal_width() -> void:
	var prev: float = -1.0
	var v: float = 1.0
	var widths: PackedFloat64Array = []
	while v <= 1e11:
		var f: float = ProgressTrack.log_fraction(v, TARGET)
		assert_gt(f, prev, "steigt bei %s" % v)
		if v >= 1e4:
			widths.append(f - ProgressTrack.log_fraction(v / 10.0, TARGET))
		prev = f
		v *= 10.0
	# Ab 10.000 Bäumen ist jede Zehnerpotenz praktisch gleich breit (ln(1+f) ≈ ln f).
	for w: float in widths:
		assert_almost_eq(w, log(10.0) / log(1.0 + TARGET), 1e-4)


func test_trees_at_fraction_inverts_log_fraction() -> void:
	for f: float in [1.0, 10.0, 500.0, 2.5e6, 7.7e9, 3.0e11]:
		var frac: float = ProgressTrack.log_fraction(f, TARGET)
		var back: float = ProgressTrack.trees_at_fraction(frac, TARGET)
		assert_almost_eq(back / f, 1.0, 1e-9, "Rundlauf %s" % f)
	assert_eq(ProgressTrack.trees_at_fraction(0.0, TARGET), 0.0)
	assert_eq(ProgressTrack.trees_at_fraction(-1.0, TARGET), 0.0)
	assert_eq(ProgressTrack.trees_at_fraction(1.0, TARGET), TARGET)
	assert_eq(ProgressTrack.trees_at_fraction(0.5, 0.0), 0.0)


# --- Wahrzeichen ---------------------------------------------------------------------------


func test_next_landmark_index() -> void:
	var lms: Array[Defs.LandmarkDef] = _lm([500.0, 4000.0, 1e6])
	assert_eq(ProgressTrack.next_landmark_index(0.0, lms), 0)
	assert_eq(ProgressTrack.next_landmark_index(499.9, lms), 0)
	assert_eq(ProgressTrack.next_landmark_index(500.0, lms), 1, "genau auf der Schwelle = erreicht")
	assert_eq(ProgressTrack.next_landmark_index(3999.0, lms), 1)
	assert_eq(ProgressTrack.next_landmark_index(4000.0, lms), 2)
	assert_eq(ProgressTrack.next_landmark_index(1e6, lms), -1, "alle erreicht")
	assert_eq(ProgressTrack.next_landmark_index(-3.0, lms), 0, "negativ zählt als 0")
	assert_eq(ProgressTrack.next_landmark_index(NAN, lms), 0, "NaN zählt als 0")
	assert_eq(ProgressTrack.next_landmark_index(10.0, _lm([])), -1, "keine Wahrzeichen")


func test_segment_fraction() -> void:
	assert_eq(ProgressTrack.segment_fraction(0.0, 0.0, 500.0), 0.0)
	assert_eq(ProgressTrack.segment_fraction(500.0, 0.0, 500.0), 1.0)
	assert_eq(ProgressTrack.segment_fraction(600.0, 0.0, 500.0), 1.0, "gekappt")
	assert_eq(ProgressTrack.segment_fraction(100.0, 500.0, 1000.0), 0.0, "vor dem Abschnitt")
	var mid: float = ProgressTrack.segment_fraction(1000.0, 100.0, 10000.0)
	assert_almost_eq(mid, 0.5, 1e-3, "logarithmisch: Mitte zwischen 100 und 10.000 ist 1.000")
	assert_eq(ProgressTrack.segment_fraction(5.0, 10.0, 10.0), 0.0, "leerer Abschnitt, davor")
	assert_eq(ProgressTrack.segment_fraction(10.0, 10.0, 10.0), 1.0, "leerer Abschnitt, erreicht")


func test_compute_view_with_fixture() -> void:
	var v: ProgressTrack.View = ProgressTrack.compute(100.0, defs.target_trees, defs.landmarks)
	assert_eq(v.next_index, 0)
	assert_eq(v.next_name_key, "LM_FOOTBALL_NAME")
	assert_eq(v.next_trees, 500.0)
	assert_eq(v.prev_trees, 0.0)
	assert_eq(v.trees_to_next, 400.0)
	assert_eq(v.reached_count, 0)
	assert_eq(v.landmark_count, 2)
	assert_almost_eq(v.landmark_fraction, log(101.0) / log(501.0), EPS)
	assert_almost_eq(v.log_fraction, log(101.0) / log(1.0 + 1e6), EPS)

	v = ProgressTrack.compute(500.0, defs.target_trees, defs.landmarks)
	assert_eq(v.next_index, 1, "Fußballfeld erreicht")
	assert_eq(v.reached_count, 1)
	assert_eq(v.prev_trees, 500.0)
	assert_eq(v.trees_to_next, 1e6 - 500.0)
	assert_eq(v.landmark_fraction, 0.0, "neuer Abschnitt beginnt bei 0")


func test_compute_view_all_reached() -> void:
	var v: ProgressTrack.View = ProgressTrack.compute(1e6, defs.target_trees, defs.landmarks)
	assert_eq(v.next_index, -1)
	assert_eq(v.next_name_key, "")
	assert_eq(v.trees_to_next, 0.0)
	assert_eq(v.reached_count, 2)
	assert_eq(v.prev_trees, 1e6)
	assert_eq(v.landmark_fraction, 1.0)
	assert_eq(v.log_fraction, 1.0)


func test_compute_view_without_landmarks() -> void:
	var v: ProgressTrack.View = ProgressTrack.compute(10.0, 1000.0, _lm([]))
	assert_eq(v.next_index, -1)
	assert_eq(v.reached_count, 0)
	assert_eq(v.landmark_count, 0)
	assert_eq(v.prev_trees, 0.0)


# --- Skala ---------------------------------------------------------------------------------


func test_decade_values() -> void:
	var d: PackedFloat64Array = ProgressTrack.decade_values(TARGET)
	assert_eq(d.size(), 12, "1 bis 1e11")
	assert_eq(d[0], 1.0)
	assert_almost_eq(d[11] / 1e11, 1.0, 1e-12)
	assert_eq(
		ProgressTrack.decade_values(1000.0).size(), 4, "1, 10, 100, 1000 (Ziel genau getroffen)"
	)
	assert_eq(ProgressTrack.decade_values(0.5).size(), 0)
	assert_eq(ProgressTrack.decade_values(NAN).size(), 0)
	assert_eq(ProgressTrack.decade_values(INF).size(), 0)


func test_landmark_fractions_real_data() -> void:
	var real: Defs = Defs.load_file()
	assert_true(real.is_valid(), str(real.errors))
	var fr: PackedFloat64Array = ProgressTrack.landmark_fractions(real.landmarks, real.target_trees)
	assert_eq(fr.size(), real.landmarks.size())
	for i: int in range(1, fr.size()):
		assert_gt(fr[i], fr[i - 1], "aufsteigend")
	assert_eq(fr[fr.size() - 1], 1.0, "letztes Wahrzeichen = ganzer Amazonas")
	# Plan 2.4: Wahrzeichen über die ganze Leiste verteilt, nicht alle am Ende.
	assert_lt(fr[0], 0.3, "erstes Wahrzeichen früh auf der Leiste")
