extends GutTest
## Warteliste fälliger Bäume und Bündelfaktor (Paket K3, Ursache F9): Was im Sichtkreis fällig wird,
## wartet auf eine Figur; Überlauf verschwindet still; der Bündelfaktor wächst mit der Rate.


func _tree(i: int, rank: float, x: float = 0.0, z: float = 0.0) -> ForestCells.TreeInfo:
	var t: ForestCells.TreeInfo = ForestCells.TreeInfo.new()
	t.gx = i
	t.gz = i * 7 + 3
	t.rank = rank
	t.wx = x
	t.wz = z
	return t


func _trees(n: int, first_rank: float = 0.0) -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = []
	for i: int in n:
		out.append(_tree(i, first_rank + float(i), float(i), 0.0))
	return out


func test_due_between_returns_exactly_the_window() -> void:
	var list: Array[ForestCells.TreeInfo] = _trees(20, 100.0)
	var due: Array[ForestCells.TreeInfo] = CrewFellQueue.due_between(list, 105.0, 110.0)
	assert_eq(due.size(), 5, "Ränge 105..109")
	assert_eq(due[0].rank, 105.0)
	assert_eq(due[4].rank, 109.0)
	assert_eq(CrewFellQueue.due_between(list, 200.0, 300.0).size(), 0, "außerhalb nichts")
	assert_eq(CrewFellQueue.due_between(list, 0.0, 100.0).size(), 0, "obere Grenze offen")


func test_window_is_empty_on_first_call_and_after_jumps() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	var w: Vector2 = q.advance_window(1000.0)
	assert_eq(w.x, w.y, "erster Aufruf: leer")
	w = q.advance_window(1010.0)
	assert_eq(w, Vector2(1000.0, 1010.0))
	q.offer(_trees(3, 1000.0), 0.1, 0.0, 10.0)
	assert_eq(q.pending.size(), 3)
	w = q.advance_window(1010.0 + CrewFellQueue.JUMP_RANK + 1.0)
	assert_eq(w.x, w.y, "Sprung (Laden, Offline): keine Warteliste")
	assert_true(q.pending.is_empty())
	w = q.advance_window(5.0)
	assert_eq(w.x, w.y, "Rückschritt: leer")


func test_low_rate_keeps_every_due_tree() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	var added: Array[ForestCells.TreeInfo] = q.offer(_trees(5), 1.0, 0.0, 1.0)
	assert_eq(q.bundle, 1.0)
	assert_eq(added.size(), 5, "Bündel 1: jeder Baum wartet")


func test_skip_and_duplicates_are_ignored() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	var list: Array[ForestCells.TreeInfo] = _trees(4)
	var skip: Dictionary[int, bool] = {list[0].key(): true}
	assert_eq(q.offer(list, 1.0, 0.0, 10.0, skip).size(), 3, "belegte Bäume nicht noch einmal")
	assert_eq(q.offer(list, 1.0, 0.0, 10.0, skip).size(), 0, "schon wartende nicht doppelt")


func test_bundle_factor_grows_with_rate_and_is_capped() -> void:
	assert_eq(CrewFellQueue.factor(0.0, 1.0), 1.0)
	assert_eq(CrewFellQueue.factor(0.5, 1.0), 1.0)
	assert_eq(CrewFellQueue.factor(4.0, 1.0), 4.0)
	assert_gt(CrewFellQueue.factor(40.0, 1.0), CrewFellQueue.factor(4.0, 1.0))
	assert_eq(CrewFellQueue.factor(1.0e9, 1.0), CrewFellQueue.BUNDLE_MAX, "Höchstfaktor")
	assert_eq(CrewFellQueue.factor(5.0, 0.0), 1.0, "ohne Leistung kein Bündel")


func test_high_rate_bundles_and_only_every_nth_tree_stays() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	# 400 Bäume in 1 s bei einer Leistung von 4 Bäumen/s: Rate wird geglättet gemessen.
	var total: int = 0
	var kept: int = 0
	for round_i: int in 40:
		var list: Array[ForestCells.TreeInfo] = []
		for i: int in 400:
			list.append(_tree(round_i * 400 + i, float(i)))
		total += list.size()
		kept += q.offer(list, 1.0, float(round_i), 4.0).size()
		q.pending.clear()
	assert_gt(q.bundle, 4.0, "Faktor wächst mit der Rate")
	assert_lt(
		float(kept), float(total) / 4.0, "deutlich weniger als die fälligen Bäume bleiben stehen"
	)
	assert_gt(kept, 0)
	assert_eq(q.bundled_away + kept, total, "jeder fällige Baum bleibt oder ist gebündelt")
	for i: int in 50:
		assert_true(CrewFellQueue.shown(i, 1.0), "Faktor 1: alle sichtbar")


func test_shown_fraction_matches_bundle() -> void:
	var n: int = 0
	for key: int in 6000:
		if CrewFellQueue.shown(key, 6.0):
			n += 1
	assert_almost_eq(float(n), 1000.0, 150.0, "etwa jeder sechste")


func test_take_nearest_is_exclusive() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	q.offer(_trees(5), 1.0, 0.0, 10.0)
	var a: ForestCells.TreeInfo = q.take_nearest(Vector2(3.1, 0.0))
	assert_eq(a.wx, 3.0, "der nächste")
	var b: ForestCells.TreeInfo = q.take_nearest(Vector2(3.1, 0.0))
	assert_ne(b.key(), a.key(), "ein Baum nur für eine Figur")
	assert_eq(q.pending.size(), 3)
	assert_null(q.take_nearest(Vector2(500.0, 0.0), 10.0), "zu weit weg")
	assert_eq(q.taken, 2)


func test_overflow_drops_silently() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	q.offer(_trees(CrewFellQueue.MAX_PENDING + 10), 1.0, 0.0, 1000.0)
	assert_eq(q.pending.size(), CrewFellQueue.MAX_PENDING, "Obergrenze")
	assert_eq(q.dropped, 10, "Überlauf gezählt")


func test_wait_limit_expires_trees() -> void:
	var q: CrewFellQueue = CrewFellQueue.new()
	q.offer(_trees(3), 1.0, 0.0, 10.0)
	assert_eq(q.expire(CrewFellQueue.MAX_WAIT_S - 1.0).size(), 0)
	assert_eq(q.expire(CrewFellQueue.MAX_WAIT_S + 1.0).size(), 3, "nach der Höchstwartezeit weg")
	assert_true(q.pending.is_empty())


func test_lookahead_scales_with_rate() -> void:
	assert_eq(CrewFellQueue.lookahead(0.1), CrewFellQueue.LOOKAHEAD_MIN)
	assert_gt(CrewFellQueue.lookahead(100.0), CrewFellQueue.lookahead(10.0))
