class_name QuarterlyReport
extends RefCounted
## Quartalsbericht (Plan 2.5): Kennzahlen eines Quartals und die passenden euphemistischen
## Formulierungen. Reine Logik ohne Nodes; das Fenster liegt in src/ui/quarterly_dialog.gd.
##
## Takt: Ein Quartal dauert [member Defs.QuarterlyDef.interval_s] Sekunden live gespielter
## Zeit ([member GameState.play_time_s], Offline-Zeit zählt nicht). [method poll] schließt ein
## fälliges Quartal ab und liefert den Bericht. Im Finale (Kettenrodung gekauft) und nach dem
## Ende wird das Quartal still abgeschlossen: Dann gibt es Wichtigeres als Zahlen.
## Fallen mehrere Quartale auf einmal an (Debug-Vorspulen), gibt es einen Bericht für die
## ganze Spanne.
##
## Auswahl der Texte (deterministisch, damit Tests und Screenshots stabil sind):
## Schlagzeile nach Lage („first“ beim ersten Bericht, „record“ ab doppelter Fläche,
## „growth“ bei Wachstum, sonst „flat“), dann reihum nach Quartalsnummer. Zwei Anmerkungen
## und ein Ausblick passend zur Produzentenstufe, ebenfalls reihum.

## Lage: Fläche mindestens so viel größer als im Vorquartal (1,0 = verdoppelt).
const RECORD_GROWTH: float = 1.0
## Anzahl Anmerkungen aus dem Lagebericht.
const NOTE_COUNT: int = 2

## Laufende Nummer des Berichts (1 = erstes Quartal).
var quarter: int = 0
## Quartal im Geschäftsjahr (1–4) und Geschäftsjahr (ab 1).
var quarter_in_year: int = 0
var year: int = 0
## Im Quartal gefällte Bäume, Fläche in km² und Umsatz.
var felled: float = 0.0
var area_km2: float = 0.0
var revenue: float = 0.0
## true, wenn es ein Vorquartal zum Vergleich gibt; [member growth] = Veränderung der Fläche
## (0,5 = +50 %).
var has_growth: bool = false
var growth: float = 0.0
## Im Quartal eingestellte Baumarten, insgesamt eingestellte und Gesamtzahl.
var species_lost: int = 0
var species_lost_total: int = 0
var species_total: int = 0
## Freigesetztes CO₂ im Quartal in Tonnen.
var co2_t: float = 0.0
## Gefällte Bäume insgesamt und Ziel (für den Restbestand in Prozent).
var felled_total: float = 0.0
var target: float = 0.0
## Produzentenstufe beim Abschluss.
var tier: int = 0
## Lage ("first", "record", "growth", "flat") und die Übersetzungs-Keys.
var kind: String = ""
var headline_key: String = ""
var note_keys: PackedStringArray = []
var outlook_key: String = ""
## Nummer der Konzession der aktiven Welt (Paket B12; ab 2 nennt der Bericht sie).
var concession: int = 1


## Richtet die Quartalsbuchhaltung für einen Spielstand von vor M4 ein
## ([member GameState.report_quarter] < 0): Das laufende Quartal beginnt jetzt.
static func ensure_started(defs: Defs, state: GameState) -> void:
	if state.report_quarter >= 0:
		return
	var interval: float = defs.quarterly.interval_s
	state.report_quarter = floori(state.play_time_s / interval) if interval > 0.0 else 0
	state.report_base_felled = state.felled
	state.report_base_earned = state.total_earned
	state.report_prev_felled = 0.0


## Nimmt offline Gefälltes und Verdientes aus dem laufenden Quartal heraus: Der
## Quartalstakt zählt nur live gespielte Zeit, die Abwesenheit gehört also in kein Quartal
## (sonst zeigte der nächste Bericht nach jeder Pause einen „Rekord“).
static func exclude_offline(state: GameState, offline_felled: float, offline_earned: float) -> void:
	if state.report_quarter < 0:
		return
	if offline_felled > 0.0 and is_finite(offline_felled):
		state.report_base_felled += offline_felled
	if offline_earned > 0.0 and is_finite(offline_earned):
		state.report_base_earned += offline_earned


## true, wenn das laufende Quartal abgeschlossen werden muss.
static func is_due(defs: Defs, state: GameState) -> bool:
	var interval: float = defs.quarterly.interval_s
	if interval <= 0.0 or state.report_quarter < 0:
		return false
	return state.play_time_s >= float(state.report_quarter + 1) * interval


## true, wenn fällige Quartale still abgeschlossen werden (Finale, Spielende).
static func is_suppressed(defs: Defs, state: GameState) -> bool:
	return Reporting.is_finale(defs, state) or state.felled >= defs.target_trees


## Schließt ein fälliges Quartal ab. Gibt den Bericht zurück oder null (nicht fällig oder
## still abgeschlossen).
static func poll(defs: Defs, state: GameState) -> QuarterlyReport:
	if not is_due(defs, state):
		return null
	var report: QuarterlyReport = null
	if not is_suppressed(defs, state):
		report = build(defs, state)
	var q_felled: float = maxf(state.felled - state.report_base_felled, 0.0)
	state.report_quarter = floori(state.play_time_s / defs.quarterly.interval_s)
	state.report_prev_felled = q_felled
	state.report_base_felled = state.felled
	state.report_base_earned = state.total_earned
	return report


