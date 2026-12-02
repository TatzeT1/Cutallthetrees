class_name StaffEffects
extends RefCounted
## Wirkung der Zuweisungen (M6 Teil 3): rechnet nur über die Einsätze des [StaffRoster], nie über
## Figuren-Positionen (deterministisch, kein Pfadfinden im Kern). Ohne Einsätze ist jede Funktion
## neutral (Faktor 1, Abschlag 0): wer nichts zuweist, spielt wie vor Teil 3. Werks-Größen sind
## Ganzzahlen in Promille (Werk-Takt, `docs/HOLZWIRTSCHAFT.md` 17.3).
##
## Störungen (M6 Teil 2) fragen [method incident_pm] mit Art und Ort; der Faktor gilt für den
## erwarteten Verlust der Art (Eintrittsrate und Dauer zusammen; 1000 = keine Wirkung, 200 = −80 %).
## [method expected_loss_pm] gibt den erwarteten Gesamtverlust unter Personal an (Simulator,
## Assert G16).

## Störungsarten (Schlüssel in `staff.incidents` und `cut`).
const INC_TREE_FALL: String = "tree_fall"
const INC_MONKEYS: String = "monkeys"
const INC_ANIMALS: String = "animals"
const INC_PROTEST: String = "protest"
const INC_PRESS: String = "press"


## Abstand vom Ursprung (Basis) zur nächsten Stelle des Rechtecks.
static func nearest_m(r: Rect2) -> float:
	var x: float = clampf(0.0, r.position.x, r.end.x)
	var z: float = clampf(0.0, r.position.y, r.end.y)
	return Vector2(x, z).length()


## Abstand vom Ursprung zur entferntesten Ecke des Rechtecks.
static func farthest_m(r: Rect2) -> float:
	var x: float = maxf(absf(r.position.x), absf(r.end.x))
	var z: float = maxf(absf(r.position.y), absf(r.end.y))
	return Vector2(x, z).length()


## Zone am Rodungsrand (Aufgabe `clear`): liegt im Ring um den Frontradius [param rho].
static func at_front(defs: Defs, r: Rect2, rho: float) -> bool:
	var s: DefsStaff.StaffDef = defs.staff
	return rho > 0.0 and nearest_m(r) <= rho * s.ring_hi and farthest_m(r) >= rho * s.ring_lo


## Zone auf gerodeter Fläche (Aufgaben `plant`, `tend`): berührt die Fläche innerhalb des
## Frontradius [param rho].
static func on_cleared(r: Rect2, rho: float) -> bool:
	return rho > 0.0 and nearest_m(r) <= rho


## Art des Werksteils [param id] ("" = keines): "intake", "station" usw.
static func part_kind(state: GameState, id: int) -> String:
	var w: FactoryWorks = state.works
	if w == null or id < 0:
		return ""
	var p: FactoryMap.Part = w.map.part(id)
	if p == null:
		return ""
	var def: DefsFactory3.PartDef = w.fd.part(p.type)
	return def.kind if def != null else ""


## Ziel-Teil des Einsatzes in der Welt, passend zur Ziel-Art der Aufgabe?
static func target_ok(state: GameState, t: DefsStaff.TaskDef, a: StaffRoster.Assignment) -> bool:
	match t.target:
		DefsStaff.TARGET_INTAKE:
			return part_kind(state, a.target_id()) == DefsFactory3.KIND_INTAKE
		DefsStaff.TARGET_STATION:
			return part_kind(state, a.target_id()) == DefsFactory3.KIND_STATION
	return true


## true, wenn der Einsatz [param a] jetzt wirkt: Art und Aufgabe passen, das Ziel gibt es und
## (Zonen) liegt am richtigen Ort. [param rho] = Frontradius (m).
static func active(defs: Defs, state: GameState, a: StaffRoster.Assignment, rho: float) -> bool:
	var t: DefsStaff.TaskDef = defs.staff.task(a.task)
	if t == null or StaffPool.task_of(defs, a.kind) != t:
		return false
	if not target_ok(state, t, a):
		return false
	if t.target != DefsStaff.TARGET_ZONE:
		return true
	var r: Rect2 = a.world_rect(defs.staff.cell_m)
	match t.id:
		"clear":
			return at_front(defs, r, rho)
		"plant", "tend":
			return on_cleared(r, rho)
	return true


## Köpfe, die der Einsatz tatsächlich stellt (nie mehr als vorhanden).
static func heads(defs: Defs, state: GameState, a: StaffRoster.Assignment) -> int:
	return mini(a.n, StaffPool.owned(defs, state, a.kind))


# --- Fäll-Crews: Schwerpunkt am Rodungsrand ----------------------------------------------------


## Fäll-Leistung der Fäll-Crews: Für jede Art mit Einsatz `clear` am Rodungsrand wächst
## `producer_mult` um `bonus · zugewiesener Anteil`. Ohne Einsätze keine Änderung.
static func apply_clear(defs: Defs, state: GameState, rho: float, m: Economy.Modifiers) -> void:
	var roster: StaffRoster = state.progress.roster
	if roster.count() == 0:
		return
	var extra: Dictionary[int, float] = {}
	for a: StaffRoster.Assignment in roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		var i: int = defs.producer_index(a.kind)
		if t == null or t.id != "clear" or i < 0 or not active(defs, state, a, rho):
			continue
		var bought: int = state.get_bought(a.kind)
		if bought > 0:
			extra[i] = extra.get(i, 0.0) + t.bonus * float(heads(defs, state, a)) / float(bought)
	for i: int in extra:
		m.producer_mult[i] *= 1.0 + minf(extra[i], defs.staff.task("clear").bonus)


