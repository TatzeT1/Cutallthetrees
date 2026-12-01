class_name CockpitFrames
extends RefCounted
## Cockpitrahmen je Ego-Standort (M3 Teil A als Platzhalter, M5 Teil B im Cartoon-Stil neu
## gebaut): Harvester-Kabine mit Kranarm, Hubsteiger-Korb, Hubschrauber-Kanzel,
## Kleinflugzeug, Heckrampe des Frachtflugzeugs, Ballonkorb, Kapsel-Bullauge und
## Stations-Kuppel.
##
## Stil: kräftige, abgerundete Formen mit Fase (Quaternius-Look), eine gemeinsame, ruhige
## Farbwelt (Marineblau für Streben und Armaturen, Creme für Verkleidungen, Akzente in
## Koralle und Türkis, warme Lichter) statt grellem Gelb. Kleine Details erzählen den
## Standort: Rundinstrumente, Joystick, Wimpel, Sandsäcke, Holzstapel im Laderaum, eine
## Astronauten-Figur auf dem Armaturenbrett. Die Bildmitte bleibt frei; der Rahmen sitzt am
## Rand des Blickfelds bei der Grundneigung des Standorts.
##
## Aufbau: alle prozeduralen Teile eines Rahmens in **einem** Mesh ([ToonMesh], ein
## Draw-Call), dazu Paket-Modelle ([AssetMap]-Rollen `cockpit_*`, `station_*`; Kenney Car
## Kit, Kenney Nature Kit, Quaternius Ultimate Space Kit, CC0) als verschmolzene Meshes mit
## demselben Toon-Material. Koordinaten in Metern relativ zum Auge (−Z = vorn, +Y = oben),
## gebaut für die Nahebene [constant FRAME_BASE_NEAR]; bei größerer Nahebene werden sie um
## denselben Faktor vergrößert ([method frame_scale]). Kein Schattenwurf, kein Nebel.
##
## Seit M5.5 (freie Welt) gibt es keine festen Standorte mehr; die Rahmen gehören künftig zu
## den Fahrzeugen (Teil 3, Konzept 9: Kabine → Harvester/Pick-up/Bulldozer, Kanzel →
## Hubschrauber, Hochdecker → Kleinflugzeug, …).

## Rahmen-Arten ([constant Frame.TOOL] = Werkzeug in der Hand, zu Fuß).
enum Frame { TOOL, CABIN, PLATFORM, HELICOPTER, PLANE, CARGO, BALLOON, CAPSULE, STATION }

## Nahebene, für die die Rahmen-Geometrie gebaut ist.
const FRAME_BASE_NEAR: float = 0.08

## Gemeinsame Farbwelt der Cockpits (sRGB).
const NAVY: Color = Color(0.3, 0.37, 0.56)
const NAVY_DARK: Color = Color(0.2, 0.24, 0.38)
const CREAM: Color = Color(0.98, 0.93, 0.82)
const CORAL: Color = Color(0.97, 0.44, 0.36)
const TEAL: Color = Color(0.15, 0.7, 0.68)
const MINT: Color = Color(0.6, 0.92, 0.8)
const AMBER: Color = Color(1.0, 0.74, 0.28)
const GAUGE: Color = Color(0.96, 0.97, 0.92)
const CHROME: Color = Color(0.76, 0.8, 0.86)
const MACHINE_GREEN: Color = Color(0.2, 0.58, 0.46)
const WICKER: Color = Color(0.83, 0.6, 0.36)
const WICKER_DARK: Color = Color(0.64, 0.42, 0.24)
const ROPE: Color = Color(0.93, 0.85, 0.66)
const ENVELOPE: Array[Color] = [
	Color(0.97, 0.44, 0.36), Color(0.98, 0.93, 0.82), Color(0.15, 0.7, 0.68)
]
## Kontrollleuchten und Zeiger der Reihe nach.
const LIGHTS: Array[Color] = [
	Color(0.97, 0.44, 0.36),
	Color(0.15, 0.7, 0.68),
	Color(1.0, 0.74, 0.28),
	Color(0.6, 0.92, 0.8),
	Color(0.97, 0.44, 0.36),
]
const STATION_SHELL: Color = Color(0.93, 0.94, 0.96)
## Paket-Teile (Rollen in data/asset_map.json).
const SPACE_SOLAR: String = "station_solar"
const SPACE_ANTENNA: String = "station_antenna"
const SPACE_RADAR: String = "cockpit_radar"
const SPACE_MODULE: String = "cockpit_module"
const CARGO_CRATE: String = "cockpit_crate"
const CARGO_LOGS: String = "cockpit_logs"
const LIFT_CONE: String = "cockpit_cone"
const MASCOT: String = "cockpit_mascot"


