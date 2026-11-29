class_name DefsReader
extends RefCounted
## Basis von [Defs]: Fehlersammlung und typgeprüfte Feld-Leser für balance.json.
## Fehler werden nicht geworfen, sondern mit Pfad in [member errors] gesammelt.

const _KEY_REGEX: String = "^[A-Z][A-Z0-9_]*$"
const _ID_REGEX: String = "^[a-z][a-z0-9_]*$"

## Gesammelte Lade- und Validierungsfehler (leer = gültig).
var errors: PackedStringArray = []

var _key_re: RegEx = RegEx.create_from_string(_KEY_REGEX)
var _id_re: RegEx = RegEx.create_from_string(_ID_REGEX)

# --- Prüfhilfen --------------------------------------------------------------------


func _unique(id: String, p: String, ids: Dictionary[String, String]) -> void:
	if ids.has(id):
		_err(p + ".id", "doppelte ID '%s' (schon in %s)" % [id, ids[id]])
	else:
		ids[id] = p


func _positive(v: float, p: String) -> void:
	if not v > 0.0:
		_err(p, "muss > 0 sein (ist %s)" % v)


func _at_least(v: float, lo: float, p: String) -> void:
	if not v >= lo:
		_err(p, "muss >= %s sein (ist %s)" % [lo, v])


func _in_range(v: float, lo: float, hi: float, p: String) -> void:
	if not (v >= lo and v <= hi):
		_err(p, "muss in [%s, %s] liegen (ist %s)" % [lo, hi, v])


# --- Feld-Leser ------------------------------------------------------------------


func _err(p: String, msg: String) -> void:
	errors.append("%s: %s" % [p, msg])


func _path(p: String, key: String) -> String:
	return key if p == "" else "%s.%s" % [p, key]


func _check_keys(d: Dictionary, allowed: PackedStringArray, p: String) -> void:
	for k: Variant in d.keys():
		var ks: String = str(k)
		if ks.begins_with("_"):
			continue
		if not (ks in allowed):
			_err(_path(p, ks), "unbekanntes Feld (Tippfehler?)")


func _req(d: Dictionary, key: String, p: String) -> bool:
	if not d.has(key):
		_err(_path(p, key), "Pflichtfeld fehlt")
		return false
	return true


func _req_num(d: Dictionary, key: String, p: String) -> float:
	if not _req(d, key, p):
		return 0.0
	return _as_num(d[key], _path(p, key))


func _opt_num(d: Dictionary, key: String, p: String, default: float) -> float:
	return _as_num(d[key], _path(p, key)) if d.has(key) else default


func _as_num(v: Variant, p: String) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		_err(p, "muss eine Zahl sein (ist %s)" % type_string(typeof(v)))
		return 0.0
	var f: float = v
	if not is_finite(f):
		_err(p, "muss endlich sein")
		return 0.0
	return f


func _req_int(d: Dictionary, key: String, p: String) -> int:
	if not _req(d, key, p):
		return 0
	return _as_int(d[key], _path(p, key))


func _opt_int(d: Dictionary, key: String, p: String, default: int) -> int:
	return _as_int(d[key], _path(p, key)) if d.has(key) else default


func _as_int(v: Variant, p: String) -> int:
	var f: float = _as_num(v, p)
	if f != floorf(f) or absf(f) > 1.0e9:
		_err(p, "muss eine ganze Zahl sein (ist %s)" % f)
		return 0
	return int(f)


func _req_str(d: Dictionary, key: String, p: String) -> String:
	if not _req(d, key, p):
		return ""
	return _as_str(d[key], _path(p, key))


func _opt_str(d: Dictionary, key: String, p: String, default: String) -> String:
	return _as_str(d[key], _path(p, key)) if d.has(key) else default


func _as_str(v: Variant, p: String) -> String:
	if typeof(v) != TYPE_STRING:
		_err(p, "muss ein Text sein (ist %s)" % type_string(typeof(v)))
		return ""
	var s: String = v
	return s


func _req_id(d: Dictionary, p: String) -> String:
	var s: String = _req_str(d, "id", p)
	if d.has("id") and typeof(d["id"]) == TYPE_STRING and _id_re.search(s) == null:
		_err(_path(p, "id"), "ungültige ID '%s' (erlaubt: a-z, 0-9, _)" % s)
	return s


func _req_key(d: Dictionary, key: String, p: String) -> String:
	var s: String = _req_str(d, key, p)
	if d.has(key) and typeof(d[key]) == TYPE_STRING and _key_re.search(s) == null:
		_err(_path(p, key), "ungültiger Übersetzungs-Key '%s' (erlaubt: A-Z, 0-9, _)" % s)
	return s


## Optionaler Übersetzungs-Key ("" wenn nicht vorhanden).
func _opt_key(d: Dictionary, key: String, p: String) -> String:
	return _req_key(d, key, p) if d.has(key) else ""


func _opt_bool(d: Dictionary, key: String, p: String, default: bool) -> bool:
	if not d.has(key):
		return default
	if typeof(d[key]) != TYPE_BOOL:
		_err(_path(p, key), "muss true oder false sein")
		return default
	var b: bool = d[key]
	return b


func _req_dict(d: Dictionary, key: String, p: String) -> Dictionary:
	if not _req(d, key, p):
		return {}
	if typeof(d[key]) != TYPE_DICTIONARY:
		_err(_path(p, key), "muss ein Objekt sein")
		return {}
	var sub: Dictionary = d[key]
	return sub


func _req_list(d: Dictionary, key: String, p: String) -> Array[Dictionary]:
	if not _req(d, key, p):
		return []
	return _as_list(d[key], _path(p, key))


func _opt_list(d: Dictionary, key: String, p: String) -> Array[Dictionary]:
	return _as_list(d[key], _path(p, key)) if d.has(key) else []


## Liste von Objekten; Nicht-Objekte werden gemeldet und übersprungen.
func _as_list(v: Variant, p: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(v) != TYPE_ARRAY:
		_err(p, "muss eine Liste sein")
		return out
	var arr: Array = v
	for i: int in arr.size():
		if typeof(arr[i]) != TYPE_DICTIONARY:
			_err("%s[%d]" % [p, i], "muss ein Objekt sein")
			continue
		var e: Dictionary = arr[i]
		out.append(e)
	return out
