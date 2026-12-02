class_name MapMarkers
extends RefCounted
## Eigene Markierungen auf der großen Karte (M6 Teil 4, `docs/PLAN.md`). Topf Konzern/Welt
## (`docs/MULTIPLAYER.md` R4): Alle Spieler eines Konzerns sehen und löschen dieselben Marken;
## sie stehen im Spielstand-JSON (Block `markers`) und im Zustands-Hash. Gesetzt und gelöscht
## wird nur über die Befehle `map_mark` und `map_unmark` ([GameSession.apply], R2). Reine Logik,
## keine Nodes, kein Zufall; Lagen ganzzahlig in cm.

## Arten (Übersetzungs-Key `MAP_MARK_<ART>`): Merkpunkt, geplante Rodung, Lagerplatz, Bauplatz,
## Sperrzone.
const KINDS: PackedStringArray = ["pin", "cut", "stock", "build", "avoid"]
## Obergrenzen (Spielstandgröße, Netz).
const MAX_MARKERS: int = 64
const MAX_COORD_M: float = 5000.0
const MIN_GAP_M: float = 2.0
## Gründe einer Ablehnung.
const FULL: String = "marker_full"
const BAD_KIND: String = "marker_kind"
const OUTSIDE: String = "marker_outside"
const UNKNOWN: String = "marker_unknown"
const TOO_CLOSE: String = "marker_close"

## Nächste freie ID (wird nie wiederverwendet).
var next_id: int = 1

var _list: Array[Marker] = []


## Eine Markierung.
class Marker:
	extends RefCounted
	var id: int = 0
	var kind: String = "pin"
	var x_cm: int = 0
	var z_cm: int = 0
	var owner: String = ""

	func pos() -> Vector2:
		return Vector2(float(x_cm), float(z_cm)) * 0.01


func is_empty() -> bool:
	return _list.is_empty()


func count() -> int:
	return _list.size()


## Alle Marken in ID-Reihenfolge (nur lesen).
func all() -> Array[Marker]:
	return _list


func get_marker(id: int) -> Marker:
	for m: Marker in _list:
		if m.id == id:
			return m
	return null


## Setzt eine Marke; [param reason] (ein Element) bekommt bei Misserfolg den Grund. ID oder −1.
func add(kind: String, x: float, z: float, owner: String, reason: Array[String] = []) -> int:
	var why: String = ""
	if not KINDS.has(kind):
		why = BAD_KIND
	elif _list.size() >= MAX_MARKERS:
		why = FULL
	elif not is_finite(x) or not is_finite(z) or absf(x) > MAX_COORD_M or absf(z) > MAX_COORD_M:
		why = OUTSIDE
	elif nearest(Vector2(x, z), MIN_GAP_M) != null:
		why = TOO_CLOSE
	if why != "":
		if not reason.is_empty():
			reason[0] = why
		return -1
	var m: Marker = Marker.new()
	m.id = next_id
	next_id += 1
	m.kind = kind
	m.x_cm = roundi(x * 100.0)
	m.z_cm = roundi(z * 100.0)
	m.owner = owner.left(32)
	_list.append(m)
	return m.id


func remove(id: int) -> bool:
	for i: int in _list.size():
		if _list[i].id == id:
			_list.remove_at(i)
			return true
	return false


## Nächste Marke im Umkreis [param max_m] um [param at] (Welt-x/z) oder null.
func nearest(at: Vector2, max_m: float) -> Marker:
	var best: Marker = null
	var best_d: float = max_m
	for m: Marker in _list:
		var d: float = m.pos().distance_to(at)
		if d <= best_d:
			best_d = d
			best = m
	return best


## Befehl `map_mark` bzw. `map_unmark` ausführen; "" bei Erfolg, sonst der Grund. [param data]
## bekommt `id`.
func run(type: String, cmd: Dictionary, player_id: String, data: Dictionary) -> String:
	if type == GameCommand.MAP_MARK:
		var why: Array[String] = [""]
		var id: int = add(
			GameCommand.arg_str(cmd, "kind"),
			GameCommand.arg_coord(cmd, "x"),
			GameCommand.arg_coord(cmd, "z"),
			player_id,
			why
		)
		data["id"] = id
		return "" if id >= 0 else why[0]
	var uid: int = GameCommand.arg_int(cmd, "id", -1)
	data["id"] = uid
	return "" if remove(uid) else UNKNOWN


## Spielstand-Block; leer (ohne Eintrag im Spielstand), solange nie eine Marke gesetzt wurde.
func to_dict() -> Dictionary:
	if next_id <= 1:
		return {}
	var rows: Array = []
	for m: Marker in _list:
		rows.append([m.id, m.kind, m.x_cm, m.z_cm, m.owner])
	return {"next_id": next_id, "list": rows}


## Liest den Block tolerant (kaputte Zeilen entfallen, Grenzen wie beim Setzen).
static func from_dict(v: Variant) -> MapMarkers:
	var out: MapMarkers = MapMarkers.new()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	out.next_id = maxi(GameState._int(d, "next_id", 1), 1)
	var raw: Variant = d.get("list", [])
	if typeof(raw) != TYPE_ARRAY:
		return out
	var lim: float = MAX_COORD_M * 100.0
	for e: Variant in raw as Array:
		if out._list.size() >= MAX_MARKERS or typeof(e) != TYPE_ARRAY or (e as Array).size() != 5:
			continue
		var a: Array = e
		var id_n: Variant = ProgressState._number(a[0])
		var x_n: Variant = ProgressState._number(a[2])
		var z_n: Variant = ProgressState._number(a[3])
		if id_n == null or x_n == null or z_n == null:
			continue
		if typeof(a[1]) != TYPE_STRING or not KINDS.has(a[1] as String):
			continue
		if absf(x_n as float) > lim or absf(z_n as float) > lim or (id_n as float) < 1.0:
			continue
		var m: Marker = Marker.new()
		m.id = int(id_n as float)
		m.kind = a[1]
		m.x_cm = int(x_n as float)
		m.z_cm = int(z_n as float)
		m.owner = GameState._str(a[4]).left(32)
		out._list.append(m)
		out.next_id = maxi(out.next_id, m.id + 1)
	return out
