class_name DefsProgress
extends RefCounted
## Parsen und Prüfen der Fortschritts-Abschnitte von balance.json (M5.8 Teil B1,
## `docs/FORTSCHRITT.md` 2, 3, 5, 11): Konzernstufen (nur Titel), Eigenleistung (`hand`),
## Charakter, Gym, Händler-Ausrüstung (`shop`), Buffs und Verbrauchsgüter. Ausgelagert wie
## [DefsVehicles], weil gdlint höchstens 1.000 Zeilen je Datei erlaubt. Reine Logik ohne Nodes.

## Pfade des Skilltrees (FORTSCHRITT 4.1). Voraussetzungen (`req`) zeigen nur in den eigenen
## Pfad; eine Produzenten-Voraussetzung gibt es nur in Belegschaft und Effizienz (G12).
const PATH_WORKFORCE: String = "workforce"
const PATH_EFFICIENCY: String = "efficiency"
const PATH_LOGISTICS: String = "logistics"
const PATH_FORESTRY: String = "forestry"
const PATH_FACTORY: String = "factory"
const PATH_CHARACTER: String = "character"
const PATHS: PackedStringArray = [
	PATH_WORKFORCE, PATH_EFFICIENCY, PATH_LOGISTICS, PATH_FORESTRY, PATH_FACTORY, PATH_CHARACTER
]
## Pfade, in denen eine Produzenten-Voraussetzung erlaubt ist (der Rang wirkt auf ihn).
const PRODUCER_REQ_PATHS: PackedStringArray = [PATH_WORKFORCE, PATH_EFFICIENCY]

## Charakter-Effekte (Upgrades, Ausrüstung, Buffs). Faktoren gleichen Typs addieren sich:
## 1 + Σ Stapel · (Wert − 1); [constant ADDITIVE] (Zuschläge und Schalter) addieren den Wert.
const FX_HIT_MULT: String = "hit_mult"
const FX_HIT_MULT_FOOT: String = "hit_mult_foot"
const FX_VEHICLE_HIT_MULT: String = "vehicle_hit_mult"
const FX_REGEN_MULT: String = "regen_mult"
const FX_SP_MAX_MULT: String = "sp_max_mult"
const FX_CADENCE_MULT: String = "cadence_mult"
const FX_SPRINT_COST_MULT: String = "sprint_cost_mult"
const FX_MOVE_MULT: String = "move_mult"
const FX_CARRY_ADD: String = "carry_add"
const FX_CARRY_COST_MULT: String = "carry_cost_mult"
const FX_SP_COST_MULT: String = "sp_cost_mult"
const FX_XP_MULT: String = "xp_mult"
const FX_GYM_XP_MULT: String = "gym_xp_mult"
const FX_LEVEL_CAP_ADD: String = "level_cap_add"
const FX_VEHICLE_SPEED_MULT: String = "vehicle_speed_mult"
const FX_NO_VEHICLE: String = "no_vehicle"
## Schalter (Wert 1): Gym nutzbar, Pflanzen von Hand, Pflanztasche (Pflanzen kommt mit B2).
const FX_GYM_ACCESS: String = "gym_access"
const FX_PLANT_ACCESS: String = "plant_access"
const FX_PLANT_BAG: String = "plant_bag"
## Charakter-Skill „Automatisch aufheben“, Bestell-Hotline und Mobiler Verkaufsstand (M5.10 B3).
const FX_AUTO_PICKUP: String = "auto_pickup"
const FX_SHOP_HOTLINE: String = "shop_hotline"
const FX_MOBILE_STAND: String = "mobile_stand"
## Fabrik-Pfad (M5.9 Teil 3): schaltet den Knoten `target` aus `factory3.unlocks` frei (Wert 1).
const FX_FACTORY_UNLOCK: String = "factory_unlock"
const CHAR_EFFECTS: PackedStringArray = [
	FX_HIT_MULT,
	FX_HIT_MULT_FOOT,
	FX_VEHICLE_HIT_MULT,
	FX_REGEN_MULT,
	FX_SP_MAX_MULT,
	FX_CADENCE_MULT,
	FX_SPRINT_COST_MULT,
	FX_MOVE_MULT,
	FX_CARRY_ADD,
	FX_CARRY_COST_MULT,
	FX_SP_COST_MULT,
	FX_XP_MULT,
	FX_GYM_XP_MULT,
	FX_LEVEL_CAP_ADD,
	FX_VEHICLE_SPEED_MULT,
	FX_NO_VEHICLE,
	FX_GYM_ACCESS,
	FX_PLANT_ACCESS,
	FX_PLANT_BAG,
	FX_AUTO_PICKUP,
	FX_SHOP_HOTLINE,
	FX_MOBILE_STAND,
]
const ADDITIVE: PackedStringArray = [
	FX_CARRY_ADD,
	FX_LEVEL_CAP_ADD,
	FX_NO_VEHICLE,
	FX_GYM_ACCESS,
	FX_PLANT_ACCESS,
	FX_PLANT_BAG,
	FX_AUTO_PICKUP,
	FX_SHOP_HOTLINE,
	FX_MOBILE_STAND,
]
## Shop-Kategorien (Reiter des Händlers, FORTSCHRITT 5.1).
const CAT_TOOL: String = "tool"
const CAT_GEAR: String = "gear"
const CAT_VEHICLE: String = "vehicle"
const CAT_CONSUMABLE: String = "consumable"
const CATEGORIES: PackedStringArray = [CAT_TOOL, CAT_GEAR, CAT_VEHICLE, CAT_CONSUMABLE]
const SCOPE_COMPANY: String = "company"
const SCOPE_PLAYER: String = "player"
## Werte des Charakters (Index in XP-Listen).
const STAT_STR: int = 0
const STAT_STA: int = 1
const STAT_SPD: int = 2
const STAT_COUNT: int = 3
const TOP_KEYS: PackedStringArray = [
	"company_ranks",
	"hand",
	"character",
	"gym",
	"gym_game",
	"shop",
	"buffs",
	"consumables",
	"consumable_price_index",
	"haulers",
	"forestry",
	"shop_access",
	"endless",
]


