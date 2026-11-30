extends GutTest
## ChopState (Konzept Freie Welt 3.2b): Hiebe bis zum Fall, Wackel-Feder, Knarzen und Neigung
## vor dem letzten Hieb, Fallrichtung vom Spieler weg.


func test_hits_to_fall() -> void:
	assert_eq(ChopState.hits_to_fall(1.0 / 7.0), 7, "K1: 7. Schlag")
	assert_eq(ChopState.hits_to_fall(0.15), 7)
	assert_eq(ChopState.hits_to_fall(0.5), 2)
	assert_eq(ChopState.hits_to_fall(1.0), 1)
	assert_eq(ChopState.hits_to_fall(40.0), 1)
	assert_eq(ChopState.hits_to_fall(0.0), 0)
	assert_eq(ChopState.hits_left(0.0, 0.25), 4)
	assert_eq(ChopState.hits_left(0.5, 0.25), 2)
	assert_eq(ChopState.hits_left(0.8, 0.25), 1)


func test_matches_hand_felled_notch() -> void:
	# Dieselbe Rechnung wie die Kerbe in HandFelled: der Baum fällt genau beim letzten Hieb.
	var tph: float = 0.15
	var c: ChopState = ChopState.new()
	var notch: float = 0.0
	var creaks: int = 0
	for i: int in ChopState.hits_to_fall(tph) - 1:
		notch += tph
		if c.hit(notch, tph):
			creaks += 1
		assert_lt(notch, 1.0, "Hieb %d fällt noch nicht" % (i + 1))
	assert_true(c.is_last_hit())
	assert_eq(creaks, 1, "genau einmal geknarzt")
	assert_gte(notch + tph, 1.0, "der nächste Hieb fällt")


func test_wobble_decays_and_lean_only_before_fall() -> void:
	var c: ChopState = ChopState.new()
	c.hit(0.15, 0.15)
	c.step(0.05)
	assert_gt(absf(c.angle), 1e-4, "wackelt")
	assert_almost_eq(c.lean, 0.0, 1e-6, "noch keine Neigung")
	for _i: int in 200:
		c.step(1.0 / 60.0)
	assert_lt(absf(c.angle), 1e-3, "Feder beruhigt sich")
	c.hit(0.9, 0.15)
	for _i: int in 60:
		c.step(1.0 / 60.0)
	assert_almost_eq(c.lean, ChopState.LEAN_DEG, 1e-3, "neigt sich vor dem letzten Hieb")
	assert_between(ChopState.LEAN_DEG, 3.0, 5.0)
	c.reset()
	assert_eq(c.tilt(), 0.0)


func test_falls_away_from_player() -> void:
	var d: Vector2 = ChopState.fall_direction(Vector2(0, 0), Vector2(3, 4))
	assert_almost_eq(d.x, 0.6, 1e-6)
	assert_almost_eq(d.y, 0.8, 1e-6)
	var f: Vector2 = ChopState.fall_direction(Vector2(1, 1), Vector2(1, 1), Vector2(0, -2))
	assert_almost_eq(f.y, -1.0, 1e-6, "Ersatzrichtung")
