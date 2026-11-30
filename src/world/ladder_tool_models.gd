class_name LadderToolModels
extends RefCounted
## Platzhalter-Modelle der Werkzeug-Leiter von ganz unten (M5.6b) im Stil der übrigen
## Ego-Werkzeuge ([ToolModels]): kräftige Low-Poly-Formen, flache Toon-Schattierung, Farben aus
## der Palette der Werkzeuge. Sie gelten, bis eigene Modelle unter
## `assets/models/tools/ladder/<tool>.glb` liegen ([method ToolModels.held_scene]).
##
## Konvention wie bei der Axt: Griff am Ursprung, Arbeitsende entlang +Y, Klinge in der
## XY-Ebene (Schneide nach +X), Dicke entlang Z. Leicht überzeichnet, damit auch der
## Zahnstocher im Bild erkennbar ist.
##
## Scheren haben eine bewegliche Hälfte: Knoten „Jaw“ (Drehpunkt im Gelenk, Drehung um Z),
## darunter das Mesh „JawMesh“; [HeldTool] öffnet und schließt sie ([method ToolSwing.jaw]).

## Werkzeuge mit Platzhalter (IDs aus balance.json `tools`).
const IDS: PackedStringArray = [
	"toothpick",
	"craft_scissors",
	"pocket_knife",
	"bread_knife",
	"pruning_shears",
	"handsaw",
	"hatchet",
	"splitting_axe",
]
## Öffnungswinkel der Scheren-Hälfte bei jaw = 1 (rad).
const JAW_OPEN: float = 0.55

const PICK_WOOD: Color = Color(0.93, 0.8, 0.56)
const FRILL: Color = Color(0.98, 0.45, 0.42)
const FRILL_2: Color = Color(1.0, 0.84, 0.3)
const KID_TEAL: Color = Color(0.25, 0.75, 0.78)
const KID_SUN: Color = Color(1.0, 0.78, 0.25)
const BLADE: Color = Color(0.78, 0.84, 0.9)
const BLADE_EDGE: Color = Color(0.95, 0.98, 1.0)
const KNIFE_RED: Color = Color(0.88, 0.25, 0.22)
const DOT: Color = Color(0.98, 0.93, 0.85)
const HANDLE_WOOD: Color = Color(0.62, 0.38, 0.2)
const RIVET: Color = Color(0.86, 0.8, 0.62)
const SHEAR_RED: Color = Color(0.92, 0.36, 0.3)
const SHEAR_GRIP: Color = Color(0.2, 0.22, 0.27)
const SAW_BLADE: Color = Color(0.74, 0.78, 0.82)
const SAW_HANDLE: Color = Color(0.82, 0.55, 0.3)
const HEAD_BLACK: Color = Color(0.24, 0.26, 0.3)
const FIBRE_ORANGE: Color = Color(0.98, 0.55, 0.16)


## true, wenn es für [param tool_id] einen Platzhalter gibt.
static func has(tool_id: String) -> bool:
	return IDS.has(tool_id)


## Platzhalter für [param tool_id] als Knoten mit Mesh „Body“ (und bei Scheren „Jaw“); null für
## unbekannte IDs.
static func build(tool_id: String) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Placeholder_" + tool_id
	var jaw: ArrayMesh = null
	var pivot: Vector3 = Vector3.ZERO
	match tool_id:
		"toothpick":
			_mesh(root, toothpick(), "Body")
		"craft_scissors":
			_mesh(root, scissors_half(false, 1.0, KID_TEAL), "Body")
			jaw = scissors_half(true, 1.0, KID_SUN)
		"pocket_knife":
			_mesh(root, pocket_knife(), "Body")
		"bread_knife":
			_mesh(root, bread_knife(), "Body")
		"pruning_shears":
			_mesh(root, shears_half(false), "Body")
			jaw = shears_half(true)
		"handsaw":
			_mesh(root, handsaw(), "Body")
		"hatchet":
			_mesh(root, hatchet(), "Body")
		"splitting_axe":
			_mesh(root, splitting_axe(), "Body")
		_:
			root.free()
			return null
	if jaw != null:
		var j: Node3D = Node3D.new()
		j.name = "Jaw"
		j.position = pivot
		root.add_child(j)
		_mesh(j, jaw, "JawMesh")
	return root


