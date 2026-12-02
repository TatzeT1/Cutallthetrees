class_name ForestState
extends RefCounted
## Maßgebliche Antwort auf „steht dieser Baum?“ im Core (M5.6 Koop-Fundament,
## `docs/MULTIPLAYER.md` Abschnitt 3 Punkte 4 und 5, Regel R6). Reine Logik, keine Nodes.
##
## Der Wald ist eine Funktion von „gefällt in der Welt“ C ([Concession]: Konzernstatistik →
## Weltbäume, Rotationen, Nachwuchs) und dem Welt-Seed ([ClearingPattern], [ForestCells]) plus
## den von Hand gefällten Bäumen ([HandFelled]) und den Kerben der Spieler. Diese Klasse rechnet
## mit einer eigenen [ForestCells]-Instanz ohne Arten der Darstellung: Lage, Rang, Klasse und
## Existenz eines Baums hängen nur von Zelle, Seed, Muster, Gelände und balance.json ab, nicht
## von den Modellen (`asset_map.json`). Die Welt baut sich ihre eigene Instanz mit Arten und
## fragt für Schläge den Core.
##
## Das Muster ist teuer (log-polare Tabelle) und wird deshalb erst beim ersten Bedarf gebaut.

## Welt-Seed (bisher `ForestRenderer.LAYOUT_SEED`); steht seit M5.6 im Spielstand.
const DEFAULT_SEED: int = 20261128

var seed_value: int = DEFAULT_SEED
var conc: Concession
var _cells: ForestCells = null


func _init(p_seed: int = DEFAULT_SEED, p_conc: Concession = null) -> void:
	seed_value = p_seed
	conc = p_conc if p_conc != null else Concession.new()


## Zellen des Waldes für Seed und Konzession (mit Klassen, ohne Arten der Darstellung).
static func make_cells(p_seed: int, p_conc: Concession) -> ForestCells:
	var c: ForestCells = ForestCells.new(
		ClearingPattern.shared(p_seed, p_conc.pattern_target()),
		p_seed,
		[],
		PackedFloat32Array(),
		Terrain.shared(p_seed)
	)
	c.concession = p_conc
	return c


## Zellen des Waldes (Lage, Rang und Klasse der Bäume); beim ersten Aufruf gebaut.
func cells() -> ForestCells:
	if _cells == null:
		_cells = make_cells(seed_value, conc)
	return _cells


func pattern() -> ClearingPattern:
	return cells().pattern


func start_trees() -> float:
	return cells().start_trees


## Kumuliert gefällte Weltbäume (Ä) im Zustand [param state] ohne Abzüge.
func world_felled(state: GameState) -> float:
	conc.offset = state.progress.plant_world
	return conc.world_felled(state.felled)


## Stand der Front fürs Muster (C ohne Hand-Fällungen und Kerben, Ä) im Zustand
## [param state], ohne ihn zu verändern.
func front(state: GameState) -> float:
	return state.hand.pattern_value(world_felled(state), state.notch_total())


## Rang-Schwelle des Urwalds inklusive Start-Lichtung (wie früher „wirksam gefällt“).
func threshold(state: GameState) -> float:
	return conc.original_threshold(front(state)) + start_trees()


## true, wenn [param t] im Zustand [param state] steht und gefällt werden kann (Urwald vor der
## Front oder hiebsreifer Nachwuchs, nicht von Hand gefällt).
func is_standing(state: GameState, t: ForestCells.TreeInfo) -> bool:
	if t == null:
		return false
	var c: float = front(state)
	return (
		conc.is_standing(t.rank - start_trees(), c)
		and not state.hand.is_felled(t.key(), t.wx, t.wz)
	)


## Stehprüfung als [Callable] für [method ForestCells.trees_in_radius] und [HandFelled].
func standing_check(state: GameState) -> Callable:
	var c: float = front(state)
	var start: float = start_trees()
	var hand: HandFelled = state.hand
	var k: Concession = conc
	return func(t: ForestCells.TreeInfo) -> bool:
		return (
			t != null
			and k.is_standing(t.rank - start, c)
			and not hand.is_felled(t.key(), t.wx, t.wz)
		)


## Absoluter Rodungsrang eines stehenden Baums als [Callable] (für [HandFelled]).
func rank_check(state: GameState) -> Callable:
	var c: float = front(state)
	var start: float = start_trees()
	var k: Concession = conc
	return func(t: ForestCells.TreeInfo) -> float: return k.next_clear(t.rank - start, c)


## Gewicht (Ä) eines stehenden Baums als [Callable] (Nachwuchs = Plantagen-Klasse).
func weight_check(state: GameState) -> Callable:
	var ranks: Callable = rank_check(state)
	var k: Concession = conc
	return func(t: ForestCells.TreeInfo) -> float:
		var r: float = ranks.call(t)
		return k.weight(k.class_at(t.cls, r))


## Klasse des stehenden Baums [param t] im Zustand [param state].
func class_of(state: GameState, t: ForestCells.TreeInfo) -> int:
	return conc.class_at(t.cls, conc.next_clear(t.rank - start_trees(), front(state)))


## Gewicht beim Laden ([method HandFelled.resolve]): Baum und absoluter Rang -> Ä.
func resolve_weight() -> Callable:
	var k: Concession = conc
	return func(t: ForestCells.TreeInfo, r: float) -> float: return k.weight(k.class_at(t.cls, r))


## Rohe Hand-Fällungen des Zustands auflösen (nach dem Laden).
func bind(state: GameState) -> void:
	if not state.hand.is_resolved() or state.hand.pass_trees != conc.pass_trees:
		state.hand.resolve(cells(), conc.pass_trees, resolve_weight())


## Rodungsradius (m) der Erstrodung (Urwaldgrenze), begrenzt auf den größten wirksamen Radius.
func clear_radius(state: GameState) -> float:
	var f_eff: float = minf(front(state), conc.pass_trees) + start_trees()
	var rho: float = pattern().clear_radius(f_eff)
	return minf(rho, pattern().max_effective_radius)
