class_name FactoryView
extends Node3D
## Das Werk in der Welt (M5.7 Holzwirtschaft Teil 3, `docs/HOLZWIRTSCHAFT.md` 4, 9.6): die
## Bauteile des Spielstands mit den Modellen des Werk-Kits, Bänder und Maschinen als MultiMesh je
## Modell (eine Fläche je Material), in der Nähe die nächsten arbeitenden Maschinen als
## animierte Szenen, ab [constant FactoryVisual.FAR_RANGE] die `_far`-Modelle. Dazu Lose auf den
## Bändern, Statusleuchten, Rauch und Fackel, Reststoff-Haufen, Rampen-Lkw, Zaun mit Tor,
## Losgrößen- und Engpass-Schilder. Die Rechnung steht in [FactoryVisual] (Core); diese Klasse
## liest den Spielstand nur ([method sync]) und ist reine Ansicht.
##
## Ein Bauteil erscheint erst, wenn die Rodung seinen Platz erreicht hat (wie die Gebäude des
## Basislagers). Kinder tragen Weltkoordinaten; der Wurzelknoten folgt dem Render-Ursprung.

## Abstand (s) zwischen zwei Auswahlen der animierten Maschinen und Rauchquellen.
const REFRESH_S: float = 0.25
## Jenseits dieser Entfernung (m) ist das Werk ganz ausgeblendet.
const HIDE_RANGE: float = 6000.0
const BEACON_MODEL: String = "factory/status_beacon"
const SIGN_MODEL: String = "yard/rank_sign"
const BOTTLENECK_MODEL: String = "yard/bottleneck_sign"
const FENCE_MODEL: String = "yard/site_fence_4m"
const GATE_MODEL: String = "yard/site_fence_gate"
const PILE_MODEL: String = "yard/residue_pile_%d"
const TRUCK_MODEL: String = "vehicles/logging_truck"
const MAX_SIGNS: int = 8
## Prellböcke an offenen Bandenden (Paket Q, N9), höchstens so viele.
const MAX_STOPS: int = 48
## Halbe Höhe (m) der Bauteile für die Interaktion per Blick.
const PICK_HALF_H: float = 2.0
## Flache oder kleine Teile werfen keinen Schatten (9.6: Schattenpass sparen).
const NO_SHADOW: PackedStringArray = [
	"belt_", "splitter", "merger", "site_fence", "residue_pile", "bottleneck", "status_beacon"
]

static var _beacon_mat: StandardMaterial3D = null

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var defs: Defs = null
## Belegschaft: bekommt die Holzannahmen als Ziel der Holz-Lkw (optional).
var crews: CrewView = null
## Letzter Stand (Layout, Ergebnis des Fluss-Rechners, Gelände, Konzernstatistik-Faktor).
var layout: FactoryLayout = null
var result: FactoryFlow.Result = null
var area: int = 0
var n_stat: float = 1.0
var norm: float = 30.0
## Je Bauteil: von der Rodung frei (sichtbar).
var shown: PackedByteArray = []
## true: Fern-Modelle aktiv; false: Nah-Modelle.
var far_mode: bool = false
## false: nichts bewegt sich (Screenshots).
var running: bool = true

var _key: String = ""
var _clear_radius: float = INF
var _pattern: ClearingPattern = null
var _poses: Array[FactoryVisual.Pose] = []
var _ground: PackedFloat32Array = []
var _near_root: Node3D = null
var _far_root: Node3D = null
var _fx_root: Node3D = null
## Je Bauteil der Schlüssel seines Nah-MultiMesh und der Index darin ("" = keins).
var _slot_key: PackedStringArray = []
var _slot_idx: PackedInt32Array = []
var _slot_xf: Array[Transform3D] = []
var _near_mm: Dictionary[String, MultiMeshInstance3D] = {}
var _lot_mm: Dictionary[String, MultiMeshInstance3D] = {}
var _lot_len: Dictionary[String, float] = {}
## Breite (m) quer zum Band je Los-Modell (Paket Q, N9).
var _lot_wid: Dictionary[String, float] = {}
var _truck_mm: MultiMeshInstance3D = null
var _docks: PackedInt32Array = []
## Je Rampe: Vector2(Parkplatz frei, freie Anfahrt in m) ([method FactoryVisual.dock_lane]).
var _lanes: PackedVector2Array = []
var _walls: PackedFloat32Array = []
## Rampen-Lkw als Wände (Welt-x/z, Paket Q, H8: man lief in sie hinein, die Kamera steckte darin).
var _truck_walls: PackedFloat32Array = []
var _sign: Node3D = null
var _sign_label: Label3D = null
## Animierte Szenen je Bauteil-Index und freie Szenen je Modell.
var _animated: Dictionary[int, Node3D] = {}
var _pool: Dictionary[String, Array] = {}
var _smoke: Array[CPUParticles3D] = []
var _smoke_ramp: Gradient = null
var _flare_ramp: Gradient = null
var _clock: float = 0.0
var _refresh: float = 0.0
var _eye: Vector2 = Vector2.ZERO
var _lots_shown: int = 0


