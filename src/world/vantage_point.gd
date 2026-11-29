class_name VantagePoint
extends RefCounted
## Ego-Standort einer Aufstiegsstufe (Plan 3.4, Kasten „First-Person“). Reine Daten,
## keine Nodes: Das [FirstPersonRig] wendet einen Standort an (Sprung oder Aufstiegsfahrt),
## die Welt wählt ihn über die Zoomstufe aus [ForestMapping].
##
## Neun Standorte (M3): zu Fuß, Harvester-Kabine, Hubsteiger, Hubschrauber, Kleinflugzeug,
## Frachtflugzeug, Stratosphärenballon, Suborbital-Kapsel, Orbitalstation. Höhe, Sichtfeld,
## Grundneigung und Nebel sind so gewählt, dass die sichtbare Fläche zur Stufengrenze C_s
## passt ([method VantageMath.fit_ratio], Rechnung im Änderungslog M3 und im Test
## test_vantage_point.gd).

## Platzhalter-Rahmen im Bild (M5 bringt echte Modelle).
enum Frame { TOOL, CABIN, PLATFORM, HELICOPTER, PLANE, CARGO, BALLOON, CAPSULE, STATION }

## Nahebene, für die die Rahmen-Geometrie gebaut ist; bei größerer Nahebene wird der
## Rahmen um denselben Faktor vergrößert und weiter weg gerückt (sieht gleich aus).
const FRAME_BASE_NEAR: float = 0.08

var id: String = ""
## Übersetzungs-Key des Standortnamens.
var name_key: String = ""
## Übersetzungs-Key des Steuerungshinweises (HUD).
var hint_key: String = ""
## Augenhöhe über dem Boden (m).
var eye_height: float = 1.7
## Vertikales Sichtfeld (Grad).
var fov: float = 70.0
## Grundneigung des Blicks (Grad, negativ = nach unten) nach Ankunft am Standort.
var default_pitch: float = 0.0
## Nah- und Fernebene der Kamera (m). Verhältnis höchstens ~2e4 (Tiefenpuffer).
var near: float = 0.08
var far: float = 900.0
## Nebeldichte (exponentiell) der Umgebung an diesem Standort.
var fog_density: float = 0.01
## Anteil „Weltraum-Himmel“ 0..1 ([member VantageMath.Pose.space]).
var space: float = 0.0
var motion: VantageMath.Motion = VantageMath.Motion.LOOK
## Größter Bewegungsradius um die Mitte (m) beim Gehen bzw. Fahren; 0 = keine Bewegung.
var move_radius_max: float = 0.0
## true: Der Bewegungsradius folgt zusätzlich der Lichtung, die die Welt meldet (zu Fuß,
## Kabine); sonst gilt nur [member move_radius_max].
var move_in_clearing: bool = false
## Geschwindigkeit beim Gehen/Fahren (m/s) und Lenkgeschwindigkeit (Grad/s).
var move_speed: float = 0.0
var turn_speed: float = 0.0
## Kreisen: Radius (m) und Umlaufzeit (s).
var orbit_radius: float = 0.0
var orbit_period: float = 0.0
## Schwenken: Ausschlag (Grad) und Periode (s).
var pan_amplitude: float = 0.0
var pan_period: float = 0.0
## Reichweite des Werkzeugs fürs Picking (m).
var reach: float = 60.0
## Blickwinkel nach oben/unten (Grad), relativ zum Fahrzeug.
var pitch_min: float = -70.0
var pitch_max: float = 75.0
var frame: Frame = Frame.TOOL
## true: Der Umweltprüfer erscheint als Figur in der Welt (nur in Bodennähe sinnvoll; in
## der Höhe bleibt die HUD-Karte).
var shows_inspector: bool = false


static func _make(
	p_id: String, p_name: String, p_hint: String, p_frame: Frame, p_motion: VantageMath.Motion
) -> VantagePoint:
	var vp: VantagePoint = VantagePoint.new()
	vp.id = p_id
	vp.name_key = p_name
	vp.hint_key = p_hint
	vp.frame = p_frame
	vp.motion = p_motion
	return vp


