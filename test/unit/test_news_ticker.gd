extends GutTest
## News-Ticker (M4 Teil B): Auswahl nach Produzentenstufe, keine Wiederholung innerhalb des
## Gedächtnisses, vorrangige Meldungen, Anbindung an die Partie.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_each() -> void:
	defs = Defs.load_file()
	assert_true(defs.is_valid(), str(defs.errors))


## Defs mit drei Meldungen für Stufe 0 und einer für Stufe 1–3.
func _small_defs(memory: int) -> Defs:
	var d: Dictionary = Fixture.minimal_dict()
	d["ticker"] = {
		"recent_memory": memory,
		"messages":
		[
			{"key": "T_A", "tier_min": 0, "tier_max": 0},
			{"key": "T_B", "tier_min": 0, "tier_max": 0},
			{"key": "T_C", "tier_min": 0, "tier_max": 0},
			{"key": "T_LATE", "tier_min": 1, "tier_max": 3},
		]
	}
	var out: Defs = Defs.from_dict(d)
	assert_true(out.is_valid(), str(out.errors))
	return out


func test_eligible_keys_follow_tier() -> void:
	var t: NewsTicker = NewsTicker.new(_small_defs(2), 1)
	assert_eq(t.eligible_keys(0), PackedStringArray(["T_A", "T_B", "T_C"]))
	assert_eq(t.eligible_keys(2), PackedStringArray(["T_LATE"]))
	for i: int in 5:
		assert_eq(t.next_key(3), "T_LATE", "einzige passende Meldung darf sich wiederholen")


func test_no_repeat_within_memory() -> void:
	var t: NewsTicker = NewsTicker.new(_small_defs(2), 42)
	var seen: PackedStringArray = []
	for i: int in 60:
		seen.append(t.next_key(0))
	for i: int in range(2, seen.size()):
		assert_false(seen[i] in [seen[i - 1], seen[i - 2]], "Wiederholung bei %d: %s" % [i, seen])
	assert_eq(t.recent().size(), 2, "Gedächtnis begrenzt")


func test_memory_never_blocks_everything() -> void:
	# Gedächtnis größer als die Auswahl: es bleibt trotzdem immer eine Meldung.
	var t: NewsTicker = NewsTicker.new(_small_defs(10), 3)
	for i: int in 20:
		assert_ne(t.next_key(0), "")


func test_priority_messages_come_first_in_order() -> void:
	var t: NewsTicker = NewsTicker.new(_small_defs(2), 1)
	t.push("LM_X")
	t.push("LM_Y")
	t.push("LM_X")
	t.push("")
	assert_eq(t.pending(), 2, "doppelte und leere ignoriert")
	assert_eq(t.next_key(0), "LM_X")
	assert_eq(t.next_key(0), "LM_Y")
	assert_true(t.next_key(0) in ["T_A", "T_B", "T_C"], "danach wieder normal")


func test_priority_queue_is_capped() -> void:
	var t: NewsTicker = NewsTicker.new(_small_defs(2), 1)
	for i: int in NewsTicker.MAX_QUEUE + 5:
		t.push("Q_%d" % i)
	assert_eq(t.pending(), NewsTicker.MAX_QUEUE)
	assert_eq(t.next_key(0), "Q_5", "die ältesten fallen weg")


func test_no_messages_gives_empty_key() -> void:
	var t: NewsTicker = NewsTicker.new(Defs.from_dict(Fixture.minimal_dict()), 1)
	assert_eq(t.next_key(0), "")


func test_same_seed_same_sequence() -> void:
	var a: NewsTicker = NewsTicker.new(defs, 7)
	var b: NewsTicker = NewsTicker.new(defs, 7)
	for i: int in 30:
		assert_eq(a.next_key(i % 11), b.next_key(i % 11))


func test_every_tier_has_enough_messages() -> void:
	for tier: int in defs.producers.size() + 1:
		var n: int = NewsTicker.new(defs, 1).eligible_keys(tier).size()
		assert_true(n >= 8, "Stufe %d: nur %d Meldungen" % [tier, n])
	assert_true(defs.ticker.messages.size() >= 50, "viele Meldungen (Plan 2.5)")


func test_session_pushes_landmark_and_species_messages() -> void:
	var st: GameState = GameState.new_game(defs)
	var s: GameSession = GameSession.new(defs, st, 5)
	st.felled = 2000.0
	var reached: Array[Dictionary] = _of(s.refresh(), GameEvent.LANDMARK)
	assert_eq(reached.size(), 1, "Fußballfeld")
	assert_eq(s.ticker.next_key(s.tier()), "LM_FOOTBALL_TICKER", "Wahrzeichen zuerst")
	assert_eq(s.ticker.next_key(s.tier()), "TICKER_SPECIES_1", "dann die erste Baumart")
	assert_eq(s.ticker.pending(), 0)
	assert_eq(_of(s.refresh(), GameEvent.LANDMARK).size(), 0, "nichts doppelt")
	assert_eq(s.ticker.pending(), 0, "Baumarten-Meldung nur einmal")


func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if GameEvent.type_of(e) == type:
			out.append(e)
	return out
