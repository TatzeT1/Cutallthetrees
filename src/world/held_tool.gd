class_name HeldTool
extends Node3D
## Werkzeug in der Hand (M3 Teil C, M5 Teil B, M5.6b): zu Fuß das Werkzeug der aktuellen Stufe
## der Werkzeug-Leiter (Zahnstocher … Kettensäge; Modell und Bewegung aus `asset_map.json`
## `held_tools`, eigene Modelle oder Platzhalter aus [LadderToolModels] bzw. [ToolModels]), ab
## dem Hubsteiger das Tablet mit der Freigabe-App ([method set_kind]); Schwung beim Klick, je
## Werkzeug eine eigene Bewegung ([ToolSwing]), Begutachten nach dem Kauf ([method inspect])
## und Wippen beim Gehen. Hängt an der Kamera des [PlayerRig]; die Ruhelage liegt unten rechts
## im Bild, die Bildmitte bleibt frei. Den Fällkopf der Kabine zeigt der Cockpitrahmen
## ([HarvesterArm]).
##
## Gag der rostigen Axt (`wobble`, Plan 2.2: „der Griff wackelt“): Nach jedem Schlag
## schlackert der Kopf auf dem Stiel nach (gedämpfte Schwingung).

## Ruhelage relativ zur Kamera (m bzw. rad).
const REST_POSITION: Vector3 = Vector3(0.24, -0.29, -0.55)
const REST_ROTATION: Vector3 = Vector3(0.12, 2.75, 0.32)
const SAW_POSITION: Vector3 = Vector3(0.27, -0.34, -0.72)
const SAW_ROTATION: Vector3 = Vector3(0.1, 2.0, 0.2)
## Tablet unten rechts, leicht zum Spieler gekippt.
const TABLET_POSITION: Vector3 = Vector3(0.34, -0.25, -0.62)
const TABLET_ROTATION: Vector3 = Vector3(-0.62, -0.32, -0.1)
## Ruhelagen der Leiter-Werkzeuge (M5.6b): [Position, Drehung] je Bewegung. Spitze Werkzeuge
## zeigen nach vorn zur Bildmitte, die Spaltaxt liegt weiter draußen (langer Stiel).
const LADDER_REST: Dictionary[ToolSwing.Style, Array] = {
	ToolSwing.Style.POKE: [Vector3(0.12, -0.13, -0.32), Vector3(-1.2, 0.5, 0.0)],
	ToolSwing.Style.SNIP: [Vector3(0.14, -0.15, -0.36), Vector3(-1.05, 0.45, 0.25)],
	ToolSwing.Style.STAB: [Vector3(0.14, -0.11, -0.36), Vector3(-1.1, 0.5, -1.2)],
	ToolSwing.Style.SLICE: [Vector3(0.17, -0.17, -0.42), Vector3(-1.25, 0.6, -1.45)],
	ToolSwing.Style.CLIP: [Vector3(0.17, -0.12, -0.5), Vector3(-0.75, 0.45, 0.25)],
	ToolSwing.Style.SAW_STROKE: [Vector3(0.2, -0.24, -0.48), Vector3(-1.2, 0.55, -1.5)],
	ToolSwing.Style.CHOP: [Vector3(0.22, -0.25, -0.48), Vector3(0.12, 2.75, 0.32)],
	ToolSwing.Style.HEAVY: [Vector3(0.27, -0.42, -0.7), Vector3(0.18, 2.75, 0.32)],
}
## Lage des Knopfs auf dem Bildschirm (m) und wie tief er beim Tippen einsinkt.
const TABLET_BUTTON: Vector3 = Vector3(0.042, -0.01, 0.009)
const BUTTON_TRAVEL: float = 0.005
## Wackeln des losen Kopfes: Ausschlag (rad), Frequenz (Hz), Abklingen (1/s).
const WOBBLE_ANGLE: float = 0.22
const WOBBLE_HZ: float = 5.5
const WOBBLE_DECAY: float = 3.2

var level: int = -1
## ID des Werkzeugs zu Fuß (balance.json `tools`), "" ohne Eintrag in der asset_map.
var tool_id: String = ""
## Vergrößerung mit der Nahebene der Kamera ([method CockpitFrames.frame_scale]), damit das
## Werkzeug in großer Höhe nicht vor der Nahebene abgeschnitten wird.
var view_scale: float = 1.0
var style: ToolSwing.Style = ToolSwing.Style.AXE
var kind: ToolSwing.Kind = ToolSwing.Kind.AXE

var _model: Node3D = null
var _head: Node3D = null
var _jaw: Node3D = null
var _button: MeshInstance3D = null
## Eigenes Werkzeug-Modell (M5.5b/M5.6b, mit AnimationPlayer) oder null.
var _user: Node3D = null
var _def: AssetMap.HeldToolDef = null
var _wobbly: bool = false
var _swing_t: float = INF
var _wobble_t: float = INF
var _inspect_t: float = INF
var _walk_phase: float = 0.0
var _time: float = 0.0
var _moving: float = 0.0


