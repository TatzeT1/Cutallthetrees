extends GutTest
## Inhalt der großen Karte und der Minimap (M6 Teil 4): [MapModel] sammelt Merkmale, Flächen und
## Linien aus Spielstand und Welt-Eingaben; [MapBake] rechnet das Geländebild; [MapSettings]
## speichert den Minimap-Schalter im Client-Topf.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	return GameSession.new(defs, GameState.new_game(defs), 3)


func _inputs() -> MapModel.Inputs:
	var inp: MapModel.Inputs = MapModel.Inputs.new()
	inp.player = Vector2(30.0, -12.0)
	inp.heading = 0.5
	inp.front_rho = 140.0
	inp.conc_rho = 1100.0
	inp.own_player = "p-host"
	return inp


func test_new_game_shows_base_shop_trader_and_player() -> void:
	var s: GameSession = _session()
	var snap: MapModel.Snapshot = MapModel.collect(s, _inputs())
	assert_eq(snap.count(MapModel.K_BASE), 1)
	assert_eq(snap.count(MapModel.K_SHOP), 1)
	assert_eq(snap.count(MapModel.K_PLAYER), 1, "nur der eigene Spieler")
	assert_eq(snap.count(MapModel.K_OFFICE), 0, "kein Feldbüro ohne Eingabe")
	assert_true(snap.zones.is_empty() and snap.lines.is_empty())
	assert_true(snap.staff_zones.is_empty(), "Personal-Gebiete: Platzhalter für M6 Teil 3")
	assert_eq(snap.front_rho, 140.0)
	assert_eq(snap.conc_rho, 1100.0)
	var me: MapModel.Feature = null
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_PLAYER:
			me = f
	assert_true(me.is_self)
	assert_eq(me.pos, Vector2(30.0, -12.0))
	assert_eq(me.heading, 0.5)


func test_inputs_add_office_vehicles_and_routes() -> void:
	var s: GameSession = _session()
	var inp: MapModel.Inputs = _inputs()
	inp.office = Vector2(300.0, 100.0)
	inp.vehicles = [Vector2(5.0, 3.0), Vector2(-200.0, 50.0)]
	inp.carrier_routes = [PackedVector2Array([Vector2(100, 100), Vector2(0, 0)])]
	var snap: MapModel.Snapshot = MapModel.collect(s, inp)
	assert_eq(snap.count(MapModel.K_OFFICE), 1)
	assert_eq(snap.count(MapModel.K_VEHICLE), 1, "Stellplätze am Basislager bleiben unmarkiert")
	assert_eq(snap.lines.size(), 1)
	assert_eq(snap.lines[0].kind, MapModel.L_CARRIER)


func test_plantation_chunks_become_zones_once() -> void:
	var s: GameSession = _session()
	var lots: Array = s.state.progress.plantation.lots
	lots.append([2, -3, 0, "hand", Plantation.bits_empty(), 1000])
	lots.append([2, -3, 10, "hand", Plantation.bits_empty(), 1000])
	lots.append([Plantation.AGG_CX, 0, 0, Plantation.AGG_ART, Plantation.bits_empty(), 1000])
	var snap: MapModel.Snapshot = MapModel.collect(s, _inputs())
	assert_eq(snap.zones.size(), 1, "doppelter Chunk und Sammel-Los zählen nicht")
	var z: MapModel.Zone = snap.zones[0]
	assert_eq(z.kind, MapModel.Z_PLANTATION)
	assert_eq(z.rect.position, Vector2(2.0, -3.0) * ForestCells.CHUNK_SIZE)
	assert_eq(z.rect.size, Vector2(ForestCells.CHUNK_SIZE, ForestCells.CHUNK_SIZE))


