class_name BuildArea
extends RefCounted
## Schnittstelle „Wo darf das Werk stehen?“ (Paket B4, `docs/PLAN_BASIS.md` 4.4). Die Bauprüfung
## ([FactoryMap.can_place]) fragt über [FactoryMap.LandCtx] nach Bauland, Boden, Decke und Türen;
## diese Klasse liefert die Antworten. [RoomBuildArea] = Räume der Basis ([BaseRooms]),
## [WorldBuildArea] = Übergangslösung mit dem Gelände der Welt, solange das Werk noch in der Welt
## steht (bis Paket B8; ohne Abschnitt `base` in den Daten gilt sie auch). Reine Logik.


## true, wenn das Feld Bauland ist.
func is_clear(_cx: int, _cz: int) -> bool:
	return true


## Höhe des Bodens in cm.
func height_cm(_cx: int, _cz: int) -> int:
	return 0


## Deckenhöhe in cm über dem Boden; 0 = keine Decke.
func ceiling_cm(_cx: int, _cz: int) -> int:
	return 0


## Durchgangsrichtung eines offenen Türfelds; [constant Vector2i.ZERO] = keine Tür.
func door_axis(_cx: int, _cz: int) -> Vector2i:
	return Vector2i.ZERO


## Bauland der Partie [param s]: Räume der Basis, wenn die Daten welche haben und
## [member DefsBase.BaseDef.enforce_rooms] gilt (ab Paket B8), sonst das Gelände der Welt.
static func of(s: GameSession, works: FactoryWorks) -> BuildArea:
	if s.defs.base.rooms.is_empty() or not s.defs.base.enforce_rooms:
		return WorldBuildArea.new(s, works)
	return RoomBuildArea.new(s.defs.base, s.state.base.rooms)


## [FactoryMap.LandCtx] der Bauprüfung für das Werk [param works] der Partie [param s]: Bauland
## aus [method of], Freischaltung aus dem Pfad „Fabrik“, Preisprüfung.
static func ctx(s: GameSession, works: FactoryWorks) -> FactoryMap.LandCtx:
	return ctx_for(of(s, works), s, works)


## Wie [method ctx] mit vorgegebenem [param area] (Tests).
static func ctx_for(area: BuildArea, s: GameSession, works: FactoryWorks) -> FactoryMap.LandCtx:
	var c: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	c.keep = area
	c.is_clear = area.is_clear
	var held: Dictionary[Vector2i, bool] = HandStations.cells(s.defs, s.state)
	if not held.is_empty():
		# Hand-Stationen (B5) belegen ihre Felder, bis sie zur Maschine umgerüstet sind.
		var inner: Callable = area.is_clear
		c.is_clear = func(cx: int, cz: int) -> bool:
			var ok: bool = inner.call(cx, cz)
			return ok and not held.has(Vector2i(cx, cz))
	c.height = area.height_cm
	if not (area is WorldBuildArea):
		c.ceiling = area.ceiling_cm
		c.door = area.door_axis
	c.unlocked = FactoryUnlocks.check(s.defs, s.state)
	c.recipe_open = FactoryUnlocks.recipe_check(s.defs, s.state)
	c.max_lvl = FactoryUnlocks.max_level(s.defs, s.state)
	c.affordable = func(type: String) -> bool: return works.next_price(type) <= s.state.capital
	return c
