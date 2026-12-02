class_name BalanceLogistics
extends RefCounted
## Holzlogistik im Balancing-Simulator (M5.8 B2, `docs/FORTSCHRITT.md` 6): Kaufregel der Abholer
## (Kandidaten-Art [constant BalanceRunner.KIND_HIRE]), Bewertung des Einkommens mit dem
## Abholer-Engpass, Zähler für G8 bis G10 und die CSV-Spalten.
##
## Regel: Die Kapazität soll mindestens [constant TARGET_COVER] × die Produktion der Crews
## (Stämme/s) betragen (bei wachsendem Rückstand bis [constant TARGET_COVER_MAX]). Was darüber
## fehlt, geht zum Notabholungs-Satz verloren; daraus folgt der Nutzen einer Einheit
## ([method hire_income]), der gierige Käufer wählt dadurch die günstigste Einheit je St/s.
## Es werden nur öffentliche Schnittstellen des Kerns gelesen ([SkillHire], [HaulSim],
## [LogPiles]), damit die Regel auch mit anderen Abholer-Modellen gilt.

const CSV_COLUMNS: PackedStringArray = [
	"backlog_st",
	"haul_cap",
	"delivered_st",
	"rush_value",
	"haul_spent",
	"plant_count",
	"plant_income",
]
## Kapazität gegenüber der Produktion: Ziel und Obergrenze bei großem Rückstand.
const TARGET_COVER: float = 1.1
const TARGET_COVER_MAX: float = 1.5
## Rückstand (s Produktion), ab dem das Ziel auf [constant TARGET_COVER_MAX] steigt.
const BACKLOG_FULL_S: float = 600.0
## Abstand der Stichproben der Abholer-/Personalzahlen (s).
## Anteil des Kapitals, bis zu dem ein Stapel gekauft wird.
const BUDGET_SHARE: float = 0.2
const COUNT_EVERY_S: float = 600.0
const CAP_SHOWN_MAX: float = 1.0e12
## Mittlerer Wertanteil einer Plantagenernte abzüglich Setzling (grobe Näherung).
const PLANT_NET_SHARE: float = 0.7

# --- Zähler ---------------------------------------------------------------------------------


## Läuft nach jedem Zeitschritt: Takt des Spielstands, Rückstand, Einkommen je Phase.
static func track(rn: BalanceRunner, dt: float) -> void:
	var st: BalanceHaulStats = rn.result.haul
	st.tick_acc += dt
	var n: int = floori(st.tick_acc / Simulation.TICK_DT + 1e-6)
	rn.state.sim_tick += n
	st.tick_acc -= float(n) * Simulation.TICK_DT
	if st.phase_income.is_empty():
		var size: int = rn.defs.producers.size() + 1
		st.phase_income.resize(size)
		st.phase_plant.resize(size)
		st.phase_s.resize(size)
		st.phase_c.resize(size)
		st.phase_cp.resize(size)
	var ph: int = tier(rn)
	var total: float = rn.result.hand_income + rn.result.auto_income
	var earned: float = rn.state.progress.plantation.earned
	var c_tot: float = rn.eco.concession(rn.state).raw_world(rn.state.felled)
	var c_pl: float = rn.state.progress.plant_world
	st.phase_c[ph] += c_tot - st.last_c
	st.phase_cp[ph] += c_pl - st.last_cp
	st.last_c = c_tot
	st.last_cp = c_pl
	st.phase_income[ph] += total - st.last_total
	st.phase_plant[ph] += earned - st.last_plant
	st.phase_s[ph] += dt
	if rn.result.first_producer_s >= 0.0:
		st.zero_run_s = st.zero_run_s + dt if total - st.last_total <= 1e-12 else 0.0
		st.zero_income_s = maxf(st.zero_income_s, st.zero_run_s)
	st.last_total = total
	st.last_plant = earned
	var prod: float = crew_stems(rn, rn._mods)
	if prod > 0.0 and not rn.sim.is_finished(rn.state):
		var b: float = rn.state.progress.piles.backlog_st / prod
		st.backlog_s_weighted += b * dt
		st.backlog_time_s += dt
		st.backlog_max_s = maxf(st.backlog_max_s, b)


## Verbucht einen Kauf (Abholer-Einheiten und Logistik-Knoten zählen als Logistik).
static func note_buy(rn: BalanceRunner, c: BalanceRunner.Candidate) -> void:
	var st: BalanceHaulStats = rn.result.haul
	var logistic: bool = false
	if c.kind == BalanceRunner.KIND_HIRE:
		st.hires += 1
		logistic = not is_forestry(rn.defs, c.id)
		if not st.first_buy_s.has(c.id):
			st.first_buy_s[c.id] = rn.state.play_time_s
	elif c.kind == BalanceRunner.KIND_UPGRADE:
		logistic = rn.defs.get_upgrade(c.id).path == DefsProgress.PATH_LOGISTICS
	if not logistic:
		return
	st.haul_spent += c.cost
	if rn.result.unlock_s(rn.defs.producers.size() - 1) < 0.0:
		st.haul_spent_before_p10 += c.cost


