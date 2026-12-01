class_name BalanceFactory3
extends RefCounted
## Bot-Planer der Fabrik F3 für den Balancing-Simulator (M5.9 Teil 1, Paket C;
## `docs/HOLZWIRTSCHAFT.md` 11.1–11.3), ausgelagert aus [BalanceRunner]; Schalter `--factory3`.
##
## Der Bot kennt die freigeschalteten Produktlinien und den Annahme-Zulauf (Weltstämme / Los).
## Ein ganzzahliger **Bedarfsrechner** ([method unit_tree]) rechnet rückwärts von der neuesten Ware
## über den Rezeptgraphen (Nebenprodukte zuerst in Zutaten, Rest in Brennstoff: Späne als
## Heizwerks-Brennstoff, Kohle, Öl, Gas aus eigenen Ketten) die Maschinen, Kraftwerke, Lager, Lkw
## und Annahmen für eine Ziel-Losrate. Aus den Zellen von [SimModules] entsteht der Ausbau; gebaut
## wird nach Verhalten des Profils (Verhältnisse, Verzug, Auslassen), die Bauzeit zählt als
## Spielerzeit ohne Hand-Einkommen. Wirkung auf die Wirtschaft: Aus Verkaufswert je Los und Überlauf
## ergibt sich die Auslastung u, die als Kapazität je Stufe in `state.factory.cap` steht; die
## Schichtmeldung ([method Economy.factory_latch]) setzt daraus den Preis (Brücke zum alten Preis-
## pfad bis Paket D). Der alte Werkspfad bleibt Standard.
##
## Grenzen dieses Pakets (Bericht): Die Maschinenzahlen sind analytisch (Bedarfsrechner), nur die
## Sägestraße liegt als konkrete Zelle vor und ist mit [FactoryPlan] geprüft; Strom wird als
## Kraftwerke + Brennstoffkette gerechnet (φ = 1), Diesel und Verteilerkästen fehlen.
##
## Geldskala: `base_cost` in `factory3` ist unskaliert; Maschinen und Kraftwerke hängen an den
## Produktlinien-Ankern (cost_frac · Linienpreis) und gelten unverändert, alle übrigen Teile
## (Annahme, Lager, Station, Bänder, Lieferwagen) werden mit [constant NON_ANCHOR_SCALE] = 0,25
## multipliziert (Geldmaßstab ÷4 aus M5.8).

