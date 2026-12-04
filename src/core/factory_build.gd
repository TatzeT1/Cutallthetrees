class_name FactoryBuild
extends RefCounted
## Bau-Kern des Ego-Baus (M5.9 Teil 3, Paket F; Konzept `docs/HOLZWIRTSCHAFT.md` 7.2 bis 7.7):
## reine Funktionen auf [FactoryMap], ohne Nodes und ohne Zustand.
##
## - [method ghost]: Prüfung eines Teils mit Grund ([constant FactoryMap.OCCUPIED] …) und Vorschau,
##   mit welchen Ports des Bestands es sich verbinden würde ([class Link]).
## - [method auto_rotate]: Drehung, bei der die meisten Ports einrasten.
## - [method plan_belt] / [method plan_belt_ex]: L-Pfad für Bänder zwischen zwei Feldern mit
##   Kurven, Rampen, Liften und Brücken (Kreuzung).
## - [method row]: Reihe gleicher Teile (Zoop).
## - [method unit_price], [method quote], [method check_all]: Kosten und „ganz oder gar nicht“.
##
## Koordinaten: [Vector3i] (x = cx, y = cz, z = Ebene). Richtung h = (dx, dz) mit rot 0 = +z;
## [method rot_of] und [method dir_of] wandeln um. Alles ganzzahlig und deterministisch.

## Reasons zusätzlich zu den Gründen von [FactoryMap].
const TOO_LONG: String = "too_long"
const NO_PATH: String = "no_path"
const NO_RAMP_ROOM: String = "no_ramp_room"
## [param corner] 2 = Auto-Pfad ([BeltRouter]); 0/1 = L-Pfad erst x bzw. erst z.
const CORNER_AUTO: int = 2
const CANNOT_CROSS: String = "cannot_cross"
## Höchstzahl der Teile einer Reihe (7.2).
const MAX_ROW: int = 16

const BELT: String = "belt"
const CURVE_L: String = "belt_curve_l"
const CURVE_R: String = "belt_curve_r"
const RAMP_UP: String = "belt_ramp"
const RAMP_DOWN: String = "belt_ramp_down"
const LIFT_UP: String = "belt_lift"
const LIFT_DOWN: String = "belt_lift_down"
const BRIDGE: String = "bridge"


## Eine Verbindung, die ein Teil im Bestand herstellen würde.
class Link:
	extends RefCounted
	## Teil im Bestand und sein Typ.
	var part_id: int = 0
	var type: String = ""
	## Port des neuen Teils und Port der Gegenstelle.
	var port: String = ""
	var peer_port: String = ""
	## true = der neue Port ist ein Ausgang (das Teil liefert an den Bestand).
	var is_output: bool = false


## Ergebnis von [method ghost].
class Ghost:
	extends RefCounted
	var ok: bool = false
	## "" oder Grund wie [constant FactoryMap.OCCUPIED].
	var reason: String = ""
	var connects: Array[Link] = []
	## Preis des nächsten Stücks dieses Typs.
	var price: float = 0.0
	## Drehung, mit der geprüft wurde.
	var rot: int = 0


## Kostenvorschau für eine Teile-Liste.
class Quote:
	extends RefCounted
	var total: float = 0.0
	var prices: PackedFloat64Array = []
	## Erstattung für ersetzte Teile (Brücken).
	var refund: float = 0.0

	func net() -> float:
		return total - refund


## Ergebnis von [method check_all].
class Check:
	extends RefCounted
	var ok: bool = true
	var reason: String = ""
	## Index des ersten unzulässigen Teils (−1 = keins) und seine Zelle.
	var index: int = -1
	var cell: Vector3i = Vector3i.ZERO
	var quote: Quote = Quote.new()


## Ergebnis von [method plan_belt_ex].
class BeltPlan:
	extends RefCounted
	## Teile in Flussrichtung (leer, wenn kein Pfad möglich war: dann steht [member reason]).
	var parts: Array[FactoryMap.Part] = []
	## Straße Bänder, die zu Brücken werden (vor dem Setzen abzureißen).
	var replaced: PackedInt32Array = []
	var ok: bool = false
	var reason: String = ""
	var check: Check = Check.new()


