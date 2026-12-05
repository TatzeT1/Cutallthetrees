class_name BuildPreview
extends RefCounted
## Vorschau des Bau-Modus ohne Befehl (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.3 bis 7.6):
## aus Zielfeld, Teil und Einstellungen die Teile des Ghosts, Preis, Verbindungen, erster Grund
## samt Zelle und die Befehle, die ein Klick abschickt. Alles über [FactoryBuild]
## ([method FactoryBuild.ghost], [method FactoryBuild.plan_belt_ex], [method FactoryBuild.row],
## [method FactoryBuild.check_all]) mit dem Gelände aus [FactoryLand]; dieselbe Prüfung wie der
## Host, damit Ghost und Ausführung nicht auseinanderlaufen. Reine Logik ohne Nodes.

const KIND_NONE: String = "none"
const KIND_PLACE: String = "place"
const KIND_BELT: String = "belt"
## Gründe ohne Pfad: der nächste Pfadtyp wird versucht, sonst zeigt die Vorschau den L-Pfad rot.
const BLOCKED_REASONS: Array[String] = [
	FactoryBuild.NO_PATH, FactoryBuild.NO_RAMP_ROOM, FactoryBuild.CANNOT_CROSS
]
## Band vor dem ersten Klick: „Klick: Band ab hier“ (Anfang noch nicht gesetzt).
const KIND_BELT_START: String = "belt_start"
const KIND_ROW: String = "row"
const KIND_AREA: String = "area"
const KIND_DEMOLISH: String = "demolish"
const KIND_COPY: String = "copy"
const KIND_PASTE: String = "paste"
## Zusätzliche Gründe des Ghosts (Fabrik-Umbau Paket A, [method refine_reason]).
const FOUNDATION_BELOW: String = "foundation_below"
const OVERHANG: String = "overhang"
## Platte oder Rampe ohne Halt: kein Fundament darunter, keine Rampe und keine Nachbarplatte
## (Paket W1).
const NO_SUPPORT: String = "no_support"
## Größte Fläche eines Fundament-Zoops (Felder je Kante, 7.2: höchstens 16 × 16 Platten).
const MAX_AREA: int = 16


## Ergebnis einer Vorschau.
class Result:
	extends RefCounted
	var kind: String = BuildPreview.KIND_NONE
	var ok: bool = false
	## "" oder erster Grund ([constant FactoryMap.OCCUPIED] …).
	var reason: String = ""
	## Erste unzulässige Zelle, sonst die Zielzelle.
	var cell: Vector3i = Vector3i.ZERO
	## Teile des Ghosts (Abriss: die Opfer als Kopien, Blaupause: alle Teile).
	var parts: Array[FactoryMap.Part] = []
	var links: Array[FactoryBuild.Link] = []
	## Netto-Kosten (Kosten minus Erstattung für ersetzte Brücken) bzw. Erstattung beim Abriss.
	var price: float = 0.0
	var refund: float = 0.0
	## Befehle, die ein Klick abschickt (Reihenfolge = Ausführung).
	var commands: Array[Dictionary] = []
	## Abriss: IDs der Opfer; Rechteck von Abriss und Blaupause (Felder, Größe ≥ 1).
	var victims: PackedInt32Array = []
	var rect: Rect2i = Rect2i()
	var type: String = ""
	var rot: int = 0
	var corner: int = 0
	## Blaupause: Platz und Name.
	var slot: int = -1
	var label: String = ""
	## Planieren: Zielhöhe in cm.
	var height_cm: int = 0
	## Knoten, der ein gesperrtes Teil des Plans freischaltet (leer = das gewählte Teil).
	var unlock_id: String = ""
	## Band: Umbauten am Bestand ([constant BuildBeltLink.NOTE_CONTINUE] …) und abgerissene Teile.
	var notes: PackedStringArray = []
	var removed: Array[FactoryMap.Part] = []
	## Band: Index (in [member parts]) des ersten unzulässigen Teils, −1 = keiner oder alles.
	var bad_index: int = -1
	## Band: eingerastete Ports {id (Teil), input (bool), cell (Feld vor dem Port)}.
	var snaps: Array[Dictionary] = []
	## Abriss: Grund, warum übrige Teile der Auswahl stehen bleiben (sonst "").
	var rest_reason: String = ""

	func count() -> int:
		return parts.size()


# --- Einzelnes Teil --------------------------------------------------------------------------


