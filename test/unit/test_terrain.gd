extends GutTest
## Terrain (src/core, M5.5 Teil 2; kompakte Welt seit M5.5b Teil 3): Detailkachel nahtlos,
## Determinismus je Seed, Basislager und Siedlung eben, Tafelberg, See, glatter Fluss,
## Bergkranz mit Schnee, Strahl gegen das Gelände, Parität mit den Shader-Uniforms.

const SEED: int = 20261128
const INCLUDE: String = "res://src/world/shaders/terrain.gdshaderinc"

var t: Terrain


func before_all() -> void:
	t = Terrain.shared(SEED)


func test_detail_tile_is_seamless_and_periodic() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	for _i: int in 200:
		var x: float = rng.randf_range(-5000.0, 5000.0)
		var z: float = rng.randf_range(-5000.0, 5000.0)
		var d: float = t.detail_at(x, z)
		assert_almost_eq(t.detail_at(x + Terrain.DETAIL_PERIOD, z), d, 1e-4, "Periode x")
		assert_almost_eq(t.detail_at(x, z - 3.0 * Terrain.DETAIL_PERIOD), d, 1e-4, "Periode z")
	# Über die Kachelkante hinweg stetig (kleiner Schritt, kleine Änderung).
	for k: int in 32:
		var z0: float = k * 61.0
		var a: float = t.detail_at(Terrain.DETAIL_PERIOD - 0.01, z0)
		var b: float = t.detail_at(Terrain.DETAIL_PERIOD + 0.01, z0)
		assert_almost_eq(a, b, 0.05, "Kante bei z = %.0f" % z0)
	assert_eq(t.detail.size(), Terrain.DETAIL_SIZE * Terrain.DETAIL_SIZE)
	assert_between(t.detail_amp, 9.0, 11.0)


func test_deterministic_per_seed() -> void:
	var a: Terrain = Terrain.new(SEED)
	var b: Terrain = Terrain.new(SEED + 1)
	var differ: int = 0
	for i: int in 50:
		var x: float = 900.0 + i * 777.0
		var z: float = -400.0 - i * 313.0
		assert_eq(a.height(x, z), t.height(x, z), "gleicher Seed, gleiche Höhe")
		if absf(b.height(x, z) - t.height(x, z)) > 0.01:
			differ += 1
	assert_gt(differ, 40, "anderer Seed, andere Welt")
	assert_same(Terrain.shared(SEED), t, "geteilte Instanz")


func test_start_area_is_flat_and_dry() -> void:
	for i: int in 360:
		var a: float = TAU * i / 360.0
		for r: float in [0.0, 30.0, 80.0, Terrain.FLAT_RADIUS - 0.01]:
			assert_almost_eq(t.height(cos(a) * r, sin(a) * r), 0.0, 1e-9, "eben bis 120 m")
		assert_almost_eq(t.height(cos(a) * 120.5, sin(a) * 120.5), 0.0, 0.02, "stetig")
		for r: float in [130.0, 150.0]:
			var x: float = cos(a) * r
			var z: float = sin(a) * r
			assert_eq(t.water_depth(x, z), 0.0, "trocken bis 150 m")
			# Die Werkssiedlung (M5.13: Mitte bei x = 0) liegt im Süden nah am Kreis; ihr Übergang färbt ihn.
			assert_lt(t.slope_deg(x, z), 3.5, "flach bis 150 m")


func test_settlement_pad_is_flat_and_treeless() -> void:
	var c: Vector2 = Terrain.PAD_CENTER
	for dx: float in [-Terrain.PAD_HALF.x, -30.0, 0.0, 40.0, Terrain.PAD_HALF.x]:
		for dz: float in [-Terrain.PAD_HALF.y, 0.0, Terrain.PAD_HALF.y]:
			var x: float = c.x + dx
			var z: float = c.y + dz
			assert_almost_eq(t.height(x, z), 0.0, 1e-6, "Siedlung eben")
			assert_false(t.tree_allowed(x, z, t.sample(x, z)), "kein Baum in der Siedlung")
	assert_true(Terrain.in_settlement(c.x, c.y))
	assert_false(Terrain.in_settlement(0.0, 0.0), "Basislager ist nicht die Siedlung")


