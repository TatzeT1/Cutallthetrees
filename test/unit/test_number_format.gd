extends GutTest
## NumberFormat: Locale DE/EN, Kurzschreibweise, wissenschaftlich/technisch, Hinweis ab
## 1e15, Prozent-Gag und Grenzfälle.

const NB: String = " "
const TARGET: float = 3.9e11


func _de(notation: NumberFormat.Notation = NumberFormat.Notation.SHORT) -> NumberFormat:
	return NumberFormat.new("de", notation)


func _en(notation: NumberFormat.Notation = NumberFormat.Notation.SHORT) -> NumberFormat:
	return NumberFormat.new("en", notation)


func test_locale_detection() -> void:
	assert_true(NumberFormat.new("de").is_german())
	assert_true(NumberFormat.new("de_DE").is_german())
	assert_true(NumberFormat.new("DE_at").is_german())
	assert_false(NumberFormat.new("en_US").is_german())
	assert_false(NumberFormat.new("fr").is_german(), "unbekannt -> EN")
	assert_false(NumberFormat.new("").is_german())
	var nf: NumberFormat = _en()
	nf.set_locale("de")
	assert_eq(nf.number(1234.0), "1,23" + NB + "Tsd.", "Umschalten zur Laufzeit")


func test_small_numbers_de() -> void:
	var nf: NumberFormat = _de()
	assert_eq(nf.number(0.0), "0")
	assert_eq(nf.number(5.0), "5")
	assert_eq(nf.number(12.5), "12,5")
	assert_eq(nf.number(1.234), "1,23")
	assert_eq(nf.number(0.25), "0,25")
	assert_eq(nf.number(0.003), "0,003")
	assert_eq(nf.number(999.0), "999")
	assert_eq(nf.number(99.94), "99,9")
	assert_eq(nf.number(-0.0), "0")


func test_small_numbers_en() -> void:
	var nf: NumberFormat = _en()
	assert_eq(nf.number(12.5), "12.5")
	assert_eq(nf.number(0.25), "0.25")
	assert_eq(nf.number(999.0), "999")


func test_short_de() -> void:
	var nf: NumberFormat = _de()
	assert_eq(nf.number(1000.0), "1,00" + NB + "Tsd.")
	assert_eq(nf.number(1234.0), "1,23" + NB + "Tsd.")
	assert_eq(nf.number(12345.0), "12,3" + NB + "Tsd.")
	assert_eq(nf.number(123456.0), "123" + NB + "Tsd.")
	assert_eq(nf.number(1.5e6), "1,50" + NB + "Mio.")
	assert_eq(nf.number(2.5e9), "2,50" + NB + "Mrd.")
	assert_eq(nf.number(TARGET), "390" + NB + "Mrd.")
	assert_eq(nf.number(1e12), "1,00" + NB + "Bio.")
	assert_eq(nf.number(6e14), "600" + NB + "Bio.")
	assert_eq(nf.number(1e15), "1,00" + NB + "Brd.")
	assert_eq(nf.number(1e18), "1,00" + NB + "Trill.")
	assert_eq(nf.number(-1234.0), "-1,23" + NB + "Tsd.")


func test_short_en() -> void:
	var nf: NumberFormat = _en()
	assert_eq(nf.number(1234.0), "1.23K")
	assert_eq(nf.number(12345.0), "12.3K")
	assert_eq(nf.number(1.5e6), "1.50M")
	assert_eq(nf.number(TARGET), "390B")
	assert_eq(nf.number(1e12), "1.00T")
	assert_eq(nf.number(1e15), "1.00Qa")
	assert_eq(nf.number(-2.5e9), "-2.50B")


