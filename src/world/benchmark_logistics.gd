class_name BenchmarkLogistics
extends RefCounted
## Zustände für die Benchmarks der Holzlogistik (M5.10 B5): `front_p5` (zu Fuß an der Front bei
## P5 mit Rückstand, Abholern aller Arten und Hand-Poltern) und `plantation_max` (mitten in einer
## Plantage aus allen Kahlflächen-Chunks, 20 min alt, mit Personal). Die Zustandsänderungen
## liegen in [BenchState] (die Welt schreibt den Spielstand nie, Regel 2).

## Szenario-IDs.
const FRONT_P5: String = "front_p5"
const PLANTATION_MAX: String = "plantation_max"


## true, wenn [param id] ein Logistik-Szenario ist.
static func handles(id: String) -> bool:
	return id == FRONT_P5 or id == PLANTATION_MAX


## Setzt den Spielstand für [param id] und stellt den Spieler an den Messort. Gibt eine kurze
## Beschreibung (technische Daten) zurück.
static func apply(world: GameWorld, id: String) -> String:
	var st: GameState = GameManager.session.state
	BenchState.ensure_tick(st, 60000)
	if id == FRONT_P5:
		return _front(world, st)
	return _plantation(world, st)


static func _front(world: GameWorld, st: GameState) -> String:
	var f: PackedFloat64Array = world.front_position()
	BenchState.front(st, GameManager.defs.progress.haulers, Vector2(f[0], f[1]))
	world.teleport(f[0], f[1], f[2])
	var piles: LogPiles = st.progress.piles
	return (
		"front_p5: Rückstand %d, Hand-Polter %d"
		% [roundi(piles.backlog_st), piles.hand_piles.size()]
	)


static func _plantation(world: GameWorld, st: GameState) -> String:
	var pattern: ClearingPattern = world.renderer.pattern
	var start: float = world.renderer.start_trees()
	var c_now: float = world.renderer.conc.world_felled(st.felled)
	var ring: Array[Vector2i] = PlantLayout.ring_chunks(
		pattern.clear_radius(world.renderer.conc.keep + start), pattern.clear_radius(c_now + start)
	)
	var n: int = BenchState.plantation(st, GameManager.defs.progress.forestry, ring)
	var size: float = ForestCells.CHUNK_SIZE
	var mid: Vector2 = Vector2.ZERO
	if n > 0:
		var c: Vector2i = ring[mini(n - 1, 40)]
		mid = Vector2((c.x + 0.5) * size, (c.y + 0.5) * size)
	world.teleport(mid.x, mid.y, 0.0)
	world.logs.force_plantation = true
	return "plantation_max: Lose %d, Bäume %d" % [n, n * Plantation.SLOTS]