## Baut den Rahmen [param frame] (ein Node3D mit Teilen). [constant Frame.TOOL]
## liefert das Werkzeug ([HeldTool]), das das Rig an die Kamera hängt.
static func build(frame: Frame) -> Node3D:
	match frame:
		Frame.TOOL:
			return HeldTool.new()
		Frame.CABIN:
			return _cabin()
		Frame.PLATFORM:
			return _platform()
		Frame.HELICOPTER:
			return _helicopter()
		Frame.PLANE:
			return _plane()
		Frame.CARGO:
			return _cargo()
		Frame.BALLOON:
			return _balloon()
		Frame.CAPSULE:
			return _capsule()
		_:
			return _station()


## Vergrößerung eines Rahmens für die Nahebene [param near].
static func frame_scale(near: float) -> float:
	return maxf(near / FRAME_BASE_NEAR, 1.0)


## Dreiecke aller Meshes eines Rahmens (Tests, Leistungsbudget).
static func triangle_count(root: Node) -> int:
	var total: int = 0
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		total += AssetMeshes.triangle_count((n as MeshInstance3D).mesh)
	return total


## Harvester-Kabine: abgerundete A-Säulen mit Korallen-Zierstreifen, Dach mit Sonnenblende,
## Armaturenbrett mit Rundinstrumenten, Bildschirm und Joystick, Seitenspiegel, schlanke
## Motorhaube; rechts vorn der Kranarm mit Fällkopf ([HarvesterArm], Werkzeug der Stufe).
static func _cabin() -> Node3D:
	var r: Node3D = _root("Cabin")
	var m: ToonMesh = ToonMesh.new()
	var w: float = 1.12
	var front: float = -1.0
	# A-Säulen (oben leicht nach innen und hinten geneigt) mit Zierstreifen, B-Säulen.
	for sx: float in [-1.0, 1.0]:
		var bottom: Vector3 = Vector3(w * sx, -0.62, front)
		var top: Vector3 = Vector3(0.94 * w * sx, 0.62, front + 0.22)
		m.tube(bottom, top, 0.038, 0.032, 8, NAVY)
		var stripe: Vector3 = Vector3(-0.025 * sx, 0.0, -0.03)
		m.tube(bottom + stripe, top + stripe, 0.008, 0.007, 5, CREAM)
		m.tube(
			Vector3(w * sx, -1.0, 0.85), Vector3(0.95 * w * sx, 0.62, 0.85), 0.05, 0.045, 8, NAVY
		)
		m.tube(Vector3(w * sx, -0.5, front), Vector3(w * sx, -0.5, 0.85), 0.025, 0.025, 6, NAVY)
	# Dach mit Sonnenblende.
	m.bevel_box(Vector3(0.0, 0.72, 0.0), Vector3(2.4, 0.12, 2.1), 0.05, NAVY)
	m.bevel_box(Vector3(0.0, 0.63, front + 0.16), Vector3(2.2, 0.05, 0.16), 0.02, CREAM)
	# Untere Scheibenkante und Armaturenbrett mit Rundinstrumenten, Bildschirm, Joystick.
	m.tube(Vector3(-w, -0.62, front), Vector3(w, -0.62, front), 0.03, 0.03, 8, NAVY)
	m.bevel_box(Vector3(-0.15, -0.7, front + 0.2), Vector3(1.5, 0.14, 0.34), 0.06, NAVY_DARK)
	for k: int in 3:
		var c: Vector3 = Vector3(-0.62 + 0.22 * k, -0.6, front + 0.24)
		_gauge(m, c, Vector3(0, 0.6, 0.8).normalized(), 0.075, LIGHTS[k])
	_screen(m, Vector3(0.18, -0.58, front + 0.26), Vector3(0.34, 0.19, 0.04), Vector3(-0.7, 0, 0))
	m.tube(Vector3(0.72, -0.86, -0.52), Vector3(0.74, -0.66, -0.56), 0.02, 0.016, 6, NAVY_DARK)
	m.sphere(Vector3(0.74, -0.64, -0.56), 0.04, CORAL, 8, 5)
	# Seitenspiegel links außen.
	m.tube(
		Vector3(-w, -0.3, front + 0.02), Vector3(-1.42, -0.22, front - 0.06), 0.015, 0.015, 5, NAVY
	)
	var mirror: Basis = Basis(Vector3.UP, 0.4)
	m.bevel_box(Vector3(-1.5, -0.08, front - 0.1), Vector3(0.08, 0.3, 0.18), 0.025, NAVY, mirror)
	m.box(Vector3(-1.46, -0.08, front - 0.06), Vector3(0.02, 0.25, 0.13), MINT, mirror)
	# Schlanke Motorhaube (Maschinengrün) mit Auspuff links.
	m.bevel_box(Vector3(0.0, -1.5, -1.9), Vector3(1.3, 0.24, 1.4), 0.11, MACHINE_GREEN)
	m.bevel_box(Vector3(0.0, -1.37, -2.45), Vector3(0.9, 0.06, 0.14), 0.025, NAVY_DARK)
	m.tube(Vector3(-0.55, -1.45, -1.45), Vector3(-0.55, -0.98, -1.45), 0.04, 0.036, 8, CHROME)
	m.tube(Vector3(-0.55, -0.98, -1.45), Vector3(-0.55, -0.92, -1.48), 0.036, 0.032, 8, NAVY_DARK)
	_add(r, m.commit(), "Body")
	r.add_child(HarvesterArm.new())
	return r


