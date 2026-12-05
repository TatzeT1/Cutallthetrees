class_name BenchmarkLogistics
extends RefCounted
## Zustände für die Benchmarks der Holzlogistik (M5.10 B5): `front_p5` (zu Fuß an der Front bei
## P5 mit Rückstand, Abholern aller Arten und Hand-Poltern). Die Zustandsänderungen
## liegen in [BenchState] (die Welt schreibt den Spielstand nie, Regel 2).

## Szenario-IDs.
const FRONT_P5: String = "front_p5"


## true, wenn [param id] ein Logistik-Szenario ist.
static func handles(id: String) -> bool:
	return id == FRONT_P5


## Setzt den Spielstand für [param id] und stellt den Spieler an den Messort. Gibt eine kurze
## Beschreibung (technische Daten) zurück.
static func apply(world: GameWorld, id: String) -> String:
	var st: GameState = GameManager.session.state
	BenchState.ensure_tick(st, 60000)
	if id == FRONT_P5:
		return _front(world, st)
	return ""



static func _front(world: GameWorld, st: GameState) -> String:
	var f: PackedFloat64Array = world.front_position()
	BenchState.front(st, GameManager.defs.progress.haulers, Vector2(f[0], f[1]))
	world.teleport(f[0], f[1], f[2])
	var piles: LogPiles = st.progress.piles
	return (
		"front_p5: Rückstand %d, Hand-Polter %d"
		% [roundi(piles.backlog_st), piles.hand_piles.size()]
	)
