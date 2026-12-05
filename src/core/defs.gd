class_name Defs
extends DefsReader
## Typisierte Spieldaten aus data/balance.json (Plan 3.3) samt Loader und Validator.
##
## Reine Logik ohne Nodes. Fehler werden nicht geworfen, sondern in [member errors]
## gesammelt (mit Pfad, z. B. "producers[2].base_cost: muss > 0 sein (ist -5)").
## Ein Defs-Objekt mit Fehlern darf nicht für das Spiel verwendet werden.

const DEFAULT_PATH: String = "res://data/balance.json"
const SCHEMA_VERSION: int = 1

## Effekt-Typen der Upgrades (dazu die Charakter-Effekte aus [DefsProgress]).
const EFFECT_PRODUCER_MULT: String = "producer_mult"
const EFFECT_PRODUCER_PRICE_MULT: String = "producer_price_mult"
const EFFECT_SPAWN_MULT: String = "spawn_mult"
const EFFECT_GLOBAL_RATE_MULT: String = "global_rate_mult"
const EFFECT_PRICE_MULT: String = "price_mult"
const EFFECT_CLICK_MULT: String = "click_mult"
const EFFECT_EVENT_COST_MULT: String = "event_cost_mult"
## Handholz (M5.7 Teil 2): Trage-Stufe (Wert = Index in `hand_logs.carry`).
const EFFECT_CARRY_STAGE: String = "carry_stage"
## Logistik und Forst (M5.8 B2, [HaulMods]).
const EFFECT_HAULER_MULT: String = "hauler_mult"
## Ladung der Träger je Weg mal Wert (Knoten `carrier_cart`, „Karre für Träger“, B5).
const EFFECT_CARRIER_LOAD_MULT: String = "carrier_load_mult"
const EFFECT_RUSH_AFTER_ADD: String = "rush_after_add"
const EFFECT_PLANT_GROWTH_MULT: String = "plant_growth_mult"
const EFFECT_PLANTATION_PRICE_MULT: String = "plantation_price_mult"
const EFFECT_PLANTATION_AUTO: String = "plantation_auto"
const EFFECT_STUMP_GRINDER: String = "stump_grinder"
const EFFECT_TRADER_MULT: String = "trader_mult"
## Bodenermüdung (FORTSCHRITT 7.5): Faktor auf den Verschleiß je Ernte (Dünger) und
## Wiederherstellung der Bodenqualität in Prozentpunkten je Minute (Bodensanierung).
const EFFECT_SOIL_WEAR_MULT: String = "soil_wear_mult"
const EFFECT_SOIL_RECOVERY: String = "soil_recovery"
## Schaltet das Anheuern von Trägern frei (Knoten `log_pickup`, [SkillHire]).
const EFFECT_HAULER_ACCESS: String = "hauler_access"
## Schaltet das Anheuern von Gärtnern (und des Forst-Personals) frei ([SkillHire]).
const EFFECT_GARDENER_ACCESS: String = "gardener_access"
## Fabrik-Umbau Paket C: zusätzliche Plätze je Produzentenstufe ([DefsSlots]).
const EFFECT_PRODUCER_SLOTS_ADD: String = "producer_slots_add"
## Effekte mit Ziel-Produzent ("target").
const TARGETED_EFFECTS: PackedStringArray = [
	EFFECT_PRODUCER_MULT, EFFECT_PRODUCER_PRICE_MULT, EFFECT_SPAWN_MULT
]
## Effekte ohne Ziel.
const GLOBAL_EFFECTS: PackedStringArray = [
	EFFECT_GLOBAL_RATE_MULT,
	EFFECT_PRICE_MULT,
	EFFECT_CLICK_MULT,
	EFFECT_EVENT_COST_MULT,
	EFFECT_CARRY_STAGE,
	EFFECT_HAULER_ACCESS,
	EFFECT_HAULER_MULT,
	EFFECT_CARRIER_LOAD_MULT,
	EFFECT_RUSH_AFTER_ADD,
	EFFECT_PLANT_GROWTH_MULT,
	EFFECT_PLANTATION_PRICE_MULT,
	EFFECT_PLANTATION_AUTO,
	EFFECT_STUMP_GRINDER,
	EFFECT_TRADER_MULT,
	EFFECT_GARDENER_ACCESS,
	EFFECT_SOIL_WEAR_MULT,
	EFFECT_SOIL_RECOVERY,
	EFFECT_PRODUCER_SLOTS_ADD,
]

