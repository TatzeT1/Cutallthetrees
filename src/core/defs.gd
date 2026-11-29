class_name Defs
extends RefCounted
## Typisierte Spieldaten aus data/balance.json (Plan 3.3) samt Loader und Validator.
##
## Reine Logik ohne Nodes. Fehler werden nicht geworfen, sondern in [member errors]
## gesammelt (mit Pfad, z. B. "producers[2].base_cost: muss > 0 sein (ist -5)").
## Ein Defs-Objekt mit Fehlern darf nicht für das Spiel verwendet werden.

const DEFAULT_PATH: String = "res://data/balance.json"
const SCHEMA_VERSION: int = 1

## Effekt-Typen (Upgrades und Entweder-oder-Optionen).
const EFFECT_PRODUCER_MULT: String = "producer_mult"
const EFFECT_PRODUCER_PRICE_MULT: String = "producer_price_mult"
const EFFECT_SPAWN_MULT: String = "spawn_mult"
const EFFECT_GLOBAL_RATE_MULT: String = "global_rate_mult"
const EFFECT_PRICE_MULT: String = "price_mult"
const EFFECT_CLICK_MULT: String = "click_mult"
const EFFECT_CLICK_RATE_PCT: String = "click_rate_pct"
const EFFECT_EVENT_COST_MULT: String = "event_cost_mult"
## Effekte mit Ziel-Produzent ("target").
const TARGETED_EFFECTS: PackedStringArray = [
	EFFECT_PRODUCER_MULT, EFFECT_PRODUCER_PRICE_MULT, EFFECT_SPAWN_MULT
]
## Effekte ohne Ziel.
const GLOBAL_EFFECTS: PackedStringArray = [
	EFFECT_GLOBAL_RATE_MULT,
	EFFECT_PRICE_MULT,
	EFFECT_CLICK_MULT,
	EFFECT_CLICK_RATE_PCT,
	EFFECT_EVENT_COST_MULT,
]

const _KEY_REGEX: String = "^[A-Z][A-Z0-9_]*$"
const _ID_REGEX: String = "^[a-z][a-z0-9_]*$"

var schema_version: int = 0
var target_trees: float = 0.0
var start_capital: float = 0.0
var tools: Array[ToolDef] = []
var producers: Array[ProducerDef] = []
var milestones: Array[MilestoneDef] = []
var upgrades: Array[UpgradeDef] = []
var refinements: Array[RefinementDef] = []
var choices: Array[ChoiceDef] = []
var inspector: InspectorDef = InspectorDef.new()
var resistance: ResistanceDef = ResistanceDef.new()
var offline: OfflineDef = OfflineDef.new()
var landmarks: Array[LandmarkDef] = []
## Zoomstufen-Grenzen C_s (Plan 3.4), aufsteigend, die letzte ist [member target_trees].
var zoom_stages: Array[ZoomStageDef] = []
## Gesammelte Lade- und Validierungsfehler (leer = gültig).
var errors: PackedStringArray = []

var _producer_idx: Dictionary[String, int] = {}
var _upgrade_idx: Dictionary[String, int] = {}
var _choice_idx: Dictionary[String, int] = {}
var _key_re: RegEx = RegEx.create_from_string(_KEY_REGEX)
var _id_re: RegEx = RegEx.create_from_string(_ID_REGEX)


## Klick-Werkzeug K1–K4.
class ToolDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var trees_per_click: float = 0.0


## Produzent P1–P10.
class ProducerDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var base_cost: float = 0.0
	var cost_growth: float = 1.15
	## Bäume pro Sekunde und Einheit (vor Multiplikatoren).
	var base_rate: float = 0.0
	## Faktor auf $/Baum für die Bäume dieses Produzenten (P5: Holz verbrennt).
	var price_factor: float = 1.0
	## Produziert Einheiten eines anderen Produzenten (P8 -> P7); "" = nein.
	var spawns_producer: String = ""
	## Erzeugte Einheiten pro Sekunde und Einheit.
	var spawn_rate: float = 0.0
	## Selbstreplikation (P10): Verdopplungszeit in s, 0 = keine.
	var replication_doubling_s: float = 0.0
	## Kappung der Einheiten bei Selbstreplikation.
	var replication_max_units: float = 0.0
	## Läuft nur live (nicht offline), Plan 3.3.
	var live_only: bool = false


## Effekt eines Upgrades.
class EffectDef:
	extends RefCounted
	var type: String = ""
	## Produzent-ID bei TARGETED_EFFECTS, sonst "".
	var target: String = ""
	var value: float = 1.0


