extends GutTest
## Wege, Lage und Sichtbarkeit der Crews (Playtest-Runde 2, Paket A, A2): [CrewRoute]
## (Rasterweg um Hindernisse, Standplatz, Kurven), [CrewNav] (Rodung, Wasser, Wände, Profile)
## und [CrewPose] (Füße und Räder auf dem Gelände, Fernstufe, Mindestgröße).

## Eine Wand quer zur Strecke (x von −6 bis 6 bei z = −1 … 1), Durchgang nur außen herum.
var wall: Callable = func(p: Vector2) -> bool: return not (absf(p.x) < 6.0 and absf(p.y) < 1.0)


func _path_is_clear(from: Vector2, path: PackedVector2Array, ok: Callable) -> bool:
	var at: Vector2 = from
	for p: Vector2 in path:
		if not CrewRoute.line_clear(at, p, ok, 0.1):
			return false
		at = p
	return true


func test_straight_line_when_free() -> void:
	var free: Callable = func(_p: Vector2) -> bool: return true
	var path: PackedVector2Array = CrewRoute.find(Vector2(0, 10), Vector2(3, -12), free)
	assert_eq(path.size(), 1, "freie Strecke: nur das Ziel")
	assert_eq(path[0], Vector2(3, -12))
	assert_almost_eq(CrewRoute.length(Vector2(0, 10), path), Vector2(3, 22).length(), 1e-4)


func test_route_goes_around_a_wall_and_is_deterministic() -> void:
	var from: Vector2 = Vector2(0.5, 9.0)
	var to: Vector2 = Vector2(-0.5, -9.0)
	assert_false(CrewRoute.line_clear(from, to, wall, 0.25), "gerade Linie durch die Wand")
	var path: PackedVector2Array = CrewRoute.find(from, to, wall)
	assert_gt(path.size(), 1, "Umweg mit Zwischenpunkten")
	assert_eq(path[path.size() - 1], to, "endet genau am Ziel")
	assert_true(_path_is_clear(from, path, wall), "kein Abschnitt durch die Wand")
	assert_lt(CrewRoute.length(from, path), 40.0, "kurzer Umweg, nicht quer durch die Welt")
	assert_eq(CrewRoute.find(from, to, wall), path, "gleiche Eingaben, gleicher Weg")


func test_no_route_into_an_enclosure() -> void:
	var box: Callable = func(p: Vector2) -> bool:
		var r: float = maxf(absf(p.x), absf(p.y))
		return r < 4.0 or r > 6.0
	var path: PackedVector2Array = CrewRoute.find(Vector2(30, 0), Vector2(0, 0), box, 2.0, 800)
	assert_eq(path.size(), 0, "eingeschlossenes Ziel: kein Weg")


func test_stand_point_on_free_side_and_away_from_others() -> void:
	# Wald nördlich (z < 0) des Baums, Rodung südlich: der Platz liegt auf der Rodung.
	var cleared: Callable = func(p: Vector2) -> bool: return p.y > 0.5
	var tree: Vector2 = Vector2.ZERO
	var s: Vector2 = CrewRoute.stand_point(
		tree, 5.5, Vector2(-20, 8), cleared, PackedVector3Array(), 3.0
	)
	assert_ne(s.x, INF)
	assert_almost_eq(s.distance_to(tree), 5.5, 1e-4, "Abstand Fällkopf")
	assert_gt(s.y, 0.5, "auf der gerodeten Seite")
	assert_lt(s.x, 0.0, "auf der Seite, von der die Maschine kommt")
	# Ein Harvester steht schon dort: der Platz rückt weg.
	var taken: PackedVector3Array = [Vector3(s.x, s.y, 3.2)]
	var s2: Vector2 = CrewRoute.stand_point(tree, 5.5, Vector2(-20, 8), cleared, taken, 3.0)
	assert_ne(s2.x, INF)
	assert_gte(s2.distance_to(s), 6.2 - 1e-4, "keine zwei Maschinen ineinander")
	var none: Vector2 = CrewRoute.stand_point(
		tree, 5.5, Vector2.ZERO, func(_p: Vector2) -> bool: return false, taken, 1.0
	)
	assert_eq(none.x, INF, "kein Platz: INF")