## Konzernstufe (Titel aus dem Lebensumsatz, nirgends ein Gate).
class RankDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var turnover: float = 0.0
	var outfit: String = ""
	var ticker_key: String = ""


## Charakter-Konstanten (FORTSCHRITT 3.1–3.3).
class CharacterDef:
	extends RefCounted
	var level_cap: int = 25
	var cap_max: int = 40
	var xp_base: float = 40.0
	var xp_growth: float = 1.15
	var gym_plateau_level: int = 25
	var gym_plateau_mult: float = 0.5
	var hit_per_level: float = 0.05
	var sp_base: float = 100.0
	var sp_per_level: float = 8.0
	var regen_base: float = 10.0
	var regen_per_level: float = 0.5
	var regen_delay_s: float = 1.0
	var walk_regen: float = 0.4
	var move_per_level: float = 0.012
	var cadence_base: float = 4.0
	var cadence_per_level: float = 0.01
	var sprint_cost_per_level: float = 0.01
	var sprint_sp_s: float = 10.0
	var carry_sp_s: float = 0.3
	var cart_sp_s: float = 0.1
	var plant_sp: float = 2.0
	var exhausted_until: float = 0.3
	var exhausted_cadence: float = 0.35
	var exhausted_walk: float = 0.8
	var xp_per_hit: float = 1.0
	var xp_per_sp: float = 0.1
	var xp_per_sprint_m: float = 0.12
	var xp_per_carry_m: float = 0.05
	var xp_per_plant: float = 1.0


## Gym-Gerät: XP/s je Wert (Kraft, Ausdauer, Tempo) und SP-Verbrauch.
class GymDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var model: String = ""
	var xp: PackedFloat64Array = [0.0, 0.0, 0.0]
	var sp_s: float = 0.0
	var game: String = "timing"


## Ausrüstung beim Händler (Gate: Vorgänger [member req] + Preis).
class ShopItemDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## ID eines Shop-Artikels, Werkzeugs oder Fahrzeugs ("" = keiner).
	var req: String = ""
	var scope: String = SCOPE_COMPANY
	var effects: Array[Defs.EffectDef] = []


## Zeitlich begrenzte Wirkung (Verbrauchsgüter und ihre Nebenwirkungen).
class BuffDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var max_stacks: int = 1
	var effects: Array[Defs.EffectDef] = []


## Verweis eines Verbrauchsguts auf einen Buff (Dauer, Verzögerung).
class BuffRef:
	extends RefCounted
	var buff: String = ""
	var duration_s: float = 0.0
	var delay_s: float = 0.0


## Nebenwirkung ab der n-ten Einnahme in einem Zeitfenster.
class StackRule:
	extends RefCounted
	var count: int = 0
	var window_s: float = 0.0
	var buff: String = ""
	var duration_s: float = 0.0


## Verbrauchsgut (Preis × Preisindex^Stufe).
class ConsumableDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var max_inv: int = 0
	var instant_sp: float = 0.0
	## Nur im Stehen (zu Fuß, kein Gerät): Zigarette.
	var stand_only: bool = false
	var buffs: Array[BuffRef] = []
	var stack_rules: Array[StackRule] = []
	## Gebinde: Kauf legt [member bundle_count] Stück von [member bundle_item] ins Inventar.
	var bundle_item: String = ""
	var bundle_count: int = 0

	## Einnehmbar (Befehl `consume`): hat Wirkung. Der Setzling wird gepflanzt, nicht eingenommen.
	func usable() -> bool:
		return bundle_item == "" and (instant_sp > 0.0 or not buffs.is_empty())


## Eine Abholer-Art (Träger, Rückezug, Lkw; FORTSCHRITT 6.1/6.2).
class HaulerKind:
	extends RefCounted
	var id: String = ""
	## Stämme je Fahrt.
	var load_st: float = 1.0
	## Fahrgeschwindigkeit (m/s), hin wie zurück.
	var speed_mps: float = 1.3
	## Auf- und Abladen je Fahrt (s).
	var handle_s: float = 6.0
	var cost: float = 0.0
	var growth: float = 1.0
	var max_count: int = 0
	## Vorgänger derselben Reihe ("" = keiner).
	var req: String = ""

	## Zeit je befördertem Stamm (s) bei Entfernung [param d_m] (m): `(2 d / v + handle) / load`.
	func log_time(d_m: float, load_mult: float = 1.0) -> float:
		return (2.0 * maxf(d_m, 0.0) / speed_mps + handle_s) / (load_st * load_mult)

	## Ladung je Weg mit dem Träger-Faktor [param carrier_mult] (nur die Art `carrier`).
	func load_of(carrier_mult: float) -> float:
		return load_st * (carrier_mult if id == "carrier" else 1.0)

	## Leistung einer Einheit in Stämmen/s bei Entfernung [param d_m] (m).
	func rate_at(d_m: float, load_mult: float = 1.0) -> float:
		return 1.0 / log_time(d_m, load_mult)

	## Code-Defaults je Art (Träger, Rückezug, Lkw), wenn das JSON-Feld fehlt.
	static func default_load(kind_id: String) -> float:
		return 12.0 if kind_id == "forwarder" else (40.0 if kind_id == "truck" else 1.0)

	static func default_speed(kind_id: String) -> float:
		return 4.0 if kind_id == "forwarder" else (12.0 if kind_id == "truck" else 1.3)

	static func default_handle(kind_id: String) -> float:
		return 60.0 if kind_id == "forwarder" else (120.0 if kind_id == "truck" else 6.0)


