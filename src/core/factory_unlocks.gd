class_name FactoryUnlocks
extends RefCounted
## Freigeschaltete Werks-Knoten aus dem Pfad „Fabrik“ (M5.9 Teil 3, Paket F; Konzept
## `docs/HOLZWIRTSCHAFT.md` 8): Produktlinien (Veredelungen ab Stufe 1, ihre ID steht in
## `factory3.unlocks`) und gekaufte Upgrades mit dem Effekt `factory_unlock` (Ziel = ID aus
## `factory3.unlocks`). Reine Logik. Die Partie (Paket D) reicht [method check] als
## [member FactoryMap.LandCtx.unlocked] und [method of] als
## [member FactoryPlanContext.unlocked] weiter.


## IDs aus `factory3.unlocks`, die im Spielstand [param state] frei sind, in der Reihenfolge der
## Liste (deterministisch). Ohne Abschnitt `factory3` leer.
static func of(defs: Defs, state: GameState) -> PackedStringArray:
	var out: PackedStringArray = []
	var f: DefsFactory3.Factory3Def = defs.factory3
	if f == null or not f.enabled:
		return out
	var have: Dictionary[String, bool] = {}
	for i: int in range(1, mini(state.refinement_level + 1, defs.refinements.size())):
		have[defs.refinements[i].id] = true
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != DefsProgress.PATH_FACTORY or not state.has_upgrade(u.id):
			continue
		for fx: Defs.EffectDef in u.effects:
			if fx.type == DefsProgress.FX_FACTORY_UNLOCK:
				have[fx.target] = true
	for id: String in f.unlocks:
		if have.has(id):
			out.append(id)
	return out


## Prüffunktion `(type, mk) -> bool` für [member FactoryMap.LandCtx.unlocked]: das Bauteil (und bei
## Bändern die Stufe) ist freigeschaltet.
static func check(defs: Defs, state: GameState) -> Callable:
	var open: PackedStringArray = of(defs, state)
	var f: DefsFactory3.Factory3Def = defs.factory3
	return func(type: String, mk: int) -> bool:
		var def: DefsFactory3.PartDef = f.part(type)
		if def == null:
			return false
		if def.unlock != "" and not open.has(def.unlock):
			return false
		if def.is_belt():
			var b: DefsFactory3.BeltDef = f.belt(mk)
			return b != null and (b.unlock == "" or open.has(b.unlock))
		return true


## Prüffunktion `(recipe) -> bool` für [member FactoryMap.LandCtx.recipe_open].
static func recipe_check(defs: Defs, state: GameState) -> Callable:
	var open: PackedStringArray = of(defs, state)
	var f: DefsFactory3.Factory3Def = defs.factory3
	return func(recipe: String) -> bool:
		var r: DefsFactory3.RecipeDef = f.recipe(recipe)
		return r != null and (r.unlock == "" or open.has(r.unlock))


## true, wenn der Markt [param market] frei ist.
static func market_open(defs: Defs, state: GameState, market: String) -> bool:
	var m: DefsFactory3.MarketDef = defs.factory3.market(market)
	return m != null and (m.unlock == "" or of(defs, state).has(m.unlock))


## Höchste freie Band-Stufe.
static func best_belt_mk(defs: Defs, state: GameState) -> int:
	var open: PackedStringArray = of(defs, state)
	var best: int = 1
	for b: DefsFactory3.BeltDef in defs.factory3.belts:
		if b.unlock == "" or open.has(b.unlock):
			best = maxi(best, b.mk)
	return best


## Erstes freies Rezept der Maschine [param machine] ("" = keins).
static func first_recipe(defs: Defs, state: GameState, machine: String) -> String:
	var ok: Callable = recipe_check(defs, state)
	for r: DefsFactory3.RecipeDef in defs.factory3.recipes_for(machine):
		var open: bool = ok.call(r.id)
		if open:
			return r.id
	return ""


# --- Bestandsschutz --------------------------------------------------------------------------


## Alte Spielstände (Freischaltung über Veredelungsstufe, `settings.unlock_stage`): schaltet im
## Pfad „Fabrik“ alle Knoten frei, deren Stufe höchstens [member GameState.refinement_level] ist,
## samt ihrer Vorgänger im Pfad. Gibt die Zahl der neu gesetzten Knoten zurück.
static func grant_legacy(defs: Defs, state: GameState) -> int:
	var f: DefsFactory3.Factory3Def = defs.factory3
	if f == null or not f.enabled:
		return 0
	var granted: int = 0
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != DefsProgress.PATH_FACTORY or state.has_upgrade(u.id):
			continue
		var stage: int = 99
		for fx: Defs.EffectDef in u.effects:
			if fx.type == DefsProgress.FX_FACTORY_UNLOCK:
				stage = mini(stage, f.stage_of(fx.target))
		if stage <= state.refinement_level:
			granted += _grant_chain(defs, state, u)
	return granted


static func _grant_chain(defs: Defs, state: GameState, u: Defs.UpgradeDef) -> int:
	var n: int = 0
	var cur: Defs.UpgradeDef = u
	while cur != null and not state.has_upgrade(cur.id):
		state.upgrades[cur.id] = true
		n += 1
		cur = defs.get_upgrade(cur.req) if cur.req != "" else null
		if cur != null and cur.path != DefsProgress.PATH_FACTORY:
			break
	return n


## Rahmen für den Planungsrechner ([FactoryPlan]) mit den freien Knoten des Spielstands
## ([member FactoryPlanContext.unlocked], `all_unlocked` aus).
static func plan_context(defs: Defs, state: GameState) -> FactoryPlanContext:
	var c: FactoryPlanContext = FactoryPlanContext.new()
	c.all_unlocked = false
	c.unlocked = of(defs, state)
	return c


## Höchste freie Ebene: Ebene 1 (Fundamente auf dem Boden) mit dem Knoten „Betonwerk“, alle
## Ebenen bis `build.max_level` mit dem Knoten „Etagenbau“.
static func max_level(defs: Defs, state: GameState) -> int:
	return defs.factory3.max_level if of(defs, state).has("floors") else 1
