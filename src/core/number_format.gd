class_name NumberFormat
extends RefCounted
## Zahlenformat für die Anzeige (Plan 3.5). Reine Logik, keine Nodes, kein Zugriff auf
## den TranslationServer: Die Sprache wird von außen gesetzt (z. B. aus
## [method TranslationServer.get_locale]), damit das Ergebnis testbar und
## deterministisch ist.
##
## - Kurzschreibweise ([constant Notation.SHORT]): DE mit Dezimalkomma und
##   „Tsd./Mio./Mrd./Bio.“, EN mit Dezimalpunkt und „K/M/B/T“. Jenseits der Tabelle
##   wird automatisch wissenschaftlich formatiert.
## - Wissenschaftlich ([constant Notation.SCIENTIFIC]): „1,23e15“.
## - Technisch ([constant Notation.ENGINEERING]): Exponent ist ein Vielfaches von 3,
##   „12,3e15“.
## - Ab [constant HINT_THRESHOLD] meldet [method wants_notation_hint], dass die UI auf
##   die Umschaltung hinweisen soll (Text unter [constant HINT_KEY] in strings.csv).
##
## Die Abkürzungen sind Teil der Zahlenschreibweise der Sprache (wie Dezimal- und
## Tausendertrenner) und hängen nie von der Anzahl ab: „1,00 Mio.“ und „2,00 Mio.“
## benutzen dieselbe Abkürzung (CSV-Übersetzungen kennen keine Pluralformen).

enum Notation { SHORT, SCIENTIFIC, ENGINEERING }

## Ab diesem Betrag schlägt die UI wissenschaftliche Notation vor (Plan 2.6).
const HINT_THRESHOLD: float = 1e15
## Übersetzungs-Key des Hinweistexts.
const HINT_KEY: String = "NUM_HINT_SCIENTIFIC"
## Maximale Nachkommastellen beim Prozent-Gag (mehr gibt float64 nicht sauber her).
const MAX_PERCENT_DECIMALS: int = 12
## Minimale Nachkommastellen beim Prozent-Gag.
const MIN_PERCENT_DECIMALS: int = 2
## Schwebende Zahl beim Schlag (Änderungslog 2026-11-30): Geld erst ab einem Cent, Bäume erst
## ab einem ganzen Baum je Schlag. Darunter zeigt der Fortschrittsring der Kerbe den Schlag;
## „+0,00392“ (Kerben-Gutschrift des Zahnstochers, 1/255 Baum) sagt niemandem etwas.
const FLOAT_MIN_MONEY: float = 0.005
const FLOAT_MIN_TREES: float = 1.0
## Geschütztes Leerzeichen (DE: zwischen Zahl und Abkürzung bzw. Einheit).
const NBSP: String = " "
## Anzeige für ungültige Werte (NaN).
const INVALID: String = "–"

## Abkürzungen je 10^3-Gruppe (Index 1 = Tausend). Leere Gruppe 0 = ohne Abkürzung.
const SUFFIXES_DE: PackedStringArray = ["", "Tsd.", "Mio.", "Mrd.", "Bio.", "Brd.", "Trill."]
const SUFFIXES_EN: PackedStringArray = ["", "K", "M", "B", "T", "Qa", "Qi"]

## Sprache ("de" oder "en"); alles andere fällt auf "en" zurück.
var language: String = "en"
var notation: Notation = Notation.SHORT
## Signifikante Stellen für abgekürzte und wissenschaftliche Zahlen.
var significant: int = 3


func _init(locale: String = "en", p_notation: Notation = Notation.SHORT) -> void:
	set_locale(locale)
	notation = p_notation


## Setzt die Sprache aus einem Locale-Code ("de", "de_DE", "en_US", …).
func set_locale(locale: String) -> void:
	language = "de" if locale.to_lower().begins_with("de") else "en"


## true für deutsche Schreibweise.
func is_german() -> bool:
	return language == "de"


## Allgemeine Zahl (Bäume, Bäume/s, Kapital ohne Währung).
func number(value: float) -> String:
	if is_nan(value):
		return INVALID
	if is_inf(value):
		return "-∞" if value < 0.0 else "∞"
	var neg: String = "-" if value < 0.0 else ""
	return neg + _format_abs(absf(value))


## Wie [method number], aber ohne abschließende Nullen der Mantisse ("1 Tsd.", "390 Mrd.",
## "1,5 Mio.", "1e9"). Für Achsenbeschriftungen; im HUD bleibt [method number] mit fester
## Stellenzahl, damit laufende Werte nicht springen.
func compact(value: float) -> String:
	var text: String = number(value)
	var sep: String = _decimal_sep()
	var i: int = text.find(sep)
	if i < 0:
		return text
	var j: int = i + 1
	while j < text.length() and text[j] >= "0" and text[j] <= "9":
		j += 1
	var digits: String = text.substr(i + 1, j - i - 1).rstrip("0")
	var head: String = text.substr(0, i) + (sep + digits if digits != "" else "")
	return head + text.substr(j)