## Zahnstocher: spitzer Holzstab mit Partyfähnchen am hinteren Ende (Kantinenbuffet).
static func toothpick() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.tube(Vector3(0, -0.02, 0), Vector3(0, 0.07, 0), 0.0042, 0.0042, 6, PICK_WOOD)
	m.tube(Vector3(0, 0.07, 0), Vector3(0, 0.1, 0), 0.0042, 0.0004, 6, PICK_WOOD)
	m.tube(Vector3(0, -0.02, 0), Vector3(0, -0.045, 0), 0.0042, 0.0004, 6, PICK_WOOD)
	# Fähnchen: gekräuselte Folie in zwei Farben.
	for k: int in 6:
		var a: float = TAU * float(k) / 6.0
		var d: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var c: Color = FRILL if k % 2 == 0 else FRILL_2
		m.tri(
			Vector3(0, -0.012, 0) + d * 0.004,
			Vector3(0, -0.02, 0) + d * 0.014,
			Vector3(0, -0.004, 0) + d * 0.014,
			c,
			d
		)
	m.tube(Vector3(0, -0.018, 0), Vector3(0, -0.006, 0), 0.0058, 0.0058, 8, FRILL)
	return m.commit()


## Hälfte einer Bastelschere (Kinderschere, runde Spitze): Griffauge unten, kurze Klinge
## oben; [param mirror] spiegelt die Hälfte (die bewegliche Seite). Gelenk am Ursprung.
static func scissors_half(mirror: bool, size: float, grip: Color) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var sx: float = -1.0 if mirror else 1.0
	var z: float = 0.003 * sx
	# Klinge: verjüngt nach oben, runde Spitze.
	var pts: Array[Vector3] = [
		Vector3(0.0, 0.0, z),
		Vector3(0.017 * sx, 0.004, z) * size,
		Vector3(0.011 * sx, 0.068, z) * size,
		Vector3(0.0, 0.075, z) * size,
		Vector3(-0.004 * sx, 0.004, z) * size,
	]
	m.prism([pts[0], pts[1], pts[2], pts[3]], Vector3(0, 0, 0.0025 * sx), 0.0, BLADE)
	m.tube(pts[3] - Vector3(0, 0.004, 0), pts[3], 0.004, 0.004, 6, BLADE_EDGE)
	# Griffauge aus Kunststoff.
	m.ring(Vector3(-0.022 * sx, -0.035, z) * size, Vector3.BACK, 0.016 * size, 0.0055, grip, 12, 5)
	m.tube(Vector3(0.0, -0.003, z), Vector3(-0.012 * sx, -0.022, z) * size, 0.006, 0.006, 6, grip)
	if not mirror:
		m.tube(Vector3(0, 0, -0.006), Vector3(0, 0, 0.006), 0.0055, 0.0055, 8, BLADE_EDGE)
	return m.commit()


## Taschenmesser: rote Schalen mit rundem Punkt, ausgeklappte Klinge nach +Y, Korkenzieher-
## Rücken angedeutet.
static func pocket_knife() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.bevel_box(Vector3(0, -0.035, 0), Vector3(0.026, 0.09, 0.018), 0.007, KNIFE_RED)
	for sz: float in [1.0, -1.0]:
		m.disc(Vector3(0, -0.03, 0.0095 * sz), Vector3(0, 0, sz), 0.0055, DOT, 10)
	# Messingstift oben.
	m.tube(Vector3(0, 0.004, -0.01), Vector3(0, 0.004, 0.01), 0.004, 0.004, 6, RIVET)
	# Klinge: Rücken links, Schneide rechts, Spitze nach oben.
	m.prism(
		[
			Vector3(-0.009, 0.002, -0.002),
			Vector3(0.01, 0.002, -0.002),
			Vector3(0.006, 0.06, -0.002),
			Vector3(-0.009, 0.075, -0.002)
		],
		Vector3(0, 0, 0.004),
		0.0,
		BLADE
	)
	m.box(Vector3(0.006, 0.03, 0.0), Vector3(0.006, 0.05, 0.0045), BLADE_EDGE)
	# Korkenzieher (eingeklappt) am Rücken.
	m.path(
		[Vector3(-0.014, -0.07, 0), Vector3(-0.017, -0.05, 0), Vector3(-0.013, -0.03, 0)],
		0.002,
		5,
		BLADE
	)
	return m.commit()