func test_route_sampling_blends_corners() -> void:
	var route: PackedVector2Array = [Vector2(0, 0), Vector2(0, -20), Vector2(20, -20)]
	assert_almost_eq(CrewRoute.route_length(route), 40.0, 1e-5)
	var last: Vector4 = CrewRoute.sample(route, 0.0)
	assert_almost_eq(Vector2(last.z, last.w).dot(Vector2(0, -1)), 1.0, 1e-5, "Start geradeaus")
	for k: int in range(1, 401):
		var smp: Vector4 = CrewRoute.sample(route, k * 0.1)
		var turn: float = absf(Vector2(last.z, last.w).angle_to(Vector2(smp.z, smp.w)))
		assert_lt(turn, 0.1, "keine sprunghafte Drehung bei %.1f m" % (k * 0.1))
		assert_lt(Vector2(smp.x, smp.y).distance_to(Vector2(last.x, last.y)), 0.1 + 1e-4)
		last = smp
	assert_almost_eq(Vector2(last.x, last.y).distance_to(Vector2(20, -20)), 0.0, 1e-4, "Ende")


# --- CrewNav ----------------------------------------------------------------------------


func test_nav_keeps_vehicles_out_of_forest_water_and_walls() -> void:
	var pattern: ClearingPattern = ClearingPattern.shared(ForestRenderer.LAYOUT_SEED, 280000.0)
	var terrain: Terrain = Terrain.shared(ForestRenderer.LAYOUT_SEED)
	var nav: CrewNav = CrewNav.new(pattern, terrain)
	nav.felled = 3000.0
	var rho: float = pattern.clear_radius(3000.0)
	var machine: CrewNav.Profile = CrewNav.profile_for(CrewPlan.Kind.HARVESTER)
	var human: CrewNav.Profile = CrewNav.profile_for(CrewPlan.Kind.LABORER)
	var inside: Vector2 = MachineExtras.front_point(pattern, 0.4, rho * 0.6)
	var forest: Vector2 = MachineExtras.front_point(pattern, 0.4, rho * 1.4)
	assert_true(nav.passable(inside, machine), "gerodet: befahrbar")
	assert_false(nav.passable(forest, machine), "Wald: Fahrzeuge nicht")
	assert_true(
		nav.passable(forest, human) or terrain.slope_deg(forest.x, forest.y) > 34.0,
		"Menschen gehen zwischen den Stämmen"
	)
	assert_true(
		nav.passable(
			Vector2(FactoryVisual.SITE_ORIGIN.x + 20.0, FactoryVisual.SITE_ORIGIN.y - 20.0), machine
		),
		"Werksgelände trägt keinen Wald"
	)
	var walls: PackedFloat32Array = PackedFloat32Array()
	WallBoxes.add(walls, inside.x, inside.y, 3.0, 3.0, 0.3)
	nav.set_walls(walls)
	assert_false(nav.passable(inside, human), "Gebäude: nicht hindurch")
	assert_false(nav.passable(inside + Vector2(4.5, 0.0), machine), "Abstand zur Wand")
	nav.felled = 0.0
	assert_false(nav.passable(inside + Vector2(30.0, 0.0), machine), "ohne Rodung alles Wald")
	assert_gt(nav.cache_size(), 0, "Rang und Boden zwischengespeichert")
	var drone: CrewNav.Profile = CrewNav.profile_for(CrewPlan.Kind.DRONE)
	assert_true(nav.passable(forest, drone), "Drohnen fliegen")
	# Wasser: ein Punkt im Fluss bzw. See ist für Fahrzeuge gesperrt.
	var wet: Vector2 = Vector2.INF
	for i: int in 4000:
		var q: Vector2 = Vector2(
			float(i % 80) * 25.0 - 1000.0, floorf(float(i) / 80.0) * 25.0 - 600.0
		)
		if terrain.water_depth(q.x, q.y) > 1.0:
			wet = q
			break
	assert_ne(wet.x, INF, "Testgelände hat Wasser")
	nav.felled = 1e12
	assert_false(nav.passable(wet, machine), "nicht durchs Wasser")
	assert_eq(CrewNav.shifted(walls, 1.0, -2.0)[0], walls[0] + 1.0)


# --- CrewPose ---------------------------------------------------------------------------


