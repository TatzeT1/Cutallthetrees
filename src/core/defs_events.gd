class_name DefsEvents
extends RefCounted
## Parsen und Prüfen der Ereignis-Abschnitte von balance.json (Umweltprüfer, Widerstände,
## aktives Kettenzug-Finale) für [Defs]. Ausgelagert, weil gdlint höchstens 1.000 Zeilen je
## Datei erlaubt. Reine Logik ohne Nodes; Fehler landen über die Leser von [DefsReader] in
## [member DefsReader.errors] des übergebenen Defs-Objekts.

const INSPECTOR_KEYS: PackedStringArray = [
	"name_key",
	"desc_key",
	"req_producer",
	"req_count",
	"interval_min_s",
	"interval_max_s",
	"visible_s",
	"bonus_rate_mult",
	"bonus_duration_s",
]
const RESISTANCE_KEYS: PackedStringArray = [
	"req_producer", "req_count", "first_after_s", "interval_min_s", "interval_max_s", "kinds"
]
const KIND_KEYS: PackedStringArray = [
	"id",
	"name_key",
	"desc_key",
	"pay_key",
	"ticker_key",
	"settled_ticker_key",
	"req_producer",
	"req_count",
	"rate_mult",
	"cost_income_seconds",
	"min_cost",
	"duration_s",
]
const FINALE_KEYS: PackedStringArray = [
	"heat_per_click",
	"cooling_per_s",
	"shutdown_s",
	"shutdown_speed",
	"bands",
	"start_ticker_key",
	"shutdown_ticker_key",
]


## Liest den Abschnitt "events" (Pflicht) in [param d].
static func parse_events(d: Defs, events: Dictionary) -> void:
	d._check_keys(events, ["inspector", "resistance"], "events")
	_parse_inspector(d, d._req_dict(events, "inspector", "events"), "events.inspector")
	_parse_resistance(d, d._req_dict(events, "resistance", "events"), "events.resistance")


## Liest den optionalen Abschnitt "finale" (aktives Kettenzug-Finale, Plan 2.6).
static func parse_finale(d: Defs, e: Dictionary, p: String) -> void:
	d._check_keys(e, FINALE_KEYS, p)
	var f: Defs.FinaleDef = d.finale
	f.enabled = true
	f.heat_per_click = d._req_num(e, "heat_per_click", p)
	f.cooling_per_s = d._req_num(e, "cooling_per_s", p)
	f.shutdown_s = d._req_num(e, "shutdown_s", p)
	f.shutdown_speed = d._opt_num(e, "shutdown_speed", p, 1.0)
	f.start_ticker_key = d._opt_key(e, "start_ticker_key", p)
	f.shutdown_ticker_key = d._opt_key(e, "shutdown_ticker_key", p)
	for item: Dictionary in d._req_list(e, "bands", p):
		var bp: String = "%s.bands[%d]" % [p, f.bands.size()]
		d._check_keys(item, ["min_heat", "speed", "name_key"], bp)
		var b: Defs.FinaleBandDef = Defs.FinaleBandDef.new()
		b.min_heat = d._req_num(item, "min_heat", bp)
		b.speed = d._req_num(item, "speed", bp)
		b.name_key = d._req_key(item, "name_key", bp)
		f.bands.append(b)


## Wertebereiche und Querverweise der Ereignisse.
static func validate(d: Defs) -> void:
	var ins: Defs.InspectorDef = d.inspector
	var ip: String = "events.inspector"
	d._validate_req(ins.req_producer, ins.req_count, ip)
	d._positive(ins.interval_min_s, ip + ".interval_min_s")
	if ins.interval_max_s < ins.interval_min_s:
		d._err(ip + ".interval_max_s", "muss >= interval_min_s sein")
	d._positive(ins.visible_s, ip + ".visible_s")
	d._at_least(ins.bonus_rate_mult, 1.0, ip + ".bonus_rate_mult")
	d._positive(ins.bonus_duration_s, ip + ".bonus_duration_s")
	var res: Defs.ResistanceDef = d.resistance
	var rp: String = "events.resistance"
	d._validate_req(res.req_producer, res.req_count, rp)
	d._at_least(res.first_after_s, 0.0, rp + ".first_after_s")
	d._positive(res.interval_min_s, rp + ".interval_min_s")
	if res.interval_max_s < res.interval_min_s:
		d._err(rp + ".interval_max_s", "muss >= interval_min_s sein")
	if res.kinds.is_empty():
		d._err(rp + ".kinds", "mindestens eine Widerstandsart nötig")
	var ids: Dictionary[String, String] = {}
	var always: bool = false
	for i: int in res.kinds.size():
		var k: Defs.ResistanceKindDef = res.kinds[i]
		var kp: String = "%s.kinds[%d]" % [rp, i]
		d._unique(k.id, kp, ids)
		if k.rate_mult <= 0.0 or k.rate_mult > 1.0:
			d._err(kp + ".rate_mult", "muss in (0, 1] liegen (ist %s)" % k.rate_mult)
		d._at_least(k.cost_income_seconds, 0.0, kp + ".cost_income_seconds")
		d._at_least(k.min_cost, 0.0, kp + ".min_cost")
		d._at_least(k.duration_s, 0.0, kp + ".duration_s")
		d._validate_req(k.req_producer, k.req_count, kp)
		always = always or k.req_producer == ""
	if not res.kinds.is_empty() and not always:
		d._err(rp + ".kinds", "mindestens eine Art ohne eigene Voraussetzung nötig")
	_validate_finale(d)