func test_rounding_rolls_over_to_next_group() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.number(999.9996), "1,00" + NB + "Tsd.")
	assert_eq(de.number(999_999.0), "1,00" + NB + "Mio.")
	assert_eq(de.number(999_600.0), "1,00" + NB + "Mio.")
	assert_eq(de.number(999_400.0), "999" + NB + "Tsd.")
	assert_eq(de.number(9.996e8), "1,00" + NB + "Mrd.")
	assert_eq(_en().number(999_999_999_999.0), "1.00T")


func test_beyond_suffix_table_falls_back_to_scientific() -> void:
	assert_eq(_de().number(1.234e21), "1,23e21")
	assert_eq(_en().number(5e30), "5.00e30")
	assert_eq(_de().number(9.9996e20), "1,00e21", "Überlauf beim Runden")


func test_scientific() -> void:
	var de: NumberFormat = _de(NumberFormat.Notation.SCIENTIFIC)
	assert_eq(de.number(1234.0), "1,23e3")
	assert_eq(de.number(1.234e15), "1,23e15")
	assert_eq(de.number(999_600.0), "1,00e6")
	assert_eq(de.number(12.5), "12,5", "unter 1000 normal")
	var en: NumberFormat = _en(NumberFormat.Notation.SCIENTIFIC)
	assert_eq(en.number(TARGET), "3.90e11")
	assert_eq(en.number(-TARGET), "-3.90e11")


func test_engineering() -> void:
	var de: NumberFormat = _de(NumberFormat.Notation.ENGINEERING)
	assert_eq(de.number(1234.0), "1,23e3")
	assert_eq(de.number(123456.0), "123e3")
	assert_eq(de.number(1.234e16), "12,3e15")
	assert_eq(de.number(TARGET), "390e9")
	assert_eq(de.number(999_600.0), "1,00e6")
	assert_eq(_en(NumberFormat.Notation.ENGINEERING).number(4.5e7), "45.0e6")


func test_no_plural_dependency() -> void:
	# CSV kann keine Pluralformen: 1 und 2 Millionen benutzen dieselbe Abkürzung.
	for nf: NumberFormat in [_de(), _en()]:
		var one: String = nf.number(1e6)
		var two: String = nf.number(2e6)
		assert_eq(one.substr(4), two.substr(4), "gleiche Abkürzung: %s / %s" % [one, two])
		assert_eq(nf.number(1e9).substr(4), nf.number(7e9).substr(4))


func test_integer_grouping() -> void:
	assert_eq(_de().integer(TARGET), "390.000.000.000")
	assert_eq(_en().integer(TARGET), "390,000,000,000")
	assert_eq(_de().integer(999.0), "999")
	assert_eq(_de().integer(1000.0), "1.000")
	assert_eq(_de().integer(-1234.4), "-1.234")
	assert_eq(_de().integer(-0.4), "0")
	assert_eq(_de().integer(0.5), "1", "kaufmännisch gerundet")
	assert_eq(_en().integer(1e20), "100,000,000,000,000,000,000")


func test_money() -> void:
	assert_eq(_de().money(1.5e6), "1,50" + NB + "Mio." + NB + "$")
	assert_eq(_de().money(12.0), "12" + NB + "$")
	assert_eq(_en().money(1.5e6), "$1.50M")
	assert_eq(_en().money(-5.0), "-$5")
	assert_eq(_en().money(0.25), "$0.25")


func test_invalid_values() -> void:
	var nf: NumberFormat = _de()
	assert_eq(nf.number(NAN), NumberFormat.INVALID)
	assert_eq(nf.number(INF), "∞")
	assert_eq(nf.number(-INF), "-∞")
	assert_eq(nf.integer(NAN), NumberFormat.INVALID)
	assert_eq(nf.money(NAN), NumberFormat.INVALID)
	assert_eq(nf.percent_remaining(NAN, TARGET), NumberFormat.INVALID)
	assert_eq(nf.percent_remaining(1.0, 0.0), NumberFormat.INVALID)
	assert_eq(nf.percent_remaining(1.0, INF), NumberFormat.INVALID)


