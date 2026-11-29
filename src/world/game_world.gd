class_name GameWorld
extends Node3D
## Die 3D-Welt der Hauptszene (Plan 3.2 „Präsentation“, M2 Schritt 3–4): verbindet
## GameManager, [ForestRenderer], [FirstPersonRig] und den Umweltprüfer in der Welt.
## Liest den Spielstand nur; Klicks laufen über [method GameManager.click] bzw.
## [method GameManager.bribe_inspector] (keine Wirtschaftsformeln hier).
##
## - Fortschritt -> Zoomstufe ([ForestMapping]) -> Standort ([VantagePoint]) und gefällte
##   Instanzen im Renderer. Beim Freischalten genau der nächsten Stufe im laufenden Spiel
##   fährt die Kamera zum neuen Standort ([method FirstPersonRig.fly_to]); Laden, Offline,
##   Debug-Sprünge und mehrere Stufen auf einmal springen ohne Fahrt
##   ([method VantageMath.transition_kind]). Leertaste oder Klick überspringt die Fahrt.
## - Linksklick fällt am Cursor (Bildmitte, solange beim Umsehen die Maus gefangen ist):
##   Strahl gegen Umweltprüfer, Kronen und Stämme, sonst Boden. Klicks über Bedienelementen
##   (Shop, HUD, Dialoge) erreichen die Welt nicht.

## Ein Baum oder Boden wurde angeklickt: Position, verdientes Geld, gefällte Bäume.
signal click_feedback(world_pos: Vector3, money: float, trees: float)
## Der Umweltprüfer wurde in der Welt angeklickt (bestochen).
signal inspector_feedback(world_pos: Vector3)
## Unter dem Cursor liegt ein fällbarer Baum bzw. der Umweltprüfer (oder nicht mehr).
signal target_changed(active: bool)
## Maßstab ab Stufe 3 (Plan 3.4): Meter je Bildpunkt in der Bildmitte und Kachelgröße
## (0 = Kronendach je Bildpunkt). [param shown] = false in Stufe 1–2 und während der Fahrt.
signal scale_changed(shown: bool, m_per_px: float, tile_m: float)
## Neuer Ego-Standort (z. B. für den Steuerungshinweis im HUD).
signal vantage_changed(vp: VantagePoint)
## Aufstiegsfahrt zu [param vp] beginnt bzw. ist beendet (auch übersprungen).
signal ascent_started(vp: VantagePoint)
signal ascent_finished(vp: VantagePoint)

## Abstand der Hover-Prüfung (s).
const HOVER_INTERVAL: float = 0.05
## Abstand des Umweltprüfers zum Spieler (m), je nach Standort.
const INSPECTOR_DISTANCE_FOOT: float = 9.0
const INSPECTOR_DISTANCE_CABIN: float = 16.0
## Bis zu dieser Stufe (exklusiv, 0-basiert) werden Einzelbäume angeklickt.
const INDIVIDUAL_STAGES: int = 2
## Fall-Animation (M3 Teil C): nur Bäume bis zu diesem Abstand (m), je Abgleich höchstens
## so viele neue.
const FALL_RANGE: float = 120.0
const FALLS_PER_SYNC: int = 3
## Kamera-Wackler je Klick (Einzelbaum bzw. Waldstück) und beim Aufprall in der Nähe.
const SHAKE_CLICK: float = 0.16
const SHAKE_CLICK_FOREST: float = 0.1
const SHAKE_IMPACT: float = 0.45
const SHAKE_IMPACT_RANGE: float = 45.0
## Schatten nur in Bodennähe (Plan 3.4): bis zu dieser Augenhöhe (m).
const SHADOW_MAX_EYE_HEIGHT: float = 12.0

## false: Klicks und Hover werden ignoriert (z. B. solange ein Dialog offen ist).
var input_enabled: bool = true
## Licht, Himmel, Nebel und Stimmung ([WorldLook], [WorldMood]).
var look: WorldLook = WorldLook.new()
## Fällen: umkippende Bäume, Späne, Staub ([FellingEffects]); fliehende Tiere.
var effects: FellingEffects = null
var animals: FleeingAnimals = null
## Wolkenschicht und Atmosphärensaum über dem Boden ([SkyShells], M5).
var shells: SkyShells = null
## Maschinen-Statisten im Diorama nach Produzentenbestand ([MachineExtrasView], M5).
var extras: MachineExtrasView = null

var _thresholds: PackedFloat64Array = PackedFloat64Array()
var _hover_acc: float = 0.0
var _target_active: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## true: Der nächste Standortwechsel ist ein Sprung (Laden, Offline, Debug), keine Fahrt.
var _jump_pending: bool = true
## true, solange [method sync] läuft (verhindert erneuten Eintritt über
## [signal FirstPersonRig.flight_finished]).
var _syncing: bool = false
var _scale_sent: Vector3 = Vector3(-1.0, -1.0, -1.0)