## Kaufbares Upgrade (auch eine Option eines Entweder-oder-Paares).
class UpgradeDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## Voraussetzung: mindestens req_count gekaufte Einheiten von req_producer.
	var req_producer: String = ""
	var req_count: int = 0
	var effects: Array[EffectDef] = []


## Automatischer Meilenstein-Multiplikator ab einer Anzahl gekaufter Einheiten.
class MilestoneDef:
	extends RefCounted
	var count: int = 0
	var mult: float = 1.0


## Stufe der Veredelungskette (absoluter Preis pro Baum).
class RefinementDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var price_per_tree: float = 1.0
	var req_producer: String = ""
	var req_count: int = 0


## Entweder-oder-Paar: genau zwei Optionen, die Wahl ist endgültig.
class ChoiceDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var req_producer: String = ""
	var req_count: int = 0
	var options: Array[UpgradeDef] = []


## Umweltprüfer: klickbar, gibt einen zeitlich begrenzten Bonus.
class InspectorDef:
	extends RefCounted
	var name_key: String = ""
	var desc_key: String = ""
	var req_producer: String = ""
	var req_count: int = 0
	var interval_min_s: float = 0.0
	var interval_max_s: float = 0.0
	var visible_s: float = 0.0
	var bonus_rate_mult: float = 1.0
	var bonus_duration_s: float = 0.0


## Eine Art von Widerstand (Gerichtsstopp, Blockade).
class ResistanceKindDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	## Produktionsfaktor, solange nicht bezahlt wurde.
	var rate_mult: float = 0.5
	## Kosten = Einkommen pro Sekunde * cost_income_seconds (mindestens min_cost).
	var cost_income_seconds: float = 0.0
	var min_cost: float = 0.0


## Widerstands-Ereignisse.
class ResistanceDef:
	extends RefCounted
	var req_producer: String = ""
	var req_count: int = 0
	var first_after_s: float = 0.0
	var interval_min_s: float = 0.0
	var interval_max_s: float = 0.0
	var kinds: Array[ResistanceKindDef] = []


## Offline-Fortschritt (Plan 3.3).
class OfflineDef:
	extends RefCounted
	var max_seconds: float = 7200.0
	var efficiency: float = 0.5


## Wahrzeichen (Inhalt ab M4; hier nur Schwellen für den Simulator).
class LandmarkDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var trees: float = 0.0


## Zoomstufe der Waldansicht (Plan 3.4): aktiv, solange gefällt < trees.
class ZoomStageDef:
	extends RefCounted
	var id: String = ""
	var trees: float = 0.0


# --- Laden -------------------------------------------------------------------


## Lädt und validiert eine balance.json. Bei Fehlern ist [member errors] nicht leer.
static func load_file(path: String = DEFAULT_PATH) -> Defs:
	if not FileAccess.file_exists(path):
		var missing: Defs = Defs.new()
		missing.errors.append("%s: Datei nicht gefunden" % path)
		return missing
	return from_json_string(FileAccess.get_file_as_string(path), path)


## Parst JSON-Text und validiert ihn.
static func from_json_string(text: String, source: String = "balance.json") -> Defs:
	var json: JSON = JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		var broken: Defs = Defs.new()
		broken.errors.append(
			(
				"%s: JSON-Fehler in Zeile %d: %s"
				% [source, json.get_error_line() + 1, json.get_error_message()]
			)
		)
		return broken
	if typeof(json.data) != TYPE_DICTIONARY:
		var wrong: Defs = Defs.new()
		wrong.errors.append("%s: oberste Ebene muss ein Objekt sein" % source)
		return wrong
	var data: Dictionary = json.data
	return from_dict(data)


## Baut Defs aus einem bereits geparsten Dictionary und validiert es.
static func from_dict(data: Dictionary) -> Defs:
	var d: Defs = Defs.new()
	d._parse(data)
	if d.errors.is_empty():
		d._validate()
	return d


## true, wenn keine Fehler gefunden wurden.
func is_valid() -> bool:
	return errors.is_empty()


## Grenzen C_s der Zoomstufen als Array (für [ForestMapping]).
func zoom_thresholds() -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	for z: ZoomStageDef in zoom_stages:
		out.append(z.trees)
	return out


## Index des Produzenten oder -1.
func producer_index(id: String) -> int:
	return _producer_idx.get(id, -1)


## Produzent zur ID oder null.
func get_producer(id: String) -> ProducerDef:
	var i: int = producer_index(id)
	return producers[i] if i >= 0 else null


## Upgrade zur ID oder null (ohne Entweder-oder-Optionen).
func get_upgrade(id: String) -> UpgradeDef:
	var i: int = _upgrade_idx.get(id, -1)
	return upgrades[i] if i >= 0 else null


