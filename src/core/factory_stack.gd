class_name FactoryStack
extends RefCounted
## Stapeln wie in Satisfactory (Paket W1; `docs/PLAN.md` Änderungslog 2026-12-04): Plattformen
## (Fundamente) tragen sich auf der Platte darunter oder hängen an einer Rampe bzw. an einer
## Nachbarplatte derselben Ebene; Rampen laufen Ebene für Ebene aneinander ([FactoryFloors]
## zeichnet die Flächen). Reine Funktionen auf [FactoryMap], ohne Zustand und ohne Nodes.
##
## Höhe: Eine Rampe steigt 1 m (ein Block = 4 m Länge, Vorderkante = hohe Kante). Zwischen zwei
## Ebenen liegen 5 m (Etage), also fünf Rampen. Eine Rampe der Ebene L mit Stufe s (0 … 4) beginnt
## bei `Höhe(L) + s m`; die Stufe steckt im Feld [member FactoryMap.Part.mk] als `1 + s` (Rampen
## haben keine Bandstufe), damit Spielstand, Befehl, Undo und Blaupause sie ohne neues Feld tragen.
## Ebene 0 kennt nur Stufe 0 (Boden bis Oberkante der Ebene 1).
##
## Halt: Ein Teil ist „verankert“, wenn ihn eine Kette aus Nachbarn bis zu einer Wurzel trägt:
## Wurzeln sind Fundamente der Ebene 1 und Rampen auf dem Boden. Nachbarn (Kanten des Graphen):
## Platte über/unter Platte, Platte neben Platte, Rampe auf der Platte (Stufe 0), Rampenende an
## Plattenkante oder an Rampenende auf gleicher Höhe und in gleicher Richtung.

## Anstieg einer Rampe (cm).
const RISE_CM: int = 100
## Mindest-Kopffreiheit (cm) unter einer Platte über einer Rampe.
const CLEAR_CM: int = 300
## Dicke einer Platte der Ebene ≥ 2 (cm); Ebene 1 reicht massiv bis zum Boden.
const SLAB_CM: int = 100


## Zahl der Rampenstufen je Etage (5 bei 500 cm Etage).
static func steps(fd: DefsFactory3.Factory3Def) -> int:
	return maxi(floori(float(fd.storey_cm) / float(RISE_CM)), 1)


## true für das Bauteil „Rampe“ (nicht Treppe, nicht Bandrampe).
static func is_ramp(def: DefsFactory3.PartDef) -> bool:
	return (
		def != null and def.kind == DefsFactory3.KIND_PIECE and def.piece == DefsFactory3.PIECE_RAMP
	)


