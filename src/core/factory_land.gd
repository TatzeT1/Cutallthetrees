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
	c.height = func(cx: int, cz: int) -> int: return height_cm(terrain, works, cx, cz)
	c.unlocked = FactoryUnlocks.check(s.defs, s.state)
	c.recipe_open = FactoryUnlocks.recipe_check(s.defs, s.state)
	c.max_lvl = FactoryUnlocks.max_level(s.defs, s.state)
	c.affordable = func(type: String) -> bool: return works.next_price(type) <= s.state.capital
	return c


## Geländehöhe (cm) am Feldmittelpunkt; über einer planierten Fläche ([FactoryPads]) deren Höhe.
static func height_cm(terrain: Terrain, works: FactoryWorks, cx: int, cz: int) -> int:
	var pad: int = works.pads.height_cm(cx, cz)
	if pad != FactoryPads.NONE:
		return pad
	var w: Vector2 = FactoryWorks.cell_world(cx, cz)
	return roundi(terrain.height(w.x, w.y) * 100.0)


## Höchstes Gelände (cm) über den Feldern des Rechtecks (Mitte und Ecken jedes Felds), ohne
## planierte Flächen: Zielhöhe des Planierens.
static func rect_top_cm(terrain: Terrain, cx0: int, cz0: int, cx1: int, cz1: int) -> int:
	var top: int = -(1 << 30)
	var h: float = DefsFactory3.CELL_M * 0.5
	for cz: int in range(mini(cz0, cz1), maxi(cz0, cz1) + 1):
		for cx: int in range(mini(cx0, cx1), maxi(cx0, cx1) + 1):
			var w: Vector2 = FactoryWorks.cell_world(cx, cz)
			for o: Vector2 in [
				Vector2.ZERO, Vector2(-h, -h), Vector2(h, -h), Vector2(-h, h), Vector2(h, h)
			]:
				top = maxi(top, ceili(terrain.height(w.x + o.x, w.y + o.y) * 100.0))
	return top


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


## true, wenn das Teil [param type] (Band-Stufe [param mk]) im Pfad „Fabrik“ frei ist.
static func unlocked(defs: Defs, state: GameState, type: String, mk: int) -> bool:
	var ok: bool = FactoryUnlocks.check(defs, state).call(type, mk)
	return ok


## true, wenn das Rezept [param recipe] frei ist.
static func recipe_unlocked(defs: Defs, state: GameState, recipe: String) -> bool:
	var ok: bool = FactoryUnlocks.recipe_check(defs, state).call(recipe)
	return ok


## true, wenn der Markt [param market] frei ist.
static func market_unlocked(defs: Defs, state: GameState, market: String) -> bool:
	return FactoryUnlocks.market_open(defs, state, market)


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