func build(p_defs: Defs, p_origin: WorldOrigin, p_terrain: Terrain) -> void:
	defs = p_defs
	origin = p_origin
	terrain = p_terrain
	name = "Factory"
	_near_root = _child("Near")
	_far_root = _child("Far")
	_fx_root = _child("Effects")
	_far_root.visible = false
	_smoke_ramp = _ramp(Color(0.5, 0.5, 0.53, 0.0), Color(0.86, 0.86, 0.88, 0.0))
	_smoke_ramp.add_point(0.08, Color(0.5, 0.5, 0.53, 0.9))
	_smoke_ramp.add_point(0.55, Color(0.72, 0.72, 0.75, 0.6))
	_flare_ramp = _ramp(Color(1.0, 0.6, 0.15, 0.95), Color(0.9, 0.25, 0.05, 0.0))
	for i: int in FactoryVisual.MAX_SMOKE:
		_smoke.append(_make_smoke(i))
	_place_root()


## Überträgt das Werk aus der Partie [param session]. [param pattern] und [param clear_radius]:
## Rodung (ohne Muster ist alles frei); [param conc]: Konzernstatistik für den Los-Rang.
func sync(
	session: GameSession, pattern: ClearingPattern, clear_radius: float, conc: Concession
) -> void:
	if session == null or session.state == null:
		return
	defs = session.defs
	var state: GameState = session.state
	if defs == null or not Factory.enabled(defs):
		return
	var fl: FactoryLayout = state.factory
	n_stat = conc.factor(state.felled) if conc != null else 1.0
	var key: String = "%d|%d|%d" % [fl.revision, state.refinement_level, fl.entities.size()]
	var new_area: int = Factory.area(defs, state)
	var moved: bool = absf(clear_radius - _clear_radius) > 0.5 or pattern != _pattern
	if key != _key or layout != fl or new_area != area:
		_key = key
		layout = fl
		area = new_area
		norm = Factory.context(defs, state).belt
		result = FactoryFlow.solve(defs.factory, fl, Factory.context(defs, state))
		_pattern = pattern
		_clear_radius = clear_radius
		_rebuild()
	elif moved:
		_pattern = pattern
		_clear_radius = clear_radius
		if _update_shown():
			_rebuild()
	_update_sign()


## Wände ([WallBoxes], Welt-x/z) der sichtbaren Maschinen, Kraftwerke und des Zauns.
func walls() -> PackedFloat32Array:
	if _truck_walls.is_empty():
		return _walls
	var out: PackedFloat32Array = _walls.duplicate()
	out.append_array(_truck_walls)
	return out


## Bauteil (ohne Bänder und Weichen) auf dem Blickstrahl (global, [param dir] normiert) bis
## [param max_t] m: [Bauteil-Typ, Name-Key, Zustand nach [FactoryFlow] (−1 = keiner), Abstand]
## oder [] (Interaktion per Blick, Playtest-Runde 2).
func pick(from: Vector3, dir: Vector3, max_t: float) -> Array:
	var best: Array = []
	if layout == null or defs == null or far_mode or not _near_root.visible:
		return best
	var lf: Vector3 = to_local(from)
	for i: int in layout.entities.size():
		if i < shown.size() and shown[i] == 0:
			continue
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = defs.factory.part(e.type)
		if m == null or FactoryVisual.carries_lots(m):
			continue
		var p: FactoryVisual.Pose = FactoryVisual.pose(m, e)
		var base: Vector3 = Vector3(p.at.x, _y(p.at.x, p.at.y), p.at.y)
		var t: float = Interaction.ray_box(
			lf, dir, base, Vector3(p.half.x, PICK_HALF_H, p.half.y), 0.0
		)
		if t < 0.0 or t > max_t or (not best.is_empty() and t >= (best[3] as float)):
			continue
		var st: int = -1
		if (m.is_machine() or m.is_plant()) and result != null and i < result.status.size():
			st = result.status[i]
		best = [e.type, m.name_key, st, t]
	return best