var schema_version: int = 0
var target_trees: float = 0.0
var start_capital: float = 0.0
var tools: Array[ToolDef] = []
var producers: Array[ProducerDef] = []
## Plätze je Produzentenstufe (Fabrik-Umbau Paket C, [DefsSlots]).
var producer_slots: DefsSlots.SlotsDef = DefsSlots.SlotsDef.new()
var milestones: Array[MilestoneDef] = []
var upgrades: Array[UpgradeDef] = []
var refinements: Array[RefinementDef] = []
var inspector: InspectorDef = InspectorDef.new()
var resistance: ResistanceDef = ResistanceDef.new()
## Aktives Kettenzug-Finale (optional).
var finale: FinaleDef = FinaleDef.new()
var offline: OfflineDef = OfflineDef.new()
var landmarks: Array[LandmarkDef] = []
## Kennzahlen für Wahrzeichen, Baumarten-Zähler, CO₂ und Quartalsberichte (Plan 2.5).
var reporting: ReportingDef = ReportingDef.new()
## News-Ticker (Plan 2.5).
var ticker: TickerDef = TickerDef.new()
## Quartalsberichte (Plan 2.5).
var quarterly: QuarterlyDef = QuarterlyDef.new()
## Zoomstufen-Grenzen C_s (Plan 3.4), aufsteigend, die letzte ist [member target_trees].
var zoom_stages: Array[ZoomStageDef] = []
## Fuhrpark (M5.5 Teil 3, optional; [DefsVehicles]).
var vehicles: Array[DefsVehicles.VehicleDef] = []
## Kompakte Welt (M5.5b Teil 3, optional; [DefsWorld]).
var world: DefsWorld.WorldDef = DefsWorld.default_world()
## Tageszeit und Wetter (M5.13 Punkt 4, optional; [DefsSky]).
var sky: DefsSky.SkyDef = DefsSky.default_sky()
## Holzwirtschaft (M5.7, optional; [DefsFactory]): Güter, Rezepte, Bauteile, Musterwerke.
var factory: DefsFactory.FactoryDef = DefsFactory.FactoryDef.new()
## Handholz (M5.7 Teil 2, optional; [DefsFactory]): Stämme, Trage, Händler, Abholservice.
var hand_logs: DefsFactory.HandLogsDef = DefsFactory.HandLogsDef.new()
## Werksdaten Schema 3 (M5.9, optional; [DefsFactory3]): Güter, Rezepte, Bauteile, Bänder, Märkte.
var factory3: DefsFactory3.Factory3Def = DefsFactory3.Factory3Def.new()
## Fortschritt (M5.8 Teil B1): Konzernstufen, Charakter, Gym, Händler, Verbrauchsgüter.
var progress: DefsProgress.ProgressDef = DefsProgress.ProgressDef.new()
## Personal und Zuweisung (M6 Teil 3, optional; [DefsStaff]).
var staff: DefsStaff.StaffDef = DefsStaff.StaffDef.new()
var felling: DefsFelling.FellingDef = DefsFelling.FellingDef.new()
## Gegenwind: Störungen durch Natur, Tiere und Proteste (M6 Teil 2, optional; [DefsIncidents]).
var incidents: DefsIncidents.IncidentsDef = DefsIncidents.IncidentsDef.new()

var _producer_idx: Dictionary[String, int] = {}
var _upgrade_idx: Dictionary[String, int] = {}


## Klick-Werkzeug K1–K4.
class ToolDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## h: Weltbäume (Ä) je Treffer (M5.8, `docs/FORTSCHRITT.md` 3.4); Gate = voriges Werkzeug.
	var trees_per_click: float = 0.0
	## Ausdauer je Hieb zu Fuß und Kraft-XP-Faktor je Treffer (M5.8).
	var sp_cost: float = 0.0
	var xp: float = 0.0
	## Ticker-Meldung beim Kauf ("" = keine).
	var ticker_key: String = ""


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


## Kaufbares Upgrade (Knoten des Skilltrees, M5.8: ohne Entweder-oder-Weichen).
class UpgradeDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## Voraussetzung: mindestens req_count gekaufte Einheiten von req_producer (nur Belegschaft
	## und Effizienz) und/oder das Upgrade [member req] desselben Pfads (Vorgänger).
	var req_producer: String = ""
	var req_count: int = 0
	var req: String = ""
	## Pfad im Skilltree ([constant DefsProgress.PATHS]).
	var path: String = DefsProgress.PATH_EFFICIENCY
	## Platzhalter-Knoten ohne Wirkung (nicht kaufbar; Logistik und Forst bis M5.8 Teil B2).
	var placeholder: bool = false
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


