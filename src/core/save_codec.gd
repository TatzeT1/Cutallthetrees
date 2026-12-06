class_name SaveCodec
extends RefCounted
## Reine Logik des Spielstands (Plan 3.3): GameState <-> JSON-Text und Versionserkennung.
## Kein Datei-Zugriff (siehe [SaveStore]), keine Nodes, keine Uhr: Die Zeit
## wird als Parameter übergeben.
##
## Format: ein JSON-Objekt mit dem Feld "version" (ganze Zahl). Gelesen wird mit
## [JSON], nie mit [code]str_to_var[/code], [code]get_var(true)[/code] oder als
## [Resource], damit ein Spielstand niemals Code oder Objekte enthalten kann.
##
## Genauigkeit: Godots JSON-Parser rundet Dezimalzahlen nicht immer korrekt (rund jede
## sechste zufällige float64-Zahl kommt mit 17 Stellen um einige ULP verändert zurück).
## Deshalb steht jede Gleitkommazahl zusätzlich bitgenau als Hex-Text im Feld
## [constant EXACT_KEY] ("pfad" -> 16 Hex-Zeichen, z. B. "produced/p7"). Beim Laden gilt
## der Hex-Wert nur, wenn er zur lesbaren Zahl passt (relative Abweichung <=
## [constant EXACT_TOLERANCE]); wurde die Zahl von Hand geändert, gewinnt die lesbare Zahl.
##
## Ältere Stände: Ein Spielstand mit Version < [constant MIN_VERSION] wird mit
## [constant Problem.TOO_OLD] abgelehnt; die Datei bleibt unangetastet (Plan Basis 3.10).
## Version 10 wird gelesen und migriert (v11: Werkzeug-Besitz als Menge, [ToolKit]).

## Gründe, warum ein Spielstand nicht gelesen werden konnte.
enum Problem { NONE, EMPTY, TOO_LARGE, JSON, NOT_OBJECT, BAD_VERSION, FUTURE_VERSION, IO, TOO_OLD }

## Älteste lesbare Version (ältere werden abgelehnt, siehe Klassenbeschreibung).
const MIN_VERSION: int = 10

## Feld mit den bitgenauen Gleitkommazahlen (siehe Klassenbeschreibung).
const EXACT_KEY: String = "exact_bits"
## Maximale relative Abweichung zwischen lesbarer Zahl und Hex-Wert.
const EXACT_TOLERANCE: float = 1e-12

## Größere Spielstände werden gar nicht erst geparst (Schutz vor Müll-Dateien).
const MAX_TEXT_BYTES: int = 4 * 1024 * 1024


## Ergebnis von [method deserialize].
class DecodeResult:
	extends RefCounted
	var ok: bool = false
	var state: GameState = null
	var problem: Problem = Problem.NONE
	## Klartext für Log und Entwickler (kein UI-Text).
	var error: String = ""
	## Version, mit der der Spielstand gespeichert war (-1 = unbekannt).
	var from_version: int = -1

	static func fail(p_problem: Problem, p_error: String) -> DecodeResult:
		var r: DecodeResult = DecodeResult.new()
		r.problem = p_problem
		r.error = p_error
		return r


## Spielstand als JSON-Text (volle float-Genauigkeit, sortierte Schlüssel, eingerückt).
## [param now_unix] landet als "last_saved_unix" im Text; [param state] bleibt unverändert.
static func serialize(state: GameState, now_unix: float) -> String:
	return JSON.stringify(encode(state, now_unix), "\t", true, true)


## Spielstand als JSON-taugliches Dictionary mit aktueller Version und Speicherzeit.
static func encode(state: GameState, now_unix: float) -> Dictionary:
	var d: Dictionary = state.to_dict()
	d["version"] = GameState.SAVE_VERSION
	if is_finite(now_unix) and now_unix >= 0.0:
		d["last_saved_unix"] = now_unix
	var bits: Dictionary = {}
	_collect_float_bits(d, "", bits)
	d[EXACT_KEY] = bits
	return d