# --- Geometrie -------------------------------------------------------------------------------


## Drehung (0 … 3), bei der die Vorderseite in Richtung [param h] zeigt (rot 0 = +z).
static func rot_of(h: Vector2i) -> int:
	if h == Vector2i(0, 1):
		return 0
	if h == Vector2i(-1, 0):
		return 1
	if h == Vector2i(0, -1):
		return 2
	return 3


## Richtung zur Drehung [param rot].
static func dir_of(rot: int) -> Vector2i:
	return FactoryMap.rotate(Vector2i(0, 1), rot)


## Feld, das hinter dem Port liegt (Mitte des Ports + Normale, in Feldern).
static func outside_cell(port: FactoryNet.Port) -> Vector2i:
	return Vector2i(
		floori(float(port.pos.x + port.normal.x) / 2.0),
		floori(float(port.pos.y + port.normal.y) / 2.0)
	)


## Preis des nächsten Stücks von [param type], wenn schon [param owned] stehen (Grundpreis ×
## Wachstum^n; die erste Annahme ist gratis, die zweite kostet den Grundpreis).
static func unit_price(fd: DefsFactory3.Factory3Def, type: String, owned: int) -> float:
	var def: DefsFactory3.PartDef = fd.part(type)
	if def == null:
		return 0.0
	if def.free_first:
		return 0.0 if owned <= 0 else def.base_cost * pow(def.cost_growth, owned - 1)
	return def.base_cost * pow(def.cost_growth, owned)


## Erstattung beim Abriss des Teils [param id] (zuletzt gezahlter Stückpreis, symmetrisch zum Kauf).
static func refund_of(fd: DefsFactory3.Factory3Def, map: FactoryMap, id: int) -> float:
	var p: FactoryMap.Part = map.part(id)
	if p == null:
		return 0.0
	return unit_price(fd, p.type, map.count_type(p.type) - 1)


# --- Ghost -----------------------------------------------------------------------------------


## Prüft [param part] (ohne es zu setzen): Grund, Preis und Verbindungen. Die Verbindungen werden
## auch bei einem Grund geliefert (Vorschau „würde verbinden mit …“).
static func ghost(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, land: FactoryMap.LandCtx
) -> Ghost:
	var g: Ghost = Ghost.new()
	g.reason = map.can_place(fd, part, land)
	g.ok = g.reason == FactoryMap.OK
	g.rot = part.rot
	g.price = unit_price(fd, part.type, map.count_type(part.type))
	g.connects = links_of(fd, map, part)
	return g


## Verbindungen, die [param part] im Bestand herstellen würde: ein Port liegt an derselben Stelle
## und Höhe wie ein Port der Gegenrichtung mit entgegengesetzter Normale.
static func links_of(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part
) -> Array[Link]:
	var out: Array[Link] = []
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, part):
		var c: Vector2i = outside_cell(port)
		var seen: Dictionary[int, bool] = {}
		for lvl: int in fd.max_level + 1:
			var other: FactoryMap.Part = map.part_at(c.x, c.y, lvl)
			if other == null or other.id == part.id or seen.has(other.id):
				continue
			seen[other.id] = true
			for op: FactoryNet.Port in FactoryNet.ports_of(fd, other):
				if (
					op.pos == port.pos
					and op.normal == -port.normal
					and op.is_input != port.is_input
				):
					var l: Link = Link.new()
					l.part_id = other.id
					l.type = other.type
					l.port = port.name
					l.peer_port = op.name
					l.is_output = not port.is_input
					out.append(l)
	return out


## Drehung (0 … 3) für [param part], bei der gültig platzierbar die meisten Ports einrasten; die
## aktuelle Drehung gewinnt bei Gleichstand, ohne mögliche Verbindung bleibt sie.
static func auto_rotate(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, part: FactoryMap.Part, land: FactoryMap.LandCtx
) -> int:
	var best: int = posmod(part.rot, 4)
	var best_score: int = -1
	for i: int in 4:
		var trial: FactoryMap.Part = part.clone()
		trial.rot = posmod(part.rot + i, 4)
		var links: int = links_of(fd, map, trial).size()
		if links == 0:
			continue
		var geo: String = map.can_place(fd, trial, _geo_land(land))
		var score: int = links + (1000 if geo == FactoryMap.OK else 0)
		if score > best_score:
			best_score = score
			best = trial.rot
	return best


