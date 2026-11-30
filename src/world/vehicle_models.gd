class_name VehicleModels
extends RefCounted
## Außenmodelle und Cockpitrahmen der Fahrzeuge (M5.5 Teil 3, Konzept 2.2 und 9). Seit M5.5b
## die eigenen Blender-Modelle des Users (`assets/models/vehicles|machines|aircraft|
## spacecraft/`, Echtmaßstab in Metern, Nase nach −Z) als Szenen mit ihren Animationen: Räder
## und Ketten (Drive), Hubschrauber mit genau **einem** Haupt- und Heckrotor aus dem Modell
## (RotorSpin, Konzept 0c.1 – kein prozeduraler Zusatzrotor), Propeller (PropSpin), Triebwerke
## (FanSpin, Thrust). Abgestellt laufen die Ruhe-Animationen (`animation` der Rolle, z. B.
## Idle) bzw. stehen Flügler in ihrer Abstell-Pose ([constant PARK_ANIMS]); [method run]
## schaltet auf die Bewegungs-Animation (Auslaufen nach dem Aussteigen, Screenshots von außen).
##
## Die Modelle stehen mit dem Fuß auf y = 0, mittig, Nase nach −Z (Godot-Vorwärts).
##
## Seit Playtest-Runde 2 (Paket A) die Hero-Varianten (`assets/models/*_hero/`, gleiche Maße,
## Bones und Animationen, mehr Details für die Verfolgerkamera, Glas). Ihre eingebaute
## Fahrer-Silhouette (`driver`) ist immer aus: Abgestellt sitzt niemand drin, im gefahrenen
## Fahrzeug sitzt die Spielfigur ([method seat_character], `assets/models/character`).

## Rolle in data/asset_map.json je Fahrzeug.
const ROLES: Dictionary[String, String] = {
	"pickup": "vehicle_pickup",
	"bulldozer": "vehicle_bulldozer",
	"harvester": "vehicle_harvester",
	"helicopter": "vehicle_helicopter",
	"small_plane": "vehicle_small_plane",
	"cargo_jet": "vehicle_cargo_jet",
	"space_glider": "vehicle_space_glider",
	"orbital_ferry": "vehicle_orbital_ferry",
}
## Animation in Fahrt bzw. im Flug je Fahrzeug ([method run]).
const RUN_ANIMS: Dictionary[String, String] = {
	"pickup": "Drive",
	"bulldozer": "Drive",
	"harvester": "Drive",
	"helicopter": "RotorSpin",
	"small_plane": "PropSpin",
	"cargo_jet": "FanSpin",
	"space_glider": "Thrust",
	"orbital_ferry": "BayOpen",
}
## Abstell-Animationen (laufen einmal und bleiben am Ende stehen): Frachtjet öffnet die
## Heckrampe, Raumgleiter fährt das Fahrwerk aus, Orbitalfähre öffnet die Ladebucht. Sie
## spielen beim Abstellen ([method park]); die Sonnensegel der Fähre (SolarRotate) sind aus.
const PARK_ANIMS: Dictionary[String, String] = {
	"cargo_jet": "RampOpen",
	"space_glider": "GearDown",
	"orbital_ferry": "BayOpen",
}
## Orbitalfähre: Das Modell zeigt die Fähre angedockt an ihrer Station; als Fahrzeug nur die
## Fähre (Station und Sonnensegel aus, Fähre auf den Boden gesetzt).
const FERRY_HIDE: PackedStringArray = ["station", "solar_1", "solar_2", "solar_3", "solar_4"]
const FERRY_DROP: float = 6.84

