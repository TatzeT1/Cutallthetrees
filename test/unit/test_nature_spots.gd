extends GutTest
## NatureSpots (src/core, M5.13): Felsbögen mit Beinen als Hindernis (Durchgang frei), begehbare
## Baumstamm-Brücken über Bächen, Mangroven am Ufer, Würgefeigen mit Faultieren; deterministisch,
## nicht auf Straßen, Gelände oder im Wasser. Gerechnet auf der Blender-Karte.

const SEED: int = 20261128

var t: Terrain
var jp: JungleProps
var _was_enabled: bool = true


func before_all() -> void:
	_was_enabled = Terrain.use_map
	Terrain.use_map = true
	t = Terrain.shared(SEED)
	jp = JungleProps.new()
	jp.compute(t)


func after_all() -> void:
	Terrain.use_map = _was_enabled


func _of(model: String) -> Array[JungleProps.Prop]:
	var out: Array[JungleProps.Prop] = []
	for p: JungleProps.Prop in jp.props:
		if p.model == model:
			out.append(p)
	return out


func test_map_is_used() -> void:
	assert_not_null(t.map, "Test braucht die Karte")


func test_deterministic() -> void:
	var again: JungleProps = JungleProps.new()
	again.compute(t)
	assert_eq(again.props.size(), jp.props.size())
	assert_eq(again.bridges.size(), jp.bridges.size())
	for i: int in jp.props.size():
		assert_eq(again.props[i].model, jp.props[i].model)
		assert_eq(again.props[i].x, jp.props[i].x)


func test_counts() -> void:
	var arches: int = _of("rock_arch_a").size() + _of("rock_arch_b").size()
	assert_between(arches, 2, 40, "Felsbögen")
	assert_between(_of("strangler_fig").size(), 8, 200, "Würgefeigen")
	assert_between(_of("mangrove_roots").size(), 10, 1500, "Mangroven")
	assert_between(_of("log_bridge").size(), 1, NatureSpots.BRIDGE_MAX_COUNT, "Brücken")
	assert_eq(_of("log_bridge").size(), jp.bridges.size(), "je Brücke eine Fläche")
	assert_gt(_of("sloth_hanging").size(), 1, "Faultiere")


func test_arch_legs_collide_and_passage_is_free() -> void:
	var legs: int = 0
	for a: JungleProps.Prop in _of("rock_arch_a") + _of("rock_arch_b"):
		var side: Vector2 = Vector2(cos(a.yaw), -sin(a.yaw))
		var c: Vector2 = Vector2(a.x, a.z)
		# Die Mitte des Durchgangs steht in keinem Hindernis-Kreis.
		for i: int in jp.near(c.x, c.y, 0.2):
			assert_false(jp.props[i].model == "arch_leg", "Durchgang frei")
		var found: int = 0
		for i: int in jp.near(c.x, c.y, 12.0):
			var q: JungleProps.Prop = jp.props[i]
			if q.model == "arch_leg":
				found += 1
				assert_almost_eq(absf((Vector2(q.x, q.z) - c).dot(side)), absf(_leg_x(a)), 0.01)
		assert_eq(found, 2, "zwei Beine")
		legs += found
	assert_gt(legs, 3)


func _leg_x(a: JungleProps.Prop) -> float:
	var kind_x: float = (
		NatureSpots.ARCHES[0]["leg_x"]
		if a.model == "rock_arch_a"
		else NatureSpots.ARCHES[1]["leg_x"]
	)
	return kind_x * a.scale


func test_player_walks_through_arch_but_not_through_leg() -> void:
	var a: JungleProps.Prop = (
		_of("rock_arch_a")[0] if not _of("rock_arch_a").is_empty() else _of("rock_arch_b")[0]
	)
	var fwd: Vector2 = Vector2(sin(a.yaw), cos(a.yaw))
	var side: Vector2 = Vector2(cos(a.yaw), -sin(a.yaw))
	var c: Vector2 = Vector2(a.x, a.z)
	var obstacles: PackedVector3Array = PackedVector3Array()
	for i: int in jp.near(c.x, c.y, 14.0):
		var q: JungleProps.Prop = jp.props[i]
		obstacles.append(Vector3(q.x, q.z, q.hit))
	assert_gt(obstacles.size(), 1, "Beine als Hindernisse")
	# Durch die Mitte: Ziel hinter dem Bogen erreichbar.
	var through: Vector2 = _walk(c - fwd * 8.0, fwd, obstacles)
	assert_gt((through - c).dot(fwd), 6.0, "durch den Durchgang")
	# Gegen ein Bein: bleibt davor stehen.
	var leg: Vector2 = c + side * _leg_x(a)
	var blocked: Vector2 = _walk(leg - fwd * 8.0, fwd, obstacles)
	assert_lt((blocked - leg).dot(fwd), 0.0, "Bein hält auf")


func _walk(from: Vector2, dir: Vector2, obstacles: PackedVector3Array) -> Vector2:
	var motion: PlayerMotion = PlayerMotion.new()
	motion.pos = Vector3(from.x, t.height(from.x, from.y), from.y)
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	# Blickrichtung (sin yaw, cos yaw) wie der Durchgang: yaw so, dass −z vorwärts auf dir zeigt.
	it.yaw = atan2(-dir.x, -dir.y)
	for _i: int in 150:
		motion.step(it, 1.0 / 30.0, obstacles)
	return Vector2(motion.pos.x, motion.pos.z)