## Hubsteiger-Korb: Geländer aus runden Rohren (Türkis) mit cremefarbenen Trittblechen,
## Bedienpult mit Knöpfen und Joystick, Firmenwimpel, ein Leitkegel im Korb (Kenney) und
## der Ausleger, der schräg nach hinten unten führt.
static func _platform() -> Node3D:
	var r: Node3D = _root("Platform")
	var m: ToonMesh = ToonMesh.new()
	var hx: float = 0.78
	var hz: float = 0.64
	var top: float = -0.62
	var corners: Array[Vector3] = [
		Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)
	]
	for y: float in [top, -1.08]:
		var ring_pts: Array[Vector3] = []
		for c: Vector3 in corners:
			ring_pts.append(c + Vector3(0, y, 0))
		ring_pts.append(ring_pts[0])
		m.path(ring_pts, 0.032 if y == top else 0.024, 8, TEAL)
	for c: Vector3 in corners:
		m.tube(c + Vector3(0, -1.72, 0), c + Vector3(0, top, 0), 0.035, 0.035, 8, TEAL)
		m.sphere(c + Vector3(0, top + 0.02, 0), 0.045, NAVY, 8, 5)
	# Trittbleche mit Korallenstreifen.
	for i: int in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var mid: Vector3 = (a + b) * 0.5 + Vector3(0, -1.45, 0)
		var along: Vector3 = b - a
		var basis: Basis = Basis(
			along.normalized(), Vector3.UP, along.normalized().cross(Vector3.UP)
		)
		m.bevel_box(mid, Vector3(along.length(), 0.42, 0.04), 0.015, CREAM, basis)
		m.box(mid + Vector3(0, 0.12, 0), Vector3(along.length() * 0.98, 0.06, 0.05), CORAL, basis)
	m.bevel_box(Vector3(0, -1.74, 0), Vector3(hx * 2.0, 0.06, hz * 2.0), 0.02, NAVY_DARK)
	# Bedienpult am vorderen Geländer rechts.
	m.bevel_box(Vector3(0.48, -0.72, -0.55), Vector3(0.34, 0.2, 0.18), 0.04, NAVY)
	m.bevel_box(Vector3(0.48, -0.61, -0.55), Vector3(0.3, 0.03, 0.14), 0.01, NAVY_DARK)
	for k: int in 3:
		m.sphere(Vector3(0.38 + 0.08 * k, -0.585, -0.58), 0.022, LIGHTS[(k * 3) % 4], 6, 4)
	m.tube(Vector3(0.6, -0.6, -0.5), Vector3(0.62, -0.5, -0.52), 0.012, 0.01, 6, NAVY_DARK)
	m.sphere(Vector3(0.62, -0.49, -0.52), 0.028, CORAL, 8, 5)
	# Wimpel am hinteren linken Pfosten.
	var pole: Vector3 = Vector3(-hx, top, hz)
	m.tube(pole, pole + Vector3(0, 0.9, 0), 0.015, 0.012, 6, CREAM)
	m.poly(
		[
			pole + Vector3(0, 0.88, 0),
			pole + Vector3(0.0, 0.62, 0),
			pole + Vector3(0.42, 0.74, -0.05)
		],
		CORAL,
		Vector3.BACK
	)
	# Ausleger nach hinten unten (Teleskop: zwei Stufen).
	m.bevel_box(Vector3(0, -1.95, 0.2), Vector3(0.5, 0.3, 0.5), 0.06, NAVY_DARK)
	_beam(m, Vector3(0.0, -2.0, 0.5), Vector3(0.0, -18.0, 15.0), 0.42, CREAM)
	_beam(m, Vector3(0.0, -17.0, 14.0), Vector3(0.0, -48.0, 41.0), 0.62, TEAL)
	_add(r, m.commit(), "Body")
	_part(r, LIFT_CONE, Vector3(-0.45, -1.71, -0.35), Vector3(0, 20, 0), 1.0)
	return r