func test_compact_landmarks() -> void:
	# Tafelberg, See, Fluss und Bergkranz (Konzept 0d.1) liegen im bzw. um den Kessel.
	var m: Vector2 = Terrain.MESA_CENTER
	assert_between(
		t.height(m.x, m.y), Terrain.MESA_HEIGHT * 0.9, Terrain.MESA_HEIGHT + 30.0, "Plateau"
	)
	assert_lt(m.length(), 1100.0, "Tafelberg im Konzessionsgebiet")
	var lake: Vector2 = t.river_point(Terrain.LAKE_ALONG)
	assert_gt(t.water_depth(lake.x, lake.y), 3.0, "See tief")
	assert_lt(lake.length(), 1100.0, "See im Konzessionsgebiet")
	var snow: int = 0
	for i: int in 720:
		var a: float = TAU * i / 720.0
		for r: float in [1900.0, 2300.0, 2700.0]:
			if t.height(cos(a) * r, sin(a) * r) > Terrain.SNOW_LINE:
				snow += 1
		var inner: float = t.height(cos(a) * 900.0, sin(a) * 900.0)
		assert_lt(inner, Terrain.MESA_HEIGHT + 40.0, "innen kein Gebirge")
	# Paket W3: Schnee nur auf den höheren Gipfeln (kein geschlossener Ring), aber rundum welche.
	assert_between(snow, 80, 900, "Schneegipfel rund um den Kessel")
	assert_lt(t.min_height(), Terrain.WATER_LEVEL)
	assert_gt(t.max_height(), Terrain.SNOW_LINE)


func test_river_is_continuous_and_smooth() -> void:
	# Konzept 0c.7: ein durchgehender Fluss quer durch den Kessel, glatt geschwungen (keine Knicke).
	var prev: Vector2 = t.river_point(-2500.0)
	var prev_dir: Vector2 = Vector2.ZERO
	var max_turn: float = 0.0
	for i: int in range(1, 501):
		var u: float = -2500.0 + i * 10.0
		var p: Vector2 = t.river_point(u)
		assert_gt(t.water_depth(p.x, p.y), 1.5, "Wasser bei u = %.0f" % u)
		var dir: Vector2 = (p - prev).normalized()
		if prev_dir != Vector2.ZERO:
			max_turn = maxf(max_turn, absf(prev_dir.angle_to(dir)))
		prev_dir = dir
		prev = p
	assert_lt(rad_to_deg(max_turn), 12.0, "Richtung ändert sich je 10 m um weniger als 12°")
	# Abstand senkrecht zur Kurve: Mitte negativ, weit weg positiv.
	var mid: Vector2 = t.river_point(200.0)
	assert_lt(t.river_distance(mid.x, mid.y), -5.0)
	assert_gt(t.river_distance(0.0, 0.0), 100.0, "Basislager trocken und abseits")


func test_area_shares() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var n: int = 6000
	var water: int = 0
	var steep: int = 0
	for _i: int in n:
		var a: float = rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * 1150.0
		var x: float = cos(a) * r
		var z: float = sin(a) * r
		if t.height(x, z) < Terrain.WATER_LEVEL:
			water += 1
		if t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			steep += 1
	assert_between(float(water) / n, 0.01, 0.06, "Wasser im Kessel 1–6 %")
	assert_between(float(steep) / n, 0.001, 0.03, "Fels (steiler als 40°)")


func test_tree_allowed_rules() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var refused_water: int = 0
	for _i: int in 6000:
		var x: float = rng.randf_range(-2500.0, 2500.0)
		var z: float = rng.randf_range(-2500.0, 2500.0)
		var s: Vector2 = t.sample(x, z)
		assert_almost_eq(s.x, t.height(x, z), 1e-9)
		var ok: bool = t.tree_allowed(x, z, s)
		if s.x < Terrain.WATER_LEVEL - Terrain.TREE_MAX_DEPTH:
			assert_false(ok, "kein Baum im tiefen Wasser")
			refused_water += 1
		elif s.x > Terrain.TREE_LINE:
			assert_false(ok, "kein Baum über der Baumgrenze")
		elif Terrain.in_settlement(x, z, 6.0):
			assert_false(ok, "kein Baum in der Siedlung")
		elif t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			assert_false(ok, "kein Baum am Steilhang (Steilzone %.0f)" % s.y)
	assert_gt(refused_water, 0)


func test_normal_and_slope_agree() -> void:
	for p: Vector2 in [Vector2(800.0, 300.0), Vector2(-400.0, 900.0), Vector2(1500.0, 1.0)]:
		var n: Vector3 = t.normal(p.x, p.y)
		assert_almost_eq(n.length(), 1.0, 1e-5)
		assert_almost_eq(rad_to_deg(acos(n.y)), t.slope_deg(p.x, p.y), 0.01)


