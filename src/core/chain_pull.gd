class_name ChainPull
extends RefCounted
## Rechenregeln des aktiven Kettenzugs, des Finales (Plan 2.6, M4 Teil C, seit dem Umbau der
## Produzenten-Leiter: Kettenrodung statt Kettenrodung). Reine Logik ohne Nodes.
##
## Solange ein Live-only-Produzent (P10, Kettenrodung) Einheiten hat, spannt jeder Klick die
## Ketten stärker ([member Defs.FinaleDef.heat_per_click]). Die Zugspannung h (im Code
## weiter „Wärmelast“ oder `heat`) kühlt exponentiell ab: h(t) = h0 · e^(−k·t) mit
## k = [member Defs.FinaleDef.cooling_per_s]. Die Bänder teilen h in Stufen; im Band i zieht
## der Kettenzug speed_i-mal so schnell (die Rate des Produzenten wird mit speed_i
## multipliziert). Erreicht h den Wert 1, reißt eine Kette: für shutdown_s Sekunden gilt nur
## shutdown_speed (1 = Normalbetrieb; so ist ein überspanntes Finale nie langsamer als eines
## ganz ohne Klicks), Anziehen ist gesperrt, danach h = 0.
##
## Weil sich der Faktor nur an Bandgrenzen ändert, bleibt die Simulation abschnittsweise in
## geschlossener Form: Die Zeit bis zum Unterschreiten der aktuellen Bandgrenze ist
## t = ln(h / h_min) / k und wird von [method Simulation.time_to_next_event] als
## Zustandswechsel behandelt.

## Zugspannung, ab der die Kette reißt.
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


## Tempo-Faktor des Zugs im aktuellen Zustand: shutdown_speed während des
## Kettenrisses, sonst der Faktor des Bandes (1 ohne Finale-Daten).
static func speed(defs: Defs, state: GameState) -> float:
	if not defs.finale.enabled:
		return 1.0
	if state.pull_snap_s > 0.0:
		return defs.finale.shutdown_speed
	var b: Defs.FinaleBandDef = band(defs, state.pull_tension)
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


## Kühlt die Wärmelast um [param dt] Sekunden ab und zählt die Kettenriss herunter.
## Endet der Abschnitt genau an einer Bandgrenze, landet die Wärmelast sicher darunter.
static func cool(defs: Defs, state: GameState, dt: float) -> void:
	if state.pull_snap_s > 0.0:
		state.pull_snap_s = maxf(state.pull_snap_s - dt, 0.0)
	if state.pull_tension <= 0.0 or not defs.finale.enabled:
		return
	var drop: float = time_to_band_drop(defs, state.pull_tension)
	var i: int = band_index(defs, state.pull_tension)
	state.pull_tension *= exp(-defs.finale.cooling_per_s * dt)
	if drop < INF and dt >= drop - EDGE_EPS:
		var edge: float = defs.finale.bands[i].min_heat
		state.pull_tension = minf(state.pull_tension, edge * (1.0 - EDGE_EPS))
	if state.pull_tension < HEAT_EPS:
		state.pull_tension = 0.0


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
