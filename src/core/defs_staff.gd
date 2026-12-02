class_name DefsStaff
extends RefCounted
## Parsen und Prüfen des Abschnitts "staff" von balance.json (Personal und Zuweisung, M6 Teil 3,
## `docs/FORTSCHRITT.md` 18.4, `docs/HOLZWIRTSCHAFT.md` 17.3) für [Defs]. Fehlt der Abschnitt, gibt
## es kein Personal-Menü (`enabled` = false). Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"max_assignments",
	"crew_from",
	"cell_m",
	"max_side_cells",
	"clear_ring",
	"incidents",
	"loss_share",
	"tasks",
	"roles"
]
## Quellen, die auf bestehendes Personal zeigen (alles andere ist eine Rolle).
const SRC_CREWS: String = "crews"
const SRC_HAULERS: String = "haulers"
const SRC_PLANTERS: String = "planters"
const SRC_HARVESTERS: String = "harvesters"
const GROUPS: PackedStringArray = [SRC_CREWS, SRC_HAULERS, SRC_PLANTERS, SRC_HARVESTERS]
## Ziel-Arten einer Aufgabe.
const TARGET_ZONE: String = "zone"
const TARGET_INTAKE: String = "intake"
const TARGET_STATION: String = "station"
const TARGET_COMPANY: String = "company"
const TARGETS: PackedStringArray = [TARGET_ZONE, TARGET_INTAKE, TARGET_STATION, TARGET_COMPANY]


## Aufgabe: wer sie übernehmen darf ([member source]), worauf sie zielt und was sie bewirkt.
class TaskDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	## Gruppe ([constant GROUPS]) oder Rollen-ID.
	var source: String = ""
	var target: String = TARGET_ZONE
	## Leistungszuwachs des zugewiesenen Anteils (0 = keiner).
	var bonus: float = 0.0
	## Abschlag je Störungsart (Anteil 0..1).
	var cut: Dictionary[String, float] = {}


## Werks-Personal: wird per Befehl angeheuert, Preis wie bei Produzenten.
class RoleDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var growth: float = 1.0
	var max_count: int = 0
	var req_producer: String = ""
	var req_count: int = 0


class StaffDef:
	extends RefCounted
	var enabled: bool = false
	var max_assignments: int = 32
	## Erster Produzent, der als Fäll-Crew (Belegschaft) zählt; alle davor sind Tiere.
	var crew_from: String = ""
	## Kantenlänge eines Rasterfelds der Zonen (m) und größte Seite in Feldern.
	var cell_m: float = 2.0
	var max_side_cells: int = 64
	## Rodungsrand-Ring der Aufgabe `clear` als Anteil des Frontradius [von, bis].
	var ring_lo: float = 0.6
	var ring_hi: float = 1.15
	var incidents: PackedStringArray = []
	## Anteil jeder Störungsart am Gesamtverlust ohne Personal (Summe 1; Assert G16).
	var loss_share: Dictionary[String, float] = {}
	var tasks: Array[TaskDef] = []
	var roles: Array[RoleDef] = []

	func task(id: String) -> TaskDef:
		for t: TaskDef in tasks:
			if t.id == id:
				return t
		return null

	func role(id: String) -> RoleDef:
		for r: RoleDef in roles:
			if r.id == id:
				return r
		return null

	## Die Aufgabe der Quelle [param source] (Gruppe oder Rollen-ID) oder null.
	func task_of_source(source: String) -> TaskDef:
		for t: TaskDef in tasks:
			if t.source == source:
				return t
		return null


static func parse(d: Defs, e: Dictionary, out: StaffDef) -> void:
	var p: String = "staff"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.max_assignments = d._opt_int(e, "max_assignments", p, out.max_assignments)
	out.crew_from = d._opt_str(e, "crew_from", p, "")
	out.cell_m = d._opt_num(e, "cell_m", p, out.cell_m)
	out.max_side_cells = d._opt_int(e, "max_side_cells", p, out.max_side_cells)
	var ring: Variant = e.get("clear_ring", [out.ring_lo, out.ring_hi])
	if typeof(ring) == TYPE_ARRAY and (ring as Array).size() == 2:
		out.ring_lo = d._as_num((ring as Array)[0], p + ".clear_ring[0]")
		out.ring_hi = d._as_num((ring as Array)[1], p + ".clear_ring[1]")
	else:
		d._err(p + ".clear_ring", "muss eine Liste [von, bis] sein")
	var inc: Variant = e.get("incidents", [])
	if typeof(inc) == TYPE_ARRAY:
		for v: Variant in inc as Array:
			out.incidents.append(d._as_str(v, p + ".incidents"))
	var ls: Variant = e.get("loss_share", {})
	if typeof(ls) == TYPE_DICTIONARY:
		for k: Variant in ls as Dictionary:
			out.loss_share[str(k)] = d._as_num((ls as Dictionary)[k], p + ".loss_share." + str(k))
	else:
		d._err(p + ".loss_share", "muss ein Objekt sein")
	for t: Dictionary in d._opt_list(e, "tasks", p):
		out.tasks.append(_parse_task(d, t, "staff.tasks[%d]" % out.tasks.size()))
	for r: Dictionary in d._opt_list(e, "roles", p):
		out.roles.append(_parse_role(d, r, "staff.roles[%d]" % out.roles.size()))