## Eine Art von Widerstand (Gerichtsstopp, Blockade, Recherche …).
class ResistanceKindDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	## Beschriftung des Bezahl-Buttons mit %s für den Preis ("" = Standardtext).
	var pay_key: String = ""
	## Ticker-Meldungen beim Beginn und beim Ende (bezahlt oder abgelaufen).
	var ticker_key: String = ""
	var settled_ticker_key: String = ""
	## Eigene Voraussetzung dieser Art (zusätzlich zu der des Abschnitts).
	var req_producer: String = ""
	var req_count: int = 0
	## > 0: erledigt sich nach so vielen Sekunden auch ohne Bezahlung.
	var duration_s: float = 0.0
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


## Ein Band der Wärmelast im Kettenzug-Finale: ab [member min_heat] läuft die Replikation
## [member speed]-mal so schnell.
class FinaleBandDef:
	extends RefCounted
	var min_heat: float = 0.0
	var speed: float = 1.0
	var name_key: String = ""


## Aktives Kettenzug-Finale (Plan 2.6): Klicks heizen die Replikation an, bei 1,0 folgt die
## Kettenriss. [member enabled] = false, wenn balance.json keinen Abschnitt hat.
class FinaleDef:
	extends RefCounted
	var enabled: bool = false
	var heat_per_click: float = 0.0
	var cooling_per_s: float = 1.0
	var shutdown_s: float = 0.0
	## Tempo der Replikation während der Kettenriss (1 = Normalbetrieb, 0 = Stillstand).
	var shutdown_speed: float = 1.0
	var bands: Array[FinaleBandDef] = []
	var start_ticker_key: String = ""
	var shutdown_ticker_key: String = ""


## Offline-Fortschritt (Plan 3.3).
class OfflineDef:
	extends RefCounted
	var max_seconds: float = 7200.0
	var efficiency: float = 0.5


## Wahrzeichen (Plan 2.4): Flächenvergleich mit Erfolg und Ticker-Meldung.
class LandmarkDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	## Titel des Erfolgs, der beim Erreichen freigeschaltet wird ("" = keiner).
	var achievement_key: String = ""
	## Ticker-Meldung beim Erreichen ("" = keine).
	var ticker_key: String = ""
	var trees: float = 0.0


## Text, der von Produzentenstufe [member tier_min] bis [member tier_max] gilt
## (0 = nur Werkzeug, n = Produzent n ist der höchste gekaufte).
class TierTextDef:
	extends RefCounted
	var key: String = ""
	var tier_min: int = 0
	var tier_max: int = 0

	## true, wenn der Text in Stufe [param tier] gilt.
	func covers(tier: int) -> bool:
		return tier >= tier_min and tier <= tier_max


## Ticker-Meldung beim Überschreiten einer Anzahl (z. B. eingestellter Baumarten).
class CountNoticeDef:
	extends RefCounted
	var count: int = 0
	var key: String = ""


## Ticker-Meldung beim ersten Überschreiten einer Rodungsrate (Bäume pro Sekunde).
class RateNoticeDef:
	extends RefCounted
	var trees_per_s: float = 0.0
	var key: String = ""


## Kennzahlen (Plan 2.5): Fläche, CO₂, Baumarten-Zähler.
class ReportingDef:
	extends RefCounted
	## Bäume je km² (Plan 1.3) für die Flächenangabe.
	var trees_per_km2: float = 70000.0
	## Freigesetztes CO₂ in Tonnen je Baum.
	var co2_t_per_tree: float = 1.1
	## Baumarten im Amazonas (Plan 1.3).
	var species_total: int = 16000
	## Exponent z im Arten-Flächen-Modell: eingestellt = total × Anteil^z.
	var species_loss_exponent: float = 0.5
	## Ticker-Meldungen bei 1, 10, 100 … eingestellten Arten (aufsteigend).
	var species_notices: Array[CountNoticeDef] = []
	## Meldungen beim ersten Überschreiten einer Rodungsrate (Plan 1.3), aufsteigend.
	var rate_notices: Array[RateNoticeDef] = []