# --- Kosten und Gesamtprüfung ----------------------------------------------------------------


## Kosten von [param parts] in Setzreihenfolge (Wachstum läuft mit); [param replaced] = IDs, die
## vorher abgerissen werden (Erstattung).
static func quote(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	parts: Array[FactoryMap.Part],
	replaced: PackedInt32Array = PackedInt32Array()
) -> Quote:
	var q: Quote = Quote.new()
	var owned: Dictionary[String, int] = {}
	var gone: Dictionary[String, int] = {}
	for id: int in replaced:
		var r: FactoryMap.Part = map.part(id)
		if r == null:
			continue
		var before: int = gone.get(r.type, 0)
		q.refund += unit_price(fd, r.type, map.count_type(r.type) - 1 - before)
		gone[r.type] = before + 1
	for p: FactoryMap.Part in parts:
		var n: int = owned.get(p.type, map.count_type(p.type) - gone.get(p.type, 0))
		var price: float = unit_price(fd, p.type, n)
		q.prices.append(price)
		q.total += price
		owned[p.type] = n + 1
	return q


## „Ganz oder gar nicht“: setzt [param parts] der Reihe nach auf einer Kopie von [param map]
## (nach dem Abriss von [param replaced]) und meldet den ersten Grund samt Zelle. [param money]
## begrenzt die Gesamtkosten ([constant FactoryMap.TOO_EXPENSIVE]).
static func check_all(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	parts: Array[FactoryMap.Part],
	land: FactoryMap.LandCtx,
	replaced: PackedInt32Array = PackedInt32Array(),
	money: float = INF
) -> Check:
	var c: Check = Check.new()
	c.quote = quote(fd, map, parts, replaced)
	# Ein einzelnes Teil ohne Abriss prüft [method FactoryMap.can_place] am echten Werk; die Kopie
	# für mehrere Teile kostet je Prüfung O(Teile) (Befund R1-01).
	var single: bool = parts.size() == 1 and replaced.is_empty()
	var scratch: FactoryMap = map if single else FactoryMap.from_dict(map.to_dict(), fd)
	for id: int in replaced:
		scratch.remove(id)
	var geo: FactoryMap.LandCtx = _geo_land(land)
	for i: int in parts.size():
		var p: FactoryMap.Part = parts[i].clone()
		var why: String = scratch.can_place(fd, p, geo)
		if why == FactoryMap.OK and land != null and not _open(land, p):
			why = FactoryMap.LOCKED
		if why == FactoryMap.OK and not single and scratch.add(p) < 0:
			why = FactoryMap.OCCUPIED
		if why != FactoryMap.OK:
			c.ok = false
			c.reason = why
			c.index = i
			c.cell = Vector3i(p.cx, p.cz, p.lvl)
			return c
	if c.quote.net() > money:
		c.ok = false
		c.reason = FactoryMap.TOO_EXPENSIVE
	return c


## true, wenn Bauteil (und Band-Stufe) und Rezept von [param p] im Pfad „Fabrik“ frei sind.
static func _open(land: FactoryMap.LandCtx, p: FactoryMap.Part) -> bool:
	return (
		p.lvl <= land.max_lvl
		and land.is_unlocked(p.type, p.mk)
		and (p.recipe == "" or land.is_recipe_open(p.recipe))
	)


## [param land] ohne Freischaltung und Preisprüfung (Geometrie und Gelände bleiben).
static func _geo_land(land: FactoryMap.LandCtx) -> FactoryMap.LandCtx:
	var g: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	if land != null:
		g.is_clear = land.is_clear
		g.height = land.height
	return g


# --- Reihe (Zoop) ----------------------------------------------------------------------------


