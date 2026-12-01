extends GutTest
## Begehbare Gebäude (Playtest-Runde 2, Paket W1): Wände mit Höhe, begehbare Flächen, Rampen,
## Stufen und Decken ([WallBoxes]), Bewegung darauf ([PlayerMotion]) und die Gebäude des
## Interior-Kits ([InteriorLayout]): ins Haus gehen, den Wachturm hinaufsteigen.

const DT: float = 1.0 / 60.0


## Ebener Boden auf Höhe [member h] (Gebäudefuß über null).
class Level:
	extends PlayerMotion.Ground
	var h: float = 0.0

	func _init(p_h: float) -> void:
		h = p_h

	func height(_x: float, _z: float) -> float:
		return h


func _intent(move: Vector2 = Vector2.ZERO, jump: bool = false) -> PlayerMotion.Intent:
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = move
	it.jump = jump
	return it


## Läuft geradewegs auf (x, z) zu, bis höchstens [param max_frames] Bilder; true, wenn angekommen.
func _walk_to(
	m: PlayerMotion,
	target: Vector2,
	walls: PackedFloat32Array,
	floors: PackedFloat32Array,
	max_frames: int = 600
) -> bool:
	for _i: int in max_frames:
		var d: Vector2 = target - Vector2(m.pos.x, m.pos.z)
		if d.length() < 0.12:
			return true
		var it: PlayerMotion.Intent = _intent(Vector2(0.0, 1.0))
		it.yaw = atan2(-d.x, -d.y)
		m.step(it, DT, PackedVector3Array(), walls, floors)
	return false


func _stand(m: PlayerMotion, walls: PackedFloat32Array, floors: PackedFloat32Array) -> void:
	for _i: int in 30:
		m.step(_intent(), DT, PackedVector3Array(), walls, floors)


# --- WallBoxes: Höhe, Flächen, Decken ------------------------------------------------------


func test_walls_carry_height_and_old_walls_are_unbounded() -> void:
	var w: PackedFloat32Array = []
	WallBoxes.add(w, 0.0, 0.0, 1.0, 1.0, 0.0)
	WallBoxes.add(w, 5.0, 0.0, 1.0, 1.0, 0.0, 2.0, 3.0)
	assert_eq(w.size(), 2 * WallBoxes.STRIDE)
	assert_false(WallBoxes.is_bounded(w, 0), "Grundriss ohne Höhe")
	assert_true(WallBoxes.overlaps_y(w, 0, 100.0, 101.0), "ohne Höhe überall")
	assert_true(WallBoxes.is_bounded(w, 1))
	assert_true(WallBoxes.overlaps_y(w, 1, 1.5, 2.5))
	assert_false(WallBoxes.overlaps_y(w, 1, 0.0, 2.0), "Berührung zählt nicht")
	assert_eq(WallBoxes.count(WallBoxes.near(w, Vector2(5.0, 0.0), 0.5)), 1)
	var sh: PackedFloat32Array = WallBoxes.shifted(w, WallBoxes.STRIDE, -5.0, 1.0)
	assert_eq(Vector2(sh[WallBoxes.STRIDE], sh[WallBoxes.STRIDE + 1]), Vector2(0.0, 1.0))
	assert_eq(w[WallBoxes.STRIDE], 5.0, "Original unverändert")


