extends GutTest
## Kettenrodung (CrewChains): Lage des Paars, durchhängende Kette und ihre Segmente.

var _flat: Callable = func(_x: float, _z: float) -> float: return 0.0


func test_pair_stands_apart_and_chain_runs_between_the_hitches() -> void:
	var pose: CrewChains.Pose = CrewChains.pose_pair(
		Vector2(0.0, 0.0), 0.0, 0.0, Vector2(INF, INF), CrewChains.SPAN, _flat, Vector2.ZERO
	)
	assert_eq(pose.transforms.size(), 2)
	var gap: float = pose.transforms[0].origin.distance_to(pose.transforms[1].origin)
	assert_almost_eq(gap, CrewChains.SPAN, 1e-4, "Abstand der Bulldozer")
	assert_eq(pose.hitches.size(), 2)
	assert_almost_eq(
		pose.points[0].distance_to(pose.hitches[0]), 0.0, 1e-4, "Kette beginnt am Schäkel"
	)
	assert_almost_eq(
		pose.points[pose.points.size() - 1].distance_to(pose.hitches[1]),
		0.0,
		1e-4,
		"endet am Schäkel"
	)
	# Kurs 0 = Blick nach −Z zum Wald: Die Bulldozer blicken weg (+Z), das Heck zeigt zum Wald.
	var nose: Vector3 = pose.transforms[0].basis * Vector3.FORWARD
	assert_gt(nose.z, 0.9, "Nase vom Wald weg")
	assert_lt(pose.hitches[0].z, pose.transforms[0].origin.z, "Schäkel am Heck, Richtung Wald")


func test_chain_hangs_from_the_hitch_and_lies_on_the_ground() -> void:
	var apex: Vector2 = Vector2(0.0, -6.0)
	var pose: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO, 0.0, 0.0, apex, CrewChains.SPAN, _flat, Vector2.ZERO
	)
	var mid: Vector3 = pose.points[floori(pose.points.size() * 0.5)]
	assert_almost_eq(mid.z, apex.y, 0.05, "Scheitel am Haken")
	assert_almost_eq(mid.y, CrewChains.LIE_Y, 0.05, "liegt am Boden")
	assert_gt(pose.points[0].y, 1.0, "hängt am Schäkel")
	for p: Vector3 in pose.points:
		assert_gte(p.y, CrewChains.LIE_Y - 1e-4, "nie unter dem Boden")


func test_segments_follow_the_curve_every_two_metres() -> void:
	var pose: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO, 0.0, 1.0, Vector2(0.0, -6.0), CrewChains.SPAN, _flat, Vector2.ZERO
	)
	var segs: Array[Transform3D] = CrewChains.segments(pose.points, 64)
	var expect: int = floori(CrewChains.length_of(pose.points) / CrewChains.SEGMENT_M)
	assert_between(segs.size(), expect - 1, expect + 1, "ein Segment je 2 m")
	for i: int in range(1, segs.size()):
		var d: float = segs[i].origin.distance_to(segs[i - 1].origin)
		assert_between(d, 1.3, 2.1, "Segmente reihen sich")
	for xf: Transform3D in segs:
		assert_almost_eq(xf.basis.determinant(), 1.0, 1e-3, "nur gedreht")
	assert_eq(CrewChains.segments(pose.points, 3).size(), 3, "Höchstzahl")


func test_pull_moves_the_pair_away_from_the_forest() -> void:
	var a: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO, 0.0, 0.0, Vector2(0.0, -6.0), CrewChains.SPAN, _flat, Vector2.ZERO
	)
	var b: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO,
		0.0,
		CrewChains.PULL_M,
		Vector2(0.0, -6.0),
		CrewChains.SPAN,
		_flat,
		Vector2.ZERO
	)
	assert_almost_eq(
		b.transforms[0].origin.z - a.transforms[0].origin.z, CrewChains.PULL_M, 1e-4, "rollt zurück"
	)


func test_models_are_loadable() -> void:
	assert_not_null(CrewChains.segment_mesh(false), "Segment")
	assert_not_null(CrewChains.segment_mesh(true), "Fern-Segment")
	assert_not_null(CrewChains.segment_material(false))
	assert_lt(AssetMeshes.triangle_count(CrewChains.segment_mesh(true)), 300, "Fern im Budget")
	var pair: Node3D = CrewChains.build_pair()
	assert_not_null(pair)
	assert_not_null(pair.get_node("DozerA/Shackle"), "Schäkel am Heck")
	pair.free()
