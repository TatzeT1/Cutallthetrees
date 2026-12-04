class_name BuildBeltLink
extends RefCounted
## Fabrik-Umbau Paket A: Bänder Klick → Klick (`docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 4). Reine
## Logik ohne Nodes: erkennt, ob Anfang oder Ende eines Zugs auf einem Bandstück liegt, und baut
## daraus die Befehlsliste einer einzigen Aktion aus vorhandenen Befehlen (`f3_remove`, `f3_place`,
## `f3_belt`, keine neuen GameCommands):
## - Anfang auf einem offenen Bandende: das Endstück wird abgerissen (volle Erstattung) und der
##   Zug beginnt dort mit der alten Laufrichtung, sodass eine Kurve statt eines Hakens entsteht,
## - Ende auf einem offenen Bandanfang: dasselbe in Gegenrichtung (das Anfangsstück wird neu
##   geplant und läuft mit seiner alten Ausgangsrichtung weiter),
## - Ende seitlich auf einem geraden Band: das Stück wird durch eine Zusammenführung ersetzt und der
##   Zug endet an ihrem Seiteneingang,
## - Anfang seitlich an einem geraden Band: das Stück wird durch einen Verteiler ersetzt und der
##   Zug beginnt an seinem Seitenausgang.
## Anfang und Ende an Maschinen rasten wie bisher an freien Ports ein ([BuildPick.port_snap]).
## Die Vorschau ([BuildPreview.belt]) nutzt [method plan]; ohne Bandstück an Anfang oder Ende
## gibt es null (dann gilt der Standardweg).

## Grund, wenn ein Teil keinen freien Anschluss für ein Band bietet.
const NO_PORT: String = "no_port"
## Grund, wenn das Teil gar keinen Ausgang hat (Verkaufsstelle, Kraftwerke): ein Band kann nur
## ins Teil hinein enden (Playtest B4).
const NO_OUTPUT: String = "no_output"
const MERGER: String = "merger"
const SPLITTER: String = "splitter"
## Art der Umbauten (für den Hinweis am Schild).
const NOTE_CONTINUE: String = "continue"
const NOTE_JOIN: String = "join"
const NOTE_MERGE: String = "merge"
const NOTE_SPLIT: String = "split"


## Ergebnis von [method plan].
class Plan:
	extends RefCounted
	var ok: bool = false
	var reason: String = ""
	## Erste unzulässige Zelle (sonst das Ziel).
	var cell: Vector3i = Vector3i.ZERO
	## Neue Teile in Setzreihenfolge (erst Zusammenführung bzw. Verteiler, dann die Bänder).
	var parts: Array[FactoryMap.Part] = []
	## Abzureißende Teile (IDs im Bestand) für die Anzeige als Kopien.
	var removed: Array[FactoryMap.Part] = []
	## Befehle in Ausführungsreihenfolge (eine Undo-Gruppe).
	var commands: Array[Dictionary] = []
	## Netto-Kosten und Erstattung für die abgerissenen Stücke.
	var price: float = 0.0
	var refund: float = 0.0
	var corner: int = 0
	## Knoten, der das gesperrte Teil (Zusammenführung/Verteiler) freischaltet.
	var unlock_id: String = ""
	## Arten der Umbauten ([constant NOTE_CONTINUE] …).
	var notes: PackedStringArray = []


## Anfang oder Ende des Zugs: das Teil im Bestand, die Zelle, an der das Band beginnt bzw. endet,
## die erzwungene Richtung (−1 = Pfadrichtung), abzureißendes Teil und neues Teil davor.
class Opt:
	extends RefCounted
	var cell: Vector2i = Vector2i.ZERO
	var dir: int = -1
	var remove: FactoryMap.Part = null
	var add: FactoryMap.Part = null
	var note: String = ""


# --- Bandstücke ------------------------------------------------------------------------------


## true für gerades Band und Kurven (ohne Rampen, Lifte, Brücken).
static func is_flat_belt(p: FactoryMap.Part) -> bool:
	return (
		p != null
		and (
			p.type == FactoryBuild.BELT
			or p.type == FactoryBuild.CURVE_L
			or p.type == FactoryBuild.CURVE_R
		)
	)


## Eingangsrichtung des Bandstücks (die Richtung, in die es läuft, wenn es hineinkommt).
static func in_dir(p: FactoryMap.Part) -> Vector2i:
	return FactoryBuild.dir_of(p.rot)


## Ausgangsrichtung eines geraden Bands oder einer Kurve.
static func out_dir(p: FactoryMap.Part) -> Vector2i:
	var h: Vector2i = FactoryBuild.dir_of(p.rot)
	if p.type == FactoryBuild.CURVE_R:
		return FactoryMap.rotate(h, 3)
	if p.type == FactoryBuild.CURVE_L:
		return FactoryMap.rotate(h, 1)
	return h


## Offenes Bandende: nichts steht vor dem Ausgang.
static func is_open_end(map: FactoryMap, p: FactoryMap.Part) -> bool:
	if not is_flat_belt(p):
		return false
	var o: Vector2i = out_dir(p)
	return map.part_at(p.cx + o.x, p.cz + o.y, p.lvl) == null


