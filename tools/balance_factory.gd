class_name BalanceFactory
extends RefCounted
## Daten-Asserts der Holzwirtschaft für den Simulator (M5.7 Teil 1, `docs/HOLZWIRTSCHAFT.md`
## 10.2): F1 (Vollausbau jeder Stufe ≥ Mindestkapazität mit eigener Stromversorgung),
## F2 (Gesamtwerk P9 trägt wS auf allen Stufen, φ = 1, Obergrenze der Teile) und F7 (Preis ohne
## Werk bei P8). Gibt je Prüfung {text, ok, value, limit} zurück.


static func static_checks(
	defs: Defs, f1_min: float, f2_ws: float, f7_max: float
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not Factory.enabled(defs):
		return out
	var all: FactoryLayout = FactoryLayout.new()
	var worst: float = INF
	var worst_id: String = ""
	var phi_ok: bool = true
	for k: int in range(1, defs.refinements.size() - 1):
		var id: String = Factory.blueprint_id(defs, k, Factory.SIZE_FULL)
		var l: FactoryLayout = FactoryLayout.new()
		for e: FactoryLayout.Entity in Factory.blueprint_cells(defs, id):
			l.add(e)
			all.add(FactoryLayout.Entity.from_array(e.to_array()))
		var r: FactoryFlow.Result = FactoryFlow.solve(
			defs.factory, l, FactoryFlow.Context.for_level(defs.factory, k)
		)
		phi_ok = phi_ok and r.phi >= 1.0 - 1e-9
		if r.cap(k) < worst:
			worst = r.cap(k)
			worst_id = id
	(
		out
		. append(
			{
				"text":
				(
					"F1 Musterwerke: kleinste Kapazität %.0f St/s (%s), Strom aus eigener Kette"
					% [worst, worst_id]
				),
				"ok": worst >= f1_min and phi_ok,
				"value": worst,
				"limit": ">= %.0f, φ = 1" % f1_min,
			}
		)
	)
	var last: int = defs.refinements.size() - 1
	var rall: FactoryFlow.Result = FactoryFlow.solve(
		defs.factory, all, FactoryFlow.Context.for_level(defs.factory, last)
	)
	var low: float = INF
	for k: int in range(1, DefsFactory.STAGES):
		low = minf(low, rall.cap(k))
	var n: int = all.entities.size()
	(
		out
		. append(
			{
				"text":
				(
					"F2 Gesamtwerk P9: %d Teile, kleinste Stufe %.0f St/s, φ %.2f, %.0f von %.0f MW"
					% [n, low, rall.phi, rall.demand_mw, rall.supply_mw]
				),
				"ok": low >= f2_ws and rall.phi >= 1.0 - 1e-9 and n <= defs.factory.max_entities,
				"value": low,
				"limit": ">= %.0f St/s, φ = 1, <= %d Teile" % [f2_ws, defs.factory.max_entities],
			}
		)
	)
	var share: float = Factory.price_without_factory(defs, 7) / defs.refinements[7].price_per_tree
	(
		out
		. append(
			{
				"text": "F7 Preis ohne Werk bei P8: %.1f %%" % (share * 100.0),
				"ok": share <= f7_max,
				"value": share,
				"limit": "<= %.0f %%" % (f7_max * 100.0),
			}
		)
	)
	return out


## Bau des alten Werks (F2) im Simulator: Musterwerke je Stufe ([param r] = Runner); gibt die
## Wartezeit auf das Geld zurück (0 = nichts zu tun).
static func build_old(r: BalanceRunner) -> float:
	var defs: Defs = r.defs
	var state: GameState = r.state
	var profile: BalanceRunner.Profile = r.profile
	if not Factory.enabled(defs):
		return 0.0
	var t: float = state.play_time_s
	for k: int in range(1, state.refinement_level + 1):
		if t - r._refined_at.get(k, 0.0) < profile.build_delay_s:
			continue
		var base: String = Factory.blueprint_id(defs, k, Factory.SIZE_BASE)
		if base == "" or r._built.has(base):
			continue
		var cost: float = Factory.blueprint_cost(defs, state, base)
		if cost <= 0.0:
			r._built[base] = true
			continue
		if cost <= state.capital:
			place_old(r, base, cost)
			continue
		var income: float = r._income()
		return clampf(
			(cost - state.capital) / income if income > 0.0 else profile.max_step_s,
			BalanceRunner.MIN_STEP_S,
			profile.max_step_s
		)
	for k: int in range(1, state.refinement_level + 1):
		if t - r._refined_at.get(k, 0.0) < profile.build_delay_s:
			continue
		if not r._skip_full.has(k):
			r._skip_full[k] = r.rng.randf() < profile.skip_full_prob
		if r._skip_full[k]:
			continue
		var full: String = Factory.blueprint_id(defs, k, Factory.SIZE_FULL)
		if full == "" or r._built.has(full):
			continue
		var cost: float = Factory.blueprint_cost(defs, state, full)
		if cost <= 0.0:
			r._built[full] = true
		elif cost <= state.capital * BalanceRunner.FULL_CAPITAL_SHARE:
			place_old(r, full, cost)
	return 0.0


static func place_old(r: BalanceRunner, id: String, cost: float) -> void:
	var defs: Defs = r.defs
	var state: GameState = r.state
	var why: String = Factory.place_cells(defs, state, Factory.blueprint_cells(defs, id))
	if why != FactoryLayout.OK:
		push_error("BalanceRunner: Musterwerk %s: %s" % [id, why])
		return
	Factory.refresh(defs, state)
	r.eco.factory_latch(state, r._mods)
	r.result.factory_spend += cost
	r.result.total_spend += cost
	if r.result.unlock_s(defs.producers.size() - 1) < 0.0:
		r.result.spend_before_p10 += cost
		r.result.factory_spend_before_p10 += cost
	if not r.result.build_s.has(id):
		r.result.build_s[id] = state.play_time_s