static func _parse_inspector(d: Defs, e: Dictionary, p: String) -> void:
	d._check_keys(e, INSPECTOR_KEYS, p)
	var ins: Defs.InspectorDef = d.inspector
	ins.name_key = d._req_key(e, "name_key", p)
	ins.desc_key = d._req_key(e, "desc_key", p)
	ins.req_producer = d._opt_str(e, "req_producer", p, "")
	ins.req_count = d._opt_int(e, "req_count", p, 0)
	ins.interval_min_s = d._req_num(e, "interval_min_s", p)
	ins.interval_max_s = d._req_num(e, "interval_max_s", p)
	ins.visible_s = d._req_num(e, "visible_s", p)
	ins.bonus_rate_mult = d._req_num(e, "bonus_rate_mult", p)
	ins.bonus_duration_s = d._req_num(e, "bonus_duration_s", p)


static func _parse_resistance(d: Defs, e: Dictionary, p: String) -> void:
	d._check_keys(e, RESISTANCE_KEYS, p)
	var res: Defs.ResistanceDef = d.resistance
	res.req_producer = d._opt_str(e, "req_producer", p, "")
	res.req_count = d._opt_int(e, "req_count", p, 0)
	res.first_after_s = d._req_num(e, "first_after_s", p)
	res.interval_min_s = d._req_num(e, "interval_min_s", p)
	res.interval_max_s = d._req_num(e, "interval_max_s", p)
	var list: Array[Dictionary] = d._req_list(e, "kinds", p)
	for i: int in list.size():
		var kp: String = "%s.kinds[%d]" % [p, i]
		var kd: Dictionary = list[i]
		d._check_keys(kd, KIND_KEYS, kp)
		var k: Defs.ResistanceKindDef = Defs.ResistanceKindDef.new()
		k.id = d._req_id(kd, kp)
		k.name_key = d._req_key(kd, "name_key", kp)
		k.desc_key = d._req_key(kd, "desc_key", kp)
		k.pay_key = d._opt_key(kd, "pay_key", kp)
		k.ticker_key = d._opt_key(kd, "ticker_key", kp)
		k.settled_ticker_key = d._opt_key(kd, "settled_ticker_key", kp)
		k.req_producer = d._opt_str(kd, "req_producer", kp, "")
		k.req_count = d._opt_int(kd, "req_count", kp, 0)
		k.rate_mult = d._req_num(kd, "rate_mult", kp)
		k.cost_income_seconds = d._req_num(kd, "cost_income_seconds", kp)
		k.min_cost = d._opt_num(kd, "min_cost", kp, 0.0)
		k.duration_s = d._opt_num(kd, "duration_s", kp, 0.0)
		res.kinds.append(k)


static func _validate_finale(d: Defs) -> void:
	var f: Defs.FinaleDef = d.finale
	if not f.enabled:
		return
	var p: String = "finale"
	d._in_range(f.heat_per_click, 0.001, 1.0, p + ".heat_per_click")
	d._positive(f.cooling_per_s, p + ".cooling_per_s")
	d._positive(f.shutdown_s, p + ".shutdown_s")
	d._in_range(f.shutdown_speed, 0.0, 1.0, p + ".shutdown_speed")
	if f.bands.is_empty():
		d._err(p + ".bands", "mindestens ein Band nötig")
		return
	for i: int in f.bands.size():
		var b: Defs.FinaleBandDef = f.bands[i]
		var bp: String = "%s.bands[%d]" % [p, i]
		if i == 0 and b.min_heat != 0.0:
			d._err(bp + ".min_heat", "das erste Band muss bei 0 beginnen")
		if i > 0 and b.min_heat <= f.bands[i - 1].min_heat:
			d._err(bp + ".min_heat", "Schwellen müssen aufsteigen")
		if b.min_heat >= 1.0:
			d._err(bp + ".min_heat", "muss < 1 sein (1 = Kettenriss)")
		d._at_least(b.speed, 1.0, bp + ".speed")
		if i > 0 and b.speed < f.bands[i - 1].speed:
			d._err(bp + ".speed", "darf nicht kleiner als im Band davor sein")