func test_works_become_zone_storage_and_truck_route() -> void:
	var s: GameSession = _session()
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var w: FactoryWorks = FactoryWorks.new(fd)
	var intake_id: int = w.map.add(FactoryMap.Part.make("intake", 40, 20))
	var store_id: int = w.map.add(FactoryMap.Part.make("storage_s", 50, 20))
	var station: int = w.map.add(FactoryMap.Part.make("truck_station", 60, 20))
	assert_true(intake_id > 0 and store_id > 0 and station > 0)
	w.set_route(station, FactoryLogistics.MARKET_TRADER, 2)
	var path: FactoryLogistics.Path = FactoryLogistics.Path.new()
	path.off_cm = 20000
	path.road_cm = 80000
	w.set_path(station, path)
	s.state.works = w
	var snap: MapModel.Snapshot = MapModel.collect(s, _inputs())
	assert_eq(snap.count(MapModel.K_INTAKE), 1)
	assert_eq(snap.count(MapModel.K_STORAGE), 1)
	assert_eq(snap.count(MapModel.K_STATION), 1)
	var zone: MapModel.Zone = null
	for z: MapModel.Zone in snap.zones:
		if z.kind == MapModel.Z_FACTORY:
			zone = z
	assert_not_null(zone, "Werksgelände")
	for f: MapModel.Feature in snap.features:
		if f.kind in [MapModel.K_INTAKE, MapModel.K_STORAGE, MapModel.K_STATION]:
			assert_true(zone.rect.has_point(f.pos), "%s liegt im Gelände" % f.kind)
	assert_eq(snap.lines.size(), 1)
	assert_eq(snap.lines[0].kind, MapModel.L_TRUCK)
	assert_almost_eq(
		snap.lines[0].pts[3].distance_to(snap.lines[0].pts[1]), 1000.0, 0.5, "10 m Länge"
	)


func test_other_players_appear_with_their_name() -> void:
	var s: GameSession = _session()
	var join: Dictionary = GameCommand.join("Zweite")
	join["player"] = "p-zwei"
	assert_true(s.apply(join).ok)
	s.state.player("p-zwei").x = 70.0
	s.state.player("p-zwei").z = 5.0
	var snap: MapModel.Snapshot = MapModel.collect(s, _inputs())
	assert_eq(snap.count(MapModel.K_PLAYER), 2)
	var others: int = 0
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_PLAYER and not f.is_self:
			others += 1
			assert_eq(f.pos, Vector2(70.0, 5.0))
			assert_ne(f.text, "")
	assert_eq(others, 1)


func test_terrain_points_come_from_the_manifest() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		pending("Geländekarte fehlt")
		return
	var snap: MapModel.Snapshot = MapModel.collect(_session(), _inputs(), map)
	assert_eq(snap.count(MapModel.K_JETTY), 1)
	assert_false(
		MapModel.TERRAIN_POINTS.values().has("village"), "kein Dorf-Marker aus dem Manifest"
	)
	assert_false(MapModel.TERRAIN_POINTS.values().has(MapModel.K_AIRSTRIP), "Piste hat festen Ort")


## Fabrik-Umbau (Paket C, B8): Siedlungs-Marker auf der Werkssiedlung, Piste an ihrem echten Ort
## und erst, wenn die Rodung sie sichtbar macht; kein Holzplatz-Marker.
func test_settlement_and_airstrip_markers_sit_at_their_real_places() -> void:
	var inp: MapModel.Inputs = _inputs()
	var snap: MapModel.Snapshot = MapModel.collect(_session(), inp)
	assert_eq(snap.count(MapModel.K_SETTLEMENT), 1)
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_SETTLEMENT:
			assert_eq(f.pos, Terrain.PAD_CENTER)
	assert_eq(snap.count(MapModel.K_AIRSTRIP), 0, "Piste noch nicht sichtbar (front 140 m)")
	inp.front_rho = Fleet.RUNWAY_MIN_RHO - 1.0
	assert_eq(MapModel.collect(_session(), inp).count(MapModel.K_AIRSTRIP), 0)
	inp.front_rho = Fleet.RUNWAY_MIN_RHO
	snap = MapModel.collect(_session(), inp)
	assert_eq(snap.count(MapModel.K_AIRSTRIP), 1)
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_AIRSTRIP:
			assert_eq(f.pos, Fleet.BASE_RUNWAY)
	assert_false(MapStyle.LEGEND.has("yard"), "kein Holzplatz in der Legende")