func test_feet_stay_above_a_slope() -> void:
	var flat: Callable = func(_x: float, _z: float) -> float: return 2.0
	assert_almost_eq(CrewPose.figure_y(flat, Vector2(3, 4)), 2.0 + CrewPose.GROUND_EPS, 1e-6)
	# 30° Hang in x-Richtung.
	var k: float = tan(deg_to_rad(30.0))
	var slope: Callable = func(x: float, _z: float) -> float: return x * k
	var p: Vector2 = Vector2(10.0, 0.0)
	var y: float = CrewPose.figure_y(slope, p)
	var uphill: float = slope.call(p.x + CrewPose.FOOT_REACH, p.y) as float
	assert_gte(y, uphill, "der bergseitige Fuß steckt nicht im Boden")
	assert_lt(y - uphill, 0.1, "und schwebt nicht")


func test_wheels_rest_on_the_ground() -> void:
	var k: float = 0.25
	var plane: Callable = func(x: float, z: float) -> float: return x * k + z * 0.1
	var heading: float = 0.7
	var pose: Vector3 = CrewPose.vehicle(plane, Vector2(5, -3), heading, 7.0, 2.6)
	var fwd: Vector2 = Vector2(-sin(heading), -cos(heading))
	var right: Vector2 = Vector2(cos(heading), -sin(heading))
	for a: float in [-3.5, 3.5]:
		for b: float in [-1.3, 1.3]:
			var w: Vector2 = Vector2(5, -3) + fwd * a + right * b
			var g: float = plane.call(w.x, w.y) as float
			var on: float = CrewPose.plane_height(pose, a, b)
			assert_almost_eq(on, g + CrewPose.GROUND_EPS, 0.02, "Rad auf der Ebene")
	# Verwundener Boden (Sattel): kein Rad im Boden.
	var saddle: Callable = func(x: float, z: float) -> float: return x * z * 0.04
	var sp: Vector3 = CrewPose.vehicle(saddle, Vector2(4, 4), 0.3, 7.0, 2.6)
	var f2: Vector2 = Vector2(-sin(0.3), -cos(0.3))
	var r2: Vector2 = Vector2(cos(0.3), -sin(0.3))
	for a: float in [-3.5, 3.5]:
		for b: float in [-1.3, 1.3]:
			var w2: Vector2 = Vector2(4, 4) + f2 * a + r2 * b
			assert_gte(
				CrewPose.plane_height(sp, a, b) + 1e-3,
				saddle.call(w2.x, w2.y) as float,
				"Verwindung: kein Rad im Boden"
			)
	# Kuppe: die Mitte ragt höchstens um die Bodenfreiheit in den Rumpf.
	var bump: Callable = func(x: float, z: float) -> float: return 2.0 - (x * x + z * z) * 0.1
	var bp: Vector3 = CrewPose.vehicle(bump, Vector2.ZERO, 0.0, 7.0, 2.6)
	assert_gte(bp.x, 2.0 - CrewPose.BELLY_CLEARANCE)


func test_visibility_tiers_and_minimum_size() -> void:
	assert_eq(CrewPose.tier(20.0, 220.0, 1500.0, true), CrewPose.Tier.SKELETON)
	assert_eq(
		CrewPose.tier(20.0, 220.0, 1500.0, false), CrewPose.Tier.FAR, "Budget voll: Fernfigur"
	)
	assert_eq(CrewPose.tier(400.0, 220.0, 1500.0, true), CrewPose.Tier.FAR, "aus der Luft")
	assert_eq(CrewPose.tier(2000.0, 220.0, 1500.0, true), CrewPose.Tier.HIDDEN)
	assert_eq(CrewPose.min_scale(30.0, 1.75, 75.0, 720.0), 1.0, "nah: Echtgröße")
	var far: float = CrewPose.min_scale(900.0, 1.75, 75.0, 720.0)
	assert_gt(far, 1.0, "aus 900 m vergrößert")
	var px: float = 1.75 * far * 720.0 / (2.0 * 900.0 * tan(deg_to_rad(37.5)))
	assert_almost_eq(px, CrewPose.MIN_PIXELS, 1e-3, "genau die Mindestgröße")
	assert_eq(CrewPose.min_scale(1e7, 1.75, 75.0, 720.0), CrewPose.MAX_SCALE, "gedeckelt")
	assert_eq(CrewPose.min_scale(0.0, 1.75, 75.0, 720.0), 1.0)