## Abholer und Polter (FORTSCHRITT 6). `enabled` = Block vorhanden (sonst Feature aus).
class HaulersDef:
	extends RefCounted
	var enabled: bool = false
	var logs_per_tree: float = 3.2
	var rush_after_s: float = 600.0
	var rush_after_yard_s: float = 1200.0
	var rush_factor: float = 0.4
	var pile_size: int = 60
	var front_pile_every: float = 1500.0
	var max_piles: int = 48
	var skid_radius: float = 20.0
	## Straßen-Umweg der Front-Strecke (Faktor auf die Luftlinie Basislager - Rodungsfront).
	var road_factor: float = 1.3
	var kinds: Array[HaulerKind] = []

	func kind(id: String) -> HaulerKind:
		for k: HaulerKind in kinds:
			if k.id == id:
				return k
		return null


## Eine Forst-Art (Gärtner, Pflanz-Raupe, Erntetrupp; FORTSCHRITT 7.4). Pflanzer haben
## `plant_rate` > 0, Erntetrupps `harvest_rate` > 0 (Bäume/s je Einheit; die andere Rate ist 0).
class ForestryKind:
	extends RefCounted
	var id: String = ""
	var plant_rate: float = 0.0
	var harvest_rate: float = 0.0
	var cost: float = 0.0
	var growth: float = 1.0
	var max_count: int = 0
	var req: String = ""


## Kahlfläche, Verrotten, Pflanzen, Plantage (FORTSCHRITT 7). `enabled` = Block vorhanden.
class ForestryDef:
	extends RefCounted
	var enabled: bool = false
	var grid_m: float = 4.0
	## Stumpf-Alter in s: Obergrenzen von frisch, morsch, zerfällt (danach Kahlfläche).
	var rot_s: PackedFloat64Array = []
	## Pflanzen-Alter in s: Ende Sämling, hiebsreif, voll.
	var growth_s: PackedFloat64Array = []
	## Erntewert als Anteil: [hiebsreif, voll].
	var harvest_value: PackedFloat64Array = []
	var tree_weight: float = 0.57
	var price_factor: float = 0.8
	var sapling_cost_frac: float = 0.05
	var max_lots: int = 4096
	var max_slope_deg: float = 25.0
	var lot_merge_s: float = 60.0
	var hand_plant_s: float = 2.5
	## Plantagen-Kreislauf (FORTSCHRITT 7.5): Weltbaum-Äquivalente (Ä) je geerntetem vollen Baum
	## (mal Zertifizierung), Verschleiß der Bodenqualität je vollständig geernteter Chunk-Ladung
	## (0..1) und untere Grenze der Bodenqualität (Wuchsfaktor).
	var world_weight: float = 1.0
	var wear_per_cycle: float = 0.0
	var soil_floor: float = 0.4
	## Pflanzplätze je Weltbaum Kahlfläche (Urwald-Rang); 0 = unbegrenzt. Die Plantage wächst mit
	## der gerodeten Fläche: Bestand höchstens Plätze, Ertrag also Plätze / Wachstumszeit.
	var slots_per_world_tree: float = 0.0
	var kinds: Array[ForestryKind] = []

	func kind(id: String) -> ForestryKind:
		for k: ForestryKind in kinds:
			if k.id == id:
				return k
		return null


## Zugang zum Laden (M5.10 B3): Tresen in der Welt, Reichweite, Aufschlag der Bestell-Hotline,
## Reichweite des Mobilen Verkaufsstands.
class ShopAccessDef:
	extends RefCounted
	## Platz des Kunden im Modell `merchant_shop` (m vor der Mitte, Godot −z).
	const CUSTOMER_Z: float = -1.75

	## Ort (Welt-x/z) und Drehung (rad, wie `rotation.y`) des Ladens.
	var site: Vector2 = Vector2(-5.0, -1.0)
	var yaw: float = 0.0
	## Kundenplatz vor dem Tresen (aus Ort und Drehung, [constant CUSTOMER_Z]).
	var counter: Vector2 = Vector2(-5.0, 0.0)
	var radius: float = 4.5
	var hotline_markup: float = 0.1
	var stand_radius: float = 4.0
	var stand_reach: float = 8.0

	func set_site(p_site: Vector2, p_yaw: float) -> void:
		site = p_site
		yaw = p_yaw
		counter = p_site + Vector2(sin(p_yaw), cos(p_yaw)) * CUSTOMER_Z


## Alle Fortschritts-Daten.
class ProgressDef:
	extends RefCounted
	var enabled: bool = false
	var ranks: Array[RankDef] = []
	var stat_exponent: float = 1.0
	var carry_bonus_per_str: int = 0
	var character: CharacterDef = CharacterDef.new()
	var gym: Array[GymDef] = []
	var gym_game: GymGameDef = GymGameDef.new()
	var shop: Array[ShopItemDef] = []
	var buffs: Array[BuffDef] = []
	var consumables: Array[ConsumableDef] = []
	var price_index: float = 1.0
	var haulers: HaulersDef = HaulersDef.new()
	var forestry: ForestryDef = ForestryDef.new()
	var shop_access: ShopAccessDef = ShopAccessDef.new()
	var endless: DefsEndless.EndlessDef = DefsEndless.EndlessDef.new()

	func shop_item(id: String) -> ShopItemDef:
		for s: ShopItemDef in shop:
			if s.id == id:
				return s
		return null

	func buff(id: String) -> BuffDef:
		for b: BuffDef in buffs:
			if b.id == id:
				return b
		return null

	func consumable(id: String) -> ConsumableDef:
		for c: ConsumableDef in consumables:
			if c.id == id:
				return c
		return null

	func gym_device(id: String) -> GymDef:
		for g: GymDef in gym:
			if g.id == id:
				return g
		return null


# --- Parsen ------------------------------------------------------------------------------


