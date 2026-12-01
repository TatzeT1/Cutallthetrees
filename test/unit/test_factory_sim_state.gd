extends GutTest
## Item-Simulation: Determinismus (W8), Speichern/Laden, Drehung und Verschiebung,
## Schlaf-Gegenprobe.

var fuel_store: int = 0
var intake: int = 0


## Werk mit Weiche, Sägewerk, Papiermühle, Lager und Heizwerk; liefert die Annahme-ID.
func _scene(rig: SimRig) -> void:
	intake = rig.put("intake", 0, 0)
	rig.belts_z(0, 2, 3)
	rig.put("splitter", 0, 4)
	rig.belts_z(0, 5, 6)
	rig.put("sawmill", 0, 7, 0, "saw")
	rig.belts_z(0, 9, 10, 2)
	rig.put("storage_s", 0, 11)
	rig.put("belt", -1, 4, 1)
	rig.belts_x(4, 1, 2)
	rig.belts_x(8, 2, 3)
	rig.put("pulp", 4, 7, 3, "paper")
	rig.put("belt", 6, 8, 3)
	rig.put("storage_s", 7, 7, 3)
	fuel_store = rig.put("storage_s", -6, 2)
	rig.put("power_wood", -6, 4)
	rig.build()
	rig.sim.store_add(fuel_store, "chips", 100, 0)


func _drive(rig: SimRig, ticks: int, start: int = 0) -> void:
	for t: int in ticks:
		if (start + t) % 4 == 0:
			rig.sim.intake_offer(
				intake, 2500, FactoryNodes.idiv(100 * 2500 * (30 + (start + t) % 17), 1000)
			)
		rig.events.append_array(rig.sim.tick())


func test_same_events_same_digest() -> void:
	var a: SimRig = SimRig.new()
	var b: SimRig = SimRig.new()
	_scene(a)
	_scene(b)
	_drive(a, 1200)
	_drive(b, 1200)
	assert_eq(a.sim.digest(), b.sim.digest())
	assert_eq(a.sim.rates(600), b.sim.rates(600))
	assert_eq(a.events, b.events)
	assert_gt(a.sim.segs.total_items(), 10, "das Werk arbeitet")
	b.sim.intake_offer(intake, 1000, 5000)
	assert_ne(a.sim.digest(), b.sim.digest(), "anderer Befehl, anderer Digest")
	assert_eq(a.sim.digest().length(), 64)


func test_sleeping_nodes_equal_stepping_all() -> void:
	var a: SimRig = SimRig.new()
	var b: SimRig = SimRig.new()
	_scene(a)
	_scene(b)
	b.sim.always_step = true
	for chunk: int in 6:
		_drive(a, 250, chunk * 250)
		_drive(b, 250, chunk * 250)
		assert_eq(a.sim.digest(), b.sim.digest(), "nach %d Takten" % ((chunk + 1) * 250))


func test_save_and_load_mid_run() -> void:
	var a: SimRig = SimRig.new()
	_scene(a)
	_drive(a, 700)
	var text: String = JSON.stringify(a.sim.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	var copy: FactorySim = FactorySim.from_dict(parsed, a.fd, a.net, a.map)
	assert_eq(JSON.stringify(copy.to_dict()), text, "Rundreise identisch")
	assert_eq(copy.digest(), a.sim.digest())
	var b: SimRig = SimRig.new()
	b.fd = a.fd
	b.map = a.map
	b.net = a.net
	b.sim = copy
	_drive(a, 900, 700)
	_drive(b, 900, 700)
	assert_eq(copy.digest(), a.sim.digest(), "gleicher Digest nach dem Weiterlaufen")
	assert_eq(copy.rates(600), a.sim.rates(600))


func test_rotation_and_shift_keep_rates() -> void:
	var base: SimRig = SimRig.new()
	_scene(base)
	_drive(base, 1000)
	for turn: int in [1, 2, 3]:
		var moved: SimRig = SimRig.new()
		moved.turn = turn
		moved.shift = Vector2i(37 * turn, -91 + turn)
		_scene(moved)
		_drive(moved, 1000)
		assert_eq(moved.sim.rates(600), base.sim.rates(600), "Drehung %d" % turn)
		assert_eq(moved.sim.digest(), base.sim.digest(), "Digest bei Drehung %d" % turn)


func test_load_is_tolerant() -> void:
	var rig: SimRig = SimRig.new()
	_scene(rig)
	for junk: Variant in [
		null,
		5,
		"x",
		[],
		{},
		{"seg": 5, "nodes": [[1]], "stats": 7},
		{"seg": [[1, 2, 3, 4], 5], "nodes": [[1, 2, 3, 4, 5, 6], [9999, 0, 0, [], 0, []]]},
		{"nodes": [[intake, 1, 2, [1, 2, 3], 0, [0, 1, [1, 2], 3]]], "power": {"plants": "x"}},
	]:
		var s: FactorySim = FactorySim.from_dict(junk, rig.fd, rig.net, rig.map)
		assert_not_null(s.digest())
		s.tick()


func test_rebuild_with_new_net_object_keeps_items() -> void:
	var rig: SimRig = SimRig.new()
	_scene(rig)
	_drive(rig, 600)
	var before: String = rig.sim.digest()
	rig.sim.rebuild(FactoryNet.build(rig.fd, rig.map))
	assert_eq(
		rig.sim.digest(), before, "komplett neu gebautes Netz: gleiche Teile an gleicher Stelle"
	)
	_drive(rig, 300, 600)
	assert_gt(rig.sim.segs.total_items(), 5)