const NON_ANCHOR_SCALE: float = 0.25
## Güter in Reihenfolge Verbraucher vor Erzeuger (Bedarfsrechner); Rinde vor Entrinder, Asche
## direkt hinter Kohle.
const ORDER: PackedStringArray = [
	"future",
	"species_pt",
	"mining_right",
	"biomass",
	"co2cert",
	"lease",
	"paper",
	"pellets",
	"fine_case",
	"case",
	"seedling",
	"fine_table",
	"table",
	"planks",
	"glue",
	"wood_oil",
	"pyrogas",
	"raw_gas",
	"charcoal",
	"ash",
	"bark",
	"debarked",
	"chips",
	"log",
]
## Rezept je Gut.
const PRIMARY: Dictionary[String, String] = {
	"future": "future",
	"species_pt": "species",
	"mining_right": "mining",
	"biomass": "biomass",
	"co2cert": "co2",
	"lease": "lease",
	"paper": "paper",
	"pellets": "pellet",
	"fine_case": "lacquer_case",
	"case": "case",
	"seedling": "seedling",
	"fine_table": "lacquer_table",
	"table": "table",
	"glue": "glue",
	"wood_oil": "pyro",
	"pyrogas": "gas_clean",
	"raw_gas": "pyro",
	"charcoal": "kiln",
	"ash": "kiln",
	"bark": "debark",
	"debarked": "debark",
	"chips": "chip",
}
## Oberste Ware je Produktlinie (Index = Veredelungsstufe).
const TOP: PackedStringArray = [
	"",
	"planks",
	"fine_table",
	"lease",
	"co2cert",
	"biomass",
	"mining_right",
	"species_pt",
	"future",
	"future",
]
## Kraftwerk, Brennstoff und Kette je Linie.
const PLANT: PackedStringArray = [
	"",
	"power_wood",
	"power_wood",
	"power_coal",
	"power_coal",
	"power_oil",
	"power_gas",
	"power_megablock",
	"power_megablock",
	"power_megablock",
]
const FUEL: PackedStringArray = [
	"",
	"chips",
	"chips",
	"charcoal",
	"charcoal",
	"wood_oil",
	"pyrogas",
	"charcoal",
	"charcoal",
	"charcoal",
]
## Preis in Veredelungsstufen-Preis P_k (alt) je Stufenpreis der Faktor-3-Tabelle.
const FIXED_BELT_FIELDS: int = 40
## Strecken der Lkw (m Straße): Händler und Hafen.
const ROAD_TRADER_M: float = 120.0
const ROAD_HARBOR_M: float = 420.0
const OFF_ROAD_M: float = 12.0
## Bauzeit-Faktoren (Stellschraube 6, Abschnitt 11.5): Sekunden je Maschine, je Bandfeld.
const BUILD_S_PER_MACHINE: float = 12.0
const BUILD_S_PER_BELT: float = 0.2
const BLUEPRINT_SHARE: float = 0.25
## Erste Annahmen mit Kosten, danach Zubringerband.
const REAL_INTAKES: int = 8
## Ab dieser Linie läuft der Verkauf über den Hafen.
const HARBOR_LEVEL: int = 4

var runner: BalanceRunner
var defs: Defs
var fd: DefsFactory3.Factory3Def
## Maschinen je Rezept, Kraftwerke je Typ, Lkw, Annahmen, Stationen.
## Auswertung: Bauzeit, Bauaufgaben (Zeitpunkte), Werksausgaben, Überlauf und Anteile.
var build_total_s: float = 0.0
var build_times: PackedFloat64Array = []
var spend: float = 0.0
var overflow_weighted: float = 0.0
var overflow_time: float = 0.0
var factory_share_weighted: float = 0.0
var factory_share_time: float = 0.0
var van_short_s: float = 0.0
var max_van_short_s: float = 0.0
var share_log: Array[PackedFloat64Array] = []
var level_s: PackedFloat64Array = []
var machines: Dictionary[String, int] = {}
var plants: Dictionary[String, int] = {}
var vans: int = 0
var intakes: int = 0
var stations: int = 0
## Fertiger Ausbau: Linie, Losrate-Kapazität, Baubeginn der laufenden Aufgabe.
var built_level: int = 0
var cap_lots: float = 0.0
var tree: Need = null
var busy_until: float = -1.0
var ready_at: float = -1.0
var pending_level: int = 0
var last_build_s: float = -1.0
var offline: bool = false
var _last_ws: float = 0.0
var _diag: PackedFloat64Array = [0.0, 0.0, 0.0]
var _trees: Dictionary[int, Need] = {}
var _ratio: float = 0.85
var _forecast: float = 1.3
var _trigger: float = 0.9
var _van_factor: float = 1.0
var _gap_s: float = 1200.0
var _share_win_end: float = 1800.0
var _share_win_fac: float = 0.0
var _share_win_all: float = 0.0
var _share_level: int = 0


## Ergebnis des Bedarfsrechners je Einheit der obersten Ware (1/s).
class Need:
	extends RefCounted
	## Zyklen je s je Rezept.
	var cycles: Dictionary[String, float] = {}
	## Verbrauchte Lose (Rundholz) je Einheit der obersten Ware.
	var logs: float = 0.0
	## Nennleistung aller Maschinen in MW und Brennstoff-Teile je s.
	var power_mw: float = 0.0
	var fuel_items: float = 0.0
	## Verkaufswert in P₀-Einheiten je Baum und verkaufte Teile je Einheit.
	var value: float = 0.0
	var items: float = 0.0
	var level: int = 0


