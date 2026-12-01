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
