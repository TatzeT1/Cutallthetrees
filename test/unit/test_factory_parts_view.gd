extends GutTest
## Werk in der Welt (M5.9 Teil 2, Paket E): Ausrichtung der Modelle zu den Ports der Karte,
## MultiMesh-Zahlen, Nah/Fern je Bauteil, Bandwege und Interpolation der Teile (deterministisch).

var fd: DefsFactory3.Factory3Def


func before_each() -> void:
	fd = Defs.load_file().factory3


func _demo(kind: String) -> FactoryDemo:
	var d: FactoryDemo = FactoryDemo.make(kind, fd, 50, -30)
	assert_not_null(d, "Demo %s" % kind)
	return d


# --- Ausrichtung -----------------------------------------------------------------------------


func _check_ports(type: String, rot: int) -> void:
	var def: DefsFactory3.PartDef = fd.part(type)
	if not FactoryMeshes.exists(def.model):
		return
	var p: FactoryMap.Part = FactoryMap.Part.make(type, 3, 5, 0, rot)
	var xf: Transform3D = FactoryGeo.model_xf(fd, p, 0.0)
	var emp: Dictionary[String, Vector3] = FactoryMeshes.empties(def.model)
	var mirror: bool = FactoryGeo.mirrored(type)
	for port: String in def.ports:
		var model_port: String = port
		if FactoryGeo.TURNED.has(type):
			model_port = "out_main" if port == "in" else "in"
		if not emp.has(model_port):
			continue
		var w: Vector3 = FactoryGeo.empty_world(xf, emp[model_port], mirror)
		var want: Vector2 = FactoryGeo.port_world(fd, p, port)
		assert_almost_eq(w.x, want.x, 0.06, "%s rot %d Port %s x" % [type, rot, port])
		assert_almost_eq(w.z, want.y, 0.06, "%s rot %d Port %s z" % [type, rot, port])


func test_models_line_up_with_ports() -> void:
	for type: String in [
		"sawmill",
		"intake",
		"merger",
		"splitter",
		"belt",
		"belt_curve_r",
		"belt_curve_l",
		"belt_ramp",
		"belt_ramp_down",
		"debarker",
		"pulp",
		"storage_s",
		"storage_l",
		"truck_station",
		"sell_point",
		"foundation",
		"chipper",
		"board_press",
	]:
		for rot: int in 4:
			_check_ports(type, rot)


func test_world_frame_is_not_mirrored() -> void:
	# Front +Y des Kartenrahmens liegt im Weltrahmen bei −z (wie die Modellfront im Import):
	# Drehung 0 hat keine Spiegelung, die Linkskurve ist die einzige gespiegelte Form.
	var p: FactoryMap.Part = FactoryMap.Part.make("sawmill", 3, 5, 0, 0)
	var xf: Transform3D = FactoryGeo.model_xf(fd, p, 0.0)
	assert_gt(xf.basis.determinant(), 0.0, "Drehung ohne Spiegelung")
	assert_almost_eq((xf.basis * Vector3(0, 0, -1)).z, -1.0, 0.001, "Modellfront nach −z")
	assert_eq(FactoryGeo.mirrored("sawmill"), false)
	assert_eq(FactoryGeo.mirrored("belt_curve_l"), true)
	var out: Vector2 = FactoryGeo.port_world(fd, p, "out_main")
	var inp: Vector2 = FactoryGeo.port_world(fd, p, "in")
	assert_lt(out.y, inp.y, "Ausgang liegt vor dem Eingang (−z)")
	assert_eq(FactoryWorks.cell_world(3, 5), Vector2(7.0, -11.0))


# --- Bandwege --------------------------------------------------------------------------------


func test_belt_points_connect_ports() -> void:
	for type: String in ["belt", "belt_curve_r", "belt_curve_l", "belt_ramp"]:
		for rot: int in 4:
			var p: FactoryMap.Part = FactoryMap.Part.make(type, 2, 2, 0, rot)
			var pts: PackedVector3Array = FactoryGeo.belt_points(fd, p, 0, 0.0)
			assert_gt(pts.size(), 1, "%s hat einen Weg" % type)
			var a: Vector2 = FactoryGeo.port_world(fd, p, "in")
			var b: Vector2 = FactoryGeo.port_world(fd, p, "out_main")
			assert_almost_eq(
				Vector2(pts[0].x, pts[0].z).distance_to(a), 0.0, 0.01, type + " Anfang"
			)
			var last: Vector3 = pts[pts.size() - 1]
			assert_almost_eq(Vector2(last.x, last.z).distance_to(b), 0.0, 0.01, type + " Ende")


