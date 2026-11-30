class_name BaseBuildings
extends Node3D
## Gebäude des Basislagers (M5.5b, eigene Modelle des Users unter `assets/models/buildings/`,
## Echtmaßstab, CC0): Baubüro, Garage/Hangar (Tor öffnet sich), Tankstelle, Holzlager mit
## bis zu drei Stapeln je nach gefällter Menge, Wachturm, Hubschrauber-Landeplätze und
## Windsack (flattert). Ein Gebäude erscheint erst, wenn die Rodung es ganz umschließt (der
## Wald ist eine Funktion von „gefällt“, das Lager rodet nichts). Kinder tragen Weltkoordinaten
## relativ zum Basislager-Ursprung (0, 0); [FleetView] verschiebt den Wurzelknoten.

const DIR: String = "res://assets/models/buildings/"
## Name, Modell, Welt-x, Welt-z, Drehung (Grad), Animation beim Erscheinen ("" = keine).
const LAYOUT: Array[Array] = [
	["SiteOffice", "site_office", -6.0, -14.0, 0.0, ""],
	["FuelStation", "fuel_station", 4.0, 20.0, 90.0, ""],
	["Watchtower", "watchtower", 14.0, -26.0, 20.0, ""],
	["LogYard", "log_yard", 24.0, 34.0, 0.0, ""],
	["Hangar", "garage_hangar", -40.0, -24.0, 180.0, "DoorOpen"],
	["Helipad0", "helipad", -66.0, 4.0, 0.0, ""],
	["Helipad1", "helipad", -96.0, 4.0, 0.0, ""],
]
## Abstand (m) zwischen Gebäuderand und Waldrand, bevor das Gebäude erscheint.
const CLEAR_MARGIN: float = 4.0

var terrain: Terrain = null
## Holzlager: Stapel 1..3 ab diesen Anteilen des Weltfortschritts (`balance.json`
## `world.log_yard_piles`, [member DefsWorld.WorldDef.log_yard_piles]).
var pile_at: PackedFloat64Array = DefsWorld.WorldDef.new().log_yard_piles
var _nodes: Dictionary[String, Node3D] = {}
## Radius (m) je Gebäude: Entfernung vom Ursprung plus halbe Diagonale.
var _need: Dictionary[String, float] = {}


## Lädt die Modelle; [param windsock_at]: Lage des Windsacks am Flugfeld (Welt-x/z).
func build(p_terrain: Terrain, windsock_at: Vector2) -> void:
	terrain = p_terrain
	var layout: Array[Array] = LAYOUT.duplicate()
	layout.append(["Windsock", "windsock", windsock_at.x, windsock_at.y, 0.0, "Flutter"])
	for e: Array in layout:
		var node_name: String = e[0]
		var path: String = DIR + str(e[1]) + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var n: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		n.name = node_name
		AssetMeshes.toonify(n)
		var wx: float = e[2]
		var wz: float = e[3]
		var yaw: float = e[4]
		var y: float = terrain.height(wx, wz) if terrain != null else 0.0
		n.position = Vector3(wx, y, wz)
		n.rotation.y = deg_to_rad(yaw)
		n.visible = false
		n.set_meta("anim", str(e[5]))
		add_child(n)
		_nodes[node_name] = n
		var box: AABB = VehicleModels.visible_bounds(n)
		var half: float = Vector2(box.size.x, box.size.z).length() * 0.5
		_need[node_name] = Vector2(wx, wz).length() + half + CLEAR_MARGIN
		for ap: Node in n.find_children("*", "AnimationPlayer", true, false):
			for anim_name: StringName in (ap as AnimationPlayer).get_animation_list():
				var a: Animation = (ap as AnimationPlayer).get_animation(anim_name)
				a.loop_mode = (
					Animation.LOOP_LINEAR if anim_name == "Flutter" else Animation.LOOP_NONE
				)


## Gebäude zeigen, die der Rodungsradius [param rho] ganz umschließt; Holzstapel nach dem
## Weltfortschritt [param progress] (gefällt in der Welt / alle Rotationen, 0..1).
func update(rho: float, progress: float) -> void:
	for node_name: String in _nodes:
		var n: Node3D = _nodes[node_name]
		var shown: bool = rho >= _need[node_name]
		if shown and not n.visible:
			_start_anim(n)
		n.visible = shown
	var yard: Node3D = _nodes.get("LogYard", null) as Node3D
	if yard != null:
		for k: int in 3:
			var pile: Node3D = yard.find_child("pile_%d" % (k + 1), true, false) as Node3D
			if pile != null:
				pile.visible = k < pile_at.size() and progress >= pile_at[k]


## Gebäude [param node_name] (oder null).
func node_of(node_name: String) -> Node3D:
	return _nodes.get(node_name, null) as Node3D


## Alle Gebäude-Namen (Kollision, Tests).
func names() -> PackedStringArray:
	return PackedStringArray(_nodes.keys())


## Sichtbare Stapel im Holzlager (Tests).
func piles_visible() -> int:
	var yard: Node3D = node_of("LogYard")
	var n: int = 0
	if yard == null:
		return 0
	for k: int in 3:
		var pile: Node3D = yard.find_child("pile_%d" % (k + 1), true, false) as Node3D
		if pile != null and pile.visible:
			n += 1
	return n


## Mindest-Rodungsradius (m), ab dem [param node_name] steht.
func needed_radius(node_name: String) -> float:
	return _need.get(node_name, INF)


func _start_anim(n: Node3D) -> void:
	var anim: String = str(n.get_meta("anim", ""))
	if anim == "":
		return
	for ap: Node in n.find_children("*", "AnimationPlayer", true, false):
		var player: AnimationPlayer = ap as AnimationPlayer
		if player.has_animation(anim):
			player.play(anim)