static func parse(d: Defs, data: Dictionary) -> void:
	var pd: ProgressDef = d.progress
	pd.enabled = data.has("character")
	for e: Dictionary in d._opt_list(data, "company_ranks", ""):
		var p: String = "company_ranks[%d]" % pd.ranks.size()
		d._check_keys(e, ["id", "name_key", "turnover", "outfit", "ticker_key"], p)
		var r: RankDef = RankDef.new()
		r.id = d._req_id(e, p)
		r.name_key = d._req_key(e, "name_key", p)
		r.turnover = d._req_num(e, "turnover", p)
		r.outfit = d._opt_str(e, "outfit", p, "")
		r.ticker_key = d._opt_key(e, "ticker_key", p)
		pd.ranks.append(r)
	if data.has("hand"):
		var h: Dictionary = d._req_dict(data, "hand", "")
		d._check_keys(h, ["stat_exponent", "carry_bonus_per_str_levels"], "hand")
		pd.stat_exponent = d._opt_num(h, "stat_exponent", "hand", 1.0)
		pd.carry_bonus_per_str = d._opt_int(h, "carry_bonus_per_str_levels", "hand", 0)
	if data.has("character"):
		_parse_character(d, d._req_dict(data, "character", ""), pd.character)
	pd.gym_game = GymGameDef.parse(d, data)
	for e: Dictionary in d._opt_list(data, "gym", ""):
		var p: String = "gym[%d]" % pd.gym.size()
		d._check_keys(e, ["id", "name_key", "model", "xp", "sp_s", "game"], p)
		var g: GymDef = GymDef.new()
		g.id = d._req_id(e, p)
		g.name_key = d._req_key(e, "name_key", p)
		g.model = d._opt_str(e, "model", p, "")
		g.xp = _numbers(d, e, "xp", p, STAT_COUNT)
		g.sp_s = d._req_num(e, "sp_s", p)
		g.game = d._opt_str(e, "game", p, GymGameDef.GAME_TIMING)
		pd.gym.append(g)
	for e: Dictionary in d._opt_list(data, "shop", ""):
		var p: String = "shop[%d]" % pd.shop.size()
		d._check_keys(e, ["id", "name_key", "desc_key", "cost", "req", "scope", "effects"], p)
		var s: ShopItemDef = ShopItemDef.new()
		s.id = d._req_id(e, p)
		s.name_key = d._req_key(e, "name_key", p)
		s.desc_key = d._req_key(e, "desc_key", p)
		s.cost = d._req_num(e, "cost", p)
		s.req = d._opt_str(e, "req", p, "")
		s.scope = d._opt_str(e, "scope", p, SCOPE_COMPANY)
		s.effects = d._parse_effects(e, p)
		pd.shop.append(s)
	for e: Dictionary in d._opt_list(data, "buffs", ""):
		var p: String = "buffs[%d]" % pd.buffs.size()
		d._check_keys(e, ["id", "name_key", "max_stacks", "effects"], p)
		var b: BuffDef = BuffDef.new()
		b.id = d._req_id(e, p)
		b.name_key = d._req_key(e, "name_key", p)
		b.max_stacks = d._opt_int(e, "max_stacks", p, 1)
		b.effects = d._parse_effects(e, p)
		pd.buffs.append(b)
	for e: Dictionary in d._opt_list(data, "consumables", ""):
		pd.consumables.append(_parse_consumable(d, e, "consumables[%d]" % pd.consumables.size()))
	pd.price_index = d._opt_num(data, "consumable_price_index", "", 1.0)
	if data.has("haulers"):
		_parse_haulers(d, d._req_dict(data, "haulers", ""), pd.haulers)
	if data.has("forestry"):
		_parse_forestry(d, d._req_dict(data, "forestry", ""), pd.forestry)
	if data.has("shop_access"):
		_parse_shop_access(d, d._req_dict(data, "shop_access", ""), pd.shop_access)
	if data.has("endless"):
		DefsEndless.parse(d, d._req_dict(data, "endless", ""), pd.endless)


static func _parse_shop_access(d: Defs, e: Dictionary, a: ShopAccessDef) -> void:
	var p: String = "shop_access"
	d._check_keys(
		e, ["site", "yaw_deg", "radius", "hotline_markup", "stand_radius", "stand_reach"], p
	)
	var c: Variant = e.get("site", null)
	if typeof(c) != TYPE_ARRAY or (c as Array).size() != 2:
		d._err(p + ".site", "[x, z] erwartet")
	else:
		var sx: float = (c as Array)[0] as float
		var sz: float = (c as Array)[1] as float
		a.set_site(Vector2(sx, sz), deg_to_rad(d._req_num(e, "yaw_deg", p)))
	a.radius = d._req_num(e, "radius", p)
	a.hotline_markup = d._req_num(e, "hotline_markup", p)
	a.stand_radius = d._req_num(e, "stand_radius", p)
	a.stand_reach = d._req_num(e, "stand_reach", p)
	d._positive(a.radius, p + ".radius")
	d._positive(a.stand_radius, p + ".stand_radius")
	d._at_least(a.hotline_markup, 0.0, p + ".hotline_markup")


static func _parse_haulers(d: Defs, e: Dictionary, h: HaulersDef) -> void:
	var p: String = "haulers"
	(
		d
		. _check_keys(
			e,
			[
				"logs_per_tree",
				"rush_after_s",
				"rush_after_yard_s",
				"rush_factor",
				"pile_size",
				"front_pile_every",
				"max_piles",
				"skid_radius",
				"road_factor",
				"kinds",
			],
			p
		)
	)
	h.enabled = true
	h.logs_per_tree = d._req_num(e, "logs_per_tree", p)
	h.rush_after_s = d._req_num(e, "rush_after_s", p)
	h.rush_after_yard_s = d._req_num(e, "rush_after_yard_s", p)
	h.rush_factor = d._req_num(e, "rush_factor", p)
	h.pile_size = d._req_int(e, "pile_size", p)
	h.front_pile_every = d._req_num(e, "front_pile_every", p)
	h.max_piles = d._req_int(e, "max_piles", p)
	h.skid_radius = d._req_num(e, "skid_radius", p)
	h.road_factor = d._opt_num(e, "road_factor", p, h.road_factor)
	for k: Dictionary in d._opt_list(e, "kinds", p):
		var kp: String = "haulers.kinds[%d]" % h.kinds.size()
		# `rate_st` (alter Pauschalwert) wird nur noch toleriert und ignoriert.
		d._check_keys(
			k,
			["id", "load_st", "speed_mps", "handle_s", "rate_st", "cost", "growth", "max", "req"],
			kp
		)
		var hk: HaulerKind = HaulerKind.new()
		hk.id = d._req_id(k, kp)
		hk.load_st = d._opt_num(k, "load_st", kp, HaulerKind.default_load(hk.id))
		hk.speed_mps = d._opt_num(k, "speed_mps", kp, HaulerKind.default_speed(hk.id))
		hk.handle_s = d._opt_num(k, "handle_s", kp, HaulerKind.default_handle(hk.id))
		hk.cost = d._req_num(k, "cost", kp)
		hk.growth = d._req_num(k, "growth", kp)
		hk.max_count = d._req_int(k, "max", kp)
		hk.req = d._opt_str(k, "req", kp, "")
		h.kinds.append(hk)


