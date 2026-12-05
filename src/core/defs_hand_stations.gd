class_name DefsHandStations
extends RefCounted
## Daten der Hand-Stationen (Paket B5, `docs/PLAN_BASIS.md` 2): `base.hand` (Regeln für Gänge)
## und `base.hand_stations[]` (die Leiter Hand -> Automatisierung je Verarbeitungsschritt).
## Jede Station nutzt das Rezept der Maschine, zu der sie umgerüstet wird; `unlock` ist optional.
## Fehlen die Abschnitte (kleine Test-Daten), gibt es keine Stationen. Reine Logik ohne Nodes.

const HAND_KEYS: PackedStringArray = [
	"perfect_speed",
	"streak_len",
	"streak_speed",
	"min_floor_frac",
	"zone_base",
	"zone_per_tempo_level",
	"zone_max",
	"zone_min",
	"str_time_per_level",
	"sp_cost",
	"batch_sell",
	"reach_m",
]
const STATION_KEYS: PackedStringArray = [
	"id",
	"step",
	"name_key",
	"machine",
	"recipes",
	"sell",
	"requires",
	"requires_owned",
	"price",
	"upgrade_price",
	"min_s",
	"minigame",
	"model",
	"unlock",
]
const MINIGAME_KEYS: PackedStringArray = ["type", "zone", "param"]
## Grundtypen des Minigame-Baukastens (Paket B10 baut die Ansicht, der Kern kennt nur die Namen).
const MINIGAMES: PackedStringArray = ["takt", "halten", "haemmern", "kreisen", "ring"]
const MAX_STATIONS: int = 32
const MAX_RECIPES: int = 8


## Regeln für einen Arbeitsgang (alle Faktoren > 0).
class HandDef:
	extends RefCounted
	## Tempo-Faktor für den nächsten Gang nach einem Perfekt-Treffer.
	var perfect_speed: float = 1.5
	## Perfekte Gänge in Folge für den Akkord-Bonus und sein zusätzlicher Tempo-Faktor.
	var streak_len: int = 3
	var streak_speed: float = 1.25
	## Kleinster Anteil der Mindestdauer, der nie unterschritten wird (Boni, Kraft).
	var min_floor_frac: float = 0.4
	## Perfekt-Zone (Anteil der Leiste): Grundbreite, Zuwachs je Tempo-Stufe, Ober- und Untergrenze.
	var zone_base: float = 0.2
	var zone_per_tempo_level: float = 0.004
	var zone_max: float = 0.4
	var zone_min: float = 0.15
	## Zeitersparnis je Kraft-Stufe (Anteil der Mindestdauer).
	var str_time_per_level: float = 0.01
	## Ausdauer (SP) je Gang.
	var sp_cost: float = 1.0
	## Waren, die ein Gang an der Verkaufsklappe absetzt.
	var batch_sell: int = 6
	## Reichweite (m) zur Kante der Station.
	var reach_m: float = 3.0


class StationDef:
	extends RefCounted
	var id: String = ""
	## Stufe der Leiter (Reihenfolge der Anzeige, 1 = erste).
	var step: int = 1
	var name_key: String = ""
	## Maschine (Bauteil des Werks), zu der die Station umgerüstet wird.
	var machine: String = ""
	## Rezepte, die an der Station gearbeitet werden (leer bei der Verkaufsklappe).
	var recipes: PackedStringArray = []
	## true: Verkaufsklappe (setzt Waren gegen Geld ab).
	var sell: bool = false
	## Stationen, die schon automatisiert sein müssen.
	var requires: PackedStringArray = []
	## Stationen, die schon gekauft sein müssen (Hand reicht, z. B. Klappe nach dem Sägebock, damit
	## das erste Brett vor der ersten Automatisierung verkauft werden kann).
	var requires_owned: PackedStringArray = []
	var price: float = 0.0
	var upgrade_price: float = 0.0
	## Mindestdauer eines Gangs in Sekunden.
	var min_s: float = 2.0
	var minigame_type: String = "takt"
	## Perfekt-Zone des Minigames als Grundbreite (Anteil), `param` = freier Wert des Typs.
	var minigame_zone: float = 0.2
	var minigame_param: float = 0.0
	## Pfad des Modells (leer = Platzhalter bis zum Asset).
	var model: String = ""
	## Freischaltung im Pfad „Fabrik“ (ID aus `factory3.unlocks`, leer = frei) für die Hand-Station.
	var unlock: String = ""

	func min_ticks() -> int:
		return maxi(roundi(min_s * 10.0), 1)