func test_floor_support_ramp_and_step_limit() -> void:
	var f: PackedFloat32Array = []
	WallBoxes.add_floor(f, 0.0, 0.0, 1.0, 1.0, 0.0, 0.25, 0.0)
	# Rampe 4 m lang in −z, von 0 auf 2 m (Steigung je Meter lokal z: −0,5).
	WallBoxes.add_ramp(f, 0.0, -4.0, 0.5, 2.0, 0.0, 1.0, 0.0, -0.5, 0.0)
	assert_eq(WallBoxes.floor_count(f), 2)
	assert_almost_eq(WallBoxes.support(f, Vector2(0.2, 0.2), 0.2, 0.3), 0.25, 1e-5)
	assert_eq(WallBoxes.support(f, Vector2(0.2, 0.2), 0.2, 0.2), -INF, "zu hoch für die Stufe")
	assert_almost_eq(WallBoxes.support(f, Vector2(1.15, 0.0), 0.2, 0.3), 0.25, 1e-5, "Fußrand")
	assert_eq(WallBoxes.support(f, Vector2(1.3, 0.0), 0.2, 0.3), -INF)
	assert_almost_eq(WallBoxes.floor_top(f, 1, Vector2(0.0, -2.0)), 0.0, 1e-5, "Rampenfuß")
	assert_almost_eq(WallBoxes.floor_top(f, 1, Vector2(0.0, -6.0)), 2.0, 1e-5, "Rampenkopf")
	assert_almost_eq(WallBoxes.floor_top(f, 1, Vector2(0.0, -9.0)), 2.0, 1e-5, "geklemmt")


func test_floor_blocks_like_wall_and_slab_is_ceiling() -> void:
	var f: PackedFloat32Array = []
	WallBoxes.add_floor(f, 0.0, 0.0, 1.0, 1.0, 0.0, 0.6, 0.0)
	WallBoxes.add_floor(f, 10.0, 0.0, 1.0, 1.0, 0.0, 3.0, 0.0, 0.25)
	var p: Vector2 = Vector2(1.2, 0.0)
	assert_ne(WallBoxes.floor_push(f, 0, p, 0.32, 0.3, 1.85), Vector2.ZERO, "Sockel 0,6 m = Wand")
	assert_eq(WallBoxes.floor_push(f, 0, p, 0.32, 0.65, 2.2), Vector2.ZERO, "von oben frei")
	assert_almost_eq(WallBoxes.floor_bottom(f, 1, Vector2(10.0, 0.0)), 2.75, 1e-5)
	assert_eq(WallBoxes.floor_push(f, 1, Vector2(11.2, 0.0), 0.32, 0.3, 1.85), Vector2.ZERO)
	var w: PackedFloat32Array = []
	WallBoxes.add(w, 20.0, 0.0, 2.0, 2.0, 0.0, 2.4, 2.7)
	assert_almost_eq(WallBoxes.ceiling(w, f, Vector2(10.0, 0.0), 0.3, 0.3), 2.75, 1e-5)
	assert_almost_eq(WallBoxes.ceiling(w, f, Vector2(20.0, 0.0), 0.3, 0.3), 2.4, 1e-5)
	assert_eq(WallBoxes.ceiling(w, f, Vector2(40.0, 0.0), 0.3, 0.3), INF)


# --- PlayerMotion: Stufen, Rampen, Decke, Höhe der Wände ---------------------------------


func test_player_climbs_low_steps_but_not_high_edges() -> void:
	var f: PackedFloat32Array = []
	# Zwei Stufen je 0,25 m vor dem Spieler (−z), dahinter eine 0,45-m-Kante.
	WallBoxes.add_floor(f, 0.0, -2.0, 1.0, 0.5, 0.0, 0.25, 0.0)
	WallBoxes.add_floor(f, 0.0, -3.0, 1.0, 0.5, 0.0, 0.5, 0.0)
	WallBoxes.add_floor(f, 0.0, -5.0, 1.0, 1.5, 0.0, 0.95, 0.0)
	var m: PlayerMotion = PlayerMotion.new()
	_walk_to(m, Vector2(0.0, -3.0), PackedFloat32Array(), f)
	assert_almost_eq(m.pos.y, 0.5, 1e-4, "zwei Stufen hinauf")
	assert_true(m.on_floor_surface)
	_walk_to(m, Vector2(0.0, -5.0), PackedFloat32Array(), f, 120)
	assert_almost_eq(m.pos.y, 0.5, 1e-4, "0,45-m-Kante blockiert")
	assert_gt(m.pos.z, -3.6, "steht vor der Kante")
	# Hinab: die Stufen ohne Abheben (kein Sprung, kein Fall).
	var airborne: int = 0
	for _i: int in 90:
		var it: PlayerMotion.Intent = _intent(Vector2(0.0, -1.0))
		m.step(it, DT, PackedVector3Array(), PackedFloat32Array(), f)
		if not m.on_ground:
			airborne += 1
	assert_eq(airborne, 0, "Stufen hinab bleibt am Boden")
	assert_almost_eq(m.pos.y, 0.0, 1e-4)
	assert_false(m.on_floor_surface)