## Sicht: Höhe, Sichtfeld, Grundneigung, Nah-/Fernebene, Nebel.
func _view(h: float, p_fov: float, pitch: float, p_near: float, p_far: float, fog: float) -> void:
	eye_height = h
	fov = p_fov
	default_pitch = pitch
	near = p_near
	far = p_far
	fog_density = fog


## Alle Standorte in Reihenfolge der Zoomstufen (Index = Stufe, 0-basiert).
static func all() -> Array[VantagePoint]:
	var out: Array[VantagePoint] = []
	# 1 Zu Fuß: Lichtung C_1 = 1.000 Bäume (R ≈ 67 m), Sicht durch den Nebel begrenzt.
	var foot: VantagePoint = _make(
		"foot", "VP_FOOT_NAME", "HUD_HINT_CONTROLS", Frame.TOOL, VantageMath.Motion.WALK
	)
	foot._view(1.7, 70.0, -4.0, 0.08, 900.0, 0.0104)
	foot.move_radius_max = 70.0
	foot.move_speed = 4.5
	foot.move_in_clearing = true
	foot.reach = 60.0
	foot.shows_inspector = true
	out.append(foot)
	# 2 Harvester-Kabine: C_2 = 12.000 (R ≈ 234 m); Fahren im gerodeten Bereich.
	var cabin: VantagePoint = _make(
		"harvester_cabin",
		"VP_CABIN_NAME",
		"HUD_HINT_CONTROLS_CABIN",
		Frame.CABIN,
		VantageMath.Motion.DRIVE
	)
	cabin._view(4.0, 72.0, -6.0, 0.08, 1400.0, 0.003)
	cabin.move_radius_max = 45.0
	cabin.move_speed = 4.0
	cabin.move_in_clearing = true
	cabin.turn_speed = 45.0
	cabin.reach = 260.0
	cabin.pitch_min = -55.0
	cabin.pitch_max = 50.0
	cabin.shows_inspector = true
	out.append(cabin)
	# 3 Hubsteiger-Gondel: C_3 = 140.000 (R ≈ 798 m).
	var lift: VantagePoint = _make(
		"lift", "VP_LIFT_NAME", "HUD_HINT_CONTROLS_LIFT", Frame.PLATFORM, VantageMath.Motion.DRIVE
	)
	lift._view(60.0, 62.0, -17.5, 0.3, 6000.0, 2.9e-4)
	lift.move_radius_max = 30.0
	lift.move_speed = 3.0
	lift.turn_speed = 25.0
	lift.reach = 2500.0
	lift.pitch_min = -75.0
	lift.pitch_max = 40.0
	out.append(lift)
	# 4 Hubschrauber: C_4 = 1,7 Mio. (R ≈ 2,8 km), kreist langsam „Nase zur Mitte“.
	var heli: VantagePoint = _make(
		"helicopter",
		"VP_HELI_NAME",
		"HUD_HINT_CONTROLS_AIR",
		Frame.HELICOPTER,
		VantageMath.Motion.CIRCLE
	)
	heli._view(300.0, 60.0, -19.0, 1.5, 25000.0, 8.0e-5)
	heli.orbit_radius = 350.0
	heli.orbit_period = 160.0
	heli.reach = 9000.0
	_air_limits(heli)
	out.append(heli)
	# 5 Kleinflugzeug: C_5 = 20 Mio. (R ≈ 9,5 km).
	var plane: VantagePoint = _make(
		"light_aircraft",
		"VP_PLANE_NAME",
		"HUD_HINT_CONTROLS_AIR",
		Frame.PLANE,
		VantageMath.Motion.CIRCLE
	)
	plane._view(1500.0, 58.0, -21.0, 7.5, 150000.0, 2.4e-5)
	plane.orbit_radius = 1500.0
	plane.orbit_period = 200.0
	plane.reach = 30000.0
	_air_limits(plane)
	out.append(plane)
	# 6 Frachtflugzeug (Blick aus der offenen Heckrampe): C_6 = 240 Mio. (R ≈ 33 km).
	var cargo: VantagePoint = _make(
		"cargo_plane",
		"VP_CARGO_NAME",
		"HUD_HINT_CONTROLS_AIR",
		Frame.CARGO,
		VantageMath.Motion.CIRCLE
	)
	cargo._view(5000.0, 56.0, -21.0, 20.0, 260000.0, 7.0e-6)
	cargo.orbit_radius = 5000.0
	cargo.orbit_period = 260.0
	cargo.reach = 100000.0
	cargo.space = 0.08
	_air_limits(cargo)
	out.append(cargo)
	# 7 Stratosphärenballon: C_7 = 2,8 Mrd. (R ≈ 113 km), treibt langsam im Kreis.
	var balloon: VantagePoint = _make(
		"balloon",
		"VP_BALLOON_NAME",
		"HUD_HINT_CONTROLS_AIR",
		Frame.BALLOON,
		VantageMath.Motion.CIRCLE
	)
	balloon._view(20000.0, 54.0, -22.0, 80.0, 600000.0, 2.0e-6)
	balloon.orbit_radius = 8000.0
	balloon.orbit_period = 420.0
	balloon.reach = 350000.0
	balloon.space = 0.45
	_air_limits(balloon)
	out.append(balloon)
	# 8 Suborbital-Kapsel: C_8 = 33 Mrd. (R ≈ 387 km), schwenkt langsam hin und her.
	var capsule: VantagePoint = _make(
		"capsule",
		"VP_CAPSULE_NAME",
		"HUD_HINT_CONTROLS_SPACE",
		Frame.CAPSULE,
		VantageMath.Motion.PAN
	)
	capsule._view(100000.0, 52.0, -27.0, 400.0, 1.5e6, 6.0e-7)
	capsule.pan_amplitude = 10.0
	capsule.pan_period = 50.0
	capsule.reach = 1.2e6
	capsule.space = 0.85
	_air_limits(capsule)
	out.append(capsule)
	# 9 Orbitalstation: C_9 = 390 Mrd. (R ≈ 1.330 km, ganzer Amazonas); nur Umsehen.
	var station: VantagePoint = _make(
		"orbital_station",
		"VP_STATION_NAME",
		"HUD_HINT_CONTROLS_SPACE",
		Frame.STATION,
		VantageMath.Motion.LOOK
	)
	station._view(400000.0, 50.0, -32.0, 1500.0, 3.5e6, 1.7e-7)
	station.reach = 3.0e6
	station.space = 1.0
	_air_limits(station)
	station.pitch_min = -85.0
	out.append(station)
	return out