## Entweder-oder-Paar zur ID oder null.
func get_choice(id: String) -> ChoiceDef:
	var i: int = _choice_idx.get(id, -1)
	return choices[i] if i >= 0 else null


## Widerstandsart zur ID oder null.
func get_resistance_kind(id: String) -> ResistanceKindDef:
	for k: ResistanceKindDef in resistance.kinds:
		if k.id == id:
			return k
	return null


## Alle in den Daten referenzierten Übersetzungs-Keys (für den Key-Test).
func referenced_keys() -> PackedStringArray:
	var keys: PackedStringArray = []
	for t: ToolDef in tools:
		keys.append_array([t.name_key, t.desc_key])
	for p: ProducerDef in producers:
		keys.append_array([p.name_key, p.desc_key])
	for u: UpgradeDef in upgrades:
		keys.append_array([u.name_key, u.desc_key])
	for r: RefinementDef in refinements:
		keys.append_array([r.name_key, r.desc_key])
	for c: ChoiceDef in choices:
		keys.append(c.name_key)
		for o: UpgradeDef in c.options:
			keys.append_array([o.name_key, o.desc_key])
	keys.append_array([inspector.name_key, inspector.desc_key])
	for k: ResistanceKindDef in resistance.kinds:
		keys.append_array([k.name_key, k.desc_key])
	for l: LandmarkDef in landmarks:
		keys.append(l.name_key)
	return keys


# --- Parsen (Typprüfung pro Feld) -----------------------------------------------


func _parse(data: Dictionary) -> void:
	_check_keys(
		data,
		[
			"schema_version",
			"target_trees",
			"start",
			"tools",
			"producers",
			"milestones",
			"upgrades",
			"refinements",
			"choices",
			"events",
			"offline",
			"landmarks",
			"zoom_stages",
		],
		""
	)
	schema_version = _req_int(data, "schema_version", "")
	if errors.is_empty() and schema_version != SCHEMA_VERSION:
		_err("schema_version", "erwartet %d, ist %d" % [SCHEMA_VERSION, schema_version])
	target_trees = _req_num(data, "target_trees", "")
	var start: Dictionary = _req_dict(data, "start", "")
	_check_keys(start, ["capital"], "start")
	start_capital = _opt_num(start, "capital", "start", 0.0)
	for e: Dictionary in _req_list(data, "tools", ""):
		tools.append(_parse_tool(e, "tools[%d]" % tools.size()))
	for e: Dictionary in _req_list(data, "producers", ""):
		producers.append(_parse_producer(e, "producers[%d]" % producers.size()))
	for e: Dictionary in _req_list(data, "milestones", ""):
		milestones.append(_parse_milestone(e, "milestones[%d]" % milestones.size()))
	for e: Dictionary in _req_list(data, "upgrades", ""):
		upgrades.append(_parse_upgrade(e, "upgrades[%d]" % upgrades.size()))
	for e: Dictionary in _req_list(data, "refinements", ""):
		refinements.append(_parse_refinement(e, "refinements[%d]" % refinements.size()))
	for e: Dictionary in _req_list(data, "choices", ""):
		choices.append(_parse_choice(e, "choices[%d]" % choices.size()))
	var events: Dictionary = _req_dict(data, "events", "")
	_check_keys(events, ["inspector", "resistance"], "events")
	_parse_inspector(_req_dict(events, "inspector", "events"), "events.inspector")
	_parse_resistance(_req_dict(events, "resistance", "events"), "events.resistance")
	var off: Dictionary = _req_dict(data, "offline", "")
	_check_keys(off, ["max_seconds", "efficiency"], "offline")
	offline.max_seconds = _req_num(off, "max_seconds", "offline")
	offline.efficiency = _req_num(off, "efficiency", "offline")
	for e: Dictionary in _opt_list(data, "landmarks", ""):
		var lp: String = "landmarks[%d]" % landmarks.size()
		_check_keys(e, ["id", "name_key", "trees"], lp)
		var l: LandmarkDef = LandmarkDef.new()
		l.id = _req_id(e, lp)
		l.name_key = _req_key(e, "name_key", lp)
		l.trees = _req_num(e, "trees", lp)
		landmarks.append(l)
	for e: Dictionary in _req_list(data, "zoom_stages", ""):
		var zp: String = "zoom_stages[%d]" % zoom_stages.size()
		_check_keys(e, ["id", "trees"], zp)
		var z: ZoomStageDef = ZoomStageDef.new()
		z.id = _req_id(e, zp)
		z.trees = _req_num(e, "trees", zp)
		zoom_stages.append(z)