static func _parse_forestry(d: Defs, e: Dictionary, f: ForestryDef) -> void:
	var p: String = "forestry"
	(
		d
		. _check_keys(
			e,
			[
				"grid_m",
				"rot_s",
				"growth_s",
				"harvest_value",
				"tree_weight",
				"price_factor",
				"sapling_cost_frac",
				"max_lots",
				"max_slope_deg",
				"lot_merge_s",
				"hand_plant_s",
				"world_weight",
				"wear_per_cycle",
				"soil_floor",
				"slots_per_world_tree",
				"kinds",
			],
			p
		)
	)
	f.enabled = true
	f.grid_m = d._req_num(e, "grid_m", p)
	f.rot_s = _numbers(d, e, "rot_s", p, 3)
	f.growth_s = _numbers(d, e, "growth_s", p, 3)
	f.harvest_value = _numbers(d, e, "harvest_value", p, 2)
	f.tree_weight = d._req_num(e, "tree_weight", p)
	f.price_factor = d._req_num(e, "price_factor", p)
	f.sapling_cost_frac = d._req_num(e, "sapling_cost_frac", p)
	f.max_lots = d._req_int(e, "max_lots", p)
	f.max_slope_deg = d._req_num(e, "max_slope_deg", p)
	f.lot_merge_s = d._req_num(e, "lot_merge_s", p)
	f.hand_plant_s = d._req_num(e, "hand_plant_s", p)
	f.world_weight = d._opt_num(e, "world_weight", p, 1.0)
	f.wear_per_cycle = d._opt_num(e, "wear_per_cycle", p, 0.0)
	f.soil_floor = d._opt_num(e, "soil_floor", p, 0.4)
	f.slots_per_world_tree = d._opt_num(e, "slots_per_world_tree", p, 0.0)
	for k: Dictionary in d._opt_list(e, "kinds", p):
		var kp: String = "forestry.kinds[%d]" % f.kinds.size()
		d._check_keys(k, ["id", "plant_rate", "harvest_rate", "cost", "growth", "max", "req"], kp)
		var fk: ForestryKind = ForestryKind.new()
		fk.id = d._req_id(k, kp)
		fk.plant_rate = d._opt_num(k, "plant_rate", kp, 0.0)
		fk.harvest_rate = d._opt_num(k, "harvest_rate", kp, 0.0)
		fk.cost = d._req_num(k, "cost", kp)
		fk.growth = d._req_num(k, "growth", kp)
		fk.max_count = d._req_int(k, "max", kp)
		fk.req = d._opt_str(k, "req", kp, "")
		f.kinds.append(fk)


static func _parse_character(d: Defs, e: Dictionary, c: CharacterDef) -> void:
	var p: String = "character"
	(
		d
		. _check_keys(
			e,
			[
				"level_cap",
				"cap_max",
				"xp_base",
				"xp_growth",
				"gym_plateau_level",
				"gym_plateau_mult",
				"str",
				"sta",
				"spd",
				"costs",
				"exhausted",
				"xp",
			],
			p
		)
	)
	c.level_cap = d._req_int(e, "level_cap", p)
	c.cap_max = d._req_int(e, "cap_max", p)
	c.xp_base = d._req_num(e, "xp_base", p)
	c.xp_growth = d._req_num(e, "xp_growth", p)
	c.gym_plateau_level = d._req_int(e, "gym_plateau_level", p)
	c.gym_plateau_mult = d._req_num(e, "gym_plateau_mult", p)
	var s: Dictionary = d._req_dict(e, "str", p)
	d._check_keys(s, ["hit_per_level"], p + ".str")
	c.hit_per_level = d._req_num(s, "hit_per_level", p + ".str")
	var a: Dictionary = d._req_dict(e, "sta", p)
	var ap: String = p + ".sta"
	d._check_keys(
		a,
		["sp_base", "sp_per_level", "regen_base", "regen_per_level", "regen_delay_s", "walk_regen"],
		ap
	)
	c.sp_base = d._req_num(a, "sp_base", ap)
	c.sp_per_level = d._req_num(a, "sp_per_level", ap)
	c.regen_base = d._req_num(a, "regen_base", ap)
	c.regen_per_level = d._req_num(a, "regen_per_level", ap)
	c.regen_delay_s = d._req_num(a, "regen_delay_s", ap)
	c.walk_regen = d._req_num(a, "walk_regen", ap)
	var t: Dictionary = d._req_dict(e, "spd", p)
	var tp: String = p + ".spd"
	d._check_keys(
		t, ["move_per_level", "cadence_base", "cadence_per_level", "sprint_cost_per_level"], tp
	)
	c.move_per_level = d._req_num(t, "move_per_level", tp)
	c.cadence_base = d._req_num(t, "cadence_base", tp)
	c.cadence_per_level = d._req_num(t, "cadence_per_level", tp)
	c.sprint_cost_per_level = d._req_num(t, "sprint_cost_per_level", tp)
	var k: Dictionary = d._req_dict(e, "costs", p)
	var kp: String = p + ".costs"
	d._check_keys(k, ["sprint_sp_s", "carry_sp_s", "cart_sp_s", "plant_sp"], kp)
	c.sprint_sp_s = d._req_num(k, "sprint_sp_s", kp)
	c.carry_sp_s = d._req_num(k, "carry_sp_s", kp)
	c.cart_sp_s = d._req_num(k, "cart_sp_s", kp)
	c.plant_sp = d._req_num(k, "plant_sp", kp)
	var x: Dictionary = d._req_dict(e, "exhausted", p)
	var ep: String = p + ".exhausted"
	d._check_keys(x, ["until", "cadence", "walk"], ep)
	c.exhausted_until = d._req_num(x, "until", ep)
	c.exhausted_cadence = d._req_num(x, "cadence", ep)
	c.exhausted_walk = d._req_num(x, "walk", ep)
	var q: Dictionary = d._req_dict(e, "xp", p)
	var qp: String = p + ".xp"
	d._check_keys(q, ["per_hit", "per_sp", "per_sprint_m", "per_carry_m", "per_plant"], qp)
	c.xp_per_hit = d._req_num(q, "per_hit", qp)
	c.xp_per_sp = d._req_num(q, "per_sp", qp)
	c.xp_per_sprint_m = d._req_num(q, "per_sprint_m", qp)
	c.xp_per_carry_m = d._req_num(q, "per_carry_m", qp)
	c.xp_per_plant = d._req_num(q, "per_plant", qp)