## Ghost von [param type] am Feld [param at] (kleinste Zelle des Teils nach dem Zentrieren am
## Fadenkreuz-Feld [param aim]); [param auto] dreht es auf eine passende Gegenstelle ein.
static func place(
	s: GameSession,
	w: FactoryWorks,
	type: String,
	aim: Vector3i,
	rot: int,
	recipe: String,
	mk: int,
	auto: bool
) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var def: DefsFactory3.PartDef = fd.part(type)
	var r: Result = Result.new()
	r.type = type
	r.rot = rot
	r.cell = aim
	if def == null:
		r.reason = FactoryMap.INVALID
		return r
	if def.is_belt():
		return belt(s, w, aim, aim, mk, 0, rot, rot)
	r.kind = KIND_PLACE
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, w)
	var part: FactoryMap.Part = FactoryMap.Part.make(
		type, aim.x, aim.y, aim.z, rot, _recipe_of(s, def, recipe), 1
	)
	_center(def, part, aim)
	if auto:
		part.rot = FactoryBuild.auto_rotate(fd, w.map, part, land)
		_center(def, part, aim)
	if FactoryStack.is_ramp(def):
		# Rampe rastet an Platte oder Rampenende ein (Ebene, Stufe, Richtung; Paket W1).
		var geo: FactoryMap.LandCtx = FactoryBuild._geo_land(land)
		geo.max_lvl = land.max_lvl
		FactoryStack.snap_ramp(fd, w.map, part, geo)
	r.rot = part.rot
	r.cell = Vector3i(part.cx, part.cz, part.lvl)
	r.parts.append(part)
	var g: FactoryBuild.Ghost = FactoryBuild.ghost(fd, w.map, part, land)
	r.links = g.connects
	r.price = g.price
	r.reason = g.reason
	if r.reason == "":
		var chk: FactoryBuild.Check = FactoryBuild.check_all(
			fd, w.map, r.parts, land, PackedInt32Array(), s.state.capital
		)
		r.reason = chk.reason
		r.price = chk.quote.net()
	r.reason = refine_reason(w.map, def, r.reason, r.cell, part)
	r.ok = r.reason == ""
	if r.ok:
		r.commands.append(
			GameCommand.f3_place(type, part.cx, part.cz, part.rot, part.recipe, part.mk, part.lvl)
		)
	return r


## Genauere Gründe für den Ghost (Fabrik-Umbau 2.1 Punkt 6): ein Teil auf Ebene 0 über einem
## Fundament ([constant FOUNDATION_BELOW]) und ein Teil auf einer Platte, das über die Kante
## hinausragt ([constant OVERHANG]), statt „belegt“ und „nicht erschlossen“. Die Befehle des
## Hosts liefern weiter die Gründe von [FactoryMap]; der Ghost verhindert, dass ein Klick sie
## je auslöst.
static func refine_reason(
	map: FactoryMap,
	def: DefsFactory3.PartDef,
	reason: String,
	cell: Vector3i,
	part: FactoryMap.Part = null
) -> String:
	if def == null:
		return reason
	if (
		reason == FactoryMap.NO_LAND
		and (
			(def.kind == DefsFactory3.KIND_FOUNDATION and cell.z >= 2)
			or (FactoryStack.is_ramp(def) and cell.z >= 1)
		)
	):
		return NO_SUPPORT
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		return reason
	if reason == FactoryMap.OCCUPIED and cell.z == 0:
		var cells: Array[Vector3i] = [cell]
		if part != null:
			cells = map.cells_of(part)
		var under: bool = false
		for c: Vector3i in cells:
			if map.part_at(c.x, c.y, 0) != null:
				return reason
			under = under or map.floor_at(c.x, c.y, 1) != null
		if under:
			return FOUNDATION_BELOW
	if reason == FactoryMap.NO_LAND and cell.z >= 1:
		return OVERHANG
	return reason


## Das Teil so verschieben, dass die Grundfläche am Zielfeld [param aim] zentriert ist
## (Fundamente rasten auf gerade Koordinaten).
static func _center(def: DefsFactory3.PartDef, part: FactoryMap.Part, aim: Vector3i) -> void:
	var size: Vector2i = FactoryMap.rotated_size(def, part.rot)
	part.cx = aim.x - floori(float(size.x - 1) / 2.0)
	part.cz = aim.y - floori(float(size.y - 1) / 2.0)
	if def.kind == DefsFactory3.KIND_FOUNDATION or def.kind == DefsFactory3.KIND_PIECE:
		# Fundamente, Rampen und Treppen rasten aufs 4-m-Raster, Geländer auf eine Kante des Blocks.
		part.cx = floori(float(aim.x) / 2.0) * 2
		part.cz = floori(float(aim.y) / 2.0) * 2
		if def.piece == DefsFactory3.PIECE_RAILING:
			match posmod(part.rot, 4):
				0:
					part.cz += 1
				3:
					part.cx += 1