func _init() -> void:
	name = "Tool"
	set_level(0)


## Bewegung des Werkzeugs zu Fuß auf der Leiter-Stufe [param p_level] (Axt ohne Eintrag).
static func foot_style(p_level: int) -> ToolSwing.Style:
	var d: AssetMap.HeldToolDef = AssetMap.shared().held_tool(p_level)
	return ToolSwing.style_named(d.motion) if d != null else ToolSwing.Style.AXE


## Anzahl der Leiter-Stufen mit Ego-Werkzeug (Einträge in `held_tools`).
static func levels() -> int:
	return maxi(AssetMap.shared().held_tools.size(), 1)


## Zeigt das Werkzeug der Stufe [param p_level] (0-basiert, Index in tools aus
## balance.json). Mit dem Tablet ([method set_kind]) merkt es sich nur die Stufe.
func set_level(p_level: int) -> void:
	var l: int = clampi(p_level, 0, levels() - 1)
	if l == level:
		return
	level = l
	_def = AssetMap.shared().held_tool(l)
	tool_id = _def.tool if _def != null else ""
	if kind != ToolSwing.Kind.TABLET:
		kind = ToolSwing.kind_for(0, foot_style(l))
		_rebuild()


## Werkzeugart zeigen ([method ToolSwing.kind_for]): Werkzeug der Stufe oder das Tablet. Der
## Fällkopf ([constant ToolSwing.Kind.HARVESTER]) gehört zum Cockpitrahmen; dann bleibt das
## Modell, und das Rig blendet das Werkzeug aus.
func set_kind(p_kind: ToolSwing.Kind) -> void:
	if p_kind == ToolSwing.Kind.HARVESTER:
		return
	if p_kind != ToolSwing.Kind.TABLET:
		p_kind = ToolSwing.kind_for(0, foot_style(level))
	if p_kind == kind and _model != null:
		return
	kind = p_kind
	_rebuild()


func _rebuild() -> void:
	_wobble_t = INF
	_swing_t = INF
	_inspect_t = INF
	if _model != null:
		remove_child(_model)
		_model.free()
	_model = Node3D.new()
	_model.name = "Model"
	_head = null
	_jaw = null
	_button = null
	_user = null
	_wobbly = false
	if kind == ToolSwing.Kind.TABLET:
		style = ToolSwing.Style.TABLET
		_user = ToolModels.user_tool("tablet")
		if _user != null:
			_wrap(_user, "Tablet")
		else:
			_add_mesh(_model, ToolModels.tablet(), "Tablet")
			_button = _add_mesh(_model, ToolModels.tablet_button(), "Button")
			_button.position = TABLET_BUTTON
	else:
		style = foot_style(level)
		_build_foot()
	add_child(_model)
	_play("idle")
	_apply(ToolSwing.Pose.new(), Vector3.ZERO)


## Werkzeug zu Fuß: eigenes Modell aus der asset_map, sonst Platzhalter bzw. prozedurale Axt
## oder Kettensäge. Das ganze Werkzeug hängt als „Kopf“ am Modell (der Wackel-Gag dreht es).
func _build_foot() -> void:
	_wobbly = _def != null and _def.wobble
	_user = ToolModels.held_scene(_def)
	if _user != null:
		_head = _wrap(_user, "Head")
		return
	var id: String = tool_id
	if LadderToolModels.has(id):
		var ph: Node3D = LadderToolModels.build(id)
		_head = _wrap(ph, "Head")
		_jaw = ph.get_node_or_null("Jaw") as Node3D
		return
	if style == ToolSwing.Style.SAW:
		_add_mesh(_model, ToolModels.chainsaw(), "Saw")
		return
	var look: int = 1 if _def != null and _def.tint == "rust" else 2
	_add_mesh(_model, ToolModels.axe_handle(look), "Handle")
	_head = _add_mesh(_model, ToolModels.axe_head(look), "Head")
	_head.position = Vector3(0.0, ToolModels.HEAD_Y, 0.0)


## Startet einen Schwung (Klick). Ein laufender Leiter-Schwung, der noch nicht getroffen hat,
## läuft weiter ([method ToolSwing.may_restart]).
func swing() -> void:
	if kind != ToolSwing.Kind.TABLET and not ToolSwing.may_restart(style, _swing_t):
		return
	_swing_t = 0.0
	_inspect_t = INF
	if kind == ToolSwing.Kind.TABLET:
		ToolModels.play(_user, "Press", true)
		return
	if style != ToolSwing.Style.SAW:
		_play("strike", true)
	if _wobbly:
		_wobble_t = -ToolSwing.AXE_HIT


## Begutachten (nach dem Kauf eines neuen Werkzeugs): ins Bild heben und einmal drehen; bei
## eigenen Modellen die Aktion „inspect“.
func inspect() -> void:
	if kind == ToolSwing.Kind.TABLET:
		return
	_inspect_t = 0.0
	_play("inspect", true)


