class_name BuildThumbs
extends Node
## Fabrik-Umbau Paket A: Vorschaubilder der Bauteile für das Q-Menü und die Schnellleiste
## (`docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 1). Jedes Modell wird einmal in einem kleinen
## [SubViewport] mit eigener Welt (Kamera, Licht, transparenter Grund) gerendert und danach als
## Textur wiederverwendet; die Viewports bleiben im Baum, damit die Texturen gültig bleiben
## (je 112 × 112 px, einmaliges Rendern). Ohne Fenster (Dummy-Renderer, headless) und für Teile
## ohne Modell gibt es null: die Oberfläche zeichnet dann ein Symbol ([BuildGlyph]).

const SIZE: int = 112
## Blickrichtung der Kamera auf das Modell (von schräg vorn oben).
const VIEW_DIR: Vector3 = Vector3(0.75, 0.62, 1.0)

var _tex: Dictionary[String, Texture2D] = {}
var _missing: Dictionary[String, bool] = {}
var _own_world: Dictionary[String, SubViewport] = {}


func _init() -> void:
	name = "BuildThumbs"


## true, wenn Bilder gerendert werden können (nicht headless).
static func available() -> bool:
	return DisplayServer.get_name() != "headless"


## Bild zu [param type] (null, solange es keins gibt). Das erste Anfordern legt den Viewport an;
## das Bild erscheint mit dem nächsten gerenderten Bild.
func texture(fd: DefsFactory3.Factory3Def, type: String) -> Texture2D:
	if _tex.has(type):
		return _tex[type]
	if _missing.has(type) or not available() or fd == null:
		return null
	var def: DefsFactory3.PartDef = fd.part(type)
	if def == null or def.model == "" or not FactoryMeshes.exists(def.model):
		_missing[type] = true
		return null
	var mesh: Mesh = FactoryMeshes.mesh(def.model)
	if mesh == null:
		_missing[type] = true
		return null
	var vp: SubViewport = _make_viewport(mesh)
	add_child(vp)
	_frame_camera(vp, mesh)
	_own_world[type] = vp
	var t: Texture2D = vp.get_texture()
	_tex[type] = t
	return t


## Viewport mit [param mesh] in der Mitte, Licht und Kamera auf Abstand zur Modellgröße.
func _make_viewport(mesh: Mesh) -> SubViewport:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.84, 0.9)
	env.ambient_light_energy = 0.75
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 38.0, 0.0)
	sun.light_energy = 1.15
	vp.add_child(sun)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	vp.add_child(mi)
	var cam: Camera3D = Camera3D.new()
	cam.name = "Cam"
	cam.fov = 30.0
	cam.near = 0.05
	vp.add_child(cam)
	return vp


## Kamera auf Abstand zur Modellgröße (der Viewport steht schon im Baum).
func _frame_camera(vp: SubViewport, mesh: Mesh) -> void:
	var cam: Camera3D = vp.get_node("Cam") as Camera3D
	var box: AABB = mesh.get_aabb()
	var center: Vector3 = box.get_center()
	var radius: float = maxf(box.size.length() * 0.5, 0.25)
	cam.far = radius * 12.0 + 20.0
	cam.look_at_from_position(center + VIEW_DIR.normalized() * radius * 3.7, center, Vector3.UP)