func test_path_sample_is_monotonic() -> void:
	var d: FactoryDemo = _demo("saw")
	d.run(200)
	var found: int = 0
	for s: int in d.core.segs.seg_id.size():
		if d.core.segs.belts[s].is_empty():
			continue
		var path: FactoryGeo.Path = FactoryGeo.segment_path(
			fd,
			d.map,
			d.core.segs.belts[s],
			d.core.segs.belt_len[s],
			d.core.segs.belt_lane[s],
			Callable()
		)
		found += 1
		assert_eq(path.pts.size(), path.u.size())
		for i: int in range(1, path.u.size()):
			assert_true(path.u[i] >= path.u[i - 1], "u wächst")
		var end: Vector3 = path.sample(float(d.core.segs.len_u[s]))[0]
		var start: Vector3 = path.sample(0.0)[0]
		assert_gt(end.distance_to(start), 0.1, "Weg hat Ausdehnung")
	assert_gt(found, 3, "Segmente gefunden")


# --- MultiMesh-Zahlen, Nah/Fern --------------------------------------------------------------


func _view(d: FactoryDemo) -> FactoryPartsView:
	var v: FactoryPartsView = FactoryPartsView.new()
	add_child_autofree(v)
	v.bind(d.map, d.core, fd)
	return v


func test_multimesh_counts_match_parts() -> void:
	var d: FactoryDemo = _demo("saw")
	var v: FactoryPartsView = _view(d)
	var mid: Vector3 = Vector3(110.0, 1.7, 40.0)
	v.update(0.1, mid)
	var t: Vector2i = v.tier_counts()
	assert_eq(t.x + t.y, d.map.count(), "jedes Teil in genau einem MultiMesh")
	assert_eq(t.y, 0, "nah am Werk nichts fern")
	var s: Dictionary = v.stats()
	var tris: int = s["tris"]
	var draws: int = s["draws"]
	assert_gt(tris, 0)
	assert_lt(draws, 120, "wenige Draw-Calls")


func test_far_tier_beyond_range() -> void:
	var d: FactoryDemo = _demo("saw")
	var v: FactoryPartsView = _view(d)
	v.update(0.1, Vector3(110.0, 1.7, 900.0))
	var t: Vector2i = v.tier_counts()
	assert_eq(t.x, 0, "weit weg nichts nah")
	assert_eq(t.y, d.map.count(), "alles fern")


func test_near_far_per_part() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var a: int = m.add(FactoryMap.Part.make("sawmill", 0, 0, 0, 0, "saw"))
	var b: int = m.add(FactoryMap.Part.make("sawmill", 100, 0, 0, 0, "saw"))
	assert_true(a > 0 and b > 0)
	var net: FactoryNet = FactoryNet.build(fd, m)
	var sim: FactorySim = FactorySim.new(fd, net, m)
	var v: FactoryPartsView = FactoryPartsView.new()
	add_child_autofree(v)
	v.bind(m, sim, fd)
	v.update(0.1, Vector3(2.0, 1.7, 2.0))
	assert_eq(v.tier_counts(), Vector2i(1, 1), "eine Säge nah, die andere (200 m) fern")
	v.update(0.1, Vector3(200.0, 1.7, 2.0))
	assert_eq(
		v.tier_counts(), Vector2i(1, 1), "bewegt: ohne neue Einsortierung gleich (< 16 m nicht)"
	)
	v.resort(Vector3(200.0, 1.7, 2.0))
	assert_eq(v.tier_counts(), Vector2i(1, 1), "jetzt nah an B")


func test_missing_models_get_placeholders() -> void:
	var d: FactoryDemo = _demo("saw")
	var v: FactoryPartsView = _view(d)
	v.update(0.1, Vector3(110.0, 1.7, 40.0))
	for p: FactoryMap.Part in d.map.parts_sorted():
		assert_true(v.xf_of(p.id).origin != Vector3.ZERO, "Teil %s hat Lage" % p.type)


# --- Teile auf Bändern: Zuordnung und Interpolation -----------------------------------------


func test_align_matches_removed_head() -> void:
	var prv: PackedInt32Array = [400, 340, 280, 220]
	var cur: PackedInt32Array = [346, 286, 226, 6]
	# Kopf (400) verließ das Segment, ein neues Teil kam hinten dazu; Tempo 6.
	assert_eq(FactoryItemsView.align(prv, cur, 6), 1)
	var same: PackedInt32Array = [400, 340]
	assert_eq(FactoryItemsView.align(same, same, 6), 0, "Stau: nichts bewegt")