static func _parse_consumable(d: Defs, e: Dictionary, p: String) -> ConsumableDef:
	(
		d
		. _check_keys(
			e,
			[
				"id",
				"name_key",
				"desc_key",
				"cost",
				"max_inv",
				"instant_sp",
				"stand_only",
				"buffs",
				"stack_rules",
				"bundle",
			],
			p
		)
	)
	var c: ConsumableDef = ConsumableDef.new()
	c.id = d._req_id(e, p)
	c.name_key = d._req_key(e, "name_key", p)
	c.desc_key = d._req_key(e, "desc_key", p)
	c.cost = d._req_num(e, "cost", p)
	c.max_inv = d._opt_int(e, "max_inv", p, 0)
	c.instant_sp = d._opt_num(e, "instant_sp", p, 0.0)
	c.stand_only = d._opt_bool(e, "stand_only", p, false)
	for b: Dictionary in d._opt_list(e, "buffs", p):
		var bp: String = "%s.buffs[%d]" % [p, c.buffs.size()]
		d._check_keys(b, ["buff", "duration_s", "delay_s"], bp)
		var r: BuffRef = BuffRef.new()
		r.buff = d._req_str(b, "buff", bp)
		r.duration_s = d._req_num(b, "duration_s", bp)
		r.delay_s = d._opt_num(b, "delay_s", bp, 0.0)
		c.buffs.append(r)
	for s: Dictionary in d._opt_list(e, "stack_rules", p):
		var sp: String = "%s.stack_rules[%d]" % [p, c.stack_rules.size()]
		d._check_keys(s, ["count", "window_s", "buff", "duration_s"], sp)
		var r: StackRule = StackRule.new()
		r.count = d._req_int(s, "count", sp)
		r.window_s = d._req_num(s, "window_s", sp)
		r.buff = d._req_str(s, "buff", sp)
		r.duration_s = d._req_num(s, "duration_s", sp)
		c.stack_rules.append(r)
	if e.has("bundle"):
		var b: Dictionary = d._req_dict(e, "bundle", p)
		d._check_keys(b, ["item", "count"], p + ".bundle")
		c.bundle_item = d._req_str(b, "item", p + ".bundle")
		c.bundle_count = d._req_int(b, "count", p + ".bundle")
	return c


static func _numbers(d: Defs, e: Dictionary, key: String, p: String, n: int) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	var v: Variant = e.get(key, [])
	if typeof(v) != TYPE_ARRAY or (v as Array).size() != n:
		d._err(p + "." + key, "braucht genau %d Zahlen" % n)
		out.resize(n)
		return out
	for x: Variant in v as Array:
		if typeof(x) != TYPE_FLOAT and typeof(x) != TYPE_INT:
			d._err(p + "." + key, "nur Zahlen erlaubt")
			out.append(0.0)
		else:
			var xf: float = x
			out.append(xf)
	return out


# --- Prüfen ------------------------------------------------------------------------------


static func validate(d: Defs) -> void:
	var pd: ProgressDef = d.progress
	var ids: Dictionary[String, String] = {}
	for i: int in pd.ranks.size():
		var r: RankDef = pd.ranks[i]
		var p: String = "company_ranks[%d]" % i
		d._unique(r.id, p, ids)
		d._at_least(r.turnover, 0.0, p + ".turnover")
		if i == 0 and r.turnover != 0.0:
			d._err(p + ".turnover", "die erste Stufe beginnt bei 0")
		if i > 0 and r.turnover <= pd.ranks[i - 1].turnover:
			d._err(p + ".turnover", "Schwellen müssen aufsteigen")
	if pd.enabled and pd.ranks.is_empty():
		d._err("company_ranks", "mindestens eine Stufe nötig")
	d._in_range(pd.stat_exponent, 0.5, 1.0, "hand.stat_exponent")
	_validate_character(d, pd.character)
	GymGameDef.validate(d, pd)
	var gids: Dictionary[String, String] = {}
	for i: int in pd.gym.size():
		var g: GymDef = pd.gym[i]
		d._unique(g.id, "gym[%d]" % i, gids)
		d._positive(g.sp_s, "gym[%d].sp_s" % i)
		for x: float in g.xp:
			d._at_least(x, 0.0, "gym[%d].xp" % i)
	var bids: Dictionary[String, String] = {}
	for i: int in pd.buffs.size():
		var b: BuffDef = pd.buffs[i]
		d._unique(b.id, "buffs[%d]" % i, bids)
		if b.max_stacks < 1:
			d._err("buffs[%d].max_stacks" % i, "mindestens 1")
		_validate_char_effects(d, b.effects, "buffs[%d]" % i)
	_validate_shop(d, pd)
	_validate_consumables(d, pd)
	d._at_least(pd.price_index, 1.0, "consumable_price_index")
	_validate_haulers(d, pd.haulers)
	_validate_forestry(d, pd.forestry)
	DefsEndless.validate(d, pd.endless)