@onready var renderer: ForestRenderer = $ForestRenderer
@onready var rig: FirstPersonRig = $FirstPersonRig
@onready var inspector: InspectorFigure = $InspectorFigure
@onready var environment: WorldEnvironment = $WorldEnvironment


func _ready() -> void:
	effects = FellingEffects.new()
	add_child(effects)
	effects.impact.connect(_on_fall_impact)
	animals = FleeingAnimals.new()
	add_child(animals)
	shells = SkyShells.new()
	shells.name = "SkyShells"
	add_child(shells)
	shells.build(renderer.ground_material())
	extras = MachineExtrasView.new()
	extras.name = "MachineExtras"
	add_child(extras)
	extras.build(renderer.map, renderer.pattern)
	rig.vantage_changed.connect(_on_vantage_changed)
	rig.flight_started.connect(_on_flight_started)
	rig.flight_finished.connect(_on_flight_finished)
	GameManager.session_started.connect(_on_session_started)
	GameManager.offline_applied.connect(_on_offline_applied)
	GameManager.debug_applied.connect(_on_debug_applied)
	GameManager.ticked.connect(sync)
	GameManager.event_resolved.connect(sync)
	GameManager.purchased.connect(sync)
	look.capture(environment, get_node_or_null("Sun") as DirectionalLight3D)
	_on_vantage_changed(rig.vantage)
	if GameManager.is_running():
		_on_session_started(GameManager.session.offline)


## Überträgt den Spielstand auf die Welt (Standort, Rodung, Umweltprüfer).
## [param jump] = true: ein Standortwechsel springt ohne Fahrt (Werkzeuge, Benchmark).
func sync(jump: bool = false) -> void:
	if not GameManager.is_running() or _syncing:
		return
	_syncing = true
	_sync_now(jump)
	_syncing = false


func _sync_now(jump: bool) -> void:
	var session: GameSession = GameManager.session
	var jumped: bool = jump or _jump_pending
	if _thresholds.is_empty():
		_thresholds = session.defs.zoom_thresholds()
	var view: ForestMapping.View = ForestMapping.compute(
		session.state.felled, ForestRenderer.LAYOUT_SEED, _thresholds
	)
	var vp: VantagePoint = VantagePoint.for_stage(view.stage)
	if rig.vantage == null or rig.vantage.id != vp.id:
		var from_stage: int = VantagePoint.index_of(rig.vantage.id) if rig.vantage != null else -1
		var kind: VantageMath.Transition = VantageMath.transition_kind(
			from_stage, view.stage, jump or _jump_pending
		)
		if kind == VantageMath.Transition.FLY:
			rig.fly_to(vp)
		else:
			rig.apply_vantage(vp)
	_jump_pending = false
	renderer.set_felled_trees(session.state.felled, _thresholds)
	shells.set_clear_radius(renderer.clear_radius)
	extras.update(
		MachineExtras.counts(extras.kinds, session.state, view.stage),
		view.stage,
		renderer.clear_radius
	)
	var fresh: PackedInt32Array = renderer.take_felled()
	if jumped:
		effects.clear()
		animals.clear()
	elif not rig.is_flying() and _individual_trees():
		_animate_felling(fresh)
	rig.set_tool_level(session.state.tool_level)
	rig.set_tool_hidden(session.is_finished())
	var mood: WorldMood = WorldMood.compute(session.state.felled, session.defs.target_trees)
	if look.set_mood(mood):
		renderer.set_mood(mood)
	rig.set_walk_radius(renderer.walk_radius())
	_sync_inspector(session.events())


## Linksklick an einem Bildschirmpunkt. true, wenn etwas gefällt oder der Umweltprüfer
## bestochen wurde.
func click_at(screen_pos: Vector2) -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished() or rig.is_flying():
		return false
	var r: Array[Vector3] = rig.ray(screen_pos)
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var reach: float = rig.vantage.reach
	var pick: ForestRenderer.Pick = renderer.pick(from, dir, reach, _individual_trees())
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
	_click_effects(pick, from)
	sync()
	click_feedback.emit(pick.point + Vector3(0.0, 0.4, 0.0), state.capital - capital_before, trees)
	return true


