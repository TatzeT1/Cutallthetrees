class_name FactoryBlueprint
extends RefCounted
## Blaupause (M5.9 Teil 3, Paket F; Konzept `docs/HOLZWIRTSCHAFT.md` 7.6): eine Liste von Teilen
## relativ zur kleinsten Zelle eines Rechtecks. Enthält Typ, Drehung, Rezept, Bandstufe, Schicht
## und Filter, aber keine Inhalte und keine IDs. Drehbar ([method rotated]) und verschiebbar
## ([method to_parts]); JSON-Rundreise mit [method to_dict] / [method from_dict]. Reine Logik.

## Plätze im Konzern.
const SLOTS: int = 32
## Größte Kantenlänge in Feldern.
const MAX_EDGE: int = 32
## Höchstzahl der Teile.
const MAX_PARTS: int = 256
const NAME_MAX: int = 32

## Gründe.
const EMPTY: String = "empty"
const TOO_BIG: String = "too_big"
const TOO_MANY: String = "too_many"
const BAD_SLOT: String = "bad_slot"

var bp_name: String = ""
## Fehlergrund von [method capture] (nicht gespeichert).
var reason: String = ""
## Größe des Rechtecks in Feldern.
var w: int = 0
var h: int = 0
## Zeilen [typ, dx, dz, dl, rot, rezept, mk, schicht, filter(;-getrennt)].
var rows: Array[Array] = []


## Blaupausen-Plätze des Konzerns.
class Book:
	extends RefCounted
	var slots: Array[FactoryBlueprint] = []

	func _init() -> void:
		slots.resize(FactoryBlueprint.SLOTS)

	func get_slot(i: int) -> FactoryBlueprint:
		return slots[i] if i >= 0 and i < slots.size() else null

	## Speichert [param bp] auf Platz [param i]; false bei ungültigem Platz.
	func set_slot(i: int, bp: FactoryBlueprint) -> bool:
		if i < 0 or i >= slots.size():
			return false
		slots[i] = bp
		return true

	func to_array() -> Array:
		var out: Array = []
		for bp: FactoryBlueprint in slots:
			if bp != null:
				out.append(bp.to_dict())
			else:
				out.append(null)
		return out

	static func from_array(v: Variant) -> Book:
		var b: Book = Book.new()
		if typeof(v) != TYPE_ARRAY:
			return b
		var a: Array = v
		for i: int in mini(a.size(), FactoryBlueprint.SLOTS):
			b.slots[i] = FactoryBlueprint.from_dict(a[i])
		return b


## Teile im Rechteck (cx0, cz0) … (cx1, cz1) auf den Ebenen ab [param lvl] (nur Teile, die ganz
## darin liegen). Bei einem Fehler ist [member reason] gesetzt ([constant TOO_BIG] …).
static func capture(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	cx0: int,
	cz0: int,
	cx1: int,
	cz1: int,
	lvl: int,
	bp_label: String
) -> FactoryBlueprint:
	var bp: FactoryBlueprint = FactoryBlueprint.new()
	var x0: int = mini(cx0, cx1)
	var z0: int = mini(cz0, cz1)
	var x1: int = maxi(cx0, cx1)
	var z1: int = maxi(cz0, cz1)
	var wd: int = x1 - x0 + 1
	var ht: int = z1 - z0 + 1
	if wd > MAX_EDGE or ht > MAX_EDGE:
		bp.reason = TOO_BIG
		return bp
	var picked: Array[FactoryMap.Part] = []
	for p: FactoryMap.Part in map.parts_sorted():
		if p.lvl < lvl:
			continue
		var inside: bool = true
		for c: Vector3i in map.cells_of(p):
			inside = inside and c.x >= x0 and c.x <= x1 and c.y >= z0 and c.y <= z1
		if inside:
			picked.append(p)
	var limit: int = mini(
		MAX_PARTS, fd.limit("blueprint_parts") if fd.limit("blueprint_parts") > 0 else MAX_PARTS
	)
	if picked.size() > limit:
		bp.reason = TOO_MANY
		return bp
	if picked.is_empty():
		bp.reason = EMPTY
		return bp
	bp.bp_name = bp_label.left(NAME_MAX)
	bp.w = wd
	bp.h = ht
	for p: FactoryMap.Part in picked:
		bp.rows.append(
			[
				p.type,
				p.cx - x0,
				p.cz - z0,
				p.lvl - lvl,
				p.rot,
				p.recipe,
				p.mk,
				p.shift,
				";".join(p.filters)
			]
		)
	return bp