static func _validate_haulers(d: Defs, h: HaulersDef) -> void:
	if not h.enabled:
		return
	var p: String = "haulers"
	d._positive(h.logs_per_tree, p + ".logs_per_tree")
	d._positive(h.rush_after_s, p + ".rush_after_s")
	d._at_least(h.rush_after_yard_s, h.rush_after_s, p + ".rush_after_yard_s")
	d._in_range(h.rush_factor, 0.0, 1.0, p + ".rush_factor")
	if h.pile_size < 1:
		d._err(p + ".pile_size", "mindestens 1")
	d._positive(h.front_pile_every, p + ".front_pile_every")
	if h.max_piles < 1:
		d._err(p + ".max_piles", "mindestens 1")
	d._positive(h.skid_radius, p + ".skid_radius")
	d._at_least(h.road_factor, 1.0, p + ".road_factor")
	if h.kinds.is_empty():
		d._err(p + ".kinds", "mindestens eine Art nötig")
	var ids: Dictionary[String, String] = {}
	for i: int in h.kinds.size():
		var k: HaulerKind = h.kinds[i]
		var kp: String = "%s.kinds[%d]" % [p, i]
		d._positive(k.load_st, kp + ".load_st")
		d._positive(k.speed_mps, kp + ".speed_mps")
		d._at_least(k.handle_s, 0.0, kp + ".handle_s")
		d._positive(k.cost, kp + ".cost")
		d._at_least(k.growth, 1.0, kp + ".growth")
		if k.max_count < 1:
			d._err(kp + ".max", "mindestens 1")
		_check_req(d, k.req, ids, kp)
		d._unique(k.id, kp, ids)


static func _validate_forestry(d: Defs, f: ForestryDef) -> void:
	if not f.enabled:
		return
	var p: String = "forestry"
	d._positive(f.grid_m, p + ".grid_m")
	_check_ascending(d, f.rot_s, p + ".rot_s")
	_check_ascending(d, f.growth_s, p + ".growth_s")
	_check_ascending(d, f.harvest_value, p + ".harvest_value")
	for v: float in f.harvest_value:
		d._in_range(v, 0.0, 1.0, p + ".harvest_value")
	d._positive(f.tree_weight, p + ".tree_weight")
	d._positive(f.price_factor, p + ".price_factor")
	d._in_range(f.sapling_cost_frac, 0.0, 1.0, p + ".sapling_cost_frac")
	if f.max_lots < 1:
		d._err(p + ".max_lots", "mindestens 1")
	d._in_range(f.max_slope_deg, 0.0, 90.0, p + ".max_slope_deg")
	d._positive(f.lot_merge_s, p + ".lot_merge_s")
	d._positive(f.hand_plant_s, p + ".hand_plant_s")
	d._positive(f.world_weight, p + ".world_weight")
	d._in_range(f.wear_per_cycle, 0.0, 1.0, p + ".wear_per_cycle")
	d._in_range(f.soil_floor, 0.05, 1.0, p + ".soil_floor")
	d._at_least(f.slots_per_world_tree, 0.0, p + ".slots_per_world_tree")
	if f.kinds.is_empty():
		d._err(p + ".kinds", "mindestens eine Art nötig")
	var ids: Dictionary[String, String] = {}
	for i: int in f.kinds.size():
		var k: ForestryKind = f.kinds[i]
		var kp: String = "%s.kinds[%d]" % [p, i]
		d._at_least(k.plant_rate, 0.0, kp + ".plant_rate")
		d._at_least(k.harvest_rate, 0.0, kp + ".harvest_rate")
		if (k.plant_rate > 0.0) == (k.harvest_rate > 0.0):
			d._err(kp, "genau eines von plant_rate und harvest_rate muss positiv sein")
		d._positive(k.cost, kp + ".cost")
		d._at_least(k.growth, 1.0, kp + ".growth")
		if k.max_count < 1:
			d._err(kp + ".max", "mindestens 1")
		_check_req(d, k.req, ids, kp)
		d._unique(k.id, kp, ids)


## `req` muss auf eine vorher definierte Art derselben Reihe zeigen (kreisfrei, erreichbar).
static func _check_req(d: Defs, req: String, ids: Dictionary[String, String], p: String) -> void:
	if req != "" and not ids.has(req):
		d._err(p + ".req", "unbekannter Vorgänger '%s' (vorher definiert?)" % req)


## Positive, streng aufsteigende Zahlen (Zeit-Schwellen, Erntewerte).
static func _check_ascending(d: Defs, v: PackedFloat64Array, p: String) -> void:
	for i: int in v.size():
		d._positive(v[i], p)
		if i > 0 and v[i] <= v[i - 1]:
			d._err(p, "muss streng aufsteigen")


static func _validate_character(d: Defs, c: CharacterDef) -> void:
	var p: String = "character"
	if c.level_cap < 1 or c.cap_max < c.level_cap:
		d._err(p + ".level_cap", "1 <= level_cap <= cap_max")
	d._positive(c.xp_base, p + ".xp_base")
	d._at_least(c.xp_growth, 1.0, p + ".xp_growth")
	d._in_range(c.gym_plateau_mult, 0.0, 1.0, p + ".gym_plateau_mult")
	d._positive(c.sp_base, p + ".sta.sp_base")
	d._positive(c.regen_base, p + ".sta.regen_base")
	d._in_range(c.walk_regen, 0.0, 1.0, p + ".sta.walk_regen")
	d._positive(c.cadence_base, p + ".spd.cadence_base")
	d._in_range(c.sprint_cost_per_level * c.cap_max, 0.0, 0.9, p + ".spd.sprint_cost_per_level")
	d._in_range(c.exhausted_until, 0.0, 1.0, p + ".exhausted.until")
	d._in_range(c.exhausted_cadence, 0.05, 1.0, p + ".exhausted.cadence")
	d._in_range(c.exhausted_walk, 0.05, 1.0, p + ".exhausted.walk")