static func _parse_task(d: Defs, t: Dictionary, p: String) -> TaskDef:
	d._check_keys(t, ["id", "source", "target", "bonus", "cut", "name_key", "desc_key"], p)
	var td: TaskDef = TaskDef.new()
	td.id = d._req_id(t, p)
	td.source = d._req_str(t, "source", p)
	td.target = d._req_str(t, "target", p)
	td.bonus = d._opt_num(t, "bonus", p, 0.0)
	td.name_key = d._req_key(t, "name_key", p)
	td.desc_key = d._req_key(t, "desc_key", p)
	var cut: Variant = t.get("cut", {})
	if typeof(cut) == TYPE_DICTIONARY:
		for k: Variant in cut as Dictionary:
			td.cut[str(k)] = d._as_num((cut as Dictionary)[k], p + ".cut." + str(k))
	else:
		d._err(p + ".cut", "muss ein Objekt sein")
	return td


static func _parse_role(d: Defs, r: Dictionary, p: String) -> RoleDef:
	d._check_keys(
		r, ["id", "cost", "growth", "max", "req_producer", "req_count", "name_key", "desc_key"], p
	)
	var rd: RoleDef = RoleDef.new()
	rd.id = d._req_id(r, p)
	rd.cost = d._req_num(r, "cost", p)
	rd.growth = d._req_num(r, "growth", p)
	rd.max_count = d._req_int(r, "max", p)
	rd.req_producer = d._opt_str(r, "req_producer", p, "")
	rd.req_count = d._opt_int(r, "req_count", p, 0)
	rd.name_key = d._req_key(r, "name_key", p)
	rd.desc_key = d._req_key(r, "desc_key", p)
	return rd


## Prüft Verweise (nach dem Parsen aller Abschnitte).
static func validate(d: Defs, s: StaffDef) -> void:
	if not s.enabled:
		return
	d._positive(s.cell_m, "staff.cell_m")
	if s.crew_from != "" and d.producer_index(s.crew_from) < 0:
		d._err("staff.crew_from", "unbekannter Produzent '%s'" % s.crew_from)
	d._at_least(float(s.max_assignments), 1.0, "staff.max_assignments")
	d._in_range(float(s.max_side_cells), 1.0, 256.0, "staff.max_side_cells")
	d._in_range(s.ring_lo, 0.0, s.ring_hi, "staff.clear_ring")
	var share: float = 0.0
	for inc: String in s.loss_share:
		if not s.incidents.has(inc):
			d._err("staff.loss_share." + inc, "unbekannte Störungsart")
		share += s.loss_share[inc]
	if not s.loss_share.is_empty() and absf(share - 1.0) > 1.0e-9:
		d._err("staff.loss_share", "Summe muss 1 sein (ist %s)" % share)
	var ids: Dictionary[String, String] = {}
	for r: RoleDef in s.roles:
		var rp: String = "staff.roles[%s]" % r.id
		d._unique(r.id, rp, ids)
		d._positive(r.cost, rp + ".cost")
		d._at_least(r.growth, 1.0, rp + ".growth")
		d._at_least(float(r.max_count), 1.0, rp + ".max")
		if r.req_producer != "" and d.producer_index(r.req_producer) < 0:
			d._err(rp + ".req_producer", "unbekannter Produzent '%s'" % r.req_producer)
		if s.task_of_source(r.id) == null:
			d._err(rp, "keine Aufgabe mit source '%s'" % r.id)
	var sources: Dictionary[String, String] = {}
	for t: TaskDef in s.tasks:
		var tp: String = "staff.tasks[%s]" % t.id
		if not TARGETS.has(t.target):
			d._err(tp + ".target", "unbekannt '%s'" % t.target)
		if not GROUPS.has(t.source) and s.role(t.source) == null:
			d._err(tp + ".source", "weder Gruppe noch Rolle '%s'" % t.source)
		if sources.has(t.source):
			d._err(
				tp + ".source", "Quelle '%s' schon vergeben (%s)" % [t.source, sources[t.source]]
			)
		sources[t.source] = tp
		d._at_least(t.bonus, 0.0, tp + ".bonus")
		for inc: String in t.cut:
			if not s.incidents.has(inc):
				d._err(tp + ".cut", "unbekannte Störungsart '%s'" % inc)
			d._in_range(t.cut[inc], 0.0, 1.0, tp + ".cut." + inc)