func _parse_tool(e: Dictionary, p: String) -> ToolDef:
	_check_keys(e, ["id", "name_key", "desc_key", "cost", "trees_per_click"], p)
	var t: ToolDef = ToolDef.new()
	t.id = _req_id(e, p)
	t.name_key = _req_key(e, "name_key", p)
	t.desc_key = _req_key(e, "desc_key", p)
	t.cost = _req_num(e, "cost", p)
	t.trees_per_click = _req_num(e, "trees_per_click", p)
	return t


func _parse_producer(e: Dictionary, p: String) -> ProducerDef:
	_check_keys(
		e,
		[
			"id",
			"name_key",
			"desc_key",
			"base_cost",
			"cost_growth",
			"base_rate",
			"price_factor",
			"spawns",
			"replication",
			"live_only",
		],
		p
	)
	var pr: ProducerDef = ProducerDef.new()
	pr.id = _req_id(e, p)
	pr.name_key = _req_key(e, "name_key", p)
	pr.desc_key = _req_key(e, "desc_key", p)
	pr.base_cost = _req_num(e, "base_cost", p)
	pr.cost_growth = _req_num(e, "cost_growth", p)
	pr.base_rate = _req_num(e, "base_rate", p)
	pr.price_factor = _opt_num(e, "price_factor", p, 1.0)
	pr.live_only = _opt_bool(e, "live_only", p, false)
	if e.has("spawns"):
		var sp: Dictionary = _req_dict(e, "spawns", p)
		_check_keys(sp, ["producer", "rate"], p + ".spawns")
		pr.spawns_producer = _req_str(sp, "producer", p + ".spawns")
		pr.spawn_rate = _req_num(sp, "rate", p + ".spawns")
	if e.has("replication"):
		var rep: Dictionary = _req_dict(e, "replication", p)
		_check_keys(rep, ["doubling_s", "max_units"], p + ".replication")
		pr.replication_doubling_s = _req_num(rep, "doubling_s", p + ".replication")
		pr.replication_max_units = _req_num(rep, "max_units", p + ".replication")
	return pr


func _parse_milestone(e: Dictionary, p: String) -> MilestoneDef:
	_check_keys(e, ["count", "mult"], p)
	var m: MilestoneDef = MilestoneDef.new()
	m.count = _req_int(e, "count", p)
	m.mult = _req_num(e, "mult", p)
	return m


func _parse_upgrade(e: Dictionary, p: String, with_req: bool = true) -> UpgradeDef:
	var allowed: PackedStringArray = ["id", "name_key", "desc_key", "cost", "effects"]
	if with_req:
		allowed.append_array(["req_producer", "req_count"])
	_check_keys(e, allowed, p)
	var u: UpgradeDef = UpgradeDef.new()
	u.id = _req_id(e, p)
	u.name_key = _req_key(e, "name_key", p)
	u.desc_key = _req_key(e, "desc_key", p)
	u.cost = _req_num(e, "cost", p)
	if with_req:
		u.req_producer = _opt_str(e, "req_producer", p, "")
		u.req_count = _opt_int(e, "req_count", p, 0)
	var list: Array[Dictionary] = _req_list(e, "effects", p)
	for i: int in list.size():
		var ep: String = "%s.effects[%d]" % [p, i]
		_check_keys(list[i], ["type", "target", "value"], ep)
		var fx: EffectDef = EffectDef.new()
		fx.type = _req_str(list[i], "type", ep)
		fx.target = _opt_str(list[i], "target", ep, "")
		fx.value = _req_num(list[i], "value", ep)
		u.effects.append(fx)
	return u


func _parse_refinement(e: Dictionary, p: String) -> RefinementDef:
	_check_keys(
		e, ["id", "name_key", "desc_key", "cost", "price_per_tree", "req_producer", "req_count"], p
	)
	var r: RefinementDef = RefinementDef.new()
	r.id = _req_id(e, p)
	r.name_key = _req_key(e, "name_key", p)
	r.desc_key = _req_key(e, "desc_key", p)
	r.cost = _req_num(e, "cost", p)
	r.price_per_tree = _req_num(e, "price_per_tree", p)
	r.req_producer = _opt_str(e, "req_producer", p, "")
	r.req_count = _opt_int(e, "req_count", p, 0)
	return r


func _parse_choice(e: Dictionary, p: String) -> ChoiceDef:
	_check_keys(e, ["id", "name_key", "req_producer", "req_count", "options"], p)
	var c: ChoiceDef = ChoiceDef.new()
	c.id = _req_id(e, p)
	c.name_key = _req_key(e, "name_key", p)
	c.req_producer = _opt_str(e, "req_producer", p, "")
	c.req_count = _opt_int(e, "req_count", p, 0)
	var list: Array[Dictionary] = _req_list(e, "options", p)
	for i: int in list.size():
		c.options.append(_parse_upgrade(list[i], "%s.options[%d]" % [p, i], false))
	return c