func test_player_walks_up_a_steep_ramp() -> void:
	var f: PackedFloat32Array = []
	# 42°-Treppenlauf wie am Wachturm: 2,6 m Lauf, 2,3 m Höhe.
	WallBoxes.add_ramp(f, 0.0, -2.3, 0.5, 1.3, 0.0, 1.15, 0.0, -2.3 / 2.6, 0.0)
	WallBoxes.add_floor(f, 0.0, -4.1, 1.0, 0.5, 0.0, 2.3, 0.0)
	var m: PlayerMotion = PlayerMotion.new()
	assert_true(_walk_to(m, Vector2(0.0, -4.1), PackedFloat32Array(), f), "oben angekommen")
	assert_almost_eq(m.pos.y, 2.3, 1e-4)
	assert_true(_walk_to(m, Vector2(0.0, 0.5), PackedFloat32Array(), f), "wieder unten")
	assert_almost_eq(m.pos.y, 0.0, 1e-4)


func test_ceiling_stops_jump_and_high_walls_do_not_block() -> void:
	var w: PackedFloat32Array = []
	# Decke auf 2,4 m über dem Spieler; ein Balken auf 2,5–3 m quer im Weg; eine Bodenleiste
	# 0–0,2 m (unter Stufenhöhe).
	WallBoxes.add(w, 0.0, 0.0, 3.0, 3.0, 0.0, 2.4, 2.7)
	WallBoxes.add(w, 0.0, -5.0, 3.0, 0.1, 0.0, 2.5, 3.0)
	WallBoxes.add(w, 0.0, -7.0, 3.0, 0.1, 0.0, 0.0, 0.2)
	var m: PlayerMotion = PlayerMotion.new()
	var top: float = 0.0
	m.step(_intent(Vector2.ZERO, true), DT, PackedVector3Array(), w)
	for _i: int in 90:
		m.step(_intent(), DT, PackedVector3Array(), w)
		top = maxf(top, m.pos.y)
	assert_almost_eq(top, 2.4 - PlayerMotion.BODY_HEIGHT, 0.02, "Kopf an der Decke")
	assert_true(m.on_ground)
	m.pos = Vector3(0.0, 0.0, -4.0)
	assert_true(
		_walk_to(m, Vector2(0.0, -8.0), w, PackedFloat32Array()), "unter Balken, über Leiste"
	)
	# Eine Wand im Kopfbereich blockiert.
	var w2: PackedFloat32Array = []
	WallBoxes.add(w2, 0.0, -2.0, 3.0, 0.1, 0.0, 0.0, 2.5)
	var m2: PlayerMotion = PlayerMotion.new()
	assert_false(_walk_to(m2, Vector2(0.0, -4.0), w2, PackedFloat32Array(), 120))
	assert_gt(m2.pos.z, -1.6, "steht vor der Wand")


