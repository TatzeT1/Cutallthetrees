extends GutTest
## Freier Abstellplatz für gerufene Fahrzeuge (Playtest-Runde 2, Paket Q, Teil 4: H8):
## [ParkSpot] – kein Fahrzeug mehr in einem Stamm, einer Maschine oder einem anderen Fahrzeug.


func _grid_trunks(spacing: float, half: int, skip: Rect2) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	for z: int in range(-half, half + 1):
		for x: int in range(-half, half + 1):
			var p: Vector2 = Vector2(x, z) * spacing
			if not skip.has_point(p):
				out.append(Vector3(p.x, p.y, 0.4))
	return out


func test_free_checks_trunks_walls_and_ground() -> void:
	var trunks: PackedVector3Array = [Vector3(3.0, 0.0, 0.5)]
	assert_false(ParkSpot.is_free(Vector2.ZERO, 2.0, trunks), "Stamm im Fahrzeug")
	assert_true(ParkSpot.is_free(Vector2(-3.0, 0.0), 2.0, trunks))
	var walls: PackedFloat32Array = PackedFloat32Array()
	WallBoxes.add(walls, 0.0, 6.0, 3.0, 2.0, 0.0)
	assert_false(ParkSpot.is_free(Vector2(0.0, 3.5), 2.0, [], walls), "Maschine im Weg")
	var dry: Callable = func(p: Vector2) -> bool: return p.x < 10.0
	assert_false(ParkSpot.is_free(Vector2(12.0, -10.0), 2.0, [], walls, dry), "Wasser")


func test_find_avoids_every_trunk_and_is_deterministic() -> void:
	# Dichter Wald mit einer Lichtung links vorn: der Platz liegt in der Lichtung.
	var clearing: Rect2 = Rect2(Vector2(-12.0, -17.0), Vector2(10.0, 10.0))
	var trunks: PackedVector3Array = _grid_trunks(4.0, 8, clearing)
	var at: Callable = func(q: Vector2, r: float) -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		for t: Vector3 in trunks:
			if Vector2(t.x, t.y).distance_to(q) <= r + t.z:
				out.append(t)
		return out
	var p: Vector2 = ParkSpot.find(Vector2.ZERO, Vector2(0, -1), 9.0, 2.6, at)
	assert_ne(p.x, INF, "es gibt einen Platz")
	assert_true(ParkSpot.is_free(p, 2.6, trunks), "kein Stamm im Fahrzeug")
	assert_true(clearing.has_point(p), "in der Lichtung")
	assert_eq(ParkSpot.find(Vector2.ZERO, Vector2(0, -1), 9.0, 2.6, at), p, "deterministisch")
	# Ohne Lichtung: kein Platz statt eines Platzes im Baum.
	var dense: PackedVector3Array = _grid_trunks(4.0, 20, Rect2())
	var at2: Callable = func(q: Vector2, r: float) -> PackedVector3Array:
		var out: PackedVector3Array = PackedVector3Array()
		for t: Vector3 in dense:
			if Vector2(t.x, t.y).distance_to(q) <= r + t.z:
				out.append(t)
		return out
	assert_eq(ParkSpot.find(Vector2.ZERO, Vector2(0, -1), 9.0, 2.6, at2).x, INF)


func test_prefers_straight_ahead_and_the_own_spot_when_free() -> void:
	var none: Callable = func(_p: Vector2, _r: float) -> PackedVector3Array:
		return PackedVector3Array()
	var p: Vector2 = ParkSpot.find(Vector2(5, 5), Vector2(1, 0), 9.0, 2.0, none)
	assert_almost_eq(p.x, 14.0, 1e-4, "geradeaus im Wunschabstand")
	assert_almost_eq(p.y, 5.0, 1e-4)
	var own: Vector2 = ParkSpot.find(
		Vector2(5, 5), Vector2(1, 0), 1.5, 2.0, none, PackedFloat32Array(), Callable(), true
	)
	assert_eq(own, Vector2(5, 5), "eigener Platz frei: bleibt")
