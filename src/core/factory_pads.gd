class_name FactoryPads
extends RefCounted
## Planierte Flächen des Werks (M5.11 Teil 3, `docs/HOLZWIRTSCHAFT.md` 7.1, 9.5 `terrain_level`):
## Rechtecke aus Feldern (cx0, cz0, cx1, cz1 einschließlich) mit einer Zielhöhe in cm. Planiert wird
## nur durch Aufschüttung (die Fläche liegt nie unter dem Gelände) und nur auf Bauland ohne
## Bauteile; die Plantage bleibt unberührt, weil Plantagen-Felder kein Bauland sind. Spätere
## Rechtecke überdecken frühere. Ganzzahlig und deterministisch; das Gelände selbst bleibt
## unverändert (Shader, Wald und Plantage lesen es weiter), die Ansicht zeichnet die Fläche und
## [method height_cm] ersetzt die Geländehöhe für Bau und Begehbarkeit.

## Höchstzahl der Rechtecke (Spielstand und Ansicht bleiben klein).
const MAX_PADS: int = 256
## Kein Rechteck an dieser Stelle.
const NONE: int = -2147483648
## Gründe (zusätzlich zu den Gründen von [FactoryMap]).
const TOO_BIG: String = "too_big"

var rev: int = 0
## Zeilen [cx0, cz0, cx1, cz1, h_cm], älteste zuerst.
var rows: Array[PackedInt32Array] = []


func count() -> int:
	return rows.size()


## Höhe (cm) der Fläche über Feld (cx, cz) oder [constant NONE].
func height_cm(cx: int, cz: int) -> int:
	for i: int in range(rows.size() - 1, -1, -1):
		var r: PackedInt32Array = rows[i]
		if cx >= r[0] and cx <= r[2] and cz >= r[1] and cz <= r[3]:
			return r[4]
	return NONE


## Fügt ein Rechteck an (Ecken in beliebiger Reihenfolge). false bei zu vielen Flächen.
func add(cx0: int, cz0: int, cx1: int, cz1: int, h_cm: int) -> bool:
	if rows.size() >= MAX_PADS:
		return false
	rows.append(
		PackedInt32Array([mini(cx0, cx1), mini(cz0, cz1), maxi(cx0, cx1), maxi(cz0, cz1), h_cm])
	)
	rev += 1
	return true


## Spielstand: Liste von Zeilen [cx0, cz0, cx1, cz1, h_cm].
func to_array() -> Array:
	var out: Array = []
	for r: PackedInt32Array in rows:
		out.append([r[0], r[1], r[2], r[3], r[4]])
	return out


## Tolerant: kaputte Zeilen entfallen.
static func from_array(v: Variant) -> FactoryPads:
	var p: FactoryPads = FactoryPads.new()
	if typeof(v) != TYPE_ARRAY:
		return p
	for e: Variant in v as Array:
		if typeof(e) != TYPE_ARRAY or (e as Array).size() != 5:
			continue
		var a: Array = e
		var n: PackedInt32Array = []
		for x: Variant in a:
			n.append(FactoryMap.as_int(x))
		if n.has(FactoryMap.BAD_INT) or n[2] < n[0] or n[3] < n[1]:
			continue
		if absi(n[0]) > FactoryMap.COORD_MAX or absi(n[2]) > FactoryMap.COORD_MAX:
			continue
		if absi(n[1]) > FactoryMap.COORD_MAX or absi(n[3]) > FactoryMap.COORD_MAX:
			continue
		if p.rows.size() < MAX_PADS:
			p.rows.append(n)
	return p