## true, solange das Werkzeug begutachtet wird.
func is_inspecting() -> bool:
	return _inspect_t < ToolSwing.INSPECT_DURATION


## Setzt den Schwung auf [param t] s (Screenshots, Tests) und zeigt die Pose sofort.
func seek_swing(t: float) -> void:
	_swing_t = maxf(t, 0.0)
	_apply(ToolSwing.pose(style, _swing_t), Vector3.ZERO)


## Pose neu anwenden (z. B. nach geänderter [member view_scale]).
func refresh() -> void:
	_apply(ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0), Vector3.ZERO)


## true während eines Schwungs.
func is_swinging() -> bool:
	return _swing_t < ToolSwing.duration(style)


## Bewegung weiterführen: [param delta] s, [param moving] 0..1 (Gehgeschwindigkeit
## relativ), [param step] zurückgelegter Weg in diesem Bild (m).
func advance(delta: float, moving: float, step: float) -> void:
	_time += delta
	_walk_phase += step
	_moving = lerpf(_moving, clampf(moving, 0.0, 1.0), clampf(delta * 8.0, 0.0, 1.0))
	if _swing_t < INF:
		_swing_t += delta
		if _swing_t >= ToolSwing.duration(style):
			_swing_t = INF
			if style != ToolSwing.Style.SAW:
				_play("idle")
	if _inspect_t < INF:
		_inspect_t += delta
		if _inspect_t >= ToolSwing.INSPECT_DURATION:
			_inspect_t = INF
			_play("idle")
	if _wobble_t < INF:
		_wobble_t += delta
		if _wobble_t > 3.0:
			_wobble_t = INF
	var p: ToolSwing.Pose = ToolSwing.pose(style, _swing_t if _swing_t < INF else -1.0)
	_apply(p, ToolSwing.bob(_walk_phase, _moving, _time))
	if style == ToolSwing.Style.SAW and not is_inspecting():
		_play("strike" if is_swinging() else "idle")


## Aktueller Ausschlag des losen Kopfes (rad), für Tests.
func wobble_angle() -> float:
	if _wobble_t == INF or _wobble_t < 0.0:
		return 0.0
	return WOBBLE_ANGLE * exp(-_wobble_t * WOBBLE_DECAY) * sin(_wobble_t * TAU * WOBBLE_HZ)


## Öffnung der Scheren-Hälfte (0..1, 0 ohne bewegliche Hälfte), für Tests.
func jaw_open() -> float:
	return ToolSwing.jaw(style, _swing_t if _swing_t < INF else -1.0) if _jaw != null else 0.0


## Hat das Werkzeug eine bewegliche Scheren-Hälfte?
func has_jaw() -> bool:
	return _jaw != null


## Ist das eigene Modell (statt eines Platzhalters) im Bild?
func has_user_model() -> bool:
	return _user != null


func _apply(p: ToolSwing.Pose, bob: Vector3) -> void:
	var rest_pos: Vector3 = REST_POSITION
	var rest: Vector3 = REST_ROTATION
	match kind:
		ToolSwing.Kind.SAW:
			rest_pos = SAW_POSITION
			rest = SAW_ROTATION
		ToolSwing.Kind.TABLET:
			rest_pos = TABLET_POSITION
			rest = TABLET_ROTATION
			bob *= 0.3
		_:
			if LADDER_REST.has(style):
				rest_pos = LADDER_REST[style][0]
				rest = LADDER_REST[style][1]
	var look: ToolSwing.Pose = ToolSwing.inspect(_inspect_t if _inspect_t < INF else -1.0)
	position = (rest_pos + p.offset + look.offset + bob) * view_scale
	# Schwung um die Querachse der Kamera, deshalb vor der Ruhedrehung anwenden.
	basis = ((Basis.from_euler(p.rotation + look.rotation) * Basis.from_euler(rest)).scaled(
		Vector3.ONE * view_scale
	))
	if _head != null:
		_head.rotation = Vector3(0.0, 0.0, wobble_angle())
	if _jaw != null:
		_jaw.rotation = Vector3(0.0, 0.0, LadderToolModels.JAW_OPEN * jaw_open())
	if _button != null:
		var press: float = p.rotation.x / 0.12 if kind == ToolSwing.Kind.TABLET else 0.0
		_button.position = (
			TABLET_BUTTON - Vector3(0.0, 0.0, BUTTON_TRAVEL * clampf(press, 0.0, 1.0))
		)


## Aktion [param action] (idle, strike, inspect) am eigenen Modell abspielen, falls vorhanden.
func _play(action: String, restart: bool = false) -> void:
	if _user == null or _def == null or kind == ToolSwing.Kind.TABLET:
		return
	var anim: String = _def.actions.get(action, "")
	if ToolModels.has_animation(_user, anim):
		ToolModels.play(_user, anim, restart)


## Hängt das Modell [param user] unter einen Knoten [param node_name] an das Modell.
func _wrap(user: Node3D, node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	n.add_child(user)
	_model.add_child(n)
	return n


func _add_mesh(parent: Node3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
