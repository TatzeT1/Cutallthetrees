class_name SaveCodec
extends RefCounted
## Reine Logik des Spielstands (Plan 3.3): GameState <-> JSON-Text, Versionserkennung und
## Migration. Kein Datei-Zugriff (siehe [SaveStore]), keine Nodes, keine Uhr: Die Zeit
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
## Migration: [method migrations] bildet Version n auf die Funktion ab, die ein
## Dictionary von Version n nach n + 1 hebt. [method migrate] wendet die Kette an, bis
## [constant GameState.SAVE_VERSION] erreicht ist.
##
## Version 0 ist ein künstliches Vorab-Format (nie ausgeliefert, ohne Feld "version"),
## das als Muster und Test für die Migrationskette dient:
## [codeblock]
## {"money": 12.5, "trees": 3456.0, "units": {"p1": 3}, "upgrades_bought": {"p1_m1": true},
##  "tool": 1, "playtime": 99.0, "saved_at": 1795000000}
## [/codeblock]

## Gründe, warum ein Spielstand nicht gelesen werden konnte.
enum Problem { NONE, EMPTY, TOO_LARGE, JSON, NOT_OBJECT, BAD_VERSION, FUTURE_VERSION, IO }

## Feld mit den bitgenauen Gleitkommazahlen (siehe Klassenbeschreibung).
const EXACT_KEY: String = "exact_bits"
## Maximale relative Abweichung zwischen lesbarer Zahl und Hex-Wert.
const EXACT_TOLERANCE: float = 1e-12

## Migration v4 -> v5: so viele Werkzeuge stehen neu vor dem bisherigen Startwerkzeug.
const TOOL_LADDER_SHIFT_V5: int = 7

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
	## true, wenn mindestens eine Migration lief.
	var migrated: bool = false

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
	var migrated: Dictionary = migrate(apply_exact_bits(data))
	var had_saved_time: bool = migrated.has("last_saved_unix")
	if defs != null:
		var full: Dictionary = GameState.new_game(defs).to_dict()
		for k: Variant in migrated:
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
	r.migrated = v < GameState.SAVE_VERSION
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


## Hebt ein Dictionary schrittweise auf [constant GameState.SAVE_VERSION]. Das Original
## bleibt unverändert. Versionen ohne Migrationsfunktion werden nur hochgezählt
## (darf nicht vorkommen; ein GUT-Test prüft die Lückenlosigkeit).
static func migrate(data: Dictionary) -> Dictionary:
	var d: Dictionary = data.duplicate(true)
	var v: int = detect_version(d)
	if v < 0 or v > GameState.SAVE_VERSION:
		return d
	while v < GameState.SAVE_VERSION:
		var steps: Dictionary[int, Callable] = migrations()
		if steps.has(v):
			d = steps[v].call(d)
		v += 1
		d["version"] = v
	return d


## Version n -> Funktion, die ein Dictionary von Version n nach n + 1 hebt.
static func migrations() -> Dictionary[int, Callable]:
	return {
		0: _migrate_v0_to_v1,
		1: _migrate_v1_to_v2,
		2: _migrate_v2_to_v3,
		3: _migrate_v3_to_v4,
		4: _migrate_v4_to_v5,
		5: _migrate_v5_to_v6,
		6: Migration7.migrate_v6,
		7: _migrate_v7_to_v8,
		8: _migrate_v8_to_v9,
	}


## v8 -> v9 (Fabrik-Umbau Paket B, `docs/PLAN_FABRIK_UMBAU.md` 3.1.3): Der Werks-Block bekommt den
## Zähler `hsold` (beim Händler verkaufte Waren), aus dem die Aufgabenliste „erstes Brett
## verkauft“ liest. Bestandsschutz: Ein Werk mit Teilen gilt als eingearbeitet (`hsold` = 1), die
## Liste fragt dann nicht nochmal nach dem ersten Verkauf.
static func _migrate_v8_to_v9(d: Dictionary) -> Dictionary:
	var maps: Variant = d.get("maps", {})
	if typeof(maps) != TYPE_DICTIONARY:
		return d
	var map: Variant = (maps as Dictionary).get(FactoryWorks.MAP_KEY, {})
	if typeof(map) != TYPE_DICTIONARY:
		return d
	var block: Variant = (map as Dictionary).get("factory", {})
	if typeof(block) != TYPE_DICTIONARY:
		return d
	var parts: Variant = (block as Dictionary).get("parts", [])
	if typeof(parts) == TYPE_ARRAY and not (parts as Array).is_empty():
		(block as Dictionary)["hsold"] = 1
	return d


