class_name FactoryLand
extends RefCounted
## Gelände und Märkte für das Werk (M5.9 Paket D; `docs/HOLZWIRTSCHAFT.md` 7.1, 4.4): baut aus
## Spielstand, Wald ([ForestState]), Gelände ([Terrain]) und Plantage den [FactoryMap.LandCtx] der
## Bauprüfung und die Lkw-Wege. Reine Logik ohne Nodes.
##
## Bauland (Feld 2 × 2 m, Mitte (2·cx + 1, 2·cz + 1)): das Betriebsgelände ([FactoryVisual.in_site])
## immer; sonst kein Wasser, keine Siedlung, kein Gebäude und Landeplatz, kein Plantagen-Platz
## und eine Kahlfläche im Sinn von [method LogCommands.clear_reason] (kein stehender Baum, Stümpfe
## mindestens morsch).

## Wassertiefe (m), ab der ein Feld nicht mehr Bauland ist.
const WATER_MAX_M: float = 0.05
## Abstand (m) zu Siedlung und Gebäuden.
const KEEPOUT_M: float = 1.5
## Straßenlängen der Lkw-Wege (m) wie im Simulator ([BalanceFactory3]): Händler nahe, Hafen weit.
const HARBOR_ROAD_M: float = 420.0
const OFF_ROAD_M: float = 12.0


## Bauland-Kontext für [FactoryMap.can_place]: [param works] liefert die Preise (affordable),
## Freischaltung über die Veredelungsstufe ([method unlocked]).
static func ctx(s: GameSession, works: FactoryWorks) -> FactoryMap.LandCtx:
	var c: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	var terrain: Terrain = Terrain.shared(s.state.world_seed)
	c.is_clear = func(cx: int, cz: int) -> bool: return is_clear(s, terrain, cx, cz)
	c.height = func(cx: int, cz: int) -> int:
		var w: Vector2 = FactoryWorks.cell_world(cx, cz)
		return roundi(terrain.height(w.x, w.y) * 100.0)
	c.unlocked = func(type: String, mk: int) -> bool: return unlocked(s.defs, s.state, type, mk)
	c.affordable = func(type: String) -> bool: return works.next_price(type) <= s.state.capital
	return c


## true, wenn das Feld (cx, cz) Bauland ist.
static func is_clear(s: GameSession, terrain: Terrain, cx: int, cz: int) -> bool:
	var w: Vector2 = FactoryWorks.cell_world(cx, cz)
	if FactoryVisual.in_site(w.x, w.y):
		return true
	if terrain.water_depth(w.x, w.y) > WATER_MAX_M:
		return false
	if (
		Terrain.in_settlement(w.x, w.y, KEEPOUT_M)
		or Fleet.on_base_pad(w.x, w.y, KEEPOUT_M)
		or WallBoxes.hits(SiteKeepout.boxes(), w, KEEPOUT_M + SiteKeepout.MARGIN)
	):
		return false
	if _plantation_at(s, w):
		return false
	return LogCommands.clear_reason(s, w, false) == ""


## true, wenn an Mitte oder Ecken des Felds ein Plantagen-Baum steht.
static func _plantation_at(s: GameSession, w: Vector2) -> bool:
	var f: DefsProgress.ForestryDef = s.defs.progress.forestry
	var plant: Plantation = s.state.progress.plantation
	if not f.enabled or plant.lots.is_empty():
		return false
	var half: float = DefsFactory3.CELL_M * 0.5
	for o: Vector2 in [
		Vector2.ZERO,
		Vector2(-half, -half),
		Vector2(half, -half),
		Vector2(-half, half),
		Vector2(half, half)
	]:
		var at: Vector3i = LogCommands.slot_at(f, w.x + o.x, w.y + o.y)
		if at.z >= 0 and plant.is_occupied(at.x, at.y, at.z):
			return true
	return false


## true, wenn der Knoten des Teils [param type] (Band-Stufe [param mk]) freigeschaltet ist.
static func unlocked(defs: Defs, state: GameState, type: String, mk: int) -> bool:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var pd: DefsFactory3.PartDef = fd.part(type)
	if pd == null or state.refinement_level < fd.stage_of(pd.unlock):
		return false
	if pd.is_belt():
		var b: DefsFactory3.BeltDef = fd.belt(mk)
		return b != null and state.refinement_level >= fd.stage_of(b.unlock)
	return true


## true, wenn das Rezept [param recipe] freigeschaltet ist.
static func recipe_unlocked(defs: Defs, state: GameState, recipe: String) -> bool:
	var r: DefsFactory3.RecipeDef = defs.factory3.recipe(recipe)
	return r != null and state.refinement_level >= defs.factory3.stage_of(r.unlock)


## true, wenn der Markt [param market] freigeschaltet ist.
static func market_unlocked(defs: Defs, state: GameState, market: String) -> bool:
	var m: DefsFactory3.MarketDef = defs.factory3.market(market)
	return m != null and state.refinement_level >= defs.factory3.stage_of(m.unlock)


## Weg der Station an Feld (cx, cz) zum Markt [param market]: Händler in Luftlinie (die ersten
## [constant OFF_ROAD_M] Gelände, dann Straße), Hafen mit fester Straßenlänge. null ohne Markt.
static func route(defs: Defs, cx: int, cz: int, market: String) -> FactoryLogistics.Path:
	var from: Vector2 = FactoryWorks.cell_world(cx, cz)
	var road_m: float = HARBOR_ROAD_M
	if market == FactoryLogistics.MARKET_TRADER:
		road_m = maxf(from.distance_to(defs.hand_logs.trader) - OFF_ROAD_M, 1.0)
	elif market != FactoryLogistics.MARKET_HARBOR:
		return null
	return FactoryLogistics.route(FactoryLogistics.RoadGraph.line(OFF_ROAD_M, road_m), 0, 2)
