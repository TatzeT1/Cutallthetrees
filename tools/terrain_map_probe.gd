extends SceneTree
## Prüft die Blender-Karte [TerrainMap] gegen das Spiel (M5.13, Schritt 1): Ladezeit, Spielflächen,
## Wasser, Wasserfälle, Crew-Navigation. Aufruf:
## godot --headless -s res://tools/terrain_map_probe.gd


func _init() -> void:
	var t0: int = Time.get_ticks_msec()
	var map: TerrainMap = TerrainMap.shared()
	print("Laden: ", Time.get_ticks_msec() - t0, " ms, Karte: ", map != null)
	if map == null:
		quit(1)
		return
	var t: Terrain = Terrain.shared(20261201)
	print(
		"Terrain mit Karte: ", t.map != null, " n=", map.n, " h=[", map.h_min, ", ", map.h_max, "]"
	)
	for p: Vector2 in [
		Vector2(0, 0),
		Vector2(0, 8),
		Vector2(0, -51),
		Vector2(0, -81),
		Vector2(160, 110),
		Vector2(40, 200),
		Vector2(120, 252),
		Vector2(-40, 148),
		Vector2(-564, 225),
		Vector2(193, -590),
		Vector2(1020, 330),
		Vector2(0, -200),
		Vector2(5000, 0),
	]:
		print(
			"  ",
			p,
			" h=",
			snappedf(t.height(p.x, p.y), 0.01),
			" tiefe=",
			snappedf(t.water_depth(p.x, p.y), 0.01),
			" ufer=",
			snappedf(t.river_distance(p.x, p.y), 0.1),
			" neigung=",
			snappedf(t.slope_deg(p.x, p.y), 0.1),
			" biom=",
			map.biome_at(p.x, p.y),
			" baum=",
			t.tree_allowed(p.x, p.y, t.sample(p.x, p.y))
		)
	print("Wasserfälle: ", Waterfalls.of(t).size())
	for f: Waterfalls.Fall in Waterfalls.of(t):
		print("  lip=", f.lip, " foot=", f.foot, " dir=", f.dir, " halbe Breite=", f.half_width)
	# Spielflächen: Höhe im Lager / Reserve.
	var worst: float = 0.0
	for i: int in 200:
		var a: float = TAU * float(i) / 200.0
		var q: Vector2 = Vector2(cos(a), sin(a)) * 50.0
		worst = maxf(worst, absf(t.height(q.x, q.y)))
	print("Lager-Ring 50 m, max |h| = ", worst)
	var pad_worst: float = 0.0
	for x: int in range(-40, 121, 8):
		for z: int in range(148, 253, 8):
			pad_worst = maxf(pad_worst, absf(t.height(float(x), float(z))))
	print("Werkssiedlung (PAD) max |h| = ", pad_worst)
	# Werksgelände des Spiels (FactoryVisual.SITE_ORIGIN) gegen die Karte.
	var wet: int = 0
	var total: int = 0
	var hmax: float = -1.0e9
	var hmin: float = 1.0e9
	for x: int in range(88, 233, 4):
		for z: int in range(-104, 41, 4):
			total += 1
			var hh: float = t.height(float(x), float(z))
			hmax = maxf(hmax, hh)
			hmin = minf(hmin, hh)
			if t.water_depth(float(x), float(z)) > 0.0:
				wet += 1
	print(
		"Werksgelände (88..232, -104..40): Wasser ",
		wet,
		" von ",
		total,
		" Höhe ",
		hmin,
		" .. ",
		hmax
	)
	var wet2: int = 0
	var total2: int = 0
	for x: int in range(88, 233, 4):
		for z: int in range(46, 191, 4):
			total2 += 1
			if t.water_depth(float(x), float(z)) > 0.0 or absf(t.height(float(x), float(z))) > 2.0:
				wet2 += 1
	print("Karten-Bauland (88..232, 46..190): nass/uneben ", wet2, " von ", total2)
	quit(0)
