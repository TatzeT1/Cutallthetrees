extends SceneTree
## Werkzeug (M5.5 Teil 2): Flächenanteile des Geländes (Wasser, steil, Tafelberg) und Suche
## nach Orten für Screenshots. Aufruf: godot --headless -s res://tools/terrain_stats.gd


func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	var t: Terrain = Terrain.new(20261128)
	print("TERRAIN_STATS: Aufbau %d ms" % (Time.get_ticks_msec() - t0))
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var n: int = 30000
	var water: int = 0
	var river: int = 0
	var big: int = 0
	var steep: int = 0
	var mesa: int = 0
	var high: int = 0
	var mnt: int = 0
	var alpine: int = 0
	var hmin: float = INF
	var hmax: float = -INF
	t0 = Time.get_ticks_msec()
	for i: int in n:
		var x: float = rng.randf_range(-600000.0, 600000.0)
		var z: float = rng.randf_range(-600000.0, 600000.0)
		var h: float = t.height(x, z)
		hmin = minf(hmin, h)
		hmax = maxf(hmax, h)
		if h < Terrain.WATER_LEVEL:
			water += 1
			if t.river_channel(x, z) > 0.5:
				river += 1
			elif Terrain.HILL_OFFSET + t.hills(x, z) < Terrain.WATER_LEVEL:
				big += 1
		var rr: float = sqrt(x * x + z * z)
		var hl: float = t.highland_mask(x, z, rr)
		if hl > 0.5:
			high += 1
		if t.mountain_mask(x, z, rr) > 0.5:
			mnt += 1
		if h > Terrain.TREE_LINE:
			alpine += 1
		if hl > 0.5 and h > 100.0 + Terrain.HIGHLAND_LIFT:
			mesa += 1
		if t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			steep += 1
	print("TERRAIN_STATS: %d Punkte in %d ms" % [n, Time.get_ticks_msec() - t0])
	print(
		(
			"TERRAIN_STATS: Wasser %.2f %%, steil %.2f %%, Tafelberg %.2f %%, Höhe %.1f..%.1f"
			% [100.0 * water / n, 100.0 * steep / n, 100.0 * mesa / n, hmin, hmax]
		)
	)
	print(
		(
			"TERRAIN_STATS: Hochland %.1f %%, Gebirge %.1f %%, über der Baumgrenze %.1f %%"
			% [100.0 * high / n, 100.0 * mnt / n, 100.0 * alpine / n]
		)
	)
	print(
		(
			"TERRAIN_STATS: davon Fluss %.2f %%, große Senken %.2f %%"
			% [100.0 * river / n, 100.0 * big / n]
		)
	)
	_find(t)
	quit()


## Orte für Screenshots: nächster See, nächster Tafelberg, steilster Hügel nahe dem Ursprung.
func _find(t: Terrain) -> void:
	var best_lake: Vector2 = Vector2.INF
	var best_mesa: Vector2 = Vector2.INF
	var best_peak: Vector2 = Vector2.INF
	var best_river: Vector2 = Vector2.INF
	var r: float = 200.0
	while r < 400000.0:
		for i: int in 180:
			var a: float = TAU * i / 180.0
			var x: float = cos(a) * r
			var z: float = sin(a) * r
			var p: Vector2 = Vector2(x, z)
			var h: float = t.height(x, z)
			var dry_channel: bool = t.river_channel(x, z) < 0.01
			if best_lake == Vector2.INF and h < Terrain.WATER_LEVEL - 1.0 and dry_channel:
				best_lake = p
			if best_river == Vector2.INF and t.river_channel(x, z) > 0.99:
				best_river = p
			if best_mesa == Vector2.INF and h > 150.0 + Terrain.HIGHLAND_LIFT:
				best_mesa = p
			if best_peak == Vector2.INF and h > Terrain.SNOW_LINE + 200.0:
				best_peak = p
		r *= 1.05
	print(
		(
			"TERRAIN_FIND: See %s (%.0f m), Fluss %s (%.0f m), Tafelberg %s (%.0f m)"
			% [
				best_lake,
				best_lake.length(),
				best_river,
				best_river.length(),
				best_mesa,
				best_mesa.length()
			]
		)
	)
	var hmin: float = INF
	var hmax: float = -INF
	for i: int in 400:
		var a: float = TAU * i / 400.0
		for rr: float in [100.0, 150.0, 300.0, 450.0, 800.0]:
			var h2: float = t.height(cos(a) * rr, sin(a) * rr)
			hmin = minf(hmin, h2)
			hmax = maxf(hmax, h2)
	print("TERRAIN_FIND: Schneegipfel %s (%.0f km)" % [best_peak, best_peak.length() / 1000.0])
	print("TERRAIN_FIND: Höhen bis 800 m: %.1f .. %.1f" % [hmin, hmax])
	_shore_pose(t, best_lake)
	_hill_pose(t)
	_view_pose(t, best_mesa, "Tafelberg", 1800.0, 260.0)
	_view_pose(t, best_peak, "Gebirge", 14000.0, 1500.0)