func _parse_inspector(e: Dictionary, p: String) -> void:
	_check_keys(
		e,
		[
			"name_key",
			"desc_key",
			"req_producer",
			"req_count",
			"interval_min_s",
			"interval_max_s",
			"visible_s",
			"bonus_rate_mult",
			"bonus_duration_s",
		],
		p
	)
	inspector.name_key = _req_key(e, "name_key", p)
	inspector.desc_key = _req_key(e, "desc_key", p)
	inspector.req_producer = _opt_str(e, "req_producer", p, "")
	inspector.req_count = _opt_int(e, "req_count", p, 0)
	inspector.interval_min_s = _req_num(e, "interval_min_s", p)
	inspector.interval_max_s = _req_num(e, "interval_max_s", p)
	inspector.visible_s = _req_num(e, "visible_s", p)
	inspector.bonus_rate_mult = _req_num(e, "bonus_rate_mult", p)
	inspector.bonus_duration_s = _req_num(e, "bonus_duration_s", p)


func _parse_resistance(e: Dictionary, p: String) -> void:
	_check_keys(
		e,
		["req_producer", "req_count", "first_after_s", "interval_min_s", "interval_max_s", "kinds"],
		p
	)
	resistance.req_producer = _opt_str(e, "req_producer", p, "")
	resistance.req_count = _opt_int(e, "req_count", p, 0)
	resistance.first_after_s = _req_num(e, "first_after_s", p)
	resistance.interval_min_s = _req_num(e, "interval_min_s", p)
	resistance.interval_max_s = _req_num(e, "interval_max_s", p)
	var list: Array[Dictionary] = _req_list(e, "kinds", p)
	for i: int in list.size():
		var kp: String = "%s.kinds[%d]" % [p, i]
		var kd: Dictionary = list[i]
		_check_keys(
			kd, ["id", "name_key", "desc_key", "rate_mult", "cost_income_seconds", "min_cost"], kp
		)
		var k: ResistanceKindDef = ResistanceKindDef.new()
		k.id = _req_id(kd, kp)
		k.name_key = _req_key(kd, "name_key", kp)
		k.desc_key = _req_key(kd, "desc_key", kp)
		k.rate_mult = _req_num(kd, "rate_mult", kp)
		k.cost_income_seconds = _req_num(kd, "cost_income_seconds", kp)
		k.min_cost = _opt_num(kd, "min_cost", kp, 0.0)
		resistance.kinds.append(k)


# --- Validierung (Werte und Querverweise) ----------------------------------------


func _validate() -> void:
	_positive(target_trees, "target_trees")
	_at_least(start_capital, 0.0, "start.capital")
	_validate_tools()
	_validate_producers()
	_validate_milestones()
	var ids: Dictionary[String, String] = {}
	for i: int in upgrades.size():
		_validate_upgrade(upgrades[i], "upgrades[%d]" % i, ids)
		_upgrade_idx[upgrades[i].id] = i
	_validate_refinements()
	for i: int in choices.size():
		var c: ChoiceDef = choices[i]
		var p: String = "choices[%d]" % i
		_unique(c.id, p, ids)
		_choice_idx[c.id] = i
		_validate_req(c.req_producer, c.req_count, p)
		if c.options.size() != 2:
			_err(p + ".options", "braucht genau 2 Optionen (hat %d)" % c.options.size())
		for j: int in c.options.size():
			_validate_upgrade(c.options[j], "%s.options[%d]" % [p, j], ids)
	_validate_events()
	_in_range(offline.max_seconds, 0.0, 86400.0, "offline.max_seconds")
	_in_range(offline.efficiency, 0.0, 1.0, "offline.efficiency")
	_validate_landmarks()
	_validate_zoom_stages()


func _validate_tools() -> void:
	if tools.is_empty():
		_err("tools", "mindestens ein Werkzeug nötig")
		return
	var ids: Dictionary[String, String] = {}
	for i: int in tools.size():
		var t: ToolDef = tools[i]
		var p: String = "tools[%d]" % i
		_unique(t.id, p, ids)
		_at_least(t.cost, 0.0, p + ".cost")
		_positive(t.trees_per_click, p + ".trees_per_click")
		if i == 0 and t.cost != 0.0:
			_err(p + ".cost", "das Startwerkzeug muss 0 kosten (ist %s)" % t.cost)
		if i > 0 and t.cost <= tools[i - 1].cost:
			_err(p + ".cost", "Kosten müssen aufsteigen (%s <= %s)" % [t.cost, tools[i - 1].cost])
		if i > 0 and t.trees_per_click <= tools[i - 1].trees_per_click:
			_err(p + ".trees_per_click", "muss stärker sein als das vorige Werkzeug")