## News-Ticker (Plan 2.5).
class TickerDef:
	extends RefCounted
	## So viele zuletzt gezeigte Meldungen werden nicht wiederholt (sofern Auswahl bleibt).
	var recent_memory: int = 10
	var messages: Array[TierTextDef] = []


## Schlagzeile eines Quartalsberichts für eine Lage ([member kind]).
class HeadlineDef:
	extends RefCounted
	var key: String = ""
	## "first", "record", "growth" oder "flat".
	var kind: String = ""


## Quartalsberichte (Plan 2.5).
class QuarterlyDef:
	extends RefCounted
	const KINDS: PackedStringArray = ["first", "record", "growth", "flat"]
	## Abstand in Sekunden live gespielter Zeit (0 = keine Berichte).
	var interval_s: float = 0.0
	## Ticker-Meldung bei Veröffentlichung eines Berichts ("" = keine).
	var ticker_key: String = ""
	var headlines: Array[HeadlineDef] = []
	var notes: Array[TierTextDef] = []
	var outlooks: Array[TierTextDef] = []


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


## Upgrade zur ID oder null.
func get_upgrade(id: String) -> UpgradeDef:
	var i: int = _upgrade_idx.get(id, -1)
	return upgrades[i] if i >= 0 else null


## Fahrzeug zur ID oder null.
func get_vehicle(id: String) -> DefsVehicles.VehicleDef:
	for v: DefsVehicles.VehicleDef in vehicles:
		if v.id == id:
			return v
	return null


## Widerstandsart zur ID oder null.
func get_resistance_kind(id: String) -> ResistanceKindDef:
	for k: ResistanceKindDef in resistance.kinds:
		if k.id == id:
			return k
	return null


## Alle in den Daten referenzierten Übersetzungs-Keys (für den Key-Test).
func referenced_keys() -> PackedStringArray:
	return DefsKeys.collect(self)


# --- Parsen (Typprüfung pro Feld) -----------------------------------------------


func _parse(data: Dictionary) -> void:
	var top: PackedStringArray = DefsProgress.TOP_KEYS.duplicate()
	(
		top
		. append_array(
			[
				"schema_version",
				"target_trees",
				"start",
				"tools",
				"producers",
				"producer_slots",
				"milestones",
				"upgrades",
				"refinements",
				"events",
				"finale",
				"offline",
				"landmarks",
				"zoom_stages",
				"reporting",
				"ticker",
				"quarterly",
				"vehicles",
				"world",
				"sky",
				"items",
				"recipes",
				"machines",
				"power_plants",
				"factory",
				"factory3",
				"hand_logs",
				"staff",
				"felling",
				"incidents",
			]
		)
	)
	_check_keys(data, top, "")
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
	DefsEvents.parse_events(self, _req_dict(data, "events", ""))
	if data.has("finale"):
		DefsEvents.parse_finale(self, _req_dict(data, "finale", ""), "finale")
	var off: Dictionary = _req_dict(data, "offline", "")
	_check_keys(off, ["max_seconds", "efficiency"], "offline")
	offline.max_seconds = _req_num(off, "max_seconds", "offline")
	offline.efficiency = _req_num(off, "efficiency", "offline")
	for e: Dictionary in _opt_list(data, "landmarks", ""):
		var lp: String = "landmarks[%d]" % landmarks.size()
		_check_keys(e, ["id", "name_key", "achievement_key", "ticker_key", "trees"], lp)
		var l: LandmarkDef = LandmarkDef.new()
		l.id = _req_id(e, lp)
		l.name_key = _req_key(e, "name_key", lp)
		l.achievement_key = _opt_key(e, "achievement_key", lp)
		l.ticker_key = _opt_key(e, "ticker_key", lp)
		l.trees = _req_num(e, "trees", lp)
		landmarks.append(l)
	if data.has("reporting"):
		_parse_reporting(_req_dict(data, "reporting", ""), "reporting")
	if data.has("ticker"):
		_parse_ticker(_req_dict(data, "ticker", ""), "ticker")
	if data.has("quarterly"):
		_parse_quarterly(_req_dict(data, "quarterly", ""), "quarterly")
	DefsVehicles.parse(self, _opt_list(data, "vehicles", ""))
	DefsSlots.parse(self, data)
	DefsWorld.parse(self, data)
	DefsSky.parse(self, data)
	DefsFactory.parse(self, data)
	DefsProgress.parse(self, data)
	if data.has("staff"):
		DefsStaff.parse(self, _req_dict(data, "staff", ""), staff)
	DefsFelling.parse(self, data, felling)
	if data.has("incidents"):
		DefsIncidents.parse(self, _req_dict(data, "incidents", ""), incidents)
	for e: Dictionary in _req_list(data, "zoom_stages", ""):
		var zp: String = "zoom_stages[%d]" % zoom_stages.size()
		_check_keys(e, ["id", "trees"], zp)
		var z: ZoomStageDef = ZoomStageDef.new()
		z.id = _req_id(e, zp)
		z.trees = _req_num(e, "trees", zp)
		zoom_stages.append(z)


