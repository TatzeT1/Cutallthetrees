class_name IntakePlacer
extends Node3D
## Mini-Bau-Modus nur für Annahmestellen (Paket B11, `docs/PLAN_BASIS.md` 3.4): Taste X schaltet
## einen Geist der Annahme ein, der [constant AHEAD_M] vor dem Spieler auf dem Boden steht. Grün =
## geht, rot = geht nicht ([method WorldIntakes.place_problem]: auf gerodetem Boden, Abstand,
## Sperrfläche, Zahl nach Röhren-Stufe, Preis). Linksklick stellt auf ([IntakeCommands], Befehl
## `intake_place`), X oder Esc bricht ab. Der Geist liest den Spielstand nur.

const MODEL: String = "res://assets/models/world/world_intake.glb"
const ACTION: String = "place_intake"
## So weit vor dem Spieler (m) steht der Geist.
const AHEAD_M: float = 9.0
const COLOR_OK: Color = Color(0.25, 0.85, 0.35, 0.45)
const COLOR_BAD: Color = Color(0.9, 0.2, 0.15, 0.45)

var active: bool = false
## Ort (Welt-x/z) und Grund der Ablehnung ("" = geht) des Geists.
var at: Vector2 = Vector2.ZERO
var problem: String = ""
var ghost: Node3D = null

var _world: GameWorld = null
var _overlay: StandardMaterial3D = null


func setup(p_world: GameWorld) -> void:
	name = "IntakePlacer"
	_world = p_world
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = COLOR_BAD
	set_process(false)


func _unhandled_input(event: InputEvent) -> void:
	if _world == null or not _world.input_enabled or not GameManager.is_running():
		return
	if InputMap.has_action(ACTION) and event.is_action_pressed(ACTION, false, true):
		set_active(not active)
		get_viewport().set_input_as_handled()
	elif active and event.is_action_pressed("toggle_menu", false, true):
		set_active(false)
		get_viewport().set_input_as_handled()
	elif (
		active
		and event is InputEventMouseButton
		and (event as InputEventMouseButton).pressed
		and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT
	):
		confirm()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not GameManager.is_running() or _world.rig.in_vehicle() or _world.parked:
		set_active(false)
		return
	_update()


## Schaltet den Modus ein oder aus; ein ist nur zu Fuß in der Welt mit Röhre möglich.
func set_active(on: bool) -> void:
	if on and not _can_start():
		return
	if on == active:
		return
	active = on
	set_process(on)
	if on:
		if ghost == null:
			_make_ghost()
		_update()
		var s: GameSession = GameManager.session
		var cost: String = GameManager.number_format.money(WorldIntakes.place_cost(s.defs, s.state))
		# Meldung mit Preis: der Hinweis übersetzt unbekannte Keys nicht und zeigt den Text.
		_world.interact.notice.emit(tr("INTAKE_PLACE_MODE") % cost)
	if ghost != null:
		ghost.visible = on


## Stellt die Annahme am Geist auf; false mit Meldung, wenn es nicht geht.
func confirm() -> bool:
	if not active:
		return false
	_update()
	if problem != "":
		_world.interact.notice.emit("INTAKE_ERR_" + problem.to_upper())
		return false
	_world.report_body()
	var r: CommandResult = GameManager.submit(GameCommand.intake_place(at.x, at.y))
	if not r.ok:
		_world.interact.notice.emit("INTAKE_ERR_" + r.reason.to_upper())
		return false
	_world.interact.notice.emit("INTAKE_PLACED")
	if _world.logs.site != null:
		_world.logs.site.sync_now()
	set_active(false)
	return true


func _can_start() -> bool:
	if _world == null or not GameManager.is_running() or GameManager.session.is_finished():
		return false
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.player(GameManager.local_player())
	if me == null or me.in_base() or _world.rig.in_vehicle() or _world.rig.is_flying():
		return false
	return WorldIntakes.active(s.defs, s.state)


## Geist neu setzen: vor dem Spieler, Farbe nach dem Ergebnis der Prüfung.
func _update() -> void:
	var s: GameSession = GameManager.session
	var f: Vector3 = _world.rig.forward()
	var dir: Vector2 = Vector2(f.x, f.z)
	dir = dir.normalized() if dir.length() > 0.01 else Vector2(0.0, -1.0)
	var pw: PackedFloat64Array = _world.player_world()
	at = Vector2(pw[0], pw[1]) + dir * AHEAD_M
	problem = WorldIntakes.place_problem(s.defs, s.state, s.concession(), at)
	if problem == "" and s.state.capital < WorldIntakes.place_cost(s.defs, s.state):
		problem = IntakeCommands.TOO_EXPENSIVE
	if ghost == null:
		return
	var local: Vector3 = _world.origin.to_local(at.x, 0.0, at.y)
	local.y = _world.renderer.ground_y(local)
	ghost.position = local
	ghost.rotation.y = _yaw_to_pad()
	_overlay.albedo_color = COLOR_OK if problem == "" else COLOR_BAD


func _yaw_to_pad() -> float:
	var d: Vector2 = GameManager.defs.tube.pad_at - at
	return atan2(d.x, d.y) if d.length() > 0.1 else 0.0


func _make_ghost() -> void:
	if not ResourceLoader.exists(MODEL):
		return
	ghost = (load(MODEL) as PackedScene).instantiate() as Node3D
	ghost.name = "IntakeGhost"
	for mi: Node in ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _overlay
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.visible = false
	_world.add_child(ghost)