## true, wenn am Bildschirmpunkt ein fällbarer Baum oder der Umweltprüfer liegt.
func target_at(screen_pos: Vector2) -> bool:
	if not GameManager.is_running() or rig.vantage == null or rig.is_flying():
		return false
	var r: Array[Vector3] = rig.ray(screen_pos)
	var reach: float = rig.vantage.reach
	var t_ins: float = inspector.hit_distance(r[0], r[1])
	if t_ins >= 0.0 and t_ins <= reach:
		return true
	var kind: ForestRenderer.PickKind = renderer.pick(r[0], r[1], reach, _individual_trees()).kind
	return kind == ForestRenderer.PickKind.TREE or kind == ForestRenderer.PickKind.FOREST


## Späne, Schwung und Wackler zum Klick; ab Stufe 3 Rauch und Späne in Bildgröße.
func _click_effects(pick: ForestRenderer.Pick, eye: Vector3) -> void:
	rig.swing_tool()
	var toward: Vector3 = eye - pick.point
	if pick.kind == ForestRenderer.PickKind.TREE:
		var base: Vector3 = renderer.layout.positions[pick.tree]
		var flat: Vector3 = Vector3(toward.x, 0.0, toward.z).normalized()
		effects.chips(base + flat * 0.45 + Vector3.UP * 1.1, toward)
		rig.add_shake(SHAKE_CLICK)
	elif pick.kind == ForestRenderer.PickKind.FOREST:
		var s: float = maxf(pick.distance * 0.012, 1.0)
		effects.dust(pick.point, s, true)
		effects.chips(pick.point, toward, s)
		rig.add_shake(SHAKE_CLICK_FOREST)
	else:
		effects.chips(pick.point, toward, 0.6)
		rig.add_shake(SHAKE_CLICK * 0.5)


## Neu gefällte Einzelbäume kippen um (die nächsten zuerst); dazu ab und zu ein Tier.
func _animate_felling(fresh: PackedInt32Array) -> void:
	if fresh.is_empty():
		return
	var lay: ForestLayout = renderer.layout
	var eye: Vector3 = rig.camera().global_position
	var cands: Array[int] = []
	for id: int in fresh:
		var p: Vector3 = lay.positions[id]
		if Vector2(p.x - eye.x, p.z - eye.z).length() <= FALL_RANGE:
			cands.append(id)
	cands.sort_custom(
		func(a: int, b: int) -> bool:
			return (
				lay.positions[a].distance_squared_to(eye)
				< lay.positions[b].distance_squared_to(eye)
			)
	)
	var started: int = 0
	for id: int in cands:
		if started >= FALLS_PER_SYNC:
			break
		var pos: Vector3 = lay.positions[id]
		var away: Vector3 = Vector3(pos.x - eye.x, 0.0, pos.z - eye.z)
		if away.length_squared() < 1e-4:
			away = rig.forward()
		# Schräg seitlich weg vom Spieler: so liest sich das Kippen am besten.
		var side: float = _rng.randf_range(0.65, 1.15) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var dir: Vector3 = away.normalized().rotated(Vector3.UP, side)
		var height: float = ForestLayout.TREE_HEIGHT * lay.height_scale(id)
		if effects.fall_tree(
			renderer.fall_mesh(id, eye),
			renderer.leaf_tint(id),
			pos,
			renderer.tree_basis(id),
			dir,
			height
		):
			started += 1
	if started > 0:
		animals.notice_felling(eye, rig.forward(), renderer.walk_radius() + 1.2)


## Effekte vorführen, ohne den Spielstand zu ändern (Benchmark): die nächsten stehenden
## Bäume vor der Kamera kippen (bis die Höchstzahl fällt), dazu Späne und ein Tier.
func demo_felling() -> void:
	var free_slots: int = FellingEffects.MAX_FALLING - effects.falling_count()
	if free_slots <= 0:
		return
	var lay: ForestLayout = renderer.layout
	var eye: Vector3 = rig.camera().global_position
	var fwd: Vector3 = rig.forward()
	var cands: Array[int] = []
	for id: int in lay.tree_count:
		var d: Vector3 = lay.positions[id] - eye
		var flat: Vector3 = Vector3(d.x, 0.0, d.z)
		if renderer.clearing.is_standing(id) and flat.length() < 60.0:
			if flat.normalized().dot(fwd) > 0.7:
				cands.append(id)
	cands.shuffle()
	for i: int in mini(free_slots, cands.size()):
		var id: int = cands[i]
		var pos: Vector3 = lay.positions[id]
		var dir: Vector3 = Vector3(pos.x - eye.x, 0.0, pos.z - eye.z).normalized()
		var height: float = ForestLayout.TREE_HEIGHT * lay.height_scale(id)
		effects.fall_tree(
			renderer.fall_mesh(id, eye),
			renderer.leaf_tint(id),
			pos,
			renderer.tree_basis(id),
			dir.rotated(Vector3.UP, 0.9),
			height
		)
		effects.chips(pos + Vector3.UP, eye - pos)
	if animals.alive_count() < 2:
		animals.spawn(eye, fwd, renderer.walk_radius() + 1.2)


