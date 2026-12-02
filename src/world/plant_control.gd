class_name PlantControl
extends Node
## Pflanzen von Hand (M5.10 B5, `docs/FORTSCHRITT.md` 7.4): E halten auf freiem Boden schickt im
## Takt `hand_plant_s` den Befehl `plant` ([GameCommand.plant]) für den Pflanzplatz unter dem
## Fadenkreuz. Dazu die Ego-Animation: Schaufel (`tools/gadgets/shovel`) und Setzlingstopf
## (`seedling_pot`) kommen in die Hände, die Schaufel sticht mit ihrer Action `use`. Die Regeln
## (Schaufel, Setzling im Inventar, Reichweite, Kahlfläche, Ausdauer) prüft der Kern
## ([LogCommands]); die Welt prüft zusätzlich Hang, Wasser und Werk ([method place_ok]).

## Kurze Meldung ohne Taste (Übersetzungs-Key).
signal notice(key: String)

const SHOVEL: String = "res://assets/models/tools/gadgets/shovel.glb"
const POT: String = "res://assets/models/tools/gadgets/seedling_pot.glb"
## Lage von Schaufel und Topf vor der Kamera (m), Drehung der Schaufel (Grad).
const SHOVEL_POS: Vector3 = Vector3(0.32, -0.38, -0.7)
const POT_POS: Vector3 = Vector3(-0.3, -0.34, -0.55)
## Reichweite des Blickstrahls zum Boden (m).
const REACH_M: float = 2.6

var world: GameWorld = null
## Gepflanzt, seit die Steuerung läuft (Tests).
var planted: int = 0
## Hält die Pflanz-Haltung ohne Taste (Screenshots, Tests).
var held: bool = false
## Letzter Ablehnungsgrund (Tests).
var last_reason: String = ""

var _shovel: Node3D = null
var _pot: Node3D = null
var _active: bool = false


func setup(p_world: GameWorld) -> void:
	name = "PlantControl"
	world = p_world


## true, solange die Pflanz-Animation läuft.
func active() -> bool:
	return _active


func _process(_delta: float) -> void:
	var on: bool = held or _wants_to_plant()
	if on != _active:
		_set_active(on)
	if not on or held:
		return
	var at: Vector2 = ground_point()
	if at.x == INF:
		return
	attempt(at)


## Ort (Weltmeter) des Bodens unter dem Fadenkreuz; (INF, INF) ohne Treffer in Reichweite.
func ground_point() -> Vector2:
	var cam: Camera3D = world.rig.camera()
	var from: Vector3 = cam.global_position
	var dir: Vector3 = -cam.global_transform.basis.z
	if dir.y > -0.05:
		return Vector2(INF, INF)
	var t: float = (world.renderer.ground_y(from) - from.y) / dir.y
	if t < 0.3 or t > REACH_M + 1.0:
		return Vector2(INF, INF)
	var hit: Vector3 = from + dir * t
	return Vector2(world.origin.world_x(hit), world.origin.world_z(hit))


## Schickt `plant` für den Platz bei [param at], wenn die Welt ihn zulässt. Gibt den
## Ablehnungsgrund zurück ("" = gepflanzt).
func attempt(at: Vector2) -> String:
	var f: DefsProgress.ForestryDef = GameManager.defs.progress.forestry
	var slot: Vector3i = LogCommands.slot_at(f, at.x, at.y)
	if slot.z < 0:
		return "no_slot"
	var spot: Vector2 = LogCommands.slot_pos(f, slot.x, slot.y, slot.z)
	if not place_ok(spot, f):
		last_reason = "blocked"
		return last_reason
	var r: CommandResult = GameManager.submit(GameCommand.plant(slot.x, slot.y, slot.z))
	last_reason = r.reason
	if r.ok:
		planted += 1
		_dip()
	elif r.reason == LogCommands.NO_SAPLING:
		notice.emit("PLANT_NOTICE_NO_SAPLING")
	return r.reason


## Hang unter der Grenze, kein Wasser, kein Werk- oder Gebäudegrund (Welt-Prüfung, B5).
func place_ok(spot: Vector2, f: DefsProgress.ForestryDef) -> bool:
	var t: Terrain = world.renderer.terrain
	var h0: float = t.height(spot.x, spot.y)
	var step: float = f.grid_m * 0.5
	var rise: float = maxf(
		absf(t.height(spot.x + step, spot.y) - h0), absf(t.height(spot.x, spot.y + step) - h0)
	)
	if rad_to_deg(atan2(rise, step)) > f.max_slope_deg:
		return false
	if t.water_depth(spot.x, spot.y) > 0.3:
		return false
	return not SiteKeepout.stump_blocked(spot.x, spot.y, 1.0)


func _wants_to_plant() -> bool:
	if world == null or not GameManager.is_running() or not world.input_enabled:
		return false
	if world.rig.in_vehicle() or world.rig.is_flying() or GameManager.session.is_finished():
		return false
	if not Input.is_action_pressed("interact"):
		return false
	if world.interact != null and world.interact.target.kind != Interaction.Kind.NONE:
		return false
	var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
	return me != null and (me.inv.get(LogCommands.SAPLING, 0) as int) > 0


func _set_active(on: bool) -> void:
	_active = on
	_ensure_models()
	for n: Node3D in [_shovel, _pot]:
		if n != null:
			n.visible = on
	world.rig.set_tool_hidden(on)
	if on:
		_dip()


## Hält die Animation bei [param t] Sekunden an (Screenshots).
func freeze(t: float) -> void:
	for n: Node3D in [_shovel, _pot]:
		var ap: AnimationPlayer = VehicleModels.player_of(n) if n != null else null
		if ap != null and ap.has_animation("use"):
			ap.play("use")
			ap.seek(t, true)
			ap.pause()


func _dip() -> void:
	for n: Node3D in [_shovel, _pot]:
		var ap: AnimationPlayer = VehicleModels.player_of(n) if n != null else null
		if ap != null and ap.has_animation("use"):
			ap.play("use")


func _ensure_models() -> void:
	if _shovel != null or world == null:
		return
	var cam: Camera3D = world.rig.camera()
	_shovel = _load(SHOVEL, cam, SHOVEL_POS)
	_pot = _load(POT, cam, POT_POS)
	if _pot != null:
		_pot.scale = Vector3.ONE * 0.55


func _load(path: String, cam: Camera3D, pos: Vector3) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var n: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	AssetMeshes.toonify(n)
	n.position = pos
	n.visible = false
	cam.add_child(n)
	return n