func test_keeps_roads_sites_and_water_free() -> void:
	var spokes: PackedFloat64Array = ClearingPattern.spoke_angles_for(SEED)
	for p: JungleProps.Prop in _of("rock_arch_a") + _of("rock_arch_b") + _of("strangler_fig"):
		var r: float = Vector2(p.x, p.z).length()
		assert_gt(r, Terrain.FLAT_RADIUS, "%s nicht im Basislager" % p.model)
		assert_false(SiteKeepout.blocked(p.x, p.z, 4.0), "%s nicht auf Sperrflächen" % p.model)
		assert_eq(t.water_depth(p.x, p.z), 0.0, "%s nicht im Wasser" % p.model)
		assert_false(t.map.on_path(p.x, p.z), "%s nicht auf Wegen" % p.model)
		for s: float in spokes:
			var d: float = wrapf(atan2(p.z, p.x) - s, -PI, PI)
			if absf(d) < PI * 0.5:
				assert_gt(absf(r * sin(d)), p.block + 8.0, "%s nicht auf der Straße" % p.model)


func test_bridges_span_a_gap_and_are_walkable() -> void:
	assert_gt(jp.bridges.size(), 0, "mindestens eine Brücke")
	for b: NatureSpots.Bridge in jp.bridges:
		var dir: Vector2 = Vector2(cos(b.yaw), -sin(b.yaw))
		var c: Vector2 = Vector2(b.x, b.z)
		var ha: float = t.height(c.x - dir.x * 5.4, c.y - dir.y * 5.4)
		var hb: float = t.height(c.x + dir.x * 5.4, c.y + dir.y * 5.4)
		assert_lt(absf(ha - hb), NatureSpots.BRIDGE_MAX_DELTA + 0.01, "Enden etwa gleich hoch")
		assert_lt(t.height(c.x, c.y), minf(ha, hb) - 0.5, "Lücke unter der Brücke")
		assert_between(b.top, minf(ha, hb), maxf(ha, hb) + 0.6, "Oberkante über den Ufern")
		assert_eq(t.water_depth(c.x - dir.x * 5.4, c.y - dir.y * 5.4), 0.0, "Ende an Land")
		assert_eq(t.water_depth(c.x + dir.x * 5.4, c.y + dir.y * 5.4), 0.0, "Ende an Land")
	# Die Fläche trägt den Spieler über der Lücke.
	var b0: NatureSpots.Bridge = jp.bridges[0]
	var list: PackedFloat32Array = NatureSpots.floors(jp, 0.0, 0.0)
	assert_eq(WallBoxes.floor_count(list), jp.bridges.size())
	var mid: Vector2 = Vector2(b0.x, b0.z)
	var sup: float = WallBoxes.support(list, mid, PlayerMotion.FOOT_RADIUS, b0.top + 0.5)
	assert_almost_eq(sup, b0.top, 0.05, "Mitte trägt")
	assert_gt(sup, t.height(mid.x, mid.y) + 0.5, "über dem Bachbett")
	# Verschobener Ursprung verschiebt die Fläche mit.
	var shifted: PackedFloat32Array = NatureSpots.floors(jp, 100.0, 50.0)
	assert_almost_eq(shifted[0], list[0] - 100.0, 0.01)
	assert_almost_eq(shifted[1], list[1] - 50.0, 0.01)


func test_player_can_cross_bridge() -> void:
	var b: NatureSpots.Bridge = jp.bridges[0]
	var dir: Vector2 = Vector2(cos(b.yaw), -sin(b.yaw))
	var start: Vector2 = Vector2(b.x, b.z) - dir * 8.0
	var motion: PlayerMotion = PlayerMotion.new()
	motion.ground = PlayerMotion.TerrainGround.new(t, WorldOrigin.new())
	motion.pos = Vector3(start.x, t.height(start.x, start.y), start.y)
	var floors: PackedFloat32Array = NatureSpots.floors(jp, 0.0, 0.0)
	var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
	it.move = Vector2(0.0, 1.0)
	it.yaw = atan2(-dir.x, -dir.y)
	var peak: float = -INF
	for _i: int in 240:
		motion.step(it, 1.0 / 30.0, PackedVector3Array(), PackedFloat32Array(), floors)
		peak = maxf(peak, motion.pos.y)
	var across: float = (Vector2(motion.pos.x, motion.pos.z) - Vector2(b.x, b.z)).dot(dir)
	assert_gt(across, 6.0, "drüben angekommen")
	assert_gt(peak, t.height(b.x, b.z) + 0.8, "ging über der Lücke")


func test_mangroves_stand_at_the_waterline() -> void:
	var near: int = 0
	for m: JungleProps.Prop in _of("mangrove_roots"):
		var sd: float = t.map.shore_distance(m.x, m.z)
		assert_between(sd, NatureSpots.MANGROVE_SHORE.x - 0.01, NatureSpots.MANGROVE_SHORE.y + 0.01)
		assert_true(m.forest, "Baumart: verschwindet mit der Rodung")
		assert_gt(m.hit, 0.0)
		near += 1
	assert_gt(near, 0)


func test_sloths_hang_in_figs() -> void:
	var figs: Array[JungleProps.Prop] = _of("strangler_fig")
	for s: JungleProps.Prop in _of("sloth_hanging"):
		var best: float = INF
		for f: JungleProps.Prop in figs:
			best = minf(best, Vector2(f.x - s.x, f.z - s.z).length())
		assert_lt(best, 2.5, "Faultier am Stamm einer Feige")
		assert_true(s.forest)
		assert_eq(s.hit, 0.0, "keine Kollision")
