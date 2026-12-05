extends GutTest
## ConsumeView (M6 Teil 1): Hand mit Flasche bzw. Zigarette folgt der Zeitleiste, die leere
## Flasche fällt, Rauch entsteht, am Ende kommt das Signal. Zeit steht über seek/advance.

var view: ConsumeView = null


func before_each() -> void:
	view = ConsumeView.new()
	add_child_autofree(view)
	view.frozen = true


func test_unknown_item_is_ignored() -> void:
	assert_false(view.play("gibt_es_nicht"))
	assert_false(view.is_playing())


func test_beer_runs_and_drops_the_empty_bottle() -> void:
	watch_signals(view)
	assert_true(view.play("beer"))
	assert_signal_emitted(view, "started")
	assert_eq(view.shown_item(), "beer")
	view.seek(1.7, "beer")
	assert_eq(view.shown_item(), "beer", "beim Trinken noch die volle Flasche")
	view.seek(2.4, "beer")
	assert_eq(view.shown_item(), "beer_empty", "nach dem Trinken die leere Flasche")
	view.seek(3.1, "beer")
	assert_true(view.has_drop(), "leere Flasche fällt")
	assert_eq(view.shown_item(), "", "nicht mehr in der Hand")
	view.seek(4.2, "beer")
	assert_false(view.is_playing())
	assert_signal_emitted(view, "finished")


func test_dropped_bottle_leaves_the_picture() -> void:
	view.seek(3.1, "beer")
	for i: int in 90:
		view.advance(1.0 / 30.0)
	assert_false(view.has_drop(), "ist unten aus dem Bild gefallen")


func test_cigarette_makes_smoke_deterministically() -> void:
	view.seek(2.0, "cig")
	var n: int = view.puff_count()
	assert_gt(n, 0, "Rauch vor dem Bild")
	view.seek(2.0, "cig")
	assert_eq(view.puff_count(), n, "gleiche Zeit, gleicher Rauch")
	view.seek(4.8, "cig")
	assert_true(view.has_drop() or not view.is_playing(), "Kippe weggeschnippt")


func test_waits_while_the_world_is_covered() -> void:
	var covered: Array[bool] = [true]
	view.blocked = func() -> bool: return covered[0]
	view.frozen = false
	var e: Dictionary = GameEvent.make(
		GameEvent.CHARACTER,
		{"player": GameManager.local_player(), "what": "consume", "item": "beer"}
	)
	view.on_character(e)
	assert_false(view.is_playing(), "hinter dem Menü läuft nichts")
	assert_eq(view.pending_item(), "beer")
	covered[0] = false
	view._process(0.1)
	assert_true(view.is_playing(), "Menü zu: Animation beginnt")
	assert_eq(view.pending_item(), "")


func test_flask_is_pocketed_not_dropped() -> void:
	view.seek(3.05, "flask")
	assert_false(view.has_drop())
	assert_eq(view.shown_item(), "")


func test_pose_keeps_the_hand_in_front_of_the_camera() -> void:
	view.play("beer")
	for t: float in [0.0, 0.4, 0.8, 1.2, 1.7, 2.5, 3.2]:
		var b: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_DRINK, t)
		assert_lt(view.pose_of(b).origin.z, -0.1, "Hand vor der Kamera bei t=%.1f" % t)
