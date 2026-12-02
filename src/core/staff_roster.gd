class_name StaffRoster
extends RefCounted
## Personal und Zuweisungen (M6 Teil 3, `docs/FORTSCHRITT.md` 18.4, `docs/HOLZWIRTSCHAFT.md`
## 17.3). Topf Konzern/Welt (`docs/MULTIPLAYER.md` R4): alle Spieler sehen und ändern dieselben
## Zuweisungen; sie stehen im Spielstand-Block `staff` und im Zustands-Hash. Befehle `staff_hire`,
## `staff_assign` und `staff_unassign` laufen über [GameSession.apply] ([StaffCommands], R2).
##
## Aufbau: Bestehendes Personal (Fäll-Crews, Abholer, Gärtner, Erntetrupps) wird nicht doppelt
## geführt, es bleibt in seinen Zählern; hier stehen nur die angeheuerten Rollen des Werks
## ([member hired]) und die Einsätze ([Assignment]): `n` Köpfe einer Art mit Aufgabe und Ziel. Die
## Wirkung rechnet [StaffEffects] über diese Einsätze, nie über Figuren-Positionen. Reine Logik,
## kein Zufall, Lagen ganzzahlig im Raster.

## Grenzen (Spielstandgröße, Netz): größter Rasterindex einer Zone und Köpfe je Einsatz.
const MAX_CELL: int = 2500
const MAX_HEADS: int = 1_000_000
## Gründe einer Ablehnung.
const OFF: String = "staff_off"
const BAD_KIND: String = "staff_kind"
const BAD_TASK: String = "staff_task"
const NO_HEADS: String = "staff_heads"
const BAD_ZONE: String = "staff_zone"
const BAD_TARGET: String = "staff_target"
const FULL: String = "staff_full"
const UNKNOWN: String = "staff_unknown"
const LOCKED: String = "staff_locked"
const MAXED: String = "staff_max"
const FUNDS: String = "staff_funds"

## Nächste freie Einsatz-ID (wird nie wiederverwendet).
var next_id: int = 1
## Angeheuerte Rollen des Werks (Rollen-ID → Köpfe).
var hired: Dictionary[String, int] = {}

var _list: Array[Assignment] = []


## Ein Einsatz.
class Assignment:
	extends RefCounted
	var id: int = 0
	var kind: String = ""
	var n: int = 1
	var task: String = ""
	## Teil-ID (Annahme, Station) als Text; sonst "".
	var target: String = ""
	## Zone (Rasterfelder, beide Ecken eingeschlossen); nur bei Ziel-Art Zone.
	var cx0: int = 0
	var cz0: int = 0
	var cx1: int = 0
	var cz1: int = 0
	var owner: String = ""

	func target_id() -> int:
		return int(target) if target.is_valid_int() else -1

	## Rechteck der Zone in Weltmetern ([param cell_m] = Feldgröße).
	func world_rect(cell_m: float) -> Rect2:
		var o: Vector2 = Vector2(float(cx0), float(cz0)) * cell_m
		var sz: Vector2 = Vector2(float(cx1 - cx0 + 1), float(cz1 - cz0 + 1)) * cell_m
		return Rect2(o, sz)


func is_empty() -> bool:
	return _list.is_empty() and hired.is_empty() and next_id <= 1


func count() -> int:
	return _list.size()


## Alle Einsätze in ID-Reihenfolge (nur lesen).
func all() -> Array[Assignment]:
	return _list


func get_assignment(id: int) -> Assignment:
	for a: Assignment in _list:
		if a.id == id:
			return a
	return null


## Summe der Köpfe der Art [param kind] in Einsätzen.
func assigned(kind: String) -> int:
	var n: int = 0
	for a: Assignment in _list:
		if a.kind == kind:
			n += a.n
	return n


func hired_count(role: String) -> int:
	return hired.get(role, 0)


## Fügt einen Einsatz an (ohne Prüfung gegen Bestand und Ziele: das tut [StaffCommands]).
func add(a: Assignment) -> int:
	a.id = next_id
	next_id += 1
	_list.append(a)
	return a.id


func remove(id: int) -> bool:
	for i: int in _list.size():
		if _list[i].id == id:
			_list.remove_at(i)
			return true
	return false


## Spielstand-Block; leer, solange nie Personal angeheuert oder zugewiesen wurde (der Block
## `staff` steht seit v8 leer im Spielstand, Hash und Version bleiben unverändert).
func to_dict() -> Dictionary:
	if is_empty():
		return {}
	var rows: Array = []
	for a: Assignment in _list:
		rows.append([a.id, a.kind, a.n, a.task, a.target, a.cx0, a.cz0, a.cx1, a.cz1, a.owner])
	var h: Dictionary = {}
	for k: String in hired:
		h[k] = hired[k]
	return {"next_id": next_id, "hired": h, "list": rows}


## Liest den Block tolerant (kaputte Zeilen entfallen, Grenzen wie beim Anlegen); wohlgeformt, aber
## nicht gegen die Daten geprüft ([method sanitize] gleicht ab).
static func from_dict(v: Variant) -> StaffRoster:
	var out: StaffRoster = StaffRoster.new()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	out.next_id = maxi(GameState._int(d, "next_id", 1), 1)
	var hd: Variant = d.get("hired", {})
	if typeof(hd) == TYPE_DICTIONARY:
		for k: Variant in hd as Dictionary:
			var n: Variant = ProgressState._number((hd as Dictionary)[k])
			if typeof(k) == TYPE_STRING and n != null and (n as float) >= 1.0:
				out.hired[k as String] = mini(int(n as float), MAX_HEADS)
	var raw: Variant = d.get("list", [])
	if typeof(raw) != TYPE_ARRAY:
		return out
	for e: Variant in raw as Array:
		var a: Assignment = _row(e)
		if a != null and out._list.size() < 256:
			out._list.append(a)
			out.next_id = maxi(out.next_id, a.id + 1)
	return out


static func _row(e: Variant) -> Assignment:
	if typeof(e) != TYPE_ARRAY or (e as Array).size() != 10:
		return null
	var r: Array = e
	var nums: Array[int] = []
	for i: int in [0, 2, 5, 6, 7, 8]:
		var f: Variant = ProgressState._number(r[i])
		if f == null or absf(f as float) > float(MAX_HEADS):
			return null
		nums.append(int(f as float))
	for i: int in [1, 3, 4, 9]:
		if typeof(r[i]) != TYPE_STRING:
			return null
	var a: Assignment = Assignment.new()
	a.id = nums[0]
	a.n = nums[1]
	a.cx0 = nums[2]
	a.cz0 = nums[3]
	a.cx1 = nums[4]
	a.cz1 = nums[5]
	a.kind = (r[1] as String).left(32)
	a.task = (r[3] as String).left(32)
	a.target = (r[4] as String).left(16)
	a.owner = (r[9] as String).left(32)
	var cells: Array[int] = [a.cx0, a.cz0, a.cx1, a.cz1]
	for c: int in cells:
		if absi(c) > MAX_CELL:
			return null
	if a.id < 1 or a.n < 1 or a.cx1 < a.cx0 or a.cz1 < a.cz0:
		return null
	return a
