extends GutTest
## Sperrflächen des Basislagers (Playtest-Runde 2, Paket Q, H7): Stümpfe, liegende Stämme und
## Steine sparen Gebäude, Fahnenmast, Landeplätze, Windsack, Parkplatz, Flugfeld und
## Werksgelände aus ([SiteKeepout], [ForestChunkBuilder], [ForestCells]).

var cells: ForestCells


func before_all() -> void:
	cells = ForestState.make_cells(ForestState.DEFAULT_SEED, Concession.new())


func test_every_building_has_a_footprint_and_blocks_its_center() -> void:
	var boxes: PackedFloat32Array = SiteKeepout.boxes()
	assert_eq(WallBoxes.count(boxes), SiteKeepout.BUILDINGS.size())
	for e: Array in SiteKeepout.BUILDINGS:
		var fp: PackedFloat32Array = SiteKeepout.footprint(str(e[0]))
		assert_eq(fp.size(), WallBoxes.STRIDE, str(e[0]))
		assert_true(SiteKeepout.blocked(fp[0], fp[1]), "%s sperrt seine Mitte" % e[0])
	assert_false(SiteKeepout.blocked(300.0, -300.0), "freie Rodung weit weg")
	assert_true(SiteKeepout.blocked(Fleet.BASE_RUNWAY.x, Fleet.BASE_RUNWAY.y), "Flugfeld")
	assert_true(SiteKeepout.blocked(Fleet.PARK_PAD_CENTER.x, Fleet.PARK_PAD_CENTER.y), "Parkplatz")


## Fabrik-Umbau (Paket C): Baubüro, Tankstelle, Holzlager und Hangar stehen nicht mehr; Wachturm,
## Landeplätze und Windsack bleiben.
func test_removed_site_buildings_are_gone() -> void:
	for gone: String in ["SiteOffice", "FuelStation", "LogYard", "Hangar"]:
		assert_eq(SiteKeepout.footprint(gone).size(), 0, "%s ist keine Kulisse mehr" % gone)
	for kept: String in ["Watchtower", "Helipad0", "Helipad1", "Windsock"]:
		assert_eq(SiteKeepout.footprint(kept).size(), WallBoxes.STRIDE, "%s bleibt" % kept)
	assert_eq(SiteKeepout.BUILDINGS.size(), 4)


## Wachturm: Ein Stumpf dicht an der Wand ist gesperrt, ein Stamm, der durch den Turm ragen
## würde, auch; drei Meter weiter ist frei.
func test_watchtower_is_kept_free() -> void:
	var fp: PackedFloat32Array = SiteKeepout.footprint("Watchtower")
	var along: Vector2 = Vector2(fp[5], fp[4])
	var edge: Vector2 = Vector2(fp[0], fp[1]) + along * (fp[3] + 0.4)
	assert_true(SiteKeepout.stump_blocked(edge.x, edge.y, 1.0), "Stumpf an der Wand")
	var far: Vector2 = Vector2(fp[0], fp[1]) + along * (fp[3] + 3.0)
	assert_false(SiteKeepout.stump_blocked(far.x, far.y, 1.0), "3 m weiter frei")


