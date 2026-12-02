class_name BalanceForestry
extends RefCounted
## Plantage im Balancing-Simulator (M5.8 B2, `docs/FORTSCHRITT.md` 7.4, 12.3 G10): einfache Regel
## für Forst-Personal. Ab Rang [constant MIN_RANK] (K2) wird der Knoten „Gärtner anheuern“
## gekauft; danach heuert das Profil Gärtner/Raupen (Pflanzen) und Erntetrupps (Ernte) so, dass
## Pflanz- und Erntemenge zusammenpassen, solange der Plantagenanteil am Einkommen unter dem
## Ziel der Phase liegt ([method target_share]). Die Handernte des Spielers wird nicht
## nachgebildet (nur Erntetrupps ernten im Simulator).

## Frühester Rang (K2: Gärtner, `docs/FORTSCHRITT.md` 7.4).
const MIN_RANK: int = 2
## Zielanteil am Einkommen (mit der Fabrik F3 zum Rohholzpreis gerechnet, der Werkserlös zählt
## nicht): bis P4, P5 bis P7, ab P8 (Mitte 5–12 %, spät 15–30 %).
const SHARE_EARLY: float = 0.06
const SHARE_MID: float = 0.05
const SHARE_LATE: float = 0.3
## Deckel des Anteils (G10).
const SHARE_CAP: float = 0.40
## Höchstens so viele Einheiten je Kauf (Stapel).
const MAX_BATCH: int = 10


## Zielanteil der Plantage am Einkommen in der Phase [param tier] (gekaufte Stufen).
static func target_share(tier: int) -> float:
	if tier >= 8:
		return SHARE_LATE
	if tier >= 5:
		return SHARE_MID
	return SHARE_EARLY


## true, wenn kein Urwald mehr steht (Front am Urwald-Ende).
static func urwald_gone(rn: BalanceRunner) -> bool:
	var conc: Concession = rn.eco.concession(rn.state)
	return conc.world_felled(rn.state.felled) >= conc.urwald_world() - 1.0


## Das Finale läuft (nur solange Urwald steht, [method Simulation.urwald_exhausted]).
static func finale_live(rn: BalanceRunner) -> bool:
	return rn.sim.is_finale_active(rn.state)


## Der Forst-Knoten „Gärtner anheuern“ (Freischaltung).
static func is_gate(u: Defs.UpgradeDef) -> bool:
	return u.id == SkillHire.GARDENER_NODE


## true, wenn das Profil den Forst-Knoten [param u] erwägt (ab Rang K2, wenn es Forst kauft).
static func wants(rn: BalanceRunner) -> bool:
	return rn.profile.buys_forest and rn.state.progress.rank >= MIN_RANK


## Nächstes Forst-Kaufangebot (Stapel in `result.haul.batch`) oder null.
static func offer(rn: BalanceRunner) -> BalanceRunner.Candidate:
	var f: DefsProgress.ForestryDef = rn.defs.progress.forestry
	if not f.enabled or not rn.profile.buys_forest or rn.state.progress.rank < MIN_RANK:
		return null
	if not rn.state.has_upgrade(SkillHire.GARDENER_NODE):
		return null
	var staff: Dictionary = rn.state.progress.plantation.staff
	var pr: float = Plantation.plant_rate(f, staff)
	var hr: float = Plantation.harvest_rate(f, staff)
	var total: float = rn._income()
	if rn.f3 != null:
		# Mit der Fabrik F3 bringt die Plantage Rohholzpreis (Händler), das Werk-Einkommen läge als
		# Nenner weit darüber: gemessen wird am Einkommen zum Rohholzpreis.
		total -= rn.f3.income_delta(rn._mods)
	var share: float = BalanceLogistics.plant_income(rn, rn._mods) / maxf(total, 1e-12)
	# Ist der Urwald erschöpft (FORTSCHRITT 7.5), liefert nur noch die Plantage: dann gilt kein Ziel-
	# anteil mehr, das Profil baut sie aus, solange es zahlen kann.
	if not urwald_gone(rn) and share >= minf(target_share(BalanceLogistics.tier(rn)), SHARE_CAP):
		return null
	var pick: SkillHire.Kind = _pick(rn, f, pr > 0.0 and hr < pr)
	if pick == null:
		return null
	var fk: DefsProgress.ForestryKind = _def(f, pick.id)
	var want: int = 1
	if fk.plant_rate > 0.0 and hr > pr:
		want = ceili((hr - pr) / fk.plant_rate)
	var n: int = clampi(want, 1, mini(MAX_BATCH, pick.max_count - SkillHire.count(rn.state, pick)))
	while (
		n > 1
		and SkillHire.price(rn.state, pick, n) > rn.state.capital * BalanceLogistics.BUDGET_SHARE
	):
		n -= 1
	rn.result.haul.batch[pick.id] = n
	return rn._make(BalanceRunner.KIND_HIRE, pick.id, SkillHire.price(rn.state, pick, n))


## Passende Art: Erntetrupp, wenn mehr gepflanzt als geerntet wird, sonst die Pflanz-Einheit mit
## dem besten Preis je Pflanzrate.
static func _pick(rn: BalanceRunner, f: DefsProgress.ForestryDef, harvest: bool) -> SkillHire.Kind:
	var best: SkillHire.Kind = null
	var best_cost: float = INF
	for k: SkillHire.Kind in SkillHire.kinds(rn.defs, SkillTree.PATH_FORESTRY):
		if (
			SkillHire.count(rn.state, k) >= k.max_count
			or not SkillHire.unlocked(rn.defs, rn.state, k)
		):
			continue
		var fk: DefsProgress.ForestryKind = _def(f, k.id)
		var rate: float = fk.harvest_rate if harvest else fk.plant_rate
		if rate <= 0.0:
			continue
		var cost: float = SkillHire.price(rn.state, k, 1) / rate
		if cost < best_cost:
			best_cost = cost
			best = k
	return best


static func _def(f: DefsProgress.ForestryDef, id: String) -> DefsProgress.ForestryKind:
	for k: DefsProgress.ForestryKind in f.kinds:
		if k.id == id:
			return k
	return null