static func _recipe_of(s: GameSession, def: DefsFactory3.PartDef, recipe: String) -> String:
	if not def.is_machine() or recipe != "":
		return recipe if def.is_machine() else ""
	var first: String = FactoryUnlocks.first_recipe(s.defs, s.state, def.id)
	if first != "":
		return first
	var any: Array[DefsFactory3.RecipeDef] = s.defs.factory3.recipes_for(def.id)
	return any[0].id if not any.is_empty() else ""


# --- Band ------------------------------------------------------------------------------------


## Band von [param a] nach [param b] (Zellen mit Ebene). Rastet an freien Ports ein: Liegt [param
## a] auf einem Teil mit freiem Ausgang, beginnt das Band davor in Ausgangsrichtung; liegt [param
## b] auf einem Teil mit freiem Eingang, endet es davor Richtung Eingang. [param d0]/[param d1]
## erzwingen die Richtung in die erste bzw. aus der letzten Zelle (−1 = automatisch). Geht der
## L-Pfad
## mit der Ecke [param corner] nicht, wird die andere versucht ([member Result.corner]).
static func belt(
	s: GameSession,
	w: FactoryWorks,
	a: Vector3i,
	b: Vector3i,
	mk: int,
	corner: int = 0,
	d0: int = -1,
	d1: int = -1
) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Result = Result.new()
	r.kind = KIND_BELT
	r.type = FactoryBuild.BELT
	r.cell = b
	var link: BuildBeltLink.Plan = BuildBeltLink.plan(s, w, a, b, mk, corner, d0, d1)
	if link != null:
		return _from_link(link, r)
	var from: Vector3i = a
	var to: Vector3i = b
	var snap_a: Dictionary = BuildPick.port_snap(fd, w.map, Vector2i(a.x, a.y), a.z, true, true)
	if snap_a["ok"]:
		var ca: Vector2i = snap_a["cell"]
		from = Vector3i(ca.x, ca.y, a.z)
		d0 = snap_a["dir"]
		r.snaps.append({"id": snap_a["part_id"], "input": false, "cell": ca})
	var snap_b: Dictionary = BuildPick.port_snap(fd, w.map, Vector2i(b.x, b.y), b.z, false, true)
	if snap_b["ok"]:
		var cb: Vector2i = snap_b["cell"]
		to = Vector3i(cb.x, cb.y, b.z)
		d1 = snap_b["dir"]
		r.snaps.append({"id": snap_b["part_id"], "input": true, "cell": cb})
	if (snap_a["ok"] and snap_a["link"]) or (snap_b["ok"] and snap_b["link"]):
		# Feld vor dem Port trägt ein offenes Bandende: Anschluss dort ([BuildBeltLink]).
		var lk: BuildBeltLink.Plan = BuildBeltLink.plan(s, w, from, to, mk, corner, d0, d1)
		if lk != null:
			var lr: Result = _from_link(lk, r)
			lr.snaps = r.snaps
			return lr
	var belt_mk: int = mk if mk > 0 else FactoryUnlocks.best_belt_mk(s.defs, s.state)
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, w)
	land.affordable = Callable()
	var plan: FactoryBuild.BeltPlan = null
	for c: int in FactoryBuild.corner_order(corner):
		var tried: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
			fd, w.map, from, to, belt_mk, c, land, d0, d1
		)
		if plan == null or tried.ok or plan.parts.is_empty():
			plan = tried
			r.corner = c
		if tried.ok or not (tried.reason in BLOCKED_REASONS):
			plan = tried
			r.corner = c
			break
	r.parts = plan.parts
	r.reason = plan.reason
	if not plan.ok and plan.check.index >= 0 and plan.check.index < plan.parts.size():
		r.bad_index = plan.check.index
	if not plan.parts.is_empty():
		r.cell = plan.check.cell if plan.check.index >= 0 else Vector3i(from.x, from.y, from.z)
		r.price = plan.check.quote.net()
		r.refund = plan.check.quote.refund
		if r.reason == "" and r.price > s.state.capital:
			r.reason = FactoryMap.TOO_EXPENSIVE
	if plan.parts.is_empty() and plan.reason in BLOCKED_REASONS:
		_blocked_ghost(fd, w.map, land, from, to, belt_mk, d0, d1, r)
		if not r.parts.is_empty():
			r.reason = FactoryBuild.NO_PATH
	r.reason = refine_reason(w.map, fd.part(FactoryBuild.BELT), r.reason, r.cell)
	r.ok = r.reason == "" and not plan.parts.is_empty()
	if r.ok:
		r.commands.append(
			GameCommand.f3_belt(from.x, from.y, to.x, to.y, r.corner, belt_mk, from.z, d0, d1, to.z)
		)
	return r