static func _air_limits(vp: VantagePoint) -> void:
	vp.pitch_min = -80.0
	vp.pitch_max = 30.0


## Standort für die Zoomstufe [param stage] (0-basiert). Stufen jenseits der Liste benutzen
## den letzten, negative Stufen den ersten.
static func for_stage(stage: int, points: Array[VantagePoint] = []) -> VantagePoint:
	var list: Array[VantagePoint] = points if not points.is_empty() else all()
	return list[clampi(stage, 0, list.size() - 1)]


## Index des Standorts mit [param vp_id] in [method all] (−1, wenn unbekannt).
static func index_of(vp_id: String) -> int:
	var list: Array[VantagePoint] = all()
	for i: int in list.size():
		if list[i].id == vp_id:
			return i
	return -1


## true, wenn an diesem Standort gegangen werden darf.
func can_walk() -> bool:
	return motion == VantageMath.Motion.WALK and move_radius_max > 0.0


## true, wenn das Fahrzeug per Tastatur in einem begrenzten Bereich fährt.
func can_drive() -> bool:
	return motion == VantageMath.Motion.DRIVE and move_radius_max > 0.0


## Vergrößerung des Platzhalter-Rahmens passend zur Nahebene.
func frame_scale() -> float:
	return maxf(near / FRAME_BASE_NEAR, 1.0)


## Pose bei Ankunft (Blick geradeaus im Fahrzeug, Grundneigung).
func arrival_pose() -> VantageMath.Pose:
	var p: VantageMath.Pose = VantageMath.Pose.make(
		eye_height, default_pitch, fov, near, far, fog_density
	)
	p.space = space
	return p