func test_notation_hint_from_1e15() -> void:
	var nf: NumberFormat = _de()
	assert_false(nf.wants_notation_hint(9.99e14))
	assert_true(nf.wants_notation_hint(1e15))
	assert_true(nf.wants_notation_hint(-2e15))
	nf.notation = NumberFormat.Notation.SCIENTIFIC
	assert_false(nf.wants_notation_hint(1e16), "schon umgeschaltet: kein Hinweis")
	assert_eq(NumberFormat.HINT_KEY, "NUM_HINT_SCIENTIFIC")


func test_hint_key_is_translated() -> void:
	TranslationServer.set_locale("de")
	assert_ne(tr(NumberFormat.HINT_KEY), NumberFormat.HINT_KEY, "DE-Text in strings.csv")
	TranslationServer.set_locale("en")
	assert_ne(tr(NumberFormat.HINT_KEY), NumberFormat.HINT_KEY, "EN-Text in strings.csv")


func test_percent_gag_examples() -> void:
	var de: NumberFormat = _de()
	# Plan 2.4: „99,9999997 % Regenwald übrig“ (ca. 1.170 von 390 Mrd. Bäumen).
	assert_eq(de.percent_remaining(1170.0, TARGET), "99,9999997" + NB + "%")
	assert_eq(de.percent_remaining(117.0, TARGET), "99,99999997" + NB + "%")
	assert_eq(de.percent_remaining(1.0, TARGET), "99,9999999997" + NB + "%")
	assert_eq(de.percent_remaining(0.0, TARGET), "100,00" + NB + "%")
	assert_eq(de.percent_remaining(TARGET / 2.0, TARGET), "50,00" + NB + "%")
	assert_eq(de.percent_remaining(TARGET * 0.068, TARGET), "93,20" + NB + "%")
	assert_eq(de.percent_remaining(TARGET - 1.0, TARGET), "0,0000000002" + NB + "%")
	assert_eq(de.percent_remaining(TARGET, TARGET), "0,00" + NB + "%")
	assert_eq(_en().percent_remaining(1170.0, TARGET), "99.9999997%")


func test_click_gain_hides_values_below_threshold() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.click_gain(0.0, 0.00392), "", "Zahnstocher-Kerbe schwebt nicht")
	assert_eq(de.click_gain(0.0, 0.5), "", "rostige Axt: noch kein ganzer Baum")
	assert_eq(de.click_gain(0.001, 0.2), "", "Bruchteil eines Cents")
	assert_eq(de.click_gain(-3.0, -0.004), "", "nie negativ")
	assert_eq(de.click_gain(NAN, NAN), "")
	assert_eq(de.click_gain(0.0, 1.5), "+1,5")
	assert_eq(de.click_gain(0.48, 0.00392), "+" + de.money(0.48), "Geld vor Bäumen")


func test_percent_clamps_out_of_range() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.percent_remaining(-5.0, TARGET), "100,00" + NB + "%")
	assert_eq(de.percent_remaining(TARGET * 2.0, TARGET), "0,00" + NB + "%")


func test_percent_never_shows_100_or_0_wrongly() -> void:
	# Ein gefällter Bruchteil eines Baums darf nie als „100 %“ erscheinen, ein stehender
	# Rest nie als „0 %“, und die Zahl darf höchstens 10^-d vom echten Wert abweichen.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4711
	var de: NumberFormat = _de()
	for i: int in range(2000):
		var felled: float = pow(10.0, rng.randf_range(-3.0, 11.59))
		if i % 2 == 1:
			felled = TARGET - felled
		felled = clampf(felled, 1e-3, TARGET - 1e-3)
		var text: String = de.percent_remaining(felled, TARGET)
		var number_part: String = text.trim_suffix(NB + "%").replace(",", ".")
		var shown: float = number_part.to_float()
		var decimals: int = NumberFormat.percent_decimals(felled, TARGET)
		var truth: float = (TARGET - felled) / TARGET * 100.0
		assert_lt(shown, 100.0, "nie 100 %% bei gefällt=%s (%s)" % [felled, text])
		assert_gt(shown, 0.0, "nie 0 %% bei gefällt=%s (%s)" % [felled, text])
		if decimals < NumberFormat.MAX_PERCENT_DECIMALS:
			assert_almost_eq(shown, truth, pow(10.0, -decimals) * 1.0001, text)
		if is_failing():
			return


