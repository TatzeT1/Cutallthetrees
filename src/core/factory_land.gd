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
const OFF_ROAD_M: float = 12.0
## Länge des geraden Endstücks vor dem Ziel (m) und Abstand des Parkplatzes vor der Station (m).
const APPROACH_M: float = 24.0
const PARK_M: float = 5.0
## Abstand der Anfahrt hinter dem Ufer (m).
const QUAY_BACK_M: float = 14.0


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


## Parkplatz der Lieferwagen vor der Front der Station [param part] (Weltmeter).
static func park_point(fd: DefsFactory3.Factory3Def, part: FactoryMap.Part) -> Vector2:
	var def: DefsFactory3.PartDef = fd.part(part.type)
	var c: Vector2i = FactoryMap.center_m(def, part)
	var dir: Vector2 = Vector2(FactoryMap.rotate(Vector2i(0, 1), part.rot))
	return FactoryWorks.to_world(Vector2(c) + dir * (float(def.size.y) + PARK_M))


## Anfahrt der Lieferwagen am Markt [param market] (Weltmeter) und Fahrtrichtung dorthin (normiert):
## Händler-Bucht bzw. ein Stück hinter dem Kai des Hafens ([FactoryHarbor.quay]); [code][INF,
## ZERO][/code] bei unbekanntem Markt.
static func destination(defs: Defs, seed_value: int, market: String) -> Array[Vector2]:
	var lg: DefsLogistics.LogisticsDef = defs.factory3.logistics
	if market == FactoryLogistics.MARKET_TRADER:
		return [lg.bay, Vector2.from_angle(deg_to_rad(lg.bay_yaw_deg))]
	if market == FactoryLogistics.MARKET_HARBOR:
		var q: FactoryHarbor.Quay = FactoryHarbor.quay(seed_value, lg)
		return [q.approach(QUAY_BACK_M), q.dir]
	return [Vector2.INF, Vector2.ZERO]


## Straßengraph einer Route in Weltmetern: 0 Parkplatz, 1 Ende des Geländestücks, 2 Einfahrt
## ([constant APPROACH_M] vor dem Ziel, in Fahrtrichtung der Anfahrt), 3 Ziel. null ohne Markt.
static func route_graph(
	defs: Defs, from: Vector2, market: String, seed_value: int
) -> FactoryLogistics.RoadGraph:
	var dest: Array[Vector2] = destination(defs, seed_value, market)
	if dest[0] == Vector2.INF:
		return null
	var to: Vector2 = dest[0]
	var via: Vector2 = to - dest[1] * APPROACH_M
	var first: Vector2 = from + (via - from).normalized() * minf(OFF_ROAD_M, from.distance_to(via))
	var g: FactoryLogistics.RoadGraph = FactoryLogistics.RoadGraph.new()
	g.add_node(0, from)
	g.add_node(1, first)
	g.add_node(2, via)
	g.add_node(3, to)
	g.add_edge(0, 1, false)
	g.add_edge(1, 2, true)
	g.add_edge(2, 3, true)
	return g


## Weg der Station [param part] zum Markt [param market]: erst Gelände bis zur Piste, dann Piste
## über die Einfahrt zum Ziel ([method route_graph]). null ohne Markt.
static func route(
	defs: Defs, part: FactoryMap.Part, market: String, seed_value: int = ForestState.DEFAULT_SEED
) -> FactoryLogistics.Path:
	var g: FactoryLogistics.RoadGraph = route_graph(
		defs, park_point(defs.factory3, part), market, seed_value
	)
	return null if g == null else FactoryLogistics.route(g, 0, 3)