## Fahrer-Silhouette der Hero-Modelle (wird ausgeblendet).
const DRIVER_MESH: String = "driver"
## Spielfigur: Rolle in data/asset_map.json, Outfit-Meshes, Sitz-Animation, Hüftpunkt über dem
## Ursprung (m, `anchors.seat_hips` im Manifest).
const CHARACTER_ROLE: String = "player_character"
const OUTFITS: PackedStringArray = [
	"outfit_day_laborer", "outfit_foreman", "outfit_area_manager", "outfit_board_member"
]
const SIT_ANIM: String = "sit_drive"
const SEAT_HIPS: float = 0.5
## Größe der Figur je Fahrzeug (wie die Silhouette im Hero-Generator; Kabinen sind eng).
const DRIVER_SCALE: Dictionary[String, float] = {
	"pickup": 0.92,
	"bulldozer": 0.8,
	"harvester": 0.88,
	"helicopter": 1.0,
	"small_plane": 0.95,
	"cargo_jet": 1.1,
	"space_glider": 1.0,
	"orbital_ferry": 1.0,
}

## Cockpitrahmen je Fahrzeug (Konzept 9): Kabine, Kanzel, Hochdecker, Heckrampe, Bullauge,
## Kuppel.
const FRAMES: Dictionary[String, CockpitFrames.Frame] = {
	"pickup": CockpitFrames.Frame.CABIN,
	"bulldozer": CockpitFrames.Frame.CABIN,
	"harvester": CockpitFrames.Frame.CABIN,
	"helicopter": CockpitFrames.Frame.HELICOPTER,
	"small_plane": CockpitFrames.Frame.PLANE,
	"cargo_jet": CockpitFrames.Frame.CARGO,
	"space_glider": CockpitFrames.Frame.CAPSULE,
	"orbital_ferry": CockpitFrames.Frame.STATION,
}


## Außenmodell des Fahrzeugs [param id] (Node3D mit Kind „Body“ = Szene des Modells samt
## AnimationPlayer). Unbekannte IDs liefern einen leeren Knoten.
static func build(id: String) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Vehicle_%s" % id
	var r: AssetMap.Role = AssetMap.shared().role(ROLES.get(id, "") as String)
	if r == null or not ResourceLoader.exists(r.model):
		return root
	var body: Node3D = (load(r.model) as PackedScene).instantiate() as Node3D
	body.name = "Body"
	AssetMeshes.toonify(body)
	for n: Node in body.find_children(DRIVER_MESH, "MeshInstance3D", true, false):
		(n as Node3D).visible = false
	if id == "orbital_ferry":
		for n: Node in body.find_children("*", "MeshInstance3D", true, false):
			if FERRY_HIDE.has(n.name):
				(n as Node3D).visible = false
		body.position.y = -FERRY_DROP
	body.rotation.y = deg_to_rad(r.yaw_deg)
	root.add_child(body)
	var box: AABB = visible_bounds(body)
	root.set_meta("length", maxf(box.size.x, box.size.z))
	root.set_meta("height", box.end.y + body.position.y)
	root.set_meta("idle_anim", r.animation)
	var ap: AnimationPlayer = player_of(root)
	if ap != null:
		for anim_name: StringName in ap.get_animation_list():
			ap.get_animation(anim_name).loop_mode = (
				Animation.LOOP_NONE
				if PARK_ANIMS.values().has(String(anim_name))
				else Animation.LOOP_LINEAR
			)
		if r.animation != "" and ap.has_animation(r.animation):
			ap.play(r.animation)
		elif PARK_ANIMS.has(id):
			park(root, id, true)
	return root


## Setzt die Spielfigur (Outfit [param outfit], Index in [constant OUTFITS]) auf den
## Fahrersitz (Empty `driver_seat`) des Modells [param root] (Fahrzeug [param id]); beim
## Frachtjet und der Fähre sitzt am `copilot_seat` ein Vorarbeiter. Liefert die Figuren.
static func seat_character(root: Node3D, id: String, outfit: int = 0) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for seat_name: String in ["driver_seat", "copilot_seat"]:
		var seat: Node3D = root.find_child(seat_name, true, false) as Node3D
		if seat == null:
			continue
		var fig: Node3D = character(outfit if seat_name == "driver_seat" else 1)
		if fig == null:
			break
		var sc: float = DRIVER_SCALE.get(id, 1.0) as float
		fig.name = "Driver" if seat_name == "driver_seat" else "Copilot"
		fig.scale = Vector3.ONE * sc
		fig.position = Vector3(0.0, -SEAT_HIPS * sc, 0.0)
		seat.add_child(fig)
		out.append(fig)
	return out


