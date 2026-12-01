extends GutTest
## Holzlogistik-Logik (M5.8 Teil B2, `docs/FORTSCHRITT.md` 6): Kapazität, Rückstand, Notabholung,
## Bisektion, Hand-Polter, Front-Polter, Spielstand.

var h: DefsProgress.HaulersDef


func before_all() -> void:
	h = Defs.load_file().progress.haulers


func _lin(rate: float) -> Callable:
	return func(t: float) -> float: return rate * t


func test_capacity() -> void:
	var crews: Dictionary = {"carrier": 10, "forwarder": 2, "truck": 1}
	var expected: float = 0.0
	for k: DefsProgress.HaulerKind in h.kinds:
		expected += k.rate_at(50.0) * float(crews.get(k.id, 0) as int)
	assert_almost_eq(LogPiles.capacity(h, crews, 1.0, 50.0), expected, 1e-9)
	assert_almost_eq(LogPiles.capacity(h, crews, 1.5, 50.0), expected * 1.5, 1e-9)
	assert_eq(LogPiles.capacity(h, {}, 1.0), 0.0)
	assert_eq(LogPiles.capacity(h, {}, INF), 0.0, "keine Abholer: 0 statt NaN")


func test_rate_formula_and_defaults() -> void:
	var c: DefsProgress.HaulerKind = DefsProgress.HaulerKind.new()
	c.load_st = 2.0
	c.speed_mps = 2.0
	c.handle_s = 10.0
	assert_almost_eq(c.rate_at(0.0), 0.2, 1e-12)
	assert_almost_eq(c.rate_at(10.0), 2.0 / 20.0, 1e-12, "2·10/2 + 10 = 20 s je Fahrt")
	assert_almost_eq(c.log_time(10.0), 10.0, 1e-12)


func test_capacity_falls_with_distance() -> void:
	var crews: Dictionary = {"carrier": 10, "forwarder": 2, "truck": 1}
	var prev: float = INF
	for d: float in [0.0, 10.0, 100.0, 1000.0]:
		var cap: float = LogPiles.capacity(h, crews, 1.0, d)
		assert_lt(cap, prev, "weiter weg = weniger Stämme/s")
		prev = cap
	# Träger verlieren am meisten, der Lkw am wenigsten (Relativleistung 1000 m zu 10 m).
	var carrier_loss: float = h.kind("carrier").rate_at(1000.0) / h.kind("carrier").rate_at(10.0)
	var truck_loss: float = h.kind("truck").rate_at(1000.0) / h.kind("truck").rate_at(10.0)
	assert_lt(carrier_loss, truck_loss)


func _proposed() -> DefsProgress.HaulersDef:
	var d: DefsProgress.HaulersDef = DefsProgress.HaulersDef.new()
	d.enabled = true
	for spec: Array in [
		["carrier", 2.0, 1.5, 5.0, 60],
		["forwarder", 24.0, 5.0, 45.0, 60],
		["truck", 120.0, 20.0, 120.0, 48]
	]:
		var k: DefsProgress.HaulerKind = DefsProgress.HaulerKind.new()
		k.id = spec[0] as String
		k.load_st = spec[1] as float
		k.speed_mps = spec[2] as float
		k.handle_s = spec[3] as float
		k.max_count = spec[4] as int
		d.kinds.append(k)
	return d


func test_far_front_needs_trucks() -> void:
	# Produktion 13 St/s bei 1200 m: Träger- und Rückezug-Maximum reichen nicht, Lkw schon.
	var p: DefsProgress.HaulersDef = _proposed()
	var need: float = 13.0
	assert_lt(LogPiles.capacity(p, {"carrier": 60}, 1.0, 1200.0), need)
	assert_lt(LogPiles.capacity(p, {"forwarder": 60}, 1.0, 1200.0), need)
	assert_gt(LogPiles.capacity(p, {"truck": 48}, 1.0, 1200.0), need)
	# Nah am Lager reichen wenige Träger für kleine Produktion (0,27 St/s bei 48 m).
	assert_gt(LogPiles.capacity(p, {"carrier": 10}, 1.0, 48.0), 0.27)
	# Rückezüge tragen die mittlere Strecke (4,5 St/s bei 196 m), Träger nicht.
	assert_gt(LogPiles.capacity(p, {"forwarder": 30}, 1.0, 196.0), 4.5)
	assert_lt(LogPiles.capacity(p, {"carrier": 60}, 1.0, 196.0), 4.5)


