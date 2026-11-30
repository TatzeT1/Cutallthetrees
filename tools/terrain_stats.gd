extends SceneTree
## Werkzeug (M5.5 Teil 2, kompakte Welt seit M5.5b Teil 3): Flächenanteile des Geländes im
## Konzessionsgebiet (Wasser, steil, Tafelberg, Gebirge, Schnee) und markante Orte für
## Screenshots. Aufruf: godot --headless -s res://tools/terrain_stats.gd


func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	var t: Terrain = Terrain.new(20261128)
	print("TERRAIN_STATS: Aufbau %d ms" % (Time.get_ticks_msec() - t0))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var n: int = 20000
	var water: int = 0
	var steep: int = 0
	var mesa: int = 0
	var snow: int = 0
	var hmax: float = -INF
	t0 = Time.get_ticks_msec()
	for i: int in n:
		var x: float = rng.randf_range(-1300.0, 1300.0)
		var z: float = rng.randf_range(-1300.0, 1300.0)
		var s: Vector2 = t.sample(x, z)
		hmax = maxf(hmax, s.x)
		if s.x < Terrain.WATER_LEVEL:
			water += 1
		if s.y > 0.5 and t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			steep += 1
		if t.mesa(x, z, 0.0) > 0.5:
			mesa += 1
	var ms: float = float(Time.get_ticks_msec() - t0) / n * 1000.0
	print(
		(
			(
				"TERRAIN_STATS: Kessel 2,6 × 2,6 km: Wasser %.1f %%, steiler als 40° %.1f %%, "
				+ "Tafelberg %.1f %%, max %.0f m, %.1f µs je Höhe"
			)
			% [100.0 * water / n, 100.0 * steep / n, 100.0 * mesa / n, hmax, ms]
		)
	)
	for i: int in n:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(1400.0, 3600.0)
		if t.height(cos(a) * r, sin(a) * r) > Terrain.SNOW_LINE:
			snow += 1
	print("TERRAIN_STATS: Bergkranz 1,4–3,6 km: über der Schneegrenze %.1f %%" % (100.0 * snow / n))
	var lake: Vector2 = t.river_point(Terrain.LAKE_ALONG)
	print(
		(
			"TERRAIN_STATS: See bei (%.0f, %.0f), Tiefe %.1f m; Tafelberg bei (%.0f, %.0f), Höhe %.0f m"
			% [
				lake.x,
				lake.y,
				t.water_depth(lake.x, lake.y),
				Terrain.MESA_CENTER.x,
				Terrain.MESA_CENTER.y,
				t.height(Terrain.MESA_CENTER.x, Terrain.MESA_CENTER.y)
			]
		)
	)
	for u: float in [-1500.0, -900.0, -300.0, 0.0, 300.0, 900.0, 1500.0]:
		var p: Vector2 = t.river_point(u)
		print(
			(
				"TERRAIN_STATS: Fluss u=%5.0f bei (%6.0f, %6.0f): Tiefe %.1f m, Ufer +30 m Höhe %.1f m"
				% [u, p.x, p.y, t.water_depth(p.x, p.y), t.height(p.x, p.y + 50.0)]
			)
		)
	quit(0)
