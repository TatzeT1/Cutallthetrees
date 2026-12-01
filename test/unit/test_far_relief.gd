extends GutTest
## FarRelief (src/core, Playtest-Runde 2, Paket W3): Fernwelt hinter dem Bergkranz –
## deterministisch aus dem Seed, Konzessionsgebiet unberührt, weicher Übergang statt Plateau,
## Bergland mit Relief, Flüsse laufen in Tälern nach außen, der große Fluss bricht durch den
## Bergkranz, Shader-Uniforms passen zum Include.

const SEED: int = 20261128
const INCLUDE: String = "res://src/world/shaders/terrain.gdshaderinc"

var t: Terrain


func before_all() -> void:
	t = Terrain.shared(SEED)


func test_deterministic_per_seed() -> void:
	var a: FarRelief = FarRelief.new(SEED, 0.22)
	var b: FarRelief = FarRelief.new(SEED, 0.22)
	var c: FarRelief = FarRelief.new(SEED + 1, 0.22)
	assert_eq(a.highland_coef, b.highland_coef)
	assert_eq(a.river_coef, b.river_coef)
	assert_ne(a.highland_coef, c.highland_coef, "anderer Seed, andere Fernwelt")
	for p: Vector2 in [Vector2(5000.0, 1200.0), Vector2(-14000.0, 9000.0)]:
		assert_eq(a.relief(p.x, p.y, p.length()), b.relief(p.x, p.y, p.length()))
	# Zweimal gebaut, gleiche Höhe (Koop: jeder Rechner rechnet dasselbe Gelände).
	var t2: Terrain = Terrain.new(SEED)
	for p: Vector2 in [Vector2(4200.0, -3100.0), Vector2(30000.0, 2000.0)]:
		assert_eq(t2.height(p.x, p.y), t.height(p.x, p.y))


## Im Konzessionsgebiet und im inneren Bergkranz ändert sich nichts.
func test_concession_is_untouched() -> void:
	assert_eq(FarRelief.blend(FarRelief.FAR_FROM.x), 0.0)
	assert_eq(FarRelief.blend(1.5), 0.0)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for _i: int in 400:
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(0.0, t.far.river_start - 1.0)
		var x: float = cos(a) * r
		var z: float = sin(a) * r
		assert_eq(t.far.valleys(123.0, x, z).x, 123.0, "keine Täler der Fernwelt innen")
		assert_eq(FarRelief.blend(t.ring_ratio(x, z, r)) if r < 2500.0 else 0.0, 0.0)


## Weicher Übergang: Hinter dem Bergkranz kein flaches Plateau mehr, sondern Bergland mit
## mehreren hundert Metern Relief, ohne dass es irgendwo unter den Wasserspiegel fällt.
func test_far_world_has_relief_not_a_plateau() -> void:
	for r: float in [6000.0, 12000.0, 40000.0]:
		var lo: float = INF
		var hi: float = -INF
		for i: int in 360:
			var a: float = TAU * i / 360.0
			var h: float = t.height(cos(a) * r, sin(a) * r)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		assert_gt(hi - lo, 200.0, "Relief auf dem Kreis %.0f m (%.0f m)" % [r, hi - lo])
	# Vom äußeren Gebirgsfuß nach außen stetig (keine Stufe zwischen Bergkranz und Fernwelt;
	# im Bergkranz selbst sind steile Wände erlaubt).
	for k: int in 12:
		var a: float = TAU * k / 12.0 + 0.1
		var prev: float = t.height(cos(a) * 4600.0, sin(a) * 4600.0)
		var r: float = 4620.0
		while r < 9000.0:
			var h: float = t.height(cos(a) * r, sin(a) * r)
			assert_lt(absf(h - prev), 40.0, "kein Sprung bei %.0f m" % r)
			prev = h
			r += 20.0


## Die Flüsse der Fernwelt laufen nach außen: Talboden fällt von der Quelle ins Tiefland, der
## Fluss liegt tief im Tal und reicht bis weit hinaus.
func test_rivers_run_outward_in_valleys() -> void:
	var f: FarRelief = t.far
	for i: int in FarRelief.RIVERS:
		var near: Vector2 = f.river_point(i, f.river_start + 600.0)
		var down: Vector2 = f.river_point(i, f.river_start + 5000.0)
		var far_pt: Vector2 = f.river_point(i, 60000.0)
		assert_lt(f.river_distance(down.x, down.y), 0.0, "Punkt im Fluss %d" % i)
		assert_lt(f.river_distance(far_pt.x, far_pt.y), 0.0, "reicht 60 km hinaus")
		assert_gt(t.height(near.x, near.y), t.height(down.x, down.y), "Fluss %d fällt" % i)
		assert_gt(t.height(down.x, down.y), Terrain.WATER_LEVEL + 20.0, "über dem Wasserspiegel")
		# Talflanken deutlich höher als der Fluss (U-Tal).
		var dir: Vector2 = (far_pt - down).normalized()
		var side: Vector2 = down + Vector2(-dir.y, dir.x) * 2500.0
		var side2: Vector2 = down - Vector2(-dir.y, dir.x) * 2500.0
		var bank: float = maxf(t.height(side.x, side.y), t.height(side2.x, side2.y))
		assert_gt(bank - t.height(down.x, down.y), 60.0, "Tal um Fluss %d" % i)


## Der große Fluss bricht in einem Tal durch den Bergkranz und läuft draußen weiter.
func test_main_river_breaks_through_the_range() -> void:
	var found: int = 0
	var u: float = -6000.0
	while u <= 6000.0:
		var p: Vector2 = t.river_point(u)
		var ring: float = t.ring_ratio(p.x, p.y, p.length())
		if ring > 1.8 and ring < 2.6:
			found += 1
			assert_lt(t.height(p.x, p.y), Terrain.WATER_LEVEL, "Wasser im Durchbruch")
			assert_lt(t.river_channel(p.x, p.y), 1.01)
		u += 50.0
	assert_gt(found, 4, "Fluss kreuzt den Bergkranz")
	var out: Vector2 = t.river_point(20000.0)
	assert_lt(t.height(out.x, out.y), Terrain.WATER_LEVEL, "20 km draußen noch Wasser")


func test_shader_uniforms_match() -> void:
	var src: String = FileAccess.get_file_as_string(INCLUDE)
	var params: Dictionary = t.far.shader_params()
	var sizes: Dictionary[String, int] = {
		"terrain_far_coef": FarRelief.HIGHLAND_TERMS * 4 + 9,
		"terrain_far_range_coef": 9,
		"terrain_far_river_coef": FarRelief.RIVERS * 8,
	}
	for key: String in sizes.keys():
		var arr: PackedFloat32Array = params[key]
		assert_eq(arr.size(), sizes[key], key)
		assert_true(src.contains("%s[%d]" % [key, sizes[key]]), "%s im Shader" % key)
	assert_true(src.contains("i < %d" % FarRelief.HIGHLAND_TERMS))
	assert_true(src.contains("i < %d" % FarRelief.RIVERS))
	var ridge: PackedFloat32Array = t.shader_params()["terrain_ridge_shape"]
	assert_true(src.contains("terrain_ridge_shape[%d]" % ridge.size()))