## Liest einen Spielstand aus JSON-Text. Mit [param defs] werden fehlende Felder mit den
## Startwerten eines neuen Spiels gefüllt (z. B. Ereignis-Timer) und unbekannte IDs
## entfernt ([method GameState.sanitize]). Fehlt "last_saved_unix" und ist
## [param now_unix] >= 0, gilt der Spielstand als gerade gespeichert (keine geschenkte
## Offline-Zeit).
static func deserialize(text: String, defs: Defs = null, now_unix: float = -1.0) -> DecodeResult:
	if text.strip_edges() == "":
		return DecodeResult.fail(Problem.EMPTY, "Spielstand ist leer")
	if text.length() > MAX_TEXT_BYTES:
		return DecodeResult.fail(Problem.TOO_LARGE, "Spielstand ist zu groß")
	var json: JSON = JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		return DecodeResult.fail(
			Problem.JSON,
			"JSON-Fehler in Zeile %d: %s" % [json.get_error_line(), json.get_error_message()]
		)
	if typeof(json.data) != TYPE_DICTIONARY:
		return DecodeResult.fail(Problem.NOT_OBJECT, "Spielstand ist kein JSON-Objekt")
	var data: Dictionary = json.data
	return decode(data, defs, now_unix)


## Wie [method deserialize], aber für ein bereits geparstes Dictionary.
static func decode(data: Dictionary, defs: Defs = null, now_unix: float = -1.0) -> DecodeResult:
	var v: int = detect_version(data)
	if v < 0:
		return DecodeResult.fail(Problem.BAD_VERSION, "Feld 'version' ist ungültig")
	if v > GameState.SAVE_VERSION:
		var r_future: DecodeResult = DecodeResult.fail(
			Problem.FUTURE_VERSION,
			"Spielstand stammt aus einer neueren Version (%d > %d)" % [v, GameState.SAVE_VERSION]
		)
		r_future.from_version = v
		return r_future
	if v < MIN_VERSION:
		var r_old: DecodeResult = DecodeResult.fail(
			Problem.TOO_OLD,
			"Spielstand stammt aus einer älteren Version (%d < %d)" % [v, MIN_VERSION]
		)
		r_old.from_version = v
		return r_old
	var migrated: Dictionary = apply_exact_bits(data)
	_migrate_tools(migrated, v)
	var had_saved_time: bool = migrated.has("last_saved_unix")
	if defs != null:
		var full: Dictionary = GameState.new_game(defs).to_dict()
		for k: Variant in migrated:
			# Die Firma wird feldweise ergänzt (fehlende Timer behalten die Startwerte).
			if k == "company" and typeof(full[k]) == TYPE_DICTIONARY:
				if typeof(migrated[k]) == TYPE_DICTIONARY:
					(full[k] as Dictionary).merge(migrated[k] as Dictionary, true)
					continue
			full[k] = migrated[k]
		migrated = full
	var state: GameState = GameState.from_dict(migrated)
	state.version = GameState.SAVE_VERSION
	if not had_saved_time and is_finite(now_unix) and now_unix >= 0.0:
		state.last_saved_unix = now_unix
	if defs != null:
		state.sanitize(defs)
	var r: DecodeResult = DecodeResult.new()
	r.ok = true
	r.state = state
	r.from_version = v
	return r


## Ersetzt lesbare Zahlen durch ihre bitgenauen Werte aus [constant EXACT_KEY], sofern
## diese passen, und entfernt das Feld. Kaputte Einträge werden ignoriert. Das Original
## bleibt unverändert.
static func apply_exact_bits(data: Dictionary) -> Dictionary:
	var d: Dictionary = data.duplicate(true)
	var raw: Variant = d.get(EXACT_KEY, {})
	d.erase(EXACT_KEY)
	if typeof(raw) != TYPE_DICTIONARY:
		return d
	var bits: Dictionary = raw
	for path_v: Variant in bits:
		if typeof(path_v) != TYPE_STRING or typeof(bits[path_v]) != TYPE_STRING:
			continue
		var path: String = path_v
		var hex: String = bits[path_v]
		var parts: PackedStringArray = path.split("/")
		var container: Variant = d
		for i: int in range(parts.size() - 1):
			container = _child(container, parts[i])
			if container == null:
				break
		if container == null:
			continue
		var key: String = parts[parts.size() - 1]
		var readable: Variant = _child(container, key)
		if typeof(readable) != TYPE_FLOAT and typeof(readable) != TYPE_INT:
			continue
		var shown: float = readable
		var exact: float = _hex_to_float(hex)
		if is_nan(exact):
			continue
		if absf(exact - shown) <= EXACT_TOLERANCE * maxf(absf(exact), absf(shown)):
			if typeof(container) == TYPE_DICTIONARY:
				(container as Dictionary)[key] = exact
			else:
				(container as Array)[key.to_int()] = exact
	return d


