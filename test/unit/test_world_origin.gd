extends GutTest
## WorldOrigin (src/core, M5.5 Teil 1): gleitender Render-Ursprung, Raster, Hin- und
## Rückrechnung, Verlagerung ohne Änderung der Weltposition.


func test_starts_at_zero_and_converts_both_ways() -> void:
	var o: WorldOrigin = WorldOrigin.new()
	assert_eq(o.cells(), Vector2i.ZERO)
	var local: Vector3 = o.to_local(12.5, 1.7, -40.25)
	assert_eq(local, Vector3(12.5, 1.7, -40.25))
	assert_eq(o.world_x(local), 12.5)
	assert_eq(o.world_z(local), -40.25)


func test_recenter_snaps_to_grid_and_keeps_world_position() -> void:
	var o: WorldOrigin = WorldOrigin.new()
	var wx: float = 1000123.456
	var wz: float = -734567.891
	var before: Vector3 = o.to_local(wx, 0.0, wz)
	var delta: Vector3 = o.recenter(wx, wz)
	assert_eq(fmod(o.x, WorldOrigin.CELL), 0.0, "Raster x")
	assert_eq(fmod(o.z, WorldOrigin.CELL), 0.0, "Raster z")
	assert_lte(absf(o.x - wx), WorldOrigin.CELL * 0.5)
	assert_lte(absf(o.z - wz), WorldOrigin.CELL * 0.5)
	assert_eq(o.cells(), Vector2i(roundi(o.x / WorldOrigin.CELL), roundi(o.z / WorldOrigin.CELL)))
	# Jede lokale Position wird um −delta verschoben: die Weltposition bleibt gleich.
	var after: Vector3 = before - delta
	assert_almost_eq(o.world_x(after), wx, 0.1, "Weltposition x unverändert (float32-Vektor)")
	assert_almost_eq(o.world_z(after), wz, 0.1, "Weltposition z unverändert (float32-Vektor)")
	# In der Nähe des neuen Ursprungs ist die lokale Lage klein und damit genau.
	var near: Vector3 = o.to_local(wx, 0.0, wz)
	assert_lt(Vector2(near.x, near.z).length(), WorldOrigin.CELL)
	assert_almost_eq(o.world_x(near), wx, 1e-3, "auf 1 mm genau")
	assert_almost_eq(o.world_z(near), wz, 1e-3, "auf 1 mm genau")


func test_rebase_only_beyond_threshold() -> void:
	var o: WorldOrigin = WorldOrigin.new()
	assert_eq(o.maybe_rebase(Vector3(2900.0, 0.0, 0.0)), Vector3.ZERO)
	assert_false(o.needs_rebase(Vector3(0.0, 500.0, 2999.0)), "Höhe zählt nicht")
	var d: Vector3 = o.maybe_rebase(Vector3(3100.0, 0.0, 10.0))
	assert_eq(d, Vector3(4096.0, 0.0, 0.0), "nächste Rasterzelle")
	assert_eq(o.x, 4096.0)
	o.reset()
	assert_eq(o.x, 0.0)
	assert_eq(o.z, 0.0)