func _validate_producers() -> void:
	if producers.is_empty():
		_err("producers", "mindestens ein Produzent nötig")
		return
	for i: int in producers.size():
		var pr: ProducerDef = producers[i]
		var p: String = "producers[%d]" % i
		if _producer_idx.has(pr.id):
			_err(p + ".id", "doppelte ID '%s'" % pr.id)
		_producer_idx[pr.id] = i
		_positive(pr.base_cost, p + ".base_cost")
		if pr.cost_growth <= 1.0 or pr.cost_growth > 10.0:
			_err(p + ".cost_growth", "muss in (1, 10] liegen (ist %s)" % pr.cost_growth)
		_positive(pr.base_rate, p + ".base_rate")
		_positive(pr.price_factor, p + ".price_factor")
	for i: int in producers.size():
		var pr: ProducerDef = producers[i]
		var p: String = "producers[%d]" % i
		if pr.spawns_producer != "":
			if not _producer_idx.has(pr.spawns_producer):
				_err(p + ".spawns.producer", "unbekannter Produzent '%s'" % pr.spawns_producer)
			elif pr.spawns_producer == pr.id:
				_err(p + ".spawns.producer", "darf sich nicht selbst erzeugen")
			else:
				# Die geschlossene Form in simulation.gd kennt nur eine Kettenstufe
				# (konstante Erzeuger -> linear wachsende Ziele).
				var tgt: ProducerDef = get_producer(pr.spawns_producer)
				if tgt.spawns_producer != "" or tgt.replication_doubling_s > 0.0:
					_err(p + ".spawns.producer", "Ziel darf selbst nichts erzeugen/replizieren")
				if pr.replication_doubling_s > 0.0 or _is_spawn_target(pr.id):
					_err(p + ".spawns", "Erzeuger darf nicht replizieren oder erzeugt werden")
			_positive(pr.spawn_rate, p + ".spawns.rate")
		if pr.replication_doubling_s != 0.0 or pr.replication_max_units != 0.0:
			_positive(pr.replication_doubling_s, p + ".replication.doubling_s")
			_at_least(pr.replication_max_units, 1.0, p + ".replication.max_units")


func _validate_milestones() -> void:
	for i: int in milestones.size():
		var m: MilestoneDef = milestones[i]
		var p: String = "milestones[%d]" % i
		if m.count < 1:
			_err(p + ".count", "muss >= 1 sein (ist %d)" % m.count)
		if i > 0 and m.count <= milestones[i - 1].count:
			_err(p + ".count", "Anzahlen müssen aufsteigen")
		_at_least(m.mult, 1.0, p + ".mult")


func _validate_upgrade(u: UpgradeDef, p: String, ids: Dictionary[String, String]) -> void:
	_unique(u.id, p, ids)
	_at_least(u.cost, 0.0, p + ".cost")
	_validate_req(u.req_producer, u.req_count, p)
	if u.effects.is_empty():
		_err(p + ".effects", "mindestens ein Effekt nötig")
	for j: int in u.effects.size():
		var fx: EffectDef = u.effects[j]
		var ep: String = "%s.effects[%d]" % [p, j]
		if fx.type in TARGETED_EFFECTS:
			var tp: ProducerDef = get_producer(fx.target)
			if tp == null:
				_err(ep + ".target", "unbekannter Produzent '%s'" % fx.target)
			elif fx.type == EFFECT_SPAWN_MULT and tp.spawns_producer == "":
				_err(ep + ".target", "'%s' erzeugt keine Einheiten" % fx.target)
		elif fx.type in GLOBAL_EFFECTS:
			if fx.target != "":
				_err(ep + ".target", "Effekt '%s' hat kein Ziel" % fx.type)
		else:
			_err(ep + ".type", "unbekannter Effekt-Typ '%s'" % fx.type)
		if fx.type == EFFECT_CLICK_RATE_PCT:
			_in_range(fx.value, 0.0, 10.0, ep + ".value")
		else:
			_positive(fx.value, ep + ".value")


func _validate_refinements() -> void:
	if refinements.is_empty():
		_err("refinements", "mindestens eine Stufe nötig")
		return
	var ids: Dictionary[String, String] = {}
	for i: int in refinements.size():
		var r: RefinementDef = refinements[i]
		var p: String = "refinements[%d]" % i
		_unique(r.id, p, ids)
		_at_least(r.cost, 0.0, p + ".cost")
		_positive(r.price_per_tree, p + ".price_per_tree")
		_validate_req(r.req_producer, r.req_count, p)
		if i == 0 and (r.cost != 0.0 or r.req_producer != ""):
			_err(p, "die Startstufe muss 0 kosten und ohne Voraussetzung sein")
		if i > 0 and r.price_per_tree <= refinements[i - 1].price_per_tree:
			_err(p + ".price_per_tree", "Preise müssen aufsteigen")