## Bericht für das laufende Quartal (ohne den Spielstand zu ändern).
static func build(defs: Defs, state: GameState) -> QuarterlyReport:
	var r: QuarterlyReport = QuarterlyReport.new()
	r.quarter = maxi(state.report_quarter, 0) + 1
	r.quarter_in_year = (r.quarter - 1) % 4 + 1
	@warning_ignore("integer_division")
	r.year = (r.quarter - 1) / 4 + 1
	r.felled = maxf(state.felled - state.report_base_felled, 0.0)
	r.area_km2 = Reporting.area_km2(defs, r.felled)
	r.revenue = maxf(state.total_earned - state.report_base_earned, 0.0)
	r.has_growth = state.report_prev_felled > 0.0
	if r.has_growth:
		r.growth = r.felled / state.report_prev_felled - 1.0
	r.species_lost_total = Reporting.species_lost(defs, state.felled)
	r.species_lost = r.species_lost_total - Reporting.species_lost(defs, state.report_base_felled)
	r.species_total = defs.reporting.species_total
	r.co2_t = Reporting.co2_tonnes(defs, r.felled)
	r.felled_total = state.felled
	r.target = defs.target_trees
	r.tier = Reporting.tier(defs, state)
	r.kind = _kind(r)
	r.headline_key = _headline(defs, r.kind, r.quarter)
	r.note_keys = _notes(defs, r.tier, r.quarter)
	r.outlook_key = _pick_tier_text(defs.quarterly.outlooks, r.tier, r.quarter)
	r.concession = state.run().run
	return r


## JSON-taugliche Darstellung (Nutzlast des Ereignisses `report`, [GameEvent]).
func to_dict() -> Dictionary:
	var notes: Array = []
	for k: String in note_keys:
		notes.append(k)
	return {
		"quarter": quarter,
		"quarter_in_year": quarter_in_year,
		"year": year,
		"felled": felled,
		"area_km2": area_km2,
		"revenue": revenue,
		"has_growth": has_growth,
		"growth": growth,
		"species_lost": species_lost,
		"species_lost_total": species_lost_total,
		"species_total": species_total,
		"co2_t": co2_t,
		"felled_total": felled_total,
		"target": target,
		"tier": tier,
		"kind": kind,
		"headline_key": headline_key,
		"note_keys": notes,
		"outlook_key": outlook_key,
		"concession": concession,
	}


## Liest [method to_dict] tolerant zurück.
static func from_dict(d: Variant) -> QuarterlyReport:
	var r: QuarterlyReport = QuarterlyReport.new()
	if typeof(d) != TYPE_DICTIONARY:
		return r
	var e: Dictionary = d
	r.quarter = int(GameEvent.number(e, "quarter"))
	r.quarter_in_year = int(GameEvent.number(e, "quarter_in_year"))
	r.year = int(GameEvent.number(e, "year"))
	r.felled = GameEvent.number(e, "felled")
	r.area_km2 = GameEvent.number(e, "area_km2")
	r.revenue = GameEvent.number(e, "revenue")
	r.has_growth = e.get("has_growth", false) == true
	r.growth = GameEvent.number(e, "growth")
	r.species_lost = int(GameEvent.number(e, "species_lost"))
	r.species_lost_total = int(GameEvent.number(e, "species_lost_total"))
	r.species_total = int(GameEvent.number(e, "species_total"))
	r.co2_t = GameEvent.number(e, "co2_t")
	r.felled_total = GameEvent.number(e, "felled_total")
	r.target = GameEvent.number(e, "target")
	r.tier = int(GameEvent.number(e, "tier"))
	r.kind = GameEvent.text(e, "kind")
	r.headline_key = GameEvent.text(e, "headline_key")
	r.note_keys = GameEvent.texts(e, "note_keys")
	r.outlook_key = GameEvent.text(e, "outlook_key")
	r.concession = maxi(int(GameEvent.number(e, "concession")), 1)
	return r


static func _kind(r: QuarterlyReport) -> String:
	if r.quarter == 1:
		return "first"
	if not r.has_growth:
		return "flat"
	if r.growth >= RECORD_GROWTH:
		return "record"
	return "growth" if r.growth > 0.0 else "flat"


static func _headline(defs: Defs, situation: String, number: int) -> String:
	var keys: PackedStringArray = []
	for h: Defs.HeadlineDef in defs.quarterly.headlines:
		if h.kind == situation:
			keys.append(h.key)
	if keys.is_empty():
		return ""
	return keys[number % keys.size()]


static func _notes(defs: Defs, stage: int, number: int) -> PackedStringArray:
	var keys: PackedStringArray = _tier_keys(defs.quarterly.notes, stage)
	var out: PackedStringArray = []
	if keys.is_empty():
		return out
	var start: int = (number * NOTE_COUNT) % keys.size()
	for i: int in mini(NOTE_COUNT, keys.size()):
		out.append(keys[(start + i) % keys.size()])
	return out


static func _pick_tier_text(list: Array[Defs.TierTextDef], stage: int, number: int) -> String:
	var keys: PackedStringArray = _tier_keys(list, stage)
	return keys[number % keys.size()] if not keys.is_empty() else ""


static func _tier_keys(list: Array[Defs.TierTextDef], stage: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for t: Defs.TierTextDef in list:
		if t.covers(stage):
			out.append(t.key)
	return out