## v7 -> v8 (M5.9 Pfad „Fabrik“, `docs/HOLZWIRTSCHAFT.md` 8): Die Freischaltung der Werksteile
## hängt nicht mehr an der Veredelungsstufe, sondern an Knoten im Pfad „Fabrik“. Bestandsschutz:
## Die Marke `progress.fab_grant` lässt [method MigrationFactory.sanitize] beim Laden mit
## Spieldaten alle Knoten setzen, die die Veredelungsstufe des Stands bisher freigab.
static func _migrate_v7_to_v8(d: Dictionary) -> Dictionary:
	var pr: Variant = d.get("progress", {})
	var out: Dictionary = (pr as Dictionary).duplicate() if typeof(pr) == TYPE_DICTIONARY else {}
	out["fab_grant"] = true
	d["progress"] = out
	return d


## v5 -> v6 (M5.7 Holzwirtschaft, `docs/HOLZWIRTSCHAFT.md` 9.3): neue Blöcke Werk, Gelände-Deltas,
## Handholz und Waldbörse. Bestandsschutz: Das Werk bekommt nur die Marke "grant";
## [method Factory.sanitize] übergibt beim Laden mit Spieldaten den Vollausbau aller freigegebenen
## Stufen samt Kraftwerken (kostenlos, „schlüsselfertig übergeben“). Die übrigen Blöcke fehlen
## und werden mit den Werten eines neuen Spiels gefüllt.
static func _migrate_v5_to_v6(d: Dictionary) -> Dictionary:
	d["factory"] = {"grant": true}
	d.erase("terrain_edits")
	d.erase("hand_logs")
	d.erase("bourse")
	return d


## v4 -> v5 (M5.6b Werkzeug-Leiter von ganz unten): Vor die bisherigen vier Werkzeuge
## (stumpfe/rostige Axt, rostige Axt, Stahlaxt, Motorsäge) treten sieben neue (Zahnstocher bis
## Beil). Alte Stände behalten ihr Werkzeug: Stufe n wird zu n + [constant TOOL_LADDER_SHIFT_V5]
## (rostige Axt, Axt, Spaltaxt, Kettensäge).
static func _migrate_v4_to_v5(d: Dictionary) -> Dictionary:
	if not d.has("tool_level"):
		return d  # fehlt: Neues-Spiel-Wert (Zahnstocher), wie jedes fehlende Feld
	var v: Variant = d["tool_level"]
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		var f: float = v
		if is_finite(f):
			# Erst auf die alte Leiter (0..3) begrenzen wie GameState.sanitize in v4, dann
			# verschieben: auch kaputte Werte behalten so die Stufe, die sie in v4 hatten.
			d["tool_level"] = clampi(int(clampf(f, -1.0, 4.0)), 0, 3) + TOOL_LADDER_SHIFT_V5
	return d


## v3 -> v4 (M5.5b Teil 3, kompakte Welt, Konzept `docs/FREIE_WELT.md` 0d): Die Welt ist ein
## anderes, kleines Konzessionsgebiet. Von Hand gefällte Bäume und Schneisen der alten Welt
## entfallen (neues Format: Bitset je Chunk), Kerben ebenso; Spieler stehen wieder am
## Basislager, Fahrzeuge an ihren Heimatplätzen ([method GameState.sanitize] legt sie neu an),
## Feldbüro und Umweltprüfer werden neu platziert. Die Wirtschaft bleibt unverändert.
static func _migrate_v3_to_v4(d: Dictionary) -> Dictionary:
	d["hand_felled"] = {"chunks": [], "swaths": []}
	var pl: Variant = d.get("players", {})
	if typeof(pl) == TYPE_DICTIONARY:
		for id: Variant in pl as Dictionary:
			var e: Variant = (pl as Dictionary)[id]
			if typeof(e) != TYPE_DICTIONARY:
				continue
			var pd: Dictionary = e
			pd["x"] = 0.0
			pd["z"] = 0.0
			pd["vehicle"] = ""
			pd.erase("notch")
			pd.erase("notch_rest")
	d["vehicles"] = []
	var fleet: Variant = d.get("fleet", {})
	if typeof(fleet) == TYPE_DICTIONARY:
		(fleet as Dictionary)["office_rho"] = 0.0
	d.erase("inspector_at")
	return d