## Zahl der Bauteile, die gerade zu sehen sind (Tests, Benchmark).
func shown_count() -> int:
	var n: int = 0
	for v: int in shown:
		n += v
	return n


## Kennzahlen für den Benchmark (Dummy-Renderer zählt nichts): Dreiecke und Flächen der
## sichtbaren MultiMeshes und Szenen, Lose, animierte Szenen, Rauchsäulen.
func stats() -> Dictionary:
	var tris: int = 0
	var shadow: int = 0
	var draws: int = 0
	for root: Node3D in [_near_root, _far_root, _fx_root]:
		if not root.visible:
			continue
		for n: Node in root.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi: MultiMeshInstance3D = n as MultiMeshInstance3D
			var mm: MultiMesh = mmi.multimesh
			var count: int = (
				mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			)
			if not mmi.visible or count <= 0 or mm.mesh == null:
				continue
			tris += FactoryMeshes.triangles(mm.mesh) * count
			draws += mm.mesh.get_surface_count()
			if mmi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow += FactoryMeshes.triangles(mm.mesh) * count
		for n: Node in root.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.is_visible_in_tree() and mi.mesh != null:
				tris += FactoryMeshes.triangles(mi.mesh)
				shadow += FactoryMeshes.triangles(mi.mesh)
				draws += mi.mesh.get_surface_count()
	var smoke: int = 0
	for p: CPUParticles3D in _smoke:
		if p.visible:
			smoke += 1
			draws += 1
	return {
		"tris": tris,
		"shadow": shadow,
		"draws": draws,
		"lots": _lots_shown,
		"scenes": _animated.size(),
		"smoke": smoke,
		"entities": shown_count(),
	}


## Holzannahmen (Welt-x/z) der sichtbaren Bauteile.
func intake_points() -> PackedVector2Array:
	if layout == null:
		return PackedVector2Array()
	return FactoryVisual.intake_points(defs.factory, _visible_layout())


func shift_origin(_delta: Vector3) -> void:
	_place_root()


## Lässt die Zeit um [param seconds] weiterlaufen (Screenshots, Benchmark).
func fast_forward(seconds: float) -> void:
	_clock += seconds
	_refresh = REFRESH_S
	_update(0.0)


func _process(delta: float) -> void:
	if layout == null:
		return
	if running:
		_clock += delta
	_update(delta)