func _parse_reporting(e: Dictionary, p: String) -> void:
	_check_keys(
		e,
		[
			"trees_per_km2",
			"co2_t_per_tree",
			"species_total",
			"species_loss_exponent",
			"species_notices",
			"rate_notices",
		],
		p
	)
	reporting.trees_per_km2 = _opt_num(e, "trees_per_km2", p, reporting.trees_per_km2)
	reporting.co2_t_per_tree = _opt_num(e, "co2_t_per_tree", p, reporting.co2_t_per_tree)
	reporting.species_total = _opt_int(e, "species_total", p, reporting.species_total)
	reporting.species_loss_exponent = _opt_num(
		e, "species_loss_exponent", p, reporting.species_loss_exponent
	)
	for n: Dictionary in _opt_list(e, "species_notices", p):
		var np: String = "%s.species_notices[%d]" % [p, reporting.species_notices.size()]
		_check_keys(n, ["count", "key"], np)
		var c: CountNoticeDef = CountNoticeDef.new()
		c.count = _req_int(n, "count", np)
		c.key = _req_key(n, "key", np)
		reporting.species_notices.append(c)
	for n: Dictionary in _opt_list(e, "rate_notices", p):
		var rp: String = "%s.rate_notices[%d]" % [p, reporting.rate_notices.size()]
		_check_keys(n, ["trees_per_s", "key"], rp)
		var rn: RateNoticeDef = RateNoticeDef.new()
		rn.trees_per_s = _req_num(n, "trees_per_s", rp)
		rn.key = _req_key(n, "key", rp)
		reporting.rate_notices.append(rn)


func _parse_ticker(e: Dictionary, p: String) -> void:
	_check_keys(e, ["recent_memory", "messages"], p)
	ticker.recent_memory = _opt_int(e, "recent_memory", p, ticker.recent_memory)
	ticker.messages = _parse_tier_texts(e, "messages", p)


func _parse_quarterly(e: Dictionary, p: String) -> void:
	_check_keys(e, ["interval_s", "ticker_key", "headlines", "notes", "outlooks"], p)
	quarterly.interval_s = _opt_num(e, "interval_s", p, 0.0)
	quarterly.ticker_key = _opt_key(e, "ticker_key", p)
	for h: Dictionary in _opt_list(e, "headlines", p):
		var hp: String = "%s.headlines[%d]" % [p, quarterly.headlines.size()]
		_check_keys(h, ["key", "kind"], hp)
		var hd: HeadlineDef = HeadlineDef.new()
		hd.key = _req_key(h, "key", hp)
		hd.kind = _req_str(h, "kind", hp)
		quarterly.headlines.append(hd)
	quarterly.notes = _parse_tier_texts(e, "notes", p)
	quarterly.outlooks = _parse_tier_texts(e, "outlooks", p)


func _parse_tier_texts(e: Dictionary, key: String, p: String) -> Array[TierTextDef]:
	var out: Array[TierTextDef] = []
	for t: Dictionary in _opt_list(e, key, p):
		var tp: String = "%s.%s[%d]" % [p, key, out.size()]
		_check_keys(t, ["key", "tier_min", "tier_max"], tp)
		var td: TierTextDef = TierTextDef.new()
		td.key = _req_key(t, "key", tp)
		td.tier_min = _req_int(t, "tier_min", tp)
		td.tier_max = _req_int(t, "tier_max", tp)
		out.append(td)
	return out


func _parse_tool(e: Dictionary, p: String) -> ToolDef:
	_check_keys(
		e,
		["id", "name_key", "desc_key", "cost", "trees_per_click", "sp_cost", "xp", "ticker_key"],
		p
	)
	var t: ToolDef = ToolDef.new()
	t.id = _req_id(e, p)
	t.name_key = _req_key(e, "name_key", p)
	t.desc_key = _req_key(e, "desc_key", p)
	t.cost = _req_num(e, "cost", p)
	t.trees_per_click = _req_num(e, "trees_per_click", p)
	t.sp_cost = _opt_num(e, "sp_cost", p, 0.0)
	t.xp = _opt_num(e, "xp", p, 0.0)
	t.ticker_key = _opt_key(e, "ticker_key", p)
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