static func _validate_shop(d: Defs, pd: ProgressDef) -> void:
	var ids: Dictionary[String, String] = {}
	for t: Defs.ToolDef in d.tools:
		ids[t.id] = "tools"
	for v: DefsVehicles.VehicleDef in d.vehicles:
		ids[v.id] = "vehicles"
	for i: int in pd.shop.size():
		var s: ShopItemDef = pd.shop[i]
		var p: String = "shop[%d]" % i
		d._unique(s.id, p, ids)
		d._positive(s.cost, p + ".cost")
		if not (s.scope in [SCOPE_COMPANY, SCOPE_PLAYER]):
			d._err(p + ".scope", "company oder player (ist '%s')" % s.scope)
		if s.req != "" and not ids.has(s.req):
			d._err(p + ".req", "unbekannter Vorgänger '%s' (vorher definiert?)" % s.req)
		if s.effects.is_empty():
			d._err(p + ".effects", "mindestens ein Effekt nötig")
		for j: int in s.effects.size():
			var fx: Defs.EffectDef = s.effects[j]
			if fx.type != Defs.EFFECT_CARRY_STAGE and not (fx.type in CHAR_EFFECTS):
				d._err("%s.effects[%d].type" % [p, j], "unbekannter Effekt '%s'" % fx.type)


static func _validate_consumables(d: Defs, pd: ProgressDef) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in pd.consumables.size():
		var c: ConsumableDef = pd.consumables[i]
		var p: String = "consumables[%d]" % i
		d._unique(c.id, p, ids)
		d._positive(c.cost, p + ".cost")
		d._at_least(c.instant_sp, 0.0, p + ".instant_sp")
		if c.bundle_item != "":
			var target: ConsumableDef = pd.consumable(c.bundle_item)
			if target == null or target.bundle_item != "":
				d._err(p + ".bundle.item", "unbekanntes Einzelstück '%s'" % c.bundle_item)
			if c.bundle_count < 1:
				d._err(p + ".bundle.count", "mindestens 1")
			continue
		if c.max_inv < 1:
			d._err(p + ".max_inv", "mindestens 1")
		for r: BuffRef in c.buffs:
			if pd.buff(r.buff) == null:
				d._err(p + ".buffs", "unbekannter Buff '%s'" % r.buff)
			d._positive(r.duration_s, p + ".buffs.duration_s")
			d._at_least(r.delay_s, 0.0, p + ".buffs.delay_s")
		for r: StackRule in c.stack_rules:
			if pd.buff(r.buff) == null:
				d._err(p + ".stack_rules", "unbekannter Buff '%s'" % r.buff)
			if r.count < 2:
				d._err(p + ".stack_rules.count", "mindestens 2")
			d._positive(r.window_s, p + ".stack_rules.window_s")
			d._positive(r.duration_s, p + ".stack_rules.duration_s")


static func _validate_char_effects(d: Defs, effects: Array[Defs.EffectDef], p: String) -> void:
	for j: int in effects.size():
		var fx: Defs.EffectDef = effects[j]
		if not (fx.type in CHAR_EFFECTS):
			d._err("%s.effects[%d].type" % [p, j], "unbekannter Effekt '%s'" % fx.type)
		d._positive(fx.value, "%s.effects[%d].value" % [p, j])


## Prüft Pfade und Vorgänger der Upgrades (G12, FORTSCHRITT 2): bekannter Pfad, `req` zeigt auf
## ein vorher definiertes Upgrade desselben Pfads (damit kreisfrei und erreichbar; im Pfad Fabrik
## auch auf eine Produktlinie = Veredelung), eine Produzenten-Voraussetzung nur in Belegschaft und
## Effizienz, `factory_unlock` nur im Pfad Fabrik mit einem Ziel aus `factory3.unlocks`.
static func validate_upgrade_paths(d: Defs) -> void:
	var path_of: Dictionary[String, String] = {}
	for i: int in d.upgrades.size():
		var u: Defs.UpgradeDef = d.upgrades[i]
		var p: String = "upgrades[%d]" % i
		if not (u.path in PATHS):
			d._err(p + ".path", "unbekannter Pfad '%s'" % u.path)
		if u.req != "":
			if u.path == PATH_FACTORY and _refinement_index(d, u.req) > 0:
				pass
			elif not path_of.has(u.req):
				d._err(p + ".req", "Vorgänger '%s' fehlt oder steht später" % u.req)
			elif path_of[u.req] != u.path:
				d._err(p + ".req", "Vorgänger '%s' liegt in einem anderen Pfad" % u.req)
		if u.req_producer != "" and not (u.path in PRODUCER_REQ_PATHS):
			d._err(p + ".req_producer", "Produzenten-Voraussetzung nur in Belegschaft/Effizienz")
		for fx: Defs.EffectDef in u.effects:
			if fx.type != FX_FACTORY_UNLOCK:
				continue
			if u.path != PATH_FACTORY:
				d._err(p + ".effects", "factory_unlock nur im Pfad Fabrik")
			elif not d.factory3.unlocks.has(fx.target):
				d._err(p + ".effects", "Knoten '%s' fehlt in factory3.unlocks" % fx.target)
		if u.placeholder and not u.effects.is_empty():
			d._err(p + ".effects", "Platzhalter-Knoten haben keine Wirkung")
		if not u.placeholder and u.effects.is_empty():
			d._err(p + ".effects", "mindestens ein Effekt nötig")
		path_of[u.id] = u.path


## Index der Veredelung [param id] (0 = Startstufe) oder −1.
static func _refinement_index(d: Defs, id: String) -> int:
	for i: int in d.refinements.size():
		if d.refinements[i].id == id:
			return i
	return -1
