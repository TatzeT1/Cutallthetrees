class_name SiteKeepout
extends RefCounted
## Gemeinsame Sperrflächen des Basislagers (Playtest-Runde 2, Paket Q, H7). Reine Logik.
##
## Vorher sparten nur Parkplatz, Flugfeld und Werksgelände Stümpfe aus; liegende Stämme ragten
## unter die Halle, durch den Fahnenmast des Baubüros und an die Containerwand, Stümpfe standen
## an Hallenwänden und unter dem Mast. Jetzt fragen alle, die Stümpfe, liegende Stämme und Steine
## setzen ([ForestChunkBuilder], [ForestCells]), diese eine Liste: Grundrisse der Gebäude
## ([constant BUILDINGS], dieselben Daten, mit denen [BaseBuildings] sie aufstellt), Landeplätze,
## Windsack, Parkplatz und Flugfeld ([method Fleet.on_base_pad]), Werksgelände
## ([method FactorySite.in_site]) und Werkssiedlung ([method Terrain.in_settlement]).
##
## Stehende Bäume prüfen die Liste nicht: Ein Gebäude erscheint erst, wenn die Rodung es ganz
## umschließt (der Wald ist eine Funktion von „gefällt“), und der Händlerstand steht in der
## Start-Lichtung, in der nie ein Baum stand.

## Windsack am Flugfeld (Welt-x/z): neben der Bahn, 70 m hinter dem Bahnmittelpunkt (am Start).
const WINDSOCK: Vector2 = (
	Fleet.BASE_RUNWAY
	+ Fleet.RUNWAY_RIGHT * (Fleet.RUNWAY_HALF_WIDTH + 6.0)
	- Fleet.RUNWAY_DIR * 70.0
)
## Name, Modell (Pfad unter `assets/models/` ohne `.glb`), Welt-x, Welt-z, Drehung (Grad),
## Animation beim Erscheinen ("" = keine), Mitte des Grundrisses im Modell (x, z) und halbe
## Kanten (x, z) in m. Die Grundrisse sind die Hüllquader der Modelle (Test
## `test_site_keepout.gd` misst nach). Seit Playtest-Runde 2, Paket W stehen die begehbaren
## Varianten des Interior-Kits (`interiors/*_open`, Wachturm mit Treppenturm `watchtower_climb`).
## Seit dem Fabrik-Umbau (Paket C) stehen Baubüro, Tankstelle, Holzlager und Hangar nicht mehr
## als Kulissen am Spawn (ohne Funktion); ihre Modelle bleiben im Repo für eine spätere
## baubare Tankstelle/Hangar.
const BUILDINGS: Array[Array] = [
	["Watchtower", "interiors/watchtower_climb", 14.0, -26.0, 20.0, "", 0.0, -2.3, 2.25, 4.55],
	["Helipad0", "buildings/helipad", -66.0, 4.0, 0.0, "", 0.0, 0.0, 7.93, 7.93],
	["Helipad1", "buildings/helipad", -96.0, 4.0, 0.0, "", 0.0, 0.0, 7.93, 7.93],
	[
		"Windsock",
		"buildings/windsock",
		WINDSOCK.x,
		WINDSOCK.y,
		0.0,
		"Flutter",
		0.74,
		0.0,
		1.04,
		0.32
	],
]
## Abstand (m), den Stümpfe, Stämme und Steine zusätzlich zu ihrem Radius halten.
const MARGIN: float = 0.6
## Radius eines Stumpfs bei Größe 1 (m) und Länge eines liegenden Stamms bei Größe 1 (m,
## Modell `log_cut`: 7 m, Mitte 4 m vor dem Stumpf).
const STUMP_RADIUS: float = 0.6
const LOG_LENGTH: float = 7.0
const LOG_OFFSET: float = 4.0
const LOG_RADIUS: float = 0.45

static var _boxes: PackedFloat32Array = PackedFloat32Array()
## Landepad, Haupt-Annahme und aufgestellte Annahmen der Welt (Paket B11): Quader, die die
## Welt-Ansicht ([method set_world_fixtures]) aus den Spieldaten setzt.
static var _fixtures: PackedFloat32Array = PackedFloat32Array()


