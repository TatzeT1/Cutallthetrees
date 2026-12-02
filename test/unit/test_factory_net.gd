extends GutTest
## Netz des Werks (M5.9 Teil 1, Paket A): Knoten, Bandsegmente, Links, Höhen, Brücken, Schleifen,
## inkrementelles Update == kompletter Aufbau, Determinismus.

var fd: DefsFactory3.Factory3Def
var m: FactoryMap


func before_each() -> void:
	fd = Defs.load_file().factory3
	m = FactoryMap.new(fd)


func _put(type: String, cx: int, cz: int, lvl: int = 0, rot: int = 0, mk: int = 1) -> int:
	return m.add(FactoryMap.Part.make(type, cx, cz, lvl, rot, "", mk))


## Annahme (0,0) → Band (0,2), Band (0,3) → Lager (0,4), alles entlang +z.
func _chain() -> PackedInt32Array:
	return PackedInt32Array(
		[
			_put("intake", 0, 0),
			_put("belt", 0, 2),
			_put("belt", 0, 3),
			_put("storage_s", 0, 4),
		]
	)


func test_ports_in_world_space() -> void:
	var id: int = _put("sawmill", 2, 3, 0, 1)
	var ports: Array[FactoryNet.Port] = FactoryNet.ports_of(fd, m.part(id))
	assert_eq(ports.size(), 3)
	assert_eq(ports[0].name, "in", "Eingänge zuerst")
	assert_true(ports[0].is_input)
	assert_eq(ports[0].pos, Vector3i(8, 7, 0))
	assert_eq(ports[0].normal, Vector2i(1, 0))
	assert_eq(ports[1].name, "out_main")
	assert_eq(ports[1].pos, Vector3i(4, 7, 0))
	assert_eq(ports[1].normal, Vector2i(-1, 0))
	assert_false(ports[1].is_input)
	assert_eq(ports[2].name, "out_side")
	assert_eq(FactoryNet.ports_of(fd, FactoryMap.Part.make("nope", 0, 0)).size(), 0)
	var ramp: int = _put("belt_ramp", 10, 10)
	var rp: Array[FactoryNet.Port] = FactoryNet.ports_of(fd, m.part(ramp))
	assert_eq(rp[0].pos.z, 0)
	assert_eq(rp[1].pos.z, 100, "Rampe hebt den Ausgang um 1 m")
	var up: int = _put("belt", 14, 14, 1)
	assert_eq(FactoryNet.ports_of(fd, m.part(up))[0].pos.z, 100, "Ebene 1")


func test_chain_becomes_one_segment() -> void:
	var ids: PackedInt32Array = _chain()
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.nodes, PackedInt32Array([ids[0], ids[3]]))
	assert_eq(net.segments.size(), 1)
	var s: FactoryNet.Segment = net.segments[0]
	assert_eq(s.from_id, ids[0])
	assert_eq(s.from_port, "out_main")
	assert_eq(s.to_id, ids[3])
	assert_eq(s.to_port, "in")
	assert_eq(s.len_u, 480)
	assert_eq(s.mk, 1)
	assert_eq(s.belts, PackedInt32Array([ids[1], ids[2]]))
	assert_eq(s.lanes, PackedInt32Array([0, 0]))
	assert_eq(s.id, ids[1] * 4 * 2)
	assert_false(s.is_link())
	assert_eq(net.segment(s.id), s)
	assert_eq(net.segment_from(ids[0], "out_main"), s)
	assert_eq(net.segment_into(ids[3], "in"), s)
	assert_eq(net.segment_of_belt(ids[2]), s)
	assert_null(net.segment_of_belt(ids[2], 1))
	assert_null(net.segment_from(ids[0], "out_side"), "offener Ausgang")
	assert_null(net.segment(12345))
	assert_true(net.is_node(ids[0]))
	assert_false(net.is_node(ids[1]))
	assert_false(net.is_node(999))
	assert_eq(net.map_rev, m.rev)
	assert_eq(net.last_added, PackedInt64Array([s.id]))
	assert_eq(net.last_removed.size(), 0)
	assert_eq(net.ports_at(ids[1]).size(), 2)
	assert_eq(net.ports_at(999).size(), 0)


func test_peer_of() -> void:
	var ids: PackedInt32Array = _chain()
	var net: FactoryNet = FactoryNet.build(fd, m)
	var out: FactoryNet.Port = net.ports_at(ids[0])[0]
	assert_eq(out.name, "out_main")
	var peer: FactoryNet.Port = net.peer_of(out)
	assert_eq(peer.part_id, ids[1])
	assert_eq(peer.name, "in")
	var free: FactoryNet.Port = net.ports_at(ids[0])[2]
	assert_null(net.peer_of(free), "unverbunden")