class HandStationsDef:
	extends RefCounted
	var hand: HandDef = HandDef.new()
	var stations: Array[StationDef] = []

	func station(id: String) -> StationDef:
		for s: StationDef in stations:
			if s.id == id:
				return s
		return null


static func parse(d: Defs, b: Dictionary, out: DefsBase.BaseDef) -> void:
	var o: HandStationsDef = HandStationsDef.new()
	out.hand = o
	if b.has("hand"):
		var h: Dictionary = d._req_dict(b, "hand", "base")
		d._check_keys(h, HAND_KEYS, "base.hand")
		var hd: HandDef = o.hand
		hd.perfect_speed = d._opt_num(h, "perfect_speed", "base.hand", hd.perfect_speed)
		hd.streak_len = d._opt_int(h, "streak_len", "base.hand", hd.streak_len)
		hd.streak_speed = d._opt_num(h, "streak_speed", "base.hand", hd.streak_speed)
		hd.min_floor_frac = d._opt_num(h, "min_floor_frac", "base.hand", hd.min_floor_frac)
		hd.zone_base = d._opt_num(h, "zone_base", "base.hand", hd.zone_base)
		hd.zone_per_tempo_level = d._opt_num(
			h, "zone_per_tempo_level", "base.hand", hd.zone_per_tempo_level
		)
		hd.zone_max = d._opt_num(h, "zone_max", "base.hand", hd.zone_max)
		hd.zone_min = d._opt_num(h, "zone_min", "base.hand", hd.zone_min)
		hd.str_time_per_level = d._opt_num(
			h, "str_time_per_level", "base.hand", hd.str_time_per_level
		)
		hd.sp_cost = d._opt_num(h, "sp_cost", "base.hand", hd.sp_cost)
		hd.batch_sell = d._opt_int(h, "batch_sell", "base.hand", hd.batch_sell)
		hd.reach_m = d._opt_num(h, "reach_m", "base.hand", hd.reach_m)
	for e: Dictionary in d._opt_list(b, "hand_stations", "base"):
		o.stations.append(_parse_station(d, e, "base.hand_stations[%d]" % o.stations.size()))


static func _parse_station(d: Defs, e: Dictionary, p: String) -> StationDef:
	d._check_keys(e, STATION_KEYS, p)
	var s: StationDef = StationDef.new()
	s.id = d._req_id(e, p)
	s.step = d._req_int(e, "step", p)
	s.name_key = d._req_key(e, "name_key", p)
	s.machine = d._req_str(e, "machine", p)
	s.recipes = DefsBase._ids(d, e, "recipes", p)
	s.sell = d._opt_bool(e, "sell", p, false)
	s.requires = DefsBase._ids(d, e, "requires", p)
	s.requires_owned = DefsBase._ids(d, e, "requires_owned", p)
	s.price = d._req_num(e, "price", p)
	s.upgrade_price = d._req_num(e, "upgrade_price", p)
	s.min_s = d._req_num(e, "min_s", p)
	s.model = d._opt_str(e, "model", p, "")
	s.unlock = d._opt_str(e, "unlock", p, "")
	var m: Dictionary = d._req_dict(e, "minigame", p)
	d._check_keys(m, MINIGAME_KEYS, p + ".minigame")
	s.minigame_type = d._req_str(m, "type", p + ".minigame")
	s.minigame_zone = d._req_num(m, "zone", p + ".minigame")
	s.minigame_param = d._opt_num(m, "param", p + ".minigame", 0.0)
	return s


