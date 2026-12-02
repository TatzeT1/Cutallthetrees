class_name InspectorFigure
extends Node3D
## Figur des Umweltprüfers in der Welt (Plan 2.6, M2 Schritt 4): seit M5.5 Teil 4 die
## Quaternius-Figur `Suit_Male` mit Klemmbrett ([CrewFigures], Konzept 3.5; ohne Modell der
## frühere Platzhalter aus Kapsel und Kugel), darüber eine schwebende Markierung. Anklickbar
## per Picking ([method hit_distance]); dasselbe Ereignis ist auch über das HUD erreichbar.

const SUIT_COLOR: Color = Color(0.36, 0.38, 0.42)
const SKIN_COLOR: Color = Color(0.86, 0.7, 0.56)
const BOARD_COLOR: Color = Color(0.92, 0.9, 0.82)
const MARKER_COLOR: Color = Color(1.0, 0.8, 0.2)
## Klickfläche: zwei Kugeln (Körper, Markierung) in lokalen Koordinaten.
const BODY_CENTER: Vector3 = Vector3(0.0, 1.0, 0.0)
const BODY_RADIUS: float = 0.75
const MARKER_CENTER: Vector3 = Vector3(0.0, 2.55, 0.0)
const MARKER_RADIUS: float = 0.5

## Quaternius-Figur (null = Platzhalter).
var figure: Node3D = null
var _marker: MeshInstance3D
var _time: float = 0.0


func _init() -> void:
	visible = false
	figure = CrewFigures.human(CrewPlan.Kind.LABORER, 3, true)
	if figure != null:
		figure.name = "Suit"
		# Modelle blicken nach +Z, die Figur steht mit Blick zum Spieler (siehe place).
		figure.rotation.y = PI
		add_child(figure)
		CrewFigures.play(figure, "Idle")
	else:
		_placeholder()
	var marker_mesh: PrismMesh = PrismMesh.new()
	marker_mesh.size = Vector3(0.45, 0.5, 0.12)
	_marker = _mesh(marker_mesh, MARKER_COLOR, true)
	_marker.position = MARKER_CENTER
	_marker.rotation = Vector3(PI, 0.0, 0.0)
	add_child(_marker)


func _placeholder() -> void:
	var body: MeshInstance3D = _mesh(_capsule(0.28, 1.5), SUIT_COLOR, false)
	body.position = Vector3(0.0, 0.85, 0.0)
	add_child(body)
	var head: MeshInstance3D = _mesh(_sphere(0.17), SKIN_COLOR, false)
	head.position = Vector3(0.0, 1.78, 0.0)
	add_child(head)
	var board_mesh: BoxMesh = BoxMesh.new()
	board_mesh.size = Vector3(0.3, 0.4, 0.03)
	var board: MeshInstance3D = _mesh(board_mesh, BOARD_COLOR, false)
	board.position = Vector3(0.18, 1.15, -0.28)
	board.rotation = Vector3(deg_to_rad(-35.0), 0.0, 0.0)
	add_child(board)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if figure != null:
		CrewFigures.advance(figure, delta)
	_marker.position = MARKER_CENTER + Vector3(0.0, sin(_time * 3.0) * 0.12, 0.0)
	_marker.rotation.y = _time * 1.5


## Stellt die Figur [param distance] m vor [param origin] in Richtung [param dir] auf den
## Boden, mit Blick zum Spieler.
func place(origin: Vector3, dir: Vector3, distance: float) -> void:
	var flat: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 1e-6:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	position = Vector3(origin.x, 0.0, origin.z) + flat * distance
	rotation = Vector3(0.0, atan2(flat.x, flat.z), 0.0)


## Abstand entlang des Strahls bis zur Klickfläche, -1 ohne Treffer oder wenn unsichtbar.
func hit_distance(from: Vector3, dir: Vector3) -> float:
	if not visible:
		return -1.0
	var best: float = -1.0
	for pair: Array in [[BODY_CENTER, BODY_RADIUS], [MARKER_CENTER, MARKER_RADIUS]]:
		var center: Vector3 = to_global(pair[0] as Vector3)
		var t: float = _ray_sphere(from, dir.normalized(), center, pair[1] as float)
		if t >= 0.0 and (best < 0.0 or t < best):
			best = t
	return best


## Position für die schwebende Rückmeldung.
func feedback_position() -> Vector3:
	return to_global(MARKER_CENTER)


static func _ray_sphere(from: Vector3, dir: Vector3, center: Vector3, radius: float) -> float:
	var oc: Vector3 = from - center
	var b: float = oc.dot(dir)
	var c: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var root: float = sqrt(disc)
	var t: float = -b - root
	if t < 0.0:
		t = -b + root
	return t if t >= 0.0 else -1.0


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	var m: CapsuleMesh = CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 10
	m.rings = 3
	return m


static func _sphere(radius: float) -> SphereMesh:
	var m: SphereMesh = SphereMesh.new()
	m.radius = radius
	m.height = radius * 2.0
	m.radial_segments = 10
	m.rings = 5
	return m


static func _mesh(mesh: PrimitiveMesh, color: Color, glow: bool) -> MeshInstance3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	var inst: MeshInstance3D = MeshInstance3D.new()
	inst.mesh = mesh
	return inst