func _validate_events() -> void:
	var ip: String = "events.inspector"
	_validate_req(inspector.req_producer, inspector.req_count, ip)
	_positive(inspector.interval_min_s, ip + ".interval_min_s")
	if inspector.interval_max_s < inspector.interval_min_s:
		_err(ip + ".interval_max_s", "muss >= interval_min_s sein")
	_positive(inspector.visible_s, ip + ".visible_s")
	_at_least(inspector.bonus_rate_mult, 1.0, ip + ".bonus_rate_mult")
	_positive(inspector.bonus_duration_s, ip + ".bonus_duration_s")
	var rp: String = "events.resistance"
	_validate_req(resistance.req_producer, resistance.req_count, rp)
	_at_least(resistance.first_after_s, 0.0, rp + ".first_after_s")
	_positive(resistance.interval_min_s, rp + ".interval_min_s")
	if resistance.interval_max_s < resistance.interval_min_s:
		_err(rp + ".interval_max_s", "muss >= interval_min_s sein")
	if resistance.kinds.is_empty():
		_err(rp + ".kinds", "mindestens eine Widerstandsart nötig")
	var ids: Dictionary[String, String] = {}
	for i: int in resistance.kinds.size():
		var k: ResistanceKindDef = resistance.kinds[i]
		var kp: String = "%s.kinds[%d]" % [rp, i]
		_unique(k.id, kp, ids)
		if k.rate_mult <= 0.0 or k.rate_mult > 1.0:
			_err(kp + ".rate_mult", "muss in (0, 1] liegen (ist %s)" % k.rate_mult)
		_at_least(k.cost_income_seconds, 0.0, kp + ".cost_income_seconds")
		_at_least(k.min_cost, 0.0, kp + ".min_cost")


func _validate_landmarks() -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in landmarks.size():
		var l: LandmarkDef = landmarks[i]
		var p: String = "landmarks[%d]" % i
		_unique(l.id, p, ids)
		_positive(l.trees, p + ".trees")
		if l.trees > target_trees:
			_err(p + ".trees", "liegt über target_trees (%s > %s)" % [l.trees, target_trees])
		if i > 0 and l.trees <= landmarks[i - 1].trees:
			_err(p + ".trees", "Schwellen müssen aufsteigen")


func _validate_zoom_stages() -> void:
	if zoom_stages.is_empty():
		_err("zoom_stages", "mindestens eine Stufe nötig")
		return
	var ids: Dictionary[String, String] = {}
	for i: int in zoom_stages.size():
		var z: ZoomStageDef = zoom_stages[i]
		var p: String = "zoom_stages[%d]" % i
		_unique(z.id, p, ids)
		_positive(z.trees, p + ".trees")
		if i > 0 and z.trees <= zoom_stages[i - 1].trees:
			_err(p + ".trees", "Grenzen müssen aufsteigen")
	var last: float = zoom_stages[zoom_stages.size() - 1].trees
	if last != target_trees:
		_err(
			"zoom_stages[%d].trees" % (zoom_stages.size() - 1),
			"letzte Grenze muss target_trees sein (%s != %s)" % [last, target_trees]
		)


func _is_spawn_target(id: String) -> bool:
	for pr: ProducerDef in producers:
		if pr.spawns_producer == id:
			return true
	return false


func _validate_req(req_producer: String, req_count: int, p: String) -> void:
	if req_producer == "":
		if req_count != 0:
			_err(p + ".req_count", "ohne req_producer muss req_count 0 sein")
		return
	if not _producer_idx.has(req_producer):
		_err(p + ".req_producer", "unbekannter Produzent '%s'" % req_producer)
	if req_count < 0:
		_err(p + ".req_count", "muss >= 0 sein (ist %d)" % req_count)


func _unique(id: String, p: String, ids: Dictionary[String, String]) -> void:
	if ids.has(id):
		_err(p + ".id", "doppelte ID '%s' (schon in %s)" % [id, ids[id]])
	else:
		ids[id] = p


func _positive(v: float, p: String) -> void:
	if not v > 0.0:
		_err(p, "muss > 0 sein (ist %s)" % v)


func _at_least(v: float, lo: float, p: String) -> void:
	if not v >= lo:
		_err(p, "muss >= %s sein (ist %s)" % [lo, v])


func _in_range(v: float, lo: float, hi: float, p: String) -> void:
	if not (v >= lo and v <= hi):
		_err(p, "muss in [%s, %s] liegen (ist %s)" % [lo, hi, v])