## Wertebereiche und Querverweise (Maschine und Rezepte gibt es, Kette ohne Zyklus).
static func validate(d: Defs) -> void:
	var o: HandStationsDef = d.base.hand
	if o == null:
		return
	var h: HandDef = o.hand
	d._in_range(h.perfect_speed, 1.0, 4.0, "base.hand.perfect_speed")
	d._in_range(float(h.streak_len), 2.0, 20.0, "base.hand.streak_len")
	d._in_range(h.streak_speed, 1.0, 4.0, "base.hand.streak_speed")
	d._in_range(h.min_floor_frac, 0.1, 1.0, "base.hand.min_floor_frac")
	d._in_range(h.zone_min, 0.15, 1.0, "base.hand.zone_min")
	d._in_range(h.zone_base, h.zone_min, 1.0, "base.hand.zone_base")
	d._in_range(h.zone_max, h.zone_base, 1.0, "base.hand.zone_max")
	d._in_range(h.zone_per_tempo_level, 0.0, 0.1, "base.hand.zone_per_tempo_level")
	d._in_range(h.str_time_per_level, 0.0, 0.05, "base.hand.str_time_per_level")
	d._in_range(h.sp_cost, 0.0, 100.0, "base.hand.sp_cost")
	d._in_range(float(h.batch_sell), 1.0, 1000.0, "base.hand.batch_sell")
	d._in_range(h.reach_m, 0.5, 20.0, "base.hand.reach_m")
	if o.stations.size() > MAX_STATIONS:
		d._err("base.hand_stations", "zu viele Stationen (höchstens %d)" % MAX_STATIONS)
	var ids: Dictionary[String, String] = {}
	for i: int in o.stations.size():
		_validate_station(d, o, i, ids)
	for i: int in o.stations.size():
		if _cyclic(o, o.stations[i], 0):
			d._err("base.hand_stations[%d].requires" % i, "Kette führt im Kreis")


static func _validate_station(
	d: Defs, o: HandStationsDef, i: int, ids: Dictionary[String, String]
) -> void:
	var s: StationDef = o.stations[i]
	var p: String = "base.hand_stations[%d]" % i
	d._unique(s.id, p, ids)
	d._in_range(float(s.step), 1.0, 99.0, p + ".step")
	d._at_least(s.price, 0.0, p + ".price")
	d._at_least(s.upgrade_price, 0.0, p + ".upgrade_price")
	d._in_range(s.min_s, 0.5, 30.0, p + ".min_s")
	if not DefsHandStations.MINIGAMES.has(s.minigame_type):
		d._err(p + ".minigame.type", "unbekannter Typ '%s'" % s.minigame_type)
	d._in_range(s.minigame_zone, o.hand.zone_min, 1.0, p + ".minigame.zone")
	if s.recipes.size() > MAX_RECIPES or (s.sell and not s.recipes.is_empty()):
		d._err(p + ".recipes", "Verkaufsklappe ohne Rezepte, sonst höchstens %d" % MAX_RECIPES)
	if not s.sell and s.recipes.is_empty():
		d._err(p + ".recipes", "mindestens ein Rezept nötig")
	for r: String in s.requires:
		if o.station(r) == null or r == s.id:
			d._err(p + ".requires", "unbekannte oder eigene Station '%s'" % r)
	for r: String in s.requires_owned:
		if o.station(r) == null or r == s.id:
			d._err(p + ".requires_owned", "unbekannte oder eigene Station '%s'" % r)
	var fd: DefsFactory3.Factory3Def = d.factory3
	if fd == null:
		return
	var pd: DefsFactory3.PartDef = fd.part(s.machine)
	if pd == null:
		d._err(p + ".machine", "unbekanntes Bauteil '%s'" % s.machine)
		return
	if s.sell != pd.is_sell_point():
		d._err(p + ".sell", "passt nicht zur Maschine '%s'" % s.machine)
	if s.unlock != "" and not fd.unlocks.has(s.unlock):
		d._err(p + ".unlock", "unbekannte Freischaltung '%s'" % s.unlock)
	for r: String in s.recipes:
		var rd: DefsFactory3.RecipeDef = fd.recipe(r)
		if rd == null or rd.machine != s.machine:
			d._err(p + ".recipes", "Rezept '%s' gehört nicht zu '%s'" % [r, s.machine])


static func _cyclic(o: HandStationsDef, s: StationDef, depth: int) -> bool:
	if depth > MAX_STATIONS:
		return true
	var all: PackedStringArray = s.requires + s.requires_owned
	for r: String in all:
		var n: StationDef = o.station(r)
		if n != null and _cyclic(o, n, depth + 1):
			return true
	return false
