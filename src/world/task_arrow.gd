class_name TaskArrow
extends Node3D
## Fabrik-Umbau Paket B: Weltpfeil der Aufgabenliste ([FactoryTaskList]). Ein gelber Kegel
## schwebt über dem Ziel des aktuellen Schritts (Bauplatz, Teil oder Holzankauf), wippt leicht und
## wächst mit der Entfernung, damit er aus dem Wald zu sehen bleibt. Reine Ansicht: das Ziel setzt
## die Liste mit [method aim]; sichtbar auch außerhalb des Bau-Modus.

## Höhe der Spitze über dem Boden (m) und Wippen (m, rad/s).
const HOVER: float = 3.6
const BOB: float = 0.5
const BOB_SPEED: float = 2.4
## Größe: Grundmaß (m) und Anpassung an die Entfernung (Faktor je m, Grenzen).
const BASE_SCALE: float = 0.7
const DIST_SCALE: float = 0.02
const MAX_SCALE: float = 6.0
const COLOR_ARROW: Color = Color(1.0, 0.82, 0.12, 1.0)
const COLOR_INK: Color = Color(0.1, 0.1, 0.18, 1.0)

## Ziel in Weltmetern (x, z) und Boden darunter; false = kein Ziel.
var has_aim: bool = false
var aim_world: Vector2 = Vector2.ZERO

var _world: GameWorld
var _mesh: MeshInstance3D
var _t: float = 0.0


func _init() -> void:
	name = "TaskArrow"
	visible = false


## Die Welt [param world] liefert Ursprung und Gelände; beide werden bei jedem Bild frisch gelesen,
## weil ein neuer Spielstand sie ersetzt.
func setup(world: GameWorld) -> void:
	_world = world
	_mesh = MeshInstance3D.new()
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.55
	cone.height = 1.4
	cone.radial_segments = 4
	cone.rings = 1
	_mesh.mesh = cone
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = COLOR_ARROW
	# Auch hinter Kronen und durch den Dunst sichtbar (wie die Zielmarken der Fahrzeuge).
	mat.no_depth_test = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_fog = true
	mat.render_priority = 10
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Spitze nach unten.
	_mesh.rotation.x = PI
	add_child(_mesh)
	# Tintenkontur: eine etwas größere, nach innen gekehrte Hülle dahinter.
	var edge: MeshInstance3D = MeshInstance3D.new()
	edge.mesh = cone
	var ink: StandardMaterial3D = StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = COLOR_INK
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.no_depth_test = true
	ink.disable_fog = true
	ink.render_priority = 9
	edge.material_override = ink
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge.scale = Vector3.ONE * 1.18
	_mesh.add_child(edge)


## Zielt auf Weltmeter [param at]; [param on] = false blendet den Pfeil aus.
func aim(at: Vector2, on: bool) -> void:
	has_aim = on
	aim_world = at
	visible = on
	if on:
		_place(0.0)


func _process(delta: float) -> void:
	if not has_aim or _world == null:
		return
	_t += delta
	_place(_t)
	_mesh.rotate_y(delta * 1.2)


func _place(t: float) -> void:
	if _world == null or _mesh == null:
		return
	var gy: float = _world.renderer.terrain.height(aim_world.x, aim_world.y)
	var local: Vector3 = _world.origin.to_local(
		aim_world.x, gy + HOVER + sin(t * BOB_SPEED) * BOB, aim_world.y
	)
	position = local
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	var dist: float = cam.global_position.distance_to(global_position) if cam != null else 0.0
	var k: float = clampf(BASE_SCALE + dist * DIST_SCALE, BASE_SCALE, MAX_SCALE)
	scale = Vector3.ONE * k