func _init(p_runner: BalanceRunner) -> void:
	runner = p_runner
	defs = p_runner.defs
	fd = defs.factory3
	var n: String = p_runner.profile.name
	if n == "aktiv":
		_ratio = 1.0
		_trigger = 0.97
		_van_factor = 1.2
		_gap_s = 300.0
	elif n == "ungeschickt":
		_ratio = 0.7
		_trigger = 0.8
		_gap_s = 2400.0


# --- Bedarfsrechner ----------------------------------------------------------------------------


## Rezept [param id] aus den Daten (null, wenn es keines gibt).
func _recipe(id: String) -> DefsFactory3.RecipeDef:
	return fd.recipe(id)


## Rückwärtsrechnung für Linie [param level]: Maschinenzyklen je Einheit der obersten Ware,
## Rundholz, Leistung, Brennstoff und Verkaufswert. Die Brennstoff-Kette hängt an der Leistung
## (Fixpunkt in wenigen Runden).
func unit_tree(level: int) -> Need:
	var lv: int = clampi(level, 1, TOP.size() - 1)
	if _trees.has(lv):
		return _trees[lv]
	var made: Need = _make_tree(lv)
	_trees[lv] = made
	return made


func _make_tree(lv: int) -> Need:
	var fuel_rate: float = 0.0
	var t: Need = _tree_once(lv, fuel_rate)
	for _i: int in 6:
		var it: DefsFactory3.ItemDef = fd.item(FUEL[lv])
		var pl: DefsFactory3.PartDef = fd.part(PLANT[lv])
		var per_item: float = float(it.fuel_mws) * float(pl.efficiency_pct) / 100.0
		var need: float = t.power_mw * 1.15 / per_item if per_item > 0.0 else 0.0
		if absf(need - fuel_rate) < 1e-9:
			break
		fuel_rate = need
		t = _tree_once(lv, fuel_rate)
	t.fuel_items = fuel_rate
	return t


func _tree_once(level: int, fuel_rate: float) -> Need:
	var t: Need = Need.new()
	t.level = level
	var demand: Dictionary[String, float] = {TOP[level]: 1.0}
	var fuel: String = FUEL[level]
	demand[fuel] = demand.get(fuel, 0.0) + fuel_rate
	var done: Dictionary[String, float] = {}
	for g: String in ORDER:
		var d: float = demand.get(g, 0.0)
		if g == "chips" and d > 0.0:
			d = maxf(d - _free_chips(t), 0.0)
		if d <= 1e-12:
			continue
		if g == "log":
			t.logs = d
			continue
		var r: DefsFactory3.RecipeDef = _recipe(_primary(g, level))
		var per_cycle: float = _qty_of(r, g)
		var prev_c: float = t.cycles.get(r.id, 0.0)
		var cyc: float = maxf(prev_c, d / per_cycle)
		t.cycles[r.id] = cyc
		var add: float = cyc - done.get(r.id, 0.0)
		done[r.id] = cyc
		for i: int in r.in_goods.size():
			demand[r.in_goods[i]] = demand.get(r.in_goods[i], 0.0) + add * float(r.in_qty[i])
	for rid: String in t.cycles:
		var rr: DefsFactory3.RecipeDef = _recipe(rid)
		t.power_mw += t.cycles[rid] * (float(rr.cycle_ticks) / float(fd.tick_hz)) * _machine_mw(rr)
	_sales(t, level)
	return t


func _primary(good: String, level: int) -> String:
	if good == "planks":
		return "saw_round" if level >= 2 else "saw"
	return PRIMARY[good]


