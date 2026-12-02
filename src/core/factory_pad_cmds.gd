class_name FactoryPadCmds
extends RefCounted
## Befehl `terrain_level` (M5.11 Teil 3, `docs/HOLZWIRTSCHAFT.md` 9.5): Rechteck (cx0, cz0, cx1,
## cz1) des Betriebsgeländes bzw. der Kahlfläche auf die Höhe `h_cm` aufschütten („Bulldozer“).
## Prüfung: Knoten „Betonwerk“, Bauland, keine Bauteile darauf, Höhe nicht unter dem Gelände und
## höchstens `build.level_max_cm` über dem tiefsten Punkt, Seitenlänge höchstens
## `build.level_max_cells`, Geld (`build.level_cost` je Feld). Plantagen-Felder sind kein Bauland.

## Knoten, der das Planieren freischaltet.
const NODE: String = "foundation"


## Zielhöhe (cm) für das Rechteck: das höchste Gelände darin.
static func target_cm(
	s: GameSession, w: FactoryWorks, cx0: int, cz0: int, cx1: int, cz1: int
) -> int:
	var terrain: Terrain = Terrain.shared(s.state.world_seed)
	var top: int = FactoryLand.rect_top_cm(terrain, cx0, cz0, cx1, cz1)
	for cz: int in range(mini(cz0, cz1), maxi(cz0, cz1) + 1):
		for cx: int in range(mini(cx0, cx1), maxi(cx0, cx1) + 1):
			var pad: int = w.pads.height_cm(cx, cz)
			if pad != FactoryPads.NONE:
				top = maxi(top, pad)
	return top


## Kosten des Rechtecks.
static func cost_of(fd: DefsFactory3.Factory3Def, cx0: int, cz0: int, cx1: int, cz1: int) -> float:
	return fd.level_cost * float(absi(cx1 - cx0) + 1) * float(absi(cz1 - cz0) + 1)


## Grund, warum nicht planiert werden kann ("" = geht); füllt [param data] mit `cost`.
static func check(
	s: GameSession, w: FactoryWorks, cx0: int, cz0: int, cx1: int, cz1: int, h_cm: int
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if not FactoryUnlocks.of(s.defs, s.state).has(NODE):
		return FactoryMap.LOCKED
	var nx: int = absi(cx1 - cx0) + 1
	var nz: int = absi(cz1 - cz0) + 1
	if nx > fd.level_max_cells or nz > fd.level_max_cells:
		return FactoryPads.TOO_BIG
	if absi(cx0) > FactoryMap.COORD_MAX or absi(cz0) > FactoryMap.COORD_MAX:
		return FactoryMap.NO_LAND
	if absi(cx1) > FactoryMap.COORD_MAX or absi(cz1) > FactoryMap.COORD_MAX:
		return FactoryMap.NO_LAND
	var land: FactoryMap.LandCtx = FactoryLand.ctx(s, w)
	var lo: int = 1 << 30
	var hi: int = -(1 << 30)
	for cz: int in range(mini(cz0, cz1), maxi(cz0, cz1) + 1):
		for cx: int in range(mini(cx0, cx1), maxi(cx0, cx1) + 1):
			if not land.clear_at(cx, cz):
				return FactoryMap.NO_LAND
			if w.map.part_at(cx, cz, 0) != null or w.map.floor_at(cx, cz, 1) != null:
				return FactoryMap.OCCUPIED
			var h: int = land.height_at(cx, cz)
			lo = mini(lo, h)
			hi = maxi(hi, h)
	var top: int = target_cm(s, w, cx0, cz0, cx1, cz1)
	if h_cm < top or h_cm - lo > fd.level_max_cm:
		return FactoryMap.UNEVEN
	if w.pads.count() >= FactoryPads.MAX_PADS:
		return FactoryMap.LIMIT
	if cost_of(fd, cx0, cz0, cx1, cz1) > s.state.capital:
		return FactoryMap.TOO_EXPENSIVE
	return ""


## Grund, warum nicht geräumt werden kann ("" = geht): Knoten, Größe, Geld.
static func check_clear(
	s: GameSession, w: FactoryWorks, cx0: int, cz0: int, cx1: int, cz1: int
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if not FactoryUnlocks.of(s.defs, s.state).has(NODE):
		return FactoryMap.LOCKED
	if absi(cx1 - cx0) + 1 > fd.level_max_cells or absi(cz1 - cz0) + 1 > fd.level_max_cells:
		return FactoryPads.TOO_BIG
	for v: int in [cx0, cz0, cx1, cz1]:
		if absi(v) > FactoryMap.COORD_MAX:
			return FactoryMap.NO_LAND
	if w.clearing.count() >= FactoryClearing.MAX_ROWS:
		return FactoryMap.LIMIT
	if clear_cost_of(fd, cx0, cz0, cx1, cz1) > s.state.capital:
		return FactoryMap.TOO_EXPENSIVE
	return ""


## Kosten des Räumens.
static func clear_cost_of(
	fd: DefsFactory3.Factory3Def, cx0: int, cz0: int, cx1: int, cz1: int
) -> float:
	return fd.clear_cost * float(absi(cx1 - cx0) + 1) * float(absi(cz1 - cz0) + 1)


## Führt `terrain_level` bzw. `terrain_clear` aus; "" oder der Grund.
static func run(s: GameSession, w: FactoryWorks, cmd: Dictionary, data: Dictionary) -> String:
	var cx0: int = GameCommand.arg_int(cmd, "cx0")
	var cz0: int = GameCommand.arg_int(cmd, "cz0")
	var cx1: int = GameCommand.arg_int(cmd, "cx1")
	var cz1: int = GameCommand.arg_int(cmd, "cz1")
	if cmd.get("type", "") == GameCommand.TERRAIN_CLEAR:
		var why_c: String = check_clear(s, w, cx0, cz0, cx1, cz1)
		if why_c != "":
			return why_c
		var cost_c: float = clear_cost_of(s.defs.factory3, cx0, cz0, cx1, cz1)
		w.clearing.add(cx0, cz0, cx1, cz1)
		s.state.capital = maxf(s.state.capital - cost_c, 0.0)
		w.revision += 1
		data["spent"] = cost_c
		data["placed"] = 0
		return ""
	var h_cm: int = GameCommand.arg_int(cmd, "h_cm")
	var why: String = check(s, w, cx0, cz0, cx1, cz1, h_cm)
	if why != "":
		return why
	var cost: float = cost_of(s.defs.factory3, cx0, cz0, cx1, cz1)
	w.pads.add(cx0, cz0, cx1, cz1, h_cm)
	w.clearing.add(cx0, cz0, cx1, cz1)
	s.state.capital = maxf(s.state.capital - cost, 0.0)
	w.revision += 1
	data["spent"] = cost
	data["placed"] = 0
	return ""
