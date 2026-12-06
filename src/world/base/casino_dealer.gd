class_name CasinoDealer
extends Node3D
## Croupier am Tisch („RISK OFFICER“): Satire-Figur, dick, verschwitzt, überkoffeiniert, billige
## Konzern-Weste in Petrol. Hier steht nur ein Platzhalter aus Primitiven in passender Silhouette.
##
## **Andockpunkt für das echte Modell:** der Knoten [code]Dealer[/code] ([method dock]) unter
## diesem Knoten; sein Ursprung ist der Fußpunkt der Figur (y = 0), die Front zeigt nach −Z (zum
## Spieler). Liegt [constant MODEL_PATH] im Projekt (Paket Dealer-Modell), setzt [method build]
## automatisch dorthin, blendet den Platzhalter aus und spielt die Actions des Modells ab
## ([method play]); sonst kann man ein Modell mit [method set_model] einsetzen. Die Sprüche des
## Croupiers stehen als Keys `CASINO_DEALER_*` in `data/i18n/strings.csv` und laufen über das
## Kasino-Fenster ([CasinoOverlay]).

const DIR: String = "res://assets/models/characters/dealer/"
const MODEL_PATH: String = DIR + "dealer.glb"
## Actions des Modells (`manifest.json`): Dauerschleife, dann Einmal-Aktionen.
const IDLE: String = "idle"
const DEAL: String = "deal"
const SPIN: String = "spin"
const WIN_PLAYER: String = "win_player"
const LOSE_PLAYER: String = "lose_player"
const ANCHOR: String = "Dealer"
const PLACEHOLDER: String = "Placeholder"
const COLOR_VEST: Color = Color(0.04, 0.34, 0.4)
const COLOR_SHIRT: Color = Color(0.9, 0.9, 0.86)
const COLOR_SKIN: Color = Color(0.93, 0.62, 0.52)
const COLOR_TROUSERS: Color = Color(0.12, 0.12, 0.15)
const COLOR_TIE: Color = Color(0.55, 0.08, 0.1)

var _anchor: Node3D = null
var _placeholder: Node3D = null
var _player: AnimationPlayer = null


## Baut den Platzhalter (und setzt ein vorhandenes Modell ein).
func build() -> void:
	name = "CasinoDealer"
	_anchor = Node3D.new()
	_anchor.name = ANCHOR
	add_child(_anchor)
	_placeholder = Node3D.new()
	_placeholder.name = PLACEHOLDER
	_anchor.add_child(_placeholder)
	_body()
	_head()
	_tag()
	var model: Node3D = load_model(MODEL_PATH, "DealerModel")
	if model != null:
		set_model(model)


## Der Andockpunkt (Knoten „Dealer“).
func dock() -> Node3D:
	return _anchor


## Setzt [param model] an den Andockpunkt und blendet den Platzhalter aus.
func set_model(model: Node3D) -> void:
	if _placeholder != null:
		_placeholder.visible = false
	_anchor.add_child(model)
	_player = VehicleModels.player_of(model)
	if _player != null:
		var idle: String = _find(IDLE)
		if idle != "":
			_player.get_animation(idle).loop_mode = Animation.LOOP_LINEAR
			_player.play(idle)


## Spielt die Action [param action] ([constant DEAL], [constant SPIN], [constant WIN_PLAYER],
## [constant LOSE_PLAYER]) einmal und kehrt dann zur Ruhe-Schleife zurueck. Ohne Modell oder ohne
## die Action passiert nichts.
func play(action: String) -> void:
	if _player == null:
		return
	var key: String = _find(action)
	var idle: String = _find(IDLE)
	if key == "" or key == idle:
		return
	_player.get_animation(key).loop_mode = Animation.LOOP_NONE
	_player.play(key)
	if idle != "":
		_player.queue(idle)


## Laeuft gerade eine Einmal-Action (nicht die Ruhe-Schleife)?
func is_acting() -> bool:
	return _player != null and _player.is_playing() and _player.current_animation != _find(IDLE)