# --- Abholer, Forst ---------------------------------------------------------------------------


## Faktor auf die Abholer-Kapazität: `1 + bonus · Anteil` der Abholer, die einer Annahme des Werks
## zugewiesen sind (`deliver`).
static func haul_mult(defs: Defs, state: GameState) -> float:
	var roster: StaffRoster = state.progress.roster
	if roster.count() == 0:
		return 1.0
	var total: float = 0.0
	for k: DefsProgress.HaulerKind in defs.progress.haulers.kinds:
		total += float(state.progress.piles.crews.get(k.id, 0) as int)
	if not total > 0.0:
		return 1.0
	var got: float = 0.0
	var bonus: float = 0.0
	for a: StaffRoster.Assignment in roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		if t != null and t.id == "deliver" and active(defs, state, a, 0.0):
			got += float(heads(defs, state, a))
			bonus = t.bonus
	return 1.0 + bonus * minf(got / total, 1.0)


## Faktor auf das Pflanz- ([param task_id] = "plant") bzw. Erntetempo ("tend") der Plantage: nach
## Pflanz- bzw. Ernte-Rate gewichteter Anteil der zugewiesenen Köpfe in Zonen auf gerodeter Fläche.
static func forest_mult(defs: Defs, state: GameState, task_id: String, rho: float) -> float:
	var roster: StaffRoster = state.progress.roster
	if roster.count() == 0:
		return 1.0
	var staff: Dictionary = state.progress.plantation.staff
	var total: float = 0.0
	var got: float = 0.0
	var bonus: float = 0.0
	for k: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
		var rate: float = k.plant_rate if task_id == "plant" else k.harvest_rate
		total += rate * float(staff.get(k.id, 0) as int)
	if not total > 0.0:
		return 1.0
	for a: StaffRoster.Assignment in roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		if t == null or t.id != task_id or not active(defs, state, a, rho):
			continue
		for k: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
			if k.id == a.kind:
				var rate: float = k.plant_rate if task_id == "plant" else k.harvest_rate
				got += rate * float(heads(defs, state, a))
		bonus = t.bonus
	return 1.0 + bonus * minf(got / total, 1.0)


# --- Werk: Disponent ---------------------------------------------------------------------------


## Zuschläge der Lkw-Stationen in Promille (Ganzzahl; 150 = +15 % Tempo), Station-ID →
## Promille: Ein Disponent der Station genügt, weitere Köpfe ändern nichts. Leer ohne Einsätze.
static func dispatch_map(defs: Defs, state: GameState) -> Dictionary[int, int]:
	var out: Dictionary[int, int] = {}
	var roster: StaffRoster = state.progress.roster
	if roster.count() == 0:
		return out
	for a: StaffRoster.Assignment in roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		if (
			t != null
			and t.id == "dispatch"
			and heads(defs, state, a) > 0
			and active(defs, state, a, 0.0)
		):
			out[a.target_id()] = roundi(t.bonus * 1000.0)
	return out


# --- Störungen (Schnittstelle für M6 Teil 2) ----------------------------------------------------


## Erwarteter Verlust der Störung [param incident] bei [param at] (Weltmeter) in Promille des
## ungestörten Verlusts: 1000 = keine Wirkung. Je Aufgabe zählt der stärkste Einsatz, der den Ort
## abdeckt (Zone enthält den Punkt, Konzern-Aufgaben überall); die Aufgaben wirken multiplikativ.
static func incident_pm(defs: Defs, state: GameState, incident: String, at: Vector2) -> int:
	var roster: StaffRoster = state.progress.roster
	if roster.count() == 0:
		return 1000
	var best: Dictionary[String, int] = {}
	for a: StaffRoster.Assignment in roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		if t == null or not t.cut.has(incident) or heads(defs, state, a) <= 0:
			continue
		if not active(defs, state, a, 0.0) or not covers(defs, t, a, at):
			continue
		var cut: int = roundi(t.cut[incident] * 1000.0)
		best[t.id] = maxi(best.get(t.id, 0) as int, cut)
	var pm: int = 1000
	for id: String in best:
		pm = FactoryNodes.idiv(pm * (1000 - best[id]), 1000)
	return pm


## Deckt der Einsatz den Ort ab? Konzern-Aufgaben überall, Zonen per Rechteck, sonst nicht.
static func covers(
	defs: Defs, t: DefsStaff.TaskDef, a: StaffRoster.Assignment, at: Vector2
) -> bool:
	if t.target == DefsStaff.TARGET_COMPANY:
		return true
	if t.target == DefsStaff.TARGET_ZONE:
		return a.world_rect(defs.staff.cell_m).has_point(at)
	return false


## Erwarteter Gesamtverlust in Promille bei Grundverlust [param base_pm] (Promille des
## Werks-Durchsatzes ohne Personal), wenn die Aufgaben [param task_ids] voll abdecken: Summe über
## die Störungsarten, gewichtet mit `staff.loss_share` (Simulator, Assert G16).
static func expected_loss_pm(defs: Defs, base_pm: int, task_ids: Array[String]) -> int:
	var total: float = 0.0
	for inc: String in defs.staff.loss_share:
		var left: float = 1.0
		for id: String in task_ids:
			var t: DefsStaff.TaskDef = defs.staff.task(id)
			if t != null and t.cut.has(inc):
				left *= 1.0 - t.cut[inc]
		total += defs.staff.loss_share[inc] * left
	return roundi(float(base_pm) * total)