## Offener Bandanfang: nichts steht hinter dem Eingang.
static func is_open_start(map: FactoryMap, p: FactoryMap.Part) -> bool:
	if not is_flat_belt(p):
		return false
	var i: Vector2i = in_dir(p)
	return map.part_at(p.cx - i.x, p.cz - i.y, p.lvl) == null


## true, wenn ein Band von [param p] aus beginnen kann (freier Ausgang, offenes Bandende oder
## gerades Band, dessen Seite einen Verteiler aufnimmt).
static func can_start(fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part) -> bool:
	if p == null:
		return true
	if is_flat_belt(p):
		return is_open_end(map, p) or p.type == FactoryBuild.BELT
	var snap: Dictionary = BuildPick.port_snap(fd, map, Vector2i(p.cx, p.cz), p.lvl, true)
	var ok: bool = snap["ok"]
	return ok


## Grund, warum ein Band nicht an [param p] beginnen kann: "" (geht), [constant NO_OUTPUT] (das
## Teil hat keinen Ausgang) oder [constant NO_PORT] (alle Ausgänge sind belegt).
static func start_reason(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, p: FactoryMap.Part
) -> String:
	if can_start(fd, map, p):
		return ""
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		if not port.is_input:
			return NO_PORT
	return NO_OUTPUT


# --- Planung ---------------------------------------------------------------------------------


## Plan für ein Band von [param a] nach [param b] (Zellen mit Ebene) mit den Fällen oben; null,
## wenn weder Anfang noch Ende auf einem Bandstück liegen oder beide auf demselben Feld.
static func plan(
	s: GameSession,
	w: FactoryWorks,
	a: Vector3i,
	b: Vector3i,
	mk: int,
	corner: int,
	d0: int,
	d1: int
) -> Plan:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var sp: FactoryMap.Part = w.map.part_at(a.x, a.y, a.z)
	var tp: FactoryMap.Part = w.map.part_at(b.x, b.y, b.z)
	if Vector2i(a.x, a.y) == Vector2i(b.x, b.y):
		return null
	var on_belt: bool = (
		(sp != null and sp.type.begins_with("belt")) or (tp != null and tp.type.begins_with("belt"))
	)
	if not on_belt:
		return null
	var starts: Array[Opt] = _start_opts(fd, w.map, a, b, sp, d0)
	var ends: Array[Opt] = _end_opts(fd, w.map, a, b, tp, d1)
	var first_fail: Plan = null
	for so: Opt in starts:
		for eo: Opt in ends:
			for c: int in FactoryBuild.corner_order(corner):
				var p: Plan = _attempt(s, w, a.z, b.z, so, eo, mk, c)
				if p.ok:
					return p
				if (
					first_fail == null
					or (
						first_fail.reason == FactoryBuild.NO_PATH
						and p.reason != FactoryBuild.NO_PATH
					)
				):
					first_fail = p
	if first_fail == null:
		first_fail = Plan.new()
		first_fail.reason = NO_PORT
		first_fail.cell = b
	return first_fail


static func _start_opts(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	a: Vector3i,
	b: Vector3i,
	sp: FactoryMap.Part,
	d0: int
) -> Array[Opt]:
	var out: Array[Opt] = []
	if sp == null:
		out.append(_free(Vector2i(a.x, a.y), d0))
		return out
	if is_flat_belt(sp):
		if is_open_end(map, sp):
			var o: Opt = _free(Vector2i(sp.cx, sp.cz), sp.rot)
			o.remove = sp
			o.note = NOTE_CONTINUE
			out.append(o)
		if sp.type == FactoryBuild.BELT:
			out.append_array(_side_opts(sp, Vector2i(b.x, b.y), true))
		return out
	if sp.type.begins_with("belt") or sp.type == FactoryBuild.BRIDGE:
		return out
	var snap: Dictionary = BuildPick.port_snap(fd, map, Vector2i(a.x, a.y), a.z, true)
	if snap["ok"]:
		var cell: Vector2i = snap["cell"]
		var dir: int = snap["dir"]
		out.append(_free(cell, dir))
	return out


static func _end_opts(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	a: Vector3i,
	b: Vector3i,
	tp: FactoryMap.Part,
	d1: int
) -> Array[Opt]:
	var out: Array[Opt] = []
	if tp == null:
		out.append(_free(Vector2i(b.x, b.y), d1))
		return out
	if is_flat_belt(tp):
		if is_open_start(map, tp):
			var o: Opt = _free(Vector2i(tp.cx, tp.cz), _rot_of(out_dir(tp)))
			o.remove = tp
			o.note = NOTE_JOIN
			out.append(o)
		if tp.type == FactoryBuild.BELT:
			out.append_array(_side_opts(tp, Vector2i(a.x, a.y), false))
		return out
	if tp.type.begins_with("belt") or tp.type == FactoryBuild.BRIDGE:
		return out
	var snap: Dictionary = BuildPick.port_snap(fd, map, Vector2i(b.x, b.y), b.z, false)
	if snap["ok"]:
		var cell: Vector2i = snap["cell"]
		var dir: int = snap["dir"]
		out.append(_free(cell, dir))
	else:
		out.append(_free(Vector2i(b.x, b.y), d1))
	return out