func _items(d: FactoryDemo) -> FactoryItemsView:
	var v: FactoryItemsView = FactoryItemsView.new()
	add_child_autofree(v)
	v.bind(d.map, d.core, fd)
	v.prepare_all()
	return v


func test_interpolation_is_deterministic_and_continuous() -> void:
	var d: FactoryDemo = _demo("saw")
	d.run(300)
	var eye: Vector3 = Vector3(105.0, 1.7, 40.0)
	var v: FactoryItemsView = _items(d)
	v.update(0.0, eye)
	d.tick()
	v.update(0.0, eye)
	var moved: int = 0
	var still: int = 0
	var slots: int = d.core.segs.seg_id.size()
	for s: int in slots:
		var n: int = d.core.segs.items[s].size()
		for i: int in mini(n, 4):
			var p0: Vector3 = v.item_position(s, i, 0.0)
			var p1: Vector3 = v.item_position(s, i, 1.0)
			var ph: Vector3 = v.item_position(s, i, 0.5)
			if p0 == Vector3.INF:
				continue
			# Schritt höchstens ein Tempo (E → m: 120 E je m).
			var max_m: float = float(d.core.segs.speed[s]) / 120.0 * 1.5 + 0.01
			assert_lt(p0.distance_to(p1), max_m, "Schritt klein")
			assert_almost_eq(ph.distance_to((p0 + p1) * 0.5), 0.0, 0.2, "Mitte liegt dazwischen")
			if p0.distance_to(p1) > 0.001:
				moved += 1
			else:
				still += 1
			# gleicher Aufruf, gleiches Ergebnis
			assert_eq(v.item_position(s, i, 0.5), ph)
	assert_gt(moved + still, 0, "Teile in Sichtweite")
	assert_gt(moved, 0, "Teile bewegen sich")


func test_jam_items_stand_still() -> void:
	var d: FactoryDemo = _demo("jam")
	d.run(900)
	var eye: Vector3 = Vector3(105.0, 1.7, 40.0)
	var v: FactoryItemsView = _items(d)
	v.update(0.0, eye)
	d.tick()
	v.update(0.0, eye)
	var checked: int = 0
	for s: int in d.core.segs.seg_id.size():
		var gp: PackedInt32Array = d.core.segs.gaps[s]
		# Segment ganz gestaut: keine Lücke außer Kopfabstand 0.
		var all_zero: bool = not gp.is_empty()
		for g: int in gp:
			if g != 0:
				all_zero = false
		if not all_zero:
			continue
		for i: int in gp.size():
			var p0: Vector3 = v.item_position(s, i, 0.0)
			var p1: Vector3 = v.item_position(s, i, 1.0)
			if p0 == Vector3.INF:
				continue
			checked += 1
			assert_almost_eq(p0.distance_to(p1), 0.0, 0.001, "gestautes Teil steht")
	assert_gt(checked, 0, "gestautes Segment gefunden")


func test_items_lod_caps() -> void:
	var d: FactoryDemo = _demo("saw")
	d.run(400)
	var v: FactoryItemsView = _items(d)
	v.update(0.1, Vector3(105.0, 1.7, 40.0))
	var sh: Vector2i = v.shown()
	assert_lt(sh.x, FactoryItemsView.MAX_FULL + 1)
	assert_lt(sh.y, FactoryItemsView.MAX_BOX + 1)
	assert_gt(sh.x + sh.y, 0, "Teile gezeichnet")
	v.update(0.1, Vector3(5000.0, 1.7, 5000.0))
	d.tick()
	v.update(0.1, Vector3(5000.0, 1.7, 5000.0))
	assert_eq(v.shown(), Vector2i.ZERO, "weit weg keine Teile")


func test_fx_lamps_follow_status() -> void:
	var d: FactoryDemo = _demo("saw")
	d.run(400)
	var parts: FactoryPartsView = _view(d)
	parts.update(0.1, Vector3(110.0, 1.7, 40.0))
	var fx: FactoryFxView = FactoryFxView.new()
	add_child_autofree(fx)
	fx.bind(d.map, d.core, fd, parts)
	fx.update(0.5, Vector3(110.0, 1.7, 40.0))
	var saws: int = 0
	for p: FactoryMap.Part in d.map.parts_sorted():
		if p.type == "sawmill":
			saws += 1
			var s: int = d.core.slot_of[p.id]
			var want: Color = FactoryFxView.STATUS_COLORS[d.core.m_stat[s]]
			assert_eq(fx.lamp_color(p.id), want, "Leuchte zeigt den Zustand")
	assert_eq(saws, 2)