func test_capacity_mixed_blends_by_stock() -> void:
	var crews: Dictionary = {"carrier": 4, "truck": 1}
	var front_only: float = LogPiles.capacity_mixed(h, crews, 1.0, 300.0, 20.0, 1.0)
	assert_almost_eq(front_only, LogPiles.capacity(h, crews, 1.0, 300.0), 1e-12)
	var hand_only: float = LogPiles.capacity_mixed(h, crews, 1.0, 300.0, 20.0, 0.0)
	assert_almost_eq(hand_only, LogPiles.capacity(h, crews, 1.0, 20.0), 1e-12)
	var mixed: float = LogPiles.capacity_mixed(h, crews, 1.0, 300.0, 20.0, 0.5)
	assert_gt(mixed, front_only)
	assert_lt(mixed, hand_only)
	assert_eq(LogPiles.capacity_mixed(h, {}, 1.0, 300.0, 20.0, 0.5), 0.0)
	assert_eq(LogPiles.capacity_mixed(h, crews, INF, 300.0, 20.0, 0.5), INF)
	# Deterministisch.
	assert_eq(
		LogPiles.capacity_mixed(h, crews, 1.3, 300.0, 20.0, 0.37),
		LogPiles.capacity_mixed(h, crews, 1.3, 300.0, 20.0, 0.37)
	)


func test_hand_distance_weighted_by_logs() -> void:
	var s: LogPiles = LogPiles.new()
	assert_eq(s.hand_distance(Vector2(6.0, -3.5)), 0.0)
	# Polter 1: 3 Stämme bei (6, -3.5) -> d = 0; Polter 2: 1 Stamm bei (6, 96.5) -> d = 100.
	for i: int in 3:
		s.add_hand_log(i, 600, -350, LogPiles.ART_HAND, 0, h)
	s.add_hand_log(9, 600, 9650, LogPiles.ART_HAND, 0, h)
	assert_almost_eq(s.hand_distance(Vector2(6.0, -3.5)), 25.0, 1e-9)


func test_advance_with_surplus() -> void:
	var s: LogPiles = LogPiles.new()
	var st: LogPiles.Step = s.advance(h, 10.0, 20.0, 2.0, 1.0, 100.0, false)
	assert_almost_eq(st.delivered_st, 2.0, 1e-9)
	assert_almost_eq(st.delivered_value, 4.0, 1e-9, "Front-Anteil st·V/B")
	assert_almost_eq(s.backlog_st, 8.0, 1e-9)
	assert_almost_eq(s.backlog_value, 16.0, 1e-9)
	assert_eq(st.rush_value, 0.0)
	assert_almost_eq(s.delivered_st, 2.0, 1e-9)


func test_advance_without_surplus() -> void:
	var s: LogPiles = LogPiles.new()
	s.backlog_st = 3.0
	s.backlog_value = 6.0
	var st: LogPiles.Step = s.advance(h, 1.0, 2.0, 100.0, 1.0, 1.0, false)
	assert_almost_eq(st.delivered_st, 4.0, 1e-9, "nur was da ist")
	assert_almost_eq(st.delivered_value, 8.0, 1e-9)
	assert_eq(s.backlog_st, 0.0)
	assert_eq(s.backlog_value, 0.0)