## Kind [param key] eines Dictionaries bzw. Element Nummer [param key] eines Arrays (sonst null).
static func _child(container: Variant, key: String) -> Variant:
	if typeof(container) == TYPE_DICTIONARY:
		return (container as Dictionary).get(key)
	if typeof(container) == TYPE_ARRAY and key.is_valid_int():
		var arr: Array = container
		var i: int = key.to_int()
		return arr[i] if i >= 0 and i < arr.size() else null
	return null


static func _collect_float_bits(d: Dictionary, prefix: String, out: Dictionary) -> void:
	for k: Variant in d:
		var v: Variant = d[k]
		var path: String = prefix + str(k)
		if typeof(v) == TYPE_FLOAT:
			var f: float = v
			if is_finite(f):
				out[path] = _float_to_hex(f)
		elif typeof(v) == TYPE_DICTIONARY:
			var sub: Dictionary = v
			_collect_float_bits(sub, path + "/", out)
		elif typeof(v) == TYPE_ARRAY:
			_collect_array_bits(v as Array, path + "/", out)


## Wie [method _collect_float_bits] für Arrays (seit M5.6: Fahrzeug-Instanzen, Ränge der von
## Hand gefällten Bäume, Schneisen; Regel R6 „Rundlauf bitgleich“). Ganzzahlige Werte liest
## der Parser exakt und brauchen keinen Eintrag.
static func _collect_array_bits(arr: Array, prefix: String, out: Dictionary) -> void:
	for i: int in arr.size():
		var v: Variant = arr[i]
		var path: String = prefix + str(i)
		if typeof(v) == TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f != floorf(f):
				out[path] = _float_to_hex(f)
		elif typeof(v) == TYPE_DICTIONARY:
			_collect_float_bits(v as Dictionary, path + "/", out)
		elif typeof(v) == TYPE_ARRAY:
			_collect_array_bits(v as Array, path + "/", out)


static func _float_to_hex(f: float) -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(8)
	b.encode_double(0, f)
	return b.hex_encode()


## NaN bei ungültigem Text.
static func _hex_to_float(hex: String) -> float:
	if hex.length() != 16 or not hex.is_valid_hex_number(false):
		return NAN
	var b: PackedByteArray = hex.hex_decode()
	if b.size() != 8:
		return NAN
	return b.decode_double(0)


## Version eines Spielstand-Dictionaries: fehlendes Feld = 0 (Vorab-Format),
## ungültig (kein ganzzahliger, endlicher Wert >= 0) = -1.
static func detect_version(data: Dictionary) -> int:
	if not data.has("version"):
		return 0
	var v: Variant = data["version"]
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return -1
	var f: float = v
	if not is_finite(f) or f < 0.0 or f != floorf(f) or f > 1e6:
		return -1
	return int(f)


## v10 -> v11: Besitz der Werkzeuge war eine Leiter (0 bis tool_level), jetzt eine Menge; das
## aktive Werkzeug bleibt das bisherige (`tool_level`).
static func _migrate_tools(d: Dictionary, from_version: int) -> void:
	if from_version >= 11 or typeof(d.get("company")) != TYPE_DICTIONARY:
		return
	var c: Dictionary = d["company"]
	if c.has("owned_tools"):
		return
	var lv: int = 0
	var raw: Variant = c.get("tool_level", 0)
	if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
		var f: float = raw
		lv = int(f) if is_finite(f) and f >= 0.0 and f < 1000.0 else 0
	c["owned_tools"] = Array(ToolKit.read(null, lv))