## Stufe 0 … steps−1 einer Rampe (sonst 0).
static func step_of(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	if not is_ramp(fd.part(p.type)):
		return 0
	return maxi(p.mk - 1, 0)


## Zusatzhöhe (cm) der Rampenstufe über der Ebene; 0 für alles andere.
static func step_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return step_of(fd, p) * RISE_CM


## Höhe (cm) der niedrigen Kante einer Rampe über dem Gelände.
static func low_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return fd.level_height_cm(p.lvl) + step_cm(fd, p)


## Höhe (cm) der hohen Kante.
static func high_cm(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> int:
	return low_cm(fd, p) + RISE_CM


## Rampe der Höhe [param elev_cm] (niedrige Kante) als (Ebene, Stufe); Höhe 0 = Boden.
static func level_step(fd: DefsFactory3.Factory3Def, elev_cm: int) -> Vector2i:
	var lvl: int = 0
	for l: int in range(fd.max_level, 0, -1):
		if fd.level_height_cm(l) <= elev_cm:
			lvl = l
			break
	return Vector2i(lvl, floori(float(elev_cm - fd.level_height_cm(lvl)) / float(RISE_CM)))


## Richtung der hohen Kante einer Rampe im Kartenrahmen.
static func front(p: FactoryMap.Part) -> Vector2i:
	return FactoryMap.rotate(Vector2i(0, 1), p.rot)


## Obere Kante (cm) und Unterkante (cm) der Platte [param p] (Ebene 1 reicht bis zum Boden).
static func slab_span(fd: DefsFactory3.Factory3Def, lvl: int) -> Vector2i:
	var top: int = fd.level_height_cm(lvl)
	return Vector2i(0 if lvl <= 1 else top - SLAB_CM, top)


# --- Nachbarn und Halt -----------------------------------------------------------------------


static func _add(out: Array[FactoryMap.Part], q: FactoryMap.Part) -> void:
	if q != null and not out.has(q):
		out.append(q)


## Platten (alle Ebenen) auf dem Block [param o] mit Oberkante [param top_cm].
static func _floors_with_top(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	o: Vector2i,
	top_cm: int,
	out: Array[FactoryMap.Part]
) -> void:
	for l: int in range(1, fd.max_level + 1):
		if fd.level_height_cm(l) == top_cm:
			_add(out, map.floor_at(o.x, o.y, l))


## Rampen (alle Ebenen) auf dem Block [param o] in Richtung [param d]; [param high] wählt, ob die
## hohe oder die niedrige Kante auf [param edge_cm] liegen soll.
static func _ramps_with_edge(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	o: Vector2i,
	d: Vector2i,
	edge_cm: int,
	high: bool,
	out: Array[FactoryMap.Part]
) -> void:
	for l: int in range(0, fd.max_level + 1):
		var r: FactoryMap.Part = map.part_at(o.x, o.y, l)
		if r == null or not is_ramp(fd.part(r.type)) or front(r) != d:
			continue
		if (high_cm(fd, r) if high else low_cm(fd, r)) == edge_cm:
			_add(out, r)


## Nachbarn von [param p] im Halte-Graphen (auch für ein Teil, das noch nicht im Werk steht).
static func links(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part
) -> Array[FactoryMap.Part]:
	var out: Array[FactoryMap.Part] = []
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var o: Vector2i = Vector2i(p.cx, p.cz)
	if def == null:
		return out
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		var top: int = fd.level_height_cm(p.lvl)
		_add(out, map.floor_at(o.x, o.y, p.lvl - 1) if p.lvl >= 2 else null)
		_add(out, map.floor_at(o.x, o.y, p.lvl + 1))
		var on: FactoryMap.Part = map.part_at(o.x, o.y, p.lvl)
		if on != null and is_ramp(fd.part(on.type)) and on.mk == 1:
			_add(out, on)
		for r: int in 4:
			var d: Vector2i = FactoryMap.rotate(Vector2i(0, 1), r)
			_add(out, map.floor_at(o.x + 2 * d.x, o.y + 2 * d.y, p.lvl))
			_ramps_with_edge(fd, map, o - 2 * d, d, top, true, out)
			_ramps_with_edge(fd, map, o + 2 * d, d, top, false, out)
	elif is_ramp(def):
		var d2: Vector2i = front(p)
		var lo: int = low_cm(fd, p)
		if p.lvl >= 1 and p.mk == 1:
			_add(out, map.floor_at(o.x, o.y, p.lvl))
		_floors_with_top(fd, map, o - 2 * d2, lo, out)
		_ramps_with_edge(fd, map, o - 2 * d2, d2, lo, true, out)
		_floors_with_top(fd, map, o + 2 * d2, lo + RISE_CM, out)
		_ramps_with_edge(fd, map, o + 2 * d2, d2, lo + RISE_CM, false, out)
	return out


## true für Teile, die ohne Nachbarn stehen: Fundament der Ebene 1 und Rampe auf dem Boden.
static func is_root(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> bool:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return false
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		return p.lvl == 1
	return is_ramp(def) and p.lvl == 0


## true, wenn [param start] über eine Kette von Nachbarn (ohne das Teil [param skip_id]) eine
## Wurzel erreicht.
static func anchored(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, start: FactoryMap.Part, skip_id: int = -1
) -> bool:
	var seen: Dictionary[int, bool] = {}
	var todo: Array[FactoryMap.Part] = [start]
	while not todo.is_empty():
		var cur: FactoryMap.Part = todo.pop_back()
		if cur.id > 0 and seen.has(cur.id):
			continue
		seen[cur.id] = true
		if is_root(fd, cur):
			return true
		for q: FactoryMap.Part in links(fd, map, cur):
			if q.id != skip_id and not seen.has(q.id):
				todo.append(q)
	return false


## true, wenn [param p] (noch nicht gesetzt) stehen kann: Wurzel oder ein verankerter Nachbar.
static func supported(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	if is_root(fd, p):
		return true
	for q: FactoryMap.Part in links(fd, map, p):
		if anchored(fd, map, q):
			return true
	return false


## true, wenn Teile ohne [param p] ihren Halt verlören (Nachbar war verankert, wäre es nicht mehr):
## das Teil darf erst nach der oberen Ebene bzw. dem Rampenende abgerissen werden.
static func carries(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	for q: FactoryMap.Part in links(fd, map, p):
		if anchored(fd, map, q) and not anchored(fd, map, q, p.id):
			return true
	return false


## true, wenn [param p] (Platte oder Rampe) ein Teil auf demselben Block mit zu wenig Kopffreiheit
## bedrängt: Platte über einer Rampe, Rampe unter einer Platte, zwei Rampen übereinander.
static func clash(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var o: Vector2i = Vector2i(p.cx, p.cz)
	if def == null:
		return false
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		var span: Vector2i = slab_span(fd, p.lvl)
		for l: int in range(0, fd.max_level + 1):
			var r: FactoryMap.Part = map.part_at(o.x, o.y, l)
			if r != null and is_ramp(fd.part(r.type)):
				if span.x < high_cm(fd, r) + CLEAR_CM and span.y > low_cm(fd, r):
					return true
		return false
	if not is_ramp(def):
		return false
	var lo: int = low_cm(fd, p)
	var hi: int = lo + RISE_CM
	for l: int in range(1, fd.max_level + 1):
		var f: FactoryMap.Part = map.floor_at(o.x, o.y, l)
		if f != null:
			var s: Vector2i = slab_span(fd, l)
			if s.x < hi + CLEAR_CM and s.y > lo:
				return true
	for l: int in range(0, fd.max_level + 1):
		var r2: FactoryMap.Part = map.part_at(o.x, o.y, l)
		if r2 == null or r2.id == p.id or l == p.lvl or not is_ramp(fd.part(r2.type)):
			continue
		var lo2: int = low_cm(fd, r2)
		if (lo2 >= lo and lo2 < hi + CLEAR_CM) or (lo >= lo2 and lo < lo2 + RISE_CM + CLEAR_CM):
			return true
	return false


# --- Einrasten -------------------------------------------------------------------------------


## Stellt eine Rampe am Block von [param part] so ein, dass sie sich an Boden, Platte oder
## Rampenende anschließt (Ebene, Stufe und Drehung ändern sich in [param part]): steht sie schon
## gültig auf einer Platte, bleibt es dabei; sonst eine Kette in der aktuellen Richtung (Rampe an
## Rampe; ab Ebene 1 auch Rampe an Plattenkante), dann der Ausgangszustand, dann die anderen
## Richtungen. [param geo] liefert Gelände und Ebenengrenze ohne Preis und Freischaltung. Gibt
## true zurück, wenn etwas Gültiges gefunden wurde (sonst bleibt [param part] unverändert).
static func snap_ramp(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, geo: FactoryMap.LandCtx
) -> bool:
	if not is_ramp(fd.part(part.type)):
		return false
	var rot0: int = part.rot
	var lvl0: int = part.lvl
	var mk0: int = part.mk
	if lvl0 >= 1 and _fits(fd, map, part, geo):
		return true
	if _chain_fit(fd, map, part, rot0, lvl0, geo):
		return true
	part.rot = rot0
	part.lvl = lvl0
	part.mk = mk0
	if _fits(fd, map, part, geo):
		return true
	for k: int in [1, 3, 2]:
		if _chain_fit(fd, map, part, posmod(rot0 + k, 4), lvl0, geo):
			return true
	part.rot = rot0
	part.lvl = lvl0
	part.mk = mk0
	return false


static func _fits(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, geo: FactoryMap.LandCtx
) -> bool:
	var why: String = map.can_place(fd, part, geo)
	return why == FactoryMap.OK


## Sucht für [param rot] eine Kette (Ebene ≥ 1), die am Block gültig ist; die Ebene nahe
## [param lvl0] gewinnt, dann die niedrigere Stufe. Beim Zielen auf den Boden ([param lvl0] 0)
## zählt nur der Anschluss an ein Rampenende, damit eine Rampe neben einer Platte nicht in der
## Luft einrastet.
static func _chain_fit(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	part: FactoryMap.Part,
	rot: int,
	lvl0: int,
	geo: FactoryMap.LandCtx
) -> bool:
	var order: Array[int] = []
	for dl: int in range(0, fd.max_level + 1):
		for sgn: int in [1, -1]:
			var l: int = lvl0 + dl * sgn
			if l >= 1 and l <= mini(fd.max_level, geo.max_lvl) and not order.has(l):
				order.append(l)
	for l: int in order:
		for s: int in steps(fd):
			var trial: FactoryMap.Part = part.clone()
			trial.rot = rot
			trial.lvl = l
			trial.mk = 1 + s
			if not _has_anchor(fd, map, trial, lvl0 >= 1):
				continue
			if _fits(fd, map, trial, geo):
				part.rot = rot
				part.lvl = l
				part.mk = 1 + s
				return true
	return false


## true, wenn [param trial] einen verankerten Nachbarn hat ([param any_kind] false: nur Rampen).
static func _has_anchor(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, trial: FactoryMap.Part, any_kind: bool
) -> bool:
	for q: FactoryMap.Part in links(fd, map, trial):
		if (any_kind or is_ramp(fd.part(q.type))) and anchored(fd, map, q):
			return true
	return false
