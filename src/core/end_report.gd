class_name EndReport
extends RefCounted
## Endstatistik nach dem letzten Baum (Plan 2.5: Spielzeit, Baumarten, CO₂). Reine Logik ohne
## Nodes: sammelt die Kennzahlen aus dem Spielstand, die Formulierungen stehen in der UI
## ([EndScreen]). Kein Fazit, keine Moral: nur Zahlen im Ton eines Abschlussberichts.


## Ein freigeschalteter Erfolg mit der Spielzeit beim Erreichen.
class AchievementEntry:
	extends RefCounted
	var id: String = ""
	var title_key: String = ""
	## Spielzeit beim Erreichen; negativ = unbekannt (still nachgetragen).
	var time_s: float = 0.0

	## true, wenn der Zeitpunkt bekannt ist.
	func has_time() -> bool:
		return Achievements.is_time_known(time_s)


var finished: bool = false
## Gespielte Zeit (live) bis zum letzten Baum.
var play_time_s: float = 0.0
var felled: float = 0.0
var target: float = 0.0
var area_km2: float = 0.0
var species_lost: int = 0
var species_total: int = 0
var co2_t: float = 0.0
var total_earned: float = 0.0
var clicks: int = 0
var achievements_total: int = 0
## Freigeschaltete Erfolge in der Reihenfolge der Wahrzeichen.
var achievements: Array[AchievementEntry] = []
var inspector_bribes: int = 0
var resistances_faced: int = 0
var resistances_paid: int = 0
## Dauer des Kettenzug-Finales (von der ersten Kettenrodung bis zum Ende; -1 = kein Finale).
var finale_s: float = -1.0
var pull_snaps: int = 0
## Statistik je Konzession der aktiven Welt (Paket B12): `{run, trees, time_s, earned}`; leer,
## solange es nur die erste Konzession gab.
var concessions: Array[Dictionary] = []


## Kennzahlen aus [param state].
static func build(defs: Defs, state: GameState) -> EndReport:
	var r: EndReport = EndReport.new()
	r.finished = state.felled >= defs.target_trees
	r.play_time_s = state.play_time_s
	r.felled = state.felled
	r.target = defs.target_trees
	r.area_km2 = Reporting.area_km2(defs, state.felled)
	r.species_lost = Reporting.species_lost(defs, state.felled)
	r.species_total = defs.reporting.species_total
	r.co2_t = Reporting.co2_tonnes(defs, state.felled)
	r.total_earned = state.total_earned
	r.clicks = state.clicks
	for lm: Defs.LandmarkDef in defs.landmarks:
		if lm.achievement_key == "":
			continue
		r.achievements_total += 1
		if state.landmark_times.has(lm.id):
			var e: AchievementEntry = AchievementEntry.new()
			e.id = lm.id
			e.title_key = lm.achievement_key
			e.time_s = state.landmark_times[lm.id]
			r.achievements.append(e)
	r.inspector_bribes = state.inspector_bribes
	r.resistances_faced = state.resistances_faced
	r.resistances_paid = state.resistances_paid
	if state.finale_start_s >= 0.0:
		r.finale_s = maxf(state.play_time_s - state.finale_start_s, 0.0)
	r.pull_snaps = state.pull_snaps
	r.concessions = concession_rows(state)
	return r


## Zeilen je Konzession der aktiven Welt aus der Chronik ([member WorldRun.history]) plus der
## laufenden bzw. letzten; leer, wenn es noch keinen Reset gab. Zeit und Umsatz sind Differenzen
## der Marken beim Reset.
static func concession_rows(state: GameState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var run: WorldRun = state.run()
	if run.history.is_empty():
		return out
	var t0: float = 0.0
	var e0: float = 0.0
	for h: Variant in run.history:
		var d: Dictionary = h
		var t: float = d["play_s"]
		var e: float = d["earned"]
		(
			out
			. append(
				{
					"run": d["run"],
					"trees": d["felled"],
					"time_s": maxf(t - t0, 0.0),
					"earned": maxf(e - e0, 0.0),
				}
			)
		)
		t0 = t
		e0 = e
	(
		out
		. append(
			{
				"run": run.run,
				"trees": run.felled_in_run(),
				"time_s": maxf(state.play_time_s - t0, 0.0),
				"earned": maxf(state.total_earned - e0, 0.0),
			}
		)
	)
	return out


## Freigeschaltete Erfolge.
func achievements_unlocked() -> int:
	return achievements.size()