func test_door_gap_is_passable_for_interior_walls() -> void:
	# Tür 1,1 m breit in einer Wand mit Höhe: passt (Innenabstand), mit dem Maschinen-Abstand
	# (Wand ohne Höhe) nicht.
	var w: PackedFloat32Array = []
	WallBoxes.add(w, -2.55, -2.0, 2.0, 0.1, 0.0, 0.0, 3.0)
	WallBoxes.add(w, 2.55, -2.0, 2.0, 0.1, 0.0, 0.0, 3.0)
	var m: PlayerMotion = PlayerMotion.new()
	assert_true(_walk_to(m, Vector2(0.0, -4.0), w, PackedFloat32Array()), "durch die Tür")
	var w_old: PackedFloat32Array = []
	WallBoxes.add(w_old, -2.55, -2.0, 2.0, 0.1, 0.0)
	WallBoxes.add(w_old, 2.55, -2.0, 2.0, 0.1, 0.0)
	var m2: PlayerMotion = PlayerMotion.new()
	assert_false(_walk_to(m2, Vector2(0.0, -4.0), w_old, PackedFloat32Array(), 200))


# --- InteriorLayout: Manifest, Gebäude, Turm ---------------------------------------------


func test_manifest_has_all_walkable_models() -> void:
	var lay: InteriorLayout = InteriorLayout.shared()
	for n: String in [
		"site_office_open",
		"garage_hangar_open",
		"fuel_station_open",
		"log_yard_open",
		"watchtower_climb",
		"town_admin_open",
		"town_canteen_open",
		"town_gas_station_open",
		"town_trader_open",
		"town_worker_house_a_open",
		"town_worker_house_b_open",
		"town_water_tower_open",
	]:
		assert_true(lay.has(n), n)
		var m: InteriorLayout.Model = lay.model(n)
		assert_gt(m.cols.size(), 0, "%s: Quader" % n)
		assert_gt(m.walks.size(), 0, "%s: begehbar" % n)
		assert_true(ResourceLoader.exists("res://assets/models/interiors/" + m.file), m.file)
		assert_true(ResourceLoader.exists("res://assets/models/interiors/" + m.far_file))
		if n != "watchtower_climb":
			assert_gt(m.door_width, 1.0, "%s: Tür" % n)
			assert_gt(m.lights.size(), 0, "%s: Lampen" % n)
	var tower: InteriorLayout.Model = lay.model("watchtower_climb")
	assert_false(tower.walk_names.has("col_ramp_f1_01"), "Einzelstufen durch Rampen ersetzt")
	assert_true(tower.col_names.has("col_stair_divider"), "Geländer zwischen den Läufen")
	assert_false(lay.model("garage_hangar_open").col_names.has("col_gate"), "Tor offen")


func test_place_is_deterministic_and_rotated() -> void:
	var lay: InteriorLayout = InteriorLayout.shared()
	var w1: PackedFloat32Array = []
	var f1: PackedFloat32Array = []
	var w2: PackedFloat32Array = []
	var f2: PackedFloat32Array = []
	assert_true(lay.place("site_office_open", 10.0, 2.0, -5.0, 0.7, w1, f1))
	assert_true(lay.place("site_office_open", 10.0, 2.0, -5.0, 0.7, w2, f2))
	assert_eq(w1, w2)
	assert_eq(f1, f2)
	assert_false(lay.place("gibt_es_nicht", 0.0, 0.0, 0.0, 0.0, w1, f1))
	# Der Boden liegt um die Fußhöhe versetzt und dreht mit dem Gebäude.
	var inside: Vector3 = lay.point("site_office_open", "spawn_inside", 10.0, 2.0, -5.0, 0.7)
	assert_almost_eq(
		WallBoxes.support(f1, Vector2(inside.x, inside.z), 0.2, 3.0), 2.34, 1e-4, "Boden 0,34 m"
	)
	var fp: PackedFloat32Array = lay.footprint("site_office_open", 10.0, -5.0, 0.7)
	assert_true(WallBoxes.hits(fp, Vector2(inside.x, inside.z), 0.0), "Grundriss umfasst innen")