## Findet der Auto-Pfad keinen Weg, zeigt die Vorschau den Weg, den er ohne die Hindernisse nähme,
## rot ab der ersten belegten Zelle ([member Result.bad_index], Pfosten in [member Result.cell]).
static func _blocked_ghost(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	land: FactoryMap.LandCtx,
	from: Vector3i,
	to: Vector3i,
	mk: int,
	d0: int,
	d1: int,
	r: Result
) -> void:
	var soft: BeltRouter.Route = BeltRouter.route(
		fd, map, land, from, to, d0, d1, BeltRouter.BUDGET, true
	)
	if not soft.ok:
		return
	var ghost: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, FactoryMap.new(fd), from, to, mk, FactoryBuild.CORNER_AUTO, land, d0, d1, soft.cells
	)
	if ghost.parts.is_empty():
		return
	var bad: int = ghost.parts.size() - 1
	for i: int in ghost.parts.size():
		var p: FactoryMap.Part = ghost.parts[i]
		if (
			map.can_place(fd, p, land)
			in [
				FactoryMap.OCCUPIED,
				FactoryMap.NO_LAND,
				FactoryMap.UNEVEN,
				FactoryMap.CEILING,
				FactoryMap.DOOR
			]
		):
			bad = i
			break
	r.parts = ghost.parts
	r.bad_index = bad
	var bp: FactoryMap.Part = ghost.parts[bad]
	r.cell = Vector3i(bp.cx, bp.cz, bp.lvl)


## Ergebnis eines Zugs mit Bandstück an Anfang oder Ende ([BuildBeltLink]) als Vorschau.
static func _from_link(link: BuildBeltLink.Plan, r: Result) -> Result:
	r.ok = link.ok
	r.reason = link.reason
	r.cell = link.cell
	r.parts = link.parts
	r.removed = link.removed
	r.price = link.price
	r.refund = link.refund
	r.corner = link.corner
	r.commands = link.commands
	r.unlock_id = link.unlock_id
	r.notes = link.notes
	return r


## Band vor dem ersten Klick: ein Klick setzt den Anfang. Ohne Teil im Zielfeld zeigt der Ghost
## das erste Stück (Drehung des Spielers), auf einem Teil geht es, wenn es einen freien Ausgang, ein
## offenes Bandende oder ein gerades Band mit freier Seite gibt.
static func belt_start(s: GameSession, w: FactoryWorks, aim: Vector3i, mk: int, rot: int) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var p: FactoryMap.Part = w.map.part_at(aim.x, aim.y, aim.z)
	var r: Result
	if p == null:
		r = belt(s, w, aim, aim, mk, 0, rot, rot)
		r.commands.clear()
	else:
		r = Result.new()
		r.type = FactoryBuild.BELT
		r.cell = aim
		r.ok = BuildBeltLink.can_start(fd, w.map, p)
		r.reason = BuildBeltLink.start_reason(fd, w.map, p)
	r.kind = KIND_BELT_START
	return r


# --- Reihe und Fläche ------------------------------------------------------------------------


