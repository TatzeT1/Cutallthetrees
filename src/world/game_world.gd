class_name GameWorld
extends Node3D
## Die 3D-Welt der Hauptszene (Plan 3.2 „Präsentation“, M2 Schritt 3–4): verbindet
## GameManager, [ForestRenderer], [FirstPersonRig] und den Umweltprüfer in der Welt.
## Liest den Spielstand nur; Klicks laufen über [method GameManager.click] bzw.
## [method GameManager.bribe_inspector] (keine Wirtschaftsformeln hier).
##
## - Fortschritt -> Zoomstufe ([ForestMapping]) -> Standort ([VantagePoint]) und gefällte
##   Instanzen im Renderer.
## - Linksklick fällt am Cursor (Bildmitte, solange beim Umsehen die Maus gefangen ist):
##   Strahl gegen Umweltprüfer, Kronen und Stämme, sonst Boden. Klicks über Bedienelementen
##   (Shop, HUD, Dialoge) erreichen die Welt nicht.

## Ein Baum oder Boden wurde angeklickt: Position, verdientes Geld, gefällte Bäume.
signal click_feedback(world_pos: Vector3, money: float, trees: float)
## Der Umweltprüfer wurde in der Welt angeklickt (bestochen).
signal inspector_feedback(world_pos: Vector3)
## Unter dem Cursor liegt ein fällbarer Baum bzw. der Umweltprüfer (oder nicht mehr).
signal target_changed(active: bool)
## Neuer Ego-Standort (z. B. für den Steuerungshinweis im HUD).
signal vantage_changed(vp: VantagePoint)

## Abstand der Hover-Prüfung (s).
const HOVER_INTERVAL: float = 0.05
## Abstand des Umweltprüfers zum Spieler (m), je nach Standort.
const INSPECTOR_DISTANCE_FOOT: float = 9.0
const INSPECTOR_DISTANCE_CABIN: float = 16.0

## false: Klicks und Hover werden ignoriert (z. B. solange ein Dialog offen ist).
var input_enabled: bool = true

var _thresholds: PackedFloat64Array = PackedFloat64Array()
var _hover_acc: float = 0.0
var _target_active: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

@onready var renderer: ForestRenderer = $ForestRenderer
@onready var rig: FirstPersonRig = $FirstPersonRig
@onready var inspector: InspectorFigure = $InspectorFigure
@onready var environment: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	rig.vantage_changed.connect(_on_vantage_changed)
	GameManager.session_started.connect(_on_session_started)
	GameManager.ticked.connect(sync)
	GameManager.event_resolved.connect(sync)
	GameManager.purchased.connect(sync)
	_on_vantage_changed(rig.vantage)
	if GameManager.is_running():
		_on_session_started(GameManager.session.offline)


## Überträgt den Spielstand auf die Welt (Standort, Rodung, Umweltprüfer).
func sync() -> void:
	if not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	if _thresholds.is_empty():
		_thresholds = session.defs.zoom_thresholds()
	var view: ForestMapping.View = ForestMapping.compute(session.state.felled, 0, _thresholds)
	var vp: VantagePoint = VantagePoint.for_stage(view.stage)
	if rig.vantage == null or rig.vantage.id != vp.id:
		rig.apply_vantage(vp)
	renderer.set_felled_trees(session.state.felled, _thresholds)
	rig.set_walk_radius(renderer.walk_radius())
	_sync_inspector(session.events())


## Linksklick an einem Bildschirmpunkt. true, wenn etwas gefällt oder der Umweltprüfer
## bestochen wurde.
func click_at(screen_pos: Vector2) -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	var r: Array[Vector3] = rig.ray(screen_pos)
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var reach: float = rig.vantage.reach
	var pick: ForestRenderer.Pick = renderer.pick(from, dir, reach)
	var t_ins: float = inspector.hit_distance(from, dir)
	if t_ins >= 0.0 and t_ins <= reach and t_ins <= pick.distance:
		if GameManager.bribe_inspector():
			inspector_feedback.emit(inspector.feedback_position())
			sync()
			return true
	if pick.kind == ForestRenderer.PickKind.NONE:
		return false
	if pick.kind == ForestRenderer.PickKind.TREE:
		renderer.promote(pick.tree)
	var state: GameState = GameManager.session.state
	var capital_before: float = state.capital
	var trees: float = GameManager.click()
	if trees <= 0.0:
		return false
	sync()
	click_feedback.emit(pick.point + Vector3(0.0, 0.4, 0.0), state.capital - capital_before, trees)
	return true


## true, wenn am Bildschirmpunkt ein fällbarer Baum oder der Umweltprüfer liegt.
func target_at(screen_pos: Vector2) -> bool:
	if not GameManager.is_running() or rig.vantage == null:
		return false
	var r: Array[Vector3] = rig.ray(screen_pos)
	var reach: float = rig.vantage.reach
	var t_ins: float = inspector.hit_distance(r[0], r[1])
	if t_ins >= 0.0 and t_ins <= reach:
		return true
	return renderer.pick(r[0], r[1], reach).kind == ForestRenderer.PickKind.TREE


func _process(delta: float) -> void:
	_hover_acc += delta
	if _hover_acc < HOVER_INTERVAL:
		return
	_hover_acc = 0.0
	var active: bool = input_enabled and not _over_gui() and target_at(rig.aim_screen_position())
	if active != _target_active:
		_target_active = active
		target_changed.emit(active)


func _unhandled_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return
	if not input_enabled or _over_gui():
		return
	if click_at(rig.aim_screen_position()):
		get_viewport().set_input_as_handled()


func _over_gui() -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return false
	return get_viewport().gui_get_hovered_control() != null


func _sync_inspector(e: GameSession.EventStatus) -> void:
	if e.inspector_visible and not inspector.visible:
		var dist: float = (
			INSPECTOR_DISTANCE_FOOT if rig.vantage.can_walk() else INSPECTOR_DISTANCE_CABIN
		)
		var angle: float = _rng.randf_range(-0.35, 0.35)
		var dir: Vector3 = rig.forward().rotated(Vector3.UP, angle)
		inspector.place(rig.global_position, dir, minf(dist, maxf(renderer.walk_radius(), 5.0)))
	inspector.visible = e.inspector_visible


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_thresholds = PackedFloat64Array()
	sync()


func _on_vantage_changed(vp: VantagePoint) -> void:
	if vp == null:
		return
	if environment != null and environment.environment != null:
		environment.environment.fog_density = vp.fog_density
	vantage_changed.emit(vp)