func test_player_enters_worker_house_through_door() -> void:
	var lay: InteriorLayout = InteriorLayout.shared()
	var w: PackedFloat32Array = []
	var f: PackedFloat32Array = []
	var yaw: float = 0.4
	lay.place("town_worker_house_a_open", 30.0, 1.0, 20.0, yaw, w, f)
	var m: InteriorLayout.Model = lay.model("town_worker_house_a_open")
	var outside: Vector2 = InteriorLayout.to_world(
		Vector2(m.door.x, m.door.z - 2.5), Vector2(30.0, 20.0), yaw
	)
	var door_in: Vector2 = InteriorLayout.to_world(
		Vector2(m.door.x, m.door.z + 1.0), Vector2(30.0, 20.0), yaw
	)
	var room: Vector2 = InteriorLayout.to_world(Vector2(0.0, 0.0), Vector2(30.0, 20.0), yaw)
	var pm: PlayerMotion = PlayerMotion.new()
	pm.ground = Level.new(1.0)
	pm.pos = Vector3(outside.x, 1.0, outside.y)
	assert_true(_walk_to(pm, door_in, w, f), "durch die Tür")
	assert_true(_walk_to(pm, room, w, f), "in den Raum")
	_stand(pm, w, f)
	assert_almost_eq(pm.pos.y, 1.0 + m.floor_y, 1e-4, "auf dem Hausboden")
	# Durch die Rückwand kommt man nicht hinaus.
	var back: Vector2 = InteriorLayout.to_world(Vector2(0.0, 8.0), Vector2(30.0, 20.0), yaw)
	assert_false(_walk_to(pm, back, w, f, 200), "Rückwand hält")
	assert_true(
		WallBoxes.hits(lay.footprint("town_worker_house_a_open", 30.0, 20.0, yaw), room, 0.0)
	)


func test_player_climbs_watchtower_to_platform() -> void:
	var lay: InteriorLayout = InteriorLayout.shared()
	var w: PackedFloat32Array = []
	var f: PackedFloat32Array = []
	var at: Vector2 = Vector2(14.0, -26.0)
	var yaw: float = deg_to_rad(20.0)
	lay.place("watchtower_climb", at.x, 3.0, at.y, yaw, w, f)
	# Weg in Modell-Achsen: vom Treppenfuß die vier Läufe hinauf, über den Steg zur Plattform.
	var path: Array[Vector2] = [
		Vector2(-0.525, -2.7),
		Vector2(-0.525, -6.3),
		Vector2(0.525, -6.3),
		Vector2(0.525, -2.7),
		Vector2(-0.525, -2.7),
		Vector2(-0.525, -6.3),
		Vector2(0.525, -6.3),
		Vector2(0.525, -2.7),
		Vector2(0.0, -2.7),
		Vector2(0.0, 0.0),
	]
	var heights: PackedFloat32Array = [
		0.0, 2.315, 2.315, 4.63, 4.63, 6.945, 6.945, 9.26, 9.26, 9.26
	]
	var m: PlayerMotion = PlayerMotion.new()
	m.ground = Level.new(3.0)
	var start: Vector2 = InteriorLayout.to_world(Vector2(-3.0, -2.7), at, yaw)
	m.pos = Vector3(start.x, 3.0, start.y)
	for k: int in path.size():
		var t: Vector2 = InteriorLayout.to_world(path[k], at, yaw)
		assert_true(_walk_to(m, t, w, f), "Wegpunkt %d erreicht" % k)
		assert_almost_eq(m.pos.y, 3.0 + heights[k], 0.02, "Höhe am Wegpunkt %d" % k)
	var top: Vector3 = lay.point("watchtower_climb", "top_spawn", at.x, 3.0, at.y, yaw)
	assert_almost_eq(m.pos.y, top.y, 0.02, "oben auf der Plattform")
	# Das Geländer hält: geradeaus nach hinten und zur Seite fällt man nicht hinunter.
	for dir: Vector2 in [Vector2(0.0, 4.0), Vector2(4.0, 0.0), Vector2(-4.0, 0.5)]:
		_walk_to(m, InteriorLayout.to_world(dir, at, yaw), w, f, 150)
		_stand(m, w, f)
		assert_almost_eq(m.pos.y, top.y, 0.02, "Geländer hält (%s)" % dir)
		_walk_to(m, Vector2(top.x, top.z), w, f, 200)
	# Springen auf der Plattform landet wieder auf ihr.
	m.step(_intent(Vector2.ZERO, true), DT, PackedVector3Array(), w, f)
	_stand(m, w, f)
	_stand(m, w, f)
	assert_almost_eq(m.pos.y, top.y, 0.02, "Sprung landet auf der Plattform")
	# Und wieder hinunter (Weg rückwärts).
	for k: int in range(path.size() - 1, -1, -1):
		assert_true(_walk_to(m, InteriorLayout.to_world(path[k], at, yaw), w, f), "zurück %d" % k)
	assert_almost_eq(m.pos.y, 3.0, 0.02, "wieder unten")


