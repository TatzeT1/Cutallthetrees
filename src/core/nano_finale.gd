class_name NanoFinale
extends RefCounted
## Rechenregeln des aktiven Nanobot-Finales (Plan 2.6, M4 Teil C). Reine Logik ohne Nodes.
##
## Solange ein Live-only-Produzent mit Replikation (P10) Einheiten hat, heizt jeder Klick die
## Replikation an ([member Defs.FinaleDef.heat_per_click]). Die Wärmelast h kühlt exponentiell
## ab: h(t) = h0 · e^(−k·t) mit k = [member Defs.FinaleDef.cooling_per_s]. Die Bänder teilen
## h in Stufen; im Band i läuft die Replikation speed_i-mal so schnell (die Verdopplungszeit
## wird durch speed_i geteilt). Erreicht h den Wert 1, folgt die Notabschaltung: für
## shutdown_s Sekunden läuft die Replikation nur mit shutdown_speed (1 = Normalbetrieb; so
## ist ein überhitztes Finale nie langsamer als eines ganz ohne Klicks), Übertakten ist
## gesperrt, danach h = 0.
##
## Weil sich der Faktor nur an Bandgrenzen ändert, bleibt die Simulation abschnittsweise in
## geschlossener Form: Die Zeit bis zum Unterschreiten der aktuellen Bandgrenze ist
## t = ln(h / h_min) / k und wird von [method Simulation.time_to_next_event] als
## Zustandswechsel behandelt.

## Wärmelast, ab der die Notabschaltung greift.
const OVERHEAT: float = 1.0
## Darunter gilt die Wärmelast als 0 (beliebig kleine Reste vermeiden).
const HEAT_EPS: float = 1e-4
## Rundungsspielraum an Bandgrenzen.
const EDGE_EPS: float = 1e-9


## Index des Bandes für die Wärmelast [param heat] (0, wenn es keine Bänder gibt).
static func band_index(defs: Defs, heat: float) -> int:
	var bands: Array[Defs.FinaleBandDef] = defs.finale.bands
	var idx: int = 0
	for i: int in bands.size():
		if heat >= bands[i].min_heat:
			idx = i
	return idx


## Band zur Wärmelast oder null (kein Finale in den Daten).
static func band(defs: Defs, heat: float) -> Defs.FinaleBandDef:
	if defs.finale.bands.is_empty():
		return null
	return defs.finale.bands[band_index(defs, heat)]


## Tempo-Faktor der Replikation im aktuellen Zustand: shutdown_speed während der
## Notabschaltung, sonst der Faktor des Bandes (1 ohne Finale-Daten).
static func speed(defs: Defs, state: GameState) -> float:
	if not defs.finale.enabled:
		return 1.0
	if state.nano_shutdown_s > 0.0:
		return defs.finale.shutdown_speed
	var b: Defs.FinaleBandDef = band(defs, state.nano_heat)
	return b.speed if b != null else 1.0


## Sekunden, bis die Wärmelast unter die Grenze des aktuellen Bandes fällt (INF im
## untersten Band oder ohne Finale-Daten).
static func time_to_band_drop(defs: Defs, heat: float) -> float:
	if not defs.finale.enabled or heat <= 0.0:
		return INF
	var i: int = band_index(defs, heat)
	if i == 0:
		return INF
	var edge: float = defs.finale.bands[i].min_heat
	return maxf(log(heat / edge) / defs.finale.cooling_per_s, 0.0)


## Kühlt die Wärmelast um [param dt] Sekunden ab und zählt die Notabschaltung herunter.
## Endet der Abschnitt genau an einer Bandgrenze, landet die Wärmelast sicher darunter.
static func cool(defs: Defs, state: GameState, dt: float) -> void:
	if state.nano_shutdown_s > 0.0:
		state.nano_shutdown_s = maxf(state.nano_shutdown_s - dt, 0.0)
	if state.nano_heat <= 0.0 or not defs.finale.enabled:
		return
	var drop: float = time_to_band_drop(defs, state.nano_heat)
	var i: int = band_index(defs, state.nano_heat)
	state.nano_heat *= exp(-defs.finale.cooling_per_s * dt)
	if drop < INF and dt >= drop - EDGE_EPS:
		var edge: float = defs.finale.bands[i].min_heat
		state.nano_heat = minf(state.nano_heat, edge * (1.0 - EDGE_EPS))
	if state.nano_heat < HEAT_EPS:
		state.nano_heat = 0.0


## Wärmelast, die sich ohne Klicks nach [param dt] Sekunden einstellt (Anzeige, Simulator).
static func heat_after(defs: Defs, heat: float, dt: float) -> float:
	if not defs.finale.enabled:
		return 0.0
	return heat * exp(-defs.finale.cooling_per_s * maxf(dt, 0.0))


## Klicks, die die Wärmelast von [param heat] auf höchstens [param target] heben
## (Simulator-Profile und Bot).
static func clicks_to_reach(defs: Defs, heat: float, target: float) -> int:
	var f: Defs.FinaleDef = defs.finale
	if not f.enabled or target <= heat:
		return 0
	return floori((target - heat) / f.heat_per_click + EDGE_EPS)