func test_rush() -> void:
	var s: LogPiles = LogPiles.new()
	# Grenze 600 s x 2 St/s = 1200 Stämme; 2000 Stämme Wert 4000, keine Abholer.
	var st: LogPiles.Step = s.advance(h, 2000.0, 4000.0, 0.0, 10.0, 2.0, false)
	assert_almost_eq(s.backlog_st, 1200.0, 1e-6)
	assert_almost_eq(st.rush_value, 800.0 * 2.0 * h.rush_factor, 1e-6)
	assert_almost_eq(s.backlog_value, 2400.0, 1e-6)
	assert_almost_eq(s.subcontracted_value, st.rush_value, 1e-9)
	var s2: LogPiles = LogPiles.new()
	var st2: LogPiles.Step = s2.advance(h, 2000.0, 4000.0, 0.0, 10.0, 2.0, true)
	assert_eq(st2.rush_value, 0.0, "Holzplatz-Ordnung: 1200 s, Grenze 2400")
	assert_almost_eq(s2.backlog_st, 2000.0, 1e-9)


func test_advance_hand_piles_proportional() -> void:
	var s: LogPiles = LogPiles.new()
	for i: int in 10:
		s.add_hand_log(i, 0, 0, "hand", 0, h)
	s.add_hand_log(99, 100000, 0, "hand", 0, h)
	assert_eq(s.hand_piles.size(), 2)
	s.backlog_st = 11.0
	s.backlog_value = 11.0
	# Bestand 11 Front + 11 Hand, Budget 11 => 5,5 je Seite.
	var st: LogPiles.Step = s.advance(h, 0.0, 0.0, 11.0, 1.0, 100.0, false)
	assert_eq(st.hand_codes_delivered.size(), 5)
	assert_almost_eq(st.delivered_value, 5.5, 1e-9)
	assert_eq(s.hand_count(), 6)
	assert_almost_eq(s.hand_carry, 0.5, 1e-9)
	var st2: LogPiles.Step = s.advance(h, 0.0, 0.0, 1000.0, 1.0, 100.0, false)
	assert_eq(st2.hand_codes_delivered.size(), 6)
	assert_eq(s.hand_count(), 0)
	assert_eq(s.hand_piles.size(), 0)


func test_boundary_zero_and_limit() -> void:
	# B(t) = 50 - 2 t -> 25.
	var t0: float = LogPiles.boundary(h, 50.0, _lin(0.0), 2.0, 1000.0, 100.0)
	assert_almost_eq(t0, 25.0, 1e-6)
	# B(t) = 8 t -> Grenze 100 bei 12,5.
	var t1: float = LogPiles.boundary(h, 0.0, _lin(10.0), 2.0, 100.0, 100.0)
	assert_almost_eq(t1, 12.5, 1e-6)
	# Konkav (sqrt): steigt, erreicht Grenze 5 bei t = 25 - dann Abfall nie.
	var sq: Callable = func(t: float) -> float: return sqrt(t)
	assert_almost_eq(LogPiles.boundary(h, 0.0, sq, 0.0, 5.0, 100.0), 25.0, 1e-6)
	assert_eq(LogPiles.boundary(h, 10.0, _lin(1.0), 0.5, 1.0e9, 100.0), INF, "kein Ereignis")
	assert_eq(LogPiles.boundary(h, 10.0, _lin(0.0), 1.0, 20.0, 5.0), INF, "Horizont zu kurz")


func test_boundary_deterministic() -> void:
	var q: Callable = func(t: float) -> float: return 30.0 * log(1.0 + t / 7.0)
	var a: float = LogPiles.boundary(h, 12.0, q, 3.0, 40.0, 500.0)
	var b: float = LogPiles.boundary(h, 12.0, q, 3.0, 40.0, 500.0)
	assert_eq(var_to_bytes(a), var_to_bytes(b), "gleiche Bits")
	assert_ne(a, INF)
	var f: float = 12.0 + q.call(a) - 3.0 * a
	assert_almost_eq(f, 0.0, 1e-6)