func _update(delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		var local: Vector3 = cam.global_position - global_position
		_eye = Vector2(local.x, local.z)
	var rect: Rect2 = FactoryVisual.site_rect(maxi(area, 1))
	var near_pt: Vector2 = Vector2(
		clampf(_eye.x, rect.position.x, rect.end.x), clampf(_eye.y, rect.position.y, rect.end.y)
	)
	var dist: float = _eye.distance_to(near_pt)
	visible = area > 0 and dist < HIDE_RANGE
	# Rampen-Lkw auch unsichtbar weiterrechnen: Sie sind Wände (Kollision, Standortwahl).
	_update_trucks()
	if not visible:
		return
	var want_far: bool = dist > FactoryVisual.FAR_RANGE
	if want_far != far_mode:
		far_mode = want_far
		_near_root.visible = not far_mode
		_far_root.visible = far_mode
		_refresh = REFRESH_S
	_update_lots(dist)
	_refresh += delta
	if _refresh >= REFRESH_S:
		_refresh = 0.0
		_update_animated()
		_update_smoke()


# --- Aufbau ----------------------------------------------------------------------------------


func _rebuild() -> void:
	for root: Node3D in [_near_root, _far_root]:
		for c: Node in root.get_children():
			c.free()
	for c: Node in _fx_root.get_children():
		if not c is CPUParticles3D:
			c.free()
	_near_mm.clear()
	_lot_mm.clear()
	_animated.clear()
	_pool.clear()
	_truck_mm = null
	_truck_walls.clear()
	_sign = null
	_sign_label = null
	var fd: DefsFactory.FactoryDef = defs.factory
	var n: int = layout.entities.size()
	_poses.clear()
	_ground.resize(n)
	for i: int in n:
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		var p: FactoryVisual.Pose = (
			FactoryVisual.pose(m, e) if m != null else FactoryVisual.Pose.new()
		)
		_poses.append(p)
		_ground[i] = _y(p.at.x, p.at.y)
	shown.resize(n)
	_update_shown()
	_slot_key.resize(n)
	_slot_idx.resize(n)
	_slot_xf.resize(n)
	var near: Dictionary[String, Array] = {}
	var far: Dictionary[String, Array] = {}
	var beacons: Array[Transform3D] = []
	var colors: Array[Color] = []
	_docks.clear()
	_lanes.clear()
	for i: int in n:
		_slot_key[i] = ""
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null or shown[i] == 0:
			continue
		var model: String = FactoryVisual.belt_model(m, e)
		var variant: String = ""
		var yaw: float = _poses[i].yaw
		if model.ends_with("belt_curve"):
			variant = "mirror" if e.recipe == "l" else ""
			yaw += -PI * 0.5 if e.recipe == "l" else PI * 0.5
		var moving: bool = m.kind == DefsFactory.KIND_BELT and result.jam[i] == 0
		var scroll: float = FactoryVisual.belt_speed(norm) * 0.5 if moving else 0.0
		var xf: Transform3D = Transform3D(
			Basis(Vector3.UP, yaw), Vector3(_poses[i].at.x, _ground[i], _poses[i].at.y)
		)
		var nk: String = "%s|%s|%.2f" % [model, variant, scroll]
		if not near.has(nk):
			near[nk] = []
		_slot_key[i] = nk
		_slot_idx[i] = near[nk].size()
		_slot_xf[i] = xf
		near[nk].append(xf)
		var fk: String = "%s|%s|0.00" % [model, "far_mirror" if variant == "mirror" else "far"]
		if not far.has(fk):
			far[fk] = []
		far[fk].append(xf)
		if FactoryVisual.has_beacon(m):
			var mesh: ArrayMesh = FactoryMeshes.mesh(model)
			var top: float = mesh.get_aabb().end.y if mesh != null else 3.0
			var off: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.0, top, 0.0)
			beacons.append(Transform3D(Basis.IDENTITY, xf.origin + off))
			colors.append(FactoryVisual.beacon_color(result.status[i]))
		if m.kind == DefsFactory.KIND_SINK:
			_docks.append(i)
			_lanes.append(FactoryVisual.dock_lane(defs.factory, layout, i))
	for k: String in near:
		_near_mm[k] = _static_mm(_near_root, k, near[k])
	for k: String in far:
		_static_mm(_far_root, k, far[k])
	_static_mm(_near_root, BEACON_MODEL + "||0.00", beacons, colors, true)
	_build_extras()
	_walls = FactoryVisual.walls(defs.factory, _visible_layout(), area)
	if crews != null:
		crews.truck_depots = intake_points()
		crews.truck_exits = FactoryVisual.intake_exits(defs.factory, _visible_layout())
		crews.truck_gate = FactoryVisual.gate_point(area)
	_refresh = REFRESH_S


## Zaun, Tor, Schild, Reststoff-Haufen, Engpass-Schilder und das MultiMesh der Rampen-Lkw.
func _build_extras() -> void:
	var fd: DefsFactory.FactoryDef = defs.factory
	var fences: Array[Transform3D] = []
	var gates: Array[Transform3D] = []
	for f: Vector4 in FactoryVisual.fence(
		area, FactoryVisual.fence_openings(fd, _visible_layout())
	):
		if not _is_clear(Vector2(f.x, f.y)):
			continue
		var xf: Transform3D = Transform3D(Basis(Vector3.UP, f.z), Vector3(f.x, _y(f.x, f.y), f.y))
		if f.w > 0.5:
			gates.append(xf)
		else:
			fences.append(xf)
	for root: Node3D in [_near_root, _far_root]:
		_static_mm(root, FENCE_MODEL + "||0.00", fences)
		_static_mm(root, GATE_MODEL + "||0.00", gates)
	var piles: Dictionary[String, Array] = {}
	var signs: Array[Transform3D] = []
	for i: int in layout.entities.size():
		var m: DefsFactory.PartDef = fd.part(layout.entities[i].type)
		if m == null or shown[i] == 0:
			continue
		var size: int = FactoryVisual.pile_size(result.side_spill[i])
		if size > 0 and result.side_good[i] != "raw_gas":
			var at: Vector2 = FactoryVisual.pile_at(m, layout.entities[i])
			var k: String = (PILE_MODEL % size) + "||0.00"
			if not piles.has(k):
				piles[k] = []
			piles[k].append(
				Transform3D(Basis(Vector3.UP, float(i) * 1.7), Vector3(at.x, _y(at.x, at.y), at.y))
			)
	for b: Vector3 in FactoryVisual.bottlenecks(fd, layout, result, MAX_SIGNS):
		if _is_clear(Vector2(b.x, b.y)):
			signs.append(Transform3D(Basis(Vector3.UP, b.z), Vector3(b.x, _y(b.x, b.y), b.y)))
	for k: String in piles:
		_static_mm(_near_root, k, piles[k])
		_static_mm(_far_root, k, piles[k])
	_static_mm(_near_root, BOTTLENECK_MODEL + "||0.00", signs)
	_buffer_stops(FactoryVisual.open_ends(fd, layout, MAX_STOPS, shown))
	var truck: ArrayMesh = FactoryMeshes.mesh(TRUCK_MODEL)
	if truck != null and not _docks.is_empty():
		_truck_mm = _dynamic_mm(_fx_root, "DockTrucks", truck, _docks.size())
	if FactoryMeshes.exists(SIGN_MODEL) and area > 0:
		var sp: Vector3 = FactoryVisual.sign_pose(area)
		if _is_clear(Vector2(sp.x, sp.y)):
			_sign = (load(FactoryMeshes.path_of(SIGN_MODEL)) as PackedScene).instantiate() as Node3D
			_sign.name = "RankSign"
			AssetMeshes.toonify(_sign)
			_sign.position = Vector3(sp.x, _y(sp.x, sp.y), sp.y)
			_sign.rotation.y = sp.z
			_near_root.add_child(_sign)
			var at_n: Vector3 = FactoryMeshes.empties(SIGN_MODEL).get(
				"number", Vector3(0, 1.55, -0.1)
			)
			_sign_label = Label3D.new()
			_sign_label.name = "Number"
			_sign_label.position = at_n + Vector3(0.0, 0.0, -0.02)
			_sign_label.rotation.y = PI
			_sign_label.pixel_size = 0.004
			_sign_label.font_size = 40
			_sign_label.outline_size = 0
			_sign_label.modulate = Color(0.12, 0.14, 0.2)
			_sign_label.width = 380.0
			_sign_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_sign.add_child(_sign_label)
	_update_sign()