## Hubschrauber-Kanzel: geschwungene Kanzelstreben, Mittelstrebe, Instrumentenbrett mit
## Rundinstrumenten und Kartenbildschirm, Steuerknüppel, Kufen (Creme) unten außen.
static func _helicopter() -> Node3D:
	var r: Node3D = _root("Helicopter")
	var m: ToonMesh = ToonMesh.new()
	for sx: float in [-1.0, 1.0]:
		var pts: Array[Vector3] = [
			Vector3(0.64 * sx, -0.9, -0.72),
			Vector3(0.72 * sx, -0.3, -0.84),
			Vector3(0.64 * sx, 0.22, -0.66),
			Vector3(0.44 * sx, 0.52, -0.22),
		]
		m.path(pts, 0.03, 6, NAVY)
		# Kufen mit Bügeln.
		m.path(
			[
				Vector3(1.08 * sx, -1.78, -1.25),
				Vector3(1.08 * sx, -1.8, 1.3),
				Vector3(1.08 * sx, -1.62, 1.55)
			],
			0.05,
			8,
			CREAM
		)
		m.path([Vector3(1.08 * sx, -1.78, -1.25), Vector3(1.04 * sx, -1.68, -1.45)], 0.05, 8, CREAM)
		m.tube(
			Vector3(1.08 * sx, -1.78, -0.5), Vector3(0.62 * sx, -1.2, -0.4), 0.035, 0.035, 6, NAVY
		)
		m.tube(Vector3(1.08 * sx, -1.78, 0.8), Vector3(0.62 * sx, -1.2, 0.7), 0.035, 0.035, 6, NAVY)
		# Türrahmen hinten.
		m.tube(Vector3(0.72 * sx, -1.0, 0.2), Vector3(0.5 * sx, 0.55, 0.15), 0.03, 0.03, 6, NAVY)
	m.path(
		[Vector3(-0.44, 0.52, -0.22), Vector3(0.0, 0.6, -0.15), Vector3(0.44, 0.52, -0.22)],
		0.032,
		6,
		NAVY
	)
	# Instrumentenbrett.
	m.bevel_box(Vector3(0.0, -0.84, -0.72), Vector3(1.24, 0.16, 0.34), 0.06, NAVY_DARK)
	m.bevel_box(Vector3(0.0, -0.74, -0.65), Vector3(1.0, 0.06, 0.24), 0.025, NAVY)
	for k: int in 4:
		var c: Vector3 = Vector3(-0.42 + 0.17 * k + (0.34 if k >= 2 else 0.0), -0.7, -0.62)
		_gauge(m, c, Vector3(0, 0.8, 0.6).normalized(), 0.06, LIGHTS[(k + 2) % 4])
	_screen(m, Vector3(0.0, -0.69, -0.63), Vector3(0.26, 0.15, 0.03), Vector3(-0.85, 0, 0))
	# Steuerknüppel.
	m.tube(Vector3(0.08, -1.25, -0.25), Vector3(0.1, -0.95, -0.32), 0.02, 0.016, 6, NAVY_DARK)
	m.bevel_box(Vector3(0.1, -0.92, -0.33), Vector3(0.05, 0.08, 0.05), 0.015, CORAL)
	m.bevel_box(Vector3(0.0, -1.28, 0.1), Vector3(1.6, 0.06, 1.6), 0.02, NAVY_DARK)
	_add(r, m.commit(), "Body")
	return r


## Kleinflugzeug (Hochdecker): Frontscheiben-Holme, Tragfläche oben (weiß mit
## Korallenstreifen), Flügelstreben, Instrumentenbrett mit Steuerhorn.
static func _plane() -> Node3D:
	var r: Node3D = _root("Plane")
	var m: ToonMesh = ToonMesh.new()
	for sx: float in [-1.0, 1.0]:
		m.tube(
			Vector3(0.56 * sx, -0.66, -0.72), Vector3(0.46 * sx, 0.36, -0.42), 0.026, 0.024, 6, NAVY
		)
		# Tragfläche mit abgerundeter Vorderkante und Streifen.
		m.bevel_box(Vector3(3.4 * sx, 0.6, 0.0), Vector3(5.6, 0.12, 1.3), 0.05, CREAM)
		m.box(Vector3(3.4 * sx, 0.6, -0.42), Vector3(5.62, 0.125, 0.16), CORAL)
		m.bevel_box(Vector3(6.15 * sx, 0.6, 0.0), Vector3(0.12, 0.16, 1.32), 0.04, CORAL)
		m.tube(
			Vector3(0.95 * sx, -1.0, 0.05), Vector3(3.6 * sx, 0.55, -0.05), 0.045, 0.045, 8, CREAM
		)
		m.tube(Vector3(0.95 * sx, -1.0, 0.45), Vector3(3.2 * sx, 0.55, 0.4), 0.035, 0.035, 8, CREAM)
	m.bevel_box(Vector3(0.0, 0.62, 0.0), Vector3(1.4, 0.08, 1.3), 0.03, CREAM.darkened(0.06))
	# Instrumentenbrett und Steuerhorn.
	m.bevel_box(Vector3(0.0, -0.74, -0.66), Vector3(1.22, 0.14, 0.3), 0.05, NAVY_DARK)
	for k: int in 3:
		_gauge(
			m,
			Vector3(-0.4 + 0.2 * k, -0.66, -0.56),
			Vector3(0, 0.8, 0.6).normalized(),
			0.055,
			LIGHTS[k + 1]
		)
	m.tube(Vector3(-0.25, -0.8, -0.45), Vector3(-0.25, -0.75, -0.3), 0.018, 0.018, 6, NAVY)
	m.path(
		[Vector3(-0.38, -0.72, -0.3), Vector3(-0.25, -0.76, -0.3), Vector3(-0.12, -0.72, -0.3)],
		0.02,
		6,
		NAVY_DARK
	)
	_add(r, m.commit(), "Body")
	return r