## Späne aus den Sägen (Nebenausgang), die als Brennstoff nichts kosten.
func _free_chips(t: Need) -> float:
	var free: float = 0.0
	for rid: String in ["saw", "saw_round"]:
		if t.cycles.has(rid):
			var r: DefsFactory3.RecipeDef = _recipe(rid)
			free += t.cycles[rid] * float(r.side_qty[0])
	return free


func _qty_of(r: DefsFactory3.RecipeDef, good: String) -> float:
	for i: int in r.out_goods.size():
		if r.out_goods[i] == good:
			return float(r.out_qty[i])
	for i: int in r.side_goods.size():
		if r.side_goods[i] == good:
			return float(r.side_qty[i])
	return 1.0


func _machine_mw(r: DefsFactory3.RecipeDef) -> float:
	var pd: DefsFactory3.PartDef = fd.part(r.machine)
	return float(pd.power_kw) / 1000.0


## Verkaufswert und -menge je Einheit der obersten Ware (Linie 1 verkauft auch die Späne).
func _sales(t: Need, level: int) -> void:
	var top: DefsFactory3.ItemDef = fd.item(TOP[level])
	var market: String = (
		FactoryLogistics.MARKET_HARBOR if level >= HARBOR_LEVEL else FactoryLogistics.MARKET_TRADER
	)
	t.value = FactoryLogistics.market_value(fd, top.id, 0, market)
	t.items = 1.0
	if level == 1:
		var saw: DefsFactory3.RecipeDef = _recipe("saw")
		var cyc: float = t.cycles.get("saw", 0.0)
		t.value += cyc * float(saw.side_qty[0]) * fd.item("chips").value
		t.items += cyc * float(saw.side_qty[0])


# --- Ausbau und Kosten ---------------------------------------------------------------------------


## Maschinenzahlen je Rezept für die Losrate [param lots] (Verhältnis aus [member _ratio]).
func target_machines(t: Need, lots: float) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	var top_rate: float = lots * _ratio / maxf(t.logs, 1e-12)
	for rid: String in t.cycles:
		var r: DefsFactory3.RecipeDef = _recipe(rid)
		var cyc_s: float = float(r.cycle_ticks) / float(fd.tick_hz)
		out[rid] = maxi(ceili(t.cycles[rid] * top_rate * cyc_s - 1e-9), 1)
	return out


## Losrate-Kapazität einer Maschinenbelegung.
func capacity(t: Need, counts: Dictionary[String, int]) -> float:
	var cap: float = INF
	for rid: String in t.cycles:
		var r: DefsFactory3.RecipeDef = _recipe(rid)
		var cyc_s: float = float(r.cycle_ticks) / float(fd.tick_hz)
		var per_machine: float = 1.0 / cyc_s
		var lots_per_machine: float = per_machine * t.logs / t.cycles[rid]
		var have_n: int = counts.get(rid, 0)
		cap = minf(cap, float(have_n) * lots_per_machine)
	return cap if cap < INF else 0.0


## Anzahl Kraftwerke für Leistung [param mw] (mit Reserve).
func plant_count(level: int, mw: float) -> int:
	var pl: DefsFactory3.PartDef = fd.part(PLANT[level])
	return maxi(ceili(mw * 1.15 / (float(pl.power_kw) / 1000.0) - 1e-9), 1)


## Stückpreis des [param owned]-ten Teils vom Typ [param type] (Maschinen und Kraftwerke an den
## Ankern unverändert, sonst mit [constant NON_ANCHOR_SCALE]).
func unit_price(type: String, owned: int) -> float:
	var pd: DefsFactory3.PartDef = fd.part(type)
	var scale: float = 1.0 if pd.is_machine() or pd.is_plant() else NON_ANCHOR_SCALE
	var p: float = pd.base_cost * pow(pd.cost_growth, owned)
	if pd.free_first:
		p = 0.0 if owned <= 0 else pd.base_cost * pow(pd.cost_growth, owned - 1)
	return p * scale


