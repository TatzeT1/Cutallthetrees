extends GutTest
## FrontLog: Ringpuffer, Interpolation, Verrottungsstufen, Hand-Fällungen (FORTSCHRITT 7.2).

var f: DefsProgress.ForestryDef


func before_each() -> void:
	f = DefsProgress.ForestryDef.new()
	f.rot_s = PackedFloat64Array([240.0, 540.0, 720.0])


func test_due_and_push_interval() -> void:
	var buf: Array = []
	assert_true(FrontLog.due(buf, 0))
	FrontLog.push(buf, 0, 1.0)
	assert_eq(buf.size(), 1)
	assert_false(FrontLog.due(buf, 149))
	FrontLog.push(buf, 149, 2.0)
	assert_eq(buf.size(), 1)
	assert_true(FrontLog.due(buf, 150))
	FrontLog.push(buf, 150, 2.0)
	assert_eq(buf.size(), 2)


func test_ring_overflow() -> void:
	var buf: Array = []
	for i: int in 100:
		FrontLog.push(buf, i * 150, float(i))
	assert_eq(buf.size(), FrontLog.MAX_ENTRIES)
	var first: Array = buf[0]
	assert_eq(first[0] as int, 36 * 150)


func test_fell_tick_interpolates() -> void:
	var buf: Array = [[0, 0.0], [150, 100.0], [300, 300.0]]
	assert_almost_eq(FrontLog.fell_tick(buf, 50.0), 75.0, 0.001)
	assert_almost_eq(FrontLog.fell_tick(buf, 200.0), 225.0, 0.001)
	assert_almost_eq(FrontLog.fell_tick(buf, 300.0), 300.0, 0.001)


func test_fell_tick_gone_and_not_fallen() -> void:
	var buf: Array = [[0, 50.0], [150, 100.0]]
	assert_eq(FrontLog.fell_tick(buf, 10.0), FrontLog.GONE)
	assert_eq(FrontLog.fell_tick(buf, 500.0), FrontLog.NOT_FALLEN)
	assert_eq(FrontLog.fell_tick([], 1.0), FrontLog.NOT_FALLEN)


func test_age_s() -> void:
	var buf: Array = [[0, 0.0], [150, 100.0]]
	# Rang 50 fiel bei Takt 75; jetzt Takt 275 = 20 s später.
	assert_almost_eq(FrontLog.age_s(buf, 50.0, 275), 20.0, 0.001)
	assert_eq(FrontLog.age_s(buf, 500.0, 275), 0.0)
	var old: Array = [[0, 50.0], [150, 100.0]]
	assert_eq(FrontLog.age_s(old, 10.0, 275), INF)


func test_rot_stage_boundaries() -> void:
	assert_eq(FrontLog.rot_stage(f, 0.0), 0)
	assert_eq(FrontLog.rot_stage(f, 239.9), 0)
	assert_eq(FrontLog.rot_stage(f, 240.0), 1)
	assert_eq(FrontLog.rot_stage(f, 539.9), 1)
	assert_eq(FrontLog.rot_stage(f, 540.0), 2)
	assert_eq(FrontLog.rot_stage(f, 719.9), 2)
	assert_eq(FrontLog.rot_stage(f, 720.0), 3)
	assert_eq(FrontLog.rot_stage(f, INF), 3)


func test_push_hand_overflow() -> void:
	var rot: Array = []
	for i: int in 1030:
		FrontLog.push_hand(rot, i, i * 10)
	assert_eq(rot.size(), FrontLog.MAX_HAND)
	var first: Array = rot[0]
	assert_eq(first[0] as int, 6)
	var last: Array = rot[rot.size() - 1]
	assert_eq(last[0] as int, 1029)