## Reihe gleicher Teile von [param a] Richtung [param b] (entlang der längeren Achse), Abstand
## = Größe + [param gap] Felder, höchstens [constant MAX_ROW]. [param a] ist die kleinste Zelle
## des ersten Teils.
static func row(
	fd: DefsFactory3.Factory3Def,
	_map: FactoryMap,
	type: String,
	a: Vector3i,
	b: Vector3i,
	rot: int,
	gap: int = 0,
	recipe: String = "",
	mk: int = 1
) -> Array[FactoryMap.Part]:
	var def: DefsFactory3.PartDef = fd.part(type)
	if def == null:
		return []
	var h: Vector2i = row_dir(a, b)
	var size: Vector2i = FactoryMap.rotated_size(def, rot)
	var step: int = (size.x if h.x != 0 else size.y) + maxi(gap, 0)
	var dist: int = absi(b.x - a.x) if h.x != 0 else absi(b.y - a.y)
	var n: int = mini(floori(float(dist) / float(step)) + 1, MAX_ROW)
	return row_n(fd, type, a, h, n, rot, gap, recipe, mk)


## Richtung einer Reihe von [param a] nach [param b]: die längere Achse (bei Gleichstand x).
static func row_dir(a: Vector3i, b: Vector3i) -> Vector2i:
	var dx: int = b.x - a.x
	var dz: int = b.y - a.y
	if absi(dx) >= absi(dz):
		return Vector2i(signi(dx) if dx != 0 else 1, 0)
	return Vector2i(0, signi(dz))


## [param n] Teile ab [param a] in Richtung [param h] (Einheitsvektor), Abstand Größe + gap.
static func row_n(
	fd: DefsFactory3.Factory3Def,
	type: String,
	a: Vector3i,
	h: Vector2i,
	n: int,
	rot: int,
	gap: int = 0,
	recipe: String = "",
	mk: int = 1
) -> Array[FactoryMap.Part]:
	var out: Array[FactoryMap.Part] = []
	var def: DefsFactory3.PartDef = fd.part(type)
	if def == null or h == Vector2i.ZERO:
		return out
	var size: Vector2i = FactoryMap.rotated_size(def, rot)
	var step: int = (size.x if h.x != 0 else size.y) + maxi(gap, 0)
	# Rampen ohne Lücke in Richtung ihrer Front (oder zurück) steigen (fallen) Block für Block:
	# eine Reihe ergibt einen Rampenturm (Paket W1, [FactoryStack]).
	var slope: int = 0
	if FactoryStack.is_ramp(def) and gap <= 0:
		var f: Vector2i = FactoryMap.rotate(Vector2i(0, 1), rot)
		slope = 1 if h == f else (-1 if h == -f else 0)
	var e0: int = fd.level_height_cm(a.z) + (mk - 1) * FactoryStack.RISE_CM
	for i: int in clampi(n, 1, MAX_ROW):
		var p: FactoryMap.Part = FactoryMap.Part.make(
			type, a.x + h.x * i * step, a.y + h.y * i * step, a.z, rot, recipe, mk
		)
		if slope != 0 and i > 0:
			var e: int = e0 + slope * i * FactoryStack.RISE_CM
			if e < 0:
				break
			var ls: Vector2i = FactoryStack.level_step(fd, e)
			p.lvl = ls.x
			p.mk = 1 + ls.y
		out.append(p)
	return out


# --- Bänder ziehen ---------------------------------------------------------------------------


## Wie [method plan_belt_ex], liefert nur die Teile (leer, wenn kein Pfad möglich ist).
static func plan_belt(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	a: Vector3i,
	b: Vector3i,
	mk: int,
	corner: int = 0,
	land: FactoryMap.LandCtx = null
) -> Array[FactoryMap.Part]:
	return plan_belt_ex(fd, map, a, b, mk, corner, land).parts