## Brotmesser: langer Wellenschliff, Holzgriff mit zwei Nieten.
static func bread_knife() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.bevel_box(Vector3(0, -0.05, 0), Vector3(0.024, 0.11, 0.018), 0.007, HANDLE_WOOD)
	for y: float in [-0.08, -0.03]:
		for sz: float in [1.0, -1.0]:
			m.disc(Vector3(0, y, 0.0095 * sz), Vector3(0, 0, sz), 0.004, RIVET, 8)
	m.bevel_box(Vector3(0, 0.008, 0), Vector3(0.028, 0.012, 0.02), 0.003, BLADE.darkened(0.15))
	m.prism(
		[
			Vector3(-0.012, 0.012, -0.0015),
			Vector3(0.014, 0.012, -0.0015),
			Vector3(0.012, 0.21, -0.0015),
			Vector3(-0.012, 0.225, -0.0015)
		],
		Vector3(0, 0, 0.003),
		0.0,
		BLADE
	)
	# Wellenschliff: kleine Bögen an der Schneide.
	for k: int in 12:
		var y: float = 0.022 + 0.0155 * k
		m.sphere(Vector3(0.0125, y, 0), 0.0045, BLADE_EDGE, 6, 3, Vector3(0.6, 1.0, 0.35))
	return m.commit()


## Hälfte einer Gartenschere (Bypass): langer, gebogener Griff mit Gummi, gekrümmte Klinge
## bzw. Gegenklinge ([param mirror]). Gelenk am Ursprung.
static func shears_half(mirror: bool) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var sx: float = -1.0 if mirror else 1.0
	var z: float = 0.004 * sx
	var grip: Array[Vector3] = [
		Vector3(0.0, -0.005, z),
		Vector3(0.012 * sx, -0.05, z),
		Vector3(0.022 * sx, -0.1, z),
		Vector3(0.026 * sx, -0.15, z),
	]
	m.path(grip.slice(0, 2), 0.009, 6, SHEAR_RED)
	m.path(grip.slice(1, 4), 0.011, 6, SHEAR_GRIP if mirror else SHEAR_RED)
	# Klinge: gekrümmt, Spitze nach oben.
	var blade: Color = BLADE if not mirror else BLADE.darkened(0.12)
	var tip: Vector3 = Vector3(-0.004 * sx, 0.075, z)
	m.prism(
		[
			Vector3(-0.006 * sx, 0.0, z),
			Vector3(0.012 * sx, 0.0, z),
			Vector3(0.006 * sx, 0.05, z),
			tip
		],
		Vector3(0, 0, 0.003 * sx),
		0.0,
		blade
	)
	if not mirror:
		m.tube(Vector3(0, 0, -0.008), Vector3(0, 0, 0.008), 0.007, 0.007, 8, BLADE_EDGE)
		# Feder zwischen den Griffen.
		m.path([Vector3(0.004, -0.03, 0), Vector3(-0.002, -0.045, 0)], 0.003, 5, BLADE_EDGE)
	return m.commit()


