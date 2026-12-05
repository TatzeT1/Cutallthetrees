class_name DefsHandLogs
extends RefCounted
## Parsen und Prüfen des Abschnitts "hand_logs" von balance.json (M5.7 Teil 2,
## `docs/HOLZWIRTSCHAFT.md` 7.3, 9.4): Handholz, Trage, Händlerstand. Rest der früheren
## `DefsFactory` (Werk F2, Paket B1 entfernt). Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"pickup_radius",
	"carry",
	"truck_bed",
	"truck_model",
	"truck_radius",
	"hand_delivery_mult",
	"trader",
	"trader_radius",
	"haul_duty",
]
## Obergrenzen für Handholz-Daten (Schutz vor absurden Werten; Spielstand und Befehle).
const MAX_LOG_CAP: int = 10000
const MAX_CARRY: int = 1000


## Der Abschnitt "hand_logs" (M5.7 Teil 2, `docs/HOLZWIRTSCHAFT.md` 7.3, 9.4). Fehlt er, ist das
## Handholz abgeschaltet ([member enabled] = false): Schläge zahlen sofort wie vor M5.7.
class HandLogsDef:
	extends RefCounted
	var enabled: bool = false
	## Aufnehmen im Umkreis (m) um die Füße.
	var pickup_radius: float = 2.0
	## Trage je Stufe (Index = Effekt carry_stage), Pritsche des Fahrzeugs [member truck_model],
	## Ladeumkreis um das Fahrzeug (m).
	var carry: PackedInt32Array = [3]
	var truck_bed: int = 20
	var truck_model: String = ""
	var truck_radius: float = 5.0
	## Faktor beim Händler, Faktor für den Überlauf (ohne Abholservice), Liegezeit bis zum
	## Abholservice (s).
	var hand_delivery_mult: float = 1.25
	## Händlerstand (Weltmeter) und Abgabezone (m).
	var trader: Vector2 = Vector2.ZERO
	var trader_radius: float = 4.0
	## Nur Simulator: Anteil der Schläge, der für Laufwege entfällt, je Trage-Stufe.
	var haul_duty: PackedFloat64Array = [0.0]

	## Tragfähigkeit der Stufe [param stage] (begrenzt).
	func capacity(stage: int) -> int:
		return carry[clampi(stage, 0, carry.size() - 1)] if not carry.is_empty() else 0

	## Laufweg-Anteil des Simulators bei Stufe [param stage] (begrenzt).
	func duty(stage: int) -> float:
		return (
			haul_duty[clampi(stage, 0, haul_duty.size() - 1)] if not haul_duty.is_empty() else 0.0
		)


static func parse(d: Defs, data: Dictionary) -> void:
	var h: HandLogsDef = HandLogsDef.new()
	d.hand_logs = h
	if not data.has("hand_logs"):
		return
	h.enabled = true
	var p: String = "hand_logs"
	var s: Dictionary = d._req_dict(data, p, "")
	d._check_keys(s, KEYS, p)
	h.pickup_radius = d._req_num(s, "pickup_radius", p)
	h.carry = PackedInt32Array()
	for v: float in _num_list(d, s, "carry", p):
		h.carry.append(int(v))
	h.truck_bed = d._req_int(s, "truck_bed", p)
	h.truck_model = d._opt_str(s, "truck_model", p, "")
	h.truck_radius = d._opt_num(s, "truck_radius", p, h.truck_radius)
	h.hand_delivery_mult = d._req_num(s, "hand_delivery_mult", p)
	var pos: PackedFloat64Array = _num_list(d, s, "trader", p)
	if pos.size() == 2:
		h.trader = Vector2(pos[0], pos[1])
	else:
		d._err(p + ".trader", "braucht genau zwei Zahlen [x, z]")
	h.trader_radius = d._req_num(s, "trader_radius", p)
	h.haul_duty = _num_list(d, s, "haul_duty", p)


static func _num_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	if not e.has(key):
		d._err(d._path(p, key), "Pflichtfeld fehlt")
		return out
	if typeof(e[key]) != TYPE_ARRAY:
		d._err(d._path(p, key), "muss eine Liste von Zahlen sein")
		return out
	var arr: Array = e[key]
	for i: int in arr.size():
		out.append(d._as_num(arr[i], "%s[%d]" % [d._path(p, key), i]))
	return out


## Handholz: Wertebereiche, Trage-Stufen aufsteigend, Pick-up existiert, Effekte der Knoten passen.
static func validate(d: Defs) -> void:
	var h: HandLogsDef = d.hand_logs
	var stages: int = h.carry.size()
	for u: Defs.UpgradeDef in d.upgrades:
		for fx: Defs.EffectDef in u.effects:
			if fx.type == Defs.EFFECT_CARRY_STAGE:
				var ok: bool = h.enabled and fx.value == floorf(fx.value)
				if not ok or fx.value < 1.0 or fx.value > stages - 1:
					d._err(
						"upgrades.%s.effects" % u.id,
						(
							"carry_stage braucht eine ganze Stufe 1..%d in hand_logs.carry"
							% (stages - 1)
						)
					)
	if not h.enabled:
		return
	var p: String = "hand_logs"
	d._in_range(h.pickup_radius, 0.1, 20.0, p + ".pickup_radius")
	if stages == 0:
		d._err(p + ".carry", "mindestens eine Trage-Stufe nötig")
	for i: int in stages:
		d._in_range(float(h.carry[i]), 1.0, float(MAX_CARRY), "%s.carry[%d]" % [p, i])
		if i > 0 and h.carry[i] <= h.carry[i - 1]:
			d._err("%s.carry[%d]" % [p, i], "Trage-Stufen müssen aufsteigen")
	d._in_range(float(h.truck_bed), 1.0, float(MAX_CARRY), p + ".truck_bed")
	if h.truck_model != "" and d.get_vehicle(h.truck_model) == null:
		d._err(p + ".truck_model", "unbekanntes Fahrzeug '%s'" % h.truck_model)
	d._in_range(h.truck_radius, 0.5, 50.0, p + ".truck_radius")
	d._in_range(h.hand_delivery_mult, 1.0, 10.0, p + ".hand_delivery_mult")
	d._in_range(absf(h.trader.x) + absf(h.trader.y), 0.0, 1.0e5, p + ".trader")
	d._in_range(h.trader_radius, 0.5, 50.0, p + ".trader_radius")
	if h.haul_duty.size() != stages:
		d._err(p + ".haul_duty", "braucht einen Wert je Trage-Stufe (%d)" % stages)
	for i: int in h.haul_duty.size():
		d._in_range(h.haul_duty[i], 0.0, 0.95, "%s.haul_duty[%d]" % [p, i])
		if i > 0 and h.haul_duty[i] > h.haul_duty[i - 1]:
			d._err("%s.haul_duty[%d]" % [p, i], "größere Trage darf nicht mehr Laufwege kosten")