## L-Pfad von Feld [param a] zu Feld [param b] (beide inklusive; Ebene = z). [param corner] 0 =
## erst x, 1 = erst z. [param dir0]/[param dir_end] = Richtung in die erste bzw. aus der letzten
## Zelle (0 … 3 wie rot, −1 = Pfadrichtung); weicht sie ab, wird die Zelle zur Kurve.
##
## Ebenenwechsel: Ebene 0 → 1 Rampe (2 Felder, +1 m), Ebene n → n+1 (n ≥ 1) Lift (1 Feld,
## +5 m), abwärts spiegelbildlich; die Wechsel liegen so früh wie möglich, wo davor und danach
## gebaut werden kann. Kreuzt der Pfad ein gerades Band, wird dort eine Brücke gesetzt, davor
## eine Rampe und danach eine Rampe abwärts (Brücke nur, wenn die Richtung des gekreuzten Bands
## um 90° nach links gedreht der Pfadrichtung entspricht). Höchstens
## [member DefsFactory3.Factory3Def.max_belt_path] Felder.
static func plan_belt_ex(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	a: Vector3i,
	b: Vector3i,
	mk: int,
	corner: int = 0,
	land: FactoryMap.LandCtx = null,
	dir0: int = -1,
	dir_end: int = -1,
	path: Array[Vector2i] = []
) -> BeltPlan:
	var plan: BeltPlan = BeltPlan.new()
	var cells: Array[Vector2i] = path
	if cells.is_empty() and corner == CORNER_AUTO and a.z == b.z:
		var rt: BeltRouter.Route = BeltRouter.route(
			fd, map, land if land != null else FactoryMap.LandCtx.flat(), a, b, dir0, dir_end
		)
		if not rt.ok:
			plan.reason = rt.reason
			return plan
		cells = rt.cells
	elif cells.is_empty():
		cells = _l_path(a, b, corner)
	if cells.size() > fd.max_belt_path:
		plan.reason = TOO_LONG
		return plan
	var n: int = cells.size()
	var hin: Array[Vector2i] = []
	var hout: Array[Vector2i] = []
	for i: int in n:
		var out_dir: Vector2i = dir_of(dir_end) if dir_end >= 0 else Vector2i.ZERO
		if i < n - 1:
			out_dir = cells[i + 1] - cells[i]
		var in_dir: Vector2i = dir_of(dir0) if dir0 >= 0 else Vector2i.ZERO
		if i > 0:
			in_dir = hout[i - 1]
		if in_dir == Vector2i.ZERO:
			in_dir = out_dir if out_dir != Vector2i.ZERO else Vector2i(0, 1)
		if out_dir == Vector2i.ZERO:
			out_dir = in_dir
		if in_dir == -out_dir:
			plan.reason = NO_PATH
			return plan
		hin.append(in_dir)
		hout.append(out_dir)
	var geo: FactoryMap.LandCtx = _geo_land(land)
	var kinds: Array[String] = []
	var levels: Array[int] = []
	kinds.resize(n)
	levels.resize(n)
	kinds.fill("")
	levels.fill(a.z)
	var why: String = _place_steps(fd, map, geo, mk, cells, hin, hout, a.z, b.z, kinds, levels)
	if why == "":
		why = _place_bridges(fd, map, cells, hin, hout, kinds, levels, plan)
	if why != "":
		plan.reason = why
		return plan
	_build_parts(map, mk, cells, hin, hout, kinds, levels, plan)
	var chk: Check = check_all(fd, map, plan.parts, land, plan.replaced)
	plan.check = chk
	plan.ok = chk.ok
	plan.reason = chk.reason
	return plan


## Reihenfolge der Pfadarten, die ein Plan probiert: bei Auto erst der Auto-Weg, dann beide
## L-Pfade; bei 0/1 zuerst die gewählte Ecke, dann die andere.
static func corner_order(corner: int) -> Array[int]:
	if corner == CORNER_AUTO:
		return [CORNER_AUTO, 0, 1]
	return [corner, 1 - corner]


## Zellen des L-Pfads einschließlich beider Enden.
static func _l_path(a: Vector3i, b: Vector3i, corner: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(a.x, a.y)]
	var cur: Vector2i = out[0]
	var legs: Array[Vector2i] = [Vector2i(b.x - a.x, 0), Vector2i(0, b.y - a.y)]
	if corner == 1:
		legs.reverse()
	for leg: Vector2i in legs:
		var step: Vector2i = Vector2i(signi(leg.x), signi(leg.y))
		for _i: int in absi(leg.x) + absi(leg.y):
			cur += step
			out.append(cur)
	return out