## Kosten für den Übergang von [param have] auf [param want] (negativ = Erstattung).
func _delta_cost(have: Dictionary[String, int], want: Dictionary[String, int]) -> float:
	var keys: Dictionary[String, bool] = {}
	for k: String in have:
		keys[k] = true
	for k: String in want:
		keys[k] = true
	var total: float = 0.0
	for k: String in keys:
		var a: int = have.get(k, 0)
		var b: int = want.get(k, 0)
		for i: int in range(a, b):
			total += unit_price(k, i)
		for i: int in range(b, a):
			total -= unit_price(k, i)
	return total


## Zählt die Teile nach Typ (Maschinen aus Rezepten, Kraftwerke, Lager, Stationen, Annahmen).
func _types(
	counts: Dictionary[String, int], pl: Dictionary[String, int]
) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	for rid: String in counts:
		var m: String = _recipe(rid).machine
		out[m] = out.get(m, 0) + counts[rid]
	for k: String in pl:
		out[k] = pl[k]
	return out


# --- Schritt im Runner ---------------------------------------------------------------------------


func _ws() -> float:
	return Factory.world_stems(runner.conc, runner._neutral_trees_per_s(), runner.state.felled)


## Sekunden bis zur nächsten Entscheidung (0 = nichts zu tun). Wird bei jedem Besuch gerufen.
func step() -> float:
	var st: GameState = runner.state
	var t: float = st.play_time_s
	while level_s.size() <= st.refinement_level:
		level_s.append(t)
	if ready_at >= 0.0 and t >= ready_at:
		built_level = pending_level
		ready_at = -1.0
	apply()
	var level: int = st.refinement_level
	if level < 1:
		return 0.0
	var prof: BalanceRunner.Profile = runner.profile
	if t - runner._refined_at.get(level, 0.0) < prof.build_delay_s or ready_at >= 0.0:
		return 0.0
	var lots: float = _ws() / float(fd.lot_stems)
	var nd: Need = unit_tree(level)
	var want_cap: float = lots * _forecast
	var need_new: bool = built_level < level
	var short: bool = (cap_lots < lots * _trigger) and t - last_build_s >= _gap_s
	if not need_new and not short:
		return 0.0
	if short and runner.rng.randf() < prof.skip_full_prob and not need_new:
		last_build_s = t
		return 0.0
	return _build(nd, level, want_cap, t)