## Sprint mit Sprung auf jedem Treppenlauf des Wachturms: Der Spieler versinkt nicht in der
## Rampe und wird nicht seitlich aus dem Treppenturm geschoben (Review-Fund Paket W).
func test_sprint_jump_on_watchtower_stairs_stays_on_flight() -> void:
	var lay: InteriorLayout = InteriorLayout.shared()
	var w: PackedFloat32Array = []
	var f: PackedFloat32Array = []
	var at: Vector2 = Vector2(0.0, 0.0)
	lay.place("watchtower_climb", at.x, 0.0, at.y, 0.0, w, f)
	# Läufe in Modell-Achsen: Fuß, Kopf, Höhe unten und oben.
	var flights: Array[Array] = [
		[Vector2(-0.525, -2.7), Vector2(-0.525, -6.3), 0.0, 2.315],
		[Vector2(0.525, -6.3), Vector2(0.525, -2.7), 2.315, 4.63],
		[Vector2(-0.525, -2.7), Vector2(-0.525, -6.3), 4.63, 6.945],
		[Vector2(0.525, -6.3), Vector2(0.525, -2.7), 6.945, 9.26],
	]
	for fl: Array in flights:
		var a: Vector2 = fl[0]
		var b: Vector2 = fl[1]
		var y0: float = fl[2]
		var y1: float = fl[3]
		for jump_frame: int in [0, 3, 6, 9, 12, 15, 18, 21]:
			var m: PlayerMotion = PlayerMotion.new()
			m.pos = Vector3(a.x, y0, a.y)
			_stand(m, w, f)
			var worst_sink: float = 0.0
			var max_dx: float = 0.0
			var low: float = INF
			for k: int in 90:
				var d: Vector2 = b - Vector2(m.pos.x, m.pos.z)
				var it: PlayerMotion.Intent = _intent(Vector2(0.0, 1.0), k == jump_frame)
				it.sprint = true
				it.yaw = atan2(-d.x, -d.y) if d.length() > 0.15 else PI
				if d.length() <= 0.15:
					it.move = Vector2.ZERO
				m.step(it, DT, PackedVector3Array(), w, f)
				var p: Vector2 = Vector2(m.pos.x, m.pos.z)
				var top: float = WallBoxes.support(f, p, PlayerMotion.FOOT_RADIUS, m.pos.y + 0.6)
				worst_sink = maxf(worst_sink, top - m.pos.y)
				max_dx = maxf(max_dx, absf(m.pos.x - a.x))
				low = minf(low, m.pos.y)
			var tag: String = "Lauf %.2f→%.2f, Sprung bei Bild %d" % [y0, y1, jump_frame]
			assert_lt(worst_sink, 0.05, "%s: versinkt nicht" % tag)
			assert_lt(max_dx, 0.3, "%s: bleibt im Lauf" % tag)
			assert_gt(low, y0 - 0.05, "%s: fällt nicht hinunter" % tag)
			assert_almost_eq(m.pos.y, y1, 0.02, "%s: oben angekommen" % tag)


