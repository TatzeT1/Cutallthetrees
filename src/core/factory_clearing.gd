class_name FactoryClearing
extends RefCounted
## Geräumte Flächen des Werks (M5.11 Teil 3, Wunsch des Users 2026-12-02): Rechtecke aus Feldern
## (cx0, cz0, cx1, cz1 einschließlich), auf denen Stümpfe und hohes Gras weg sind („Fläche
## räumen“, Befehl `terrain_clear`, auch jede planierte Fläche). Dasselbe gilt automatisch unter
## jedem Bauteil und Fundament ([method covers_cell] fragt die Karte). Für die Logik zählen
## Stümpfe dort als verrottet ([method LogCommands.clear_reason]); die Darstellung (Stümpfe, Gras)
## spart die Felder aus ([member snapshot], [SiteKeepout.stump_blocked]).
## Ganzzahlig, deterministisch, ohne Physik; im Spielstand als Zeilen [cx0, cz0, cx1, cz1].

## Höchstzahl der Rechtecke.
const MAX_ROWS: int = 1024

## Abbild für die Darstellung (Worker-Threads des Waldes lesen es, die Haupt-Schleife ersetzt es):
## Feld Vector2i → true.
static var snapshot: Dictionary = {}

var rev: int = 0
## Zeilen [cx0, cz0, cx1, cz1], älteste zuerst.
var rows: Array[PackedInt32Array] = []


func count() -> int:
	return rows.size()


## Fügt ein Rechteck an (beliebige Ecken); false bei zu vielen Rechtecken.
func add(cx0: int, cz0: int, cx1: int, cz1: int) -> bool:
	if rows.size() >= MAX_ROWS:
		return false
	rows.append(PackedInt32Array([mini(cx0, cx1), mini(cz0, cz1), maxi(cx0, cx1), maxi(cz0, cz1)]))
	rev += 1
	return true


## true, wenn das Feld (cx, cz) ausdrücklich geräumt wurde.
func has_cell(cx: int, cz: int) -> bool:
	for r: PackedInt32Array in rows:
		if cx >= r[0] and cx <= r[2] and cz >= r[1] and cz <= r[3]:
			return true
	return false


## true, wenn Stümpfe am Weltpunkt ([param wx], [param wz]) weg sind: Feld geräumt oder belegt
## (Bauteil auf dem Boden, Fundament der Ebene 1).
func covers_cell(map: FactoryMap, cx: int, cz: int) -> bool:
	if has_cell(cx, cz):
		return true
	return map.part_at(cx, cz, 0) != null or map.floor_at(cx, cz, 1) != null


## Wie [method covers_cell] für einen Weltpunkt.
func covers_world(map: FactoryMap, wx: float, wz: float) -> bool:
	var c: Vector2i = FactoryWorks.cell_at(wx, wz)
	return covers_cell(map, c.x, c.y)


## Abbild aller Felder (geräumt oder belegt) für die Darstellung; neues Dictionary.
func make_snapshot(map: FactoryMap) -> Dictionary:
	var out: Dictionary = {}
	for r: PackedInt32Array in rows:
		for cz: int in range(r[1], r[3] + 1):
			for cx: int in range(r[0], r[2] + 1):
				out[Vector2i(cx, cz)] = true
	for p: FactoryMap.Part in map.parts_sorted():
		for c: Vector3i in map.cells_of(p):
			if c.z <= 1:
				out[Vector2i(c.x, c.y)] = true
	return out


## true, wenn der Weltpunkt im Abbild liegt (Darstellung).
static func snapshot_has(wx: float, wz: float) -> bool:
	if snapshot.is_empty():
		return false
	return snapshot.has(FactoryWorks.cell_at(wx, wz))


## Spielstand: Liste von Zeilen.
func to_array() -> Array:
	var out: Array = []
	for r: PackedInt32Array in rows:
		out.append([r[0], r[1], r[2], r[3]])
	return out


## Tolerant: kaputte Zeilen entfallen.
static func from_array(v: Variant) -> FactoryClearing:
	var c: FactoryClearing = FactoryClearing.new()
	if typeof(v) != TYPE_ARRAY:
		return c
	for e: Variant in v as Array:
		if typeof(e) != TYPE_ARRAY or (e as Array).size() != 4:
			continue
		var n: PackedInt32Array = []
		for x: Variant in e as Array:
			n.append(FactoryMap.as_int(x))
		if n.has(FactoryMap.BAD_INT) or n[2] < n[0] or n[3] < n[1]:
			continue
		var big: bool = false
		for x: int in n:
			big = big or absi(x) > FactoryMap.COORD_MAX
		if not big and c.rows.size() < MAX_ROWS:
			c.rows.append(n)
	return c