## Plant und kauft den Ausbau für [param level] auf Losrate [param lots]; gibt die Wartezeit auf
## das Geld zurück (0 = gebaut).
func _build(nd: Need, level: int, lots: float, t: float) -> float:
	var want: Dictionary[String, int] = target_machines(nd, lots)
	var top_rate: float = lots * _ratio / maxf(nd.logs, 1e-12)
	var mw: float = nd.power_mw * top_rate
	var want_plants: Dictionary[String, int] = {PLANT[level]: plant_count(level, mw)}
	var items_s: float = top_rate * nd.items
	var route_len: float = ROAD_HARBOR_M if level >= HARBOR_LEVEL else ROAD_TRADER_M
	var van: FactoryLogistics.Route = FactoryLogistics.Route.make(
		0,
		"trader",
		1,
		FactoryLogistics.route(FactoryLogistics.RoadGraph.line(OFF_ROAD_M, route_len), 0, 2)
	)
	var want_vans: int = maxi(ceili(items_s / van.items_per_s(fd.tick_hz) * _van_factor), 1)
	var want_stations: int = maxi(ceili(items_s / 5.0), 1)
	var want_intakes: int = clampi(ceili(lots / 6.0), 1, REAL_INTAKES)
	var have_t: Dictionary[String, int] = _types(machines, plants)
	var want_t: Dictionary[String, int] = _types(want, want_plants)
	have_t["intake"] = intakes
	want_t["intake"] = maxi(intakes, want_intakes)
	have_t["storage_s"] = stations
	want_t["storage_s"] = maxi(stations, want_stations)
	have_t["truck_station"] = stations
	want_t["truck_station"] = maxi(stations, want_stations)
	var cost: float = _delta_cost(have_t, want_t)
	var belts: int = 0
	var n_machines: int = 0
	for rid: String in want:
		var owned: int = machines.get(rid, 0)
		var added: int = maxi(want[rid] - owned, 0)
		n_machines += added
		belts += added * SimModules.BELT_FIELDS_PER_MACHINE
	cost += float(belts) * unit_price("belt", 0)
	for v: int in range(vans, maxi(vans, want_vans)):
		cost += 1500.0 * pow(1.25, v) * NON_ANCHOR_SCALE
	if cost < 0.0:
		cost = 0.0
	var st: GameState = runner.state
	if cost > st.capital:
		var inc: float = runner._income()
		return clampf(
			(cost - st.capital) / inc if inc > 0.0 else runner.profile.max_step_s,
			BalanceRunner.MIN_STEP_S,
			runner.profile.max_step_s
		)
	st.capital -= cost
	spend += cost
	runner.result.factory_spend += cost
	runner.result.total_spend += cost
	if runner.result.unlock_s(defs.producers.size() - 1) < 0.0:
		runner.result.spend_before_p10 += cost
		runner.result.factory_spend_before_p10 += cost
	machines = want
	plants = want_plants
	vans = maxi(vans, want_vans)
	stations = maxi(stations, want_stations)
	intakes = maxi(intakes, want_intakes)
	tree = nd
	var sec: float = _build_seconds(n_machines, belts, level)
	busy_until = t + sec
	ready_at = busy_until
	pending_level = level
	last_build_s = t
	build_total_s += sec
	build_times.append(t)
	runner.result.build_s["f3_%d_%d" % [level, build_times.size()]] = t
	cap_lots = capacity(nd, machines)
	return 0.0


func _build_seconds(n_machines: int, belts: int, level: int) -> float:
	var f: float = BUILD_S_PER_MACHINE * float(n_machines) + BUILD_S_PER_BELT * float(belts)
	if runner.profile.name == "aktiv" and level >= 3:
		f *= BLUEPRINT_SHARE + (1.0 - BLUEPRINT_SHARE) * 0.5
	return f


## true, solange der Spieler baut (kein Hand-Einkommen).
func busy(t: float) -> bool:
	return t < busy_until


# --- Wirkung auf die Wirtschaft ------------------------------------------------------------------


## Setzt Kapazität je Stufe aus Auslastung und Überlauf (Brücke zum alten Preispfad).
func apply() -> void:
	var st: GameState = runner.state
	var caps: PackedFloat64Array = st.factory.cap
	for k: int in caps.size():
		caps[k] = 0.0
	var ws: float = _ws()
	_last_ws = ws
	if tree == null or offline or built_level < 1:
		st.factory.cap = caps
		st.factory.demand_mw = 0.0
		st.factory.supply_mw = 0.0
		st.factory.phi = 1.0
		return
	var lv: int = clampi(built_level, 1, TOP.size() - 1)
	var level: int = clampi(st.refinement_level, 1, TOP.size() - 1)
	var nd: Need = unit_tree(lv)
	var lots: float = ws / float(fd.lot_stems)
	var cap: float = capacity(nd, machines)
	cap_lots = cap
	var done: float = minf(lots, cap)
	var over: float = maxf(lots - cap, 0.0)
	var raw: float = FactoryLogistics.raw_unit(fd, level)
	var e_lot: float = nd.value / maxf(nd.logs, 1e-12)
	var sale: float = (done * e_lot + over * raw) / maxf(lots, 1e-12)
	var scale: float = defs.refinements[0].price_per_tree / maxf(fd.stage_price[0], 1e-12)
	var raw_old: float = Factory.price_without_factory(defs, level)
	var full_old: float = defs.refinements[level].price_per_tree
	var u: float = clampf((sale * scale - raw_old) / maxf(full_old - raw_old, 1e-12), 0.0, 1.0)
	_diag = PackedFloat64Array([u, lots, cap])
	for k: int in range(1, mini(level, 8) + 1):
		caps[k] = u * ws
	st.factory.cap = caps
	st.factory.demand_mw = nd.power_mw * done / maxf(nd.logs, 1e-12)
	st.factory.supply_mw = st.factory.demand_mw
	st.factory.phi = 1.0