static func _free(cell: Vector2i, dir: int) -> Opt:
	var o: Opt = Opt.new()
	o.cell = cell
	o.dir = dir
	return o


static func _rot_of(h: Vector2i) -> int:
	return FactoryBuild.rot_of(h)


## Seitliche Anschlüsse des geraden Bands [param p]: ersetzt es durch einen Verteiler (Anfang,
## [param start] = true: das neue Band beginnt an der Seite und läuft weg) bzw. eine
## Zusammenführung (Ende: das neue Band endet an der Seite und läuft hinein). Die Seite, die näher
## an [param toward] liegt, kommt zuerst.
static func _side_opts(p: FactoryMap.Part, toward: Vector2i, start: bool) -> Array[Opt]:
	var h: Vector2i = in_dir(p)
	var sides: Array[Vector2i] = [Vector2i(-h.y, h.x), Vector2i(h.y, -h.x)]
	var cells: Array[Vector2i] = []
	for sd: Vector2i in sides:
		cells.append(Vector2i(p.cx, p.cz) + sd)
	if (cells[1] - toward).length_squared() < (cells[0] - toward).length_squared():
		cells.reverse()
		sides.reverse()
	var out: Array[Opt] = []
	for i: int in cells.size():
		var o: Opt = Opt.new()
		o.cell = cells[i]
		var away: Vector2i = cells[i] - Vector2i(p.cx, p.cz)
		o.dir = _rot_of(away if start else -away)
		o.remove = p
		o.add = FactoryMap.Part.make(SPLITTER if start else MERGER, p.cx, p.cz, p.lvl, p.rot, "", 1)
		o.note = NOTE_SPLIT if start else NOTE_MERGE
		out.append(o)
	return out


static func _attempt(
	s: GameSession, w: FactoryWorks, z0: int, z1: int, so: Opt, eo: Opt, mk: int, corner: int
) -> Plan:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Plan = Plan.new()
	r.corner = corner
	r.cell = Vector3i(eo.cell.x, eo.cell.y, z1)
	var from: Vector3i = Vector3i(so.cell.x, so.cell.y, z0)
	var to: Vector3i = Vector3i(eo.cell.x, eo.cell.y, z1)
	var removed_ids: PackedInt32Array = []
	var extras: Array[FactoryMap.Part] = []
	for o: Opt in [so, eo]:
		if o.remove != null and not removed_ids.has(o.remove.id):
			removed_ids.append(o.remove.id)
			r.removed.append(o.remove.clone())
		if o.add != null:
			extras.append(o.add.clone())
		if o.note != "" and not r.notes.has(o.note):
			r.notes.append(o.note)
	var scratch: FactoryMap = FactoryMap.from_dict(w.map.to_dict(), fd)
	for id: int in removed_ids:
		scratch.remove(id)
	for e: FactoryMap.Part in extras:
		if scratch.add(e.clone()) < 0:
			r.reason = FactoryMap.OCCUPIED
			return r
	var belt_mk: int = mk if mk > 0 else FactoryUnlocks.best_belt_mk(s.defs, s.state)
	var land: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	land.affordable = Callable()
	var bp: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, scratch, from, to, belt_mk, corner, land, so.dir, eo.dir
	)
	if bp.parts.is_empty():
		r.reason = bp.reason if bp.reason != "" else FactoryBuild.NO_PATH
		return r
	for id: int in bp.replaced:
		if not removed_ids.has(id):
			removed_ids.append(id)
	r.parts.append_array(extras)
	r.parts.append_array(bp.parts)
	var chk: FactoryBuild.Check = FactoryBuild.check_all(fd, w.map, r.parts, land, removed_ids, INF)
	r.price = chk.quote.net()
	r.refund = chk.quote.refund
	if not chk.ok:
		r.reason = chk.reason
		r.cell = chk.cell
		if chk.reason == FactoryMap.LOCKED and chk.index >= 0 and chk.index < extras.size():
			r.unlock_id = fd.part(extras[chk.index].type).unlock
		return r
	if r.price > s.state.capital:
		r.reason = FactoryMap.TOO_EXPENSIVE
		return r
	r.ok = true
	for rm: FactoryMap.Part in r.removed:
		r.commands.append(GameCommand.f3_remove(rm.id, rm.type))
	for e2: FactoryMap.Part in extras:
		r.commands.append(GameCommand.f3_place(e2.type, e2.cx, e2.cz, e2.rot, "", 1, e2.lvl))
	r.commands.append(
		GameCommand.f3_belt(
			from.x, from.y, to.x, to.y, corner, belt_mk, from.z, so.dir, eo.dir, to.z
		)
	)
	return r