## Pose vor einem Ziel: [param back] m vom Ziel in Richtung Ursprung, [param up] m über Grund,
## Blick zum Ziel.
func _view_pose(t: Terrain, target: Vector2, label: String, back: float, up: float) -> void:
	if target == Vector2.INF:
		return
	var dir: Vector2 = -target.normalized()
	var stand: Vector2 = target + dir * back
	var look: Vector2 = target - stand
	var yaw: float = rad_to_deg(atan2(-look.x, -look.y))
	var dh: float = t.height(target.x, target.y) - t.height(stand.x, stand.y) - up
	var pitch: float = rad_to_deg(atan2(dh, look.length()))
	print(
		(
			"TERRAIN_FIND: %s --pose=%.0f,%.0f,%.0f,%.0f,%.0f"
			% [label, stand.x, stand.y, up, yaw, pitch]
		)
	)


## Pose am Seeufer: vom See in Richtung Ursprung bis knapp 10 cm Wassertiefe, Blick zur Mitte.
func _shore_pose(t: Terrain, lake: Vector2) -> void:
	if lake == Vector2.INF:
		return
	# Tiefsten Punkt in der Nähe suchen (Seemitte).
	var center: Vector2 = lake
	for k: int in 400:
		var a: float = TAU * k / 400.0
		for r: float in [30.0, 60.0, 90.0, 120.0]:
			var p: Vector2 = lake + Vector2(cos(a), sin(a)) * r
			if t.height(p.x, p.y) < t.height(center.x, center.y):
				center = p
	var dir: Vector2 = -center.normalized()
	var stand: Vector2 = center
	for k: int in 2000:
		var p: Vector2 = center + dir * (k * 1.0)
		if t.water_depth(p.x, p.y) < 0.1:
			stand = p
			break
	var look: Vector2 = center - stand
	var yaw: float = rad_to_deg(atan2(-look.x, -look.y))
	print(
		(
			"TERRAIN_FIND: Seeufer --pose=%.0f,%.0f,1.7,%.0f,-2 (Mitte %s)"
			% [stand.x, stand.y, yaw, center]
		)
	)


## Pose für Hügel: Stand bei 900 m, Blick zum höchsten Punkt zwischen 1,8 und 2,7 km (Wald).
func _hill_pose(t: Terrain) -> void:
	var best: float = -INF
	var ba: float = 0.0
	for i: int in 720:
		var a: float = TAU * i / 720.0
		var hs: float = t.height(cos(a) * 900.0, sin(a) * 900.0)
		var ht: float = -INF
		for r: float in [1800.0, 2100.0, 2400.0, 2700.0]:
			ht = maxf(ht, t.height(cos(a) * r, sin(a) * r))
		if t.water_depth(cos(a) * 900.0, sin(a) * 900.0) > 0.0 or ht > 100.0:
			continue
		if ht - hs > best:
			best = ht - hs
			ba = a
	var yaw: float = rad_to_deg(atan2(-cos(ba), -sin(ba)))
	print(
		(
			"TERRAIN_FIND: Hügel --pose=%.0f,%.0f,25,%.0f,-3 (Anstieg %.1f m)"
			% [cos(ba) * 900.0, sin(ba) * 900.0, yaw, best]
		)
	)