## Reihe gleicher Teile von [param a] nach [param b] (Zoop, ≤ 16), Abstand Größe + [param gap].
static func row(
	s: GameSession,
	w: FactoryWorks,
	type: String,
	a: Vector3i,
	b: Vector3i,
	rot: int,
	gap: int,
	recipe: String
) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var def: DefsFactory3.PartDef = fd.part(type)
	var r: Result = Result.new()
	r.kind = KIND_ROW
	r.type = type
	r.rot = rot
	r.cell = a
	if def == null:
		r.reason = FactoryMap.INVALID
		return r
	var rec: String = _recipe_of(s, def, recipe)
	var first: FactoryMap.Part = FactoryMap.Part.make(type, a.x, a.y, a.z, rot, rec, 1)
	_center(def, first, a)
	var origin: Vector3i = Vector3i(first.cx, first.cz, a.z)
	var shifted_b: Vector3i = Vector3i(b.x - (a.x - first.cx), b.y - (a.y - first.cz), b.z)
	r.parts = FactoryBuild.row(fd, w.map, type, origin, shifted_b, rot, gap, rec)
	_check_parts(s, w, r)
	if r.ok:
		var h: Vector2i = FactoryBuild.row_dir(origin, shifted_b)
		r.commands.append(
			FactoryBuildCmds.row(
				type, origin, rot, r.parts.size(), FactoryBuild.rot_of(h), gap, rec
			)
		)
	return r


## Fundament-Fläche (Zoop) von [param a] nach [param b]: Platten an geraden Koordinaten, höchstens
## [constant MAX_AREA] × [constant MAX_AREA]. Ein Befehl je Plattenreihe.
static func area(s: GameSession, w: FactoryWorks, type: String, a: Vector3i, b: Vector3i) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Result = Result.new()
	r.kind = KIND_AREA
	r.type = type
	r.cell = a
	if fd.part(type) == null:
		r.reason = FactoryMap.INVALID
		return r
	var x0: int = floori(float(mini(a.x, b.x)) / 2.0) * 2
	var x1: int = floori(float(maxi(a.x, b.x)) / 2.0) * 2
	var z0: int = floori(float(mini(a.y, b.y)) / 2.0) * 2
	var z1: int = floori(float(maxi(a.y, b.y)) / 2.0) * 2
	var nx: int = mini(floori(float(x1 - x0) / 2.0) + 1, MAX_AREA)
	var nz: int = mini(floori(float(z1 - z0) / 2.0) + 1, MAX_AREA)
	for iz: int in nz:
		r.parts.append_array(
			FactoryBuild.row_n(fd, type, Vector3i(x0, z0 + iz * 2, a.z), Vector2i(1, 0), nx, 0)
		)
	_check_parts(s, w, r)
	if r.ok:
		for iz: int in nz:
			r.commands.append(
				GameCommand.f3_row(
					type, x0, z0 + iz * 2, a.z, 0, nx, FactoryBuild.rot_of(Vector2i(1, 0))
				)
			)
	return r


## Gemeinsame Prüfung: „ganz oder gar nicht“ mit Kosten und Geld.
static func _check_parts(s: GameSession, w: FactoryWorks, r: Result) -> void:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if r.parts.is_empty():
		r.reason = FactoryMap.INVALID
		return
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, w)
	land.affordable = Callable()
	var chk: FactoryBuild.Check = FactoryBuild.check_all(
		fd, w.map, r.parts, land, PackedInt32Array(), s.state.capital
	)
	r.price = chk.quote.net()
	r.reason = chk.reason
	if chk.index >= 0:
		r.cell = chk.cell
		r.reason = refine_reason(w.map, fd.part(r.parts[chk.index].type), r.reason, r.cell)
	r.ok = chk.ok and r.reason == ""


# --- Abriss ----------------------------------------------------------------------------------