## Fuchsschwanz: Griff mit Griffloch, breites Trapez-Blatt mit Zähnen an der Unterkante (+X).
static func handsaw() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	# Griff (gesägte Holzplatte mit Loch: Rahmen aus vier Balken).
	m.bevel_box(Vector3(0.0, -0.06, 0), Vector3(0.02, 0.1, 0.022), 0.006, SAW_HANDLE)
	m.bevel_box(Vector3(-0.04, -0.06, 0), Vector3(0.018, 0.11, 0.022), 0.006, SAW_HANDLE)
	m.bevel_box(Vector3(-0.02, -0.11, 0), Vector3(0.058, 0.02, 0.022), 0.006, SAW_HANDLE)
	m.bevel_box(Vector3(-0.02, -0.005, 0), Vector3(0.06, 0.03, 0.022), 0.006, SAW_HANDLE)
	for y: float in [-0.02, 0.0]:
		for sz: float in [1.0, -1.0]:
			m.disc(Vector3(-0.02, y, 0.0115 * sz), Vector3(0, 0, sz), 0.004, RIVET, 8)
	# Blatt: am Griff breit, zur Spitze schmal.
	m.prism(
		[
			Vector3(-0.05, 0.005, -0.001),
			Vector3(0.02, 0.005, -0.001),
			Vector3(0.012, 0.36, -0.001),
			Vector3(-0.012, 0.36, -0.001)
		],
		Vector3(0, 0, 0.002),
		0.0,
		SAW_BLADE
	)
	# Zähne an der Schneide (+X).
	for k: int in 18:
		var y: float = 0.02 + 0.0185 * k
		var x: float = lerpf(0.02, 0.012, y / 0.36)
		m.tri(
			Vector3(x, y, 0),
			Vector3(x, y + 0.012, 0),
			Vector3(x + 0.008, y + 0.002, 0),
			SAW_BLADE.darkened(0.25),
			Vector3.BACK
		)
	return m.commit()


## Beil: kurzer Stiel, kompakter schwarzer Kopf mit blanker Schneide (Kopf oben, Schneide +X).
static func hatchet() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var top: float = 0.19
	m.tube(Vector3(0, -0.12, 0), Vector3(0.006, top + 0.02, 0), 0.016, 0.014, 8, HANDLE_WOOD)
	m.tube(Vector3(0, -0.14, 0), Vector3(0, -0.11, 0), 0.02, 0.017, 8, SHEAR_GRIP)
	m.bevel_box(Vector3(0.0, top, 0), Vector3(0.05, 0.06, 0.036), 0.008, HEAD_BLACK)
	m.prism(
		[
			Vector3(0.02, top - 0.025, -0.012),
			Vector3(0.02, top + 0.025, -0.012),
			Vector3(0.02, top + 0.025, 0.012),
			Vector3(0.02, top - 0.025, 0.012)
		],
		Vector3(0.07, 0, 0),
		0.55,
		HEAD_BLACK
	)
	m.box(Vector3(0.088, top, 0), Vector3(0.008, 0.06, 0.006), BLADE_EDGE)
	return m.commit()


## Spaltaxt: langer Glasfaserstiel (orange/schwarz), schwerer Keilkopf.
static func splitting_axe() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var top: float = 0.36
	m.tube(Vector3(0, -0.4, 0), Vector3(0, top + 0.03, 0), 0.02, 0.018, 8, FIBRE_ORANGE)
	m.tube(Vector3(0, -0.43, 0), Vector3(0, -0.2, 0), 0.024, 0.022, 8, SHEAR_GRIP)
	m.tube(Vector3(0, top - 0.09, 0), Vector3(0, top - 0.05, 0), 0.022, 0.022, 8, SHEAR_GRIP)
	# Kopf: Nacken als Hammerfläche, Keil zur Schneide.
	m.bevel_box(Vector3(-0.02, top, 0), Vector3(0.09, 0.08, 0.06), 0.01, HEAD_BLACK)
	m.prism(
		[
			Vector3(0.025, top - 0.04, -0.03),
			Vector3(0.025, top + 0.04, -0.03),
			Vector3(0.025, top + 0.04, 0.03),
			Vector3(0.025, top - 0.04, 0.03)
		],
		Vector3(0.1, 0, 0),
		0.7,
		HEAD_BLACK.lightened(0.08)
	)
	m.box(Vector3(0.122, top, 0), Vector3(0.008, 0.075, 0.008), BLADE_EDGE)
	# Warnstreifen am Kopf (Firmenfarbe).
	m.box(Vector3(-0.02, top, 0.031), Vector3(0.06, 0.012, 0.002), FIBRE_ORANGE)
	m.box(Vector3(-0.02, top, -0.031), Vector3(0.06, 0.012, 0.002), FIBRE_ORANGE)
	return m.commit()


static func _mesh(parent: Node3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