# --- Feld-Leser ------------------------------------------------------------------


func _err(p: String, msg: String) -> void:
	errors.append("%s: %s" % [p, msg])


func _path(p: String, key: String) -> String:
	return key if p == "" else "%s.%s" % [p, key]


func _check_keys(d: Dictionary, allowed: PackedStringArray, p: String) -> void:
	for k: Variant in d.keys():
		var ks: String = str(k)
		if ks.begins_with("_"):
			continue
		if not (ks in allowed):
			_err(_path(p, ks), "unbekanntes Feld (Tippfehler?)")


func _req(d: Dictionary, key: String, p: String) -> bool:
	if not d.has(key):
		_err(_path(p, key), "Pflichtfeld fehlt")
		return false
	return true


func _req_num(d: Dictionary, key: String, p: String) -> float:
	if not _req(d, key, p):
		return 0.0
	return _as_num(d[key], _path(p, key))


func _opt_num(d: Dictionary, key: String, p: String, default: float) -> float:
	return _as_num(d[key], _path(p, key)) if d.has(key) else default


func _as_num(v: Variant, p: String) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		_err(p, "muss eine Zahl sein (ist %s)" % type_string(typeof(v)))
		return 0.0
	var f: float = v
	if not is_finite(f):
		_err(p, "muss endlich sein")
		return 0.0
	return f


func _req_int(d: Dictionary, key: String, p: String) -> int:
	if not _req(d, key, p):
		return 0
	return _as_int(d[key], _path(p, key))


func _opt_int(d: Dictionary, key: String, p: String, default: int) -> int:
	return _as_int(d[key], _path(p, key)) if d.has(key) else default


func _as_int(v: Variant, p: String) -> int:
	var f: float = _as_num(v, p)
	if f != floorf(f) or absf(f) > 1.0e9:
		_err(p, "muss eine ganze Zahl sein (ist %s)" % f)
		return 0
	return int(f)


func _req_str(d: Dictionary, key: String, p: String) -> String:
	if not _req(d, key, p):
		return ""
	return _as_str(d[key], _path(p, key))


func _opt_str(d: Dictionary, key: String, p: String, default: String) -> String:
	return _as_str(d[key], _path(p, key)) if d.has(key) else default


func _as_str(v: Variant, p: String) -> String:
	if typeof(v) != TYPE_STRING:
		_err(p, "muss ein Text sein (ist %s)" % type_string(typeof(v)))
		return ""
	var s: String = v
	return s


func _req_id(d: Dictionary, p: String) -> String:
	var s: String = _req_str(d, "id", p)
	if d.has("id") and typeof(d["id"]) == TYPE_STRING and _id_re.search(s) == null:
		_err(_path(p, "id"), "ungültige ID '%s' (erlaubt: a-z, 0-9, _)" % s)
	return s


func _req_key(d: Dictionary, key: String, p: String) -> String:
	var s: String = _req_str(d, key, p)
	if d.has(key) and typeof(d[key]) == TYPE_STRING and _key_re.search(s) == null:
		_err(_path(p, key), "ungültiger Übersetzungs-Key '%s' (erlaubt: A-Z, 0-9, _)" % s)
	return s


func _opt_bool(d: Dictionary, key: String, p: String, default: bool) -> bool:
	if not d.has(key):
		return default
	if typeof(d[key]) != TYPE_BOOL:
		_err(_path(p, key), "muss true oder false sein")
		return default
	var b: bool = d[key]
	return b


func _req_dict(d: Dictionary, key: String, p: String) -> Dictionary:
	if not _req(d, key, p):
		return {}
	if typeof(d[key]) != TYPE_DICTIONARY:
		_err(_path(p, key), "muss ein Objekt sein")
		return {}
	var sub: Dictionary = d[key]
	return sub


func _req_list(d: Dictionary, key: String, p: String) -> Array[Dictionary]:
	if not _req(d, key, p):
		return []
	return _as_list(d[key], _path(p, key))


func _opt_list(d: Dictionary, key: String, p: String) -> Array[Dictionary]:
	return _as_list(d[key], _path(p, key)) if d.has(key) else []


## Liste von Objekten; Nicht-Objekte werden gemeldet und übersprungen.
func _as_list(v: Variant, p: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if typeof(v) != TYPE_ARRAY:
		_err(p, "muss eine Liste sein")
		return out
	var arr: Array = v
	for i: int in arr.size():
		if typeof(arr[i]) != TYPE_DICTIONARY:
			_err("%s[%d]" % [p, i], "muss ein Objekt sein")
			continue
		var e: Dictionary = arr[i]
		out.append(e)
	return out