## Ganzzahl mit Tausendertrennern, ohne Abkürzung ("390.000.000.000").
func integer(value: float) -> String:
	if is_nan(value):
		return INVALID
	if is_inf(value):
		return "-∞" if value < 0.0 else "∞"
	var rounded: float = roundf(absf(value))
	var neg: String = "-" if value < 0.0 and rounded > 0.0 else ""
	return neg + _group_digits("%.0f" % rounded)


## Geldbetrag in Dollar: DE "1,23 Mio. $", EN "$1.23M".
func money(value: float) -> String:
	if is_nan(value):
		return INVALID
	if is_german():
		return number(value) + NBSP + "$"
	var neg: String = "-" if value < 0.0 else ""
	return neg + "$" + number(absf(value))


## Zeitdauer, abgerundet auf ganze Sekunden: "45 s", "3 min 05 s", "2 h 07 min" (ab einer
## Stunde ohne Sekunden), ab 100 h "123 h". Die Einheitenzeichen h/min/s sind in DE und EN
## gleich (Zahlenschreibweise, siehe Plan-Änderungslog M1). Negative oder ungültige Werte
## gelten als 0 s.
func duration(seconds: float) -> String:
	var total: int = floori(seconds) if seconds > 0.0 and is_finite(seconds) else 0
	var h: int = floori(total / 3600.0)
	var m: int = floori((total % 3600) / 60.0)
	var s: int = total % 60
	if h >= 100:
		return integer(h) + NBSP + "h"
	if h > 0:
		return "%d%sh %02d%smin" % [h, NBSP, m, NBSP]
	if m > 0:
		return "%d%smin %02d%ss" % [m, NBSP, s, NBSP]
	return "%d%ss" % [s, NBSP]


## Strecke für die Maßstabsangabe (M3): unter 1 km in Metern, darüber in Kilometern
## („500 m“, „2 km“, „1.200 km“, „2,5 km“). m/km sind wie h/min Teil der Zahlenschreibweise.
func distance(meters: float) -> String:
	var m: float = meters if meters > 0.0 and is_finite(meters) else 0.0
	if m < 1000.0:
		return integer(roundf(m)) + NBSP + "m"
	var km: float = m / 1000.0
	if absf(km - roundf(km)) < 1e-6:
		return integer(roundf(km)) + NBSP + "km"
	return ("%.1f" % km).replace(".", _decimal_sep()) + NBSP + "km"


## Text der schwebenden Zahl zu einem Schlag mit Ertrag [param earned] und [param trees]
## Bäumen: "+0,48 $" bzw. "+1,5"; leer, wenn beides unter der Anzeigeschwelle liegt
## ([constant FLOAT_MIN_MONEY], [constant FLOAT_MIN_TREES]) oder negativ ist.
func click_gain(earned: float, trees: float) -> String:
	if is_finite(earned) and earned >= FLOAT_MIN_MONEY:
		return "+" + money(earned)
	if is_finite(trees) and trees >= FLOAT_MIN_TREES:
		return "+" + number(trees)
	return ""


## true, wenn die UI bei diesem Betrag auf die Umschaltung zur wissenschaftlichen
## Notation hinweisen soll (nur in der Kurzschreibweise).
func wants_notation_hint(value: float) -> bool:
	return notation == Notation.SHORT and absf(value) >= HINT_THRESHOLD


## Der Prozent-Gag: verbleibender Regenwald, z. B. "99,9999997 %". Berechnet direkt aus
## Rest/Ziel (nicht als 100 − x) und mit so vielen Nachkommastellen, dass die erste
## gültige Ziffer des gefällten bzw. verbleibenden Anteils sichtbar ist. Es wird
## abgerundet: Ist ein Baum gefallen, steht nie "100 %"; steht noch ein Baum, nie "0 %".
func percent_remaining(felled: float, target: float) -> String:
	if not is_finite(felled) or not is_finite(target) or target <= 0.0:
		return INVALID
	var f: float = clampf(felled, 0.0, target)
	var decimals: int = percent_decimals(f, target)
	var scale: float = pow(10.0, decimals)
	var rest_fraction: float = (target - f) / target
	# Der Faktor gleicht Rundungsfehler der Division aus (99,99999997 darf nicht als
	# 99,99999996 erscheinen, nur weil 1 - 3e-10 als float knapp darunter liegt).
	var units: float = floorf(rest_fraction * 100.0 * scale * (1.0 + 1e-15))
	# Abrunden darf weder einen gefällten noch einen stehenden Baum verschlucken.
	if f > 0.0:
		units = minf(units, 100.0 * scale - 1.0)
	if f < target:
		units = maxf(units, 1.0)
	var int_part: float = floorf(units / scale)
	var frac_part: float = units - int_part * scale
	var text: String = "%.0f" % int_part
	if decimals > 0:
		var frac_text: String = ("%.0f" % frac_part).lpad(decimals, "0")
		text += _decimal_sep() + frac_text
	return text + (NBSP + "%" if is_german() else "%")