func _update_sign() -> void:
	if _sign_label == null:
		return
	var fmt: NumberFormat = NumberFormat.new(TranslationServer.get_locale())
	var text: String = tr("FACTORY_RANK_SIGN") % fmt.compact(roundf(maxf(n_stat, 1.0)))
	if _sign_label.text != text:
		_sign_label.text = text


## Aktualisiert [member shown] nach der Rodung; true, wenn sich etwas geändert hat.
func _update_shown() -> bool:
	var changed: bool = false
	for i: int in shown.size():
		var v: int = 1 if i < _poses.size() and _is_clear(_poses[i].at) else 0
		if shown[i] != v:
			shown[i] = v
			changed = true
	return changed


func _is_clear(w: Vector2) -> bool:
	if _pattern == null or is_inf(_clear_radius):
		return true
	return _pattern.effective_radius(w) < _clear_radius


func _visible_layout() -> FactoryLayout:
	return FactoryVisual.subset(layout, shown)


# --- Bewegung --------------------------------------------------------------------------------


func _update_lots(dist: float) -> void:
	for mmi: MultiMeshInstance3D in _lot_mm.values():
		if mmi != null:
			mmi.multimesh.visible_instance_count = 0
	_lots_shown = 0
	if far_mode or dist > FactoryVisual.LOT_RANGE or result == null:
		return
	var vis: FactoryLayout = layout
	var lots: Array[FactoryVisual.Lot] = FactoryVisual.lots(
		defs.factory,
		vis,
		result,
		norm,
		n_stat,
		_clock,
		_eye,
		FactoryVisual.LOT_RANGE,
		FactoryVisual.MAX_LOTS,
		_lot_len
	)
	var used: Dictionary[String, int] = {}
	for lot: FactoryVisual.Lot in lots:
		if lot.entity < 0 or shown[lot.entity] == 0:
			continue
		var mmi: MultiMeshInstance3D = _lot_mmi(lot.good)
		if mmi == null:
			continue
		var key: String = lot.good
		if (
			lot.at.distance_to(_eye) > FactoryVisual.LOT_DETAIL_RANGE
			and FactoryMeshes.triangles(mmi.multimesh.mesh) > FactoryVisual.LOT_HEAVY_TRIS
		):
			key = lot.good + "#proxy"
			mmi = _lot_mmi(key)
		var k: int = used.get(key, 0)
		var twist: float = FactoryVisual.JAM_TWIST if lot.level > 0 else 0.0
		var s: float = FactoryVisual.lot_scale(
			_lot_len[lot.good], _lot_wid.get(lot.good, 0.0) as float, twist
		)
		var b: Basis = Basis(Vector3.UP, lot.yaw).scaled(Vector3.ONE * s)
		var lift: float = FactoryVisual.BELT_Y + FactoryVisual.STACK_Y * lot.level
		var pos: Vector3 = Vector3(lot.at.x, _ground[lot.entity] + lift, lot.at.y)
		mmi.multimesh.set_instance_transform(k, Transform3D(b, pos))
		used[key] = k + 1
		_lots_shown += 1
	for g: String in used:
		_lot_mm[g].multimesh.visible_instance_count = used[g]