## Frachtflugzeug, Blick aus der offenen Heckrampe: Laderaum in Marineblau mit Spanten,
## Leuchtbändern und Zurrgurten; am Rand Kisten (Kenney Car Kit) und Holzstapel (Kenney
## Nature Kit), die Rampenkante mit Creme/Koralle-Winkeln.
static func _cargo() -> Node3D:
	var r: Node3D = _root("Cargo")
	var m: ToonMesh = ToonMesh.new()
	var hx: float = 1.55
	var edge: float = -1.75
	for sx: float in [-1.0, 1.0]:
		m.bevel_box(Vector3(hx * sx, -0.7, edge + 2.0), Vector3(0.06, 1.9, 4.0), 0.02, NAVY)
		m.bevel_box(Vector3(hx * sx, -0.7, edge), Vector3(0.16, 1.95, 0.16), 0.05, NAVY_DARK)
		for k: int in 3:
			var z: float = edge + 0.9 + 1.0 * k
			m.bevel_box(
				Vector3((hx - 0.05) * sx, -0.7, z), Vector3(0.1, 1.9, 0.09), 0.03, NAVY_DARK
			)
			# Zurrgurt (Koralle) quer über die Wand.
			m.box(Vector3((hx - 0.08) * sx, -0.95, z + 0.5), Vector3(0.02, 0.06, 0.9), CORAL)
		m.bevel_box(
			Vector3((hx - 0.12) * sx, 0.18, edge + 2.0), Vector3(0.05, 0.05, 3.8), 0.015, AMBER
		)
	# Decke hell (Creme), damit der Laderaum nicht als schwarzes Loch wirkt.
	m.bevel_box(Vector3(0.0, 0.26, edge + 2.0), Vector3(hx * 2.0, 0.07, 4.0), 0.02, CREAM)
	m.bevel_box(Vector3(0.0, 0.2, edge), Vector3(hx * 2.0 + 0.12, 0.14, 0.14), 0.05, NAVY)
	m.bevel_box(Vector3(0.0, -1.68, edge + 2.0), Vector3(hx * 2.0, 0.07, 4.0), 0.02, NAVY_DARK)
	# Rampenkante: Winkel abwechselnd Creme und Koralle.
	var n: int = 10
	for k: int in n:
		var x0: float = -hx + 2.0 * hx * float(k) / n
		var x1: float = -hx + 2.0 * hx * float(k + 1) / n
		m.box(
			Vector3((x0 + x1) * 0.5, -1.63, edge + 0.06),
			Vector3(x1 - x0, 0.06, 0.12),
			CREAM if k % 2 == 0 else CORAL
		)
	_add(r, m.commit(), "Body")
	_part(r, CARGO_CRATE, Vector3(-1.2, -1.645, edge + 1.6), Vector3(0, 12, 0), 0.8)
	_part(r, CARGO_CRATE, Vector3(-1.2, -1.2, edge + 1.65), Vector3(0, -8, 0), 0.7)
	_part(r, CARGO_LOGS, Vector3(1.05, -1.645, edge + 1.7), Vector3(0, 90, 0), 1.0)
	return r