## Anzahl der Nachkommastellen für [method percent_remaining].
static func percent_decimals(felled: float, target: float) -> int:
	if not is_finite(felled) or not is_finite(target) or target <= 0.0:
		return MIN_PERCENT_DECIMALS
	var f: float = clampf(felled, 0.0, target)
	var decimals: int = MIN_PERCENT_DECIMALS
	var felled_pct: float = f / target * 100.0
	var rest_pct: float = (target - f) / target * 100.0
	for pct: float in [felled_pct, rest_pct]:
		if pct > 0.0 and pct < 100.0:
			decimals = maxi(decimals, _decimals_for_first_digit(pct))
	return mini(decimals, MAX_PERCENT_DECIMALS)


## Kleinste Stellenzahl d mit 10^-d <= pct (erste gültige Ziffer sichtbar).
static func _decimals_for_first_digit(pct: float) -> int:
	var d: int = maxi(0, ceili(-log(pct) / log(10.0)))
	while d > 0 and pow(10.0, -(d - 1)) <= pct:
		d -= 1
	while d < MAX_PERCENT_DECIMALS and pow(10.0, -d) > pct:
		d += 1
	return d


func _format_abs(a: float) -> String:
	if a < 1000.0:
		return _plain(a)
	match notation:
		Notation.SCIENTIFIC:
			return _scientific(a, 1)
		Notation.ENGINEERING:
			return _scientific(a, 3)
	return _short(a)


## Kleine Zahlen (< 1000): ganze Zahlen ohne Nachkommastellen, sonst bis zu
## [member significant] Stellen, abschließende Nullen entfernt.
func _plain(a: float) -> String:
	if a == floorf(a):
		return "%.0f" % a
	var decimals: int
	if a >= 1.0:
		decimals = maxi(0, significant - (_exponent10(a) + 1))
	else:
		decimals = clampi(significant - 1 - _exponent10(a), 2, 9)
	var text: String = ("%." + str(decimals) + "f") % a
	if text.contains("."):
		text = text.rstrip("0").trim_suffix(".")
	if text.begins_with("1000"):
		return _format_abs(1000.0)
	return text.replace(".", _decimal_sep())


func _short(a: float) -> String:
	var suffixes: PackedStringArray = SUFFIXES_DE if is_german() else SUFFIXES_EN
	var group: int = floori(_exponent10(a) / 3.0)
	var mantissa_text: String = _mantissa_text(a / pow(10.0, group * 3), 1000.0)
	if mantissa_text == "":
		group += 1
		mantissa_text = _mantissa_text(1.0, 1000.0)
	if group >= suffixes.size():
		return _scientific(a, 1)
	var sep: String = NBSP if is_german() else ""
	return mantissa_text.replace(".", _decimal_sep()) + sep + suffixes[group]


## Wissenschaftlich (step 1) oder technisch (step 3).
func _scientific(a: float, step: int) -> String:
	var exp10: int = floori(_exponent10(a) / float(step)) * step
	var limit: float = pow(10.0, step)
	var mantissa_text: String = _mantissa_text(a / pow(10.0, exp10), limit)
	if mantissa_text == "":
		exp10 += step
		mantissa_text = _mantissa_text(1.0, limit)
	return mantissa_text.replace(".", _decimal_sep()) + "e" + str(exp10)


## Mantisse mit [member significant] Stellen. Liefert "", wenn das Runden die Grenze
## erreicht (z. B. 999,96 -> 1000); dann nimmt der Aufrufer die nächste Gruppe mit
## Mantisse genau 1.
func _mantissa_text(m: float, limit: float) -> String:
	var decimals: int = maxi(0, significant - (_exponent10(m) + 1))
	var text: String = ("%." + str(decimals) + "f") % m
	if text.to_float() >= limit:
		return ""
	return text


## floor(log10(a)) für a > 0, robust gegen Rundungsfehler von log().
static func _exponent10(a: float) -> int:
	var e: int = floori(log(a) / log(10.0))
	if pow(10.0, e) > a:
		e -= 1
	elif pow(10.0, e + 1) <= a:
		e += 1
	return e


func _group_digits(digits: String) -> String:
	var sep: String = "." if is_german() else ","
	var out: String = ""
	var count: int = 0
	for i: int in range(digits.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = sep + out
		out = digits[i] + out
		count += 1
	return out


func _decimal_sep() -> String:
	return "," if is_german() else "."