## v2 -> v3 (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md` R10): Der Block `player` wird zum
## Host-Spieler in `players` ([constant PlayerState.DEFAULT_ID]), die Kerbe aus `hand_felled`
## geht in seinen Eintrag, abgestellte Fahrzeuge (`fleet.parked`, je Modell ein Exemplar) werden
## Instanzen in `vehicles`; das Fahrzeug, in dem er saß, wird seine besetzte Instanz. Die
## übrigen Instanzen legt [method GameState.sanitize] am Heimatplatz an. Zufall und Takt
## beginnen neu (der laufende RNG-Zustand stand bisher nicht im Spielstand).
static func _migrate_v2_to_v3(d: Dictionary) -> Dictionary:
	var id: String = PlayerState.DEFAULT_ID
	var pl: Dictionary = {}
	if typeof(d.get("player")) == TYPE_DICTIONARY:
		pl = (d["player"] as Dictionary).duplicate()
	d.erase("player")
	var seat_model: Variant = pl.get("vehicle", "")
	pl["vehicle"] = ""
	var hand: Variant = d.get("hand_felled", {})
	if typeof(hand) == TYPE_DICTIONARY:
		var h: Dictionary = hand
		for k: String in ["notch", "notch_rest"]:
			if h.has(k):
				pl[k] = h[k]
				h.erase(k)
	var vehicles: Array = []
	var fleet: Variant = d.get("fleet", {})
	if typeof(fleet) == TYPE_DICTIONARY:
		var fl: Dictionary = fleet
		var parked: Variant = fl.get("parked", {})
		fl.erase("parked")
		var owned: Variant = fl.get("owned", [])
		if typeof(parked) == TYPE_DICTIONARY and typeof(owned) == TYPE_ARRAY:
			var pk: Dictionary = parked
			for m: Variant in owned as Array:
				if typeof(m) != TYPE_STRING or not pk.has(m) or typeof(pk[m]) != TYPE_ARRAY:
					continue
				var p: Array = pk[m]
				if p.size() != 3:
					continue
				var vid: String = "v%d" % (vehicles.size() + 1)
				var occ: String = id if seat_model == m else ""
				if occ != "":
					pl["vehicle"] = vid
				vehicles.append([vid, m, p[0], p[1], p[2], occ, id])
	d["host_player"] = id
	d["players"] = {id: pl}
	d["vehicles"] = vehicles
	return d


## v1 -> v2 (M5.5 Freie Welt): Spieler-Position, von Hand gefällte Bäume und Fuhrpark (Teil
## 3). Alte Stände starten am Basislager (Ursprung) zu Fuß ohne Einträge und ohne Fahrzeuge;
## Fahrzeuge, deren Produzent schon gekauft ist, sind sofort kaufbar.
static func _migrate_v1_to_v2(d: Dictionary) -> Dictionary:
	if not d.has("player"):
		d["player"] = {"x": 0.0, "z": 0.0, "yaw": 0.0, "vehicle": ""}
	if not d.has("hand_felled"):
		d["hand_felled"] = {"trees": [], "swaths": []}
	if not d.has("fleet"):
		d["fleet"] = {"owned": [], "parked": {}, "office_rho": 0.0}
	return d


## v0 (künstliches Vorab-Format) -> v1: Felder umbenannt, Upgrades als Liste.
static func _migrate_v0_to_v1(d: Dictionary) -> Dictionary:
	var renames: Dictionary[String, String] = {
		"money": "capital",
		"trees": "felled",
		"units": "bought",
		"tool": "tool_level",
		"playtime": "play_time_s",
		"saved_at": "last_saved_unix",
	}
	for old: String in renames:
		if d.has(old):
			if not d.has(renames[old]):
				d[renames[old]] = d[old]
			d.erase(old)
	if d.has("upgrades_bought"):
		var ub: Variant = d["upgrades_bought"]
		if typeof(ub) == TYPE_DICTIONARY and not d.has("upgrades"):
			var ids: Array = []
			var ub_dict: Dictionary = ub
			for k: Variant in ub_dict:
				if typeof(k) == TYPE_STRING and typeof(ub_dict[k]) == TYPE_BOOL and ub_dict[k]:
					ids.append(k)
			ids.sort()
			d["upgrades"] = ids
		d.erase("upgrades_bought")
	# v0 kannte keine Gesamtstatistik: das aktuelle Kapital ist die beste Untergrenze.
	if not d.has("total_earned") and d.has("capital"):
		d["total_earned"] = d["capital"]
	return d