## Ballonkorb: Korbrand mit Lederpolster, Flechtwerk mit Streifen, Seile zum Brenner,
## Brenner mit Flamme, gestreifte Hülle (Koralle, Creme, Türkis) und Sandsäcke außen.
static func _balloon() -> Node3D:
	var r: Node3D = _root("Balloon")
	var m: ToonMesh = ToonMesh.new()
	var h: float = 0.8
	var rim_y: float = -0.78
	for k: int in 4:
		var a: float = PI * 0.5 * k
		var basis: Basis = Basis(Vector3.UP, a)
		var c: Vector3 = basis * Vector3(0, rim_y, -h)
		m.bevel_box(c, Vector3(h * 2.0 + 0.1, 0.11, 0.13), 0.05, WICKER_DARK, basis)
		m.bevel_box(c + Vector3(0, 0.06, 0), Vector3(h * 2.0, 0.03, 0.08), 0.012, CREAM, basis)
		m.bevel_box(
			basis * Vector3(0, rim_y - 0.55, -h), Vector3(h * 2.0, 1.0, 0.08), 0.02, WICKER, basis
		)
		for j: int in 4:
			m.box(
				basis * Vector3(0, rim_y - 0.2 - 0.22 * j, -h - 0.042),
				Vector3(h * 2.0, 0.05, 0.01),
				WICKER_DARK,
				basis
			)
		# Sandsack außen am Rand.
		m.sphere(
			basis * Vector3(0.45, rim_y - 0.32, -h - 0.16),
			0.13,
			CREAM,
			8,
			5,
			Vector3(1.0, 1.3, 0.8)
		)
		m.tube(
			basis * Vector3(0.45, rim_y - 0.15, -h - 0.15),
			basis * Vector3(0.45, rim_y, -h - 0.06),
			0.01,
			0.01,
			4,
			ROPE
		)
	var ring_y: float = 2.4
	for x: float in [-h, h]:
		for z: float in [-h, h]:
			m.tube(Vector3(x, rim_y, z), Vector3(x * 0.42, ring_y, z * 0.42), 0.014, 0.014, 5, ROPE)
	m.ring(Vector3(0.0, ring_y, 0.0), Vector3.UP, 0.36, 0.035, NAVY_DARK, 24, 6)
	m.tube(
		Vector3(0.0, ring_y - 0.2, 0.0), Vector3(0.0, ring_y + 0.15, 0.0), 0.16, 0.14, 10, CHROME
	)
	m.tube(Vector3(0.0, ring_y + 0.15, 0.0), Vector3(0.0, ring_y + 0.9, 0.0), 0.12, 0.0, 8, AMBER)
	m.tube(Vector3(0.0, ring_y + 0.15, 0.0), Vector3(0.0, ring_y + 0.55, 0.0), 0.07, 0.0, 8, CREAM)
	_envelope(m, Vector3(0.0, ring_y + 8.0, 0.0), 7.5, 18, 10)
	_add(r, m.commit(), "Body")
	return r


## Suborbital-Kapsel: rundes Bullauge in Blickrichtung der Grundneigung. Die Platte mit
## Loch deckt die Bildränder ab, dazu ein kräftiger Ring mit Schrauben, eine Ablage mit
## bunten Kontrollleuchten und eine Astronauten-Figur (Quaternius Space Kit) als Maskottchen.
static func _capsule() -> Node3D:
	var r: Node3D = _root("Capsule")
	var pivot: Node3D = Node3D.new()
	pivot.name = "Window"
	pivot.rotation = Vector3(deg_to_rad(-27.0), 0.0, 0.0)
	r.add_child(pivot)
	var m: ToonMesh = ToonMesh.new()
	var dist: float = 0.6
	var r_in: float = 0.4
	var z: float = -dist
	_window_plate(m, r_in, 2.5, 48, z, STATION_SHELL.darkened(0.04))
	# Plattenfugen (dezente Linien).
	for x: float in [-0.62, 0.62]:
		m.box(Vector3(x, 0.0, z + 0.004), Vector3(0.01, 5.0, 0.004), CHROME)
	m.ring(Vector3(0, 0, z + 0.02), Vector3.BACK, r_in + 0.02, 0.03, NAVY, 48, 6)
	for k: int in 16:
		var a: float = TAU * float(k) / 16.0
		var bolt: Vector3 = Vector3(cos(a), sin(a), 0.0) * (r_in + 0.075)
		m.sphere(bolt + Vector3(0.0, 0.0, z + 0.02), 0.012, CREAM, 6, 4)
	# Eckablagen: links das Maskottchen, rechts Kontrollleuchten.
	for sx: float in [-1.0, 1.0]:
		m.bevel_box(
			Vector3(0.47 * sx, -0.235, z + 0.05), Vector3(0.2, 0.025, 0.09), 0.01, NAVY_DARK
		)
	for k: int in 3:
		var p: Vector3 = Vector3(0.41 + 0.055 * k, -0.205, z + 0.06)
		m.bevel_box(p, Vector3(0.04, 0.035, 0.03), 0.006, NAVY)
		m.sphere(p + Vector3(0, 0.022, 0), 0.012, LIGHTS[(k * 3) % 5], 6, 4)
	# Haltegriffe links und rechts.
	for sx: float in [-1.0, 1.0]:
		m.path(
			[
				Vector3(0.5 * sx, -0.22, z + 0.01),
				Vector3(0.52 * sx, -0.22, z + 0.07),
				Vector3(0.52 * sx, 0.18, z + 0.07),
				Vector3(0.5 * sx, 0.18, z + 0.01)
			],
			0.012,
			6,
			CORAL
		)
	_add(pivot, m.commit(), "Plate")
	_figure(pivot, MASCOT, Vector3(-0.46, -0.222, z + 0.06), Vector3(0, 30, 0), 0.09)
	return r