## Modell aus [param path] mit Toon-Material oder null, wenn die Datei fehlt.
static func load_model(path: String, node_name: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return null
	var n: Node3D = scene.instantiate() as Node3D
	if n != null:
		n.name = node_name
		AssetMeshes.toonify(n)
	return n


## Name der Animation, die auf [param action] endet (Blender haengt gern Praefixe an), sonst "".
func _find(action: String) -> String:
	for a: StringName in _player.get_animation_list():
		var key: String = String(a)
		if key == action or key.ends_with("_" + action) or key.ends_with("/" + action):
			return key
	return ""


func _body() -> void:
	for sx: float in [-0.17, 0.17]:
		_part(_cyl(), Vector3(sx, 0.45, 0.0), Vector3(0.28, 0.9, 0.3), COLOR_TROUSERS)
	# Bauch: breite Kapsel in Westenfarbe, dazu Hemd und Krawatte in der Mitte.
	var belly: CapsuleMesh = CapsuleMesh.new()
	belly.radius = 0.5
	belly.height = 1.25
	_part(belly, Vector3(0.0, 1.22, 0.02), Vector3(1.0, 1.0, 0.92), COLOR_VEST)
	_part(BoxMesh.new(), Vector3(0.0, 1.38, -0.46), Vector3(0.2, 0.55, 0.04), COLOR_SHIRT)
	_part(BoxMesh.new(), Vector3(0.0, 1.32, -0.485), Vector3(0.07, 0.5, 0.03), COLOR_TIE)
	for sx: float in [-1.0, 1.0]:
		var arm: CapsuleMesh = CapsuleMesh.new()
		arm.radius = 0.13
		arm.height = 0.8
		var n: MeshInstance3D = _part(arm, Vector3(sx * 0.58, 1.3, -0.3), Vector3.ONE, COLOR_SHIRT)
		n.rotation = Vector3(-1.1, 0.0, sx * 0.25)
	# Kaffeebecher in der rechten Hand (Koffein ist das Betriebsmittel).
	var cup: CylinderMesh = _cyl()
	_part(cup, Vector3(-0.6, 1.2, -0.68), Vector3(0.1, 0.14, 0.1), Color(0.95, 0.95, 0.95))
	_part(cup, Vector3(-0.6, 1.275, -0.68), Vector3(0.085, 0.012, 0.085), Color(0.25, 0.14, 0.08))


func _head() -> void:
	var skull: SphereMesh = SphereMesh.new()
	var m: MeshInstance3D = _part(
		skull, Vector3(0.0, 1.98, -0.02), Vector3(0.5, 0.52, 0.5), COLOR_SKIN
	)
	(m.material_override as StandardMaterial3D).roughness = 0.25
	# Doppelkinn und Wangen.
	_part(skull, Vector3(0.0, 1.8, -0.06), Vector3(0.44, 0.22, 0.42), COLOR_SKIN)
	for sx: float in [-1.0, 1.0]:
		_part(
			skull, Vector3(sx * 0.17, 1.9, -0.17), Vector3(0.2, 0.18, 0.16), Color(0.96, 0.5, 0.44)
		)
		# Augen mit Ringen: übernächtigt.
		_part(skull, Vector3(sx * 0.1, 2.03, -0.235), Vector3(0.09, 0.07, 0.03), COLOR_SHIRT)
		_part(
			skull,
			Vector3(sx * 0.1, 2.03, -0.25),
			Vector3(0.035, 0.035, 0.02),
			Color(0.05, 0.05, 0.05)
		)
		_part(
			skull, Vector3(sx * 0.1, 1.98, -0.23), Vector3(0.1, 0.03, 0.03), Color(0.6, 0.36, 0.42)
		)
	# Schweißtropfen auf Stirn und Wange.
	var drop: StandardMaterial3D = StandardMaterial3D.new()
	drop.albedo_color = Color(0.7, 0.9, 1.0, 0.7)
	drop.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop.roughness = 0.05
	for p: Vector3 in [
		Vector3(0.12, 2.17, -0.2), Vector3(-0.08, 2.2, -0.2), Vector3(0.22, 1.94, -0.14)
	]:
		var d: MeshInstance3D = _part(skull, p, Vector3(0.04, 0.06, 0.04), Color.WHITE)
		d.material_override = drop
	# Haarsträhnen quer über die Platte.
	_part(
		BoxMesh.new(), Vector3(0.0, 2.23, -0.02), Vector3(0.32, 0.03, 0.22), Color(0.14, 0.1, 0.08)
	)


## Namensschild „RISK OFFICER“ an der Weste.
func _tag() -> void:
	_part(BoxMesh.new(), Vector3(-0.2, 1.55, -0.485), Vector3(0.24, 0.07, 0.012), COLOR_SHIRT)
	var l: Label3D = Label3D.new()
	l.text = tr("CASINO_DEALER_TAG")
	l.font_size = 24
	l.pixel_size = 0.0014
	l.modulate = Color(0.1, 0.1, 0.12)
	l.outline_size = 0
	l.position = Vector3(-0.2, 1.55, -0.493)
	l.rotation.y = PI
	_placeholder.add_child(l)


## Einheitszylinder (Durchmesser 1, Höhe 1), per Skalierung bemessen.
func _cyl() -> CylinderMesh:
	var c: CylinderMesh = CylinderMesh.new()
	c.top_radius = 0.5
	c.bottom_radius = 0.5
	c.height = 1.0
	return c


func _part(mesh: Mesh, pos: Vector3, scl: Vector3, color: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	mi.material_override = mat
	_placeholder.add_child(mi)
	return mi