func _lot_mmi(model: String) -> MultiMeshInstance3D:
	if _lot_mm.has(model):
		return _lot_mm[model]
	var proxy: bool = model.ends_with("#proxy")
	var base: String = model.trim_suffix("#proxy")
	var mesh: ArrayMesh = FactoryMeshes.proxy(base) if proxy else FactoryMeshes.mesh(base)
	if mesh == null:
		_lot_mm[model] = null
		return null
	var box: AABB = mesh.get_aabb()
	if not proxy:
		_lot_len[model] = maxf(box.size.z, box.size.x)
		_lot_wid[model] = minf(box.size.x, box.size.z)
	var mmi: MultiMeshInstance3D = _dynamic_mm(
		_fx_root, "Lots_" + model.get_file().replace("#", "_"), mesh, FactoryVisual.MAX_LOTS
	)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lot_mm[model] = mmi
	return mmi


func _update_trucks() -> void:
	if _truck_mm == null:
		return
	var mm: MultiMesh = _truck_mm.multimesh
	var k: int = 0
	var fd: DefsFactory.FactoryDef = defs.factory
	_truck_walls.clear()
	for n: int in _docks.size():
		var i: int = _docks[n]
		var lane: Vector2 = _lanes[n]
		var d: float = FactoryVisual.truck_distance(_clock, result.in_flow[i], i)
		if d < 0.0 or lane.x < 0.5:
			continue
		# Nur so weit heranfahren, wie die Spur frei ist (sonst durch Maschinen hindurch).
		d *= lane.y / FactoryVisual.TRUCK_APPROACH_M
		var e: FactoryLayout.Entity = layout.entities[i]
		var bay: PackedVector2Array = FactoryVisual.dock_bay(fd.part(e.type), e)
		var g: Vector2 = bay[0] + bay[1] * d
		var w: Vector2 = FactoryVisual.to_world(g.x, g.y)
		var yaw: float = atan2(-bay[1].x, bay[1].y)
		WallBoxes.add(
			_truck_walls,
			w.x,
			w.y,
			FactoryVisual.TRUCK_HALF_WIDTH,
			FactoryVisual.TRUCK_HALF_LEN,
			yaw
		)
		mm.set_instance_transform(
			k, Transform3D(Basis(Vector3.UP, yaw), Vector3(w.x, _y(w.x, w.y), w.y))
		)
		k += 1
	mm.visible_instance_count = k


## Die nächsten arbeitenden Maschinen als Szenen mit Animation „work“ (Tempo nach Status);
## ihr MultiMesh-Platz wird solange auf null skaliert.
func _update_animated() -> void:
	var want: Dictionary[int, float] = {}
	if not far_mode:
		var cands: Array[Vector2] = []
		for i: int in layout.entities.size():
			if shown[i] == 0 or _slot_key[i] == "":
				continue
			var m: DefsFactory.PartDef = defs.factory.part(layout.entities[i].type)
			if not (m.is_machine() or m.is_plant() or m.kind == DefsFactory.KIND_SOURCE):
				continue
			var d: float = _poses[i].at.distance_to(_eye)
			if d <= FactoryVisual.ANIM_RANGE and _speed(i, m) > 0.0:
				cands.append(Vector2(d, i))
		cands.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for c: Vector2 in cands.slice(0, FactoryVisual.MAX_ANIMATED):
			var i: int = int(c.y)
			want[i] = _speed(i, defs.factory.part(layout.entities[i].type))
	for i: int in _animated.keys():
		if not want.has(i):
			_release(i)
	for i: int in want:
		var node: Node3D = _animated.get(i, null) as Node3D
		if node == null:
			node = _acquire(i)
		if node == null:
			continue
		var ap: AnimationPlayer = VehicleModels.player_of(node)
		if ap != null:
			ap.speed_scale = want[i] if running else 0.0
			if ap.has_animation("work") and ap.current_animation != "work":
				ap.get_animation("work").loop_mode = Animation.LOOP_LINEAR
				ap.play("work")