## CSV-Werte der Spalten [constant CSV_COLUMNS] (und Stichprobe der Zahlen).
static func row(rn: BalanceRunner) -> PackedFloat64Array:
	var st: BalanceHaulStats = rn.result.haul
	var t: float = rn.state.play_time_s
	var piles: LogPiles = rn.state.progress.piles
	var plant: Plantation = rn.state.progress.plantation
	var cap: float = rn.sim.haul.capacity(rn.state, rn._mods)
	var dt: float = maxf(t - st.row_t, 1e-9)
	var rate: float = (plant.earned - st.row_plant) / dt
	st.row_t = t
	st.row_plant = plant.earned
	if t >= st.next_count_s:
		st.next_count_s = t + COUNT_EVERY_S
		var sample: PackedFloat64Array = [t]
		for path: String in [SkillTree.PATH_LOGISTICS, SkillTree.PATH_FORESTRY]:
			for k: SkillHire.Kind in SkillHire.kinds(rn.defs, path):
				sample.append(float(SkillHire.count(rn.state, k)))
		st.counts.append(sample)
	return [
		piles.backlog_st,
		minf(cap, CAP_SHOWN_MAX),
		piles.delivered_st,
		piles.subcontracted_value,
		st.haul_spent,
		float(plant.count()),
		rate,
	]


# --- Bewertung -------------------------------------------------------------------------------


## Zahl der Produzentenstufen, die schon gekauft wurden (0 bis 10).
static func tier(rn: BalanceRunner) -> int:
	var n: int = 0
	for i: int in rn.defs.producers.size():
		if rn.state.get_bought(rn.defs.producers[i].id) > 0:
			n = i + 1
	return n