func test_hand_piles_merge_and_cap() -> void:
	var s: LogPiles = LogPiles.new()
	var id1: int = s.add_hand_log(1, 0, 0, "hand", 0, h)
	var id2: int = s.add_hand_log(2, 1500, 0, "hand", 1, h)
	assert_eq(id1, id2, "innerhalb 20 m zusammengerückt")
	var id3: int = s.add_hand_log(3, 2500, 0, "hand", 2, h)
	assert_ne(id3, id1, "außerhalb: neuer Polter")
	var id4: int = s.add_hand_log(4, 0, 0, "plantation", 3, h)
	assert_ne(id4, id1, "andere Art: eigener Polter")
	# Voller Polter weicht aus.
	var s2: LogPiles = LogPiles.new()
	for i: int in h.pile_size:
		s2.add_hand_log(i, 0, 0, "hand", 0, h)
	assert_eq(s2.hand_piles.size(), 1)
	s2.add_hand_log(7, 0, 0, "hand", 0, h)
	assert_eq(s2.hand_piles.size(), 2)
	# Obergrenze: weit verstreut, > max_piles -> kein weiterer Polter.
	var s3: LogPiles = LogPiles.new()
	for i: int in h.max_piles + 5:
		s3.add_hand_log(i, i * 10000, 0, "hand", 0, h)
	assert_eq(s3.hand_piles.size(), h.max_piles)
	assert_eq(s3.hand_count(), h.max_piles + 5, "kein Stamm geht verloren")


func test_take_and_put() -> void:
	var s: LogPiles = LogPiles.new()
	var id: int = s.add_hand_log(10, 0, 0, "hand", 0, h)
	s.put(11, 0, 0, 1, h)
	s.put(12, 0, 0, 2, h)
	assert_eq(s.hand_count(), 3)
	var got: Array[int] = s.take(id, 2)
	assert_eq(got, [12, 11] as Array[int], "von oben")
	assert_eq(s.hand_count(), 1)
	assert_eq(s.take(id, 5), [10] as Array[int])
	assert_eq(s.hand_piles.size(), 0, "leerer Polter verschwindet")
	assert_eq(s.take(999, 1), [] as Array[int])


func test_front_piles() -> void:
	assert_eq(LogPiles.front_piles(h, 5000.0, 0.0), PackedInt32Array())
	assert_eq(LogPiles.front_piles(h, 5000.0, 130.0), PackedInt32Array([60, 60, 10]))
	assert_eq(LogPiles.front_piles(h, 1600.0, 500.0), PackedInt32Array([60, 60]), "nur 2 Plätze")
	assert_eq(LogPiles.front_piles(h, 1.0e9, 1.0e6).size(), h.max_piles)


func test_roundtrip_json() -> void:
	var s: LogPiles = LogPiles.new()
	s.backlog_st = 412.0
	s.backlog_value = 1000.0
	s.delivered_st = 7.0
	s.subcontracted_value = 3.0
	s.crews = {"carrier": 4, "truck": 1}
	s.add_hand_log(5, 100, -200, "hand", 3, h)
	s.add_hand_log(6, 900000, 5, "plantation", 4, h)
	var j1: String = JSON.stringify(s.to_dict())
	var back: LogPiles = LogPiles.from_dict(JSON.parse_string(j1) as Dictionary)
	assert_eq(JSON.stringify(back.to_dict()), j1)
	assert_true(back.backlog_st is float)
	assert_eq(back.hand_count(), 2)
	assert_eq(back.next_id, s.next_id)


func test_limit_case_infinite_capacity() -> void:
	var s: LogPiles = LogPiles.new()
	s.add_hand_log(1, 0, 0, "hand", 0, h)
	var v_stat: float = 0.1 + 0.2
	var st: LogPiles.Step = s.advance(h, 7.3, v_stat, INF, 1.0, 5.0, false)
	assert_eq(st.delivered_value, v_stat, "bitgleich")
	assert_eq(s.backlog_st, 0.0)
	assert_eq(s.backlog_value, 0.0)
	assert_eq(st.rush_value, 0.0)
	assert_eq(st.hand_codes_delivered, [1] as Array[int])
	assert_eq(LogPiles.capacity(h, {"truck": 1}, INF), INF)
