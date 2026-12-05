extends GutTest
## Feste Weltplätze der Kettenzug-Paare (ChainSlots): unabhängig von der Spielerposition.

const N: int = 4


func test_slot_count_is_multiple_of_pair_count() -> void:
	for rho: float in [120.0, 900.0, 7777.0]:
		assert_eq(ChainSlots.slot_count(rho, 70.0, N) % N, 0, "Vielfaches von n bei %s" % rho)


func test_pair_stays_put_while_player_moves_nearby() -> void:
	var slots: int = ChainSlots.slot_count(1500.0, 70.0, N)
	var step: float = TAU / float(slots)
	for i: int in N:
		var a0: float = ChainSlots.angle(i, N, slots, 0.30)
		# Spieler wandert um weniger als einen Platzabstand: kein Paar darf sich bewegen.
		var a1: float = ChainSlots.angle(i, N, slots, 0.30 + step * 0.4)
		assert_almost_eq(a1, a0, 1e-9, "Paar %d bleibt stehen" % i)


func test_pairs_cover_neighbouring_slots_around_the_player() -> void:
	var slots: int = ChainSlots.slot_count(1500.0, 70.0, N)
	var step: float = TAU / float(slots)
	var player: float = 1.1
	var seen: Array[int] = []
	for i: int in N:
		var a: float = ChainSlots.angle(i, N, slots, player)
		var k: int = int(roundf(a / step))
		assert_lte(absf(a - player), step * N * 0.5 + 1e-9, "Paar %d nahe am Spieler" % i)
		assert_false(seen.has(posmod(k, N)), "verschiedene Plätze")
		seen.append(posmod(k, N))


func test_wraps_around_pi_consistently() -> void:
	var slots: int = ChainSlots.slot_count(800.0, 70.0, N)
	var step: float = TAU / float(slots)
	var a: float = ChainSlots.angle(1, N, slots, PI - 0.001)
	var b: float = ChainSlots.angle(1, N, slots, -PI + 0.001)
	var d: float = absf(wrapf(a - b, -PI, PI))
	assert_lt(d, step * 1.01, "benachbarte Plätze über die Naht, kein Sprung quer über den Kreis")


func test_taut_chain_lifts_off_the_ground() -> void:
	var flat: Callable = func(_x: float, _z: float) -> float: return 0.0
	var slack: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO, 0.0, 1.0, Vector2(0.0, -6.0), CrewChains.SPAN, flat, Vector2.ZERO, 0.0
	)
	var taut: CrewChains.Pose = CrewChains.pose_pair(
		Vector2.ZERO, 0.0, 1.0, Vector2(0.0, -6.0), CrewChains.SPAN, flat, Vector2.ZERO, 1.0
	)
	var mid: int = floori(slack.points.size() * 0.5)
	assert_gt(taut.points[mid].y, slack.points[mid].y + 0.3, "gespannte Kette hängt weniger durch")
	assert_almost_eq(taut.points[0].y, slack.points[0].y, 1e-6, "Schäkel bleibt gleich")


func test_pair_pose_depends_only_on_world_origin_not_camera() -> void:
	var flat: Callable = func(_x: float, _z: float) -> float: return 0.0
	var a: CrewChains.Pose = CrewChains.pose_pair(
		Vector2(500.0, 300.0), 1.0, 0.0, Vector2(INF, INF), 24.0, flat, Vector2(500.0, 300.0)
	)
	var b: CrewChains.Pose = CrewChains.pose_pair(
		Vector2(500.0, 300.0), 1.0, 0.0, Vector2(INF, INF), 24.0, flat, Vector2.ZERO
	)
	var shift: Vector3 = b.transforms[0].origin - a.transforms[0].origin
	assert_almost_eq(shift.x, 500.0, 1e-3, "nur der Ursprung verschiebt die lokalen Koordinaten")
	assert_almost_eq(shift.z, 300.0, 1e-3)