## Orbitalstation: achteckiges Kuppelfenster nach unten geneigt (deckt nur die Bildecken),
## draußen Solarflügel, Antenne, Radarschüssel und ein Wohnmodul aus dem Space-Kit
## (Quaternius, CC0) am Rand des Blickfelds; beim Umsehen kommen sie ganz ins Bild.
static func _station() -> Node3D:
	var r: Node3D = _root("Station")
	var pivot: Node3D = Node3D.new()
	pivot.name = "Window"
	pivot.rotation = Vector3(deg_to_rad(-32.0), 0.0, 0.0)
	r.add_child(pivot)
	var m: ToonMesh = ToonMesh.new()
	var dist: float = 0.6
	var r_in: float = 0.48
	_window_plate(m, r_in, 2.5, 8, -dist, STATION_SHELL)
	var c: float = r_in / cos(PI / 8.0)
	for k: int in 8:
		var a0: float = TAU * float(k) / 8.0
		var a1: float = TAU * float(k + 1) / 8.0
		var p0: Vector3 = Vector3(cos(a0), sin(a0), 0.0) * c + Vector3(0.0, 0.0, -dist + 0.01)
		var p1: Vector3 = Vector3(cos(a1), sin(a1), 0.0) * c + Vector3(0.0, 0.0, -dist + 0.01)
		m.tube(p0, p1, 0.022, 0.022, 6, NAVY)
		m.sphere(p0, 0.03, CORAL if k % 2 == 0 else TEAL, 6, 4)
	# Bedienleiste unten.
	m.bevel_box(Vector3(0.0, -0.66, -dist + 0.03), Vector3(0.7, 0.08, 0.06), 0.02, NAVY_DARK)
	for k: int in 6:
		m.sphere(Vector3(-0.25 + 0.1 * k, -0.66, -dist + 0.065), 0.014, LIGHTS[(k + 3) % 4], 6, 4)
	_add(pivot, m.commit(), "Plate")
	_part(r, SPACE_SOLAR, Vector3(4.6, -2.6, -6.5), Vector3(0.0, -25.0, 10.0), 1.0, true)
	_part(r, SPACE_ANTENNA, Vector3(-3.4, -4.4, -4.6), Vector3(0.0, 0.0, -12.0), 1.0, true)
	_part(r, SPACE_RADAR, Vector3(-4.2, -2.8, -7.5), Vector3(0.0, 35.0, 0.0), 1.0, true)
	_part(r, SPACE_MODULE, Vector3(6.5, -5.5, -2.0), Vector3(0.0, 10.0, 90.0), 1.0, true)
	return r


## Rundinstrument: Gehäuse, helles Zifferblatt, Zeiger in [param needle] (Normale
## [param n] zeigt zum Betrachter).
static func _gauge(m: ToonMesh, c: Vector3, n: Vector3, radius: float, needle: Color) -> void:
	m.tube(c - n * 0.02, c + n * 0.008, radius, radius * 0.96, 12, NAVY_DARK)
	m.disc(c + n * 0.009, n, radius * 0.82, GAUGE, 12)
	var side: Vector3 = n.cross(Vector3.RIGHT).normalized()
	var dir: Vector3 = (side * 0.6 + Vector3.RIGHT * 0.8).normalized()
	m.tube(c + n * 0.011, c + n * 0.011 + dir * radius * 0.7, 0.006, 0.003, 4, needle)


## Kleiner Bildschirm (Rodungsplan: grüne und ockerfarbene Flächen) mit Rahmen.
static func _screen(m: ToonMesh, c: Vector3, size: Vector3, tilt: Vector3) -> void:
	var basis: Basis = Basis.from_euler(tilt)
	m.bevel_box(c, size, 0.012, NAVY_DARK, basis)
	var n: Vector3 = basis * Vector3.BACK
	var off: Vector3 = n * (size.z * 0.5 + 0.002)
	var ux: Vector3 = basis * Vector3.RIGHT * size.x * 0.42
	var uy: Vector3 = basis * Vector3.UP * size.y * 0.38
	m.poly(
		[c + off - ux - uy, c + off + ux - uy, c + off + ux + uy, c + off - ux + uy],
		TEAL.darkened(0.25),
		n
	)
	var off2: Vector3 = off + n * 0.001
	m.poly(
		[
			c + off2 - ux * 0.2 - uy,
			c + off2 + ux - uy,
			c + off2 + ux + uy * 0.2,
			c + off2 - ux * 0.2 + uy * 0.5
		],
		AMBER,
		n
	)
	m.disc(c + off2 + n * 0.001 - ux * 0.5 + uy * 0.3, n, size.y * 0.08, CORAL, 8)


## Gestreifte Ballonhülle: Kugel mit [param gores] Bahnen in den Farben [constant ENVELOPE],
## unten offen zum Brenner hin.
static func _envelope(m: ToonMesh, center: Vector3, radius: float, gores: int, rings: int) -> void:
	for j: int in rings:
		var t0: float = PI * float(j) / float(rings)
		var t1: float = PI * float(j + 1) / float(rings)
		if t1 > PI * 0.86:
			break
		for i: int in gores:
			var p0: float = TAU * float(i) / float(gores)
			var p1: float = TAU * float(i + 1) / float(gores)
			var a: Vector3 = ToonMesh.sph(t0, p0)
			var b: Vector3 = ToonMesh.sph(t0, p1)
			var cc: Vector3 = ToonMesh.sph(t1, p1)
			var d: Vector3 = ToonMesh.sph(t1, p0)
			var on: Vector3 = (a + b + cc + d).normalized()
			var col: Color = ENVELOPE[i % ENVELOPE.size()]
			m.quad(
				_drop(a, center, radius),
				_drop(b, center, radius),
				_drop(cc, center, radius),
				_drop(d, center, radius),
				ToonMesh.shade(col, on),
				on
			)