## Grundrisse der Gebäude als [WallBoxes]-Liste (Weltkoordinaten), zwischengespeichert.
static func boxes() -> PackedFloat32Array:
	if _boxes.is_empty():
		for e: Array in BUILDINGS:
			var wx: float = e[2]
			var wz: float = e[3]
			var yaw_deg: float = e[4]
			var ox: float = e[6]
			var oz: float = e[7]
			var hx: float = e[8]
			var hz: float = e[9]
			var yaw: float = deg_to_rad(yaw_deg)
			# Modell -> Welt (Drehung wie `rotation.y`): x' = x·cos + z·sin, z' = −x·sin + z·cos.
			var cx: float = wx + ox * cos(yaw) + oz * sin(yaw)
			var cz: float = wz - ox * sin(yaw) + oz * cos(yaw)
			WallBoxes.add(_boxes, cx, cz, hx, hz, yaw)
	return _boxes


## Setzt die Sperrflächen der Welt-Bauten: das Landepad ([param pad], Mitte x/z) und die
## Annahmen ([param intakes], Mitten x/z mit Drehung in rad im dritten Wert). Ersetzt die
## vorigen.
static func set_world_fixtures(pad: Vector2, intakes: PackedVector3Array) -> void:
	var out: PackedFloat32Array = PackedFloat32Array()
	WallBoxes.add(
		out, pad.x, pad.y, WorldIntakes.PAD_RADIUS * 0.9, WorldIntakes.PAD_RADIUS * 0.9, 0.0
	)
	for e: Vector3 in intakes:
		var h: float = WorldIntakes.FOOTPRINT_RADIUS * 0.7
		WallBoxes.add(out, e.x, e.y, h, h, e.z)
	_fixtures = out


## true, wenn ein Kreis um (wx, wz) mit Radius [param r] eine Sperrfläche berührt.
static func blocked(wx: float, wz: float, r: float = 0.0) -> bool:
	return (
		Fleet.on_base_pad(wx, wz, r)
		or FactorySite.in_site(wx, wz, r)
		or Terrain.in_settlement(wx, wz, r)
		or WallBoxes.hits(boxes(), Vector2(wx, wz), r + MARGIN)
		or WallBoxes.hits(_fixtures, Vector2(wx, wz), r + MARGIN)
	)


## true, wenn ein Stumpf der Größe [param s] bei (wx, wz) eine Sperrfläche berührt.
static func stump_blocked(wx: float, wz: float, s: float) -> bool:
	return FactoryClearing.snapshot_has(wx, wz) or blocked(wx, wz, STUMP_RADIUS * s)


## true, wenn ein liegender Stamm der Größe [param s], der vom Stumpf (wx, wz) in Richtung
## [param fall] (Einheitsvektor x/z) liegt, eine Sperrfläche berührt (Stichproben entlang
## des Stamms, Abstand höchstens ein Stammradius).
static func log_blocked(wx: float, wz: float, fall: Vector2, s: float) -> bool:
	var mid: Vector2 = Vector2(wx, wz) + fall * LOG_OFFSET * s
	var half: float = LOG_LENGTH * 0.5 * s
	var r: float = LOG_RADIUS * s
	var steps: int = maxi(ceili(half * 2.0 / maxf(r, 0.2)), 2)
	for i: int in steps + 1:
		var p: Vector2 = mid + fall * lerpf(-half, half, float(i) / steps)
		if blocked(p.x, p.y, r):
			return true
	return false


## Grundriss (Mitte x, z; halbe Kanten; Drehung in rad) des Gebäudes [param node_name] oder
## leer.
static func footprint(node_name: String) -> PackedFloat32Array:
	for i: int in BUILDINGS.size():
		if BUILDINGS[i][0] == node_name:
			return boxes().slice(i * WallBoxes.STRIDE, (i + 1) * WallBoxes.STRIDE)
	return PackedFloat32Array()
