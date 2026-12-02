class_name StaffPool
extends RefCounted
## Bestand des Personals für die Zuweisung (M6 Teil 3): bestehende Arten (Fäll-Crews, Abholer,
## Gärtner, Raupen, Erntetrupps) bleiben in ihren Zählern und werden hier nur gelesen; die
## Werks-Rollen liegen in [member StaffRoster.hired]. Reine Logik ohne Nodes.


## Gruppe ([constant DefsStaff.GROUPS]) bzw. Rollen-ID der Art [param kind]; "" = unbekannt.
static func source_of(defs: Defs, kind: String) -> String:
	if defs.staff.role(kind) != null:
		return kind
	if is_crew(defs, kind):
		return DefsStaff.SRC_CREWS
	for k: DefsProgress.HaulerKind in defs.progress.haulers.kinds:
		if k.id == kind:
			return DefsStaff.SRC_HAULERS
	for f: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
		if f.id == kind:
			if f.plant_rate > 0.0:
				return DefsStaff.SRC_PLANTERS
			return DefsStaff.SRC_HARVESTERS
	return ""


## Fäll-Crew (Belegschaft): Produzent ab `staff.crew_from` (davor stehen die Tiere P1 bis P4).
static func is_crew(defs: Defs, kind: String) -> bool:
	var i: int = defs.producer_index(kind)
	return i >= 0 and i >= maxi(defs.producer_index(defs.staff.crew_from), 0)


## Aufgabe der Art [param kind] (null, wenn sie keine hat).
static func task_of(defs: Defs, kind: String) -> DefsStaff.TaskDef:
	var src: String = source_of(defs, kind)
	return defs.staff.task_of_source(src) if src != "" else null


## Köpfe der Art [param kind] insgesamt (angeheuert bzw. gekauft).
static func owned(defs: Defs, state: GameState, kind: String) -> int:
	match source_of(defs, kind):
		"":
			return 0
		DefsStaff.SRC_CREWS:
			return state.get_bought(kind)
		DefsStaff.SRC_HAULERS:
			return state.progress.piles.crews.get(kind, 0) as int
		DefsStaff.SRC_PLANTERS, DefsStaff.SRC_HARVESTERS:
			return state.progress.plantation.staff.get(kind, 0) as int
	return state.progress.roster.hired_count(kind)


## Köpfe der Art, die noch keinem Einsatz gehören.
static func free_heads(defs: Defs, state: GameState, kind: String) -> int:
	return maxi(owned(defs, state, kind) - state.progress.roster.assigned(kind), 0)


## Alle zuweisbaren Arten in fester Reihenfolge: Fäll-Crews, Abholer, Gärtner und Raupen,
## Erntetrupps, Werks-Rollen (Reihenfolge der Daten).
static func kinds(defs: Defs) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: Defs.ProducerDef in defs.producers:
		if is_crew(defs, p.id):
			out.append(p.id)
	for k: DefsProgress.HaulerKind in defs.progress.haulers.kinds:
		out.append(k.id)
	for f: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
		out.append(f.id)
	for r: DefsStaff.RoleDef in defs.staff.roles:
		out.append(r.id)
	return out


## Übersetzungs-Key des Namens der Art (Fäll-Crews und Forst wie im Skilltree).
static func name_key(defs: Defs, kind: String) -> String:
	var role: DefsStaff.RoleDef = defs.staff.role(kind)
	if role != null:
		return role.name_key
	var i: int = defs.producer_index(kind)
	if i >= 0:
		return defs.producers[i].name_key
	return "STAFF_KIND_" + kind.to_upper()


## true, wenn die Rolle angeheuert werden darf (Produzent des Datensatzes genug gekauft).
static func role_unlocked(state: GameState, role: DefsStaff.RoleDef) -> bool:
	return role.req_producer == "" or state.get_bought(role.req_producer) >= role.req_count


## Preis für [param n] weitere Köpfe der Rolle.
static func role_price(state: GameState, role: DefsStaff.RoleDef, n: int) -> float:
	return Economy.cost_of_n(role.cost, role.growth, state.progress.roster.hired_count(role.id), n)