func _on_fall_impact(pos: Vector3, strength: float) -> void:
	var d: float = pos.distance_to(rig.camera().global_position)
	rig.add_shake(SHAKE_IMPACT * strength * clampf(1.0 - d / SHAKE_IMPACT_RANGE, 0.0, 1.0))


## Stufe 1–2: Einzelbäume anklicken (und vorziehen); ab Stufe 3 trifft der Klick ein
## Waldstück (Plan 3.4).
func _individual_trees() -> bool:
	return rig.vantage == null or VantagePoint.index_of(rig.vantage.id) < INDIVIDUAL_STAGES


func _process(delta: float) -> void:
	_apply_view()
	_hover_acc += delta
	if _hover_acc < HOVER_INTERVAL:
		return
	_hover_acc = 0.0
	_emit_scale()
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
	if rig.is_flying():
		# Klick überspringt die Aufstiegsfahrt (fällt aber nichts).
		rig.finish_flight()
		get_viewport().set_input_as_handled()
		return
	if click_at(rig.aim_screen_position()):
		get_viewport().set_input_as_handled()


## Maßstab der Bildmitte melden (nur bei Änderung über 1 %).
func _emit_scale() -> void:
	var info: Vector3 = scale_info()
	var key: Vector3 = Vector3(info.x, snappedf(info.y, maxf(info.y * 0.01, 1e-6)), info.z)
	if key == _scale_sent:
		return
	_scale_sent = key
	scale_changed.emit(info.x > 0.5, info.y, info.z)


## (sichtbar 0/1, Meter je Bildpunkt, Kachelgröße) für die Bildmitte; ab Stufe 3.
func scale_info() -> Vector3:
	if rig.vantage == null or rig.is_flying() or _individual_trees():
		return Vector3.ZERO
	var cam: Camera3D = rig.camera()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var r: Array[Vector3] = rig.ray(vp_size * 0.5)
	var dist: float = ForestRenderer.ground_hit_distance(r[0], r[1].normalized())
	if dist <= 0.0:
		return Vector3.ZERO
	var mpp: float = ScaleMath.meters_per_pixel(dist, cam.fov, vp_size.y)
	var stage: int = VantagePoint.index_of(rig.vantage.id)
	return Vector3(1.0, mpp, renderer.tile_size(stage - INDIVIDUAL_STAGES))


func _over_gui() -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return false
	return get_viewport().gui_get_hovered_control() != null


func _sync_inspector(e: GameSession.EventStatus) -> void:
	if not rig.vantage.shows_inspector:
		# In der Höhe wäre die Figur winzig; die HUD-Karte bleibt.
		inspector.visible = false
		return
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
	_jump_pending = true
	rig.finish_flight()
	sync(true)


## Lange Pause im Spiel: Der Überhang zählt als Sprung; eine eben begonnene Fahrt endet.
func _on_offline_applied(_offline: Simulation.OfflineResult) -> void:
	_jump_pending = true
	rig.finish_flight()
	sync(true)


## Debug-Aktionen (Sprünge, Vorspulen) wechseln den Standort ohne Fahrt. Das Signal kommt
## vor [signal GameManager.ticked].
func _on_debug_applied(_action: String) -> void:
	_jump_pending = true
	rig.finish_flight()


func _on_vantage_changed(vp: VantagePoint) -> void:
	if vp == null:
		return
	_apply_view()
	vantage_changed.emit(vp)


func _on_flight_started(vp: VantagePoint) -> void:
	inspector.visible = false
	ascent_started.emit(vp)


func _on_flight_finished(vp: VantagePoint) -> void:
	_apply_view()
	ascent_finished.emit(vp)
	if not _syncing:
		sync()


## Überträgt die aktuelle Kamera-Lage auf Nebel, Himmel, Schatten und Boden (auch während
## der Aufstiegsfahrt, deshalb jedes Bild).
func _apply_view() -> void:
	renderer.follow_view(rig.camera().global_position, rig.camera().far)
	var sun: DirectionalLight3D = look.sun
	if sun != null:
		var near_ground: bool = rig.current_eye_height() <= SHADOW_MAX_EYE_HEIGHT
		if sun.shadow_enabled != near_ground:
			look.set_shadows(near_ground)
	var space: float = rig.space_factor()
	var eye_h: float = rig.current_eye_height()
	look.apply(rig.fog_density(), space, eye_h)
	shells.follow(rig.camera().global_position, renderer.ground_half_size())
	var sun_dir: Vector3 = sun.global_transform.basis.z if sun != null else Vector3.UP
	shells.apply(eye_h, space, sun_dir)
