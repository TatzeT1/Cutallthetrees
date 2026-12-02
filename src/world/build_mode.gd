class_name BuildMode
extends Node
## Bau-Modus in der Ego-Sicht (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2 bis 7.7): schaltet mit
## B ein und aus, zielt mit dem Fadenkreuz auf Gelände und Bauteile ([BuildPick]), führt die
## Eingaben (Tasten, Maus, Rad) über [BuildTool] aus und zeigt den Ghost ([BuildGhostView]).
## Befehle gehen über [method GameManager.submit]; die Texte und Tafeln zeichnet [BuildUi].
##
## Die Eingaben kommen in [method _input] und damit vor der Welt ([GameWorld]) und der
## Hauptszene: im Bau-Modus fällt ein Klick keinen Baum, Q ist die Pipette (nicht der
## Schnellkauf) und E öffnet die Werks-Karte, wenn ein Bauteil im Fadenkreuz liegt. Tasten und
## Rad stehen in [BuildKeys] und [method BuildTool.wheel].

## Kurze Rückmeldung für die Oberfläche: Art ("placed", "removed", "rejected", "undo", "saved",
## "locked", "none"), Ergebnis des Befehls (null bei "none") und das Teil-Paar für den Text.
signal feedback(kind: String, result: CommandResult)
## Bau-Modus an oder aus.
signal toggled(active: bool)
## E auf ein Bauteil: Werks-Karte öffnen.
signal card_requested(part_id: int)

## Abstand (Bilder) zwischen zwei Prüfungen des Fadenkreuz-Teils.
const PART_PROBE_FRAMES: int = 2

var world: GameWorld = null
var tool: BuildTool = BuildTool.new()
var ghost: BuildGhostView = null
## Versorgungskreise der Netze (M5.11 Teil 2).
var rings: PowerRingsView = null
var stats: BuildHudModel = BuildHudModel.new()
var active: bool = false
## Teil im Fadenkreuz (−1 keins).
var hover_id: int = -1
## Tutorial-Marker zeigen (die Oberfläche schaltet ihn mit dem Hinweis ab).
var marker_on: bool = true
## Testhilfe und Screenshots: festes Zielfeld statt Fadenkreuz (null = Fadenkreuz).
var forced_aim: Variant = null
## Klicks gelten nur bei gefangener Maus (sonst holt der erste Klick nach dem Fensterwechsel das
## Spiel zurück und baut nichts); der Smoke-Test ohne Fenster schaltet das ab.
var require_captured_mouse: bool = true

var _frame: int = 0
var _part_hit: Dictionary = {"id": -1, "t": INF}


func setup(p_world: GameWorld) -> void:
	name = "BuildMode"
	world = p_world
	ghost = BuildGhostView.new()
	world.add_child(ghost)
	ghost.setup(world.origin, world.renderer.terrain, GameManager.defs.factory3)
	rings = PowerRingsView.new()
	world.add_child(rings)
	rings.setup(world.origin, Callable(world.renderer.terrain, "height"), GameManager.defs.factory3)
	tool.bp_name = func(slot: int) -> String: return tr("BUILD_BP_NAME") % (slot + 1)


## true, wenn gebaut werden darf: Partie läuft, Fabrik F3, zu Fuß.
func allowed() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	if not Factory.f3(GameManager.session.defs):
		return false
	return world != null and not world.rig.in_vehicle() and not world.rig.is_flying()


## Schaltet den Bau-Modus; false, wenn er nicht geht (Fahrzeug, Dialog offen, Fabrik aus).
func set_active(on: bool) -> bool:
	if on == active:
		return true
	if on and not (allowed() and world.input_enabled):
		return false
	active = on
	if on:
		_bind_session()
	else:
		tool.cancel()
		tool.mode = BuildTool.Mode.PLACE
		hover_id = -1
		ghost.hide_all()
		rings.hide_all()
	toggled.emit(on)
	return true


