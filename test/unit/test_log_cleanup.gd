extends GutTest
## LogCleanup (Konzept Freie Welt 0c.8): liegende Stämme verschwinden nach keep_s Sekunden.


func test_start_hides_old_logs_but_keeps_recent() -> void:
	var c: LogCleanup = LogCleanup.new(180.0, 400.0)
	c.record(0.0, 10000.0)
	assert_almost_eq(c.cutoff(0.0), 9600.0, 1e-9, "nur die letzten 400 bleiben liegen")


func test_logs_disappear_after_keep_time() -> void:
	var c: LogCleanup = LogCleanup.new(180.0, 0.0)
	c.reset(0.0, 0.0)
	for i: int in range(1, 601):
		c.record(float(i), float(i) * 10.0)
	# Zur Zeit 600 ist alles bis zum Stand von t = 420 abtransportiert (± eine Stützstelle).
	assert_between(c.cutoff(600.0), 4180.0, 4220.0)
	assert_lt(c.cutoff(600.0), 6000.0, "jüngere Stämme liegen noch")


func test_cutoff_is_monotonic_and_bounded() -> void:
	var c: LogCleanup = LogCleanup.new(60.0, 100.0)
	var last: float = -INF
	var felled: float = 1000.0
	for i: int in 2000:
		felled += float(i % 7)
		c.record(float(i) * 0.5, felled)
		var cut: float = c.cutoff(float(i) * 0.5)
		assert_true(cut >= last - 1e-9, "monoton")
		assert_true(cut <= felled, "nie über dem Stand")
		last = cut


func test_time_going_back_resets() -> void:
	var c: LogCleanup = LogCleanup.new(10.0, 5.0)
	c.record(100.0, 500.0)
	c.record(5.0, 50.0)
	assert_almost_eq(c.cutoff(5.0), 45.0, 1e-9)