func test_helpers_round_trip_inner_box_and_own_manifest() -> void:
	var at: Vector2 = Vector2(5.0, -3.0)
	var w: Vector2 = InteriorLayout.to_world(Vector2(1.5, -2.0), at, 0.9)
	assert_almost_eq(InteriorLayout.to_model(w, at, 0.9).distance_to(Vector2(1.5, -2.0)), 0.0, 1e-5)
	var lay: InteriorLayout = InteriorLayout.shared()
	var box: AABB = lay.inner_box("town_admin_open")
	assert_true(box.has_volume(), "Innenraum der Verwaltung")
	assert_almost_eq(box.end.y, lay.model("town_admin_open").ceiling_y + 0.05, 1e-4)
	assert_false(lay.inner_box("watchtower_climb").has_volume(), "Turm ohne Decke")
	# Eigenes Manifest: ein Quader, eine Rampe (rise_dir bergauf, z0 oben wie am Wachturm).
	var own: InteriorLayout = InteriorLayout.new()
	(
		own
		. load_manifest(
			{
				"models":
				{
					"probe":
					{
						"col":
						[{"name": "col_a", "center": [0, 1, 0], "half": [1, 1, 1], "yaw": 0}],
						"walk":
						[
							{
								"name": "ramp_x",
								"center": [0, 0, -3],
								"half": [0.5, 1],
								"yaw": 0,
								"z0": 2,
								"z1": 0,
								"rise_dir": [0, 1]
							}
						],
						"min_xyz": [-1, -4, 0],
						"max_xyz": [1, 1, 2],
					}
				}
			}
		)
	)
	var walls: PackedFloat32Array = []
	var floors: PackedFloat32Array = []
	assert_true(own.place("probe", 0.0, 0.0, 0.0, 0.0, walls, floors))
	assert_eq(WallBoxes.count(walls), 1)
	assert_almost_eq(walls[6], 0.0, 1e-5, "Unterkante")
	assert_almost_eq(WallBoxes.floor_top(floors, 0, Vector2(0.0, -2.0)), 2.0, 1e-5, "oben bei +z")
	assert_almost_eq(WallBoxes.floor_top(floors, 0, Vector2(0.0, -4.0)), 0.0, 1e-5, "unten bei −z")
	assert_eq(WallBoxes.floor_count(WallBoxes.near_floors(floors, Vector2(50.0, 0.0), 1.0)), 0)
	assert_almost_eq(WallBoxes.floor_distance(floors, 0, Vector2(1.5, -3.0)), 1.0, 1e-5)
	var fp: PackedFloat32Array = own.footprint("probe", 0.0, 0.0, 0.0)
	assert_almost_eq(fp[1], 1.5, 1e-5, "Grundriss-Mitte z (Blender-y gespiegelt)")


## Paket W3: Über der Turm-Plattform (9,26 m) ist Kopffreiheit – die Dach-Unterseite des Kits
## hing bis 1,14 m herab, der Blick vom Turm zeigte nur das rote Dach.
func test_watchtower_roof_leaves_head_room() -> void:
	var root: Node3D = BuildingMesh.instantiate(
		"res://assets/models/interiors/watchtower_climb.glb"
	)
	assert_not_null(root)
	var near: MeshInstance3D = root.get_node("Near") as MeshInstance3D
	var low: float = INF
	for s: int in near.mesh.get_surface_count():
		var v: PackedVector3Array = near.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for p: Vector3 in v:
			if Vector2(p.x, p.z).length() < 1.2 and p.y > 9.6:
				low = minf(low, p.y)
	assert_gt(low, 9.26 + 1.8, "Augen (1,7 m) unter dem Dach")
	root.free()