func _parse_upgrade(e: Dictionary, p: String) -> UpgradeDef:
	_check_keys(
		e,
		[
			"id",
			"name_key",
			"desc_key",
			"cost",
			"effects",
			"req_producer",
			"req_count",
			"req",
			"path",
			"placeholder"
		],
		p
	)
	var u: UpgradeDef = UpgradeDef.new()
	u.id = _req_id(e, p)
	u.name_key = _req_key(e, "name_key", p)
	u.desc_key = _req_key(e, "desc_key", p)
	u.cost = _req_num(e, "cost", p)
	u.req_producer = _opt_str(e, "req_producer", p, "")
	u.req_count = _opt_int(e, "req_count", p, 0)
	u.req = _opt_str(e, "req", p, "")
	u.path = _opt_str(e, "path", p, DefsProgress.PATH_EFFICIENCY)
	u.placeholder = _opt_bool(e, "placeholder", p, false)
	u.effects = _parse_effects(e, p)
	return u


## Effektliste `effects` eines Eintrags (Upgrades, Ausrüstung, Buffs).
func _parse_effects(e: Dictionary, p: String) -> Array[EffectDef]:
	var out: Array[EffectDef] = []
	var list: Array[Dictionary] = _req_list(e, "effects", p)
	for i: int in list.size():
		var ep: String = "%s.effects[%d]" % [p, i]
		_check_keys(list[i], ["type", "target", "value"], ep)
		var fx: EffectDef = EffectDef.new()
		fx.type = _req_str(list[i], "type", ep)
		fx.target = _opt_str(list[i], "target", ep, "")
		fx.value = _req_num(list[i], "value", ep)
		out.append(fx)
	return out


func _parse_refinement(e: Dictionary, p: String) -> RefinementDef:
	_check_keys(e, ["id", "name_key", "desc_key", "cost", "price_per_tree"], p)
	var r: RefinementDef = RefinementDef.new()
	r.id = _req_id(e, p)
	r.name_key = _req_key(e, "name_key", p)
	r.desc_key = _req_key(e, "desc_key", p)
	r.cost = _req_num(e, "cost", p)
	r.price_per_tree = _req_num(e, "price_per_tree", p)
	return r


# --- Validierung (Werte und Querverweise) ----------------------------------------


func _validate() -> void:
	_positive(target_trees, "target_trees")
	_at_least(start_capital, 0.0, "start.capital")
	_validate_producers()
	_validate_tools()
	_validate_milestones()
	var ids: Dictionary[String, String] = {}
	for i: int in upgrades.size():
		_validate_upgrade(upgrades[i], "upgrades[%d]" % i, ids)
		_upgrade_idx[upgrades[i].id] = i
	DefsProgress.validate_upgrade_paths(self)
	_validate_refinements()
	DefsEvents.validate(self)
	_in_range(offline.max_seconds, 0.0, 86400.0, "offline.max_seconds")
	_in_range(offline.efficiency, 0.0, 1.0, "offline.efficiency")
	_validate_landmarks()
	DefsZoom.validate(self)
	_validate_reporting()
	_validate_ticker()
	_validate_quarterly()
	DefsVehicles.validate(self)
	DefsSlots.validate(self)
	DefsWorld.validate(self)
	DefsSky.validate(self)
	DefsFactory.validate(self)
	DefsProgress.validate(self)
	DefsStaff.validate(self, staff)
	DefsFelling.validate(self, felling)
	DefsIncidents.validate(self, incidents)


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
		_at_least(t.sp_cost, 0.0, p + ".sp_cost")
		_at_least(t.xp, 0.0, p + ".xp")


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
	for j: int in u.effects.size():
		var fx: EffectDef = u.effects[j]
		var ep: String = "%s.effects[%d]" % [p, j]
		if fx.type in TARGETED_EFFECTS:
			var tp: ProducerDef = get_producer(fx.target)
			if tp == null:
				_err(ep + ".target", "unbekannter Produzent '%s'" % fx.target)
			elif fx.type == EFFECT_SPAWN_MULT and tp.spawns_producer == "":
				_err(ep + ".target", "'%s' erzeugt keine Einheiten" % fx.target)
		elif fx.type == DefsProgress.FX_FACTORY_UNLOCK:
			pass
		elif fx.type in GLOBAL_EFFECTS or fx.type in DefsProgress.CHAR_EFFECTS:
			if fx.target != "":
				_err(ep + ".target", "Effekt '%s' hat kein Ziel" % fx.type)
		else:
			_err(ep + ".type", "unbekannter Effekt-Typ '%s'" % fx.type)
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
		if i == 0 and r.cost != 0.0:
			_err(p, "die Startstufe muss 0 kosten")
		if i > 0 and r.price_per_tree <= refinements[i - 1].price_per_tree:
			_err(p + ".price_per_tree", "Preise müssen aufsteigen")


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


