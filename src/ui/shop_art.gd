class_name ShopArt
extends RefCounted
## Bilder des Shops (M5.10, `docs/FORTSCHRITT.md` 5): Kachel-Symbole (`assets/ui/shop/<id>.png`),
## Reiter-Symbole, Kopfbanner und die 3D-Modelle für die drehbare Vorschau. Symbole für
## Werkzeuge, Fahrzeuge, Schaufel und Handkarren rendert `tools/shop_icons.gd` aus den Modellen
## (gleicher Stil: 3/4-Ansicht, Tinten-Kontur), die übrigen schneidet es aus den Raster-Bildern
## des Users (`assets/ui/shop_src/`). Fehlt ein Bild, bleibt das Symbol leer (kein Absturz).

const DIR: String = "res://assets/ui/shop/"
const BANNER: String = "res://assets/ui/shop_src/shop_banner.webp"
const LOGO: String = DIR + "logo.png"
const BG_TILE: String = DIR + "bg_tile.png"
## Kachelgröße der Vorschau-Modelle: größte Kantenlänge nach dem Einpassen (Einheiten).
const FIT_SIZE: float = 2.4
## Höchste erlaubte Höhe nach dem Einpassen (hohe Artikel wie Flaschen sonst zu groß).
const FIT_MAX_HEIGHT: float = 1.7

## 3D-Modelle je Artikel-ID (Werkzeuge aus der Leiter, Fahrzeuge in Hero-Qualität, Ausrüstung).
const MODELS: Dictionary[String, String] = {
	"toothpick": "res://assets/models/tools/ladder/toothpick.glb",
	"craft_scissors": "res://assets/models/tools/ladder/craft_scissors.glb",
	"pocket_knife": "res://assets/models/tools/ladder/pocket_knife.glb",
	"bread_knife": "res://assets/models/tools/ladder/bread_knife.glb",
	"pruning_shears": "res://assets/models/tools/ladder/pruning_shears.glb",
	"handsaw": "res://assets/models/tools/ladder/handsaw.glb",
	"hatchet": "res://assets/models/tools/ladder/hatchet.glb",
	"rusty_axe": "res://assets/models/tools/axe_basic.glb",
	"axe": "res://assets/models/tools/axe_steel.glb",
	"splitting_axe": "res://assets/models/tools/ladder/splitting_axe.glb",
	"chainsaw": "res://assets/models/tools/ladder/chainsaw.glb",
	"pickup": "res://assets/models/vehicles_hero/pickup_hero.glb",
	"bulldozer": "res://assets/models/vehicles_hero/bulldozer_hero.glb",
	"harvester": "res://assets/models/vehicles_hero/harvester_hero.glb",
	"helicopter": "res://assets/models/aircraft_hero/helicopter_hero.glb",
	"small_plane": "res://assets/models/aircraft_hero/small_plane_hero.glb",
	"cargo_jet": "res://assets/models/aircraft_hero/cargo_jet_hero.glb",
	"seaplane": "res://assets/models/aircraft_hero/seaplane_hero.glb",
	"skycrane": "res://assets/models/aircraft_hero/skycrane_hero.glb",
	"hand_cart": "res://assets/models/yard/hand_cart.glb",
	"beer": "res://assets/models/tools/drinks/beer_bottle_full.glb",
	"cig": "res://assets/models/tools/smoking/cigarette_pack.glb",
	"flask": "res://assets/models/tools/drinks/hip_flask.glb",
}
## Domino-Lizenzen: eine umfallende Reihe aus Stämmen, selbst gebaut (kein Modell-Asset).
## Wert = Anzahl der Stämme in der Reihe.
const DOMINO: Dictionary[String, int] = {"domino_1": 3, "domino_2": 4, "domino_3": 5}
## Kippwinkel (Grad) der Stämme einer Reihe, von stehend bis flach.
const DOMINO_TILT: Array[float] = [0.0, 0.0, 14.0, 34.0, 62.0]
const DOMINO_BARK: Color = Color(0.42, 0.27, 0.15)
const DOMINO_WOOD: Color = Color(0.9, 0.74, 0.46)
## Artikel, deren Kachel-Symbol aus dem Modell gerendert wird (kein Raster-Bild vom User).
const RENDERED_ICONS: PackedStringArray = [
	"toothpick",
	"craft_scissors",
	"pocket_knife",
	"bread_knife",
	"pruning_shears",
	"handsaw",
	"hatchet",
	"rusty_axe",
	"axe",
	"splitting_axe",
	"chainsaw",
	"pickup",
	"bulldozer",
	"harvester",
	"helicopter",
	"small_plane",
	"cargo_jet",
	"seaplane",
	"skycrane",
	"hand_cart",
]

## Fahrzeuge zeigen ihre Front nach −Z: Vorschau und Symbol drehen sie um 180° zur Kamera.
const VEHICLES: PackedStringArray = [
	"pickup",
	"bulldozer",
	"harvester",
	"helicopter",
	"small_plane",
	"cargo_jet",
	"seaplane",
	"skycrane",
]
## Standard-Blickwinkel (Gier in Grad) für 3/4-Ansicht von vorn links.
const VIEW_YAW_DEG: float = -35.0

