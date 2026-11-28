class_name VantagePoint
extends RefCounted
## Ego-Standort einer Aufstiegsstufe (Plan 3.4, Kasten „First-Person“). Reine Daten,
## keine Nodes: Das [FirstPersonRig] wendet einen Standort an, die Welt wählt ihn über die
## Zoomstufe aus [ForestMapping].
##
## M2 definiert die Standorte 1 (zu Fuß) und 2 (Harvester-Kabine). Höhere Zoomstufen
## benutzen bis M3 den letzten definierten Standort; M3 ergänzt hier weitere Einträge
## (Hubsteiger, Hubschrauber, …) und die Aufstiegsfahrten.

## Art des Rahmens im Bild.
enum Frame { TOOL, CABIN }

var id: String = ""
## Übersetzungs-Key des Standortnamens.
var name_key: String = ""
## Übersetzungs-Key des Steuerungshinweises (HUD).
var hint_key: String = ""
## Augenhöhe über dem Boden (m).
var eye_height: float = 1.7
## Vertikales Sichtfeld (Grad).
var fov: float = 70.0
## Sichtweite der Kamera (m); dahinter liegt nur noch Nebel.
var far: float = 900.0
## Nebeldichte (exponentiell) der Umgebung an diesem Standort.
var fog_density: float = 0.01
## Größter Laufradius um die Mitte (m); 0 = kein Gehen (nur Umsehen).
var walk_radius_max: float = 0.0
## Reichweite des Werkzeugs fürs Picking (m).
var reach: float = 60.0
## Blickwinkel nach oben/unten (Grad).
var pitch_min: float = -70.0
var pitch_max: float = 75.0
var frame: Frame = Frame.TOOL


## Alle Standorte in Reihenfolge der Zoomstufen (Index = Stufe, 0-basiert).
static func all() -> Array[VantagePoint]:
	var out: Array[VantagePoint] = []
	var foot: VantagePoint = VantagePoint.new()
	foot.id = "foot"
	foot.name_key = "VP_FOOT_NAME"
	foot.hint_key = "HUD_HINT_CONTROLS"
	foot.eye_height = 1.7
	foot.fov = 70.0
	foot.far = 900.0
	foot.fog_density = 0.011
	foot.walk_radius_max = 70.0
	foot.reach = 60.0
	foot.frame = Frame.TOOL
	out.append(foot)
	var cabin: VantagePoint = VantagePoint.new()
	cabin.id = "harvester_cabin"
	cabin.name_key = "VP_CABIN_NAME"
	cabin.hint_key = "HUD_HINT_CONTROLS_CABIN"
	cabin.eye_height = 4.0
	cabin.fov = 72.0
	cabin.far = 1400.0
	cabin.fog_density = 0.0075
	cabin.walk_radius_max = 0.0
	cabin.reach = 260.0
	cabin.pitch_min = -55.0
	cabin.pitch_max = 50.0
	cabin.frame = Frame.CABIN
	out.append(cabin)
	return out


## Standort für die Zoomstufe [param stage] (0-basiert). Stufen jenseits der definierten
## Standorte benutzen den letzten (bis M3); negative Stufen den ersten.
static func for_stage(stage: int, points: Array[VantagePoint] = []) -> VantagePoint:
	var list: Array[VantagePoint] = points if not points.is_empty() else all()
	return list[clampi(stage, 0, list.size() - 1)]


## true, wenn an diesem Standort gegangen werden darf.
func can_walk() -> bool:
	return walk_radius_max > 0.0
