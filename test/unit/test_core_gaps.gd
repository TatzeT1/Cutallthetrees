extends GutTest
## Zusatztests für bisher ungetestete öffentliche Core-Funktionen (Abdeckung, test_core_coverage):
## Wärmelast-Bänder, Stufen und Preisindex, Spieler-IDs, Kartenmitte, Fahrzeugart und Spielfigur.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var real: Defs


func before_all() -> void:
	real = Defs.load_file()


func test_chain_pull_band_and_heat_after() -> void:
	var d: Defs = Fixture.finale_defs()
	assert_eq(ChainPull.band(d, 0.0).name_key, "FINALE_BAND_NORMAL")
	assert_eq(ChainPull.band(d, 0.6).name_key, "FINALE_BAND_OVERCLOCKED")
	assert_almost_eq(ChainPull.heat_after(d, 0.8, 10.0), 0.4, 1e-9)
	assert_almost_eq(ChainPull.heat_after(d, 0.8, -5.0), 0.8, 1e-9, "negative Zeit kühlt nicht")
	assert_null(ChainPull.band(Fixture.minimal_defs(), 0.5), "ohne Finale-Daten kein Band")


func test_company_rank_helpers() -> void:
	var s: GameState = GameState.new_game(real)
	assert_eq(Company.rank_for(real, 0.0), 0, "ohne Umsatz Stufe 0")
	var top: int = real.progress.ranks.size() - 1
	assert_eq(Company.rank_for(real, 1e300), top, "riesiger Umsatz = oberste Stufe")
	assert_almost_eq(Company.price_index(real, s), 1.0, 1e-9, "Stufe 0: Index 1")
	assert_eq(Company.outfit(real, s), real.progress.ranks[0].outfit)
	assert_eq(Company.ticker_key(real, 0), real.progress.ranks[0].ticker_key)
	assert_eq(Company.ticker_key(real, -1), "")
	assert_eq(Company.ticker_key(real, 9999), "")


func test_player_id_validation() -> void:
	assert_true(PlayerState.is_valid_id("host"))
	assert_true(PlayerState.is_valid_id("Spieler-2_a"))
	assert_false(PlayerState.is_valid_id(""))
	assert_false(PlayerState.is_valid_id("a b"))
	assert_false(PlayerState.is_valid_id("x".repeat(PlayerState.MAX_ID_LEN + 1)))


func test_map_center_clamped() -> void:
	assert_eq(MapViewMath.clamp_center(Vector2(5.0, -5.0), 10.0), Vector2(5.0, -5.0))
	assert_eq(MapViewMath.clamp_center(Vector2(50.0, -50.0), 10.0), Vector2(10.0, -10.0))


func test_vehicle_ground_kind() -> void:
	var v: DefsVehicles.VehicleDef = DefsVehicles.VehicleDef.new()
	v.controller = "drive"
	assert_true(v.is_ground())
	v.controller = "hover"
	assert_false(v.is_ground())


func test_character_derived_values() -> void:
	var s: GameState = GameState.new_game(real)
	var p: PlayerState = s.player(PlayerState.DEFAULT_ID)
	var m: Character.Mods = Character.mods(real, s, p)
	var top: float = Character.sp_max(real, p, m)
	assert_gt(top, 0.0, "SP-Maximum positiv")
	assert_eq(Character.sp_max_milli(real, p, m), int(roundf(top * Character.MILLI)))
	assert_eq(Character.sp_milli(real, p, m), Character.sp_max_milli(real, p, m), "neu = voll")
	assert_almost_eq(Character.sp(real, p, m), top, 1e-3)
	assert_gte(Character.regen(real, p, m), 0.0)
	assert_gt(Character.cadence(real, p, m), 0.0)
	assert_gt(Character.move_mult(real, p, m), 0.0)
	assert_gt(Character.sprint_cost(real, p, m), 0.0)
	assert_gt(Character.hit_mult(real, p, m), 0.0)
	assert_gte(Character.overall(real, p, m), 0)
	assert_true(Character.can_sprint(p), "zu Fuß, nicht erschöpft")
	assert_false(Character.has_buff(p, "gibt_es_nicht", 0))
	p.vehicle = "x"
	assert_false(Character.can_sprint(p), "im Fahrzeug kein Sprint")