func test_legend_lists_what_is_on_the_map() -> void:
	var snap: MapModel.Snapshot = MapModel.collect(_session(), _inputs())
	var kinds: PackedStringArray = MapStyle.legend_kinds(snap)
	assert_true(kinds.has(MapModel.K_BASE) and kinds.has(MapModel.K_SHOP))
	assert_false(kinds.has(MapModel.K_STORAGE))


func test_cluster_groups_close_features_by_priority() -> void:
	var a: MapModel.Feature = MapModel.Feature.new()
	a.kind = MapModel.K_SHOP
	var b: MapModel.Feature = MapModel.Feature.new()
	b.kind = MapModel.K_BASE
	var c: MapModel.Feature = MapModel.Feature.new()
	c.kind = MapModel.K_TRADER
	var feats: Array[MapModel.Feature] = [a, b, c]
	var pts: PackedVector2Array = PackedVector2Array(
		[Vector2(0, 0), Vector2(3, 2), Vector2(200, 0)]
	)
	var groups: Array[PackedInt32Array] = MapStyle.cluster(feats, pts, 20.0)
	assert_eq(groups.size(), 2)
	assert_eq(groups[0][0], 1, "Basislager führt die Gruppe an")
	assert_eq(groups[0].size(), 2)
	assert_eq(groups[1][0], 2)


# --- Geländebild und Einstellung ---------------------------------------------------------


func test_bake_draws_water_land_and_stays_deterministic() -> void:
	var n: int = 33
	var h: PackedFloat32Array = PackedFloat32Array()
	h.resize(n * n)
	for j: int in n:
		for i: int in n:
			# Linke Hälfte unter dem Wasserspiegel (−2,5 m), rechte Hälfte ein Hang.
			h[j * n + i] = -6.0 if i < 16 else float(i - 16) * 4.0
	var map: TerrainMap = TerrainMap.from_heights(h, n, 100.0)
	var a: Image = MapBake.image(map, 0.0, 0.0, 100.0, 32)
	var b: Image = MapBake.image(map, 0.0, 0.0, 100.0, 32)
	assert_eq(a.get_width(), 32)
	assert_eq(a.get_data(), b.get_data(), "gleiche Eingabe, gleiches Bild")
	var water: Color = a.get_pixel(3, 16)
	var land: Color = a.get_pixel(28, 16)
	assert_gt(water.b, water.r, "Wasser ist bläulich")
	assert_gt(land.g, land.b, "Land ist grünlich")
	var top: PackedByteArray = MapBake.bake_rows(map, 0.0, 0.0, 100.0, 32, 0, 8)
	assert_eq(top, a.get_data().slice(0, 8 * 32 * 4), "Bänder ergeben dasselbe Bild")
	assert_eq(MapBake.bake_rows(null, 0.0, 0.0, 100.0, 4, 0, 2).size(), 32, "ohne Gelände leer")


func test_minimap_setting_roundtrip_keeps_other_sections() -> void:
	var path: String = "user://test_map_settings.cfg"
	DirAccess.remove_absolute(path)
	assert_true(MapSettings.load_minimap(path), "Standard: an")
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "volume", 0.5)
	cfg.save(path)
	assert_eq(MapSettings.save_minimap(path, false), OK)
	assert_false(MapSettings.load_minimap(path))
	var back: ConfigFile = ConfigFile.new()
	back.load(path)
	var vol: float = back.get_value("audio", "volume")
	assert_eq(vol, 0.5, "andere Abschnitte bleiben")
	cfg.set_value(MapSettings.SECTION, MapSettings.KEY_MINIMAP, "quatsch")
	cfg.save(path)
	assert_true(MapSettings.load_minimap(path), "falscher Typ: Standard")
	DirAccess.remove_absolute(path)
