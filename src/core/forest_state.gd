class_name ForestState
extends RefCounted
## Maßgebliche Antwort auf „steht dieser Baum?“ im Core (M5.6 Koop-Fundament,
## `docs/MULTIPLAYER.md` Abschnitt 3 Punkte 4 und 5, Regel R6). Reine Logik, keine Nodes.
##
## Der Wald ist eine Funktion von `gefällt` und dem Welt-Seed ([ClearingPattern],
## [ForestCells]) plus den von Hand gefällten Bäumen ([HandFelled]) und den Kerben der Spieler.
## Diese Klasse rechnet mit einer eigenen [ForestCells]-Instanz ohne Baumarten-Daten: Lage,
## Rang und Existenz eines Baums hängen nur von Zelle, Seed, Muster und Gelände ab, nicht von
## den Modellen der Darstellung (`asset_map.json`). Die Welt baut sich ihre eigene Instanz mit
## Arten und fragt für Schläge den Core.
##
## Das Muster ist teuer (log-polare Tabelle) und wird deshalb erst beim ersten Bedarf gebaut.

## Welt-Seed (bisher `ForestRenderer.LAYOUT_SEED`); steht seit M5.6 im Spielstand.
const DEFAULT_SEED: int = 20261128

var seed_value: int = DEFAULT_SEED
var target: float = 3.9e11
var _cells: ForestCells = null


func _init(p_seed: int = DEFAULT_SEED, p_target: float = 3.9e11) -> void:
	seed_value = p_seed
	target = p_target


## Zellen des Waldes (Lage und Rang der Bäume); beim ersten Aufruf gebaut.
func cells() -> ForestCells:
	if _cells == null:
		_cells = ForestCells.new(
			ClearingPattern.shared(seed_value, target),
			seed_value,
			[],
			PackedFloat32Array(),
			Terrain.shared(seed_value)
		)
	return _cells


func pattern() -> ClearingPattern:
	return cells().pattern


func start_trees() -> float:
	return cells().start_trees


## Rang-Schwelle (wirksam gefällt plus Start-Lichtung) im Zustand [param state], ohne ihn zu
## verändern.
static func threshold(state: GameState, start: float) -> float:
	return state.hand.pattern_value(state.felled, state.notch_total()) + start


## true, wenn [param t] im Zustand [param state] steht (Front noch nicht da, nicht von Hand
## gefällt).
func is_standing(state: GameState, t: ForestCells.TreeInfo) -> bool:
	if t == null:
		return false
	return (
		t.rank >= threshold(state, start_trees()) and not state.hand.is_felled(t.key(), t.wx, t.wz)
	)


## Stehprüfung als [Callable] für [method ForestCells.trees_in_radius] und [HandFelled].
func standing_check(state: GameState) -> Callable:
	var thr: float = threshold(state, start_trees())
	var hand: HandFelled = state.hand
	return func(t: ForestCells.TreeInfo) -> bool:
		return t != null and t.rank >= thr and not hand.is_felled(t.key(), t.wx, t.wz)


## Rodungsradius (m) wie in der Darstellung ([method ForestMapping.clear_radius]), begrenzt auf
## den größten wirksamen Radius des Umrisses (am Spielende unendlich).
func clear_radius(state: GameState) -> float:
	var f_eff: float = threshold(state, start_trees())
	var rho: float = ForestMapping.clear_radius(f_eff, seed_value, target)
	return minf(rho, pattern().max_effective_radius)