## Kern-Abnahme: In den Chunks um das Basislager liegt kein sichtbarer Stumpf und kein sichtbarer
## Stamm (Größe > 0) in einer Sperrfläche (Sperrflächen ∩ Stumpf/Stamm = ∅).
func test_no_visible_stump_or_log_inside_keepout() -> void:
	var b: ForestChunkBuilder = ForestChunkBuilder.new()
	b.cells = cells
	b.stump_kinds = 2
	var stumps: int = 0
	var logs: int = 0
	var hidden: int = 0
	for cz: int in range(-3, 3):
		for cx: int in range(-3, 3):
			var key: Vector2i = Vector2i(cx, cz)
			var built: ForestChunkBuilder.Built = b.build(key)
			var ox: float = ForestCells.chunk_center_x(key)
			var oz: float = ForestCells.chunk_center_z(key)
			for buf: PackedFloat32Array in built.stump_bufs:
				for o: int in range(0, buf.size(), ForestChunkBuilder.FLOATS_T):
					var s: float = Vector3(buf[o], buf[o + 4], buf[o + 8]).length()
					if s <= 0.0:
						hidden += 1
						continue
					stumps += 1
					var at: Vector2 = Vector2(buf[o + 3] + ox, buf[o + 11] + oz)
					assert_false(
						SiteKeepout.stump_blocked(at.x, at.y, s),
						"Stumpf in Sperrfläche bei %s" % at
					)
			var lb: PackedFloat32Array = built.log_buf
			for o: int in range(0, lb.size(), ForestChunkBuilder.FLOATS_T):
				var dir: Vector3 = Vector3(lb[o], lb[o + 4], lb[o + 8])
				var s: float = dir.length()
				if s <= 0.0:
					hidden += 1
					continue
				logs += 1
				var fall: Vector2 = Vector2(dir.x, dir.z).normalized()
				var mid: Vector2 = Vector2(lb[o + 3] + ox, lb[o + 11] + oz)
				var stump: Vector2 = mid - fall * SiteKeepout.LOG_OFFSET * s
				assert_false(
					SiteKeepout.log_blocked(stump.x, stump.y, fall, s),
					"Stamm in Sperrfläche bei %s" % mid
				)
				var half: float = SiteKeepout.LOG_LENGTH * 0.5 * s
				for p: Vector2 in [mid, mid + fall * half, mid - fall * half]:
					assert_false(
						WallBoxes.hits(SiteKeepout.boxes(), p, SiteKeepout.LOG_RADIUS * s),
						"Stammteil in einem Gebäude bei %s" % p
					)
	assert_gt(stumps, 500, "genug Stümpfe geprüft")
	assert_gt(logs, 30, "genug Stämme geprüft")
	assert_gt(hidden, 0, "am Basislager werden Stümpfe bzw. Stämme ausgespart")


func test_no_rock_inside_keepout() -> void:
	var found: int = 0
	for gz: int in range(-40, 40):
		for gx: int in range(-40, 40):
			var rk: ForestCells.RockInfo = cells.rock_at(gx, gz)
			if rk == null:
				continue
			found += 1
			assert_false(SiteKeepout.blocked(rk.wx, rk.wz, rk.radius()), "Stein bei %s" % [rk.wx])
	assert_gt(found, 0, "Steine in der Umgebung")


## Die Grundrisse im Core decken die Modelle ab, die [BaseBuildings] aufstellt (Ecken des
## Hüllquaders jedes Modells liegen im gedrehten Rechteck, 10 cm Spiel).
func test_footprints_cover_building_models() -> void:
	var b: BaseBuildings = BaseBuildings.new()
	add_child_autofree(b)
	b.build(null)
	for e: Array in SiteKeepout.BUILDINGS:
		var n: Node3D = b.node_of(str(e[0]))
		if n == null:
			continue
		n.visible = true
		var box: AABB = VehicleModels.visible_bounds(n)
		var fp: PackedFloat32Array = SiteKeepout.footprint(str(e[0]))
		var c: float = fp[4]
		var s: float = fp[5]
		for k: int in 4:
			var corner: Vector3 = Vector3(
				box.position.x + box.size.x * float(k & 1),
				0.0,
				box.position.z + box.size.z * float((k >> 1) & 1)
			)
			var w: Vector3 = n.transform * corner
			var dx: float = w.x - fp[0]
			var dz: float = w.z - fp[1]
			var lx: float = dx * c - dz * s
			var lz: float = dx * s + dz * c
			assert_true(
				absf(lx) <= fp[2] + 0.1 and absf(lz) <= fp[3] + 0.1,
				"%s: Ecke %s liegt im Grundriss" % [e[0], w]
			)
		assert_gt(b.needed_radius(str(e[0])), Vector2(fp[0], fp[1]).length() + fp[2])