func test_direct_link_between_nodes() -> void:
	var a: int = _put("intake", 0, 0)
	var b: int = _put("sawmill", 0, 2)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 1)
	var s: FactoryNet.Segment = net.segments[0]
	assert_true(s.is_link())
	assert_eq(s.len_u, 0)
	assert_eq(s.mk, 0)
	assert_eq(s.from_id, a)
	assert_eq(s.to_id, b)
	assert_eq(s.to_port, "in")
	assert_eq(s.id % 2, 1, "Links haben ungerade IDs")
	assert_eq(net.segment_from(a, "out_main"), s)
	assert_eq(net.segment_into(b, "in"), s)


## Paket D: Kommt hinter einer Direktverbindung (Link) ein dritter Teil dazu, bleibt der Link
## im inkrementellen Netz erhalten (Annahme → Säge → Lager einzeln gesetzt).
func test_incremental_keeps_node_links_when_a_third_part_joins() -> void:
	var net: FactoryNet = FactoryNet.new()
	net._fd = fd
	var ids: PackedInt32Array = PackedInt32Array()
	for t: Array in [["intake", 0], ["sawmill", 2], ["storage_s", 4]]:
		ids.append(_put(t[0] as String, 0, t[1] as int))
		net.update(m, PackedInt32Array([ids[ids.size() - 1]]))
	var full: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 2, "zwei Links")
	assert_eq(net.segments.size(), full.segments.size())
	assert_not_null(net.segment_from(ids[0], "out_main"), "Annahme → Säge")
	assert_not_null(net.segment_from(ids[1], "out_main"), "Säge → Lager")


func test_belt_tier_change_splits_segment() -> void:
	var ids: PackedInt32Array = _chain()
	m.configure(fd, ids[2], "mk", 2)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 2)
	var a: FactoryNet.Segment = net.segment_of_belt(ids[1])
	var b: FactoryNet.Segment = net.segment_of_belt(ids[2])
	assert_eq(a.mk, 1)
	assert_eq(b.mk, 2)
	assert_eq(a.from_id, ids[0])
	assert_eq(a.to_id, ids[2], "Übergabe an das Band anderer Stufe")
	assert_eq(a.to_port, "in")
	assert_eq(b.from_id, ids[1])
	assert_eq(b.from_port, "out_main")
	assert_eq(b.to_id, ids[3])
	assert_eq(a.len_u, 240)


func test_splitter_branches() -> void:
	var intake: int = _put("intake", 0, 0)
	var b1: int = _put("belt", 0, 2)
	var sp: int = _put("splitter", 0, 3)
	var store: int = _put("storage_s", 0, 4)
	var left: int = _put("belt", -1, 3, 0, 1)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.nodes, PackedInt32Array([intake, sp, store]))
	assert_eq(net.segments.size(), 3)
	var into: FactoryNet.Segment = net.segment_into(sp, "in")
	assert_eq(into.belts, PackedInt32Array([b1]))
	assert_eq(into.from_id, intake)
	var main: FactoryNet.Segment = net.segment_from(sp, "out_main")
	assert_true(main.is_link())
	assert_eq(main.to_id, store)
	var out_left: FactoryNet.Segment = net.segment_from(sp, "out_left")
	assert_eq(out_left.belts, PackedInt32Array([left]))
	assert_eq(out_left.to_id, -1, "offenes Ende")
	assert_null(net.segment_from(sp, "out_side"))


func test_ramp_connects_across_height() -> void:
	var ramp: int = _put("belt_ramp", 0, 0)
	var up: int = _put("belt", 0, 2, 1)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 1, "Rampe + Band auf Ebene 1")
	assert_eq(net.segments[0].belts, PackedInt32Array([ramp, up]))
	assert_eq(net.segments[0].len_u, 480 + 240)
	m.remove(up)
	_put("belt", 0, 2, 0)
	var flat: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(flat.segments.size(), 2, "Höhe passt nicht")


func test_bridge_has_two_lanes() -> void:
	var b: int = _put("bridge", 5, 5)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 2)
	assert_eq(net.segments[0].id, b * 4 * 2)
	assert_eq(net.segments[1].id, (b * 4 + 1) * 2)
	assert_not_null(net.segment_of_belt(b, 0))
	assert_not_null(net.segment_of_belt(b, 1))
	assert_eq(net.segments[1].len_u, 240)


func test_belt_loop_is_one_segment() -> void:
	var a: int = _put("belt_curve_l", 0, 0, 0, 2)
	var b: int = _put("belt_curve_l", 1, 0, 0, 3)
	var c: int = _put("belt_curve_l", 1, 1, 0, 0)
	var d: int = _put("belt_curve_l", 0, 1, 0, 1)
	var net: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(net.segments.size(), 1)
	var s: FactoryNet.Segment = net.segments[0]
	assert_eq(s.belts, PackedInt32Array([a, b, c, d]))
	assert_eq(s.from_id, d)
	assert_eq(s.to_id, a)
	assert_eq(s.len_u, 960)