func test_ray_hit_analytic_cases() -> void:
	# Ebene Start-Lichtung: Strahl 45° nach unten aus 10 m Höhe trifft nach 10·√2 m.
	var d: Vector3 = Vector3(1.0, -1.0, 0.0).normalized()
	assert_almost_eq(t.ray_hit(0.0, 0.0, Vector3(0.0, 10.0, 0.0), d, 100.0), 10.0 * sqrt(2.0), 1e-3)
	assert_eq(t.ray_hit(0.0, 0.0, Vector3(0.0, 10.0, 0.0), Vector3.UP, 100.0), -1.0, "Himmel")
	assert_eq(t.ray_hit(0.0, 0.0, Vector3(0.0, 10.0, 0.0), d, 5.0), -1.0, "zu kurz")
	assert_eq(t.ray_hit(0.0, 0.0, Vector3(0.0, -1.0, 0.0), d, 5.0), 0.0, "unter dem Boden")
	# Mit Bezugspunkt (Render-Ursprung) weit draußen: Treffpunkt liegt auf dem Gelände.
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9
	for _i: int in 60:
		# Im Kessel (ohne Bergkranz): dort fällt das Gelände nie steiler ab als der Strahl.
		var ox: float = snappedf(rng.randf_range(-1000.0, 1000.0), WorldOrigin.CELL)
		var oz: float = snappedf(rng.randf_range(-1000.0, 1000.0), WorldOrigin.CELL)
		var from: Vector3 = Vector3(rng.randf_range(-50.0, 50.0), 0.0, rng.randf_range(-50.0, 50.0))
		from.y = t.height(ox + from.x, oz + from.z) + rng.randf_range(1.0, 40.0)
		var dir: Vector3 = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, -0.25), 1.0)
		dir = dir.normalized()
		var hit: float = t.ray_hit(ox, oz, from, dir, 2000.0)
		assert_gt(hit, 0.0)
		var p: Vector3 = from + dir * hit
		assert_almost_eq(p.y, t.height(ox + p.x, oz + p.z), 0.02, "Treffpunkt auf dem Gelände")


func test_shader_params_match_include_uniforms() -> void:
	var src: String = FileAccess.get_file_as_string(INCLUDE)
	assert_ne(src, "", "Include lesbar")
	var params: Dictionary = t.shader_params()
	var sizes: Dictionary[String, int] = {
		"terrain_hill_coef": Terrain.HILL_TERMS * 6,
		"terrain_hill_amp": Terrain.HILL_TERMS,
		"terrain_river_coef": 11,
		"terrain_mesa_coef": 4,
		"terrain_ring_coef": 2,
		"terrain_ridge_coef": Terrain.RIDGE_TERMS * 4,
		"terrain_chain_coef": Terrain.CHAIN_TERMS * 4 + 3,
		"terrain_trib_coef": 10,
		"terrain_trib_risers": Tributary.RISERS.size() * 3,
	}
	for key: String in params.keys():
		assert_true(src.contains("uniform ") and src.contains(" " + key), "%s im Shader" % key)
		if sizes.has(key):
			var arr: PackedFloat32Array = params[key]
			assert_eq(arr.size(), sizes[key], "%s: Länge" % key)
			assert_true(src.contains("%s[%d]" % [key, sizes[key]]), "%s: Länge im Shader" % key)
	# Die Schleifen im Shader laufen über dieselben Anzahlen wie die CPU.
	assert_true(src.contains("i < %d" % Terrain.HILL_TERMS), "Hügel-Terme")
	assert_true(src.contains("i < %d" % Terrain.RIDGE_TERMS), "Grate")
	assert_true(src.contains("i < %d" % Terrain.CHAIN_TERMS), "Hügelketten")
	assert_true(src.contains("i < %d" % Tributary.RISERS.size()), "Stufen des Nebenflusses")
	assert_true(src.contains("& ivec2(%d)" % (Terrain.DETAIL_SIZE - 1)), "Kachelgröße")
	assert_true(src.contains("lp / %.1f" % Terrain.DETAIL_TEXEL), "Texelweite")


func test_cpu_formula_uses_float32_coefficients() -> void:
	# Die Koeffizienten liegen schon float32-gerundet vor: CPU und GPU rechnen mit denselben
	# Zahlen, nur die Rechengenauigkeit unterscheidet sich.
	for key: String in ["terrain_hill_coef", "terrain_mesa_coef", "terrain_river_coef"]:
		var arr: PackedFloat32Array = t.shader_params()[key]
		var round_trip: PackedFloat32Array = PackedFloat32Array(Array(arr))
		assert_eq(arr, round_trip, key)
	var img: Image = t.detail_image()
	assert_eq(img.get_format(), Image.FORMAT_RF)
	assert_eq(img.get_size(), Vector2i(Terrain.DETAIL_SIZE, Terrain.DETAIL_SIZE))
	# Texel (i, j) des Bildes = Detailhöhe am Weltpunkt (i · 8 m, j · 8 m).
	for p: Vector2i in [Vector2i(0, 0), Vector2i(17, 200), Vector2i(255, 3)]:
		var px: float = img.get_pixel(p.x, p.y).r
		assert_almost_eq(
			px, t.detail_at(p.x * Terrain.DETAIL_TEXEL, p.y * Terrain.DETAIL_TEXEL), 1e-4
		)


