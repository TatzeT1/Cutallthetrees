class_name TubeUpgrade
extends RefCounted
## Ausbau „Röhren-Durchsatz I–V“ (`docs/PLAN_BASIS.md` 4.3): Befehl `tube_upgrade` kauft die nächste
## Stufe der Röhre (`Tube.level`, Spielstand `base.tube.rate_level`). Jede Stufe hebt Durchsatz und
## Puffer nach den Listen in [DefsTube]; die Preise stehen in `tube.rate_cost`. Reine Logik ohne
## Nodes; die Anzeige liest [method info].

const NO_TUBE: String = "no_tube"
const MAX_LEVEL: String = "max_level"
const TOO_EXPENSIVE: String = "too_expensive"


## Anzeige-Daten der Röhre (Kartentisch): Stufe, Durchsatz, Puffer und der nächste Schritt.
class Info:
	extends RefCounted
	var level: int = 0
	## Ausbaustufen insgesamt (ohne Start) und noch kaufbare.
	var max_level: int = 0
	## Durchsatz (Lose/min) und Stämme je Minute der jetzigen und der nächsten Stufe.
	var rate: float = 0.0
	var stems_per_min: float = 0.0
	var next_stems_per_min: float = 0.0
	var buffer_lots: int = 0
	var next_buffer_lots: int = 0
	## Preis des nächsten Schritts; -1 = ausgebaut.
	var cost: float = -1.0
	var affordable: bool = false
	var maxed: bool = true
	## Aktueller Füllstand in Losen.
	var filled_lots: int = 0


## Grund, warum der nächste Schritt nicht geht (oder ""). Sonst ändert sich nichts.
static func problem(defs: Defs, state: GameState) -> String:
	if not defs.tube.enabled:
		return NO_TUBE
	var next: float = defs.tube.cost_of(state.base.tube.level + 1)
	if next < 0.0:
		return MAX_LEVEL
	if state.capital < next:
		return TOO_EXPENSIVE
	return ""


## Kauft die nächste Stufe; "" oder der Grund. [param data] bekommt `level` und `price`.
static func run(defs: Defs, state: GameState, data: Dictionary) -> String:
	var why: String = problem(defs, state)
	if why != "":
		return why
	var price: float = defs.tube.cost_of(state.base.tube.level + 1)
	state.capital -= price
	state.base.tube.level += 1
	data["level"] = state.base.tube.level
	data["price"] = price
	return ""


## Daten für die Anzeige.
static func info(defs: Defs, state: GameState) -> Info:
	var i: Info = Info.new()
	var t: DefsTube.TubeDef = defs.tube
	if not t.enabled:
		return i
	var lot: float = float(defs.factory3.lot_stems)
	i.level = t.clamp_level(state.base.tube.level)
	i.max_level = maxi(t.levels() - 1, 0)
	i.rate = t.rate_at(i.level)
	i.stems_per_min = i.rate * lot
	i.buffer_lots = t.buffer_at(i.level)
	i.filled_lots = state.base.tube.lot_count()
	i.cost = t.cost_of(i.level + 1)
	i.maxed = i.cost < 0.0
	if not i.maxed:
		i.next_stems_per_min = t.rate_at(i.level + 1) * lot
		i.next_buffer_lots = t.buffer_at(i.level + 1)
		i.affordable = state.capital >= i.cost
	return i