func test_update_chain_edits() -> void:
	var ids: PackedInt32Array = _chain()
	var net: FactoryNet = FactoryNet.build(fd, m)
	var old_id: int = net.segments[0].id
	m.remove(ids[2])
	net.update(m, PackedInt32Array([ids[2]]))
	assert_eq(net.segments.size(), 1)
	assert_eq(net.segments[0].id, old_id, "erstes Band bleibt")
	assert_eq(net.segments[0].to_id, -1)
	assert_eq(net.last_added, PackedInt64Array([old_id]), "verändert")
	assert_eq(net.last_removed.size(), 0)
	assert_eq(net.signature(), FactoryNet.build(fd, m).signature())
	m.remove(ids[1])
	net.update(m, PackedInt32Array([ids[1]]))
	assert_eq(net.segments.size(), 0)
	assert_eq(net.last_removed, PackedInt64Array([old_id]))
	assert_eq(net.signature(), FactoryNet.build(fd, m).signature())
	var again: int = _put("belt", 0, 2)
	net.update(m, PackedInt32Array([again]))
	assert_eq(net.segments.size(), 1)
	assert_eq(net.segments[0].from_id, ids[0])
	assert_eq(net.signature(), FactoryNet.build(fd, m).signature())


func test_update_ignores_unknown_ids() -> void:
	_chain()
	var net: FactoryNet = FactoryNet.build(fd, m)
	var sig: String = net.signature()
	net.update(m, PackedInt32Array([777]))
	assert_eq(net.signature(), sig)
	assert_eq(net.last_added.size(), 0)
	assert_eq(net.last_removed.size(), 0)


## Kleiner deterministischer Zufall nur für den Test (kein randi, kein RNG-Zustand der Spiel-Logik).
func _lcg(state: int) -> int:
	return (state * 1103515245 + 12345) & 0x7fffffff


func test_incremental_equals_full_build_random_edits() -> void:
	var types: PackedStringArray = [
		"belt",
		"belt",
		"belt",
		"belt",
		"belt_curve_l",
		"belt_curve_r",
		"splitter",
		"merger",
		"storage_s",
		"sawmill",
		"intake",
		"belt_ramp",
		"belt_ramp_down",
		"belt_lift",
		"bridge",
		"power_wood",
		"sorter",
		"splitter_overflow",
	]
	var net: FactoryNet = FactoryNet.build(fd, m)
	var st: int = 12345
	var steps_with_segments: int = 0
	for step: int in 500:
		st = _lcg(st)
		var action: int = (st >> 8) % 10
		st = _lcg(st)
		var changed: PackedInt32Array = []
		if action < 6 or m.count() < 4:
			var type: String = types[(st >> 8) % types.size()]
			st = _lcg(st)
			var pos: int = (st >> 8) % 100
			st = _lcg(st)
			var rot: int = (st >> 8) % 4
			st = _lcg(st)
			var lvl: int = 1 if (st >> 8) % 6 == 0 else 0
			st = _lcg(st)
			var mk: int = 1 + (st >> 8) % 3 if type.begins_with("belt") else 1
			var id: int = _put(type, pos % 10, int(pos / 10.0), lvl, rot, mk)
			if id > 0:
				changed.append(id)
		elif action < 9:
			var ids: PackedInt32Array = m.ids()
			var id: int = ids[(st >> 8) % ids.size()]
			if m.remove(id):
				changed.append(id)
		else:
			var ids: PackedInt32Array = m.ids()
			var id: int = ids[(st >> 8) % ids.size()]
			if m.part(id).type == "belt" and m.configure(fd, id, "mk", 1 + (st >> 12) % 4):
				changed.append(id)
		net.update(m, changed)
		if step % 7 == 0 or step > 480:
			assert_eq(net.signature(), FactoryNet.build(fd, m).signature(), "Schritt %d" % step)
		if net.segments.size() > 3:
			steps_with_segments += 1
	assert_gt(steps_with_segments, 100, "der Test baut wirklich ein Netz")
	assert_gt(net.nodes.size(), 3)


func test_batch_update_equals_full_build() -> void:
	var net: FactoryNet = FactoryNet.build(fd, m)
	var ids: PackedInt32Array = _chain()
	ids.append(_put("splitter", 5, 5))
	ids.append(_put("belt", 5, 6))
	net.update(m, ids)
	assert_eq(net.signature(), FactoryNet.build(fd, m).signature())
	m.remove(ids[1])
	m.remove(ids[4])
	net.update(m, PackedInt32Array([ids[1], ids[4]]))
	assert_eq(net.signature(), FactoryNet.build(fd, m).signature())


func test_determinism_and_save_roundtrip() -> void:
	_chain()
	_put("splitter", 5, 5)
	_put("bridge", 8, 8)
	var a: FactoryNet = FactoryNet.build(fd, m)
	var b: FactoryNet = FactoryNet.build(fd, m)
	assert_eq(a.signature(), b.signature())
	var back: FactoryMap = FactoryMap.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())), fd)
	assert_eq(FactoryNet.build(fd, back).signature(), a.signature(), "nach Speichern und Laden")
	assert_eq(FactoryNet.join_ints(PackedInt32Array([3, 1, 2])), "3,1,2")
	assert_ne(a.segments[0].signature(), "")