func test_percent_decimals() -> void:
	assert_eq(NumberFormat.percent_decimals(0.0, TARGET), 2)
	assert_eq(NumberFormat.percent_decimals(1170.0, TARGET), 7)
	assert_eq(NumberFormat.percent_decimals(TARGET / 2.0, TARGET), 2)
	assert_eq(NumberFormat.percent_decimals(1e-6, TARGET), NumberFormat.MAX_PERCENT_DECIMALS)
	assert_eq(NumberFormat.percent_decimals(NAN, TARGET), 2)
	assert_eq(NumberFormat.percent_decimals(TARGET * 0.001, TARGET), 2)
	assert_eq(NumberFormat.percent_decimals(TARGET * 0.00005, TARGET), 3)


func test_compact_drops_trailing_zeros() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.compact(1.0), "1")
	assert_eq(de.compact(1000.0), "1" + NB + "Tsd.")
	assert_eq(de.compact(1e6), "1" + NB + "Mio.")
	assert_eq(de.compact(1.5e6), "1,5" + NB + "Mio.")
	assert_eq(de.compact(TARGET), "390" + NB + "Mrd.")
	assert_eq(de.compact(12.5), "12,5")
	assert_eq(de.compact(-2000.0), "-2" + NB + "Tsd.")
	var en: NumberFormat = _en()
	assert_eq(en.compact(1000.0), "1K")
	assert_eq(en.compact(2.5e9), "2.5B")
	assert_eq(en.compact(TARGET), "390B")
	assert_eq(_en(NumberFormat.Notation.SCIENTIFIC).compact(1e9), "1e9")
	assert_eq(_de(NumberFormat.Notation.SCIENTIFIC).compact(2.5e9), "2,5e9")
	assert_eq(de.compact(NAN), NumberFormat.INVALID)


func test_duration() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.duration(0.0), "0" + NB + "s")
	assert_eq(de.duration(45.9), "45" + NB + "s", "abgerundet")
	assert_eq(de.duration(185.0), "3" + NB + "min 05" + NB + "s")
	assert_eq(de.duration(7620.0), "2" + NB + "h 07" + NB + "min", "ab 1 h ohne Sekunden")
	assert_eq(de.duration(7200.0), "2" + NB + "h 00" + NB + "min")
	assert_eq(de.duration(-5.0), "0" + NB + "s", "negativ = 0")
	assert_eq(de.duration(NAN), "0" + NB + "s")
	assert_eq(de.duration(INF), "0" + NB + "s")
	assert_eq(de.duration(1234.0 * 3600.0), "1.234" + NB + "h")
	assert_eq(_en().duration(185.0), "3" + NB + "min 05" + NB + "s", "Einheiten sprachneutral")


func test_distance() -> void:
	var de: NumberFormat = _de()
	assert_eq(de.distance(500.0), "500" + NB + "m")
	assert_eq(de.distance(0.4), "0" + NB + "m")
	assert_eq(de.distance(2000.0), "2" + NB + "km")
	assert_eq(de.distance(2500.0), "2,5" + NB + "km")
	assert_eq(de.distance(1.0e6), "1.000" + NB + "km")
	assert_eq(_en().distance(2500.0), "2.5" + NB + "km")
	assert_eq(_en().distance(1.0e6), "1,000" + NB + "km")
	assert_eq(de.distance(-3.0), "0" + NB + "m")
	assert_eq(de.distance(NAN), "0" + NB + "m")
