extends GutTest
## Maschinen-Statisten (M5 Teil B, src/core/machine_extras.gd): Anzahl je Bestand und Stufe,
## Diorama-Überhöhung, deterministische Plätze auf dem Rodungsmuster.

const TARGET: float = 3.9e11

var pattern: ClearingPattern


func before_all() -> void:
	pattern = ClearingPattern.shared(ForestRenderer.LAYOUT_SEED, TARGET)


func _kind(placement: MachineExtras.Placement, roles: int = 1) -> MachineExtras.Kind:
	var k: MachineExtras.Kind = MachineExtras.Kind.new()
	k.id = "test_%d" % placement
	k.producer = "p3"
	for i: int in roles:
		k.roles.append("role_%d" % i)
	k.stage_min = 1
	k.stage_max = 5
	k.per_doubling = 1.5
	k.cap = 10
	k.placement = placement
	k.size_m = 5.0
	k.hover = 3.0
	return k


func test_count_grows_with_stock_and_is_capped() -> void:
	var k: MachineExtras.Kind = _kind(MachineExtras.Placement.FRONT)
	assert_eq(MachineExtras.count(k, 0.0, 2), 0, "ohne Bestand keine Statisten")
	assert_eq(MachineExtras.count(k, 0.4, 2), 0, "unter einer Einheit nichts")
	assert_eq(MachineExtras.count(k, 1.0, 2), 2, "1 Einheit: 1,5 · log2(2) ≈ 2")
	var last: int = 0
	for owned: float in [1.0, 2.0, 5.0, 10.0, 25.0, 100.0, 1000.0, 1e6]:
		var n: int = MachineExtras.count(k, owned, 2)
		assert_gte(n, last, "monoton bei %s" % owned)
		assert_between(n, 1, k.cap)
		last = n
	assert_eq(MachineExtras.count(k, 1e9, 2), k.cap, "Höchstzahl")
	k.per_doubling = 0.1
	assert_eq(MachineExtras.count(k, 1.0, 2), 1, "ab der ersten Einheit mindestens 1")
	assert_eq(MachineExtras.count(null, 10.0, 2), 0)


func test_count_only_in_its_stages() -> void:
	var k: MachineExtras.Kind = _kind(MachineExtras.Placement.FRONT)
	assert_eq(MachineExtras.count(k, 50.0, 0), 0, "vor stage_min")
	assert_gt(MachineExtras.count(k, 50.0, 1), 0)
	assert_gt(MachineExtras.count(k, 50.0, 5), 0)
	assert_eq(MachineExtras.count(k, 50.0, 6), 0, "nach stage_max")


func test_owned_units_and_counts_from_state() -> void:
	var defs: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(defs)
	st.bought["p3"] = 12
	st.bought["p7"] = 4
	st.produced["p7"] = 9.7
	assert_eq(MachineExtras.owned_units(st, "p3"), 12.0)
	assert_eq(MachineExtras.owned_units(st, "p7"), 13.0, "gekauft + erzeugt (abgerundet)")
	assert_eq(MachineExtras.owned_units(st, "p9"), 0.0)
	assert_eq(MachineExtras.owned_units(null, "p3"), 0.0)
	var kinds: Array[MachineExtras.Kind] = [
		_kind(MachineExtras.Placement.FRONT), _kind(MachineExtras.Placement.ROAD)
	]
	kinds[1].producer = "p9"
	var c: PackedInt32Array = MachineExtras.counts(kinds, st, 2)
	assert_eq(c.size(), 2)
	assert_eq(c[0], MachineExtras.count(kinds[0], 12.0, 2))
	assert_eq(c[1], 0, "kein P9 gekauft")


func test_stage_scale_grows_with_height() -> void:
	assert_eq(MachineExtras.stage_scale(0), 1.0, "zu Fuß in Originalgröße")
	for s: int in range(1, 9):
		assert_gt(MachineExtras.stage_scale(s), MachineExtras.stage_scale(s - 1))
	assert_eq(MachineExtras.stage_scale(-3), MachineExtras.stage_scale(0))
	assert_eq(MachineExtras.stage_scale(99), MachineExtras.stage_scale(8))
	# Im Bild etwa gleich groß: Überhöhung wächst ungefähr wie die Augenhöhe der Standorte.
	var heights: Array[float] = []
	for vp: VantagePoint in VantagePoint.all():
		heights.append(vp.eye_height)
	for s: int in range(3, 9):
		var ratio: float = MachineExtras.stage_scale(s) / heights[s]
		assert_between(ratio, 0.005, 0.1, "Stufe %d" % (s + 1))


func test_front_point_has_requested_effective_radius() -> void:
	for theta: float in [0.0, 1.0, 2.5, -2.0]:
		for r_eff: float in [50.0, 2000.0, 2.0e5]:
			var p: Vector2 = MachineExtras.front_point(pattern, theta, r_eff)
			assert_almost_eq(pattern.effective_radius(p), r_eff, r_eff * 0.02)
			assert_almost_eq(atan2(p.y, p.x), theta, 1e-6)


