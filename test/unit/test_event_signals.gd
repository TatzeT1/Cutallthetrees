extends GutTest
## Ereignisliste -> Signale (M5.6, `docs/MULTIPLAYER.md` R9): Jedes Ereignis-Signal des
## GameManager entsteht aus genau einem Ereignistyp; eine eingespielte Ereignisliste (wie bei
## einer Spiegel-Partie) erzeugt dieselben Signale wie das Original. Befehle über submit()
## bekommen Absender, laufende Nummer und Takt.


func before_each() -> void:
	GameManager.stop()
	GameManager.start_new(false)


func after_each() -> void:
	GameManager.stop()


func test_each_signal_comes_from_exactly_one_event_type() -> void:
	var signals: Dictionary[String, String] = {}
	for type: String in GameManager.SIGNAL_OF_EVENT:
		assert_true(GameEvent.TYPES.has(type), "Ereignistyp %s bekannt" % type)
		var sig: String = GameManager.SIGNAL_OF_EVENT[type]
		assert_true(GameManager.has_signal(sig), "Signal %s vorhanden" % sig)
		assert_false(signals.has(sig), "Signal %s nur aus einem Typ" % sig)
		signals[sig] = type
	var lifecycle: PackedStringArray = ["session_started", "ticked", "saved"]
	var script: Script = GameManager.get_script()
	for s: Dictionary in script.get_script_signal_list():
		var sig_name: String = s["name"]
		assert_true(
			signals.has(sig_name) or lifecycle.has(sig_name),
			"Signal %s hat einen Ereignistyp" % sig_name
		)


func test_dispatch_emits_the_mapped_signal() -> void:
	var lm: Defs.LandmarkDef = GameManager.defs.landmarks[0]
	var samples: Dictionary[String, Dictionary] = {
		GameEvent.CLICKED: {"trees": 2.5, "earned": 1.0, "player": "p-host"},
		GameEvent.PURCHASED: {"what": "producer:p1", "amount": 1},
		GameEvent.RESOLVED: {"what": "inspector", "kind": ""},
		GameEvent.OFFLINE: {"seconds_away": 100.0, "seconds_counted": 100.0},
		GameEvent.LANDMARK: {"id": lm.id},
		GameEvent.REPORT: {"report": QuarterlyReport.new().to_dict()},
		GameEvent.RESISTANCE: {"started": "court", "ended": ""},
		GameEvent.FINALE_STARTED: {},
		GameEvent.FINALE_HEATED: {},
		GameEvent.FINALE_SHUTDOWN: {},
		GameEvent.FINISHED: {},
		GameEvent.DEBUG: {"action": "money"},
		GameEvent.FELLED: {"cells": [[1, 2]], "swath": []},
		GameEvent.SEAT: {"player": "p-host", "vehicle": "v1"},
		GameEvent.HAND_LOGS: {"player": "p-host", "what": "pickup", "count": 1, "earned": 0.0},
		GameEvent.CHARACTER: {"player": "p-host", "what": "consume", "item": "beer"},
		GameEvent.ENDLESS: {"what": "achievement", "id": "endless_x2"},
		GameEvent.INCIDENT: {"what": "start", "kind": "fire", "id": 1, "key": ""},
		GameEvent.TUBE_DROP: {"lots": 3},
		GameEvent.WORLD_RESET: {"world": "amazon", "run": 2, "refund": 0.0},
		GameEvent.WORLD_REHIRE: {"world": "amazon", "heads": 3, "spent": 1.0},
	}
	for type: String in GameManager.SIGNAL_OF_EVENT:
		assert_true(samples.has(type), "Beispiel für %s" % type)
		watch_signals(GameManager)
		var list: Array[Dictionary] = [GameEvent.make(type, samples[type])]
		GameManager.dispatch_events(list)
		assert_signal_emitted(GameManager, GameManager.SIGNAL_OF_EVENT[type], type)
	watch_signals(GameManager)
	GameManager.dispatch_events([GameEvent.make(GameEvent.LANDMARK, {"id": lm.id})])
	assert_signal_emitted_with_parameters(GameManager, "landmark_reached", [lm])


func test_replayed_events_give_the_same_signals() -> void:
	var st: GameState = GameManager.session.state
	st.felled = GameManager.defs.landmarks[2].trees
	st.bought["p10"] = 1
	var original: Array[Dictionary] = GameManager.session.refresh()
	assert_gt(original.size(), 3, "Wahrzeichen und Finale")
	var counts: Array[int] = [0, 0]
	var on_lm: Callable = func(_lm: Defs.LandmarkDef) -> void: counts[0] += 1
	var on_fin: Callable = func() -> void: counts[1] += 1
	GameManager.landmark_reached.connect(on_lm)
	GameManager.finale_started.connect(on_fin)
	GameManager.dispatch_events(original)
	var lm_count: int = counts[0]
	var fin: int = counts[1]
	# Dieselbe Liste als JSON eingespielt (Spiegel-Partie): dieselben Signale.
	var wire: Array[Dictionary] = []
	for e: Variant in JSON.parse_string(JSON.stringify(original)) as Array:
		wire.append(e as Dictionary)
	GameManager.dispatch_events(wire)
	GameManager.landmark_reached.disconnect(on_lm)
	GameManager.finale_started.disconnect(on_fin)
	assert_eq(counts[0], 2 * lm_count, "gleiche Wahrzeichen-Signale")
	assert_eq(counts[1], 2 * fin, "gleiches Finale-Signal")
	assert_eq(lm_count, 3)
	assert_eq(fin, 1)


func test_submit_stamps_player_sequence_and_tick() -> void:
	GameManager.session.advance(0.5)
	var cmd: Dictionary = GameCommand.click()
	var r: CommandResult = GameManager.submit(cmd)
	assert_true(r.ok)
	assert_eq(GameEvent.text(cmd, "player"), GameManager.local_player())
	assert_eq(int(GameEvent.number(cmd, "tick")), 5)
	var cmd2: Dictionary = GameCommand.click()
	GameManager.submit(cmd2)
	var seq1: int = int(GameEvent.number(cmd, "seq"))
	assert_eq(int(GameEvent.number(cmd2, "seq")), seq1 + 1, "laufende Nummer")