## Stämme/s, die die Crews jetzt in den Rückstand legen (Weltstämme).
static func crew_stems(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	var rate: float = rn.eco.trees_per_second(rn.state, m)
	return rn.defs.progress.haulers.logs_per_tree * rn.conc.world_rate(rate, rn.state.felled)


## Stämme/s der Plantagenernte (Erntetrupps).
static func plant_stems(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	if not rn.defs.progress.forestry.enabled:
		return 0.0
	var f: DefsProgress.ForestryDef = rn.sim.haul.forestry_def(m)
	var hr: float = Plantation.harvest_rate(f, rn.state.progress.plantation.staff)
	return hr * rn.defs.progress.haulers.logs_per_tree


## Geerntete Bäume/s im Beharrungszustand: das Kleinste aus Pflanz-Rate, Ernte-Rate und dem, was
## die Pflanzfläche hergibt (Plätze / Wachstumszeit bei der Gleichgewichts-Bodenqualität).
static func plant_flow(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	var f: DefsProgress.ForestryDef = rn.sim.haul.forestry_def(m)
	var staff: Dictionary = rn.state.progress.plantation.staff
	var steady: float = minf(Plantation.plant_rate(f, staff), Plantation.harvest_rate(f, staff))
	var cap: int = rn.sim.haul.plant_slots(rn.state, f)
	if cap >= 0 and steady > 0.0:
		var t: float = Plantation.steady_ripe_s(f, 1.0, m.haul.soil_wear_mult, m.haul.soil_recovery)
		steady = minf(steady, float(cap) / t)
	return steady


## Weltbaum-Äquivalente je Sekunde, die die Plantage zum Ziel beiträgt.
static func plant_world_rate(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	if not rn.defs.progress.forestry.enabled:
		return 0.0
	var f: DefsProgress.ForestryDef = rn.sim.haul.forestry_def(m)
	return plant_flow(rn, m) * f.world_weight * m.haul.plantation_price_mult


## Einkommen der Plantage im Beharrungszustand in $/s (Näherung für die Kaufbewertung).
static func plant_income(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	if not rn.defs.progress.forestry.enabled:
		return 0.0
	var f: DefsProgress.ForestryDef = rn.sim.haul.forestry_def(m)
	var steady: float = plant_flow(rn, m)
	if not steady > 0.0:
		return 0.0
	var price: float = rn.eco.price_per_tree(rn.state, m)
	var full: float = Plantation.full_value(
		f, rn.conc.factor(rn.state.felled), m.haul.plantation_price_mult
	)
	return steady * full * price * PLANT_NET_SHARE


## Anteil des Einkommens, der den Händler über Abholer erreicht (Rest zum Notabholungs-Satz,
## [member DefsProgress.HaulersDef.rush_factor]); 1 ohne Abholer-Daten.
static func efficiency(rn: BalanceRunner, m: Economy.Modifiers) -> float:
	if not rn.sim.haul.hauling():
		return 1.0
	var cap: float = rn.sim.haul.capacity(rn.state, m)
	if is_inf(cap):
		return 1.0
	var prod: float = crew_stems(rn, m) + plant_stems(rn, m)
	if not prod > 0.0:
		return 1.0
	var s: float = clampf(cap / target_capacity(rn, prod), 0.0, 1.0)
	var rush: float = rn.defs.progress.haulers.rush_factor
	return s + rush * (1.0 - s)


## Einkommen für die Kaufbewertung: Crews plus Plantage, mit Abholer-Engpass.
static func scaled_income(rn: BalanceRunner, crew_income: float, m: Economy.Modifiers) -> float:
	return (crew_income + plant_income(rn, m)) * efficiency(rn, m)


# --- Kandidaten ------------------------------------------------------------------------------


static func is_forestry(defs: Defs, kind_id: String) -> bool:
	for k: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
		if k.id == kind_id:
			return true
	return false


static func find_kind(defs: Defs, kind_id: String) -> SkillHire.Kind:
	for path: String in [SkillTree.PATH_LOGISTICS, SkillTree.PATH_FORESTRY]:
		for k: SkillHire.Kind in SkillHire.kinds(defs, path):
			if k.id == kind_id:
				return k
	return null


## Kaufangebote: Abholer (die Art mit dem besten Preis je St/s, in so vielen Stücken, wie bis zum
## Ziel der Kapazität fehlen) und die Forst-Regel ([BalanceForestry]).
static func offers(rn: BalanceRunner) -> Array[BalanceRunner.Candidate]:
	var out: Array[BalanceRunner.Candidate] = []
	var h: BalanceRunner.Candidate = _hauler_offer(rn) if rn.profile.buys_crews else null
	if h != null:
		out.append(h)
	var f: BalanceRunner.Candidate = BalanceForestry.offer(rn)
	if f != null:
		out.append(f)
	return out


## Zielkapazität (St/s) bei der Produktion [param prod] und dem Rückstand der Polter.
static func target_capacity(rn: BalanceRunner, prod: float) -> float:
	var backlog_s: float = rn.state.progress.piles.backlog_st / prod
	var full: float = clampf(backlog_s / BACKLOG_FULL_S, 0.0, 1.0)
	return lerpf(TARGET_COVER, TARGET_COVER_MAX, full) * prod


static func _hauler_offer(rn: BalanceRunner) -> BalanceRunner.Candidate:
	if not rn.sim.haul.hauling():
		return null
	var prod: float = crew_stems(rn, rn._mods) + plant_stems(rn, rn._mods)
	var cap: float = rn.sim.haul.capacity(rn.state, rn._mods)
	if not prod > 0.0 or is_inf(cap):
		return null
	var need: float = target_capacity(rn, prod) - cap
	if not need > 0.0:
		return null
	var mult: float = rn._mods.haul.hauler_mult
	var hd: DefsProgress.HaulersDef = rn.defs.progress.haulers
	var dist: float = rn.sim.haul.front_distance(rn.state, rn.state.felled, hd)
	var pick: SkillHire.Kind = null
	var pick_rate: float = 0.0
	var best: float = INF
	for hk: DefsProgress.HaulerKind in rn.defs.progress.haulers.kinds:
		var k: SkillHire.Kind = find_kind(rn.defs, hk.id)
		if (
			SkillHire.count(rn.state, k) >= k.max_count
			or not SkillHire.unlocked(rn.defs, rn.state, k)
		):
			continue
		var per: float = SkillHire.price(rn.state, k, 1) / (hk.rate_at(dist) * mult)
		if per < best:
			best = per
			pick = k
			pick_rate = hk.rate_at(dist) * mult
	if pick == null:
		return null
	var room: int = pick.max_count - SkillHire.count(rn.state, pick)
	var n: int = clampi(ceili(need / pick_rate), 1, room)
	while n > 1 and SkillHire.price(rn.state, pick, n) > rn.state.capital * BUDGET_SHARE:
		n -= 1
	rn.result.haul.batch[pick.id] = n
	return rn._make(BalanceRunner.KIND_HIRE, pick.id, SkillHire.price(rn.state, pick, n))


## Kauft das Angebot [param c] in der Stapelgröße, die das Angebot gewählt hat.
static func buy(rn: BalanceRunner, c: BalanceRunner.Candidate) -> bool:
	var k: SkillHire.Kind = find_kind(rn.defs, c.id)
	if k == null:
		return false
	var n: int = rn.result.haul.batch.get(c.id, 1) as int
	return SkillHire.buy(rn.defs, rn.state, k, n)
