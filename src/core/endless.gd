class_name Endless
extends RefCounted
## Endlos nach dem Abspann (`docs/FORTSCHRITT.md` 7.6): Abspann bei F = Ziel, danach der Befehl
## „Weiterwirtschaften“; der Zähler F läuft über das Ziel hinaus (Plantagen laufen weiter), mit
## Titeln ab Vielfachen des Ziels, Erfolgen, Rekorden und Endlos-Upgrades mit wachsenden Kosten.
## Reine Logik ohne Nodes, Zustand in `state.progress` ([ProgressState]).

## Präfix der Erfolgs-IDs in [member GameState.landmark_times].
const ID_PREFIX: String = "endless_"


## Das Ziel ist erreicht, Endlos läuft noch nicht (der Abspann steht an oder wird gezeigt).
static func awaiting_choice(defs: Defs, state: GameState) -> bool:
	return state.felled >= defs.target_trees and not state.progress.endless


## „Weiterwirtschaften“: nur nach dem Ziel und nur einmal. true, wenn Endlos jetzt läuft.
static func continue_play(defs: Defs, state: GameState) -> bool:
	if not awaiting_choice(defs, state):
		return false
	state.progress.endless = true
	state.progress.credits_seen = true
	state.progress.endless_since_s = state.play_time_s
	return true


## F als Vielfaches des Ziels.
static func multiple(defs: Defs, state: GameState) -> float:
	return state.felled / maxf(defs.target_trees, 1.0)


## Index des Endlos-Titels (−1 ohne Endlos oder ohne Titel-Daten).
static func title_index(defs: Defs, state: GameState) -> int:
	if not state.progress.endless:
		return -1
	var m: float = multiple(defs, state)
	var idx: int = -1
	for i: int in defs.progress.endless.titles.size():
		if m >= defs.progress.endless.titles[i].mult:
			idx = i
	return idx


## Name-Schlüssel des Endlos-Titels ("" ohne Titel).
static func title_key(defs: Defs, state: GameState) -> String:
	var i: int = title_index(defs, state)
	return defs.progress.endless.titles[i].name_key if i >= 0 else ""


## Kosten der nächsten Endlos-Upgrade-Stufe.
static func upgrade_cost(defs: Defs, state: GameState) -> float:
	var x: DefsEndless.EndlessDef = defs.progress.endless
	return x.upgrade_base_cost * pow(x.upgrade_growth, float(state.progress.endless_level))


## Faktor auf den Plantagenwert (Geld und Zielzähler) aus den Endlos-Upgrades.
static func yield_mult(defs: Defs, state: GameState) -> float:
	var x: DefsEndless.EndlessDef = defs.progress.endless
	if not x.enabled or not state.progress.endless:
		return 1.0
	return pow(x.yield_per_level, float(state.progress.endless_level))


## Kauft die nächste Endlos-Upgrade-Stufe. false ohne Endlos, ohne Daten oder zu teuer.
static func buy_upgrade(defs: Defs, state: GameState) -> bool:
	if not defs.progress.endless.enabled or not state.progress.endless:
		return false
	var cost: float = upgrade_cost(defs, state)
	if not (cost <= state.capital):
		return false
	state.capital -= cost
	state.progress.endless_level += 1
	return true


## Trägt den Rekord der Baumrate ein ([param rate] in Statistik-Bäumen je Sekunde).
static func update_records(state: GameState, rate: float) -> void:
	if state.progress.endless and rate > state.progress.peak_rate and is_finite(rate):
		state.progress.peak_rate = rate


## Trägt neu erreichte Endlos-Erfolge ein und gibt sie zurück (je einmal).
static func collect_new(defs: Defs, state: GameState) -> Array[DefsEndless.AchievementDef]:
	var out: Array[DefsEndless.AchievementDef] = []
	if not state.progress.endless:
		return out
	for a: DefsEndless.AchievementDef in defs.progress.endless.achievements:
		if state.landmark_times.has(a.id) or not _reached(defs, state, a):
			continue
		state.landmark_times[a.id] = state.play_time_s
		out.append(a)
	return out


static func _reached(defs: Defs, state: GameState, a: DefsEndless.AchievementDef) -> bool:
	match a.kind:
		"mult":
			return multiple(defs, state) >= a.value
		"level":
			return float(state.progress.endless_level) >= a.value
		"harvested":
			return float(state.progress.plantation.harvested) >= a.value
		"peak":
			return state.progress.peak_rate >= a.value
	return false


## Alle bekannten Erfolgs-IDs (Spielstand-Bereinigung behält sie).
static func achievement_ids(defs: Defs) -> PackedStringArray:
	var ids: PackedStringArray = []
	for a: DefsEndless.AchievementDef in defs.progress.endless.achievements:
		ids.append(a.id)
	return ids


## Index des nächsten, noch nicht erreichten Titels (−1 ohne Endlos oder wenn alle erreicht sind).
static func next_title_index(defs: Defs, state: GameState) -> int:
	if not state.progress.endless:
		return -1
	var m: float = multiple(defs, state)
	for i: int in defs.progress.endless.titles.size():
		if m < defs.progress.endless.titles[i].mult:
			return i
	return -1


## Faktor auf den Plantagenwert nach dem Kauf der nächsten Stufe.
static func next_yield_mult(defs: Defs, state: GameState) -> float:
	var x: DefsEndless.EndlessDef = defs.progress.endless
	return pow(x.yield_per_level, float(state.progress.endless_level + 1))


## true, wenn die nächste Stufe gekauft werden kann (Endlos läuft, Kapital reicht).
static func can_buy_upgrade(defs: Defs, state: GameState) -> bool:
	return (
		defs.progress.endless.enabled
		and state.progress.endless
		and state.progress.endless_level < ProgressState.MAX_ENDLESS_LEVEL
		and upgrade_cost(defs, state) <= state.capital
	)


## Aktueller Messwert eines Erfolgs (Vielfaches, Stufe, Ernten, Spitzenrate).
static func achievement_value(defs: Defs, state: GameState, a: DefsEndless.AchievementDef) -> float:
	match a.kind:
		"mult":
			return multiple(defs, state)
		"level":
			return float(state.progress.endless_level)
		"harvested":
			return float(state.progress.plantation.harvested)
		"peak":
			return state.progress.peak_rate
	return 0.0


## Erfolg schon gebucht (Eintrag in [member GameState.landmark_times]).
static func achieved(state: GameState, a: DefsEndless.AchievementDef) -> bool:
	return state.landmark_times.has(a.id)