func _speed(i: int, m: DefsFactory.PartDef) -> float:
	if m.kind == DefsFactory.KIND_SOURCE:
		return 1.0
	var full: float = 0.0
	var rc: DefsFactory.RecipeDef = defs.factory.recipe(result.recipe[i])
	if rc != null:
		full = rc.rate * rc.out_qty
	elif m.is_plant():
		full = m.mw
	return FactoryVisual.anim_speed(result.status[i], result.rate[i], full, result.phi)


func _acquire(i: int) -> Node3D:
	var key: String = _slot_key[i]
	var model: String = key.get_slice("|", 0)
	if key.get_slice("|", 1) != "" or not FactoryMeshes.exists(model):
		return null
	var free_list: Array = _pool.get(model, [])
	var node: Node3D = null
	if not free_list.is_empty():
		node = free_list.pop_back() as Node3D
	else:
		node = (load(FactoryMeshes.path_of(model)) as PackedScene).instantiate() as Node3D
		AssetMeshes.toonify(node)
		_fx_root.add_child(node)
	node.transform = _slot_xf[i]
	node.visible = true
	_animated[i] = node
	var mmi: MultiMeshInstance3D = _near_mm.get(key, null) as MultiMeshInstance3D
	if mmi != null:
		mmi.multimesh.set_instance_transform(
			_slot_idx[i], Transform3D(Basis().scaled(Vector3.ZERO), _slot_xf[i].origin)
		)
	return node


func _release(i: int) -> void:
	var node: Node3D = _animated[i]
	_animated.erase(i)
	node.visible = false
	var model: String = _slot_key[i].get_slice("|", 0)
	if not _pool.has(model):
		_pool[model] = []
	_pool[model].append(node)
	var mmi: MultiMeshInstance3D = _near_mm.get(_slot_key[i], null) as MultiMeshInstance3D
	if mmi != null:
		mmi.multimesh.set_instance_transform(_slot_idx[i], _slot_xf[i])


## Rauch über laufenden Kraftwerken, Köhleröfen und Papiermühlen, Fackel an der Pyrolyse;
## höchstens [constant FactoryVisual.MAX_SMOKE] Säulen, nächste zuerst, fern nur Großblock/Kohle.
func _update_smoke() -> void:
	var cands: Array[Array] = []
	for i: int in layout.entities.size():
		if shown[i] == 0:
			continue
		var m: DefsFactory.PartDef = defs.factory.part(layout.entities[i].type)
		var flare: bool = result.side_good[i] == "raw_gas" and result.side_spill[i] > 1e-9
		if not flare and not FactoryVisual.smokes(m, result.status[i], result.rate[i]):
			continue
		if far_mode and not FactoryVisual.SMOKE_FAR_MODELS.has(m.model):
			continue
		var d: float = _poses[i].at.distance_to(_eye)
		var emp: Dictionary[String, Vector3] = FactoryMeshes.empties(m.model)
		for k: String in emp:
			var is_smoke: bool = k.begins_with("smoke") or k.begins_with("steam")
			if (is_smoke and not flare) or (flare and k == "fx"):
				cands.append([d, i, emp[k], flare])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	for s: int in _smoke.size():
		var p: CPUParticles3D = _smoke[s]
		if s >= cands.size():
			p.emitting = false
			p.visible = false
			continue
		var c: Array = cands[s]
		var i: int = c[1]
		var local: Vector3 = c[2]
		var flare_on: bool = c[3]
		var xf: Transform3D = _slot_xf[i]
		p.position = xf * local
		p.color_ramp = _flare_ramp if flare_on else _smoke_ramp
		p.lifetime = 0.9 if flare_on else 7.0
		p.initial_velocity_min = 1.0 if flare_on else 1.8
		p.initial_velocity_max = 2.0 if flare_on else 2.8
		p.scale_amount_min = 0.8 if flare_on else 14.0
		p.scale_amount_max = 1.2 if flare_on else 24.0
		p.visible = true
		p.emitting = true
		p.speed_scale = 1.0 if running else 0.0


# --- Hilfen ----------------------------------------------------------------------------------


