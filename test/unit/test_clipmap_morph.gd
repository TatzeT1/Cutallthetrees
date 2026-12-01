extends GutTest
## ClipmapMorph (Playtest-Runde 2, Paket W3): Beim Bewegen der Kamera ändert sich die gezeichnete
## Höhe eines festen Punktes stetig – auch wenn ein Ring einrastet und der Punkt in einen
## gröberen Ring wechselt („Berge am Rand rennen/springen“). Ohne Überblendung springt sie.

const LEVELS: int = TerrainClipmap.LEVELS
const BASE: float = TerrainClipmap.BASE_CELL
const CELLS: int = TerrainClipmap.CELLS


## Spitze Grate (wie das Gebirge): fein und grob gezeichnet sehr verschieden.
func _ridges(x: float, z: float) -> float:
	var a: float = 1.0 - absf(sin(x / 37.0 + z / 91.0))
	var b: float = 1.0 - absf(sin(z / 53.0 - x / 140.0))
	return 300.0 * a * a + 200.0 * b * b


## Größter Sprung der gezeichneten Höhe am Punkt (px, pz), Kamera in [param step]-m-Schritten
## entlang x von [param x0] bis [param x1].
func _max_jump(
	h: Callable, px: float, pz: float, x0: float, x1: float, step: float, morph: bool
) -> float:
	var prev: float = NAN
	var worst: float = 0.0
	var x: float = x0
	while x <= x1:
		var v: float = ClipmapMorph.rendered_height(
			h, px, pz, Vector2(x, 13.0), LEVELS, BASE, CELLS, morph
		)
		if not is_nan(prev):
			worst = maxf(worst, absf(v - prev))
		prev = v
		x += step
	return worst


func test_factor_is_zero_inside_and_one_at_the_edge() -> void:
	var c: float = 64.0
	assert_eq(ClipmapMorph.factor(0.0, 0.0, c, 32.0), 0.0)
	assert_eq(ClipmapMorph.factor(0.5 * 32.0 * c, 0.0, c, 32.0), 0.0, "innen eigene Höhe")
	# Der Rand liegt mindestens 31 Zellen von der Kamera (sie sitzt höchstens eine Zelle neben
	# der Ringmitte): dort ist voll überblendet.
	assert_eq(ClipmapMorph.factor(31.0 * c, 4.0 * c, c, 32.0), 1.0, "am Rand grob")
	assert_eq(ClipmapMorph.factor(-3.0 * c, -31.0 * c, c, 32.0), 1.0, "Chebyshev, alle Seiten")


func test_coarse_offsets_follow_the_mesh_diagonals() -> void:
	assert_true(ClipmapMorph.coarse_offsets(2, -4).is_empty(), "gerade: eigene Ecke")
	assert_eq(
		ClipmapMorph.coarse_offsets(1, 2), [Vector2i(-1, 0), Vector2i(1, 0)] as Array[Vector2i]
	)
	assert_eq(
		ClipmapMorph.coarse_offsets(-2, 3), [Vector2i(0, -1), Vector2i(0, 1)] as Array[Vector2i]
	)
	# Grobe Zelle (0, 0): Diagonale (0,0)–(1,1); grobe Zelle (1, 0): (1,0)–(0,1).
	assert_eq(
		ClipmapMorph.coarse_offsets(1, 1), [Vector2i(-1, -1), Vector2i(1, 1)] as Array[Vector2i]
	)
	assert_eq(
		ClipmapMorph.coarse_offsets(3, 1), [Vector2i(1, -1), Vector2i(-1, 1)] as Array[Vector2i]
	)
	assert_eq(
		ClipmapMorph.coarse_offsets(-1, -1), [Vector2i(-1, -1), Vector2i(1, 1)] as Array[Vector2i]
	)


## Am Rand jedes Rings zeigt der feine Ring genau die Fläche des gröberen (keine Risse, kein
## Sprung beim Wechsel): Punkt knapp innen = Punkt knapp außen.
func test_ring_edges_match_the_coarser_ring() -> void:
	var h: Callable = _ridges
	var cam: Vector2 = Vector2(37.0, -11.0)
	for lv: int in range(2, 9):
		var cell: float = BASE * pow(2.0, float(lv))
		var c: Vector2 = ClipmapMorph.level_center(lv, BASE, cam)
		var edge_x: float = c.x + 32.0 * cell
		for k: int in 7:
			var z: float = c.y + (float(k) - 3.3) * cell * 3.1
			var inside: float = ClipmapMorph.rendered_height(
				h, edge_x - 0.01, z, cam, LEVELS, BASE, CELLS
			)
			var outside: float = ClipmapMorph.rendered_height(
				h, edge_x + 0.01, z, cam, LEVELS, BASE, CELLS
			)
			assert_almost_eq(inside, outside, 0.5, "Ring %d, Rand stetig" % lv)


## Der eigentliche Befund: Beim Laufen und Fliegen springen die Berge nicht mehr, wenn ein
## Punkt beim Bewegen der Kamera vom feineren in den gröberen Ring wechselt (1.024 bzw. 2.048 m).
func test_moving_camera_changes_far_heights_smoothly() -> void:
	var h: Callable = _ridges
	for p: Vector2 in [Vector2(1200.0, 400.0), Vector2(-1700.0, -900.0), Vector2(1500.0, -200.0)]:
		var smooth: float = _max_jump(h, p.x, p.y, 0.0, 520.0, 2.0, true)
		var hard: float = _max_jump(h, p.x, p.y, 0.0, 520.0, 2.0, false)
		assert_lt(smooth, 6.0, "mit Überblendung höchstens ein paar Meter je 2-m-Schritt")
		assert_gt(hard, 20.0, "ohne Überblendung springt der Grat (Gegenprobe)")


## Dasselbe mit dem echten Gelände: Bergkranz und Fernwelt aus dem Flugzeug (große Schritte).
func test_real_mountains_do_not_jump_in_flight() -> void:
	var t: Terrain = Terrain.shared(ForestRenderer.LAYOUT_SEED)
	var h: Callable = t.height
	var smooth: float = _max_jump(h, 2600.0, 1500.0, -400.0, 400.0, 8.0, true)
	assert_lt(smooth, 12.0, "Grat im Bergkranz bewegt sich stetig")
	var far: float = _max_jump(h, 16000.0, -7000.0, -2000.0, 2000.0, 40.0, true)
	assert_lt(far, 25.0, "Fernwelt aus dem Flugzeug stetig")
