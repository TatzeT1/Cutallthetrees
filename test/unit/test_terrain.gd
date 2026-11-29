extends GutTest
## Terrain (src/core, M5.5 Teil 2, Konzept 6.1): Detailkachel nahtlos, Determinismus je Seed,
## Schutzzone, Flächenanteile, Strahl gegen das Gelände, Parität mit den Shader-Uniforms.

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
			assert_eq(t.height(cos(a) * r, sin(a) * r), 0.0, "eben bis 120 m")
		assert_almost_eq(t.height(cos(a) * 120.5, sin(a) * 120.5), 0.0, 0.01, "stetiger Übergang")
		for r: float in [130.0, 150.0]:
			var x: float = cos(a) * r
			var z: float = sin(a) * r
			assert_eq(t.water_depth(x, z), 0.0, "trocken bis 150 m")
			assert_lt(t.slope_deg(x, z), 3.0, "flach bis 150 m")
		for r: float in [300.0, 450.0, 599.0]:
			assert_lt(t.height(cos(a) * r, sin(a) * r), 60.0, "kein Tafelberg bis 600 m")


func test_area_shares() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var n: int = 8000
	var water: int = 0
	var steep: int = 0
	var mesa: int = 0
	var high: int = 0
	var mountain: int = 0
	var alpine: int = 0
	for _i: int in n:
		var x: float = rng.randf_range(-600000.0, 600000.0)
		var z: float = rng.randf_range(-600000.0, 600000.0)
		var h: float = t.height(x, z)
		if h < Terrain.WATER_LEVEL:
			water += 1
		var rr: float = sqrt(x * x + z * z)
		var hl: float = t.highland_mask(x, z, rr)
		if hl > 0.5:
			high += 1
			if h > 100.0 + Terrain.HIGHLAND_LIFT:
				mesa += 1
		if t.mountain_mask(x, z, rr) > 0.5:
			mountain += 1
		if h > Terrain.TREE_LINE:
			alpine += 1
		if t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			steep += 1
	assert_between(float(water) / n, 0.02, 0.04, "Wasser 2–4 %")
	assert_between(float(mesa) / n, 0.008, 0.05, "Tafelberge (im Hochland)")
	assert_between(float(steep) / n, 0.01, 0.03, "Fels (steiler als 40°) 1–3 %")
	assert_between(float(high) / n, 0.12, 0.32, "Hochland")
	assert_between(float(mountain) / n, 0.04, 0.15, "Gebirge")
	assert_between(float(alpine) / n, 0.01, 0.08, "über der Baumgrenze")
	assert_lt(t.min_height(), Terrain.WATER_LEVEL)
	assert_gt(t.max_height(), Terrain.MESA_HEIGHT_MAX)


func test_rivers_are_water_and_banks_walkable_mostly() -> void:
	# Ein Flussbett (Mitte) liegt auf der Bett-Höhe, also unter Wasser.
	var found: int = 0
	var r: float = 2000.0
	for i: int in 2000:
		var a: float = TAU * i / 2000.0
		var x: float = cos(a) * r
		var z: float = sin(a) * r
		if t.river_channel(x, z) > 0.999:
			found += 1
			assert_almost_eq(t.height(x, z), Terrain.RIVER_BED, 0.6, "Bett")
			assert_gt(t.water_depth(x, z), 1.5, "tief genug zum Schwimmen")
	assert_gt(found, 0, "Flussarme kreuzen den 2-km-Kreis")


func test_tree_allowed_rules() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	var refused_water: int = 0
	var refused_steep: int = 0
	for _i: int in 6000:
		var x: float = rng.randf_range(-150000.0, 150000.0)
		var z: float = rng.randf_range(-150000.0, 150000.0)
		var s: Vector2 = t.sample(x, z)
		assert_almost_eq(s.x, t.height(x, z), 1e-9)
		var ok: bool = t.tree_allowed(x, z, s)
		if s.x < Terrain.WATER_LEVEL - Terrain.TREE_MAX_DEPTH:
			assert_false(ok, "kein Baum im tiefen Wasser")
			refused_water += 1
		elif s.x > Terrain.TREE_LINE:
			assert_false(ok, "kein Baum über der Baumgrenze")
		elif t.slope_deg(x, z) > Terrain.TREE_MAX_SLOPE_DEG:
			assert_false(ok, "kein Baum am Steilhang (Steilzone %.0f)" % s.y)
			refused_steep += 1
		else:
			assert_true(ok)
	assert_gt(refused_water, 0)
	gut.p("abgelehnt: %d Wasser, %d steil" % [refused_water, refused_steep])


func test_normal_and_slope_agree() -> void:
	for p: Vector2 in [Vector2(800.0, 300.0), Vector2(-4000.0, 9000.0), Vector2(15000.0, 1.0)]:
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
		# Bis 40 km (Tief- und Hochland): dort fällt das Gelände nie steiler ab als der Strahl.
		var ox: float = snappedf(rng.randf_range(-40000.0, 40000.0), WorldOrigin.CELL)
		var oz: float = snappedf(rng.randf_range(-40000.0, 40000.0), WorldOrigin.CELL)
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
		"terrain_mesa_coef": Terrain.MESA_WAVES * 3,
		"terrain_mesa_height_coef": 3,
		"terrain_river_coef": Terrain.RIVER_FAMILIES * 11,
	}
	for key: String in params.keys():
		assert_true(src.contains("uniform ") and src.contains(" " + key), "%s im Shader" % key)
		if sizes.has(key):
			var arr: PackedFloat32Array = params[key]
			assert_eq(arr.size(), sizes[key], "%s: Länge" % key)
			assert_true(src.contains("%s[%d]" % [key, sizes[key]]), "%s: Länge im Shader" % key)
	# Die Schleifen im Shader laufen über dieselben Anzahlen wie die CPU.
	assert_true(src.contains("i < %d" % Terrain.HILL_TERMS), "Hügel-Terme")
	assert_true(src.contains("f < %d" % Terrain.RIVER_FAMILIES), "Flussscharen")
	assert_true(src.contains("i < %d" % Terrain.MESA_WAVES), "Tafelberg-Wellen")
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
