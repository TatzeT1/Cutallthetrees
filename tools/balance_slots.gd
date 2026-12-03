class_name BalanceSlots
extends RefCounted
## Fabrik-Umbau Paket C: Simulator-Bewertung der Platz-Upgrades (Effekt `producer_slots_add`).
## Ein Platz-Upgrade ändert für sich kein Einkommen; sein Wert ist das Einkommen der Einheiten, die
## es auf der besten vollen Stufe erst möglich macht. Ohne volle Stufe ist der Wert 0 (der Bot
## kauft es dann nicht). Reine Logik für den [BalanceRunner].


## Einkommenszuwachs des Platz-Upgrades [param u] bei Einkommen [param base]; −1, wenn [param u]
## kein Platz-Upgrade ist.
static func gain(r: BalanceRunner, u: Defs.UpgradeDef, base: float) -> float:
	var add: int = ProducerSlots.slots_added(u)
	if add <= 0:
		return -1.0
	var best: float = 0.0
	for p: Defs.ProducerDef in r.defs.producers:
		if (
			not r.eco.is_producer_unlocked(r.state, p.id)
			or ProducerSlots.left(r.defs, r.state, p.id) > 0
		):
			continue
		var have: int = r.state.get_bought(p.id)
		r.state.bought[p.id] = have + add
		var after: float = r._income()
		r.state.bought[p.id] = have
		best = maxf(best, after - base)
	return best