## Spielfigur (eigene Szene) im Outfit [param outfit] mit laufender Sitz-Animation; null ohne
## Modell.
static func character(outfit: int = 0) -> Node3D:
	var r: AssetMap.Role = AssetMap.shared().role(CHARACTER_ROLE)
	if r == null or not ResourceLoader.exists(r.model):
		return null
	var fig: Node3D = (load(r.model) as PackedScene).instantiate() as Node3D
	AssetMeshes.toonify(fig)
	var want: String = OUTFITS[clampi(outfit, 0, OUTFITS.size() - 1)]
	for n: Node in fig.find_children("outfit_*", "MeshInstance3D", true, false):
		(n as Node3D).visible = n.name == want
	var ap: AnimationPlayer = player_of(fig)
	if ap != null and ap.has_animation(SIT_ANIM):
		ap.get_animation(SIT_ANIM).loop_mode = Animation.LOOP_LINEAR
		ap.play(SIT_ANIM)
	return fig


## Abstell-Animation des Fahrzeugs [param id] von vorn abspielen ([param at_end]: sofort im
## Endzustand, z. B. beim Erscheinen am Abstellplatz). false, wenn es keine gibt.
static func park(root: Node3D, id: String, at_end: bool = false) -> bool:
	var ap: AnimationPlayer = player_of(root)
	var anim: String = PARK_ANIMS.get(id, "") as String
	if ap == null or anim == "" or not ap.has_animation(anim):
		return false
	ap.play(anim)
	if at_end:
		ap.seek(ap.get_animation(anim).length, true)
	return true


## Bewegungs-Animation an ([param on]) bzw. zurück zur Ruhe-Animation der Rolle.
static func run(root: Node3D, id: String, on: bool = true) -> void:
	var ap: AnimationPlayer = player_of(root)
	if ap == null:
		return
	var anim: String = (
		RUN_ANIMS.get(id, "") as String if on else str(root.get_meta("idle_anim", ""))
	)
	if anim != "" and ap.has_animation(anim):
		if ap.current_animation != anim:
			ap.play(anim)
	elif not on and not park(root, id, true):
		ap.stop()


## AnimationPlayer des Modells (oder null).
static func player_of(root: Node) -> AnimationPlayer:
	var list: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	return list[0] as AnimationPlayer if not list.is_empty() else null


## Hüllquader der sichtbaren Meshes unter [param root] in dessen Koordinaten (ohne dass die
## Szene im Baum hängt).
static func visible_bounds(root: Node3D) -> AABB:
	var out: Array[AABB] = []
	_bounds_walk(root, Transform3D.IDENTITY, out, true)
	if out.is_empty():
		return AABB()
	var box: AABB = out[0]
	for b: AABB in out:
		box = box.merge(b)
	return box


static func _bounds_walk(n: Node, xf: Transform3D, out: Array[AABB], is_root: bool) -> void:
	var t: Transform3D = xf
	var n3: Node3D = n as Node3D
	if n3 != null:
		if not n3.visible:
			return
		if not is_root:
			t = xf * n3.transform
	var mi: MeshInstance3D = n as MeshInstance3D
	if mi != null and mi.mesh != null:
		out.append(t * mi.mesh.get_aabb())
	for c: Node in n.get_children():
		_bounds_walk(c, t, out, false)


## Cockpitrahmen des Fahrzeugs [param id].
static func frame_of(id: String) -> CockpitFrames.Frame:
	return FRAMES.get(id, CockpitFrames.Frame.CABIN) as CockpitFrames.Frame


## Dreiecke eines Fahrzeugs (Leistungsbudget, Tests).
static func triangle_count(root: Node) -> int:
	return CockpitFrames.triangle_count(root)