## Stufen des Ebenenwechsels von [param la] nach [param lb]: [Art, Ebene des Teils, Zielebene].
static func _steps(la: int, lb: int) -> Array[Array]:
	var out: Array[Array] = []
	var l: int = la
	while l != lb:
		if l < lb:
			if l == 0:
				out.append([RAMP_UP, 0, 1])
			else:
				out.append([LIFT_UP, l, l + 1])
			l += 1
		else:
			if l == 1:
				out.append([RAMP_DOWN, 0, 0])
			else:
				out.append([LIFT_DOWN, l - 1, l - 1])
			l -= 1
	return out


static func _width(kind: String) -> int:
	return 2 if kind == RAMP_UP or kind == RAMP_DOWN else 1


## Legt die Ebenenwechsel in den Pfad: Art und Ebene je Zelle, Start-Indizes der Stücke.
static func _place_steps(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	geo: FactoryMap.LandCtx,
	mk: int,
	cells: Array[Vector2i],
	hin: Array[Vector2i],
	hout: Array[Vector2i],
	la: int,
	lb: int,
	kinds: Array[String],
	levels: Array[int],
) -> String:
	var n: int = cells.size()
	var pos: int = 0
	var level: int = la
	for st: Array in _steps(la, lb):
		var kind: String = st[0]
		var piece_lvl: int = st[1]
		var w: int = _width(kind)
		var found: int = -1
		var i: int = pos
		while i + w <= n and found < 0:
			var straight: bool = true
			for k: int in w:
				straight = straight and hin[i + k] == hout[i + k]
			if straight and _piece_ok(fd, map, geo, mk, kind, piece_lvl, cells, hout, i, w, st):
				found = i
			i += 1
		if found < 0:
			return NO_RAMP_ROOM
		for k: int in found - pos:
			levels[pos + k] = level
		for k: int in w:
			kinds[found + k] = kind
			levels[found + k] = piece_lvl
		pos = found + w
		level = _level_after(st)
		for k: int in range(pos, n):
			levels[k] = level
	return ""


## Ebene nach dem Stück (dritter Eintrag der Stufe).
static func _level_after(st: Array) -> int:
	return st[2]


## Passt das Stück ab Index [param i] und die Zelle danach auf der neuen Ebene?
static func _piece_ok(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	geo: FactoryMap.LandCtx,
	mk: int,
	kind: String,
	lvl: int,
	cells: Array[Vector2i],
	hout: Array[Vector2i],
	i: int,
	w: int,
	st: Array
) -> bool:
	var piece: FactoryMap.Part = _piece_part(kind, lvl, cells, hout, i, w, mk)
	if map.can_place(fd, piece, geo) != FactoryMap.OK:
		return false
	var next: int = i + w
	if next < cells.size():
		var after: FactoryMap.Part = FactoryMap.Part.make(
			BELT, cells[next].x, cells[next].y, _level_after(st), rot_of(hout[next]), "", mk
		)
		if map.can_place(fd, after, geo) != FactoryMap.OK:
			return false
	return true


static func _piece_part(
	kind: String, lvl: int, cells: Array[Vector2i], hout: Array[Vector2i], i: int, w: int, mk: int
) -> FactoryMap.Part:
	var lo: Vector2i = cells[i]
	for k: int in w:
		lo = Vector2i(mini(lo.x, cells[i + k].x), mini(lo.y, cells[i + k].y))
	return FactoryMap.Part.make(kind, lo.x, lo.y, lvl, rot_of(hout[i]), "", mk)


## Brücken: gekreuzte gerade Bänder, davor und danach Rampen. Verändert [param kinds].
static func _place_bridges(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	cells: Array[Vector2i],
	hin: Array[Vector2i],
	hout: Array[Vector2i],
	kinds: Array[String],
	levels: Array[int],
	plan: BeltPlan
) -> String:
	var n: int = cells.size()
	var i: int = 0
	while i < n:
		var existing: FactoryMap.Part = map.part_at(cells[i].x, cells[i].y, levels[i])
		if kinds[i] != "" or existing == null or fd.part(existing.type) == null:
			i += 1
			continue
		if existing.type != BELT:
			i += 1
			continue
		# Lauf gekreuzter Bänder [i, j].
		var j: int = i
		while j + 1 < n and _crossable(map, cells[j + 1], levels[j + 1], kinds[j + 1]):
			j += 1
		var why: String = _bridge_run(map, cells, hin, hout, kinds, levels, i, j, plan)
		if why != "":
			return why
		i = j + 1
	return ""