func _bind_session() -> void:
	tool.setup(GameManager.session, GameManager.submit)
	if tool.group == BuildPalette.GROUP_BLUEPRINTS and tool.entries().is_empty():
		tool.group = 0
	tool.undo_groups.clear()
	tool.clear_aim()
	stats.plan = null


# --- Bild ------------------------------------------------------------------------------------


func _process(_delta: float) -> void:
	if not active:
		return
	if not allowed():
		set_active(false)
		return
	if tool.session != GameManager.session:
		_bind_session()
	_frame += 1
	_update_aim()
	var pv: BuildPreview.Result = tool.refresh()
	var marker: Dictionary = {}
	if marker_on:
		marker = BuildTutorial.marker(tool.session, tool.works())
	ghost.show_preview(pv, tool.works(), marker, hover_id)
	_show_rings(pv)


## Kreise der Netze; beim Setzen eines Kraftwerks oder Kastens auch dessen Kreis am Ghost.
func _show_rings(pv: BuildPreview.Result) -> void:
	var w: FactoryWorks = tool.works()
	var cam: Vector3 = world.rig.camera().global_position
	var eye: Vector2 = Vector2(world.origin.world_x(cam), world.origin.world_z(cam))
	var ghost_circle: Dictionary = {}
	if pv.kind == BuildPreview.KIND_PLACE and pv.parts.size() == 1:
		var p: FactoryMap.Part = pv.parts[0]
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if (
			def != null
			and def.radius_m > 0
			and (def.is_plant() or def.kind == DefsFactory3.KIND_NODE)
		):
			var c: Vector2i = FactoryMap.center_m(def, p)
			ghost_circle = {"x": c.x, "y": c.y, "radius": def.radius_m, "ok": pv.ok}
	rings.show_works(w.map, w.sim.power, eye, ghost_circle)


## Zielfeld aus dem Fadenkreuz: Gelände auf der Höhe der Ebene, bei Bändern und Abriss ein Teil
## im Fadenkreuz (damit Bänder an Ports einrasten und der Abriss das Teil trifft).
func _update_aim() -> void:
	if forced_aim != null:
		var f: Vector2i = forced_aim
		tool.set_aim(f.x, f.y)
		hover_id = _part_id_at(f)
		return
	var cam: Camera3D = world.rig.camera()
	var xf: Transform3D = cam.global_transform
	var org: Vector3 = Vector3(
		world.origin.x + xf.origin.x, xf.origin.y, world.origin.z + xf.origin.z
	)
	var dir: Vector3 = -xf.basis.z
	var terrain: Terrain = world.renderer.terrain
	var fd: DefsFactory3.Factory3Def = tool.session.defs.factory3
	var w: FactoryWorks = tool.works()
	var ground: Callable = terrain.height
	var hit: Dictionary = {}
	if w.pads.count() > 0:
		ground = func(x: float, z: float) -> float:
			return FactoryFloors.ground_at(w.pads, terrain.height, x, z)
		hit = BuildPick.ray_cell_ground(ground, org, dir, tool.ray_level_m())
	else:
		hit = BuildPick.ray_cell(terrain, org, dir, tool.ray_level_m())
	var t_ground: float = INF
	if hit["hit"]:
		var point: Vector3 = hit["point"]
		t_ground = org.distance_to(point)
	if _frame % PART_PROBE_FRAMES == 0 or hover_id < 0:
		var ph: Dictionary = BuildPick.ray_part(fd, w.map, ground, org, dir)
		_part_hit = ph if (ph["t"] as float) < t_ground else {"id": -1, "t": INF}
		hover_id = _part_hit["id"]
	var type: String = tool.current_type()
	var def: DefsFactory3.PartDef = fd.part(type)
	var want_part: bool = tool.mode != BuildTool.Mode.PLACE or (def != null and def.is_belt())
	if hover_id >= 0 and want_part:
		var p: FactoryMap.Part = w.map.part(hover_id)
		var at: Vector3 = org + dir * ((_part_hit["t"] as float) + 0.05)
		if p != null:
			var pc: Vector2i = FactoryWorks.cell_at(at.x, at.z)
			tool.set_aim(pc.x, pc.y, p.lvl)
			return
	if hit["hit"]:
		var hx: int = hit["cx"]
		var hz: int = hit["cz"]
		tool.set_aim(hx, hz)
	else:
		tool.clear_aim()


