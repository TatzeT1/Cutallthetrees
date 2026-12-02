class_name MapStaffTool
extends RefCounted
## Rechnung hinter der Personal-Zuweisung auf der großen Karte (M6 Teil 3): Rechteck aus zwei
## Weltpunkten im Raster der Zonen (2-m-Felder, höchstens 64 × 64), Teil unter dem Zeiger, Gebiet
## unter dem Zeiger. Reine Logik ohne Nodes ([MapCanvas] zeichnet und liest die Maus).


## Ein gerastertes Rechteck: Felder (beide Ecken eingeschlossen), Weltrechteck und ob die Seiten
## gekürzt werden mussten.
class Cells:
	extends RefCounted
	var cx0: int = 0
	var cz0: int = 0
	var cx1: int = 0
	var cz1: int = 0
	var rect: Rect2 = Rect2()
	var clamped: bool = false

	func width() -> int:
		return cx1 - cx0 + 1

	func height() -> int:
		return cz1 - cz0 + 1

	func area() -> int:
		return width() * height()


## Rastert das Rechteck zwischen [param a] (Start) und [param b] (Zeiger) in Weltmetern; jede
## Seite höchstens [param max_side] Felder lang (vom Start aus gekürzt), die Grenzen der Karte
## ([constant StaffRoster.MAX_CELL]) gelten.
static func snap(a: Vector2, b: Vector2, cell_m: float, max_side: int) -> Cells:
	var out: Cells = Cells.new()
	var ax: int = _cell(a.x, cell_m)
	var az: int = _cell(a.y, cell_m)
	var bx: int = _cell(b.x, cell_m)
	var bz: int = _cell(b.y, cell_m)
	var xs: Array[int] = _span(ax, bx, max_side)
	var zs: Array[int] = _span(az, bz, max_side)
	out.cx0 = xs[0]
	out.cx1 = xs[1]
	out.cz0 = zs[0]
	out.cz1 = zs[1]
	out.clamped = absi(bx - ax) + 1 > max_side or absi(bz - az) + 1 > max_side
	out.rect = Rect2(
		Vector2(float(out.cx0), float(out.cz0)) * cell_m,
		Vector2(float(out.width()), float(out.height())) * cell_m
	)
	return out


static func _cell(v: float, cell_m: float) -> int:
	return clampi(floori(v / cell_m), -StaffRoster.MAX_CELL, StaffRoster.MAX_CELL)


## [lo, hi] der Felder von [param a] nach [param b], höchstens [param max_side] lang.
static func _span(a: int, b: int, max_side: int) -> Array[int]:
	var lo: int = mini(a, b)
	var hi: int = maxi(a, b)
	if hi - lo + 1 > max_side:
		if b >= a:
			hi = lo + max_side - 1
		else:
			lo = hi - max_side + 1
	return [lo, hi]


## ID des Teils der Art [param kind] (z. B. `MapModel.K_INTAKE`) nächst [param at] innerhalb von
## [param max_m] Metern; −1, wenn keiner.
static func pick_part(snap_in: MapModel.Snapshot, kind: String, at: Vector2, max_m: float) -> int:
	var best: int = -1
	var best_d: float = max_m
	for f: MapModel.Feature in snap_in.features:
		if f.kind == kind and f.part_id >= 0:
			var d: float = f.pos.distance_to(at)
			if d <= best_d:
				best_d = d
				best = f.part_id
	return best


## Einsatz-Gebiet unter [param at] (das zuletzt gezeichnete gewinnt); null, wenn keins.
static func zone_at(snap_in: MapModel.Snapshot, at: Vector2) -> MapModel.Zone:
	var hit: MapModel.Zone = null
	for z: MapModel.Zone in snap_in.staff_zones:
		if z.rect.has_point(at):
			hit = z
	return hit