## Offline-Pause: Das Werk steht (Abschnitt 5.6), die Kapazität fällt auf 0.
func set_offline(on: bool) -> void:
	offline = on
	apply()
	runner.eco.factory_latch(runner.state, runner._mods)


## Pro Zeitschritt: Überlauf, Werksanteil und Lager-Auslastung festhalten; bei > 10 % Änderung
## des Zulaufs neu rechnen (Ereignisgrenze wie die frühere Schichtmeldung).
func track(dt: float) -> void:
	var ws: float = _ws()
	if _last_ws <= 0.0 or absf(ws - _last_ws) > 0.1 * _last_ws:
		apply()
	if tree == null or built_level < 1:
		return
	var lots: float = ws / float(fd.lot_stems)
	if lots > 1e-12:
		var share: float = maxf(lots - cap_lots, 0.0) / lots
		if runner.state.refinement_level >= HARBOR_LEVEL:
			overflow_weighted += share * dt
			overflow_time += dt
	_track_share(dt)
	var items_s: float = minf(lots, cap_lots) / maxf(tree.logs, 1e-12) * tree.items
	var route_len: float = ROAD_HARBOR_M if built_level >= HARBOR_LEVEL else ROAD_TRADER_M
	var van: FactoryLogistics.Route = FactoryLogistics.Route.make(
		0,
		"trader",
		vans,
		FactoryLogistics.route(FactoryLogistics.RoadGraph.line(OFF_ROAD_M, route_len), 0, 2)
	)
	if items_s > van.items_per_s(fd.tick_hz) * 1.0001:
		van_short_s += dt
		max_van_short_s = maxf(max_van_short_s, van_short_s)
	else:
		van_short_s = 0.0


## Werksanteil am Einkommen im 30-min-Fenster: Einkommen über dem Rohholzpreis / gesamt.
func _track_share(dt: float) -> void:
	var st: GameState = runner.state
	var lvl: int = st.refinement_level
	var price: float = runner.eco.price_per_tree(st, runner._mods)
	var base: float = Factory.price_without_factory(defs, lvl) * runner._mods.price_mult
	var auto: float = runner.eco.income_per_second(st, runner._mods) * dt
	var hand: float = runner._hand_income(runner._mods) * dt
	var fac: float = auto * (1.0 - base / price) if price > 0.0 else 0.0
	_share_win_fac += maxf(fac, 0.0)
	_share_win_all += auto + hand
	_share_level = lvl
	if st.play_time_s >= _share_win_end:
		var sh: float = _share_win_fac / maxf(_share_win_all, 1e-12)
		share_log.append(
			PackedFloat64Array(
				[_share_win_end, float(_share_level), sh, _diag[0], _diag[1], _diag[2]]
			)
		)
		_share_win_end += 1800.0
		_share_win_fac = 0.0
		_share_win_all = 0.0


## Kennzahlen für die Asserts W1–W4, W9–W11 ins Ergebnis.
func finish(res: BalanceRunner.Result) -> void:
	res.f3 = {
		"build_total_s": build_total_s,
		"build_times": build_times,
		"spend": spend,
		"overflow_share": overflow_weighted / maxf(overflow_time, 1e-12),
		"overflow_time": overflow_time,
		"max_van_short_s": max_van_short_s,
		"share_log": share_log,
		"level_s": level_s,
		"machines": machines.duplicate(),
		"plants": plants.duplicate(),
		"vans": vans,
	}