static func _crossable(map: FactoryMap, cell: Vector2i, lvl: int, kind: String) -> bool:
	var e: FactoryMap.Part = map.part_at(cell.x, cell.y, lvl)
	return kind == "" and e != null and e.type == BELT


static func _bridge_run(
	map: FactoryMap,
	cells: Array[Vector2i],
	hin: Array[Vector2i],
	hout: Array[Vector2i],
	kinds: Array[String],
	levels: Array[int],
	i: int,
	j: int,
	plan: BeltPlan
) -> String:
	var n: int = cells.size()
	if i < 2 or j + 2 >= n:
		return CANNOT_CROSS
	for k: int in range(i - 2, j + 3):
		if hin[k] != hout[k] or levels[k] != levels[i]:
			return CANNOT_CROSS
		if (k < i or k > j) and kinds[k] != "":
			return CANNOT_CROSS
	var h: Vector2i = hout[i]
	var upper: int = 0
	for r: int in 4:
		if FactoryMap.rotate(Vector2i(1, 0), r) == h:
			upper = r
	var lane0: Vector2i = dir_of(upper)
	for k: int in range(i, j + 1):
		var e: FactoryMap.Part = map.part_at(cells[k].x, cells[k].y, levels[k])
		if e == null or e.type != BELT or dir_of(e.rot) != lane0 or hout[k] != h:
			return CANNOT_CROSS
		plan.replaced.append(e.id)
		kinds[k] = BRIDGE
	kinds[i - 2] = RAMP_UP
	kinds[i - 1] = RAMP_UP
	kinds[j + 1] = RAMP_DOWN
	kinds[j + 2] = RAMP_DOWN
	return ""


## Teile aus den Zellarten erzeugen (Stücke mit Breite 2 nur einmal, am ersten Feld).
static func _build_parts(
	map: FactoryMap,
	mk: int,
	cells: Array[Vector2i],
	hin: Array[Vector2i],
	hout: Array[Vector2i],
	kinds: Array[String],
	levels: Array[int],
	plan: BeltPlan
) -> void:
	var n: int = cells.size()
	var i: int = 0
	while i < n:
		var kind: String = kinds[i]
		var p: FactoryMap.Part = null
		var w: int = 1
		match kind:
			"":
				p = _cell_part(cells[i], hin[i], hout[i], levels[i], mk)
			RAMP_UP, RAMP_DOWN:
				w = 2
				p = _piece_part(kind, levels[i], cells, hout, i, 2, mk)
			BRIDGE:
				var e: FactoryMap.Part = map.part_at(cells[i].x, cells[i].y, levels[i])
				var bmk: int = maxi(mk, e.mk) if e != null else mk
				p = FactoryMap.Part.make(
					BRIDGE, cells[i].x, cells[i].y, levels[i], _bridge_rot(hout[i]), "", bmk
				)
			_:
				p = _piece_part(kind, levels[i], cells, hout, i, 1, mk)
		plan.parts.append(p)
		i += w


static func _bridge_rot(h: Vector2i) -> int:
	for r: int in 4:
		if FactoryMap.rotate(Vector2i(1, 0), r) == h:
			return r
	return 0


## Gerades Band oder Kurve für eine Zelle.
static func _cell_part(
	cell: Vector2i, h_in: Vector2i, h_out: Vector2i, lvl: int, mk: int
) -> FactoryMap.Part:
	var type: String = BELT
	if h_out != h_in:
		type = CURVE_R if h_out == FactoryMap.rotate(h_in, 3) else CURVE_L
	return FactoryMap.Part.make(type, cell.x, cell.y, lvl, rot_of(h_in), "", mk)