func test_shape_functions() -> void:
	assert_almost_eq(t.flat_factor(0.0, 0.0, 0.0), 1.0, 1e-9, "Basislager eben")
	assert_almost_eq(t.flat_factor(800.0, 0.0, 800.0), 0.0, 1e-9, "draußen Relief")
	var c: Vector2 = Terrain.PAD_CENTER
	assert_almost_eq(t.flat_factor(c.x, c.y, c.length()), 1.0, 1e-9, "Siedlung eben")
	assert_lt(t.ring_ratio(500.0, 0.0, 500.0), 1.0, "innen")
	assert_eq(Terrain.mountain_mask(0.5), 0.0)
	assert_almost_eq(Terrain.mountain_mask(2.2), 1.0, 1e-9, "voll im Bergkranz")
	assert_between(t.ridges(100.0, 200.0), 0.0, 1.0)
	assert_lt(absf(t.hills(10.0, 20.0)), 30.0)
	var m: Vector2 = Terrain.MESA_CENTER
	assert_almost_eq(t.mesa(m.x, m.y, 0.0), 1.0, 1e-6, "Plateau")
	assert_eq(t.mesa(0.0, 0.0, 0.0), 0.0)
	var mid: Vector2 = t.river_point(0.0)
	var rv: Vector3 = t.river_frame(mid.x, mid.y)
	assert_almost_eq(rv.y, 0.0, 0.5, "Flussmitte")
	assert_between(rv.z, Terrain.RIVER_WIDTH_MIN * 0.5, Terrain.RIVER_WIDTH_MAX * 0.5)
	assert_almost_eq(t.river_channel(mid.x, mid.y), 1.0, 1e-6)
	assert_almost_eq(Terrain.lake_mask(Terrain.LAKE_ALONG, 0.0), 1.0, 1e-9, "See-Mitte")
	assert_eq(Terrain.lake_mask(Terrain.LAKE_ALONG + 500.0, 0.0), 0.0)
	var g: Vector2 = t.gradient(0.0, 0.0)
	assert_almost_eq(g.length(), 0.0, 1e-6, "Basislager ohne Gefälle")


## Paket W2: Hügelketten außerhalb des Basislagers, nie steiler als die Baumgrenze erlaubt
## (außerhalb der Steilzonen prüft tree_allowed die Neigung nicht), echtes Relief im Kessel.
func test_chains_give_relief_without_cliffs() -> void:
	assert_eq(Terrain.chain_mask(Terrain.CHAIN_FROM.x - 1.0, 0.0, 0.0), 0.0, "Basislager ohne")
	assert_almost_eq(Terrain.chain_mask(2000.0, 0.0, 0.0), 1.0, 1e-9)
	assert_eq(Terrain.chain_mask(2000.0, 1.0, 0.0), 0.0, "nicht im Gebirge")
	assert_eq(Terrain.chain_mask(2000.0, 0.0, 1.0), 0.0, "nicht auf dem Tafelberg")
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	var lo: float = INF
	var hi: float = -INF
	for _i: int in 3000:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(600.0, 1150.0)
		var x: float = cos(a) * r
		var z: float = sin(a) * r
		var c: float = t.chains(x, z, t.hills(x, z))
		assert_between(c, 0.0, Terrain.CHAIN_AMP + 1e-6)
		var s: Vector2 = t.sample(x, z)
		if s.y < 0.5:
			assert_lte(t.slope_deg(x, z), Terrain.TREE_MAX_SLOPE_DEG, "flach genug für Bäume")
		if t.water_depth(x, z) == 0.0 and t.mesa(x, z, 0.0) == 0.0:
			lo = minf(lo, s.x)
			hi = maxf(hi, s.x)
	assert_gt(hi - lo, 45.0, "Relief im Kessel (%.0f m)" % (hi - lo))


## Paket W2: Wasserspiegel je Ort (Nebenfluss in Stufen), Spieler und Fahrzeuge nutzen ihn.
func test_water_level_follows_tributary() -> void:
	var f: Tributary.Fall = t.trib.falls()[2]
	var up: Vector2 = t.trib.point(f.a + 20.0)
	assert_almost_eq(t.water_level_at(up.x, up.y), f.top, 0.05)
	assert_gt(t.water_depth(up.x, up.y), 1.0)
	var g: PlayerMotion.TerrainGround = PlayerMotion.TerrainGround.new(t, WorldOrigin.new())
	assert_almost_eq(g.water_at(up.x, up.y), f.top, 0.05, "Spieler sieht den Bach")
	var m: PlayerMotion = PlayerMotion.new()
	m.ground = g
	assert_gt(m.depth_at(up.x, up.y), 1.0, "im Bach: Wasser")
	assert_almost_eq(m.floor_at(up.x, up.y), f.top - PlayerMotion.SWIM_DEPTH, 0.06, "schwimmen")
	assert_eq(t.water_level_at(0.0, 0.0), Terrain.WATER_LEVEL)