static var _icons: Dictionary[String, Texture2D] = {}


## Kachel-Symbol des Artikels [param id] (null, wenn keins vorhanden ist).
static func icon(id: String) -> Texture2D:
	return _tex(DIR + id + ".png")


## Symbol des Reiters [param cat] (`DefsProgress.CAT_*`).
static func category_icon(cat: String) -> Texture2D:
	return _tex(DIR + "cat_" + cat + ".png")


static func _tex(path: String) -> Texture2D:
	if _icons.has(path):
		return _icons[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path) as Texture2D
	_icons[path] = t
	return t


## Anfangsdrehung des Modells [param id] in Grad (3/4-Ansicht; Fahrzeuge von vorn).
static func view_yaw_deg(id: String) -> float:
	return VIEW_YAW_DEG + (180.0 if VEHICLES.has(id) else 0.0)


## Hat der Artikel ein 3D-Modell für die Vorschau?
static func has_model(id: String) -> bool:
	return DOMINO.has(id) or (MODELS.has(id) and ResourceLoader.exists(MODELS[id]))


## Modell des Artikels, Toon-Material, auf [constant FIT_SIZE] eingepasst und im Ursprung
## zentriert (in einem Wurzelknoten, den man drehen kann). null ohne Modell.
static func make_model(id: String) -> Node3D:
	if not has_model(id):
		return null
	var model: Node3D = null
	if DOMINO.has(id):
		model = _domino_row(DOMINO[id])
	else:
		model = (load(MODELS[id]) as PackedScene).instantiate() as Node3D
		AssetMeshes.toonify(model)
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root: Node3D = Node3D.new()
	root.name = "Model_" + id
	root.add_child(model)
	var box: AABB = _bounds(model)
	var longest: float = maxf(box.size.x, maxf(box.size.y, box.size.z))
	if longest > 0.0001:
		var k: float = minf(FIT_SIZE / longest, FIT_MAX_HEIGHT / maxf(box.size.y, 0.0001))
		model.scale = Vector3.ONE * k
		model.position = -(box.position + box.size * 0.5) * k
	return root


## Reihe aus [param count] Stämmen: die ersten stehen, die letzten kippen wie Dominosteine nach +x.
static func _domino_row(count: int) -> Node3D:
	const RADIUS: float = 0.22
	const HEIGHT: float = 1.5
	const GAP: float = 0.78
	var row: Node3D = Node3D.new()
	row.name = "DominoRow"
	var bark: StandardMaterial3D = StandardMaterial3D.new()
	bark.albedo_color = DOMINO_BARK
	bark.roughness = 0.9
	var wood: StandardMaterial3D = StandardMaterial3D.new()
	wood.albedo_color = DOMINO_WOOD
	wood.roughness = 0.8
	var tilt0: int = DOMINO_TILT.size() - count
	for i: int in count:
		var pivot: Node3D = Node3D.new()
		pivot.position = Vector3(float(i) * GAP + RADIUS, 0.0, 0.0)
		pivot.rotation_degrees = Vector3(0.0, 0.0, -DOMINO_TILT[tilt0 + i])
		row.add_child(pivot)
		var trunk: CylinderMesh = CylinderMesh.new()
		trunk.top_radius = RADIUS
		trunk.bottom_radius = RADIUS * 1.08
		trunk.height = HEIGHT
		trunk.radial_segments = 14
		var tm: MeshInstance3D = MeshInstance3D.new()
		tm.mesh = trunk
		tm.material_override = bark
		tm.position = Vector3(-RADIUS, HEIGHT * 0.5, 0.0)
		pivot.add_child(tm)
		var cap: CylinderMesh = CylinderMesh.new()
		cap.top_radius = RADIUS * 0.98
		cap.bottom_radius = RADIUS * 0.98
		cap.height = 0.04
		cap.radial_segments = 14
		var cm: MeshInstance3D = MeshInstance3D.new()
		cm.mesh = cap
		cm.material_override = wood
		cm.position = Vector3(-RADIUS, HEIGHT + 0.01, 0.0)
		pivot.add_child(cm)
	return row


## Licht für eine Vorschau-Welt: Sonne von links oben vorn, Umgebungslicht, Aufhellung von rechts.
static func add_lights(root: Node) -> void:
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	sun.light_energy = 1.15
	root.add_child(sun)
	var fill: DirectionalLight3D = DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-20.0, 140.0, 0.0)
	fill.light_energy = 0.45
	root.add_child(fill)
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.92, 1.0)
	env.ambient_light_energy = 0.55
	var we: WorldEnvironment = WorldEnvironment.new()
	we.environment = env
	root.add_child(we)


## Gemeinsame Hülle aller Meshes unter [param root] im Raum von [param root].
static func _bounds(root: Node3D) -> AABB:
	var box: AABB = AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf: Transform3D = Transform3D.IDENTITY
		var cur: Node3D = mi
		while cur != null and cur != root:
			xf = cur.transform * xf
			cur = cur.get_parent() as Node3D
		var b: AABB = xf * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
