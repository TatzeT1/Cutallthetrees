extends GutTest
## Auswahl der laufenden Maschinen für die Betriebsanimation (Paket K3, Ursache F6): Gedrosselt
## (Handbetrieb) zählt als laufend, Annahme leer oder Ausgabe voll nicht; die nächsten zuerst.


func test_running_and_throttled_count_as_running() -> void:
	assert_true(FactoryAnimPick.is_running(FactorySim.ST_RUN))
	assert_true(FactoryAnimPick.is_running(FactorySim.ST_THROTTLED), "Handbetrieb läuft")
	assert_false(FactoryAnimPick.is_running(FactorySim.ST_OUT_FULL))
	assert_false(FactoryAnimPick.is_running(FactorySim.ST_MISSING), "Annahme leer: steht")
	assert_false(FactoryAnimPick.is_running(FactorySim.ST_NO_POWER))
	assert_false(FactoryAnimPick.is_running(FactorySim.ST_IDLE))
	assert_false(FactoryAnimPick.is_running(FactorySim.ST_WRONG))


func test_speed_follows_load() -> void:
	assert_eq(FactoryAnimPick.speed(FactorySim.ST_RUN), 1.0)
	assert_eq(FactoryAnimPick.speed(FactorySim.ST_THROTTLED), 0.5, "Handbetrieb ohne Angabe")
	assert_eq(FactoryAnimPick.speed(FactorySim.ST_THROTTLED, 512), 0.5)
	assert_eq(FactoryAnimPick.speed(FactorySim.ST_THROTTLED, 100), FactoryAnimPick.MIN_SPEED)
	assert_eq(FactoryAnimPick.speed(FactorySim.ST_OUT_FULL), 0.0)


func test_hand_drive_is_detected() -> void:
	assert_true(FactoryAnimPick.by_hand(512, 0), "ohne Netz treibt die Hand")
	assert_true(FactoryAnimPick.by_hand(512, 300))
	assert_false(FactoryAnimPick.by_hand(0, 300), "ohne Hand: Strommangel")
	assert_false(FactoryAnimPick.by_hand(300, 512), "das Netz liefert mehr")


func test_pick_takes_nearest_running_with_animation() -> void:
	var stats: PackedInt32Array = [
		FactorySim.ST_RUN,
		FactorySim.ST_THROTTLED,
		FactorySim.ST_OUT_FULL,
		FactorySim.ST_RUN,
		FactorySim.ST_RUN,
	]
	var dists: PackedFloat32Array = [30.0, 10.0, 5.0, 80.0, 20.0]
	var anim: PackedByteArray = [1, 1, 1, 1, 0]
	var got: PackedInt32Array = FactoryAnimPick.pick(stats, dists, anim)
	assert_eq(got, PackedInt32Array([1, 0]), "nahe laufende mit Animation, nächste zuerst")


func test_pick_is_limited() -> void:
	var stats: PackedInt32Array = PackedInt32Array()
	var dists: PackedFloat32Array = PackedFloat32Array()
	var anim: PackedByteArray = PackedByteArray()
	for i: int in 20:
		stats.append(FactorySim.ST_RUN)
		dists.append(float(i))
		anim.append(1)
	var got: PackedInt32Array = FactoryAnimPick.pick(stats, dists, anim)
	assert_eq(got.size(), FactoryAnimPick.MAX_ANIM, "höchstens N")
	assert_eq(got[0], 0)
	assert_eq(got[FactoryAnimPick.MAX_ANIM - 1], FactoryAnimPick.MAX_ANIM - 1)
	assert_eq(FactoryAnimPick.pick(stats, dists, anim, 3).size(), 3)
	assert_eq(FactoryAnimPick.pick(stats, dists, anim, 10, 4.5).size(), 5, "Reichweite")