## Abriss im Rechteck [param a] … [param b] (Felder, Ebene [param lvl]); gleiches Feld = ein Teil.
static func demolish(s: GameSession, w: FactoryWorks, a: Vector2i, b: Vector2i, lvl: int) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Result = Result.new()
	r.kind = KIND_DEMOLISH
	r.cell = Vector3i(b.x, b.y, lvl)
	r.rect = _rect(a, b)
	var seen: Dictionary[int, bool] = {}
	var hit_parts: Array[FactoryMap.Part] = []
	for z: int in range(r.rect.position.y, r.rect.end.y):
		for x: int in range(r.rect.position.x, r.rect.end.x):
			var hits: Array[FactoryMap.Part] = w.map.edges_at_cell(x, z, lvl)
			var p: FactoryMap.Part = w.map.part_at(x, z, lvl)
			if p != null:
				hits.append(p)
			elif hits.is_empty():
				p = w.map.floor_at(x, z, lvl)
				if p != null:
					hits.append(p)
			for q: FactoryMap.Part in hits:
				if not seen.has(q.id):
					seen[q.id] = true
					hit_parts.append(q)
	if hit_parts.is_empty():
		r.reason = FactoryWorks.NOT_FOUND
		return r
	if a == b:
		# Ein Klick reißt nur das erste Teil im Fadenkreuz ab (Befehl nach ID).
		hit_parts = [hit_parts[0]] as Array[FactoryMap.Part]
	# Dieselbe Prüfung wie der Befehl: Last und tragende Teile bleiben stehen (Befund R1-16).
	var plan: FactoryBuildCmds.RemovePlan = FactoryBuildCmds.plan_remove(fd, w.map, hit_parts)
	r.rest_reason = plan.reason
	if plan.free.is_empty():
		r.reason = plan.reason
		for q: FactoryMap.Part in plan.blocked:
			r.victims.append(q.id)
			r.parts.append(q.clone())
		return r
	for q: FactoryMap.Part in plan.free:
		r.victims.append(q.id)
		r.parts.append(q.clone())
		r.refund += FactoryBuild.refund_of(fd, w.map, q.id)
	r.ok = true
	if a == b:
		r.commands.append(GameCommand.f3_remove(r.victims[0], r.parts[0].type))
	else:
		r.commands.append(
			GameCommand.f3_remove_rect(
				r.rect.position.x, r.rect.position.y, r.rect.end.x - 1, r.rect.end.y - 1, lvl
			)
		)
	return r


static func _rect(a: Vector2i, b: Vector2i) -> Rect2i:
	var lo: Vector2i = Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi: Vector2i = Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


# --- Blaupausen ------------------------------------------------------------------------------


## Rechteck für eine Blaupause (Strg+C): Teile und Grund; Befehl auf Platz [param slot].
static func copy(
	s: GameSession, w: FactoryWorks, a: Vector2i, b: Vector2i, lvl: int, slot: int, bp_name: String
) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Result = Result.new()
	r.kind = KIND_COPY
	r.cell = Vector3i(b.x, b.y, lvl)
	r.rect = _rect(a, b)
	r.slot = slot
	r.label = bp_name
	if not FactoryUnlocks.of(s.defs, s.state).has(FactoryBuildRun.BLUEPRINTS_NODE):
		r.reason = FactoryMap.LOCKED
		return r
	var e: Vector2i = r.rect.end - Vector2i.ONE
	var bp: FactoryBlueprint = FactoryBlueprint.capture(
		fd, w.map, r.rect.position.x, r.rect.position.y, e.x, e.y, lvl, bp_name
	)
	r.reason = bp.reason
	if slot < 0:
		r.reason = FactoryBlueprint.BAD_SLOT
	if r.reason == "":
		for row_v: Array in bp.rows:
			var row_type: String = row_v[0]
			var row_rot: int = row_v[4]
			var row_recipe: String = row_v[5]
			var row_mk: int = row_v[6]
			var row_shift: int = row_v[7]
			r.parts.append(
				FactoryMap.Part.make(
					row_type,
					r.rect.position.x + (row_v[1] as int),
					r.rect.position.y + (row_v[2] as int),
					lvl + (row_v[3] as int),
					row_rot,
					row_recipe,
					row_mk,
					row_shift
				)
			)
		r.commands.append(
			GameCommand.blueprint_save(
				r.rect.position.x, r.rect.position.y, e.x, e.y, lvl, slot, bp_name
			)
		)
	r.ok = r.reason == ""
	return r


## Einsetzen der Blaupause von [param slot] an Feld [param at] (kleinste Zelle), gedreht.
static func paste(s: GameSession, w: FactoryWorks, slot: int, at: Vector3i, rot: int) -> Result:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var r: Result = Result.new()
	r.kind = KIND_PASTE
	r.slot = slot
	r.rot = rot
	r.cell = at
	var bp: FactoryBlueprint = w.book.get_slot(slot)
	if bp == null:
		r.reason = FactoryBlueprint.BAD_SLOT
		return r
	r.label = bp.bp_name
	if not FactoryUnlocks.of(s.defs, s.state).has(FactoryBuildRun.BLUEPRINTS_NODE):
		r.reason = FactoryMap.LOCKED
		return r
	r.parts = bp.to_parts(fd, at.x, at.y, at.z, rot)
	var turned: FactoryBlueprint = bp.rotated(fd, rot)
	r.rect = Rect2i(Vector2i(at.x, at.y), Vector2i(turned.w, turned.h))
	_check_parts(s, w, r)
	if r.ok:
		r.commands.append(GameCommand.blueprint_paste(slot, at.x, at.y, at.z, rot))
	return r
