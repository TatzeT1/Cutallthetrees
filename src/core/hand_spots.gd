class_name HandSpots
extends RefCounted
## Stellplätze der Hand-Stationen im Start-Raum der Basis (Paket B10): jede Stufe der Leiter hat
## einen Richtplatz (Raster aus [constant COLUMNS] Spalten), den die Basis als Marke zeigt; E
## darauf kauft die Station ([constant GameCommand.STATION_PLACE]). Ist der Platz belegt oder
## gesperrt, sucht [method suggest] das nächste freie Feld im Raum. Reine Logik ohne Nodes.

const COLUMNS: int = 4
## Abstand der Richtplätze (Felder): Maschinen (2 x 2) stehen nebeneinander, zwischen den Zeilen
## bleibt eine Gasse von einem Feld; Start relativ zur Ecke des Hand-Raums (Werkstatt).
const STEP_CELLS: Vector2i = Vector2i(2, 3)
const START_CELL: Vector2i = Vector2i(3, 0)
## Größter Suchradius (Felder).
const SEARCH_RADIUS: int = 8
const NONE: Vector2i = Vector2i(-99999, -99999)


## Richtplatz (Feld) der Stufe [param step] (ab 1).
static func anchor(step: int) -> Vector2i:
	var k: int = maxi(step - 1, 0)
	@warning_ignore("integer_division")
	var row: int = k / COLUMNS
	return START_CELL + Vector2i((k % COLUMNS) * STEP_CELLS.x, row * STEP_CELLS.y)


## Erstes freies Feld für Station [param id] ab ihrem Richtplatz (Ringe nach außen), das ganz im
## Start-Raum liegt und baubar ist; [constant NONE], wenn nichts frei ist.
static func suggest(s: GameSession, id: String, rot: int = 0) -> Vector2i:
	var sd: DefsHandStations.StationDef = s.defs.base.hand.station(id)
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var room: DefsBase.RoomDef = s.defs.base.hand_room_def()
	if sd == null or fd == null or room == null or fd.part(sd.machine) == null:
		return NONE
	var works: FactoryWorks = s.state.works if s.state.works != null else FactoryWorks.new(fd)
	var size: Vector2i = FactoryMap.rotated_size(fd.part(sd.machine), rot)
	var near: Vector2i = anchor(sd.step) + (room.rect.position if room != null else Vector2i.ZERO)
	for ring: int in SEARCH_RADIUS + 1:
		for dz: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var c: Vector2i = near + Vector2i(dx, dz)
				if not room.rect.encloses(Rect2i(c, size)):
					continue
				if HandStations._fits(s, works, sd, c, rot) == FactoryMap.OK:
					return c
	return NONE