## Punkt der Ballonhülle: nach unten schmaler (Tropfenform).
static func _drop(v: Vector3, center: Vector3, radius: float) -> Vector3:
	var k: float = 1.0 - 0.35 * clampf(-v.y, 0.0, 1.0)
	return center + Vector3(v.x * k, v.y * 1.1, v.z * k) * radius


## Platte (Ebene z = [param z], Normale +Z) mit Loch: außen ein Quadrat der halben
## Kantenlänge [param half], innen ein regelmäßiges Vieleck mit [param segments] Ecken und
## dem Inkreis-Radius [param r_in] (bei vielen Ecken praktisch ein Kreis).
static func _window_plate(
	m: ToonMesh, r_in: float, half: float, segments: int, z: float, col: Color
) -> void:
	var n: int = maxi(segments, 3)
	var circum: float = r_in / cos(PI / float(n))
	for i: int in n:
		var a0: float = TAU * float(i) / float(n)
		var a1: float = TAU * float(i + 1) / float(n)
		var i0: Vector3 = Vector3(cos(a0) * circum, sin(a0) * circum, z)
		var i1: Vector3 = Vector3(cos(a1) * circum, sin(a1) * circum, z)
		var o0: Vector3 = _to_square(a0, half, z)
		var o1: Vector3 = _to_square(a1, half, z)
		m.quad(i0, o0, o1, i1, col, Vector3.BACK)


## Punkt auf dem Rand eines Quadrats (halbe Kantenlänge [param half]) in Richtung [param a].
static func _to_square(a: float, half: float, z: float) -> Vector3:
	var d: Vector2 = Vector2(cos(a), sin(a))
	var k: float = half / maxf(absf(d.x), absf(d.y))
	return Vector3(d.x * k, d.y * k, z)


## Kastenträger von [param a] nach [param b] (Ausleger) mit Fase.
static func _beam(m: ToonMesh, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var d: Vector3 = b - a
	var length: float = d.length()
	if length < 1e-4:
		return
	var z: Vector3 = d / length
	var ref: Vector3 = Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x: Vector3 = ref.cross(z).normalized()
	var y: Vector3 = z.cross(x).normalized()
	m.bevel_box((a + b) * 0.5, Vector3(thick, thick, length), thick * 0.2, col, Basis(x, y, z))


## Paket-Teil der Rolle [param role_name] als verschmolzenes Mesh mit Toon-Material an
## [param parent]; fehlt die Rolle, bleibt der Rahmen ohne das Teil.
static func _part(
	parent: Node3D,
	role_name: String,
	pos: Vector3,
	rot_deg: Vector3,
	scale_factor: float,
	bright: bool = false
) -> MeshInstance3D:
	var mesh: ArrayMesh = AssetMeshes.mesh_for(role_name)
	if mesh == null:
		push_warning("CockpitFrames: Rolle fehlt: %s" % role_name)
		return null
	var mi: MeshInstance3D = _add(parent, mesh, role_name)
	mi.material_override = ToonMesh.material_bright() if bright else ToonMesh.material_cockpit()
	mi.position = pos
	mi.rotation = Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	mi.scale = Vector3.ONE * scale_factor
	return mi


## Animierte Figur (Szenen-Rolle mit `animation`, z. B. Maskottchen) an [param parent].
static func _figure(
	parent: Node3D, role_name: String, pos: Vector3, rot_deg: Vector3, height: float
) -> Node3D:
	var role: AssetMap.Role = AssetMap.shared().role(role_name)
	var path: String = role.model if role != null else ""
	var packed: PackedScene = load(path) as PackedScene if ResourceLoader.exists(path) else null
	if packed == null:
		push_warning("CockpitFrames: Modell fehlt: %s" % path)
		return null
	var n: Node3D = packed.instantiate() as Node3D
	AssetMeshes.toonify(n)
	n.name = role_name
	n.position = pos
	n.rotation = Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	n.scale = Vector3.ONE * (height / maxf(role.height_m, 1e-3))
	for gi: Node in n.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	var players: Array[Node] = n.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty() and role.animation != "":
		var ap: AnimationPlayer = players[0] as AnimationPlayer
		if ap.has_animation(role.animation):
			ap.get_animation(role.animation).loop_mode = Animation.LOOP_LINEAR
			ap.play(role.animation)
	return n


static func _root(node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	return n


static func _add(parent: Node3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	# Innenräume mit Grundhelligkeit (Paket Q, H9: Laderaum und Stationsfenster waren schwarz).
	inst.material_override = ToonMesh.material_cockpit()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)
	return inst