## Prellböcke an offenen Bandenden (Paket Q, N9: „Förderband endet im Nichts“): zwei Pfosten,
## ein gelb-schwarz gestreifter Querbalken und ein Gummipuffer am Gurtende; ein Draw-Call.
func _buffer_stops(ends: Array[Vector3]) -> void:
	if ends.is_empty():
		return
	var m: ToonMesh = ToonMesh.new()
	var post: Color = Color(0.32, 0.34, 0.4)
	for x: float in [-0.56, 0.56]:
		m.box(Vector3(x, 0.55, 0.12), Vector3(0.1, 1.1, 0.1), post)
	for k: int in 6:
		var col: Color = Color(0.98, 0.78, 0.12) if k % 2 == 0 else Color(0.12, 0.12, 0.14)
		m.box(Vector3(-0.6 + 0.2 * (float(k) + 0.5), 1.02, 0.12), Vector3(0.2, 0.14, 0.12), col)
	m.box(Vector3(0.0, FactoryVisual.BELT_Y + 0.08, 0.06), Vector3(0.8, 0.22, 0.12), post * 0.6)
	var mesh: ArrayMesh = m.commit()
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = ends.size()
	for k: int in ends.size():
		var e: Vector3 = ends[k]
		mm.set_instance_transform(
			k, Transform3D(Basis(Vector3.UP, e.z), Vector3(e.x, _y(e.x, e.y), e.y))
		)
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "BufferStops"
	mmi.multimesh = mm
	mmi.material_override = ToonMesh.material()
	_near_root.add_child(mmi)


func _static_mm(
	root: Node3D, key: String, xforms: Array, colors: Array[Color] = [], unshaded: bool = false
) -> MultiMeshInstance3D:
	if xforms.is_empty():
		return null
	var model: String = key.get_slice("|", 0)
	var variant: String = key.get_slice("|", 1)
	var scroll: float = key.get_slice("|", 2).to_float()
	var mesh: ArrayMesh = FactoryMeshes.mesh(model, variant, scroll)
	if mesh == null and variant.begins_with("far"):
		# Ohne Fern-Variante (Zaun, Haufen): das normale Modell.
		mesh = FactoryMeshes.mesh(model, variant.trim_prefix("far").trim_prefix("_"), 0.0)
	if mesh == null:
		return null
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k: int in xforms.size():
		mm.set_instance_transform(k, xforms[k] as Transform3D)
		if mm.use_colors:
			mm.set_instance_color(k, colors[k])
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = key.replace("/", "_").replace("|", "_").replace(".", "_")
	mmi.multimesh = mm
	for tag: String in NO_SHADOW:
		if model.get_file().begins_with(tag):
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if unshaded:
		mmi.material_override = _beacon_material()
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
	return mmi


func _dynamic_mm(root: Node3D, node_name: String, mesh: Mesh, cap: int) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = maxi(cap, 1)
	mm.visible_instance_count = 0
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var r: Rect2 = FactoryVisual.site_rect(maxi(area, 1)).grow(40.0)
	mmi.custom_aabb = AABB(
		Vector3(r.position.x, -50.0, r.position.y), Vector3(r.size.x, 150.0, r.size.y)
	)
	root.add_child(mmi)
	return mmi


static func _beacon_material() -> StandardMaterial3D:
	if _beacon_mat == null:
		_beacon_mat = StandardMaterial3D.new()
		_beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_beacon_mat.vertex_color_use_as_albedo = true
		_beacon_mat.vertex_color_is_srgb = true
	return _beacon_mat


func _make_smoke(i: int) -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "Smoke%d" % i
	# Paket Q (M4): größere, weiche und ausgefranste Schwaden, die beim Aufsteigen wachsen,
	# sich drehen und auflösen (vorher kleine runde Tupfen in einer Reihe).
	p.amount = 30
	p.lifetime = 7.0
	p.emitting = false
	p.visible = false
	p.direction = Vector3.UP
	p.spread = 12.0
	p.gravity = Vector3(0.6, 0.35, 0.0)
	p.initial_velocity_min = 1.6
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 14.0
	p.scale_amount_max = 24.0
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.3))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.angle_min = -180.0
	p.angle_max = 180.0
	p.angular_velocity_min = -12.0
	p.angular_velocity_max = 12.0
	p.damping_min = 0.1
	p.damping_max = 0.25
	# Beim Einschalten gleich eine ganze Säule (Screenshots, Ankunft am Werk).
	p.preprocess = 6.0
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = FireFx.puff_texture()
	quad.material = mat
	p.mesh = quad
	p.color_ramp = _smoke_ramp
	_fx_root.add_child(p)
	return p


static func _ramp(a: Color, b: Color) -> Gradient:
	var g: Gradient = Gradient.new()
	g.set_color(0, a)
	g.set_color(1, b)
	return g


func _child(node_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = node_name
	add_child(n)
	return n


func _place_root() -> void:
	position = origin.to_local(0.0, 0.0, 0.0)


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0