func _validate_reporting() -> void:
	var p: String = "reporting"
	_positive(reporting.trees_per_km2, p + ".trees_per_km2")
	_at_least(reporting.co2_t_per_tree, 0.0, p + ".co2_t_per_tree")
	if reporting.species_total <= 0:
		_err(p + ".species_total", "muss > 0 sein (ist %d)" % reporting.species_total)
	_positive(reporting.species_loss_exponent, p + ".species_loss_exponent")
	for i: int in reporting.species_notices.size():
		var n: CountNoticeDef = reporting.species_notices[i]
		var np: String = "%s.species_notices[%d].count" % [p, i]
		if n.count <= 0 or n.count > reporting.species_total:
			_err(np, "muss in [1, species_total] liegen (ist %d)" % n.count)
		if i > 0 and n.count <= reporting.species_notices[i - 1].count:
			_err(np, "Anzahlen müssen aufsteigen")
	for i: int in reporting.rate_notices.size():
		var rn: RateNoticeDef = reporting.rate_notices[i]
		var rp: String = "%s.rate_notices[%d].trees_per_s" % [p, i]
		_positive(rn.trees_per_s, rp)
		if i > 0 and rn.trees_per_s <= reporting.rate_notices[i - 1].trees_per_s:
			_err(rp, "Raten müssen aufsteigen")


func _validate_ticker() -> void:
	if ticker.recent_memory < 0:
		_err("ticker.recent_memory", "muss >= 0 sein (ist %d)" % ticker.recent_memory)
	_validate_tier_texts(ticker.messages, "ticker.messages")


func _validate_quarterly() -> void:
	var p: String = "quarterly"
	_at_least(quarterly.interval_s, 0.0, p + ".interval_s")
	for i: int in quarterly.headlines.size():
		var h: HeadlineDef = quarterly.headlines[i]
		if not (h.kind in QuarterlyDef.KINDS):
			_err(
				"%s.headlines[%d].kind" % [p, i],
				"unbekannte Lage '%s' (erlaubt: %s)" % [h.kind, ", ".join(QuarterlyDef.KINDS)]
			)
	_validate_tier_texts(quarterly.notes, p + ".notes")
	_validate_tier_texts(quarterly.outlooks, p + ".outlooks")
	if quarterly.interval_s <= 0.0:
		return
	# Mit Berichten braucht jede Lage eine Schlagzeile und jede Stufe einen Ausblick.
	for kind: String in QuarterlyDef.KINDS:
		var found: bool = false
		for h: HeadlineDef in quarterly.headlines:
			found = found or h.kind == kind
		if not found:
			_err(p + ".headlines", "keine Schlagzeile für die Lage '%s'" % kind)
	for tier: int in producers.size() + 1:
		var covered: bool = false
		for t: TierTextDef in quarterly.outlooks:
			covered = covered or t.covers(tier)
		if not covered:
			_err(p + ".outlooks", "kein Ausblick für Stufe %d" % tier)


func _validate_tier_texts(list: Array[TierTextDef], p: String) -> void:
	var max_tier: int = producers.size()
	for i: int in list.size():
		var t: TierTextDef = list[i]
		var tp: String = "%s[%d]" % [p, i]
		if t.tier_min < 0 or t.tier_min > max_tier:
			_err(tp + ".tier_min", "muss in [0, %d] liegen (ist %d)" % [max_tier, t.tier_min])
		if t.tier_max < t.tier_min or t.tier_max > max_tier:
			_err(
				tp + ".tier_max", "muss in [tier_min, %d] liegen (ist %d)" % [max_tier, t.tier_max]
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
