class_name NewsTicker
extends RefCounted
## Auswahl der Ticker-Meldungen (Plan 2.5). Reine Logik ohne Nodes; die Anzeige
## (Laufschrift) liegt in src/ui/news_ticker_bar.gd und fragt hier nach der nächsten Meldung.
##
## - Vorrangige Meldungen ([method push]: Wahrzeichen, Baumarten, Quartalsbericht) kommen
##   zuerst, in der Reihenfolge ihres Eintreffens.
## - Sonst zufällig eine Meldung, die zur aktuellen Produzentenstufe passt
##   ([member Defs.TierTextDef.tier_min] bis [member Defs.TierTextDef.tier_max]).
## - Die zuletzt gezeigten [member Defs.TickerDef.recent_memory] Meldungen werden nicht
##   wiederholt, solange noch eine andere passende übrig bleibt.
## Der Zustand (Warteschlange, Verlauf) wird nicht gespeichert.

## Höchstens so viele vorrangige Meldungen warten; ältere fallen weg (z. B. nach einer
## langen Offline-Pause mit vielen Wahrzeichen).
const MAX_QUEUE: int = 8

## Ticker-Meldung beim Umzug des Feldbüros.
const OFFICE_TICKER_KEY: String = "TICKER_FIELD_OFFICE_MOVED"
## Ticker-Meldungen beim Welt-Reset (Paket B12): Konzession erneuert, Besetzung wieder eingestellt.
const RESET_TICKER_KEY: String = "TICKER_WORLD_RESET"
const REHIRE_TICKER_KEY: String = "TICKER_WORLD_REHIRE"
## Erste Reise der Sitzung (B15): leiser Satire-Ticker zum Pendeln.
const FIRST_WARP_TICKER_KEY: String = "TICKER_FIRST_WARP"
## Ticker-Meldung bei Erschöpfung (M5.8, `docs/FORTSCHRITT.md` 3.2).
const EXHAUSTED_TICKER_KEY: String = "CHAR_EXHAUSTED"
## Ticker-Meldung eines Werks-Alarms (Fabrik F3, `jam`, `no_power`, `spill`, `flare`).
const FACTORY_TICKER: String = "TICKER_FACTORY_%s"

var _defs: Defs
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _queue: PackedStringArray = []
var _recent: PackedStringArray = []
var _warped: bool = false


func _init(defs: Defs, seed_value: int = 0) -> void:
	_defs = defs
	_rng.seed = seed_value


## Reiht eine vorrangige Meldung ein (doppelte in der Warteschlange werden ignoriert).
func push(key: String) -> void:
	if key == "" or key in _queue:
		return
	_queue.append(key)
	while _queue.size() > MAX_QUEUE:
		_queue.remove_at(0)


## Anzahl wartender vorrangiger Meldungen.
func pending() -> int:
	return _queue.size()


## Nächste Meldung für Produzentenstufe [param tier] ("" = keine Meldung vorhanden).
func next_key(tier: int) -> String:
	var key: String = ""
	if not _queue.is_empty():
		key = _queue[0]
		_queue.remove_at(0)
	else:
		key = _pick(tier)
	if key != "":
		_remember(key)
	return key


## Alle Meldungen, die in Stufe [param tier] gezeigt werden dürfen.
func eligible_keys(tier: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for m: Defs.TierTextDef in _defs.ticker.messages:
		if m.covers(tier):
			out.append(m.key)
	return out


## Zuletzt gezeigte Meldungen, älteste zuerst (Tests).
func recent() -> PackedStringArray:
	return _recent


func _pick(tier: int) -> String:
	var all: PackedStringArray = eligible_keys(tier)
	if all.is_empty():
		return ""
	# Gedächtnis höchstens so groß, dass immer mindestens eine Meldung übrig bleibt.
	var memory: int = mini(_defs.ticker.recent_memory, all.size() - 1)
	var blocked: PackedStringArray = _recent.slice(maxi(_recent.size() - memory, 0))
	var free: PackedStringArray = []
	for k: String in all:
		if not (k in blocked):
			free.append(k)
	if free.is_empty():
		free = all
	return free[_rng.randi_range(0, free.size() - 1)]


func _remember(key: String) -> void:
	_recent.append(key)
	var keep: int = maxi(_defs.ticker.recent_memory, 1)
	if _recent.size() > keep:
		_recent = _recent.slice(_recent.size() - keep)


## Vorrangmeldungen des Tickers aus einem Ereignis (Regel R9).
func push_for_event(e: Dictionary) -> void:
	match GameEvent.type_of(e):
		GameEvent.LANDMARK:
			var lm: Defs.LandmarkDef = _landmark(GameEvent.text(e, "id"))
			if lm != null:
				push(lm.ticker_key)
		GameEvent.SPECIES, GameEvent.RATE_NOTICE:
			for key: String in GameEvent.texts(e, "keys"):
				push(key)
		GameEvent.REPORT:
			push(_defs.quarterly.ticker_key)
		GameEvent.RESISTANCE:
			var old: Defs.ResistanceKindDef = _defs.get_resistance_kind(GameEvent.text(e, "ended"))
			if old != null and old.settled_ticker_key != "":
				push(old.settled_ticker_key)
			var cur: Defs.ResistanceKindDef = _defs.get_resistance_kind(
				GameEvent.text(e, "started")
			)
			if cur != null and cur.ticker_key != "":
				push(cur.ticker_key)
		GameEvent.FINALE_STARTED:
			if _defs.finale.start_ticker_key != "":
				push(_defs.finale.start_ticker_key)
		GameEvent.FINALE_SHUTDOWN:
			if _defs.finale.shutdown_ticker_key != "":
				push(_defs.finale.shutdown_ticker_key)
		GameEvent.OFFICE_MOVED:
			push(OFFICE_TICKER_KEY)
		GameEvent.WORLD_RESET:
			push(RESET_TICKER_KEY)
		GameEvent.WORLD_REHIRE:
			push(REHIRE_TICKER_KEY)
		GameEvent.TRAVELLED:
			if not _warped:
				_warped = true
				push(FIRST_WARP_TICKER_KEY)
		GameEvent.PURCHASED:
			# Werkzeug-Leiter (M5.6b): jede Stufe hat ihre eigene Meldung.
			var what: String = GameEvent.text(e, "what")
			if what.begins_with(DefsProgress.CAT_TOOL + ":"):
				var t: Defs.ToolDef = _tool(what.substr(DefsProgress.CAT_TOOL.length() + 1))
				if t != null and t.ticker_key != "":
					push(t.ticker_key)
		GameEvent.RANK:
			var rk: String = GameEvent.text(e, "key")
			if rk != "":
				push(rk)
		GameEvent.UNLOCK:
			push(GameEvent.text(e, "key"))
		GameEvent.CHARACTER:
			if GameEvent.text(e, "what") == "exhausted":
				push(EXHAUSTED_TICKER_KEY)
		GameEvent.INCIDENT:
			push(GameEvent.text(e, "key"))
		GameEvent.FACTORY:
			var kind: String = GameEvent.text(e, "what")
			if (
				SessionFactory.ALERTS.has(kind)
				or SessionFactory.SHIP_EVENTS.has(kind)
				or kind == SessionFactory.WRITEOFF
			):
				push(FACTORY_TICKER % kind.to_upper())


func _tool(id: String) -> Defs.ToolDef:
	for t: Defs.ToolDef in _defs.tools:
		if t.id == id:
			return t
	return null


func _landmark(id: String) -> Defs.LandmarkDef:
	for lm: Defs.LandmarkDef in _defs.landmarks:
		if lm.id == id:
			return lm
	return null