## Um [param quarter] × 90° gegen den Uhrzeigersinn gedrehte Kopie (Rechteck w × h wird h × w).
func rotated(fd: DefsFactory3.Factory3Def, quarter: int) -> FactoryBlueprint:
	var cur: FactoryBlueprint = self
	for _i: int in posmod(quarter, 4):
		cur = cur._rotated_once(fd)
	return cur if cur != self else duplicate()


func _rotated_once(fd: DefsFactory3.Factory3Def) -> FactoryBlueprint:
	var out: FactoryBlueprint = FactoryBlueprint.new()
	out.bp_name = bp_name
	out.w = h
	out.h = w
	for r: Array in rows:
		var tname: String = r[0]
		var rot: int = r[4]
		var dz: int = r[2]
		var def: DefsFactory3.PartDef = fd.part(tname)
		var size: Vector2i = FactoryMap.rotated_size(def, rot) if def != null else Vector2i.ONE
		var nr: Array = r.duplicate()
		nr[1] = h - dz - size.y
		nr[2] = r[1]
		nr[4] = posmod(rot + 1, 4)
		out.rows.append(nr)
	return out


func duplicate() -> FactoryBlueprint:
	var out: FactoryBlueprint = FactoryBlueprint.new()
	out.bp_name = bp_name
	out.w = w
	out.h = h
	for r: Array in rows:
		out.rows.append(r.duplicate())
	return out


## Teile an Position (cx, cz, lvl) nach Drehung um [param quarter] × 90°, in Einfügereihenfolge:
## nach Ebene, Fundamente einer Ebene vor allem anderen, sonst Reihenfolge der Blaupause.
func to_parts(
	fd: DefsFactory3.Factory3Def, cx: int, cz: int, lvl: int, quarter: int = 0
) -> Array[FactoryMap.Part]:
	var bp: FactoryBlueprint = rotated(fd, quarter)
	var keyed: Array[Array] = []
	for i: int in bp.rows.size():
		var r: Array = bp.rows[i]
		var tname: String = r[0]
		var dl: int = r[3]
		var def: DefsFactory3.PartDef = fd.part(tname)
		var foundation: bool = def != null and def.kind == DefsFactory3.KIND_FOUNDATION
		var key: int = ((lvl + dl) * 2 + (0 if foundation else 1)) * 100000 + i
		keyed.append([key, i])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as int) < (b[0] as int))
	var out: Array[FactoryMap.Part] = []
	for k: Array in keyed:
		var idx: int = k[1]
		var r: Array = bp.rows[idx]
		var tname: String = r[0]
		var dx: int = r[1]
		var dz: int = r[2]
		var dl: int = r[3]
		var rot: int = r[4]
		var recipe: String = r[5]
		var mk: int = r[6]
		var shift: int = r[7]
		var filters: String = r[8]
		var p: FactoryMap.Part = FactoryMap.Part.make(
			tname, cx + dx, cz + dz, lvl + dl, rot, recipe, mk, shift
		)
		if filters != "":
			p.filters = filters.split(";")
		out.append(p)
	return out


func to_dict() -> Dictionary:
	return {"name": bp_name, "w": w, "h": h, "rows": rows.duplicate(true)}


## Aus JSON; null bei kaputten Daten (tolerant für Spielstände).
static func from_dict(v: Variant) -> FactoryBlueprint:
	if typeof(v) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = v
	var bp: FactoryBlueprint = FactoryBlueprint.new()
	var nm: Variant = d.get("name", "")
	bp.bp_name = (nm as String).left(NAME_MAX) if typeof(nm) == TYPE_STRING else ""
	bp.w = FactoryMap.as_int(d.get("w"))
	bp.h = FactoryMap.as_int(d.get("h"))
	if bp.w < 1 or bp.h < 1 or bp.w > MAX_EDGE or bp.h > MAX_EDGE:
		return null
	var raw: Variant = d.get("rows", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() > MAX_PARTS:
		return null
	for r: Variant in raw as Array:
		var row: Array = _row_from(r)
		if row.is_empty():
			return null
		bp.rows.append(row)
	return bp


static func _row_from(v: Variant) -> Array:
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != 9:
		return []
	var a: Array = v
	var out: Array = [a[0]]
	if typeof(a[0]) != TYPE_STRING or typeof(a[5]) != TYPE_STRING or typeof(a[8]) != TYPE_STRING:
		return []
	for i: int in [1, 2, 3, 4]:
		var n: int = FactoryMap.as_int(a[i])
		if n == FactoryMap.BAD_INT:
			return []
		out.append(n)
	out.append(a[5])
	for i: int in [6, 7]:
		var n: int = FactoryMap.as_int(a[i])
		if n == FactoryMap.BAD_INT:
			return []
		out.append(n)
	out.append(a[8])
	return out