func _part_id_at(cell: Vector2i) -> int:
	var p: FactoryMap.Part = tool.works().map.part_at(cell.x, cell.y, 0)
	return p.id if p != null else -1


# --- Eingabe ---------------------------------------------------------------------------------


func _input(event: InputEvent) -> void:
	if InputMap.has_action("toggle_build") and event.is_action_pressed("toggle_build", false, true):
		if set_active(not active):
			get_viewport().set_input_as_handled()
		return
	if not active or not world.input_enabled:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null:
		_on_key(key)
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		_on_mouse(mb)


func _on_key(ev: InputEventKey) -> void:
	if not ev.pressed or ev.echo:
		return
	var code: Key = ev.keycode if ev.keycode != KEY_NONE else ev.physical_keycode
	var act: BuildKeys.Act = BuildKeys.resolve(code, ev.ctrl_pressed, ev.shift_pressed)
	var handled: bool = true
	match act:
		BuildKeys.Act.GROUP:
			tool.select_group(BuildKeys.group_of(code))
		BuildKeys.Act.ROTATE:
			tool.rotate_part(1)
		BuildKeys.Act.ROTATE_BACK:
			tool.rotate_part(-1)
		BuildKeys.Act.PIPETTE:
			_pipette()
		BuildKeys.Act.DEMOLISH:
			tool.toggle_demolish()
		BuildKeys.Act.UNDO:
			feedback.emit("undo", tool.undo())
		BuildKeys.Act.COPY:
			_copy()
		BuildKeys.Act.PASTE:
			_paste()
		BuildKeys.Act.CARD:
			handled = hover_id >= 0
			if handled:
				card_requested.emit(hover_id)
		BuildKeys.Act.CORNER:
			# Strg allein: beim Ziehen die Ecke wechseln (die Taste wird nicht verbraucht).
			tool.toggle_corner()
			handled = false
		BuildKeys.Act.CANCEL:
			handled = tool.dragging or tool.mode != BuildTool.Mode.PLACE
			tool.cancel()
			tool.mode = BuildTool.Mode.PLACE
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _on_mouse(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if require_captured_mouse and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					return
				_emit_result(tool.press())
			elif tool.dragging:
				_emit_result(tool.release())
			else:
				return
		MOUSE_BUTTON_RIGHT:
			if not mb.pressed:
				return
			if tool.dragging:
				tool.cancel()
			else:
				tool.toggle_demolish()
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not mb.pressed:
				return
			var step: int = 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			tool.wheel(step, mb.ctrl_pressed, mb.shift_pressed)
		_:
			return
	get_viewport().set_input_as_handled()


func _emit_result(res: CommandResult) -> void:
	if res == null:
		return
	var kind: String = "rejected"
	if res.ok:
		kind = (
			"removed"
			if (res.data.get("removed", 0) as int) > 0 and (res.data.get("placed", 0) as int) == 0
			else "placed"
		)
		if tool.preview.kind == BuildPreview.KIND_COPY or res.data.has("slot"):
			kind = "saved"
	elif res.reason == FactoryMap.LOCKED:
		kind = "locked"
	feedback.emit(kind, res)


func _pipette() -> void:
	var p: FactoryMap.Part = tool.works().map.part(hover_id) if hover_id >= 0 else null
	if p == null and tool.has_aim:
		p = tool.works().map.part_at(tool.aim.x, tool.aim.y, tool.aim.z)
	tool.pipette(p)


func _copy() -> void:
	if not tool.begin_copy():
		feedback.emit("locked", tool.last)


func _paste() -> void:
	if not tool.begin_paste():
		feedback.emit("locked" if tool.last.reason == FactoryMap.LOCKED else "rejected", tool.last)