func test_place_front_and_road_on_cleared_ground() -> void:
	for felled: float in [6000.0, 7.0e4, 8.5e5, 1.0e7]:
		var rho: float = pattern.clear_radius(felled)
		for pl: MachineExtras.Placement in [
			MachineExtras.Placement.FRONT,
			MachineExtras.Placement.ROAD,
			MachineExtras.Placement.BASE
		]:
			var spots: Array[MachineExtras.Spot] = MachineExtras.place(
				_kind(pl), 0, 8, 3, pattern, rho
			)
			assert_eq(spots.size(), 8, "alle Plätze im Umriss")
			for s: MachineExtras.Spot in spots:
				assert_true(pattern.is_cleared(s.pos, felled), "%d bei %s: gerodet" % [pl, felled])
				assert_eq(s.lift, 0.0, "steht am Boden")
				assert_almost_eq(
					s.scale, MachineExtras.stage_scale(3), MachineExtras.stage_scale(3) * 0.11
				)


func test_place_air_hovers_and_fire_burns_in_the_forest() -> void:
	var felled: float = 1.0e7
	var rho: float = pattern.clear_radius(felled)
	var air: Array[MachineExtras.Spot] = MachineExtras.place(
		_kind(MachineExtras.Placement.AIR, 2), 1, 6, 4, pattern, rho
	)
	for s: MachineExtras.Spot in air:
		assert_gt(s.lift, 0.0, "schwebt")
		assert_between(s.role_index, 0, 1, "Rollen abwechselnd")
	assert_ne(air[0].role_index, air[1].role_index)
	var fire: Array[MachineExtras.Spot] = MachineExtras.place(
		_kind(MachineExtras.Placement.FIRE), 2, 6, 4, pattern, rho
	)
	for s: MachineExtras.Spot in fire:
		assert_false(pattern.is_cleared(s.pos, felled), "Rauch steigt aus dem Wald auf")


func test_place_is_deterministic_and_handles_edge_cases() -> void:
	var k: MachineExtras.Kind = _kind(MachineExtras.Placement.FRONT)
	var a: Array[MachineExtras.Spot] = MachineExtras.place(k, 0, 5, 2, pattern, 800.0)
	var b: Array[MachineExtras.Spot] = MachineExtras.place(k, 0, 5, 2, pattern, 800.0)
	for i: int in a.size():
		assert_eq(a[i].pos, b[i].pos)
		assert_eq(a[i].heading, b[i].heading)
	var c: Array[MachineExtras.Spot] = MachineExtras.place(k, 3, 5, 2, pattern, 800.0)
	assert_ne(a[0].pos, c[0].pos, "eigene Zufallsfolge je Art")
	assert_true(MachineExtras.place(k, 0, 0, 2, pattern, 800.0).is_empty())
	assert_true(MachineExtras.place(k, 0, 5, 2, pattern, 0.0).is_empty())
	assert_true(MachineExtras.place(k, 0, 5, 2, pattern, INF).is_empty(), "Wald leer")
	assert_true(MachineExtras.place(k, 0, 5, 2, null, 800.0).is_empty())
	# Zu Fuß ganz am Anfang: nichts steht im Spieler.
	var start: Array[MachineExtras.Spot] = MachineExtras.place(k, 0, 4, 0, pattern, 8.0)
	for s: MachineExtras.Spot in start:
		assert_gte(s.pos.length(), MachineExtras.MIN_RADIUS)


func test_ground_drop_follows_earth_curvature() -> void:
	var r_e: float = 6371000.0
	assert_eq(MachineExtras.ground_drop(0.0, r_e), 0.0)
	assert_almost_eq(MachineExtras.ground_drop(1000.0, r_e), 1000.0 * 1000.0 / (2.0 * r_e), 1e-3)
	assert_almost_eq(MachineExtras.ground_drop(1.0e5, r_e), 785.0, 1.0)
	assert_almost_eq(MachineExtras.ground_drop(1.0e8, r_e), r_e, 1e-3, "begrenzt")


func test_placement_names() -> void:
	assert_eq(MachineExtras.placement_from_name("front"), MachineExtras.Placement.FRONT)
	assert_eq(MachineExtras.placement_from_name("beam"), MachineExtras.Placement.BEAM)
	assert_eq(MachineExtras.placement_from_name("irgendwo"), -1)
	assert_eq(MachineExtras.PLACEMENT_NAMES.size(), MachineExtras.Placement.size())


func test_heading_faces_the_forest() -> void:
	var k: MachineExtras.Kind = _kind(MachineExtras.Placement.ROAD)
	var spots: Array[MachineExtras.Spot] = MachineExtras.place(k, 0, 2, 3, pattern, 5000.0)
	# Statist 0 schaut die Straße entlang nach außen: lokales −Z zeigt von der Mitte weg.
	var s: MachineExtras.Spot = spots[0]
	var fwd: Vector3 = Basis(Vector3.UP, s.heading) * Vector3.FORWARD
	assert_gt(Vector2(fwd.x, fwd.z).dot(s.pos.normalized()), 0.99)
	var back: Vector3 = Basis(Vector3.UP, spots[1].heading) * Vector3.FORWARD
	assert_lt(Vector2(back.x, back.z).dot(spots[1].pos.normalized()), -0.99, "Gegenverkehr")
